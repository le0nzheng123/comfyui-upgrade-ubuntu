# ComfyUI Linux NVIDIA 整合包

跟随 ComfyUI 官方正式 Windows NVIDIA 发布版，为 **Linux x86_64 + NVIDIA GPU** 构建 Conda 整合包。

整合包包含：

- 独立 Conda 环境：Python、NVIDIA CUDA 版 PyTorch 及 ComfyUI 的 Python 依赖。
- 指定官方 tag 的 ComfyUI 程序。
- 官方 `manager_requirements.txt` 指定的 Manager 及其依赖。
- 构建信息和实际依赖版本清单，方便排错。

**不包含自定义启动脚本、插件安装脚本、第三方插件、模型或个人数据。**继续使用服务器上已有的 `start_comfyui2.sh` 和 `intall_custom_nodes.sh`。单独下载的 `deploy.sh` 只负责校验、解压、修复环境路径，不启动服务，不修改服务器脚本。

## 1. 如何构建

打开仓库 **Actions → Build ComfyUI Linux → Run workflow**：

| 参数 | 默认值 | 用途 |
| --- | --- | --- |
| ComfyUI tag | 留空 | 留空选最新带 Windows NVIDIA 包的正式 Release；也可填 `v0.47.0` |
| Python 版本 | `3.13` | 可选 `3.12`，不是服务器原有 Python 版本 |
| CUDA 分支 | `cu130` | 可选 `cu128` / `cu126`，都只针对 NVIDIA |

点击后，等待构建成功，在本仓库 **Releases** 下载产物。手动重复构建会产生独立构建编号，不覆盖旧包。

定时任务每 6 小时检查一次官方 Release。只有正式 Release 且 `ComfyUI_windows_portable_nvidia.7z` 已上传，才开始构建；不跟随 prerelease、nightly 或只有源码的 tag。定时构建已发布过的同版本默认配置会跳过；失败后下次检查重试。手动构建与定时构建各有发布编号。

这是按官方相同 tag 在 Linux 重新安装依赖，**不承诺与 Windows 包的依赖版本逐项一致**。如果未来官方更改 Windows 文件名或 Manager 安装方式，需相应调整项目。

## 2. 依赖版本策略

不额外手动锁死全部依赖：遵循该 tag 的 `requirements.txt` 和 `manager_requirements.txt`，官方已经固定的版本仍然保留。Python 小版本、NVIDIA CUDA wheel 分支作为构建参数明确选择。

构建会使用指定 CUDA 分支的官方 PyTorch wheel 源，按该 tag 的 `requirements.txt` 和 `manager_requirements.txt` 安装 ComfyUI / Manager 依赖（不额外锁定 `comfyui_manager` 版本），执行 `pip check`、模块导入、`cm-cli` 检查（需设置 `COMFYUI_PATH`）和 CPU 启动检查。打包后还会在另一条路径解压、执行 `conda-unpack` 并再次检查启动，验证环境迁移。

`pip-freeze.txt` 和 `conda-explicit.txt` 是每次构建的记录，不参与下次版本锁定。同一个 tag 在不同日期重新构建，依赖可能不同；冲突会使构建失败，需要修复配置。

GitHub 普通 runner 没有 NVIDIA GPU，因此这里只用 CPU 模式验证程序能启动；**发布包仍然是 NVIDIA CUDA 包，默认 ComfyUI 行为仍使用 GPU**。没有实际验证 CUDA 内核运行、显卡驱动兼容或模型推理。

## 3. 服务器要求

- Linux x86_64；推荐 Ubuntu 22.04 / 24.04；glibc 至少 2.35。
- NVIDIA GPU 和支持所选 PyTorch CUDA 分支的驱动，先用 `nvidia-smi` 检查。
- `bash`、`tar`、`gzip`、GNU coreutils；插件从 GitHub 安装还需要 `git`。
- 某些包需要系统图形库。Ubuntu 通常需要 `libgl1`、`libglib2.0-0`；若导入报缺库，按实际错误补装。
- 足够磁盘空间同时存放下载包、解压后的环境和旧版备份。完整 GPU 环境很大，建议先留出至少 40 GB 空闲，实际以发布包大小为准。

目标服务器**不需要预先安装 Conda**；环境已随包携带。已有 Conda 时也可部署到 `anaconda3/envs/<名称>`，继续让原脚本 `conda activate <名称>`。

## 4. 下载和解压

### 下载文件

每次 Release 下载到服务器同一个目录：

```text
comfyui-....tar.gz.part000
comfyui-....tar.gz.part001    # 如有，所有分卷都需要下载
comfyui-....tar.gz.parts      # 分卷清单
SHA256SUMS
deploy.sh
```

整包按约 1900 MiB 分卷，避免单个文件超过 GitHub Release 限制。无需手动合并，部署脚本自动校验并按清单读取。

私有仓库的附件需要 GitHub 读取权限。在已登录 GitHub CLI 的服务器上可以下载，例如：

```bash
mkdir -p /home/linux/comfyui-downloads/build-1
cd /home/linux/comfyui-downloads/build-1
gh release download <本仓库Release标签> --repo le0nzheng123/comfyui-upgrade-ubuntu
```

`<本仓库Release标签>` 要替换为实际标签，例如 Actions 生成的 `linux-v0.47.0-cu130-py3.13-build47260098565-1`（定时构建为 `linux-v0.47.0-cu130-py3.13`），不是直接填写官方 `v0.47.0`。服务器没有 `gh` 时，可在本地下载全部附件后用 `scp` 上传；无需为下载而改动运行环境。每次发布使用独立下载目录，避免混合不同包。

### 部署到新目录进行测试

下面仅为示例。将第一项换成下载目录里实际的 `.parts` 清单名，后两项必须是尚不存在的绝对目录：

```bash
bash deploy.sh \
  comfyui-实际文件名.tar.gz.parts \
  /home/linux/ComfyUI-test \
  /home/linux/anaconda3/envs/comfyui-test
```

脚本会：校验全部分卷 → 解压程序 → 在最终路径解压环境 → 执行 `conda-unpack` → 检查依赖。不会启动服务、安装插件或覆盖已有目录。

**环境修复后不要直接移动环境目录。**换目录时应从原始发布包重新部署。独立新目录测试时，你现有的插件安装和启动脚本仍指向旧路径，不会自动使用测试环境；测试前需另行让所用命令指向新目录。

## 5. 保持服务器现有脚本的路径不变

如果正式使用的脚本固定为：

```text
程序：/home/linux/ComfyUI2
环境：/home/linux/anaconda3/envs/comfyui2
```

替换时先停止 ComfyUI，确认进程退出。退出当前激活的 `comfyui2` 环境，再将两个旧目录移到备份位置。以下是示例路径，执行前核实，不要覆盖已有备份：

```bash
conda deactivate   # 仅当当前已激活需要替换的环境时执行
mv /home/linux/ComfyUI2 /home/linux/ComfyUI2.backup-日期
mv /home/linux/anaconda3/envs/comfyui2 /home/linux/anaconda3/envs/comfyui2.backup-日期
```

备份环境移动后仅用于保留文件，不能在备份路径直接运行；回退时需移回原路径。

再从原始发布包部署到原路径：

```bash
bash deploy.sh \
  comfyui-实际文件名.tar.gz.parts \
  /home/linux/ComfyUI2 \
  /home/linux/anaconda3/envs/comfyui2
```

根据你的实际存放方式恢复 `models`、`user`、`input`、`output`、`extra_model_paths.yaml` 等需要保留的数据或软链接。不要把旧版整个程序目录覆盖回来。保留 `user` 会保留其中的 Manager 配置和 Login 数据，请妥善保护。

**第三方插件仍由服务器现有脚本安装，连同插件声明的依赖一起安装：**

```bash
bash /home/linux/intall_custom_nodes.sh
```

随后沿用原命令启动，日志位置由原脚本决定：

```bash
bash /home/linux/start_comfyui2.sh
```

现有启动脚本如果带有 `--cpu`，它仍会用 CPU；挂载 NVIDIA GPU 并确认驱动正常后，需由你将该参数去掉。整合包不会改写它。

插件可能调整环境中的依赖，安装完仍需检查加载日志并实际运行常用 GPU 工作流。构建阶段的检查不包含服务器后来安装的插件。

如果升级失败：停止新版本，移走新程序和环境，再把两个备份目录分别移回原路径。原环境只要回到原路径，就可继续使用原脚本。

## 6. 国内 PyPI 镜像（可选）

插件安装可能调用 pip 或 uv。若使用阿里云 PyPI 镜像，可分别设置：

```bash
export PIP_INDEX_URL='https://mirrors.aliyun.com/pypi/simple/'
export UV_INDEX_URL="$PIP_INDEX_URL"
bash /home/linux/intall_custom_nodes.sh
```

现有插件脚本内部若重新设置源，以它自己的配置为准。镜像异常时，在当前终端切回官方 PyPI，并检查脚本内部是否还有镜像设置：

```bash
export PIP_INDEX_URL='https://pypi.org/simple/'
export UV_INDEX_URL="$PIP_INDEX_URL"
```

整合包基础环境已经构建好，部署解压不需要重新访问 PyPI，也不用在服务器重新安装 ComfyUI 的 `requirements.txt`。

## 7. 文件说明

```text
.github/workflows/build.yml  手动构建、定时跟随、Release 发布
.github/workflows/check.yml  提交时检查项目脚本
scripts/select_release.py   筛选官方正式 Windows NVIDIA Release
scripts/build.sh            安装、检查、环境迁移测试、分卷打包
scripts/smoke-test.sh        CI 中的临时 CPU 启动检查
scripts/deploy.sh            单独提供的服务器解压工具
```

## 官方参考

- [ComfyUI Releases](https://github.com/Comfy-Org/ComfyUI/releases)
- [ComfyUI 手动安装](https://github.com/Comfy-Org/ComfyUI#manual-install-windows-linux)
- [ComfyUI Manager](https://github.com/Comfy-Org/ComfyUI-Manager/tree/manager-v4)
- [conda-pack 环境部署](https://conda.github.io/conda-pack/)
