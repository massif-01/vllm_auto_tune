# vLLM Auto-Tune

Automated vLLM Server Parameter Tuning Tool - Find optimal `max-num-seqs` and `max-num-batched-tokens` configurations to maximize throughput for your vLLM deployment.

## Features

- 🚀 **Automated Parameter Tuning**: Automatically tests parameter combinations to find optimal throughput
- 📊 **Result Analysis**: Built-in tools to analyze and visualize tuning results
- 🎯 **Model Presets**: Pre-configured scripts for popular models (Llama, Qwen, Mixtral)
- 🔄 **Batch Processing**: Run multiple tuning experiments sequentially
- 📈 **Visualization**: Generate charts and comparisons of different configurations
- ✅ **Environment Check**: Pre-flight checks to ensure your environment is ready

## Table of Contents

- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Configuration](#configuration)
- [Usage Examples](#usage-examples)
- [Result Analysis](#result-analysis)
- [Troubleshooting](#troubleshooting)
- [Project Structure](#project-structure)

## Prerequisites

Before running the script, ensure:

1. **vLLM Installation**: vLLM must be installed and accessible via `vllm` command
2. **Conda Environment**: Activate your conda environment (e.g., `conda activate vllm`)
3. **System Tools**: Install required tools:
   ```bash
   # Ubuntu/Debian
   sudo apt-get install bc jq curl
   
   # macOS
   brew install bc jq
   ```
4. **Python Packages**: Install optional packages for visualization:
   ```bash
   pip install matplotlib pandas
   ```

## Quick Start

### 1. Environment Check

```bash
bash scripts/server_check.sh
```

This will verify that your environment is properly configured.

### 2. Single Model Tuning

Using preset scripts:

```bash
# Llama models
bash scripts/tune_llama.sh meta-llama/Llama-3.1-8B-Instruct 1

# Qwen models
bash scripts/tune_qwen.sh Qwen/Qwen2.5-7B-Instruct 1

# Mixtral models
bash scripts/tune_mixtral.sh mistralai/Mixtral-8x7B-Instruct-v0.1 2
```

Or using the main script directly:

```bash
export VLLM_DIR="$HOME/vllm"  # Path to your vLLM installation
export MODEL="meta-llama/Llama-3.1-8B-Instruct"
export TP=1
export INPUT_LEN=4000
export OUTPUT_LEN=16
export MAX_MODEL_LEN=4096

bash auto_tune.sh
```

### 3. Batch Tuning (Multiple Models)

Create a JSON configuration file (see `configs/example_batch_config.json`):

```bash
bash batch_auto_tune.sh configs/my_models.json
```

## Configuration

### Environment Variables

| Variable | Description | Default | Required |
|----------|-------------|---------|----------|
| `VLLM_DIR` | Path to vLLM installation | `$HOME/vllm` | Yes |
| `MODEL` | Hugging Face model identifier | `meta-llama/Llama-3.1-8B-Instruct` | Yes |
| `SYSTEM` | Hardware platform (`TPU` or `GPU`) | `TPU` | Yes |
| `TP` | Tensor parallelism size | `1` | Yes |
| `INPUT_LEN` | Request input length | `4000` | Yes |
| `OUTPUT_LEN` | Request output length | `16` | Yes |
| `MAX_MODEL_LEN` | Maximum model length | `4096` | Yes |
| `MIN_CACHE_HIT_PCT` | Prefix cache hit rate (0-100) | `0` | No |
| `MAX_LATENCY_ALLOWED_MS` | Max allowed P99 latency (ms) | `100000000000` | No |
| `NUM_SEQS_LIST` | Space-separated max-num-seqs values | `"128 256"` | No |
| `NUM_BATCHED_TOKENS_LIST` | Space-separated max-num-batched-tokens values | `"512 1024 2048 4096"` | No |
| `DOWNLOAD_DIR` | Model download directory | `""` | No |

### Configuration Files

Model presets are available in `configs/models.json`. You can customize these or create your own.

## Usage Examples

### Example 1: Maximize Throughput (No Latency Constraint)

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

### Example 2: Maximize Throughput with Latency Requirement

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

### Example 3: With Prefix Caching

```bash
export MODEL="meta-llama/Llama-3.1-8B-Instruct"
export INPUT_LEN=1800
export OUTPUT_LEN=20
export MAX_MODEL_LEN=2048
export MIN_CACHE_HIT_PCT=60
export MAX_LATENCY_ALLOWED_MS=500

bash auto_tune.sh
```

## Result Analysis

After tuning completes, results are saved in `$BASE/auto-benchmark/YYYY_MM_DD_HH_MM/result.txt`.

### Analyze Single Result

```bash
python tools/analyze_results.py $BASE/auto-benchmark/YYYY_MM_DD_HH_MM/result.txt
```

### Analyze with Visualization

```bash
python tools/analyze_results.py $BASE/auto-benchmark/YYYY_MM_DD_HH_MM/result.txt --output-dir ./analysis
```

### Compare Multiple Results

```bash
python tools/analyze_results.py $BASE/auto-benchmark/ --compare --output-dir ./comparison
```

### Export to JSON

```bash
python tools/analyze_results.py $BASE/auto-benchmark/YYYY_MM_DD_HH_MM/result.txt --export-json
```

## Troubleshooting

### Common Issues

#### 1. vLLM Command Not Found

```bash
# Make sure conda environment is activated
conda activate vllm

# Verify vLLM is installed
which vllm
vllm --help
```

#### 2. Server Fails to Start

- Check GPU/TPU availability
- Verify model path is correct
- Check memory availability (may need to reduce `gpu-memory-utilization`)
- Review server logs in `$LOG_FOLDER/vllm_log_*.txt`

#### 3. Port 8004 Already in Use

```bash
# Find and kill process using port 8004
lsof -ti:8004 | xargs kill -9

# Or use a different port (modify script)
```

#### 4. Out of Memory Errors

- Reduce `NUM_SEQS_LIST` values
- Reduce `NUM_BATCHED_TOKENS_LIST` values
- Increase tensor parallelism (`TP`)
- Reduce `MAX_MODEL_LEN`

#### 5. No Configurations Meet Latency Requirements

- Increase `MAX_LATENCY_ALLOWED_MS`
- Reduce `NUM_SEQS_LIST` and `NUM_BATCHED_TOKENS_LIST` ranges
- Check if model/hardware combination is suitable

## Project Structure

```
vllm_auto_tune/
├── README.md                      # This file
├── auto_tune.sh                   # Main tuning script
├── batch_auto_tune.sh            # Batch processing script
├── scripts/                       # Helper scripts
│   ├── server_check.sh           # Environment check
│   ├── tune_llama.sh            # Llama preset
│   ├── tune_qwen.sh             # Qwen preset
│   └── tune_mixtral.sh          # Mixtral preset
├── configs/                      # Configuration files
│   ├── models.json               # Model presets
│   └── example_batch_config.json # Batch config example
├── tools/                        # Analysis tools
│   └── analyze_results.py       # Result analysis & visualization
└── deployment/                   # Deployment files
    └── requirements.txt         # Python dependencies
```

## Output

Results are saved in `$BASE/auto-benchmark/YYYY_MM_DD_HH_MM/`:

- **result.txt**: Summary of all tested configurations and best result
- **vllm_log_*.txt**: Server logs for each configuration
- **bm_log_*.txt**: Benchmark logs for each test
- **profile/**: Profiler traces for the best configuration

### Result File Format

```
hash:abc123...
max_num_seqs: 128, max_num_batched_tokens: 2048, request_rate: 10.0, e2el: 450.5, throughput: 9.8, goodput: 9.8
max_num_seqs: 256, max_num_batched_tokens: 4096, request_rate: 12.5, e2el: 380.2, throughput: 12.3, goodput: 12.3
...
best_max_num_seqs: 256, best_num_batched_tokens: 4096, best_throughput: 12.3, profile saved in: /path/to/profile
```

## Contributing

Contributions are welcome! Please feel free to submit Issues and Pull Requests.

## License

Apache-2.0 License

## Acknowledgments

- vLLM - High-performance LLM inference engine
- Based on the auto-tuning script from vLLM benchmarks

