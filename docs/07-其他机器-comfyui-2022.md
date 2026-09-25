# comfyui-2022 环境说明

> 记录 `comfyui-2022` 这台 ComfyUI 实例的现状，并与 `ubuntu-37611` 对照。
> 不含任何密码/token，凭据见运维记录。

## 1. 主机

| 项 | 值 |
|---|---|
| 主机名 | `comfyui-2022` |
| 系统 | Ubuntu 22.04.5 LTS |
| 登录 | `ssh -p 22154 root@175.155.64.171`（密码见运维记录） |
| GPU | NVIDIA GeForce RTX 3060，12 GiB，驱动 `580.173.02`，compute cap `8.6`（sm_86） |
| 内存 / 磁盘 | ~23 GiB RAM；overlay 98G（已用 35G） |

## 2. ComfyUI 组件

| 项 | 值 |
|---|---|
| ComfyUI | **v0.33.1**（commit `72865f4f`，2026-08-13），目录 `/root/ComfyUI` |
| Python | `3.12.0`（base conda，`/root/miniconda3`） |
| torch | `2.12.1+cu130`；torchvision `0.27.1+cu130`；torchaudio `2.11.0+cu130` |
| 其他 | numpy `2.5.2`、transformers `5.15.0`、Manager `4.2.2`、frontend `1.48.7` |
| 监听 | `0.0.0.0:8001` |
| 登录 | `ComfyUI-Login` 已配密码（启动日志内含 API token） |

## 3. 启动链路（supervisord）

- 服务配置：`/etc/supervisor/conf.d/mornai-service-comfyui.conf`
  - `autostart=true`、`autorestart=true`、`startretries=99999`、`priority=101`
  - 日志：`stdout_logfile=/var/log/comfyui/comfyui.log`（10MB 轮转）
  - 注入环境：`http_proxy`/`https_proxy=http://proxy.mornai.cn:7890`、`no_proxy=localhost,127.0.0.1`
- 启动脚本：`/.mornai/tools/pkg/comfyui/comfyui.sh`
  1. `source comfyui_env.sh`（`COMFYUI_PORT_HOST=8001`）
  2. `cd /root/ComfyUI`
  3. `create_comfyui_symlinks.sh`（`/public/models` → `/root/ComfyUI/models`）
  4. `create_custom_models_symlinks.sh`（`/public/custom_nodes` → `/root/ComfyUI/custom_nodes`）
  5. `create_cache_models_symlinks.sh`（`/public/cache_models` → `/root/.cache`）
  6. `python3 main.py --enable-manager --enable-manager-legacy-ui --listen 0.0.0.0 --port 8001`
- 其他受管服务：`jupyterlab`（:8000）、`fail2ban`、`meshagent`、`rsyslog`、`sshd`

> 注意：启动链路**只处理 模型/节点/缓存 三类软链，没有工作流供给步骤**（无 `create_workflow_symlinks.sh`）。

## 4. 共享盘

`/public` 下：`models`、`custom_nodes`、`cache_models`、`workflows`、`fluxgym`。

- `models` / `custom_nodes` / `cache_models` 以「文件级软链」挂进 `/root/ComfyUI` 与 `/root/.cache`，不复制实体。
- **`workflows` 未被挂载**：`/public/workflows/supir高清放大-在线生图_V1.0-SUPIR.json` 在本机处于**孤立状态**——启动链路无工作流软链脚本，`/root/ComfyUI/my_workflows` 不存在，`/root/ComfyUI/user/default/workflows` 为空。
- `fluxgym` 未接入本实例。

> 对照：`ubuntu-37611` 有 `create_workflow_symlinks.sh`，把 `/public/comfyui/shared/workflows` 挂到 `ComfyUI/my_workflows`（含 advanced/flux/flux2/qwen 及该 SUPIR 软链）。
> 说明：「工作流→模板」里的官方预装模板由 pip 包/前端提供（`comfyui_workflow_templates` 及 `comfyui-workflow-templates-*`），与启动链路无关；本机 `comfyui_workflow_templates` 包几乎没有内容（0 个 json）。

## 5. 自定义节点（6 个）

`ComfyUI-Crystools`、`ComfyUI-Easy-Use`、`ComfyUI-Frame-Interpolation`、`ComfyUI-Login`、`ComfyUI-WD14-Tagger`、`comfyui_controlnet_aux`。

## 6. 与 ubuntu-37611 对照

| 项 | comfyui-2022（本文） | ubuntu-37611 |
|---|---|---|
| GPU | RTX 3060 12G | RTX 3090 24G |
| 进程管理 | **supervisord** | **systemd**（`comfyui.service`） |
| 运行环境 | base conda，Python 3.12，torch 2.12.1 | 生产 env `comfyui`（v0.37.0，由 `comfyui2` 改名；旧 env/回滚点已清理） |
| ComfyUI 版本 | v0.33.1 | 生产 v0.37.0（Py3.13/torch2.14）；旧版本已清理 |
| 共享盘路径 | `/public` | `/public/comfyui/shared` |
| 共享挂载 | models + custom_nodes + cache_models(→~/.cache)；**workflows 未挂载** | models + workflows（cache_models、custom_nodes 按设计不挂，见 §7.2） |
| 自定义节点 | 6 个 | 77 个（10 禁用 / 67 生效） |
| 监听 | `0.0.0.0:8001` | `0.0.0.0:8000`（脚本）；测试期手动 8001 |
| 代理注入 | 是（supervisor env） | 否（systemd 未注入） |
| Manager UI | 带 `--enable-manager-legacy-ui` | 未带 |

> 两台是**独立环境**，仅公用同一个公网 IP（NAT 后不同端口）。

## 7. 缺口与治理项

### 7.1 comfyui-2022（本机）

| # | 问题 | 影响 | 可否修改 |
|---|---|---|---|
| 1 | 启动链路缺工作流软链：`/public/workflows` 未挂载，`my_workflows` 不存在 | 共享工作流（SUPIR）在本机不可见/不可用 | ✅ 可加 `create_workflow_symlinks.sh` 并接进 `comfyui.sh`（**本文档阶段不执行**） |

### 7.2 ubuntu-37611（对照后得出，供后续治理）

| # | 问题 | 影响 | 可否修改 |
|---|---|---|---|
| 1 | systemd `User=root`，但代码/conda 属主为 `linux` | 产出图、缓存变 root 属主，权限混乱 | ✅ 改 `User=linux`（需回归 ExecStartPre 与端口） |
| 2 | 服务日志无轮转：`StandardOutput=null` + 重定向 `/home/linux/comfyui.log`，`logrotate.d` 只配了 `symlinks.log` | 日志无限增长，journald 无记录 | ✅ 加 logrotate 或改走 journald |
| 3 | `Restart=on-failure` | 正常退出不自动拉起 | ✅ 改 `Restart=always` |
| 4 | 缺 `cache_models/huggingface` 共享软链（源已存在：`/public/comfyui/shared/cache_models/huggingface`） | 跨机不共享 HF 缓存（当前影响小） | ⚠️ 只链 `huggingface` 子目录，勿整体链 `.cache`；且需先统一运行用户（服务 `User=root` → `/root/.cache`，本机现有缓存在 `/home/linux/.cache`），否则链错位置 |
| 5 | 缺 `custom_nodes` 共享软链（源只有 3 个节点：controlnet_aux / Frame-Interpolation / WD14-Tagger） | 无（本机自管 77 个生产节点） | ➖ 设计差异，不挂；挂了会用共享盘 3 个覆盖本机节点 |
| 6 | 未带 `--enable-manager-legacy-ui` | 仅 UI 差异 | ⚪ 视偏好 |
| 7 | `ExecStartPre` 每次全量 `find` 并逐条写日志 | 启动略慢 | ⚪ 可选优化 |
| 8 | 端口 8000 / 路径 `/public/comfyui/shared` | 基础设施差异 | ➖ 不改 |

## 8. 其他补充

- **模型路径**：无 `extra_model_paths.yaml`，模型全部通过软链提供。
- **自定义节点来源**：6 个中仅 3 个为独立 git 仓库——`ComfyUI-Crystools`（`1.26.0`）、`ComfyUI-Easy-Use`（`v1.3.6`）、`ComfyUI-Login`（`5fce303`）；另外 3 个（`ComfyUI-Frame-Interpolation`、`ComfyUI-WD14-Tagger`、`comfyui_controlnet_aux`）来自 `/public/custom_nodes` 的**文件级软链、非独立 git 仓库**，Manager 无法就地更新（更新会落到 `/public` 或失败）。
- **日志**：`/var/log/comfyui/comfyui.log` 有约 8 处 `[ERROR]`，均为登录初始化类，非致命。
- **开机自启**：`supervisor` 服务 `enabled`，`comfyui` 程序 `autostart=true`，重启后自动拉起。
- **代码版本控制**：`/root/ComfyUI` 为 `Comfy-Org/ComfyUI.git` 仓库，当前 `v0.33.1`。
- **swap**：`/swapfile` 2G。
