#!/usr/bin/env python3
"""Import a static pose, frame directory, or sprite sheet as a pet action."""

from __future__ import annotations

import argparse
import json
import re
import shutil
from pathlib import Path

from PIL import Image


ROLES = ("idle", "run", "sneak", "crawl", "pounce", "sleep", "custom")
IMAGE_SUFFIXES = {".png", ".jpg", ".jpeg", ".webp", ".tif", ".tiff"}
ALPHA_THRESHOLD = 8
PADDING = 16


def parse_grid(value: str) -> tuple[int, int]:
    match = re.fullmatch(r"(\d+)x(\d+)", value.lower())
    if not match:
        raise argparse.ArgumentTypeError("grid must look like COLSxROWS, for example 3x2")
    columns, rows = map(int, match.groups())
    if columns < 1 or rows < 1:
        raise argparse.ArgumentTypeError("grid dimensions must be positive")
    return columns, rows


def parse_hex_color(value: str) -> tuple[int, int, int]:
    match = re.fullmatch(r"#?([0-9a-fA-F]{6})", value)
    if not match:
        raise argparse.ArgumentTypeError("color must be a six-digit hex value")
    raw = match.group(1)
    return tuple(int(raw[index : index + 2], 16) for index in (0, 2, 4))


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", required=True, type=Path)
    parser.add_argument("--id", required=True, help="Lowercase action id.")
    parser.add_argument("--title", required=True, help="Menu title.")
    parser.add_argument("--role", required=True, choices=ROLES)
    parser.add_argument(
        "--source",
        required=True,
        type=Path,
        help="A static image, sprite sheet, or directory of ordered frame images.",
    )
    parser.add_argument(
        "--grid",
        type=parse_grid,
        help="Treat a source image as a sprite sheet with COLSxROWS cells.",
    )
    parser.add_argument("--frame-count", type=int, help="Limit sprite-sheet frame count.")
    parser.add_argument("--frame-duration", type=float, default=0.14)
    parser.add_argument("--once", action="store_true", help="Do not loop the animation.")
    parser.add_argument("--hide-menu", action="store_true")
    parser.add_argument(
        "--chroma",
        type=parse_hex_color,
        help="Make pixels near this RGB color transparent, for example #00ff00.",
    )
    parser.add_argument("--tolerance", type=int, default=70)
    parser.add_argument(
        "--preserve-canvas",
        action="store_true",
        help="Keep a shared frame canvas; useful for jumps and large translations.",
    )
    return parser.parse_args()


def remove_chroma(
    image: Image.Image,
    color: tuple[int, int, int] | None,
    tolerance: int,
) -> Image.Image:
    rgba = image.convert("RGBA")
    if color is None:
        return rgba
    output = Image.new("RGBA", rgba.size, (0, 0, 0, 0))
    source_pixels = rgba.load()
    output_pixels = output.load()
    tolerance_squared = tolerance * tolerance
    for y in range(rgba.height):
        for x in range(rgba.width):
            red, green, blue, alpha = source_pixels[x, y]
            distance = (
                (red - color[0]) ** 2
                + (green - color[1]) ** 2
                + (blue - color[2]) ** 2
            )
            output_pixels[x, y] = (
                red,
                green,
                blue,
                0 if distance <= tolerance_squared else alpha,
            )
    return output


def visible_bounds(image: Image.Image) -> tuple[int, int, int, int]:
    alpha = image.getchannel("A")
    mask = alpha.point(lambda value: 255 if value > ALPHA_THRESHOLD else 0)
    bounds = mask.getbbox()
    if bounds is None:
        raise SystemExit("error: a frame has no visible pixels after transparency cleanup")
    return bounds


def load_frames(source: Path, grid: tuple[int, int] | None) -> list[Image.Image]:
    if source.is_dir():
        paths = sorted(
            path for path in source.iterdir() if path.suffix.lower() in IMAGE_SUFFIXES
        )
        if not paths:
            raise SystemExit(f"error: no supported images found in {source}")
        return [Image.open(path).convert("RGBA") for path in paths]

    if not source.is_file():
        raise SystemExit(f"error: source does not exist: {source}")
    if source.suffix.lower() not in IMAGE_SUFFIXES:
        raise SystemExit(f"error: unsupported source image: {source}")

    image = Image.open(source).convert("RGBA")
    if grid is None:
        return [image]

    columns, rows = grid
    if image.width % columns or image.height % rows:
        raise SystemExit("error: sprite-sheet dimensions must divide evenly by the grid")
    cell_width = image.width // columns
    cell_height = image.height // rows
    frames = []
    for row in range(rows):
        for column in range(columns):
            left = column * cell_width
            top = row * cell_height
            frames.append(
                image.crop((left, top, left + cell_width, top + cell_height))
            )
    return frames


def normalize_frames(
    frames: list[Image.Image],
    preserve_canvas: bool,
) -> list[Image.Image]:
    bounds = [visible_bounds(frame) for frame in frames]
    if preserve_canvas:
        width = max(frame.width for frame in frames)
        height = max(frame.height for frame in frames)
        normalized = []
        for frame in frames:
            canvas = Image.new("RGBA", (width, height), (0, 0, 0, 0))
            canvas.alpha_composite(
                frame,
                ((width - frame.width) // 2, height - frame.height),
            )
            normalized.append(canvas)
        return normalized

    width = max(right - left for left, _, right, _ in bounds) + PADDING * 2
    height = max(bottom - top for _, top, _, bottom in bounds) + PADDING * 2
    normalized = []
    for frame, frame_bounds in zip(frames, bounds, strict=True):
        subject = frame.crop(frame_bounds)
        canvas = Image.new("RGBA", (width, height), (0, 0, 0, 0))
        canvas.alpha_composite(
            subject,
            ((width - subject.width) // 2, height - PADDING - subject.height),
        )
        normalized.append(canvas)
    return normalized


def write_action(
    project: Path,
    action_id: str,
    frames: list[Image.Image],
) -> None:
    actions_dir = project / "Resources" / "Actions"
    animated_dir = actions_dir / "Animated" / action_id
    static_path = actions_dir / f"{action_id}.png"
    actions_dir.mkdir(parents=True, exist_ok=True)

    if len(frames) == 1:
        frames[0].save(static_path, format="PNG", optimize=True)
        if animated_dir.exists():
            shutil.rmtree(animated_dir)
        return

    if static_path.exists():
        static_path.unlink()
    if animated_dir.exists():
        shutil.rmtree(animated_dir)
    animated_dir.mkdir(parents=True)
    for index, frame in enumerate(frames, start=1):
        frame.save(
            animated_dir / f"frame-{index:02d}.png",
            format="PNG",
            optimize=True,
        )


def update_config(
    project: Path,
    action_id: str,
    title: str,
    role: str,
    frame_duration: float,
    loops: bool,
    show_in_menu: bool,
) -> None:
    config_path = project / "Resources" / "pet-config.json"
    try:
        config = json.loads(config_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise SystemExit(f"error: cannot read {config_path}: {error}") from error

    actions = config.get("actions")
    if not isinstance(actions, list):
        raise SystemExit("error: pet-config.json must contain an actions array")
    config["actions"] = [
        item
        for item in actions
        if item.get("id") != action_id
        and not (role != "custom" and item.get("role") == role)
    ]
    config["actions"].append(
        {
            "id": action_id,
            "title": title,
            "role": role,
            "frameDuration": frame_duration,
            "loops": loops,
            "showInMenu": show_in_menu,
        }
    )
    config_path.write_text(
        json.dumps(config, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )


def main() -> None:
    args = parse_args()
    project = args.project.expanduser().resolve()
    source = args.source.expanduser().resolve()
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]{0,63}", args.id):
        raise SystemExit("error: id must use lowercase letters, digits, and hyphens")
    if args.frame_duration <= 0:
        raise SystemExit("error: frame-duration must be positive")
    if not 0 <= args.tolerance <= 441:
        raise SystemExit("error: tolerance must be between 0 and 441")
    if not (project / "Resources" / "pet-config.json").is_file():
        raise SystemExit(f"error: not a desktop-pet project: {project}")

    frames = load_frames(source, args.grid)
    if args.frame_count is not None:
        if args.frame_count < 1 or args.frame_count > len(frames):
            raise SystemExit("error: frame-count is outside the available frame range")
        frames = frames[: args.frame_count]
    frames = [
        remove_chroma(frame, args.chroma, args.tolerance) for frame in frames
    ]
    frames = normalize_frames(
        frames,
        preserve_canvas=args.preserve_canvas or args.role == "pounce",
    )

    write_action(project, args.id, frames)
    update_config(
        project,
        args.id,
        args.title,
        args.role,
        args.frame_duration,
        not args.once,
        not args.hide_menu,
    )
    print(f"{args.id}: imported {len(frames)} frame(s) into {project}")


if __name__ == "__main__":
    main()
