# ComfyUI Linux NVIDIA 整合包

按需手动为 **Linux x86_64 + NVIDIA GPU** 构建独立 Conda 版 ComfyUI 整合包，默认跟随 ComfyUI 官方最新正式 Windows NVIDIA 发布版（不额外锁定 `comfyui_manager` 等依赖版本）。

## 整合包内容与边界

- **包含**：
  - 独立可迁移 Conda 环境（Python、NVIDIA CUDA 版 PyTorch、ComfyUI 依赖）。
  - 指定官方 tag 的 ComfyUI 源码。
  - 官方 `manager_requirements.txt` 指定的 ComfyUI-Manager 及其依赖。
  - 构建记录：`build-info.txt`、`pip-freeze.txt`、`conda-explicit.txt`（仅用于排错，不锁死后续构建）。
- **不包含**：
  - 自定义启动脚本、插件安装脚本、第三方插件、模型文件与个人数据。

---

## 一、手动触发构建（GitHub Actions）

本仓库**已关闭定时构建**，仅在需要升级时手动触发。

1. 打开仓库 **Actions → Build ComfyUI Linux → Run workflow**。
2. 按需选择参数：

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `comfyui_tag` | 留空 | 留空自动选择官方最新已上传 `ComfyUI_windows_portable_nvidia.7z` 的正式 Release；也可手动填 tag（如 `v0.47.0`） |
| `python_version` | `3.13` | 可选 `3.13` / `3.12` |
| `cuda` | `cu130` | 可选 `cu130` / `cu128` / `cu126`（仅针对 NVIDIA GPU） |

3. 点击 **Run workflow** 等待完成（通常 15～20 分钟）。构建会自动完成：
   - 按指定 CUDA 分支安装 PyTorch，并按官方 `requirements.txt` 与 `manager_requirements.txt` 安装依赖；
   - 执行 `pip check`、模块导入、`cm-cli` 检查和 CPU 启动冒烟测试；
   - 使用 `conda-pack` 打包环境并按每卷 ≤ 1900 MiB 分卷，生成 `.parts` 清单与 `SHA256SUMS`；
   - 全部通过后自动发布到本仓库 **Releases**（每次手动构建带独立 `build<run_id>-<attempt>` 后缀，不覆盖旧版本）。

> 说明：GitHub runner 无 NVIDIA GPU，CI 仅验证 CPU 启动与依赖完整性；发布包本身是 NVIDIA CUDA 版，GPU 推理需在目标环境验证。

---

## 二、发布产物说明

每次构建完成后，会在本仓库 **Releases** 中发布以下附件：

```text
comfyui-....tar.gz.part000
comfyui-....tar.gz.part001    # 如有多个分卷
comfyui-....tar.gz.parts      # 分卷清单
SHA256SUMS                    # 校验文件
```

---

## 三、仓库文件说明

```text
.github/workflows/build.yml   手动构建与 Release 发布 workflow
.github/workflows/check.yml   提交时检查脚本语法与单元测试
scripts/select_release.py     筛选官方正式 Windows NVIDIA Release
scripts/build.sh              安装依赖、检查导入、CPU 冒烟测试与分卷打包
scripts/smoke-test.sh         CI 中的临时 CPU 启动检查
```

## 官方参考

- [ComfyUI Releases](https://github.com/Comfy-Org/ComfyUI/releases)
- [ComfyUI 手动安装](https://github.com/Comfy-Org/ComfyUI#manual-install-windows-linux)
- [ComfyUI Manager](https://github.com/Comfy-Org/ComfyUI-Manager/tree/manager-v4)
- [conda-pack 环境部署](https://conda.github.io/conda-pack/)
