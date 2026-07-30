# Create Desktop Pet

[简体中文](README.md) · **English**

Turn your own photo, illustration, or character design into a native macOS or
Windows desktop pet. It can roam across the desktop, play frame animations,
respond to clicks and dragging, and perform safe visual mischief such as
pretending to steal an icon, spilling snacks, or smudging the screen.

This repository is also a Codex Skill. Codex can scaffold a project from a
character image, import actions, validate assets, and build a `.app` or `.exe`.

## Features

- Use your own PNG, photo, illustration, frame directory, or sprite sheet
- Native macOS AppKit and Windows C# WPF templates
- Transparent always-on-top window, roaming, dragging, click, and double-click
- Configurable dialogue, window size, mischief frequency, and enabled scenes
- Idle, run, sneak, crawl, pounce, sleep, and arbitrary custom actions
- Sprite-sheet slicing, chroma-key removal, canvas normalization, and stable
  character anchors
- Menu-bar or system-tray controls
- Never moves real files, mutates other windows, reads keys, or controls the
  real pointer

## Platform Requirements

| Platform | Runtime | Build tools | Output |
|---|---|---|---|
| macOS | macOS 13+ | Xcode Command Line Tools | `dist/<name>.app` |
| Windows | Windows 10/11 | .NET 8 SDK and PowerShell | `dist/win-x64/DesktopPet.exe` |

Windows produces a smaller framework-dependent build by default, which requires
the .NET 8 Desktop Runtime. Add `-SelfContained` to bundle the runtime.

## Install as a Codex Skill

Clone the repository into the Codex Skills directory:

```bash
git clone https://github.com/<owner>/create-desktop-pet.git \
  "${CODEX_HOME:-$HOME/.codex}/skills/create-desktop-pet"
```

Then invoke it in Codex:

```text
Use $create-desktop-pet to turn my character image into a Windows desktop pet.
```

See [SKILL.md](SKILL.md) for the complete agent workflow.

## Dependencies

Project scaffolding uses only the Python standard library. Action import and
image validation require Python 3.10+ and Pillow:

```bash
python3 -m pip install -r scripts/requirements.txt
```

## Quick Start

### Create a macOS project

```bash
python3 scripts/scaffold_pet.py \
  --platform macos \
  --name "My Desktop Pet" \
  --image /absolute/path/character.png \
  --output /absolute/path/my-desktop-pet \
  --bundle-id com.example.my-desktop-pet \
  --menu-icon "🐾"
```

### Create a Windows project

```bash
python3 scripts/scaffold_pet.py \
  --platform windows \
  --name "My Desktop Pet" \
  --image /absolute/path/character.png \
  --output /absolute/path/my-desktop-pet \
  --menu-icon "🐾"
```

The scaffold command refuses to overwrite an existing output directory.

## Add Actions

### Import an ordered frame directory

Images are sorted by filename, placed on equal transparent canvases, and
anchored to the bottom center:

```bash
python3 scripts/add_action.py \
  --project /absolute/path/my-desktop-pet \
  --id walk \
  --title "Walk" \
  --role run \
  --source /absolute/path/walk-frames \
  --frame-duration 0.105
```

### Import a 3×2 sprite sheet

```bash
python3 scripts/add_action.py \
  --project /absolute/path/my-desktop-pet \
  --id wave \
  --title "Wave" \
  --role custom \
  --source /absolute/path/wave-sheet.png \
  --grid 3x2 \
  --frame-count 6 \
  --chroma "#00ff00" \
  --frame-duration 0.12 \
  --once
```

Add `--preserve-canvas` for jumps, rolls, or other actions where the character
must move within the frame. See the
[configuration reference](references/configuration.md) for action roles and
fields.

## Validate a Project

```bash
python3 scripts/validate_project.py /absolute/path/my-desktop-pet
```

The validator checks:

- configuration fields and platform template files;
- action IDs, roles, and resources;
- contiguous frame numbering;
- consistent canvas dimensions;
- the required `idle` action.

## Build

### macOS

```bash
python3 /absolute/path/my-desktop-pet/Scripts/build.py
```

### Windows x64

```powershell
powershell -ExecutionPolicy Bypass `
  -File C:\path\my-desktop-pet\Scripts\build.ps1
```

Windows ARM64:

```powershell
powershell -ExecutionPolicy Bypass `
  -File C:\path\my-desktop-pet\Scripts\build.ps1 `
  -Runtime win-arm64
```

Bundle the .NET runtime:

```powershell
powershell -ExecutionPolicy Bypass `
  -File C:\path\my-desktop-pet\Scripts\build.ps1 `
  -SelfContained
```

See the [platform reference](references/platforms.md) for platform differences
and supported image formats.

## Action Roles

| Role | Purpose |
|---|---|
| `idle` | Required fallback and stationary action |
| `run` | Automatic desktop roaming |
| `sneak` | Edge peeking and cautious movement |
| `crawl` | Low movement and window hiding |
| `pounce` | Click, jump, and Boss interactions |
| `sleep` | Pause and nap scenes |
| `custom` | Any number of custom menu actions |

If a role is missing, the application falls back to `idle`, so a project can
run with only one character image.

## Repository Layout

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

## Privacy and Safety

- The Skill template contains no user photos or private assets.
- User images are copied only into the requested generated project.
- Icons, snacks, and smudges are drawn visual substitutes.
- The application never moves or deletes real files.
- It never reads keyboard input or takes control of the real pointer.
- Do not publish photos of people, especially children, without explicit
  permission.

