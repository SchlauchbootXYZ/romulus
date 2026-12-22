"""Startbild, das die Engine beim Laden zeigt: flacher Schriftzug auf dunklem Grund -> assets/ui/splash.png.

Aufruf: python3 tools/art/splash.py
"""
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
NIGHT, PAPER = (15, 17, 19), (247, 246, 242)           # wie in src/ui/start_theme.gd
SIZE, GAP = 112, 22


def main():
    font = ImageFont.truetype(os.path.join(ROOT, "assets", "fonts", "Cinzel.ttf"), SIZE)
    font.set_variation_by_axes([600])
    img = Image.new("RGB", (1920, 1080), NIGHT)
    d = ImageDraw.Draw(img)
    text = "ROMULUS"
    x = (1920 - sum(d.textlength(c, font) + GAP for c in text) + GAP) / 2
    for c in text:
        d.text((x, 540), c, PAPER, font, anchor="lm")
        x += d.textlength(c, font) + GAP
    img.save(os.path.join(ROOT, "assets", "ui", "splash.png"))


if __name__ == "__main__":
    main()
