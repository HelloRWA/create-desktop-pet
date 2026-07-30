# Platform Reference

## macOS

- Target macOS 13 or newer.
- Use the AppKit template in `assets/templates/macos`.
- Require Xcode Command Line Tools, including `swiftc`, `xcrun`, and `codesign`.
- Build with `python3 Scripts/build.py`.
- Produce `dist/<displayName>.app` with an ad-hoc signature.
- Accept PNG, JPEG, WebP, HEIC, TIFF, GIF, or SVG character images. Prefer a
  transparent PNG for predictable visual bounds.

## Windows

- Target Windows 10 or 11.
- Use the C# WPF template in `assets/templates/windows`.
- Require the .NET 8 SDK to build. A framework-dependent output also requires
  the .NET 8 Desktop Runtime on the destination PC.
- Build x64 with:

  ```powershell
  powershell -ExecutionPolicy Bypass -File Scripts\build.ps1
  ```

- Build ARM64 with `-Runtime win-arm64`.
- Add `-SelfContained` to bundle the runtime at the cost of a much larger
  output.
- Produce `dist\<runtime>\DesktopPet.exe`.
- Accept PNG, JPEG, GIF, BMP, or TIFF character images. Prefer transparent PNG;
  native WPF does not load SVG or WebP without extra libraries.

## Shared behavior

Both templates load the same `pet-config.json` schema and action folders. Both
provide:

- a transparent always-on-top pet window;
- click, double-click, and drag interactions;
- automatic edge-to-edge roaming and action playback;
- menu-bar or system-tray controls;
- safe visual mischief that does not move files, alter other app windows, read
  keys, or control the real pointer.

macOS can draw non-interactive effects across the screen. The Windows template
keeps scene decorations inside the pet window for simpler permission and
security behavior.
