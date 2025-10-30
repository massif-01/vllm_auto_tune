#!/bin/bash

# Preset configuration script for Mixtral models
# Mixtral 模型预设配置脚本
# Usage: bash scripts/tune_mixtral.sh [model_name] [tp_size]
# 用法: bash scripts/tune_mixtral.sh [模型名称] [张量并行大小]

# Get script directory / 获取脚本目录
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)
AUTOTUNE_SCRIPT="$SCRIPT_DIR/../auto_tune.sh"  # Path to main auto_tune script / 主自动调优脚本路径

# Parse command line arguments / 解析命令行参数
MODEL=${1:-"mistralai/Mixtral-8x7B-Instruct-v0.1"}  # Model name or default / 模型名称或默认值
TP=${2:-2}                                           # Tensor parallelism size (default 2 for MoE) / 张量并行大小（MoE 默认为 2）

echo "==================== Mixtral Model Auto-Tune ===================="
echo "Model: $MODEL"
echo "Tensor Parallelism: $TP"
echo "=============================================================="
echo

# Mixtral models are MoE models, typically require more memory
# Mixtral 模型是 MoE 模型，通常需要更多内存
echo "Detected: Mixtral MoE model"
INPUT_LEN=3000
OUTPUT_LEN=16
MAX_MODEL_LEN=4096
NUM_SEQS_LIST="64 128 256"
NUM_BATCHED_TOKENS_LIST="1024 2048 4096"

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
echo "  Note: MoE models typically require TP >= 2 for optimal performance"
echo "  注意: MoE 模型通常需要 TP >= 2 才能获得最佳性能"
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
