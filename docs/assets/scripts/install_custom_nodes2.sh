#!/bin/bash
# 按主清单把缺失的自定义节点 clone 进目标环境（默认 comfyui2 / ComfyUI2）。
#
# 用法（在服务器上执行，脚本需先放到服务器，例如 /home/linux/）：
#   ENV_NAME=comfyui2 DEST_DIR=/home/linux/ComfyUI2 bash /home/linux/install_custom_nodes2.sh
#
# 说明：只 clone（不装依赖）；跳过已存在目录、跳过 .disabled、跳过 pip 提供的 ComfyUI-Manager。
#       单项 clone 有超时（CLONE_TIMEOUT，默认 300s）；失败会用 --filter=blob:none 重试一次；
#       仍失败则清理残留、汇总，并在结尾以非 0 退出。
set -uo pipefail

ENV_NAME="${ENV_NAME:-comfyui2}"
TARGET="${DEST_DIR:-/home/linux/ComfyUI2}"
LIST="${LIST:-/home/linux/custom_nodes.list.full}"
CONDA_SH="${CONDA_SH:-/home/linux/anaconda3/etc/profile.d/conda.sh}"
CLONE_TIMEOUT="${CLONE_TIMEOUT:-300}"

# shellcheck source=/dev/null
source "$CONDA_SH" || { echo "FATAL: 无法 source $CONDA_SH" >&2; exit 1; }
conda activate "$ENV_NAME" || { echo "FATAL: conda activate $ENV_NAME 失败" >&2; exit 1; }

[ -f "$LIST" ] || { echo "FATAL: 清单不存在: $LIST" >&2; exit 1; }

export https_proxy=http://proxy.mornai.cn:7890
export http_proxy=http://proxy.mornai.cn:7890
export no_proxy=127.0.0.1,localhost

DEST="$TARGET/custom_nodes"
cd "$DEST" || { echo "FATAL: 目标目录不存在: $DEST" >&2; exit 1; }

fail=0
while read -r url; do
  [ -z "$url" ] && continue
  name=$(basename "$url" | sed 's/\.git.*$//')
  if [ "$name" = "ComfyUI-Manager" ]; then echo "SKIP(pip)  $name"; continue; fi
  if [ -e "$name" ] || [ -e "$name.disabled" ]; then echo "SKIP(存在) $name"; continue; fi
  if timeout "$CLONE_TIMEOUT" git clone --depth 1 "$url" "$name" >/dev/null 2>&1; then
    echo "CLONED    $name"
  elif timeout "$CLONE_TIMEOUT" git clone --depth 1 --filter=blob:none "$url" "$name" >/dev/null 2>&1; then
    echo "CLONED(*) $name  (blob:none 重试)"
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
