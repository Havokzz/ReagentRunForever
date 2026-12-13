"""Crops the raw in-game screenshots (media/raw, not in git) into the shared copies in media/screenshots.

    python tools/screenshots.py

Each crop is a box in the raw file's own pixels (left, top, right, bottom). 16:9 crops are scaled to
1280x720 like Windup's screenshots; the options page is kept at its own size. The crops leave out the
character's name frame at the bottom of the screen.
"""
import pathlib

from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
RAW = ROOT / "media" / "raw"
OUT = ROOT / "media" / "screenshots"

SHOTS = [
    # name, raw file, box, size (None = keep the crop's own size)
    ("01-low-warning.png", "warning-window-2.png", (22, 88, 1720, 1043), (1280, 720)),
    ("02-polestar-route.png", "polestar-route-guide.png", (30, 81, 2102, 1247), (1280, 720)),
    ("03-options.png", "options.png", (30, 100, 1150, 785), None),
]

OUT.mkdir(parents=True, exist_ok=True)
for name, raw, box, size in SHOTS:
    image = Image.open(RAW / raw).convert("RGB").crop(box)
    if size:
        image = image.resize(size, Image.LANCZOS)
    image.save(OUT / name, optimize=True)
    print(f"{name}: {image.size[0]}x{image.size[1]} from {raw}")
