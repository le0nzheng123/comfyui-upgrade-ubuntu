# ComfyUI Linux NVIDIA 整合包

通过 GitHub Actions 为 **Linux x86_64 + NVIDIA GPU** 按需构建独立可迁移的 Conda 版 ComfyUI 整合包，默认跟随 ComfyUI 官方最新正式 Windows NVIDIA 发布版。

## 整合包内容

合并解压后的目录结构：

```text
├── env.tar.gz          # conda-pack 打包的独立 Conda 环境
│                       # (Python + CUDA 版 PyTorch/torchvision/torchaudio
│                       #  + ComfyUI 全部依赖 + ComfyUI-Manager 及其依赖/cm-cli)
├── ComfyUI/            # 官方纯净源码（已清掉 .git / user / temp / __pycache__）
├── build-info.txt      # 构建元信息（版本号、commit、Python/CUDA、时间等）
├── pip-freeze.txt      # 完整 pip 依赖清单（查版本/排错用）
└── conda-explicit.txt  # 完整 conda 包清单（查版本/排错用）
```

> 不包含第三方插件、模型文件、用户数据与启动脚本。

## 手动触发构建

打开 **Actions → Build ComfyUI Linux → Run workflow**，按需选择参数后运行（约 10～20 分钟）：

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `comfyui_tag` | 留空 | 留空自动选择官方最新带 `ComfyUI_windows_portable_nvidia.7z` 的正式 Release；也可手动指定 tag（如 `v0.49.0`） |
| `python_version` | `3.13` | 可选 `3.13` / `3.12` |
| `cuda` | `cu130` | 可选 `cu130` / `cu128` / `cu126` |

构建完成后自动完成依赖检查、CPU 启动冒烟测试、`conda-pack` 分卷打包（每卷 ≤ 1900 MiB）并发布到 **Releases**。

> GitHub runner 无 GPU，CI 仅验证依赖完整性与 CPU 启动；实际 GPU 推理需在目标 Linux 环境（`glibc >= 2.35`，推荐 Ubuntu 22.04/24.04）验证。

## 使用发布产物

下载同一 Release 下的全部 `.part*`、`.parts` 与 `SHA256SUMS` 到同一目录：

```bash
sha256sum -c SHA256SUMS
cat comfyui-*.tar.gz.part* | tar -xz -C ./bundle

# 解压独立 Conda 环境并修复路径（修复后请勿再移动环境目录）
mkdir -p /path/to/comfyui-env
tar -xzf ./bundle/env.tar.gz -C /path/to/comfyui-env
source /path/to/comfyui-env/bin/activate && conda-unpack
```

## 仓库结构

```text
.github/workflows/build.yml   手动构建与 Release 发布
.github/workflows/check.yml   脚本语法检查与单元测试
scripts/select_release.py     筛选 ComfyUI 官方正式 Release
scripts/build.sh              环境构建、冒烟测试与分卷打包
scripts/smoke-test.sh         CI 中的 CPU 启动检查
```

## License

[MIT](LICENSE)
