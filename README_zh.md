# vLLM Auto-Tune

> 🌐 [English](README.md) | [中文](README_zh.md)

vLLM 服务器参数自动调优工具 - 自动寻找最优的 `max-num-seqs` 和 `max-num-batched-tokens` 配置以最大化吞吐量。

vLLM 服务器参数自动调优工具 - 自动寻找最优的 `max-num-seqs` 和 `max-num-batched-tokens` 配置以最大化吞吐量。

## 功能特性

- 🚀 **自动参数调优**: 自动测试参数组合以找到最优吞吐量
- 📊 **结果分析**: 内置工具分析并可视化调优结果
- 🎯 **模型预设**: 流行模型的预配置脚本（Llama、Qwen、Mixtral）
- 🔄 **批量处理**: 顺序运行多个调优实验
- 📈 **可视化**: 生成不同配置的图表和对比
- ✅ **环境检查**: 预检查确保环境准备就绪

## 目录

- [前置要求](#前置要求)
- [快速开始](#快速开始)
- [配置说明](#配置说明)
- [使用示例](#使用示例)
- [结果分析](#结果分析)
- [故障排除](#故障排除)
- [项目结构](#项目结构)

## 前置要求

运行脚本前，请确保：

1. **vLLM 安装**: vLLM 必须已安装且可通过 `vllm` 命令访问
2. **Conda 环境**: 激活你的 conda 环境（例如：`conda activate vllm`）
3. **系统工具**: 安装必需工具：
   ```bash
   # Ubuntu/Debian
   sudo apt-get install bc jq curl
   
   # macOS
   brew install bc jq
   ```
4. **Python 包**: 安装可视化所需的可选包：
   ```bash
   pip install matplotlib pandas
   ```

## 快速开始

### 1. 环境检查

```bash
bash scripts/server_check.sh
```

这将验证你的环境是否正确配置。

### 2. 单模型调优

使用预设脚本：

```bash
# Llama 模型
bash scripts/tune_llama.sh meta-llama/Llama-3.1-8B-Instruct 1

# Qwen 模型
bash scripts/tune_qwen.sh Qwen/Qwen2.5-7B-Instruct 1

# Mixtral 模型
bash scripts/tune_mixtral.sh mistralai/Mixtral-8x7B-Instruct-v0.1 2
```

或直接使用主脚本：

```bash
export VLLM_DIR="$HOME/vllm"  # 你的 vLLM 安装路径
export MODEL="meta-llama/Llama-3.1-8B-Instruct"
export TP=1
export INPUT_LEN=4000
export OUTPUT_LEN=16
export MAX_MODEL_LEN=4096

bash auto_tune.sh
```

### 3. 批量调优（多个模型）

创建 JSON 配置文件（参考 `configs/example_batch_config.json`）：

```bash
bash batch_auto_tune.sh configs/my_models.json
```

## 配置说明

### 环境变量

| 变量 | 说明 | 默认值 | 必需 |
|------|------|--------|------|
| `VLLM_DIR` | vLLM 安装路径 | `$HOME/vllm` | 是 |
| `MODEL` | Hugging Face 模型标识符 | `meta-llama/Llama-3.1-8B-Instruct` | 是 |
| `SYSTEM` | 硬件平台（`TPU` 或 `GPU`） | `TPU` | 是 |
| `TP` | 张量并行大小 | `1` | 是 |
| `INPUT_LEN` | 请求输入长度 | `4000` | 是 |
| `OUTPUT_LEN` | 请求输出长度 | `16` | 是 |
| `MAX_MODEL_LEN` | 最大模型长度 | `4096` | 是 |
| `MIN_CACHE_HIT_PCT` | 前缀缓存命中率（0-100） | `0` | 否 |
| `MAX_LATENCY_ALLOWED_MS` | 最大允许 P99 延迟（毫秒） | `100000000000` | 否 |
| `NUM_SEQS_LIST` | 空格分隔的 max-num-seqs 值 | `"128 256"` | 否 |
| `NUM_BATCHED_TOKENS_LIST` | 空格分隔的 max-num-batched-tokens 值 | `"512 1024 2048 4096"` | 否 |
| `DOWNLOAD_DIR` | 模型下载目录 | `""` | 否 |

### 配置文件

模型预设配置位于 `configs/models.json`。你可以自定义这些配置或创建自己的配置。

## 使用示例

### 示例 1: 最大化吞吐量（无延迟限制）

```bash
export MODEL="meta-llama/Llama-3.1-8B-Instruct"
export INPUT_LEN=1800
export OUTPUT_LEN=20
export MAX_MODEL_LEN=2048
export MAX_LATENCY_ALLOWED_MS=100000000000
export NUM_SEQS_LIST="128 256 512"
export NUM_BATCHED_TOKENS_LIST="2048 4096 8192"

bash auto_tune.sh
```

### 示例 2: 满足延迟要求的最大吞吐量

```bash
export MODEL="meta-llama/Llama-3.1-8B-Instruct"
export INPUT_LEN=1800
export OUTPUT_LEN=20
export MAX_MODEL_LEN=2048
export MAX_LATENCY_ALLOWED_MS=500
export NUM_SEQS_LIST="128 256"
export NUM_BATCHED_TOKENS_LIST="2048 4096"

bash auto_tune.sh
```

### 示例 3: 使用前缀缓存

```bash
export MODEL="meta-llama/Llama-3.1-8B-Instruct"
export INPUT_LEN=1800
export OUTPUT_LEN=20
export MAX_MODEL_LEN=2048
export MIN_CACHE_HIT_PCT=60
export MAX_LATENCY_ALLOWED_MS=500

bash auto_tune.sh
```

## 结果分析

调优完成后，结果保存在 `$BASE/auto-benchmark/YYYY_MM_DD_HH_MM/result.txt`。

### 分析单个结果

```bash
python tools/analyze_results.py $BASE/auto-benchmark/YYYY_MM_DD_HH_MM/result.txt
```

### 带可视化分析

```bash
python tools/analyze_results.py $BASE/auto-benchmark/YYYY_MM_DD_HH_MM/result.txt --output-dir ./analysis
```

### 对比多个结果

```bash
python tools/analyze_results.py $BASE/auto-benchmark/ --compare --output-dir ./comparison
```

### 导出为 JSON

```bash
python tools/analyze_results.py $BASE/auto-benchmark/YYYY_MM_DD_HH_MM/result.txt --export-json
```

## 故障排除

### 常见问题

#### 1. vLLM 命令未找到

```bash
# 确保 conda 环境已激活
conda activate vllm

# 验证 vLLM 已安装
which vllm
vllm --help
```

#### 2. 服务器启动失败

- 检查 GPU/TPU 可用性
- 验证模型路径是否正确
- 检查内存可用性（可能需要降低 `gpu-memory-utilization`）
- 查看服务器日志 `$LOG_FOLDER/vllm_log_*.txt`

#### 3. 端口 8004 已被占用

```bash
# 查找并终止占用端口 8004 的进程
lsof -ti:8004 | xargs kill -9

# 或使用不同端口（修改脚本）
```

#### 4. 内存不足错误

- 减少 `NUM_SEQS_LIST` 值
- 减少 `NUM_BATCHED_TOKENS_LIST` 值
- 增加张量并行度（`TP`）
- 减少 `MAX_MODEL_LEN`

#### 5. 没有配置满足延迟要求

- 增加 `MAX_LATENCY_ALLOWED_MS`
- 减少 `NUM_SEQS_LIST` 和 `NUM_BATCHED_TOKENS_LIST` 范围
- 检查模型/硬件组合是否合适

## 项目结构

```
vllm_auto_tune/
├── README.md                      # 本文档
├── README_zh.md                   # 中文文档
├── auto_tune.sh                   # 主调优脚本
├── batch_auto_tune.sh            # 批量处理脚本
├── scripts/                       # 辅助脚本
│   ├── server_check.sh           # 环境检查
│   ├── tune_llama.sh            # Llama 预设
│   ├── tune_qwen.sh             # Qwen 预设
│   └── tune_mixtral.sh          # Mixtral 预设
├── configs/                      # 配置文件
│   ├── models.json               # 模型预设
│   └── example_batch_config.json # 批量配置示例
├── tools/                        # 分析工具
│   └── analyze_results.py       # 结果分析和可视化
└── deployment/                   # 部署文件
    └── requirements.txt         # Python 依赖
```

## 输出

结果保存在 `$BASE/auto-benchmark/YYYY_MM_DD_HH_MM/`：

- **result.txt**: 所有测试配置的摘要和最佳结果
- **vllm_log_*.txt**: 每个配置的服务器日志
- **bm_log_*.txt**: 每次测试的基准日志
- **profile/**: 最佳配置的性能分析跟踪

### 结果文件格式

```
hash:abc123...
max_num_seqs: 128, max_num_batched_tokens: 2048, request_rate: 10.0, e2el: 450.5, throughput: 9.8, goodput: 9.8
max_num_seqs: 256, max_num_batched_tokens: 4096, request_rate: 12.5, e2el: 380.2, throughput: 12.3, goodput: 12.3
...
best_max_num_seqs: 256, best_num_batched_tokens: 4096, best_throughput: 12.3, profile saved in: /path/to/profile
```

## 贡献

欢迎贡献！请随时提交 Issues 和 Pull Requests。

## 许可证

Apache-2.0 许可证

## 致谢

- vLLM - 高性能 LLM 推理引擎
- 基于 vLLM benchmarks 中的自动调优脚本

