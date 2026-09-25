# ComfyUI 应用架构

> 应用目录：`/home/linux/ComfyUI`（当前生产 `v0.37.0`）｜旧版本备份 `/home/linux/ComfyUI-v0.33.1-<ts>`
> 运行环境：`anaconda3/envs/comfyui2`（当前生产）｜`anaconda3/envs/comfyui`（旧，回滚用）
> 整理时间：2026-09-25

## 0. 总架构树

```text
/home/linux/ComfyUI/                             # 当前生产 v0.37.0（切换前为 ComfyUI2）
├── main.py                                      # 参数解析与启动主流程
│   ├── 初始化日志、路径、配置
│   ├── 初始化 ComfyUI Manager
│   ├── 导入核心模块
│   ├── 加载全部节点
│   ├── 初始化数据库与路由
│   ├── 启动 Prompt Worker
│   └── 启动 Web 服务
│
├── nodes.py                                     # 节点注册与加载器（.disabled 目录在此跳过）
├── execution.py                                 # 工作流执行与队列
├── server.py                                    # HTTP / WebSocket 服务
├── folder_paths.py                              # 模型与数据路径管理
│
├── comfy/                                       # 核心推理、设备与显存管理
├── comfy_execution/                             # 执行器与进度状态
├── app/                                         # Manager、数据库、应用层
├── web/                                         # 前端静态资源（原生「工作流」侧栏在此）
│
├── comfy_extras/                                # 内置扩展节点
├── comfy_api_nodes/                             # API / 联网节点
├── custom_nodes/                                # 外部自定义节点
│   ├── ComfyUI-Easy-Use / ComfyUI-Impact-Pack / ComfyUI-SAM2
│   ├── ComfyUI-AnimateDiff-Evolved / ComfyUI-layerdiffuse
│   ├── comfyui_controlnet_aux / comfyui_segment_anything
│   ├── ComfyUI-SUPIR / ComfyUI-PuLID-Flux-Enhanced / ComfyUI-WD14-Tagger
│   ├── ComfyUI_LayerStyle / ComfyUI_LayerStyle_Advance / comfy_mtb
│   ├── ComfyUI-Inspyrenet-Rembg / comfyui-tensorops / facerestore_cf
│   ├── comfyui-workspace-manager / ComfyUI-Login / Crystools
│   ├── rgthree-comfy / ComfyUI-Frame-Interpolation / comfyui-art-venture
│   └── …（生产 77 个，其中 10 个 .disabled）
│
├── models/                                      # 模型目录（新环境为共享盘软链）
│   ├── checkpoints / diffusion_models / unet / vae
│   ├── clip / clip_vision / text_encoders / loras / controlnet
│   ├── embeddings / ipadapter / instantid / pulid
│   ├── sam2 / sams / insightface / facerestore_models
│   ├── upscale_models / latent_upscale_models / animatediff_models
│   └── …（background_removal / frame_interpolation / optical_flow 等）
│
├── input/                                       # 输入文件
├── output/                                      # 生成结果
├── temp/                                        # 临时文件
├── user/                                        # 用户配置、工作流、数据库
│   └── default/workflows/                       # 原生「工作流」侧栏读取入口
├── my_workflows/                               # 用户工作流（workspace-manager 读取）
├── styles/                                      # 样式资源
├── requirements.txt                             # 基础依赖定义
└── manager_requirements.txt                     # Manager 依赖定义
```

## 1. 启动与加载顺序

```text
start_comfyui.sh
→ conda activate comfyui{2}
→ main.py 解析参数
→ 初始化日志、路径、配置
→ 加载 ComfyUI Manager
→ 导入 comfy.model_management 等核心模块
→ 加载核心节点
→ 加载 comfy_extras 内置节点
→ 加载 comfy_api_nodes API 节点
→ 扫描并导入 custom_nodes（跳过 __pycache__ 与 .disabled）
→ 初始化数据库、HTTP 路由、WebSocket
→ 创建 Prompt Queue 与 prompt_worker
→ 监听 0.0.0.0:8000
```

节点目录被扫描不代表加载成功；缺依赖或导入异常会记 `IMPORT FAILED`。

## 2. 工作流执行链

```text
浏览器
  │ HTTP / WebSocket
  ▼
server.py / PromptServer :8000
  ├── 接收工作流
  ├── 写入 Prompt Queue
  └── prompt_worker
          │
          ▼
      execution.py
          │
          ▼
      节点执行
          ├── 核心节点
          ├── comfy_extras
          ├── comfy_api_nodes
          └── custom_nodes
                  ├── 读取 models/ 与 input/
                  ├── 调用 PyTorch 推理
                  └── 写入 output/
```

## 3. 节点体系

```text
节点来源
├── 核心节点               nodes.py
├── comfy_extras/          官方内置扩展
├── comfy_api_nodes/       官方 API 节点
└── custom_nodes/          第三方
    ├── 启用      → 被扫描导入
    └── .disabled → 被跳过（ComfyUI 0.37 nodes.py 识别后缀）
```

节点数（切换后）：

| 目录 | 版本 | 节点目录 | 禁用 | 生效 |
|---|---|---|---|---|
| `/home/linux/ComfyUI`（当前生产） | v0.37.0 | 77 | 10 | 67 |
| `/home/linux/ComfyUI-v0.33.1-<ts>`（备份） | v0.33.1 | 32 | 0 | 32 |

> 计数口径：`custom_nodes/` 下的一级子目录，**排除 `__pycache__`**；`.disabled` 计入「节点目录」但单列禁用数。

生产禁用清单（10，两批见[附录 · 节点与脚本](../附录/节点与脚本.md)）：
`AIGODLIKE-COMFYUI-TRANSLATION`、`ComfyUI-Bringing-Old-Photos-Back-to-Life`、`ComfyUI-N-Nodes`、`ComfyUI-nunchaku`、`comfyui-mixlab-nodes`（升级前）；
`Crystools-MonitorOnly`、`ComfyUI-Crystools-save`、`ComfyUI-IC-Light-Native`、`ComfyUI-segment-anything-2`、`ComfyUI-PuLID-Flux-Enhanced`（切换后去重/停维护）。

## 4. ComfyUI Manager

```text
--enable-manager
└── comfyui-manager
    ├── prestartup()
    ├── start()
    ├── Manager UI / API
    └── 自定义节点与依赖管理
```

`network_mode=public` 时启动会全量拉取 `api.comfy.org/nodes`，缓存写入 `user/__manager/cache/`。

## 5. 设备分支（CPU / GPU）

```text
main.py
└── comfy.model_management
    ├── 有卡（默认）→ get_torch_device() → cuda:0
    └── --cpu       → CPUState.CPU，模型/采样/VAE 走 CPU
```

当前服务器有 RTX 3090，生产环境 `comfyui2` 的 `torch.cuda.is_available()` 为 `True`，无需 `--cpu`。
`--cpu-vae` 只影响 VAE，不能代替 `--cpu`。

## 6. 注意力后端（Attention）

注意力后端由启动参数选择，不是模型目录、也不是普通自定义节点（SageAttention 安装位置见 [01-系统](01-系统.md)）。

```text
ComfyUI 节点 / 模型推理
└── comfy.ldm.modules.attention
    ├── 默认 PyTorch SDPA
    ├── Comfy Kitchen attention   ← 当前生产（--use-ck-attention，日志 "Using Comfy Kitchen attention"）
    ├── SageAttention 2.2.0（已安装，需 --use-sage-attention 启用；当前未启用）
    └── xformers（未装）
```

> 当前生产启动参数：`--enable-manager --use-ck-attention --listen 0.0.0.0 --port 8000`。
> ComfyUI v0.37.0 **原生支持** `--use-sage-attention`（`comfy/cli_args.py`，开关见 `model_management.sage_attention_enabled()`），但**装了 ≠ 启用**。
> 启用 SageAttention 后仍受模型 `head_dim` 限制：kernel 未覆盖时该次推理报错并自动回退，例如 `Unsupported head_dim: 160, using pytorch attention instead.`
> 优化项应与基础升级分开验收（见[升级手册](../手册/升级-v0.37.0.md) §7.2）。本机 3090（sm_86）独立进程已验证 `sageattn()` 实算可用。

## 7. 数据与路径

| 目录 | 职责 |
|---|---|
| `main.py` | 启动入口与参数处理 |
| `nodes.py` | 节点发现、导入、注册 |
| `comfy/` | 核心推理、设备与显存管理 |
| `comfy_extras/` `comfy_api_nodes/` | 官方内置 / API 节点 |
| `custom_nodes/` | 外部节点（`.disabled` 不加载） |
| `models/` | Checkpoint、VAE、LoRA 等（当前生产指向共享盘） |
| `input/` `output/` `temp/` | 输入、结果、临时文件 |
| `user/` | 用户配置、工作流、数据库 |
| `user/default/workflows/` | 原生「工作流」侧栏入口 |
| `my_workflows/` | 用户工作流（workspace-manager 专用） |
| `server.py` | Web / API / WebSocket 服务 |
| `execution.py` | 工作流执行与队列 |
