#!/bin/bash
# comfyui2 扩节点后补齐缺失依赖。
#
# 用法（在服务器上执行，脚本需先放到服务器，例如 /home/linux/）：
#   set -o pipefail; bash /home/linux/install_deps_missing.sh 2>&1 | tee /tmp/deps_missing.log
#   （必须 set -o pipefail，否则管道会以 tee 的退出码为准，吞掉脚本失败）
#
# 关键：用 PIP_CONSTRAINT 锁死 numpy==2.5.3——任何节点若要求降级 numpy 会直接报错（识别不兼容），
#       而不是被静默降级。torch 为无上界依赖，pip 见已满足不会改动。
#       任一 pip 或末尾 pip check 失败会被记录，结尾以非 0 退出（不会「失败但显示成功」）。
set -uo pipefail

CONDA_SH="${CONDA_SH:-/home/linux/anaconda3/etc/profile.d/conda.sh}"
# shellcheck source=/dev/null
source "$CONDA_SH" || { echo "FATAL: 无法 source $CONDA_SH" >&2; exit 1; }
conda activate comfyui2 || { echo "FATAL: conda activate comfyui2 失败" >&2; exit 1; }

export https_proxy=http://proxy.mornai.cn:7890
export http_proxy=http://proxy.mornai.cn:7890
export no_proxy=127.0.0.1,localhost
export PIP_INDEX_URL=https://pypi.org/simple
export PIP_CONSTRAINT=/tmp/comfyui2-constraints.txt
echo "numpy==2.5.3" > "$PIP_CONSTRAINT"

PIP="pip install --no-cache-dir"
fail=0
ver() { python -c "import torch,numpy,torchvision;print(\"  torch\",torch.__version__,\"| numpy\",numpy.__version__,\"| tv\",torchvision.__version__)" 2>/dev/null; }
step() {
  echo "=== $* ==="
  if $PIP "$@"; then
    ver
  else
    echo "  !! FAIL" >&2
    fail=$((fail + 1))
  fi
}

echo "=== 安装前 ==="; ver
step blend-modes pymatting colour-science loguru scikit-image scikit-learn opencv-contrib-python
step piexif dill segment-anything scikit-image
step dill ultralytics
step pandas kornia pytorch_lightning
step deepdiff py-cpuinfo pynvml piexif
step lpips lmdb pyyaml future addict gdown
step transparent-background
step pandas numexpr
step litelama
step hydra-core

echo "=== 安装后 ==="; ver

# 已知冲突：moviepy 要 pillow<12，而 rembg/transparent-background 要 pillow>=12.1；
# moviepy 无活跃节点依赖（N-Nodes 已禁用），先卸载，避免末尾 pip check 误判为失败。
if pip show moviepy >/dev/null 2>&1; then
  echo "=== 卸载 moviepy（已知 pillow 冲突，无活跃节点依赖）==="
  pip uninstall -y moviepy
fi

echo "=== pip check ==="
if pip check; then
  echo "  pip check: 干净"
else
  echo "  !! pip check 仍有其它冲突（非 moviepy/pillow），需人工处理" >&2
  fail=$((fail + 1))
fi

if [ "$fail" -gt 0 ]; then
  echo "DONE WITH $fail FAILURE(S)" >&2
  exit 1
fi
echo "DONE (all good)"
