"""Rendert die Weltkarte des Mittelmeers im Stil einer antiken Karte.

Daten: Natural Earth 1:50m (gemeinfrei), Land und Flüsse.
Aufruf: /opt/artenv/bin/python tools/art/world_map.py <ne_50m_land.shp> <ne_50m_rivers.shp>
Ergebnis: assets/ui/world_map.jpg und assets/ui/world_map.json (Projektion)
"""
import json
import math
import os
import sys

import numpy as np
import shapefile
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
LON0, LON1 = -10.5, 42.5
LAT0, LAT1 = 29.0, 48.6
W = 2400
KX = W / (LON1 - LON0)
KY = KX / math.cos(math.radians(39.0))
H = int(round((LAT1 - LAT0) * KY))
SS = 2  # Supersampling


def proj(lon, lat, s=1):
    return ((lon - LON0) * KX * s, (LAT1 - lat) * KY * s)


def value_noise(h, w, scale, seed, octaves=5):
    rng = np.random.default_rng(seed)
    out = np.zeros((h, w), np.float32)
    amp, total = 1.0, 0.0
    for o in range(octaves):
        cells = max(2, int(scale * 2 ** o))
        gh, gw = int(cells * h / w) + 2, cells + 2
        grid = rng.random((gh, gw)).astype(np.float32)
        img = Image.fromarray((grid * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
        out += np.asarray(img, np.float32) / 255.0 * amp
        total += amp
        amp *= 0.5
    return out / total


def main(land_path, river_path):
    land = shapefile.Reader(land_path)
    mask_img = Image.new("L", (W * SS, H * SS), 0)
    d = ImageDraw.Draw(mask_img)
    for shp in land.shapes():
        pts = shp.points
        parts = list(shp.parts) + [len(pts)]
        for i in range(len(parts) - 1):
            ring = pts[parts[i]:parts[i + 1]]
            xs = [p[0] for p in ring]
            ys = [p[1] for p in ring]
            if max(xs) < LON0 - 5 or min(xs) > LON1 + 5 or max(ys) < LAT0 - 5 or min(ys) > LAT1 + 5:
                continue
            d.polygon([proj(x, y, SS) for x, y in ring], fill=255)
    mask_img = mask_img.resize((W, H), Image.LANCZOS)
    mask = np.asarray(mask_img, np.float32) / 255.0

    # Abstand zur Küste (über Weichzeichner angenähert)
    blur = [np.asarray(mask_img.filter(ImageFilter.GaussianBlur(r)), np.float32) / 255.0 for r in (3, 10, 26, 60)]

    # Gelände: Rauschen als Höhenfeld, im Landesinneren höher
    n1 = value_noise(H, W, 9, 1)
    n2 = value_noise(H, W, 40, 2, 4)
    inland = np.clip(blur[2] * 1.4 - 0.2, 0, 1)
    height = (n1 * 0.75 + n2 * 0.25) * (0.35 + 0.65 * inland)
    gy, gx = np.gradient(height)
    shade = np.clip(0.5 + (-gx * 0.7 - gy * 0.7) * 75.0, 0, 1)

    paper = value_noise(H, W, 60, 3, 3)
    grain = np.random.default_rng(4).random((H, W)).astype(np.float32)

    # Farben (linear gemischt in sRGB, genügt für die Karte)
    land_lo = np.array([0.86, 0.78, 0.60])
    land_hi = np.array([0.72, 0.60, 0.42])
    land_green = np.array([0.66, 0.66, 0.44])
    sea_deep = np.array([0.30, 0.43, 0.45])
    sea_shallow = np.array([0.50, 0.62, 0.58])

    h3 = height[..., None]
    land_col = land_lo * (1 - h3) + land_hi * h3
    green = np.clip((n2 - 0.45) * 2.0, 0, 1)[..., None] * (1 - inland[..., None] * 0.5) * 0.35
    land_col = land_col * (1 - green) + land_green * green
    land_col = land_col * (0.88 + 0.2 * shade[..., None])
    near = np.clip(blur[1] * 1.8, 0, 1)[..., None]
    sea_col = sea_deep * (1 - near) + sea_shallow * near
    sea_col *= 0.92 + 0.12 * paper[..., None]
    m3 = mask[..., None]
    img = land_col * m3 + sea_col * (1 - m3)
    img *= (0.9 + 0.12 * paper[..., None]) * (0.97 + 0.05 * grain[..., None])

    # Vignette
    yy, xx = np.mgrid[0:H, 0:W]
    v = ((xx / W - 0.5) ** 2 * 1.6 + (yy / H - 0.5) ** 2 * 2.4)
    img *= np.clip(1.08 - v * 0.55, 0.55, 1.0)[..., None]
    out = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8), "RGB")

    # Küstenlinien und Wellenlinien vor der Küste
    dr = ImageDraw.Draw(out, "RGBA")
    edges = Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.FIND_EDGES)
    e = np.asarray(edges, np.float32) / 255.0
    coast = Image.fromarray((np.clip(e * 2.2, 0, 1) * 255).astype(np.uint8))
    out.paste(Image.new("RGB", (W, H), (70, 52, 35)), (0, 0), coast)
    for level, alpha in ((0.42, 90), (0.25, 60), (0.12, 40)):
        b = blur[1] if level > 0.3 else blur[2]
        ring = ((b > level) & (b < level + 0.035) & (mask < 0.5)).astype(np.uint8) * alpha
        out.paste(Image.new("RGB", (W, H), (40, 60, 62)), (0, 0), Image.fromarray(ring))

    # Flüsse
    rivers = shapefile.Reader(river_path)
    fields = [f[0] for f in rivers.fields[1:]]
    for rec, shp in zip(rivers.records(), rivers.shapes()):
        r = dict(zip(fields, rec))
        if int(r.get("scalerank", 9)) > 7:
            continue
        pts = shp.points
        parts = list(shp.parts) + [len(pts)]
        for i in range(len(parts) - 1):
            seg = [proj(x, y) for x, y in pts[parts[i]:parts[i + 1]]]
            if len(seg) > 1:
                dr.line(seg, fill=(55, 90, 100, 170), width=2)

    # Beschriftung
    font_path = os.path.join(ROOT, "assets/fonts/Cinzel.ttf")
    def label(text, lon, lat, size, color, spacing=6, alpha=150, angle=0.0):
        f = ImageFont.truetype(font_path, size)
        x, y = proj(lon, lat)
        chars = list(text)
        widths = [f.getlength(c) for c in chars]
        total = sum(widths) + spacing * (len(chars) - 1)
        layer = Image.new("RGBA", (int(total) + 20, size * 2), (0, 0, 0, 0))
        ld = ImageDraw.Draw(layer)
        cx = 10
        for c, w in zip(chars, widths):
            ld.text((cx, size * 0.4), c, font=f, fill=color + (alpha,))
            cx += w + spacing
        if angle:
            layer = layer.rotate(angle, expand=True, resample=Image.BICUBIC)
        out.paste(layer, (int(x - layer.width / 2), int(y - layer.height / 2)), layer)
    sea = (32, 52, 56)
    landc = (92, 62, 38)
    label("MARE NOSTRVM", 18.0, 35.0, 44, sea, 14, 120)
    label("MARE ADRIATICVM", 16.4, 42.75, 17, sea, 3, 120, -38)
    label("MARE AEGAEVM", 25.1, 38.4, 17, sea, 3, 120, -78)
    label("PONTVS EVXINVS", 34.0, 43.4, 26, sea, 8, 120)
    label("MARE TYRRHENVM", 12.4, 39.9, 18, sea, 4, 120)
    label("OCEANVS", -8.2, 39.5, 24, sea, 6, 110)
    label("HISPANIA", -3.6, 40.2, 34, landc, 10)
    label("GALLIA", 2.2, 46.6, 34, landc, 10)
    label("ITALIA", 13.6, 41.9, 24, landc, 8, 150, -50)
    label("AFRICA", 7.5, 31.4, 34, landc, 10)
    label("AEGYPTVS", 30.0, 29.9, 28, landc, 8)
    label("GRAECIA", 22.2, 40.9, 22, landc, 6)
    label("ASIA", 32.0, 39.3, 34, landc, 10)
    label("GERMANIA", 11.5, 48.0, 26, landc, 8)
    label("SYRIA", 37.9, 34.4, 22, landc, 6)

    # Rahmen
    dr.rectangle([4, 4, W - 5, H - 5], outline=(70, 52, 35, 255), width=3)
    dr.rectangle([12, 12, W - 13, H - 13], outline=(70, 52, 35, 140), width=1)

    os.makedirs(os.path.join(ROOT, "assets/ui"), exist_ok=True)
    out.save(os.path.join(ROOT, "assets/ui/world_map.jpg"), quality=90)
    with open(os.path.join(ROOT, "assets/ui/world_map.json"), "w") as f:
        json.dump({"lon0": LON0, "lat1": LAT1, "kx": KX, "ky": KY, "width": W, "height": H}, f, indent=1)
    print("Weltkarte", W, "x", H)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
