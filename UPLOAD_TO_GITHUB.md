# 上传到 GitHub 步骤 / Upload to GitHub Steps

## GitHub 描述 (GitHub Description) - 100字以内

**English:**
```
Automated vLLM server parameter tuning tool. Automatically finds optimal max-num-seqs and max-num-batched-tokens configurations to maximize throughput. Includes preset scripts for Llama/Qwen/Mixtral models, batch processing, result analysis with visualizations, and environment checks. Supports TPU/GPU with latency constraints.
```

**中文:**
```
vLLM 服务器参数自动调优工具。自动寻找最优的 max-num-seqs 和 max-num-batched-tokens 配置以最大化吞吐量。包含 Llama/Qwen/Mixtral 模型预设脚本、批量处理、带可视化的结果分析和环境检查。支持 TPU/GPU，支持延迟约束。
```

## 上传步骤 / Upload Steps

### 1. 在 GitHub 创建新仓库 / Create New Repository on GitHub

访问 https://github.com/new 创建新仓库，名称建议：`vllm_auto_tune`

### 2. 添加远程仓库并推送 / Add Remote and Push

```bash
cd /Users/massif/vllm_auto_tune

# 添加远程仓库（将 YOUR_USERNAME 替换为你的 GitHub 用户名）
git remote add origin https://github.com/YOUR_USERNAME/vllm_auto_tune.git

# 推送到 GitHub
git branch -M main
git push -u origin main
```

### 3. 或者使用 SSH / Or Use SSH

```bash
git remote add origin git@github.com:YOUR_USERNAME/vllm_auto_tune.git
git branch -M main
git push -u origin main
```

## 注意事项 / Notes

- 确保 GitHub 仓库设置为 Public（如果希望公开）或 Private（如果只给自己用）
- 仓库描述可以使用上面的英文或中文版本
- 项目已经有完整的 README.md 和 README_zh.md 文档

