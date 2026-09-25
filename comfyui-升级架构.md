# ComfyUI 升级架构

> 目标：把生产 `ComfyUI v0.33.1`（env `comfyui`）升级到 `v0.37.0`（env `comfyui2` / 目录 `ComfyUI2`），
> 采用**双环境并行、验证后再切换**的方式，旧的目录与环境全程保留以便秒级回滚。
> 整理时间：2026-09-25

## 0. 升级架构树

```text
/home/linux/
├── start_comfyui.sh                    # 入口：切换时 conda activate comfyui → comfyui2
│
├── ComfyUI/            (生产)           ├── ComfyUI2/          (新，待切换)
│   ├── v0.33.1                          │   ├── v0.37.0
│   ├── custom_nodes/  33 节点           │   ├── custom_nodes/  78 节点（5 禁用）
│   ├── models/        本机模型          │   ├── models/        共享盘软链 ×250
│   ├── my_workflows/                    │   ├── my_workflows/
│   └── user/                            │   └── user/default/workflows/  ← 相对软链
│                                        │
└── anaconda3/envs/
    ├── comfyui/        torch 2.13.0+cu130        # 生产环境（不动）
    └── comfyui2/       torch 2.14.0+cu130        # 新环境（Py3.13 / numpy 2.5.3 / SageAttention 2.2.0）

切换 = systemctl stop comfyui
       → mv ComfyUI  ComfyUI-v0.33.1-<ts>
       → mv ComfyUI2 ComfyUI
       → start_comfyui.sh 改 activate comfyui2
       → systemctl start comfyui
回滚 = 反向 mv 回旧目录 + 恢复旧脚本
```

## 1. 目标与版本矩阵

| 维度 | 生产（旧） | 新 | 说明 |
|---|---|---|---|
| ComfyUI | `v0.33.1` | `v0.37.0` | 源码独立 clone |
| Python | 3.13 | 3.13 | 官方 baseline |
| torch | `2.13.0+cu130` | `2.14.0+cu130` | 官方不锁版本，装到当时最新 |
| torchvision | 0.28 | `0.29.0+cu130` | 随 torch |
| numpy | 2.x | `2.5.3` | 用约束文件锁死 |
| SageAttention | 未装 | `2.2.0` | 需与 torch 2.14 同版编译 |
| 节点 | 33 | 78（5 禁用） | 补齐主清单 |
| 模型 | 本机目录 | 共享盘软链 ×250 | 不迁移、不复制 |
| 环境 | `comfyui` | `comfyui2` | 旧环境不动 |

## 2. 双环境并行架构

```text
共享：/public/comfyui/shared/（模型、工作流——唯一真源）
        │
        ├──► ComfyUI/models/*  ──create_symlinks.sh──►  共享盘
        │    env: comfyui   (torch 2.13.0+cu130)
        │
        └──► ComfyUI2/models/* ──软链──────────────────►  共享盘
             env: comfyui2  (torch 2.14.0+cu130 / SageAttention 2.2.0)
```

- 两个环境**物理隔离**，互不污染；升级只在 `comfyui2` 内进行。
- 旧环境 `comfyui` 与 `ComfyUI/` 全程不动，是回滚前提。
- 模型不迁移；新环境用软链接入共享盘。

## 3. 节点迁移架构

```text
custom_nodes.list.full（77 repo，主清单）
        │
        ▼
install_custom_nodes2.sh   ENV=comfyui2  DEST=/home/linux/ComfyUI2
        ├── 跳过已存在 / .disabled / ComfyUI-Manager
        └── git clone --depth 1 缺失节点
        ▼
install_deps_missing.sh    PIP_CONSTRAINT 锁 numpy==2.5.3
        ├── 逐节点补依赖（blend-modes、lpips、transparent-background …）
        ├── 任何节点想降 numpy → 直接 FAIL（识别不兼容）
        └── torch/numpy/torchvision 全程不变
        ▼
5 个禁用（改名 .disabled，nodes.py 跳过）
        ComfyUI-nunchaku / comfyui-mixlab-nodes / AIGODLIKE-COMFYUI-TRANSLATION
        ComfyUI-Bringing-Old-Photos-Back-to-Life / ComfyUI-N-Nodes
        ▼
结果：零 IMPORT FAILED
```

## 4. 模型接入架构

```text
/public/comfyui/shared/models/        （真源）
        │ 软链 ×250
        ▼
ComfyUI2/models/{checkpoints,loras,vae,controlnet,clip_vision,...}
```

不复制、不占双倍空间；`/public` 掉线时软链失效但不影响应用启动。

## 5. 工作流接入架构

```text
/public/.../ (旧数据)
   ├── my_workflows/          ← workspace-manager 读取
   └── user/default/workflows/ ← 原生「工作流」侧栏读取

ComfyUI2/my_workflows/                （迁移来）
   ▲ 相对软链 ../../../my_workflows/<name>
   └── ComfyUI2/user/default/workflows/<name>
```

关键：**必须用相对软链**（`../../../my_workflows/<name>`）。若用绝对路径 `/home/linux/ComfyUI2/...`，第 8 章 `mv ComfyUI2 ComfyUI` 后全部失效。

## 6. 依赖与约束

| 约束 | 做法 |
|---|---|
| 锁 numpy | `PIP_CONSTRAINT=/tmp/comfyui2-constraints.txt`（`numpy==2.5.3`） |
| 不降 torch | 装完复查仍为 `2.14.0+cu130`，被降级则回退并放弃该节点 |
| pillow | 需 `>=12.1.0`（`rembg`/`transparent-background`） |
| moviepy | 无人依赖且与 pillow 冲突 → 卸载 |
| hydra-core | 装后同时救活 `ComfyUI-SAM2` 与 `ComfyUI-Impact-Pack` |

## 7. 切换 / 回滚架构

```text
切换（第 8 章）
  stop comfyui
  mv ComfyUI  → ComfyUI-v0.33.1-<ts>      # 只改名，不删
  mv ComfyUI2 → ComfyUI
  cp start_comfyui.sh → start_comfyui-v0.33.1-<ts>.sh
  sed -i 's/activate comfyui$/activate comfyui2/' start_comfyui.sh
  start comfyui
  验证：curl --noproxy '*' :8000/system_stats ｜ git describe = v0.37.0

回滚（第 9 章）
  stop comfyui
  mv ComfyUI → ComfyUI-v0.37.0-failed-<ts>
  mv ComfyUI-v0.33.1-<ts> → ComfyUI
  cp start_comfyui-v0.33.1-<ts>.sh → start_comfyui.sh
  start comfyui
```

前提：旧目录只改名不删除；旧 env `comfyui` 不动。

## 8. 风险与注意

1. 官方不锁版本；预编译扩展必须与 torch 同版，升级 torch 需同步重编。
2. 节点依赖常带 `numpy<2`、旧 torch、`xformers` 等约束；每批装完复查 torch + `pip check`。
3. `transformers` 版本敏感（实测 5.17.0），Joy_caption、SUPIR 等可能需单独 pin。
4. `ComfyUI-Impact-Pack` 依赖 `ComfyUI-SAM2` 自带 `sam2` 包（需 `hydra-core`）；禁用 SAM2 会连带 Impact-Pack 失效。
5. 工作流 schema 可能从 v0.33.1 → v0.37.0 有变，必须用真实生产工作流回归。
6. `Restart=on-failure`：新版崩溃会被反复拉起，排查前先 `systemctl stop comfyui`。
7. 新环境装完把 `pip freeze` 存备份目录；`login/` 与 `.git` 都要迁移。

> 详细操作步骤见《ComfyUI-v0.37.0-升级规划.md》；系统与目录职责见《Ubuntu 系统架构》《ComfyUI 应用架构》。
