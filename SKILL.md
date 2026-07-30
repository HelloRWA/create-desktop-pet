---
name: create-desktop-pet
description: Create a safe, native macOS or Windows desktop pet from a user's own character image, photo, illustration, static poses, frame directories, or sprite sheets. Use when Codex needs to scaffold, customize, validate, or build a transparent always-on-top desktop companion for AppKit or C# WPF; configure its identity, dialogue, window size, mischief frequency, enabled scenes, or arbitrary action types; generate or import consistent animation frames; or turn a character into a reusable `.app` or `.exe` without moving real files or controlling the real mouse.
---

# Create Desktop Pet

Build a configurable native desktop companion from user-owned or user-authorized
character art. Use AppKit for macOS and C# WPF for Windows. Keep the generated
project separate from this skill.

## Dependency Check

The scaffold and native build use only the Python standard library. Frame import
and project image validation require Pillow. Test with
`python3 -c "import PIL"`; if it is missing, request permission before installing
`scripts/requirements.txt` into the user's chosen environment.

## Workflow

1. Choose `macos` or `windows`, then locate the source character image. Target
   macOS 13+ or Windows 10/11 with .NET 8. Read
   [platforms.md](references/platforms.md) for platform-specific requirements.
   If the user wants new character or action art, generate it with the
   environment's image-generation capability and preserve identity, outfit,
   proportions, and viewing angle.
2. Scaffold a project:

   ```bash
   python3 scripts/scaffold_pet.py \
     --platform windows \
     --name "Pet Name" \
     --image /absolute/path/character.png \
     --output /absolute/path/pet-project \
     --bundle-id com.example.pet-name \
     --menu-icon "🐾"
   ```

3. Add each requested action with `scripts/add_action.py`. Accept a single
   image, an ordered frame directory, or a sprite sheet. Use lowercase stable
   IDs. Use `--grid COLSxROWS` for a sheet and `--chroma '#00ff00'` when the
   background must be removed.
4. Edit `Resources/pet-config.json` for dialogue, size, enabled scenes, and app
   metadata. Read [configuration.md](references/configuration.md) before
   changing action roles or scene IDs.
5. Validate before building:

   ```bash
   python3 scripts/validate_project.py /absolute/path/pet-project
   ```

6. Build on the target platform.

   On macOS:

   ```bash
   python3 /absolute/path/pet-project/Scripts/build.py
   ```

   On Windows:

   ```powershell
   powershell -ExecutionPolicy Bypass -File C:\path\pet-project\Scripts\build.ps1
   ```

   Find the result in `dist/<displayName>.app` on macOS or
   `dist/win-x64/DesktopPet.exe` on Windows. Launch it only when the user asks
   to run or preview the GUI.

## Import Actions

For an ordered frame directory:

```bash
python3 scripts/add_action.py \
  --project /absolute/path/pet-project \
  --id tiptoe \
  --title "踮脚走" \
  --role sneak \
  --source /absolute/path/tiptoe-frames \
  --frame-duration 0.14
```

For a 3-by-2 sprite sheet:

```bash
python3 scripts/add_action.py \
  --project /absolute/path/pet-project \
  --id wave \
  --title "挥手" \
  --role custom \
  --source /absolute/path/wave-sheet.png \
  --grid 3x2 \
  --frame-count 6 \
  --chroma '#00ff00' \
  --frame-duration 0.12 \
  --once
```

Use `--preserve-canvas` for actions whose subject intentionally moves within
the frame, such as jumping or rolling. Other actions are trimmed, grounded,
centered, and placed on equal transparent canvases to prevent frame jitter.

## Action Art Rules

- Prefer transparent PNG frames. Use a flat chroma background only when direct
  transparency is unavailable.
- Keep one character, outfit, scale, camera, lighting, and art style across
  every frame.
- Use six frames as a practical default. More frames are supported when the
  motion needs them.
- Make grounded actions alternate limbs and preserve foot contact. Preserve the
  shared canvas for airborne actions.
- Inspect generated sheets before import. Do not assume cell order, anatomy, or
  transparency is correct.

## Safety and Privacy

- Never bundle a user's source image into this skill or an open-source template.
  Copy it only into the project they requested.
- Keep mischief theatrical: draw substitute icons and non-interactive overlays.
  Do not move real files, mutate other windows, read keystrokes, or control the
  real pointer.
- Preserve unrelated files in an existing output directory. The scaffold script
  intentionally refuses to overwrite an existing path.
- Treat photos of people, especially children, as private unless the user
  explicitly asks to publish those exact assets.

## Verification

Require all of the following:

- Skill validation succeeds.
- Project validation reports `OK`.
- All animated frames share one canvas size and contiguous `frame-XX.png`
  numbering.
- The native Swift build succeeds for macOS, or the WPF project builds with the
  .NET 8 Windows target.
- No personal source images or rendered media are present in the reusable skill
  package.
