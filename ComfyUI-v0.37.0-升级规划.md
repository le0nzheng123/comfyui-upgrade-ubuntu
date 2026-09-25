# ComfyUI v0.33.1 → v0.37.0 升级 Runbook

基线：ComfyUI 官方安装说明（Python 3.13、官方 cu130 PyTorch 命令、官方 `requirements.txt`）。
凡与官方 baseline 冲突、或必须降级 torch 才能安装的组件，一律标记为「不兼容」并放弃。

当前机器尚未接 GPU，因此分阶段执行：**Phase A–E 现在即可完成，Phase F 起等挂卡后执行。**

执行顺序总览：

| 阶段 | 内容 | 现在可做 |
|---|---|---|
| 0 | 基线快照 | ✅ |
| A | 基础环境（env + torch + 官方依赖） | ✅ |
| B | SageAttention | ✅ |
| C | 核心 & Manager CPU 冒烟 | ✅ |
| D | 自定义节点迁移 | ✅ |
| E | 全节点 CPU 冒烟 | ✅ |
| F | GPU 验证 | 需挂卡 |
| G | 正式切换 | 需挂卡 |
| H | 回滚 | 备用 |

---

## 运行环境（当前实测）

| 项 | 值 |
|---|---|
| 主机 | ubuntu-37611 |
| OS | Ubuntu 22.04.5 LTS |
| CPU | 4 vCPU（AMD EPYC 7K62） |
| 内存 | 7.7 GiB + 2 GiB swap |
| 磁盘 | `/` 剩余 151 GB；模型位于 `/public/comfyui/shared`（virtiofs，不复制） |
| GPU | 暂无；后续 vfio passthrough 接入 3080 / 3090 / 4080 / 4090 |
| 现有生产 | conda `comfyui` + `/home/linux/ComfyUI`（v0.33.1，torch 2.13.0+cu130） |
| 目标新环境 | conda `comfyui2` + `/home/linux/ComfyUI2`（v0.37.0，实测 torch 2.14.0+cu130） |

---

## 0. 固定变量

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

---

## 1. Phase 0 — 基线快照（只读，不改动生产）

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

---

## 2. Phase A — 建立 comfyui2 基础环境

### A1. 创建环境

```bash
conda deactivate 2>/dev/null || true
conda create -n "$NEW_ENV" python=3.13 pip -y
conda activate "$NEW_ENV"
python -V          # 期望 Python 3.13.x
```

### A2. 安装官方 CUDA 13.0 PyTorch

官方命令（ComfyUI README / NVIDIA）。`PIP_INDEX_URL` 已在 §0 设为 `https://pypi.org/simple`，所有 pip 一律走官方源，不使用 USTC 镜像：

```bash
python -m pip install torch torchvision torchaudio \
  --extra-index-url https://download.pytorch.org/whl/cu130
```

> 该命令**不锁版本**，会安装当前 cu130 最新版（实测为 `torch 2.14.0+cu130`）。
> 任何预编译 CUDA 扩展必须与本环境的 torch 版本严格一致（见 Phase B）。

### A3. 校验 PyTorch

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

- 期望（本次实测）：`torch 2.14.0+cu130`、`torchvision 0.29.0+cu130`、`torchaudio 2.11.0+cu130`、`cuda 13.0`、`available False`（当前无卡，正常）。
- 记录实际 torch 版本，后续预编译扩展按此版本选择。

### A4. 取 v0.37.0 源码

```bash
if [ -e "$NEW_DIR" ]; then
  echo "$NEW_DIR 已存在，跳过 clone"
else
  git clone --depth 1 --branch v0.37.0 \
    https://github.com/Comfy-Org/ComfyUI.git "$NEW_DIR"
fi
cd "$NEW_DIR"
git describe --tags --always        # 期望 v0.37.0
```

### A5. 安装官方依赖（Gate A）

```bash
cd "$NEW_DIR"
python -m pip install -r requirements.txt
python -m pip check
python -c "import torch; print(torch.__version__, torch.version.cuda)"   # 必须仍是 +cu130
```

- **Gate A：`pip check` 无 broken，且 `torch` 仍为 `+cu130`，否则到此为止。**

---

## 3. Phase B — 安装 SageAttention（Gate B）

已发布的对齐版本 `sage-2.2.0-torch-2.14.0-cu130-py313-multism-sm80-sm86-sm89`（SM 80/86/89 覆盖 30/40 系）。

- 构建提交：`eb615cf6cf4d221338033340ee2de1c37fbdba4a`
- wheel SHA256：`4abb5690eebc91d7bc3cf8efafd9184b26abb0965f9ded838624b7ef67e026c3`

> release 可能被重建，务必用**固定摘要**校验，不要只依赖 release 自带的 `SHA256SUMS`；如 release 重建，需同步更新本节摘要。

```bash
cd /tmp
WHEEL=sageattention-2.2.0-cp313-cp313-linux_x86_64.whl
curl -fL 'https://github.com/le0nzheng123/sage-wheels-linux/releases/download/sage-2.2.0-torch-2.14.0-cu130-py313-multism-sm80-sm86-sm89/sageattention-2.2.0-cp313-cp313-linux_x86_64.whl' -o "$WHEEL"

echo "4abb5690eebc91d7bc3cf8efafd9184b26abb0965f9ded838624b7ef67e026c3  $WHEEL" | sha256sum -c -

conda activate "$NEW_ENV"
python -c "import torch; print(torch.__version__)"       # 必须 2.14.0+cu130
python -m pip install --no-deps "./$WHEEL"
python -c "import sageattention, torch; print(sageattention.__file__, torch.__version__)"
```

> pip 要求 wheel 文件名符合规范（含版本/Python 标签），**不要把 wheel 重命名为 `sageattention.whl`**，否则报 `Invalid wheel filename (wrong number of parts)`。

- **Gate B：`import sageattention` 成功，且 `torch.__version__` 仍为 `2.14.0+cu130`。**
- 用 `--no-deps` 安装，避免它顺带改动 torch。

---

## 4. Phase C — 核心 & Manager CPU 冒烟

### C1. 核心冒烟（Gate C）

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

通过后终端 1 `Ctrl+C`。**Gate C：两条 curl 都正常。**

### C2. Manager 冒烟（Gate D）

```bash
cd "$NEW_DIR"
python -m pip install -r manager_requirements.txt
python main.py --cpu --disable-all-custom-nodes --enable-manager --listen 127.0.0.1 --port 8001
```

终端 2 用同样的 `--noproxy '*'` 方式 `curl` 校验，通过后 `Ctrl+C`。

> Phase C 结束。此时基础环境已可用，**仍不要**碰 `$OLD_DIR`、**不要**动 systemd。

---

## 5. Phase D — 自定义节点迁移（逐个，按日志补依赖）

### D1. 复制节点代码（先不装依赖）

```bash
rsync -a --exclude='__pycache__/' \
  "$OLD_DIR/custom_nodes/" "$NEW_DIR/custom_nodes/"
```

> 保留 `.git`，便于 ComfyUI-Manager 更新节点。

### D2. 迁移用户数据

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

> 模型本阶段**不迁移、不复制**。

### D3. 启动，收集真实报错

```bash
cd "$NEW_DIR"
python main.py --cpu --enable-manager --listen 127.0.0.1 --port 8001 2>&1 | tee /tmp/comfyui2-nodes.log
```

`Ctrl+C` 后，从 `/tmp/comfyui2-nodes.log` 收集 `Cannot import` / `IMPORT FAILED` / `ModuleNotFoundError` 的节点。

### D4. 只给失败节点装依赖（一批一复查）

```bash
cd "$NEW_DIR/custom_nodes/<失败节点目录>"
python -m pip install -r requirements.txt
python -m pip check
python -c "import torch; print(torch.__version__)"     # 一旦不是 2.14.0+cu130，立即回退该批
```

> 规则：任何依赖若要求降级 torch，直接放弃该节点，并记入不兼容清单。
>
> 若某节点需要编译扩展却缺少工具链，按报错补装 apt 包（一次装齐）：
> `sudo apt-get install -y gcc cmake libgl1 libglib2.0-0 libsm6 libxrender1 libxext6`

### D5. 不兼容清单

| 组件 | 原因 | 处理 |
|---|---|---|
| `ComfyUI-nunchaku` / nunchaku | 官方 wheel 最高支持 torch 2.12，本环境为 torch 2.14.0+cu130 | 放弃 |
| `xformers` | 不在官方 baseline，且会拉低 torch 版本 | 不安装 |
| 其它 | 装不上或需降 torch | 逐条记录 |

建议在仓库维护 `INCOMPATIBLE.md`，作为后续升级参考。

### D6. 全节点冒烟（Gate E）

```bash
cd "$NEW_DIR"
python main.py --cpu --enable-manager --listen 127.0.0.1 --port 8001
```

- **Gate E：目标节点全部成功 import，日志无 `IMPORT FAILED`；`/object_info` 正常。**

---

## 6. Phase F — GPU 验证（挂卡后，Gate F）

```bash
nvidia-smi
python -c 'import torch; print(torch.__version__, torch.version.cuda, torch.cuda.is_available(), torch.cuda.get_device_name(0))'
```

- `torch.cuda.is_available()` 必须为 `True`。
- 30 系 = sm_86、40 系 = sm_89，`multi-SM` wheel 已覆盖，无需重编。
- 若保留 Secure Boot，580 DKMS 模块需 MOK 签名后驱动才会加载。
- 逐卡验证：`CUDA_VISIBLE_DEVICES=<n> python main.py ...`
- 跑通基础文生图 + 白名单节点工作流，并在日志确认 SageAttention 生效。
- **Gate F：基础工作流 + 白名单工作流 + SageAttention 均通过，才允许切换。**

---

## 7. Phase G — 正式切换（systemd，非破坏，Gate G）

```bash
sudo systemctl stop comfyui
TS=$(date +%Y%m%d-%H%M%S)

mv "$OLD_DIR" "/home/linux/ComfyUI-v0.33.1-$TS"
mv "$NEW_DIR" "$OLD_DIR"
cp /home/linux/start_comfyui.sh "/home/linux/start_comfyui-v0.33.1-$TS.sh"
sed -i 's/^conda activate comfyui$/conda activate comfyui2/' /home/linux/start_comfyui.sh
grep '^conda activate' /home/linux/start_comfyui.sh      # 期望 comfyui2

sudo systemctl start comfyui
sudo systemctl status comfyui --no-pager
```

验证：

```bash
curl -fsS --noproxy '*' http://127.0.0.1:8000/system_stats
git -C /home/linux/ComfyUI describe --tags --always      # 期望 v0.37.0
```

- **Gate G：systemd 正常运行、8000 端口服务、`git describe` = v0.37.0。**
- 切换后 systemd 的 `ExecStartPre` 会沿用现有机制，自动往 `ComfyUI/models` 灌软链（源为 `/public/comfyui/shared/models`），不修改源文件。

---

## 8. Phase H — 回滚

```bash
sudo systemctl stop comfyui
TS=$(date +%Y%m%d-%H%M%S)

mv /home/linux/ComfyUI "/home/linux/ComfyUI-v0.37.0-failed-$TS"
mv "/home/linux/ComfyUI-v0.33.1-<切换时的TS>" /home/linux/ComfyUI
cp "/home/linux/start_comfyui-v0.33.1-<切换时的TS>.sh" /home/linux/start_comfyui.sh

sudo systemctl start comfyui
```

旧 conda 环境 `comfyui` 全程不动，回滚不受影响。

---

## 9. 验收门禁

| Gate | 阶段 | 通过标准 |
|---|---|---|
| A | Phase A | `pip check` 干净，`torch` = `+cu130`，ComfyUI = v0.37.0 |
| B | Phase B | `import sageattention` 成功，torch 未被改动 |
| C | Phase C1 | `--cpu --disable-all-custom-nodes` 能启，`/system_stats`、`/object_info` 正常 |
| D | Phase C2 | Manager 能启 |
| E | Phase D | 目标节点全部 import 成功，无 `IMPORT FAILED` |
| F | Phase F | `nvidia-smi` 正常，`cuda.is_available()==True`，逐卡 + 工作流 + SageAttention 通过 |
| G | Phase G | systemd 正常，8000 端口服务，`git describe` = v0.37.0 |

---

## 10. 注意事项（易踩坑）

1. **官方安装不锁版本**：新环境实测为 `torch 2.14.0+cu130`。任何预编译 CUDA 扩展必须用**同一 torch 版本**编译，否则 import 报错或崩溃；升级 torch 后需同步重编（SageAttention 已同步到 2.14.0）。
2. **节点依赖会互相打架**：节点 `requirements.txt` 常带 `numpy<2`、`torch==旧版`、`xformers`、旧 `transformers` 等约束。每装完一批都要复查 `torch` 仍为 `2.14.0+cu130` 并跑 `pip check`；一旦被降级，回退该批并放弃该节点；若 torch 被换掉，Phase B 的 SageAttention 也要重装。
3. **`transformers` 版本**：旧环境锁 `4.53.3`，官方只要求 `>=4.50.3`。Joy_caption、SUPIR 等节点对版本敏感，装最新可能报错，按需单独 pin。
4. **未接卡前必须带 `--cpu`**：无 GPU 直接启动会 `RuntimeError: No CUDA GPUs are available`（现有生产服务正是因此失败）。
5. **模型不迁移**：本阶段不复制/软链模型；切换后由 systemd 的 `ExecStartPre` 自动灌软链。切换前如需读模型，用 `extra_model_paths.yaml` 指向 `/public/comfyui/shared/models`。
6. **`login/` 目录要迁移**：否则 `ComfyUI-Login` 节点行为与生产不一致（已含在 D2）。
7. **`custom_nodes` 不要排除 `.git`**：否则 ComfyUI-Manager 无法更新这些节点（已含在 D1）。
8. **工作流 JSON 兼容性**：v0.33.1 → v0.37.0 节点 schema 可能有变，必须用真实生产工作流回归，不能只看能否启动。
9. **systemd 细节**：`comfyui.service` 以 root 运行、`Restart=on-failure`。新版崩溃会被反复拉起，先 `sudo systemctl stop comfyui` 再排查。
10. **回滚前提**：旧目录只改名不删除、旧 env `comfyui` 不动，否则无法回滚。
11. **挂卡时**：确认 Secure Boot / MOK 与 580 DKMS 签名；vfio 直通需绑定 `vfio-pci` 并注意 IOMMU 分组；多卡不同显存混插时逐卡 `CUDA_VISIBLE_DEVICES` 验证。
12. **留档**：新环境装完把 `pip freeze` 存入备份目录，便于复现与回滚。
13. **本地 curl 会走代理**：§0 的 `http_proxy` 同样作用于 `curl`，访问 `127.0.0.1` 会被发到代理并返回 502。已设 `no_proxy=127.0.0.1,localhost`，本地健康检查建议再加 `--noproxy '*'`。
