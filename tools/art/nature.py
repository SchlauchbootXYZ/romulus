"""Bäume, Felsen und Ruinen."""
import math
import random
import zlib
import bmesh
import lib
import numpy as np
from buildings import limb


def tufts(rng, x, y, r, M, n=60, h=0.07):
    """Gras um den Stammfuß."""
    lib.stalks(x - r, y - r, x + r, y + r, n, h, M["leaf_grass"], rng, width=0.012)


def branches(rng, x, y, z0, z1, r, reach, M, count=5):
    for i in range(count):
        a = i / count * math.tau + rng.uniform(-0.4, 0.4)
        limb((x, y, z0 + rng.uniform(-0.04, 0.06)), (x + math.cos(a) * reach, y + math.sin(a) * reach, z1 + rng.uniform(-0.05, 0.05)),
             r, M["bark"], r * 0.45)


def canopy(rng, cx, cy, cz, w, h, M, count=10, mats=("foliage", "foliage_dark"), blob_r=(0.12, 0.2)):
    """Geschlossene Baumkrone: Laubbüschel auf einer unregelmäßigen Halbkugel, unten schattig, oben hell."""
    sx, sy = rng.uniform(0.9, 1.1), rng.uniform(0.9, 1.1)
    lib.blob(cx, cy, cz, w * 0.66, M[mats[-1]], rz=h * 0.62, disp=0.3, subdiv=2)
    for i in range(count):
        t = (i + 0.5) / count
        el = math.asin(1 - 1.35 * t)
        a = i * 2.4 + rng.uniform(-0.35, 0.35)
        q = rng.uniform(0.62, 0.86)
        r = rng.uniform(*blob_r)
        lib.blob(cx + math.cos(a) * math.cos(el) * w * q * sx, cy + math.sin(a) * math.cos(el) * w * q * sy, cz + math.sin(el) * h * q,
                 r, M[mats[i % len(mats)]], rz=r * rng.uniform(0.62, 0.8), disp=0.3, subdiv=2, seed=i)


def undergrowth(rng, M, count=3, far=0.42, s=1.0):
    """Sträucher, Farn und hohes Gras zwischen den Stämmen."""
    for i in range(count):
        a = rng.uniform(0, math.tau)
        d = rng.uniform(0.24, far)
        x, y, r = 0.5 + math.cos(a) * d, 0.5 + math.sin(a) * d, rng.uniform(0.06, 0.115) * s
        lib.blob(x, y, r * 0.55, r, M[rng.choice(["foliage", "foliage_light", "foliage_dark"])], rz=r * 0.75, disp=0.3, subdiv=2, seed=i)
        tufts(rng, x, y, 0.13, M, 26, 0.09)


def umbrella_pine(rng, M, x=None, y=None, s=1.0):
    x = 0.5 + rng.uniform(-0.08, 0.08) if x is None else x
    y = 0.5 + rng.uniform(-0.08, 0.08) if y is None else y
    h = rng.uniform(0.95, 1.30) * s
    lean = (rng.uniform(-0.12, 0.12) * s, rng.uniform(-0.12, 0.12) * s)
    limb((x, y, 0), (x + lean[0] * 0.4, y + lean[1] * 0.4, h * 0.55), 0.048 * s, M["bark"], 0.038 * s)
    limb((x + lean[0] * 0.4, y + lean[1] * 0.4, h * 0.54), (x + lean[0], y + lean[1], h), 0.038 * s, M["bark"], 0.024 * s)
    tx, ty = x + lean[0], y + lean[1]
    w = rng.uniform(0.46, 0.60) * s
    branches(rng, tx, ty, h * 0.76, h + 0.04 * s, 0.020 * s, w * 0.72, M, 9)
    # flacher Schirm aus vielen kleinen Nadelpolstern in zwei Lagen
    lib.blob(tx, ty, h + 0.09 * s, w * 0.72, M["foliage_dark"], rz=0.085 * s, disp=0.25, subdiv=2)
    n = 34
    for i in range(n):
        a = i * 2.4 + rng.uniform(-0.35, 0.35)
        d = math.sqrt((i + 0.3) / n) * w * rng.uniform(0.86, 1.0)
        r = rng.uniform(0.075, 0.115) * s
        lib.blob(tx + math.cos(a) * d, ty + math.sin(a) * d, h + (0.20 - 0.17 * (d / w) ** 2) * s + rng.uniform(-0.02, 0.03) * s, r,
                 M[("foliage", "foliage_dark", "foliage", "foliage_light", "foliage_dark")[i % 5]], rz=r * 0.62, disp=0.3, subdiv=2, seed=i)
    tufts(rng, x, y, 0.13 * s, M)


def cypress(rng, M, x=None, y=None, h=None, r=0.13):
    x = 0.5 + rng.uniform(-0.1, 0.1) if x is None else x
    y = 0.5 + rng.uniform(-0.1, 0.1) if y is None else y
    h = rng.uniform(1.2, 1.6) if h is None else h
    lib.cylinder(x, y, 0, 0.15, 0.035, M["bark"], seg=8)
    # schlanke Flamme aus gestapelten, nach oben schmaler werdenden Büscheln
    n = max(5, int(h * 7))
    for i in range(n):
        t = (i + 0.5) / n
        rr = r * (math.sin(math.pi * min(1.0, 0.22 + t * 0.80)) ** 0.8) * rng.uniform(0.9, 1.08)
        lib.blob(x + rng.uniform(-0.012, 0.012), y + rng.uniform(-0.012, 0.012), 0.08 + t * h, max(rr, 0.02), M["foliage_dark"],
                 rz=h / n * 1.25, disp=0.2, subdiv=2, seed=i)
    tufts(rng, x, y, 0.1, M, 40)


def cypress_pair(rng, M):
    for (dx, dy) in [(-0.18, 0.12), (0.16, -0.14)]:
        cypress(rng, M, 0.5 + dx, 0.5 + dy, rng.uniform(1.0, 1.4), 0.11)


def oak(rng, M, x=None, y=None, s=1.0, mats=None):
    x = 0.5 + rng.uniform(-0.06, 0.06) if x is None else x
    y = 0.5 + rng.uniform(-0.06, 0.06) if y is None else y
    mats = rng.choice([("foliage", "foliage_light", "foliage"), ("foliage", "foliage", "foliage_dark")]) if mats is None else mats
    h = rng.uniform(0.22, 0.32) * s
    limb((x, y, 0), (x, y, 0.08 * s), 0.10 * s, M["bark"], 0.07 * s)
    limb((x, y, 0.05 * s), (x + rng.uniform(-0.03, 0.03), y + rng.uniform(-0.03, 0.03), h + 0.2 * s), 0.07 * s, M["bark"], 0.045 * s)
    branches(rng, x, y, h, h + 0.32 * s, 0.032 * s, 0.24 * s, M, 6)
    canopy(rng, x, y, h + 0.40 * s, rng.uniform(0.47, 0.56) * s, rng.uniform(0.36, 0.46) * s, M, count=44, mats=mats, blob_r=(0.085 * s, 0.135 * s))
    tufts(rng, x, y, 0.16 * s, M)


def poplar(rng, M):
    """Schlanke, hohe Pappel mit hellem Laub."""
    x, y = 0.5 + rng.uniform(-0.1, 0.1), 0.5 + rng.uniform(-0.1, 0.1)
    h = rng.uniform(1.25, 1.65)
    limb((x, y, 0), (x, y, h * 0.7), 0.045, M["bark"], 0.018)
    n = 30
    for i in range(n):
        t = (i + 0.5) / n
        w = 0.25 * math.sin(math.pi * min(1.0, 0.16 + t * 0.82)) ** 0.75
        a = i * 2.4 + rng.uniform(-0.3, 0.3)
        r = rng.uniform(0.07, 0.115) * (1.15 - 0.4 * t)
        lib.blob(x + math.cos(a) * w * 0.62, y + math.sin(a) * w * 0.62, 0.24 + t * h, r, M[("foliage_light", "foliage", "foliage_light")[i % 3]],
                 rz=r * 1.35, disp=0.3, subdiv=2, seed=i)
    tufts(rng, x, y, 0.13, M)


def beech(rng, M):
    """Hoher Laubbaum mit lockerer, heller Krone aus mehreren Etagen."""
    x, y = 0.5 + rng.uniform(-0.06, 0.06), 0.5 + rng.uniform(-0.06, 0.06)
    limb((x, y, 0), (x + rng.uniform(-0.05, 0.05), y, 0.62), 0.062, M["bark"], 0.035)
    branches(rng, x, y, 0.36, 0.75, 0.026, 0.26, M, 7)
    for i in range(4):
        a = i * 1.9 + rng.uniform(-0.4, 0.4)
        d = 0.0 if i == 3 else rng.uniform(0.17, 0.26)
        w = rng.uniform(0.27, 0.34)
        canopy(rng, x + math.cos(a) * d, y + math.sin(a) * d, 0.98 if i == 3 else rng.uniform(0.60, 0.80), w, w * 0.8, M, 17,
               ("foliage_light", "foliage", "foliage"), (0.075, 0.12))
    tufts(rng, x, y, 0.15, M)


def grown(rng, M, h, spread, forks=3, clear=0.35, rise=0.6, lean=0.0, tuft_r=(0.10, 0.15), flat=0.7, mats=("foliage",), stems=1, thick=0.06,
          depth=3, x=None, y=None, bare=0.0):
    """Baum aus echten Verzweigungen: Laub sitzt nur an den Zweigenden, dazwischen bleibt die Krone offen.
    rise: 1 = Äste streben nach oben, 0 = waagrecht; clear: astfreier Teil des Stamms; bare: Anteil kahler Zweige."""
    x = 0.5 + rng.uniform(-0.08, 0.08) if x is None else x
    y = 0.5 + rng.uniform(-0.08, 0.08) if y is None else y
    tips = []

    def grow(p, a, el, length, r, level):
        q = (p[0] + math.cos(a) * math.cos(el) * length, p[1] + math.sin(a) * math.cos(el) * length, max(0.1, p[2] + math.sin(el) * length))
        limb(p, q, r, M["bark"], r * 0.68)
        if level == 0:
            tips.append(q)
            return
        if level < depth:
            tips.append(tuple(p[i] * 0.35 + q[i] * 0.65 for i in range(3)))
        start = rng.uniform(0, math.tau)
        for i in range(forks):
            b = start + i / forks * math.tau + rng.uniform(-0.45, 0.45)
            # Richtung: teils weiter wie der Ast, teils zur Seite
            dx, dy = math.cos(a) * math.cos(el) * 0.8 + math.cos(b), math.sin(a) * math.cos(el) * 0.8 + math.sin(b)
            grow(q, math.atan2(dy, dx), rise * rng.uniform(0.55, 1.25) * (0.75 + 0.25 * level / depth), length * rng.uniform(0.58, 0.82) * spread, r * 0.62, level - 1)

    for s in range(stems):
        a = s / stems * math.tau + rng.uniform(-0.5, 0.5)
        el = math.pi / 2 - lean * rng.uniform(0.7, 1.2) - (0.45 if stems > 1 else 0.0)
        grow((x, y, 0.0), a, el, h * clear, thick, depth)
    for i, (tx, ty, tz) in enumerate(tips):
        if rng.random() < bare:
            continue
        r = rng.uniform(*tuft_r)
        lib.blob(tx, ty, tz + r * 0.25, r, M[mats[i % len(mats)]], rz=r * flat, disp=0.34, subdiv=2, seed=i)
    tufts(rng, x, y, 0.14, M, 46)


def plane_tree(rng, M):
    """Platane: hoch, weit ausladend, Laub in getrennten Etagen."""
    grown(rng, M, 1.25, 0.86, 3, 0.40, 0.62, 0.05, (0.095, 0.15), 0.62, ("foliage", "foliage_light", "foliage"), thick=0.07)


def old_oak(rng, M):
    """Alte Eiche: krummer Stamm, einseitige Krone, einige tote Äste."""
    grown(rng, M, 0.95, 0.92, 3, 0.36, 0.42, 0.28, (0.10, 0.17), 0.66, ("foliage_dark", "foliage", "foliage"), thick=0.085, bare=0.14)


def airy_tree(rng, M):
    """Esche: lichte, hohe Krone, durch die man die Äste sieht."""
    grown(rng, M, 1.5, 0.74, 3, 0.42, 0.98, 0.07, (0.065, 0.105), 0.85, ("foliage_light", "foliage_light", "foliage"), thick=0.045)


def fig_tree(rng, M):
    """Feigenbaum: mehrere niedrige Stämme, breite, flache Krone."""
    grown(rng, M, 0.85, 0.80, 3, 0.36, 0.52, 0.12, (0.09, 0.14), 0.6, ("foliage_light", "foliage"), stems=3, thick=0.042, depth=2)


def laurel(rng, M):
    """Lorbeer: dichter, spitzer Kegel bis zum Boden."""
    x, y = 0.5 + rng.uniform(-0.08, 0.08), 0.5 + rng.uniform(-0.08, 0.08)
    h = rng.uniform(0.85, 1.15)
    limb((x, y, 0), (x, y, h * 0.8), 0.035, M["bark"], 0.015)
    lib.blob(x, y, h * 0.34, 0.21, M["foliage_dark"], rz=h * 0.34, disp=0.3, subdiv=2)
    for i in range(38):
        t = (i + 0.5) / 38
        a, w = i * 2.4 + rng.uniform(-0.3, 0.3), 0.30 * (1 - t) ** 0.75
        r = rng.uniform(0.065, 0.11) * (1.15 - 0.5 * t)
        lib.blob(x + math.cos(a) * w, y + math.sin(a) * w, 0.13 + t * h, r, M[("foliage_dark", "foliage", "foliage_dark")[i % 3]], rz=r * 0.95, disp=0.32, subdiv=2, seed=i)


def wild_pear(rng, M):
    """Kleine Gruppe verschieden hoher, schräg gewachsener Bäume."""
    for (dx, dy, s) in [(-0.2, 0.12, 0.92), (0.19, -0.16, 0.72)]:
        grown(rng, M, s, 0.72, 3, 0.40, 0.75, 0.2, (0.075 * s + 0.01, 0.125 * s), 0.8, ("foliage", "foliage_light"), thick=0.04, depth=2, x=0.5 + dx, y=0.5 + dy)


def aleppo_pine(rng, M):
    """Aleppokiefer: schief gewachsen, Nadelpolster in Stufen übereinander."""
    grown(rng, M, 1.45, 0.72, 3, 0.45, 0.30, 0.22, (0.10, 0.155), 0.42, ("foliage_dark", "foliage", "foliage_dark"), thick=0.05)


def acacia(rng, M):
    """Schirmakazie der Steppe: gegabelte Stämme unter einem flachen, lichten Dach."""
    x, y = 0.5 + rng.uniform(-0.06, 0.06), 0.5 + rng.uniform(-0.06, 0.06)
    h = rng.uniform(0.72, 0.95)
    for i in range(5):
        a = i * math.tau / 5 + rng.uniform(-0.3, 0.3)
        d = rng.uniform(0.24, 0.40)
        m = (x + math.cos(a) * d * 0.35, y + math.sin(a) * d * 0.35, h * 0.55)
        limb((x, y, 0), m, 0.038, M["bark"], 0.026)
        limb(m, (x + math.cos(a) * d, y + math.sin(a) * d, h), 0.026, M["bark"], 0.010)
        for k in range(5):
            b, q = rng.uniform(0, math.tau), rng.uniform(0.02, 0.17)
            r = rng.uniform(0.065, 0.105)
            lib.blob(x + math.cos(a) * d + math.cos(b) * q, y + math.sin(a) * d + math.sin(b) * q, h + rng.uniform(0.0, 0.05), r, M["foliage_olive" if k % 2 else "foliage"],
                     rz=r * 0.36, disp=0.3, subdiv=2, seed=k + i * 7)
    tufts(rng, x, y, 0.12, M, 40)


def tamarisk(rng, M):
    """Tamariske: buschig, vielstämmig, blassgrün."""
    grown(rng, M, 0.72, 0.78, 3, 0.40, 0.95, 0.1, (0.075, 0.12), 0.9, ("foliage_olive", "foliage_olive", "foliage_light"), stems=4, thick=0.024, depth=2)


def saplings(rng, M):
    """Jungwuchs: ein paar kleine Bäume und Sträucher in einer Lichtung."""
    for i in range(3):
        a = i * 2.1 + rng.uniform(-0.4, 0.4)
        oak(rng, M, 0.5 + math.cos(a) * 0.26, 0.5 + math.sin(a) * 0.26, rng.uniform(0.40, 0.58), ("foliage_light", "foliage", "foliage_light"))


def young_pine(rng, M):
    umbrella_pine(rng, M, 0.38, 0.40, 0.72)
    umbrella_pine(rng, M, 0.66, 0.64, 0.56)


def palm_group(rng, M):
    palm(rng, M, 0.34, 0.40, 0.92)
    palm(rng, M, 0.66, 0.60, 0.68)


def olive_tree(rng, M, x=None, y=None, s=1.0):
    x = 0.5 + rng.uniform(-0.06, 0.06) if x is None else x
    y = 0.5 + rng.uniform(-0.06, 0.06) if y is None else y
    # knorriger, gegabelter Stamm
    a = rng.uniform(0, 6.28)
    kx, ky = x + math.cos(a) * 0.05 * s, y + math.sin(a) * 0.05 * s
    limb((x, y, 0), (kx, ky, 0.17 * s), 0.065 * s, M["bark"], 0.05 * s)
    for side in (-1, 1):
        ex, ey = kx + math.cos(a + side) * 0.13 * s, ky + math.sin(a + side) * 0.13 * s
        limb((kx, ky, 0.15 * s), (ex, ey, 0.38 * s), 0.04 * s, M["bark"], 0.022 * s)
        canopy(rng, ex, ey, 0.46 * s, 0.26 * s, 0.21 * s, M, count=17, mats=("foliage_olive",), blob_r=(0.06 * s, 0.095 * s))
    tufts(rng, x, y, 0.13 * s, M, 40)


def blossom_tree(rng, M, x=0.5, y=0.5, s=1.0, petal="petal_pink"):
    """Mandelbaum in Blüte."""
    limb((x, y, 0), (x + 0.02, y, 0.34 * s), 0.05 * s, M["bark"], 0.035 * s)
    branches(rng, x, y, 0.3 * s, 0.55 * s, 0.025 * s, 0.22 * s, M, 6)
    for i in range(13):
        a = i * 2.4
        d = math.sqrt((i + 0.5) / 13) * 0.32 * s
        r = rng.uniform(0.10, 0.14) * s
        z = (0.72 - 0.9 * d * d / s) * s + rng.uniform(-0.06, 0.06)
        cx, cy = x + math.cos(a) * d, y + math.sin(a) * d
        lib.blob(cx, cy, z, r * 0.8, M["foliage_light"], rz=r * 0.6, disp=0.2, subdiv=2, seed=i)
        lib.scatter_leaves(cx, cy, z, r, r, r * 0.8, 0.022, M[petal], 0.9, 0.55, seed=i * 17)
    tufts(rng, x, y, 0.14 * s, M)


def palm(rng, M, x=None, y=None, s=1.0):
    x = 0.5 + rng.uniform(-0.08, 0.08) if x is None else x
    y = 0.5 + rng.uniform(-0.08, 0.08) if y is None else y
    h = rng.uniform(1.0, 1.4) * s
    bend = (rng.uniform(-0.22, 0.22) * s, rng.uniform(-0.22, 0.22) * s)
    segs = 16
    px, py, pz = x, y, 0.0
    for i in range(segs):  # schuppiger Stamm
        t = (i + 1) / segs
        nx, ny, nz = x + bend[0] * t * t, y + bend[1] * t * t, h * t
        r = (0.050 - 0.016 * t) * s
        limb((px, py, pz), (nx, ny, nz + 0.012), r * 0.84, M["bark"], r * 1.12)
        px, py, pz = nx, ny, nz
    c, d, n, sz, tone = [], [], [], [], []
    count = 19
    for i in range(count):
        a = i * 2.4 + rng.uniform(-0.15, 0.15)
        el = 1.15 - 1.5 * i / count
        length = rng.uniform(0.46, 0.58) * s
        cx, cy, cz = px, py, pz
        dirx, diry = math.cos(a), math.sin(a)
        steps = 15
        prev = (cx, cy, cz)
        for k in range(steps):
            t = (k + 1) / steps
            ang = el - 1.55 * t * t
            cx += dirx * math.cos(ang) * length / steps
            cy += diry * math.cos(ang) * length / steps
            cz += math.sin(ang) * length / steps
            if k % 5 == 4:
                limb(prev, (cx, cy, cz), 0.007 * s, M["leaf_palm"], 0.004 * s)
                prev = (cx, cy, cz)
            w = 0.16 * s * math.sin(math.pi * min(1.0, 0.12 + t * 0.86)) ** 0.7
            for side in (-1, 1):  # Fiederblätter
                sx, sy = -diry * side, dirx * side
                v = (sx * 0.85 + dirx * 0.55, sy * 0.85 + diry * 0.55, -0.35 + 0.2 * math.sin(ang))
                q = math.sqrt(sum(e * e for e in v))
                c.append((cx, cy, cz))
                d.append(tuple(e / q for e in v))
                n.append((0.0, 0.0, 1.0))
                sz.append(w)
                tone.append(min(1.0, max(0.0, 0.62 - 0.35 * i / count + rng.uniform(-0.15, 0.2))))
    lib.quad_mesh(lib.leaf_quads(np.array(c), np.array(d), np.array(n), np.array(sz), 0.17), np.array(tone), M["leaf_palm"], "fronds")
    for i in range(3):  # Dattelbüschel
        a = i * 2.1 + 0.5
        lib.blob(px + math.cos(a) * 0.05 * s, py + math.sin(a) * 0.05 * s, pz - 0.05 * s, 0.028 * s, M["terracotta"], rz=0.05 * s, disp=0.5, subdiv=2)
    tufts(rng, x, y, 0.12 * s, M, 40)


def bush(rng, M, x=0.5, y=0.5, s=1.0, petal=None):
    for i in range(rng.randint(3, 4)):
        r = rng.uniform(0.11, 0.17) * s
        bx, by = x + rng.uniform(-0.18, 0.18) * s, y + rng.uniform(-0.18, 0.18) * s
        lib.blob(bx, by, r * 0.62, r, M["foliage"], rz=r * 0.8, disp=0.3, subdiv=2, seed=i)
        if petal:
            lib.scatter_leaves(bx, by, r * 0.68, r, r, r * 0.8, 0.020, M[petal], 0.9, 0.16, seed=i * 13)


def boulder(rng, cx, cy, cz, r, material, rz=None, planes=15, seed=0, sharp=1.0):
    """Kantiger Fels: Kugel, von zufälligen Ebenen beschnitten; dazu feine Brüche und Schichtung."""
    rz = r if rz is None else rz
    g = np.random.default_rng(rng.randrange(1 << 30) + seed)
    n = g.normal(size=(planes, 3)) * (1, 1, 0.8)
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    d = g.uniform(0.62, 0.98, planes)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=5, radius=1.0)
    v = np.array([p.co[:] for p in bm.verts])
    f = [[p.index for p in q.verts] for q in bm.faces]
    bm.free()
    cut = v @ n.T
    rad = np.where(cut > 0.05, d / np.maximum(cut, 0.05), 9.0).min(axis=1)
    rad = np.minimum(rad, 1.05)
    # weiche Buckel, Schichtfugen und Splitter
    ph = g.random(6) * 6.28
    wob = np.sin(v[:, 0] * 5 + ph[0]) * np.sin(v[:, 1] * 6 + ph[1]) * np.sin(v[:, 2] * 5 + ph[2])
    layer = np.abs(np.sin((v[:, 2] * rz + v[:, 0] * 0.22 * r) * 26 / max(rz, 0.12) * 0.3 + ph[3] + wob * 0.6))
    rad = rad * (1 + 0.045 * wob - 0.055 * sharp * (layer < 0.16) + 0.008 * g.normal(size=len(v)))
    p = v * rad[:, None] * (r, r, rz) + (cx, cy, cz)
    p[:, 2] = np.maximum(p[:, 2], -0.03)
    lib.mesh("boulder", [tuple(q) for q in p], f, material, smooth=False)


def rocks(rng, M, kind, big):
    """Felsgruppe auf einem Feld. big: hohe Klippe für das Innere eines Felsgebiets, sonst Blöcke und Geröll am Rand."""
    mat = {"rock": M["rock"], "ore": M["rock_ore"], "marble": M["rock_marble"]}[kind]
    if big:
        for i in range(rng.randint(2, 3)):
            boulder(rng, 0.5 + rng.uniform(-0.22, 0.22), 0.5 + rng.uniform(-0.22, 0.22), 0.10, rng.uniform(0.38, 0.55), mat, rng.uniform(0.38, 0.85), seed=i)
        extra = 6
    else:
        boulder(rng, 0.5 + rng.uniform(-0.15, 0.15), 0.5 + rng.uniform(-0.15, 0.15), 0.05, rng.uniform(0.24, 0.36), mat, rng.uniform(0.20, 0.36))
        extra = 9
    for i in range(extra):
        a, d = rng.uniform(0, math.tau), rng.uniform(0.28, 0.52)
        r = rng.uniform(0.04, 0.13)
        boulder(rng, 0.5 + math.cos(a) * d, 0.5 + math.sin(a) * d, r * 0.25, r, mat, r * rng.uniform(0.6, 0.95), 11, i, 0.4)
    for i in range(5 if big else 7):
        a, d = rng.uniform(0, math.tau), rng.uniform(0.30, 0.50)
        x, y = 0.5 + math.cos(a) * d, 0.5 + math.sin(a) * d
        tufts(rng, x, y, 0.06, M, 24, 0.08)
        if i < 2 and kind != "ore":
            lib.blob(x, y, 0.03, 0.06, M["foliage_olive"], rz=0.045, disp=0.3, subdiv=2, seed=i)


def _field(g, n, lo, hi, beta=1.7):
    """Glattes Zufallsfeld n × n mit Wellenzahlen lo..hi, Streuung 1."""
    f = np.fft.fft2(g.standard_normal((n, n)))
    k = np.fft.fftfreq(n) * n
    r = np.hypot(*np.meshgrid(k, k))
    a = np.real(np.fft.ifft2(f * np.where((r >= lo) & (r <= hi), 1.0 / np.maximum(r, 1) ** beta, 0)))
    return (a - a.mean()) / a.std()


def crag(rng, M, kind, s):
    """Bergstock über s × s Felder: kantige Gipfel, Felsbänder, Schutt am Fuß, Grün auf den Absätzen."""
    mat = {"rock": M["rock"], "ore": M["rock_ore"], "marble": M["rock_marble"]}[kind]
    g = np.random.default_rng(rng.randrange(1 << 30))
    n = s * 120
    t = (np.arange(n) + 0.5) / n * s
    x, y = np.meshgrid(t, t)
    warp = 0.10
    wx, wy = x + warp * _field(g, n, 2, 9), y + warp * _field(g, n, 2, 9)
    top = {2: 1.15, 3: 1.95}[s] * rng.uniform(0.85, 1.12) * (0.8 if kind == "ore" else 1.0)
    h = np.full((n, n), -0.2)
    peaks = {2: 4, 3: 8}[s]
    for i in range(peaks):
        a, d = rng.uniform(0, math.tau), 0 if i == 0 else rng.uniform(0.22, 0.36) * s
        cx, cy = s / 2 + math.cos(a) * d, s / 2 + math.sin(a) * d
        if i == 0:  # der Hauptgipfel steht nicht genau in der Mitte
            cx, cy = s / 2 + rng.uniform(-0.12, 0.12) * s, s / 2 + rng.uniform(-0.12, 0.12) * s
        ph = top if i == 0 else top * rng.uniform(0.35, 0.78)
        # Pyramide aus wenigen, verschieden steilen Flanken
        flank = np.zeros((n, n))
        faces = rng.randint(5, 7)
        for k in range(faces):
            b = (k + rng.uniform(-0.3, 0.3)) / faces * math.tau
            flank = np.maximum(flank, ((wx - cx) * math.cos(b) + (wy - cy) * math.sin(b)) * rng.uniform(1.0, 2.1))
        h = np.maximum(h, ph - flank)
    # Felsbänder: Steilstufen und Absätze wechseln
    step = 0.17
    q = h / step + 0.35 * _field(g, n, 1, 6)
    fr = q - np.floor(q)
    band = (np.floor(q) + np.clip((fr - 0.55) / 0.30, 0, 1)) * step
    h = h * 0.45 + band * 0.55
    # Verwitterung rundet Grate und Spitzen ab
    for shift in (3, 2):
        h = (h * 2 + sum(np.roll(h, d, axis) for d in (-shift, shift) for axis in (0, 1))) / 6
    ridge = np.abs(_field(g, n, 5, 26, 1.1))
    h += np.clip(h + 0.1, 0, 0.5) * (0.06 * _field(g, n, 4, 14, 1.4) - 0.09 * np.exp(-ridge * 7)) + 0.0045 * _field(g, n, 30, 110, 0.6)
    # zum Rand der Grundfläche hin unregelmäßig auslaufen
    out = ((np.abs(x / s * 2 - 1) ** 3 + np.abs(y / s * 2 - 1) ** 3) ** (1 / 3))
    edge = (1.04 - out) * s / 2 + 0.075 * _field(g, n, 2, 12)
    h = np.minimum(h, np.where(edge < 0.12, edge * 4.0 - 0.30, 0.18 + (edge - 0.12) * 2.2))
    h = np.minimum(h, (1.0 - np.maximum(np.abs(x / s * 2 - 1), np.abs(y / s * 2 - 1))) * 9 - 0.2)
    idx = np.arange(n * n).reshape(n, n)
    keep = (h[:-1, :-1] > -0.15) | (h[1:, 1:] > -0.15)
    f = np.stack([idx[:-1, :-1], idx[:-1, 1:], idx[1:, 1:], idx[1:, :-1]], -1)[keep]
    used, inv = np.unique(f, return_inverse=True)
    co = np.stack([x, y, np.maximum(h, -0.3)], -1).reshape(-1, 3)[used]
    lib.mesh("crag", [tuple(c) for c in co.tolist()], inv.reshape(-1, 4).tolist(), mat, smooth=False)
    # Schutt am Fuß
    for i in range(7 * s):
        a = rng.uniform(0, math.tau)
        d = s * rng.uniform(0.40, 0.50)
        r = rng.uniform(0.04, 0.15)
        boulder(rng, s / 2 + math.cos(a) * d, s / 2 + math.sin(a) * d, r * 0.25, r, mat, r * rng.uniform(0.6, 0.95), 11, i, 0.4)
    # Gras und Büsche auf flachen Absätzen
    gy, gx = np.gradient(h, s / n)
    flat = np.argwhere((np.hypot(gx, gy) < 0.55) & (h > 0.02))
    if len(flat) and kind != "ore":
        for i in range(6 * s):
            j, k = flat[rng.randrange(len(flat))]
            px, py, pz = x[j, k], y[j, k], h[j, k]
            r = rng.uniform(0.025, 0.065)
            lib.blob(px, py, pz + r * 0.4, r, M[rng.choice(["foliage", "foliage_olive", "foliage_dark"])], rz=r * 0.75, disp=0.3, subdiv=2, seed=i)


def ruin(rng, M):
    lib.ground_plane(0.05, 0.05, 0.95, 0.95, M["soil_dark"])
    for i in range(6):
        x = 0.5 + rng.uniform(-0.3, 0.3)
        y = 0.5 + rng.uniform(-0.3, 0.3)
        s = rng.uniform(0.06, 0.14)
        lib.box(x - s, y - s * 0.7, 0, x + s, y + s * 0.7, s * rng.uniform(0.6, 1.2), M["stone"] if i % 2 else M["stone_dark"])
    for i in range(3):
        x = 0.5 + rng.uniform(-0.3, 0.3)
        y = 0.5 + rng.uniform(-0.3, 0.3)
        lib.box(x - 0.2, y - 0.025, 0.02, x + 0.2, y + 0.025, 0.07, M["wood_dark"])
    # Mauerreste
    lib.box(0.12, 0.12, 0, 0.22, 0.6, 0.35, M["stone"])
    lib.box(0.12, 0.12, 0, 0.55, 0.2, 0.22, M["stone"])


# dritte Reihe: andere Arten und Wuchshöhen, damit Wälder gemischt wirken
MORE_TREES = {
    "mixed": [poplar, beech, saplings, beech, poplar, beech],
    "pine": [young_pine, oak, saplings, umbrella_pine, beech, young_pine],
    "palm": [palm_group, palm_group, palm, olive_tree, palm_group, bush],
}
# vierte Reihe: offene, unregelmäßige Kronen
WILD_TREES = {
    "mixed": [plane_tree, old_oak, airy_tree, laurel, fig_tree, wild_pear],
    "pine": [aleppo_pine, aleppo_pine, old_oak, laurel, wild_pear, plane_tree],
    "palm": [acacia, tamarisk, palm_group, fig_tree, acacia, tamarisk],
}
CRAGS = {2: 4, 3: 4}

TREES = {
    "mixed": [oak, oak, umbrella_pine, cypress, oak, umbrella_pine],
    "pine": [umbrella_pine, umbrella_pine, cypress, cypress_pair, umbrella_pine, olive_tree],
    "palm": [palm, palm, palm, olive_tree, palm, bush],
}


# ------------------------------------------------------------------ Kleinkram am Wegrand
def prop(kind, rng, M):
    """Streuobjekte ohne Spielwirkung, die harte Kanten zwischen Straße, Haus und Wiese auflockern."""
    g = M["leaf_grass"]
    if kind == "tuft":
        for i in range(3):
            x, y = rng.uniform(-0.12, 0.12), rng.uniform(-0.12, 0.12)
            lib.stalks(x - 0.05, y - 0.05, x + 0.05, y + 0.05, 45, rng.uniform(0.06, 0.12), g, rng, width=0.012)
    elif kind == "bush":
        for i in range(3):
            r = rng.uniform(0.06, 0.11)
            lib.blob(rng.uniform(-0.09, 0.09), rng.uniform(-0.09, 0.09), r * 0.6, r, M[["foliage", "foliage_dark", "foliage_light"][lib.VARIANT % 3]], rz=r * 0.8, disp=0.3, subdiv=2, seed=i)
        lib.stalks(-0.13, -0.13, 0.13, 0.13, 50, 0.07, g, rng, width=0.012)
    elif kind == "stones":
        for i in range(5):
            r = rng.uniform(0.02, 0.055)
            lib.blob(rng.uniform(-0.13, 0.13), rng.uniform(-0.12, 0.12), r * 0.3, r, M["rock"], rz=r * 0.7, disp=0.5, subdiv=2, seed=i)
        lib.stalks(-0.12, -0.12, 0.12, 0.12, 40, 0.06, g, rng, width=0.011)
    elif kind == "reed":
        # Schilf im flachen Wasser, dazwischen Rohrkolben
        for i in range(rng.randint(3, 5)):
            x, y = rng.uniform(-0.20, 0.20), rng.uniform(-0.20, 0.20)
            lib.stalks(x - 0.06, y - 0.06, x + 0.06, y + 0.06, 46, rng.uniform(0.18, 0.32), M["leaf_grass"], rng, width=0.013)
            for _ in range(3):
                a, b, h = x + rng.uniform(-0.05, 0.05), y + rng.uniform(-0.05, 0.05), rng.uniform(0.24, 0.34)
                limb((a, b, 0), (a, b, h), 0.004, M["leaf_grass"], 0.003)
                limb((a, b, h - 0.05), (a, b, h), 0.010, M["wood_dark"], 0.009)
    elif kind == "shore":
        # vom Wasser rund geschliffene Steine
        for i in range(8):
            r = rng.uniform(0.025, 0.085)
            boulder(rng, rng.uniform(-0.24, 0.24), rng.uniform(-0.18, 0.18), r * 0.2, r, M["rock"], r * 0.62, 9, i, 0.0)
    elif kind == "dune":
        for i in range(4):
            x, y = rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2)
            lib.stalks(x - 0.04, y - 0.04, x + 0.04, y + 0.04, 40, rng.uniform(0.09, 0.16), M["leaf_foliage_olive"], rng, width=0.009)
    elif kind == "blade":
        # einzelner kleiner Grasschopf für die Ränder von Wegen und Plätzen
        lib.stalks(-0.045, -0.035, 0.045, 0.035, 22 + 8 * (lib.VARIANT % 3), rng.uniform(0.045, 0.10), M["leaf_foliage_light" if lib.VARIANT % 3 == 1 else "leaf_grass"], rng, width=0.010)
    elif kind == "bloom":
        # wenige Blumen einer Art; ein Blütenstreifen entsteht aus vielen davon
        color = ["red", "yellow", "violet", "white"][lib.VARIANT // 3]
        for i in range(1 + lib.VARIANT % 3):
            x, y = rng.uniform(-0.07, 0.07), rng.uniform(-0.06, 0.06)
            lib.flowers(x - 0.035, y - 0.03, x + 0.035, y + 0.03, rng.randint(2, 5), rng.uniform(0.045, 0.085), rng, [color], 0.021)
    elif kind == "lantern":
        # Öllampe am Holzmast
        lib.box(-0.018, -0.018, 0, 0.018, 0.018, 0.50, M["wood_dark"], bevel=0.004)
        lib.box(-0.035, -0.035, 0, 0.035, 0.035, 0.04, M["stone"], bevel=0.006)
        lib.box(-0.012, -0.010, 0.46, 0.10, 0.010, 0.485, M["wood_dark"], bevel=0.003)
        limb((0.0, 0, 0.38), (0.07, 0, 0.465), 0.007, M["wood_dark"], 0.007)
        for (a, b) in [(-1, -1), (1, -1), (-1, 1), (1, 1)]:
            lib.box(0.085 + a * 0.024 - 0.004, b * 0.024 - 0.004, 0.335, 0.085 + a * 0.024 + 0.004, b * 0.024 + 0.004, 0.43, M["bronze"], bevel=0)
        lib.box(0.063, -0.022, 0.342, 0.107, 0.022, 0.425, M["cloth_yellow"], bevel=0)
        lib.box(0.055, -0.030, 0.328, 0.115, 0.030, 0.340, M["bronze"], bevel=0.002)
        lib.cone(0.085, 0, 0.43, 0.47, 0.045, M["bronze"], seg=4)
    elif kind == "tall":
        for i in range(12):
            a, d = rng.uniform(0, math.tau), 0.38 * math.sqrt(rng.random())
            x, y = math.cos(a) * d, math.sin(a) * d
            lib.stalks(x - 0.07, y - 0.07, x + 0.07, y + 0.07, 38, rng.uniform(0.10, 0.19), M["leaf_foliage_light" if i % 3 else "leaf_grass"], rng, width=0.009)
    elif kind == "shrub":
        for i in range(rng.randint(3, 5)):
            r = rng.uniform(0.10, 0.19)
            lib.blob(rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), r * 0.6, r, M[rng.choice(["foliage", "foliage_light", "foliage_olive", "foliage_dark"])], rz=r * 0.85, disp=0.3, subdiv=2, seed=i)
        lib.stalks(-0.26, -0.26, 0.26, 0.26, 130, 0.08, g, rng, width=0.012)
    elif kind == "barrels":
        for (x, y) in [(-0.05, -0.04), (0.07, 0.02)]:
            lib.cylinder(x, y, 0, 0.14, 0.052, M["wood"], seg=16)
            for z in (0.03, 0.10):
                lib.cylinder(x, y, z, z + 0.012, 0.054, M["iron"], seg=16)
            lib.cylinder(x, y, 0.135, 0.142, 0.045, M["wood_light"], seg=16)
    elif kind == "amphorae":
        from houses import amphora
        for (x, y) in [(-0.08, -0.03), (0.02, 0.03), (0.09, -0.04)]:
            amphora(x, y, M, rng.uniform(0.85, 1.05))
    elif kind == "woodpile":
        for k, (y, z) in enumerate([(-0.07, 0.025), (0, 0.025), (0.07, 0.025), (-0.035, 0.075), (0.035, 0.075), (0, 0.125)]):
            limb((-0.12, y, z), (0.12, y + 0.004, z), 0.027, M["bark"], 0.027)
            limb((0.119, y, z), (0.122, y, z), 0.023, M["wood_light"], 0.023)
    elif kind == "crates":
        from houses import crate, sack
        crate(-0.05, 0.0, M, 0.055)
        crate(0.08, 0.04, M, 0.04)
        sack(0.04, -0.09, M)

    elif kind == "beds":
        # Gemüsebeet am Haus: krumme Reihen Kohl und Lauch, Flechtzaun an einer Seite
        for r in range(3):
            y = -0.13 + r * 0.12
            for k in range(6):
                x = -0.19 + k * 0.075
                lib.blob(x, y + 0.018 * math.sin(k * 1.3), 0.004, 0.050, M["soil_dark"], rz=0.022, disp=0.3, subdiv=2, seed=k + r)
                if r % 2:
                    lib.stalks(x - 0.02, y - 0.015, x + 0.02, y + 0.015, 9, 0.09, M["leaf_foliage"], rng, width=0.012)
                else:
                    lib.rosette(x, y + 0.018 * math.sin(k * 1.3), 0.042, M["leaf_cabbage"], rng, 14)
        for k in range(7):
            x = -0.23 + k * 0.073
            limb((x, -0.215, 0), (x, -0.215, 0.10 + rng.uniform(-0.01, 0.02)), 0.007, M["wood"], 0.006)
        for z in (0.035, 0.075):
            limb((-0.24, -0.213, z), (0.22, -0.213, z + 0.005), 0.007, M["wood_light"], 0.006)
    elif kind == "laundry":
        # Wäscheleine
        for x in (-0.22, 0.22):
            limb((x, 0, 0), (x * 1.03, 0, 0.36), 0.012, M["wood"], 0.010)
        pts = [(-0.225 + 0.45 * i / 10, 0.0, 0.345 - 0.03 * math.sin(math.pi * i / 10)) for i in range(11)]
        for p, q in zip(pts, pts[1:]):
            limb(p, q, 0.003, M["straw"], 0.003)
        for (x, w, h, m) in ((-0.13, 0.055, 0.17, "cloth_white"), (0.0, 0.045, 0.12, "canvas_red"), (0.115, 0.050, 0.19, "cloth_blue")):
            v = [(x - w + 2 * w * i / 6, 0.010 * math.sin(i * 1.5 + j * 0.6), 0.322 - h * j / 5) for j in range(6) for i in range(7)]
            lib.mesh("cloth", v, [(j * 7 + i, j * 7 + i + 1, (j + 1) * 7 + i + 1, (j + 1) * 7 + i) for j in range(5) for i in range(6)], M[m], smooth=True, recalc=False)
    elif kind == "fig":
        # Feigenbäumchen in der Hausecke
        limb((0, 0, 0), (0.02, 0.01, 0.20), 0.026, M["bark"], 0.018)
        branches(rng, 0, 0, 0.15, 0.30, 0.013, 0.12, M, 5)
        canopy(rng, 0, 0, 0.36, 0.20, 0.17, M, 16, ("foliage", "foliage_light", "foliage"), (0.055, 0.08))
        tufts(rng, 0, 0, 0.10, M, 30)
    elif kind == "coop":
        # Hühner vor ihrem Korb
        lib.blob(-0.08, -0.04, 0.05, 0.085, M["straw"], rz=0.075, disp=0.1, subdiv=3)
        lib.sphere(-0.045, 0.030, 0.05, 0.030, M["black"], rz=0.034, seg=12)
        for (x, y, m) in ((0.07, 0.03, "cloth_white"), (0.13, -0.07, "terracotta"), (0.02, 0.12, "wood_dark")):
            s = rng.choice((-1, 1))
            lib.blob(x, y, 0.040, 0.030, M[m], rz=0.025, disp=0.08, subdiv=2)
            lib.sphere(x + 0.026 * s, y, 0.070, 0.013, M[m], seg=8, rings=6)
            lib.sphere(x + 0.026 * s, y, 0.086, 0.006, M["canvas_red"], seg=6, rings=5)
            lib.cone(x + 0.043 * s, y, 0.064, 0.074, 0.004, M["cloth_yellow"], seg=5)
            limb((x - 0.022 * s, y, 0.050), (x - 0.050 * s, y, 0.078), 0.014, M[m], 0.005)
            for d in (-0.008, 0.008):
                limb((x, y + d, 0), (x, y + d, 0.025), 0.003, M["cloth_yellow"], 0.003)
    elif kind == "seat":
        # Bank aus einem Brett, daneben Kräuter im Topf
        lib.box(-0.13, -0.035, 0.070, 0.13, 0.035, 0.088, M["wood_light"], bevel=0.004)
        for x in (-0.10, 0.10):
            lib.box(x - 0.018, -0.03, 0, x + 0.018, 0.03, 0.072, M["stone"], bevel=0.005)
        for (x, y, c) in ((0.20, 0.02, "petal_red"), (-0.20, 0.0, "petal_violet")):
            lib.cylinder(x, y, 0, 0.075, 0.034, M["terracotta"], seg=14, r_top=0.044)
            lib.blob(x, y, 0.095, 0.045, M["foliage_light"], disp=0.3, subdiv=2)
            lib.scatter_leaves(x, y, 0.105, 0.045, 0.045, 0.035, 0.015, M[c], 0.9, 0.35, seed=3)


PROPS = {"tuft": 3, "bush": 3, "stones": 2, "reed": 3, "shore": 3, "dune": 2, "tall": 3, "blade": 6, "bloom": 12, "lantern": 1, "shrub": 3, "barrels": 1, "amphorae": 1, "woodpile": 1, "crates": 1,
         "beds": 2, "laundry": 1, "fig": 2, "coop": 1, "seat": 1}


def render_all(out_dir, manifest, only=None):
    lib.set_resolution(4)
    lib.set_variant(0)
    M = lib.M()
    for style, funcs in TREES.items():
        for i in range(4 * len(funcs)):  # zwei Wuchsformen je Baumart und zwei Reihen mit anderen Arten
            key = "tree_%s_%d" % (style, i + 1)
            if only and not key.startswith(only):
                continue
            lib.clear()
            rng = random.Random(zlib.crc32(key.encode()))
            (funcs if i < 12 else MORE_TREES[style] if i < 18 else WILD_TREES[style])[i % 6](rng, M)
            undergrowth(rng, M, rng.randint(1, 3) if style != "palm" else rng.randint(0, 2))
            anchor, size = lib.render(out_dir + key + ".webp", (1, 1), shade=0.48)
            manifest.add(key, key + ".webp", anchor, size, [1, 1])
    for kind in ["rock", "ore", "marble"]:
        for i in range(10):  # 1-4 Rand, 5-10 Klippen
            key = "rock_%s_%d" % (kind, i + 1)
            if only and not key.startswith(only):
                continue
            lib.clear()
            rocks(random.Random(100 + i * 7 + len(kind)), M, kind, i >= 4)
            anchor, size = lib.render(out_dir + key + ".webp", (1, 1), shade=0.5)
            manifest.add(key, key + ".webp", anchor, size, [1, 1])
        for size in (2, 3):  # Bergstöcke über mehrere Felder
            for i in range(CRAGS[size]):
                key = "crag_%s_%d_%d" % (kind, size, i)
                if only and not key.startswith(only):
                    continue
                lib.clear()
                crag(random.Random(zlib.crc32(key.encode())), M, kind, size)
                anchor, px = lib.render(out_dir + key + ".webp", (size, size), shade=0.5)
                manifest.add(key, key + ".webp", anchor, px, [size, size])
    for i in range(2):
        key = "ruin_%d" % (i + 1)
        if only and not key.startswith(only):
            continue
        lib.clear()
        ruin(random.Random(300 + i), M)
        anchor, size = lib.render(out_dir + key + ".png", (1, 1))
        manifest.add(key, key + ".png", anchor, size, [1, 1])
    lib.set_resolution(3)
    for kind, count in PROPS.items():
        for i in range(count):
            key = "prop_%s_%d" % (kind, i)
            if only and not key.startswith(only):
                continue
            lib.clear()
            lib.set_variant(i)
            prop(kind, random.Random(len(kind) * 13 + i), M)
            anchor, size = lib.render(out_dir + key + ".webp", (0, 0), margin=2, catcher_pad=0.5, shade=0.62)
            manifest.add(key, key + ".webp", anchor, size, [0, 0])
    lib.set_variant(0)
