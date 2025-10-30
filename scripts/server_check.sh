#!/bin/bash

# Server Environment Check Script
# 服务器环境检查脚本
# Checks if the environment is ready for running auto_tune.sh
# 检查环境是否准备好运行 auto_tune.sh

echo "==================== ENVIRONMENT CHECK ===================="
echo "Checking prerequisites for vLLM auto-tuning..."
echo

# Initialize error and warning counters / 初始化错误和警告计数器
ERRORS=0       # Count of critical errors / 严重错误计数
WARNINGS=0     # Count of warnings / 警告计数

# Check vLLM installation / 检查 vLLM 安装
echo "[1/8] Checking vLLM installation..."
if command -v vllm &> /dev/null; then
    VLLM_VERSION=$(vllm --version 2>/dev/null || echo "unknown")
    echo "✓ vLLM found: $VLLM_VERSION"
else
    echo "✗ ERROR: vLLM command not found. Please ensure vLLM is installed and in PATH."
    echo "  Make sure you've activated your conda environment (e.g., conda activate vllm)"
    ((ERRORS++))
fi
echo

# Check Python environment / 检查 Python 环境
echo "[2/8] Checking Python environment..."
if command -v python &> /dev/null; then
    PYTHON_VERSION=$(python --version 2>&1)
    echo "✓ Python found: $PYTHON_VERSION"
    
    # Check if we're in a conda environment / 检查是否在 conda 环境中
    if [[ -n "$CONDA_DEFAULT_ENV" ]]; then
        echo "✓ Conda environment active: $CONDA_DEFAULT_ENV"
    else
        echo "⚠ WARNING: No conda environment detected. Make sure you've activated your environment."
        ((WARNINGS++))
    fi
else
    echo "✗ ERROR: Python not found"
    ((ERRORS++))
fi
echo

# Check required Python packages / 检查必需的 Python 包
echo "[3/8] Checking required Python packages..."
REQUIRED_PACKAGES=("torch" "datasets")  # List of required packages / 必需包列表
for package in "${REQUIRED_PACKAGES[@]}"; do
    if python -c "import $package" 2>/dev/null; then
        echo "✓ $package installed"
    else
        echo "✗ ERROR: $package not found. Install with: pip install $package"
        ((ERRORS++))
    fi
done
echo

# Check GPU/TPU availability / 检查 GPU/TPU 可用性
echo "[4/8] Checking hardware availability..."
if command -v nvidia-smi &> /dev/null; then
    # Check NVIDIA GPUs / 检查 NVIDIA GPU
    GPU_COUNT=$(nvidia-smi --list-gpus | wc -l)
    if [[ $GPU_COUNT -gt 0 ]]; then
        echo "✓ GPU detected: $GPU_COUNT GPU(s)"
        nvidia-smi --query-gpu=name,memory.total --format=csv,noheader | head -1 | sed 's/^/  /'
    else
        echo "⚠ WARNING: No GPUs detected"
        ((WARNINGS++))
    fi
elif [[ -n "$TPU_NAME" ]] || [[ -n "$TPU_VM_NAME" ]]; then
    # Check TPU environment / 检查 TPU 环境
    echo "✓ TPU environment detected"
else
    echo "⚠ WARNING: No GPU or TPU detected. The script may not work correctly."
    ((WARNINGS++))
fi
echo

# Check required system tools / 检查必需的系统工具
echo "[5/8] Checking required system tools..."
REQUIRED_TOOLS=("curl" "bc" "jq")  # List of required tools / 必需工具列表
for tool in "${REQUIRED_TOOLS[@]}"; do
    if command -v $tool &> /dev/null; then
        echo "✓ $tool found"
    else
        echo "✗ ERROR: $tool not found. Install with:"
        # Provide installation instructions / 提供安装说明
        if [[ "$tool" == "bc" ]]; then
            echo "  Ubuntu/Debian: sudo apt-get install bc"
            echo "  macOS: brew install bc"
        elif [[ "$tool" == "jq" ]]; then
            echo "  Ubuntu/Debian: sudo apt-get install jq"
            echo "  macOS: brew install jq"
        fi
        ((ERRORS++))
    fi
done
echo

# Check VLLM_DIR environment variable / 检查 VLLM_DIR 环境变量
echo "[6/8] Checking VLLM_DIR configuration..."
if [[ -n "$VLLM_DIR" ]]; then
    # VLLM_DIR is set, verify it exists / VLLM_DIR 已设置，验证它是否存在
    if [[ -d "$VLLM_DIR" ]]; then
        echo "✓ VLLM_DIR set and valid: $VLLM_DIR"
    else
        echo "✗ ERROR: VLLM_DIR points to non-existent directory: $VLLM_DIR"
        ((ERRORS++))
    fi
else
    # VLLM_DIR not set, check default location / VLLM_DIR 未设置，检查默认位置
    DEFAULT_VLLM_DIR="$HOME/vllm"
    if [[ -d "$DEFAULT_VLLM_DIR" ]]; then
        echo "⚠ INFO: VLLM_DIR not set, will use default: $DEFAULT_VLLM_DIR"
    else
        echo "⚠ WARNING: VLLM_DIR not set and default directory not found: $DEFAULT_VLLM_DIR"
        echo "  Set VLLM_DIR environment variable to point to your vLLM installation"
        ((WARNINGS++))
    fi
fi
echo

# Check port availability / 检查端口可用性
echo "[7/8] Checking port 8004 availability..."
if lsof -Pi :8004 -sTCP:LISTEN -t >/dev/null 2>&1; then
    # Port is in use / 端口已被使用
    echo "⚠ WARNING: Port 8004 is already in use. Auto-tune script may fail."
    echo "  Process using port 8004:"
    lsof -Pi :8004 -sTCP:LISTEN | sed 's/^/  /'
    ((WARNINGS++))
else
    echo "✓ Port 8004 is available"
fi
echo

# Check disk space / 检查磁盘空间
echo "[8/8] Checking disk space..."
AVAILABLE_SPACE=$(df -h "$HOME" | awk 'NR==2 {print $4}')
echo "✓ Available disk space in $HOME: $AVAILABLE_SPACE"
# Check if less than 10GB available (10485760 KB) / 检查是否少于 10GB 可用空间（10485760 KB）
if [[ $(df "$HOME" | awk 'NR==2 {print $4}') -lt 10485760 ]]; then
    echo "⚠ WARNING: Less than 10GB available. Benchmark results may require significant space."
    ((WARNINGS++))
fi
echo

# Summary / 摘要
echo "==================== CHECK SUMMARY ===================="
if [[ $ERRORS -eq 0 ]]; then
    # No critical errors / 没有严重错误
    echo "✓ All critical checks passed!"
    if [[ $WARNINGS -gt 0 ]]; then
        echo "⚠ $WARNINGS warning(s) found. Review above messages."
        exit 0
    else
        echo "✓ Environment is ready for auto-tuning!"
        exit 0
    fi
else
    # Critical errors found / 发现严重错误
    echo "✗ $ERRORS error(s) found. Please fix the issues above before running auto_tune.sh"
    exit 1
fi
