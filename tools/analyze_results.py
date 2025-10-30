#!/usr/bin/env python3
"""
Result Analysis Tool for vLLM Auto-Tune
vLLM 自动调优结果分析工具
Parses result.txt files and generates visualizations
解析 result.txt 文件并生成可视化图表
"""

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Dict, List, Optional, Tuple

# Try to import visualization libraries / 尝试导入可视化库
try:
    import matplotlib.pyplot as plt
    import pandas as pd
    HAS_VISUALIZATION = True
except ImportError:
    HAS_VISUALIZATION = False
    print("Warning: matplotlib/pandas not installed. Visualization disabled.")
    print("Install with: pip install matplotlib pandas")


def parse_result_file(result_file: Path) -> Dict:
    """
    Parse a result.txt file and extract key information.
    解析 result.txt 文件并提取关键信息
    
    Args:
        result_file: Path to the result.txt file / result.txt 文件路径
        
    Returns:
        Dictionary containing parsed results / 包含解析结果的字典
    """
    # Initialize results structure / 初始化结果结构
    results = {
        "hash": None,              # Git hash / Git 哈希值
        "configs": [],             # List of successful configurations / 成功配置列表
        "best_config": None,       # Best configuration found / 找到的最佳配置
        "failed_configs": []       # List of failed configurations / 失败配置列表
    }
    
    # Check if file exists / 检查文件是否存在
    if not result_file.exists():
        print(f"Error: Result file not found: {result_file}")
        return results
    
    # Read file content / 读取文件内容
    with open(result_file, 'r') as f:
        content = f.read()
    
    # Extract git hash / 提取 git 哈希值
    hash_match = re.search(r'hash:(\S+)', content)
    if hash_match:
        results["hash"] = hash_match.group(1)
    
    # Parse configuration results / 解析配置结果
    # Pattern: max_num_seqs: X, max_num_batched_tokens: Y, ... throughput: Z
    config_pattern = r'max_num_seqs:\s*(\d+),\s*max_num_batched_tokens:\s*(\d+),.*?throughput:\s*([\d.]+)'
    for match in re.finditer(config_pattern, content):
        max_num_seqs = int(match.group(1))
        max_num_batched_tokens = int(match.group(2))
        throughput = float(match.group(3))
        
        # Try to extract more details (request_rate, e2el, goodput) / 尝试提取更多详细信息（请求速率、端到端延迟、有效吞吐量）
        detail_match = re.search(
            f'max_num_seqs:\\s*{max_num_seqs},\\s*max_num_batched_tokens:\\s*{max_num_batched_tokens},'
            r'.*?request_rate:\\s*([\d.]+|inf).*?e2el:\\s*([\d.]+).*?goodput:\\s*([\d.]+)',
            content
        )
        
        config_data = {
            "max_num_seqs": max_num_seqs,
            "max_num_batched_tokens": max_num_batched_tokens,
            "throughput": throughput
        }
        
        # Add additional details if found / 如果找到则添加额外详细信息
        if detail_match:
            config_data["request_rate"] = detail_match.group(1)
            config_data["e2el"] = float(detail_match.group(2))
            config_data["goodput"] = float(detail_match.group(3))
        
        results["configs"].append(config_data)
    
    # Parse failed configurations / 解析失败配置
    # Pattern: configurations that don't meet latency requirement / 不满足延迟要求的配置
    failed_pattern = r'max_num_seqs:\s*(\d+),\s*max_num_batched_tokens:\s*(\d+).*?does not meet latency requirement'
    for match in re.finditer(failed_pattern, content):
        results["failed_configs"].append({
            "max_num_seqs": int(match.group(1)),
            "max_num_batched_tokens": int(match.group(2))
        })
    
    # Extract best configuration / 提取最佳配置
    best_pattern = r'best_max_num_seqs:\s*(\d+),\s*best_num_batched_tokens:\s*(\d+),\s*best_throughput:\s*([\d.]+)'
    best_match = re.search(best_pattern, content)
    if best_match:
        results["best_config"] = {
            "max_num_seqs": int(best_match.group(1)),
            "max_num_batched_tokens": int(best_match.group(2)),
            "throughput": float(best_match.group(3))
        }
    
    return results


def print_summary(results: Dict, result_file: Path):
    """
    Print a summary of the results.
    打印结果摘要
    
    Args:
        results: Parsed results dictionary / 解析后的结果字典
        result_file: Path to the result file / 结果文件路径
    """
    print("=" * 60)
    print(f"Results Summary: {result_file.name}")
    print("=" * 60)
    
    # Print git hash if available / 如果可用则打印 git 哈希值
    if results["hash"]:
        print(f"Git Hash: {results['hash']}")
    
    # Print statistics / 打印统计信息
    print(f"\nTotal Configurations Tested: {len(results['configs'])}")
    print(f"Failed Configurations: {len(results['failed_configs'])}")
    
    # Print best configuration / 打印最佳配置
    if results["best_config"]:
        print("\n" + "=" * 60)
        print("BEST CONFIGURATION:")
        print("=" * 60)
        best = results["best_config"]
        print(f"  max_num_seqs: {best['max_num_seqs']}")
        print(f"  max_num_batched_tokens: {best['max_num_batched_tokens']}")
        print(f"  throughput: {best['throughput']:.2f} req/s")
        print("=" * 60)
    
    # Print all successful configurations in a table / 以表格形式打印所有成功配置
    if results["configs"]:
        print("\nAll Successful Configurations:")
        print("-" * 60)
        print(f"{'max_num_seqs':<15} {'max_num_batched_tokens':<20} {'throughput':<15} {'e2el (ms)':<15}")
        print("-" * 60)
        # Sort by throughput descending / 按吞吐量降序排序
        for config in sorted(results["configs"], key=lambda x: x["throughput"], reverse=True):
            e2el = config.get("e2el", "N/A")
            e2el_str = f"{e2el:.2f}" if isinstance(e2el, (int, float)) else str(e2el)
            print(f"{config['max_num_seqs']:<15} {config['max_num_batched_tokens']:<20} "
                  f"{config['throughput']:<15.2f} {e2el_str:<15}")


def create_visualizations(results: Dict, output_dir: Path):
    """
    Create visualization plots.
    创建可视化图表
    
    Args:
        results: Parsed results dictionary / 解析后的结果字典
        output_dir: Directory to save visualization files / 保存可视化文件的目录
    """
    # Check if visualization libraries are available / 检查可视化库是否可用
    if not HAS_VISUALIZATION:
        print("Skipping visualization (matplotlib/pandas not available)")
        return
    
    # Check if there are configurations to visualize / 检查是否有要可视化的配置
    if not results["configs"]:
        print("No configurations to visualize")
        return
    
    # Create output directory / 创建输出目录
    output_dir.mkdir(parents=True, exist_ok=True)
    
    # Prepare data / 准备数据
    configs = results["configs"]
    df = pd.DataFrame(configs)  # Convert to pandas DataFrame / 转换为 pandas DataFrame
    
    # Create scatter plot: throughput vs parameters / 创建散点图：吞吐量 vs 参数
    fig, axes = plt.subplots(2, 2, figsize=(14, 10))
    fig.suptitle('vLLM Auto-Tune Results Analysis', fontsize=16)
    
    # Plot 1: Throughput vs max_num_seqs / 图表 1：吞吐量 vs max_num_seqs
    ax1 = axes[0, 0]
    if "max_num_seqs" in df.columns:
        ax1.scatter(df["max_num_seqs"], df["throughput"], alpha=0.6)
        ax1.set_xlabel("max_num_seqs")
        ax1.set_ylabel("Throughput (req/s)")
        ax1.set_title("Throughput vs max_num_seqs")
        ax1.grid(True, alpha=0.3)
    
    # Plot 2: Throughput vs max_num_batched_tokens / 图表 2：吞吐量 vs max_num_batched_tokens
    ax2 = axes[0, 1]
    if "max_num_batched_tokens" in df.columns:
        ax2.scatter(df["max_num_batched_tokens"], df["throughput"], alpha=0.6, color='orange')
        ax2.set_xlabel("max_num_batched_tokens")
        ax2.set_ylabel("Throughput (req/s)")
        ax2.set_title("Throughput vs max_num_batched_tokens")
        ax2.grid(True, alpha=0.3)
    
    # Plot 3: Heatmap of throughput / 图表 3：吞吐量热力图
    ax3 = axes[1, 0]
    if "max_num_seqs" in df.columns and "max_num_batched_tokens" in df.columns:
        # Create pivot table for heatmap / 为热力图创建数据透视表
        pivot = df.pivot_table(
            values="throughput",
            index="max_num_seqs",
            columns="max_num_batched_tokens",
            aggfunc="mean"
        )
        im = ax3.imshow(pivot.values, cmap='viridis', aspect='auto')
        ax3.set_xticks(range(len(pivot.columns)))
        ax3.set_xticklabels(pivot.columns)
        ax3.set_yticks(range(len(pivot.index)))
        ax3.set_yticklabels(pivot.index)
        ax3.set_xlabel("max_num_batched_tokens")
        ax3.set_ylabel("max_num_seqs")
        ax3.set_title("Throughput Heatmap")
        plt.colorbar(im, ax=ax3)  # Add colorbar / 添加颜色条
    
    # Plot 4: E2E Latency vs Throughput / 图表 4：端到端延迟 vs 吞吐量
    ax4 = axes[1, 1]
    if "e2el" in df.columns and "throughput" in df.columns:
        ax4.scatter(df["throughput"], df["e2el"], alpha=0.6, color='green')
        ax4.set_xlabel("Throughput (req/s)")
        ax4.set_ylabel("E2E Latency (ms)")
        ax4.set_title("Latency vs Throughput Trade-off")
        ax4.grid(True, alpha=0.3)
    
    # Save plot / 保存图表
    plt.tight_layout()
    plot_file = output_dir / "results_analysis.png"
    plt.savefig(plot_file, dpi=150, bbox_inches='tight')
    print(f"\nVisualization saved to: {plot_file}")
    plt.close()


def export_json(results: Dict, output_file: Path):
    """
    Export results to JSON format.
    将结果导出为 JSON 格式
    
    Args:
        results: Parsed results dictionary / 解析后的结果字典
        output_file: Path to output JSON file / 输出 JSON 文件路径
    """
    # Create output directory if needed / 如需要则创建输出目录
    output_file.parent.mkdir(parents=True, exist_ok=True)
    # Write JSON file / 写入 JSON 文件
    with open(output_file, 'w') as f:
        json.dump(results, f, indent=2)
    print(f"Results exported to JSON: {output_file}")


def compare_results(result_files: List[Path], output_dir: Path):
    """
    Compare multiple result files.
    比较多个结果文件
    
    Args:
        result_files: List of result file paths / 结果文件路径列表
        output_dir: Directory to save comparison chart / 保存比较图表的目录
    """
    # Check if visualization libraries are available / 检查可视化库是否可用
    if not HAS_VISUALIZATION:
        print("Comparison requires matplotlib/pandas")
        return
    
    # Parse all result files and extract best configurations / 解析所有结果文件并提取最佳配置
    all_results = []
    for result_file in result_files:
        results = parse_result_file(result_file)
        if results["best_config"]:
            all_results.append({
                "file": result_file.name,
                **results["best_config"]
            })
    
    # Check if there are results to compare / 检查是否有要比较的结果
    if not all_results:
        print("No valid results to compare")
        return
    
    # Create comparison chart / 创建比较图表
    df = pd.DataFrame(all_results)
    
    fig, ax = plt.subplots(figsize=(12, 6))
    x_pos = range(len(df))
    ax.bar(x_pos, df["throughput"], alpha=0.7)
    ax.set_xlabel("Configuration")
    ax.set_ylabel("Throughput (req/s)")
    ax.set_title("Comparison of Best Configurations")
    ax.set_xticks(x_pos)
    ax.set_xticklabels(df["file"], rotation=45, ha='right')
    ax.grid(True, alpha=0.3, axis='y')
    
    # Save comparison chart / 保存比较图表
    plt.tight_layout()
    comparison_file = output_dir / "comparison.png"
    plt.savefig(comparison_file, dpi=150, bbox_inches='tight')
    print(f"Comparison chart saved to: {comparison_file}")
    plt.close()


def main():
    """
    Main function to handle command line arguments and orchestrate analysis.
    主函数，处理命令行参数并协调分析流程
    """
    # Set up argument parser / 设置参数解析器
    parser = argparse.ArgumentParser(
        description="Analyze vLLM auto-tune results"
    )
    parser.add_argument(
        "result_file",
        type=Path,
        help="Path to result.txt file or directory containing result.txt files"
    )
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=Path("./analysis_output"),
        help="Output directory for visualizations (default: ./analysis_output)"
    )
    parser.add_argument(
        "--export-json",
        action="store_true",
        help="Export results to JSON format"
    )
    parser.add_argument(
        "--no-visualization",
        action="store_true",
        help="Skip creating visualizations"
    )
    parser.add_argument(
        "--compare",
        action="store_true",
        help="Compare multiple result files (use directory as input)"
    )
    
    # Parse arguments / 解析参数
    args = parser.parse_args()
    
    # Check if input is a directory or file / 检查输入是目录还是文件
    if args.result_file.is_dir():
        # Process all result.txt files in directory / 处理目录中的所有 result.txt 文件
        result_files = list(args.result_file.glob("**/result.txt"))
        if not result_files:
            print(f"No result.txt files found in {args.result_file}")
            return 1
        
        if args.compare:
            # Compare mode / 比较模式
            compare_results(result_files, args.output_dir)
        else:
            # Process each file individually / 单独处理每个文件
            for result_file in result_files:
                print(f"\n{'='*60}")
                print(f"Processing: {result_file}")
                print('='*60)
                results = parse_result_file(result_file)
                print_summary(results, result_file)
                
                # Create visualizations if requested / 如果请求则创建可视化
                if not args.no_visualization:
                    vis_dir = args.output_dir / result_file.parent.name
                    create_visualizations(results, vis_dir)
                
                # Export to JSON if requested / 如果请求则导出为 JSON
                if args.export_json:
                    json_file = args.output_dir / f"{result_file.parent.name}_results.json"
                    export_json(results, json_file)
    else:
        # Process single file / 处理单个文件
        results = parse_result_file(args.result_file)
        print_summary(results, args.result_file)
        
        # Create visualizations if requested / 如果请求则创建可视化
        if not args.no_visualization:
            create_visualizations(results, args.output_dir)
        
        # Export to JSON if requested / 如果请求则导出为 JSON
        if args.export_json:
            json_file = args.output_dir / "results.json"
            export_json(results, json_file)
    
    return 0


if __name__ == "__main__":
    sys.exit(main())
