"""Schönbau: Mauern, Hecken, Zäune, Balustraden und Säulengänge in allen Anschlussformen, Tore über Straßen,
frei gestellte Kleinigkeiten und Brunnen.

Anschlüsse als Bitmaske wie beim Aquädukt: 1 = +x, 2 = +y, 4 = -x, 8 = -y. Je Stück entstehen das Bild
<art>_<m> und der flache Schlagschatten <art>_<m>_s; Tore heißen <art>_gate_5 (Verlauf entlang x) und _gate_10."""
import math
import random

import bpy
import numpy as np

import buildings as bd
import lib
from nature import boulder
import walkers
import waterworks as ww

DIRS = ww.DIRS
TAU = math.tau


def finial(x, y, z, M, r=0.045):
    lib.cylinder(x, y, z, z + 0.018, r * 0.75, M["travertine"], seg=14)
    lib.sphere(x, y, z + 0.018 + r * 0.8, r, M["travertine"], seg=16, rings=10)


class OneStone(dict):
    """Alles aus demselben Stein: macht aus einer Figur ein Standbild."""

    def __init__(self, m):
        super().__init__()
        self.m = m

    def __missing__(self, key):
        return self.m


def statue(x, y, z, m, s=1.0, facing=(0, 1), **kw):
    """Standbild nach einer Figur aus walkers.py."""
    kw.setdefault("feet", ((0.03, -0.034), (-0.02, 0.036)))
    kw.setdefault("cloth", "x")
    cloth = kw.pop("cloth")
    return walkers.person(OneStone(m), 0.0, cloth, rig=walkers.Rig(x, y, facing, s, z), **kw)


def blooms(x, y, z, r, n, M, rng, colors, size):
    """Blüten auf einem Kissen, ohne Stängel bis zum Boden."""
    pts = {}
    for i in range(n):
        a, q = i * 2.39996, r * math.sqrt((i + 0.5) / n)
        pts.setdefault(rng.choice(colors), []).append((x + math.cos(a) * q, y + math.sin(a) * q, z + (1 - (q / r) ** 2) * r * 0.45 + rng.uniform(-0.005, 0.005)))
    for col, ps in pts.items():
        c, d, nn = [], [], []
        for p in ps:
            t0 = rng.uniform(0, 6.28)
            for k in range(6):
                a = t0 + k * TAU / 6
                c.append(p)
                d.append((math.cos(a) * 0.9, math.sin(a) * 0.9, 0.35))
                nn.append((0.0, 0.0, 1.0))
        c, d, nn = np.array(c), np.array(d), np.array(nn)
        lib.quad_mesh(lib.leaf_quads(c, d, nn, np.full(len(c), size), 0.9), np.array([rng.uniform(0.5, 1.0) for _ in c]), M["petal_" + col], "bloom")
        for p in ps:
            lib.sphere(p[0], p[1], p[2] + 0.004, size * 0.22, M["petal_yellow"], seg=6, rings=5)


def turned(x, y, prof, m, seg=16):
    """Drehkörper aus (Höhe, Radius)."""
    v, f = [], []
    for (z, r) in prof:
        for i in range(seg):
            a = TAU * i / seg
            v.append((x + math.cos(a) * r, y + math.sin(a) * r, z))
    n = len(prof)
    for k in range(n - 1):
        for i in range(seg):
            j = (i + 1) % seg
            f.append((k * seg + i, k * seg + j, (k + 1) * seg + j, (k + 1) * seg + i))
    f += [tuple(range(seg - 1, -1, -1)), tuple(range((n - 1) * seg, n * seg))]
    lib.mesh("turned", v, f, m, smooth=True)


# ================================================================ Anschlussteile
def wall_arm(p, a, b, M, rng):
    H = 0.50
    ww.bar(p, a, b, -0.085, 0.085, 0, 0.07, M["stone_dark"], 0.006)
    rows, z = 6, 0.07
    h = (H - z) / rows
    for r in range(rows):      # einzelne Quader mit Fugen
        u = a - (0.09 if r % 2 else 0.0)
        while u < b - 1e-4:
            v = u + 0.18
            x0, x1 = max(a, u), min(b, v)
            if x1 - x0 > 0.01:
                e = rng.uniform(-0.004, 0.004)
                ww.bar(p, x0 + 0.0012, x1 - 0.0012, -0.062 - e, 0.062 + e, z + r * h + 0.0012, z + (r + 1) * h - 0.0012, M["stone" if rng.random() < 0.72 else "travertine"], 0.005)
            u = v
    ww.bar(p, a, b, -0.055, 0.055, 0.05, H - 0.01, M["stone_dark"])
    ww.bar(p, a, b, -0.088, 0.088, H, H + 0.035, M["travertine"], 0.006)
    ww.bar(p, a, b, -0.050, 0.050, H + 0.035, H + 0.060, M["travertine"], 0.006)


def wall_post(M, rng, tall=0.0):
    H = 0.60 + tall
    lib.box(0.385, 0.385, 0, 0.615, 0.615, 0.09, M["stone_dark"], bevel=0.008)
    for r in range(5):
        z0 = 0.09 + r * (H - 0.09) / 5
        e = 0.004 * (r % 2)
        lib.box(0.408 - e, 0.408 - e, z0 + 0.0015, 0.592 + e, 0.592 + e, z0 + (H - 0.09) / 5 - 0.0015, M["stone" if r % 2 else "travertine"], bevel=0.007)
    lib.box(0.380, 0.380, H, 0.620, 0.620, H + 0.04, M["travertine"], bevel=0.008)
    lib.box(0.415, 0.415, H + 0.04, 0.585, 0.585, H + 0.065, M["travertine"], bevel=0.008)


def hedge_arm(p, a, b, M, rng):
    H, W = 0.46, 0.115
    q0, q1 = p(a, -W + 0.03, 0), p(b, W - 0.03, 0)
    lib.box(min(q0[0], q1[0]), min(q0[1], q1[1]), 0.02, max(q0[0], q1[0]), max(q0[1], q1[1]), H - 0.04, M["foliage"], bevel=0.03)
    n = max(2, int(round((b - a) / 0.075)))
    for i in range(n):
        u = a + (b - a) * (i + 0.5) / n
        for (w, z, r) in [(-W + 0.045, 0.09, 0.062), (W - 0.045, 0.09, 0.062), (-W + 0.04, 0.21, 0.062), (W - 0.04, 0.21, 0.062), (-W + 0.04, 0.33, 0.062), (W - 0.04, 0.33, 0.062),
                          (-0.055, H - 0.055, 0.058), (0.055, H - 0.055, 0.058), (0.0, H - 0.05, 0.058)]:
            x, y, _ = p(u + rng.uniform(-0.01, 0.01), w, 0)
            lib.blob(x, y, z, r, M["foliage"], disp=0.16, subdiv=2, seed=rng.randrange(999))
    for i in range(int(40 * (b - a) / 0.5)):      # einzelne Triebe
        x, y, _ = p(rng.uniform(a, b), rng.choice((-1, 1)) * (W - 0.012), 0)
        lib.blob(x, y, rng.uniform(0.05, H - 0.03), 0.018, M["foliage_light"], disp=0.3, subdiv=1, seed=i)


def hedge_post(M, rng, tall=0.0):
    for (z, r) in ((0.10, 0.125), (0.22, 0.130), (0.34, 0.130), (0.45, 0.120)):
        lib.blob(0.5, 0.5, z, r, M["foliage"], rz=0.09, disp=0.13, subdiv=3, seed=int(z * 100))
    for i in range(26):
        a = rng.uniform(0, TAU)
        lib.blob(0.5 + math.cos(a) * 0.122, 0.5 + math.sin(a) * 0.122, rng.uniform(0.06, 0.48), 0.018, M["foliage_light"], disp=0.3, subdiv=1, seed=i)


def rail(p, a, b, w, z, r, m, sag=0.0):
    A, B = p(a, w, z), p(b, w, z + sag)
    bd.limb(A, B, r, m, r * 0.86)


def fence_arm(p, a, b, M, rng):
    n = max(1, int(round((b - a) / 0.25)))
    for i in range(1, n + 1):
        u = a + (b - a) * i / n - (0.004 if i == n else 0)
        x, y, _ = p(u, 0, 0)
        h = 0.34 + rng.uniform(-0.012, 0.018)
        lib.cylinder(x, y, 0, h, 0.020, M["wood"], seg=9, r_top=0.018)
        lib.cone(x, y, h, h + 0.025, 0.019, M["wood_light"], seg=9)
        for z in (0.13, 0.25):      # Bastbindung
            lib.cylinder(x, y, z - 0.012, z + 0.012, 0.0235, M["straw"], seg=9)
    for z in (0.13, 0.25):
        rail(p, a, b, 0.018, z, 0.0125, M["wood_light"], rng.uniform(-0.006, 0.006))


def fence_post(M, rng, tall=0.0):
    lib.cylinder(0.5, 0.5, 0, 0.38 + tall, 0.027, M["wood"], seg=11, r_top=0.024)
    lib.cone(0.5, 0.5, 0.38 + tall, 0.415 + tall, 0.026, M["wood_light"], seg=11)


def baluster_arm(p, a, b, M, rng):
    ww.bar(p, a, b, -0.060, 0.060, 0, 0.045, M["travertine"], 0.005)
    n = max(1, int(round((b - a) / 0.077)))
    for i in range(n):
        x, y, _ = p(a + (b - a) * (i + 0.5) / n, 0, 0)
        turned(x, y, [(0.045, 0.024), (0.060, 0.024), (0.066, 0.013), (0.085, 0.020), (0.115, 0.027), (0.150, 0.019), (0.190, 0.0115), (0.205, 0.017), (0.215, 0.022), (0.232, 0.022)], M["marble"], 12)
    ww.bar(p, a, b, -0.050, 0.050, 0.230, 0.262, M["travertine"], 0.006)
    ww.bar(p, a, b, -0.062, 0.062, 0.262, 0.280, M["travertine"], 0.006)


def baluster_post(M, rng, tall=0.0):
    lib.box(0.415, 0.415, 0, 0.585, 0.585, 0.055, M["travertine"], bevel=0.006)
    lib.box(0.430, 0.430, 0.055, 0.570, 0.570, 0.285, M["travertine"], bevel=0.006)
    lib.box(0.412, 0.412, 0.285, 0.588, 0.588, 0.318, M["travertine"], bevel=0.007)
    turned(0.5, 0.5, [(0.318, 0.040), (0.330, 0.024), (0.345, 0.030), (0.385, 0.058), (0.405, 0.064), (0.412, 0.060), (0.400, 0.048)], M["marble"], 18)
    for k in range(9):
        a = k * TAU / 9
        lib.blob(0.5 + math.cos(a) * 0.030, 0.5 + math.sin(a) * 0.030, 0.425, 0.026, M["foliage_light" if k % 3 else "foliage"], disp=0.25, subdiv=2, seed=k)
    blooms(0.5, 0.5, 0.437, 0.050, 16, M, rng, ["red", "pink"], 0.016)


def low_wall_arm(p, a, b, M, rng):
    """Kniehohe Ziegelmauer mit hellem Putzfeld und Abdeckung; Ziegel wie am Torbogen, damit beide zusammengehören."""
    ww.bar(p, a, b, -0.070, 0.070, 0, 0.045, M["stone_dark"], 0.006)
    ww.bar(p, a, b, -0.052, 0.052, 0.045, 0.215, M["brick"], 0.004)
    n = max(1, int(round((b - a) / 0.25)))
    for i in range(n):
        u0, u1 = a + (b - a) * i / n + 0.028, a + (b - a) * (i + 1) / n - 0.028
        ww.bar(p, u0, u1, -0.058, 0.058, 0.078, 0.182, M["plaster_white"], 0.004)
    m = max(1, int(round((b - a) / 0.167)))
    for i in range(m):      # Abdeckplatten
        u0, u1 = a + (b - a) * i / m, a + (b - a) * (i + 1) / m
        ww.bar(p, u0 + 0.0015, u1 - 0.0015, -0.076, 0.076, 0.215, 0.243 + rng.uniform(-0.002, 0.002), M["travertine"], 0.007)


def low_wall_post(M, rng, tall=0.0):
    H = 0.30 + tall
    lib.box(0.405, 0.405, 0, 0.595, 0.595, 0.055, M["stone_dark"], bevel=0.007)
    lib.box(0.425, 0.425, 0.055, 0.575, 0.575, H, M["brick"], bevel=0.004)
    lib.box(0.400, 0.400, H, 0.600, 0.600, H + 0.032, M["travertine"], bevel=0.008)
    turned(0.5, 0.5, [(H + 0.032, 0.045), (H + 0.042, 0.022), (H + 0.052, 0.030), (H + 0.072, 0.050), (H + 0.097, 0.058), (H + 0.122, 0.050), (H + 0.142, 0.028), (H + 0.150, 0.006)], M["stone_cut"], 20)


def leafy(x, y, z, r, M, rng, rz=None, shoots=30):
    """Geschnittene Kugel aus Laub mit einzelnen hellen Trieben"""
    rz = r if rz is None else rz
    lib.blob(x, y, z, r, M["foliage"], rz=rz, disp=0.08, subdiv=4, seed=rng.randrange(999))
    for i in range(shoots):
        t, h = rng.uniform(0, TAU), rng.uniform(-0.6, 1)
        c = math.sqrt(1 - h * h) * r
        lib.blob(x + math.cos(t) * c, y + math.sin(t) * c, z + h * rz, 0.013, M["foliage_light"], disp=0.3, subdiv=1, seed=i)


def box_hedge_arm(p, a, b, M, rng):
    """Kniehoher Buchs mit gerader Oberkante, davor ein schmaler Saum aus Blüten"""
    H, W = 0.235, 0.085
    q0, q1 = p(a, -W + 0.022, 0), p(b, W - 0.022, 0)
    lib.box(min(q0[0], q1[0]), min(q0[1], q1[1]), 0.01, max(q0[0], q1[0]), max(q0[1], q1[1]), H - 0.02, M["foliage"], bevel=0.018)
    n = max(2, int(round((b - a) / 0.056)))
    for i in range(n):
        u = a + (b - a) * (i + 0.5) / n
        for (w, z) in [(s * (W - 0.032), z) for s in (-1, 1) for z in (0.055, 0.125, 0.190)] + [(0.0, 0.196)]:
            x, y, _ = p(u + rng.uniform(-0.006, 0.006), w, 0)
            lib.blob(x, y, z, 0.043, M["foliage"], disp=0.13, subdiv=2, seed=rng.randrange(999))
    for i in range(int(70 * (b - a) / 0.5)):
        side = rng.random() < 0.6
        x, y, _ = p(rng.uniform(a, b), rng.choice((-1, 1)) * (W - 0.004) if side else rng.uniform(-W, W) * 0.85, 0)
        lib.blob(x, y, rng.uniform(0.04, H - 0.02) if side else H, 0.0125, M["foliage_light"], disp=0.3, subdiv=1, seed=i)
    for i in range(int(26 * (b - a) / 0.5)):
        x, y, _ = p(rng.uniform(a, b), rng.choice((-1, 1)) * (W + rng.uniform(0.010, 0.028)), 0)
        lib.blob(x, y, 0.018, 0.017, M["foliage_light"], disp=0.3, subdiv=1, seed=i)
        lib.sphere(x, y, 0.036, 0.0095, M["petal_" + rng.choice(["white", "pink", "white"])], seg=6, rings=5)


def box_hedge_post(M, rng, tall=0.0):
    leafy(0.5, 0.5, 0.115, 0.118, M, rng, rz=0.135, shoots=24)
    lib.cylinder(0.5, 0.5, 0.2, 0.32, 0.012, M["wood"], seg=8)
    leafy(0.5, 0.5, 0.375, 0.088, M, rng, shoots=46)


COL_H = 0.98


def entablature(p, a, b, M):
    z = COL_H
    ww.bar(p, a, b, -0.078, 0.078, z, z + 0.055, M["marble"], 0.004)
    ww.bar(p, a, b, -0.070, 0.070, z + 0.055, z + 0.125, M["marble"], 0.003)
    n = max(1, int(round((b - a) / 0.083)))
    for i in range(n):      # Zahnschnitt
        u = a + (b - a) * (i + 0.5) / n
        for s in (-1, 1):
            ww.bar(p, u - 0.018, u + 0.018, *sorted((s * 0.070, s * 0.088)), z + 0.100, z + 0.125, M["marble"])
    ww.bar(p, a, b, -0.100, 0.100, z + 0.125, z + 0.160, M["marble"], 0.005)
    ww.bar(p, a, b, -0.072, 0.072, z + 0.160, z + 0.180, M["travertine"], 0.004)


def colonnade_arm(p, a, b, M, rng):
    ww.bar(p, a, b, -0.125, 0.125, 0, 0.028, M["travertine"], 0.005)
    entablature(p, a, b, M)


def colonnade_post(M, rng, tall=0.0):
    lib.box(0.375, 0.375, 0, 0.625, 0.625, 0.03, M["travertine"], bevel=0.005)
    lib.column(0.5, 0.5, 0.03, COL_H - 0.03, 0.062, M["marble"])
    lib.box(0.422, 0.422, COL_H, 0.578, 0.578, COL_H + 0.055, M["marble"], bevel=0.004)
    lib.box(0.430, 0.430, COL_H + 0.055, 0.570, 0.570, COL_H + 0.125, M["marble"])
    lib.box(0.400, 0.400, COL_H + 0.125, 0.600, 0.600, COL_H + 0.160, M["marble"], bevel=0.005)
    lib.box(0.428, 0.428, COL_H + 0.160, 0.572, 0.572, COL_H + 0.180, M["travertine"], bevel=0.004)


# (Arm, Pfosten, halbe Breite des Pfostens, Pfosten auch auf gerader Strecke)
KINDS = {"wall_stone": (wall_arm, wall_post, 0.09, False), "hedge_row": (hedge_arm, hedge_post, 0.06, False), "fence": (fence_arm, fence_post, 0.0, True),
         "balustrade": (baluster_arm, baluster_post, 0.068, False), "colonnade": (colonnade_arm, colonnade_post, 0.07, True),
         "garden_wall": (low_wall_arm, low_wall_post, 0.075, False), "box_hedge": (box_hedge_arm, box_hedge_post, 0.07, False)}


def piece(kind, mask, M):
    arm, post, half, always = KINDS[kind]
    rng = random.Random(mask * 7 + len(kind))
    straight = mask in (5, 10)
    if straight and not always:
        p = ww.placer((1, 0) if mask == 5 else (0, 1))
        arm(p, -0.5, 0.5, M, rng)
        return
    post(M, rng)
    if kind == "wall_stone" and bin(mask).count("1") == 1:
        finial(0.5, 0.5, 0.665, M)
    for i, d in enumerate(DIRS):
        if mask >> i & 1:
            arm(ww.placer(d), half, 0.5, M, rng)


# ================================================================ Tore
def gate_wall(p, M, rng):
    ww.arch_wall(p, -0.5, 0.5, -0.31, 0.31, 0.52, 1.02, 0.115, M["stone"])
    for s in (-1, 1):
        u = sorted((s * 0.5, s * 0.31))
        ww.bar(p, *u, -0.150, 0.150, 0, 0.10, M["stone_dark"], 0.008)
        ww.bar(p, *u, -0.138, 0.138, 0.49, 0.53, M["travertine"], 0.006)
        for w in (-0.125, 0.125):      # Halbsäulen
            x, y, _ = p(s * 0.405, w, 0)
            lib.column(x, y, 0.10, 0.80, 0.036, M["marble"])
    ww.bar(p, -0.5, 0.5, -0.150, 0.150, 0.98, 1.03, M["travertine"], 0.006)
    ww.bar(p, -0.5, 0.5, -0.175, 0.175, 1.03, 1.065, M["travertine"], 0.006)
    ww.bar(p, -0.36, 0.36, -0.105, 0.105, 1.065, 1.20, M["stone"], 0.008)
    ww.bar(p, -0.28, 0.28, -0.112, 0.112, 1.09, 1.175, M["marble"], 0.004)
    ww.bar(p, -0.39, 0.39, -0.130, 0.130, 1.20, 1.232, M["travertine"], 0.006)
    x, y, _ = p(0, 0, 0)
    wreath = [(p(math.cos(a) * 0.055, 0.128, 1.133 + math.sin(a) * 0.036)) for a in [i * TAU / 14 for i in range(14)]]
    for q in wreath + [p(math.cos(i * TAU / 14) * 0.055, -0.128, 1.133 + math.sin(i * TAU / 14) * 0.036) for i in range(14)]:
        lib.sphere(*q, 0.010, M["gold"], seg=8, rings=6)
    for s in (-1, 1):
        x, y, _ = p(s * 0.30, 0, 0)
        finial(x, y, 1.232, M, 0.040)


def gate_hedge(p, M, rng):
    for s in (-1, 1):
        for w in (-0.07, 0.07):
            for k in range(9):
                x, y, _ = p(s * 0.41, w, 0)
                lib.blob(x, y, 0.06 + k * 0.085, 0.085, M["foliage"], disp=0.16, subdiv=2, seed=k + 20)
    for k in range(15):
        a = math.pi * (k + 0.5) / 15
        for w in (-0.07, 0.07):
            x, y, _ = p(math.cos(a) * 0.40, w, 0)
            lib.blob(x, y, 0.74 + math.sin(a) * 0.30, 0.095, M["foliage"], disp=0.18, subdiv=2, seed=k)
    for i in range(90):
        a = math.pi * rng.random()
        x, y, _ = p(math.cos(a) * rng.uniform(0.33, 0.48), rng.choice((-0.145, 0.145)), 0)
        lib.blob(x, y, 0.74 + math.sin(a) * rng.uniform(0.24, 0.39), 0.016, M[rng.choice(["foliage_light", "foliage_light", "petal_white", "petal_pink"])], disp=0.3, subdiv=1, seed=i)


def gate_fence(p, M, rng):
    for s in (-1, 1):
        x, y, _ = p(s * 0.42, 0, 0)
        lib.cylinder(x, y, 0, 0.78, 0.034, M["wood"], seg=11, r_top=0.030)
        lib.cone(x, y, 0.78, 0.82, 0.032, M["wood_light"], seg=11)
        for z in (0.13, 0.25):
            rail(p, s * 0.42, s * 0.5, 0.018, z, 0.0125, M["wood_light"])
        # offener Flügel, zur Seite geklappt
        A, B = p(s * 0.40, 0.03, 0), p(s * 0.36, 0.42, 0)
        for z in (0.09, 0.20, 0.31):
            bd.limb((A[0], A[1], z), (B[0], B[1], z), 0.012, M["wood_light"], 0.011)
        bd.limb((A[0], A[1], 0.09), (B[0], B[1], 0.31), 0.011, M["wood_light"], 0.010)
        lib.cylinder(B[0], B[1], 0.03, 0.35, 0.014, M["wood"], seg=8)
    a, b = p(-0.47, 0, 0.70), p(0.47, 0, 0.70)
    bd.limb(a, b, 0.026, M["wood"], 0.024)
    a, b = p(0, 0.012, 0.665), p(0, 0.012, 0.56)
    ww.bar(p, -0.13, 0.13, 0.000, 0.022, 0.565, 0.655, M["wood_light"], 0.005)
    for u in (-0.09, 0.09):
        a, b = p(u, 0.011, 0.70), p(u, 0.011, 0.65)
        bd.limb(a, b, 0.004, M["straw"], 0.004)


def gate_baluster(p, M, rng):
    for s in (-1, 1):
        u0, u1 = sorted((s * 0.5, s * 0.33))
        ww.bar(p, u0, u1, -0.095, 0.095, 0, 0.07, M["travertine"], 0.006)
        ww.bar(p, u0 + 0.012, u1 - 0.012, -0.080, 0.080, 0.07, 0.42, M["travertine"], 0.006)
        ww.bar(p, u0 - 0.0, u1 + 0.0, -0.098, 0.098, 0.42, 0.46, M["marble"], 0.007)
        x, y, _ = p(s * 0.415, 0, 0)
        statue(x, y, 0.46, M["marble"], 0.62, facing=(0, 1) if abs(p(1, 0, 0)[0] - p(0, 0, 0)[0]) > 0.5 else (1, 0), long=True, toga="x" if s > 0 else None, hair="wreath" if s > 0 else "bun",
               sash=None if s > 0 else "x", hands=((0.10, -0.06, 0.38), (0.06, 0.09, 0.28)) if s > 0 else ((0.05, -0.09, 0.27), (0.09, 0.05, 0.36)))


def gate_colonnade(p, M, rng):
    for s in (-1, 1):
        for w in (-0.10, 0.10):
            x, y, _ = p(s * 0.42, w, 0)
            lib.box(x - 0.075, y - 0.075, 0, x + 0.075, y + 0.075, 0.04, M["travertine"], bevel=0.005)
            lib.column(x, y, 0.04, 0.86, 0.050, M["marble"])
        ww.bar(p, *sorted((s * 0.5, s * 0.34)), -0.165, 0.165, 0.90, 0.96, M["marble"], 0.005)
    q = lambda u, w, z: p(u, w, z + 0.96)
    # flacher Bogen über den Säulenpaaren, darüber das durchlaufende Gebälk und ein Giebel
    seg = 14
    for i in range(seg):
        a0, a1 = math.pi * i / seg, math.pi * (i + 1) / seg
        P = [(-math.cos(a) * r, 0.96 + math.sin(a) * h) for (a, r, h) in ((a0, 0.34, 0.20), (a1, 0.34, 0.20), (a1, 0.44, 0.28), (a0, 0.44, 0.28))]
        v = [p(u, w, z) for w in (-0.13, 0.13) for (u, z) in P]
        lib.mesh("arch", v, [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], M["marble"])
    for s in (-1, 1):
        entablature(p, *sorted((s * 0.44, s * 0.5)), M)
    ww.bar(p, -0.5, 0.5, -0.165, 0.165, 1.22, 1.26, M["marble"], 0.005)
    v = [p(u, w, z) for w in (-0.15, 0.15) for (u, z) in ((-0.5, 1.26), (0.5, 1.26), (0, 1.44))]
    lib.mesh("gable", v, [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], M["marble"])
    for (u, z) in ((-0.48, 1.27), (0.48, 1.27), (0, 1.44)):
        x, y, _ = p(u, 0, 0)
        lib.sphere(x, y, z + 0.035, 0.032, M["gold"], seg=12, rings=8)


def gate_low_wall(p, M, rng):
    """Offener Durchgang zwischen zwei Pfeilern mit Blumenvasen"""
    for s in (-1, 1):
        low_wall_arm(p, *sorted((s * 0.5, s * 0.44)), M, rng)
        u0, u1 = sorted((s * 0.46, s * 0.31))
        ww.bar(p, u0 - 0.018, u1 + 0.018, -0.093, 0.093, 0, 0.065, M["stone_dark"], 0.007)
        ww.bar(p, u0, u1, -0.075, 0.075, 0.065, 0.47, M["brick"], 0.004)
        ww.bar(p, u0 + 0.022, u1 - 0.022, -0.080, 0.080, 0.13, 0.41, M["plaster_white"], 0.004)
        ww.bar(p, u0 - 0.024, u1 + 0.024, -0.099, 0.099, 0.47, 0.505, M["travertine"], 0.008)
        x, y, _ = p(s * 0.385, 0, 0)
        turned(x, y, [(0.505, 0.045), (0.520, 0.024), (0.540, 0.030), (0.585, 0.060), (0.610, 0.070), (0.618, 0.066), (0.605, 0.052)], M["terracotta"], 20)
        for k in range(9):
            a = k * TAU / 9
            lib.blob(x + math.cos(a) * 0.034, y + math.sin(a) * 0.034, 0.632, 0.029, M["foliage_light" if k % 3 else "foliage"], disp=0.25, subdiv=2, seed=k)
        blooms(x, y, 0.645, 0.056, 20, M, rng, ["red", "white"], 0.017)


def gate_box_hedge(p, M, rng):
    """Eingang für einen Weg: Die Hecke endet beiderseits an einem hohen, in Kegel und Kugel geschnittenen Buchs"""
    for s in (-1, 1):
        box_hedge_arm(p, *sorted((s * 0.5, s * 0.42)), M, rng)
        x, y, _ = p(s * 0.375, 0, 0)
        for k in range(9):
            z = 0.05 + k * 0.058
            r = 0.108 * (1.0 - k / 9.0 * 0.72)
            leafy(x, y, z, r, M, rng, rz=0.052, shoots=16)
        leafy(x, y, 0.625, 0.062, M, rng, shoots=34)
        for i in range(14):
            a = i * TAU / 14
            lib.sphere(x + math.cos(a) * 0.118, y + math.sin(a) * 0.118, 0.030, 0.011, M["petal_" + ("white" if i % 2 else "pink")], seg=6, rings=5)


def archway(p, M, rng):
    """Straßensperre: Torbogen aus Ziegeln mit Ziegeldach, im Bogen ein hochgezogenes Fallgitter."""
    ww.arch_wall(p, -0.5, 0.5, -0.32, 0.32, 0.60, 1.10, 0.150, M["brick"])
    for s in (-1, 1):
        u0, u1 = sorted((s * 0.5, s * 0.32))
        ww.bar(p, u0, u1, -0.185, 0.185, 0, 0.13, M["stone_dark"], 0.008)
        ww.bar(p, u0, u1, -0.168, 0.168, 0.57, 0.615, M["travertine"], 0.006)
        for w in (-1, 1):      # rotes Banner an jedem Pfeiler
            ww.bar(p, s * 0.412 - 0.052, s * 0.412 + 0.052, *sorted((w * 0.158, w * 0.170)), 0.70, 0.985, M["canvas_red"])
            ww.bar(p, s * 0.412 - 0.052, s * 0.412 + 0.052, *sorted((w * 0.159, w * 0.173)), 0.725, 0.745, M["gold"])
            a, b = p(s * 0.412 - 0.066, w * 0.170, 0.99), p(s * 0.412 + 0.066, w * 0.170, 0.99)
            bd.limb(a, b, 0.009, M["bronze"], 0.009)
    # Fallgitter, so hoch gezogen, dass Karren darunter durchpassen
    for i in range(-3, 4):
        u = i * 0.088
        x, y, _ = p(u, 0, 0)
        top = 0.60 + math.sqrt(max(0.32 ** 2 - u * u, 0.0))
        lib.cylinder(x, y, 0.655, top + 0.01, 0.011, M["iron"], seg=8)
        lib.cone(x, y, 0.655, 0.615, 0.014, M["iron"], seg=8)
    for z in (0.69, 0.78, 0.87):
        half = math.sqrt(max(0.32 ** 2 - (z - 0.60) ** 2, 0.0))
        ww.bar(p, -half, half, -0.010, 0.010, z - 0.010, z + 0.010, M["iron"])
    ww.bar(p, -0.5, 0.5, -0.185, 0.185, 1.10, 1.15, M["travertine"], 0.006)
    a, b = p(-0.5, -0.17, 0), p(0.5, 0.17, 0)
    along = abs(p(1, 0, 0)[0] - p(0, 0, 0)[0]) > 0.5
    lib.gable_roof(min(a[0], b[0]), min(a[1], b[1]), max(a[0], b[0]), max(a[1], b[1]), 1.15, 0.17, M["tiles"], axis="x" if along else "y", over=0.045, gable_mat=M["brick"])


GATES = {"wall_stone": gate_wall, "hedge_row": gate_hedge, "fence": gate_fence, "balustrade": gate_baluster, "colonnade": gate_colonnade, "garden_wall": gate_low_wall, "box_hedge": gate_box_hedge}


# ================================================================ Kleinigkeiten (Fußpunkt = 0,0)
def d_lantern(M, rng):
    turned(0, 0, [(0, 0.050), (0.02, 0.050), (0.03, 0.034), (0.06, 0.030), (0.07, 0.016), (0.40, 0.012), (0.41, 0.022), (0.43, 0.022)], M["bronze"], 14)
    for k in range(4):
        a = k * TAU / 4 + 0.78
        bd.limb((math.cos(a) * 0.030, math.sin(a) * 0.030, 0.43), (math.cos(a) * 0.044, math.sin(a) * 0.044, 0.55), 0.0055, M["bronze"], 0.0055)
    lib.cylinder(0, 0, 0.435, 0.545, 0.027, M["fire"], seg=12, r_top=0.034)
    turned(0, 0, [(0.55, 0.058), (0.562, 0.056), (0.595, 0.022), (0.605, 0.010), (0.63, 0.008)], M["bronze"], 14)


def d_torch(M, rng):
    """Pechfackel auf einem Pfahl. Die Flamme zeichnet das Spiel, hier glimmt nur das Pech."""
    for k in range(6):
        a = k * TAU / 6 + 0.3
        boulder(rng, math.cos(a) * 0.036, math.sin(a) * 0.036, 0.010, 0.026, M["rock"], planes=10)
    turned(0, 0, [(0, 0.019), (0.20, 0.0175), (0.44, 0.0165), (0.50, 0.020)], M["wood"], 12)
    for z in (0.17, 0.40):
        lib.cylinder(0, 0, z, z + 0.018, 0.0215, M["iron"], seg=12)
    lib.cylinder(0, 0, 0.485, 0.500, 0.030, M["iron"], seg=14)
    for k in range(6):
        a = k * TAU / 6
        c, s = math.cos(a), math.sin(a)
        bd.limb((c * 0.024, s * 0.024, 0.495), (c * 0.050, s * 0.050, 0.555), 0.0050, M["iron"], 0.0050)
        bd.limb((c * 0.050, s * 0.050, 0.555), (c * 0.054, s * 0.054, 0.605), 0.0050, M["iron"], 0.0040)
    for r, z in ((0.0505, 0.553), (0.0540, 0.590)):
        for k in range(14):
            a, b = k * TAU / 14, (k + 1) * TAU / 14
            bd.limb((math.cos(a) * r, math.sin(a) * r, z), (math.cos(b) * r, math.sin(b) * r, z), 0.0042, M["iron"], 0.0042)
    for i in range(12):
        a, r = rng.uniform(0, TAU), rng.uniform(0, 0.030)
        lib.blob(math.cos(a) * r, math.sin(a) * r, rng.uniform(0.525, 0.585), 0.019, M["fire" if i % 4 == 0 else "wood_dark"], disp=0.4, subdiv=2, seed=i)


def d_brazier(M, rng):
    for k in range(3):
        a = k * TAU / 3 + 0.5
        c, s = math.cos(a), math.sin(a)
        bd.limb((c * 0.105, s * 0.105, 0.0), (c * 0.052, s * 0.052, 0.17), 0.010, M["bronze"], 0.009)
        bd.limb((c * 0.052, s * 0.052, 0.17), (c * 0.095, s * 0.095, 0.29), 0.009, M["bronze"], 0.012)
    turned(0, 0, [(0.255, 0.030), (0.27, 0.075), (0.305, 0.120), (0.320, 0.128), (0.324, 0.118), (0.308, 0.098)], M["bronze"], 22)
    for i in range(14):
        a, r = rng.uniform(0, TAU), rng.uniform(0, 0.08)
        lib.blob(math.cos(a) * r, math.sin(a) * r, 0.318, 0.020, M["wood_dark"], disp=0.4, subdiv=1, seed=i)
    for i in range(9):
        a, r = rng.uniform(0, TAU), rng.uniform(0.0, 0.055)
        lib.cone(math.cos(a) * r, math.sin(a) * r, 0.31, 0.31 + rng.uniform(0.10, 0.21) * (1 - r * 6), 0.028, M["fire"], seg=8)


def d_bench(M, rng):
    lib.box(-0.21, -0.065, 0.120, 0.21, 0.065, 0.150, M["marble"], bevel=0.008)
    for k in (-0.14, 0.14):
        lib.box(k - 0.030, -0.052, 0, k + 0.030, 0.052, 0.020, M["marble"], bevel=0.004)
        lib.box(k - 0.022, -0.040, 0.020, k + 0.022, 0.040, 0.105, M["marble"], bevel=0.008)
        lib.box(k - 0.030, -0.055, 0.105, k + 0.030, 0.055, 0.121, M["marble"], bevel=0.004)


def pot_body(M, m, s=1.0):
    turned(0, 0, [(0, 0.070 * s), (0.015, 0.072 * s), (0.10 * s, 0.100 * s), (0.155 * s, 0.112 * s), (0.158 * s, 0.124 * s), (0.180 * s, 0.126 * s), (0.182 * s, 0.108 * s), (0.165 * s, 0.100 * s)], m, 24)


def d_tub(M, rng):
    pot_body(M, M["terracotta"])
    for k in range(10):
        a = k * 2.4
        r = 0.065 * math.sqrt(k / 10)
        lib.blob(math.cos(a) * r, math.sin(a) * r, 0.205, 0.045, M["foliage" if k % 2 else "foliage_light"], disp=0.25, subdiv=2, seed=k)
    blooms(0, 0, 0.225, 0.095, 34, M, rng, ["red", "pink", "white", "yellow"], 0.024)


def d_topiary(M, rng):
    pot_body(M, M["terracotta"], 0.92)
    lib.cylinder(0, 0, 0.14, 0.36, 0.013, M["wood"], seg=8)
    for (z, r) in ((0.42, 0.105), (0.60, 0.062)):
        lib.blob(0, 0, z, r, M["foliage"], disp=0.07, subdiv=4, seed=int(z * 10))
        for i in range(60):
            t, h = rng.uniform(0, TAU), rng.uniform(-1, 1)
            c = math.sqrt(1 - h * h) * r
            lib.blob(math.cos(t) * c, math.sin(t) * c, z + h * r, 0.013, M["foliage_light"], disp=0.3, subdiv=1, seed=i)


def amphora(x, y, z, h, m, tilt=None):
    prof = [(0.0, 0.05), (0.10, 0.12), (0.32, 0.23), (0.55, 0.26), (0.72, 0.19), (0.82, 0.085), (0.93, 0.080), (0.96, 0.115), (1.0, 0.115)]
    turned(x, y, [(z + a * h, r * h) for (a, r) in prof], m, 18)
    for s in (-1, 1):
        pts = [(x + s * 0.075 * h, y, z + 0.93 * h), (x + s * 0.19 * h, y, z + 0.90 * h), (x + s * 0.20 * h, y, z + 0.72 * h)]
        for a, b in zip(pts, pts[1:]):
            bd.limb(a, b, 0.018 * h, m, 0.018 * h)


def d_amphorae(M, rng):
    amphora(-0.07, 0.02, 0, 0.34, M["terracotta"])
    amphora(0.075, -0.045, 0, 0.29, M["terracotta"])
    amphora(0.05, 0.085, 0, 0.23, M["terracotta"])
    lib.sphere(-0.02, 0.135, 0.045, 0.045, M["terracotta"], rz=0.045)


def pedestal(M, r=0.10, h=0.26, m="marble"):
    lib.box(-r * 1.15, -r * 1.15, 0, r * 1.15, r * 1.15, 0.035, M[m], bevel=0.006)
    lib.box(-r * 0.88, -r * 0.88, 0.035, r * 0.88, r * 0.88, h - 0.035, M[m], bevel=0.005)
    lib.box(-r * 0.70, r * 0.86, 0.065, r * 0.70, r * 0.905, h - 0.065, M["travertine"], bevel=0.003)
    lib.box(r * 0.86, -r * 0.70, 0.065, r * 0.905, r * 0.70, h - 0.065, M["travertine"], bevel=0.003)
    lib.box(-r * 1.08, -r * 1.08, h - 0.035, r * 1.08, r * 1.08, h, M[m], bevel=0.006)


def d_urn(M, rng):
    pedestal(M, 0.085, 0.19)
    turned(0, 0, [(0.19, 0.055), (0.205, 0.055), (0.215, 0.022), (0.235, 0.020), (0.255, 0.050), (0.30, 0.085), (0.36, 0.088), (0.40, 0.066), (0.415, 0.070), (0.435, 0.108), (0.445, 0.106), (0.43, 0.070)], M["marble"], 26)
    for s in (-1, 1):
        pts = [(s * 0.082, 0, 0.32), (s * 0.128, 0, 0.35), (s * 0.120, 0, 0.415), (s * 0.085, 0, 0.42)]
        for a, b in zip(pts, pts[1:]):
            bd.limb(a, b, 0.008, M["marble"], 0.008)


def cloth_sheet(x0, x1, z0, z1, y, m, amp=0.014, waves=2.2):
    n, k = 18, 10
    v = [(x0 + (x1 - x0) * i / n, y + amp * math.sin(i / n * waves * TAU + j * 0.35) * (1 - j / k * 0.7), z0 + (z1 - z0) * j / k) for j in range(k + 1) for i in range(n + 1)]
    f = [(j * (n + 1) + i, j * (n + 1) + i + 1, (j + 1) * (n + 1) + i + 1, (j + 1) * (n + 1) + i) for j in range(k) for i in range(n)]
    lib.mesh("cloth", v, f, m, smooth=True, recalc=False)


def d_banner(M, rng):
    turned(0, 0, [(0, 0.060), (0.03, 0.058), (0.045, 0.024), (0.05, 0.014)], M["stone"], 16)
    lib.cylinder(0, 0, 0.03, 0.88, 0.012, M["wood"], seg=10)
    bd.limb((-0.135, 0, 0.80), (0.135, 0, 0.80), 0.010, M["wood_dark"], 0.010)
    cloth_sheet(-0.115, 0.115, 0.36, 0.795, 0.016, M["canvas_red"])
    for z in (0.40, 0.745):
        lib.box(-0.114, 0.012, z, 0.114, 0.036, z + 0.018, M["gold"], bevel=0.003)
    for i in range(12):
        a = i * TAU / 12
        lib.sphere(math.cos(a) * 0.052, 0.036, 0.585 + math.sin(a) * 0.052, 0.012, M["gold"], seg=8, rings=6)
    for x in (-0.10, -0.05, 0.0, 0.05, 0.10):      # Fransen
        lib.cylinder(x, 0.016, 0.315, 0.365, 0.007, M["gold"], seg=6)
    # Adler
    lib.sphere(0, 0, 0.905, 0.026, M["gold"], rz=0.034)
    lib.sphere(0, 0.012, 0.945, 0.014, M["gold"])
    for s in (-1, 1):
        bd.limb((s * 0.015, 0, 0.91), (s * 0.078, 0, 0.975), 0.016, M["gold"], 0.005)
        bd.limb((s * 0.012, 0, 0.90), (s * 0.055, 0, 0.945), 0.014, M["gold"], 0.005)


def d_stall(M, rng):
    for (x, y) in ((-0.24, -0.15), (0.24, -0.15), (-0.24, 0.15), (0.24, 0.15)):
        lib.cylinder(x, y, 0, 0.56 if y > 0 else 0.66, 0.013, M["wood"], seg=8)
    lib.box(-0.25, -0.06, 0.19, 0.25, 0.19, 0.215, M["wood_light"], bevel=0.004)
    lib.box(-0.24, 0.165, 0.03, 0.24, 0.18, 0.19, M["wood"], bevel=0.004)
    n = 10
    for i in range(n):      # gestreiftes Dach
        x0, x1 = -0.29 + 0.58 * i / n, -0.29 + 0.58 * (i + 1) / n
        m = M["canvas_red" if i % 2 else "cloth_white"]
        rows = [(-0.20, 0.665), (-0.05, 0.625), (0.10, 0.580), (0.23, 0.535), (0.245, 0.480)]
        v = [(x, y, z + 0.012 * math.sin(x * 26)) for (y, z) in rows for x in (x0, x1)]
        lib.mesh("roof", v, [(k * 2, k * 2 + 1, k * 2 + 3, k * 2 + 2) for k in range(4)], m, smooth=True, recalc=False)
    fr = ["terracotta", "petal_yellow", "petal_red", "foliage_light"]
    for k in range(4):
        x = -0.18 + k * 0.12
        bd.basket(x, 0.06, M, None, 0.6) if False else lib.cylinder(x, 0.07, 0.215, 0.250, 0.040, M["straw"], seg=12, r_top=0.048)
        for i in range(12):
            a, r = i * 2.4, 0.034 * math.sqrt(i / 12)
            lib.sphere(x + math.cos(a) * r, 0.07 + math.sin(a) * r, 0.262 + 0.012 * (1 - i / 12), 0.0125, M[fr[k]], seg=8, rings=6)
    amphora(-0.17, 0.25, 0, 0.17, M["terracotta"])
    lib.box(0.10, 0.215, 0, 0.21, 0.30, 0.09, M["wood_light"], bevel=0.005)


def d_nymph(M, rng):
    pedestal(M, 0.095, 0.24)
    m = M["marble"]
    statue(0, 0, 0.24, m, 0.78, long=True, sleeves=False, hair="bun", sash="x", hands=((0.02, -0.085, 0.60), (0.07, 0.06, 0.30)))
    x, y, z = walkers.Rig(0, 0, (0, 1), 0.78, 0.24).p(0.0, -0.075, 0.60)
    turned(x, y, [(z - 0.03, 0.016), (z, 0.040), (z + 0.045, 0.044), (z + 0.075, 0.018), (z + 0.095, 0.025)], m, 18)


def d_hero(M, rng):
    pedestal(M, 0.100, 0.26)
    statue(0, 0, 0.26, M["marble"], 0.80, sleeves=False, hair="crest", cloak="x", hands=((0.05, -0.145, 0.46), (0.04, 0.10, 0.29)))
    # rechts = -x, wenn die Figur nach +y schaut
    a = walkers.Rig(0, 0, (0, 1), 0.80, 0.26)
    x, y, _ = a.p(0.055, -0.150, 0)
    bd.limb((x, y, 0.27), (x, y, 0.86), 0.0070, M["bronze"], 0.0070)
    lib.cone(x, y, 0.86, 0.93, 0.015, M["bronze"], seg=8)
    x, y, zz = a.p(0.085, 0.105, 0.24)
    lib.sphere(x, y, zz, 0.070, M["bronze"], rz=0.070, seg=22)


def d_lion(M, rng):
    m = M["marble"]
    lib.box(-0.21, -0.09, 0, 0.21, 0.09, 0.055, M["travertine"], bevel=0.006)
    lib.box(-0.195, -0.078, 0.055, 0.195, 0.078, 0.135, M["travertine"], bevel=0.006)
    z = 0.135
    lib.blob(-0.055, 0, z + 0.058, 0.060, m, rz=0.060, disp=0.03, subdiv=3)
    lib.sphere(-0.115, 0, z + 0.058, 0.062, m, rz=0.060)
    lib.sphere(0.005, 0, z + 0.066, 0.062, m, rz=0.066)
    lib.sphere(0.052, 0, z + 0.080, 0.058, m, rz=0.072)
    for i in range(46):      # Mähne
        a = i * 2.39996
        r = 0.066 * math.sqrt((i + 1) / 46)
        lib.sphere(0.078 - r * 0.45, math.cos(a) * r, z + 0.128 + math.sin(a) * r * 1.05, 0.019, m, seg=8, rings=6)
    lib.sphere(0.103, 0, z + 0.128, 0.040, m, rz=0.042)
    lib.sphere(0.140, 0, z + 0.115, 0.022, m, rz=0.020)
    for s in (-1, 1):
        lib.sphere(0.098, s * 0.036, z + 0.165, 0.012, m)
        bd.limb((0.045, s * 0.045, z + 0.030), (0.165, s * 0.040, z + 0.014), 0.020, m, 0.015)
        lib.sphere(0.172, s * 0.040, z + 0.014, 0.018, m, rz=0.013)
        lib.sphere(-0.100, s * 0.052, z + 0.040, 0.044, m, rz=0.042)
        bd.limb((-0.105, s * 0.066, z + 0.016), (-0.030, s * 0.066, z + 0.013), 0.016, m, 0.013)
    pts = [(-0.175, 0.0, z + 0.050), (-0.185, 0.050, z + 0.022), (-0.140, 0.078, z + 0.014), (-0.075, 0.080, z + 0.014)]
    for a, b in zip(pts, pts[1:]):
        bd.limb(a, b, 0.009, m, 0.009)
    lib.sphere(-0.066, 0.080, z + 0.016, 0.014, m)


def d_herm(M, rng):
    m = M["marble"]
    lib.box(-0.062, -0.055, 0, 0.062, 0.055, 0.035, M["travertine"], bevel=0.005)
    v = [(sx * w, sy * w * 0.85, z) for (z, w) in ((0.035, 0.036), (0.40, 0.050)) for (sx, sy) in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    lib.mesh("shaft", v, [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], m)
    lib.box(-0.068, -0.020, 0.335, 0.068, 0.020, 0.362, m, bevel=0.004)
    lib.sphere(0, 0, 0.405, 0.044, m, rz=0.026)
    lib.sphere(0, 0.004, 0.460, 0.035, m, rz=0.044)
    for i in range(34):
        a, h = i * 2.39996, 1 - 1.1 * i / 34
        c = math.sqrt(max(0, 1 - h * h))
        if math.sin(a) * c > 0.45 and h < 0.55:
            continue
        lib.sphere(math.cos(a) * c * 0.037, math.sin(a) * c * 0.038, 0.466 + h * 0.040, 0.010, m, seg=7, rings=5)
    for i in range(9):
        lib.sphere((i % 3 - 1) * 0.014, 0.032 - 0.004 * (i // 3), 0.440 - (i // 3) * 0.013, 0.010, m, seg=7, rings=5)
    lib.sphere(0, 0.040, 0.458, 0.006, m, rz=0.010)


def d_sundial(M, rng):
    pedestal(M, 0.075, 0.05, "travertine")
    lib.column(0, 0, 0.05, 0.25, 0.034, M["marble"])
    # Hohlkugel mit Schattenstab (Skaphe)
    lib.box(-0.088, -0.066, 0.30, 0.088, 0.066, 0.325, M["marble"], bevel=0.005)
    n, k = 20, 8
    rows = []
    for j in range(k + 1):
        t = j / k * math.pi / 2
        rows.append([(math.cos(i * math.pi / n) * math.sin(t) * 0.080, 0.062 - 0.0 - math.sin(i * math.pi / n) * 0.0 - math.cos(t) * 0.085, 0.325 + 0.105 - math.sin(i * math.pi / n) * math.sin(t) * 0.080) for i in range(n + 1)])
    v = [q for r in rows for q in r]
    lib.box(-0.088, -0.066, 0.325, 0.088, -0.020, 0.430, M["marble"], bevel=0.006)
    for s in (-1, 1):
        lib.box(*sorted((s * 0.088, s * 0.066)), 0, 0, 0, 0, M["marble"]) if False else lib.box(min(s * 0.088, s * 0.064), -0.066, 0.325, max(s * 0.088, s * 0.064), 0.050, 0.430, M["marble"], bevel=0.006)
    for i in range(7):
        a = math.pi * (i + 0.5) / 7
        bd.limb((0, -0.018, 0.428), (math.cos(a) * 0.060, -0.017, 0.428 - math.sin(a) * 0.085), 0.0022, M["black" if "black" in M else "bronze"], 0.0022)
    bd.limb((0, -0.020, 0.420), (0, 0.055, 0.402), 0.004, M["bronze"], 0.003)


def d_trophy(M, rng):
    lib.blob(0, 0, 0.02, 0.085, M["rock"], rz=0.045, disp=0.3, subdiv=3)
    lib.cylinder(0, 0, 0, 0.66, 0.016, M["wood"], seg=9)
    bd.limb((-0.12, 0, 0.47), (0.12, 0, 0.47), 0.012, M["wood"], 0.012)
    turned(0, 0, [(0.27, 0.050), (0.32, 0.054), (0.36, 0.047), (0.42, 0.062), (0.48, 0.066), (0.505, 0.048), (0.51, 0.025)], M["bronze"], 20)
    for k in range(9):
        a = k * TAU / 9
        bd.limb((math.cos(a) * 0.050, math.sin(a) * 0.050, 0.275), (math.cos(a) * 0.062, math.sin(a) * 0.062, 0.195), 0.011, M["canvas_red"], 0.011)
    lib.sphere(0, 0, 0.60, 0.040, M["bronze"], rz=0.044)
    for i in range(9):
        a = 0.5 + i * 0.27
        bd.limb((0, math.cos(a) * 0.040, 0.60 + math.sin(a) * 0.044), (0, math.cos(a) * 0.068, 0.60 + math.sin(a) * 0.076), 0.010, M["canvas_red"], 0.006)
    for (x, y, m) in ((-0.105, 0.045, "canvas_red"), (0.105, 0.045, "cloth_blue")):
        n = 26
        v = [(x, y + 0.028, 0.33)] + [(x + math.cos(i * TAU / n) * 0.075, y, 0.33 + math.sin(i * TAU / n) * 0.095) for i in range(n)]
        lib.mesh("shield", v, [(0, 1 + i, 1 + (i + 1) % n) for i in range(n)], M[m], smooth=True)
        for i in range(n):
            a, b = i * TAU / n, (i + 1) * TAU / n
            bd.limb((x + math.cos(a) * 0.075, y, 0.33 + math.sin(a) * 0.095), (x + math.cos(b) * 0.075, y, 0.33 + math.sin(b) * 0.095), 0.006, M["gold"], 0.006)
        lib.sphere(x, y + 0.028, 0.33, 0.014, M["gold"])
    for s in (-1, 1):
        bd.limb((s * 0.02, 0.03, 0.02), (s * 0.15, -0.03, 0.62), 0.006, M["wood_light"], 0.006)
        lib.cone(s * 0.155, -0.032, 0.61, 0.69, 0.014, M["iron" if "iron" in M else "bronze"], seg=7)


def d_lily(M, rng):
    for k in range(8):
        a, r = k * 2.4 + 0.4, 0.20 * math.sqrt((k + 0.4) / 8)
        x, y, q = math.cos(a) * r, math.sin(a) * r, rng.uniform(0.042, 0.066)
        n = 18
        cut = rng.uniform(0, TAU)
        v = [(x, y, 0.004)] + [(x + math.cos(cut + 0.22 + i * (TAU - 0.44) / n) * q, y + math.sin(cut + 0.22 + i * (TAU - 0.44) / n) * q, 0.007) for i in range(n + 1)]
        lib.mesh("pad", v, [(0, 1 + i, 2 + i) for i in range(n)], M["foliage_light" if k % 3 else "foliage"], recalc=False)
        if k % 3 == 0:
            lib.rosette(x, y, 0.036, M["petal_white" if k % 2 else "petal_pink"], rng, 14)
            lib.sphere(x, y, 0.022, 0.010, M["petal_yellow"], seg=8, rings=6)


def tree_pit(M):
    """Baumscheibe mit niedrigem Steinkranz; so schmal, dass sie an den Straßenrand passt"""
    lib.cylinder(0, 0, 0, 0.010, 0.105, M["soil_dark"], seg=20)
    for k in range(12):
        a = k * TAU / 12
        lib.blob(math.cos(a) * 0.11, math.sin(a) * 0.11, 0.010, 0.022, M["travertine"], rz=0.018, disp=0.2, subdiv=1, seed=k)


def d_tree_cypress(M, rng):
    import nature
    tree_pit(M)
    nature.cypress(rng, M, 0, 0, 1.18, 0.095)


def d_tree_pine(M, rng):
    import nature
    tree_pit(M)
    nature.umbrella_pine(rng, M, 0, 0, 0.74)


def d_tree_plane(M, rng):
    """Platane mit hohem Stamm und runder Krone"""
    import nature
    tree_pit(M)
    bd.limb((0, 0, 0), (0.01, 0, 0.50), 0.038, M["bark"], 0.028)
    nature.branches(rng, 0, 0, 0.44, 0.66, 0.018, 0.17, M, 6)
    nature.canopy(rng, 0, 0, 0.78, 0.29, 0.28, M, 30, ("foliage_light", "foliage", "foliage_light"), (0.065, 0.10))


def d_tree_blossom(M, rng):
    import nature
    tree_pit(M)
    nature.blossom_tree(rng, M, 0, 0, 0.82, "petal_pink")
    for (x, y, z) in ((0.02, 0.02, 0.76), (0.15, -0.13, 0.62), (-0.14, 0.13, 0.63)):      # Lücken der Krone füllen
        lib.blob(x, y, z, 0.09, M["foliage_light"], rz=0.07, disp=0.2, subdiv=2)
        lib.scatter_leaves(x, y, z, 0.12, 0.12, 0.10, 0.022, M["petal_pink"], 0.9, 0.55, seed=int(z * 100))


def d_oleander(M, rng):
    for i in range(5):
        a, r = i * TAU / 5, rng.uniform(0.07, 0.10)
        x, y = math.cos(a) * 0.07, math.sin(a) * 0.07
        lib.blob(x, y, 0.13 + 0.05 * (i % 2), r, M["foliage"], rz=0.13, disp=0.3, subdiv=2, seed=i)
        lib.scatter_leaves(x, y, 0.15 + 0.05 * (i % 2), r, r, 0.13, 0.020, M["petal_pink" if i % 2 else "petal_red"], 0.9, 0.22, seed=i * 13)


def d_birdbath(M, rng):
    turned(0, 0, [(0, 0.075), (0.02, 0.075), (0.03, 0.045), (0.07, 0.026), (0.20, 0.022), (0.23, 0.040), (0.25, 0.11), (0.275, 0.135), (0.285, 0.130), (0.265, 0.100), (0.262, 0.001)], M["marble"], 26)
    lib.cylinder(0, 0, 0.262, 0.276, 0.115, M["water"], seg=26)
    for (x, y, s) in ((0.10, 0.07, 1), (-0.02, -0.125, -1)):      # Tauben auf dem Rand
        lib.blob(x, y, 0.315, 0.030, M["marble"], rz=0.022, disp=0.05, subdiv=2)
        lib.sphere(x + 0.022 * s, y, 0.345, 0.014, M["marble"], seg=8, rings=6)
        lib.cone(x - 0.040 * s, y, 0.300, 0.325, 0.014, M["stone"], seg=6)


def d_obelisk(M, rng):
    import monuments
    monuments.obelisk_shaft(0, 0, 0, 0.86, 0.058, M)


def d_milestone(M, rng):
    """Meilenstein mit Inschrift"""
    lib.box(-0.075, -0.075, 0, 0.075, 0.075, 0.07, M["travertine"], bevel=0.010)
    lib.cylinder(0, 0, 0.07, 0.40, 0.052, M["travertine"], seg=20, r_top=0.047)
    lib.blob(0, 0, 0.40, 0.047, M["travertine"], rz=0.020, disp=0.05, subdiv=2)
    for r in range(4):
        z = 0.34 - r * 0.045
        for k in range(5 - r % 2):
            a = math.pi / 2 + (k - 2) * 0.26
            lib.box(math.cos(a) * 0.050 - 0.004, math.sin(a) * 0.050 - 0.002, z, math.cos(a) * 0.050 + 0.004, math.sin(a) * 0.050 + 0.003, z + 0.024, M["stone_dark"], bevel=0)


def d_lararium(M, rng):
    """Schrein der Hausgötter: Nische mit Giebel, davor ein Opferlicht"""
    lib.box(-0.12, -0.08, 0, 0.12, 0.08, 0.05, M["stone"], bevel=0.006)
    lib.box(-0.10, -0.06, 0.05, 0.10, 0.06, 0.24, M["plaster_red"], bevel=0.004)
    lib.box(-0.12, -0.08, 0.24, 0.12, 0.09, 0.265, M["marble"], bevel=0.004)
    lib.box(-0.10, -0.07, 0.265, 0.10, -0.045, 0.47, M["plaster_ochre"], bevel=0.003)
    for s in (-1, 1):
        lib.box(s * 0.095 - 0.010, -0.06, 0.265, s * 0.095 + 0.010, 0.05, 0.47, M["plaster_ochre"], bevel=0.003)
        lib.cylinder(s * 0.095, 0.062, 0.265, 0.46, 0.012, M["marble"], seg=10)
        statue(s * 0.038, 0.0, 0.265, M["bronze"], 0.26, sleeves=False, hands=((0.05, -0.10, 0.42), None))
    v = [(x, y, z) for y in (-0.08, 0.085) for (x, z) in ((-0.125, 0.47), (0.125, 0.47), (0, 0.57))]
    lib.mesh("gable", v, [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], M["marble"])
    for k in range(4):
        a = k * TAU / 4
        lib.cone(math.cos(a) * 0.012, 0.055 + math.sin(a) * 0.012, 0.268, 0.33 + 0.02 * (k % 2), 0.014, M["fire"], seg=7)


def d_cart(M, rng):
    """Handkarren mit Heu und Krügen"""
    lib.box(-0.16, -0.09, 0.115, 0.13, 0.09, 0.135, M["wood_light"], bevel=0.004)
    for y in (-0.095, 0.085):
        lib.box(-0.16, y, 0.13, 0.13, y + 0.012, 0.19, M["wood"], bevel=0.003)
        bd.limb((0.12, y + 0.006, 0.125), (0.29, y + 0.006, 0.10), 0.010, M["wood"], 0.009)
        n = 18
        cy = y + (0.025 if y > 0 else -0.012)
        for i in range(n):      # Speichenrad
            a, b = i * TAU / n, (i + 1) * TAU / n
            bd.limb((-0.03 + math.cos(a) * 0.095, cy, 0.10 + math.sin(a) * 0.095), (-0.03 + math.cos(b) * 0.095, cy, 0.10 + math.sin(b) * 0.095), 0.011, M["wood_dark"], 0.011)
            if i % 3 == 0:
                bd.limb((-0.03, cy, 0.10), (-0.03 + math.cos(a) * 0.09, cy, 0.10 + math.sin(a) * 0.09), 0.007, M["wood"], 0.007)
    bd.limb((0.24, 0.0, 0.0), (0.22, 0.0, 0.11), 0.009, M["wood"], 0.009)
    for i in range(7):
        lib.blob(-0.10 + 0.05 * (i % 4), -0.03 + 0.06 * (i % 2), 0.17 + 0.012 * i, 0.055, M["straw"], disp=0.4, subdiv=2, seed=i)
    turned(0.08, 0.02, [(0.135, 0.018), (0.17, 0.036), (0.21, 0.030), (0.235, 0.014), (0.25, 0.020)], M["terracotta"], 14)


def d_rocks(M, rng):
    """Bemooste Findlinge mit Gras"""
    import nature
    for (x, y, r, h) in ((0.0, -0.02, 0.13, 0.15), (0.13, 0.05, 0.075, 0.08), (-0.12, 0.07, 0.065, 0.06), (0.05, 0.13, 0.045, 0.04)):
        nature.boulder(rng, x, y, 0.02, r, M["rock"], h, 12, int(r * 100))
    for i in range(7):
        a = i * 2.4
        x, y = math.cos(a) * 0.13, math.sin(a) * 0.13
        lib.stalks(x - 0.04, y - 0.04, x + 0.04, y + 0.04, 20, rng.uniform(0.05, 0.10), M["leaf_grass"], rng, width=0.010)
    for (x, y, z) in ((-0.03, -0.04, 0.15), (0.12, 0.05, 0.095)):
        lib.blob(x, y, z, 0.045, M["foliage_light"], rz=0.018, disp=0.4, subdiv=2, seed=3)


def d_rosearch(M, rng):
    """Rosenbogen über einem Gartenweg"""
    n = 13
    for y in (-0.055, 0.055):
        pts = [(-0.17, y, 0.0), (-0.17, y, 0.40)] + [(-math.cos(math.pi * i / n) * 0.17, y, 0.42 + math.sin(math.pi * i / n) * 0.17) for i in range(1, n)] + [(0.17, y, 0.40), (0.17, y, 0.0)]
        for p, q in zip(pts, pts[1:]):
            bd.limb(p, q, 0.008, M["wood"], 0.008)
    for i in range(24):
        t = i / 23
        if t < 0.30 or t > 0.70:
            x, z = (-0.17, t / 0.30 * 0.40) if t < 0.5 else (0.17, (1 - t) / 0.30 * 0.40)
        else:
            a = math.pi * (t - 0.30) / 0.40
            x, z = -math.cos(a) * 0.17, 0.42 + math.sin(a) * 0.17
        for y in (-0.05, 0.05):
            lib.blob(x, y, z + 0.02, 0.040, M["foliage"], disp=0.35, subdiv=2, seed=i)
            lib.scatter_leaves(x, y, z + 0.02, 0.046, 0.046, 0.046, 0.017, M["petal_red" if i % 3 else "petal_white"], 0.9, 0.35, seed=i * 5)


PROPS = {"lantern": d_lantern, "torch": d_torch, "brazier": d_brazier, "bench": d_bench, "tub": d_tub, "topiary": d_topiary, "amphorae": d_amphorae, "urn": d_urn, "banner": d_banner, "stall": d_stall,
         "nymph": d_nymph, "hero": d_hero, "lion": d_lion, "herm": d_herm, "sundial": d_sundial, "trophy": d_trophy, "lily": d_lily,
         "tree_cypress": d_tree_cypress, "tree_pine": d_tree_pine, "tree_plane": d_tree_plane, "tree_blossom": d_tree_blossom, "oleander": d_oleander, "rosearch": d_rosearch,
         "birdbath": d_birdbath, "obelisk": d_obelisk, "milestone": d_milestone, "lararium": d_lararium, "cart": d_cart, "rocks": d_rocks}


# ================================================================ Brunnen
def jet(x, y, z, h, M, spread=0.0, n=10, rng=None):
    """Wasserstrahl, der nach oben schießt und in Bögen herabfällt."""
    m = M["petal_white"]
    lib.cylinder(x, y, z, z + h, 0.012, M["water"], seg=8, r_top=0.006)
    for i in range(n):
        a = i * TAU / n
        pts = []
        for k in range(8):
            t = k / 7
            pts.append((x + math.cos(a) * spread * t, y + math.sin(a) * spread * t, z + h * (1 + 0.10 * math.sin(math.pi * min(1, t * 2)) - 1.0 * t * t)))
        for p, q in zip(pts, pts[1:]):
            bd.limb(p, q, 0.0055, M["spray"], 0.0045)


def round_basin(cx, cy, r, h, M, seg=64):
    turned(cx, cy, [(0, r), (0.03, r), (0.04, r * 0.965), (h - 0.04, r * 0.965), (h - 0.035, r * 1.015), (h, r * 1.015), (h + 0.002, r * 0.90), (h - 0.05, r * 0.89), (h - 0.05, 0.001)], M["marble"], seg)
    lib.cylinder(cx, cy, h - 0.06, h - 0.028, r * 0.895, M["water"], seg=seg)


def bowl(cx, cy, z, r, M):
    turned(cx, cy, [(z, 0.035), (z + 0.03, r * 0.45), (z + 0.065, r * 0.88), (z + 0.085, r), (z + 0.098, r), (z + 0.092, r * 0.88), (z + 0.075, r * 0.80), (z + 0.075, 0.001)], M["marble"], 40)
    lib.cylinder(cx, cy, z + 0.070, z + 0.088, r * 0.86, M["water"], seg=36)
    n = 14
    for i in range(n):      # Überlauf
        a = i * TAU / n
        bd.limb((cx + math.cos(a) * r, cy + math.sin(a) * r, z + 0.092), (cx + math.cos(a) * (r + 0.03), cy + math.sin(a) * (r + 0.03), z - 0.02), 0.006, M["spray"], 0.005)


def fountain_small(rng, M):
    lib.cylinder(0.5, 0.5, 0, 0.012, 0.46, M["travertine"], seg=48)
    round_basin(0.5, 0.5, 0.36, 0.15, M, 48)
    turned(0.5, 0.5, [(0.10, 0.060), (0.13, 0.050), (0.16, 0.030), (0.26, 0.026), (0.30, 0.036)], M["marble"], 18)
    bowl(0.5, 0.5, 0.30, 0.17, M)
    jet(0.5, 0.5, 0.38, 0.17, M, 0.09, 8)


def fountain_large(rng, M):
    lib.cylinder(1, 1, 0, 0.014, 0.97, M["travertine"], seg=64)
    lib.cylinder(1, 1, 0, 0.05, 0.86, M["travertine"], seg=64)
    round_basin(1, 1, 0.76, 0.21, M, 72)
    for k in range(8):      # wasserspeiende Löwenköpfe am Rand
        a = k * TAU / 8 + TAU / 16
        x, y = 1 + math.cos(a) * 0.70, 1 + math.sin(a) * 0.70
        lib.box(x - 0.045, y - 0.045, 0.19, x + 0.045, y + 0.045, 0.25, M["marble"], bevel=0.006)
        lib.sphere(x, y, 0.285, 0.040, M["bronze"])
        pts = [(1 + math.cos(a) * (0.67 - 0.32 * t), 1 + math.sin(a) * (0.67 - 0.32 * t), 0.29 + 0.20 * math.sin(math.pi * t) * (1 - 0.2 * t) - 0.10 * t) for t in [i / 8 for i in range(9)]]
        for p, q in zip(pts, pts[1:]):
            bd.limb(p, q, 0.0075, M["spray"], 0.0065)
    turned(1, 1, [(0.12, 0.14), (0.20, 0.13), (0.23, 0.08), (0.42, 0.065), (0.47, 0.085)], M["marble"], 28)
    bowl(1, 1, 0.47, 0.38, M)
    turned(1, 1, [(0.54, 0.060), (0.60, 0.045), (0.74, 0.036), (0.78, 0.050)], M["marble"], 22)
    bowl(1, 1, 0.78, 0.21, M)
    jet(1, 1, 0.86, 0.34, M, 0.15, 12)


def fountain_grand(rng, M):
    lib.ground_plane(0.02, 0.02, 2.98, 2.98, M["travertine"], z=0.010)
    lib.cylinder(1.5, 1.5, 0, 0.06, 1.42, M["travertine"], seg=80)
    lib.cylinder(1.5, 1.5, 0, 0.11, 1.32, M["marble"], seg=80)
    round_basin(1.5, 1.5, 1.20, 0.32, M, 96)
    # Felseninsel
    for i in range(34):
        a, r = i * 2.39996, 0.46 * math.sqrt((i + 0.5) / 34)
        lib.blob(1.5 + math.cos(a) * r, 1.5 + math.sin(a) * r, 0.24 + 0.24 * (1 - r / 0.46), 0.13, M["rock"], rz=0.15, disp=0.32, subdiv=3, seed=i)
    lib.box(1.38, 1.38, 0.44, 1.62, 1.62, 0.62, M["marble"], bevel=0.01)
    statue(1.5, 1.5, 0.60, M["marble"], 1.55, sleeves=False, hair="curly", beard=True, cloak="x", hands=((0.06, -0.135, 0.46), (0.10, 0.09, 0.33)))
    # Dreizack
    bd.limb((1.29, 1.60, 0.55), (1.29, 1.60, 1.62), 0.013, M["gold"], 0.013)
    bd.limb((1.20, 1.60, 1.56), (1.38, 1.60, 1.56), 0.011, M["gold"], 0.011)
    for k in (-0.07, 0, 0.07):
        bd.limb((1.29 + k * 1.2, 1.60, 1.56), (1.29 + k * 1.2, 1.60, 1.72 + (0.04 if k == 0 else 0)), 0.010, M["gold"], 0.004)
    # vier Rosse, die aus dem Wasser steigen
    for (x, y) in ((1.02, 1.30), (1.02, 1.80), (1.72, 0.94), (1.80, 1.98)):
        bd.horse(x, y, 0.12, M["marble"], s=0.95)
        for i in range(8):
            a = i * TAU / 8
            lib.blob(x + math.cos(a) * 0.17, y + math.sin(a) * 0.10, 0.285, 0.035, M["spray"], rz=0.022, disp=0.35, subdiv=2, seed=i)
    for k in range(12):
        a = k * TAU / 12 + 0.13
        pts = [(1.5 + math.cos(a) * (1.08 - 0.42 * t), 1.5 + math.sin(a) * (1.08 - 0.42 * t), 0.30 + 0.42 * math.sin(math.pi * t)) for t in [i / 10 for i in range(11)]]
        for p, q in zip(pts, pts[1:]):
            bd.limb(p, q, 0.009, M["spray"], 0.008)
    for k in range(8):
        a = k * TAU / 8 + TAU / 16
        x, y = 1.5 + math.cos(a) * 1.29, 1.5 + math.sin(a) * 1.29
        lib.box(x - 0.055, y - 0.055, 0.10, x + 0.055, y + 0.055, 0.36, M["marble"], bevel=0.008)
        turned(x, y, [(0.36, 0.05), (0.38, 0.022), (0.41, 0.055), (0.46, 0.068), (0.47, 0.060)], M["marble"], 18)
        lib.blob(x, y, 0.475, 0.055, M["foliage"], disp=0.2, subdiv=2, seed=k)
        blooms(x, y, 0.505, 0.055, 14, M, rng, ["red", "white"], 0.020)


FOUNTAINS = {"fountain_small": (fountain_small, 1), "fountain_large": (fountain_large, 2), "fountain_grand": (fountain_grand, 3)}


# ================================================================ Rendern
def split(out_dir, manifest, key, footprint, **kw):
    """Bild ohne Schatten und Schatten allein; der Schatten liegt im Spiel flach unter allen Objekten."""
    anchor, sz = lib.render(out_dir + key + ".webp", footprint, shadow=False, **kw)
    manifest.add(key, key + ".webp", anchor, sz, list(footprint))
    if lib.RELIEF:
        return
    for ob in bpy.data.collections[lib.ASSET_COLLECTION].objects:
        ob.visible_camera = False
    anchor, sz = lib.render(out_dir + key + "_s.webp", footprint, catcher_pad=0.9, shade=0.5, **kw)
    manifest.add(key + "_s", key + "_s.webp", anchor, sz, list(footprint))


def render_all(out_dir, manifest, only=None):
    if lib.LIGHTS:
        return
    lib.set_variant(0)
    M = dict(lib.M())
    M["spray"] = lib.mat("spray", (0.90, 0.95, 0.97), rough=0.15, noise=0.05, scale=30, spec=0.6)
    lib.set_resolution(4)
    for kind in KINDS:
        for mask in range(16):
            key = "%s_%d" % (kind, mask)
            if only and not key.startswith(only):
                continue
            lib.clear()
            piece(kind, mask, M)
            split(out_dir, manifest, key, (1, 1))
        for run in (5, 10):
            key = "%s_gate_%d" % (kind, run)
            if only and not key.startswith(only):
                continue
            lib.clear()
            GATES[kind](ww.placer((1, 0) if run == 5 else (0, 1)), M, random.Random(3))
            split(out_dir, manifest, key, (1, 1))
    for run in (5, 10):
        key = "archway_gate_%d" % run
        if only and not key.startswith(only):
            continue
        lib.clear()
        archway(ww.placer((1, 0) if run == 5 else (0, 1)), M, random.Random(3))
        split(out_dir, manifest, key, (1, 1))
    lib.set_resolution(5)
    for name, fn in PROPS.items():
        for turn in range(4):
            key = "deco_" + name + ("" if turn == 0 else "_r%d" % turn)
            if only and not key.startswith(only):
                continue
            lib.clear()
            fn(M, random.Random(11))
            if turn:
                bpy.context.view_layer.update()
                lib.rotate_all(90 * turn, 0, 0)
            split(out_dir, manifest, key, (0, 0))
    lib.set_resolution(4)
    for key, (fn, size) in FOUNTAINS.items():
        if only and not key.startswith(only):
            continue
        lib.clear()
        fn(random.Random(5), M)
        lib.render_turned(out_dir, manifest, key, size)
