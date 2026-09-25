#!/bin/bash
# comfyui2 扩节点后补齐缺失依赖。
# 关键：用 PIP_CONSTRAINT 锁死 numpy==2.5.3——任何节点若要求降级 numpy 会直接报错（识别不兼容），
#       而不是被静默降级。torch 为无上界依赖，pip 见已满足不会改动。
# 用法（前台执行，建议 tee 到日志）：bash install_deps_missing.sh 2>&1 | tee /tmp/deps_missing.log
set -u
source /home/linux/anaconda3/etc/profile.d/conda.sh
conda activate comfyui2

export https_proxy=http://proxy.mornai.cn:7890
export http_proxy=http://proxy.mornai.cn:7890
export no_proxy=127.0.0.1,localhost
export PIP_INDEX_URL=https://pypi.org/simple
export PIP_CONSTRAINT=/tmp/comfyui2-constraints.txt
echo "numpy==2.5.3" > "$PIP_CONSTRAINT"

PIP="pip install --no-cache-dir"
ver() { python -c "import torch,numpy,torchvision;print(\"  torch\",torch.__version__,\"| numpy\",numpy.__version__,\"| tv\",torchvision.__version__)" 2>/dev/null; }

echo "=== 安装前 ==="; ver
echo "=== ComfyUI_LayerStyle / _Advance ==="; $PIP blend-modes pymatting colour-science loguru scikit-image scikit-learn opencv-contrib-python || echo "FAIL"; ver
echo "=== ComfyUI-Impact-Pack ==="; $PIP piexif dill segment-anything scikit-image || echo "FAIL"; ver
echo "=== ComfyUI-Impact-Subpack ==="; $PIP dill ultralytics || echo "FAIL"; ver
echo "=== ComfyUI-LaMA-Preprocessor ==="; $PIP pandas kornia pytorch_lightning || echo "FAIL"; ver
echo "=== ComfyUI-Crystools ==="; $PIP deepdiff py-cpuinfo pynvml piexif || echo "FAIL"; ver
echo "=== facerestore_cf ==="; $PIP lpips lmdb pyyaml future addict gdown || echo "FAIL"; ver
echo "=== ComfyUI-Inspyrenet-Rembg ==="; $PIP transparent-background || echo "FAIL"; ver
echo "=== ComfyUI_FizzNodes ==="; $PIP pandas numexpr || echo "FAIL"; ver
echo "=== ComfyUI-MingNodes ==="; $PIP litelama || echo "FAIL"; ver
echo "=== ComfyUI-SAM2 / Impact-Pack (sam2 依赖 hydra) ==="; $PIP hydra-core || echo "FAIL"; ver

echo "=== 安装后 ==="; ver
echo "=== pip check（moviepy 若冲突可 uninstall，见文档 6.8）==="; pip check | tail -5
echo "DONE"
