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
if [ -n "$COMMITS_CSV" ] && [ ! -f "$COMMITS_CSV" ]; then
  echo "FATAL: 指定了 COMMITS_CSV 但文件不存在: $COMMITS_CSV" >&2; exit 1
fi

export https_proxy=http://proxy.mornai.cn:7890
export http_proxy=http://proxy.mornai.cn:7890
export no_proxy=127.0.0.1,localhost

DEST="$TARGET/custom_nodes"
cd "$DEST" || { echo "FATAL: 目标目录不存在: $DEST" >&2; exit 1; }

pin_commit() {  # $1=节点名  $2=实际目录（可能是 name 或 name.disabled）
  [ -n "$COMMITS_CSV" ] || return 0          # 未要求精确复现，不 pin
  local name="$1" path="$2" commit
  if [ ! -d "$path/.git" ]; then
    echo "  (非 git 仓库，无法 pin，跳过)"
    return 0
  fi
  # CSV 里禁用节点名带 .disabled，两种都试
  commit=$(awk -F, -v n="$name" -v nd="$name.disabled" \
    '$1==n || $1==nd {print $3}' "$COMMITS_CSV" | head -1)
  if [ -z "$commit" ]; then
    echo "  !! COMMITS_CSV 中找不到 $name，无法精确复现"
    return 1
  fi
  if ! [[ "$commit" =~ ^[0-9a-f]{40}$ ]]; then
    echo "  !! commit 不是完整 40 位 SHA（$commit）；git fetch 不接受短 SHA，请用 git rev-parse HEAD 重新生成 CSV"
    return 1
  fi
  if git -C "$path" fetch --depth 1 origin "$commit" >/dev/null 2>&1 && \
     git -C "$path" checkout -q "$commit" >/dev/null 2>&1; then
    echo "  pin -> $commit"
  else
    echo "  !! pin 失败 ($commit)"
    return 1
  fi
}

fail=0
while read -r url; do
  [ -z "$url" ] && continue
  name=$(basename "$url" | sed 's/\.git.*$//')
  if [ "$name" = "ComfyUI-Manager" ]; then echo "SKIP(pip)  $name"; continue; fi
  # 已存在（含禁用）也要按 CSV 固定版本
  if [ -e "$name.disabled" ]; then
    echo "SKIP(已禁用) $name"; pin_commit "$name" "$name.disabled" || fail=$((fail + 1)); continue
  fi
  if [ -e "$name" ]; then
    echo "SKIP(存在) $name"; pin_commit "$name" "$name" || fail=$((fail + 1)); continue
  fi
  if timeout "$CLONE_TIMEOUT" git clone --depth 1 "$url" "$name" >/dev/null 2>&1; then
    echo "CLONED    $name"; pin_commit "$name" "$name" || fail=$((fail + 1))
  elif timeout "$CLONE_TIMEOUT" git clone --depth 1 --filter=blob:none "$url" "$name" >/dev/null 2>&1; then
    echo "CLONED(*) $name  (blob:none 重试)"; pin_commit "$name" "$name" || fail=$((fail + 1))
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
