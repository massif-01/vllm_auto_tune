#!/bin/bash

# Batch Auto Tune Script
# 批量自动调优脚本
# Allows running multiple auto_tune.sh experiments sequentially from a single configuration file
# 允许从单个配置文件顺序运行多个 auto_tune.sh 实验

# Parse command line arguments / 解析命令行参数
INPUT_JSON="$1"        # JSON configuration file / JSON 配置文件
GCS_PATH="$2"          # Optional GCS path for uploading results for each run / 可选：每次运行的结果上传到 GCS 的路径

# Get script directory / 获取脚本目录
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)
AUTOTUNE_SCRIPT="$SCRIPT_DIR/auto_tune.sh"  # Path to main auto_tune script / 主自动调优脚本路径

# Validate input JSON file / 验证输入 JSON 文件
if [[ -z "$INPUT_JSON" ]]; then
  echo "Error: Input JSON file not provided."
  echo "Usage: $0 <path_to_json_file> [gcs_upload_path]"
  exit 1
fi

if [[ ! -f "$INPUT_JSON" ]]; then
  echo "Error: File not found at '$INPUT_JSON'"
  exit 1
fi

# Check required tools / 检查必需工具
if ! command -v jq &> /dev/null; then
    echo "Error: 'jq' command not found. Please install jq to process the JSON input."
    exit 1
fi

if [[ -n "$GCS_PATH" ]] && ! command -v gcloud &> /dev/null; then
    echo "Error: 'gcloud' command not found, but a GCS_PATH was provided."
    exit 1
fi

# Initialize counters and tracking variables / 初始化计数器和跟踪变量
SUCCESS_COUNT=0       # Count of successful runs / 成功运行次数
FAILURE_COUNT=0       # Count of failed runs / 失败运行次数
FAILED_RUNS=()        # Array to store failed run details / 存储失败运行详情的数组
SCRIPT_START_TIME=$(date +%s)  # Record start time / 记录开始时间

# Read and validate JSON file / 读取并验证 JSON 文件
json_content=$(cat "$INPUT_JSON")
if ! num_runs=$(echo "$json_content" | jq 'length'); then
  echo "Error: Invalid JSON in $INPUT_JSON. 'jq' failed to get array length." >&2
  exit 1
fi

echo "Found $num_runs benchmark configurations in $INPUT_JSON."
echo "Starting benchmark runs..."
echo "--------------------------------------------------"

# Process each configuration in the JSON file / 处理 JSON 文件中的每个配置
for i in $(seq 0 $(($num_runs - 1))); do
  # Extract configuration object for this run / 提取本次运行的配置对象
  run_object=$(echo "$json_content" | jq ".[$i]")

  RUN_START_TIME=$(date +%s)  # Record run start time / 记录运行开始时间
  ENV_VARS_ARRAY=()            # Array to store environment variables / 存储环境变量的数组
  
  # Dynamically create env vars from the JSON object's keys / 从 JSON 对象的键动态创建环境变量
  for key in $(echo "$run_object" | jq -r 'keys_unsorted[]'); do
    value=$(echo "$run_object" | jq -r ".$key")
    # Convert key to uppercase environment variable name / 将键转换为大写环境变量名
    var_name=$(echo "$key" | tr '[:lower:]' '[:upper:]' | tr -cd 'A-Z0-9_')
    ENV_VARS_ARRAY+=("${var_name}=${value}")
  done

  echo "Executing run #$((i+1))/$num_runs with parameters: ${ENV_VARS_ARRAY[*]}"

  # Execute auto_tune.sh and capture output / 执行 auto_tune.sh 并捕获输出
  RUN_OUTPUT_FILE=$(mktemp)  # Create temporary file for output / 创建临时文件存储输出
  if env "${ENV_VARS_ARRAY[@]}" bash "$AUTOTUNE_SCRIPT" > >(tee -a "$RUN_OUTPUT_FILE") 2>&1; then
    STATUS="SUCCESS"
    ((SUCCESS_COUNT++))
  else
    STATUS="FAILURE"
    ((FAILURE_COUNT++))
    FAILED_RUNS+=("Run #$((i+1)): $(echo $run_object | jq -c .)")
  fi

  # Read output from temporary file / 从临时文件读取输出
  RUN_OUTPUT=$(<"$RUN_OUTPUT_FILE")
  rm "$RUN_OUTPUT_FILE"  # Clean up temporary file / 清理临时文件

  # Parse results and optionally upload them to GCS / 解析结果并可选地上传到 GCS
  RUN_ID=""
  RESULTS=""
  GCS_RESULTS_URL=""
  if [[ "$STATUS" == "SUCCESS" ]]; then
    # Extract result file path from output / 从输出中提取结果文件路径
    RESULT_FILE_PATH=$(echo "$RUN_OUTPUT" | grep 'RESULT_FILE=' | tail -n 1 | cut -d'=' -f2 | tr -s '/' || true)

    if [[ -n "$RESULT_FILE_PATH" && -f "$RESULT_FILE_PATH" ]]; then
      # Extract run ID from result directory name / 从结果目录名提取运行 ID
      RUN_ID=$(basename "$(dirname "$RESULT_FILE_PATH")")
      RESULT_DIR=$(dirname "$RESULT_FILE_PATH")
      RESULTS=$(cat "$RESULT_FILE_PATH")

      # Upload to GCS if path provided / 如果提供了路径则上传到 GCS
      if [[ -n "$GCS_PATH" ]]; then
        GCS_RESULTS_URL="${GCS_PATH}/${RUN_ID}"
        echo "Uploading results to GCS..."
        if gcloud storage rsync --recursive "$RESULT_DIR/" "$GCS_RESULTS_URL"; then
          echo "GCS upload successful."
        else
          echo "Warning: GCS upload failed for RUN_ID $RUN_ID."
        fi
      fi
    else
      echo "Warning: Could not find result file for a successful run."
      STATUS="WARNING_NO_RESULT_FILE"
    fi
  fi

  # Add the results back into the JSON object for this run / 将结果添加回本次运行的 JSON 对象
  json_content=$(echo "$json_content" | jq --argjson i "$i" --arg run_id "$RUN_ID" --arg status "$STATUS" --arg results "$RESULTS" --arg gcs_results "$GCS_RESULTS_URL" \
    '.[$i] += {run_id: $run_id, status: $status, results: $results, gcs_results: $gcs_results}')

  # Calculate and display run duration / 计算并显示运行持续时间
  RUN_END_TIME=$(date +%s)
  echo "Run finished in $((RUN_END_TIME - RUN_START_TIME)) seconds. Status: $STATUS"
  echo "--------------------------------------------------"

  # Save intermediate progress back to the file / 将中间进度保存回文件
  echo "$json_content" > "$INPUT_JSON.tmp" && mv "$INPUT_JSON.tmp" "$INPUT_JSON"

done

# Calculate total execution time / 计算总执行时间
SCRIPT_END_TIME=$(date +%s)
echo "All benchmark runs completed in $((SCRIPT_END_TIME - SCRIPT_START_TIME)) seconds."
echo
echo "====================== SUMMARY ======================"
echo "Successful runs: $SUCCESS_COUNT"
echo "Failed runs:     $FAILURE_COUNT"
echo "==================================================="

# Display failed runs if any / 如果有失败运行则显示
if [[ $FAILURE_COUNT -gt 0 ]]; then
  echo "Details of failed runs (see JSON file for full parameters):"
  for failed in "${FAILED_RUNS[@]}"; do
    echo "  - $failed"
  done
fi

echo "Updated results have been saved to '$INPUT_JSON'."
