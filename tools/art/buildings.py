"""Alle übrigen Gebäude: Versorgung, Produktion, Lager, Kultur, Verwaltung, Schmuck."""
import math
import random
import lib
import materials as mt
from houses import (amphora, crate, sack, door_x, door_y, windows_x, windows_y, fence, potted_plant, round_hut)


def house(x0, y0, x1, y1, h, wall, M, roof="gable", axis="x", roof_h=0.3, roof_mat="tiles"):
    lib.walls(x0, y0, x1, y1, h, M[wall], plinth=None if wall == "wood" else "stone")
    if roof == "gable":
        lib.gable_roof(x0, y0, x1, y1, h, roof_h, M[roof_mat], axis=axis, gable_mat=M[wall])
    elif roof == "hip":
        lib.hip_roof(x0, y0, x1, y1, h, roof_h, M[roof_mat])
    elif roof == "flat":
        lib.box(x0 - 0.03, y0 - 0.03, h, x1 + 0.03, y1 + 0.03, h + 0.05, M["stone"])


def cypress_small(x, y, M, h=0.7):
    lib.cylinder(x, y, 0, 0.08, 0.02, M["bark"], seg=6)
    lib.blob(x, y, h * 0.5 + 0.04, 0.08, M["foliage_dark"], rz=h * 0.5, disp=0.3)


def figure(x, y, z, M, mat="bronze", s=1.0, arm=True):
    """Standbild in Toga mit Faltenwurf, wahlweise mit erhobenem Arm."""
    m = M[mat]
    seg = 20
    levels = [(0.0, 0.052, 0.010), (0.08, 0.046, 0.009), (0.17, 0.042, 0.006), (0.24, 0.050, 0.004), (0.285, 0.046, 0.0), (0.30, 0.016, 0.0)]
    verts = []
    for (h, r, fold) in levels:
        for i in range(seg):
            a = math.tau * i / seg
            rr = r + (fold if i % 2 else -fold)
            verts.append((x + math.cos(a) * rr * s * 0.8, y + math.sin(a) * rr * s, z + h * s))
    faces = [(l * seg + i, l * seg + (i + 1) % seg, (l + 1) * seg + (i + 1) % seg, (l + 1) * seg + i)
             for l in range(len(levels) - 1) for i in range(seg)]
    lib.mesh("toga", verts, faces, m, smooth=True)
    lib.sphere(x, y, z + 0.335 * s, 0.026 * s, m, rz=0.032 * s, seg=16, rings=10)
    limb((x, y + 0.045 * s, z + 0.27 * s), (x + 0.03 * s, y + 0.055 * s, z + 0.17 * s), 0.013 * s, m)
    if arm:
        limb((x, y - 0.045 * s, z + 0.27 * s), (x + 0.05 * s, y - 0.075 * s, z + 0.34 * s), 0.013 * s, m)
        limb((x + 0.05 * s, y - 0.075 * s, z + 0.34 * s), (x + 0.075 * s, y - 0.08 * s, z + 0.42 * s), 0.010 * s, m)
    else:
        limb((x, y - 0.045 * s, z + 0.27 * s), (x + 0.04 * s, y - 0.04 * s, z + 0.18 * s), 0.013 * s, m)


def limb(a, b, r, m, r2=None):
    """Runder Stab zwischen zwei Punkten (Arme, Beine, Hälse)."""
    r2 = r * 0.8 if r2 is None else r2
    d = [b[i] - a[i] for i in range(3)]
    n = math.sqrt(sum(c * c for c in d))
    d = [c / n for c in d]
    u = [-d[1], d[0], 0.0] if abs(d[2]) < 0.95 else [1.0, 0.0, 0.0]
    k = math.sqrt(sum(c * c for c in u))
    u = [c / k for c in u]
    v = [d[1] * u[2] - d[2] * u[1], d[2] * u[0] - d[0] * u[2], d[0] * u[1] - d[1] * u[0]]
    seg = 10
    verts = []
    for (p, rr) in ((a, r), (b, r2)):
        for i in range(seg):
            c, q = math.cos(math.tau * i / seg) * rr, math.sin(math.tau * i / seg) * rr
            verts.append(tuple(p[j] + u[j] * c + v[j] * q for j in range(3)))
    faces = [(i, (i + 1) % seg, seg + (i + 1) % seg, seg + i) for i in range(seg)] + [tuple(range(seg)), tuple(range(seg, 2 * seg))]
    lib.mesh("limb", verts, faces, m, smooth=True)


def horse(x, y, z, m, s=1.0):
    """Schreitendes Pferd in Richtung +x; z = Höhe der Hufe."""
    def P(a, b, c):
        return (x + a * s, y + b * s, z + c * s)
    lib.blob(x, y, z + 0.34 * s, 0.21 * s, m, ry=0.085 * s, rz=0.095 * s, disp=0, subdiv=3)
    lib.blob(x + 0.13 * s, y, z + 0.355 * s, 0.095 * s, m, ry=0.085 * s, rz=0.11 * s, disp=0, subdiv=3)
    lib.blob(x - 0.14 * s, y, z + 0.355 * s, 0.095 * s, m, ry=0.088 * s, rz=0.10 * s, disp=0, subdiv=3)
    limb(P(0.16, 0, 0.38), P(0.27, 0, 0.56), 0.07 * s, m, 0.042 * s)
    limb(P(0.25, 0, 0.575), P(0.37, 0, 0.49), 0.042 * s, m, 0.024 * s)
    lib.blob(x + 0.255 * s, y, z + 0.57 * s, 0.042 * s, m, disp=0, subdiv=2)
    for b in (-0.02, 0.02):
        limb(P(0.245, b, 0.59), P(0.24, b, 0.645), 0.012 * s, m, 0.003 * s)
    for k in range(6):  # Mähne
        lib.blob(x + (0.225 - k * 0.024) * s, y, z + (0.59 - k * 0.034) * s, 0.024 * s, m, ry=0.013 * s, disp=0.3, subdiv=2)
    legs = [(0.15, 0.05, 0.27, 0.22, 0.22, 0.13), (0.14, -0.05, 0.15, 0.14, 0.14, 0.0), (-0.16, 0.05, -0.13, 0.17, -0.18, 0.0),
            (-0.15, -0.05, -0.20, 0.17, -0.26, 0.0)]
    for (ax, b, kx, kz, fx, fz) in legs:
        limb(P(ax, b, 0.32), P(kx, b, kz), 0.036 * s, m, 0.020 * s)
        limb(P(kx, b, kz), P(fx, b, fz + 0.02), 0.020 * s, m, 0.014 * s)
        limb(P(fx, b, fz + 0.03), P(fx + 0.012, b, fz), 0.017 * s, m, 0.022 * s)
    limb(P(-0.22, 0, 0.39), P(-0.29, 0, 0.30), 0.022 * s, m, 0.026 * s)
    limb(P(-0.29, 0, 0.30), P(-0.31, 0, 0.14), 0.026 * s, m, 0.006 * s)


# ------------------------------------------------------------------ Versorgung
def well(rng, M):
    lib.ground_plane(0.1, 0.1, 0.9, 0.9, M["travertine"])
    lib.cylinder(0.5, 0.5, 0, 0.2, 0.24, M["stone"], seg=16)
    lib.cylinder(0.5, 0.5, 0.17, 0.205, 0.19, M["water"], seg=16)
    for (x, y) in [(0.28, 0.5), (0.72, 0.5)]:
        lib.box(x - 0.025, y - 0.025, 0.15, x + 0.025, y + 0.025, 0.62, M["wood"])
    lib.box(0.25, 0.48, 0.55, 0.75, 0.52, 0.59, M["wood"])
    lib.gable_roof(0.2, 0.32, 0.8, 0.68, 0.62, 0.16, M["tiles"], axis="x", over=0.03)
    lib.cylinder(0.5, 0.5, 0.34, 0.42, 0.04, M["wood_light"], seg=8)
    amphora(0.78, 0.78, M)


def market(rng, M):
    lib.ground_plane(0.04, 0.04, 1.96, 1.96, M["travertine"])
    stalls = [(0.5, 0.5, "canvas_red"), (1.45, 0.5, "cloth_blue"), (0.5, 1.45, "cloth_yellow"), (1.45, 1.45, "cloth_green")]
    produce = [M["cloth_yellow"], M["foliage"], M["terracotta"], M["canvas_red"], M["cloth_purple"]]
    for (cx, cy, cl) in stalls:
        for (px, py) in [(-0.3, -0.25), (0.3, -0.25), (-0.3, 0.25), (0.3, 0.25)]:
            lib.box(cx + px - 0.015, cy + py - 0.015, 0, cx + px + 0.015, cy + py + 0.015, 0.42, M["wood"], bevel=0)
        lib.mesh("awning", [(cx - 0.36, cy - 0.32, 0.48), (cx + 0.36, cy - 0.32, 0.48), (cx + 0.36, cy + 0.32, 0.38),
                            (cx - 0.36, cy + 0.32, 0.38)], [(0, 1, 2, 3)], M[cl], recalc=False)
        lib.box(cx - 0.28, cy - 0.15, 0, cx + 0.28, cy + 0.12, 0.2, M["wood_light"])
        for i in range(5):
            lib.blob(cx - 0.22 + i * 0.11, cy - 0.02, 0.23, 0.045, rng.choice(produce), disp=0.3, subdiv=1)
    for i in range(3):
        amphora(0.95 + i * 0.08, 1.0 + (i % 2) * 0.08, M)
    sack(1.0, 0.95, M)


def granary(rng, M):
    lib.ground_plane(0.04, 0.04, 2.96, 2.96, M["dirt"])
    x0, y0, x1, y1 = 0.15, 0.25, 2.85, 2.2
    lib.box(x0, y0, 0, x1, y1, 0.18, M["stone_dark"])
    lib.box(x0 + 0.04, y0 + 0.04, 0.18, x1 - 0.04, y1 - 0.04, 1.05, M["plaster_ochre"])
    lib.gable_roof(x0 + 0.04, y0 + 0.04, x1 - 0.04, y1 - 0.04, 1.05, 0.5, M["tiles"], axis="x", gable_mat=M["plaster_ochre"])
    # Strebepfeiler
    for i in range(7):
        x = x0 + 0.15 + i * (x1 - x0 - 0.3) / 6
        lib.box(x - 0.06, y1 - 0.04, 0, x + 0.06, y1 + 0.1, 0.9, M["brick"])
    for i in range(4):
        y = y0 + 0.2 + i * (y1 - y0 - 0.4) / 3
        lib.box(x1 - 0.04, y - 0.06, 0, x1 + 0.1, y + 0.06, 0.9, M["brick"])
    windows_y(x0, x1, y1 + 0.0, 0.75, 6, M, w=0.06, h=0.1)
    lib.door(1.5, y1 - 0.04, 0.34, 0.44, "+y", z=0.18)
    lib.steps(1.25, y1, 1.75, y1 + 0.2, 0, 3, 0.06, 0.08, "+y", M["stone"])
    for i in range(6):
        sack(0.4 + (i % 3) * 0.12, 2.55 + (i // 3) * 0.12, M)
    for i in range(3):
        sack(2.3 + i * 0.13, 2.6, M)


def warehouse(rng, M):
    lib.ground_plane(0.04, 0.04, 2.96, 2.96, M["dirt"])
    w = "plaster"
    house(0.1, 0.1, 2.9, 0.95, 0.7, w, M, axis="x", roof_h=0.32)
    house(0.1, 0.95, 0.95, 2.9, 0.7, w, M, axis="y", roof_h=0.32)
    house(2.05, 0.95, 2.9, 2.1, 0.62, w, M, axis="y", roof_h=0.3)
    for i in range(4):
        cx = 0.4 + i * 0.65
        lib.door(cx, 0.95, 0.24, 0.38, "+y")
    for i in range(3):
        cy = 1.25 + i * 0.55
        lib.door(0.95, cy, 0.24, 0.38, "+x")
    # Hof mit Waren
    for i in range(4):
        crate(1.2 + (i % 2) * 0.2, 1.2 + (i // 2) * 0.2, M, 0.08)
    crate(1.3, 1.3, M, 0.07)
    lib.box(1.22, 1.22, 0.13, 1.38, 1.38, 0.26, M["wood_light"])
    for i in range(5):
        amphora(1.7 + (i % 3) * 0.1, 1.9 + (i // 3) * 0.1, M)
    for i in range(4):
        sack(1.2 + i * 0.12, 2.4, M)
    lib.box(2.3, 2.3, 0, 2.6, 2.4, 0.06, M["wood"])  # Karren-Deichsel


def farmhouse(M, x0=0.08, y0=0.08):
    house(x0, y0, x0 + 0.82, y0 + 0.72, 0.42, "plaster_ochre", M, axis="x", roof_h=0.26)
    door_y(x0 + 0.4, y0 + 0.72, M, w=0.12, h=0.24)
    windows_x(y0, y0 + 0.72, x0 + 0.82, 0.22, 1, M)


def field_tiles():
    """Die acht Feldkacheln einer 3×3-Farm (alles außer der Hofstelle bei 0,0)."""
    return [(x, y) for y in range(3) for x in range(3) if not (x == 0 and y == 0)]


def crop_rows(tx, ty, stage, kind, M, rng):
    x0, y0 = tx + 0.04, ty + 0.04
    x1, y1 = tx + 0.96, ty + 0.96
    lib.ground_plane(x0, y0, x1, y1, M["soil"], z=0.003)
    rows = 5
    for r in range(rows):
        cy = y0 + (y1 - y0) * (r + 0.5) / rows
        # Furche
        lib.box(x0 + 0.02, cy - 0.05, 0.0, x1 - 0.02, cy + 0.05, 0.02, M["soil_dark"], bevel=0)
        if stage == 0:
            continue
        if kind == "wheat":
            h = [0, 0.05, 0.12, 0.18, 0.19][stage]
            lib.stalks(x0 + 0.02, cy - 0.085, x1 - 0.02, cy + 0.085, [0, 260, 420, 520, 560][stage], h, mat_wheat(stage), rng,
                       ear=[0, 0, 0, 0.03, 0.045][stage])
        elif kind == "vegetables":
            n = 6
            s = [0, 0.025, 0.045, 0.06, 0.07][stage]
            for k in range(n):
                cx = x0 + (x1 - x0) * (k + 0.5) / n
                mt = M["foliage"] if (k + r) % 3 else (mat_cabbage() if stage >= 3 else M["foliage"])
                lib.blob(cx, cy, s * 0.6, s, mt, rz=s * 0.8, disp=0.5, subdiv=1)
                if stage == 4 and (k + r) % 4 == 0:
                    lib.blob(cx + 0.03, cy + 0.02, s * 0.5, s * 0.5, M["terracotta"], subdiv=1, disp=0.2)
        elif kind == "vines":
            h = [0, 0.1, 0.18, 0.24, 0.26][stage]
            lib.box(x0 + 0.05, cy - 0.008, 0, x0 + 0.06, cy + 0.008, 0.28, M["wood"], bevel=0)
            lib.box(x1 - 0.06, cy - 0.008, 0, x1 - 0.05, cy + 0.008, 0.28, M["wood"], bevel=0)
            lib.box(x0 + 0.05, cy - 0.004, 0.2, x1 - 0.05, cy + 0.004, 0.206, M["wood"], bevel=0)
            for k in range(7):
                cx = x0 + 0.1 + k * (x1 - x0 - 0.2) / 6
                lib.cylinder(cx, cy, 0, h * 0.6, 0.007, M["bark"], seg=5)
                lib.blob(cx, cy + rng.uniform(-0.008, 0.008), h * 0.68, 0.075, M["foliage"], ry=0.045, rz=h * 0.36, disp=0.45,
                         subdiv=2, tex_scale=0.08)
            if stage == 4:
                for k in range(5):
                    cx = x0 + 0.15 + k * 0.16
                    lib.blob(cx, cy + 0.04, h * 0.5, 0.025, M["cloth_purple"], subdiv=1, disp=0.2)
    if kind == "olives" and stage > 0:
        pass


def olive_grove(tx, ty, stage, M, rng):
    lib.ground_plane(tx + 0.04, ty + 0.04, tx + 0.96, ty + 0.96, M["dirt"], z=0.003)
    if stage == 0:
        for (dx, dy) in [(0.3, 0.3), (0.7, 0.7)]:
            lib.cylinder(tx + dx, ty + dy, 0, 0.05, 0.015, M["bark"], seg=5)
        return
    s = [0, 0.35, 0.55, 0.8, 1.0][stage]
    for (dx, dy) in [(0.28, 0.3), (0.72, 0.7)]:
        x, y = tx + dx, ty + dy
        lib.cylinder(x, y, 0, 0.18 * s + 0.05, 0.03 * s + 0.01, M["bark"], seg=6)
        for k in range(4):
            a = k * 1.7
            lib.blob(x + math.cos(a) * 0.08 * s, y + math.sin(a) * 0.08 * s, 0.22 * s + 0.07, 0.11 * s, M["foliage_olive"],
                     rz=0.08 * s, disp=0.5, subdiv=2)
        if stage == 4:
            for k in range(5):
                a = k * 1.3
                lib.blob(x + math.cos(a) * 0.12, y + math.sin(a) * 0.12, 0.2, 0.02, M["black"], subdiv=1, disp=0)


_extra = {}


def mat_wheat(stage):
    key = "wheat_%d" % stage
    if key not in _extra:
        low, high = [None, ((0.30, 0.40, 0.14), (0.46, 0.58, 0.22)), ((0.30, 0.40, 0.14), (0.50, 0.60, 0.24)),
                     ((0.42, 0.44, 0.18), (0.74, 0.72, 0.36)), ((0.56, 0.42, 0.18), (0.93, 0.76, 0.40))][stage]
        _extra[key] = mt.stalks(low, high, key)
    return _extra[key]


def mat_cabbage():
    if "cb" not in _extra:
        _extra["cb"] = mt.leaves((0.50, 0.64, 0.42), "cabbage", 70.0)
    return _extra["cb"]


def farm(kind, stage):
    def fn(rng, M):
        lib.ground_plane(0.02, 0.02, 0.98, 0.98, M["dirt"])
        farmhouse(M)
        for (tx, ty) in field_tiles():
            if kind == "olives":
                olive_grove(tx, ty, stage, M, rng)
            else:
                crop_rows(tx, ty, stage, kind, M, rng)
        fence([(0.0, 3.0), (3.0, 3.0), (3.0, 0.0)], M, h=0.1)
    return fn


def pig_farm(rng, M):
    lib.ground_plane(0.02, 0.02, 2.98, 2.98, M["dirt"])
    farmhouse(M)
    pink = lib.mat("pig", (0.86, 0.62, 0.56), rough=0.6, noise=0.05)
    for (px, py) in [(1.0, 0.1), (0.1, 1.0), (1.55, 1.55)]:
        x0, y0, x1, y1 = px, py, px + 1.3, py + 1.3
        lib.ground_plane(x0, y0, x1, y1, M["soil_dark"], z=0.004)
        fence([(x0, y0), (x1, y0), (x1, y1), (x0, y1), (x0, y0)], M, h=0.12)
        lib.box(x0 + 0.1, y1 - 0.2, 0, x0 + 0.6, y1 - 0.12, 0.06, M["wood"])
        for k in range(3):
            x = x0 + rng.uniform(0.25, 1.05)
            y = y0 + rng.uniform(0.25, 1.0)
            a = rng.uniform(0, math.tau)
            lib.blob(x, y, 0.07, 0.09, pink, rz=0.06, disp=0.05, subdiv=2)
            lib.blob(x + math.cos(a) * 0.09, y + math.sin(a) * 0.09, 0.08, 0.045, pink, disp=0.05, subdiv=2)
    lib.box(0.2, 2.1, 0, 0.8, 2.6, 0.35, M["wood"])
    lib.gable_roof(0.2, 2.1, 0.8, 2.6, 0.35, 0.15, M["straw"], axis="x")


# ------------------------------------------------------------------ Ufergebäude (Wasser auf +x-Seite)
def fishing_wharf(rng, M):
    lib.ground_plane(0.04, 0.04, 1.0, 1.96, M["dirt"])
    house(0.1, 0.15, 0.85, 0.9, 0.45, "wood_light", M, axis="y", roof_h=0.22, roof_mat="tiles_dark")
    door_x(0.85, 0.55, M)
    # Steg über dem Wasser
    lib.box(0.95, 0.9, 0.08, 1.98, 1.4, 0.12, M["wood"])
    for (x, y) in [(1.2, 0.92), (1.6, 0.92), (1.95, 0.92), (1.2, 1.38), (1.6, 1.38), (1.95, 1.38)]:
        lib.cylinder(x, y, -0.2, 0.16, 0.025, M["wood_dark"], seg=6)
    # Boot
    boat(1.55, 0.45, M, axis="x", s=0.8, z=0.06)
    # Netze zum Trocknen
    for x in [0.25, 0.75]:
        lib.box(x - 0.015, 1.3, 0, x + 0.015, 1.33, 0.35, M["wood"], bevel=0)
        lib.box(x - 0.015, 1.8, 0, x + 0.015, 1.83, 0.35, M["wood"], bevel=0)
    net = lib.mat("net", (0.55, 0.52, 0.42), noise=0.4, scale=60)
    lib.mesh("net", [(0.25, 1.33, 0.33), (0.25, 1.8, 0.33), (0.25, 1.8, 0.12), (0.25, 1.33, 0.12)], [(0, 1, 2, 3)], net, recalc=False)
    lib.mesh("net2", [(0.75, 1.33, 0.33), (0.75, 1.8, 0.33), (0.75, 1.8, 0.1), (0.75, 1.33, 0.1)], [(0, 1, 2, 3)], net, recalc=False)
    for i in range(3):
        crate(0.5 + i * 0.12, 1.1, M, 0.05)


def boat(x, y, M, axis="x", s=1.0, z=0.0):
    L, W = 0.5 * s, 0.17 * s
    if axis == "x":
        v = [(x - L, y, 0.1 * s), (x - L * 0.6, y - W, 0.0), (x + L * 0.6, y - W, 0.0), (x + L, y, 0.1 * s),
             (x + L * 0.6, y + W, 0.0), (x - L * 0.6, y + W, 0.0),
             (x - L * 0.6, y - W * 0.6, -0.06), (x + L * 0.6, y - W * 0.6, -0.06), (x + L * 0.6, y + W * 0.6, -0.06), (x - L * 0.6, y + W * 0.6, -0.06)]
    else:
        v = [(x, y - L, 0.1 * s), (x - W, y - L * 0.6, 0.0), (x - W, y + L * 0.6, 0.0), (x, y + L, 0.1 * s),
             (x + W, y + L * 0.6, 0.0), (x + W, y - L * 0.6, 0.0),
             (x - W * 0.6, y - L * 0.6, -0.06), (x - W * 0.6, y + L * 0.6, -0.06), (x + W * 0.6, y + L * 0.6, -0.06), (x + W * 0.6, y - L * 0.6, -0.06)]
    v = [(a, b, c + z) for (a, b, c) in v]
    f = [(0, 1, 6), (1, 2, 7, 6), (2, 3, 7), (3, 4, 8), (4, 5, 9, 8), (5, 0, 9), (6, 7, 8, 9), (0, 6, 9), (3, 8, 7)]
    lib.mesh("boat", v, f, M["wood"])
    # Bänke
    lib.box(x - 0.05 if axis == "x" else x - W * 0.8, y - W * 0.8 if axis == "x" else y - 0.05, z + 0.02,
            x + 0.05 if axis == "x" else x + W * 0.8, y + W * 0.8 if axis == "x" else y + 0.05, z + 0.05, M["wood_light"], bevel=0)


def dock(rng, M):
    lib.ground_plane(0.04, 0.04, 2.0, 2.96, M["travertine"])
    # Lagerschuppen an Land
    house(0.1, 0.15, 1.2, 2.85, 0.6, "plaster", M, axis="y", roof_h=0.3)
    for i in range(3):
        cy = 0.6 + i * 0.85
        lib.door(1.2, cy, 0.26, 0.4, "+x")
    # Kai
    lib.box(1.9, 0.1, -0.2, 2.98, 2.9, 0.1, M["stone"])
    for i in range(5):
        crate(1.45 + (i % 2) * 0.2, 0.5 + i * 0.35, M, 0.07)
    for i in range(4):
        amphora(1.5 + (i % 2) * 0.1, 2.3 + (i // 2) * 0.1, M)
    # Kran
    lib.box(2.6, 1.4, 0.1, 2.7, 1.5, 1.0, M["wood"])
    lib.box(2.0, 1.42, 0.9, 2.95, 1.48, 0.96, M["wood"])
    lib.box(2.05, 1.44, 0.5, 2.07, 1.46, 0.9, M["canvas"], bevel=0)
    crate(2.06, 1.45, M, 0.06)
    for (x, y) in [(2.8, 0.3), (2.8, 2.7)]:
        lib.cylinder(x, y, 0.1, 0.2, 0.04, M["stone_dark"], seg=8)


# ------------------------------------------------------------------ Rohstoffe
def lumber_camp(rng, M):
    lib.ground_plane(0.04, 0.04, 1.96, 1.96, M["dirt"])
    house(0.1, 0.1, 0.95, 0.85, 0.42, "wood", M, axis="x", roof_h=0.24, roof_mat="tiles_dark")
    door_y(0.5, 0.85, M)
    for row in range(3):
        for k in range(4 - row):
            y = 1.15 + k * 0.1 + row * 0.05
            z = 0.05 + row * 0.085
            log(0.55, 1.4, y, z, M)
    for (x, y) in [(1.5, 0.5), (1.7, 1.6), (1.3, 1.75)]:
        lib.cylinder(x, y, 0, 0.08, 0.07, M["bark"], seg=8)
        lib.cylinder(x, y, 0.075, 0.085, 0.065, M["wood_light"], seg=8)
    lib.box(1.2, 0.9, 0, 1.5, 1.0, 0.18, M["wood"])


def log(x0, x1, y, z, M):
    L = x1 - x0
    seg = 8
    r = 0.045
    verts = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        verts.append((x0, y + math.cos(a) * r, z + math.sin(a) * r))
    for i in range(seg):
        a = 2 * math.pi * i / seg
        verts.append((x1, y + math.cos(a) * r, z + math.sin(a) * r))
    faces = [(i, (i + 1) % seg, seg + (i + 1) % seg, seg + i) for i in range(seg)]
    lib.mesh("log", verts, faces, M["bark"], smooth=True)
    lib.mesh("logend", [(x1 + 0.001, y + math.cos(2 * math.pi * i / seg) * r, z + math.sin(2 * math.pi * i / seg) * r) for i in range(seg)],
             [tuple(range(seg))], M["wood_light"], recalc=False)


def clay_pit(rng, M):
    lib.ground_plane(0.04, 0.04, 1.96, 1.96, M["dirt"])
    clay = lib.mat("clay", (0.62, 0.42, 0.30), noise=0.2, scale=12, bump=0.5)
    lib.ground_plane(0.2, 0.2, 1.3, 1.3, M["soil_dark"], z=0.004)
    lib.box(0.3, 0.3, 0.0, 1.2, 1.2, 0.012, M["water"], bevel=0)
    for (x0, y0, x1, y1) in [(0.15, 0.15, 1.35, 0.25), (0.15, 0.15, 0.25, 1.35), (1.25, 0.15, 1.35, 1.35), (0.15, 1.25, 1.35, 1.35)]:
        lib.box(x0, y0, 0, x1, y1, 0.06, clay)
    # Ziegel zum Trocknen
    for r in range(3):
        for k in range(5):
            x = 1.45 + r * 0.15
            y = 0.25 + k * 0.15
            lib.box(x - 0.05, y - 0.035, 0, x + 0.05, y + 0.035, 0.035, clay, bevel=0.005)
    house(0.2, 1.45, 0.9, 1.9, 0.32, "wood", M, axis="x", roof_h=0.16, roof_mat="straw")
    lib.blob(1.6, 1.6, 0.06, 0.18, clay, rz=0.1, disp=0.5)


def iron_mine(rng, M):
    lib.ground_plane(0.04, 0.04, 1.96, 1.96, M["dirt"])
    lib.blob(0.65, 0.6, 0.1, 0.62, M["rock"], rz=0.55, disp=0.6, tex_scale=0.3)
    # Stolleneingang mit Holzrahmen
    lib.box(0.9, 1.05, 0, 1.2, 1.12, 0.36, M["black"], bevel=0)
    lib.box(0.86, 1.05, 0, 0.9, 1.16, 0.4, M["wood"])
    lib.box(1.2, 1.05, 0, 1.24, 1.16, 0.4, M["wood"])
    lib.box(0.84, 1.05, 0.38, 1.26, 1.18, 0.43, M["wood"])
    # Gleise und Lore
    lib.box(1.0, 1.15, 0, 1.02, 1.95, 0.01, M["iron"], bevel=0)
    lib.box(1.1, 1.15, 0, 1.12, 1.95, 0.01, M["iron"], bevel=0)
    lib.box(0.98, 1.5, 0.04, 1.14, 1.7, 0.16, M["wood"])
    lib.blob(1.06, 1.6, 0.17, 0.06, M["rock_ore"], disp=0.5, subdiv=1)
    for (x, y) in [(1.5, 0.5), (1.65, 0.7), (1.5, 1.6)]:
        lib.blob(x, y, 0.03, 0.14, M["rock_ore"], rz=0.08, disp=0.6, subdiv=2)
    house(1.3, 1.25, 1.9, 1.9, 0.3, "wood", M, axis="y", roof_h=0.14, roof_mat="tiles_dark")


def marble_quarry(rng, M):
    lib.ground_plane(0.04, 0.04, 1.96, 1.96, M["dirt"])
    for i in range(3):
        h = 0.5 - i * 0.16
        lib.box(0.1, 0.1 + i * 0.3, 0, 1.3 - i * 0.25, 0.4 + i * 0.3, h, M["rock_marble"], bevel=0.01)
    for (x, y) in [(1.5, 0.4), (1.6, 0.65), (1.45, 1.4), (1.25, 1.65)]:
        lib.box(x - 0.1, y - 0.07, 0, x + 0.1, y + 0.07, 0.13, M["marble"])
    # Holzkran
    lib.box(0.9, 1.3, 0, 0.95, 1.35, 0.8, M["wood"])
    lib.box(0.5, 1.3, 0.75, 1.3, 1.35, 0.8, M["wood"])
    lib.box(0.52, 1.31, 0.4, 0.54, 1.33, 0.75, M["canvas"], bevel=0)
    lib.box(0.45, 1.25, 0.3, 0.62, 1.4, 0.42, M["marble"])
    lib.box(1.7, 1.6, 0, 1.9, 1.9, 0.28, M["wood_light"])


# ------------------------------------------------------------------ Werkstätten
def workshop_base(M, wall="plaster", x1=1.15):
    lib.ground_plane(0.04, 0.04, 1.96, 1.96, M["dirt"])
    house(0.1, 0.1, x1, 1.2, 0.55, wall, M, axis="y", roof_h=0.3)
    door_y(0.6, 1.2, M)
    windows_x(0.1, 1.2, x1, 0.3, 2, M)


def shed(x0, y0, x1, y1, h, M):
    for (x, y) in [(x0, y0), (x1, y0), (x0, y1), (x1, y1)]:
        lib.box(x - 0.025, y - 0.025, 0, x + 0.025, y + 0.025, h, M["wood"])
    lib.mesh("shed_roof", [(x0 - 0.05, y0 - 0.05, h + 0.06), (x1 + 0.05, y0 - 0.05, h + 0.06), (x1 + 0.05, y1 + 0.05, h - 0.04),
                           (x0 - 0.05, y1 + 0.05, h - 0.04)], [(0, 1, 2, 3)], M["tiles"], recalc=False)


def pottery(rng, M):
    workshop_base(M, "plaster_ochre")
    # Brennofen
    lib.blob(1.5, 0.6, 0.0, 0.36, M["brick"], rz=0.42, disp=0.05)
    lib.box(1.5, 0.84, 0.0, 1.62, 0.95, 0.16, M["black"], bevel=0)
    lib.cone(1.56, 0.9, 0.0, 0.08, 0.05, M["fire"], seg=6)
    lib.cylinder(1.45, 0.55, 0.35, 0.55, 0.06, M["brick"], seg=8)
    for i in range(8):
        amphora(1.25 + (i % 4) * 0.15, 1.45 + (i // 4) * 0.18, M, s=0.9)
    lib.box(0.2, 1.35, 0, 0.9, 1.5, 0.3, M["wood"])
    for i in range(5):
        lib.cylinder(0.27 + i * 0.14, 1.42, 0.3, 0.36, 0.035, M["terracotta"], seg=8, r_top=0.045)


def oil_press(rng, M):
    workshop_base(M, "plaster")
    shed(1.25, 0.25, 1.9, 1.1, 0.5, M)
    # Mühlstein im Becken
    lib.cylinder(1.57, 0.67, 0, 0.12, 0.25, M["stone"], seg=16)
    lib.cylinder(1.57, 0.67, 0.12, 0.13, 0.2, M["foliage_olive"], seg=16)
    lib.cylinder(1.57, 0.67, 0.12, 0.3, 0.1, M["stone_dark"], seg=12)
    for i in range(6):
        amphora(1.3 + (i % 3) * 0.12, 1.45 + (i // 3) * 0.13, M)
    lib.box(0.2, 1.4, 0, 0.9, 1.8, 0.04, M["wood"])
    for i in range(3):
        lib.blob(0.35 + i * 0.25, 1.6, 0.1, 0.1, M["foliage_olive"], disp=0.4, subdiv=2)


def winery(rng, M):
    workshop_base(M, "plaster_red")
    # Dolia (große Tonfässer)
    for i in range(6):
        x = 1.35 + (i % 3) * 0.22
        y = 0.4 + (i // 3) * 0.3
        lib.blob(x, y, 0.1, 0.1, M["terracotta"], rz=0.14, disp=0, subdiv=2)
        lib.cylinder(x, y, 0.22, 0.25, 0.05, M["terracotta"], seg=8)
    lib.cylinder(1.6, 1.5, 0, 0.18, 0.25, M["wood"], seg=16)
    lib.cylinder(1.6, 1.5, 0.17, 0.185, 0.22, M["cloth_purple"], seg=16)
    for i in range(3):
        lib.cylinder(0.4 + i * 0.2, 1.55, 0, 0.12, 0.07, M["straw"], seg=10, r_top=0.08)
        lib.blob(0.4 + i * 0.2, 1.55, 0.13, 0.06, M["cloth_purple"], disp=0.4, subdiv=1)


def carpenter(rng, M):
    workshop_base(M, "plaster")
    shed(1.25, 0.2, 1.9, 1.2, 0.48, M)
    lib.box(1.35, 0.4, 0, 1.8, 0.6, 0.18, M["wood_light"])
    for k in range(4):
        lib.box(1.3, 0.8 + k * 0.02, 0.02 + k * 0.025, 1.85, 0.95, 0.04 + k * 0.025, M["wood_light"], bevel=0)
    # Möbel
    for (x, y) in [(0.4, 1.5), (0.8, 1.55)]:
        lib.box(x - 0.08, y - 0.08, 0.12, x + 0.08, y + 0.08, 0.14, M["wood"])
        for (dx, dy) in [(-0.07, -0.07), (0.07, -0.07), (-0.07, 0.07), (0.07, 0.07)]:
            lib.box(x + dx - 0.01, y + dy - 0.01, 0, x + dx + 0.01, y + dy + 0.01, 0.12, M["wood"], bevel=0)
    lib.box(1.3, 1.45, 0, 1.75, 1.75, 0.16, M["wood"])
    lib.box(1.3, 1.45, 0.16, 1.34, 1.75, 0.35, M["wood"])


def smithy(rng, M):
    lib.ground_plane(0.04, 0.04, 1.96, 1.96, M["dirt"])
    house(0.1, 0.1, 1.2, 1.2, 0.55, "stone", M, axis="x", roof_h=0.28, roof_mat="tiles_dark")
    lib.box(0.85, 0.3, 0.5, 1.05, 0.5, 1.15, M["brick"])
    door_y(0.55, 1.2, M)
    shed(1.3, 0.3, 1.9, 1.1, 0.45, M)
    lib.box(1.4, 0.5, 0, 1.75, 0.8, 0.22, M["stone_dark"])
    lib.box(1.48, 0.58, 0.22, 1.67, 0.72, 0.25, M["fire"], bevel=0)
    lib.box(1.5, 0.9, 0, 1.62, 1.0, 0.14, M["iron"])
    lib.box(1.45, 0.92, 0.14, 1.68, 0.98, 0.18, M["iron"])
    # Waffenständer
    lib.box(0.3, 1.45, 0, 0.9, 1.5, 0.3, M["wood"])
    for i in range(5):
        x = 0.35 + i * 0.12
        lib.box(x, 1.5, 0.02, x + 0.015, 1.52, 0.32, M["iron"], bevel=0)
    lib.blob(1.5, 1.6, 0.05, 0.14, M["rock_ore"], rz=0.08, disp=0.5, subdiv=2)


# ------------------------------------------------------------------ Tempel
GOD_STYLE = {
    "jupiter": {"wall": "marble", "col": "marble", "roof": "tiles", "accent": "gold"},
    "ceres": {"wall": "travertine", "col": "travertine", "roof": "tiles", "accent": "cloth_yellow"},
    "neptune": {"wall": "plaster_white", "col": "marble", "roof": "tiles_dark", "accent": "cloth_blue"},
    "venus": {"wall": "plaster_white", "col": "marble", "roof": "tiles", "accent": "canvas_red"},
    "mercury": {"wall": "travertine", "col": "marble", "roof": "tiles", "accent": "bronze"},
    "vulcan": {"wall": "stone", "col": "stone", "roof": "tiles_dark", "accent": "fire"},
}


def temple(god):
    st = GOD_STYLE[god]

    def fn(rng, M):
        lib.ground_plane(0.02, 0.02, 1.98, 1.98, M["travertine"])
        x0, y0, x1, y1 = 0.3, 0.12, 1.7, 1.45
        # Podium
        lib.box(x0 - 0.05, y0 - 0.05, 0, x1 + 0.05, y1 + 0.3, 0.2, M["stone"])
        lib.steps(x0 + 0.15, y1 + 0.3, x1 - 0.15, y1 + 0.55, 0, 4, 0.05, 0.06, "+y", M["stone"])
        # Cella
        lib.box(x0, y0, 0.2, x1, y1 - 0.25, 1.0, M[st["wall"]])
        lib.door(1.0, y1 - 0.25, 0.24, 0.44, "+y", z=0.2)
        # Säulen
        lib.columns_row(x0 + 0.08, y1 + 0.2, x1 - 0.08, y1 + 0.2, 4, 0.2, 0.8, 0.055, M[st["col"]])
        lib.columns_row(x1 - 0.08, y0 + 0.15, x1 - 0.08, y1 - 0.05, 3, 0.2, 0.8, 0.05, M[st["col"]])
        # Gebälk
        lib.box(x0 - 0.04, y0 - 0.04, 1.0, x1 + 0.04, y1 + 0.3, 1.12, M[st["col"]])
        lib.box(x0 - 0.05, y0 - 0.05, 1.08, x1 + 0.05, y1 + 0.31, 1.11, M[st["accent"]], bevel=0.003)
        lib.gable_roof(x0 - 0.04, y0 - 0.04, x1 + 0.04, y1 + 0.3, 1.12, 0.3, M[st["roof"]], axis="y", over=0.03,
                       gable_mat=M[st["col"]])
        # Akroter
        lib.sphere(1.0, y1 + 0.32, 1.44, 0.04, M[st["accent"]])
        # Altar
        lib.box(0.88, 1.78, 0, 1.12, 1.92, 0.14, M["marble"])
        if god == "vulcan":
            lib.cone(1.0, 1.85, 0.14, 0.28, 0.05, M["fire"], seg=6)
        elif god == "ceres":
            for i in range(3):
                lib.cylinder(0.92 + i * 0.08, 1.85, 0.14, 0.26, 0.02, M["cloth_yellow"], seg=6)
        elif god == "neptune":
            lib.box(0.99, 1.84, 0.14, 1.01, 1.86, 0.42, M["bronze"], bevel=0)
            lib.box(0.95, 1.84, 0.36, 1.05, 1.86, 0.38, M["bronze"], bevel=0)
        else:
            lib.sphere(1.0, 1.85, 0.18, 0.04, M[st["accent"]])
        cypress_small(0.12, 1.85, M)
        cypress_small(1.88, 0.2, M)
    return fn


# ------------------------------------------------------------------ Dienste
def doctor(rng, M):
    lib.ground_plane(0.05, 0.05, 0.95, 0.95, M["travertine"])
    house(0.1, 0.1, 0.8, 0.75, 0.5, "plaster_white", M, axis="x", roof_h=0.24)
    door_y(0.45, 0.75, M, w=0.12, h=0.26)
    windows_x(0.1, 0.75, 0.8, 0.28, 1, M)
    lib.box(0.82, 0.78, 0, 0.85, 0.81, 0.42, M["wood"], bevel=0)
    lib.box(0.8, 0.79, 0.32, 0.92, 0.8, 0.44, M["cloth_white"], bevel=0)
    lib.box(0.85, 0.785, 0.34, 0.87, 0.805, 0.42, M["cloth_green"], bevel=0)
    potted_plant(0.2, 0.86, M)
    potted_plant(0.32, 0.88, M)


def baths(rng, M):
    lib.ground_plane(0.02, 0.02, 2.98, 2.98, M["travertine"])
    lib.box(0.1, 0.1, 0, 2.3, 2.0, 0.8, M["brick"])
    lib.box(0.08, 0.08, 0.75, 2.32, 2.02, 0.82, M["stone"])
    # Kuppel über dem Caldarium
    lib.cylinder(1.2, 1.05, 0.8, 1.05, 0.55, M["brick"], seg=24)
    lib.blob(1.2, 1.05, 1.05, 0.55, M["plaster_white"], rz=0.42, disp=0, subdiv=3)
    # Tonnengewölbe der Seitenhallen
    for (x0, x1) in [(0.1, 0.65), (1.75, 2.3)]:
        lib.gable_roof(x0, 0.1, x1, 2.0, 0.82, 0.22, M["tiles"], axis="y", over=0.02, gable_mat=M["brick"])
    for i in range(5):
        cy = 0.25 + i * 0.38
        lib.window(2.3, cy, 0.3, 0.14, 0.3, "+x", M["black"])
    for i in range(5):
        cx = 0.3 + i * 0.42
        lib.window(cx, 2.0, 0.3, 0.14, 0.3, "+y", M["black"])
    # Außenbecken mit Säulenhof
    lib.box(0.4, 2.2, 0, 2.0, 2.85, 0.05, M["marble"])
    lib.box(0.48, 2.28, 0.04, 1.92, 2.77, 0.055, M["water"], bevel=0)
    lib.columns_row(2.55, 0.3, 2.55, 2.8, 6, 0, 0.55, 0.04, M["marble"])
    lib.box(2.48, 0.22, 0.55, 2.98, 2.88, 0.62, M["marble"])
    lib.box(2.2, 0.3, 0, 2.3, 0.4, 1.15, M["brick"])  # Kamin der Heizung


def school(rng, M):
    lib.ground_plane(0.03, 0.03, 1.97, 1.97, M["travertine"])
    house(0.1, 0.1, 1.9, 1.15, 0.65, "plaster", M, axis="x", roof_h=0.3)
    lib.columns_row(0.25, 1.35, 1.75, 1.35, 5, 0, 0.5, 0.035, M["travertine"])
    lib.mesh("porch", [(0.1, 1.15, 0.6), (1.9, 1.15, 0.6), (1.9, 1.42, 0.5), (0.1, 1.42, 0.5)], [(0, 1, 2, 3)], M["tiles"], recalc=False)
    windows_x(0.1, 1.15, 1.9, 0.32, 2, M)
    door_y(1.0, 1.15, M)
    for i in range(3):
        lib.box(0.35 + i * 0.5, 1.65, 0, 0.7 + i * 0.5, 1.75, 0.1, M["wood"])
    cypress_small(1.85, 1.8, M, 0.6)


def library(rng, M):
    lib.ground_plane(0.02, 0.02, 1.98, 1.98, M["travertine"])
    lib.box(0.15, 0.15, 0, 1.85, 1.35, 0.12, M["marble"])
    lib.box(0.2, 0.2, 0.12, 1.8, 1.2, 0.95, M["marble"])
    lib.hip_roof(0.2, 0.2, 1.8, 1.2, 0.95, 0.25, M["tiles"])
    lib.columns_row(0.25, 1.3, 1.75, 1.3, 6, 0.12, 0.72, 0.04, M["marble"])
    lib.box(0.2, 1.2, 0.84, 1.8, 1.38, 0.95, M["marble"])
    lib.steps(0.4, 1.35, 1.6, 1.6, 0, 3, 0.04, 0.07, "+y", M["marble"])
    lib.door(1.0, 1.2, 0.18, 0.42, "+y", z=0.12)
    figure(1.75, 1.75, 0.12, M, "marble")
    lib.box(1.68, 1.68, 0, 1.82, 1.82, 0.12, M["marble"])
    figure(0.25, 1.75, 0.12, M, "marble", arm=False)
    lib.box(0.18, 1.68, 0, 0.32, 1.82, 0.12, M["marble"])


def theater(rng, M):
    lib.ground_plane(0.02, 0.02, 2.98, 2.98, M["travertine"])
    # Orchestra an der vorderen Ecke, Ränge steigen nach hinten an (zum Betrachter hin offen)
    cx, cy = 2.55, 2.55
    rows = 7
    for r in range(rows):
        rin = 0.7 + r * 0.25
        rout = rin + 0.27
        z = 0.08 + r * 0.11
        seg = 18
        verts = []
        for i in range(seg + 1):
            a = math.radians(178 + 94 * i / seg)
            verts.append((cx + math.cos(a) * rin, cy + math.sin(a) * rin, z))
            verts.append((cx + math.cos(a) * rout, cy + math.sin(a) * rout, z))
            verts.append((cx + math.cos(a) * rin, cy + math.sin(a) * rin, 0))
            verts.append((cx + math.cos(a) * rout, cy + math.sin(a) * rout, 0))
        faces = []
        for i in range(seg):
            b = i * 4
            faces.append((b, b + 4, b + 5, b + 1))
            faces.append((b + 2, b + 6, b + 4, b))
        lib.mesh("cavea", verts, faces, M["travertine"] if r % 2 else M["stone"])
    # Rückwand
    seg = 20
    rr = 0.7 + rows * 0.25 + 0.02
    verts = []
    for i in range(seg + 1):
        a = math.radians(178 + 94 * i / seg)
        for (rad, z) in [(rr, 0), (rr, 0.95), (rr + 0.1, 0), (rr + 0.1, 0.95)]:
            verts.append((cx + math.cos(a) * rad, cy + math.sin(a) * rad, z))
    faces = []
    for i in range(seg):
        b = i * 4
        faces.append((b, b + 1, b + 5, b + 4))
        faces.append((b + 1, b + 3, b + 7, b + 5))
    lib.mesh("wall", verts, faces, M["travertine"])
    # Treppenaufgänge
    for a_deg in [200, 250]:
        a = math.radians(a_deg)
        x = cx + math.cos(a) * 1.4
        y = cy + math.sin(a) * 1.4
        lib.box(x - 0.04, y - 0.04, 0, x + 0.04, y + 0.04, 0.02, M["stone_dark"], bevel=0)
    # Orchestra und flache Bühne
    lib.cylinder(cx, cy, 0, 0.04, 0.62, M["marble"], seg=24)
    lib.box(2.3, 2.75, 0, 2.98, 2.98, 0.2, M["wood"])
    lib.box(2.75, 2.3, 0, 2.98, 2.98, 0.2, M["wood"])
    lib.columns_row(2.35, 2.93, 2.93, 2.93, 3, 0.2, 0.35, 0.025, M["marble"])
    lib.columns_row(2.93, 2.35, 2.93, 2.85, 3, 0.2, 0.35, 0.025, M["marble"])
    for i, cl in enumerate(["canvas_red", "cloth_blue"]):
        lib.box(0.2 + i * 0.25, 0.2, 0, 0.22 + i * 0.25, 0.22, 1.35, M["wood"], bevel=0)
        lib.box(0.22 + i * 0.25, 0.21, 1.2, 0.36 + i * 0.25, 0.215, 1.34, M[cl], bevel=0)


def arch_panel(cx, cy, ra, rb, a, z0, w, h, M):
    """Dunkle Bogenöffnung mit hellem Bogenrahmen auf der Außenwand eines Ovals."""
    px, py = cx + math.cos(a) * ra, cy + math.sin(a) * rb
    nx, ny = math.cos(a) / ra, math.sin(a) / rb
    n = math.hypot(nx, ny)
    nx, ny = nx / n, ny / n
    tx, ty = -ny, nx

    def outline(r):
        pts = [(-r, 0.0)]
        for i in range(11):
            t = math.pi * (1 - i / 10)
            pts.append((math.cos(t) * r, h - w + math.sin(t) * r))
        return pts + [(r, 0.0)]

    def at(p, d):
        return (px + tx * p[0] + nx * d, py + ty * p[0] + ny * d, z0 + p[1])
    inner, outer = outline(w), outline(w + 0.022)
    lib.mesh("arch", [at(p, 0.004) for p in inner], [tuple(range(len(inner)))], M["black"], recalc=False)
    m = len(inner)
    v = [at(p, 0.018) for p in inner] + [at(p, 0.018) for p in outer] + [at(p, 0.0) for p in inner]
    f = [(i, i + 1, m + i + 1, m + i) for i in range(m - 1)] + [(i, i + 1, 2 * m + i + 1, 2 * m + i) for i in range(m - 1)]
    lib.mesh("arch_frame", v, f, M["travertine"], recalc=False)


def ring_band(cx, cy, ra, rb, z0, z1, out, m, seg=80):
    """Umlaufendes Gesims an einem Oval."""
    v, f = [], []
    for i in range(seg):
        a = math.tau * i / seg
        for (o, z) in [(0, z0), (out, z0 + (z1 - z0) * 0.4), (out, z1), (-0.04, z1)]:
            v.append((cx + math.cos(a) * (ra + o), cy + math.sin(a) * (rb + o), z))
    for i in range(seg):
        j = (i + 1) % seg
        for k in range(3):
            f.append((i * 4 + k, j * 4 + k, j * 4 + k + 1, i * 4 + k + 1))
    lib.mesh("band", v, f, m)


def amphitheater(rng, M):
    lib.ground_plane(0.02, 0.02, 3.98, 3.98, M["travertine"])
    cx, cy = 2.0, 2.0
    seg = 40
    ra, rb = 1.85, 1.55
    # Äußere Arkadenmauer (zweistöckig)
    verts = []
    faces = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        verts.append((cx + math.cos(a) * ra, cy + math.sin(a) * rb, 0))
        verts.append((cx + math.cos(a) * ra, cy + math.sin(a) * rb, 1.05))
    for i in range(seg):
        j = (i + 1) % seg
        faces.append((i * 2, j * 2, j * 2 + 1, i * 2 + 1))
    lib.mesh("outer", verts, faces, M["travertine"])
    # Zwei Geschosse Bogenöffnungen mit Halbsäulen und Gesimsen
    for k in range(seg):
        a = 2 * math.pi * (k + 0.5) / seg
        if math.cos(a) < -0.3 and math.sin(a) < -0.3:
            continue
        for z0 in [0.04, 0.55]:
            arch_panel(cx, cy, ra, rb, a, z0, 0.085, 0.36, M)
        b = 2 * math.pi * k / seg
        for z0 in [0.0, 0.51]:
            px, py = cx + math.cos(b) * (ra + 0.012), cy + math.sin(b) * (rb + 0.012)
            lib.cylinder(px, py, z0, z0 + 0.44, 0.026, M["travertine"], seg=10)
            lib.box(px - 0.034, py - 0.034, z0 + 0.42, px + 0.034, py + 0.034, z0 + 0.46, M["travertine"], bevel=0.003)
    for (z0, z1) in [(0.46, 0.51), (0.98, 1.06)]:
        ring_band(cx, cy, ra, rb, z0, z1, 0.045, M["travertine"])
    # Ränge (Trichter)
    rings = 6
    for r in range(rings):
        f0 = 1.0 - r * 0.09
        f1 = f0 - 0.09
        z = 1.0 - r * 0.15
        verts = []
        faces = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            verts.append((cx + math.cos(a) * ra * f0, cy + math.sin(a) * rb * f0, z))
            verts.append((cx + math.cos(a) * ra * f1, cy + math.sin(a) * rb * f1, z))
            verts.append((cx + math.cos(a) * ra * f1, cy + math.sin(a) * rb * f1, z - 0.15))
        for i in range(seg):
            j = (i + 1) % seg
            faces.append((i * 3, j * 3, j * 3 + 1, i * 3 + 1))
            faces.append((i * 3 + 1, j * 3 + 1, j * 3 + 2, i * 3 + 2))
        lib.mesh("ring", verts, faces, M["stone"] if r % 2 else M["travertine"])
    # Arena
    sand = lib.mat("arena_sand", (0.86, 0.76, 0.56), noise=0.2, scale=20)
    ar = 1.0 - rings * 0.09
    verts = [(cx + math.cos(2 * math.pi * i / seg) * ra * ar, cy + math.sin(2 * math.pi * i / seg) * rb * ar, 0.1) for i in range(seg)]
    lib.mesh("arena", verts, [tuple(range(seg))], sand, recalc=False)
    lib.box(cx - 0.05, cy - 0.3, 0.1, cx + 0.05, cy + 0.3, 0.14, M["wood"], bevel=0)


# ------------------------------------------------------------------ Verwaltung & Schutz
def forum(rng, M):
    lib.ground_plane(0.02, 0.02, 1.98, 1.98, M["travertine"])
    # Basilika mit erhöhtem Mittelschiff
    lib.box(0.1, 0.1, 0, 1.6, 1.3, 0.6, M["plaster_white"])
    lib.box(0.35, 0.1, 0.6, 1.35, 1.3, 0.95, M["plaster_white"])
    lib.gable_roof(0.35, 0.1, 1.35, 1.3, 0.95, 0.25, M["tiles"], axis="y", gable_mat=M["plaster_white"])
    lib.mesh("aisle1", [(0.1, 0.05, 0.6), (0.35, 0.05, 0.72), (0.35, 1.35, 0.72), (0.1, 1.35, 0.6)], [(0, 1, 2, 3)], M["tiles"], recalc=False)
    lib.mesh("aisle2", [(1.35, 0.05, 0.72), (1.6, 0.05, 0.6), (1.6, 1.35, 0.6), (1.35, 1.35, 0.72)], [(0, 1, 2, 3)], M["tiles"], recalc=False)
    windows_y(0.35, 1.35, 1.3, 0.75, 4, M, w=0.08, h=0.12)
    lib.columns_row(0.15, 1.5, 1.55, 1.5, 6, 0, 0.5, 0.035, M["marble"])
    lib.box(0.1, 1.3, 0.5, 1.6, 1.58, 0.56, M["marble"])
    windows_x(0.1, 1.3, 1.6, 0.25, 3, M)
    figure(1.8, 1.0, 0.14, M)
    lib.box(1.72, 0.92, 0, 1.88, 1.08, 0.14, M["marble"])
    for i in range(2):
        cypress_small(1.85, 0.25 + i * 0.3, M, 0.55)


def senate(rng, M):
    lib.ground_plane(0.02, 0.02, 3.98, 3.98, M["marble"])
    x0, y0, x1, y1 = 0.4, 0.2, 3.2, 2.6
    lib.box(x0 - 0.1, y0 - 0.1, 0, x1 + 0.1, y1 + 0.5, 0.25, M["marble"])
    lib.steps(x0 + 0.2, y1 + 0.5, x1 - 0.2, y1 + 0.9, 0, 5, 0.05, 0.08, "+y", M["marble"])
    lib.box(x0, y0, 0.25, x1, y1, 1.9, M["brick"])
    lib.box(x0 - 0.02, y0 - 0.02, 0.25, x1 + 0.02, y1 + 0.02, 0.4, M["marble"])
    lib.columns_row(x0 + 0.1, y1 + 0.38, x1 - 0.1, y1 + 0.38, 8, 0.25, 1.45, 0.08, M["marble"])
    lib.box(x0 - 0.05, y0 - 0.05, 1.7, x1 + 0.05, y1 + 0.5, 1.9, M["marble"])
    lib.gable_roof(x0 - 0.05, y0 - 0.05, x1 + 0.05, y1 + 0.5, 1.9, 0.55, M["tiles"], axis="y", over=0.04, gable_mat=M["marble"])
    lib.box(1.55, y1 - 0.01, 0.25, 2.05, y1 + 0.02, 1.2, M["bronze"], bevel=0)
    windows_x(y0, y1, x1, 1.0, 5, M, w=0.12, h=0.35)
    for x in [0.25, 3.75]:
        lib.box(x - 0.15, 3.3, 0, x + 0.15, 3.6, 0.3, M["marble"])
        figure(x, 3.45, 0.3, M, s=1.5)
    for (x, y) in [(3.7, 0.3), (3.7, 1.0), (3.7, 1.7)]:
        cypress_small(x, y, M, 0.8)


def prefecture(rng, M):
    lib.ground_plane(0.05, 0.05, 0.95, 0.95, M["travertine"])
    house(0.1, 0.1, 0.8, 0.8, 0.52, "stone", M, axis="y", roof_h=0.24, roof_mat="tiles_dark")
    door_x(0.8, 0.45, M)
    lib.box(0.86, 0.82, 0, 0.88, 0.84, 0.75, M["wood"], bevel=0)
    lib.box(0.7, 0.825, 0.52, 0.86, 0.835, 0.74, M["canvas_red"], bevel=0)
    for i in range(3):
        lib.cylinder(0.2 + i * 0.1, 0.9, 0, 0.07, 0.035, M["wood"], seg=8, r_top=0.04)
    lib.box(0.82, 0.15, 0.0, 0.85, 0.2, 0.55, M["wood"], bevel=0)


def engineer(rng, M):
    lib.ground_plane(0.05, 0.05, 0.95, 0.95, M["dirt"])
    house(0.1, 0.1, 0.7, 0.7, 0.45, "plaster_ochre", M, axis="x", roof_h=0.2)
    door_y(0.4, 0.7, M)
    # Gerüst/Kran
    lib.box(0.78, 0.2, 0, 0.82, 0.24, 0.8, M["wood"], bevel=0)
    lib.box(0.78, 0.6, 0, 0.82, 0.64, 0.8, M["wood"], bevel=0)
    lib.box(0.76, 0.18, 0.76, 0.84, 0.66, 0.8, M["wood"], bevel=0)
    lib.box(0.79, 0.42, 0.4, 0.81, 0.44, 0.76, M["canvas"], bevel=0)
    lib.box(0.72, 0.35, 0.3, 0.88, 0.5, 0.4, M["stone"])
    for i in range(3):
        lib.box(0.15, 0.78 + i * 0.04, 0.0 + i * 0.03, 0.65, 0.82 + i * 0.04, 0.03 + i * 0.03, M["wood_light"], bevel=0)


# ------------------------------------------------------------------ Schmuck
def garden(rng, M):
    lib.ground_plane(0.02, 0.02, 0.98, 0.98, M["grass"])
    lib.ground_plane(0.42, 0.02, 0.58, 0.98, M["travertine"], z=0.005)
    lib.ground_plane(0.02, 0.42, 0.98, 0.58, M["travertine"], z=0.006)
    flowers = [M["canvas_red"], M["cloth_yellow"], M["cloth_purple"], M["cloth_white"]]
    for (x, y) in [(0.2, 0.2), (0.8, 0.2), (0.2, 0.8), (0.8, 0.8)]:
        lib.blob(x, y, 0.05, 0.12, M["foliage"], rz=0.07, disp=0.5, subdiv=2)
        for k in range(4):
            lib.blob(x + rng.uniform(-0.1, 0.1), y + rng.uniform(-0.1, 0.1), 0.1, 0.025, rng.choice(flowers), subdiv=1, disp=0)
    cypress_small(0.15, 0.5, M, 0.55)
    cypress_small(0.5, 0.15, M, 0.55)
    lib.cylinder(0.5, 0.5, 0, 0.08, 0.1, M["marble"], seg=12)
    lib.cylinder(0.5, 0.5, 0.07, 0.085, 0.08, M["water"], seg=12)


def statue(rng, M):
    lib.ground_plane(0.1, 0.1, 0.9, 0.9, M["travertine"])
    lib.box(0.32, 0.32, 0, 0.68, 0.68, 0.08, M["marble"])
    lib.box(0.38, 0.38, 0.08, 0.62, 0.62, 0.38, M["marble"])
    lib.box(0.35, 0.35, 0.36, 0.65, 0.65, 0.42, M["marble"])
    figure(0.5, 0.5, 0.42, M, s=1.4)


def statue_large(rng, M):
    lib.ground_plane(0.05, 0.05, 1.95, 1.95, M["marble"])
    lib.box(0.55, 0.65, 0, 1.45, 1.35, 0.1, M["marble"])
    lib.box(0.62, 0.72, 0.1, 1.38, 1.28, 0.6, M["marble"])
    lib.box(0.58, 0.68, 0.58, 1.42, 1.32, 0.66, M["marble"])
    # Pferd
    b = M["bronze"]
    horse(1.0, 1.0, 0.66, b, s=1.25)
    # Reiter: Beine zu beiden Seiten, Umhang, grüßender Arm
    figure(0.96, 1.0, 1.12, M, s=1.05)
    for d in (-0.1, 0.1):
        limb((0.98, 1.0 + d * 0.8, 1.17), (1.08, 1.0 + d * 1.25, 1.06), 0.032, b, 0.024)
        limb((1.08, 1.0 + d * 1.25, 1.06), (1.04, 1.0 + d * 1.25, 0.92), 0.022, b, 0.016)


def triumphal_arch(rng, M):
    lib.ground_plane(0.0, 0.0, 3.0, 3.0, M["travertine"])
    # Drei Durchgänge, Durchgang entlang y (Schauseite zum Betrachter links vorne)
    x0, x1 = 0.35, 2.65
    y0, y1 = 1.05, 1.95
    h = 1.45
    piers = [(x0, 0.75), (1.05, 1.2), (1.8, 1.95), (2.25, x1)]
    for (a, b) in piers:
        lib.box(a, y0, 0, b, y1, h, M["marble"])
    # Bögen über den Durchgängen
    for (a, b, top) in [(0.75, 1.05, 0.8), (1.2, 1.8, 1.05), (1.95, 2.25, 0.8)]:
        lib.box(a, y0, top, b, y1, h, M["marble"])
        # Bogenrundung angedeutet
        lib.box(a, y1 - 0.01, top - 0.06, b, y1 + 0.005, top, M["travertine"], bevel=0)
    # Säulen vor den Pfeilern
    for x in [0.6, 1.12, 1.88, 2.4]:
        lib.cylinder(x, y1 + 0.08, 0.2, h - 0.08, 0.055, M["marble"], seg=10)
        lib.box(x - 0.09, y1, 0, x + 0.09, y1 + 0.17, 0.2, M["marble"])
    # Gebälk und Attika
    lib.box(x0 - 0.05, y0 - 0.05, h, x1 + 0.05, y1 + 0.18, h + 0.12, M["marble"])
    lib.box(x0 - 0.06, y1 + 0.17, h + 0.02, x1 + 0.06, y1 + 0.19, h + 0.06, M["gold"], bevel=0)
    lib.box(x0 + 0.05, y0, h + 0.12, x1 - 0.05, y1 + 0.1, h + 0.55, M["marble"])
    lib.box(0.9, y1 + 0.1, h + 0.2, 2.1, y1 + 0.115, h + 0.45, M["bronze"], bevel=0)
    # Quadriga
    for k in range(4):
        horse(1.2 + k * 0.2, 1.62, h + 0.55, M["gold"] if k % 2 else M["bronze"], s=0.62)
    lib.box(1.35, 1.6, h + 0.55, 1.65, 1.8, h + 0.75, M["bronze"])
    figure(1.5, 1.7, h + 0.75, M, s=1.2)


# ------------------------------------------------------------------ Liste
SHORE = {"fishing_wharf": (fishing_wharf, 2), "dock": (dock, 3)}


def catalog():
    items = {
        "well": (well, 1), "market": (market, 2), "granary": (granary, 3), "warehouse": (warehouse, 3),
        "pig_farm": (pig_farm, 3),
        "lumber_camp": (lumber_camp, 2), "clay_pit": (clay_pit, 2), "iron_mine": (iron_mine, 2), "marble_quarry": (marble_quarry, 2),
        "pottery": (pottery, 2), "oil_press": (oil_press, 2), "winery": (winery, 2), "carpenter": (carpenter, 2), "smithy": (smithy, 2),
        "doctor": (doctor, 1), "baths": (baths, 3), "school": (school, 2), "library": (library, 2), "theater": (theater, 3),
        "amphitheater": (amphitheater, 4), "forum": (forum, 2), "senate": (senate, 4), "prefecture": (prefecture, 1),
        "engineer": (engineer, 1), "garden": (garden, 1), "statue": (statue, 1), "statue_large": (statue_large, 2),
        "triumphal_arch": (triumphal_arch, 3),
    }
    for god in GOD_STYLE:
        items["temple_" + god] = (temple(god), 2)
    for kind, key in [("wheat", "farm_wheat"), ("vegetables", "farm_vegetables"), ("olives", "farm_olives"), ("vines", "farm_vines")]:
        for stage in range(5):
            items["%s_%d" % (key, stage)] = (farm(kind, stage), 3)
    return items


def render_all(out_dir, manifest, only=None):
    lib.set_resolution(4)
    lib.set_variant(0)
    M = lib.M()
    for key, (fn, size) in catalog().items():
        if only and not key.startswith(only):
            continue
        lib.clear()
        fn(random.Random(len(key) * 17 + ord(key[0])), M)
        anchor, sz = lib.render(out_dir + key + ".png", (size, size))
        manifest.add(key, key + ".png", anchor, sz, [size, size])
    # Ufergebäude in vier Ausrichtungen: Schlüssel-Suffix nennt die Wasserseite
    for key, (fn, size) in SHORE.items():
        for angle, side in [(0, "px"), (90, "ny"), (180, "nx"), (270, "py")]:
            k = "%s_%s" % (key, side)
            if only and not k.startswith(only):
                continue
            lib.clear()
            fn(random.Random(3), M)
            lib.rotate_all(angle, size / 2, size / 2)
            anchor, sz = lib.render(out_dir + k + ".png", (size, size))
            manifest.add(k, k + ".png", anchor, sz, [size, size])
