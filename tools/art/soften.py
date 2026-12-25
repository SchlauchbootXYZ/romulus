#!/usr/bin/env python3
"""Lässt den mitgemalten Boden der Gebäude zum Rand des Grundstücks hin unregelmäßig auslaufen, damit keine Rauten mit
harten Kanten in der Landschaft liegen. Darunter zeichnet der Boden-Shader Erde, Pflaster oder Wiese weiter.

Was Boden ist, sagt das Formbild (Höhe im Blaukanal), darum läuft das Skript nach relief.py. Bearbeitete Bilder tragen im
Manifest den Vermerk „soft“ und bleiben beim nächsten Lauf unberührt.

    python tools/art/soften.py                 # alles, was noch hart endet
    python tools/art/soften.py house_ forum    # nur Schlüssel mit diesen Präfixen
"""
import json
import os
import re
import sys
import zlib
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image, ImageFilter

OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "sprites")) + "/"
SKIP = ("tree_", "rock_", "crag_", "aqueduct", "bridge_", "quay_", "wall_stone", "hedge_row", "fence", "balustrade", "colonnade", "garden_wall", "box_hedge", "archway", "circus_", "ruin_")
# Kaimauern enden am Wasser wirklich gerade
QUAYS = ("dock_", "fishing_wharf_", "jetty_", "lighthouse_", "naval_harbour_", "promenade_", "shipyard_")
# Rasen: auch die Halme laufen mit aus
LAWNS = ("garden_", "park", "rose_garden", "sacred_grove", "flowerbed_", "meadow_", "horti", "pond_garden", "orchard", "grotto", "copse", "temple_diana", "mausoleum")


def still(key):
    """Bewegte Bilder (waterwheel_f3_r1) laufen genauso aus wie ihr Standbild, sonst flackert der Rand"""
    return re.sub(r"_f\d+(?=_r\d$|$)", "", key)


def noise(w, h, step, rng):
    """Weiches Rauschen 0..1 mit Zellen von step Bildpunkten"""
    g = rng.random((int(h / step) + 3, int(w / step) + 3)).astype(np.float32)
    y, x = np.arange(h, dtype=np.float32) / step, np.arange(w, dtype=np.float32) / step
    yi, xi = y.astype(int), x.astype(int)
    fy, fx = (y - yi)[:, None], (x - xi)[None, :]
    fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
    a, b = g[yi][:, xi], g[yi][:, xi + 1]
    c, d = g[yi + 1][:, xi], g[yi + 1][:, xi + 1]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def border(e, w, h):
    """Abstand jedes Bildpunkts, auf dem Boden gedacht, zum Rand der Grundfläche in Feldern (innen positiv)"""
    half = 32.0 * e["res"]
    sx = (np.arange(w, dtype=np.float32)[None, :] + 0.5 - e["anchor"][0]) / half
    sy = (np.arange(h, dtype=np.float32)[:, None] + 0.5 - e["anchor"][1]) / (half * 0.5)
    x, y = (sx + sy) * 0.5, (sy - sx) * 0.5
    fw, fh = e["footprint"]
    return np.minimum(np.minimum(x, fw - x), np.minimum(y, fh - y))


def opened(alpha):
    """Deckung ohne feine Linien; breite Schatten bleiben unverändert"""
    im = Image.fromarray((alpha * 255).astype(np.uint8))
    return np.asarray(im.filter(ImageFilter.MinFilter(5)).filter(ImageFilter.MaxFilter(5))).astype(np.float32) / 255.0


def soften(job):
    key, e = job
    path = OUT + e["file"]
    with Image.open(path) as im:
        a = np.asarray(im.convert("RGBA")).copy()
    h, w = a.shape[:2]
    with Image.open(OUT + still(key) + "_g.webp") as g:
        tall = np.asarray(g.convert("RGB").resize((w, h), Image.BILINEAR))[..., 2]
    limit = 4 if key.startswith(LAWNS) else 1
    ground = Image.fromarray(((tall <= limit) * 255).astype(np.uint8))
    # dicht an Mauern und Stufen bleibt der Boden stehen, sonst bekämen sie einen hellen Saum
    ground = np.asarray(ground.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(1.2))).astype(np.float32) / 255.0
    rng = np.random.default_rng(zlib.crc32(still(key).encode()))
    tile = 64.0 * e["res"] / 2
    n = 0.50 * noise(w, h, tile * 0.42, rng) + 0.30 * noise(w, h, tile * 0.15, rng) + 0.20 * noise(w, h, tile * 0.045, rng)
    size = e["footprint"][0]
    reach = min(0.13 + 0.05 * size, 0.34) * (1.45 if key.startswith(LAWNS) else 1.0)
    d = border(e, w, h)
    t = np.clip((d + (n - 0.62) * reach * 1.9) / (reach * 0.62) + 0.10, 0, 1)
    keep = 1 - ground * (1 - t * t * (3 - 2 * t))
    rgb, alpha = a[..., :3].astype(np.float32), a[..., 3].astype(np.float32) / 255.0
    # Schatten auf dem Boden bleiben liegen, auch wo der Boden selbst verschwindet
    lum = np.asarray(Image.fromarray(rgb.max(axis=2).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3))).astype(np.float32)
    floor = lum[(ground > 0.9) & (alpha > 0.99)]
    lit = np.percentile(floor, 75) if floor.size else 255.0
    shade = np.clip((1 - lum / max(lit, 1.0) - 0.30) / 0.35, 0, 1) * 0.45
    solid = alpha > 0.98
    out = np.where(solid, keep + (1 - keep) * shade, alpha)
    rgb = np.where(solid[..., None], rgb * (keep / np.maximum(out, 1e-3))[..., None], rgb)
    # die geglätteten Bildpunkte genau auf der Kante: sonst bliebe die Raute als feine Linie stehen
    y, x = np.nonzero((np.abs(d) < 4.0 / tile) & ~solid & (ground > 0.3))
    away = np.clip(np.where(y > e["anchor"][1] + size * 16.0 * e["res"], y + 7, y - 7), 0, h - 1)
    far = np.where(solid[away, x], 0.0, alpha[away, x])
    out[y, x] = np.minimum(out[y, x], far)
    rgb[y, x] = 0
    # Höfe enden schon im Modell in einer Zackenlinie: auch ihre geglätteten Bildpunkte verschwinden, Schatten (dunkel) bleiben
    rim = ~solid & (ground > 0.3) & (rgb.max(axis=2) > (14 if key.startswith(LAWNS) else 48))
    out = np.where(rim, out * np.clip((t - 0.06) / 0.30, 0, 1), out)
    out = np.where(~solid & (ground > 0.3) & (np.abs(d) < 8.0 / tile), np.minimum(out, opened(out)), out)
    a = np.dstack([np.clip(rgb, 0, 255), out * 255.0]).round().astype(np.uint8)
    Image.fromarray(a, "RGBA").save(path, quality=95, alpha_quality=100, method=5)
    return key


def main():
    only = tuple(sys.argv[1:])
    with open(OUT + "manifest.json") as f:
        data = json.load(f)
    jobs = [(k, e) for k, e in data.items() if not e.get("soft") and "frame" not in e and e["footprint"][0] >= 1 and not k.startswith(SKIP + QUAYS)
            and k[-2:] not in ("_n", "_m", "_s") and os.path.exists(OUT + still(k) + "_g.webp") and (not only or k.startswith(only))]
    with ProcessPoolExecutor() as pool:
        for key in pool.map(soften, jobs, chunksize=4):
            data[key]["soft"] = True
    with open(OUT + "manifest.json", "w") as f:
        json.dump(data, f, indent=1, sort_keys=True)
    print(len(jobs), "Bilder")


if __name__ == "__main__":
    main()
