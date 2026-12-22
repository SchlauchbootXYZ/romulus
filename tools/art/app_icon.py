"""Programmsymbol für Romulus: Tempelfront im Lorbeerkranz.

Erzeugt assets/ui/icon.png (1024 px), assets/ui/icon.icns (macOS), assets/ui/icon.ico (Windows) und
icon.png im Projektwurzelverzeichnis (Fenster- und Linux-Symbol).

Aufruf: /opt/artenv/bin/python tools/art/app_icon.py
"""
import math
import os

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
S = 2048  # Arbeitsgröße, am Ende auf 1024 verkleinert

RED_HI = (150, 46, 26)
RED_LO = (62, 16, 9)
GOLD = (233, 196, 112)
GOLD_DARK = (168, 120, 52)
CREAM = (246, 232, 196)
SHADOW = (30, 8, 4)


def radial_bg(size, inner, outer, center=(0.5, 0.38)):
    w = h = size
    img = Image.new("RGB", (w, h))
    px = img.load()
    cx, cy = center[0] * w, center[1] * h
    rmax = math.hypot(max(cx, w - cx), max(cy, h - cy))
    for y in range(h):
        for x in range(0, w):
            t = min(1.0, math.hypot(x - cx, y - cy) / rmax)
            t = t ** 1.3
            px[x, y] = tuple(int(inner[i] + (outer[i] - inner[i]) * t) for i in range(3))
    return img


def rounded_mask(size, box, radius):
    m = Image.new("L", (size, size), 0)
    ImageDraw.Draw(m).rounded_rectangle(box, radius=radius, fill=255)
    return m


def leaf(draw, cx, cy, length, width, angle, fill, vein=None):
    """Spitzes Blatt als Polygon entlang der Richtung angle (Radiant)."""
    pts = []
    n = 24
    ca, sa = math.cos(angle), math.sin(angle)
    for i in range(n + 1):
        t = i / n
        r = math.sin(math.pi * t) ** 0.8 * width / 2
        pts.append((t * length, r))
    for i in range(n, -1, -1):
        t = i / n
        r = math.sin(math.pi * t) ** 0.8 * width / 2
        pts.append((t * length, -r))
    poly = [(cx + x * ca - y * sa, cy + x * sa + y * ca) for x, y in pts]
    draw.polygon(poly, fill=fill)
    if vein:
        draw.line([(cx, cy), (cx + length * 0.85 * ca, cy + length * 0.85 * sa)], fill=vein, width=max(2, int(width * 0.08)))


def wreath(draw, cx, cy, radius, side, scale):
    """Eine Kranzhälfte: Zweig von unten nach oben, Blätter paarweise."""
    a0 = math.radians(100 if side < 0 else 80)
    a1 = math.radians(232 if side < 0 else -52)
    steps = 15
    stem = []
    for i in range(steps + 1):
        t = i / steps
        a = a0 + (a1 - a0) * t
        stem.append((cx + math.cos(a) * radius, cy + math.sin(a) * radius))
    draw.line(stem, fill=GOLD_DARK, width=int(14 * scale), joint="curve")
    for i in range(1, steps + 1):
        t = i / steps
        a = a0 + (a1 - a0) * t
        px, py = cx + math.cos(a) * radius, cy + math.sin(a) * radius
        # Tangente in Wuchsrichtung
        tang = a + (math.pi / 2 if side > 0 else -math.pi / 2) * (-1)
        size = (1.0 - 0.45 * t) * scale
        for k in (-1, 1):
            ang = tang + k * math.radians(38)
            leaf(draw, px, py, 120 * size, 50 * size, ang, GOLD, GOLD_DARK)
    # Spitzenblatt
    a = a1
    px, py = cx + math.cos(a) * radius, cy + math.sin(a) * radius
    tang = a + (math.pi / 2 if side > 0 else -math.pi / 2) * (-1)
    leaf(draw, px, py, 90 * scale, 40 * scale, tang, GOLD, GOLD_DARK)


def temple(draw, cx, base_y, w, color, shade):
    """Tempelfront: Stufen, vier Säulen, Gebälk, Giebel."""
    h_cols = w * 0.52
    step_h = w * 0.055
    # Stufen
    for i in range(3):
        sw = w * (1.0 - i * 0.06)
        y = base_y - i * step_h
        draw.rectangle([cx - sw / 2, y - step_h, cx + sw / 2, y], fill=color)
        draw.line([cx - sw / 2, y, cx + sw / 2, y], fill=shade, width=max(2, int(step_h * 0.18)))
    top_steps = base_y - 3 * step_h
    # Säulen
    inner = w * 0.80
    n = 4
    col_w = inner * 0.12
    for i in range(n):
        x = cx - inner / 2 + col_w / 2 + i * (inner - col_w) / (n - 1)
        draw.rectangle([x - col_w / 2, top_steps - h_cols, x + col_w / 2, top_steps], fill=color)
        # Kanneluren
        for f in (-0.22, 0.0, 0.22):
            fx = x + f * col_w
            draw.line([fx, top_steps - h_cols * 0.92, fx, top_steps - h_cols * 0.06], fill=shade, width=max(2, int(col_w * 0.07)))
        # Kapitell
        draw.rectangle([x - col_w * 0.72, top_steps - h_cols - col_w * 0.32, x + col_w * 0.72, top_steps - h_cols], fill=color)
    # Gebälk
    ent_top = top_steps - h_cols - col_w * 0.32
    ent_h = w * 0.09
    draw.rectangle([cx - w * 0.47, ent_top - ent_h, cx + w * 0.47, ent_top], fill=color)
    draw.line([cx - w * 0.47, ent_top - ent_h * 0.45, cx + w * 0.47, ent_top - ent_h * 0.45], fill=shade, width=max(2, int(ent_h * 0.1)))
    # Giebel
    g_base = ent_top - ent_h - w * 0.015
    g_h = w * 0.24
    draw.polygon([(cx - w * 0.52, g_base), (cx + w * 0.52, g_base), (cx, g_base - g_h)], fill=color)
    # Tympanon
    inset = w * 0.07
    draw.polygon([(cx - w * 0.52 + inset * 1.9, g_base - inset * 0.45), (cx + w * 0.52 - inset * 1.9, g_base - inset * 0.45),
                  (cx, g_base - g_h + inset * 0.9)], fill=shade)
    return g_base - g_h


def main():
    margin = int(S * 0.098)  # Apple-Raster: 824 von 1024
    box = [margin, margin, S - margin, S - margin]
    radius = int((S - 2 * margin) * 0.225)

    canvas = Image.new("RGBA", (S, S), (0, 0, 0, 0))

    # Schlagschatten
    sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle([box[0], box[1] + 24, box[2], box[3] + 24], radius=radius, fill=(0, 0, 0, 150))
    sh = sh.filter(ImageFilter.GaussianBlur(28))
    canvas.alpha_composite(sh)

    bg = radial_bg(S // 4, RED_HI, RED_LO).resize((S, S), Image.BICUBIC).convert("RGBA")
    mask = rounded_mask(S, box, radius)
    body = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    body.paste(bg, (0, 0), mask)

    d = ImageDraw.Draw(body)
    # Goldrahmen
    inset = int(S * 0.028)
    d.rounded_rectangle([box[0] + inset, box[1] + inset, box[2] - inset, box[3] - inset],
                        radius=radius - inset, outline=GOLD_DARK, width=int(S * 0.008))

    cx, cy = S / 2, S * 0.53
    # Kranz (mit weichem Schatten)
    deco = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    dd = ImageDraw.Draw(deco)
    wreath(dd, cx, cy, S * 0.30, -1, 1.55)
    wreath(dd, cx, cy, S * 0.30, 1, 1.55)
    top = temple(dd, cx, S * 0.70, S * 0.40, CREAM, (196, 170, 120))
    # Band unten
    dd.ellipse([cx - S * 0.035, cy + S * 0.28, cx + S * 0.035, cy + S * 0.33], fill=GOLD)

    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    shadow.paste((SHADOW[0], SHADOW[1], SHADOW[2], 170), (0, 14), deco.split()[3])
    shadow = shadow.filter(ImageFilter.GaussianBlur(14))
    body.alpha_composite(shadow)
    body.alpha_composite(deco)

    # Glanz oben
    gloss = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gd = ImageDraw.Draw(gloss)
    gd.ellipse([-S * 0.2, -S * 0.75, S * 1.2, S * 0.42], fill=(255, 235, 200, 26))
    gm = Image.new("L", (S, S), 0)
    gm.paste(gloss.split()[3], (0, 0), mask)
    gloss.putalpha(gm)
    body.alpha_composite(gloss)

    canvas.alpha_composite(body)
    out = canvas.resize((1024, 1024), Image.LANCZOS)

    os.makedirs(os.path.join(ROOT, "assets", "ui"), exist_ok=True)
    out.save(os.path.join(ROOT, "assets", "ui", "icon.png"))
    out.resize((256, 256), Image.LANCZOS).save(os.path.join(ROOT, "icon.png"))
    out.save(os.path.join(ROOT, "assets", "ui", "icon.icns"),
             sizes=[(16, 16), (32, 32), (64, 64), (128, 128), (256, 256), (512, 512), (1024, 1024)])
    out.save(os.path.join(ROOT, "assets", "ui", "icon.ico"),
             sizes=[(16, 16), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    print("Symbol geschrieben")


if __name__ == "__main__":
    main()
