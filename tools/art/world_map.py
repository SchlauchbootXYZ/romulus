#!/usr/bin/env python3
"""Rendert die Weltkarte des Mittelmeers: Relief aus echten Höhendaten im Stil einer gemalten Karte.

Daten:
  - Natural Earth 1:10m (gemeinfrei): Land, Flüsse, Seen als GeoJSON
  - Terrain Tiles auf AWS (Mapzen; SRTM, GMTED2010, ETOPO1): Höhen und Meerestiefen
Aufruf: python tools/art/world_map.py <Zwischenspeicher>   (lädt fehlende Daten dorthin)
Ergebnis: assets/ui/world_map.jpg und assets/ui/world_map.json (Projektion und Ländernamen).
Beschriftet wird im Spiel, damit die Schrift in jeder Vergrößerung scharf bleibt.
"""
import concurrent.futures as futures
import io
import json
import math
import os
import sys
import urllib.request

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
LON0, LON1 = -10.5, 42.5
LAT0, LAT1 = 29.0, 48.6
W = 6000
KX = W / (LON1 - LON0)
KY = KX / math.cos(math.radians(39.0))
H = int(round((LAT1 - LAT0) * KY / 4)) * 4
SS = 2      # Überabtastung der Küsten und Flüsse
ZOOM = 8    # Stufe der Höhenkacheln
VECTORS = "https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/%s.geojson"
TILES = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/%d/%d/%d.png"

# Text, Länge, Breite, Größe (Bildpunkte bei Kartenbreite 2400), Art, Sperrung, Drehung in Grad
LABELS = [
    ["MARE NOSTRVM", 18.0, 34.9, 44, "sea", 14, 0], ["MARE ADRIATICVM", 16.2, 42.6, 18, "sea", 3, 38],
    ["MARE AEGAEVM", 25.2, 38.6, 17, "sea", 3, 78], ["PONTVS EVXINVS", 34.0, 43.4, 28, "sea", 8, 0],
    ["MARE TYRRHENVM", 12.3, 39.9, 18, "sea", 4, 0], ["OCEANVS", -8.4, 45.0, 26, "sea", 6, 0],
    ["HISPANIA", -3.6, 40.2, 34, "land", 10, 0], ["GALLIA", 2.2, 46.6, 34, "land", 10, 0],
    ["ITALIA", 11.6, 43.9, 22, "land", 6, 40], ["AFRICA", 7.5, 32.2, 34, "land", 10, 0],
    ["AEGYPTVS", 28.6, 29.8, 26, "land", 8, 0], ["GRAECIA", 21.9, 40.4, 20, "land", 5, 0],
    ["ASIA", 32.0, 39.3, 34, "land", 10, 0], ["GERMANIA", 11.5, 48.0, 26, "land", 8, 0],
    ["SYRIA", 38.4, 34.2, 22, "land", 6, 0], ["THRACIA", 25.6, 42.3, 20, "land", 5, 0],
    ["ILLYRICVM", 17.6, 44.4, 20, "land", 5, 0], ["DACIA", 24.5, 46.0, 22, "land", 6, 0],
    ["MAVRETANIA", -4.2, 33.6, 22, "land", 6, 0], ["SARDINIA", 9.1, 40.15, 11, "land", 1, 78],
]


# ------------------------------------------------------------------ Daten
def vectors(cache, name):
    path = os.path.join(cache, name + ".geojson")
    if not os.path.exists(path):
        urllib.request.urlretrieve(VECTORS % name, path)
    with open(path) as f:
        return json.load(f)["features"]


def mercator_x(lon):
    return (lon + 180.0) / 360.0 * 2 ** ZOOM


def mercator_y(lat):
    r = np.radians(lat)
    return (1.0 - np.log(np.tan(r) + 1.0 / np.cos(r)) / math.pi) / 2.0 * 2 ** ZOOM


def elevation(cache):
    """Höhe in Metern je Bildpunkt der Karte."""
    x0, x1 = int(mercator_x(LON0 - 0.1)), int(mercator_x(LON1 + 0.1))
    y0, y1 = int(mercator_y(LAT1 + 0.1)), int(mercator_y(LAT0 - 0.1))
    path = os.path.join(cache, "dem_%d.npy" % ZOOM)
    if not os.path.exists(path):
        dem = np.zeros(((y1 - y0 + 1) * 256, (x1 - x0 + 1) * 256), np.float32)

        def fetch(t):
            data = urllib.request.urlopen(TILES % (ZOOM, t[0], t[1]), timeout=60).read()
            a = np.asarray(Image.open(io.BytesIO(data)).convert("RGB")).astype(np.float32)
            r, c = (t[1] - y0) * 256, (t[0] - x0) * 256
            dem[r:r + 256, c:c + 256] = a[..., 0] * 256 + a[..., 1] + a[..., 2] / 256 - 32768
        with futures.ThreadPoolExecutor(16) as pool:
            list(pool.map(fetch, [(x, y) for x in range(x0, x1 + 1) for y in range(y0, y1 + 1)]))
        np.save(path, dem)
    dem = np.load(path)
    px = (mercator_x(LON0 + (np.arange(W) + 0.5) / KX) - x0) * 256 - 0.5
    py = (mercator_y(LAT1 - (np.arange(H) + 0.5) / KY) - y0) * 256 - 0.5
    ix, iy = px.astype(int), py.astype(int)
    fx, fy = (px - ix).astype(np.float32)[None, :], (py - iy).astype(np.float32)[:, None]
    top = dem[iy][:, ix] * (1 - fx) + dem[iy][:, ix + 1] * fx
    low = dem[iy + 1][:, ix] * (1 - fx) + dem[iy + 1][:, ix + 1] * fx
    return top * (1 - fy) + low * fy


# ------------------------------------------------------------------ Bausteine
def proj(p, s=1):
    return ((p[0] - LON0) * KX * s, (LAT1 - p[1]) * KY * s)


def value_noise(scale, seed, octaves=5):
    rng = np.random.default_rng(seed)
    out = np.zeros((H, W), np.float32)
    amp, total = 1.0, 0.0
    for o in range(octaves):
        cells = max(2, int(scale * 2 ** o))
        grid = rng.random((int(cells * H / W) + 2, cells + 2)).astype(np.float32)
        out += np.asarray(Image.fromarray(grid).resize((W, H), Image.BICUBIC)) * amp
        total += amp
        amp *= 0.5
    return out / total


def blur(img, radius):
    """Großer Weichzeichner über ein verkleinertes Bild."""
    k = max(1, int(radius / 4))
    small = img.resize((W // k, H // k), Image.BOX).filter(ImageFilter.GaussianBlur(radius / k))
    return np.asarray(small.resize((W, H), Image.BICUBIC), np.float32) / 255.0


def smooth(a, sigma):
    """Gaußfilter für Höhenwerte (Pillow kann nur 8 Bit)."""
    n = int(sigma * 3)
    k = np.exp(-0.5 * (np.arange(-n, n + 1) / sigma) ** 2)
    k = (k / k.sum()).astype(np.float32)
    for axis in (0, 1):
        pad = [(n, n) if i == axis else (0, 0) for i in (0, 1)]
        src = np.pad(a, pad, mode="edge")
        a = sum(w * src.take(range(i, i + a.shape[axis]), axis) for i, w in enumerate(k))
    return a.astype(np.float32)


def polygons(features, img, fill):
    d = ImageDraw.Draw(img)
    for f in features:
        g = f["geometry"]
        if g is None:
            continue
        for poly in ([g["coordinates"]] if g["type"] == "Polygon" else g["coordinates"]):
            xs, ys = [p[0] for p in poly[0]], [p[1] for p in poly[0]]
            if max(xs) < LON0 - 1 or min(xs) > LON1 + 1 or max(ys) < LAT0 - 1 or min(ys) > LAT1 + 1:
                continue
            d.polygon([proj(p, SS) for p in poly[0]], fill=fill)
            for hole in poly[1:]:
                d.polygon([proj(p, SS) for p in hole], fill=255 - fill)


def ramp(v, stops):
    out = np.empty(v.shape + (3,), np.float32)
    for c in range(3):
        out[..., c] = np.interp(v, [s[0] for s in stops], [s[1][c] for s in stops])
    return out


def main(cache):
    os.makedirs(cache, exist_ok=True)
    img = Image.new("L", (W * SS, H * SS), 0)
    polygons(vectors(cache, "ne_10m_land"), img, 255)
    polygons([f for f in vectors(cache, "ne_10m_lakes") if f["properties"].get("scalerank", 9) <= 7], img, 0)
    coast = img.resize((W, H), Image.LANCZOS)
    land = np.asarray(coast, np.float32) / 255.0
    h = elevation(cache)

    # Relief: Schattierung von links oben, Gebirge überhöht
    hl = np.maximum(h, 0.0)
    gy, gx = np.gradient(hl)
    slope = 0.028
    nz = 1.0 / np.sqrt((gx * slope) ** 2 + (gy * slope) ** 2 + 1.0)
    shade = (gx * slope * 0.55 + gy * slope * 0.55 + 0.63) * nz
    broad = np.asarray(Image.fromarray(smooth(np.asarray(Image.fromarray(hl).resize((W // 6, H // 6), Image.BOX)), 5)).resize((W, H), Image.BICUBIC))
    by, bx = np.gradient(broad)
    shade = shade * 0.72 + np.clip(0.63 + (bx + by) * 0.030, 0.1, 1.2) * 0.28

    n_big, n_mid, n_fine = value_noise(7, 1), value_noise(60, 2, 4), value_noise(500, 3, 3)
    lat = (LAT1 - np.arange(H) / KY)[:, None]
    # Trockenheit: Süden und Hochland karg, Küsten und Norden grün
    dry = np.clip((38.5 - lat) / 7.0 + (n_big - 0.5) * 1.3, 0, 1)
    green = ramp(hl, [(0, (0.60, 0.62, 0.40)), (300, (0.62, 0.61, 0.40)), (900, (0.66, 0.58, 0.40)), (1700, (0.64, 0.53, 0.40)), (2600, (0.80, 0.76, 0.69)), (3600, (0.95, 0.94, 0.91))])
    sand = ramp(hl, [(0, (0.82, 0.72, 0.51)), (400, (0.79, 0.66, 0.45)), (1200, (0.70, 0.55, 0.38)), (2200, (0.68, 0.57, 0.45)), (3600, (0.93, 0.91, 0.87))])
    ground = green * (1 - dry[..., None]) + sand * dry[..., None]
    # Wälder als feine dunkle Tupfen in feuchten Lagen
    wood = np.clip((n_mid - 0.50) * 5, 0, 1) * np.clip(1 - dry * 1.6, 0, 1) * np.clip(1 - hl / 1900, 0, 1) * np.clip((n_fine - 0.42) * 5, 0, 1)
    ground = ground * (1 - 0.32 * wood[..., None]) + np.array([0.25, 0.32, 0.17]) * 0.32 * wood[..., None]
    ground *= (0.42 + 0.92 * shade)[..., None]

    # Meer: Tiefe aus den Höhendaten, helle Säume an der Küste
    near = [blur(coast, r) for r in (6, 18, 44)]
    depth = smooth(np.minimum(h, 0.0), 3)
    sea = ramp(-depth, [(0, (0.42, 0.62, 0.61)), (60, (0.33, 0.54, 0.56)), (300, (0.24, 0.44, 0.50)), (1500, (0.17, 0.35, 0.43)), (3500, (0.12, 0.27, 0.36))])
    dgy, dgx = np.gradient(depth)
    sea *= np.clip(1.0 + (dgx + dgy) * 0.0035, 0.82, 1.15)[..., None]
    sea += (np.clip(near[1] * 1.7, 0, 1) ** 2 * 0.13)[..., None]
    sea *= (0.93 + 0.14 * n_mid)[..., None]

    m = land[..., None]
    out = ground * m + sea * (1 - m)
    # Wasserlinien wie auf alten Stichen
    for lvl, width, a in ((0.30, 0.030, 0.30), (0.17, 0.020, 0.22), (0.08, 0.013, 0.16)):
        line = np.clip(1 - np.abs(near[2] - lvl) / width, 0, 1) * (1 - land) * a
        out = out * (1 - line[..., None]) + np.array([0.80, 0.86, 0.80]) * line[..., None]
    # Küste: dunkle Linie, innen ein weicher Schatten
    out *= (1 - 0.22 * land * np.clip(1.4 - near[0] * 1.4, 0, 1))[..., None]
    edge = np.clip(4 * land * (1 - land), 0, 1) * 0.85
    wide = np.asarray(Image.fromarray((edge * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.1)), np.float32) / 255 * 1.5
    out = out * (1 - np.clip(wide, 0, 0.9)[..., None]) + np.array([0.22, 0.15, 0.10]) * np.clip(wide, 0, 0.9)[..., None]

    # Flüsse
    rv = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(rv)
    for f in vectors(cache, "ne_10m_rivers_lake_centerlines"):
        g, rank = f["geometry"], f["properties"].get("scalerank", 9)
        if g is None or rank > 8:
            continue
        for seg in ([g["coordinates"]] if g["type"] == "LineString" else g["coordinates"]):
            pts = [proj(p) for p in seg]
            if len(pts) > 1 and any(-50 < x < W + 50 and -50 < y < H + 50 for x, y in pts):
                d.line(pts, fill=255, width=max(2, int(7 - rank * 0.6)), joint="curve")
    r = np.asarray(rv.filter(ImageFilter.GaussianBlur(0.8)), np.float32) / 255 * land * 0.85
    out = out * (1 - r[..., None]) + np.array([0.20, 0.40, 0.47]) * r[..., None]

    # Pergament
    grain = np.random.default_rng(4).random((H, W)).astype(np.float32)
    out *= ((0.92 + 0.14 * n_big) * (0.965 + 0.05 * grain + 0.03 * n_fine))[..., None]
    out = out * 0.93 + np.array([0.80, 0.68, 0.46]) * 0.07
    pic = Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), "RGB")
    pic.save(os.path.join(ROOT, "assets/ui/world_map.jpg"), quality=88)
    with open(os.path.join(ROOT, "assets/ui/world_map.json"), "w") as f:
        json.dump({"lon0": LON0, "lat1": LAT1, "kx": KX, "ky": KY, "width": W, "height": H, "labels": LABELS}, f, indent=1)
    print("Weltkarte", W, "x", H)


if __name__ == "__main__":
    main(sys.argv[1])
