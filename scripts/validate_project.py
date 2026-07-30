#!/usr/bin/env python3
"""Validate a generated desktop-pet project's config and image assets."""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path

from PIL import Image


ROLES = {"idle", "run", "sneak", "crawl", "pounce", "sleep", "custom"}
SCRIPTS = {
    "edgePeek",
    "mouseHunt",
    "construction",
    "iconHeist",
    "snackSpill",
    "windowSit",
    "windowHide",
    "screenSmudge",
    "nap",
    "boss",
}


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project", type=Path)
    return parser.parse_args()


def main() -> None:
    project = parse_args().project.expanduser().resolve()
    config_path = project / "Resources" / "pet-config.json"
    errors: list[str] = []
    warnings: list[str] = []

    try:
        config = json.loads(config_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise SystemExit(f"error: cannot read {config_path}: {error}") from error

    for key in (
        "displayName",
        "platform",
        "bundleIdentifier",
        "characterFile",
        "startupPhrase",
        "menuIcon",
    ):
        if not isinstance(config.get(key), str) or not config[key].strip():
            errors.append(f"{key} must be a non-empty string")

    platform = config.get("platform")
    if platform not in {"macos", "windows"}:
        errors.append("platform must be macos or windows")
    elif platform == "macos":
        for required_path in (
            project / "Sources" / "DesktopPet" / "main.swift",
            project / "Scripts" / "build.py",
        ):
            if not required_path.is_file():
                errors.append(f"missing macOS template file: {required_path}")
    else:
        for required_path in (
            project / "DesktopPet" / "DesktopPet.csproj",
            project / "DesktopPet" / "MainWindow.xaml",
            project / "DesktopPet" / "MainWindow.xaml.cs",
            project / "Scripts" / "build.ps1",
        ):
            if not required_path.is_file():
                errors.append(f"missing Windows template file: {required_path}")

    bundle_id = config.get("bundleIdentifier", "")
    if isinstance(bundle_id, str) and not re.fullmatch(
        r"[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+", bundle_id
    ):
        errors.append("bundleIdentifier must be reverse-DNS style")

    character_file = config.get("characterFile", "")
    if isinstance(character_file, str) and not (
        project / "Resources" / character_file
    ).is_file():
        errors.append(f"characterFile does not exist: Resources/{character_file}")

    window = config.get("window")
    if not isinstance(window, dict):
        errors.append("window must be an object")
    else:
        for dimension in ("width", "height"):
            value = window.get(dimension)
            if not isinstance(value, (int, float)) or value <= 0:
                errors.append(f"window.{dimension} must be positive")

    enabled_scripts = config.get("enabledScripts")
    if not isinstance(enabled_scripts, list):
        errors.append("enabledScripts must be an array")
    else:
        unknown = sorted(set(enabled_scripts) - SCRIPTS)
        if unknown:
            errors.append(f"unknown enabledScripts: {', '.join(unknown)}")

    actions = config.get("actions")
    if not isinstance(actions, list) or not actions:
        errors.append("actions must be a non-empty array")
        actions = []

    ids: set[str] = set()
    canonical_roles: set[str] = set()
    for index, action in enumerate(actions):
        label = f"actions[{index}]"
        if not isinstance(action, dict):
            errors.append(f"{label} must be an object")
            continue
        action_id = action.get("id")
        role = action.get("role")
        if not isinstance(action_id, str) or not re.fullmatch(
            r"[a-z0-9][a-z0-9-]{0,63}", action_id
        ):
            errors.append(f"{label}.id is invalid")
            continue
        if action_id in ids:
            errors.append(f"duplicate action id: {action_id}")
        ids.add(action_id)
        if role not in ROLES:
            errors.append(f"{label}.role must be one of: {', '.join(sorted(ROLES))}")
        elif role != "custom":
            if role in canonical_roles:
                errors.append(f"duplicate canonical action role: {role}")
            canonical_roles.add(role)

        if not isinstance(action.get("title"), str) or not action["title"].strip():
            errors.append(f"{label}.title must be non-empty")
        duration = action.get("frameDuration")
        if not isinstance(duration, (int, float)) or duration <= 0:
            errors.append(f"{label}.frameDuration must be positive")
        for boolean_key in ("loops", "showInMenu"):
            if not isinstance(action.get(boolean_key), bool):
                errors.append(f"{label}.{boolean_key} must be boolean")

        static_path = project / "Resources" / "Actions" / f"{action_id}.png"
        animated_dir = (
            project / "Resources" / "Actions" / "Animated" / action_id
        )
        frame_paths = sorted(animated_dir.glob("frame-*.png"))
        uses_character_fallback = role == "idle" and isinstance(character_file, str)
        if not static_path.is_file() and not frame_paths and not uses_character_fallback:
            errors.append(f"action {action_id} has no PNG resource")
            continue

        if frame_paths:
            expected_names = [
                f"frame-{frame_index:02d}.png"
                for frame_index in range(1, len(frame_paths) + 1)
            ]
            if [path.name for path in frame_paths] != expected_names:
                errors.append(f"action {action_id} frame names must be contiguous")
            sizes = set()
            for frame_path in frame_paths:
                try:
                    with Image.open(frame_path) as image:
                        sizes.add(image.size)
                        if image.mode != "RGBA":
                            warnings.append(
                                f"{frame_path.relative_to(project)} is {image.mode}, not RGBA"
                            )
                except OSError as error:
                    errors.append(f"cannot read {frame_path}: {error}")
            if len(sizes) > 1:
                errors.append(f"action {action_id} frames do not share one canvas size")

    if "idle" not in canonical_roles:
        errors.append("one action must use the idle role")

    for warning in warnings:
        print(f"warning: {warning}")
    if errors:
        for error in errors:
            print(f"error: {error}")
        raise SystemExit(1)

    print(
        f"OK: {config.get('displayName')} ({platform}) with {len(actions)} action(s) "
        f"and {len(enabled_scripts)} enabled script(s)"
    )


if __name__ == "__main__":
    main()
