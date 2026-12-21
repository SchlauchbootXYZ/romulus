#!/usr/bin/env python3
"""Kontaktbogen der gerenderten Sprites zur Kontrolle: python3 tools/art/sheet.py <präfix> <ausgabe.png>"""
import json
import os
import sys
from PIL import Image

root = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "sprites")
prefix = sys.argv[1] if len(sys.argv) > 1 else ""
out = sys.argv[2] if len(sys.argv) > 2 else "sheet.png"
scale = float(sys.argv[3]) if len(sys.argv) > 3 else 0.5
man = json.load(open(os.path.join(root, "manifest.json")))
keys = sorted(k for k in man if k.startswith(prefix))
ims = []
for k in keys:
    im = Image.open(os.path.join(root, man[k]["file"])).convert("RGBA")
    if "frame" in man[k]:
        fw, fh = man[k]["frame"]
        im = im.crop((0, 0, min(im.width, fw * 8), fh))
    im = im.resize((max(1, int(im.width * scale)), max(1, int(im.height * scale))), Image.LANCZOS)
    ims.append(im)
W = 1600
x = y = rowh = 0
pos = []
for im in ims:
    if x + im.width > W:
        x = 0
        y += rowh + 6
        rowh = 0
    pos.append((x, y))
    x += im.width + 6
    rowh = max(rowh, im.height)
H = y + rowh + 6
sheet = Image.new("RGBA", (W, max(H, 10)), (112, 128, 70, 255))
for im, p in zip(ims, pos):
    sheet.alpha_composite(im, p)
sheet.save(out)
print(len(ims), "Sprites ->", out)
