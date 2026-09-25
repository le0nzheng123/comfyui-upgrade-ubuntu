# comfyui-upgrade-ubuntu

Ubuntu 服务器上 ComfyUI 升级（v0.33.1 → v0.37.0）的架构与操作文档。

## 文档

| 文档 | 内容 |
|---|---|
| [ubuntu-系统架构.md](ubuntu-系统架构.md) | 主机、磁盘、Conda 双环境、代理、systemd、GPU、目录职责 |
| [comfyui-应用架构.md](comfyui-应用架构.md) | ComfyUI 内部结构、启动加载、执行链、节点体系、数据路径 |
| [comfyui-升级架构.md](comfyui-升级架构.md) | 双环境并行、节点/模型/工作流迁移、切换与回滚 |
| [ComfyUI-v0.37.0-升级规划.md](ComfyUI-v0.37.0-升级规划.md) | 逐步操作手册（环境搭建 → 迁移 → 验证 → 切换） |
| [comfyui-2022-环境说明.md](comfyui-2022-环境说明.md) | 第二台机器 `comfyui-2022` 环境说明 |

## 附件

- [custom_nodes.list.full](custom_nodes.list.full)：78 节点主清单
- [scripts/install_custom_nodes2.sh](scripts/install_custom_nodes2.sh)：按清单补节点
- [scripts/install_deps_missing.sh](scripts/install_deps_missing.sh)：补依赖（含 numpy 约束）
