#!/usr/bin/env bash
set -euo pipefail
if [[ $# -ne 3 ]]; then
  echo "用法：bash $0 <下载的包名.parts> <全新程序绝对目录> <全新环境绝对目录>" >&2
  exit 2
fi
MANIFEST=$(realpath "$1")
TARGET=$2
ENV_TARGET=$3
[[ $(uname -s) == Linux && $(uname -m) == x86_64 ]] || { echo '仅支持 Linux x86_64' >&2; exit 1; }
[[ "$TARGET" == /* && "$TARGET" != *[[:space:]:]* && "$ENV_TARGET" == /* && "$ENV_TARGET" != *[[:space:]:]* ]] || { echo '安装目录必须为绝对路径，不能含空格或冒号' >&2; exit 1; }
LIBC=$(getconf GNU_LIBC_VERSION | awk '{print $2}')
[[ $(printf '%s\n' 2.35 "$LIBC" | sort -V | head -n 1) == 2.35 ]] || { echo '需要 glibc >= 2.35（推荐 Ubuntu 22.04/24.04）' >&2; exit 1; }
[[ -f "$MANIFEST" && ! -e "$TARGET" && ! -e "$ENV_TARGET" ]] || { echo '清单不存在或安装目录已存在；请使用新目录' >&2; exit 1; }
SOURCE=$(dirname "$MANIFEST")
PARTS=()
while IFS= read -r part || [[ -n "$part" ]]; do
  [[ "$part" =~ ^comfyui-[A-Za-z0-9._-]+\.tar\.gz\.part[0-9]{3}$ ]] || { echo "无效分卷名：$part" >&2; exit 1; }
  [[ -f "$SOURCE/$part" ]] || { echo "缺少分卷：$part" >&2; exit 1; }
  PARTS+=("$SOURCE/$part")
done < "$MANIFEST"
[[ ${#PARTS[@]} -gt 0 ]] || { echo '分卷清单为空' >&2; exit 1; }
# 在解压之前验证同一发布目录的全部文件。
(cd "$SOURCE" && sha256sum -c SHA256SUMS)
# 先拒绝重叠路径，防止程序与环境互相覆盖。
TARGET=$(realpath -m "$TARGET")
ENV_TARGET=$(realpath -m "$ENV_TARGET")
case "$TARGET/" in "$ENV_TARGET/"*) echo '程序和环境目录不能重叠' >&2; exit 1;; esac
case "$ENV_TARGET/" in "$TARGET/"*) echo '程序和环境目录不能重叠' >&2; exit 1;; esac
[[ ! -e "$TARGET" && ! -e "$ENV_TARGET" ]] || { echo '目标目录已存在' >&2; exit 1; }
mkdir -p "$(dirname "$TARGET")" "$(dirname "$ENV_TARGET")"
STAGING=$(mktemp -d "$(dirname "$TARGET")/.comfyui-deploy.XXXXXX")
trap 'rm -rf "$STAGING"' EXIT
cat "${PARTS[@]}" | tar --no-same-owner -xz -C "$STAGING"
[[ -f "$STAGING/ComfyUI/main.py" && -f "$STAGING/env.tar.gz" ]] || { echo '包结构不正确' >&2; exit 1; }
mv "$STAGING/ComfyUI" "$TARGET"
cp "$STAGING/build-info.txt" "$STAGING/pip-freeze.txt" "$STAGING/conda-explicit.txt" "$TARGET/"
mkdir "$ENV_TARGET"
tar --no-same-owner -xzf "$STAGING/env.tar.gz" -C "$ENV_TARGET"
# 在最终路径修复环境，之后不要移动环境目录。
set +u
# shellcheck source=/dev/null
source "$ENV_TARGET/bin/activate"
set -u
"$ENV_TARGET/bin/python" "$ENV_TARGET/bin/conda-unpack"
"$ENV_TARGET/bin/python" -m pip check
"$ENV_TARGET/bin/python" -c 'import torch, torchvision, torchaudio; print("torch:", torch.__version__); print("GPU available:", torch.cuda.is_available())'
printf '\n程序已部署：%s\n环境已部署：%s\n' "$TARGET" "$ENV_TARGET"
echo '继续使用服务器现有的插件安装脚本和启动脚本，请确认其中路径与上述目录一致。'
echo '模型、用户数据、插件及 GPU 工作流需要在服务器自行验证。'
