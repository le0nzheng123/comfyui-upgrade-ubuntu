# 附录 · comfyui2 环境快照

> 重置前抓取的精确依赖与节点提交，用于**按版本复现**（默认脚本只 clone 最新，会漂移）。
> 抓取时间：2026-09-25

## 1. 文件

```text
docs/assets/
├── comfyui2-pip-freeze.txt            # pip freeze（363 条）
├── comfyui2-conda-list.txt            # conda list -n comfyui2
└── comfyui2-custom-nodes-commits.csv  # 节点提交（78 行：name,tag,commit）
```

## 2. 关键版本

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

> PyTorch 走官方 cu130 源，不在 PyPI；复现时先按手册 2.2 装 torch，其余再按 freeze 锁版本。

> ⚠️ 快照抓取时 **`moviepy==2.2.1` 尚未卸载**，因此 `pip check` 有 1 条 `moviepy requires pillow<12.0` 冲突——即手册 6.8 **未执行**。执行 6.8 后此文件会不再含 moviepy。

## 3. 节点提交

`comfyui2-custom-nodes-commits.csv` 格式 `名称,tag,commit`，**含 `.disabled` 目录**。

- `Crystools-MonitorOnly`：无 git（旧环境继承，见手册 6.3）
- `__pycache__`：非节点，忽略

## 4. 复现要点

- **依赖**：装完 torch 后，`pip install -r docs/assets/comfyui2-pip-freeze.txt` 可锁到记录版本；
  `sageattention` 那行指向 `file:///tmp/sageattention-2.2.0-cp313-cp313-linux_x86_64.whl`，需先按手册第 3 章下载该 wheel 到 `/tmp`（或用第 3 章的 `pip install --no-deps` 方式）。
- **节点**：不要只 `git clone` 最新，按 commit 检出以复现：
  ```bash
  # url 见 docs/assets/custom_nodes.list.full，commit 见 CSV
  git clone <url> <name> && git -C <name> checkout <commit>
  ```
  日常升级可直接跑 `install_custom_nodes2.sh`（clone 最新，允许漂移）。
