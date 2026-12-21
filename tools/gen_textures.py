#!/usr/bin/env python3
"""Erzeugt kachelbare Bodentexturen und Rauschtexturen für den Terrain-Shader.

Aufruf: python3 tools/gen_textures.py   (benötigt numpy und pillow)
Ausgabe: assets/textures/ground_*.png, assets/textures/noise.png
"""
import os
import numpy as np
from PIL import Image

SIZE = 512
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures")
rng = np.random.default_rng(1234)


def value_noise(period, size=SIZE, seed=None):
    """Periodische Value-Noise mit kubischer Interpolation (kachelbar)."""
    r = np.random.default_rng(seed) if seed is not None else rng
    grid = r.random((period, period))
    coords = np.arange(size) * period / size
    i0 = np.floor(coords).astype(int)
    t = coords - i0
    t = t * t * (3 - 2 * t)
    i1 = (i0 + 1) % period
    i0 %= period
    a = grid[np.ix_(i0, i0)]
    b = grid[np.ix_(i0, i1)]
    c = grid[np.ix_(i1, i0)]
    d = grid[np.ix_(i1, i1)]
    ty = t[:, None]
    tx = t[None, :]
    top = a * (1 - tx) + b * tx
    bot = c * (1 - tx) + d * tx
    return top * (1 - ty) + bot * ty


def fbm(base_period, octaves=5, gain=0.5, size=SIZE, seed=None):
    total = np.zeros((size, size))
    amp = 1.0
    norm = 0.0
    period = base_period
    for o in range(octaves):
        if period > size:
            break
        total += amp * value_noise(period, size, None if seed is None else seed + o)
        norm += amp
        amp *= gain
        period *= 2
    return total / norm


def worley(points_n, size=SIZE, seed=None):
    """Kachelbares Worley-Rauschen: (F1, F2, Zellindex)."""
    r = np.random.default_rng(seed)
    pts = r.random((points_n, 2)) * size
    # Punkte für Kachelbarkeit spiegeln
    offs = [(-size, -size), (-size, 0), (-size, size), (0, -size), (0, 0), (0, size), (size, -size), (size, 0), (size, size)]
    allp = np.concatenate([pts + np.array(o) for o in offs])
    ids = np.tile(np.arange(points_n), 9)
    yy, xx = np.mgrid[0:size, 0:size]
    f1 = np.full((size, size), 1e9)
    f2 = np.full((size, size), 1e9)
    cell = np.zeros((size, size), dtype=int)
    for k, (px, py) in enumerate(allp):
        # nur Punkte in der Nähe berücksichtigen (Bounding-Box-Filter)
        d = np.hypot(xx - px, yy - py)
        closer = d < f1
        f2 = np.where(closer, f1, np.minimum(f2, d))
        cell = np.where(closer, ids[k], cell)
        f1 = np.where(closer, d, f1)
    return f1, f2, cell


def colorize(t, stops):
    """t in [0,1] -> RGB über Farbverlauf [(pos, (r,g,b)), ...]"""
    t = np.clip(t, 0, 1)
    out = np.zeros(t.shape + (3,))
    for i in range(len(stops) - 1):
        p0, c0 = stops[i]
        p1, c1 = stops[i + 1]
        m = (t >= p0) & (t <= p1)
        f = ((t - p0) / max(p1 - p0, 1e-6))[m]
        for ch in range(3):
            out[..., ch][m] = c0[ch] + (c1[ch] - c0[ch]) * f
    return out


def speckle(density, seed):
    r = np.random.default_rng(seed)
    return (r.random((SIZE, SIZE)) < density).astype(float)


def blur(a, radius=1):
    out = a.copy()
    for _ in range(radius):
        out = (out + np.roll(out, 1, 0) + np.roll(out, -1, 0) + np.roll(out, 1, 1) + np.roll(out, -1, 1)) / 5
    return out


def save(name, rgb, height=None):
    rgb = np.clip(rgb, 0, 255).astype(np.uint8)
    if height is not None:
        a = np.clip(height * 255, 0, 255).astype(np.uint8)
        img = Image.fromarray(np.dstack([rgb, a]), "RGBA")
    else:
        img = Image.fromarray(rgb, "RGB")
    img.save(os.path.join(OUT, name), optimize=True)
    print("geschrieben:", name)


def grass(lush):
    n = fbm(4, 6, 0.55, seed=10 + lush)
    detail = fbm(64, 3, 0.5, seed=20 + lush)
    blades = blur(speckle(0.12, 30 + lush), 1)
    clumps = fbm(16, 3, 0.5, seed=40 + lush)
    if lush:
        stops = [(0.0, (58, 92, 34)), (0.45, (82, 118, 44)), (0.75, (104, 134, 52)), (1.0, (128, 146, 62))]
    else:
        stops = [(0.0, (104, 112, 52)), (0.45, (128, 132, 62)), (0.75, (148, 144, 72)), (1.0, (166, 154, 86))]
    t = n * 0.6 + clumps * 0.25 + detail * 0.15
    t = (t - t.min()) / (t.max() - t.min())
    rgb = colorize(t, stops)
    rgb *= (0.9 + 0.18 * blades[..., None])
    rgb *= (0.92 + 0.12 * detail[..., None])
    if lush:
        # vereinzelte Blüten
        flowers = speckle(0.0012, 77)
        rgb[flowers > 0] = [222, 206, 120]
        flowers2 = speckle(0.0008, 78)
        rgb[flowers2 > 0] = [210, 150, 170]
    h = 0.5 + 0.5 * (clumps - 0.5)
    return rgb, h


def forest_floor():
    n = fbm(8, 6, 0.55, seed=50)
    leaves = blur(speckle(0.2, 51), 1)
    t = (n - n.min()) / (n.max() - n.min())
    rgb = colorize(t, [(0, (54, 62, 30)), (0.5, (78, 80, 38)), (1, (104, 94, 52))])
    rgb *= (0.85 + 0.25 * leaves[..., None])
    return rgb, 0.4 + 0.3 * n


def sand():
    n = fbm(4, 5, 0.5, seed=60)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    warp = fbm(4, 3, 0.5, seed=61) * 40
    ripples = 0.5 + 0.5 * np.sin((xx + yy * 0.3 + warp * 6) * 2 * np.pi / 32)
    grains = speckle(0.25, 62)
    t = n * 0.75 + ripples * 0.12 + grains * 0.06
    t = (t - t.min()) / (t.max() - t.min())
    rgb = colorize(t, [(0, (190, 166, 116)), (0.5, (214, 190, 138)), (1, (232, 212, 164))])
    return rgb, 0.3 + 0.2 * n


def dry_earth():
    n = fbm(4, 6, 0.55, seed=70)
    f1, f2, _ = worley(70, seed=71)
    cracks = np.clip((f2 - f1) / 3.0, 0, 1)
    grains = blur(speckle(0.15, 72), 1)
    t = (n - n.min()) / (n.max() - n.min())
    rgb = colorize(t, [(0, (156, 112, 72)), (0.5, (184, 140, 92)), (1, (206, 168, 116))])
    rgb *= (0.72 + 0.28 * cracks[..., None])
    rgb *= (0.94 + 0.1 * grains[..., None])
    return rgb, 0.4 + 0.3 * n


def rock_ground():
    n = fbm(8, 6, 0.55, seed=80)
    f1, f2, cell = worley(220, seed=81)
    pebble = np.clip((f2 - f1) / 6.0, 0, 1)
    tone = (cell * 7919 % 97) / 97.0
    t = n * 0.6 + tone * 0.4
    rgb = colorize(t, [(0, (98, 92, 84)), (0.5, (128, 120, 108)), (1, (160, 150, 134))])
    rgb *= (0.7 + 0.3 * pebble[..., None])
    return rgb, 0.6 + 0.4 * pebble


def mud():
    n = fbm(8, 6, 0.55, seed=90)
    t = (n - n.min()) / (n.max() - n.min())
    rgb = colorize(t, [(0, (92, 78, 54)), (0.5, (118, 100, 70)), (1, (140, 122, 88))])
    return rgb, 0.3 + 0.2 * n


def noise_tex():
    r = fbm(4, 6, 0.5, seed=100)
    g = fbm(16, 4, 0.5, seed=101)
    b = fbm(32, 3, 0.5, seed=102)
    a = fbm(2, 7, 0.6, seed=103)
    chans = []
    for c in (r, g, b, a):
        c = (c - c.min()) / (c.max() - c.min())
        chans.append((c * 255).astype(np.uint8))
    Image.fromarray(np.dstack(chans), "RGBA").save(os.path.join(OUT, "noise.png"), optimize=True)
    print("geschrieben: noise.png")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    # Reihenfolge entspricht den Ebenen im Texture2DArray (siehe terrain_layer.gd)
    save("ground_0_grass.png", *grass(False))
    save("ground_1_meadow.png", *grass(True))
    save("ground_2_forest.png", *forest_floor())
    save("ground_3_rock.png", *rock_ground())
    save("ground_4_sand.png", *sand())
    save("ground_5_dry.png", *dry_earth())
    save("ground_6_mud.png", *mud())
    noise_tex()
