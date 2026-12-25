#!/usr/bin/env python3
"""Turns the capture_water.gd output into evidence files: an animated GIF of the frame sequence and a contact sheet of stills.

  python3 tools/qa/make_water_sheet.py <capture_dir> <out_dir> [profile]
"""
import sys
from pathlib import Path
from PIL import Image


def main() -> int:
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    profile = sys.argv[3] if len(sys.argv) > 3 else "desktop"
    out.mkdir(parents=True, exist_ok=True)
    frames = sorted((src / "sequence").glob("f*.png"))
    if frames:
        images = [Image.open(f).convert("RGB").resize((640, 360), Image.LANCZOS) for f in frames]
        images[0].save(out / f"fountain_sequence_{profile}.gif", save_all=True, append_images=images[1:], duration=83, loop=0, optimize=True)
        print(f"gif: {len(frames)} frames = {len(frames) / 12.0:.1f} s")
    names = ["fountain_cascade", "fountain_close", "canal_flow", "canal_downstream", "weir", "well"]
    sheet = Image.new("RGB", (960, 540))
    for i, name in enumerate(names):
        path = src / f"{profile}_{name}.png"
        if path.exists():
            sheet.paste(Image.open(path).convert("RGB").resize((320, 270)), ((i % 3) * 320, (i // 3) * 270))
    sheet.save(out / f"stills_{profile}.png")
    return 0


if __name__ == "__main__":
    sys.exit(main())
