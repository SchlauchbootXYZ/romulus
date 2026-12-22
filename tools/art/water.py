#!/usr/bin/env python3
"""Wasseroberfläche als kachelbare Textur (assets/textures/water.png) für den Boden-Shader.

R, G  Neigung der Wellen (0,5 = eben)      B  Schaumgewebe      A  Lichtnetze am Grund
Die Wellen entstehen aus einem Spektrum mit zufälligen Phasen, wie bei echtem Wind über Wasser;
Schaum und Lichtnetze aus gebogenen Zellgrenzen.
"""
import os
import numpy as np
from PIL import Image

N = 512
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "textures", "water.png")


def field(rng, spectrum):
    """Kachelbares Zufallsfeld mit gegebenem Spektrum, Mittel 0 und Streuung 1."""
    k = np.fft.fftfreq(N) * N
    kx, ky = np.meshgrid(k, k)
    r = np.hypot(kx, ky)
    r[0, 0] = 1.0
    amp = spectrum(kx, ky, r)
    amp[0, 0] = 0.0
    f = np.fft.ifft2(amp * np.exp(2j * np.pi * rng.random((N, N)))).real
    return f / f.std()


def waves(rng):
    """Wind aus einer Hauptrichtung: lange Wellen gerichtet, kurze Kräusel in alle Richtungen."""
    def spec(kx, ky, r):
        ang = np.cos(np.arctan2(ky, kx) - 0.6)
        return r ** -2.05 * np.exp(-(3.2 / r) ** 2) * np.exp(-(r / 105.0) ** 2) * (0.25 + 0.75 * ang ** 2)
    return field(rng, spec)


def cells(rng, count, bend):
    """Abstand zur nächsten Zellgrenze (kachelbar), Koordinaten durch Rauschen verbogen."""
    y, x = np.mgrid[0:N, 0:N].astype(np.float32)
    low = lambda kx, ky, r: r ** -2.2 * np.exp(-(r / 14.0) ** 2)
    x = x + field(rng, low) * bend
    y = y + field(rng, low) * bend
    pts = rng.random((count, 2)) * N
    d1 = np.full((N, N), 1e9, np.float32)
    d2 = d1.copy()
    for (px, py) in pts:
        dx = np.abs(x - px) % N
        dy = np.abs(y - py) % N
        d = np.hypot(np.minimum(dx, N - dx), np.minimum(dy, N - dy))
        d2 = np.where(d < d1, d1, np.minimum(d2, d))
        d1 = np.minimum(d1, d)
    return d2 - d1


def main():
    rng = np.random.default_rng(7)
    h = waves(rng)
    sx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    sy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    s = 0.5 / (3.2 * max(sx.std(), sy.std()))
    lace = np.exp(-cells(rng, 230, 9.0) / 3.4) * 0.75 + np.exp(-cells(rng, 900, 5.0) / 2.0) * 0.45
    lace *= 0.55 + 0.45 * np.clip(field(rng, lambda kx, ky, r: r ** -1.6 * np.exp(-(r / 30.0) ** 2)) * 0.6 + 0.6, 0, 1.4)
    net = np.exp(-cells(rng, 170, 16.0) / 4.2) + 0.6 * np.exp(-cells(rng, 240, 14.0) / 3.0)
    out = np.stack([0.5 + sx * s, 0.5 + sy * s, np.clip(lace, 0, 1), np.clip(net / 1.25, 0, 1)], axis=2)
    a = np.clip(out * 255.0 + 0.5, 0, 255).astype(np.uint8)
    a[..., 3] = np.maximum(a[..., 3], 1)    # Alpha 0 würde Godot beim Einlesen einfärben
    Image.fromarray(a, "RGBA").save(OUT, optimize=True)


if __name__ == "__main__":
    main()
