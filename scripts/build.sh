#!/usr/bin/env bash
set -euo pipefail
: "${COMFYUI_TAG:?}"
: "${PYTHON_VERSION:?}"
: "${CUDA_FLAVOR:?}"
: "${BUILD_ID:?}"
[[ "$COMFYUI_TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+([.-][A-Za-z0-9.-]+)?$ ]]
[[ "$PYTHON_VERSION" =~ ^3\.(12|13)$ ]]
[[ "$CUDA_FLAVOR" =~ ^cu(126|128|130)$ ]]
ROOT=$(pwd)
PREFIX="$ROOT/build/env"
PACKAGE="$ROOT/build/package"
mkdir -p "$PACKAGE" "$ROOT/dist"
conda create -y -p "$PREFIX" -c conda-forge "python=$PYTHON_VERSION" pip
conda install -y -n base -c conda-forge conda-pack
PY="$PREFIX/bin/python"
export PIP_NO_CACHE_DIR=1
export PYTHONUNBUFFERED=1
# 按 CUDA 分支安装 PyTorch，不额外固定组件版本。
"$PY" -m pip install torch torchvision torchaudio --index-url "https://download.pytorch.org/whl/$CUDA_FLAVOR"
git clone --depth 1 --branch "$COMFYUI_TAG" https://github.com/Comfy-Org/ComfyUI.git "$PACKAGE/ComfyUI"
"$PY" -m pip install -r "$PACKAGE/ComfyUI/requirements.txt" -r "$PACKAGE/ComfyUI/manager_requirements.txt"
"$PY" -m pip check
PYTHONPATH="$PACKAGE/ComfyUI" "$PY" -c 'import torch, torchvision, torchaudio; import comfyui_manager; print("PyTorch:", torch.__version__)'
COMFYUI_PATH="$PACKAGE/ComfyUI" "$PREFIX/bin/cm-cli" --help > "$ROOT/build/cm-cli-help.txt"
bash scripts/smoke-test.sh "$PREFIX" "$PACKAGE/ComfyUI"
# 清单用于排错，不限制下次构建的依赖解析。
"$PY" -m pip freeze > "$PACKAGE/pip-freeze.txt"
conda list -p "$PREFIX" --explicit > "$PACKAGE/conda-explicit.txt"
{
  echo "ComfyUI=$COMFYUI_TAG"
  echo "commit=$(git -C "$PACKAGE/ComfyUI" rev-parse HEAD)"
  echo "Python=$PYTHON_VERSION"
  echo "CUDA_wheels=$CUDA_FLAVOR"
  echo "build=$BUILD_ID"
  echo "built_at=$(date -u +%FT%TZ)"
  echo 'platform=Linux x86_64; build OS=Ubuntu 22.04; glibc>=2.35'
  echo 'Validation=CPU startup, environment relocation and dependencies; GPU inference not tested'
} > "$PACKAGE/build-info.txt"
rm -rf "$PACKAGE/ComfyUI/.git"
# 清理启动测试生成的数据，部署包不包含测试配置。
rm -rf "$PACKAGE/ComfyUI/user" "$PACKAGE/ComfyUI/temp"
find "$PACKAGE/ComfyUI" -type d -name __pycache__ -prune -exec rm -rf '{}' +
conda-pack -p "$PREFIX" -o "$PACKAGE/env.tar.gz"
# 清理原环境，后续从最终发布分卷进行真实部署测试。
rm -rf "$PREFIX"
NAME="comfyui-${COMFYUI_TAG}-linux-x86_64-${CUDA_FLAVOR}-py${PYTHON_VERSION}-build${BUILD_ID}.tar.gz"
# 每个分卷小于 GitHub Release 单文件限制，避免完整环境过大无法上传。
tar -czf - -C "$PACKAGE" . | split -b 1900M -d -a 3 - "$ROOT/dist/$NAME.part"
(cd "$ROOT/dist" && printf '%s\n' "$NAME".part[0-9][0-9][0-9] > "$NAME.parts")
cp "$PACKAGE/build-info.txt" "$ROOT/build/build-info.txt"
cp scripts/deploy.sh "$ROOT/dist/deploy.sh"
(cd "$ROOT/dist" && sha256sum "$NAME".part[0-9][0-9][0-9] "$NAME.parts" deploy.sh > SHA256SUMS)
{
  echo '自动构建的 ComfyUI Linux NVIDIA Conda 整合包。'
  echo
  cat "$ROOT/build/build-info.txt"
  echo
  echo '下载全部 .part000/.part001… 分卷、.parts 清单、deploy.sh 和 SHA256SUMS 到同一目录。'
  echo '执行 bash deploy.sh <包名.parts> <全新程序目录> <全新环境目录>，脚本会先校验再解压。'
  echo '插件另行安装；CPU 启动已测，NVIDIA GPU 推理需在服务器验证。'
} > "$ROOT/build/release-notes.md"
# 使用实际发布附件测试部署工具、分卷、校验和环境迁移。
rm -rf "$PACKAGE"
bash scripts/deploy.sh "$ROOT/dist/$NAME.parts" "$ROOT/build/deploy-test/ComfyUI" "$ROOT/build/deploy-test/env"
bash scripts/smoke-test.sh "$ROOT/build/deploy-test/env" "$ROOT/build/deploy-test/ComfyUI"
rm -rf "$ROOT/build/deploy-test"
