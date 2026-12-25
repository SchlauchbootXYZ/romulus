"""Heiligtümer und Denkmäler: Kapitol, Mars- und Dianatempel, Vestatempel, Terrassenheiligtum der Fortuna,
Kaiserthermen, Mausoleum, Obelisk und Friedensaltar. Schauseite ist +y; alle vier Seiten sind ausgearbeitet."""
import math

import bpy

import buildings as bd
import landmarks as lm
import lib
import ornaments as orn
import waterworks as ww

TAU = math.tau


# ================================================================ Bauteile
def own(M):
    """Werkstoffe, die nur hier vorkommen"""
    if "granite" not in M:
        M["granite"] = lib.mt.rock((0.60, 0.37, 0.30), "granite", accent=(0.70, 0.46, 0.38), cracks=0.05)
    if "spray" not in M:
        M["spray"] = lib.mat("spray", (0.90, 0.95, 0.97), rough=0.15, noise=0.05, scale=30, spec=0.6)
    if "tiles_gilt" not in M:
        M["tiles_gilt"] = lib.mt.roof_tiles((0.86, 0.60, 0.20))
    return M


def green(x0, y0, x1, y1, M, rng):
    """Rasen mit Hecke auf gepflastertem Grund"""
    lib.ground_plane(x0, y0, x1, y1, M["lawn"], z=0.012)
    lm.lawn(x0, y0, x1, y1, M, rng)


def potted_cypress(x, y, z, h, M):
    lib.box(x - 0.10, y - 0.10, z, x + 0.10, y + 0.10, z + 0.09, M["marble"], bevel=0.006)
    for i in range(7):
        t = (i + 0.5) / 7
        lib.blob(x, y, z + 0.10 + t * h, 0.095 * math.sin(math.pi * min(1, 0.24 + t * 0.78)) ** 0.8, M["foliage_dark"], rz=h / 7 * 1.25, disp=0.2, subdiv=2, seed=i)


def podium(x0, y0, x1, y1, z0, z1, M, m="marble", out=0.05):
    """Sockel mit Fuß- und Deckprofil"""
    lib.box(x0 - out, y0 - out, z0, x1 + out, y1 + out, z0 + 0.06, M["travertine"], bevel=0.006)
    lib.box(x0, y0, z0 + 0.06, x1, y1, z1 - 0.05, M[m], bevel=0.005)
    lib.box(x0 - out, y0 - out, z1 - 0.05, x1 + out, y1 + out, z1, M["travertine"], bevel=0.006)


def niche(x, y, z, w, h, face, M, fill="black", frame="travertine", d=0.022):
    """Bogenöffnung mit Rahmen auf einer Wand; w = halbe Breite, z = Fuß"""
    n = {"+y": (0, 1), "-y": (0, -1), "+x": (1, 0), "-x": (-1, 0)}[face]
    t = (-n[1], n[0])

    def outline(r):
        return [(-r, 0.0)] + [(-math.cos(math.pi * i / 12) * r, h - w + math.sin(math.pi * i / 12) * r) for i in range(13)] + [(r, 0.0)]

    def at(p, q):
        return (x + t[0] * p[0] + n[0] * q, y + t[1] * p[0] + n[1] * q, z + p[1])
    a, b = outline(w), outline(w + 0.030)
    k = len(a)
    lib.mesh("niche", [at(p, 0.004) for p in a], [tuple(range(k))], M[fill], recalc=False)
    v = [at(p, d) for p in a] + [at(p, d) for p in b] + [at(p, 0.0) for p in a] + [at(p, 0.0) for p in b]
    f = []
    for i in range(k - 1):
        f += [(i, i + 1, k + i + 1, k + i), (i, i + 1, 2 * k + i + 1, 2 * k + i), (k + i, k + i + 1, 3 * k + i + 1, 3 * k + i)]
    lib.mesh("niche_frame", v, f, M[frame], recalc=False)


def arcade(x0, x1, y, z, h, face, M, pitch=0.42, w=0.12, fill="black", pil=True, m="marble"):
    """Bogenreihe auf einer Wand, dazwischen Halbsäulen. Bei +x/-x laufen x0..x1 entlang y und y ist die Wandlage."""
    n = max(1, int(round((x1 - x0) / pitch)))
    along = face in ("+y", "-y")
    s = 1 if face[0] == "+" else -1
    for i in range(n):
        u = x0 + (x1 - x0) * (i + 0.5) / n
        niche(u if along else y, y if along else u, z, w, h * 0.80, face, M, fill)
    for i in range(n + 1 if pil else 0):
        u = x0 + (x1 - x0) * i / n
        q = (u, y + s * 0.012) if along else (y + s * 0.012, u)
        lib.column(q[0], q[1], z, h - 0.02, 0.030, M[m])


def ring(cx, cy, z, h, r, n, thick, M, phase=0.0, skip=()):
    for k in range(n):
        if k not in skip:
            a = k * TAU / n + phase
            lib.column(cx + math.cos(a) * r, cy + math.sin(a) * r, z, h, thick, M["marble"])


def entab_ring(cx, cy, z, r, M, w=0.09, h=0.12, accent=None):
    """Rundes Gebälk mit Kranzgesims"""
    orn.turned(cx, cy, [(z, r - w), (z, r + 0.035), (z + h * 0.5, r + 0.035), (z + h * 0.55, r + 0.050), (z + h * 0.72, r + 0.050), (z + h * 0.76, r + 0.085), (z + h, r + 0.085), (z + h, r - w)], M["marble"], 72)
    if accent:
        orn.turned(cx, cy, [(z + h * 0.55, r + 0.045), (z + h * 0.56, r + 0.056), (z + h * 0.70, r + 0.056), (z + h * 0.71, r + 0.045)], M[accent], 72)


def flames(x, y, z, s, M, n=8):
    for i in range(n):
        a = i * TAU / n
        q = 0.045 * s if i else 0.0
        lib.cone(x + math.cos(a) * q, y + math.sin(a) * q, z, z + (0.16 + 0.06 * (i % 3)) * s, 0.045 * s, M["fire"], seg=8)


def altar(x, y, M, s=1.0, z=0.0):
    lib.box(x - 0.24 * s, y - 0.17 * s, z, x + 0.24 * s, y + 0.17 * s, z + 0.05 * s, M["travertine"], bevel=0.005)
    lib.box(x - 0.19 * s, y - 0.12 * s, z + 0.05 * s, x + 0.19 * s, y + 0.12 * s, z + 0.24 * s, M["marble"], bevel=0.005)
    lib.box(x - 0.22 * s, y - 0.15 * s, z + 0.24 * s, x + 0.22 * s, y + 0.15 * s, z + 0.28 * s, M["travertine"], bevel=0.005)
    for k in (-1, 1):
        bd.limb((x + k * 0.19 * s, y - 0.14 * s, z + 0.30 * s), (x + k * 0.19 * s, y + 0.14 * s, z + 0.30 * s), 0.024 * s, M["marble"], 0.024 * s)
    flames(x, y, z + 0.27 * s, 0.75 * s, M)


def barrel(x0, y0, x1, y1, z, rise, M, m="plaster_white", axis="y", ribs=0):
    """Tonnengewölbe mit geschlossenen Stirnseiten"""
    seg = 14
    P = (lambda u, w, h: (u, w, h)) if axis == "y" else (lambda u, w, h: (w, u, h))
    a0, a1, b0, b1 = (x0, x1, y0, y1) if axis == "y" else (y0, y1, x0, x1)
    c, r = (a0 + a1) / 2, (a1 - a0) / 2
    arc = [(c - math.cos(math.pi * i / seg) * r, z + math.sin(math.pi * i / seg) * rise) for i in range(seg + 1)]
    v = [P(u, w, h) for w in (b0, b1) for (u, h) in arc]
    k = seg + 1
    lib.mesh("barrel", v, [(i, i + 1, k + i + 1, k + i) for i in range(seg)] + [tuple(range(k)), tuple(range(2 * k - 1, k - 1, -1))], M[m])
    for j in range(ribs):
        w = b0 + (b1 - b0) * (j + 0.5) / ribs
        for p, q in zip(arc, arc[1:]):
            bd.limb(P(p[0], w, p[1] + 0.004), P(q[0], w, q[1] + 0.004), 0.018, M["marble"], 0.018)
    return arc


def temple_house(x0, y0, x1, y1, z, h, r, nx, ny, M, porch=0.62, wall="marble", roof="tiles", accent="gold", rise=0.5, back_gap=0.14, doors=(0.0,), door=(0.34, 0.72), side_cols=True):
    """Podiumstempel: Cella, Säulen ringsum oder nur vorn, Gebälk und Satteldach"""
    xm = (x0 + x1) / 2
    c0, c1 = (x0 + 0.28, x1 - 0.28) if side_cols else (x0 + 0.02, x1 - 0.02)
    lib.box(c0, y0 + back_gap, z, c1, y1 - porch, z + h, M[wall], bevel=0.004)
    lm.pilasters(c0, y0 + back_gap, c1, y1 - porch, z, z + h - 0.02, M, 0.40, w=0.034)
    for u in doors:
        lm.bronze_door(xm + u, y1 - porch, door[0], door[1], z, M)
    for i in range(nx):
        x = x0 + (x1 - x0) * i / (nx - 1)
        lib.column(x, y1, z, h - 0.03, r, M["marble"])
        if i in (0, nx - 1) or nx >= 8 and i in (2, nx - 3):
            lib.column(x, y1 - porch * 0.5, z, h - 0.03, r, M["marble"])
    if side_cols:
        for i in range(ny):
            y = y0 + (y1 - porch - y0) * i / (ny - 1) if ny > 1 else y0
            for x in (x0, x1):
                lib.column(x, y, z, h - 0.03, r, M["marble"])
        for i in range(1, nx - 1):
            lib.column(x0 + (x1 - x0) * i / (nx - 1), y0, z, h - 0.03, r, M["marble"])
    o = r + 0.03
    lm.cornice(x0 - o, y0 - o, x1 + o, y1 + o, z + h, M, accent=accent, h=0.15, out=0.06)
    lm.roofed(x0 - o, y0 - o, x1 + o, y1 + o, z + h + 0.15, rise, M, roof=roof, over=0.06)


# ================================================================ Tempel
def capitolium(rng, M):
    """Kapitol: Tempel der drei Stadtgötter auf einem gewaltigen Unterbau"""
    lm.paved(5.0, M, rng, field="travertine")
    own(M)
    X0, Y0, X1, Y1, Z = 0.42, 0.32, 4.58, 3.72, 0.74
    podium(X0, Y0, X1, Y1, 0, Z, M, "stone", 0.05)
    for (a, b, y, f) in ((X0 + 0.12, 1.42, Y1, "+y"), (3.58, X1 - 0.12, Y1, "+y"), (X0 + 0.12, X1 - 0.12, Y0, "-y"), (Y0 + 0.12, Y1 - 0.12, X1, "+x"), (Y0 + 0.12, Y1 - 0.12, X0, "-x")):
        arcade(a, b, y, 0.08, Z - 0.16, f, M, 0.42, 0.115)
    for (a, b, c, d) in ((X0, Y0, X1, Y0), (X0, Y0, X0, Y1), (X1, Y0, X1, Y1), (X0, Y1, 1.42, Y1), (3.58, Y1, X1, Y1)):      # Brüstung
        n = max(2, int(math.hypot(c - a, d - b) / 0.10))
        for i in range(n + 1):
            orn.turned(a + (c - a) * i / n, b + (d - b) * i / n, [(Z, 0.018), (Z + 0.05, 0.026), (Z + 0.11, 0.012), (Z + 0.13, 0.020)], M["marble"], 8)
        lib.box(min(a, c) - 0.03, min(b, d) - 0.03, Z + 0.13, max(a, c) + 0.03, max(b, d) + 0.03, Z + 0.165, M["travertine"], bevel=0.004)
    # Freitreppe in zwei Läufen mit Wangen
    n = 13
    for i in range(n):
        z1 = Z / n * (i + 1)
        lib.box(1.52, Y1 - 0.02, z1 - Z / n, 3.48, Y1 + 0.070 * (n - i), z1, M["marble"], bevel=0.004)
    for s in (-1, 1):
        x = 2.5 + s * 1.09
        lib.box(x - 0.13, Y1 - 0.02, 0, x + 0.13, Y1 + 0.40, Z, M["travertine"], bevel=0.006)
        lib.box(x - 0.13, Y1 + 0.38, 0, x + 0.13, Y1 + 0.98, 0.30, M["travertine"], bevel=0.006)
        orn.statue(x, Y1 + 0.20, Z, M["gold"], 1.0, long=True, sleeves=False, hair="crest", hands=((0.05, -0.14, 0.46), (0.05, 0.10, 0.28)))
        orn.turned(x, Y1 + 0.68, [(0.30, 0.05), (0.33, 0.03), (0.42, 0.09), (0.45, 0.10), (0.44, 0.05)], M["bronze"], 18)
        flames(x, Y1 + 0.68, 0.43, 0.9, M)
    # Tempel mit drei Türen für Jupiter, Juno und Minerva
    x0, y0, x1, y1 = 1.12, 0.72, 3.88, 3.18
    podium(x0 - 0.10, y0 - 0.10, x1 + 0.10, y1 + 0.10, Z, Z + 0.22, M)
    lm.stair(1.60, y0, 3.40, y1 + 0.14, Z + 0.22, 1, "+y", M["marble"], 0.02)
    for i in range(3):
        lib.box(1.40, y1, Z, 3.60, y1 + 0.34 - i * 0.07, Z + 0.073 * (i + 1), M["marble"], bevel=0.004)
    temple_house(x0, y0, x1, y1, Z + 0.22, 1.30, 0.076, 6, 5, M, porch=0.80, roof="tiles_gilt", rise=0.62, doors=(-0.74, 0.0, 0.74), door=(0.36, 0.82))
    # Viergespann auf einem Sockel über dem First, mit allen Hufen auf festem Grund
    top = Z + 0.22 + 1.30 + 0.15 + 0.72
    lib.box(2.08, y1 - 1.00, top - 0.40, 2.92, y1 + 0.02, top - 0.03, M["marble"], bevel=0.005)
    lib.box(2.05, y1 - 1.03, top - 0.03, 2.95, y1 + 0.05, top, M["travertine"], bevel=0.005)
    lm.quadriga(2.5, y1 - 0.56, top, M)
    for x in (0.80, 4.20):
        for y in (1.10, 2.10, 3.10):
            orn.turned(x, y, [(Z, 0.10), (Z + 0.03, 0.08), (Z + 0.05, 0.04), (Z + 0.10, 0.10), (Z + 0.13, 0.11)], M["marble"], 16)
            lib.blob(x, y, Z + 0.17, 0.10, M["foliage"], disp=0.2, subdiv=2, seed=int(y * 7))
    altar(2.5, 4.62, M, 0.8)
    for x in (0.52, 4.48):
        lm.rider(x, 4.42, M, 1.05, "gold")
    for x in (1.10, 3.90):
        lm.banner(x, 4.62, M, 1.0, "cloth_purple")


def temple_mars(rng, M):
    """Tempel des rächenden Mars vor seiner hohen Brandmauer"""
    lm.paved(4.0, M, rng)
    for (a, b) in ((0.18, 3.82),):      # Brandmauer aus dunklem Peperin
        lib.box(a, 0.16, 0, b, 0.42, 2.02, M["stone_dark"], bevel=0.006)
        for z in (0.62, 1.32, 2.02):
            lib.box(a - 0.03, 0.13, z, b + 0.03, 0.45, z + 0.07, M["travertine"], bevel=0.006)
        for z in (0.10, 0.76, 1.44):
            for i in range(8):
                u = a + (b - a) * (i + 0.5) / 8
                niche(u, 0.42, z, 0.11, 0.42, "+y", M, "stone")
                niche(u, 0.16, z, 0.11, 0.42, "-y", M, "stone")
    x0, y0, x1, y1, z = 1.08, 0.62, 2.92, 2.62, 0.40
    podium(x0 - 0.12, y0 - 0.10, x1 + 0.12, y1 + 0.12, 0, z, M)
    n = 8
    for i in range(n):
        lib.box(x0 + 0.12, y1, z / n * i, x1 - 0.12, y1 + 0.12 + 0.062 * (n - i), z / n * (i + 1), M["marble"], bevel=0.004)
    for x in (x0 - 0.02, x1 + 0.02):
        lib.box(x - 0.12, y1 + 0.10, 0, x + 0.12, y1 + 0.60, z, M["marble"], bevel=0.006)
        orn.statue(x, y1 + 0.38, z, M["bronze"], 0.85, sleeves=False, cloak="x", hair="crest", hands=((0.05, -0.14, 0.44), (0.04, 0.10, 0.28)))
    temple_house(x0, y0, x1, y1, z, 1.22, 0.064, 8, 6, M, porch=0.66, roof="tiles_dark", accent="canvas_red", rise=0.48, door=(0.36, 0.78))
    # Säulenhallen mit Rundnischen, darin die Ahnen der Stadt
    lm.portico(0.18, 0.44, 0.66, 3.45, 0.10, 0.66, M, "+x", 0.28, wall="plaster_red", ends="ab")
    lm.portico(3.34, 0.44, 3.82, 3.45, 0.10, 0.66, M, "-x", 0.28, wall="plaster_red", ends="ab")
    hall_front(0.18, 3.82, 0.44, 3.47, 0.94, 7, M)
    altar(2.0, 3.46, M, 0.9)
    for (x, y) in ((1.22, 3.52), (2.78, 3.52)):
        lm.banner(x, y, M, 1.10)
    for (x, y, k) in ((0.44, 3.72, 1), (3.56, 3.72, 1)):
        lm.on_plinth(x, y, M, 0.34, 0.12, 0.95, "bronze", kind=k)
    for (x, y) in ((1.55, 3.74), (2.45, 3.74)):
        lm.orn_brazier(x, y, M, rng, 1.1)


def temple_vesta(rng, M):
    """Rundtempel mit dem ewigen Herdfeuer"""
    cx, cy = 1.0, 0.96
    lib.cylinder(cx, cy, 0, 0.012, 0.97, M["travertine"], seg=72)
    orn.turned(cx, cy, [(0.0, 0.84), (0.05, 0.84), (0.055, 0.78), (0.23, 0.78), (0.235, 0.83), (0.28, 0.83), (0.281, 0.02)], M["marble"], 72)
    for i in range(5):
        lib.box(cx - 0.24, cy + 0.6, 0.056 * i, cx + 0.24, cy + 0.80 + 0.045 * (5 - i), 0.056 * (i + 1), M["marble"], bevel=0.004)
    for s in (-1, 1):
        lib.box(cx + s * 0.30 - 0.05, cy + 0.6, 0, cx + s * 0.30 + 0.05, cy + 0.98, 0.28, M["travertine"], bevel=0.005)
    lib.cylinder(cx, cy, 0.28, 1.14, 0.46, M["marble"], seg=60)
    lm.bronze_door(cx, cy + 0.455, 0.22, 0.52, 0.28, M)
    n = 18
    for k in range(n):      # Gitter zwischen den Säulen
        a = (k + 0.5) * TAU / n
        if abs(a - math.pi / 2) < 0.4:
            continue
        x, y = cx + math.cos(a) * 0.462, cy + math.sin(a) * 0.462
        lib.sphere(x, y, 0.86, 0.035, M["lamp" if lib.LIGHTS else "black"], rz=0.10, seg=10)
    ring(cx, cy, 0.28, 0.84, 0.70, n, 0.044, M, TAU / n / 2 + math.pi / 2)
    entab_ring(cx, cy, 1.14, 0.70, M, 0.26, 0.15, "canvas_red")
    orn.turned(cx, cy, [(1.29, 0.79), (1.31, 0.80), (1.40, 0.62), (1.52, 0.38), (1.60, 0.21), (1.62, 0.21), (1.62, 0.17)], M["bronze"], 72)
    for k in range(24):
        a = k * TAU / 24
        pts = [(1.312, 0.795), (1.402, 0.62), (1.522, 0.38), (1.602, 0.21)]
        for (z0, r0), (z1, r1) in zip(pts, pts[1:]):
            bd.limb((cx + math.cos(a) * r0, cy + math.sin(a) * r0, z0), (cx + math.cos(a) * r1, cy + math.sin(a) * r1, z1), 0.010, M["bronze"], 0.010)
        lib.sphere(cx + math.cos(a) * 0.775, cy + math.sin(a) * 0.775, 1.315, 0.020, M["terracotta"], seg=8)
    # Rauchabzug: über dem Feuer steht ein kleines Dach auf Stützen
    for k in range(8):
        a = k * TAU / 8
        lib.cylinder(cx + math.cos(a) * 0.17, cy + math.sin(a) * 0.17, 1.60, 1.76, 0.014, M["bronze"], seg=8)
    flames(cx, cy, 1.56, 0.85, M)
    orn.turned(cx, cy, [(1.76, 0.21), (1.78, 0.22), (1.84, 0.10), (1.88, 0.02)], M["bronze"], 32)
    lib.sphere(cx, cy, 1.91, 0.035, M["gold"])
    for s in (-1, 1):
        lm.orn_brazier(cx + s * 0.52, cy + 0.86, M, rng, 0.9)


def hall_front(xa, xb, y0, y1, z, n, M, rear=0, x_end=0.0):
    """Außenseiten von Seitenhallen (und mit rear Feldern der Halle bei y0): Pfeiler, Gesims und Blendbögen statt einer
    kahlen Wand; n = Zahl der Felder. Steht nur links eine Halle, ist xb = 0 und x_end das Ende der hinteren"""
    def bar(u0, u1, at, face, z0, z1, o):
        c = (at - o, u0, z0, at + o, u1, z1) if face[1] == "x" else (u0, at - o, z0, u1, at + o, z1)
        lib.box(*c, M["marble"], bevel=0.003)
    for (at, face, u0, u1, k) in ((xa, "-x", y0, y1, n), (xb, "+x", y0, y1, n if xb else 0), (y0, "-y", xa, xb or x_end, rear)):
        if not k:
            continue
        step = (u1 - u0 - 0.13) / k
        for i in range(k + 1):
            u = u0 + 0.06 + i * step
            bar(u - 0.035, u + 0.035, at, face, 0, z - 0.04, 0.022)
            if i < k:
                c = u + step / 2
                niche(*((at, c) if face[1] == "x" else (c, at)), 0.24, 0.10, z * 0.49, face, M, "stone_dark")
        bar(u0, u1, at, face, z - 0.06, z, 0.035)


def stag(x, y, z, M, m="gold"):
    """Hirsch der Diana, aus dem Pferd geformt"""
    bd.horse(x, y, z, M[m], s=0.75)
    for s in (-1, 1):
        base = (x + 0.165, y + s * 0.012, z + 0.40)
        tip = (x + 0.11, y + s * 0.10, z + 0.58)
        bd.limb(base, tip, 0.008, M[m], 0.005)
        for t, q in ((0.35, 0.07), (0.7, 0.05)):
            p = tuple(base[i] + (tip[i] - base[i]) * t for i in range(3))
            bd.limb(p, (p[0] + q, p[1] + s * 0.02, p[2] + 0.06), 0.006, M[m], 0.004)


def temple_diana(rng, M):
    """Dianatempel im heiligen Hain"""
    import nature
    bd.lawn(0.0, 0.0, 3.0, 3.0, M, rng, 700)
    x0, y0, x1, y1, z = 0.98, 0.50, 2.12, 1.86, 0.20
    for i in range(3):
        o = 0.26 - i * 0.07
        lib.box(x0 - o, y0 - o, z / 3 * i, x1 + o, y1 + o, z / 3 * (i + 1), M["marble"], bevel=0.005)
    temple_house(x0, y0, x1, y1, z, 0.94, 0.050, 6, 6, M, porch=0.42, wall="plaster_white", roof="tiles", accent="cloth_blue", rise=0.34, door=(0.24, 0.56))
    bd.stepping_path([(1.55, 2.14), (1.60, 2.42), (1.42, 2.70), (1.50, 2.96)], M, 0.11)
    lib.box(2.02, 2.28, 0, 2.52, 2.52, 0.16, M["marble"], bevel=0.006)
    stag(2.24, 2.40, 0.16, M)
    altar(1.02, 2.44, M, 0.62)
    for (x, y, h) in ((0.30, 0.34, 1.25), (0.28, 1.10, 1.05), (0.34, 1.86, 1.2), (2.70, 0.92, 1.1)):
        nature.cypress(rng, M, x, y, h, 0.105)
    nature.umbrella_pine(rng, M, 2.62, 0.34, 0.92)
    nature.oak(rng, M, 0.44, 2.52, 0.80)
    nature.olive_tree(rng, M, 2.66, 1.70, 0.85)
    nature.bush(rng, M, 2.78, 2.72, 0.6, "petal_white")
    nature.bush(rng, M, 0.62, 1.48, 0.45, "petal_pink")
    for (x, y) in ((1.88, 2.74), (0.84, 2.86)):
        lib.flowers(x - 0.16, y - 0.10, x + 0.16, y + 0.10, 60, 0.08, rng, ["violet", "white"], 0.022)


def sanctuary_fortuna(rng, M):
    """Terrassenheiligtum: drei Stufen mit Bogenhallen, Freitreppen, Rundhalle und Tholos obenauf"""
    S = 6.0
    lm.paved(S, M, rng, field="travertine")
    lv = ((4.62, 0.62, 0.18), (3.28, 1.24, 0.34), (1.98, 1.86, 0.50))      # Vorderkante, Höhe, Einzug
    z0 = 0.0
    for k, (y1, z1, x) in enumerate(lv):
        podium(x, 0.20, S - x, y1, z0, z1, M, "plaster_white" if k % 2 else "travertine", 0.04)
        for (a, b, y, f) in ((x + 0.10, 2.36, y1, "+y"), (3.64, S - x - 0.10, y1, "+y"), (0.40, y1 - 0.10, S - x, "+x"), (0.40, y1 - 0.10, x, "-x")):
            arcade(a, b, y, z0 + 0.06, z1 - z0 - 0.12, f, M, 0.44, 0.125, fill="black" if k != 1 else "plaster_red")
        arcade(x + 0.10, S - x - 0.10, 0.20, z0 + 0.06, z1 - z0 - 0.12, "-y", M, 0.52, 0.13, fill="stone")
        n = 10
        for i in range(n):      # Freitreppe in der Mitte
            h = (z1 - z0) / n
            lib.box(2.52, y1 - 0.02, z0 + h * i, 3.48, y1 + 0.072 * (n - i), z0 + h * (i + 1), M["marble"], bevel=0.004)
        for s in (-1, 1):
            u = 3.0 + s * 0.56
            lib.box(u - 0.08, y1 - 0.02, z0, u + 0.08, y1 + 0.34, z1, M["travertine"], bevel=0.005)
            lib.box(u - 0.08, y1 + 0.30, z0, u + 0.08, y1 + 0.78, z0 + 0.22, M["travertine"], bevel=0.005)
            if k < 2:
                orn.statue(u, y1 + 0.16, z1, M["marble"], 0.72, long=True, toga="x" if s > 0 else None, hair="bun" if s < 0 else "wreath", hands=((0.10, -0.06, 0.40), (0.05, 0.09, 0.28)))
            orn.turned(u, y1 + 0.62, [(z0 + 0.22, 0.05), (z0 + 0.25, 0.025), (z0 + 0.33, 0.07), (z0 + 0.35, 0.075)], M["marble"], 14)
            lib.blob(u, y1 + 0.62, z0 + 0.38, 0.07, M["foliage"], disp=0.2, subdiv=2, seed=k * 2 + s)
        z0 = z1
    # Bäume und Kübel auf den beiden unteren Terrassen
    for (y, z, xs) in ((4.02, 0.62, (0.52, 1.10, 1.68)), (2.70, 1.24, (0.70, 1.32, 1.94))):
        for x in xs:
            for u in (x, S - x):
                potted_cypress(u, y, z, 0.80, M)
    for u in (0.76, 1.36, S - 1.36, S - 0.76):
        for y in (0.46, 1.62):
            potted_cypress(u, y, 1.86, 0.62, M)
        orn.statue(u, 1.04, 1.86 + 0.16, M["marble"], 0.72, sleeves=False, cloak="x", hands=((0.05, -0.14, 0.44), (0.04, 0.10, 0.28)))
        lib.box(u - 0.10, 0.94, 1.86, u + 0.10, 1.14, 2.02, M["travertine"], bevel=0.006)
    # Obere Terrasse: geschwungene Doppelhalle um den Rundtempel
    Z, cx, cy = 1.86, 3.0, 1.42
    R, n = 1.12, 15
    a0, a1 = math.radians(176), math.radians(364)
    for (r, h) in ((R, 0.56), (R - 0.26, 0.56)):
        for i in range(n):
            a = a0 + (a1 - a0) * i / (n - 1)
            lib.column(cx + math.cos(a) * r, cy + math.sin(a) * r, Z, h, 0.032, M["marble"])
    seg = 28
    P = lambda a, r, z: (cx + math.cos(a) * r, cy + math.sin(a) * r, z)
    v, f = [], []
    prof = [(R - 0.32, Z + 0.58), (R + 0.06, Z + 0.58), (R + 0.06, Z + 0.70), (R - 0.13, Z + 0.86), (R - 0.32, Z + 0.70)]
    for i in range(seg + 1):
        a = a0 - 0.05 + (a1 - a0 + 0.10) * i / seg
        v += [P(a, r, z) for (r, z) in prof]
    k = len(prof)
    roof, body = [], []
    for i in range(seg):
        for j in range(k):
            q = (i * k + j, (i + 1) * k + j, (i + 1) * k + (j + 1) % k, i * k + (j + 1) % k)
            (roof if j in (2, 3) else body).append(q)
    ends = [tuple(range(k)), tuple(range(seg * k + k - 1, seg * k - 1, -1))]
    lib.mesh("exedra", v, body + ends, M["marble"])
    lib.mesh("exedra_roof", v, roof, M["terracotta"], recalc=False)
    lib.cylinder(cx, cy, Z, Z + 0.10, 0.62, M["marble"], seg=48)
    lib.cylinder(cx, cy, Z + 0.10, Z + 0.86, 0.32, M["plaster_white"], seg=40)
    lm.bronze_door(cx, cy + 0.315, 0.18, 0.44, Z + 0.10, M)
    ring(cx, cy, Z + 0.10, 0.76, 0.50, 12, 0.040, M, TAU / 24 + math.pi / 2)
    entab_ring(cx, cy, Z + 0.86, 0.50, M, 0.22, 0.13, "gold")
    orn.turned(cx, cy, [(Z + 0.99, 0.57), (Z + 1.01, 0.57), (Z + 1.14, 0.36), (Z + 1.26, 0.13), (Z + 1.28, 0.05)], M["bronze"], 48)
    orn.statue(cx, cy, Z + 1.27, M["gold"], 0.62, long=True, sleeves=False, hair="bun", hands=((0.05, -0.14, 0.46), (0.05, 0.10, 0.28)))
    for x in (0.66, 5.34):
        lm.on_plinth(x, 5.44, M, 0.32, 0.12, 0.95, "bronze", kind=2)
    for (x0, x1) in ((1.05, 2.15), (3.85, 4.95)):
        lm.pool(x0, 5.22, x1, 5.66, M)
        bd.fountain((x0 + x1) / 2, 5.44, 0.10, M)
    altar(3.0, 5.62, M, 0.8)


# ================================================================ Thermen
def great_baths(rng, M):
    """Kaiserthermen: Kreuzgewölbe, Kuppelsaal, Schwimmbecken, Säulenhöfe und Gärten"""
    S = 6.0
    lm.paved(S, M, rng, field="travertine")
    lib.box(0.22, 0.20, 0, 5.78, 4.62, 0.10, M["travertine"], bevel=0.006)
    # Seitenflügel
    for (x0, x1) in ((0.36, 1.72), (4.28, 5.64)):
        lib.box(x0, 0.62, 0.10, x1, 1.55, 0.98, M["brick"], bevel=0.004)
        lib.box(x0, 3.20, 0.10, x1, 4.30, 0.98, M["brick"], bevel=0.004)
        for (y0, y1) in ((0.62, 1.55), (3.20, 4.30)):
            lm.windows(x0, y0, x1, y1, 0.42, 0.15, 0.32, M, 0.46, mat="marble")
            lm.cornice(x0, y0, x1, y1, 0.98, M, h=0.09)
            lib.hip_roof(x0, y0, x1, y1, 1.07, 0.30, M["tiles"], over=0.06)
        # Ringerhof mit Säulengang
        lib.ground_plane(x0, 1.55, x1, 3.20, M["travertine"], z=0.104)
        lm.portico(x0, 1.55, x1, 1.86, 0.14, 0.46, M, "+y", 0.24, 0.026, back=False)
        lm.portico(x0, 2.89, x1, 3.20, 0.14, 0.46, M, "-y", 0.24, 0.026, back=False)
        outer = x0 < 3
        lm.portico(x0 if outer else x1 - 0.31, 1.86, x0 + 0.31 if outer else x1, 2.89, 0.14, 0.46, M, "+x" if outer else "-x", 0.26, 0.026, wall="brick")
        # die Außenmauer läuft in einem Stück bis an die Eckbauten
        wx = x0 - 0.012 if outer else x1 - 0.05
        lib.box(wx, 1.54, 0.09, wx + 0.062, 3.21, 0.89, M["brick"])
        lib.box(wx - 0.012, 1.55, 0.09, wx + 0.074, 3.20, 0.20, M["stone"], bevel=0.004)
        lib.box(wx - 0.02, 1.55, 0.87, wx + 0.082, 3.20, 0.92, M["marble"], bevel=0.004)
        lm.windows(x0 - 0.012, 1.55, x1 + 0.012, 3.20, 0.40, 0.13, 0.22, M, 0.41, "x" if outer else "X", mat="marble")
        for j in range(2):
            cx = (x0 + x1) / 2 + (0.14 if outer else -0.14)
            orn.statue(cx + (j - 0.5) * 0.34, 2.38, 0.10, M["skin"], 0.62, facing=(1 - 2 * j, 0), sleeves=False, hands=((0.12, -0.05, 0.40), (0.12, 0.05, 0.36)))
    # Große Halle: hoch, mit drei Quertonnen und Thermenfenstern
    x0, y0, x1, y1, h = 1.72, 1.30, 4.28, 2.72, 1.42
    lib.box(x0, y0, 0.10, x1, y1, h, M["brick"], bevel=0.004)
    lib.box(x0 - 0.012, y0 - 0.012, 0.10, x1 + 0.012, y1 + 0.012, 0.44, M["marble"], bevel=0.004)
    w = (x1 - x0) / 3
    for i in range(3):
        a = x0 + w * i
        barrel(a + 0.05, y0 - 0.05, a + w - 0.05, y1 + 0.05, h, 0.44, M, "plaster_white", "y", 3)
        for (y, f) in ((y1 + 0.052, "+y"), (y0 - 0.052, "-y")):
            niche(a + w / 2, y, h - 0.02, 0.27, 0.34, f, M, "lamp" if lib.LIGHTS else "black", "marble")
            for u in (-0.10, 0.10):
                lib.wall_box(a + w / 2, y, u - 0.016, u + 0.016, 0.0, 0.022, h - 0.02, h + 0.24, f, M["marble"])
    barrel(x0 - 0.04, 1.62, x1 + 0.04, 2.40, h, 0.40, M, "plaster_white", "x", 0)
    for i in range(4):
        for y in (y0 - 0.02, y1 + 0.02):
            u = x0 + w * i
            lib.box(u - 0.07, y - 0.09, 0.10, u + 0.07, y + 0.09, h + 0.10, M["marble"], bevel=0.006)
            lib.box(u - 0.09, y - 0.11, h + 0.10, u + 0.09, y + 0.11, h + 0.16, M["travertine"], bevel=0.005)
    # Kuppelsaal an der Schauseite
    cx, cy, R = 3.0, 3.42, 0.80
    lib.cylinder(cx, cy, 0.10, 1.40, R, M["brick"], seg=64)
    lib.cylinder(cx, cy, 0.10, 0.44, R + 0.012, M["marble"], seg=64)
    for k in range(16):
        a = k * TAU / 16 + TAU / 32
        lib.sphere(cx + math.cos(a) * (R - 0.02), cy + math.sin(a) * (R - 0.02), 0.98, 0.085, M["lamp" if lib.LIGHTS else "black"], rz=0.19, seg=14)
        b = k * TAU / 16
        lib.column(cx + math.cos(b) * (R + 0.015), cy + math.sin(b) * (R + 0.015), 0.44, 0.92, 0.032, M["marble"])
    entab_ring(cx, cy, 1.38, R, M, 0.10, 0.12)
    lm.dome(cx, cy, 1.50, R - 0.03, M, "plaster_white", oculus=0.18)
    # Eingangshalle davor
    lib.box(2.30, 4.05, 0, 3.70, 4.78, 0.14, M["marble"], bevel=0.005)
    lm.stair(2.40, 4.0, 3.60, 4.78, 0.14, 3, "+y", M["marble"], 0.06)
    for i in range(6):
        lib.column(2.40 + 1.20 * i / 5, 4.68, 0.14, 0.72, 0.044, M["marble"])
    lib.box(2.36, 4.05, 0.14, 3.64, 4.36, 0.88, M["marble"], bevel=0.004)
    lm.bronze_door(3.0, 4.36, 0.30, 0.54, 0.14, M)
    lm.cornice(2.34, 4.05, 3.66, 4.74, 0.88, M, accent="cloth_blue", h=0.11)
    lm.roofed(2.34, 4.05, 3.66, 4.74, 0.99, 0.30, M)
    # Freibecken auf der Rückseite, vorn Gartenparterres
    lm.pool(1.90, 0.34, 4.10, 1.12, M, 0.16)
    for i in range(7):
        lib.column(1.95 + 2.10 * i / 6, 0.27, 0.10, 0.52, 0.030, M["marble"])
    lib.box(1.86, 0.21, 0.63, 4.14, 0.33, 0.72, M["marble"], bevel=0.004)
    for (x0, x1) in ((0.30, 2.10), (3.90, 5.70)):
        green(x0, 4.92, x1, 5.72, M, rng)
        lm.pool(x0 + 0.55, 5.14, x1 - 0.55, 5.50, M)
        bd.fountain((x0 + x1) / 2, 5.32, 0.09, M)
        for (u, y) in ((x0 + 0.22, 5.14), (x0 + 0.22, 5.50), (x1 - 0.22, 5.14), (x1 - 0.22, 5.50)):
            lm.cypress(u, y, M, 0.62)
    for x in (2.36, 3.64):
        lm.on_plinth(x, 5.40, M, 0.30, 0.11, 0.85, "bronze", kind=int(x > 3))
    lib.cylinder(5.30, 0.42, 0.1, 1.70, 0.09, M["brick"], seg=14, r_top=0.07)
    lib.cylinder(0.70, 0.42, 0.1, 1.70, 0.09, M["brick"], seg=14, r_top=0.07)


# ================================================================ Denkmäler
def mausoleum(rng, M):
    """Kaisergrab: Rundbau mit Erdhügel, Zypressenkranz und vergoldetem Standbild"""
    import nature
    lm.paved(4.0, M, rng, field="travertine")
    cx, cy = 2.0, 1.90
    podium(cx - 1.62, cy - 1.62, cx + 1.62, cy + 1.62, 0, 0.42, M)
    for (a, b, y, f) in ((cx - 1.55, cx + 1.55, cy + 1.62, "+y"), (cx - 1.55, cx + 1.55, cy - 1.62, "-y"), (cy - 1.55, cy + 1.55, cx + 1.62, "+x"), (cy - 1.55, cy + 1.55, cx - 1.62, "-x")):
        for i in range(12):      # Girlandenfries
            u = a + (b - a) * (i + 0.5) / 12
            s = 1 if f[0] == "+" else -1
            pts = [(-0.10 + 0.20 * t / 6, 0.26 - 0.06 * math.sin(math.pi * t / 6)) for t in range(7)]
            for p, q in zip(pts, pts[1:]):
                P = lambda c: (u + c[0], y + s * 0.006, c[1]) if f[1] == "y" else (y + s * 0.006, u + c[0], c[1])
                bd.limb(P(p), P(q), 0.014, M["travertine"], 0.014)
    for (x, y) in ((-1.5, -1.5), (1.5, -1.5), (-1.5, 1.5), (1.5, 1.5)):
        lib.box(cx + x - 0.11, cy + y - 0.11, 0.42, cx + x + 0.11, cy + y + 0.11, 0.56, M["marble"], bevel=0.006)
        bd.horse(cx + x, cy + y, 0.56, M["bronze"], s=0.85)
    R = 1.40
    lib.cylinder(cx, cy, 0.42, 1.12, R, M["marble"], seg=96)
    for k in range(28):
        a = k * TAU / 28
        lib.column(cx + math.cos(a) * (R + 0.010), cy + math.sin(a) * (R + 0.010), 0.42, 0.66, 0.034, M["marble"])
    entab_ring(cx, cy, 1.10, R, M, 0.10, 0.14, "gold")
    # Tor
    lib.box(cx - 0.36, cy + 1.25, 0.42, cx + 0.36, cy + 1.50, 1.02, M["travertine"], bevel=0.005)
    lm.bronze_door(cx, cy + 1.50, 0.26, 0.42, 0.42, M)
    lib.box(cx - 0.40, cy + 1.25, 1.02, cx + 0.40, cy + 1.54, 1.08, M["marble"], bevel=0.005)
    for i in range(7):
        lib.box(cx - 0.36, cy + 1.60, 0.059 * i, cx + 0.36, cy + 1.68 + 0.05 * (7 - i), 0.059 * (i + 1), M["marble"], bevel=0.004)
    # Erdhügel mit Zypressen
    orn.turned(cx, cy, [(1.22, R - 0.06), (1.30, R - 0.20), (1.46, 0.86), (1.50, 0.70)], M["lawn"], 72)
    for (r, n, h, z) in ((1.16, 18, 0.62, 1.24),):
        for k in range(n):
            a = k * TAU / n + 0.1
            x, y = cx + math.cos(a) * r, cy + math.sin(a) * r
            m = 7
            for i in range(m):
                t = (i + 0.5) / m
                lib.blob(x, y, z + t * h, max(0.02, 0.085 * math.sin(math.pi * min(1, 0.22 + t * 0.80)) ** 0.8), M["foliage_dark"], rz=h / m * 1.25, disp=0.2, subdiv=2, seed=k + i)
    for k in range(40):
        a, r = k * 2.4, 0.80 + 0.30 * ((k * 7) % 10) / 10
        lib.stalks(cx + math.cos(a) * r - 0.05, cy + math.sin(a) * r - 0.05, cx + math.cos(a) * r + 0.05, cy + math.sin(a) * r + 0.05, 1, 0.03, M["leaf_grass"], rng)
    # Obergeschoss: Säulenring, Kegeldach, Standbild
    lib.cylinder(cx, cy, 1.40, 2.16, 0.52, M["marble"], seg=60)
    lib.cylinder(cx, cy, 1.40, 1.56, 0.80, M["marble"], seg=60)
    ring(cx, cy, 1.56, 0.58, 0.70, 18, 0.036, M)
    entab_ring(cx, cy, 2.14, 0.70, M, 0.24, 0.13, "gold")
    orn.turned(cx, cy, [(2.27, 0.77), (2.29, 0.77), (2.44, 0.50), (2.56, 0.24), (2.58, 0.17), (2.66, 0.16), (2.67, 0.18), (2.70, 0.18)], M["bronze"], 60)
    orn.statue(cx, cy, 2.70, M["gold"], 1.25, long=True, toga="x", hair="wreath", hands=((0.10, -0.12, 0.46), (0.05, 0.10, 0.28)))
    for x in (0.52, 3.48):
        obelisk_shaft(x, 3.72, 0.0, 1.05, 0.075, M)
    for x in (1.18, 2.82):
        lm.orn_brazier(x, 3.76, M, rng, 1.0)


def obelisk_shaft(x, y, z, h, r, M, signs=False, rng=None):
    g = own(M)["granite"]
    lib.box(x - r * 1.9, y - r * 1.9, z, x + r * 1.9, y + r * 1.9, z + r * 0.7, M["travertine"], bevel=0.006)
    lib.box(x - r * 1.5, y - r * 1.5, z + r * 0.7, x + r * 1.5, y + r * 1.5, z + r * 2.8, M["marble"], bevel=0.006)
    lib.box(x - r * 1.7, y - r * 1.7, z + r * 2.8, x + r * 1.7, y + r * 1.7, z + r * 3.2, M["travertine"], bevel=0.005)
    z0 = z + r * 3.2
    t, tip = r * 0.66, r * 1.5
    v = [(x + a * q, y + b * q, zz) for (q, zz) in ((r, z0), (t, z0 + h)) for (a, b) in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    lib.mesh("obelisk", v, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7)], g)
    lib.mesh("pyramidion", [(x + a * t, y + b * t, z0 + h) for (a, b) in ((-1, -1), (1, -1), (1, 1), (-1, 1))] + [(x, y, z0 + h + tip)], [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], M["gold"])
    if signs:
        n = int(h / (r * 0.52))
        for i in range(1, n):      # eingetiefte Schriftzeichen auf allen vier Seiten
            zz = z0 + h * i / n
            q = r + (t - r) * i / n
            for f in ("+x", "+y", "-x", "-y"):
                for u in (-0.42, 0.10):
                    w = rng.uniform(0.16, 0.40) * r
                    hh = rng.uniform(0.10, 0.28) * r
                    cx, cy = (x + q * (1 if f == "+x" else -1), y) if f[1] == "x" else (x, y + q * (1 if f == "+y" else -1))
                    lib.wall_box(cx, cy, u * r, u * r + w, -0.01, 0.0035, zz, zz + hh, f, M["bronze"])
                    if rng.random() < 0.6:
                        lib.wall_box(cx, cy, u * r + w * 0.4, u * r + w * 0.55, -0.01, 0.0035, zz - hh * 0.8, zz + hh * 1.3, f, M["bronze"])


def obelisk(rng, M):
    """Obelisk aus rotem Granit zwischen wasserspeienden Löwen"""
    cx, cy = 1.0, 1.0
    lib.cylinder(cx, cy, 0, 0.014, 0.97, M["travertine"], seg=72)
    for i, (r, z) in enumerate(((0.86, 0.05), (0.80, 0.10))):
        lib.cylinder(cx, cy, 0, z, r, M["marble"], seg=72)
    orn.turned(cx, cy, [(0.10, 0.72), (0.22, 0.70), (0.225, 0.74), (0.26, 0.74), (0.261, 0.66), (0.20, 0.65), (0.20, 0.01)], M["marble"], 72)
    lib.cylinder(cx, cy, 0.18, 0.228, 0.66, M["water"], seg=60)
    lib.box(cx - 0.34, cy - 0.34, 0.10, cx + 0.34, cy + 0.34, 0.34, M["travertine"], bevel=0.008)
    obelisk_shaft(cx, cy, 0.34, 2.25, 0.135, M, True, rng)
    for (a, b) in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
        x, y = cx + a * 0.27, cy + b * 0.27
        lib.blob(x, y, 0.40, 0.085, M["marble"], rz=0.06, disp=0.05, subdiv=3)
        lib.sphere(x + a * 0.07, y + b * 0.07, 0.46, 0.055, M["marble"])
        lib.blob(x + a * 0.05, y + b * 0.05, 0.455, 0.072, M["marble"], disp=0.18, subdiv=3, seed=4)
        pts = [(x + a * (0.11 + 0.16 * t), y + b * (0.11 + 0.16 * t), 0.445 - 0.20 * t * t) for t in [i / 6 for i in range(7)]]
        for p, q in zip(pts, pts[1:]):
            bd.limb(p, q, 0.009, M["spray"], 0.008)


def altar_peace(rng, M):
    """Friedensaltar: Marmorschranken mit Ranken- und Figurenfries, innen der Altar"""
    lib.cylinder(1.0, 1.0, 0, 0.010, 0.98, M["travertine"], seg=64)
    x0, y0, x1, y1, z = 0.32, 0.26, 1.68, 1.50, 0.18
    podium(x0, y0, x1, y1, 0, z, M)
    for i in range(5):
        lib.box(0.72, y1, z / 5 * i, 1.28, y1 + 0.05 + 0.055 * (5 - i), z / 5 * (i + 1), M["marble"], bevel=0.004)
    t, H = 0.07, 0.86
    walls = [(x0, y0, x1, y0 + t), (x0, y0, x0 + t, y1), (x1 - t, y0, x1, y1), (x0, y1 - t, 0.78, y1), (1.22, y1 - t, x1, y1)]
    for (a, b, c, d) in walls:
        lib.box(a, b, z, c, d, H, M["marble"], bevel=0.003)
        lib.box(a - 0.02, b - 0.02, H, c + 0.02, d + 0.02, H + 0.05, M["travertine"], bevel=0.004)
        lib.box(a - 0.012, b - 0.012, 0.50, c + 0.012, d + 0.012, 0.53, M["travertine"], bevel=0.002)
        lib.box(a - 0.01, b - 0.01, z, c + 0.01, d + 0.01, z + 0.04, M["travertine"], bevel=0.002)
    lib.box(0.78, y1 - t, H - 0.12, 1.22, y1, H, M["marble"], bevel=0.003)
    lib.box(0.76, y1 - t - 0.02, H, 1.24, y1 + 0.02, H + 0.05, M["travertine"], bevel=0.004)

    def frieze(p, n):
        """p(u, d, z): u läuft 0..1 über die Wand, d nach außen"""
        for i in range(n):      # Prozession
            u = (i + 0.5) / n
            h = 0.22 + 0.025 * ((i * 5) % 3)
            lib.sphere(*p(u, 0.004, 0.55 + h * 0.42), 0.026, M["marble"], rz=h * 0.42, seg=9, rings=7)
            lib.sphere(*p(u, 0.010, 0.55 + h * 0.92), 0.018, M["marble"], seg=8, rings=6)
        k = max(1, n // 3)
        for i in range(k):      # Ranken
            c = (i + 0.5) / k
            for s in (-1, 1):
                pts = []
                for j in range(12):
                    a = j / 11 * 4.6
                    r = 0.11 * (1 - j / 14)
                    pts.append(p(c + s * (0.14 - math.cos(a) * r) / (k * 0.36), 0.004, 0.35 + math.sin(a) * r * 0.95))
                for g, q in zip(pts, pts[1:]):
                    bd.limb(g, q, 0.010, M["marble"], 0.009)
            lib.sphere(*p(c, 0.004, 0.36), 0.020, M["marble"], rz=0.12, seg=8)
    frieze(lambda u, d, h: (x1 + d, y0 + 0.08 + (y1 - y0 - 0.16) * u, h), 14)
    frieze(lambda u, d, h: (x0 - d, y0 + 0.08 + (y1 - y0 - 0.16) * u, h), 14)
    frieze(lambda u, d, h: (x0 + 0.08 + (x1 - x0 - 0.16) * u, y0 - d, h), 15)
    for (a, b) in ((x0 + 0.06, 0.74), (1.26, x1 - 0.06)):
        frieze(lambda u, d, h: (a + (b - a) * u, y1 + d, h), 4)
    for (x, y) in ((x0, y0), (x1, y0), (x0, y1), (x1, y1), (0.78, y1), (1.22, y1)):
        lib.box(x - 0.035, y - 0.035, z, x + 0.035, y + 0.035, H, M["marble"], bevel=0.003)
        lib.box(x - 0.045, y - 0.045, H - 0.05, x + 0.045, y + 0.045, H, M["gold"], bevel=0.003)
    altar(1.0, 0.86, M, 1.25, z)
    for x in (0.34, 1.66):
        lm.orn_brazier(x, 1.78, M, rng, 1.0)


CATALOG = {"capitolium": (capitolium, 5), "temple_mars": (temple_mars, 4), "temple_vesta": (temple_vesta, 2), "temple_diana": (temple_diana, 3),
           "sanctuary_fortuna": (sanctuary_fortuna, 6), "great_baths": (great_baths, 6), "mausoleum": (mausoleum, 4), "obelisk": (obelisk, 2), "altar_peace": (altar_peace, 2)}
