#!/bin/bash
# 按主清单把缺失的自定义节点 clone 进目标环境（默认 comfyui2 / ComfyUI2）。
# 用法：ENV_NAME=comfyui2 DEST_DIR=/home/linux/ComfyUI2 bash install_custom_nodes2.sh
# 说明：只 clone（不装依赖）；跳过已存在目录、跳过 .disabled、跳过 pip 提供的 ComfyUI-Manager。
set -u

ENV_NAME="${ENV_NAME:-comfyui2}"
TARGET="${DEST_DIR:-/home/linux/ComfyUI2}"
LIST="${LIST:-/home/linux/custom_nodes.list.full}"
CONDA_SH="${CONDA_SH:-/home/linux/anaconda3/etc/profile.d/conda.sh}"

[ -f "$CONDA_SH" ] && source "$CONDA_SH"
conda activate "$ENV_NAME"

export https_proxy=http://proxy.mornai.cn:7890
export http_proxy=http://proxy.mornai.cn:7890
export no_proxy=127.0.0.1,localhost

DEST="$TARGET/custom_nodes"
cd "$DEST" || exit 1
while read -r url; do
  [ -z "$url" ] && continue
  name=$(basename "$url" | sed 's/\.git.*$//')
  if [ "$name" = "ComfyUI-Manager" ]; then echo "SKIP(pip)  $name"; continue; fi
  if [ -e "$name" ] || [ -e "$name.disabled" ]; then echo "SKIP(存在) $name"; continue; fi
  if git clone --depth 1 "$url" "$name" >/dev/null 2>&1; then
    echo "CLONED    $name"
  else
    echo "FAIL      $name  ($url)"
  fi
done < "$LIST"
