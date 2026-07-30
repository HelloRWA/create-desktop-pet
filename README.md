# Create Desktop Pet

**简体中文** · [English](README-en.md)

把自己的照片、插画或角色设定制作成原生 macOS / Windows 桌面宠物。
它可以在桌面移动、播放逐帧动作、响应点击与拖动，并通过安全的视觉替身完成
“偷图标”“撒零食”“擦花屏幕”等捣蛋表演。

本仓库同时是一个 Codex Skill。Codex 可以根据角色图片生成项目、导入动作、
校验素材并构建 `.app` 或 `.exe`。

## 功能

- 使用用户自己的 PNG、照片、插画、动作帧目录或精灵表
- 原生 macOS AppKit 和 Windows C# WPF 模板
- 透明置顶窗口、自动移动、拖动、单击和双击互动
- 自定义对白、窗口尺寸、捣蛋频率和启用场景
- 待机、行走、潜行、爬行、扑击、睡觉及任意自定义动作
- 自动切分精灵表、去除色键背景、统一透明画布和固定角色锚点
- 菜单栏或系统托盘控制
- 不移动真实文件、不修改其他窗口、不读取键盘、不控制真实鼠标

## 平台要求

| 平台 | 运行要求 | 构建要求 | 输出 |
|---|---|---|---|
| macOS | macOS 13+ | Xcode Command Line Tools | `dist/<名称>.app` |
| Windows | Windows 10/11 | .NET 8 SDK、PowerShell | `dist/win-x64/DesktopPet.exe` |

Windows 默认生成依赖 .NET 8 Desktop Runtime 的轻量版本。构建时增加
`-SelfContained` 可以把运行时一起打包。

## 安装为 Codex Skill

将仓库克隆到 Codex Skills 目录：

```bash
git clone https://github.com/<owner>/create-desktop-pet.git \
  "${CODEX_HOME:-$HOME/.codex}/skills/create-desktop-pet"
```

然后在 Codex 中使用：

```text
使用 $create-desktop-pet，把我的角色图片制作成 Windows 桌面宠物。
```

Skill 的完整执行规范见 [SKILL.md](SKILL.md)。

## 准备依赖

项目脚手架只使用 Python 标准库。动作导入和图片校验需要 Python 3.10+
及 Pillow：

```bash
python3 -m pip install -r scripts/requirements.txt
```

## 快速开始

### 生成 macOS 项目

```bash
python3 scripts/scaffold_pet.py \
  --platform macos \
  --name "我的桌宠" \
  --image /绝对路径/character.png \
  --output /绝对路径/my-desktop-pet \
  --bundle-id com.example.my-desktop-pet \
  --menu-icon "🐾"
```

### 生成 Windows 项目

```bash
python3 scripts/scaffold_pet.py \
  --platform windows \
  --name "我的桌宠" \
  --image /绝对路径/character.png \
  --output /绝对路径/my-desktop-pet \
  --menu-icon "🐾"
```

脚手架不会覆盖已经存在的输出目录。

## 添加动作

### 导入逐帧图片目录

目录中的图片会按文件名排序，统一为透明画布并固定底部中心锚点：

```bash
python3 scripts/add_action.py \
  --project /绝对路径/my-desktop-pet \
  --id walk \
  --title "散步" \
  --role run \
  --source /绝对路径/walk-frames \
  --frame-duration 0.105
```

### 导入 3×2 精灵表

```bash
python3 scripts/add_action.py \
  --project /绝对路径/my-desktop-pet \
  --id wave \
  --title "挥手" \
  --role custom \
  --source /绝对路径/wave-sheet.png \
  --grid 3x2 \
  --frame-count 6 \
  --chroma "#00ff00" \
  --frame-duration 0.12 \
  --once
```

跳跃、翻滚等需要保留角色在画布中位移的动作，请增加
`--preserve-canvas`。动作角色和配置字段详见
[配置参考](references/configuration.md)。

## 校验项目

```bash
python3 scripts/validate_project.py /绝对路径/my-desktop-pet
```

校验器会检查：

- 配置字段与平台模板是否匹配
- 动作 ID、角色和资源是否完整
- 帧编号是否连续
- 所有动画帧是否使用相同画布尺寸
- 是否存在必需的 `idle` 动作

## 构建

### macOS

```bash
python3 /绝对路径/my-desktop-pet/Scripts/build.py
```

### Windows x64

```powershell
powershell -ExecutionPolicy Bypass `
  -File C:\path\my-desktop-pet\Scripts\build.ps1
```

Windows ARM64：

```powershell
powershell -ExecutionPolicy Bypass `
  -File C:\path\my-desktop-pet\Scripts\build.ps1 `
  -Runtime win-arm64
```

打包 .NET 运行时：

```powershell
powershell -ExecutionPolicy Bypass `
  -File C:\path\my-desktop-pet\Scripts\build.ps1 `
  -SelfContained
```

平台差异和图片格式支持见[平台参考](references/platforms.md)。

## 配置动作角色

| 角色 | 用途 |
|---|---|
| `idle` | 必需的待机与兜底动作 |
| `run` | 桌面自动移动 |
| `sneak` | 探头和潜行 |
| `crawl` | 低姿态移动和捉迷藏 |
| `pounce` | 点击、跳跃和 Boss 互动 |
| `sleep` | 暂停和装睡 |
| `custom` | 任意数量的菜单自定义动作 |

缺少某个动作角色时，程序会自动使用 `idle`，所以只提供一张图片也能运行。

## 目录结构

```text
create-desktop-pet/
├── SKILL.md
├── README.md
├── README-en.md
├── agents/
├── assets/templates/
│   ├── macos/
│   └── windows/
├── references/
└── scripts/
    ├── scaffold_pet.py
    ├── add_action.py
    └── validate_project.py
```

## 隐私与安全

- Skill 模板不包含用户照片或私人素材
- 用户图片只会复制到其指定的生成项目
- “图标”“零食”“手印”等均为绘制出来的视觉替身
- 不移动或删除真实文件
- 不读取键盘内容
- 不接管真实鼠标
- 未经明确许可，不应公开包含人物、尤其是儿童的照片

