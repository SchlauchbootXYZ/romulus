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
    back_windows(x0, y0, x1, y1, h * 0.45, M)


def back_windows(x0, y0, x1, y1, z, M, w=0.09, h=0.13, pitch=0.42):
    """Fenster auf den Rückseiten (-y, -x), die man nur bei gedrehten Gebäuden sieht."""
    for i in range(int((x1 - x0) / pitch)):
        lib.window(x0 + (x1 - x0) * (i + 0.5) / int((x1 - x0) / pitch), y0, z, w, h, "-y", M["wood_dark"])
    for i in range(int((y1 - y0) / pitch)):
        lib.window(x0, y0 + (y1 - y0) * (i + 0.5) / int((y1 - y0) / pitch), z, w, h, "-x", M["wood_dark"])


def cypress_small(x, y, M, h=0.7):
    from nature import cypress
    cypress(random.Random(int(x * 91 + y * 37)), M, x, y, h, 0.075)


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
    lib.ground_plane(0.0, 0.0, 1.0, 1.0, M["travertine"])
    lib.cylinder(0.5, 0.5, 0, 0.2, 0.24, M["stone"], seg=16)
    lib.cylinder(0.5, 0.5, 0.17, 0.205, 0.19, M["water"], seg=16)
    for (x, y) in [(0.28, 0.5), (0.72, 0.5)]:
        lib.box(x - 0.025, y - 0.025, 0.15, x + 0.025, y + 0.025, 0.62, M["wood"])
    lib.box(0.25, 0.48, 0.55, 0.75, 0.52, 0.59, M["wood"])
    lib.gable_roof(0.2, 0.32, 0.8, 0.68, 0.62, 0.16, M["tiles"], axis="x", over=0.03)
    lib.cylinder(0.5, 0.5, 0.34, 0.42, 0.04, M["wood_light"], seg=8)
    amphora(0.78, 0.78, M)


def market(rng, M):
    lib.ground_plane(0.0, 0.0, 2.0, 2.0, M["travertine"])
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
    lib.ground_plane(0.0, 0.0, 3.0, 3.0, M["dirt"])
    x0, y0, x1, y1 = 0.15, 0.25, 2.85, 2.2
    lib.box(x0, y0, 0, x1, y1, 0.18, M["stone_dark"])
    lib.box(x0 + 0.04, y0 + 0.04, 0.18, x1 - 0.04, y1 - 0.04, 1.05, M["plaster_ochre"])
    lib.gable_roof(x0 + 0.04, y0 + 0.04, x1 - 0.04, y1 - 0.04, 1.05, 0.5, M["tiles"], axis="x", gable_mat=M["plaster_ochre"])
    back_windows(x0 + 0.04, y0 + 0.04, x1 - 0.04, y1 - 0.04, 0.75, M, 0.06, 0.10)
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
    import industry as ind
    # Lüftungsschlitze im Unterbau, Kragdach über der Rampe, Aufzugbalken, Waage und Kornreste
    for i in range(12):
        x = x0 + 0.12 + i * (x1 - x0 - 0.24) / 11
        if abs(x - 1.5) > 0.32:
            lib.box(x - 0.035, y1 - 0.01, 0.06, x + 0.035, y1 + 0.004, 0.13, M["black"], bevel=0)
    ind.leanto(1.16, y1, 1.84, y1 + 0.26, 0.74, 0.62, M, "+y", "tiles_dark")
    limb((x1 - 0.1, 1.22, 1.22), (x1 + 0.26, 1.22, 1.22), 0.022, M["wood"], 0.018)
    limb((x1 + 0.22, 1.22, 1.20), (x1 + 0.22, 1.22, 0.34), 0.006, M["straw"], 0.006)
    lib.box(x1 + 0.16, 1.16, 0.24, x1 + 0.28, 1.28, 0.34, M["wood_light"])
    lib.box(x1 - 0.045, 1.10, 0.60, x1 + 0.006, 1.34, 0.92, M["wood_dark"])
    for (x, y) in [(2.86, 2.36), (2.76, 2.44), (2.90, 2.50), (2.80, 2.34)]:
        sack(x, y, M)
    ind.handcart(0.40, 2.50, M)
    ind.chips(1.5, 2.62, 0.4, 70, M["straw"], rng, 0.008)


def warehouse(rng, M):
    lib.ground_plane(0.0, 0.0, 3.0, 3.0, M["dirt"])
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
    # Der Hof bleibt frei: Warenstapel und Träger zeichnet das Spiel nach dem echten Bestand
    for i in range(4):
        crate(1.08 + (i % 2) * 0.13, 2.72 + (i // 2) * 0.12, M, 0.055)
    import industry as ind
    # Laderampe, Vordächer über den Toren, Karren, Fässer und Seilwerk
    for i in range(4):
        cx = 0.4 + i * 0.65
        if cx > 0.95 and cx < 2.05:
            ind.leanto(cx - 0.20, 0.95, cx + 0.20, 1.11, 0.55, 0.49, M, "+y", "tiles_dark")
    lib.box(2.05, 2.10, 0, 2.90, 2.20, 0.09, M["stone"])
    ind.planks(2.14, 2.22, 0.56, 0.12, 5, M, rng)
    ind.handcart(0.30, 2.94 - 0.02, M)
    for k in range(3):
        x = 1.02 + k * 0.10
        lib.cylinder(x, 1.04, 0, 0.12, 0.045, M["wood"], seg=14)
        lib.cylinder(x, 1.04, 0.09, 0.10, 0.047, M["iron"], seg=14)
    ind.logs(2.30, 2.84, 2.40, 3, 2, M, rng, 0.034)


def farmhouse(M, x0=0.08, y0=0.08):
    house(x0, y0, x0 + 0.82, y0 + 0.72, 0.42, "plaster_ochre", M, axis="x", roof_h=0.26)
    door_y(x0 + 0.4, y0 + 0.72, M, w=0.12, h=0.24)
    windows_x(y0, y0 + 0.72, x0 + 0.82, 0.22, 1, M)
    import industry as ind
    # Hof: Regentonne, Leiter, Gerät an der Wand, Heuhaufen
    rng = random.Random(8)
    lib.cylinder(x0 + 0.72, y0 + 0.80, 0, 0.12, 0.046, M["wood"], seg=14)
    lib.cylinder(x0 + 0.72, y0 + 0.80, 0.11, 0.123, 0.040, M["water"], seg=14)
    ind.ladder((x0 + 0.94, y0 + 0.20, 0.0), (x0 + 0.86, y0 + 0.20, 0.44), M, 0.04)
    for k in range(3):
        limb((x0 + 0.10 + k * 0.05, y0 + 0.80, 0), (x0 + 0.11 + k * 0.05, y0 + 0.735, 0.30), 0.006, M["wood_light"], 0.006)
    lib.box(x0 + 0.075, y0 + 0.732, 0.28, x0 + 0.135, y0 + 0.745, 0.31, M["iron"], bevel=0)
    lib.blob(x0 + 0.90, y0 + 0.58, 0.0, 0.10, M["straw"], rz=0.13, disp=0.15, subdiv=3)


# Ackerfläche einer 3×3-Farm: alles außer der Hofstelle bei (0,0). (x0, y0, x1, y1)
FIELDS = [(1.06, 0.07, 2.93, 0.98), (0.07, 1.03, 2.93, 2.93)]
ROW = 0.165


def field_rows():
    for (x0, y0, x1, y1) in FIELDS:
        n = int(round((y1 - y0) / ROW))
        for r in range(n):
            yield x0, x1, y0 + (y1 - y0) * (r + 0.5) / n


def furrows(rng, M):
    """Gepflügter Boden mit unregelmäßigen Schollen."""
    lib.ground_plane(-0.02, -0.02, 3.02, 3.02, M["field"], z=0.002)
    for (x0, x1, cy) in field_rows():
        verts, faces = [], []
        n = int((x1 - x0) / 0.05)
        for i in range(n + 1):
            x = x0 + (x1 - x0) * i / n
            w = 0.052 * rng.uniform(0.8, 1.15)
            h = 0.026 * rng.uniform(0.65, 1.3) * (0.3 if i in (0, n) else 1.0)
            off = rng.uniform(-0.007, 0.007)
            for (dy, z) in [(-w, 0.0), (-w * 0.45, h), (w * 0.45, h), (w, 0.0)]:
                verts.append((x, cy + dy + off, z))
        for i in range(n):
            for k in range(3):
                faces.append((i * 4 + k, i * 4 + k + 1, i * 4 + k + 5, i * 4 + k + 4))
        lib.mesh("ridge", verts, faces, M["soil_dark"], smooth=True)


def basket(x, y, M, fill=None, s=1.0):
    lib.cylinder(x, y, 0, 0.075 * s, 0.045 * s, M["straw"], seg=14, r_top=0.062 * s)
    if fill:
        for i in range(7):
            a = i * 2.4
            r = 0.016 * s * math.sqrt(i)
            lib.sphere(x + math.cos(a) * r, y + math.sin(a) * r, 0.078 * s, 0.018 * s, M[fill], seg=8, rings=6)


def sheaf(x, y, M, rng):
    """Zusammengestellte Garbe."""
    for i in range(3):
        a = i * 2.1 + rng.uniform(0, 1)
        lib.stalks(x + math.cos(a) * 0.03 - 0.03, y + math.sin(a) * 0.03 - 0.03, x + math.cos(a) * 0.03 + 0.03,
                   y + math.sin(a) * 0.03 + 0.03, 55, 0.16, mat_wheat(4), rng, ear=0.045)
    lib.cylinder(x, y, 0.0, 0.10, 0.062, M["straw"], seg=12, r_top=0.045)
    lib.cylinder(x, y, 0.085, 0.10, 0.052, M["wood_light"], seg=12)


def wheat_field(rng, M, stage):
    for (x0, x1, cy) in field_rows():
        cut = stage == 5 and cy > 1.75
        if stage == 0:
            continue
        if cut:
            lib.stalks(x0, cy - 0.06, x1, cy + 0.06, int(170 * (x1 - x0)), 0.035, mat_wheat(4), rng)
            continue
        k = min(stage, 4)
        lib.stalks(x0, cy - 0.085, x1, cy + 0.085, int([0, 300, 480, 620, 680][k] * (x1 - x0)), [0, 0.05, 0.12, 0.18, 0.19][k],
                   mat_wheat(k), rng, ear=[0, 0, 0, 0.03, 0.045][k])
    if stage == 5:
        for i in range(5):
            sheaf(0.35 + i * 0.55, 2.1 + 0.28 * (i % 2), M, rng)
            sheaf(0.55 + i * 0.52, 2.62 + 0.12 * (i % 2), M, rng)


def vegetable_field(rng, M, stage):
    if stage == 0:
        return
    g = [0, 0.4, 0.7, 0.9, 1.0, 1.0][stage]
    for r, (x0, x1, cy) in enumerate(field_rows()):
        kind = ["cabbage", "leek", "lettuce", "carrot"][(r // 2) % 4]
        step = {"cabbage": 0.15, "lettuce": 0.115}.get(kind)
        harvested = stage == 5 and r % 4 < 2
        if harvested:
            for i in range(3):
                basket(x0 + 0.3 + i * (x1 - x0 - 0.4) / 2.4, cy + 0.03, M, ["cabbage_fruit", "terracotta", "cloth_white"][i % 3])
            continue
        if step:
            n = int((x1 - x0) / step)
            for i in range(n):
                x = x0 + (i + 0.5) * (x1 - x0) / n + rng.uniform(-0.01, 0.01)
                if kind == "cabbage":
                    lib.rosette(x, cy, 0.082 * g, M["leaf_cabbage"], rng, 18)
                    if stage >= 3:
                        lib.sphere(x, cy, 0.03 * g, 0.030 * g, M["cabbage_fruit"], seg=10, rings=7)
                else:
                    lib.rosette(x, cy, 0.066 * g, M["leaf_foliage_light"], rng, 18, rise=1.1)
        else:
            lib.stalks(x0, cy - 0.035, x1, cy + 0.035, int(260 * (x1 - x0)), (0.15 if kind == "leek" else 0.09) * g,
                       M["leaf_cabbage"] if kind == "leek" else M["leaf_foliage"], rng, width=0.013 if kind == "leek" else 0.008)
            if kind == "carrot" and stage >= 4:
                for i in range(int((x1 - x0) / 0.09)):
                    lib.sphere(x0 + 0.05 + i * 0.09, cy, 0.012, 0.014, M["terracotta"], seg=8, rings=6)


def vineyard(rng, M, stage):
    for r, (x0, x1, cy) in enumerate(field_rows()):
        if r % 2:
            lib.stalks(x0, cy - 0.05, x1, cy + 0.05, int(90 * (x1 - x0)), 0.035, M["leaf_grass"], rng, width=0.010)
            continue
        n = int((x1 - x0) / 0.24)
        for i in range(n + 1):
            x = x0 + (x1 - x0) * i / n
            lib.box(x - 0.007, cy - 0.007, 0, x + 0.007, cy + 0.007, 0.30, M["wood"], bevel=0)
        for z in (0.17, 0.27):
            lib.box(x0, cy - 0.003, z, x1, cy + 0.003, z + 0.005, M["wood_light"], bevel=0)
        for i in range(n):
            x = x0 + (x1 - x0) * (i + 0.5) / n
            limb((x, cy, 0), (x + 0.02, cy + 0.01, 0.12), 0.013, M["bark"], 0.010)
            limb((x + 0.02, cy + 0.01, 0.12), (x - 0.03, cy, 0.24), 0.010, M["bark"], 0.006)
            if stage == 0:
                limb((x + 0.02, cy + 0.01, 0.12), (x + 0.09, cy, 0.20), 0.007, M["bark"], 0.004)
                continue
            f = [0, 0.45, 0.72, 0.95, 1.0, 0.9][stage]
            for k in (-1, 1):
                lib.blob(x + k * 0.055, cy, 0.205 + 0.015 * k, 0.078 * f, M["foliage" if stage < 5 else "foliage_light"], ry=0.052 * f, rz=0.085 * f,
                         disp=0.2, subdiv=2, seed=i * 3 + k)
            if stage == 4 or (stage == 5 and cy < 1.8):
                for k in range(3):
                    gx, gz = x - 0.08 + k * 0.075, 0.135 + 0.03 * (k % 2)
                    for q in range(6):
                        lib.sphere(gx + 0.010 * math.cos(q * 2.4), cy + 0.052 + 0.008 * math.sin(q * 2.4), gz - q * 0.008, 0.0105,
                                   M["grape"], seg=8, rings=6)
    if stage == 5:
        for i in range(5):
            basket(0.4 + i * 0.52, 2.35 + 0.33 * (i % 2), M, "grape", 1.25)


def olive_field(rng, M, stage):
    from nature import olive_tree
    s = [0.0, 0.42, 0.6, 0.8, 0.95, 0.95][stage]
    spots = [(1.5, 0.5), (2.45, 0.5), (0.5, 1.5), (1.5, 1.5), (2.45, 1.5), (0.5, 2.45), (1.5, 2.45), (2.45, 2.45)]
    lib.stalks(0.05, 1.0, 2.95, 2.95, 700, 0.045, M["leaf_grass"], rng, width=0.010)
    lib.stalks(1.05, 0.05, 2.95, 1.0, 230, 0.045, M["leaf_grass"], rng, width=0.010)
    for i, (x, y) in enumerate(spots):
        lib.cylinder(x, y, 0, 0.012, 0.17, M["soil_dark"], seg=18)
        if stage == 0:
            limb((x, y, 0), (x + 0.01, y, 0.2), 0.012, M["bark"], 0.006)
            lib.box(x + 0.03, y - 0.006, 0, x + 0.042, y + 0.006, 0.22, M["wood_light"], bevel=0)
            lib.blob(x + 0.01, y, 0.21, 0.045, M["foliage_olive"], disp=0.2, subdiv=2)
            continue
        olive_tree(rng, M, x, y, s)
        if stage >= 4:
            for k in range(16):
                a, z = k * 2.4, 0.36 + 0.02 * (k % 6)
                lib.sphere(x + math.cos(a) * 0.25, y + math.sin(a) * 0.25, z, 0.012, M["olive_fruit"], seg=8, rings=6)
        if stage == 5 and i % 3 != 1:
            lib.cylinder(x, y, 0.013, 0.016, 0.33, M["canvas"], seg=20)
            for k in range(22):
                a = rng.uniform(0, 6.28)
                d = rng.uniform(0.12, 0.3)
                lib.sphere(x + math.cos(a) * d, y + math.sin(a) * d, 0.022, 0.010, M["olive_fruit"], seg=6, rings=5)
            basket(x + 0.33, y + 0.22, M, "olive_fruit", 1.2)


_extra = {}


def mat_wheat(stage):
    key = "wheat_%d" % stage
    if key not in _extra:
        low, high = [None, ((0.30, 0.40, 0.14), (0.46, 0.58, 0.22)), ((0.30, 0.40, 0.14), (0.50, 0.60, 0.24)),
                     ((0.42, 0.44, 0.18), (0.74, 0.72, 0.36)), ((0.56, 0.42, 0.18), (0.93, 0.76, 0.40))][stage]
        _extra[key] = mt.stalks(low, high, key)
    return _extra[key]


def farm(kind, stage):
    grow = {"wheat": wheat_field, "vegetables": vegetable_field, "vines": vineyard, "olives": olive_field}[kind]

    def fn(rng, M):
        if kind == "olives":
            lib.ground_plane(-0.02, -0.02, 3.02, 3.02, M["dirt"], z=0.002)
        else:
            furrows(rng, M)
        lib.ground_plane(0.0, 0.0, 1.04, 1.02, M["dirt"], z=0.006)
        farmhouse(M)
        grow(rng, M, stage)
        fence([(0.0, 3.0), (3.0, 3.0), (3.0, 0.0)], M, h=0.1)
        for (x0, y0, x1, y1) in [(0.0, 2.95, 3.0, 3.03), (2.95, 0.0, 3.03, 3.0)]:
            lib.stalks(x0, y0, x1, y1, 150, 0.06, M["leaf_grass"], rng, width=0.011)
        # Hof: Heuhaufen, Fass, Werkzeug
        lib.blob(0.93, 0.28, 0.05, 0.10, M["straw"], rz=0.12, disp=0.15, subdiv=3)
        lib.cylinder(0.18, 0.90, 0, 0.11, 0.045, M["wood"], seg=14)
        lib.cylinder(0.18, 0.90, 0.10, 0.112, 0.038, M["water"], seg=14)
    return fn


def pig_farm(rng, M):
    lib.ground_plane(0.0, 0.0, 3.0, 3.0, M["dirt"])
    farmhouse(M)
    for (px, py) in [(1.0, 0.1), (0.1, 1.0), (1.55, 1.55)]:
        x0, y0, x1, y1 = px, py, px + 1.3, py + 1.3
        lib.ground_plane(x0, y0, x1, y1, M["soil_dark"], z=0.004)
        fence([(x0, y0), (x1, y0), (x1, y1), (x0, y1), (x0, y0)], M, h=0.12)
        lib.box(x0 + 0.1, y1 - 0.2, 0, x0 + 0.6, y1 - 0.12, 0.06, M["wood"])
        for k in range(5):  # zerwühlter Boden; die Schweine laufen als eigene Figuren herum
            lib.blob(x0 + rng.uniform(0.2, 1.1), y0 + rng.uniform(0.2, 1.0), 0.0, rng.uniform(0.05, 0.09), M["soil_dark"], rz=0.02, disp=0.4, subdiv=2, seed=k)
    lib.box(0.2, 2.1, 0, 0.8, 2.6, 0.35, M["wood"])
    lib.gable_roof(0.2, 2.1, 0.8, 2.6, 0.35, 0.15, M["straw"], axis="x")
    import industry as ind
    ind.trough(1.72, 1.66, 2.24, 1.78, M, 0.07, "mudwater")
    ind.trough(0.22, 1.12, 0.62, 1.22, M, 0.07, "mudwater")
    for (x, y, r) in [(2.52, 0.40, 0.17), (2.66, 0.62, 0.12)]:
        lib.blob(x, y, 0.0, r, M["straw"], rz=r * 1.3, disp=0.12, subdiv=3)
        limb((x, y, 0), (x, y, r * 1.7), 0.010, M["wood"], 0.008)
    ind.logs(2.40, 2.86, 0.98, 3, 2, M, rng, 0.034)
    ind.handcart(0.42, 2.86, M)
    ind.chips(0.9, 2.5, 0.30, 60, M["straw"], rng, 0.010)


# ------------------------------------------------------------------ Ufergebäude (Wasser auf +x-Seite)
def fishing_wharf(rng, M):
    lib.ground_plane(0.0, 0.0, 1.0, 2.0, M["dirt"])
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
    import industry as ind
    for (x, y) in [(0.90, 1.02), (0.82, 1.62), (0.93, 1.72)]:
        basket(x, y, M, "fishskin" if "fishskin" in M else "marble", 1.1)
    lib.box(1.86, 1.16, 0.12, 1.96, 1.26, 0.20, M["wood_light"])
    for y in (0.98, 1.32):
        limb((1.93, y, 0.10), (1.93, y, 0.34), 0.016, M["wood_dark"], 0.013)
    limb((0.10, 1.05, 0.0), (0.16, 0.92, 0.40), 0.007, M["wood_light"], 0.006)
    limb((0.18, 1.06, 0.0), (0.22, 0.92, 0.42), 0.007, M["wood_light"], 0.006)
    lib.box(0.12, 1.55, 0.13, 0.62, 1.66, 0.145, M["wood"], bevel=0)
    for k in range(7):
        lib.blob(0.17 + k * 0.066, 1.605, 0.152, 0.030, M["iron"], ry=0.012, rz=0.008, disp=0, subdiv=2)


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
    lib.ground_plane(0.0, 0.0, 2.0, 3.0, M["travertine"])
    import industry as ind
    ind.crane(2.35, 1.95, 1.05, M, (0.42, -0.10), tread=True)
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
    crate(2.77, 1.85, M, 0.07)
    for (y, n) in [(0.95, 3), (2.45, 2)]:
        for k in range(n):
            crate(2.12 + k * 0.17, y, M, 0.06)
    ind.logs(1.42, 1.80, 1.35, 3, 2, M, rng, 0.036, axis="x")
    for k in range(6):
        ind.pot(2.16 + (k % 3) * 0.085, 0.52 + (k // 3) * 0.10, 0.10, 0.17, M["winejar"], 0.26)
    for (x, y) in [(2.8, 0.55), (2.8, 2.42)]:
        lib.cylinder(x, y, 0.1, 0.2, 0.04, M["stone_dark"], seg=8)


# ------------------------------------------------------------------ Rohstoffe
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


# ------------------------------------------------------------------ Tempel
GOD_STYLE = {
    "jupiter": {"wall": "marble", "col": "marble", "roof": "tiles", "accent": "gold"},
    "ceres": {"wall": "travertine", "col": "travertine", "roof": "tiles", "accent": "cloth_yellow"},
    "neptune": {"wall": "plaster_white", "col": "marble", "roof": "tiles_dark", "accent": "cloth_blue"},
    "venus": {"wall": "plaster_white", "col": "marble", "roof": "tiles", "accent": "canvas_red"},
    "mercury": {"wall": "travertine", "col": "marble", "roof": "tiles", "accent": "bronze"},
    "vulcan": {"wall": "stone", "col": "stone", "roof": "tiles_dark", "accent": "fire"},
}


def grand_temple(god, st, rng, M):
    """Tempel für die Grafikstufe Ultra: hohes Podium, korinthische Vorhalle, Gebälk mit Zahnschnitt, Giebelrelief."""
    stone, wall, col, gold = M["travertine"], M[st["wall"]], M[st["col"]], M[st["accent"]]
    lib.ground_plane(0.0, 0.0, 2.0, 2.0, M["paving"])
    x0, y0, x1, y1 = 0.30, 0.10, 1.70, 1.62
    front, top = y1, 0.24
    # Podium mit Fuß- und Deckprofil
    lib.box(x0 - 0.05, y0 - 0.04, 0, x1 + 0.05, front, top, stone)
    lib.box(x0 - 0.08, y0 - 0.07, 0, x1 + 0.08, front + 0.03, 0.045, stone, bevel=0.006)
    lib.box(x0 - 0.075, y0 - 0.065, top - 0.035, x1 + 0.075, front + 0.025, top + 0.004, stone, bevel=0.005)
    # Freitreppe zwischen Wangen mit Dreifüßen
    n = 7
    for i in range(n):
        lib.box(x0 + 0.19, front - 0.02, top * i / n, x1 - 0.19, front + 0.038 * (n - i), top * (i + 1) / n, stone, bevel=0.003)
    for a in (x0 - 0.02, x1 - 0.16):
        lib.box(a, front, 0, a + 0.18, front + 0.24, top - 0.03, stone)
        lib.box(a - 0.014, front, top - 0.035, a + 0.194, front + 0.254, top, stone, bevel=0.004)
        cx, cy = a + 0.09, front + 0.13
        for k in range(3):
            t = k * math.tau / 3
            lib.box(cx + math.cos(t) * 0.028 - 0.004, cy + math.sin(t) * 0.028 - 0.004, top, cx + math.cos(t) * 0.028 + 0.004, cy + math.sin(t) * 0.028 + 0.004, top + 0.11, M["bronze"], bevel=0)
        lib.cylinder(cx, cy, top + 0.10, top + 0.135, 0.022, M["bronze"], seg=16, r_top=0.050)
        lib.cone(cx, cy, top + 0.13, top + 0.20, 0.028, M["fire"], seg=8)
    # Cella mit Eckpilastern und Halbsäulen an den Längsseiten
    h, cella = 0.86, front - 0.52
    z1 = top + h
    lib.box(x0 + 0.06, y0 + 0.04, top, x1 - 0.06, cella, z1, wall)
    lib.box(x0 + 0.045, y0 + 0.025, top, x1 - 0.045, cella + 0.015, top + 0.07, col, bevel=0.004)
    for k in range(4):
        y = y0 + 0.09 + (cella - y0 - 0.13) * k / 3
        for x in (x0 + 0.06, x1 - 0.06):
            lib.column(x, y, top, h, 0.046, col)
    for x in (x0 + 0.42, x1 - 0.42, 1.0):
        lib.column(x, y0 + 0.04, top, h, 0.044, col)
    # Tür mit Rahmen und Verdachung, daneben Nischen mit Figuren
    lib.box(0.84, cella - 0.01, top, 1.16, cella + 0.03, top + 0.60, col, bevel=0.004)
    lib.box(0.81, cella - 0.01, top + 0.60, 1.19, cella + 0.055, top + 0.635, col, bevel=0.004)
    lib.box(0.875, cella, top, 1.125, cella + 0.036, top + 0.565, M["bronze"], bevel=0.003)
    for k in range(4):
        for a in (0.89, 1.01):
            lib.box(a, cella + 0.03, top + 0.035 + k * 0.132, a + 0.10, cella + 0.044, top + 0.135 + k * 0.132, M["wood_dark"], bevel=0.006)
    # Vorhalle: vier Säulen vorn, je eine dahinter
    for k in range(4):
        lib.column(x0 + 0.075 + (x1 - x0 - 0.15) * k / 3, front - 0.08, top, h, 0.056, col)
    for x in (x0 + 0.075, x1 - 0.075):
        lib.column(x, front - 0.32, top, h, 0.056, col)
    # Gebälk: drei Faszien, farbiger Fries mit Rosetten, Kranzgesims
    a0, b0, a1, b1 = x0 - 0.005, y0 - 0.02, x1 + 0.005, front
    for k in range(3):
        o = 0.004 * k
        lib.box(a0 - o, b0 - o, z1 + 0.026 * k, a1 + o, b1 + o, z1 + 0.026 * (k + 1), col, bevel=0.002)
    lib.box(a0, b0, z1 + 0.078, a1, b1, z1 + 0.150, M["plaster_red"] if col.name != "plaster_red" else col, bevel=0.002)
    for k in range(int((a1 - a0) / 0.085)):
        u = a0 + 0.05 + k * 0.085
        lib.sphere(u, b1, z1 + 0.114, 0.017, gold, seg=10, rings=6)
    for k in range(int((b1 - b0) / 0.085)):
        u = b0 + 0.05 + k * 0.085
        lib.sphere(a1, u, z1 + 0.114, 0.017, gold, seg=10, rings=6)
        lib.sphere(a0, u, z1 + 0.114, 0.017, gold, seg=10, rings=6)
    lib.cornice(a0, b0, a1, b1, z1 + 0.150, col, out=0.055, h=0.062)
    z2, rise = z1 + 0.212, 0.34
    lib.gable_roof(a0 - 0.045, b0 - 0.045, a1 + 0.045, b1 + 0.045, z2 + 0.012, rise, M[st["roof"]], axis="y", over=0.012, gable_mat=col)
    # Schräggesims und Relief im Giebelfeld
    mid, half = (a0 + a1) / 2, (a1 - a0) / 2 + 0.055
    for s in (-1, 1):
        for (o, t, d) in ((0.0, 0.030, 0.070), (0.030, 0.052, 0.088)):
            y = b1 + d
            lib.mesh("rake", [(mid + s * half, b1 + 0.02, z2 + o - 0.012), (mid, b1 + 0.02, z2 + rise + o - 0.012), (mid, b1 + 0.02, z2 + rise + t), (mid + s * half, b1 + 0.02, z2 + t),
                              (mid + s * half, y, z2 + o - 0.012), (mid, y, z2 + rise + o - 0.012), (mid, y, z2 + rise + t), (mid + s * half, y, z2 + t)],
                     [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (3, 2, 6, 7), (0, 3, 7, 4), (1, 5, 6, 2)], col)
    for k in range(9):
        t = (k - 4) / 4.6
        s = (1 - abs(t)) * rise * 0.70
        if s > 0.05:
            figure(mid + t * half * 0.86, b1 + 0.055, z2 + 0.004, M, "marble", s / 0.42, arm=k % 2 == 0)
    # Stirnziegel an der Traufe, Figuren auf First und Ecken
    for k in range(int((b1 - b0) / 0.074)):
        y = b0 + 0.02 + k * 0.074
        for x in (a0 - 0.062, a1 + 0.062):
            lib.box(x - 0.006, y - 0.013, z2 + 0.012, x + 0.006, y + 0.013, z2 + 0.052, M["terracotta"], bevel=0.006)
    figure(mid, b1 + 0.05, z2 + rise + 0.05, M, "gold" if st["accent"] == "gold" else "bronze", 0.52)
    for x in (a0 - 0.03, a1 + 0.03):
        lib.rosette(x, b1 + 0.05, 0.055, M["gold"] if st["accent"] == "gold" else M["bronze"], rng, 9, 1.0)
        lib.lift_last(z2 + 0.05)
    # Altar und Zypressen
    ax, ay = 1.86, 1.86
    lib.box(ax - 0.10, ay - 0.07, 0, ax + 0.10, ay + 0.07, 0.03, M["marble"], bevel=0.004)
    lib.box(ax - 0.08, ay - 0.05, 0.03, ax + 0.08, ay + 0.05, 0.13, M["marble"], bevel=0.004)
    lib.box(ax - 0.095, ay - 0.065, 0.13, ax + 0.095, ay + 0.065, 0.15, M["marble"], bevel=0.004)
    if god == "ceres":
        for i in range(3):
            lib.cylinder(ax - 0.05 + i * 0.05, ay, 0.15, 0.25, 0.018, M["cloth_yellow"], seg=8)
    elif god == "neptune":
        lib.box(ax - 0.008, ay - 0.008, 0.15, ax + 0.008, ay + 0.008, 0.44, M["bronze"], bevel=0)
        lib.box(ax - 0.05, ay - 0.008, 0.36, ax + 0.05, ay + 0.008, 0.38, M["bronze"], bevel=0)
    else:
        lib.cone(ax, ay, 0.15, 0.25, 0.04, M["fire"], seg=8)
    cypress_small(0.10, 1.80, M, 0.8)
    cypress_small(0.10, 0.35, M, 0.9)
    cypress_small(1.90, 0.25, M, 0.9)


def temple(god):
    st = GOD_STYLE[god]

    def fn(rng, M):
        if lib.HD:
            return grand_temple(god, st, rng, M)
        lib.ground_plane(0.0, 0.0, 2.0, 2.0, M["travertine"])
        x0, y0, x1, y1 = 0.3, 0.12, 1.7, 1.45
        # Podium
        lib.box(x0 - 0.05, y0 - 0.05, 0, x1 + 0.05, y1 + 0.3, 0.2, M["stone"])
        lib.steps(x0 + 0.15, y1, x1 - 0.15, y1 + 0.3, 0, 4, 0.05, 0.06, "+y", M["stone"])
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
        # Altar neben der Treppe
        ax = 1.76
        lib.box(ax - 0.12, 1.80, 0, ax + 0.12, 1.94, 0.14, M["marble"])
        if god == "vulcan":
            lib.cone(ax, 1.87, 0.14, 0.28, 0.05, M["fire"], seg=6)
        elif god == "ceres":
            for i in range(3):
                lib.cylinder(ax - 0.08 + i * 0.08, 1.87, 0.14, 0.26, 0.02, M["cloth_yellow"], seg=6)
        elif god == "neptune":
            lib.box(ax - 0.01, 1.86, 0.14, ax + 0.01, 1.88, 0.42, M["bronze"], bevel=0)
            lib.box(ax - 0.05, 1.86, 0.36, ax + 0.05, 1.88, 0.38, M["bronze"], bevel=0)
        else:
            lib.sphere(ax, 1.87, 0.18, 0.04, M[st["accent"]])
        cypress_small(0.12, 1.85, M)
        cypress_small(1.88, 0.2, M)
    return fn


# ------------------------------------------------------------------ Dienste
def doctor(rng, M):
    lib.ground_plane(0.0, 0.0, 1.0, 1.0, M["travertine"])
    house(0.1, 0.1, 0.8, 0.75, 0.5, "plaster_white", M, axis="x", roof_h=0.24)
    door_y(0.45, 0.75, M, w=0.12, h=0.26)
    windows_x(0.1, 0.75, 0.8, 0.28, 1, M)
    lib.box(0.82, 0.78, 0, 0.85, 0.81, 0.42, M["wood"], bevel=0)
    lib.box(0.8, 0.79, 0.32, 0.92, 0.8, 0.44, M["cloth_white"], bevel=0)
    lib.box(0.85, 0.785, 0.34, 0.87, 0.805, 0.42, M["cloth_green"], bevel=0)
    potted_plant(0.2, 0.86, M)
    potted_plant(0.32, 0.88, M)


def baths(rng, M):
    lib.ground_plane(0.0, 0.0, 3.0, 3.0, M["travertine"])
    lib.box(0.1, 0.1, 0, 2.3, 2.0, 0.8, M["brick"])
    lib.box(0.08, 0.08, 0.75, 2.32, 2.02, 0.82, M["stone"])
    back_windows(0.1, 0.1, 2.3, 2.0, 0.3, M, 0.14, 0.3)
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
    lib.ground_plane(0.0, 0.0, 2.0, 2.0, M["travertine"])
    house(0.1, 0.1, 1.9, 1.15, 0.65, "plaster", M, axis="x", roof_h=0.3)
    lib.columns_row(0.25, 1.35, 1.75, 1.35, 5, 0, 0.5, 0.035, M["travertine"])
    lib.mesh("porch", [(0.1, 1.15, 0.6), (1.9, 1.15, 0.6), (1.9, 1.42, 0.5), (0.1, 1.42, 0.5)], [(0, 1, 2, 3)], M["tiles"], recalc=False)
    windows_x(0.1, 1.15, 1.9, 0.32, 2, M)
    door_y(1.0, 1.15, M)
    for i in range(3):
        lib.box(0.35 + i * 0.5, 1.65, 0, 0.7 + i * 0.5, 1.75, 0.1, M["wood"])
    cypress_small(1.85, 1.8, M, 0.6)


def library(rng, M):
    lib.ground_plane(0.0, 0.0, 2.0, 2.0, M["travertine"])
    lib.box(0.15, 0.15, 0, 1.85, 1.35, 0.12, M["marble"])
    lib.box(0.2, 0.2, 0.12, 1.8, 1.2, 0.95, M["marble"])
    lib.hip_roof(0.2, 0.2, 1.8, 1.2, 0.95, 0.25, M["tiles"])
    lib.columns_row(0.25, 1.3, 1.75, 1.3, 6, 0.12, 0.72, 0.04, M["marble"])
    lib.box(0.2, 1.2, 0.84, 1.8, 1.38, 0.95, M["marble"])
    lib.steps(0.4, 1.1, 1.6, 1.35, 0, 3, 0.04, 0.07, "+y", M["marble"])
    lib.door(1.0, 1.2, 0.18, 0.42, "+y", z=0.12)
    figure(1.75, 1.75, 0.12, M, "marble")
    lib.box(1.68, 1.68, 0, 1.82, 1.82, 0.12, M["marble"])
    figure(0.25, 1.75, 0.12, M, "marble", arm=False)
    lib.box(0.18, 1.68, 0, 0.32, 1.82, 0.12, M["marble"])


def theater(rng, M):
    lib.ground_plane(0.0, 0.0, 3.0, 3.0, M["travertine"])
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
        faces.append((b + 3, b + 2, b + 6, b + 7))
    lib.mesh("wall", verts, faces, M["travertine"])
    outer = rr + 0.1
    # Stirnmauern schließen den Unterbau der Ränge an beiden Enden, oben gestuft wie die Sitzreihen
    profile = [(0.69, 0.0)]
    for r in range(rows):
        profile += [(0.69 + r * 0.25, 0.09 + r * 0.11), (0.69 + (r + 1) * 0.25, 0.09 + r * 0.11)]
    profile += [(rr, 0.95), (outer + 0.02, 0.95), (outer + 0.02, 0.0)]
    n = len(profile)
    for a_deg, side in [(178.4, -1), (271.6, 1)]:
        a = math.radians(a_deg)
        ux, uy = math.cos(a), math.sin(a)
        tx, ty = -uy * side * 0.07, ux * side * 0.07
        v = [(cx + ux * q + tx * k, cy + uy * q + ty * k, z) for k in (0, 1) for (q, z) in profile]
        f = [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
        # die Stirnseiten in Streifen, ein gestuftes Vieleck ließe sich nicht sauber füllen
        for k in (0, n):
            for r in range(rows):
                q0, q1, z = 0.69 + r * 0.25, 0.69 + (r + 1) * 0.25, 0.09 + r * 0.11
                m = len(v)
                v += [(cx + ux * q + tx * (k > 0), cy + uy * q + ty * (k > 0), h) for (q, h) in ((q0, 0), (q1, 0), (q1, z), (q0, z))]
                f.append((m, m + 1, m + 2, m + 3))
            m = len(v)
            v += [(cx + ux * q + tx * (k > 0), cy + uy * q + ty * (k > 0), h) for (q, h) in ((rr - 0.03, 0), (outer + 0.02, 0), (outer + 0.02, 0.95), (rr - 0.03, 0.95))]
            f.append((m, m + 1, m + 2, m + 3))
        lib.mesh("end_wall", v, f, M["travertine"])
    # Schauseite: Sockel, Gesimse, Blendbögen und darüber kleine Fenster, dazwischen Pfeiler
    for (z0, z1, out, m) in [(0.0, 0.07, 0.035, "stone"), (0.60, 0.65, 0.03, "marble"), (0.90, 0.97, 0.045, "marble")]:
        v, f = [], []
        for i in range(33):
            a = math.radians(177 + 96 * i / 32)
            v += [(cx + math.cos(a) * q, cy + math.sin(a) * q, z) for (q, z) in ((outer, z0), (outer + out, z0), (outer + out, z1), (outer - 0.02, z1))]
            if i:
                b = i * 4
                f += [(b - 4 + k, b + k, b + k + 1, b - 3 + k) for k in range(3)]
        f += [(0, 1, 2, 3), (128, 129, 130, 131)]
        lib.mesh("band", v, f, M[m])
    blind = {**M, "black": M["stone_dark"]}
    bays = 11
    for i in range(bays):
        a = math.radians(178 + 94 * (i + 0.5) / bays)
        gate = i in (1, 5, 9)
        arch_panel(cx, cy, outer, outer, a, 0.07, 0.115, 0.46, M if gate else blind)
        arch_panel(cx, cy, outer, outer, a, 0.69, 0.05, 0.15, M)
    for i in range(bays + 1):
        a = math.radians(178 + 94 * i / bays)
        lib.cylinder(cx + math.cos(a) * outer, cy + math.sin(a) * outer, 0.07, 0.90, 0.035, M["marble"], seg=8)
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
    lib.ground_plane(0.0, 0.0, 4.0, 4.0, M["travertine"])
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
    lib.ground_plane(0.0, 0.0, 2.0, 2.0, M["travertine"])
    # Basilika mit erhöhtem Mittelschiff
    lib.box(0.1, 0.1, 0, 1.6, 1.3, 0.6, M["plaster_white"])
    lib.box(0.35, 0.1, 0.6, 1.35, 1.3, 0.95, M["plaster_white"])
    back_windows(0.1, 0.1, 1.6, 1.3, 0.25, M)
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


def prefecture(rng, M):
    lib.ground_plane(0.0, 0.0, 1.0, 1.0, M["travertine"])
    house(0.1, 0.1, 0.8, 0.8, 0.52, "stone", M, axis="y", roof_h=0.24, roof_mat="tiles_dark")
    door_x(0.8, 0.45, M)
    lib.box(0.86, 0.82, 0, 0.88, 0.84, 0.75, M["wood"], bevel=0)
    lib.box(0.7, 0.825, 0.52, 0.86, 0.835, 0.74, M["canvas_red"], bevel=0)
    for i in range(3):
        lib.cylinder(0.2 + i * 0.1, 0.9, 0, 0.07, 0.035, M["wood"], seg=8, r_top=0.04)
    lib.box(0.82, 0.15, 0.0, 0.85, 0.2, 0.55, M["wood"], bevel=0)


def engineer(rng, M):
    lib.ground_plane(0.0, 0.0, 1.0, 1.0, M["dirt"])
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
def lawn(x0, y0, x1, y1, M, rng, n=900):
    """Rasen mit echten Halmen; n = Halme je Feld."""
    lib.ground_plane(x0, y0, x1, y1, M["lawn"], z=0.003)
    lib.stalks(x0 + 0.02, y0 + 0.02, x1 - 0.02, y1 - 0.02, int(n * (x1 - x0) * (y1 - y0)), 0.028, M["leaf_grass"], rng, width=0.010)


def hedge(x0, y0, x1, y1, M, h=0.12, w=0.045):
    """Geschnittene Buchshecke."""
    L = math.hypot(x1 - x0, y1 - y0)
    n = max(1, int(L / (w * 1.15)))
    for i in range(n + 1):
        t = i / n
        lib.blob(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, h * 0.5, w, M["foliage"], rz=h * 0.55, disp=0.1, subdiv=2, seed=i)


def bench(x, y, M, axis="x"):
    L, W = (0.13, 0.045) if axis == "x" else (0.045, 0.13)
    lib.box(x - L, y - W, 0.065, x + L, y + W, 0.085, M["marble"], bevel=0.004)
    for k in (-0.7, 0.7):
        dx, dy = (L * k, 0) if axis == "x" else (0, W * k)
        lib.box(x + dx - 0.018, y + dy - 0.03, 0, x + dx + 0.018, y + dy + 0.03, 0.066, M["marble"], bevel=0.003)


def fountain(x, y, r, M, tiers=1):
    lib.cylinder(x, y, 0, 0.09, r, M["marble"], seg=32)
    lib.cylinder(x, y, 0.07, 0.094, r * 0.86, M["water"], seg=32)
    lib.cylinder(x, y, 0.07, 0.24, r * 0.13, M["marble"], seg=16, r_top=r * 0.09)
    lib.cylinder(x, y, 0.22, 0.26, r * 0.15, M["marble"], seg=24, r_top=r * 0.5)
    lib.cylinder(x, y, 0.25, 0.264, r * 0.44, M["water"], seg=24)
    if tiers > 1:
        lib.cylinder(x, y, 0.26, 0.38, r * 0.08, M["marble"], seg=12)
        lib.cylinder(x, y, 0.37, 0.40, r * 0.1, M["marble"], seg=20, r_top=r * 0.27)
    top = 0.40 if tiers > 1 else 0.262
    for k in range(10):  # Wasserstrahlen
        a = k * math.tau / 10
        p = [(x + math.cos(a) * r * 0.62 * t, y + math.sin(a) * r * 0.62 * t, top + 0.16 * t * (1 - t) * 4 * 0.5 - (top - 0.1) * t * t) for t in
             (0, 0.25, 0.5, 0.75, 1.0)]
        for i in range(4):
            limb(p[i], p[i + 1], 0.0055, M["cloth_white"], 0.005)


def pergola(x0, y0, x1, y1, M, h=0.42):
    n = max(2, int(round((x1 - x0) / 0.3)) + 1)
    for y in (y0, y1):
        lib.columns_row(x0, y, x1, y, n, 0, h, 0.026, M["marble"])
        lib.box(x0 - 0.05, y - 0.02, h + 0.02, x1 + 0.05, y + 0.02, h + 0.05, M["wood"])
    k = int((x1 - x0) / 0.1)
    for i in range(k + 1):
        x = x0 + (x1 - x0) * i / k
        lib.box(x - 0.012, y0 - 0.06, h + 0.05, x + 0.012, y1 + 0.06, h + 0.072, M["wood"], bevel=0)
    for i in range(int((x1 - x0) / 0.13)):
        for y in (y0 + 0.02, (y0 + y1) / 2, y1 - 0.02):
            cx = x0 + 0.06 + i * 0.13
            lib.blob(cx, y, h + 0.095, 0.085, M["foliage"], rz=0.035, disp=0.2, subdiv=2, seed=i)
            lib.scatter_leaves(cx, y, h + 0.10, 0.085, 0.085, 0.045, 0.019, M["petal_violet"], 0.9, 0.3, seed=i * 7)


def garden(rng, M):
    lawn(0.0, 0.0, 1.0, 1.0, M, rng)
    if lib.VARIANT % 2 == 0:
        # Wegekreuz mit Springbrunnen, vier Blumenbeete
        lib.ground_plane(0.43, 0.0, 0.57, 1.0, M["travertine"], z=0.012)
        lib.ground_plane(0.0, 0.43, 1.0, 0.57, M["travertine"], z=0.013)
        fountain(0.5, 0.5, 0.15, M)
        for i, (x, y) in enumerate([(0.2, 0.2), (0.8, 0.2), (0.2, 0.8), (0.8, 0.8)]):
            for (a, b, c, d) in [(-1, -1, 1, -1), (1, -1, 1, 1), (1, 1, -1, 1), (-1, 1, -1, -1)]:
                hedge(x + a * 0.14, y + b * 0.14, x + c * 0.14, y + d * 0.14, M, 0.06, 0.026)
            lib.flowers(x - 0.11, y - 0.11, x + 0.11, y + 0.11, 42, 0.07, rng, [["red", "white"], ["yellow", "white"], ["violet", "pink"], ["pink", "red"]][i])
        cypress_small(0.06, 0.06, M, 0.55)
        cypress_small(0.94, 0.06, M, 0.55)
    else:
        # Rosenrondell mit Bank und Oleander
        from nature import bush
        lib.cylinder(0.5, 0.5, 0, 0.012, 0.40, M["travertine"], seg=36)
        lib.cylinder(0.5, 0.5, 0.01, 0.03, 0.24, M["soil_dark"], seg=36)
        for k in range(18):
            a = k * math.tau / 18
            lib.blob(0.5 + math.cos(a) * 0.24, 0.5 + math.sin(a) * 0.24, 0.04, 0.034, M["foliage"], rz=0.04, disp=0.1, subdiv=2, seed=k)
        lib.flowers(0.36, 0.36, 0.64, 0.64, 80, 0.10, rng, ["red", "pink", "white"], 0.026)
        bush(rng, M, 0.12, 0.14, 0.75, "petal_pink")
        bush(rng, M, 0.88, 0.14, 0.75, "petal_white")
        cypress_small(0.12, 0.88, M, 0.5)
        bench(0.5, 0.95, M)


def planted_tree(kind):
    """Einzelbaum zum Pflanzen mit Baumscheibe. Den Rasen malt der Boden-Shader, so bleibt der Rand weich."""
    def fn(rng, M):
        import nature
        for k in range(16):  # Steinkranz
            a = k * math.tau / 16
            lib.blob(0.5 + math.cos(a) * 0.19, 0.5 + math.sin(a) * 0.19, 0.012, 0.030, M["travertine"], rz=0.022, disp=0.2, subdiv=1, seed=k)
        lib.cylinder(0.5, 0.5, 0, 0.012, 0.18, M["soil_dark"], seg=24)
        if kind == "oak":
            nature.oak(rng, M, 0.5, 0.5, 1.0)
        elif kind == "pine":
            nature.umbrella_pine(rng, M, 0.5, 0.5, 0.95)
        elif kind == "cypress":
            nature.cypress(rng, M, 0.5, 0.5, 1.25 + 0.2 * (lib.VARIANT % 2), 0.13)
        elif kind == "palm":
            nature.palm(rng, M, 0.5, 0.5, 0.95)
        elif kind == "olive":
            nature.olive_tree(rng, M, 0.5, 0.5, 1.15)
        elif kind == "almond":
            nature.blossom_tree(rng, M, 0.5, 0.5, 1.05, ["petal_pink", "petal_white"][lib.VARIANT % 2])
    return fn


def rose_garden(rng, M):
    """Ziergarten 2×2: Peristylgarten mit Brunnen, Laubengang und Beeten."""
    lawn(0.0, 0.0, 2.0, 2.0, M, rng)
    lib.ground_plane(0.86, 0.1, 1.14, 1.98, M["travertine"], z=0.012)
    lib.ground_plane(0.02, 0.96, 1.98, 1.24, M["travertine"], z=0.013)
    lib.cylinder(1.0, 1.1, 0, 0.016, 0.42, M["travertine"], seg=40)
    fountain(1.0, 1.1, 0.27, M, 2)
    pergola(0.2, 0.14, 1.8, 0.42, M)
    pal = [["red", "white"], ["yellow", "white"], ["violet", "pink"], ["pink", "white"]]
    for i, (x0, y0, x1, y1) in enumerate([(0.12, 0.58, 0.60, 0.88), (1.40, 0.58, 1.88, 0.88), (0.12, 1.36, 0.70, 1.88), (1.30, 1.36, 1.88, 1.88)]):
        for (a, b, c, d) in [(x0, y0, x1, y0), (x1, y0, x1, y1), (x1, y1, x0, y1), (x0, y1, x0, y0)]:
            hedge(a, b, c, d, M, 0.08, 0.032)
        lib.flowers(x0 + 0.04, y0 + 0.04, x1 - 0.04, y1 - 0.04, int(900 * (x1 - x0) * (y1 - y0)), 0.09, rng, pal[i], 0.026)
    for (x, y) in [(0.41, 1.62), (1.59, 1.62)]:
        lib.box(x - 0.06, y - 0.06, 0, x + 0.06, y + 0.06, 0.2, M["marble"])
        figure(x, y, 0.2, M, "marble", s=1.05, arm=x > 1)
    bench(0.5, 1.29, M)
    bench(1.5, 1.29, M)


def pond(cx, cy, rx, ry, M, rng):
    n = 40
    v = [(cx + math.cos(i * math.tau / n) * rx * (1 + 0.09 * math.sin(i * 0.9 + 1)), cy + math.sin(i * math.tau / n) * ry * (1 + 0.09 * math.cos(i * 0.7))) for i in range(n)]
    lib.mesh("pond", [(x, y, 0.010) for (x, y) in v], [tuple(range(n))], M["water"], recalc=False)
    for i, (x, y) in enumerate(v):
        r = rng.uniform(0.022, 0.045)
        lib.blob(x, y, 0.010, r, M["rock"], rz=r * 0.7, disp=0.3, subdiv=2, seed=i)
    for i in range(7):  # Schilf
        k = rng.randrange(n)
        lib.stalks(v[k][0] - 0.05, v[k][1] - 0.05, v[k][0] + 0.05, v[k][1] + 0.05, 28, 0.16, M["leaf_foliage"], rng, width=0.012)
    for i in range(8):  # Seerosen
        a, d = rng.uniform(0, 6.28), rng.uniform(0.2, 0.75)
        x, y = cx + math.cos(a) * rx * d, cy + math.sin(a) * ry * d
        lib.cylinder(x, y, 0.010, 0.016, 0.034, M["foliage_light"], seg=12)
        if i % 2:
            lib.rosette(x, y, 0.026, M["petal_white"], rng, 10)


def stepping_path(points, M, w=0.085):
    """Geschwungener Plattenweg."""
    for i in range(len(points) - 1):
        (x0, y0), (x1, y1) = points[i], points[i + 1]
        n = max(1, int(math.hypot(x1 - x0, y1 - y0) / 0.12))
        for k in range(n):
            t = k / n
            x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            lib.cylinder(x + 0.008 * (k % 2), y, 0, 0.016 + 0.001 * (k % 3), w * (0.62 + 0.06 * (k % 3)), M["travertine"], seg=9)


def park(rng, M):
    """Park 3×3: Teich, geschwungene Wege, alte Bäume, Bänke."""
    import nature
    lawn(0.0, 0.0, 3.0, 3.0, M, rng, 800)
    pond(1.75, 1.55, 0.58, 0.42, M, rng)
    pts = [(0.1, 2.75), (0.55, 2.45), (0.95, 2.35), (1.5, 2.35), (2.1, 2.3), (2.55, 1.95), (2.62, 1.4), (2.4, 0.9), (1.85, 0.75), (1.3, 0.85),
           (0.95, 1.25), (0.85, 1.8), (0.95, 2.35)]
    stepping_path(pts, M)
    stepping_path([(2.4, 0.9), (2.9, 0.55)], M)
    nature.oak(rng, M, 0.5, 0.55, 1.15)
    nature.umbrella_pine(rng, M, 1.55, 0.35, 0.95)
    nature.blossom_tree(rng, M, 0.42, 1.45, 0.95, "petal_pink")
    nature.oak(rng, M, 2.62, 0.35 - 0.05, 0.8, ("foliage_light", "foliage"))
    nature.cypress(rng, M, 2.85, 1.3, 0.95, 0.10)
    nature.cypress(rng, M, 2.85, 1.7, 0.85, 0.10)
    nature.bush(rng, M, 0.35, 2.15, 0.8, "petal_white")
    nature.bush(rng, M, 2.7, 2.6, 0.9, "petal_red")
    nature.olive_tree(rng, M, 1.5, 2.72, 0.8)
    for (x, y) in [(0.75, 2.72), (2.2, 2.68)]:
        lib.flowers(x - 0.22, y - 0.12, x + 0.22, y + 0.12, 90, 0.08, rng, ["yellow", "violet", "white"], 0.024)
    bench(1.25, 2.2, M)
    bench(2.45, 1.65, M, "y")
    lib.box(1.02, 0.98, 0, 1.14, 1.10, 0.2, M["marble"])
    figure(1.08, 1.04, 0.2, M, "marble", s=1.1)


def sacred_grove(rng, M):
    """Heiliger Hain 4×4: Rundtempel (Tholos) zwischen Pinien und Zypressen."""
    import nature
    lawn(0.0, 0.0, 4.0, 4.0, M, rng, 700)
    cx, cy = 1.95, 1.85
    for i, (r, h) in enumerate([(0.98, 0.05), (0.90, 0.10), (0.82, 0.15)]):
        lib.cylinder(cx, cy, 0, h, r, M["marble"], seg=48)
    lib.cylinder(cx, cy, 0.15, 0.95, 0.46, M["marble"], seg=36)
    lib.door(cx, cy + 0.455, 0.2, 0.46, "+y", z=0.15)
    for k in range(12):
        a = k * math.tau / 12 + 0.13
        lib.column(cx + math.cos(a) * 0.70, cy + math.sin(a) * 0.70, 0.15, 0.80, 0.048, M["marble"])
    lib.cylinder(cx, cy, 0.95, 1.08, 0.79, M["marble"], seg=48)
    seg = 24
    v = [(cx + math.cos(i * math.tau / seg) * 0.86, cy + math.sin(i * math.tau / seg) * 0.86, 1.08) for i in range(seg)] + [(cx, cy, 1.55)]
    lib.mesh("tholos", v, [(i, (i + 1) % seg, seg) for i in range(seg)], M["tiles"])
    lib.sphere(cx, cy, 1.60, 0.055, M["gold"])
    stepping_path([(1.95, 2.85), (1.95, 3.4), (2.2, 3.95)], M, 0.12)
    for (x, y, s) in [(0.45, 0.45, 1.0), (1.6, 0.35, 1.05), (3.3, 0.5, 1.1), (0.4, 1.7, 0.95), (3.55, 3.4, 0.8)]:
        nature.umbrella_pine(rng, M, x, y, s)
    for (x, y) in [(1.5, 3.1), (2.4, 3.1), (1.45, 3.65), (2.6, 3.65), (3.2, 1.5), (3.2, 2.3)]:
        nature.cypress(rng, M, x, y, rng.uniform(0.85, 1.1), 0.10)
    nature.oak(rng, M, 0.6, 3.2, 0.95)
    nature.bush(rng, M, 0.9, 2.5, 0.8, "petal_white")
    nature.bush(rng, M, 3.6, 1.0, 0.8, "petal_pink")
    lib.box(1.86, 3.0, 0, 2.04, 3.12, 0.16, M["marble"])
    lib.cone(1.95, 3.06, 0.16, 0.26, 0.04, M["fire"], seg=8)


def statue(rng, M):
    lib.ground_plane(0.0, 0.0, 1.0, 1.0, M["travertine"])
    lib.box(0.32, 0.32, 0, 0.68, 0.68, 0.08, M["marble"])
    lib.box(0.38, 0.38, 0.08, 0.62, 0.62, 0.38, M["marble"])
    lib.box(0.35, 0.35, 0.36, 0.65, 0.65, 0.42, M["marble"])
    figure(0.5, 0.5, 0.42, M, s=1.4)


def statue_large(rng, M):
    lib.ground_plane(0.0, 0.0, 2.0, 2.0, M["marble"])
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


# ------------------------------------------------------------------ Liste
SHORE = {"fishing_wharf": (fishing_wharf, 2), "dock": (dock, 3)}


def catalog():
    items = {
        "well": (well, 1), "market": (market, 2), "granary": (granary, 3), "warehouse": (warehouse, 3),
        "pig_farm": (pig_farm, 3),
        "doctor": (doctor, 1), "baths": (baths, 3), "school": (school, 2), "library": (library, 2), "theater": (theater, 3),
        "amphitheater": (amphitheater, 4), "forum": (forum, 2), "prefecture": (prefecture, 1),
        "engineer": (engineer, 1), "statue": (statue, 1), "statue_large": (statue_large, 2),
    }
    import crafts
    import harbour
    import industry
    import gardens
    import landmarks
    import monuments
    items.update(industry.CATALOG)
    items.update(crafts.CATALOG)
    items.update(landmarks.CATALOG)
    items.update(monuments.CATALOG)
    items.update(gardens.CATALOG)
    items.update(harbour.CATALOG)
    items.update({"rose_garden": (rose_garden, 2), "park": (park, 3), "sacred_grove": (sacred_grove, 4)})
    for god in GOD_STYLE:
        items["temple_" + god] = (temple(god), 2)
    for kind, key in [("wheat", "farm_wheat"), ("vegetables", "farm_vegetables"), ("olives", "farm_olives"), ("vines", "farm_vines")]:
        for stage in range(6):
            items["%s_%d" % (key, stage)] = (farm(kind, stage), 3)
    return items


# Schmuck mit zwei Varianten: Schlüssel-Suffix _0 und _1
VARIED = {"garden": garden, "plant_oak": planted_tree("oak"), "plant_pine": planted_tree("pine"),
          "plant_cypress": planted_tree("cypress"), "plant_olive": planted_tree("olive"), "plant_almond": planted_tree("almond"),
          "plant_palm": planted_tree("palm")}


def render_all(out_dir, manifest, only=None):
    """Gebäude und Felder in vier Ausrichtungen (key, key_r1 … key_r3)."""
    lib.set_resolution(3)
    lib.set_variant(0)
    M = lib.M()
    for key, (fn, size) in catalog().items():
        if only and not key.startswith(only) or lib.LIGHTS and key.startswith("farm_"):
            continue
        lib.clear()
        fn(random.Random(len(key) * 17 + ord(key[0])), M)
        lib.render_turned(out_dir, manifest, key, size)
    import gardens
    for key, fn in ({} if lib.LIGHTS else {**VARIED, **gardens.VARIED}).items():
        for var in range(2):
            k = "%s_%d" % (key, var)
            if only and not k.startswith(only):
                continue
            lib.clear()
            lib.set_variant(var)
            fn(random.Random(var * 41 + len(key) * 7), M)
            anchor, sz = lib.render(out_dir + k + ".webp", (1, 1))
            manifest.add(k, k + ".webp", anchor, sz, [1, 1])
    lib.set_variant(0)
    # Ufergebäude: die Ausrichtung folgt dem Wasser, der Schlüssel nennt die Wasserseite
    import harbour
    import landmarks
    for key, (fn, size) in {**SHORE, **landmarks.SHORE, **harbour.SHORE}.items():
        if only and not key.startswith(only):
            continue
        lib.clear()
        fn(random.Random(3), M)
        for side in ("px", "ny", "nx", "py"):
            k = "%s_%s" % (key, side)
            anchor, sz = lib.render(out_dir + k + ".webp", (size, size))
            manifest.add(k, k + ".webp", anchor, sz, [size, size])
            lib.rotate_all(90, size / 2, size / 2)
