"""Hafenviertel: Werft, Zollhaus, Speicherhof, Steg, Uferpromenade und Kriegshafen.
Ufergebäude haben das Wasser bei +x; das letzte Feld liegt im Wasser."""
import math

import numpy as np

import buildings as bd
import industry as ind
import landmarks as lm
import lib
import ornaments as orn
import waterworks as ww

TAU = math.tau


def bollard(x, y, z, M):
    orn.turned(x, y, [(z, 0.036), (z + 0.06, 0.030), (z + 0.075, 0.044), (z + 0.10, 0.040), (z + 0.105, 0.001)], M["stone_dark"], 14)


def rope(x, y, z, M, r=0.055):
    for k in range(3):
        n = 18
        q = r - k * 0.006
        for i in range(n):
            a, b = i * TAU / n, (i + 1) * TAU / n
            bd.limb((x + math.cos(a) * q, y + math.sin(a) * q, z + 0.010 + k * 0.016), (x + math.cos(b) * q, y + math.sin(b) * q, z + 0.010 + k * 0.016), 0.009, M["straw"], 0.009)


def pile(x, y, z0, z1, M, r=0.026):
    lib.cylinder(x, y, z0, z1, r, M["wood_dark"], seg=10, r_top=r * 0.9)
    lib.cylinder(x, y, z1 - 0.03, z1 - 0.012, r * 1.12, M["straw"], seg=10)


def planks(x0, y0, x1, y1, z, M, along="y"):
    """Bohlenbelag aus einzelnen Brettern"""
    if along == "y":
        n = max(1, int((x1 - x0) / 0.075))
        for i in range(n):
            a = x0 + (x1 - x0) * i / n
            e = 0.012 * ((i * 7) % 3 - 1)
            lib.box(a + 0.003, y0 + e, z - 0.022, a + (x1 - x0) / n - 0.003, y1 + e, z + 0.002 * (i % 2), M["wood_light" if i % 4 else "wood"], bevel=0.003)
    else:
        n = max(1, int((y1 - y0) / 0.075))
        for i in range(n):
            a = y0 + (y1 - y0) * i / n
            e = 0.012 * ((i * 7) % 3 - 1)
            lib.box(x0 + e, a + 0.003, z - 0.022, x1 + e, a + (y1 - y0) / n - 0.003, z + 0.002 * (i % 2), M["wood_light" if i % 4 else "wood"], bevel=0.003)


def hull(cx, cy, L, W, H, M, z=0.0, axis="x", planked=1.0, m="wood", deck=True, ram=False, stripe=None, bow=1):
    """Schiffsrumpf in Spantenbauweise. planked < 1 lässt die oberen Gänge offen, sodass man die Spanten sieht."""
    P = (lambda f, r, h: (cx + bow * f, cy + r, z + h)) if axis == "x" else (lambda f, r, h: (cx - r, cy + bow * f, z + h))
    st = np.linspace(-1, 1, 21)

    def half(a):
        return W * max(0.0, 1 - abs(a) ** 2.6) ** 0.62 + 0.006

    def top(a):
        return H * (1 + 0.55 * abs(a) ** 3)

    prof = [(0.06, 0.0), (0.55, 0.10), (0.86, 0.34), (0.98, 0.64), (1.0, 1.0)]

    def point(a, k, side):
        w, h = prof[k]
        return P(a * L * (0.86 + 0.14 * h), side * half(a) * w, top(a) * h)
    cut = max(2, int(round(1 + planked * (len(prof) - 1))))
    v, f = [], []
    for side in (-1, 1):
        for a in st:
            for k in range(cut):
                v.append(point(a, k, side))
    n = len(st)
    for s in range(2):
        for i in range(n - 1):
            for k in range(cut - 1):
                q = s * n * cut + i * cut + k
                f.append((q, q + cut, q + cut + 1, q + 1))
    lib.mesh("hull", v, f, M[m], smooth=True, recalc=False)
    lib.mesh("hull_in", [tuple(c) for c in v], [tuple(reversed(q)) for q in f], M["wood_dark"], smooth=True, recalc=False)
    if planked < 1:
        for a in st[1:-1]:
            for side in (-1, 1):
                pts = [point(a, k, side) for k in range(len(prof))]
                for p, q in zip(pts, pts[1:]):
                    bd.limb(p, q, 0.013, M["wood_light"], 0.012)
    pts = [P(a * L * 0.86, 0, 0) for a in st]
    for p, q in zip(pts, pts[1:]):
        bd.limb(p, q, 0.020, M["wood_dark"], 0.020)
    for e in (-1, 1):      # Steven
        bd.limb(P(e * L * 0.86, 0, 0), P(e * L * 1.0, 0, top(1.0)), 0.022, M["wood_dark"], 0.020)
        bd.limb(P(e * L * 1.0, 0, top(1.0)), P(e * L * 1.03, 0, top(1.0) + H * 0.45), 0.020, M["wood_dark"], 0.012)
    if planked >= 1:
        for side in (-1, 1):
            pts = [point(a, 4, side) for a in st]
            for p, q in zip(pts, pts[1:]):
                bd.limb(p, q, 0.014, M["wood_light"], 0.014)
            if stripe:
                pts = [tuple((np.array(point(a, 3, side)) * 0.6 + np.array(point(a, 4, side)) * 0.4)) for a in st]
                for p, q in zip(pts, pts[1:]):
                    bd.limb(p, q, 0.013, M[stripe], 0.013)
        if deck:
            d = [P(a * L * 0.97, half(a) * 0.95, top(a) * 0.80) for a in st] + [P(a * L * 0.97, -half(a) * 0.95, top(a) * 0.80) for a in st[::-1]]
            lib.mesh("deck", d, [tuple(range(len(d)))], M["wood_light"], recalc=False)
    if ram:
        bd.limb(P(L * 0.84, 0, H * 0.10), P(L * 1.16, 0, H * 0.06), 0.034, M["bronze"], 0.014)
    return P, half, top


def furled(P, f, z0, z1, w, M):
    """Mast mit Rah und aufgetuchtem Segel"""
    bd.limb(P(f, 0, z0), P(f, 0, z1), 0.022, M["wood_dark"], 0.014)
    bd.limb(P(f + 0.02, -w, z1 - 0.10), P(f + 0.02, w, z1 - 0.10), 0.013, M["wood_dark"], 0.013)
    n = 12
    for i in range(n):
        a, b = -w * 0.94 + 1.88 * w * i / n, -w * 0.94 + 1.88 * w * (i + 1) / n
        r = 0.030 + 0.012 * math.sin(i * 2.1)
        bd.limb(P(f + 0.035, a, z1 - 0.135), P(f + 0.035, b, z1 - 0.135), r, M["canvas"], r)
        bd.limb(P(f + 0.035, a, z1 - 0.135), P(f + 0.036, a + 0.004, z1 - 0.135), r * 1.12, M["straw"], r * 1.12)
    for (g, s) in ((0.42, 0.03), (0.42, -0.03), (-0.40, 0.10), (-0.40, -0.10)):
        bd.limb(P(f, 0, z1 - 0.04), P(f + g, s, z0 + 0.03), 0.0035, M["canvas"], 0.0035)


def open_shed(x0, y0, x1, y1, h, rise, M, axis="x", roof="tiles_dark", posts=4):
    """Offene Halle auf Holzpfosten"""
    along = axis == "x"
    a0, a1 = (x0, x1) if along else (y0, y1)
    b0, b1 = (y0, y1) if along else (x0, x1)
    for i in range(posts):
        a = a0 + 0.04 + (a1 - a0 - 0.08) * i / (posts - 1)
        for b in (b0 + 0.04, b1 - 0.04):
            x, y = (a, b) if along else (b, a)
            lib.box(x - 0.024, y - 0.024, 0, x + 0.024, y + 0.024, h, M["wood"], bevel=0.004)
            lib.box(x - 0.040, y - 0.040, 0, x + 0.040, y + 0.040, 0.06, M["stone"], bevel=0.004)
        p, q = ((a, b0), (a, b1)) if along else ((b0, a), (b1, a))
        bd.limb((*p, h), (*q, h), 0.020, M["wood"], 0.020)
        m = (b0 + b1) / 2
        t = (a, m) if along else (m, a)
        bd.limb((*t, h), (*t, h + rise), 0.016, M["wood"], 0.016)
    for b in (b0 + 0.04, b1 - 0.04):
        p, q = ((a0, b), (a1, b)) if along else ((b, a0), (b, a1))
        bd.limb((*p, h), (*q, h), 0.024, M["wood"], 0.024)
    lib.gable_roof(x0, y0, x1, y1, h + 0.02, rise, M[roof], axis=axis, over=0.09)


# ================================================================ Werft
def shipyard(rng, M):
    lib.ground_plane(0, 0, 2.1, 3.0, M["dirt"])
    # Schlipp aus Bohlen, die ins Wasser führt
    for i in range(17):
        x = 0.35 + i * 0.155
        z = 0.05 - max(0.0, x - 1.9) * 0.16
        lib.box(x, 1.00, z - 0.05, x + 0.075, 2.02, z, M["wood"], bevel=0.005)
    for y in (1.22, 1.80):
        bd.limb((0.30, y, 0.07), (2.92, y, -0.10), 0.026, M["wood_dark"], 0.026)
    P, half, top = hull(1.32, 1.51, 0.98, 0.33, 0.44, M, z=0.12, planked=0.62, deck=False)
    for a in (-0.62, -0.25, 0.12, 0.5):      # Stützen
        for s in (-1, 1):
            p = P(a * 0.98, s * half(a) * 0.99, top(a) * 0.70)
            bd.limb((p[0], p[1] + s * 0.20, 0.0), p, 0.013, M["wood_light"], 0.012)
    for f in (-0.5, 0.0, 0.5):
        bd.limb(P(f, -half(f) * 0.96, top(f) * 0.86), P(f, half(f) * 0.96, top(f) * 0.86), 0.014, M["wood_light"], 0.014)
    # Gerüst an der Längsseite
    for x in (0.65, 1.30, 1.95):
        lib.cylinder(x, 2.12, 0, 0.62, 0.014, M["wood_light"], seg=8)
        lib.cylinder(x, 2.30, 0, 0.62, 0.014, M["wood_light"], seg=8)
    planks(0.58, 2.10, 2.02, 2.32, 0.36, M, "x")
    bd.limb((0.70, 2.52, 0.0), (0.86, 2.30, 0.37), 0.010, M["wood_light"], 0.009)
    bd.limb((0.80, 2.52, 0.0), (0.96, 2.30, 0.37), 0.010, M["wood_light"], 0.009)
    # Werkhalle mit Reißboden und Kranbalken
    open_shed(0.10, 0.12, 1.95, 0.82, 0.62, 0.24, M, "x", "tiles", 5)
    lib.box(0.30, 0.30, 0, 0.95, 0.62, 0.14, M["wood_light"], bevel=0.006)
    hull(1.42, 0.47, 0.36, 0.10, 0.12, M, z=0.05, planked=1.0)
    ind.crane(1.92, 0.98, 0.95, M, (-0.38, 0.30), tread=False)
    ind.logs(0.10, 0.62, 2.62, 3, 3, M, rng, 0.042, axis="x")
    for k in range(6):      # Bretterstapel
        lib.box(1.05, 2.56 + (k % 2) * 0.02, k * 0.032, 1.80, 2.84, k * 0.032 + 0.026, M["wood_light" if k % 2 else "wood"], bevel=0.003)
    for (x, y) in ((0.22, 1.95), (0.22, 2.12)):      # Pechkessel
        orn.turned(x, y, [(0.06, 0.03), (0.08, 0.065), (0.13, 0.075), (0.15, 0.068), (0.14, 0.055)], M["iron"], 16)
        lib.cylinder(x, y, 0.10, 0.138, 0.060, M["charcoal"], seg=16)
        lib.cone(x, y, 0.0, 0.07, 0.045, M["fire"], seg=7)
    lib.box(2.0, 2.45, -0.2, 2.92, 2.92, 0.08, M["stone"], bevel=0.008)
    bollard(2.80, 2.56, 0.08, M)
    bollard(2.80, 2.82, 0.08, M)
    rope(2.42, 2.70, 0.08, M)


# ================================================================ Zollhaus
def customs(rng, M):
    lib.ground_plane(0, 0, 2, 2, M["travertine"], z=0.004)
    x0, y0, x1, y1 = 0.18, 0.18, 1.62, 1.12
    lib.box(x0, y0, 0, x1, y1, 0.98, M["plaster_yellow"])
    lib.box(x0 - 0.012, y0 - 0.012, 0, x1 + 0.012, y1 + 0.012, 0.16, M["stone"], bevel=0.004)
    lm.pilasters(x0, y0, x1, y1, 0.16, 0.98, M, 0.48, w=0.032)
    lm.windows(x0, y0, x1, y1, 0.62, 0.13, 0.22, M, 0.48, mat="plaster_yellow")
    lm.cornice(x0, y0, x1, y1, 0.98, M, h=0.08)
    lib.hip_roof(x0, y0, x1, y1, 1.06, 0.30, M["tiles"], over=0.06)
    # Uhrturm mit Sonnenuhr
    lib.box(0.22, 0.22, 0.9, 0.70, 0.70, 1.62, M["plaster_yellow"])
    lm.cornice(0.22, 0.22, 0.70, 0.70, 1.62, M, h=0.08, accent="cloth_blue")
    lib.hip_roof(0.22, 0.22, 0.70, 0.70, 1.70, 0.24, M["tiles"], over=0.05)
    for (f, x, y) in (("+y", 0.46, 0.70), ("+x", 0.70, 0.46), ("-y", 0.46, 0.22), ("-x", 0.22, 0.46)):
        lib.wall_box(x, y, -0.12, 0.12, 0.0, 0.014, 1.30, 1.54, f, M["marble"], bevel=0.004)
        for k in range(7):
            a = math.pi * (k + 0.5) / 7
            lib.wall_box(x, y, math.cos(a) * 0.08 - 0.006, math.cos(a) * 0.08 + 0.006, 0.012, 0.022, 1.50 - math.sin(a) * 0.15, 1.52 - math.sin(a) * 0.15, f, M["bronze"])
        lib.wall_box(x, y, -0.005, 0.005, 0.012, 0.060, 1.49, 1.505, f, M["bronze"])
    lm.portico(0.30, 1.12, 1.52, 1.50, 0.07, 0.50, M, "+y", 0.24, 0.030, back=False)
    lib.door(0.90, 1.12, 0.24, 0.40, "+y", z=0.07)
    # Waage, Kisten, Fässer, Ballen
    lib.box(1.66, 1.42, 0, 1.90, 1.66, 0.05, M["marble"], bevel=0.005)
    lib.cylinder(1.78, 1.54, 0.05, 0.52, 0.016, M["bronze"], seg=12)
    bd.limb((1.56, 1.54, 0.50), (2.0 - 0.02, 1.54, 0.50), 0.010, M["bronze"], 0.010)
    for x in (1.58, 1.96):
        for k in range(3):
            a = k * TAU / 3
            bd.limb((x, 1.54, 0.50), (x + math.cos(a) * 0.055, 1.54 + math.sin(a) * 0.055, 0.27), 0.0025, M["bronze"], 0.0025)
        orn.turned(x, 1.54, [(0.24, 0.02), (0.255, 0.05), (0.275, 0.064), (0.27, 0.055)], M["bronze"], 16)
    lib.sphere(1.58, 1.54, 0.285, 0.036, M["terracotta"])
    for (x, y, n) in ((0.32, 1.72, 2), (0.50, 1.76, 1), (0.66, 1.70, 2)):
        for k in range(n):
            lib.box(x - 0.075, y - 0.075, k * 0.15, x + 0.075, y + 0.075, k * 0.15 + 0.145, M["wood_light" if k else "wood"], bevel=0.006)
    for k in range(7):
        ind.pot(1.00 + (k % 4) * 0.095, 1.70 + (k // 4) * 0.11, 0.0, 0.19, M["winejar" if k % 3 else "terracotta"])
    lm.banner(1.80, 1.12, M, 0.95, "cloth_blue")


# ================================================================ Speicherhof (Horrea)
def emporium(rng, M):
    lib.ground_plane(0, 0, 3, 3, M["paving"], z=0.004)
    # drei Hallen mit Tonnendach
    for i in range(3):
        y0 = 0.14 + i * 0.68
        y1 = y0 + 0.66
        lib.box(0.14, y0, 0, 1.98, y1, 0.86, M["brick"])
        lib.box(0.12, y0 - 0.005, 0, 2.0, y1 + 0.005, 0.10, M["stone"], bevel=0.004)
        lib.box(0.11, y0 - 0.01, 0.84, 2.01, y1 + 0.01, 0.90, M["travertine"], bevel=0.004)
        n = 14
        yc, r = (y0 + y1) / 2, 0.33
        v, f = [], []
        for x in (0.10, 2.02):
            for k in range(n + 1):
                a = math.pi * k / n
                v.append((x, yc - math.cos(a) * r, 0.90 + math.sin(a) * r * 0.80))
        for k in range(n):
            f.append((k, k + 1, n + 2 + k, n + 1 + k))
        f += [tuple(range(n + 1)), tuple(range(n + 1, 2 * n + 2))]
        lib.mesh("vault", v, f, M["plaster_white"], smooth=False)
        for x in np.linspace(0.14, 1.98, 7):      # Gurtbögen
            pts = [(x, yc - math.cos(math.pi * k / n) * (r + 0.008), 0.90 + math.sin(math.pi * k / n) * (r * 0.80 + 0.008)) for k in range(n + 1)]
            for p, q in zip(pts, pts[1:]):
                bd.limb(p, q, 0.016, M["tiles"], 0.016)
        for (x, face) in ((1.98, "+x"), (0.14, "-x")):      # Tor, Lüftung, Kranbalken
            lib.door(x, yc, 0.30, 0.48, face)
            lib.window(x, yc, 0.95, 0.16, 0.12, face, M["brick"])
        bd.limb((1.98, yc, 1.10), (2.24, yc, 1.10), 0.016, M["wood"], 0.014)
        bd.limb((2.21, yc, 1.10), (2.21, yc, 0.66), 0.004, M["canvas"], 0.004)
        lib.blob(2.21, yc, 0.60, 0.06, M["canvas"], rz=0.065, disp=0.05, subdiv=3, seed=i)
    for x in np.linspace(0.40, 1.72, 5):
        lib.window(x, 2.16, 0.52, 0.11, 0.18, "+y", M["brick"])
        lib.window(x, 0.14, 0.52, 0.11, 0.18, "-y", M["brick"])
    # Laderampe, Vorhalle, Waren im Hof
    lib.box(2.0, 0.14, 0, 2.30, 2.14, 0.08, M["travertine"], bevel=0.005)
    open_shed(0.20, 2.30, 1.75, 2.86, 0.52, 0.18, M, "x", "tiles_light", 4)
    for k in range(11):
        ind.pot(0.36 + (k % 6) * 0.10, 2.48 + (k // 6) * 0.13, 0.0, 0.22, M["winejar" if k % 2 else "oiljar"])
    for (x, y, n) in ((1.15, 2.50, 3), (1.32, 2.52, 2), (1.18, 2.70, 2), (1.50, 2.64, 1)):
        for k in range(n):
            lib.blob(x, y, 0.045 + k * 0.075, 0.075, M["canvas"], rz=0.045, disp=0.06, subdiv=3, seed=k + int(x * 9))
    for (x, y, n) in ((2.55, 0.40, 3), (2.73, 0.42, 2), (2.58, 0.60, 2), (2.55, 1.75, 2), (2.74, 1.72, 1)):
        for k in range(n):
            lib.box(x - 0.08, y - 0.08, k * 0.155, x + 0.08, y + 0.08, k * 0.155 + 0.15, M["wood_light" if (k + int(y * 9)) % 2 else "wood"], bevel=0.006)
    ind.crane(2.52, 1.20, 1.10, M, (-0.36, 0.05), tread=True)
    ind.logs(1.95, 2.75, 2.62, 4, 2, M, rng, 0.040, axis="x")


# ================================================================ Steg mit Booten
def small_boat(cx, cy, M, z=0.02, L=0.36, stripe="canvas_red", bow=1, axis="x"):
    P, half, top = hull(cx, cy, L, L * 0.34, L * 0.32, M, z=z, axis=axis, deck=False, stripe=stripe, bow=bow)
    for f in (-0.5, 0.0, 0.48):
        a, b = P(f * L - 0.025, -half(f) * 0.92, top(f) * 0.62), P(f * L + 0.025, half(f) * 0.92, top(f) * 0.70)
        lib.box(min(a[0], b[0]), min(a[1], b[1]), a[2], max(a[0], b[0]), max(a[1], b[1]), b[2], M["wood_light"], bevel=0.003)
    for s in (-1, 1):
        bd.limb(P(-0.55 * L, s * L * 0.12, top(0) * 0.86), P(0.62 * L, s * L * 0.16, top(0) * 0.95), 0.007, M["wood_light"], 0.007)
    return P


def jetty(rng, M):
    lib.ground_plane(0, 0, 1.0, 2.0, M["dirt"])
    lib.box(0.86, 0.06, -0.2, 1.06, 1.94, 0.06, M["stone"], bevel=0.008)
    planks(0.62, 0.80, 1.96, 1.22, 0.13, M, "y")
    for x in (0.75, 1.15, 1.55, 1.92):
        for y in (0.80, 1.22):
            pile(x, y, -0.25, 0.30 if x > 1.0 else 0.22, M)
    for y in (0.80, 1.22):      # Tau als Geländer
        for (a, b) in ((1.15, 1.55), (1.55, 1.92)):
            bd.limb((a, y, 0.27), ((a + b) / 2, y, 0.21), 0.006, M["straw"], 0.006)
            bd.limb(((a + b) / 2, y, 0.21), (b, y, 0.27), 0.006, M["straw"], 0.006)
    small_boat(1.50, 0.46, M, -0.02, 0.36, "cloth_blue")
    small_boat(1.50, 1.60, M, -0.02, 0.38, "canvas_red", bow=-1)
    rope(0.80, 1.45, 0.0, M)
    # Netze, Reusen, umgedrehtes Boot
    for x in (0.18, 0.62):
        lib.cylinder(x, 0.34, 0, 0.40, 0.014, M["wood"], seg=8)
    bd.limb((0.14, 0.34, 0.37), (0.66, 0.34, 0.37), 0.009, M["wood_light"], 0.009)
    net = lib.mat("net", (0.55, 0.52, 0.42), noise=0.4, scale=60)
    for i in range(9):
        a = 0.18 + i * 0.05
        bd.limb((a, 0.34, 0.37), (a + 0.02, 0.36, 0.12 + 0.02 * (i % 3)), 0.003, net, 0.003)
        bd.limb((a + 0.04, 0.34, 0.37), (a - 0.01, 0.36, 0.12 + 0.02 * (i % 2)), 0.003, net, 0.003)
    for z in (0.18, 0.25, 0.32):
        bd.limb((0.18, 0.35, z), (0.62, 0.35, z - 0.01), 0.003, net, 0.003)
    for (x, y) in ((0.22, 1.62), (0.40, 1.70)):
        orn.turned(x, y, [(0, 0.055), (0.05, 0.075), (0.12, 0.070), (0.17, 0.035), (0.18, 0.045)], M["straw"], 16)
    for k in range(3):
        lib.box(0.62 + k * 0.02, 1.66, k * 0.09, 0.80 + k * 0.02, 1.82, k * 0.09 + 0.085, M["wood_light"], bevel=0.005)
    lib.cylinder(1.90, 1.01, 0.13, 0.55, 0.012, M["wood_dark"], seg=8)
    lib.cylinder(1.90, 1.01, 0.55, 0.63, 0.026, M["fire"], seg=10)
    lib.cone(1.90, 1.01, 0.63, 0.69, 0.040, M["bronze"], seg=10)


# ================================================================ Uferpromenade
def promenade(rng, M):
    lib.box(0.0, 0.0, -0.25, 1.55, 2.0, 0.10, M["travertine"], bevel=0.0)
    lib.ground_plane(0.10, 0.0, 1.32, 2.0, M["marble"], z=0.104)
    for y in np.linspace(0.25, 1.75, 4):
        lib.ground_plane(0.56, y - 0.13, 0.82, y + 0.13, M["travertine"], z=0.108)
    # Balustrade zum Wasser, in der Mitte eine Treppe zum Anleger
    def rail(y0, y1):
        lib.box(1.40, y0, 0.10, 1.52, y1, 0.15, M["travertine"], bevel=0.005)
        n = int((y1 - y0) / 0.075)
        for i in range(n):
            y = y0 + (y1 - y0) * (i + 0.5) / n
            orn.turned(1.46, y, [(0.15, 0.022), (0.17, 0.012), (0.21, 0.025), (0.27, 0.010), (0.30, 0.020)], M["marble"], 10)
        lib.box(1.40, y0, 0.30, 1.52, y1, 0.34, M["travertine"], bevel=0.006)
    rail(0.0, 0.66)
    rail(1.34, 2.0)
    for y in (0.68, 1.32):
        lib.box(1.38, y - 0.07, 0.10, 1.54, y + 0.07, 0.38, M["marble"], bevel=0.006)
        orn.turned(1.46, y, [(0.38, 0.05), (0.40, 0.025), (0.43, 0.055), (0.48, 0.066), (0.485, 0.05)], M["marble"], 16)
        lib.blob(1.46, y, 0.50, 0.055, M["foliage"], disp=0.2, subdiv=2)
        orn.blooms(1.46, y, 0.53, 0.055, 12, M, rng, ["red", "pink", "white"], 0.018)
    for i in range(6):
        lib.box(1.50 + i * 0.07, 0.72, -0.25, 1.58 + i * 0.07, 1.28, 0.10 - (i + 1) * 0.045, M["travertine"], bevel=0.004)
    lib.box(1.55, 0.02, -0.25, 1.62, 1.98, -0.04, M["stone"], bevel=0.004)
    for (y, k) in ((0.34, 0), (1.66, 1)):      # Bänke, Laternen, Bäumchen
        lib.box(1.10, y - 0.17, 0.215, 1.22, y + 0.17, 0.245, M["marble"], bevel=0.006)
        for e in (-0.11, 0.11):
            lib.box(1.12, y + e - 0.022, 0.10, 1.20, y + e + 0.022, 0.215, M["marble"], bevel=0.006)
        lib.box(0.16, y - 0.13, 0.10, 0.42, y + 0.13, 0.17, M["marble"], bevel=0.006)
        lib.cylinder(0.29, y, 0.16, 0.42, 0.014, M["wood"], seg=8)
        lib.blob(0.29, y, 0.52, 0.125, M["foliage"], disp=0.10, subdiv=4, seed=k)
    for y in (0.0 + 0.72, 1.28):
        lib.cylinder(1.22, y, 0.10, 0.52, 0.013, M["bronze"], seg=10)
        lib.cylinder(1.22, y, 0.52, 0.61, 0.026, M["fire"], seg=10, r_top=0.032)
        lib.cone(1.22, y, 0.61, 0.68, 0.048, M["bronze"], seg=12)
    bollard(1.62, 0.55, -0.04, M)
    small_boat(1.80, 1.66, M, -0.03, 0.24, "cloth_green", axis="y")


# ================================================================ Kriegshafen
def naval_harbour(rng, M):
    lib.ground_plane(0, 0, 3.05, 4.0, M["travertine"], z=0.004)
    # drei Schiffshäuser mit Giebeln zum Wasser
    for i in range(3):
        y0 = 0.14 + i * 0.86
        y1 = y0 + 0.86
        yc = (y0 + y1) / 2
        for y in (y0, y1):
            if y > y0 or i == 0:
                lib.box(0.18, y - 0.035, 0, 0.60, y + 0.035, 0.80, M["stone"])
                for x in np.linspace(0.75, 2.60, 6):
                    lib.column(x, y, 0, 0.80, 0.040, M["travertine"])
                lib.box(0.18, y - 0.045, 0.80, 2.68, y + 0.045, 0.87, M["travertine"], bevel=0.004)
        lib.box(0.18, y0, 0, 0.26, y1, 0.84, M["stone"])
        lib.gable_roof(0.18, y0, 2.68, y1, 0.87, 0.26, M["tiles"], axis="x", over=0.02)
        lm.pediment(y0 - 0.02, y1 + 0.02, 2.71, 0.87, 0.26, M, 0.05, axis="x")
        lm.pediment(y0 - 0.02, y1 + 0.02, 0.15, 0.87, 0.26, M, -0.05, axis="x", relief=False)
        lib.box(0.30, yc - 0.20, 0, 3.05, yc + 0.20, 0.03, M["wood"], bevel=0.003)
        hull(1.62, yc, 1.02, 0.16, 0.20, M, z=0.06, ram=True, stripe=["canvas_red", "cloth_blue", "cloth_green"][i])
    # Kai und Liburne
    lib.box(2.95, 0.06, -0.25, 3.20, 3.94, 0.08, M["stone"], bevel=0.008)
    P, half, top = hull(3.64, 1.72, 1.36, 0.17, 0.22, M, z=-0.02, axis="y", ram=True, stripe="canvas_red", bow=1)
    furled(P, 0.10, 0.12, 0.98, 0.36, M)
    for k in range(13):
        f = -0.82 + k * 0.128
        for s in (-1, 1):
            bd.limb(P(f, s * half(f / 1.36) * 0.9, 0.17), P(f - 0.05, s * (half(f / 1.36) + 0.19), 0.0), 0.0065, M["wood_light"], 0.0065)
    for k in range(9):      # Schilde an der Reling
        f = -0.60 + k * 0.15
        for s in (-1, 1):
            x, y, z = P(f, s * (half(f / 1.36) + 0.012), 0.24)
            lib.sphere(x, y, z, 0.034, M["canvas_red" if k % 2 else "cloth_yellow"], rz=0.045, seg=12)
    x, y, z = P(-1.38, 0, 0.36)
    for (a, b) in (((0, 0, 0), (0, -0.05, 0.14)), ((0, -0.05, 0.14), (0, 0.06, 0.22)), ((0, 0.06, 0.22), (0, 0.12, 0.17))):
        bd.limb((x + a[0], y + a[1], z + a[2]), (x + b[0], y + b[1], z + b[2]), 0.018, M["gold"], 0.012)
    # Wachturm und Arsenal
    lib.box(0.20, 2.95, 0, 1.75, 3.80, 0.72, M["stone"])
    lm.windows(0.20, 2.95, 1.75, 3.80, 0.34, 0.12, 0.20, M, 0.42, mat="stone")
    lm.cornice(0.20, 2.95, 1.75, 3.80, 0.72, M, "travertine", h=0.07)
    lib.gable_roof(0.20, 2.95, 1.75, 3.80, 0.79, 0.30, M["tiles_dark"], axis="x", over=0.06, gable_mat=M["stone"])
    lib.door(1.75, 3.38, 0.26, 0.42, "+x")
    lib.box(2.10, 3.06, 0, 2.80, 3.76, 1.62, M["stone"])
    lib.box(2.07, 3.03, 0, 2.83, 3.79, 0.14, M["stone_dark"], bevel=0.005)
    lm.windows(2.10, 3.06, 2.80, 3.76, 0.60, 0.10, 0.20, M, 0.36, mat="stone")
    lm.windows(2.10, 3.06, 2.80, 3.76, 1.14, 0.10, 0.20, M, 0.36, mat="stone")
    lm.cornice(2.10, 3.06, 2.80, 3.76, 1.62, M, "travertine", h=0.08)
    for i in range(4):
        for j in range(4):
            if i in (0, 3) or j in (0, 3):
                x, y = 2.12 + i * 0.22, 3.08 + j * 0.22
                lib.box(x - 0.055, y - 0.055, 1.70, x + 0.055, y + 0.055, 1.84, M["travertine"], bevel=0.005)
    lm.orn_brazier(2.45, 3.41, M, rng, 1.0)
    lm.banner(2.92, 3.50, M, 1.0)
    lm.banner(2.92, 2.90, M, 1.0)
    for y in (0.35, 1.2, 2.1, 3.0):
        bollard(3.10, y, 0.08, M)
    for k in range(8):
        lib.box(1.88, 3.0 + k * 0.03, 0, 1.96, 3.02 + k * 0.03, 0.62, M["wood_light"], bevel=0.002)


CATALOG = {"customs": (customs, 2), "emporium": (emporium, 3)}
SHORE = {"shipyard": (shipyard, 3), "jetty": (jetty, 2), "promenade": (promenade, 2), "naval_harbour": (naval_harbour, 4)}
