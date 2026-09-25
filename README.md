# comfyui-upgrade-ubuntu

Ubuntu 服务器上 ComfyUI 升级（v0.33.1 → v0.37.0）的文档与脚本。

> **状态**：升级已完成并切换到生产 `v0.37.0`（2026-09-25，见 [05-升级实录](docs/05-升级实录-2026-09-25.md)）。
> 当前生产 = `/home/linux/ComfyUI`（v0.37.0）+ env `comfyui2`；旧目录与旧 env 保留作回滚点。
> 若服务器重置回基础镜像（`ComfyUI/` v0.33.1 + env `comfyui`），按 [04-升级手册](docs/04-升级手册.md) 重建。

## 文档地图

```text
README.md
docs/
├── 01-系统架构.md              # 稳定：宿主机、目录、双环境、systemd、GPU
├── 02-ComfyUI架构.md           # 稳定：应用内部、启动加载、执行链、节点体系
├── 03-升级设计.md              # 半稳定：版本矩阵 + 迁移/切换/回滚架构
├── 04-升级手册.md              # SOP：步骤 + 判断条件 + 预期结果
├── 05-升级实录-2026-09-25.md   # 实录：某次真实执行的状态与结果
├── 06-节点与依赖.md            # 参考：节点清单、禁用、脚本、依赖快照（含三层模型）
└── 07-其他机器-comfyui-2022.md # 参考：第二台机器环境说明
assets/
├── custom_nodes.list.full      # 节点主清单（78 URL / 77 节点名）
├── comfyui2-pip-freeze.txt     # 环境快照：pip freeze
├── comfyui2-conda-list.txt     # 环境快照：conda list
├── comfyui2-custom-nodes-commits.csv
└── scripts/                    # 补节点 / 补依赖脚本
```

## 怎么读

| 目的 | 看 |
|---|---|
| 了解现状 | [01-系统架构](docs/01-系统架构.md)、[02-ComfyUI架构](docs/02-ComfyUI架构.md) |
| 了解升级怎么设计 | [03-升级设计](docs/03-升级设计.md) |
| 动手执行升级 | [04-升级手册](docs/04-升级手册.md) |
| 看真实执行过程/排错 | [05-升级实录](docs/05-升级实录-2026-09-25.md) |
| 查节点/禁用/脚本/依赖快照 | [06-节点与依赖](docs/06-节点与依赖.md) |
| 查第二台机器 | [07-其他机器-comfyui-2022](docs/07-其他机器-comfyui-2022.md) |

> 若要发给别人复用：整个仓库打包即可（`git archive`）；文档内 IP/主机名/代理为示例值，同架构可直接沿用。
