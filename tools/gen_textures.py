#!/usr/bin/env python3
"""Erzeugt die kachelbare Rauschtextur für den Terrain-Shader (die Böden rendert tools/art/ground.py).

Aufruf: python3 tools/gen_textures.py   (benötigt numpy und pillow)
Ausgabe: assets/textures/noise.png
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
    noise_tex()
