#!/bin/bash

# Preset configuration script for Llama models
# Llama 模型预设配置脚本
# Usage: bash scripts/tune_llama.sh [model_name] [tp_size]
# 用法: bash scripts/tune_llama.sh [模型名称] [张量并行大小]

# Get script directory / 获取脚本目录
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)
AUTOTUNE_SCRIPT="$SCRIPT_DIR/../auto_tune.sh"  # Path to main auto_tune script / 主自动调优脚本路径

# Parse command line arguments / 解析命令行参数
MODEL=${1:-"meta-llama/Llama-3.1-8B-Instruct"}  # Model name or default / 模型名称或默认值
TP=${2:-1}                                       # Tensor parallelism size or default / 张量并行大小或默认值

echo "==================== Llama Model Auto-Tune ===================="
echo "Model: $MODEL"
echo "Tensor Parallelism: $TP"
echo "=============================================================="
echo

# Model-specific configurations based on size / 根据模型大小设置特定配置
case "$MODEL" in
    *"8B"*|*"8b"*)
        # 8B model configuration / 8B 模型配置
        echo "Detected: Llama 8B model"
        INPUT_LEN=4000
        OUTPUT_LEN=16
        MAX_MODEL_LEN=4096
        NUM_SEQS_LIST="128 256 512"
        NUM_BATCHED_TOKENS_LIST="2048 4096 8192"
        ;;
    *"13B"*|*"13b"*)
        # 13B model configuration / 13B 模型配置
        echo "Detected: Llama 13B model"
        INPUT_LEN=3500
        OUTPUT_LEN=16
        MAX_MODEL_LEN=4096
        NUM_SEQS_LIST="128 256"
        NUM_BATCHED_TOKENS_LIST="2048 4096"
        ;;
    *"70B"*|*"70b"*)
        # 70B model configuration / 70B 模型配置
        echo "Detected: Llama 70B model"
        INPUT_LEN=2000
        OUTPUT_LEN=16
        MAX_MODEL_LEN=2048
        NUM_SEQS_LIST="64 128"
        NUM_BATCHED_TOKENS_LIST="1024 2048"
        ;;
    *)
        # Default configuration for unknown models / 未知模型的默认配置
        echo "Using default configuration for model: $MODEL"
        INPUT_LEN=2000
        OUTPUT_LEN=16
        MAX_MODEL_LEN=4096
        NUM_SEQS_LIST="128 256"
        NUM_BATCHED_TOKENS_LIST="2048 4096"
        ;;
esac

# Set default values for other parameters / 为其他参数设置默认值
SYSTEM=${SYSTEM:-"TPU"}                        # Hardware system / 硬件系统
MIN_CACHE_HIT_PCT=${MIN_CACHE_HIT_PCT:-0}     # Prefix cache hit percentage / 前缀缓存命中率
MAX_LATENCY_ALLOWED_MS=${MAX_LATENCY_ALLOWED_MS:-100000000000}  # Max latency / 最大延迟
DOWNLOAD_DIR=${DOWNLOAD_DIR:-""}              # Model download directory / 模型下载目录

# Display configuration / 显示配置
echo "Configuration:"
echo "  INPUT_LEN: $INPUT_LEN"
echo "  OUTPUT_LEN: $OUTPUT_LEN"
echo "  MAX_MODEL_LEN: $MAX_MODEL_LEN"
echo "  NUM_SEQS_LIST: $NUM_SEQS_LIST"
echo "  NUM_BATCHED_TOKENS_LIST: $NUM_BATCHED_TOKENS_LIST"
echo

# Run auto_tune.sh with the configured parameters / 使用配置的参数运行 auto_tune.sh
env \
    MODEL="$MODEL" \
    SYSTEM="$SYSTEM" \
    TP="$TP" \
    INPUT_LEN="$INPUT_LEN" \
    OUTPUT_LEN="$OUTPUT_LEN" \
    MAX_MODEL_LEN="$MAX_MODEL_LEN" \
    MIN_CACHE_HIT_PCT="$MIN_CACHE_HIT_PCT" \
    MAX_LATENCY_ALLOWED_MS="$MAX_LATENCY_ALLOWED_MS" \
    NUM_SEQS_LIST="$NUM_SEQS_LIST" \
    NUM_BATCHED_TOKENS_LIST="$NUM_BATCHED_TOKENS_LIST" \
    DOWNLOAD_DIR="$DOWNLOAD_DIR" \
    bash "$AUTOTUNE_SCRIPT"
