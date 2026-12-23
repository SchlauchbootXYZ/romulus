"""Schiffe und Boote mit Bewegung: Kornfrachter, Liburne, Fischerboot, Segelboot, Ruderboot und Lastkahn.
Sie benutzen dieselben Figuren und Werkstoffe wie walkers.py."""
import math

import numpy as np

import lib
from walkers import FRAMES, Rig, TAU, person, render_sheet


def hull(R, L, W, H, m, M, stripes=(), sheer=0.6, draft=0.10, stern=0.25, blunt=2.6):
    """Rumpf aus Querschnitten; gibt (halbe Breite, Bordhöhe) als Funktionen zurück."""
    st = np.linspace(-1, 1, 19)

    def half(a):
        return W * max(0.0, 1 - abs(a) ** blunt) ** 0.6 + 0.004

    def top(a):
        return H * (1 + sheer * abs(a) ** 2.4 + (stern * abs(a) ** 2 if a < 0 else 0))
    rings = []
    for a in st:
        h, zt = half(a), top(a)
        left = [(a * L * (0.88 + 0.12 * max(0.0, z + draft) / (H + draft)), k * h, z) for (k, z) in [(1.0, zt), (1.03, zt * 0.6), (0.92, 0.02), (0.60, -draft * 0.7), (0.0, -draft)]]
        rings.append(left + [(f, -r, z) for (f, r, z) in left[-2::-1]])
    R.loft(rings, M[m])
    for (k, col, rad) in [(1.0, "wood_light", 0.011)] + list(stripes):
        for s in (-1, 1):
            R.tube([(a * L, s * half(a) * 1.03, top(a) * k + 0.003) for a in st], rad, M[col], seg=7)
    return st, half, top


def deck(R, st, L, half, top, M, drop=0.035, m="wood_light"):
    dk = [(a * L * 0.96, half(a) * 0.93, top(a) - drop) for a in st] + [(a * L * 0.96, -half(a) * 0.93, top(a) - drop) for a in st[::-1]]
    lib.mesh("deck", [R.p(*v) for v in dk], [tuple(range(len(dk)))], M[m], recalc=False)


def sail(R, f, z_top, w, h, t, M, colors=("sail", "canvas_red"), stripes=3, puff=0.13):
    """Geblähtes Rahsegel mit Streifen, Mast und Rah"""
    R.tube([(f - 0.035, 0, 0.05), (f - 0.035, 0, z_top + 0.12)], [0.022, 0.012], M["wood_dark"], seg=10)
    R.tube([(f - 0.015, -w * 0.53, z_top + 0.01), (f - 0.015, w * 0.53, z_top + 0.01)], 0.013, M["wood_dark"], seg=8)
    n, m = 14, 9
    p = puff + 0.015 * math.sin(t)
    v, fc = [], []
    for j in range(m + 1):
        for i in range(n + 1):
            u, q = i / n, j / m
            b = math.sin(math.pi * u) ** 0.7 * math.sin(math.pi * min(1, 0.12 + q * 0.82))
            v.append(R.p(f + p * b, (u - 0.5) * w * (1 - 0.12 * q), z_top - q * h))
    for j in range(m):
        for i in range(n):
            a = j * (n + 1) + i
            fc.append((a, a + 1, a + n + 2, a + n + 1))
    for part, mat in enumerate(colors):
        sel = [c for k, c in enumerate(fc) if (((k % n) // 2 % stripes == 1) if stripes else False) == bool(part)]
        if sel:
            lib.mesh("sail", v, sel, M[mat], smooth=True, recalc=False)
    for s in (-1, 1):
        R.tube([(f, s * w * 0.44, z_top - h + 0.01), (f - 0.26, s * w * 0.24, 0.16)], 0.003, M["canvas"], seg=5)


def stays(R, f, z, ends, M):
    for (g, r, zz) in ends:
        R.tube([(f, 0, z), (g, r, zz)], 0.0032, M["canvas"], seg=5)


def corbita(M, phase, facing=(1, 0)):
    """Kornfrachter der Alexandria-Fahrt: zwei Masten, hohes Heck mit Hütte und Schwanenhals"""
    t = phase * TAU
    R = Rig(facing=facing, z=0.010 * math.sin(t))
    L, W = 1.10, 0.31
    st, half, top = hull(R, L, W, 0.17, "hull", M, [(0.62, "cloth_blue", 0.012), (0.40, "wood_light", 0.007)], 0.85, 0.12, 0.45)
    deck(R, st, L, half, top, M)
    sail(R, 0.12, 1.28, 1.08, 0.74, t, M, ("sail", "cloth_blue"), 4, 0.17)
    sail(R, 0.80, 0.80, 0.52, 0.36, t + 1, M, ("sail", "canvas_red"), 3, 0.09)
    stays(R, 0.085, 1.36, [(0.90, 0.0, 0.30), (-0.80, 0.12, 0.34), (-0.80, -0.12, 0.34), (0.05, 0.29, 0.17), (0.05, -0.29, 0.17), (-0.25, 0.28, 0.17), (-0.25, -0.28, 0.17)], M)
    # Deckshaus mit Ziegeldach, Galerie, Heckzier, Seitenruder
    R.slab(-0.84, -0.17, 0.14, -0.42, 0.17, 0.36, M["wood"])
    R.slab(-0.87, -0.19, 0.36, -0.39, 0.19, 0.385, M["canvas_red"])
    for s in (-1, 1):
        for f in (-0.74, -0.62, -0.50):
            R.slab(f - 0.025, s * 0.172 - 0.004, 0.24, f + 0.025, s * 0.172 + 0.004, 0.31, M["wood_dark"])
        R.tube([(-0.70, s * 0.27, 0.42), (-0.94, s * 0.33, -0.04)], [0.011, 0.032], M["wood_light"], flat=0.4)
        for k in range(6):
            f = -0.98 + k * 0.10
            R.tube([(f, s * half(f / L) * 0.95, top(f / L)), (f, s * half(f / L) * 0.95, top(f / L) + 0.075)], 0.005, M["wood_light"], seg=6)
        R.tube([(-0.98 + k * 0.10, s * half((-0.98 + k * 0.10) / L) * 0.95, top((-0.98 + k * 0.10) / L) + 0.075) for k in range(6)], 0.007, M["gold"], seg=6)
    R.tube([(-1.04, 0, 0.42), (-1.17, 0, 0.56), (-1.17, 0, 0.72), (-1.08, 0, 0.77), (-1.02, 0, 0.71)], [0.030, 0.025, 0.020, 0.018, 0.012], M["gold"])
    R.tube([(1.02, 0, 0.33), (1.14, 0, 0.42), (1.13, 0, 0.50)], [0.026, 0.020, 0.012], M["gold"])
    # Ladung: Kornsäcke unter Netz, Amphoren
    for k in range(9):
        R.ball(-0.24 + (k % 3) * 0.11, -0.11 + (k // 3) * 0.11, 0.155, 0.068, M["canvas"], rz=0.05)
    for k in range(4):
        R.ball(-0.18 + (k % 2) * 0.11, -0.055 + (k // 2) * 0.11, 0.215, 0.064, M["canvas"], rz=0.05)
    for k in range(10):
        R.pot(0.32 + (k % 5) * 0.085, -0.055 + (k // 5) * 0.11, 0.125, 0.16, M["terracotta" if k % 3 else "oiljar"])
    person(M, 0.0, "canvas_red", rig=R.sub(-0.64, 0, 0.385, 0.8), hands=((0.09, -0.08, 0.36), (0.09, 0.08, 0.36)), feet=((0, -0.03), (0, 0.03)), beard=True, cloak="ochre")
    person(M, 0.0, "cloth_blue", rig=R.sub(0.92, 0, 0.22, 0.8), hands=((0.10, -0.06, 0.44), None), feet=((0.03, -0.03), (-0.02, 0.03)))
    person(M, 0.0, "ochre", rig=R.sub(-0.02, -0.21, 0.14, 0.8), hands=((0.09, -0.04, 0.38), (0.09, 0.05, 0.46)), feet=((0.03, -0.03), (-0.02, 0.03)), hair="curly")


def liburna(M, phase, facing=(1, 0)):
    """Schnelle Galeere der Flotte: Rammsporn, Schilde, zwei Reihen schlagender Riemen"""
    t = phase * TAU
    R = Rig(facing=facing, z=0.006 * math.sin(t))
    L, W = 1.22, 0.175
    st, half, top = hull(R, L, W, 0.13, "hull", M, [(0.55, "canvas_red", 0.013)], 0.75, 0.08, 0.7, 3.4)
    deck(R, st, L, half, top, M, 0.02)
    R.tube([(1.02, 0, 0.015), (1.36, 0, 0.0)], [0.040, 0.012], M["gold"], seg=10)
    for s in (-1, 1):      # aufgemaltes Auge am Bug, Auslegerkasten, Schilde
        R.ball(1.02, s * half(1.02 / L) * 1.04, 0.13, 0.024, M["cloth_white"], rz=0.020)
        R.ball(1.03, s * (half(1.02 / L) * 1.04 + 0.018), 0.13, 0.010, M["wood_dark"])
        R.tube([(-0.74, s * 0.205, 0.125), (0.76, s * 0.205, 0.125)], 0.022, M["wood"], seg=6)
        for k in range(11):
            f = -0.66 + k * 0.132
            R.ball(f, s * 0.222, 0.175, 0.036, M["canvas_red" if k % 2 else "cloth_yellow"], rz=0.046)
            R.ball(f, s * 0.262, 0.175, 0.010, M["gold"])
        for row in range(2):
            for k in range(12):
                f = -0.70 + k * 0.128 + row * 0.06
                sweep = 0.13 * math.cos(t)
                lift = 0.055 * max(0.0, math.sin(t))
                a = (f, s * 0.20, 0.115 - row * 0.03)
                b = (f + sweep, s * (0.44 - row * 0.06), -0.005 + lift)
                R.tube([a, b], [0.0065, 0.0065], M["wood_light"], seg=6)
                d = [b[i] + (b[i] - a[i]) * 0.22 for i in range(3)]
                R.tube([b, tuple(d)], [0.008, 0.015], M["canvas_red"], seg=6, flat=0.4)
    sail(R, 0.12, 0.86, 0.74, 0.44, t, M, ("canvas_red", "cloth_yellow"), 4, 0.11)
    stays(R, 0.085, 0.94, [(1.0, 0, 0.24), (-0.86, 0.07, 0.24), (-0.86, -0.07, 0.24)], M)
    # Heck: Zelt des Kapitäns, geschwungene Zier, Standarte
    R.slab(-0.98, -0.10, 0.15, -0.74, 0.10, 0.30, M["canvas_red"])
    R.tube([(-0.98, 0, 0.31), (-0.74, 0, 0.31)], 0.045, M["cloth_yellow"], seg=12)
    for s in (-0.03, 0.0, 0.03):
        R.tube([(-1.16, s * 0.5, 0.30), (-1.29, s, 0.44), (-1.27, s * 1.6, 0.60), (-1.14, s * 2.0, 0.66)], [0.020, 0.015, 0.012, 0.005], M["gold"])
    R.tube([(-0.68, 0, 0.13), (-0.68, 0, 0.70)], 0.007, M["wood"])
    R.slab(-0.688, -0.055, 0.50, -0.672, 0.055, 0.64, M["canvas_red"])
    R.ball(-0.68, 0, 0.72, 0.018, M["gold"])
    for s in (-1, 1):
        R.tube([(-0.92, s * 0.15, 0.24), (-1.08, s * 0.20, -0.04)], [0.009, 0.024], M["wood_light"], flat=0.4)
    for (f, c) in ((-0.56, "canvas_red"), (0.62, "canvas_red"), (0.86, "canvas_red")):
        person(M, 0.0, c, rig=R.sub(f, 0, 0.125, 0.8), hair="helmet", hands=((0.09, -0.08, 0.36), None), feet=((0, -0.03), (0, 0.03)))


def skiff(R, M, L=0.44, W=0.135, H=0.085, col="canvas_red", floor="wood"):
    st, half, top = hull(R, L, W, H, "hull", M, [(0.62, col, 0.008)], 0.9, 0.05, 0.15)
    deck(R, st, L, half, top, M, 0.055, floor)
    for f in (-0.20, 0.10):
        R.slab(f - 0.022, -half(f / L) * 0.95, 0.045, f + 0.022, half(f / L) * 0.95, 0.060, M["wood_light"])
    return half, top


def rower(M, R, t, cloth, f=-0.10, **kw):
    """Sitzender Ruderer; Riemen und Arme schlagen im Takt."""
    pull = 0.5 + 0.5 * math.cos(t)
    h = (0.10 + 0.07 * (1 - pull), 0.24 + 0.03 * math.sin(t))
    person(M, 0.0, cloth, rig=R.sub(f, 0, -0.085, 0.85), hands=((h[0], -0.07, h[1] + 0.07), (h[0], 0.07, h[1] + 0.07)), feet=((0.12, -0.03), (0.12, 0.03)), lean=0.10 - 0.16 * pull, **kw)
    lift = 0.05 * max(0.0, math.sin(t))
    for s in (-1, 1):
        a = (f + h[0] * 0.85, s * 0.06, h[1] * 0.85 - 0.02)
        g = (f + 0.10, s * 0.135, 0.095)
        b = (f + 0.10 + 0.15 * (pull - 0.5) * 2, s * 0.36, -0.01 + lift)
        R.tube([a, g, b], 0.0065, M["wood_light"], seg=6)
        R.tube([b, (b[0] + (b[0] - g[0]) * 0.25, b[1] * 1.18, b[2] - 0.012)], [0.010, 0.018], M["wood_light"], seg=6, flat=0.4)


def rowboat(M, phase, facing=(1, 0)):
    t = phase * TAU
    R = Rig(facing=facing, z=0.005 * math.sin(t))
    skiff(R, M, col="cloth_blue")
    rower(M, R, t, "ochre", hair="short", beard=True)
    person(M, 0.0, "cloth_white", rig=R.sub(-0.31, 0, -0.075, 0.82), long=True, hair="bun", feet=((0.10, -0.03), (0.10, 0.03)), hands=((0.09, -0.04, 0.27), (0.09, 0.04, 0.27)))


def fisher(M, phase, facing=(1, 0)):
    """Fischerboot: einer rudert, einer holt das Netz ein"""
    t = phase * TAU
    R = Rig(facing=facing, z=0.006 * math.sin(t))
    skiff(R, M, 0.50, 0.15, 0.09, "canvas_red")
    rower(M, R, t, "cloth_green", -0.20, beard=True)
    q = 0.03 * math.sin(t)
    person(M, 0.0, "ochre", rig=R.sub(0.22, 0.0, 0.045, 0.85), hands=((0.04, -0.12, 0.26 + q), (0.10, -0.10, 0.24 - q)), feet=((0.03, -0.04), (-0.03, 0.04)), lean=0.10, hair="curly")
    for k in range(9):      # Netz über der Bordwand
        f = 0.17 + k * 0.016
        R.tube([(f, -0.10, 0.27), (f + 0.004, -0.17, 0.10), (f - 0.02 + k * 0.008, -0.23, -0.03)], 0.003, M["net"], seg=4)
    for z in (0.20, 0.12, 0.04):
        R.tube([(0.16, -0.13 - (0.2 - z) * 0.5, z), (0.31, -0.13 - (0.2 - z) * 0.5, z)], 0.003, M["net"], seg=4)
    for k in range(8):      # Fang
        R.ball(0.02 + (k % 4) * 0.028, -0.04 + (k // 4) * 0.04, 0.075, 0.022, M["fishskin"], rz=0.010)
    R.ball(0.38, 0.0, 0.085, 0.045, M["net"], rz=0.030)


def sailboat(M, phase, facing=(1, 0)):
    """Kleines Lustboot mit Lateinersegel"""
    t = phase * TAU
    R = Rig(facing=facing, z=0.007 * math.sin(t))
    skiff(R, M, 0.52, 0.155, 0.095, "cloth_yellow")
    R.tube([(0.10, 0, 0.04), (0.10, 0, 0.72)], [0.014, 0.009], M["wood_dark"], seg=8)
    A, B = (0.36, 0.0, 0.40), (-0.26, 0.0, 1.02)
    R.tube([A, B], [0.009, 0.006], M["wood_dark"], seg=7)
    C = (-0.36, 0.05, 0.27)
    n = 10
    v, f = [], []
    for j in range(n + 1):
        for i in range(n + 1):
            u, w = i / n, j / n
            e = [A[k] + (B[k] - A[k]) * u for k in range(3)]
            p = [e[k] + (C[k] - e[k]) * w for k in range(3)]
            p[1] += (0.10 + 0.012 * math.sin(t)) * math.sin(math.pi * u) * math.sin(math.pi * min(1, w * 0.9 + 0.05))
            v.append(R.p(*p))
    for j in range(n):
        for i in range(n):
            q = j * (n + 1) + i
            f.append((q, q + 1, q + n + 2, q + n + 1))
    for part, m in ((0, "sail"), (1, "cloth_yellow")):
        lib.mesh("lateen", v, [c for k, c in enumerate(f) if ((k // n) % 3 == 1) == bool(part)], M[m], smooth=True, recalc=False)
    R.tube([C, (-0.40, 0.02, 0.12)], 0.003, M["canvas"], seg=4)
    person(M, 0.0, "cloth_blue", rig=R.sub(-0.34, 0, -0.075, 0.85), feet=((0.11, -0.03), (0.11, 0.03)), hands=((-0.04, -0.10, 0.27), (0.08, 0.06, 0.32)), hair="short")
    person(M, 0.0, "canvas_red", rig=R.sub(0.0, 0.05, -0.075, 0.82), long=True, feet=((0.11, -0.03), (0.11, 0.03)), hands=((0.09, -0.04, 0.27), (0.08, 0.05, 0.27)), hair="bun")


def barge(M, phase, facing=(1, 0)):
    """Lastkahn (Navis codicaria), mit der Stange gestakt"""
    t = phase * TAU
    R = Rig(facing=facing, z=0.004 * math.sin(t))
    L, W = 0.74, 0.21
    st, half, top = hull(R, L, W, 0.095, "hull", M, [(0.60, "cloth_green", 0.009)], 0.8, 0.05, 0.2, 5.0)
    deck(R, st, L, half, top, M, 0.045)
    for (f, r, k) in ((0.02, 0.08, 2), (0.02, -0.08, 1), (0.19, 0.08, 1), (0.19, -0.08, 2), (-0.15, 0.08, 1)):
        for j in range(k):
            R.slab(f - 0.07, r - 0.068, 0.055 + j * 0.125, f + 0.07, r + 0.068, 0.175 + j * 0.125, M["wood_light" if j else "wood"])
    for k in range(6):
        R.pot(0.36 + (k % 3) * 0.085, -0.05 + (k // 3) * 0.10, 0.055, 0.15, M["winejar" if k % 2 else "terracotta"])
    walk = -0.42 + 0.10 * math.cos(t)
    person(M, phase, "ochre", rig=R.sub(walk, -0.09, 0.055, 0.85), hands=((0.06, -0.09, 0.38), (0.10, -0.07, 0.28)), lean=0.12, beard=True)
    R.tube([(walk + 0.12, -0.17, 0.52), (walk - 0.22, -0.26, -0.06)], 0.008, M["wood_light"], seg=7)
    person(M, 0.0, "cloth_blue", rig=R.sub(-0.60, 0.05, 0.075, 0.85), hands=((-0.03, -0.09, 0.30), (0.05, 0.08, 0.28)), feet=((0.02, -0.03), (-0.02, 0.03)))
    R.tube([(-0.58, -0.02, 0.32), (-0.80, -0.04, 0.02)], [0.008, 0.022], M["wood_light"], flat=0.4)


CATALOG = {"walker_ship_corbita": (corbita, 1.3, 1.5, 2), "walker_ship_liburna": (liburna, 1.4, 1.05, 2), "walker_boat_row": (rowboat, 0.55, 0.55, 4), "walker_boat_fisher": (fisher, 0.60, 0.62, 4),
           "walker_boat_sail": (sailboat, 0.60, 1.05, 3), "walker_boat_barge": (barge, 0.85, 0.65, 3)}


def render_all(out_dir, manifest, only=None):
    import bpy
    if lib.LIGHTS:
        return
    lib.set_variant(0)
    scene = bpy.context.scene
    old = scene.cycles.samples
    scene.cycles.samples = 16
    for key, (fn, radius, height, res) in CATALOG.items():
        if only and not key.startswith(only):
            continue
        lib.set_resolution(res)
        render_sheet(key, fn, out_dir, manifest, radius, height=height)
    scene.cycles.samples = old
