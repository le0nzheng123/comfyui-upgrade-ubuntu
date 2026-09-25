# 附录 · comfyui2 环境快照

> 抓取自某次升级完成后的 `comfyui2` 环境。**主要用途是审计与版本对比，不是安装入口。**
> 抓取时间：2026-09-25

## 1. 依赖资料分三层

不要把 `pip freeze` 直接当安装清单 —— 它可能内含互相冲突的固定版本，也可能漏列传递依赖。

```text
第 1 层  官方基础依赖   ComfyUI requirements.txt + manager_requirements.txt
第 2 层  节点兼容依赖   经本次验证的补充 requirements/constraints（排除项、版本上限）
第 3 层  最终环境快照   pip freeze / conda list —— 仅审计、对比、故障还原参考
```

重建顺序：**先装第 1、2 层 → `pip check` + 启动测试 → 再生成新的 freeze**。不要跳过前两层直接从旧 freeze 装。

## 2. 文件

```text
docs/assets/
├── comfyui2-pip-freeze.txt            # 第 3 层：pip freeze（363 条）
├── comfyui2-conda-list.txt            # 第 3 层：conda list -n comfyui2
└── comfyui2-custom-nodes-commits.csv  # 节点提交（name,tag,commit）
```

## 3. 关键版本（第 3 层实测）

| 包 | 版本 |
|---|---|
| torch | `2.14.0+cu130` |
| torchvision | `0.29.0+cu130` |
| torchaudio | `2.11.0+cu130` |
| numpy | `2.5.3` |
| transformers | `5.17.0` |
| pillow | `12.3.0` |
| comfyui-manager | `4.2.2` |
| sageattention | `2.2.0`（freeze 记为 `file:///tmp/...whl`，sha256 `4abb…26c3`） |

> PyTorch 走官方 cu130 源，不在 PyPI；重建时先按手册 2.2 装 torch，其余再按约束补。

## 4. 快照已知问题（重建时会踩）

| 问题 | 现象 | 处理 |
|---|---|---|
| `moviepy` × `pillow` 冲突 | `moviepy 2.2.1` 要 `pillow<12.0`，而 `rembg`/`transparent-background` 要 `>=12.1.0`，完整安装会 `ResolutionImpossible` | 第 2 层直接排除 `moviepy`（无活跃节点依赖），保留 `pillow>=12.1.0`（手册 6.8） |
| 漏列传递依赖 | 用 `--no-deps` 按 freeze 装后，`pip check` 报 `importlib-metadata ... requires zipp, which is not installed` | 补 `pip install zipp`，再 `pip check` |
| 全量回溯慢 | 对 362 个固定包直接 `pip install -r freeze` 会长时间回溯 | 仅作审计；需要锁版本时用 `--no-deps` 快装 + `pip check` 校验 |

> 快照抓取时 `moviepy==2.2.1` 仍在（即手册 6.8 当时未执行）；执行 6.8 后环境不再含 moviepy，`pip check` 干净。freeze 文件保留原始抓取内容用于审计。

### 4.1 按 freeze 复现的实测流程（应急/审计；正式重建仍用第 1 层）

实录里实际走通、并暴露上述问题的步骤：

```bash
# 1) 排除 moviepy（与 pillow 冲突、无活跃节点依赖）
awk '$0 !~ /^moviepy==/' comfyui2-pip-freeze.txt > comfyui2-pip-freeze-clean.txt

# 2) 按固定版本快装：--no-deps 避免对 362 个包的全量回溯（传递依赖已在 freeze 内）
python -m pip install --no-cache-dir --prefer-binary --no-deps \
  -r comfyui2-pip-freeze-clean.txt \
  --extra-index-url https://download.pytorch.org/whl/cu130

# 3) pip check 校验完整性：实测发现漏列 zipp
python -m pip install zipp
python -m pip uninstall -y moviepy
python -m pip check          # 预期：No broken requirements found.
```

实测复核版本：`torch 2.14.0+cu130`、`numpy 2.5.3`、`torchvision 0.29.0+cu130`、`pillow 12.3.0`。

## 5. 节点提交

`comfyui2-custom-nodes-commits.csv` 格式 `名称,tag,commit`，**含 `.disabled` 目录**。

- `Crystools-MonitorOnly`：无 git（旧环境继承，见手册 6.3）
- `__pycache__`：非节点，忽略

## 6. 重建要点

- **依赖**：按第 1 层（官方 `requirements.txt` + `manager_requirements.txt`）→ 第 2 层（`install_deps_missing.sh` 与约束）→ `pip check`；不要直接 `pip install -r comfyui2-pip-freeze.txt`。
  `sageattention` 需先按手册第 3 章下载对应 wheel（freeze 里那行指向 `/tmp/...whl`），用 `pip install --no-deps` 装。
- **节点**：要**按版本复现**就用 commit 检出，而不是 clone 最新：
  ```bash
  # url 见 docs/assets/custom_nodes.list.full，commit 见 CSV
  git clone <url> <name> && git -C <name> checkout <commit>
  ```
  日常升级直接跑 `install_custom_nodes2.sh`（clone 最新，允许漂移）。
