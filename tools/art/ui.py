#!/usr/bin/env python3
"""Erzeugt die Bausteine der Oberfläche: Marmortafeln, Mäanderband, Knöpfe und den Symbolsatz (SVG).

Aufruf: python tools/art/ui.py   (braucht nur numpy und Pillow, kein Blender)"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "ui")) + "/"

RED = (134, 38, 28)
RED_DARK = (92, 24, 18)
GOLD = (201, 155, 78)
GOLD_LIGHT = (240, 210, 140)
BRONZE = (122, 84, 42)
MARBLE = (208, 190, 158)
rng = np.random.default_rng(7)


# ------------------------------------------------------------------ Flächen
def noise(w, h, cell, octaves=4):
    """Kachelbares Wertrauschen 0..1."""
    out = np.zeros((h, w))
    amp, total = 1.0, 0.0
    for o in range(octaves):
        n = max(2, int(round(w / cell * 2 ** o)))
        m = max(2, int(round(h / cell * 2 ** o)))
        g = rng.random((m, n))
        ys, xs = np.linspace(0, m, h, endpoint=False), np.linspace(0, n, w, endpoint=False)
        y0, x0 = ys.astype(int), xs.astype(int)
        fy, fx = (ys - y0)[:, None], (xs - x0)[None, :]
        fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
        a, b = g[y0][:, x0], g[y0][:, (x0 + 1) % n]
        c, d = g[(y0 + 1) % m][:, x0], g[(y0 + 1) % m][:, (x0 + 1) % n]
        out += amp * ((a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy)
        total += amp
        amp *= 0.55
    return out / total


def marble(w, h, base=MARBLE, vein=(158, 132, 98), strength=0.34):
    n = noise(w, h, 170, 5)
    v = np.abs(np.sin((n * 5.0 + noise(w, h, 110, 4) * 2.2) * math.pi))
    v = np.clip(1 - v * 6.5, 0, 1) ** 1.6 * strength
    cloud = (noise(w, h, 120, 4) - 0.5) * 11
    grain = (rng.random((h, w)) - 0.5) * 3
    img = np.array(base, float)[None, None] + (cloud + grain)[..., None]
    img = img * (1 - v[..., None]) + np.array(vein, float) * v[..., None]
    return Image.fromarray(np.clip(img, 0, 255).astype("uint8")).convert("RGBA")


def plaster(w, h, base=RED):
    """Pompejanischrote Wandfläche."""
    c = (noise(w, h, 90, 5) - 0.5) * 34 + (rng.random((h, w)) - 0.5) * 5
    img = np.array(base, float)[None, None] * (1 + c[..., None] / 160)
    return Image.fromarray(np.clip(img, 0, 255).astype("uint8")).convert("RGBA")


def round_mask(w, h, r):
    s = 4
    m = Image.new("L", (w * s, h * s), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, w * s - 1, h * s - 1), r * s, fill=255)
    return m.resize((w, h), Image.LANCZOS)


def frame(img, inset, width, color, r=0):
    d = ImageDraw.Draw(img)
    w, h = img.size
    d.rounded_rectangle((inset, inset, w - 1 - inset, h - 1 - inset), r, outline=color + (255,), width=width)


def corner(d, x, y, s):
    """Quadratische Rosette in den Ecken der Tafeln."""
    d.rectangle((x - s, y - s, x + s, y + s), fill=RED + (255,), outline=BRONZE + (255,), width=2)
    q = s - 4
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        px, py = x + math.cos(a) * q * 0.62, y + math.sin(a) * q * 0.62
        d.ellipse((px - q * 0.42, py - q * 0.42, px + q * 0.42, py + q * 0.42), fill=GOLD_LIGHT + (255,))
    d.ellipse((x - q * 0.32, y - q * 0.32, x + q * 0.32, y + q * 0.32), fill=BRONZE + (255,))


def panel(name, size=256, corners=True, surface=None):
    """Tafel mit bronzener Leiste. Neunteilig: Rand 28 px."""
    img = surface or marble(size, size)
    frame(img, 0, 3, BRONZE)
    frame(img, 3, 3, GOLD)
    frame(img, 4, 1, GOLD_LIGHT)
    frame(img, 6, 2, BRONZE)
    frame(img, 13, 2, RED if surface is None else GOLD)
    if corners:
        d = ImageDraw.Draw(img)
        for x in (14, size - 15):
            for y in (14, size - 15):
                corner(d, x, y, 11)
    img.save(OUT + name)


def button(name, top, bottom, border, light, r=7, w=64, h=64):
    g = np.linspace(0, 1, h)[:, None, None]
    a = np.array(top, float) * (1 - g) + np.array(bottom, float) * g
    a = np.repeat(a, w, axis=1) + ((rng.random((h, w)) - 0.5) * 4)[..., None]
    img = Image.fromarray(np.clip(a, 0, 255).astype("uint8")).convert("RGBA")
    frame(img, 0, 2, border, r)
    frame(img, 2, 1, light, r - 2)
    img.putalpha(round_mask(w, h, r))
    img.save(OUT + name)


def meander(name, color, h=20):
    """Kachelbares Mäanderband."""
    u = h / 10
    w = int(u * 10)
    s = 4
    img = Image.new("RGBA", (w * s, h * s), color + (0,))
    d = ImageDraw.Draw(img)
    q = u * s

    def bar(x0, y0, x1, y1):
        d.rectangle((x0 * q, y0 * q, x1 * q - 1, y1 * q - 1), fill=color + (255,))
    bar(0, 0, 10, 1)
    bar(0, 9, 10, 10)
    bar(0.5, 2.2, 8.2, 3.2)
    bar(7.2, 2.2, 8.2, 6.6)
    bar(3.4, 5.6, 8.2, 6.6)
    bar(3.4, 4.3, 4.4, 6.6)
    bar(0.5, 2.2, 1.5, 7.9)
    bar(0, 6.9, 1.5, 7.9)
    bar(9.1, 6.9, 10, 7.9)
    img.resize((w, h), Image.LANCZOS).save(OUT + name)


def bar():
    """Kopfleiste: roter Putz, unten Goldleiste."""
    w, h = 512, 96
    img = plaster(w, h)
    a = np.asarray(img).astype(float)
    a[..., :3] *= (1.10 - 0.28 * np.linspace(0, 1, h))[:, None, None]
    img = Image.fromarray(np.clip(a, 0, 255).astype("uint8"))
    d = ImageDraw.Draw(img)
    for (y, t, c) in [(h - 9, 2, RED_DARK), (h - 7, 2, GOLD_LIGHT), (h - 5, 3, GOLD), (h - 2, 2, BRONZE)]:
        d.rectangle((0, y, w, y + t - 1), fill=c + (255,))
    img.save(OUT + "bar.png")


def small(name, w, h, draw):
    """Kleines Bedienelement, vierfach gezeichnet und verkleinert."""
    s = 4
    img = Image.new("RGBA", (w * s, h * s), (0, 0, 0, 0))
    draw(ImageDraw.Draw(img), s)
    img.resize((w, h), Image.LANCZOS).save(OUT + name)


def controls():
    def knob(fill):
        def f(d, s):
            d.ellipse((0, 0, 20 * s - 1, 20 * s - 1), fill=BRONZE + (255,))
            d.ellipse((1.5 * s, 1.5 * s, 18.5 * s, 18.5 * s), fill=fill + (255,))
            d.ellipse((6.5 * s, 6.5 * s, 13.5 * s, 13.5 * s), fill=RED + (255,))
        return f
    small("knob.png", 20, 20, knob(GOLD_LIGHT))
    small("knob_hover.png", 20, 20, knob((255, 240, 200)))

    def box(on):
        def f(d, s):
            d.rounded_rectangle((0, 0, 22 * s - 1, 22 * s - 1), 4 * s, fill=BRONZE + (255,))
            d.rounded_rectangle((2 * s, 2 * s, 20 * s - 1, 20 * s - 1), 3 * s, fill=(RED if on else (255, 250, 238)) + (255,))
            if on:
                d.line([(6 * s, 11 * s), (10 * s, 15.5 * s), (16.5 * s, 6.5 * s)], fill=(255, 240, 205, 255), width=3 * s, joint="curve")
        return f
    small("check_on.png", 22, 22, box(True))
    small("check_off.png", 22, 22, box(False))
    ink = (92, 44, 26, 255)
    small("arrow_down.png", 14, 14, lambda d, s: d.polygon([(2 * s, 4 * s), (12 * s, 4 * s), (7 * s, 11 * s)], fill=ink))
    small("spin_up.png", 14, 9, lambda d, s: d.polygon([(3 * s, 7 * s), (11 * s, 7 * s), (7 * s, 2 * s)], fill=ink))
    small("spin_down.png", 14, 9, lambda d, s: d.polygon([(3 * s, 2 * s), (11 * s, 2 * s), (7 * s, 7 * s)], fill=ink))


# ------------------------------------------------------------------ Symbole
def P(*pts):
    return "M" + "L".join("%.1f %.1f" % p for p in pts) + "Z"


def path(d, o=1.0, extra=""):
    return '<path d="%s" fill="#fff" fill-opacity="%s" %s/>' % (d, o, extra)


def line(d, w=4, o=1.0):
    return '<path d="%s" fill="none" stroke="#fff" stroke-opacity="%s" stroke-width="%s" stroke-linecap="round" stroke-linejoin="round"/>' % (d, o, w)


def rect(x, y, w, h, r=0, o=1.0):
    return '<rect x="%s" y="%s" width="%s" height="%s" rx="%s" fill="#fff" fill-opacity="%s"/>' % (x, y, w, h, r, o)


def circle(x, y, r, o=1.0):
    return '<circle cx="%.1f" cy="%.1f" r="%.1f" fill="#fff" fill-opacity="%s"/>' % (x, y, r, o)


def leaf(x, y, a, l, w, o=1.0):
    return '<path d="M0 0C%.1f %.1f %.1f %.1f 0 %.1fC%.1f %.1f %.1f %.1f 0 0Z" transform="translate(%.1f %.1f) rotate(%.1f)" fill="#fff" fill-opacity="%s"/>' % (
        w, -l * 0.3, w, -l * 0.7, -l, -w, -l * 0.7, -w, -l * 0.3, x, y, a, o)


def laurel(cx=32, cy=34, r=21, n=6):
    s = line("M%.1f %.1fA%s %s 0 0 1 %.1f %.1f" % (cx - 3, cy + r, r, r, cx - r * 0.55, cy - r * 0.83), 2)
    s += line("M%.1f %.1fA%s %s 0 0 0 %.1f %.1f" % (cx + 3, cy + r, r, r, cx + r * 0.55, cy - r * 0.83), 2)
    for k in range(n):
        for side in (-1, 1):
            t = math.radians(100 + k * 24)
            x, y = cx + side * -math.cos(t) * r, cy + math.sin(t) * r
            a = side * (-(100 + k * 24) + 90 + 90)
            s += leaf(x, y, a - side * 38, 11, 3.6) + leaf(x, y, a + side * 38, 10, 3.4, 0.75)
    return s


def bust(x, y, s, o=1.0):
    return circle(x, y, 7.5 * s, o) + path("M%.1f %.1fC%.1f %.1f %.1f %.1f %.1f %.1fC%.1f %.1f %.1f %.1f %.1f %.1fZ" % (
        x - 14 * s, y + 27 * s, x - 14 * s, y + 13 * s, x - 8 * s, y + 10 * s, x, y + 10 * s, x + 8 * s, y + 10 * s, x + 14 * s, y + 13 * s, x + 14 * s, y + 27 * s), o)


def amphora():
    return (path("M26 10H38V14L36 18C44 23 47 29 45 37C43 46 37 51 35 56H29C27 51 21 46 19 37C17 29 20 23 28 18L26 14Z")
            + line("M27 15C16 14 13 22 19 28", 3) + line("M37 15C48 14 51 22 45 28", 3) + path("M20 32H44L43.6 36H20.4Z", 1, 'style="fill:#000;fill-opacity:.35"'))


def temple(o=1.0):
    s = path(P((32, 8), (56, 22), (8, 22))) + rect(10, 24, 44, 4)
    for x in (13, 23.5, 34.5, 45):
        s += rect(x, 30, 6, 18, 1, 0.9)
    return s + rect(10, 50, 44, 4) + rect(6, 55, 52, 4)


def wheat():
    s = line("M32 60C32 44 32 30 32 14", 3)
    for k in range(5):
        y = 44 - k * 7
        s += leaf(32, y, 42, 14, 4.6) + leaf(32, y, -42, 14, 4.6)
    return s + leaf(32, 15, 0, 13, 4.2) + line("M32 58C38 54 42 50 44 44", 2.5, 0.7)


def coin():
    return ('<circle cx="32" cy="32" r="23" fill="none" stroke="#fff" stroke-width="4.5"/>' + circle(32, 32, 18.5, 0.25)
            + path("M26 47C27 42 25 40 25 35C25 26 29 20 35 20C40 20 42 24 41 28L44 33L41.5 34.5C42 39 40 41 36 41L38 47Z") + leaf(27, 27, 60, 10, 3) + leaf(27, 31, 75, 9, 3))


def pick():
    return path("M10 22C22 8 42 8 54 22C44 17 38 16.5 34.5 17V20H29.5V17C26 16.5 20 17 10 22Z") + rect(29.2, 18, 5.6, 40, 2.5, 0.85)


def gear():
    s = ""
    for k in range(8):
        s += '<rect x="28" y="7" width="8" height="12" rx="2" fill="#fff" transform="rotate(%d 32 32)"/>' % (k * 45)
    return s + '<circle cx="32" cy="32" r="13" fill="none" stroke="#fff" stroke-width="8"/>'


def globe():
    return ('<circle cx="32" cy="32" r="22" fill="none" stroke="#fff" stroke-width="4"/>' + line("M10 32H54M32 10C20 20 20 44 32 54C44 44 44 20 32 10", 3) + line("M14 21C24 26 40 26 50 21M14 43C24 38 40 38 50 43", 2.5, 0.75))


def ship():
    return (path("M8 42H56C54 52 46 56 38 56H24C14 56 10 50 8 42Z") + rect(30.5, 8, 3, 34) + path("M14 14H50C47 22 47 28 50 36H14C11 28 11 22 14 14Z", 0.85)
            + line("M56 42C60 38 59 33 56 32", 3))


def scroll():
    return (path("M16 12H46V46H16Z", 0.8) + rect(10, 8, 42, 8, 4) + rect(10, 46, 42, 8, 4)
            + ''.join('<rect x="21" y="%d" width="%d" height="3" rx="1.5" fill="#000" fill-opacity=".5"/>' % (y, w) for y, w in ((21, 20), (28, 16), (35, 20))))


def drop(x=32, y=8, s=1.0, o=1.0):
    return path("M%.1f %.1fC%.1f %.1f %.1f %.1f %.1f %.1fA%.1f %.1f 0 1 1 %.1f %.1fC%.1f %.1f %.1f %.1f %.1f %.1fZ" % (
        x, y, x + 8 * s, y + 14 * s, x + 15 * s, y + 22 * s, x + 15 * s, y + 32 * s, 15 * s, 15 * s, x - 15 * s, y + 32 * s, x - 15 * s, y + 22 * s, x - 8 * s, y + 14 * s, x, y), o)


def aqueduct():
    s = rect(6, 14, 52, 6) + drop(32, 1, 0.24)
    s += path("M6 22H58V56H51V40A5.5 5.5 0 0 0 40 40V56H33.5V40A1.5 5.5 0 0 0 30.5 40V56H24V40A5.5 5.5 0 0 0 13 40V56H6Z", 0.9)
    return s


def mask():
    return ('<path fill="#fff" fill-rule="evenodd" d="M12 12C22 16 42 16 52 12C54 34 48 54 32 58C16 54 10 34 12 12ZM19 27C22 22 28 22 30 28C26 30 22 30 19 27ZM45 27C42 22 36 22 34 28C38 30 42 30 45 27ZM21 38C28 42 36 42 43 38C42 48 37 51 32 51C27 51 22 48 21 38Z"/>'
            + path("M29.8 29H34.2L35 36H29Z", 0.55))


def eagle():
    """Adler auf der Standarte."""
    return (path("M32 16C29 16 28 13 29 10C31 6 36 7 36 11L39 13L36 14C36 16 35 17 35 18C44 16 52 12 58 5C58 19 50 27 39 29L37 35H27L25 29C14 27 6 19 6 5C12 12 20 16 29 18Z")
            + rect(20, 38, 24, 12, 1.5) + rect(30.5, 50, 3, 12) + ''.join(circle(x, 44, 2, 1).replace('#fff', '#000').replace('fill-opacity="1"', 'fill-opacity=".45"') for x in (25, 32, 39)))


def anvil():
    return (path("M6 34H20V31H56C55 39 47 43 41 43V48L47 55H19L25 48V43C15 43 9 40 6 34Z") + '<g transform="rotate(-32 36 16)">' + rect(26, 8, 20, 11, 2) + rect(33.6, 18, 4.6, 20, 2, 0.8) + '</g>')


def tree():
    return (path("M18 8C24 20 26 34 24 48H12C10 34 12 20 18 8Z") + rect(16.5, 48, 3, 9) + circle(42, 24, 11) + circle(35, 31, 8.5) + circle(49, 32, 8.5) + circle(42, 34, 9)
            + rect(40, 36, 4, 21) + rect(6, 56, 52, 3.5, 1.7, 0.7))


def column():
    s = path("M14 8H50V14H46C46 19 42 20 40 20H24C22 20 18 19 18 14H14Z") + rect(18, 48, 28, 5) + rect(13, 54, 38, 6)
    for x in (22, 29, 36):
        s += rect(x, 22, 5.5, 25, 1.5, 0.9)
    return s


def domus():
    return (path(P((32, 9), (60, 28), (57, 32), (32, 16), (7, 32), (4, 28))) + '<path fill="#fff" fill-rule="evenodd" d="M12 33L32 20L52 33V56H12ZM27 56H37V41A5 5 0 0 0 27 41ZM16.5 36H22.500V43H16.5ZM41.5 36H47.500V43H41.500Z"/>')


def road():
    return (path("M24 8H40L58 58H6Z", 0.35) + ''.join(path(P(*q)) for q in [
        [(25, 10), (31, 10), (30.5, 18), (22.5, 18)], [(33, 10), (39, 10), (42, 18), (33, 18)], [(22, 21), (36, 21), (37, 31), (18.5, 31)], [(39, 21), (43, 21), (46.5, 31), (40, 31)],
        [(17.5, 34), (27, 34), (26, 45), (13.5, 45)], [(30, 34), (47.5, 34), (51, 45), (29, 45)], [(12.5, 48), (38, 48), (39, 57), (9.5, 57)], [(41, 48), (52, 48), (55, 57), (42, 57)]]))


def flame():
    return path("M34 6C36 18 50 24 50 40C50 51 42 58 32 58C22 58 14 51 14 40C14 32 19 28 21 21C26 24 27 28 27 31C32 26 35 16 34 6Z") + path("M32 54C26 54 23 50 23 45C23 39 30 37 32 30C35 37 41 40 41 45C41 50 38 54 32 54Z", 1, 'style="fill:#000;fill-opacity:.35"')


def scales():
    return (rect(30.3, 10, 3.5, 42) + rect(20, 52, 24, 5, 2) + line("M10 18C20 14 44 14 54 18", 3.5) + circle(32, 9, 4) + line("M13 18L6 36M13 18L20 36M51 18L44 36M51 18L58 36", 2, 0.8)
            + path("M4 36H22C21 43 17 45 13 45C9 45 5 43 4 36Z") + path("M42 36H60C59 43 55 45 51 45C47 45 43 43 42 36Z"))


def rotate(flip=False):
    s = line("M50 32A18 18 0 1 1 42 17", 5.5) + path(P((36, 6), (52, 14), (38, 27)))
    return '<g transform="translate(64 0) scale(-1 1)">%s</g>' % s if flip else s


def move():
    """Vier Pfeile: Gebäude versetzen."""
    tips = [P((32, 4), (41, 16), (23, 16)), P((32, 60), (41, 48), (23, 48)), P((4, 32), (16, 23), (16, 41)), P((60, 32), (48, 23), (48, 41))]
    return line("M32 14V50M14 32H50", 5.5) + "".join(path(t) for t in tips)


def play(n):
    if n == 0:
        return rect(18, 14, 9, 36, 2) + rect(37, 14, 9, 36, 2)
    w = {1: 0, 2: 14, 3: 11, 4: 10}[n]
    size = {1: 17, 2: 13, 3: 9.5, 4: 8}[n]
    s = ""
    x0 = 32 - (w * (n - 1) + size * 1.4) / 2
    for k in range(n):
        x = x0 + k * w
        s += path(P((x, 32 - size), (x + size * 1.4, 32), (x, 32 + size)))
    return s


def eye():
    return '<path fill="#fff" fill-rule="evenodd" d="M4 32C14 16 50 16 60 32C50 48 14 48 4 32ZM32 21A11 11 0 1 0 32 43A11 11 0 1 0 32 21Z"/>' + circle(32, 32, 6)


def bolt():
    return path("M38 4L14 36H28L22 60L50 26H35Z")


def helmet():
    return (path("M12 40C10 22 20 14 32 14C44 14 54 22 52 40L44 42L42 33H34V52L26 56C16 54 12 48 12 40Z", 0.95) + line("M10 22C14 6 40 2 56 16", 6, 0.8))


def cross():
    return line("M16 16L48 48M48 16L16 48", 6)


def undo(mirror=False):
    s = '<path d="M20 24H40C49 24 54 30 54 37S49 50 40 50H22" fill="none" stroke="#fff" stroke-width="7" stroke-linecap="round"/>' + path("M24 8V40L6 24Z")
    return '<g transform="translate(64 0) scale(-1 1)">' + s + "</g>" if mirror else s


def urn():
    return (path("M18 14H46V19H18ZM21 21H43C46 30 42 40 35 43V48H29V43C22 40 18 30 21 21ZM20 50H44V56H20Z")
            + '<path d="M19 22C9 21 10 35 21 35M45 22C55 21 54 35 43 35" fill="none" stroke="#fff" stroke-width="4"/>' + path("M32 13C25 11 24 5 25 2C30 3 32 7 32 10C32 7 34 3 39 2C40 5 39 11 32 13Z"))


def loupe(plus):
    s = '<circle cx="27" cy="27" r="17" fill="none" stroke="#fff" stroke-width="5"/>' + line("M40 40L54 54", 8) + line("M19 27H35", 5)
    return s + line("M27 19V35", 5) if plus else s


ICONS = {
    "harbour": lambda: '<circle cx="32" cy="13" r="5.5" fill="none" stroke="#fff" stroke-width="4"/>' + line("M32 18V54", 5) + line("M21 26H43", 4.5) + line("M10 36C12 48 20 54 32 55C44 54 52 48 54 36", 5) + path("M10 28L4 41H17Z") + path("M54 28L47 41H60Z"),
    "ornament": urn, "undo": undo, "redo": lambda: undo(True),
    "copy": lambda: path("M8 8H42V18H18V42H8Z") + rect(22, 22, 34, 34, 3),
    "camera": lambda: path("M8 18H20L25 11H39L44 18H56V52H8ZM32 24A11 11 0 1 0 32 46A11 11 0 1 0 32 24Z", 1, 'fill-rule="evenodd"') + '<circle cx="32" cy="35" r="6" fill="#fff"/>',
    "zoom_in": lambda: loupe(True), "zoom_out": lambda: loupe(False),
    "housing": domus, "roads": road, "food": wheat, "industry": anvil, "storage": amphora, "water_health": aqueduct, "religion": temple, "culture": mask,
    "admin": eagle, "parks": tree, "decoration": column, "demolish": pick, "overlay": eye, "advisors": scroll, "world": globe, "trade": ship, "rotate": rotate,
    "rotate_left": lambda: rotate(True), "move": move, "money": coin, "people": lambda: bust(20, 22, 0.85, 0.65) + bust(44, 22, 0.85, 0.65) + bust(32, 20, 1.15), "mood": laurel, "labor": anvil,
    "finance": coin, "population": lambda: bust(20, 22, 0.85, 0.65) + bust(44, 22, 0.85, 0.65) + bust(32, 20, 1.15), "supply": amphora, "gods": bolt, "overview": column,
    "speed_0": lambda: play(0), "speed_1": lambda: play(1), "speed_2": lambda: play(2), "speed_3": lambda: play(3), "speed_4": lambda: play(4),
    "menu": lambda: rect(12, 15, 40, 6, 3) + rect(12, 29, 40, 6, 3) + rect(12, 43, 40, 6, 3), "close": cross, "settings": gear, "fire": flame, "scales": scales, "warn": helmet,
    "save": lambda: path("M10 10H46L54 18V54H10ZM20 10V24H42V10ZM18 34V54H46V34Z", 1, 'fill-rule="evenodd"') + rect(34, 12, 5, 10),
    "calendar": lambda: '<circle cx="32" cy="32" r="22" fill="none" stroke="#fff" stroke-width="4"/>' + line("M32 18V32L41 38", 4),
}


def main():
    os.makedirs(OUT + "icons", exist_ok=True)
    panel("panel.png")
    panel("panel_plain.png", corners=False)
    dark = plaster(256, 256, (58, 34, 26))
    panel("panel_dark.png", surface=dark, corners=False)
    marble(256, 256).save(OUT + "marble.png")
    bar()
    plaster(256, 64).save(OUT + "header.png")
    meander("meander_gold.png", GOLD)
    meander("meander_red.png", RED)
    meander("meander_red_small.png", RED, 10)
    meander("meander_gold_small.png", GOLD, 10)
    button("button.png", (228, 212, 180), (196, 174, 136), (122, 86, 44), (242, 230, 204))
    button("button_hover.png", (242, 228, 196), (222, 192, 138), (150, 98, 36), (252, 242, 218))
    button("button_pressed.png", (112, 28, 20), (150, 46, 34), (206, 158, 80), (128, 36, 27))
    button("button_disabled.png", (204, 190, 162), (192, 177, 148), (160, 140, 108), (212, 200, 174))
    button("button_red.png", (160, 50, 36), (118, 32, 23), (206, 158, 80), (186, 78, 58))
    button("button_red_hover.png", (184, 64, 46), (140, 42, 30), (240, 205, 130), (208, 100, 76))
    controls()
    for name, fn in ICONS.items():
        body = fn()
        with open(OUT + "icons/" + name + ".svg", "w") as f:
            f.write('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="96" height="96">' + body + "</svg>\n")


if __name__ == "__main__":
    main()
