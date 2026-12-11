"""Cut the white studio background off the hero JPGs without eating interior white.

Flood-fill starts at the image edges and only walks through near-white, low-chroma
pixels, so robes, fur, and the guqin blindfold stay opaque inside the ink outline.
A second pass softens the white halo on pixels that actually touch the cutout.
"""

from __future__ import annotations

import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "refs" / "heroes"
OUT = ROOT / "assets" / "sprites" / "heroes"
HEROES = ("sword_immortal", "ghost_claw_assassin", "guqin_cultivator")


def _is_background(rgb: np.ndarray) -> np.ndarray:
    mn = rgb.min(axis=2)
    mx = rgb.max(axis=2)
    return (mn >= 240) & ((mx - mn) <= 18)


def _flood_background(mask: np.ndarray) -> np.ndarray:
    height, width = mask.shape
    visited = np.zeros((height, width), dtype=bool)
    queue: deque[tuple[int, int]] = deque()

    def push(y: int, x: int) -> None:
        if y < 0 or x < 0 or y >= height or x >= width:
            return
        if visited[y, x] or not mask[y, x]:
            return
        visited[y, x] = True
        queue.append((y, x))

    for x in range(width):
        push(0, x)
        push(height - 1, x)
    for y in range(height):
        push(y, 0)
        push(y, width - 1)
    while queue:
        y, x = queue.popleft()
        push(y - 1, x)
        push(y + 1, x)
        push(y, x - 1)
        push(y, x + 1)
    return visited


def _defringe(rgb: np.ndarray, alpha: np.ndarray) -> np.ndarray:
    transparent = alpha == 0
    up = np.zeros_like(transparent)
    down = np.zeros_like(transparent)
    left = np.zeros_like(transparent)
    right = np.zeros_like(transparent)
    up[1:, :] = transparent[:-1, :]
    down[:-1, :] = transparent[1:, :]
    left[:, 1:] = transparent[:, :-1]
    right[:, :-1] = transparent[:, 1:]
    edge = (alpha == 255) & (up | down | left | right)
    mn = rgb.min(axis=2)
    mx = rgb.max(axis=2)
    chroma = mx - mn
    halo = edge & (mn >= 248) & (chroma <= 14)
    soft = edge & (mn >= 214) & (chroma <= 26) & ~halo
    alpha = alpha.copy()
    alpha[halo] = 0
    fade = np.clip((248 - mn) * 7, 0, 255).astype(np.uint8)
    alpha[soft] = fade[soft]
    return alpha


def _content_box(alpha: np.ndarray) -> tuple[int, int, int, int]:
    ys, xs = np.where(alpha > 16)
    if len(xs) == 0:
        raise RuntimeError("cutout removed the whole image")
    return int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1


def _fit_square(image: Image.Image) -> Image.Image:
    alpha = np.array(image)[:, :, 3]
    left, top, right, bottom = _content_box(alpha)
    cropped = image.crop((left, top, right, bottom))
    cw, ch = cropped.size
    max_h = 236
    max_w = 236
    scale = min(max_w / cw, max_h / ch)
    resized = cropped.resize((max(1, int(cw * scale)), max(1, int(ch * scale))), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    x = (256 - resized.width) // 2
    y = 248 - resized.height
    canvas.paste(resized, (x, max(0, y)), resized)
    return canvas


def _portrait(body: Image.Image) -> Image.Image:
    alpha = np.array(body)[:, :, 3]
    left, top, right, bottom = _content_box(alpha)
    height = max(1, bottom - top)
    side = max(64, int(height * 0.5))
    center_y = top + int(height * 0.38)
    band_top = top + int(height * 0.2)
    band_bottom = top + int(height * 0.52)
    band = alpha[band_top:band_bottom, left:right]
    cols = band.sum(axis=0) if band.size else np.array([])
    if cols.size == 0 or cols.sum() <= 0:
        center_x = (left + right) // 2
    else:
        center_x = left + int(np.average(np.arange(cols.size), weights=np.maximum(cols, 1)))
    half = side // 2
    crop_box = (
        max(0, center_x - half),
        max(0, center_y - half),
        min(body.width, center_x - half + side),
        min(body.height, center_y - half + side),
    )
    face = body.crop(crop_box)
    fitted = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    fitted.paste(face, (0, 0), face)
    return fitted.resize((128, 128), Image.Resampling.LANCZOS)


def _stats(name: str, body: Image.Image) -> None:
    arr = np.array(body)
    corner = int(arr[0, 0, 3])
    white = int(np.sum((arr[:, :, 3] > 200) & (arr[:, :, :3].min(axis=2) > 235)))
    print(f"{name}: corner_alpha={corner} interior_white_pixels={white} size={body.size}")
    if corner != 0:
        raise SystemExit(f"{name} corner is not transparent")
    if name != "ghost_claw_assassin" and white < 80:
        raise SystemExit(f"{name} lost its interior white ({white} pixels)")


def prep_one(name: str) -> None:
    src = SRC / f"{name}.jpg"
    if not src.exists():
        src = SRC / f"{name}.png"
    rgb_image = Image.open(src).convert("RGB")
    rgb = np.asarray(rgb_image)
    cut = _flood_background(_is_background(rgb))
    alpha = np.where(cut, 0, 255).astype(np.uint8)
    alpha = _defringe(rgb, alpha)
    rgba = np.dstack([rgb, alpha])
    cutout = Image.fromarray(rgba, "RGBA")
    body = _fit_square(cutout)
    portrait = _portrait(body)
    OUT.mkdir(parents=True, exist_ok=True)
    body.save(OUT / f"{name}.png")
    portrait.save(OUT / f"{name}_portrait.png")
    _stats(name, body)


def main() -> None:
    for name in HEROES:
        prep_one(name)
    print("HERO PREP OK")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"HERO PREP FAIL: {exc}", file=sys.stderr)
        raise
