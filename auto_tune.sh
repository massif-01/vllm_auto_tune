#!/bin/bash

# Automated vLLM Server Parameter Tuning Script
# 自动化 vLLM 服务器参数调优脚本
# This script aims to tune the best server parameter combinations to maximize throughput for given requirement.
# 该脚本旨在调优最佳服务器参数组合，以在给定要求下最大化吞吐量
# See details in README.md
# 详细信息请参阅 README.md

# Generate timestamp tag for this run / 为本次运行生成时间戳标签
TAG=$(date +"%Y_%m_%d_%H_%M")
# Get script directory / 获取脚本目录
SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )

# Environment variables with defaults / 带默认值的环境变量
VLLM_LOGGING_LEVEL=${VLLM_LOGGING_LEVEL:-INFO}  # Logging level / 日志级别
BASE=${BASE:-"$HOME"}                           # Base directory for outputs / 输出基础目录
VLLM_DIR=${VLLM_DIR:-"$BASE/vllm"}              # vLLM installation directory / vLLM 安装目录
MODEL=${MODEL:-"meta-llama/Llama-3.1-8B-Instruct"}  # Model to tune / 要调优的模型
SYSTEM=${SYSTEM:-"TPU"}                         # Hardware system (TPU/GPU) / 硬件系统 (TPU/GPU)
TP=${TP:-1}                                     # Tensor parallelism size / 张量并行大小
DOWNLOAD_DIR=${DOWNLOAD_DIR:-""}                # Model download directory / 模型下载目录
INPUT_LEN=${INPUT_LEN:-4000}                    # Input sequence length / 输入序列长度
OUTPUT_LEN=${OUTPUT_LEN:-16}                    # Output sequence length / 输出序列长度
MAX_MODEL_LEN=${MAX_MODEL_LEN:-4096}           # Maximum model context length / 最大模型上下文长度
MIN_CACHE_HIT_PCT=${MIN_CACHE_HIT_PCT:-0}      # Minimum prefix cache hit percentage / 最小前缀缓存命中率
MAX_LATENCY_ALLOWED_MS=${MAX_LATENCY_ALLOWED_MS:-100000000000}  # Max allowed latency (ms) / 最大允许延迟（毫秒）
NUM_SEQS_LIST=${NUM_SEQS_LIST:-"128 256"}       # List of max-num-seqs to test / 要测试的 max-num-seqs 列表
NUM_BATCHED_TOKENS_LIST=${NUM_BATCHED_TOKENS_LIST:-"512 1024 2048 4096"}  # List of max-num-batched-tokens to test / 要测试的 max-num-batched-tokens 列表

# Output directories / 输出目录
LOG_FOLDER="$BASE/auto-benchmark/$TAG"          # Log folder with timestamp / 带时间戳的日志文件夹
RESULT="$LOG_FOLDER/result.txt"                # Result summary file / 结果摘要文件
PROFILE_PATH="$LOG_FOLDER/profile"             # Profiling output directory / 性能分析输出目录

# Print configuration parameters / 打印配置参数
echo "====================== AUTO TUNE PARAMETERS ===================="
echo "SCRIPT_DIR=$SCRIPT_DIR"
echo "BASE=$BASE"
echo "VLLM_DIR=$VLLM_DIR"
echo "MODEL=$MODEL"
echo "SYSTEM=$SYSTEM"
echo "TP=$TP"
echo "DOWNLOAD_DIR=$DOWNLOAD_DIR"
echo "INPUT_LEN=$INPUT_LEN"
echo "OUTPUT_LEN=$OUTPUT_LEN"
echo "MAX_MODEL_LEN=$MAX_MODEL_LEN"
echo "MIN_CACHE_HIT_PCT=$MIN_CACHE_HIT_PCT"
echo "MAX_LATENCY_ALLOWED_MS=$MAX_LATENCY_ALLOWED_MS"
echo "NUM_SEQS_LIST=$NUM_SEQS_LIST"
echo "NUM_BATCHED_TOKENS_LIST=$NUM_BATCHED_TOKENS_LIST"
echo "VLLM_LOGGING_LEVEL=$VLLM_LOGGING_LEVEL"
echo "RESULT_FILE=$RESULT"
echo "====================== AUTO TUNE PARAMETERS ===================="

# Clean up and create output directories / 清理并创建输出目录
rm -rf $LOG_FOLDER
rm -rf $PROFILE_PATH
mkdir -p $LOG_FOLDER
mkdir -p $PROFILE_PATH

# Verify vLLM directory exists / 验证 vLLM 目录是否存在
if [[ ! -d "$VLLM_DIR" ]]; then
    echo "Error: vLLM directory not found at $VLLM_DIR"
    echo "Please set VLLM_DIR environment variable to point to your vLLM installation"
    exit 1
fi

# Change to vLLM directory / 切换到 vLLM 目录
cd "$VLLM_DIR"

# Install datasets package if needed / 如需要则安装 datasets 包
pip install -q datasets || echo "Warning: Failed to install datasets, continuing..."

# Get git hash for reproducibility / 获取 git hash 以便复现
current_hash=$(git rev-parse HEAD 2>/dev/null || echo "unknown")
echo "hash:$current_hash" >> "$RESULT"
echo "current_hash: $current_hash"

# Validate input parameters / 验证输入参数
TOTAL_LEN=$((INPUT_LEN + OUTPUT_LEN))
RED='\033[0;31m'  # Red color for errors / 错误红色
NC='\033[0m'      # No color / 无颜色
if (( TOTAL_LEN > MAX_MODEL_LEN )); then
    echo -e "${RED}FAILED: INPUT_LEN($INPUT_LEN) + OUTPUT_LEN($OUTPUT_LEN) = $TOTAL_LEN, which is > MAX_MODEL_LEN = $MAX_MODEL_LEN.${NC}" >&2
    exit 1
fi

# Initialize best result tracking variables / 初始化最佳结果跟踪变量
best_throughput=0
best_max_num_seqs=0
best_num_batched_tokens=0
best_goodput=0
best_request_rate=0

# Function: Start vLLM server with given parameters / 函数：使用给定参数启动 vLLM 服务器
start_server() {
    local gpu_memory_utilization=$1  # GPU memory utilization (0.0-1.0) / GPU 内存利用率 (0.0-1.0)
    local max_num_seqs=$2             # Maximum number of sequences / 最大序列数
    local max_num_batched_tokens=$3  # Maximum batched tokens / 最大批处理令牌数
    local vllm_log=$4                # Log file path / 日志文件路径
    local profile_dir=$5             # Profiling directory (empty string to disable) / 性能分析目录（空字符串表示禁用）

    # Kill any existing vLLM server instances / 终止任何现有的 vLLM 服务器实例
    pkill -if "vllm serve" || true

    # Define the common arguments as a bash array. / 将公共参数定义为 bash 数组
    # Each argument and its value are separate elements. / 每个参数及其值是独立的元素
    local common_args_array=(
        "$MODEL"
        "--disable-log-requests"
        "--port" "8004"
        "--gpu-memory-utilization" "$gpu_memory_utilization"
        "--max-num-seqs" "$max_num_seqs"
        "--max-num-batched-tokens" "$max_num_batched_tokens"
        "--tensor-parallel-size" "$TP"
        "--enable-prefix-caching"
        "--load-format" "dummy"
        "--download-dir" "$DOWNLOAD_DIR"
        "--max-model-len" "$MAX_MODEL_LEN"
    )

    # Use the array expansion "${common_args_array[@]}" / 使用数组展开 "${common_args_array[@]}"
    # This correctly passes each element as a separate argument. / 这将每个元素作为独立参数正确传递
    if [[ -n "$profile_dir" ]]; then
        # Start server with profiling enabled / 启用性能分析启动服务器
        VLLM_SERVER_DEV_MODE=1 VLLM_TORCH_PROFILER_DIR=$profile_dir \
            vllm serve "${common_args_array[@]}" > "$vllm_log" 2>&1 &
    else
        # Start server without profiling / 不启用性能分析启动服务器
        VLLM_SERVER_DEV_MODE=1 \
            vllm serve "${common_args_array[@]}" > "$vllm_log" 2>&1 &
    fi
    local server_pid=$!  # Capture server process ID / 捕获服务器进程 ID

    # Wait for server to start (max 10 minutes) / 等待服务器启动（最多 10 分钟）
    server_started=0
    for i in {1..60}; do
        # Check if server process is still alive / 检查服务器进程是否仍在运行
        # We should always have permission to send signal to the server process. / 我们应该始终有权限向服务器进程发送信号
        kill -0 $server_pid 2> /dev/null || break

        # Check server health endpoint / 检查服务器健康端点
        RESPONSE=$(curl -s -X GET "http://0.0.0.0:8004/health" -w "%{http_code}" -o /dev/stdout 2>/dev/null || echo "000")
        STATUS_CODE=$(echo "$RESPONSE" | tail -n 1)
        if [[ "$STATUS_CODE" -eq 200 ]]; then
            server_started=1
            break
        else
            sleep 10  # Wait 10 seconds before next check / 等待 10 秒后再次检查
        fi
    done

    if (( ! server_started )); then
        echo "server did not start within 10 minutes or crashed. Please check server log at $vllm_log"
        return 1
    else
        return 0
    fi
}

# Function: Run benchmark for a specific configuration / 函数：运行特定配置的基准测试
run_benchmark() {
    local max_num_seqs=$1
    local max_num_batched_tokens=$2
    local gpu_memory_utilization=$3
    
    echo "max_num_seq: $max_num_seqs, max_num_batched_tokens: $max_num_batched_tokens"
    local vllm_log="$LOG_FOLDER/vllm_log_${max_num_seqs}_${max_num_batched_tokens}.txt"
    echo "vllm_log: $vllm_log"
    echo
    
    # Clean up previous log / 清理之前的日志
    rm -f $vllm_log
    pkill -if "vllm serve" || true

    echo "starting server..."
    # Call start_server without a profile_dir to avoid profiling overhead / 调用 start_server 时不传 profile_dir 以避免性能分析开销
    start_server $gpu_memory_utilization $max_num_seqs $max_num_batched_tokens $vllm_log ""
    result=$?
    if [[ "$result" -eq 1 ]]; then
        echo "server failed to start. gpu_memory_utilization:$gpu_memory_utilization, max_num_seqs:$max_num_seqs, max_num_batched_tokens: $max_num_batched_tokens"
        return 1
    else
        echo "server started."
    fi
    echo

    echo "run benchmark test..."
    meet_latency_requirement=0
    
    # Get baseline throughput with infinite request rate / 使用无限请求速率获取基线吞吐量
    bm_log="$LOG_FOLDER/bm_log_${max_num_seqs}_${max_num_batched_tokens}_requestrate_inf.txt"
    prefix_len=$(( INPUT_LEN * MIN_CACHE_HIT_PCT / 100 ))        # Calculate prefix length / 计算前缀长度
    adjusted_input_len=$(( INPUT_LEN - prefix_len ))              # Adjusted input length / 调整后的输入长度
    
    # Run benchmark with infinite request rate / 使用无限请求速率运行基准测试
    vllm bench serve \
        --backend vllm \
        --model $MODEL  \
        --dataset-name random \
        --random-input-len $adjusted_input_len \
        --random-output-len $OUTPUT_LEN \
        --ignore-eos \
        --disable-tqdm \
        --request-rate inf \
        --percentile-metrics ttft,tpot,itl,e2el \
        --goodput e2el:$MAX_LATENCY_ALLOWED_MS \
        --num-prompts 1000 \
        --random-prefix-len $prefix_len \
        --port 8004 &> "$bm_log"
    
    # Extract metrics from benchmark output / 从基准测试输出中提取指标
    throughput=$(grep "Request throughput (req/s):" "$bm_log" | sed 's/[^0-9.]//g')
    e2el=$(grep "P99 E2EL (ms):" "$bm_log" | awk '{print $NF}')
    goodput=$(grep "Request goodput (req/s):" "$bm_log" | sed 's/[^0-9.]//g')

    # Check if latency requirement is met / 检查是否满足延迟要求
    if (( $(echo "$e2el <= $MAX_LATENCY_ALLOWED_MS" | bc -l) )); then
        meet_latency_requirement=1
        request_rate=inf
    fi

    # If latency requirement not met, binary search for optimal request rate / 如果未满足延迟要求，二分搜索最优请求速率
    if (( ! meet_latency_requirement )); then
        # Start from request-rate as int(throughput) + 1 / 从 int(throughput) + 1 开始请求速率
        request_rate=$((${throughput%.*} + 1))
        while ((request_rate > 0)); do
            # Clear prefix cache before each test / 每次测试前清除前缀缓存
            curl -X POST http://0.0.0.0:8004/reset_prefix_cache 2>/dev/null || true
            sleep 5
            
            bm_log="$LOG_FOLDER/bm_log_${max_num_seqs}_${max_num_batched_tokens}_requestrate_${request_rate}.txt"
            # Run benchmark with specific request rate / 使用特定请求速率运行基准测试
            vllm bench serve \
                --backend vllm \
                --model $MODEL  \
                --dataset-name random \
                --random-input-len $adjusted_input_len \
                --random-output-len $OUTPUT_LEN \
                --ignore-eos \
                --disable-tqdm \
                --request-rate $request_rate \
                --percentile-metrics ttft,tpot,itl,e2el \
                --goodput e2el:$MAX_LATENCY_ALLOWED_MS \
                --num-prompts 100 \
                --random-prefix-len $prefix_len \
                --port 8004 &> "$bm_log"
            
            # Extract metrics again / 再次提取指标
            throughput=$(grep "Request throughput (req/s):" "$bm_log" | sed 's/[^0-9.]//g')
            e2el=$(grep "P99 E2EL (ms):" "$bm_log" | awk '{print $NF}')
            goodput=$(grep "Request goodput (req/s):" "$bm_log" | sed 's/[^0-9.]//g')
            
            # Check if this request rate meets latency requirement / 检查此请求速率是否满足延迟要求
            if (( $(echo "$e2el <= $MAX_LATENCY_ALLOWED_MS" | bc -l) )); then
                meet_latency_requirement=1
                break
            fi
            request_rate=$((request_rate-1))  # Decrease request rate / 降低请求速率
        done
    fi
    
    # Write results and update best result if applicable / 写入结果并在适用时更新最佳结果
    if ((meet_latency_requirement)); then
        echo "max_num_seqs: $max_num_seqs, max_num_batched_tokens: $max_num_batched_tokens, request_rate: $request_rate, e2el: $e2el, throughput: $throughput, goodput: $goodput"
        echo "max_num_seqs: $max_num_seqs, max_num_batched_tokens: $max_num_batched_tokens, request_rate: $request_rate, e2el: $e2el, throughput: $throughput, goodput: $goodput" >> "$RESULT"
        
        # Update best result if this configuration has higher throughput / 如果此配置具有更高的吞吐量，则更新最佳结果
        if (( $(echo "$throughput > $best_throughput" | bc -l) )); then
            best_throughput=$throughput
            best_max_num_seqs=$max_num_seqs
            best_num_batched_tokens=$max_num_batched_tokens
            best_goodput=$goodput
            best_request_rate=$request_rate
        fi
    else
        echo "max_num_seqs: $max_num_seqs, max_num_batched_tokens: $max_num_batched_tokens does not meet latency requirement ${MAX_LATENCY_ALLOWED_MS}"
        echo "max_num_seqs: $max_num_seqs, max_num_batched_tokens: $max_num_batched_tokens does not meet latency requirement ${MAX_LATENCY_ALLOWED_MS}" >> "$RESULT"
    fi

    echo "best_max_num_seqs: $best_max_num_seqs, best_num_batched_tokens: $best_num_batched_tokens, best_throughput: $best_throughput"

    # Clean up server / 清理服务器
    pkill -if "vllm serve" || true
    sleep 10  # Wait for cleanup / 等待清理完成
    echo "===================="
    return 0
}

# Parse space-separated lists into arrays / 将空格分隔的列表解析为数组
read -r -a num_seqs_list <<< "$NUM_SEQS_LIST"
read -r -a num_batched_tokens_list <<< "$NUM_BATCHED_TOKENS_LIST"

# Find maximum GPU memory utilization without OOM / 查找不发生 OOM 的最大 GPU 内存利用率
gpu_memory_utilization=0.98
find_gpu_memory_utilization=0
while (( $(echo "$gpu_memory_utilization >= 0.9" | bc -l) )); do
    # Test with maximum parameters to find safe GPU memory utilization / 使用最大参数测试以找到安全的 GPU 内存利用率
    start_server $gpu_memory_utilization "${num_seqs_list[-1]}" "${num_batched_tokens_list[-1]}" "$LOG_FOLDER/vllm_log_gpu_memory_utilization_$gpu_memory_utilization.log" ""
    result=$?
    if [[ "$result" -eq 0 ]]; then
        find_gpu_memory_utilization=1
        break
    else
        # Decrease GPU memory utilization by 0.01 / 将 GPU 内存利用率降低 0.01
        gpu_memory_utilization=$(echo "$gpu_memory_utilization - 0.01" | bc)
    fi
done

if [[ "$find_gpu_memory_utilization" -eq 1 ]]; then
    echo "Using gpu_memory_utilization=$gpu_memory_utilization to serve model."
else
    echo "Cannot find a proper gpu_memory_utilization over 0.9 to serve the model, please check logs in $LOG_FOLDER."
    exit 1
fi

# Test all parameter combinations / 测试所有参数组合
for num_seqs in "${num_seqs_list[@]}"; do
    for num_batched_tokens in "${num_batched_tokens_list[@]}"; do
        run_benchmark $num_seqs $num_batched_tokens $gpu_memory_utilization
    done
done
echo "finish permutations"

# =================================================================================
# FINAL PROFILING RUN FOR THE BEST CONFIGURATION
# 最佳配置的最终性能分析运行
# =================================================================================
if (( $(echo "$best_throughput > 0" | bc -l) )); then
    echo
    echo "Benchmark tuning finished. Now running profiling on the best configuration found..."
    echo "Best config: max_num_seqs: $best_max_num_seqs, max_num_batched_tokens: $best_num_batched_tokens, throughput: $best_throughput"
    echo

    vllm_log="$LOG_FOLDER/vllm_log_BEST_PROFILE.txt"
    bm_log="$LOG_FOLDER/bm_log_BEST_PROFILE.txt"

    # Start server with the best params and profiling ENABLED / 使用最佳参数启动服务器并启用性能分析
    echo "Starting server for profiling..."
    start_server $gpu_memory_utilization $best_max_num_seqs $best_num_batched_tokens "$vllm_log" "$PROFILE_PATH"

    # Run benchmark with the best params and the --profile flag / 使用最佳参数和 --profile 标志运行基准测试
    echo "Running benchmark with profiling..."
    prefix_len=$(( INPUT_LEN * MIN_CACHE_HIT_PCT / 100 ))
    adjusted_input_len=$(( INPUT_LEN - prefix_len ))
    vllm bench serve \
        --backend vllm \
        --model $MODEL \
        --dataset-name random \
        --random-input-len $adjusted_input_len \
        --random-output-len $OUTPUT_LEN \
        --ignore-eos \
        --disable-tqdm \
        --request-rate $best_request_rate \
        --percentile-metrics ttft,tpot,itl,e2el \
        --goodput e2el:$MAX_LATENCY_ALLOWED_MS \
        --num-prompts 100 \
        --random-prefix-len $prefix_len \
        --port 8004 \
        --profile &> "$bm_log"
else
    echo "No configuration met the latency requirements. Skipping final profiling run."
fi

# Final cleanup / 最终清理
pkill -if "vllm serve" || true
echo "best_max_num_seqs: $best_max_num_seqs, best_num_batched_tokens: $best_num_batched_tokens, best_throughput: $best_throughput, profile saved in: $PROFILE_PATH"
echo "best_max_num_seqs: $best_max_num_seqs, best_num_batched_tokens: $best_num_batched_tokens, best_throughput: $best_throughput, profile saved in: $PROFILE_PATH" >> "$RESULT"
echo "RESULT_FILE=$RESULT"
