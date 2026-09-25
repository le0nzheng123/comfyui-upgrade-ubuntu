# ComfyUI v0.37.0 升级

基线：ComfyUI 官方安装说明（Python 3.13、官方 cu130 PyTorch、官方 `requirements.txt`）。与 baseline 冲突或需降级 torch 的组件，一律放弃。

当前无 GPU：第 1–6 章现在可做，第 7 章起需挂卡。

**状态：第 2–5 章已完成，第 1、6 章起待执行。**

## 环境

| 项 | 值 |
|---|---|
| 主机 | ubuntu-37611 |
| OS | Ubuntu 22.04.5 LTS |
| CPU | 4 vCPU（AMD EPYC 7K62） |
| 内存 | 7.7 GiB + 2 GiB swap |
| 磁盘 | `/` 剩余 151 GB；模型在 `/public/comfyui/shared`（virtiofs，不复制） |
| GPU | 暂无；后续 vfio 接入 3080 / 3090 / 4080 / 4090 |
| 生产（未动） | conda `comfyui` + `/home/linux/ComfyUI`（v0.33.1，torch 2.13.0+cu130） |
| 新环境 | conda `comfyui2` + `/home/linux/ComfyUI2`（v0.37.0，torch 2.14.0+cu130） |

## 变量

```bash
export OLD_DIR=/home/linux/ComfyUI
export NEW_DIR=/home/linux/ComfyUI2
export OLD_ENV=comfyui
export NEW_ENV=comfyui2
export PROXY=http://proxy.mornai.cn:7890
export http_proxy=$PROXY
export https_proxy=$PROXY
export no_proxy=127.0.0.1,localhost
export NO_PROXY=$no_proxy
export PIP_INDEX_URL=https://pypi.org/simple
source /home/linux/anaconda3/etc/profile.d/conda.sh
```

## 执行环境

- `conda create` / 环境管理：base。
- 第 1 章 `pip freeze` / `conda list`：旧环境 `comfyui`。
- 第 2.2–7 章所有 `python` / `pip`：新环境 `comfyui2`。

> base 里不要 `pip install` / `python main.py`；新开终端要重新执行「变量」一节。

## 1. 快照

> 状态：⬜ 未执行（建议切换前补做）。

```bash
TS=$(date +%Y%m%d-%H%M%S)
BK=/home/linux/upgrade-backup/$TS
mkdir -p "$BK"

conda activate "$OLD_ENV"
pip freeze > "$BK/pip-freeze-comfyui.txt"
conda list -n "$OLD_ENV" > "$BK/conda-list-comfyui.txt" 2>&1
python -V > "$BK/python.txt" 2>&1

git -C "$OLD_DIR" rev-parse HEAD > "$BK/comfyui-rev.txt" 2>&1
git -C "$OLD_DIR" describe --tags --always > "$BK/comfyui-tag.txt" 2>&1

sudo cat /etc/systemd/system/comfyui.service > "$BK/comfyui.service"
cp /home/linux/start_comfyui.sh "$BK/"
cp /home/linux/install_dependency.sh "$BK/"
cp /home/linux/install_custom_nodes.sh "$BK/"

ls -1 "$OLD_DIR/custom_nodes" > "$BK/custom_nodes-list.txt"
echo "baseline -> $BK"
```

## 2. 基础环境

> 状态：✅ 已完成。

### 2.1 创建环境

```bash
conda deactivate 2>/dev/null || true
conda create -n "$NEW_ENV" python=3.13 pip -y
conda activate "$NEW_ENV"
python -V
```

实测：`Python 3.13.15`。

### 2.2 安装 PyTorch

```bash
python -m pip install torch torchvision torchaudio \
  --extra-index-url https://download.pytorch.org/whl/cu130
```

实测：`torch 2.14.0+cu130`、`torchvision 0.29.0+cu130`、`torchaudio 2.11.0+cu130`。
该命令不锁版本；预编译扩展必须与此 torch 版本一致。

### 2.3 校验 PyTorch

```bash
python - <<'PY'
import torch, torchvision, torchaudio
print("torch      ", torch.__version__)
print("torchvision", torchvision.__version__)
print("torchaudio ", torchaudio.__version__)
print("cuda       ", torch.version.cuda)
print("available  ", torch.cuda.is_available())
PY
```

实测：`cuda 13.0`、`available False`（无卡正常）。

### 2.4 取源码

```bash
if [ -e "$NEW_DIR" ]; then
  echo "$NEW_DIR 已存在，跳过 clone"
else
  git clone --depth 1 --branch v0.37.0 \
    https://github.com/Comfy-Org/ComfyUI.git "$NEW_DIR"
fi
cd "$NEW_DIR"
git describe --tags --always
```

实测：`v0.37.0`，commit `73c9bad4d21e7addbe1d13bc92eee0f1431b017d`。

### 2.5 安装官方依赖

```bash
cd "$NEW_DIR"
python -m pip install -r requirements.txt
python -m pip check
python -c "import torch; print(torch.__version__, torch.version.cuda)"
```

实测：`No broken requirements found.`，torch 仍为 `2.14.0+cu130`。
关键版本：frontend `1.52.7`、templates `0.11.66`、embedded-docs `0.5.12`、comfy-kitchen `0.2.35`、comfy-aimdo `0.5.5`、numpy `2.5.3`、transformers `5.17.0`（跨大版本，节点兼容需注意）。

## 3. SageAttention

> 状态：✅ 已完成。

版本 `sage-2.2.0-torch-2.14.0-cu130-py313-multism-sm80-sm86-sm89`。
构建提交 `eb615cf6cf4d221338033340ee2de1c37fbdba4a`；wheel SHA256 `4abb5690eebc91d7bc3cf8efafd9184b26abb0965f9ded838624b7ef67e026c3`。

```bash
cd /tmp
WHEEL=sageattention-2.2.0-cp313-cp313-linux_x86_64.whl
curl -fL 'https://github.com/le0nzheng123/sage-wheels-linux/releases/download/sage-2.2.0-torch-2.14.0-cu130-py313-multism-sm80-sm86-sm89/sageattention-2.2.0-cp313-cp313-linux_x86_64.whl' -o "$WHEEL"
echo "4abb5690eebc91d7bc3cf8efafd9184b26abb0965f9ded838624b7ef67e026c3  $WHEEL" | sha256sum -c -

conda activate "$NEW_ENV"
python -c "import torch; print(torch.__version__)"
python -m pip install --no-deps "./$WHEEL"
python -c "import sageattention, torch; print(sageattention.__file__, torch.__version__)"
```

实测：SHA256 校验 OK；`sageattention 2.2.0` 导入成功；torch 仍为 `2.14.0+cu130`。
注意：不要把 wheel 改名成 `sageattention.whl`，否则 pip 报 `Invalid wheel filename`。

## 4. 核心冒烟

> 状态：✅ 已完成。

终端 1：

```bash
conda activate "$NEW_ENV"
cd "$NEW_DIR"
python main.py --cpu --disable-all-custom-nodes --listen 127.0.0.1 --port 8001
```

终端 2：

```bash
curl -fsS --noproxy '*' http://127.0.0.1:8001/system_stats
curl -fsS --noproxy '*' http://127.0.0.1:8001/object_info >/dev/null && echo OBJECT_INFO_OK
```

实测：`comfyui_version 0.37.0`、`pytorch 2.14.0+cu130`、frontend `1.52.7`；`OBJECT_INFO_OK`。

## 5. Manager 冒烟

> 状态：✅ 已完成。

```bash
cd "$NEW_DIR"
python -m pip install -r manager_requirements.txt
python main.py --cpu --disable-all-custom-nodes --enable-manager --listen 127.0.0.1 --port 8001
```

终端 2 同样校验。

实测：`comfyui_manager 4.2.2`；`STATS_OK`、`OBJECT_INFO_OK`；`Using GitPython backend`、`network_mode: public`。
`matrix-nio` 未装（matrix 分享功能，可选）。

## 6. 迁移节点

> 状态：✅ 已完成。主清单 78 个节点（5 个禁用），零 `IMPORT FAILED`。

### 6.1 复制节点

```bash
rsync -a --exclude='__pycache__/' \
  "$OLD_DIR/custom_nodes/" "$NEW_DIR/custom_nodes/"
```

保留 `.git`，便于 Manager 更新。

### 6.2 迁移用户数据

```bash
mkdir -p "$NEW_DIR/user/default" "$NEW_DIR/user/__manager"
rsync -a "$OLD_DIR/user/default/" "$NEW_DIR/user/default/"
for f in config.ini channels.list; do
  [ -f "$OLD_DIR/user/__manager/$f" ] && cp "$OLD_DIR/user/__manager/$f" "$NEW_DIR/user/__manager/$f"
done
for d in my_workflows styles input login; do
  [ -d "$OLD_DIR/$d" ] && rsync -a "$OLD_DIR/$d/" "$NEW_DIR/$d/"
done
```

模型不迁移、不复制。

### 6.3 按主清单补齐节点

主清单（迁移用）已入库：`custom_nodes.list.full`（77 个去重 repo；`ComfyUI-Manager` 由 pip 提供，跳过）。
服务器放置于 `/home/linux/custom_nodes.list.full`。

```bash
# 仓库脚本：只 clone 缺失节点到 $NEW_DIR/custom_nodes（跳过已存在 / .disabled / ComfyUI-Manager）
ENV_NAME=comfyui2 DEST_DIR="$NEW_DIR" bash scripts/install_custom_nodes2.sh
```

**实测（2026-09-25）：** 33 → 78；clone 成功 46，其余 `SKIP`。补的正是主清单里旧环境没有的节点。

### 6.4 收集报错

```bash
cd "$NEW_DIR"
python main.py --cpu --enable-manager --listen 127.0.0.1 --port 8001 2>&1 | tee /tmp/comfyui2-nodes.log
```

收集 `IMPORT FAILED` / `Cannot import` / `ModuleNotFoundError` 的节点。

**实测失败清单（2026-09-25）：**

| 节点 | 缺失模块 |
|---|---|
| comfyui_controlnet_aux | `cv2` |
| comfyui_sunxAI_facetools | `cv2` |
| ComfyUI-layerdiffuse | `cv2` |
| ComfyUI-PuLID-Flux-Enhanced | `insightface` |
| comfyui-tensorops | `surrealist` |
| ComfyUI-WD14-Tagger | `onnxruntime` |
| ComfyUI-Login | `aiohttp_session` |
| ComfyUI-SUPIR | `omegaconf` |
| ComfyUI_ZenID | `cv2` |

> 另有节点在启动时自装依赖（compel、deep-translator、argostranslate、googletrans-py、pyOpenSSL 等），连带装入 notebook/jupyterlab/spacy 等，属预期，暂不清理；torch 未被改动。

**实测第二轮（补主清单 46 个节点后）：**

| 节点 | 缺失模块 |
|---|---|
| ComfyUI_LayerStyle / ComfyUI_LayerStyle_Advance | `blend_modes` |
| ComfyUI-Impact-Pack | `piexif`；另依赖 `sam2` → `hydra` |
| ComfyUI-Impact-Subpack | `dill` |
| ComfyUI-LaMA-Preprocessor | `pandas` |
| ComfyUI-Bringing-Old-Photos-Back-to-Life | `dlib`（py3.13 无轮子） |
| ComfyUI-SAM2 | `hydra`（且要求 numpy<2） |
| ComfyUI-Crystools | `deepdiff` |
| facerestore_cf | `lpips` |
| ComfyUI-Inspyrenet-Rembg | `transparent_background` |
| ComfyUI_FizzNodes | `numexpr` |
| ComfyUI-MingNodes | `litelama` |
| ComfyUI-N-Nodes | `moviepy.editor` / `model.pytorch_msssim` / `llama_cpp` |

### 6.5 补依赖

```bash
cd "$NEW_DIR"

# 一批：基础缺失
python -m pip install opencv-python "aiohttp_session[secure]" onnxruntime omegaconf surrealist

# 逐节点完整依赖
for n in comfyui_controlnet_aux comfyui_sunxAI_facetools ComfyUI-layerdiffuse \
         ComfyUI-PuLID-Flux-Enhanced comfyui-tensorops ComfyUI-WD14-Tagger \
         ComfyUI-Login ComfyUI-SUPIR ComfyUI_ZenID; do
  echo "===== $n ====="
  python -m pip install -r "custom_nodes/$n/requirements.txt"
  python -m pip check | tail -1
  python -c "import torch; print(torch.__version__)"     # 必须 2.14.0+cu130
done
```

- `mediapipe`(1.0.1)、`insightface`(2.0)、`onnxruntime`(1.30)、`pytorch-lightning`(2.6.6)、`open-clip-torch`(3.3.0) 均有 py313 轮子（已干跑确认）。
- `onnxruntime-gpu` 仅 GPU 推理需要；无卡阶段若与 `onnxruntime` 冲突，可先只装 `onnxruntime`。
- 任何依赖若要求降级 torch，放弃该节点并记入不兼容清单。
- 缺编译工具链时：`sudo apt-get install -y gcc cmake libgl1 libglib2.0-0 libsm6 libxrender1 libxext6`。

**实测（2026-09-25）：** 9 个节点全部补齐；补装 `segment-anything==1.0`；`torch 2.14.0+cu130`、`numpy 2.5.3`、`pip check` 干净，无 torch/numpy 降级。

**扩节点后补依赖（仓库脚本）：**

```bash
# 用 PIP_CONSTRAINT 锁死 numpy==2.5.3：任何节点若要求降级 numpy 会直接报错（识别不兼容），而非被静默降级
bash scripts/install_deps_missing.sh 2>&1 | tee /tmp/deps_missing.log
```

实测：全部成功，`torch/numpy/torchvision` 全程不变（`2.14.0+cu130 / 2.5.3 / 0.29.0+cu130`）。
关键点：装 `hydra-core` **同时救活 `ComfyUI-SAM2` 与 `ComfyUI-Impact-Pack`**——后者 `from sam2.sam2_image_predictor import ...` 用的是 SAM2 节点自带的 `sam2` 包，而该包 `import hydra`。

### 6.6 不兼容 / 可选禁用清单

| 组件 | 原因 | 处理 |
|---|---|---|
| `ComfyUI-nunchaku` | 需 nunchaku wheel（最高 torch 2.12），本环境 torch 2.14 | 已禁用 |
| `comfyui-mixlab-nodes` | 非必需；全局 patch aiohttp，借 Manager 联网时刷 `Use Proxy` 日志 | 已禁用 |
| `AIGODLIKE-COMFYUI-TRANSLATION` | 已停止维护；ComfyUI 官方已内置 i18n 翻译 | 已禁用 |
| `ComfyUI-Bringing-Old-Photos-Back-to-Life` | 需 `dlib==19.24.1`，py3.13 无轮子、源码编译不过 | 已禁用 |
| `ComfyUI-N-Nodes` | 启动自装 `llama_cpp`（仅支持 py3.9/3.10/3.11）；`moviepy.editor`（moviepy 2.x 已移除）；`model.pytorch_msssim` 缺失 | 已禁用 |
| `xformers` | 不在官方 baseline，且会拉低 torch | 不安装 |
| `segment_anything` | 可安装，非不兼容 | 已装 `segment-anything==1.0` |

禁用方式（ComfyUI 0.37 会跳过 `.disabled` 目录，`nodes.py:2369`）：

```bash
cd "$NEW_DIR/custom_nodes"
mv ComfyUI-nunchaku ComfyUI-nunchaku.disabled
mv comfyui-mixlab-nodes comfyui-mixlab-nodes.disabled
mv AIGODLIKE-COMFYUI-TRANSLATION AIGODLIKE-COMFYUI-TRANSLATION.disabled
mv ComfyUI-Bringing-Old-Photos-Back-to-Life ComfyUI-Bringing-Old-Photos-Back-to-Life.disabled
mv ComfyUI-N-Nodes ComfyUI-N-Nodes.disabled
```

> 其余「前端 legacy API」DEPRECATION 警告来自 `ComfyUI_smZNodes`、`ComfyUI_Custom_Nodes_AlekPet`、`ComfyUI-Easy-Use`、`ComfyUI-Custom-Scripts`、`comfyui-art-venture` 等仍在使用旧前端路径（`scripts/ui.js` 等），当前仅警告、不影响出图；是否禁用取决于各自工作流是否用到，非强制。

> 补充：日志里成片 `Use Proxy: http://...` 来自 `comfyui-mixlab-nodes/__init__.py:446`（它 patch 了 `aiohttp.ClientSession._request`，每请求打一行）；触发源是 ComfyUI-Manager 启动时一次性全量拉取 `api.comfy.org/nodes`（`network_mode=public`，30 条/页，约 180+ 页）。属一次性任务，缓存写入 `user/__manager/cache/` 后不再刷；禁用 mixlab 即不再打印。

### 6.7 工作流接入原生「工作流」侧栏

ComfyUI 原生侧栏读 `$NEW_DIR/user/default/workflows`，而迁移来的工作流在 `$NEW_DIR/my_workflows`（该目录只有 `comfyui-workspace-manager` 会读），所以原生侧栏是空的。软链接即可：

```bash
DEST="$NEW_DIR/user/default/workflows"; SRC="$NEW_DIR/my_workflows"
mkdir -p "$DEST"
# 用「相对」软链，切换 mv ComfyUI2 → ComfyUI 后依然有效
for item in "$SRC"/*; do ln -sfn "../../../my_workflows/$(basename "$item")" "$DEST/$(basename "$item")"; done
```

> 注意：**必须用相对路径**。用绝对路径（`/home/linux/ComfyUI2/...`）的话，第 8 章 `mv ComfyUI2 ComfyUI` 之后软链会全部失效。

验证（token 见启动日志 `For direct API calls, use token=...`）：

```bash
curl -H "Authorization: Bearer <token>" \
  "http://127.0.0.1:8001/api/userdata?dir=workflows&recurse=true"
```

应返回工作流列表（`advanced/...`、`flux/...`、`flux2/...`、`qwen/...`、SUPIR）。

### 6.8 依赖收尾

`transparent-background` 带入的 `rembg` 要 `pillow>=12.1.0`，而残留的 `moviepy` 要 `pillow<12.0`，二者互斥；`moviepy` 无任何活跃节点使用、也无人依赖，直接卸载：

```bash
pip install --no-cache-dir -U "pillow>=12.1.0"
pip uninstall -y moviepy
pip check        # 应无输出
```

### 6.9 全节点冒烟

```bash
cd "$NEW_DIR"
python main.py --enable-manager --listen 127.0.0.1 --port 8001 2>&1 | tee /tmp/comfyui2-run.log
```

目标节点全部 import 成功、日志无 `IMPORT FAILED`。

**实测（2026-09-25）：** 78 个节点（5 个禁用），`Starting server` / `To see the GUI` 正常，`grep IMPORT FAILED` 无输出；服务在 RTX 3090 上启动。
`curl /system_stats` 返回 `401` 来自 `ComfyUI-Login`（已配 `login/PASSWORD`，未登录属正常），非服务故障。

## 7. GPU 验证

> 状态：🔄 驱动/torch/SageAttention 已验证；真实工作流待跑。

```bash
nvidia-smi
python -c 'import torch; print(torch.__version__, torch.version.cuda, torch.cuda.is_available(), torch.cuda.get_device_name(0))'
```

`torch.cuda.is_available()` 必须为 `True`。
30 系 = sm_86、40 系 = sm_89，`multi-SM` wheel 已覆盖。
若保留 Secure Boot，580 DKMS 需 MOK 签名后驱动才会加载。
逐卡：`CUDA_VISIBLE_DEVICES=<n> python main.py ...`
跑通基础文生图 + 白名单工作流，并确认 SageAttention 生效后才切换。

**实测（2026-09-25）：**
- GPU：`NVIDIA GeForce RTX 3090`，驱动 `580.173.02`，24576 MiB，compute cap `8.6`。
- 服务日志：`Device: cuda:0 NVIDIA GeForce RTX 3090 : cudaMallocAsync`、`Using async weight offloading with 2 streams`、`Using pytorch attention`，`Total VRAM 24124 MB`。
- 独立进程：`torch 2.14.0+cu130`、`cuda 13.0`、`available True`；fp16 matmul OK。
- SageAttention：导入 OK，`sageattn(q,q,q)` 在 3090 上实算 OK（fp16）。

> 模型已灌软链到 `$NEW_DIR/models`（复用 `create_models_symlinks.sh` 逻辑，250 条，指向 `/public/comfyui/shared/models`），重启后可见；切换后由 systemd 自动重灌。剩余：跑通真实工作流。
>
> 灌软链命令（只新增，不动源文件）：
>
> ```bash
> SOURCE=/public/comfyui/shared/models; TARGET="$NEW_DIR/models"; mkdir -p "$TARGET"
> find "$SOURCE" -mindepth 1 | while read -r item; do
>   rel="${item#$SOURCE/}"
>   if [ -f "$item" ]; then
>     if [ ! -e "$TARGET/$rel" ]; then mkdir -p "$(dirname "$TARGET/$rel")"; ln -s "$item" "$TARGET/$rel"; fi
>   elif [ -d "$item" ]; then [ ! -d "$TARGET/$rel" ] && mkdir -p "$TARGET/$rel"; fi
> done
> ```

## 8. 切换

> 状态：⬜ 待执行。

```bash
sudo systemctl stop comfyui
TS=$(date +%Y%m%d-%H%M%S)

mv "$OLD_DIR" "/home/linux/ComfyUI-v0.33.1-$TS"
mv "$NEW_DIR" "$OLD_DIR"
cp /home/linux/start_comfyui.sh "/home/linux/start_comfyui-v0.33.1-$TS.sh"
sed -i 's/^conda activate comfyui$/conda activate comfyui2/' /home/linux/start_comfyui.sh
grep '^conda activate' /home/linux/start_comfyui.sh

sudo systemctl start comfyui
sudo systemctl status comfyui --no-pager
```

验证：

```bash
curl -fsS --noproxy '*' http://127.0.0.1:8000/system_stats
git -C /home/linux/ComfyUI describe --tags --always
```

切换后 systemd 的 `ExecStartPre` 会自动往 `ComfyUI/models` 灌软链（源 `/public/comfyui/shared/models`），不修改源文件。

## 9. 回滚

```bash
sudo systemctl stop comfyui
TS=$(date +%Y%m%d-%H%M%S)

mv /home/linux/ComfyUI "/home/linux/ComfyUI-v0.37.0-failed-$TS"
mv "/home/linux/ComfyUI-v0.33.1-<切换时的TS>" /home/linux/ComfyUI
cp "/home/linux/start_comfyui-v0.33.1-<切换时的TS>.sh" /home/linux/start_comfyui.sh

sudo systemctl start comfyui
```

旧 conda 环境 `comfyui` 全程不动。

## 10. 验收

| 项 | 状态 | 标准 |
|---|---|---|
| 基础环境 | ✅ | `pip check` 干净，torch `+cu130`，v0.37.0 |
| SageAttention | ✅ | import 成功，torch 未被改动 |
| 核心冒烟 | ✅ | `/system_stats`、`/object_info` 正常 |
| Manager | ✅ | 能启动 |
| 节点迁移 | ✅ | 主清单 78 个节点；5 个禁用；零 `IMPORT FAILED`；原生「工作流」侧栏可见 |
| GPU | 🔄 | 3090 驱动/torch/SageAttention 通过；真实工作流待跑 |
| 切换 | ⬜ | systemd 正常，8000 端口，`git describe` = v0.37.0 |

## 11. 注意事项

1. 官方安装不锁版本（当前 `torch 2.14.0+cu130`）；预编译扩展必须同 torch 版本，升级 torch 后需同步重编。
2. 节点依赖常带 `numpy<2`、旧 `torch`、`xformers`、旧 `transformers` 等约束；每批装完复查 torch 仍为 `2.14.0+cu130` 并跑 `pip check`，被降级就回退并放弃该节点。
3. `transformers` 实测为 `5.17.0`（旧环境 `4.53.3`）；Joy_caption、SUPIR 等敏感节点可能需单独 pin。
4. 未接卡前必须带 `--cpu`，否则 `RuntimeError: No CUDA GPUs are available`。
5. 模型不迁移；切换后由 systemd 自动灌软链，切换前如需读模型用 `extra_model_paths.yaml` 指向 `/public/comfyui/shared/models`。
6. `login/` 目录要迁移（已含在 6.2）。
7. `custom_nodes` 不要排除 `.git`（已含在 6.1）。
8. v0.33.1 → v0.37.0 工作流 schema 可能有变，必须用真实生产工作流回归。
9. systemd `Restart=on-failure`，新版崩溃会被反复拉起，先 `sudo systemctl stop comfyui` 再排查。
10. 回滚前提：旧目录只改名不删除、旧 env `comfyui` 不动。
11. 挂卡时确认 Secure Boot / MOK 与 580 DKMS 签名；vfio 绑定与 IOMMU 分组；多卡不同显存逐卡 `CUDA_VISIBLE_DEVICES` 验证。
12. 本地 `curl` 会走代理导致 502，用 `--noproxy '*'`。
13. 新环境装完把 `pip freeze` 存入备份目录。
14. `ComfyUI-Login` 兼容但需在 `ComfyUI/login/PASSWORD` 配置密码，否则所有接口返回 `401`；CPU 冒烟可临时改名 `.disabled`，切换前再决定配密码或保持禁用。
15. 节点主清单与脚本已入库：`custom_nodes.list.full`、`scripts/install_custom_nodes2.sh`、`scripts/install_deps_missing.sh`；服务器上把清单放到 `/home/linux/custom_nodes.list.full` 再执行脚本。
16. 工作流接入原生侧栏**必须用相对软链**（见 6.7），否则切换 `mv ComfyUI2 ComfyUI` 后失效。
17. `pillow` 需 `>=12.1.0`（`rembg`/`transparent-background` 要求）；无用的 `moviepy` 要卸载，否则 `pip check` 冲突（见 6.8）。
18. `ComfyUI-Impact-Pack` 依赖 `ComfyUI-SAM2` 自带的 `sam2` 包，后者需 `hydra-core`；**禁用 SAM2 会连带 Impact-Pack 失效**，二者要一起保留。
