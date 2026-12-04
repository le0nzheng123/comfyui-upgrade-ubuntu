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
  - 仍沿用服务器现有的 `start_comfyui2.sh` 和 `intall_custom_nodes.sh`；`deploy.sh` 只负责校验、解压和修复环境路径，不启动服务也不改动服务器脚本。

---

## 一、手动触发构建（GitHub Actions）

本仓库**已关闭定时构建**，仅在你需要升级时手动触发。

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
   - `conda-pack` 分卷打包（每卷 ≤ 1900 MiB），并在新路径完成一次真实 `deploy.sh` 解压与二次启动验证；
   - 全部通过后自动发布到本仓库 **Releases**（每次手动构建带独立 `build<run_id>-<attempt>` 后缀，不覆盖旧版本）。

> 说明：GitHub runner 无 NVIDIA GPU，CI 仅验证 CPU 启动、依赖完整性与环境迁移；发布包本身是 NVIDIA CUDA 版，GPU 推理需在目标服务器验证。

---

## 二、服务器前置要求

- **系统**：Linux x86_64，推荐 Ubuntu 22.04 / 24.04（`glibc >= 2.35`）。
- **显卡**：NVIDIA GPU 及支持所选 CUDA 分支的驱动（先运行 `nvidia-smi` 确认）。
- **基础工具**：`bash`、`tar`、`gzip`、GNU coreutils；安装第三方插件需要 `git`。
- **系统图形库**：Ubuntu 通常需要提前安装：
  ```bash
  sudo apt-get update && sudo apt-get install -y libgl1 libglib2.0-0
  ```
- **磁盘空间**：建议预留至少 **40 GB** 空闲空间（用于存放下载分卷、解压后的环境与旧版备份）。
- 目标服务器**无需预先安装 Conda**；若已有 Conda，也可直接部署到 `anaconda3/envs/<环境名>` 供原脚本 `conda activate`。

---

## 三、下载发布包

在服务器使用已登录的 `gh` CLI 下载（将 `<Release标签>` 替换为 Releases 页的实际标签，例如 `linux-v0.47.0-cu130-py3.13-build47260098565-1`）：

```bash
mkdir -p /home/linux/comfyui-downloads/v0.47.0
cd /home/linux/comfyui-downloads/v0.47.0
gh release download <Release标签> --repo le0nzheng123/comfyui-upgrade-ubuntu
```

服务器没有 `gh` 时，可在本地下载该 Release 的全部附件后用 `scp` 上传到同一目录。目录内应包含：

```text
comfyui-....tar.gz.part000
comfyui-....tar.gz.part001    # 如有多个分卷，必须全部下载
comfyui-....tar.gz.parts      # 分卷清单
SHA256SUMS                    # 校验文件
deploy.sh                     # 解压与环境修复脚本
```

---

## 四、解压与安装完整步骤

`deploy.sh` 会自动完成：**SHA256 校验 → 合并解压程序与环境 → 在目标路径执行 `conda-unpack` 修复硬编码路径 → `pip check` 与 PyTorch 导入检查**。

> **重要**：环境修复后**不要直接移动环境目录**；如需更换路径，请从原始发布包重新执行 `deploy.sh`。

### 方式 A：先在独立新目录试跑（不影响线上）

将 `.parts` 文件名替换为下载目录里的实际文件名，后两个路径必须是**尚不存在的绝对路径**：

```bash
cd /home/linux/comfyui-downloads/v0.47.0
bash deploy.sh \
  comfyui-实际文件名.tar.gz.parts \
  /home/linux/ComfyUI-test \
  /home/linux/anaconda3/envs/comfyui-test
```

### 方式 B：原路径平滑升级（保持现有脚本不变）

假设服务器原路径固定为：
- 程序目录：`/home/linux/ComfyUI2`
- 环境目录：`/home/linux/anaconda3/envs/comfyui2`

#### 第 1 步：停止服务并备份旧目录

先停止正在运行的 ComfyUI 进程；若当前终端已激活旧环境，先 `conda deactivate`：

```bash
conda deactivate   # 仅在当前激活了旧环境时执行
mv /home/linux/ComfyUI2 /home/linux/ComfyUI2.backup-$(date +%Y%m%d)
mv /home/linux/anaconda3/envs/comfyui2 /home/linux/anaconda3/envs/comfyui2.backup-$(date +%Y%m%d)
```

> 备份后的环境仅用于留档回退，不能在备份路径直接运行；回退时移回原路径即可恢复。

#### 第 2 步：解压并修复新环境

```bash
cd /home/linux/comfyui-downloads/v0.47.0
bash deploy.sh \
  comfyui-实际文件名.tar.gz.parts \
  /home/linux/ComfyUI2 \
  /home/linux/anaconda3/envs/comfyui2
```

看到 `程序已部署`、`环境已部署` 以及 `torch` / `GPU available: True` 输出即表示解压与基础环境就绪。

#### 第 3 步：恢复模型与用户数据

按你的实际存放方式，将旧版备份中的**数据目录或软链接**恢复到新程序目录（**不要把整个旧版程序目录覆盖回来**）：

- `models/`（模型文件或软链接）
- `user/`（包含工作流、ComfyUI-Manager 配置和登录数据，注意保护）
- `input/`、`output/`
- `extra_model_paths.yaml`（如有）

示例（按需挑选，如果是软链接用 `cp -a` 或重新 `ln -s`）：

```bash
BACKUP=/home/linux/ComfyUI2.backup-$(date +%Y%m%d)
cp -a "$BACKUP/extra_model_paths.yaml" /home/linux/ComfyUI2/ 2>/dev/null || true
cp -a "$BACKUP/user" /home/linux/ComfyUI2/ 2>/dev/null || true
# models / input / output 若为独立数据盘目录，建议重新建立软链接
```

#### 第 4 步：安装第三方插件与插件依赖

整合包的基础依赖已全部预装，**不需要**在服务器重装 ComfyUI 的 `requirements.txt`。直接运行现有插件安装脚本即可：

```bash
# 可选：若国内下载插件依赖较慢，可临时指定阿里云 PyPI 镜像
export PIP_INDEX_URL='https://mirrors.aliyun.com/pypi/simple/'
export UV_INDEX_URL="$PIP_INDEX_URL"

bash /home/linux/intall_custom_nodes.sh
```

> 若镜像源出现包版本缺失或报错，切回官方源再试：
> ```bash
> export PIP_INDEX_URL='https://pypi.org/simple/'
> export UV_INDEX_URL="$PIP_INDEX_URL"
> ```

#### 第 5 步：启动 ComfyUI 并验证

```bash
bash /home/linux/start_comfyui2.sh
```

启动后检查：
1. **GPU 模式**：如果旧的 `start_comfyui2.sh` 里带有 `--cpu`，确认驱动正常后需手动去掉该参数。
2. **启动日志**：确认无缺失系统库（如缺库按提示 `apt install`）且第三方插件加载正常。
3. **常用工作流**：在界面实际跑一遍常用 GPU 工作流验证推理正常。
4. **命令行使用 `cm-cli`**（如需）：新版 `cm-cli` 需要指定 `COMFYUI_PATH`，例如：
   ```bash
   COMFYUI_PATH=/home/linux/ComfyUI2 /home/linux/anaconda3/envs/comfyui2/bin/cm-cli --help
   ```

#### 第 6 步：如果升级异常如何回退

停止新 ComfyUI 进程，移走新目录，把备份目录移回原路径即可秒级回退：

```bash
mv /home/linux/ComfyUI2 /home/linux/ComfyUI2.failed
mv /home/linux/anaconda3/envs/comfyui2 /home/linux/anaconda3/envs/comfyui2.failed

mv /home/linux/ComfyUI2.backup-日期 /home/linux/ComfyUI2
mv /home/linux/anaconda3/envs/comfyui2.backup-日期 /home/linux/anaconda3/envs/comfyui2
```

---

## 五、仓库文件说明

```text
.github/workflows/build.yml   手动构建与 Release 发布 workflow
.github/workflows/check.yml   提交时检查脚本语法与单元测试
scripts/select_release.py     筛选官方正式 Windows NVIDIA Release
scripts/build.sh              安装依赖、检查导入、CPU 冒烟测试、迁移验证与分卷打包
scripts/smoke-test.sh         CI 中的临时 CPU 启动检查
scripts/deploy.sh             服务器校验、解压与 conda-unpack 工具
```

## 官方参考

- [ComfyUI Releases](https://github.com/Comfy-Org/ComfyUI/releases)
- [ComfyUI 手动安装](https://github.com/Comfy-Org/ComfyUI#manual-install-windows-linux)
- [ComfyUI Manager](https://github.com/Comfy-Org/ComfyUI-Manager/tree/manager-v4)
- [conda-pack 环境部署](https://conda.github.io/conda-pack/)
