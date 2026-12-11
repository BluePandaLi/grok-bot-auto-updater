#!/usr/bin/env python3
"""Generate AppIcon.icns and MenuBarIcon.png for Grok Bot Updater.

Simple teal circle + white up-arrow. Not the official Grok Bot mark.
"""
from __future__ import annotations

import math
import struct
import subprocess
import tempfile
import zlib
from pathlib import Path


def png_chunk(tag: bytes, data: bytes) -> bytes:
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)


def write_png(path: Path, rgba: list, w: int, h: int) -> None:
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        idx = y * w * 4
        raw.extend(rgba[idx : idx + w * 4])
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    data = b"".join(
        [
            b"\x89PNG\r\n\x1a\n",
            png_chunk(b"IHDR", ihdr),
            png_chunk(b"IDAT", zlib.compress(bytes(raw), 9)),
            png_chunk(b"IEND", b""),
        ]
    )
    path.write_bytes(data)


def draw_icon(size: int, *, template: bool = False) -> list:
    rgba = [0] * (size * size * 4)
    cx = cy = (size - 1) / 2.0
    r_outer = size * 0.48
    r_inner = size * 0.32
    # Teal fill for app icon; black for template menu bar.
    if template:
        fill = (0, 0, 0, 255)
        ring = (0, 0, 0, 255)
        arrow = (0, 0, 0, 255)
        bg_clear = True
    else:
        fill = (32, 160, 168, 255)  # teal
        ring = (20, 110, 120, 255)
        arrow = (255, 255, 255, 255)
        bg_clear = True

    def set_px(x: int, y: int, c):
        if 0 <= x < size and 0 <= y < size:
            i = (y * size + x) * 4
            rgba[i : i + 4] = list(c)

    for y in range(size):
        for x in range(size):
            dx = x - cx
            dy = y - cy
            dist = math.hypot(dx, dy)
            if dist <= r_outer:
                if template:
                    # Ring + arrow only for template (cleaner in menu bar).
                    if r_inner <= dist <= r_outer:
                        set_px(x, y, ring)
                else:
                    set_px(x, y, fill if dist <= r_inner else ring)

    # Up arrow polygon (pointing up).
    # Shaft and head in normalized coords relative to center.
    s = size
    # Head triangle
    head_top = cy - s * 0.22
    head_bot = cy - s * 0.02
    head_half = s * 0.22
    shaft_half = s * 0.09
    shaft_top = head_bot - s * 0.01
    shaft_bot = cy + s * 0.22

    for y in range(size):
        for x in range(size):
            # triangle head
            if head_top <= y <= head_bot:
                # width grows linearly from top to bottom
                t = 0 if head_bot == head_top else (y - head_top) / (head_bot - head_top)
                half = head_half * t
                if abs(x - cx) <= half:
                    set_px(x, y, arrow)
            # shaft
            if shaft_top <= y <= shaft_bot and abs(x - cx) <= shaft_half:
                set_px(x, y, arrow)

    if bg_clear:
        pass
    return rgba


def main() -> None:
    here = Path(__file__).resolve().parent
    out_resources = here / "assets"
    out_resources.mkdir(exist_ok=True)

    # Menu bar template 18pt @2x
    mb = out_resources / "MenuBarIcon.png"
    write_png(mb, draw_icon(36, template=True), 36, 36)

    # App icon set
    iconset = Path(tempfile.mkdtemp(prefix="gbu-iconset-")) / "AppIcon.iconset"
    iconset.mkdir(parents=True)
    sizes = [16, 32, 128, 256, 512]
    for base in sizes:
        for scale, suffix in ((1, ""), (2, "@2x")):
            px = base * scale
            name = f"icon_{base}x{base}{suffix}.png"
            write_png(iconset / name, draw_icon(px, template=False), px, px)
    icns = out_resources / "AppIcon.icns"
    subprocess.run(["iconutil", "-c", "icns", "-o", str(icns), str(iconset)], check=True)
    print(f"Wrote {mb}")
    print(f"Wrote {icns}")


if __name__ == "__main__":
    main()
