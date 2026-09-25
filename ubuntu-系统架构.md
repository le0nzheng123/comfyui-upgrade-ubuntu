# Ubuntu 系统架构

> 主机：`ubuntu-37611`（`linux@175.155.64.171:24003`）
> 系统：Ubuntu 22.04.5 LTS ｜ 12 vCPU ｜ 31G RAM ｜ RTX 3090 24G（驱动 `580.173.02`）
> 整理时间：2026-09-25

## 0. 总树形图

```text
ubuntu-37611  (Ubuntu 22.04.5 LTS / 12 vCPU / 31G RAM / RTX 3090 24G)
└── 用户 linux
    ├── /home/linux/                          # 用户主目录
    │   ├── start_comfyui.sh                  # ComfyUI 启动入口（systemd ExecStart）
    │   ├── ComfyUI/                          # 生产 ComfyUI v0.33.1
    │   ├── ComfyUI2/                         # 新 ComfyUI v0.37.0（待切换）
    │   ├── custom_nodes.list.full            # 78 节点主清单
    │   ├── install_custom_nodes2.sh          # 按清单补节点脚本
    │   ├── install_deps_missing.sh           # 补依赖脚本
    │   ├── anaconda3/                        # Conda 根
    │   │   └── envs/
    │   │       ├── comfyui/                  # 生产环境  torch 2.13.0+cu130
    │   │       └── comfyui2/                 # 新环境    torch 2.14.0+cu130
    │   ├── Documents/                        # 用户文档与应用数据
    │   └── .cache/                           # 用户缓存
    │
    ├── /data/                                # 独立数据盘 98G（基本为空）
    ├── /public/comfyui/shared/               # 公共共享盘（模型 / 工作流）
    ├── /etc/profile                          # 系统级代理环境变量
    ├── /etc/systemd/system/comfyui.service   # ComfyUI systemd 单元
    ├── /usr/local/bin/create_symlinks.sh     # 启动前软链（models/workflows）
    ├── /var/lib/snapd/                       # Snap 软件与旧版本
    └── /var/log/                             # 系统日志
```

## 1. 系统与资源

```text
CPU：12 vCPU
内存：31G
系统盘 /dev/sda2  ext4  197G   已用 51G (27%)   可用 138G
数据盘 /dev/sdb   ext4   98G   已用 1.8M         挂载 /data（基本为空）
inode 使用率：约 6%
```

当前无磁盘或 inode 压力。主要占用来自：

```text
/home/linux/anaconda3    约 15G        # 含两个 env
/var/lib/snapd           约 5G
/home/linux/Documents    约 1.8G
```

## 2. Conda 架构

同一套 Conda 下有两个环境，互不影响：

```text
/home/linux/anaconda3/
├── bin/                                      # base 环境命令 (conda / python / activate ...)
├── etc/profile.d/conda.sh                    # Shell 初始化
├── pkgs/                                     # Conda 下载包缓存
└── envs/
    ├── comfyui/                              # 生产环境（跑 /home/linux/ComfyUI）
    │   └── bin/python 3.13  → torch 2.13.0+cu130
    └── comfyui2/                             # 新环境（跑 /home/linux/ComfyUI2）
        └── bin/python 3.13  → torch 2.14.0+cu130 / numpy 2.5.3 / torchvision 0.29.0+cu130
```

两个环境的 `site-packages/` 里包类型相同（推理、Diffusion、图像视觉、NLP、ComfyUI、Web 工具），此处只列一次：

| 分类 | 代表组件 |
|---|---|
| 推理 | `torch`、`torchvision`、`torchaudio`、`triton` |
| Diffusion | `diffusers`、`transformers`、`accelerate`、`safetensors` |
| 图像视觉 | `numpy`、`scipy`、`Pillow`、`kornia`、`albumentations`、`insightface`、`onnx`、`ultralytics` |
| NLP/音频 | `spacy`、`stanza`、`argostranslate`、`soundfile` |
| ComfyUI | `comfyui-manager`、前端包、工作流模板 |
| Web/工具 | `aiohttp`、`websockets`、`SQLAlchemy`、`redis`、`pydantic`、`watchdog` |

## 3. Shell 代理

系统不在本机跑代理服务，而是 `/etc/profile` 里设了远程 HTTP 代理：

```text
http_proxy  = http://proxy.mornai.cn:7890
https_proxy = http://proxy.mornai.cn:7890
```

只影响读取了 `/etc/profile` 的 Shell；GNOME 系统代理关闭，本机无 Clash/Mihomo/sing-box 进程。

```bash
# 临时关闭当前 Shell 代理
unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY all_proxy
# 本地 curl 必须绕代理，否则 502
curl --noproxy '*' ...
```

## 4. 启动入口与 systemd

```text
/etc/systemd/system/comfyui.service
├── ExecStartPre=/usr/local/bin/create_symlinks.sh   # models/workflows 软链
├── WorkingDirectory=/home/linux
├── ExecStart=/home/linux/start_comfyui.sh
├── User=root
└── Restart=on-failure

/home/linux/start_comfyui.sh
├── source /home/linux/anaconda3/etc/profile.d/conda.sh
├── conda activate comfyui          # 切换时改为 comfyui2
└── python /home/linux/ComfyUI/main.py
    ├── --enable-manager
    ├── --listen 0.0.0.0
    ├── --port 8000
    └── > comfyui.log 2>&1
```

> 脚本没有 `cd /home/linux/ComfyUI`，`comfyui.log` 的相对路径取决于执行时的目录（systemd 下为 `/home/linux`）。
> 无卡时在同一条命令追加 `--cpu`；现已有卡，无需该参数。

## 5. GPU 状态

```text
设备：NVIDIA GeForce RTX 3090
显存：24576 MiB (24G)
驱动：580.173.02
算力：sm_86 (Ampere)
```

两个环境均为 CUDA 构建（cu130）且现在 `torch.cuda.is_available() == True`。
注意 pip 源默认为官方 CUDA 版本，装扩展（如 SageAttention）必须与本机 torch 版本一致。

## 6. SageAttention 的位置

SageAttention 是 Python/CUDA 扩展，装在**环境**里，不在系统目录或模型目录：

```text
/home/linux/anaconda3/envs/comfyui2/lib/python3.13/site-packages/sageattention/
```

源码编译目录可放 `/home/linux/src/SageAttention/`。只读确认：

```bash
/home/linux/anaconda3/envs/comfyui2/bin/python -c 'import sageattention; print(sageattention.__file__)'
```

## 7. 目录职责边界

| 位置 | 职责 |
|---|---|
| `/home/linux/anaconda3` | Conda 本体、base 环境 |
| `/home/linux/anaconda3/envs/comfyui` | 生产 ComfyUI 的 Python 与依赖 |
| `/home/linux/anaconda3/envs/comfyui2` | 新 ComfyUI 的 Python 与依赖 |
| `/home/linux/ComfyUI` | 生产 ComfyUI 应用源码与数据 |
| `/home/linux/ComfyUI2` | 新 ComfyUI 应用源码与数据 |
| `/data` | 独立数据盘 |
| `/public/comfyui/shared` | 公共共享存储（模型、工作流） |
| `/etc/profile` | 系统级 Shell 代理配置 |
| `/etc/systemd/system/comfyui.service` | 应用托管单元 |
| `/usr/local/bin/create_symlinks.sh` | 启动前 models/workflows 软链 |
| `/home/linux/start_comfyui.sh` | 应用启动脚本 |

## 8. 已在册、待治理项

| 项 | 现状 | 建议 |
|---|---|---|
| `User=root` | 服务以 root 运行 | 改专用低权用户（需同步文件属主） |
| 日志无轮转 | `comfyui.log` 只增不减 | 配 logrotate 或 systemd journal |
| `Restart=on-failure` | 新版崩溃会被反复拉起 | 排查期先 `systemctl stop` |
| 缺缓存软链 | 无 `cache_models/huggingface` | 补共享缓存软链省盘 |
| 缺 `custom_nodes` 共享 | 各环境独立 | 可选做共享目录 |
