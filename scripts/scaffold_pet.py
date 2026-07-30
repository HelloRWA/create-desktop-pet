#!/usr/bin/env python3
"""Create a configurable native macOS or Windows desktop-pet project."""

from __future__ import annotations

import argparse
import json
import re
import shutil
from pathlib import Path


SKILL_DIR = Path(__file__).resolve().parent.parent
TEMPLATE_DIRS = {
    "macos": SKILL_DIR / "assets" / "templates" / "macos",
    "windows": SKILL_DIR / "assets" / "templates" / "windows",
}
MACOS_IMAGE_SUFFIXES = {
    ".png",
    ".jpg",
    ".jpeg",
    ".webp",
    ".heic",
    ".tif",
    ".tiff",
    ".gif",
    ".svg",
}
WINDOWS_IMAGE_SUFFIXES = {
    ".png",
    ".jpg",
    ".jpeg",
    ".gif",
    ".bmp",
    ".tif",
    ".tiff",
}


def slugify(value: str) -> str:
    slug = re.sub(r"[^a-z0-9]+", "-", value.lower()).strip("-")
    return slug or "desktop-pet"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Scaffold a native macOS or Windows desktop pet."
    )
    parser.add_argument(
        "--platform",
        choices=sorted(TEMPLATE_DIRS),
        default="macos",
        help="Native target platform; defaults to macos.",
    )
    parser.add_argument("--name", required=True, help="App and character display name.")
    parser.add_argument("--image", required=True, type=Path, help="Character image path.")
    parser.add_argument("--output", required=True, type=Path, help="New project directory.")
    parser.add_argument("--bundle-id", help="App identifier stored in shared config.")
    parser.add_argument("--menu-icon", default="✨", help="Menu-bar emoji or short text.")
    parser.add_argument(
        "--startup-phrase",
        default="我来桌面玩啦！",
        help="Phrase shown when the pet starts.",
    )
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    image = args.image.expanduser().resolve()
    output = args.output.expanduser().resolve()

    if not image.is_file():
        raise SystemExit(f"error: image does not exist: {image}")
    suffix = image.suffix.lower()
    supported_suffixes = (
        WINDOWS_IMAGE_SUFFIXES
        if args.platform == "windows"
        else MACOS_IMAGE_SUFFIXES
    )
    if suffix not in supported_suffixes:
        supported = ", ".join(sorted(supported_suffixes))
        raise SystemExit(f"error: unsupported image type {suffix}; use one of: {supported}")
    if output.exists():
        raise SystemExit(f"error: output already exists: {output}")

    output.parent.mkdir(parents=True, exist_ok=True)
    shutil.copytree(TEMPLATE_DIRS[args.platform], output)

    resources = output / "Resources"
    for placeholder_name in ("character.svg", "character.png"):
        placeholder = resources / placeholder_name
        if placeholder.exists():
            placeholder.unlink()
    character_name = f"character{suffix}"
    shutil.copy2(image, resources / character_name)

    config_path = resources / "pet-config.json"
    config = json.loads(config_path.read_text(encoding="utf-8"))
    config.update(
        {
            "displayName": args.name,
            "platform": args.platform,
            "bundleIdentifier": args.bundle_id
            or f"com.example.{slugify(args.name)}",
            "menuIcon": args.menu_icon,
            "startupPhrase": args.startup_phrase,
            "characterFile": character_name,
        }
    )
    config_path.write_text(
        json.dumps(config, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )

    print(output)
    if args.platform == "windows":
        print(
            "Next on Windows: powershell -ExecutionPolicy Bypass "
            f"-File \"{output / 'Scripts' / 'build.ps1'}\""
        )
    else:
        print(f"Next on macOS: python3 {output / 'Scripts' / 'build.py'}")


if __name__ == "__main__":
    main()
