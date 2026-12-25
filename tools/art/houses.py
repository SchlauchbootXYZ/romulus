"""Wohnhäuser der Plebejer (2×2) und Villen der Patrizier (3×3).

Jede Ausbaustufe hat sechs Grundrisse, ab der Hütte drei weitere mit Anbauten (Villen vier), jeder davon wird in vier Ausrichtungen gerendert. Die Häuser
reichen bis an den Rand der Grundfläche, damit sie ohne Lücke an der Straße stehen; Fenster haben alle vier Seiten."""
import math
import random
import numpy as np
import lib
import materials as mt


def stakes(x0, y0, x1, y1, M):
    for (x, y) in [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]:
        lib.box(x - 0.025, y - 0.025, 0, x + 0.025, y + 0.025, 0.22, M["wood"], bevel=0.005)
    # Seile
    r = 0.006
    lib.box(x0, y1 - r, 0.17, x1, y1 + r, 0.18, M["canvas"], bevel=0)
    lib.box(x1 - r, y0, 0.17, x1 + r, y1, 0.18, M["canvas"], bevel=0)
    lib.box(x0, y0 - r, 0.17, x1, y0 + r, 0.18, M["canvas"], bevel=0)
    lib.box(x0 - r, y0, 0.17, x0 + r, y1, 0.18, M["canvas"], bevel=0)


def sign(x, y, M):
    lib.box(x - 0.02, y - 0.02, 0, x + 0.02, y + 0.02, 0.4, M["wood"])
    lib.box(x - 0.015, y - 0.16, 0.26, x + 0.03, y + 0.16, 0.4, M["wood_light"])


def pitched_tent(x, y, w, d, h, M, cloth, axis):
    """Zelt aus durchhängenden Bahnen über zwei Stangen, mit Spannseilen, Heringen und aufgeschlagenem Eingang."""
    import walkers
    R = walkers.Rig(x, y)
    L, B = (w, d) if axis == "x" else (d, w)      # Länge entlang des Firsts, Breite quer dazu
    L, B = L / 2 - 0.05, B / 2 - 0.03

    def at(u, v, z):      # u entlang des Firsts, v quer dazu
        return (u, v, z) if axis == "x" else (v, u, z)

    def side(k, t, q):
        """k = -1/1 Seite, t = -1..1 entlang des Firsts, q = 0 First .. 1 Saum"""
        ridge = h - 0.030 * (1 - t * t)
        hang = 0.055 * h * math.sin(math.pi * q) * (1.15 - 0.4 * t * t)
        pull = abs(math.sin((t + 1) * math.pi * 2))      # der Saum hängt zwischen den Heringen durch
        fold = 0.006 * math.sin(t * 31 + q * 3) * q
        z = ridge * (1 - q) - hang + 0.012 + 0.022 * pull * q
        return at(t * L * (1 + 0.05 * q), k * (B * q + 0.004 + fold), max(z, 0.006))

    n, m = 48, 14
    for k in (-1, 1):
        v = [R.p(*side(k, -1 + 2 * i / n, j / m)) for j in range(m + 1) for i in range(n + 1)]
        f = [(j * (n + 1) + i, j * (n + 1) + i + 1, (j + 1) * (n + 1) + i + 1, (j + 1) * (n + 1) + i) for j in range(m) for i in range(n)]
        lib.mesh("tent", v, f, M[cloth], smooth=True, recalc=False)
        for i in range(1, 5):      # Nähte der Bahnen
            t = -1 + 2 * i / 5
            R.tube([tuple(np.add(side(k, t, q), at(0, k * 0.002, 0.003))) for q in np.linspace(0, 1, 9)], 0.0035, M[cloth], seg=5)
        R.tube([tuple(np.add(side(k, t, 1.0), (0, 0, 0.002))) for t in np.linspace(-1, 1, 41)], 0.0055, M["canvas"], seg=5)
        for i in range(5):      # Seile und Heringe
            t = -1 + i / 2
            a = side(k, t, 0.97)
            b = at(t * L * 1.10, k * (B + 0.075), 0.0)
            R.tube([a, b], 0.0032, M["canvas"], seg=5)
            R.tube([tuple(np.add(b, at(0, k * 0.012, 0.028))), tuple(np.add(b, at(0, -k * 0.006, -0.01)))], 0.0055, M["wood"], seg=6)
    R.tube([at(t * L * 1.02, 0, h - 0.030 * (1 - t * t) + 0.004) for t in np.linspace(-1, 1, 15)], 0.008, M[cloth], seg=8)
    for e in (-1, 1):      # Stirnseiten: vorn offen mit aufgeschlagenen Bahnen, hinten geschlossen
        R.tube([at(e * (L - 0.012), 0, 0), at(e * (L - 0.004), 0, h + 0.055)], 0.0115, M["wood"], seg=9)
        R.tube([at(e * L, 0, h + 0.02), at(e * (L + 0.20), 0, 0.0)], 0.0032, M["canvas"], seg=5)
        R.tube([at(e * (L + 0.215), 0, 0.030), at(e * (L + 0.195), 0, -0.01)], 0.0055, M["wood"], seg=6)
        inner = [R.p(*at(e * (L - 0.05), v, z)) for v, z in ((-B * 0.93, 0.004), (B * 0.93, 0.004), (0, h * 0.95))]
        lib.mesh("dark", inner, [(0, 1, 2)], M["black"], recalc=False)
        for k in (-1, 1):
            rows = []
            for j in range(13):
                q = j / 12
                edge = B * q * 0.985
                gap = (0.34 if e > 0 else 0.03) * q ** 0.8      # so weit steht der Eingang offen
                hem = side(k, float(e), q)[2] - 0.004
                rows.append([R.p(*at(e * (L - 0.006 + 0.010 * math.sin(i * 1.9) * q + (0.05 * (1 - i / 10) * q if e > 0 else 0)), k * (edge * (gap + (1 - gap) * i / 10)), hem)) for i in range(11)])
            v = [c for r_ in rows for c in r_]
            f = [(j * 11 + i, j * 11 + i + 1, (j + 1) * 11 + i + 1, (j + 1) * 11 + i) for j in range(12) for i in range(10)]
            lib.mesh("tent", v, f, M[cloth], smooth=True, recalc=False)
    # Flicken auf der Bahn
    k = 1
    patch = [tuple(np.add(side(k, t, q), at(0, 0.004, 0.004))) for t, q in ((-0.42, 0.42), (-0.20, 0.40), (-0.18, 0.62), (-0.40, 0.65))]
    lib.mesh("patch", [R.p(*c) for c in patch], [(0, 1, 2, 3)], M["ochre_cloth" if cloth != "ochre_cloth" else "canvas"], recalc=False)


def tent(x, y, w, d, h, M, cloth="canvas", axis="x"):
    if lib.HD:
        return pitched_tent(x, y, w, d, h, M, cloth, axis)
    if axis == "x":
        v = [(x - w / 2, y - d / 2, 0), (x + w / 2, y - d / 2, 0), (x + w / 2, y, h), (x - w / 2, y, h),
             (x - w / 2, y + d / 2, 0), (x + w / 2, y + d / 2, 0)]
        f = [(0, 1, 2, 3), (3, 2, 5, 4), (0, 3, 4), (1, 5, 2)]
    else:
        v = [(x - w / 2, y - d / 2, 0), (x - w / 2, y + d / 2, 0), (x, y + d / 2, h), (x, y - d / 2, h),
             (x + w / 2, y - d / 2, 0), (x + w / 2, y + d / 2, 0)]
        f = [(1, 0, 3, 2), (2, 3, 4, 5), (0, 4, 3), (1, 2, 5)]
    lib.mesh("tent", v, f, M[cloth])
    # Eingangsdunkel
    if axis == "x":
        lib.box(x + w / 2 - 0.005, y - 0.05, 0, x + w / 2 + 0.006, y + 0.05, h * 0.55, M["black"], bevel=0)


def campfire(x, y, M):
    for i in range(7):
        a = i / 7 * math.tau
        lib.blob(x + math.cos(a) * 0.07, y + math.sin(a) * 0.07, 0.015, 0.025, M["stone"], disp=0.3, subdiv=1)
    if lib.HD:
        import walkers
        R = walkers.Rig(x, y)
        for i in range(5):      # angekohlte Scheite, dazwischen züngelt es
            a = i * 1.257 + 0.3
            R.tube([(math.cos(a) * 0.052, math.sin(a) * 0.052, 0.008), (-math.cos(a) * 0.006, -math.sin(a) * 0.006, 0.048)], 0.0095, M["wood_dark"], seg=7)
        for i, (f, r, h, q) in enumerate(((0, 0, 0.105, 0.017), (0.016, 0.010, 0.075, 0.012), (-0.014, 0.012, 0.068, 0.012), (0.002, -0.017, 0.080, 0.013))):
            R.tube([(f, r, 0.012), (f + 0.004, r, h * 0.35), (f - 0.004, r + 0.003, h * 0.7), (f + 0.003, r, h)], [q * 0.7, q, q * 0.55, 0.001], M["fire"], seg=8)
        return
    lib.cone(x, y, 0.0, 0.09, 0.04, M["fire"], seg=6)


def round_hut(x, y, r, M, wall="mud"):
    lib.cylinder(x, y, 0, 0.32, r, M[wall], seg=14)
    lib.cone(x, y, 0.3, 0.72, r + 0.08, M["straw"], seg=14)
    # Tür
    a = math.radians(30)
    lib.box(x + r * math.cos(a) - 0.01, y + r * math.sin(a) - 0.06, 0, x + r * math.cos(a) + 0.02, y + r * math.sin(a) + 0.06, 0.22,
            M["wood_dark"], bevel=0)


def fence(points, M, h=0.14):
    for i in range(len(points) - 1):
        (x0, y0), (x1, y1) = points[i], points[i + 1]
        n = max(2, int(math.hypot(x1 - x0, y1 - y0) / 0.12))
        for k in range(n + 1):
            t = k / n
            x = x0 + (x1 - x0) * t
            y = y0 + (y1 - y0) * t
            lib.box(x - 0.012, y - 0.012, 0, x + 0.012, y + 0.012, h, M["wood"], bevel=0)
        lib.box(min(x0, x1) - 0.008, min(y0, y1) - 0.008, h * 0.6, max(x0, x1) + 0.008, max(y0, y1) + 0.008, h * 0.7, M["wood"], bevel=0)


def windows_y(x0, x1, y, z, count, M, w=0.1, h=0.14):
    for i in range(count):
        cx = x0 + (x1 - x0) * (i + 0.5) / count
        lib.window(cx, y, z, w, h, "+y", M["wood_dark"])


def windows_x(y0, y1, x, z, count, M, w=0.1, h=0.14):
    for i in range(count):
        cy = y0 + (y1 - y0) * (i + 0.5) / count
        lib.window(x, cy, z, w, h, "+x", M["wood_dark"])


def door_y(x, y, M, w=0.14, h=0.28):
    lib.door(x, y, w, h, "+y")


def door_x(x, y, M, w=0.14, h=0.28):
    lib.door(x, y, w, h, "+x")


def amphora(x, y, M, s=1.0):
    lib.blob(x, y, 0.07 * s, 0.045 * s, M["terracotta"], rz=0.07 * s, disp=0, subdiv=2)
    lib.cylinder(x, y, 0.12 * s, 0.16 * s, 0.018 * s, M["terracotta"], seg=8)


def sack(x, y, M):
    lib.blob(x, y, 0.05, 0.05, M["canvas"], rz=0.06, disp=0.2, subdiv=2)


def crate(x, y, M, s=0.08):
    lib.box(x - s, y - s, 0, x + s, y + s, s * 1.6, M["wood_light"], bevel=0.008)


def potted_plant(x, y, M):
    lib.cylinder(x, y, 0, 0.06, 0.035, M["terracotta"], seg=8, r_top=0.045)
    lib.blob(x, y, 0.1, 0.06, M["foliage"], disp=0.4, subdiv=2)


# ------------------------------------------------------------------ Baukasten
SKINS = 9
VILLA_SKINS = 4
FLOOR = 0.43


class Look:
    """Farben und Zufall eines Hauses."""

    def __init__(self, rng, M, wall, roof="tiles", trim="stone"):
        self.rng, self.M, self.wall, self.roof, self.trim = rng, M, wall, roof, trim


def side_u(rect, side):
    x0, y0, x1, y1 = rect
    return (x0, x1) if side in ("+y", "-y") else (y0, y1)


def side_xy(rect, side, u):
    x0, y0, x1, y1 = rect
    return {"+y": (u, y1), "-y": (u, y0), "+x": (x1, u), "-x": (x0, u)}[side]


def facade(L, rect, z, sides=("+x", "+y", "-x", "-y"), w=0.095, h=0.15, pitch=0.33, gaps=(), miss=0.10):
    """Fensterreihe auf den genannten Seiten; gaps = [(Seite, u0, u1)] bleibt frei (Türen, Läden)."""
    for side in sides:
        a, b = side_u(rect, side)
        n = max(1, int((b - a) / pitch))
        for i in range(n):
            u = a + (b - a) * (i + 0.5) / n
            if any(s == side and g0 - w < u < g1 + w for (s, g0, g1) in gaps) or L.rng.random() < miss:
                continue
            x, y = side_xy(rect, side, u)
            lib.window(x, y, z, w, h * (0.9 + 0.2 * (L.rng.random() < 0.3)), side, L.M["wood_dark"])


def block(L, x0, y0, x1, y1, floors=1, roof="gx", rh=None, wall=None, tiles=None, gaps=(), shop=False, h=None, windows=True):
    """Baukörper mit Fenstern auf allen Seiten. roof: gx/gy Satteldach, hip Walmdach, flat Dachterrasse."""
    M, r = L.M, (x0, y0, x1, y1)
    wall = M[wall or L.wall]
    tiles = M[tiles or L.roof]
    H = h or (0.12 + floors * FLOOR)
    if floors >= 2 and shop:
        lib.box(x0, y0, 0, x1, y1, FLOOR, M["brick"])
        lib.box(x0, y0, FLOOR, x1, y1, H, wall)
        lib.box(x0 - 0.018, y0 - 0.018, FLOOR - 0.01, x1 + 0.018, y1 + 0.018, FLOOR + 0.025, M[L.trim])
    else:
        lib.walls(x0, y0, x1, y1, H, wall, rafters=roof != "flat")
    if floors >= 3:
        for f in range(2, floors):
            z = f * FLOOR
            lib.box(x0 - 0.012, y0 - 0.012, z, x1 + 0.012, y1 + 0.012, z + 0.022, M[L.trim])
    if lib.HD and h is None or lib.HD and H >= 0.48:
        if not (floors >= 2 and shop):
            # farbiger Sockel mit hellem Trennstrich, wie an pompejanischen Häusern
            lib.box(x0 - 0.008, y0 - 0.008, 0.07, x1 + 0.008, y1 + 0.008, 0.155, M["plaster_red" if L.wall != "plaster_red" else "plaster_ochre"], bevel=0.002)
            lib.box(x0 - 0.011, y0 - 0.011, 0.150, x1 + 0.011, y1 + 0.011, 0.162, M["plaster_white"], bevel=0.002)
        if floors >= 2:
            lib.cornice(x0, y0, x1, y1, H - 0.045, M[L.trim], out=0.034, h=0.045)
    if windows:
        for f in range(floors):
            if f == 0 and shop:
                continue
            facade(L, r, f * FLOOR + 0.19, gaps=gaps if f == 0 else (), w=0.095 if floors < 4 else 0.085, pitch=0.33 if floors < 4 else 0.30)
    w, d = x1 - x0, y1 - y0
    if roof == "none":
        pass
    elif roof == "gx":
        lib.gable_roof(x0, y0, x1, y1, H, rh or d * 0.30, tiles, axis="x", over=0.06, gable_mat=wall)
    elif roof == "gy":
        lib.gable_roof(x0, y0, x1, y1, H, rh or w * 0.30, tiles, axis="y", over=0.06, gable_mat=wall)
    elif roof == "hip":
        lib.hip_roof(x0, y0, x1, y1, H, rh or min(w, d) * 0.26, tiles, over=0.06)
    else:
        terrace(L, r, H)
    return H


def terrace(L, r, H):
    """Flachdach mit Brüstung und Dachgarten."""
    M = L.M
    x0, y0, x1, y1 = r
    lib.box(x0 - 0.02, y0 - 0.02, H, x1 + 0.02, y1 + 0.02, H + 0.03, M["travertine"])
    for (a, b, c, d) in [(x0, y0, x1, y0 + 0.035), (x0, y1 - 0.035, x1, y1), (x0, y0, x0 + 0.035, y1), (x1 - 0.035, y0, x1, y1)]:
        lib.box(a, b, H + 0.03, c, d, H + 0.13, M[L.wall])
        lib.box(a - 0.01, b - 0.01, H + 0.13, c + 0.01, d + 0.01, H + 0.15, M[L.trim])
    for k in range(L.rng.randint(2, 4)):
        plant(L.rng.uniform(x0 + 0.1, x1 - 0.1), L.rng.uniform(y0 + 0.1, y1 - 0.1), M, H + 0.03)
    if x1 - x0 > 0.55 and y1 - y0 > 0.55:
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        for (a, b) in [(-1, -1), (1, -1), (-1, 1), (1, 1)]:
            lib.box(cx + a * 0.2 - 0.012, cy + b * 0.2 - 0.012, H, cx + a * 0.2 + 0.012, cy + b * 0.2 + 0.012, H + 0.32, M["wood"], bevel=0)
        z = H + 0.32
        lib.mesh("awning", [(cx - 0.24, cy - 0.24, z + 0.03), (cx + 0.24, cy - 0.24, z + 0.03), (cx + 0.24, cy + 0.24, z - 0.02), (cx - 0.24, cy + 0.24, z - 0.02)],
                 [(0, 1, 2, 3)], M[L.rng.choice(["canvas_red", "cloth_blue", "cloth_yellow", "cloth_green"])], recalc=False)


def plant(x, y, M, z=0.0):
    lib.cylinder(x, y, z, z + 0.06, 0.032, M["terracotta"], seg=12, r_top=0.042)
    lib.blob(x, y, z + 0.11, 0.058, M["foliage"], disp=0.3, subdiv=2)


def shops(L, rect, side, count):
    """Tabernae: offene Läden mit Theke, Ware und Markise."""
    M = L.M
    a, b = side_u(rect, side)
    n = (b - a) / count
    for i in range(count):
        u = a + n * (i + 0.5)
        x, y = side_xy(rect, side, u)
        w = min(0.19, n * 0.36)
        lib.wall_box(x, y, -w, w, -0.05, 0.004, 0, 0.32, side, M["black"])
        for q in (-w - 0.02, w):
            lib.wall_box(x, y, q, q + 0.02, -0.01, 0.02, 0, 0.33, side, M["wood"])
        lib.wall_box(x, y, -w - 0.03, w + 0.03, -0.01, 0.025, 0.32, 0.35, side, M["wood"])
        lib.wall_box(x, y, -w, w * 0.35, -0.02, 0.035, 0, 0.13, side, M["wood_light"])
        for k in range(4):
            px, py = side_xy(rect, side, u - w * 0.8 + k * w * 0.32)
            lib.blob(px, py, 0.15, 0.024, M[L.rng.choice(["terracotta", "cabbage_fruit", "cloth_yellow", "grape", "canvas"])], disp=0.1, subdiv=1)
        if L.rng.random() < 0.75:
            awning(L, rect, side, u, w + 0.03, 0.38)


def awning(L, rect, side, u, w, z, depth=0.13):
    v = []
    s = 1 if side[0] == "+" else -1
    for (du, d, dz) in [(-w, 0, 0), (w, 0, 0), (w, depth, -0.07), (-w, depth, -0.07)]:
        x, y = side_xy(rect, side, u + du)
        v.append((x, y + s * d, z + dz) if side[1] == "y" else (x + s * d, y, z + dz))
    lib.mesh("awning", v, [(0, 1, 2, 3)], L.M[L.rng.choice(["canvas_red", "cloth_blue", "cloth_yellow", "cloth_green", "canvas"])], recalc=False)


def front_door(L, rect, side, u, w=0.15, h=0.29):
    x, y = side_xy(rect, side, u)
    lib.door(x, y, w, h, side)


def balcony(L, rect, side, u0, u1, z):
    """Holzbalkon auf Kragbalken mit Geländer und Blumentöpfen."""
    M = L.M
    x, y = side_xy(rect, side, (u0 + u1) / 2)
    w = (u1 - u0) / 2
    d = 0.11
    lib.wall_box(x, y, -w, w, 0, d, z, z + 0.025, side, M["wood"])
    lib.wall_box(x, y, -w, w, d - 0.012, d, z + 0.13, z + 0.145, side, M["wood_dark"])
    n = max(3, int(2 * w / 0.055))
    for i in range(n + 1):
        u = -w + 2 * w * i / n
        lib.wall_box(x, y, u - 0.005, u + 0.005, d - 0.010, d - 0.002, z + 0.02, z + 0.135, side, M["wood"])
    for u in (-w + 0.03, 0, w - 0.03):
        lib.wall_box(x, y, u - 0.012, u + 0.012, 0, d * 0.8, z - 0.04, z, side, M["wood_dark"])
    for k in range(L.rng.randint(1, 3)):
        px, py = side_xy(rect, side, L.rng.uniform(u0 + 0.05, u1 - 0.05))
        s = 1 if side[0] == "+" else -1
        px, py = (px, py + s * d * 0.55) if side[1] == "y" else (px + s * d * 0.55, py)
        lib.blob(px, py, z + 0.07, 0.036, M["foliage"], disp=0.2, subdiv=2)
        lib.scatter_leaves(px, py, z + 0.08, 0.036, 0.036, 0.034, 0.014, M[L.rng.choice(["petal_red", "petal_pink", "petal_white"])], 0.9, 0.5, seed=k * 7)


def ivy(L, rect, side, u, w, h):
    """Wein oder Efeu an der Wand."""
    x, y = side_xy(rect, side, u)
    for k in range(7):
        t = k / 6
        z = h * (0.12 + 0.86 * t)
        du = L.rng.uniform(-w, w) * (0.35 + 0.65 * t)
        a, b = (x + du, y) if side[1] == "y" else (x, y + du)
        rx, ry = (0.085, 0.022) if side[1] == "y" else (0.022, 0.085)
        lib.scatter_leaves(a, b, z, rx, ry, 0.085, 0.022, L.M["leaf_foliage"], 0.7, 1.3, seed=k * 3 + int(u * 50))


def chimney(L, x, y, z):
    lib.box(x - 0.045, y - 0.045, z - 0.30, x + 0.045, y + 0.045, z, L.M["brick"])
    lib.box(x - 0.055, y - 0.055, z, x + 0.055, y + 0.055, z + 0.02, L.M["stone"])


def stairs(L, x0, y0, run, rise, w, M, axis="x"):
    """Außentreppe."""
    n = 7
    for i in range(n):
        a = i / n * run
        h = rise * (i + 1) / n
        if axis == "x":
            lib.box(x0 + a, y0, 0, x0 + a + run / n, y0 + w, h, M["stone"], bevel=0.003)
        else:
            lib.box(x0, y0 + a, 0, x0 + w, y0 + a + run / n, h, M["stone"], bevel=0.003)


def laundry(L, x0, y0, x1, y1, z=0.34):
    M = L.M
    for (x, y) in [(x0, y0), (x1, y1)]:
        lib.box(x - 0.012, y - 0.012, 0, x + 0.012, y + 0.012, z + 0.02, M["wood"], bevel=0)
    lib.mesh("line", [(x0, y0, z), (x1, y1, z), (x1, y1, z + 0.004), (x0, y0, z + 0.004)], [(0, 1, 2, 3)], M["canvas"], recalc=False)
    n = 4
    for i in range(n):
        t0, t1 = (i + 0.15) / n, (i + 0.8) / n
        d = L.rng.uniform(0.10, 0.17)
        a = (x0 + (x1 - x0) * t0, y0 + (y1 - y0) * t0)
        b = (x0 + (x1 - x0) * t1, y0 + (y1 - y0) * t1)
        lib.mesh("cloth", [(a[0], a[1], z), (b[0], b[1], z), (b[0] + 0.01, b[1] + 0.01, z - d), (a[0] + 0.01, a[1] + 0.01, z - d)], [(0, 1, 2, 3)],
                 M[["cloth_white", "canvas_red", "cloth_blue", "cloth_yellow", "cloth_white"][(i + L.rng.randint(0, 4)) % 5]], recalc=False)


def patch(L, x0, y0, x1, y1):
    """Gemüsebeet am Haus."""
    M = L.M
    lib.ground_plane(x0, y0, x1, y1, M["field"], z=0.004)
    n = max(2, int((y1 - y0) / 0.12))
    for r in range(n):
        y = y0 + (y1 - y0) * (r + 0.5) / n
        m = max(2, int((x1 - x0) / 0.11))
        for i in range(m):
            x = x0 + (x1 - x0) * (i + 0.5) / m
            if r % 2:
                lib.rosette(x, y, 0.055, M["leaf_cabbage"], L.rng, 12)
            else:
                lib.stalks(x - 0.03, y - 0.02, x + 0.03, y + 0.02, 12, 0.09, M["leaf_foliage"], L.rng, width=0.010)


def clutter(L, spots):
    """Hausrat vor der Tür."""
    M = L.M
    for (x, y) in spots:
        k = L.rng.randrange(6)
        if k == 0:
            amphora(x, y, M)
            amphora(x + 0.09, y + 0.02, M, 0.85)
        elif k == 1:
            sack(x, y, M)
            sack(x + 0.08, y - 0.03, M)
        elif k == 2:
            crate(x, y, M, 0.05)
        elif k == 3:
            plant(x, y, M)
        elif k == 4:
            lib.cylinder(x, y, 0, 0.13, 0.05, M["wood"], seg=14)
            lib.cylinder(x, y, 0.03, 0.04, 0.052, M["iron"], seg=14)
            lib.cylinder(x, y, 0.10, 0.11, 0.052, M["iron"], seg=14)
        else:
            lib.box(x - 0.11, y - 0.035, 0.05, x + 0.11, y + 0.035, 0.07, M["wood_light"], bevel=0.003)
            for q in (-0.08, 0.08):
                lib.box(x + q - 0.012, y - 0.03, 0, x + q + 0.012, y + 0.03, 0.05, M["wood"], bevel=0)


def little_tree(L, x, y, s=0.6):
    import nature
    k = L.rng.randrange(4)
    if k == 0:
        nature.olive_tree(L.rng, L.M, x, y, s)
    elif k == 1:
        nature.cypress(L.rng, L.M, x, y, 0.9 * s + 0.2, 0.08)
    elif k == 2:
        nature.oak(L.rng, L.M, x, y, s * 0.8)
    else:
        nature.blossom_tree(L.rng, L.M, x, y, s * 0.8, L.rng.choice(["petal_pink", "petal_white"]))


def grass_edge(L, x0, y0, x1, y1, n=120):
    lib.stalks(x0, y0, x1, y1, n, 0.05, L.M["leaf_grass"], L.rng, width=0.011)


def look(rng, M, k, lvl):
    walls = ["plaster_ochre", "plaster", "plaster_rose", "plaster_white", "plaster_red", "plaster_yellow", "plaster_grey"]
    roofs = ["tiles", "tiles_light", "tiles_dark", "tiles", "tiles_brown", "tiles_light"]
    return Look(rng, M, walls[(k * 2 + lvl) % len(walls)], roofs[(k + lvl) % len(roofs)], ["stone", "travertine"][k % 2])


# ------------------------------------------------------------------ Plebejer
def pleb_0(L, k):
    M = L.M
    lib.ground_plane(0.02, 0.02, 1.98, 1.98, M["dirt"])
    stakes(0.12, 0.12, 1.88, 1.88, M)
    sign(1.7, 1.75, M)


def pleb_1(L, k):
    M, rng = L.M, L.rng
    lib.ground_plane(0, 0, 2, 2, M["dirt"])
    plans = [[(0.55, 0.6, 0.75, 0.6, "x"), (1.4, 1.25, 0.6, 0.75, "y")], [(1.35, 0.5, 0.75, 0.6, "x"), (0.55, 1.3, 0.6, 0.8, "y"), (1.5, 1.45, 0.5, 0.5, "x")],
             [(0.95, 0.75, 1.1, 0.8, "x")], [(0.5, 0.5, 0.6, 0.6, "y"), (1.3, 0.55, 0.65, 0.55, "x"), (0.6, 1.4, 0.7, 0.55, "x")],
             [(0.7, 0.9, 0.8, 1.1, "y"), (1.5, 0.5, 0.5, 0.55, "x")], [(1.3, 1.3, 0.8, 0.8, "x"), (0.45, 0.55, 0.55, 0.65, "y")]][k]
    for i, (x, y, w, d, ax) in enumerate(plans):
        tent(x, y, w, d, 0.40 + 0.06 * (max(w, d) > 0.75), M, ["canvas", "canvas_red", "canvas", "ochre_cloth", "canvas"][(i + k) % 5], ax)
    fx, fy = [(1.35, 0.5), (0.7, 0.55), (1.1, 1.55), (1.3, 1.35), (1.35, 1.45), (1.35, 0.55)][k]
    campfire(fx, fy, M)
    clutter(L, [(0.35, 1.7), (1.75, 0.95), (0.2, 1.0), (1.2, 1.85)][k % 2:k % 2 + 3])
    if k % 2:
        laundry(L, 0.15, 1.75, 0.95, 1.85)
    grass_edge(L, 0.0, 0.0, 2.0, 0.15)
    grass_edge(L, 0.0, 0.0, 0.15, 2.0)


def pleb_2(L, k):
    M = L.M
    lib.ground_plane(0, 0, 2, 2, M["dirt"])
    wall = ["mud", "stone", "mud", "wood", "mud", "stone"][k]
    if k in (0, 2, 4):
        for (x, y, r) in [[(0.55, 0.55, 0.40), (1.42, 1.30, 0.34)], None, [(0.95, 0.80, 0.52)], None, [(0.5, 1.3, 0.36), (1.35, 0.55, 0.40), (1.5, 1.45, 0.24)]][k]:
            round_hut(x, y, r, M, wall)
    else:
        for (x0, y0, x1, y1, ax) in [None, [(0.15, 0.15, 1.25, 0.95, "gx"), (1.2, 1.05, 1.85, 1.8, "gy")], None, [(0.2, 0.3, 1.1, 1.6, "gy")], None,
                                     [(0.6, 0.12, 1.88, 0.95, "gx"), (0.12, 1.15, 0.85, 1.88, "gy")]][k]:
            block(L, x0, y0, x1, y1, 1, ax, 0.34, wall, "straw", h=0.36, windows=False)
            front_door(L, (x0, y0, x1, y1), "+y", (x0 + x1) / 2, 0.13, 0.25)
    if k % 2 == 0:
        fence([(0.06, 1.0), (0.06, 1.94), (0.95, 1.94)], M)
        campfire(1.35, 0.45 if k == 0 else 1.75, M)
    else:
        patch(L, 1.25, 0.2 if k == 3 else 1.1, 1.9, 1.0 if k == 3 else 1.85) if k != 1 else patch(L, 0.15, 1.2, 1.0, 1.85)
    clutter(L, [(1.8, 1.85), (1.75, 0.2), (0.95, 1.7)])
    grass_edge(L, 0.0, 0.0, 2.0, 0.12)


def pleb_3(L, k):
    M = L.M
    lib.ground_plane(0, 0, 2, 2, M["dirt"])
    wall = ["mud", "plaster_ochre", "mud", "plaster_grey", "plaster_rose", "mud"][k]
    roof = ["straw", "straw", "tiles_brown", "straw", "tiles_light", "straw"][k]

    def b(x0, y0, x1, y1, ax, door="+y", h=0.50):
        r = (x0, y0, x1, y1)
        u = sum(side_u(r, door)) / 2
        block(L, x0, y0, x1, y1, 1, ax, 0.36 if roof == "straw" else 0.24, wall, roof, gaps=[(door, u - 0.1, u + 0.1)], h=h)
        front_door(L, r, door, u)
        return r
    if k == 0:
        b(0.08, 0.08, 1.60, 1.10, "gx")
        fence([(0.05, 1.3), (0.05, 1.95), (1.95, 1.95), (1.95, 0.2)], M)
        patch(L, 0.15, 1.35, 0.95, 1.85)
    elif k == 1:
        b(0.08, 0.30, 0.98, 1.94, "gy")
        b(0.98, 0.08, 1.92, 0.80, "gx", h=0.42)
        laundry(L, 1.15, 1.05, 1.85, 1.45)
    elif k == 2:
        b(0.06, 0.95, 1.94, 1.94, "gx")
        patch(L, 0.15, 0.12, 1.2, 0.75)
        little_tree(L, 1.6, 0.45, 0.6)
    elif k == 3:
        b(0.08, 0.08, 1.08, 0.95, "gx")
        b(1.02, 1.05, 1.94, 1.94, "gy", "-x", 0.46)
        fence([(0.05, 1.15), (0.05, 1.95), (0.95, 1.95)], M)
        lib.blob(0.4, 1.5, 0.05, 0.22, M["straw"], rz=0.24, disp=0.15, subdiv=3)
    elif k == 4:
        r = b(0.94, 0.06, 1.94, 1.94, "gy")
        ivy(L, r, "-x", 0.7, 0.2, 0.48)
        patch(L, 0.1, 0.15, 0.75, 1.0)
        little_tree(L, 0.42, 1.45, 0.65)
    else:
        b(0.06, 0.06, 0.90, 1.35, "gy")
        b(0.90, 0.06, 1.94, 0.86, "gx", h=0.44)
        lib.cylinder(1.45, 1.4, 0, 0.13, 0.17, M["stone"], seg=18)
        lib.cylinder(1.45, 1.4, 0.10, 0.135, 0.13, M["water"], seg=18)
        fence([(0.05, 1.95), (1.95, 1.95), (1.95, 1.0)], M)
    clutter(L, [(1.8, 1.8), (1.2, 1.82), (0.75, 1.75)][:2 + k % 2])


def pleb_4(L, k):
    M = L.M
    lib.ground_plane(0, 0, 2, 2, M["dirt"])
    lib.ground_plane(0.9, 0.9, 2.0, 2.0, M["travertine"], z=0.004)

    def b(x0, y0, x1, y1, floors, roof, door=None, u=None, **kw):
        r = (x0, y0, x1, y1)
        g = []
        if door:
            u = sum(side_u(r, door)) / 2 if u is None else u
            g = [(door, u - 0.1, u + 0.1)]
        H = block(L, x0, y0, x1, y1, floors, roof, gaps=g, **kw)
        if door:
            front_door(L, r, door, u)
        return r, H
    if k == 0:
        b(0.04, 0.04, 1.14, 1.95, 1, "gy", "+y", h=0.64)
        b(1.14, 0.04, 1.95, 0.95, 1, "gx", h=0.50)
        plant(1.8, 1.8, M)
        laundry(L, 1.3, 1.15, 1.9, 1.5)
    elif k == 1:  # Hakenhof
        b(0.04, 0.04, 0.80, 1.95, 1, "gy", "+x", 1.4)
        b(0.80, 0.04, 1.95, 0.75, 1, "gx", h=0.50)
        b(1.25, 1.15, 1.95, 1.95, 1, "hip", "+y", h=0.46, tiles="tiles_dark")
        little_tree(L, 1.02, 1.05, 0.5)
    elif k == 2:  # Straßenhaus mit Laden
        r, H = b(0.04, 0.85, 1.96, 1.96, 1, "gx", "+y", 0.45, h=0.60)
        shops(L, (1.0, 0.85, 1.9, 1.96), "+y", 2)
        b(0.04, 0.04, 0.85, 0.85, 1, "hip", h=0.50)
        little_tree(L, 1.45, 0.42, 0.65)
    elif k == 3:  # halb zweigeschossig
        r, H = b(0.04, 0.04, 1.05, 1.30, 2, "hip", "+y")
        b(1.05, 0.04, 1.95, 1.05, 1, "gx", "+y", h=0.52)
        ivy(L, r, "+x", 1.18, 0.06, 0.8)
        patch(L, 0.1, 1.45, 0.85, 1.92)
        plant(1.8, 1.8, M)
    elif k == 4:
        r, H = b(0.90, 0.04, 1.96, 1.96, 1, "gy", "+y", h=0.64)
        b(0.04, 0.60, 0.90, 1.60, 1, "gx", "+y", h=0.48, tiles="tiles_brown")
        ivy(L, r, "-x", 0.3, 0.2, 0.6)
        fence([(0.05, 0.5), (0.05, 0.05), (0.85, 0.05)], M)
    else:  # Dachterrasse
        r, H = b(0.04, 0.70, 1.20, 1.96, 1, "flat", "+y", 0.4)
        b(0.04, 0.04, 1.96, 0.70, 1, "gx", h=0.62)
        stairs(L, 1.22, 0.75, 0.62, 0.55, 0.18, M, "y")
        little_tree(L, 1.68, 1.45, 0.6)
    clutter(L, [(1.75, 1.55), (1.35, 1.82)])


def pleb_5(L, k):
    M = L.M
    lib.ground_plane(0, 0, 2, 2, M["travertine"])
    if k == 0:
        r = (0.03, 0.03, 1.97, 1.45)
        block(L, *r, 2, "hip", gaps=[("+y", 0.45, 0.75)])
        front_door(L, r, "+y", 0.6)
        balcony(L, r, "+y", 0.85, 1.75, FLOOR + 0.12)
        plant(1.75, 1.75, M)
        little_tree(L, 0.3, 1.75, 0.5)
    elif k == 1:  # Turm und Flügel
        r = (0.03, 0.03, 0.92, 1.0)
        block(L, *r, 3, "hip", rh=0.24)
        q = (0.92, 0.03, 1.97, 0.95)
        block(L, *q, 2, "gx")
        s = (0.03, 1.0, 0.85, 1.97)
        block(L, *s, 1, "flat", gaps=[("+y", 0.3, 0.6)])
        front_door(L, s, "+y", 0.44)
        balcony(L, q, "+y", 1.1, 1.75, FLOOR + 0.1)
        little_tree(L, 1.45, 1.55, 0.7)
    elif k == 2:  # Straßenfront mit Läden
        r = (0.03, 0.80, 1.97, 1.97)
        block(L, *r, 2, "gx", shop=True)
        shops(L, r, "+y", 3)
        shops(L, r, "+x", 2)
        block(L, 0.03, 0.03, 0.95, 0.80, 1, "hip")
        laundry(L, 1.1, 0.2, 1.85, 0.6)
    elif k == 3:  # Außentreppe
        r = (0.03, 0.03, 1.30, 1.97)
        block(L, *r, 2, "gy", gaps=[("+y", 0.4, 0.8)])
        front_door(L, r, "+y", 0.6)
        stairs(L, 1.32, 0.55, 0.85, FLOOR + 0.03, 0.18, M, "y")
        lib.door(1.30, 1.52, 0.13, 0.27, "+x", z=FLOOR + 0.04)
        balcony(L, r, "+x", 1.38, 1.85, FLOOR + 0.02)
        ivy(L, r, "+y", 1.12, 0.10, 0.9)
        plant(1.8, 0.3, M)
        plant(1.85, 1.0, M)
    elif k == 4:  # Hof mit Loggia
        block(L, 0.03, 0.03, 1.97, 0.72, 2, "gx")
        block(L, 0.03, 0.72, 0.70, 1.97, 2, "gy", rh=0.2)
        lib.columns_row(0.85, 1.90, 1.92, 1.90, 5, 0, 0.42, 0.032, M["travertine"])
        lib.columns_row(1.92, 0.85, 1.92, 1.68, 4, 0, 0.42, 0.032, M["travertine"])
        lib.box(0.70, 1.84, 0.42, 1.97, 1.96, 0.48, M["travertine"])
        lib.box(1.86, 0.72, 0.42, 1.97, 1.97, 0.48, M["travertine"])
        lib.cylinder(1.3, 1.3, 0, 0.09, 0.16, M["marble"], seg=20)
        lib.cylinder(1.3, 1.3, 0.06, 0.095, 0.13, M["water"], seg=20)
        front_door(L, (0.03, 0.72, 0.70, 1.97), "+y", 0.36)
    else:
        r = (0.03, 0.03, 1.10, 1.97)
        block(L, *r, 2, "gy", gaps=[("+y", 0.4, 0.75)])
        front_door(L, r, "+y", 0.56)
        q = (1.10, 0.55, 1.97, 1.97)
        block(L, *q, 2, "flat", shop=True)
        shops(L, q, "+y", 2)
        shops(L, q, "+x", 2)
        little_tree(L, 1.55, 0.27, 0.45)
    clutter(L, [(1.88, 1.9)] if k in (0, 1) else [])


def insula(L, k, floors):
    """Mietshaus: Läden im Erdgeschoss, Wohnungen darüber."""
    M = L.M
    lib.ground_plane(0, 0, 2, 2, M["travertine"])
    z = FLOOR

    def b(x0, y0, x1, y1, fl, roof, sides="yx", n=(3, 3), **kw):
        r = (x0, y0, x1, y1)
        block(L, *r, fl, roof, shop=True, **kw)
        if "y" in sides:
            shops(L, r, "+y", n[0])
        if "x" in sides:
            shops(L, r, "+x", n[1])
        if "Y" in sides:
            shops(L, r, "-y", n[0])
        if "X" in sides:
            shops(L, r, "-x", n[1])
        return r
    if k == 0:  # geschlossener Block
        r = b(0.03, 0.03, 1.97, 1.86, floors, "hip", "yxX", (4, 3), rh=0.30)
        balcony(L, r, "+y", 0.3, 1.7, z * 2 + 0.06)
        balcony(L, r, "+x", 0.4, 1.3, z * 2 + 0.06)
        chimney(L, 0.5, 0.6, z * floors + 0.50)
    elif k == 1:  # Winkelbau mit Hof
        r = b(0.03, 0.03, 0.98, 1.97, floors, "gy", "y", (2, 3), rh=0.24)
        q = b(0.98, 0.03, 1.97, 0.98, floors - 1, "gx", "x", (2, 2), rh=0.24)
        balcony(L, r, "+y", 0.2, 0.8, z * 2 + 0.06)
        balcony(L, q, "+y", 1.15, 1.8, z + 0.10)
        little_tree(L, 1.5, 1.45, 0.75)
        laundry(L, 1.15, 1.75, 1.85, 1.85)
    elif k == 2:  # gestaffelt mit Dachterrasse
        r = b(0.03, 0.03, 1.97, 1.05, floors, "gx", "xX", (3, 2), rh=0.26)
        q = b(0.03, 1.05, 1.97, 1.94, floors - 1, "flat", "yx", (4, 2))
        balcony(L, q, "+y", 0.2, 0.95, z + 0.10)
        ivy(L, q, "+x", 1.5, 0.2, z * (floors - 1))
    elif k == 3:  # zwei Häuser aneinander
        r = b(0.03, 0.03, 1.06, 1.94, floors, "gy", "y", (2, 3), rh=0.24)
        L.wall = {"plaster_ochre": "plaster_white", "plaster": "plaster_red", "plaster_rose": "plaster_yellow", "plaster_white": "plaster_rose",
                  "plaster_red": "plaster", "plaster_yellow": "plaster_grey", "plaster_grey": "plaster_ochre"}[L.wall]
        q = b(1.06, 0.03, 1.97, 1.76, floors - 1, "gy", "yx", (2, 3), rh=0.22, tiles="tiles_brown")
        balcony(L, r, "+y", 0.25, 0.9, z * 2 + 0.06)
        balcony(L, q, "+x", 0.4, 1.4, z + 0.10)
        chimney(L, 0.35, 0.5, z * floors + 0.42)
    elif k == 4:  # Arkade
        r = b(0.03, 0.03, 1.97, 1.66, floors, "hip", "yx", (4, 3), rh=0.28)
        lib.box(0.03, 1.66, 0.42, 1.97, 1.96, 0.47, M["travertine"])
        lib.columns_row(0.12, 1.89, 1.88, 1.89, 6, 0.0, 0.42, 0.034, M["travertine"])
        for i in range(4):
            plant(0.3 + i * 0.45, 1.85, M, 0.47)
        balcony(L, r, "+x", 0.3, 1.35, z * 2 + 0.06)
    else:  # Hofhaus mit offener Mitte
        r = b(0.03, 0.03, 1.97, 0.68, floors, "gx", "xY", (4, 1), rh=0.20)
        q = b(0.03, 0.68, 0.68, 1.97, floors, "gy", "yX", (1, 3), rh=0.20)
        s = b(0.68, 1.32, 1.97, 1.97, floors - 2 if floors > 3 else 1, "flat", "yx", (3, 1))
        little_tree(L, 1.2, 1.0, 0.6)
        balcony(L, q, "+y", 0.12, 0.6, z * 2 + 0.06)


def pleb_6(L, k):
    insula(L, k, 3)


def pleb_7(L, k):
    insula(L, (k + 2) % 6, 4)


# ------------------------------------------------------------------ Patrizier
def villa_0(L, k):
    M = L.M
    lib.ground_plane(0.02, 0.02, 2.98, 2.98, M["dirt"])
    stakes(0.12, 0.12, 2.88, 2.88, M)
    sign(2.7, 2.75, M)
    for (x, y) in [(0.8, 0.8), (1.0, 0.85), (0.9, 1.05)]:
        lib.box(x - 0.1, y - 0.07, 0, x + 0.1, y + 0.07, 0.12, M["marble"])
    lib.box(1.5, 1.4, 0, 2.0, 1.55, 0.05, M["wood_light"])


def atrium(L, x0, y0, x1, y1, h, door="+y"):
    """Rechteckiges Haus mit Atrium-Öffnung (Compluvium) und Wasserbecken."""
    M = L.M
    r = (x0, y0, x1, y1)
    lib.walls(x0, y0, x1, y1, h, M[L.wall])
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    hw, hd = (x1 - x0) / 2, (y1 - y0) / 2
    o, rh = 0.08, 0.30
    ix0, ix1, iy0, iy1 = cx - hw * 0.34, cx + hw * 0.34, cy - hd * 0.34, cy + hd * 0.34
    v = [(x0 - o, y0 - o, h), (x1 + o, y0 - o, h), (x1 + o, y1 + o, h), (x0 - o, y1 + o, h), (ix0, iy0, h + rh), (ix1, iy0, h + rh), (ix1, iy1, h + rh), (ix0, iy1, h + rh)]
    lib.mesh("atrium_roof", v, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], M[L.roof])
    lib.box(ix0, iy0, h - 0.02, ix1, iy1, h + 0.01, M["travertine"], bevel=0)
    lib.box(cx - hw * 0.17, cy - hd * 0.17, h, cx + hw * 0.17, cy + hd * 0.17, h + 0.02, M["water"], bevel=0)
    u = sum(side_u(r, door)) / 2
    facade(L, r, 0.26, gaps=[(door, u - 0.16, u + 0.16)], pitch=0.42)
    front_door(L, r, door, u, 0.20, 0.36)
    return r


def green(L, x0, y0, x1, y1):
    lib.ground_plane(x0, y0, x1, y1, L.M["lawn"], z=0.005)
    lib.stalks(x0 + 0.02, y0 + 0.02, x1 - 0.02, y1 - 0.02, int(700 * (x1 - x0) * (y1 - y0)), 0.028, L.M["leaf_grass"], L.rng, width=0.010)


def pool(L, x0, y0, x1, y1):
    lib.box(x0, y0, 0, x1, y1, 0.05, L.M["marble"])
    lib.box(x0 + 0.05, y0 + 0.05, 0.04, x1 - 0.05, y1 - 0.05, 0.055, L.M["water"], bevel=0)


def colonnade(L, pts, h=0.42, pitch=0.36):
    """Säulengang entlang eines Linienzugs."""
    M = L.M
    for (xa, ya), (xb, yb) in zip(pts, pts[1:]):
        n = max(2, int(round(math.hypot(xb - xa, yb - ya) / pitch)) + 1)
        lib.columns_row(xa, ya, xb, yb, n, 0.0, h, 0.03, M["marble"])
        lib.box(min(xa, xb) - 0.05, min(ya, yb) - 0.05, h, max(xa, xb) + 0.05, max(ya, yb) + 0.05, h + 0.05, M["marble"])


def bed(L, x0, y0, x1, y1):
    """Blumenbeet mit Buchs."""
    import buildings as bd
    for (a, b, c, d) in [(x0, y0, x1, y0), (x1, y0, x1, y1), (x1, y1, x0, y1), (x0, y1, x0, y0)]:
        bd.hedge(a, b, c, d, L.M, 0.07, 0.032)
    lib.flowers(x0 + 0.03, y0 + 0.03, x1 - 0.03, y1 - 0.03, int(800 * (x1 - x0) * (y1 - y0)), 0.08, L.rng, L.rng.choice([["red", "white"], ["violet", "pink"], ["yellow", "white"]]), 0.024)


def garden_wall(L, pts):
    for (xa, ya), (xb, yb) in zip(pts, pts[1:]):
        lib.box(min(xa, xb) - 0.03, min(ya, yb) - 0.03, 0, max(xa, xb) + 0.03, max(ya, yb) + 0.03, 0.24, L.M[L.wall])
        lib.box(min(xa, xb) - 0.045, min(ya, yb) - 0.045, 0.24, max(xa, xb) + 0.045, max(ya, yb) + 0.045, 0.27, L.M["travertine"])


def villa_1(L, k):
    M = L.M
    lib.ground_plane(0, 0, 3, 3, M["travertine"])
    if k == 0:
        atrium(L, 0.05, 0.05, 2.05, 2.15, 0.62)
        green(L, 2.10, 0.05, 2.95, 2.95)
        bed(L, 0.25, 2.45, 1.0, 2.75)
        bed(L, 1.35, 2.45, 1.95, 2.75)
        for y in (0.5, 1.3, 2.1):
            little_tree(L, 2.5, y, 0.75)
        garden_wall(L, [(2.96, 0.05), (2.96, 2.6)])
    elif k == 1:
        atrium(L, 0.05, 0.95, 2.95, 2.95, 0.60)
        green(L, 0.05, 0.05, 2.95, 0.9)
        pool(L, 1.0, 0.25, 2.0, 0.65)
        little_tree(L, 0.45, 0.45, 0.8)
        little_tree(L, 2.5, 0.45, 0.8)
        garden_wall(L, [(0.04, 0.9), (0.04, 0.04), (2.96, 0.04), (2.96, 0.9)])
    elif k == 2:
        atrium(L, 0.95, 0.05, 2.95, 1.95, 0.62)
        block(L, 0.05, 0.05, 0.95, 1.4, 1, "gy", h=0.52)
        green(L, 0.05, 2.0, 2.95, 2.95)
        bed(L, 0.3, 2.25, 1.2, 2.7)
        bed(L, 1.8, 2.25, 2.7, 2.7)
        little_tree(L, 0.5, 1.72, 0.6)
    else:
        atrium(L, 0.05, 0.05, 1.95, 2.95, 0.62)
        block(L, 1.95, 0.05, 2.95, 0.85, 1, "gx", h=0.52)
        green(L, 2.0, 0.95, 2.95, 2.95)
        pool(L, 2.2, 1.5, 2.75, 2.3)
        little_tree(L, 2.5, 1.2, 0.6)
        little_tree(L, 2.5, 2.65, 0.6)
    clutter(L, [(1.2, 2.88)] if k == 0 else [])


def villa_2(L, k):
    M = L.M
    lib.ground_plane(0, 0, 3, 3, M["travertine"])
    if k == 0:
        atrium(L, 0.05, 0.05, 1.9, 1.75, 0.70)
        block(L, 1.9, 0.05, 2.95, 0.80, 1, "gx", h=0.60)
        green(L, 0.3, 1.95, 2.7, 2.8)
        colonnade(L, [(0.15, 2.88), (2.88, 2.88), (2.88, 0.95)])
        pool(L, 1.15, 2.15, 1.85, 2.55)
        little_tree(L, 0.6, 2.3, 0.65)
        little_tree(L, 2.35, 2.3, 0.65)
    elif k == 1:
        atrium(L, 0.05, 1.10, 1.85, 2.95, 0.72)
        block(L, 0.05, 0.05, 2.95, 0.72, 1, "gx", h=0.62)
        block(L, 2.25, 0.72, 2.95, 2.2, 1, "gy", h=0.56)
        green(L, 1.95, 2.3, 2.95, 2.95)
        colonnade(L, [(2.12, 0.86), (2.12, 2.1)])
        bed(L, 2.1, 2.45, 2.8, 2.8)
        little_tree(L, 1.99, 0.95, 0.4)
    elif k == 2:
        r = (0.05, 0.05, 1.30, 1.9)
        block(L, *r, 2, "gy", gaps=[("+y", 0.5, 0.9)])
        front_door(L, r, "+y", 0.68, 0.20, 0.36)
        atrium(L, 1.30, 0.05, 2.95, 1.75, 0.66)
        green(L, 0.2, 2.05, 2.8, 2.85)
        colonnade(L, [(0.12, 2.0), (0.12, 2.88), (2.88, 2.88), (2.88, 1.9)])
        for x in (0.6, 1.5, 2.4):
            little_tree(L, x, 2.45, 0.6)
    else:
        block(L, 0.05, 0.05, 2.95, 0.80, 1, "gx", h=0.68)
        block(L, 0.05, 0.80, 0.80, 2.95, 1, "gy", h=0.62)
        block(L, 2.20, 0.80, 2.95, 2.95, 1, "gy", h=0.62)
        front_door(L, (0.05, 0.05, 2.95, 0.80), "+y", 1.5, 0.22, 0.38)
        green(L, 0.95, 1.05, 2.05, 2.75)
        colonnade(L, [(0.95, 0.95), (0.95, 2.88), (2.05, 2.88), (2.05, 0.95)])
        pool(L, 1.25, 1.45, 1.75, 2.3)


def villa_3(L, k):
    M = L.M
    import buildings as bd
    lib.ground_plane(0, 0, 3, 3, M["travertine"])
    if k % 2:
        L.wall = "marble"

    def portico(x0, x1, y):
        lib.box(x0, y, 0, x1, y + 0.40, 0.08, M["marble"])
        lib.steps(x0, y, x1, y + 0.40, 0, 2, 0.04, 0.06, "+y", M["marble"])
        lib.columns_row(x0 + 0.1, y + 0.32, x1 - 0.1, y + 0.32, 5, 0.08, 0.72, 0.04, M["marble"])
        lib.box(x0 + 0.02, y, 0.8, x1 - 0.02, y + 0.4, 0.88, M["marble"])
        lib.gable_roof(x0 + 0.02, y, x1 - 0.02, y + 0.45, 0.88, 0.2, M[L.roof], axis="y", over=0.02, gable_mat=M["marble"])
        lib.door((x0 + x1) / 2, y, 0.24, 0.42, "+y", z=0.08)

    def statue(x, y):
        lib.box(x - 0.06, y - 0.06, 0, x + 0.06, y + 0.06, 0.16, M["marble"])
        bd.figure(x, y, 0.16, M, "bronze" if k % 2 else "marble", s=1.0)
    if k in (0, 2):
        r = (0.05, 0.05, 2.0, 1.5) if k == 0 else (1.0, 0.05, 2.95, 1.5)
        block(L, *r, 2, "hip", rh=0.34, gaps=[("+y", r[0] + 0.3, r[2] - 0.3)], h=1.15)
        portico(r[0] + 0.35, r[2] - 0.30, 1.5)
        q = (2.0, 0.05, 2.95, 0.90) if k == 0 else (0.05, 0.05, 1.0, 0.90)
        block(L, *q, 1, "gx", h=0.65)
        green(L, 0.08, 2.05, 2.92, 2.95)
        gx = 2.05 if k == 0 else 0.08
        green(L, gx, 1.0, gx + 0.87, 2.05)
        pool(L, gx + 0.15, 1.25, gx + 0.72, 2.45)
        for x in ((0.35, 1.75) if k == 0 else (1.3, 2.7)):
            statue(x, 2.35)
            little_tree(L, x, 2.72, 0.5)
    elif k == 1:
        r = (0.55, 0.05, 2.45, 1.35)
        block(L, *r, 2, "hip", rh=0.34, gaps=[("+y", 0.9, 2.1)], h=1.15)
        portico(0.95, 2.05, 1.35)
        block(L, 0.05, 0.25, 0.55, 2.4, 1, "gy", h=0.60)
        block(L, 2.45, 0.25, 2.95, 2.4, 1, "gy", h=0.60)
        green(L, 0.65, 1.95, 2.35, 2.95)
        pool(L, 1.1, 2.1, 1.9, 2.6)
        bed(L, 0.12, 2.55, 0.85, 2.85)
        bed(L, 2.15, 2.55, 2.88, 2.85)
    else:
        atrium(L, 0.05, 0.05, 1.75, 1.75, 0.78)
        r = (1.75, 0.05, 2.95, 1.25)
        block(L, *r, 2, "hip", rh=0.30, h=1.10)
        balcony(L, r, "+y", 1.95, 2.75, FLOOR + 0.14)
        green(L, 0.2, 1.95, 2.8, 2.8)
        colonnade(L, [(0.12, 1.95), (0.12, 2.88), (2.88, 2.88), (2.88, 1.45)])
        pool(L, 1.0, 2.15, 2.0, 2.6)
        statue(0.6, 2.4)
        statue(2.4, 2.4)


# ------------------------------------------------------------------ Gewachsene Häuser
def crack(L, rect, side, u, z, s=0.12):
    """Abgeplatzter Putz: unregelmäßiger Fleck, in dem das Ziegelwerk freiliegt."""
    n = 9
    pts = [(math.cos(i / n * math.tau) * s * L.rng.uniform(0.55, 1.15), math.sin(i / n * math.tau) * s * 0.75 * L.rng.uniform(0.5, 1.15)) for i in range(n)]
    x, y = side_xy(rect, side, u)
    d = 0.004 if side[0] == "+" else -0.004
    v = [(x + p, y + d, z + q) if side[1] == "y" else (x + d, y + p, z + q) for (p, q) in pts]
    lib.mesh("crack", v, [tuple(range(n))], L.M["brick"], recalc=False)


def shed(L, x0, y0, x1, y1, h, side, tiles="straw"):
    """Offener Schuppen mit Pultdach, darunter Vorräte."""
    import industry
    industry.leanto(x0, y0, x1, y1, h, h * 0.74, L.M, side, tiles, 1)
    clutter(L, [(x0 + (x1 - x0) * t, y0 + (y1 - y0) * (1 - t * 0.6) * 0.6 + 0.05) for t in (0.25, 0.65)])


def timber_floor(L, x0, y0, x1, y1, z0, z1):
    """Vorkragendes Obergeschoss aus Fachwerk (opus craticium)."""
    M, o = L.M, 0.045
    x0, y0, x1, y1 = x0 - o, y0 - o, x1 + o, y1 + o
    lib.box(x0, y0, z0, x1, y1, z1, M["plaster_ochre" if L.wall != "plaster_ochre" else "plaster"])
    for z in (z0, z1 - 0.035):
        lib.box(x0 - 0.01, y0 - 0.01, z, x1 + 0.01, y1 + 0.01, z + 0.035, M["wood_dark"], bevel=0.003)
    for side in ("+x", "+y", "-x", "-y"):
        a, b = side_u((x0, y0, x1, y1), side)
        n = max(2, round((b - a) / 0.26))
        for i in range(n + 1):
            x, y = side_xy((x0, y0, x1, y1), side, a + (b - a) * i / n)
            lib.wall_box(x, y, -0.015, 0.015, -0.005, 0.010, z0, z1, side, M["wood_dark"])
        for i in range(n):
            if i % 2 == 0:
                x, y = side_xy((x0, y0, x1, y1), side, a + (b - a) * (i + 0.5) / n)
                lib.window(x, y, z0 + 0.13, 0.09, 0.14, side, M["wood_dark"])


def yard_wall(L, pts, h=0.26):
    """Hofmauer mit Ziegelabdeckung."""
    for (xa, ya), (xb, yb) in zip(pts, pts[1:]):
        r = (min(xa, xb) - 0.03, min(ya, yb) - 0.03, max(xa, xb) + 0.03, max(ya, yb) + 0.03)
        lib.box(r[0], r[1], 0, r[2], r[3], h, L.M[L.wall])
        lib.box(r[0] - 0.02, r[1] - 0.02, h, r[2] + 0.02, r[3] + 0.02, h + 0.03, L.M[L.roof if L.roof != "straw" else "tiles_brown"])


def pergola(L, x0, y0, x1, y1, z0, h):
    """Weinlaube auf Holzpfosten."""
    M = L.M
    for (x, y) in [(x0, y0), (x1, y0), (x0, y1), (x1, y1)]:
        lib.box(x - 0.014, y - 0.014, z0, x + 0.014, y + 0.014, z0 + h, M["wood"], bevel=0)
    for i in range(6):
        y = y0 + (y1 - y0) * i / 5
        lib.box(x0 - 0.05, y - 0.010, z0 + h, x1 + 0.05, y + 0.010, z0 + h + 0.022, M["wood"], bevel=0)
    for i in range(6):
        x, y = L.rng.uniform(x0, x1), L.rng.uniform(y0, y1)
        lib.scatter_leaves(x, y, z0 + h + 0.03, 0.13, 0.11, 0.035, 0.026, M["leaf_foliage_light" if i % 2 else "leaf_foliage"], 0.8, 0.9, seed=i * 11)


def grown_house(L, k, lvl):
    """Über Jahre gewachsene Häuser: 0 mit Schuppen und Fachwerk, 1 schmale Reihe, 2 Hof hinter Mauern."""
    M, rng = L.M, L.rng
    lib.ground_plane(0, 0, 2, 2, M["dirt" if lvl < 5 else "travertine"])
    fl = {2: 1, 3: 1, 4: 1, 5: 2, 6: 3, 7: 4}[lvl]
    low = lvl <= 3
    h1 = {2: 0.36, 3: 0.48, 4: 0.60}.get(lvl)
    roofs = ["straw", "straw", "tiles_brown"] if lvl == 2 else ["straw", "tiles_brown", "tiles_light"] if lvl == 3 else [L.roof, "tiles_brown", "tiles_light"]
    walls = ["mud", "stone", "mud"] if lvl == 2 else ["mud", "plaster_ochre", "plaster_grey"] if lvl == 3 else [L.wall, "plaster_yellow" if L.wall != "plaster_yellow" else "plaster_white", "plaster_rose" if L.wall != "plaster_rose" else "plaster"]
    shop = fl >= 3

    def b(x0, y0, x1, y1, floors, roof, i=0, door=None, h=None, **kw):
        r = (x0, y0, x1, y1)
        u = sum(side_u(r, door)) / 2 if door else 0
        H = block(L, *r, floors, roof, wall=walls[i], tiles=roofs[i], h=h, windows=lvl > 2, gaps=[(door, u - 0.1, u + 0.1)] if door else (), **kw)
        if door:
            front_door(L, r, door, u, 0.14, 0.27)
        if roof != "flat" and walls[i].startswith("plaster"):
            for side in ("+x", "+y", "-x", "-y"):
                a, c = side_u(r, side)
                if rng.random() < 0.65:
                    crack(L, r, side, rng.uniform(a + 0.15, c - 0.15), rng.uniform(0.14, H - 0.16), rng.uniform(0.07, 0.13))
        return r, H
    if k == 0:
        if fl == 1:
            r, H = b(0.06, 0.06, 1.35, 1.12, 1, "gx", 0, "+y", h1)
            shed(L, 1.38, 0.10, 1.92, 1.02, H * 0.92, "+x")
            shed(L, 0.95, 1.14, 1.90, 1.60, H * 0.88, "+y", roofs[1])
            fence([(0.05, 1.25), (0.05, 1.95), (1.0, 1.95)], M)
            if lvl < 4:
                patch(L, 0.13, 1.45, 0.80, 1.88)
            else:
                little_tree(L, 0.42, 1.62, 0.55)
        else:
            r = (0.08, 0.08, 1.32, 1.92)
            zt = FLOOR * (fl - 1) + 0.10
            block(L, *r, fl - 1, "none", shop=shop, wall=walls[0], h=zt, gaps=[("+y", 0.55, 0.85)])
            timber_floor(L, *r, zt, zt + 0.42)
            lib.gable_roof(r[0] - 0.045, r[1] - 0.045, r[2] + 0.045, r[3] + 0.045, zt + 0.42, 0.34, M[roofs[0]], axis="y", over=0.07, gable_mat=M[walls[0]])
            if shop:
                shops(L, r, "+y", 3)
            else:
                front_door(L, r, "+y", 0.7)
                crack(L, r, "+y", 1.1, 0.30, 0.11)
            q, H = b(1.32, 0.08, 1.94, 1.05, fl - 1, "gy", 1, h=None if fl > 2 else 0.50)
            shed(L, 1.36, 1.10, 1.92, 1.80, 0.44, "+x", roofs[1])
            chimney(L, 0.45, 0.6, zt + 0.86)
    elif k == 1:
        cuts = [0.05, 0.68, 1.30, 1.95]
        order = [0, 1, 2] if lvl % 2 else [2, 0, 1]
        for j in range(3):
            f = max(1, fl - [0, 1, 0][order[j]]) if fl > 1 else 1
            depth = [1.92, 1.70, 1.84][order[j]]
            h = h1 * [1.0, 0.84, 1.14][order[j]] if fl == 1 else 0.12 + f * FLOOR + [0.0, 0.05, 0.13][order[j]]
            r, H = b(cuts[j], 0.05, cuts[j + 1], depth, f, "gy", order[j], None if shop else "+y", h, shop=shop, rh=0.20 + 0.05 * order[j])
            if shop:
                shops(L, r, "+y", 1)
                if j == 2:
                    shops(L, r, "+x", 3)
            if f >= 2 and order[j] != 1:
                balcony(L, r, "+y", cuts[j] + 0.08, cuts[j + 1] - 0.08, FLOOR + 0.10)
        ivy(L, (0.05, 0.05, 1.95, 1.84), "+x", 1.5, 0.14, (h1 or FLOOR * 1.6) * 0.95)
        clutter(L, [(0.95, 1.86)])
    else:
        r, H = b(0.05, 0.05, 1.95, 0.80, fl, "gx", 0, None if shop else "+y", h1, shop=shop)
        q, H2 = b(0.05, 0.80, 0.70, 1.95, max(1, fl - 1), "gy" if lvl != 5 else "flat", 1, "+y" if not shop else None, h1 * 0.85 if h1 else None, shop=shop and fl > 3)
        if shop:
            shops(L, r, "+x", 1)
            shops(L, q, "+y", 1)
            balcony(L, r, "+y", 0.95, 1.80, FLOOR + 0.10)
        yard_wall(L, [(0.76, 1.92), (1.12, 1.92)])
        yard_wall(L, [(1.42, 1.92), (1.92, 1.92), (1.92, 0.88)])
        for x in (1.12, 1.42):
            lib.box(x - 0.04, 1.88, 0, x + 0.04, 1.96, 0.40, M["stone"])
        lib.box(1.06, 1.87, 0.40, 1.48, 1.97, 0.45, M["wood_dark"])
        if low:
            campfire(1.3, 1.25, M)
            little_tree(L, 1.65, 1.60, 0.42)
        else:
            pergola(L, 0.85, 0.95, 1.35, 1.45, 0, 0.36)
            little_tree(L, 1.62, 1.50, 0.5)
        clutter(L, [(1.70, 1.02)])
    grass_edge(L, 0.0, 0.0, 2.0, 0.05, 40)


PLEB = [pleb_0, pleb_1, pleb_2, pleb_3, pleb_4, pleb_5, pleb_6, pleb_7]
VILLA = [villa_0, villa_1, villa_2, villa_3]


# Kein Haus steht genau im Raster: Winkel je Bauform in Grad. Er bleibt beim Ausbau gleich, das Haus dreht sich also nicht.
SLANT = {"pleb": [-9.0, 7.0, -5.0, 10.0, 4.0, -11.0, 8.0, -6.0, 11.0], "villa": [-5.0, 5.5, 4.0, -6.0]}


def render_all(out_dir, manifest, only=None):
    lib.set_resolution(3)
    M = dict(lib.M())
    M["ochre_cloth"] = mt.cloth((0.80, 0.56, 0.32), "ochre")
    for name, levels, size, skins in (("pleb", PLEB, 2, SKINS), ("villa", VILLA, 3, VILLA_SKINS)):
        for lvl, fn in enumerate(levels):
            for k in range(1 if lvl == 0 else 6 if name == "pleb" and lvl == 1 else skins):
                key = "house_%s_%d_%d" % (name, lvl, k)
                if only and not key.startswith(only):
                    continue
                lib.clear()
                lib.set_variant(k)
                rng = random.Random(lvl * 31 + k * 7 + size)
                if name == "pleb" and k >= 6:
                    grown_house(look(rng, M, k, lvl + size), k - 6, lvl)
                else:
                    fn(look(rng, M, k, lvl + size), k)
                if lvl > 0:
                    lib.skew(SLANT[name][k], size / 2, size / 2, 0.93)
                if lvl == 0:
                    anchor, sz = lib.render(out_dir + key + ".webp", (size, size))
                    manifest.add(key, key + ".webp", anchor, sz, [size, size])
                else:
                    lib.render_turned(out_dir, manifest, key, size)
