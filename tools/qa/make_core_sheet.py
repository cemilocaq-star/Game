#!/usr/bin/env python3
"""Builds lifecycle_sheet.png and lifecycle.gif from the frames written by capture_energy_core_studio.gd.

usage: make_core_sheet.py <capture_dir> <output_dir>
"""
import sys
from pathlib import Path
from PIL import Image

def main() -> int:
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    frames = sorted((src / "sequence").glob("f*.png"))
    if not frames:
        print("no frames found", file=sys.stderr)
        return 1
    out.mkdir(parents=True, exist_ok=True)
    picks = [frames[round(i * (len(frames) - 1) / 11)] for i in range(12)]
    thumbs = [Image.open(p).convert("RGB").resize((320, 240)) for p in picks]
    sheet = Image.new("RGB", (320 * 4, 240 * 3))
    for i, t in enumerate(thumbs):
        sheet.paste(t, ((i % 4) * 320, (i // 4) * 240))
    sheet.save(out / "lifecycle_sheet.png")
    gif = [Image.open(p).convert("RGB").resize((320, 240)).quantize(128) for p in frames[::2]]
    gif[0].save(out / "lifecycle.gif", save_all=True, append_images=gif[1:], duration=70, loop=0, optimize=True)
    print(f"sheet + gif from {len(frames)} frames")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
