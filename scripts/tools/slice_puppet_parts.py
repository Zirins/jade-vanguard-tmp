"""Slice the 7-piece Sword Immortal puppet sheet and clean the Jiangshi sprite.

Removes outer studio white via border flood-fill + soft halo de-fringe without
touching interior white robes, fur, or eyes. Uses Pillow + NumPy when available
and falls back to stdlib + ImageMagick `convert` when running in minimal setups.
"""

from __future__ import annotations

import shutil
import struct
import subprocess
import sys
import tempfile
import zlib
from collections import deque
from pathlib import Path

try:
    import numpy as np
    from PIL import Image, ImageDraw
    HAS_PIL = True
except ImportError:
    HAS_PIL = False


ROOT = Path(__file__).resolve().parents[2]
PARTS_SRC = ROOT / "refs" / "heroes" / "sword_immortal_parts.png"
PARTS_OUT = ROOT / "assets" / "sprites" / "heroes" / "sword_immortal" / "parts"
PARTS_DEBUG = ROOT / "refs" / "heroes" / "parts_debug.png"

JIANGSHI_SRC = ROOT / "refs" / "enemies" / "jiangshi.png"
JIANGSHI_OUT = ROOT / "assets" / "sprites" / "enemies" / "jiangshi.png"


def _write_png_rgba(path: Path, width: int, height: int, rgba: bytes) -> None:
    """Write an 8-bit RGBA PNG using Python stdlib only."""
    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    stride = width * 4
    rows = bytearray()
    for y in range(height):
        rows.append(0)
        start = y * stride
        rows.extend(rgba[start : start + stride])
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(rows), 6)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def _load_rgb_raw(path: Path) -> tuple[int, int, bytes]:
    if HAS_PIL:
        im = Image.open(path).convert("RGB")
        return im.width, im.height, im.tobytes()
    ident = subprocess.check_output(["identify", "-format", "%w %h", str(path)], text=True).strip()
    w_str, h_str = ident.split()
    w, h = int(w_str), int(h_str)
    raw = subprocess.check_output(["convert", str(path), "-depth", "8", "rgb:-"])
    if len(raw) != w * h * 3:
        raise RuntimeError(f"Expected {w * h * 3} RGB bytes for {path}, got {len(raw)}")
    return w, h, raw


def _cutout_white_border(width: int, height: int, rgb: bytes) -> bytearray:
    """Border flood-fill on near-white low-chroma pixels + 2-pass soft de-fringe."""
    n = width * height
    is_bg_cand = bytearray(n)
    for i in range(n):
        off = i * 3
        r, g, b = rgb[off], rgb[off + 1], rgb[off + 2]
        mn = r if r < g else g
        if b < mn:
            mn = b
        mx = r if r > g else g
        if b > mx:
            mx = b
        if mn >= 232 and (mx - mn) <= 22:
            is_bg_cand[i] = 1

    visited = bytearray(n)
    q: deque[int] = deque()

    def push_idx(idx: int) -> None:
        if not visited[idx] and is_bg_cand[idx]:
            visited[idx] = 1
            q.append(idx)

    for x in range(width):
        push_idx(x)
        push_idx((height - 1) * width + x)
    for y in range(height):
        push_idx(y * width)
        push_idx(y * width + (width - 1))

    while q:
        idx = q.popleft()
        y, x = divmod(idx, width)
        if y > 0:
            push_idx(idx - width)
        if y + 1 < height:
            push_idx(idx + width)
        if x > 0:
            push_idx(idx - 1)
        if x + 1 < width:
            push_idx(idx + 1)

    alpha = bytearray(n)
    for i in range(n):
        alpha[i] = 0 if visited[i] else 255

    # Soft halo de-fringe (2 passes to eliminate JPEG white rim around dark ink)
    for _pass in range(2):
        prev = bytes(alpha)
        for y in range(height):
            row = y * width
            for x in range(width):
                idx = row + x
                if prev[idx] == 0:
                    continue
                touches_bg = (
                    (y > 0 and prev[idx - width] == 0)
                    or (y + 1 < height and prev[idx + width] == 0)
                    or (x > 0 and prev[idx - 1] == 0)
                    or (x + 1 < width and prev[idx + 1] == 0)
                )
                if not touches_bg:
                    continue
                off = idx * 3
                r, g, b = rgb[off], rgb[off + 1], rgb[off + 2]
                mn = min(r, g, b)
                mx = max(r, g, b)
                chroma = mx - mn
                if mn >= 236 and chroma <= 18:
                    alpha[idx] = 0
                elif mn >= 185 and chroma <= 28:
                    fade = max(0, min(255, int((236 - mn) * 5)))
                    if fade < alpha[idx]:
                        alpha[idx] = fade

    rgba = bytearray(n * 4)
    for i in range(n):
        off3 = i * 3
        off4 = i * 4
        a = alpha[i]
        rgba[off4] = rgb[off3]
        rgba[off4 + 1] = rgb[off3 + 1]
        rgba[off4 + 2] = rgb[off3 + 2]
        rgba[off4 + 3] = a

    _defringe_rgba(width, height, rgba)
    return rgba


def _defringe_rgba(width: int, height: int, rgba: bytearray) -> None:
    """1-2px outer alpha-fringe defringe + dark-outline RGB bleed for Linear filtering.

    Eliminates white studio-matte halos against dark night skies while never touching
    opaque interior pixels (white robes, fur collar, eyes, talisman).
    """
    n = width * height
    # Step 1: Compute distance (0, 1, 2, or 3+) from transparent background (alpha == 0)
    dist = bytearray([3] * n)
    for i in range(n):
        if rgba[i * 4 + 3] == 0:
            dist[i] = 0

    for ring in (1, 2):
        prev_ring = ring - 1
        snap = bytes(dist)
        for y in range(height):
            row = y * width
            for x in range(width):
                idx = row + x
                if snap[idx] <= prev_ring:
                    continue
                if (
                    (y > 0 and snap[idx - width] == prev_ring)
                    or (y + 1 < height and snap[idx + width] == prev_ring)
                    or (x > 0 and snap[idx - 1] == prev_ring)
                    or (x + 1 < width and snap[idx + 1] == prev_ring)
                ):
                    dist[idx] = ring

    # Step 2: Defringe & darken light white-contaminated pixels on the 1-2px outer alpha rim
    orig = bytes(rgba)
    for y in range(height):
        row = y * width
        for x in range(width):
            idx = row + x
            d = dist[idx]
            if d == 0 or d > 2:
                continue
            off = idx * 4
            r, g, b, a = orig[off], orig[off + 1], orig[off + 2], orig[off + 3]
            mn = min(r, g, b)
            mx = max(r, g, b)
            chroma = mx - mn
            luma = (r * 3 + g * 6 + b) // 10

            # Sample darkest opaque neighbor in 3x3 to estimate true ink outline color
            best_luma = 999
            ink_r, ink_g, ink_b = 34, 26, 26
            for ny in range(max(0, y - 1), min(height, y + 2)):
                nrow = ny * width
                for nx in range(max(0, x - 1), min(width, x + 2)):
                    noff = (nrow + nx) * 4
                    if orig[noff + 3] >= 220:
                        nr, ng, nb = orig[noff], orig[noff + 1], orig[noff + 2]
                        nl = (nr * 3 + ng * 6 + nb) // 10
                        if nl < best_luma:
                            best_luma = nl
                            ink_r, ink_g, ink_b = nr, ng, nb

            if d == 1:
                # Ring 1 (immediately touching transparent background):
                # Strip bright white-matte remnants and darken anti-aliased edge toward outline ink
                if (mn >= 195 and chroma <= 32) or (a < 110 and luma >= 145):
                    rgba[off] = ink_r
                    rgba[off + 1] = ink_g
                    rgba[off + 2] = ink_b
                    rgba[off + 3] = 0
                    continue
                if a < 255 or (luma >= 120 and chroma <= 38 and best_luma <= 95):
                    # Un-matte white blend against dark outline ink
                    darkness = max(0.0, min(1.0, (235.0 - float(luma)) / 155.0))
                    new_a = int(round(a * (0.35 + 0.65 * darkness)))
                    mix = 0.85 if best_luma <= 110 else 0.55
                    rgba[off] = int(round(r * (1.0 - mix) + ink_r * mix))
                    rgba[off + 1] = int(round(g * (1.0 - mix) + ink_g * mix))
                    rgba[off + 2] = int(round(b * (1.0 - mix) + ink_b * mix))
                    rgba[off + 3] = max(0, min(255, new_a))
            elif d == 2:
                # Ring 2 (1px inside rim): only de-halo semi-transparent or bright anti-aliased pixels next to dark ink
                if a < 245 or (luma >= 165 and chroma <= 30 and best_luma <= 85):
                    mix = 0.55 if a < 245 else 0.45
                    rgba[off] = int(round(r * (1.0 - mix) + ink_r * mix))
                    rgba[off + 1] = int(round(g * (1.0 - mix) + ink_g * mix))
                    rgba[off + 2] = int(round(b * (1.0 - mix) + ink_b * mix))

    # Step 3: Premultiply-safe RGB bleed into adjacent alpha==0 pixels (2px outward)
    # Prevents Godot's Linear texture filter from interpolating white (255,255,255,0) at edges.
    for i in range(n):
        off = i * 4
        if rgba[off + 3] == 0:
            rgba[off] = 34
            rgba[off + 1] = 26
            rgba[off + 2] = 26

    for _bleed in range(2):
        snap = bytes(rgba)
        for y in range(height):
            row = y * width
            for x in range(width):
                idx = row + x
                off = idx * 4
                if snap[off + 3] > 0:
                    continue
                sum_r = 0
                sum_g = 0
                sum_b = 0
                cnt = 0
                for ny in range(max(0, y - 1), min(height, y + 2)):
                    nrow = ny * width
                    for nx in range(max(0, x - 1), min(width, x + 2)):
                        noff = (nrow + nx) * 4
                        if snap[noff + 3] >= 64:
                            sum_r += snap[noff]
                            sum_g += snap[noff + 1]
                            sum_b += snap[noff + 2]
                            cnt += 1
                if cnt > 0:
                    rgba[off] = sum_r // cnt
                    rgba[off + 1] = sum_g // cnt
                    rgba[off + 2] = sum_b // cnt


def _find_components(width: int, height: int, rgba: bytearray, min_pixels: int = 800) -> list[dict]:
    n = width * height
    seen = bytearray(n)
    comps: list[dict] = []
    q: deque[int] = deque()

    for start in range(n):
        if seen[start] or rgba[start * 4 + 3] <= 24:
            continue
        seen[start] = 1
        q.append(start)
        min_x = width
        min_y = height
        max_x = -1
        max_y = -1
        sum_x = 0
        sum_y = 0
        count = 0
        pixels: list[int] = []
        while q:
            idx = q.popleft()
            y, x = divmod(idx, width)
            if x < min_x:
                min_x = x
            if x > max_x:
                max_x = x
            if y < min_y:
                min_y = y
            if y > max_y:
                max_y = y
            sum_x += x
            sum_y += y
            count += 1
            pixels.append(idx)
            if y > 0:
                ni = idx - width
                if not seen[ni] and rgba[ni * 4 + 3] > 24:
                    seen[ni] = 1
                    q.append(ni)
            if y + 1 < height:
                ni = idx + width
                if not seen[ni] and rgba[ni * 4 + 3] > 24:
                    seen[ni] = 1
                    q.append(ni)
            if x > 0:
                ni = idx - 1
                if not seen[ni] and rgba[ni * 4 + 3] > 24:
                    seen[ni] = 1
                    q.append(ni)
            if x + 1 < width:
                ni = idx + 1
                if not seen[ni] and rgba[ni * 4 + 3] > 24:
                    seen[ni] = 1
                    q.append(ni)
        if count >= min_pixels:
            comps.append(
                {
                    "bbox": (min_x, min_y, max_x + 1, max_y + 1),
                    "cx": sum_x / count,
                    "cy": sum_y / count,
                    "count": count,
                    "pixels": pixels,
                }
            )
    return comps


def _map_seven_parts(comps: list[dict], width: int) -> dict[str, dict]:
    if len(comps) != 7:
        raise RuntimeError(f"Expected 7 connected puppet parts, found {len(comps)}")
    left_col = [c for c in comps if c["cx"] < width * 0.36]
    mid_col = [c for c in comps if width * 0.36 <= c["cx"] < width * 0.66]
    right_col = [c for c in comps if c["cx"] >= width * 0.66]

    if len(left_col) != 2 or len(mid_col) != 2 or len(right_col) != 3:
        raise RuntimeError(
            f"Unexpected layout distribution: left={len(left_col)} mid={len(mid_col)} right={len(right_col)}"
        )

    left_col.sort(key=lambda c: c["cy"])
    mid_col.sort(key=lambda c: c["cy"])
    right_col.sort(key=lambda c: c["cy"])

    return {
        "head": left_col[0],
        "leg_front": left_col[1],
        "torso": mid_col[0],
        "leg_back": mid_col[1],
        "arm_front": right_col[0],
        "arm_back": right_col[1],
        "sword": right_col[2],
    }


def _export_component(
    src_w: int, src_h: int, rgba: bytearray, comp: dict, out_path: Path, pad: int = 4
) -> tuple[int, int]:
    x0, y0, x1, y1 = comp["bbox"]
    cw = (x1 - x0) + pad * 2
    ch = (y1 - y0) + pad * 2
    out = bytearray(cw * ch * 4)

    # Include component pixels + 1px anti-aliased fringe ring around them
    mask = set(comp["pixels"])
    expanded = set(mask)
    for idx in mask:
        y, x = divmod(idx, src_w)
        for dy in (-1, 0, 1):
            ny = y + dy
            if ny < 0 or ny >= src_h:
                continue
            for dx in (-1, 0, 1):
                nx = x + dx
                if 0 <= nx < src_w:
                    nidx = ny * src_w + nx
                    if rgba[nidx * 4 + 3] > 0:
                        expanded.add(nidx)

    for idx in expanded:
        y, x = divmod(idx, src_w)
        dx = (x - x0) + pad
        dy = (y - y0) + pad
        if 0 <= dx < cw and 0 <= dy < ch:
            s4 = idx * 4
            d4 = (dy * cw + dx) * 4
            out[d4 : d4 + 4] = rgba[s4 : s4 + 4]

    if out_path.name == "head.png":
        _clean_head_hair_holes(cw, ch, out)

    _defringe_rgba(cw, ch, out)
    _write_png_rgba(out_path, cw, ch, bytes(out))
    return cw, ch


def _clean_head_hair_holes(w: int, h: int, rgba: bytearray) -> None:
    """Remove enclosed pure-white background pockets trapped between left flowing hair strands."""
    n = w * h
    visited = bytearray(n)
    q: deque[int] = deque()
    # Face/eyes/silver crown sit to the right of x > 0.42*w or top y < 0.25*h;
    # trapped background gaps in flowing back hair sit in x < 0.42*w, y > 0.25*h.
    x_limit = int(w * 0.42)
    y_min = int(h * 0.25)
    for start_y in range(y_min, h):
        for start_x in range(0, x_limit):
            sidx = start_y * w + start_x
            if visited[sidx]:
                continue
            off = sidx * 4
            if rgba[off + 3] < 200:
                continue
            r, g, b = rgba[off], rgba[off + 1], rgba[off + 2]
            if min(r, g, b) < 238 or (max(r, g, b) - min(r, g, b)) > 16:
                continue
            # Flood-fill this interior white pocket
            pocket: list[int] = []
            visited[sidx] = 1
            q.append(sidx)
            max_px = start_x
            min_py = start_y
            while q:
                idx = q.popleft()
                y, x = divmod(idx, w)
                pocket.append(idx)
                if x > max_px:
                    max_px = x
                if y < min_py:
                    min_py = y
                for ny, nx in ((y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)):
                    if 0 <= ny < h and 0 <= nx < w:
                        ni = ny * w + nx
                        if not visited[ni]:
                            noff = ni * 4
                            if rgba[noff + 3] > 24:
                                nr, ng, nb = rgba[noff], rgba[noff + 1], rgba[noff + 2]
                                if min(nr, ng, nb) >= 225 and (max(nr, ng, nb) - min(nr, ng, nb)) <= 22:
                                    visited[ni] = 1
                                    q.append(ni)
            # Only punch out if fully within left hair region (never touching face or crown)
            if max_px < int(w * 0.45) and min_py > int(h * 0.22):
                for idx in pocket:
                    rgba[idx * 4 + 3] = 0


_FONT_5X7: dict[str, tuple[str, ...]] = {
    "A": ("01110", "10001", "10001", "11111", "10001", "10001", "10001"),
    "B": ("11110", "10001", "10001", "11110", "10001", "10001", "11110"),
    "C": ("01110", "10001", "10000", "10000", "10000", "10001", "01110"),
    "D": ("11100", "10010", "10001", "10001", "10001", "10010", "11100"),
    "E": ("11111", "10000", "10000", "11110", "10000", "10000", "11111"),
    "F": ("11111", "10000", "10000", "11110", "10000", "10000", "10000"),
    "G": ("01110", "10001", "10000", "10111", "10001", "10001", "01110"),
    "H": ("10001", "10001", "10001", "11111", "10001", "10001", "10001"),
    "I": ("01110", "00100", "00100", "00100", "00100", "00100", "01110"),
    "K": ("10001", "10010", "10100", "11000", "10100", "10010", "10001"),
    "L": ("10000", "10000", "10000", "10000", "10000", "10000", "11111"),
    "M": ("10001", "11011", "10101", "10001", "10001", "10001", "10001"),
    "N": ("10001", "11001", "10101", "10011", "10001", "10001", "10001"),
    "O": ("01110", "10001", "10001", "10001", "10001", "10001", "01110"),
    "P": ("11110", "10001", "10001", "11110", "10000", "10000", "10000"),
    "R": ("11110", "10001", "10001", "11110", "10100", "10010", "10001"),
    "S": ("01111", "10000", "10000", "01110", "00001", "00001", "11110"),
    "T": ("11111", "00100", "00100", "00100", "00100", "00100", "00100"),
    "W": ("10001", "10001", "10001", "10001", "10101", "11011", "10001"),
    "X": ("10001", "10001", "01010", "00100", "01010", "10001", "10001"),
    "0": ("01110", "10011", "10101", "10101", "11001", "10001", "01110"),
    "1": ("00100", "01100", "00100", "00100", "00100", "00100", "01110"),
    "2": ("01110", "10001", "00001", "00110", "01000", "10000", "11111"),
    "3": ("11110", "00001", "00001", "01110", "00001", "00001", "11110"),
    "4": ("00010", "00110", "01010", "10010", "11111", "00010", "00010"),
    "5": ("11111", "10000", "11110", "00001", "00001", "10001", "01110"),
    "6": ("01110", "10000", "11110", "10001", "10001", "10001", "01110"),
    "7": ("11111", "00001", "00010", "00100", "01000", "01000", "01000"),
    "8": ("01110", "10001", "10001", "01110", "10001", "10001", "01110"),
    "9": ("01110", "10001", "10001", "01111", "00001", "00001", "01110"),
    "_": ("00000", "00000", "00000", "00000", "00000", "00000", "11111"),
    ".": ("00000", "00000", "00000", "00000", "00000", "01100", "01100"),
    "(": ("00010", "00100", "01000", "01000", "01000", "00100", "00010"),
    ")": ("01000", "00100", "00010", "00010", "00010", "00100", "01000"),
    " ": ("00000", "00000", "00000", "00000", "00000", "00000", "00000"),
}


def _fill_rect(buf: bytearray, w: int, h: int, x0: int, y0: int, x1: int, y1: int, col: tuple[int, int, int, int]) -> None:
    r, g, b, a = col
    x0 = max(0, x0)
    y0 = max(0, y0)
    x1 = min(w, x1)
    y1 = min(h, y1)
    for y in range(y0, y1):
        row = y * w
        for x in range(x0, x1):
            off = (row + x) * 4
            buf[off] = r
            buf[off + 1] = g
            buf[off + 2] = b
            buf[off + 3] = a


def _draw_text(buf: bytearray, w: int, h: int, x: int, y: int, text: str, col: tuple[int, int, int, int], scale: int = 2) -> None:
    cx = x
    for ch in text.upper():
        glyph = _FONT_5X7.get(ch, _FONT_5X7[" "])
        for gy, row_bits in enumerate(glyph):
            for gx, bit in enumerate(row_bits):
                if bit == "1":
                    _fill_rect(buf, w, h, cx + gx * scale, y + gy * scale, cx + (gx + 1) * scale, y + (gy + 1) * scale, col)
        cx += 6 * scale


def _export_debug_sheet(
    src_w: int, src_h: int, rgba: bytearray, mapped: dict[str, dict], out_path: Path
) -> None:
    out = bytearray(src_w * src_h * 4)
    # Dark slate checkerboard background so any white halo is immediately visible
    for y in range(src_h):
        row = y * src_w
        cy = (y // 16) & 1
        for x in range(src_w):
            idx = row + x
            s4 = idx * 4
            chk = 26 if ((x // 16) & 1) == cy else 36
            br, bg, bb = chk, chk + 6, chk + 16
            a = rgba[s4 + 3]
            if a == 255:
                out[s4 : s4 + 4] = rgba[s4 : s4 + 4]
            elif a == 0:
                out[s4] = br
                out[s4 + 1] = bg
                out[s4 + 2] = bb
                out[s4 + 3] = 255
            else:
                inv = 255 - a
                out[s4] = (rgba[s4] * a + br * inv) // 255
                out[s4 + 1] = (rgba[s4 + 1] * a + bg * inv) // 255
                out[s4 + 2] = (rgba[s4 + 2] * a + bb * inv) // 255
                out[s4 + 3] = 255

    box_col = (80, 240, 190, 255)
    bg_pill = (12, 16, 26, 255)
    txt_col = (250, 240, 140, 255)
    for name, comp in mapped.items():
        x0, y0, x1, y1 = comp["bbox"]
        _fill_rect(out, src_w, src_h, x0, y0, x1, y0 + 3, box_col)
        _fill_rect(out, src_w, src_h, x0, y1 - 3, x1, y1, box_col)
        _fill_rect(out, src_w, src_h, x0, y0, x0 + 3, y1, box_col)
        _fill_rect(out, src_w, src_h, x1 - 3, y0, x1, y1, box_col)
        label = f"{name}.png ({x1 - x0}x{y1 - y0})"
        lw = len(label) * 12 + 12
        ly = max(4, y0 - 24)
        lx = min(x0, src_w - lw - 4)
        _fill_rect(out, src_w, src_h, lx, ly, lx + lw, ly + 22, bg_pill)
        _draw_text(out, src_w, src_h, lx + 6, ly + 4, label, txt_col, scale=2)

    _write_png_rgba(out_path, src_w, src_h, bytes(out))


def slice_sword_immortal() -> dict[str, tuple[int, int]]:
    w, h, rgb = _load_rgb_raw(PARTS_SRC)
    rgba = _cutout_white_border(w, h, rgb)
    comps = _find_components(w, h, rgba, min_pixels=800)
    mapped = _map_seven_parts(comps, w)
    PARTS_OUT.mkdir(parents=True, exist_ok=True)

    sizes: dict[str, tuple[int, int]] = {}
    for name, comp in mapped.items():
        out_file = PARTS_OUT / f"{name}.png"
        cw, ch = _export_component(w, h, rgba, comp, out_file, pad=4)
        sizes[name] = (cw, ch)
        x0, y0, x1, y1 = comp["bbox"]
        print(
            f"PART {name:10s} -> {out_file.relative_to(ROOT)}  size={cw}x{ch}  "
            f"src_bbox=({x0},{y0},{x1},{y1})  center=({comp['cx']:.1f},{comp['cy']:.1f})"
        )
    _export_debug_sheet(w, h, rgba, mapped, PARTS_DEBUG)
    print(f"DEBUG SHEET -> {PARTS_DEBUG.relative_to(ROOT)}")
    return sizes


def clean_jiangshi() -> None:
    w, h, rgb = _load_rgb_raw(JIANGSHI_SRC)
    rgba = _cutout_white_border(w, h, rgb)

    # Compute tight opaque content bounding box
    min_x, min_y, max_x, max_y = w, h, -1, -1
    for y in range(h):
        row = y * w
        for x in range(w):
            if rgba[(row + x) * 4 + 3] > 16:
                if x < min_x:
                    min_x = x
                if x > max_x:
                    max_x = x
                if y < min_y:
                    min_y = y
                if y > max_y:
                    max_y = y
    if max_x < min_x:
        raise RuntimeError("Jiangshi cutout removed entire image")

    cw = max_x - min_x + 1
    ch = max_y - min_y + 1
    cropped = bytearray(cw * ch * 4)
    for y in range(ch):
        src_off = ((min_y + y) * w + min_x) * 4
        dst_off = (y * cw) * 4
        cropped[dst_off : dst_off + cw * 4] = rgba[src_off : src_off + cw * 4]

    scale = min(236.0 / cw, 236.0 / ch)
    rw = max(1, int(round(cw * scale)))
    rh = max(1, int(round(ch * scale)))
    px = (256 - rw) // 2
    py = max(0, 248 - rh)

    JIANGSHI_OUT.parent.mkdir(parents=True, exist_ok=True)
    if HAS_PIL:
        im = Image.frombytes("RGBA", (cw, ch), bytes(cropped))
        resized = im.resize((rw, rh), Image.Resampling.LANCZOS)
        canvas = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
        canvas.paste(resized, (px, py), resized)
        final_buf = bytearray(canvas.tobytes())
        _defringe_rgba(256, 256, final_buf)
        _write_png_rgba(JIANGSHI_OUT, 256, 256, bytes(final_buf))
    else:
        with tempfile.NamedTemporaryFile(suffix=".png", delete=False) as tf:
            tmp_crop = Path(tf.name)
        try:
            _write_png_rgba(tmp_crop, cw, ch, bytes(cropped))
            raw_256 = subprocess.check_output(
                [
                    "convert",
                    "-size",
                    "256x256",
                    "xc:none",
                    "(",
                    str(tmp_crop),
                    "-filter",
                    "Lanczos",
                    "-resize",
                    f"{rw}x{rh}!",
                    ")",
                    "-geometry",
                    f"+{px}+{py}",
                    "-composite",
                    "-depth",
                    "8",
                    "rgba:-",
                ]
            )
            final_buf = bytearray(raw_256)
            _defringe_rgba(256, 256, final_buf)
            _write_png_rgba(JIANGSHI_OUT, 256, 256, bytes(final_buf))
        finally:
            tmp_crop.unlink(missing_ok=True)
    print(f"JIANGSHI -> {JIANGSHI_OUT.relative_to(ROOT)}  256x256 (fit {rw}x{rh} at +{px}+{py})")


def main() -> None:
    if not PARTS_SRC.exists():
        raise SystemExit(f"Missing {PARTS_SRC}")
    if not JIANGSHI_SRC.exists():
        raise SystemExit(f"Missing {JIANGSHI_SRC}")
    if not HAS_PIL and shutil.which("convert") is None:
        raise SystemExit("Install Pillow+NumPy or ImageMagick `convert` to run this script.")
    slice_sword_immortal()
    clean_jiangshi()
    print("SLICE OK")


if __name__ == "__main__":
    main()
