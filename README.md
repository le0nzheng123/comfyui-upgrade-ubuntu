# comfyui-upgrade-ubuntu

Ubuntu 服务器上 ComfyUI 升级（v0.33.1 → v0.37.0）的架构与操作文档。

> **状态**：升级进行中（第 6 章完成，切换待执行）。
> `ComfyUI2/`、env `comfyui2`、主清单与脚本是**升级产物**，不在服务器基础镜像里；基础镜像只有 `ComfyUI/`(v0.33.1) + env `comfyui`，重置后按[升级手册](docs/手册/升级-v0.37.0.md)重建。

## 文档地图

```text
docs/
├── 架构/                      # 稳定：描述"是什么"，不含操作命令
│   ├── 01-系统.md             # 宿主机、目录、双环境、systemd、GPU
│   ├── 02-ComfyUI.md          # 应用内部、启动加载、执行链、节点体系
│   └── 03-升级.md             # 旧→新差异矩阵 + 迁移/切换/回滚拓扑
├── 手册/                      # 会变：命令 + 实测结果
│   └── 升级-v0.37.0.md        # 逐步操作手册（环境→迁移→验证→切换）
├── 附录/                      # 数据/清单
│   ├── 节点与脚本.md          # 节点数、禁用清单、脚本用法
│   ├── 环境快照-comfyui2.md   # pip freeze / 节点提交（复现用）
│   └── comfyui-2022.md        # 第二台机器环境说明
└── assets/
    ├── custom_nodes.list.full # 节点主清单（78 URL / 77 节点名）
    ├── comfyui2-*.txt|csv     # comfyui2 环境快照
    └── scripts/*.sh           # 补节点 / 补依赖脚本
```

## 阅读顺序

1. **想了解现状** → [01-系统](docs/架构/01-系统.md)、[02-ComfyUI](docs/架构/02-ComfyUI.md)
2. **想了解升级怎么设计** → [03-升级](docs/架构/03-升级.md)
3. **要动手执行** → [升级手册](docs/手册/升级-v0.37.0.md)
4. **查节点/脚本、环境快照、第二台机器** → [节点与脚本](docs/附录/节点与脚本.md)、[环境快照-comfyui2](docs/附录/环境快照-comfyui2.md)、[comfyui-2022](docs/附录/comfyui-2022.md)
