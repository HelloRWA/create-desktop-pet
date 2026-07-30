#!/usr/bin/env python3
"""Build and ad-hoc sign the generated native macOS desktop pet."""

from __future__ import annotations

import json
import os
import plistlib
import shutil
import subprocess
import sys
from pathlib import Path


PROJECT_DIR = Path(__file__).resolve().parent.parent
CONFIG_PATH = PROJECT_DIR / "Resources" / "pet-config.json"
SOURCE_PATH = PROJECT_DIR / "Sources" / "DesktopPet" / "main.swift"
BUILD_DIR = PROJECT_DIR / "build"
DIST_DIR = PROJECT_DIR / "dist"


def fail(message: str) -> None:
    raise SystemExit(f"error: {message}")


def load_config() -> dict:
    try:
        config = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        fail(f"cannot read {CONFIG_PATH}: {error}")
    return config


def run(command: list[str]) -> None:
    subprocess.run(command, check=True)


def main() -> None:
    if sys.platform != "darwin":
        fail("building the .app requires macOS")

    config = load_config()
    display_name = str(config.get("displayName", "")).strip()
    if not display_name or "/" in display_name:
        fail("displayName must be non-empty and cannot contain '/'")

    bundle_id = str(config.get("bundleIdentifier", "")).strip()
    version = str(config.get("version", "1.0.0")).strip()
    executable_name = "DesktopPet"
    app_bundle = DIST_DIR / f"{display_name}.app"
    contents_dir = app_bundle / "Contents"
    macos_dir = contents_dir / "MacOS"
    resources_dir = contents_dir / "Resources"
    module_cache = BUILD_DIR / "ModuleCache"

    if app_bundle.exists():
        shutil.rmtree(app_bundle)
    macos_dir.mkdir(parents=True)
    resources_dir.mkdir(parents=True)
    module_cache.mkdir(parents=True, exist_ok=True)

    sdk_path = subprocess.check_output(
        ["xcrun", "--sdk", "macosx", "--show-sdk-path"],
        text=True,
    ).strip()
    swiftc = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True).strip()

    run(
        [
            swiftc,
            "-swift-version",
            "5",
            "-parse-as-library",
            "-sdk",
            sdk_path,
            "-module-cache-path",
            str(module_cache),
            str(SOURCE_PATH),
            "-o",
            str(macos_dir / executable_name),
            "-framework",
            "AppKit",
            "-framework",
            "QuartzCore",
        ]
    )

    shutil.copytree(PROJECT_DIR / "Resources", resources_dir, dirs_exist_ok=True)
    info = {
        "CFBundleDevelopmentRegion": "en",
        "CFBundleDisplayName": display_name,
        "CFBundleExecutable": executable_name,
        "CFBundleIdentifier": bundle_id,
        "CFBundleInfoDictionaryVersion": "6.0",
        "CFBundleName": display_name,
        "CFBundlePackageType": "APPL",
        "CFBundleShortVersionString": version,
        "CFBundleVersion": str(config.get("buildNumber", "1")),
        "LSMinimumSystemVersion": str(config.get("minimumMacOS", "13.0")),
        "LSUIElement": True,
        "NSHighResolutionCapable": True,
    }
    with (contents_dir / "Info.plist").open("wb") as handle:
        plistlib.dump(info, handle, sort_keys=True)

    run(["codesign", "--force", "--deep", "--sign", "-", str(app_bundle)])
    print(app_bundle)


if __name__ == "__main__":
    main()
