# GitHub CLI 上传命令 / GitHub CLI Upload Commands

## 如果还没创建仓库 / If Repository Not Created Yet

```bash
cd /Users/massif/vllm_auto_tune

# 创建并推送（公开仓库）
gh repo create vllm_auto_tune --public --source=. --remote=origin --push --description "Automated vLLM server parameter tuning tool. Finds optimal max-num-seqs and max-num-batched-tokens to maximize throughput. Includes presets for Llama/Qwen/Mixtral, batch processing, result analysis with visualizations, and environment checks. Supports TPU/GPU with latency constraints."

# 或者创建私有仓库
# gh repo create vllm_auto_tune --private --source=. --remote=origin --push --description "..."
```

## 如果仓库已存在 / If Repository Already Exists

```bash
cd /Users/massif/vllm_auto_tune

# 添加远程仓库（如果还没有）
git remote add origin https://github.com/YOUR_USERNAME/vllm_auto_tune.git

# 或者使用 SSH
# git remote add origin git@github.com:YOUR_USERNAME/vllm_auto_tune.git

# 推送到 GitHub
git branch -M main
git push -u origin main
```

## 设置仓库描述 / Set Repository Description

```bash
# 使用 GitHub CLI 设置描述
gh repo edit --description "Automated vLLM server parameter tuning tool. Finds optimal max-num-seqs and max-num-batched-tokens to maximize throughput. Includes presets for Llama/Qwen/Mixtral, batch processing, result analysis with visualizations, and environment checks. Supports TPU/GPU with latency constraints."
```

## 添加 Topics（标签）/ Add Topics

```bash
gh repo edit --add-topic vllm --add-topic auto-tuning --add-topic benchmark --add-topic llm --add-topic optimization --add-topic performance-tuning
```

## 查看当前状态 / Check Current Status

```bash
# 查看远程仓库
git remote -v

# 查看分支
git branch

# 查看提交历史
git log --oneline

# 查看 GitHub 仓库信息
gh repo view
```

## 推送更新 / Push Updates

以后如果有更新，使用：

```bash
git add .
git commit -m "Your commit message"
git push origin main
```

