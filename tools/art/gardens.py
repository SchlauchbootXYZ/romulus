"""Gärten und Parks mit gewachsenen Formen: Lustgärten, Teichgarten, Obstwiese, Grotte, Baumgruppe, Blumenwiese."""
import math

import buildings as bd
import landmarks as lm
import lib
import monuments as mo
import nature
import ornaments as orn

TAU = math.tau


def shore(points, M, rng, z=0.010, edge=0.030, reeds=8, lilies=0, stones=True):
    """Wasserfläche aus einem geschlossenen Zug, rundum Ufersteine"""
    n = len(points)
    cx, cy = sum(p[0] for p in points) / n, sum(p[1] for p in points) / n
    lib.mesh("pond", [(x, y, z) for (x, y) in points], [tuple(range(n))], M["water"], recalc=False)
    for i, (x, y) in enumerate(points):
        if stones and (i * 7) % 11 != 3:
            r = edge * rng.uniform(0.7, 1.5)
            lib.blob(x + rng.uniform(-0.015, 0.015), y + rng.uniform(-0.015, 0.015), z, r, M["rock"], rz=r * 0.7, disp=0.35, subdiv=2, seed=i)
    for _ in range(reeds):
        x, y = points[rng.randrange(n)]
        lib.stalks(x - 0.07, y - 0.07, x + 0.07, y + 0.07, 34, rng.uniform(0.13, 0.22), M["leaf_foliage"], rng, width=0.012)
    for i in range(lilies):
        x, y = points[rng.randrange(n)]
        t = rng.uniform(0.30, 0.80)
        x, y = cx + (x - cx) * t, cy + (y - cy) * t
        lib.cylinder(x, y, z, z + 0.006, rng.uniform(0.028, 0.042), M["foliage_light"], seg=12)
        if i % 3 == 0:
            lib.rosette(x, y, 0.028, M["petal_white" if i % 2 else "petal_pink"], rng, 10)


def smooth(ctrl, n=64):
    """Geschlossene Catmull-Rom-Kurve durch die Stützpunkte"""
    k, out = len(ctrl), []
    for i in range(n):
        t = i / n * k
        j = int(t)
        f = t - j
        p = [ctrl[(j + q) % k] for q in (-1, 0, 1, 2)]
        out.append(tuple(0.5 * (2 * p[1][a] + (p[2][a] - p[0][a]) * f + (2 * p[0][a] - 5 * p[1][a] + 4 * p[2][a] - p[3][a]) * f * f + (3 * p[1][a] - p[0][a] - 3 * p[2][a] + p[3][a]) * f ** 3) for a in (0, 1)))
    return out


def drift(points, M, rng, colors, w=0.13, h=0.08, n=26):
    """Blütenband entlang eines Zugs"""
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        k = max(1, int(math.hypot(x1 - x0, y1 - y0) / 0.10))
        for i in range(k):
            t = i / k
            x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            q = w * rng.uniform(0.6, 1.0)
            lib.flowers(x - q, y - q * 0.7, x + q, y + q * 0.7, n, h * rng.uniform(0.8, 1.2), rng, colors, 0.023)


def curved_hedge(points, M, h=0.11, w=0.040):
    for a, b in zip(points, points[1:]):
        bd.hedge(*a, *b, M, h, w)


def beehive(x, y, M):
    lib.box(x - 0.07, y - 0.06, 0, x + 0.07, y + 0.06, 0.09, M["wood"], bevel=0.006)
    orn.turned(x, y, [(0.09, 0.062), (0.12, 0.070), (0.17, 0.062), (0.21, 0.040), (0.235, 0.010)], M["straw"], 16)
    lib.sphere(x, y + 0.062, 0.115, 0.012, M["black"], seg=8)


def fruit_tree(rng, M, x, y, s, fruit):
    """Niedriger Obstbaum mit breiter Krone"""
    bd.limb((x, y, 0), (x + 0.02 * s, y, 0.26 * s), 0.040 * s, M["bark"], 0.028 * s)
    nature.branches(rng, x, y, 0.22 * s, 0.40 * s, 0.020 * s, 0.17 * s, M, 5)
    nature.canopy(rng, x, y, 0.50 * s, 0.31 * s, 0.24 * s, M, 20, ("foliage", "foliage_light", "foliage"), (0.075 * s, 0.11 * s))
    for i in range(22):
        a, e = i * 2.4, rng.uniform(-0.3, 1.1)
        r = 0.32 * s
        lib.sphere(x + math.cos(a) * math.cos(e) * r, y + math.sin(a) * math.cos(e) * r, 0.50 * s + math.sin(e) * 0.25 * s, 0.018 * s, M[fruit], seg=8, rings=6)
    nature.tufts(rng, x, y, 0.13 * s, M, 40)


# ================================================================ Anlagen
def horti(rng, M):
    """Lustgärten: Wasserachse zwischen Pavillons, geschwungene Beete, Laubengänge und alte Bäume"""
    S = 5.0
    bd.lawn(0.0, 0.0, S, S, M, rng, 520)
    # Nymphäum am Kopf der Achse
    lib.box(1.55, 0.22, 0, 3.45, 0.62, 0.10, M["travertine"], bevel=0.006)
    lib.box(1.62, 0.24, 0.10, 3.38, 0.44, 0.92, M["plaster_rose"], bevel=0.004)
    for i in range(5):
        u = 1.62 + 1.76 * (i + 0.5) / 5
        mo.niche(u, 0.44, 0.16, 0.12, 0.60, "+y", M, "plaster_ochre" if i % 2 else "stone", "marble")
        if i % 2 == 0:
            orn.statue(u, 0.52, 0.10, M["marble"], 0.62, long=True, sleeves=False, hair="bun", hands=((0.08, -0.08, 0.34), (0.05, 0.08, 0.28)))
    lm.cornice(1.60, 0.22, 3.40, 0.46, 0.92, M, h=0.10)
    for x in (1.66, 2.5, 3.34):
        orn.turned(x, 0.34, [(1.02, 0.05), (1.05, 0.025), (1.12, 0.065), (1.14, 0.07)], M["marble"], 14)
        lib.blob(x, 0.34, 1.17, 0.065, M["foliage"], disp=0.2, subdiv=2, seed=int(x * 9))
    # Kanal mit Marmorrand, in der Mitte ein rundes Becken
    lib.ground_plane(1.86, 0.62, 3.14, 4.90, M["travertine"], z=0.010, name="walk")
    for (y0, y1) in ((0.80, 1.96), (3.04, 4.42)):
        lm.pool(2.24, y0, 2.76, y1, M, 0.06)
        for i in range(3):
            bd.fountain(2.5, y0 + (y1 - y0) * (i + 0.5) / 3, 0.07, M)
    lib.cylinder(2.5, 2.5, 0, 0.014, 0.98, M["travertine"], seg=64)
    orn.turned(2.5, 2.5, [(0.0, 0.52), (0.09, 0.50), (0.095, 0.54), (0.12, 0.54), (0.121, 0.47), (0.07, 0.46), (0.07, 0.01)], M["marble"], 64)
    lib.cylinder(2.5, 2.5, 0.05, 0.095, 0.47, M["water"], seg=56)
    bd.fountain(2.5, 2.5, 0.22, M, 2)
    # Zypressen entlang der Achse
    for y in (0.98, 1.42, 1.84, 3.18, 3.62, 4.06, 4.50):
        for x in (1.78, 3.22):
            nature.cypress(rng, M, x, y, rng.uniform(0.82, 1.02), 0.085)
    # Rundpavillons in den hinteren Gärten
    for (x, y) in ((0.82, 1.18), (4.18, 1.18)):
        lib.cylinder(x, y, 0, 0.09, 0.42, M["marble"], seg=48)
        for k in range(8):
            a = k * TAU / 8 + TAU / 16
            lib.column(x + math.cos(a) * 0.33, y + math.sin(a) * 0.33, 0.09, 0.56, 0.028, M["marble"])
        mo.entab_ring(x, y, 0.66, 0.33, M, 0.16, 0.09)
        orn.turned(x, y, [(0.75, 0.38), (0.77, 0.38), (0.88, 0.24), (0.96, 0.08), (0.98, 0.02)], M["bronze"], 40)
        lib.sphere(x, y, 1.00, 0.030, M["gold"])
        orn.statue(x, y, 0.09, M["marble"], 0.62, long=True, hair="bun", hands=((0.08, -0.08, 0.34), (0.05, 0.08, 0.28)))
    # Rundwege und Beete in freien Bögen
    pals = (["red", "pink", "white"], ["violet", "white", "pink"], ["yellow", "white", "red"], ["violet", "yellow", "white"])
    for i, (cx, cy) in enumerate(((0.86, 1.16), (4.14, 1.16), (0.86, 3.62), (4.14, 3.62))):
        path = [(cx + math.cos(k * TAU / 16) * 0.62, cy + math.sin(k * TAU / 16) * (0.62 if i < 2 else 0.78)) for k in range(17)]
        bd.stepping_path(path, M, 0.075)
        for q in range(3):
            a = q * TAU / 3 + i
            arc = [(cx + math.cos(a + t * 0.16) * 0.80, cy + math.sin(a + t * 0.16) * (0.80 if i < 2 else 0.98)) for t in range(7)]
            arc = [(min(max(x, 0.14), S - 0.14), min(max(y, 0.14), S - 0.14)) for (x, y) in arc]
            drift(arc, M, rng, pals[(i + q) % 4], 0.075, 0.08, 14)
    for cx in (0.86, 4.14):      # vorn Rosenrondelle mit Hecken
        ring = [(cx + math.cos(k * TAU / 20) * 0.40, 3.62 + math.sin(k * TAU / 20) * 0.52) for k in range(18)]
        curved_hedge(ring, M, 0.10, 0.036)
        lib.flowers(cx - 0.26, 3.34, cx + 0.26, 3.90, 210, 0.10, rng, ["red", "pink", "white"], 0.025)
        orn.turned(cx, 3.62, [(0, 0.10), (0.04, 0.09), (0.06, 0.05), (0.22, 0.045), (0.25, 0.07), (0.34, 0.12), (0.36, 0.13)], M["marble"], 24)
        lib.blob(cx, 3.62, 0.40, 0.11, M["foliage"], disp=0.2, subdiv=2)
        orn.blooms(cx, 3.62, 0.44, 0.12, 24, M, rng, ["pink", "white"], 0.026)
    bd.pergola(0.20, 2.24, 1.44, 2.52, M, 0.44)
    bd.pergola(3.56, 2.24, 4.80, 2.52, M, 0.44)
    for (x, y, s) in ((0.34, 0.36, 0.95), (4.66, 0.36, 0.90)):
        nature.umbrella_pine(rng, M, x, y, s)
    nature.oak(rng, M, 0.38, 4.62, 0.72)
    nature.oak(rng, M, 4.64, 4.60, 0.70, ("foliage_light", "foliage"))
    nature.blossom_tree(rng, M, 1.40, 4.66, 0.66, "petal_pink")
    nature.blossom_tree(rng, M, 3.60, 4.66, 0.66, "petal_white")
    nature.bush(rng, M, 1.36, 2.92, 0.55, "petal_white")
    nature.bush(rng, M, 3.64, 2.92, 0.55, "petal_pink")
    for (x, y) in ((1.98, 2.86), (3.02, 2.86)):
        lm.on_plinth(x, y + 1.72, M, 0.22, 0.075, 0.60, kind=int(x > 2.5) + 1)


def footbridge(p0, p1, M, rise=0.17, w=0.13):
    """Gewölbter Steg mit Geländer"""
    n = 14
    dx, dy = p1[0] - p0[0], p1[1] - p0[1]
    L = math.hypot(dx, dy)
    nx, ny = -dy / L, dx / L
    pts = [(p0[0] + dx * i / n, p0[1] + dy * i / n, 0.03 + rise * math.sin(math.pi * i / n)) for i in range(n + 1)]
    for a, b in zip(pts, pts[1:]):
        v = [(q[0] + nx * s * w, q[1] + ny * s * w, q[2] + h) for h in (0, 0.03) for q in (a, b) for s in (-1, 1)]
        lib.mesh("plank", v, [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)], M["wood_light"])
        for s in (-1, 1):
            bd.limb((a[0] + nx * s * w, a[1] + ny * s * w, a[2] + 0.15), (b[0] + nx * s * w, b[1] + ny * s * w, b[2] + 0.15), 0.011, M["wood"], 0.011)
    for q in pts[::2]:
        for s in (-1, 1):
            bd.limb((q[0] + nx * s * w, q[1] + ny * s * w, q[2]), (q[0] + nx * s * w, q[1] + ny * s * w, q[2] + 0.17), 0.010, M["wood"], 0.010)


def willow(rng, M, x, y, s=1.0):
    """Hängeweide am Wasser"""
    bd.limb((x, y, 0), (x + 0.05 * s, y, 0.42 * s), 0.060 * s, M["bark"], 0.040 * s)
    nature.branches(rng, x + 0.04 * s, y, 0.36 * s, 0.72 * s, 0.028 * s, 0.24 * s, M, 7)
    nature.canopy(rng, x + 0.04 * s, y, 0.72 * s, 0.38 * s, 0.24 * s, M, 22, ("foliage_light", "foliage_light", "foliage"), (0.085 * s, 0.12 * s))
    for k in range(34):      # hängende Ruten
        a = k * TAU / 34 + rng.uniform(-0.08, 0.08)
        r = rng.uniform(0.36, 0.50) * s
        px, py = x + 0.04 * s + math.cos(a) * r, y + math.sin(a) * r
        top, low = rng.uniform(0.62, 0.74) * s, rng.uniform(0.14, 0.32) * s
        m = 6
        for i in range(m):
            t = (i + 0.5) / m
            q = 1 + 0.12 * t
            lib.blob(x + (px - x) * q, y + (py - y) * q, top + (low - top) * t, 0.036 * s, M["foliage_light"], rz=0.070 * s, disp=0.35, subdiv=1, seed=k + i)


def pond_garden(rng, M):
    """Teichgarten: gewundener Weiher mit Insel, Steg, Weide und Schilf"""
    bd.lawn(0.0, 0.0, 3.0, 3.0, M, rng, 700)
    water = smooth([(0.62, 0.92), (1.12, 0.52), (1.72, 0.72), (2.30, 0.62), (2.62, 1.18), (2.30, 1.72), (2.44, 2.28), (1.86, 2.52), (1.34, 2.10), (0.86, 1.92), (0.50, 1.46)], 84)
    shore(water, M, rng, lilies=18, reeds=16, edge=0.034)
    lib.blob(1.86, 1.34, 0.0, 0.30, M["lawn"], rz=0.05, disp=0.12, subdiv=3)
    for k in range(18):
        a = k * TAU / 18
        lib.blob(1.86 + math.cos(a) * 0.30, 1.34 + math.sin(a) * 0.30, 0.012, 0.035, M["rock"], rz=0.025, disp=0.3, subdiv=2, seed=k)
    lib.cylinder(1.86, 1.34, 0.03, 0.08, 0.20, M["marble"], seg=32)
    for k in range(6):
        a = k * TAU / 6
        lib.column(1.86 + math.cos(a) * 0.155, 1.34 + math.sin(a) * 0.155, 0.08, 0.38, 0.018, M["marble"])
    mo.entab_ring(1.86, 1.34, 0.46, 0.155, M, 0.08, 0.06)
    orn.turned(1.86, 1.34, [(0.52, 0.20), (0.60, 0.13), (0.66, 0.04), (0.68, 0.01)], M["terracotta"], 30)
    footbridge((1.62, 1.44), (0.94, 2.10), M, 0.13, 0.095)
    path = [(0.08, 2.86), (0.42, 2.62), (0.84, 2.20), (0.62, 2.02), (0.32, 1.62), (0.34, 1.06), (0.62, 0.62), (1.10, 0.30), (1.72, 0.44), (2.36, 0.34), (2.78, 0.78), (2.84, 1.36), (2.62, 1.82), (2.74, 2.44), (2.92, 2.90)]
    bd.stepping_path(path, M, 0.080)
    willow(rng, M, 2.58, 2.04, 0.92)
    nature.umbrella_pine(rng, M, 0.34, 0.36, 0.92)
    nature.blossom_tree(rng, M, 2.70, 0.30, 0.74, "petal_pink")
    nature.oak(rng, M, 1.12, 2.70, 0.62, ("foliage_light", "foliage"))
    for (x, y, p) in ((1.72, 2.80, "petal_white"), (0.20, 2.28, "petal_pink"), (2.10, 0.20, None)):
        nature.bush(rng, M, x, y, 0.55, p)
    drift([(0.56, 2.86), (0.86, 2.74)], M, rng, ["yellow", "violet", "white"], 0.10)
    drift([(2.10, 2.72), (2.42, 2.66), (2.62, 2.80)], M, rng, ["violet", "white"], 0.09)
    drift([(0.16, 0.86), (0.14, 1.30)], M, rng, ["red", "yellow"], 0.07)
    bd.bench(1.36, 2.36, M)


def orchard(rng, M):
    """Obstwiese mit Granatapfel, Quitte und Bienenkörben"""
    bd.lawn(0.0, 0.0, 3.0, 3.0, M, rng, 900)
    for _ in range(26):      # hohes Wiesengras
        x, y = rng.uniform(0.15, 2.85), rng.uniform(0.15, 2.85)
        lib.stalks(x - 0.10, y - 0.10, x + 0.10, y + 0.10, 40, rng.uniform(0.05, 0.10), M["leaf_foliage_light"], rng, width=0.009)
        if rng.random() < 0.6:
            lib.flowers(x - 0.10, y - 0.10, x + 0.10, y + 0.10, 10, 0.07, rng, ["white", "yellow"], 0.018)
    kinds = ["fruit_red", "fruit_gold"]
    if "fruit_red" not in M:
        M["fruit_red"] = lib.mat("fruit_red", (0.72, 0.13, 0.09), rough=0.35, noise=0.2, scale=30)
        M["fruit_gold"] = lib.mat("fruit_gold", (0.90, 0.62, 0.14), rough=0.4, noise=0.2, scale=30)
    spots = ((0.52, 0.46), (1.44, 0.38), (2.40, 0.54), (0.42, 1.36), (1.30, 1.30), (2.26, 1.40), (0.60, 2.30), (1.60, 2.20), (2.52, 2.36))
    for i, (x, y) in enumerate(spots):
        x, y = x + rng.uniform(-0.05, 0.05), y + rng.uniform(-0.05, 0.05)
        if i in (1, 5):
            nature.blossom_tree(rng, M, x, y, 0.78, "petal_white")
        else:
            fruit_tree(rng, M, x, y, rng.uniform(0.88, 1.10), kinds[i % 2])
    for (x, y) in ((1.98, 2.76), (2.16, 2.70), (2.02, 2.56)):
        beehive(x, y, M)
    bd.basket(1.12, 2.62, M)
    bd.basket(1.28, 2.72, M)
    bd.limb((0.98, 1.86, 0.0), (0.80, 1.60, 0.52), 0.012, M["wood_light"], 0.012)      # Leiter
    bd.limb((1.08, 1.80, 0.0), (0.90, 1.54, 0.52), 0.012, M["wood_light"], 0.012)
    for k in range(1, 6):
        t = k / 6
        bd.limb((0.98 - 0.18 * t, 1.86 - 0.26 * t, 0.52 * t), (1.08 - 0.18 * t, 1.80 - 0.26 * t, 0.52 * t), 0.008, M["wood_light"], 0.008)


def grotto(rng, M):
    """Quellgrotte: Felsen, Wasserfall, Farn und eine Nymphe"""
    mo.own(M)
    bd.lawn(0.0, 0.0, 2.0, 2.0, M, rng, 700)
    for (x, y, r, h) in ((0.52, 0.50, 0.42, 0.62), (0.98, 0.42, 0.46, 0.92), (1.42, 0.54, 0.38, 0.66), (0.34, 0.92, 0.28, 0.40), (1.66, 0.92, 0.26, 0.42), (0.72, 0.30, 0.34, 0.80), (1.26, 0.28, 0.34, 0.74)):
        nature.boulder(rng, x, y, 0.06, r, M["rock"], h, seed=int(x * 10))
    lib.sphere(1.0, 0.86, 0.10, 0.20, M["black"], rz=0.36, seg=20, rings=12)
    water = smooth([(0.58, 1.10), (1.0, 0.94), (1.44, 1.08), (1.58, 1.42), (1.18, 1.66), (0.78, 1.60), (0.50, 1.38)], 54)
    shore(water, M, rng, lilies=7, reeds=6, edge=0.040)
    for k in range(15):      # Wasserfall in mehreren Strähnen
        u = 0.86 + 0.20 * k / 14 + rng.uniform(-0.01, 0.01)
        pts = [(u, 0.80 + 0.30 * t, 0.74 - 0.72 * t * t) for t in [i / 8 for i in range(9)]]
        for p, q in zip(pts, pts[1:]):
            bd.limb(p, q, 0.008 + 0.004 * (k % 3), M["spray"], 0.012)
    for i in range(10):
        lib.blob(0.90 + rng.uniform(-0.06, 0.16), 1.12 + rng.uniform(-0.03, 0.05), 0.02, 0.035, M["spray"], rz=0.022, disp=0.4, subdiv=2, seed=i)
    for i in range(16):      # Efeu und Farn auf den Felsen
        a = rng.uniform(0, 1)
        x, y = 0.24 + 1.5 * a, rng.uniform(0.30, 0.92)
        z = 0.30 + 0.45 * math.sin(math.pi * a) * rng.uniform(0.5, 1.1)
        lib.blob(x, y, z, rng.uniform(0.05, 0.10), M[rng.choice(["foliage", "foliage_light", "foliage_dark"])], rz=0.06, disp=0.35, subdiv=2, seed=i)
    for (x, y) in ((0.36, 1.30), (1.72, 1.24), (0.62, 1.78), (1.44, 1.78)):
        lib.stalks(x - 0.08, y - 0.08, x + 0.08, y + 0.08, 60, 0.13, M["leaf_foliage"], rng, width=0.020)
    lib.box(1.48, 1.20, 0, 1.66, 1.38, 0.16, M["rock"], bevel=0.02)
    orn.statue(1.57, 1.29, 0.16, M["marble"], 0.78, facing=(-0.7, 0.7), long=True, sleeves=False, hair="bun", sash="x", hands=((0.10, -0.07, 0.30), (0.10, 0.05, 0.27)))
    nature.cypress(rng, M, 0.18, 0.24, 1.02, 0.09)
    nature.cypress(rng, M, 1.84, 0.26, 0.92, 0.09)
    nature.bush(rng, M, 0.24, 1.68, 0.55, "petal_pink")
    nature.bush(rng, M, 1.80, 1.76, 0.42, "petal_white")
    bd.bench(1.0, 1.84, M)


def copse(rng, M):
    """Baumgruppe: drei alte Bäume mit Unterholz, wie zufällig stehen geblieben"""
    nature.oak(rng, M, 0.72, 0.70, 1.08)
    nature.umbrella_pine(rng, M, 1.46, 0.62, 0.96)
    nature.oak(rng, M, 1.24, 1.44, 0.86, ("foliage_light", "foliage", "foliage"))
    nature.cypress(rng, M, 0.42, 1.38, 1.05, 0.105)
    for (x, y, p) in ((1.72, 1.36, "petal_white"), (0.76, 1.70, None), (0.24, 0.34, None)):
        nature.bush(rng, M, x, y, 0.60, p)
    for i in range(16):
        a, r = i * 2.4, 0.86 * math.sqrt((i + 0.5) / 16)
        x, y = 1 + math.cos(a) * r, 1 + math.sin(a) * r
        lib.stalks(x - 0.09, y - 0.09, x + 0.09, y + 0.09, 46, rng.uniform(0.07, 0.14), M["leaf_foliage_light" if i % 3 else "leaf_grass"], rng, width=0.010)
        if i % 4 == 1:
            lib.flowers(x - 0.08, y - 0.08, x + 0.08, y + 0.08, 14, 0.08, rng, ["white", "violet"], 0.02)
    nature.boulder(rng, 1.62, 1.66, 0.03, 0.12, M["rock"], 0.10)
    nature.boulder(rng, 1.44, 1.76, 0.02, 0.08, M["rock"], 0.06)


# ================================================================ Einzelfelder
def round_patch(cx, cy, r, rng, n, squash=1.0):
    """Zufällige Punkte in einem unregelmäßigen Rund"""
    ph = rng.uniform(0, TAU)
    out = []
    for i in range(n):
        a = i * 2.39996
        q = math.sqrt((i + 0.5) / n) * r * (1 + 0.16 * math.sin(a * 2 + ph) + 0.10 * math.sin(a * 3 - ph))
        out.append((cx + math.cos(a) * q, cy + math.sin(a) * q * squash))
    return out


def meadow(rng, M):
    """Blumenwiese: Gräser und Blüten ohne Rand, Felder wachsen zusammen"""
    pal = [["red", "yellow", "white"], ["violet", "white", "pink"]][lib.VARIANT % 2]
    for i, (x, y) in enumerate(round_patch(0.5, 0.5, 0.52, rng, 34)):
        lib.stalks(x - 0.09, y - 0.09, x + 0.09, y + 0.09, 26, rng.uniform(0.06, 0.13), M["leaf_foliage_light" if i % 3 else "leaf_grass"], rng, width=0.009)
        lib.flowers(x - 0.08, y - 0.08, x + 0.08, y + 0.08, 8, rng.uniform(0.08, 0.13), rng, [pal[i % 3], pal[0]], 0.020)


def flowerbed(rng, M):
    """Blumenbeet in Nierenform mit einem Kranz aus Feldsteinen"""
    pal = [["red", "yellow", "white"], ["violet", "pink", "white"]][lib.VARIANT % 2]
    s = 1 if lib.VARIANT % 2 == 0 else -1
    ctrl = [(0.5 + s * (x - 0.5), y) for (x, y) in ((0.12, 0.40), (0.34, 0.12), (0.70, 0.14), (0.90, 0.44), (0.84, 0.80), (0.56, 0.88), (0.42, 0.68), (0.18, 0.66))]
    rim = smooth(ctrl, 34)
    lib.mesh("bed", [(x, y, 0.022) for (x, y) in rim], [tuple(range(len(rim)))], M["soil_dark"], recalc=False)
    for i, (x, y) in enumerate(rim):
        r = rng.uniform(0.026, 0.040)
        lib.blob(x, y, 0.014, r, M["travertine"], rz=r * 0.8, disp=0.25, subdiv=2, seed=i)
    cx, cy = sum(p[0] for p in rim) / len(rim), sum(p[1] for p in rim) / len(rim)
    for (k, col) in ((0.80, [pal[0], pal[2]]), (0.52, [pal[1], pal[0], pal[2]]), (0.22, [pal[2], pal[1]])):      # die Farben laufen ineinander
        for (x, y) in rim:
            u, v = cx + (x - cx) * k, cy + (y - cy) * k
            lib.flowers(u - 0.05, v - 0.05, u + 0.05, v + 0.05, 9, 0.075 + 0.05 * (1 - k), rng, col, 0.021)


def hedge_tile(rng, M):
    """Buchsbaumgruppe aus Kugeln und Kissen statt gerader Reihen"""
    s = 1 if lib.VARIANT % 2 == 0 else -1
    for i, (x, y, r) in enumerate(((0.24, 0.26, 0.15), (0.52, 0.20, 0.12), (0.76, 0.34, 0.16), (0.34, 0.55, 0.13), (0.62, 0.60, 0.17), (0.84, 0.72, 0.12), (0.24, 0.80, 0.15), (0.52, 0.85, 0.11))):
        lib.blob(0.5 + s * (x - 0.5), y, r * 0.62, r, M["foliage" if i % 3 else "foliage_light"], rz=r * 0.86, disp=0.10, subdiv=3, seed=i)
    for (x, y) in round_patch(0.5, 0.5, 0.46, rng, 14):
        lib.stalks(x - 0.07, y - 0.07, x + 0.07, y + 0.07, 24, 0.05, M["leaf_grass"], rng, width=0.010)


CATALOG = {"horti": (horti, 5), "pond_garden": (pond_garden, 3), "orchard": (orchard, 3), "grotto": (grotto, 2), "copse": (copse, 2)}
VARIED = {"meadow": meadow, "flowerbed": flowerbed, "hedge": hedge_tile}
