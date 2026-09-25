#!/bin/bash
# 按主清单把缺失的自定义节点 clone 进目标环境（默认 comfyui2 / ComfyUI2）。
#
# 用法（在服务器上执行，脚本需先放到服务器，例如 /home/linux/）：
#   ENV_NAME=comfyui2 DEST_DIR=/home/linux/ComfyUI2 bash /home/linux/install_custom_nodes2.sh
#
# 说明：只 clone（不装依赖）；跳过已存在目录、跳过 .disabled、跳过 pip 提供的 ComfyUI-Manager。
#       单项 clone 有超时（CLONE_TIMEOUT，默认 300s）；失败会用 --filter=blob:none 重试一次；
#       仍失败则清理残留、汇总，并在结尾以非 0 退出。
#
# 精确复现（推荐用于重建已验证环境）：设 COMMITS_CSV 指向节点提交 CSV（name,tag,commit），
#   clone 成功后按记录的 commit 检出，而不是跟随最新：
#   COMMITS_CSV=/home/linux/comfyui2-custom-nodes-commits.csv ... bash install_custom_nodes2.sh
#   不设 COMMITS_CSV 时保持「clone 最新」，用于跟随上游升级节点。
set -uo pipefail

ENV_NAME="${ENV_NAME:-comfyui2}"
TARGET="${DEST_DIR:-/home/linux/ComfyUI2}"
LIST="${LIST:-/home/linux/custom_nodes.list.full}"
CONDA_SH="${CONDA_SH:-/home/linux/anaconda3/etc/profile.d/conda.sh}"
CLONE_TIMEOUT="${CLONE_TIMEOUT:-300}"
COMMITS_CSV="${COMMITS_CSV:-}"

# shellcheck source=/dev/null
source "$CONDA_SH" || { echo "FATAL: 无法 source $CONDA_SH" >&2; exit 1; }
conda activate "$ENV_NAME" || { echo "FATAL: conda activate $ENV_NAME 失败" >&2; exit 1; }

[ -f "$LIST" ] || { echo "FATAL: 清单不存在: $LIST" >&2; exit 1; }

export https_proxy=http://proxy.mornai.cn:7890
export http_proxy=http://proxy.mornai.cn:7890
export no_proxy=127.0.0.1,localhost

DEST="$TARGET/custom_nodes"
cd "$DEST" || { echo "FATAL: 目标目录不存在: $DEST" >&2; exit 1; }

pin_commit() {  # $1 = 节点目录名；按 COMMITS_CSV 检出记录 commit
  [ -n "$COMMITS_CSV" ] && [ -f "$COMMITS_CSV" ] || return 0
  local commit
  commit=$(awk -F, -v n="$1" '$1==n{print $3}' "$COMMITS_CSV" | head -1)
  [ -n "$commit" ] || return 0
  if git -C "$1" fetch --depth 1 origin "$commit" >/dev/null 2>&1 && \
     git -C "$1" checkout -q "$commit" >/dev/null 2>&1; then
    echo "  pin -> $commit"
  else
    echo "  !! pin 失败 ($commit)，保留最新"
  fi
}

fail=0
while read -r url; do
  [ -z "$url" ] && continue
  name=$(basename "$url" | sed 's/\.git.*$//')
  if [ "$name" = "ComfyUI-Manager" ]; then echo "SKIP(pip)  $name"; continue; fi
  if [ -e "$name" ] || [ -e "$name.disabled" ]; then echo "SKIP(存在) $name"; continue; fi
  if timeout "$CLONE_TIMEOUT" git clone --depth 1 "$url" "$name" >/dev/null 2>&1; then
    echo "CLONED    $name"; pin_commit "$name"
  elif timeout "$CLONE_TIMEOUT" git clone --depth 1 --filter=blob:none "$url" "$name" >/dev/null 2>&1; then
    echo "CLONED(*) $name  (blob:none 重试)"; pin_commit "$name"
  else
    rm -rf "$name"
    echo "FAIL      $name  ($url)"
    fail=$((fail + 1))
  fi
done < "$LIST"

if [ "$fail" -gt 0 ]; then
  echo "DONE WITH $fail FAILURE(S)" >&2
  exit 1
fi
echo "DONE (all cloned/skipped cleanly)"
