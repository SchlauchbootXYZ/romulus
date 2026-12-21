"""Wohnhäuser der Plebejer (2×2) und Villen der Patrizier (3×3)."""
import math
import random
import lib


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


def tent(x, y, w, d, h, M, cloth="canvas", axis="x"):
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
    lib.box(x - w / 2, y - 0.01, 0, x + w / 2, y + 0.015, h, M["wood"], bevel=0)


def door_x(x, y, M, w=0.14, h=0.28):
    lib.box(x - 0.01, y - w / 2, 0, x + 0.015, y + w / 2, h, M["wood"], bevel=0)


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


# ------------------------------------------------------------------ Plebejer
def pleb_0(rng, M):
    lib.ground_plane(0.12, 0.12, 1.88, 1.88, M["dirt"])
    stakes(0.15, 0.15, 1.85, 1.85, M)
    sign(1.7, 1.75, M)


def pleb_1(rng, M):
    lib.ground_plane(0.1, 0.1, 1.9, 1.9, M["dirt"])
    cloth = rng.choice(["canvas", "canvas", "canvas_red"])
    tent(0.6, 0.65, 0.7, 0.55, 0.42, M, cloth)
    tent(1.35, 1.25, 0.55, 0.7, 0.38, M, "canvas", axis="y")
    campfire(1.35, 0.5, M)
    sack(0.5, 1.5, M)
    sack(0.62, 1.58, M)
    amphora(0.3, 1.25, M)


def pleb_2(rng, M):
    lib.ground_plane(0.08, 0.08, 1.92, 1.92, M["dirt"])
    round_hut(0.6, 0.6, 0.36, M)
    round_hut(1.35, 1.3, 0.3, M)
    fence([(0.1, 1.1), (0.1, 1.9), (0.9, 1.9)], M)
    campfire(1.4, 0.45, M)
    amphora(0.35, 1.5, M)


def pleb_3(rng, M):
    lib.ground_plane(0.06, 0.06, 1.94, 1.94, M["dirt"])
    wall = rng.choice(["mud", "mud", "plaster_ochre"])
    lib.box(0.2, 0.2, 0, 1.5, 1.2, 0.48, M[wall])
    lib.gable_roof(0.2, 0.2, 1.5, 1.2, 0.48, 0.38, M["straw"], axis="x", gable_mat=M[wall])
    door_y(0.85, 1.2, M)
    windows_y(0.2, 1.5, 1.2, 0.26, 2, M)
    windows_x(0.2, 1.2, 1.5, 0.26, 1, M)
    fence([(0.1, 1.4), (0.1, 1.9), (1.9, 1.9), (1.9, 0.2)], M)
    amphora(1.7, 1.5, M)
    amphora(1.6, 1.6, M)
    lib.blob(0.5, 1.6, 0.05, 0.12, M["foliage"], rz=0.08, disp=0.4)


def pleb_4(rng, M):
    lib.ground_plane(0.05, 0.05, 1.95, 1.95, M["dirt"])
    wall = rng.choice(["plaster_ochre", "plaster", "plaster_red"])
    lib.box(0.15, 0.15, 0, 1.25, 1.75, 0.62, M[wall])
    lib.box(1.25, 0.15, 0, 1.85, 0.95, 0.5, M[wall])
    lib.gable_roof(0.15, 0.15, 1.25, 1.75, 0.62, 0.36, M["tiles"], axis="y", gable_mat=M[wall])
    lib.gable_roof(1.25, 0.15, 1.85, 0.95, 0.5, 0.28, M["tiles"], axis="x", gable_mat=M[wall])
    door_y(0.7, 1.75, M)
    windows_y(0.15, 1.25, 1.75, 0.34, 2, M)
    windows_x(0.15, 0.95, 1.85, 0.25, 2, M)
    windows_x(0.95, 1.75, 1.25, 0.3, 1, M)
    # Hof mit Pergola
    lib.ground_plane(1.3, 1.0, 1.9, 1.9, M["travertine"], z=0.004)
    potted_plant(1.75, 1.75, M)
    potted_plant(1.45, 1.8, M)
    amphora(1.8, 1.2, M)


def pleb_5(rng, M):
    lib.ground_plane(0.04, 0.04, 1.96, 1.96, M["travertine"])
    wall = rng.choice(["plaster", "plaster_ochre", "plaster_white"])
    lib.box(0.12, 0.12, 0, 1.88, 1.4, 0.5, M["stone"])
    lib.box(0.12, 0.12, 0.5, 1.88, 1.4, 1.0, M[wall])
    lib.hip_roof(0.12, 0.12, 1.88, 1.4, 1.0, 0.38, M["tiles"])
    door_y(0.6, 1.4, M, h=0.32)
    windows_y(0.12, 1.88, 1.4, 0.62, 4, M)
    windows_y(1.0, 1.88, 1.4, 0.18, 2, M)
    windows_x(0.12, 1.4, 1.88, 0.62, 3, M)
    windows_x(0.12, 1.4, 1.88, 0.18, 2, M)
    # Balkon
    lib.box(0.3, 1.4, 0.5, 1.2, 1.55, 0.54, M["wood"])
    for i in range(6):
        x = 0.32 + i * 0.17
        lib.box(x, 1.53, 0.54, x + 0.02, 1.55, 0.7, M["wood"], bevel=0)
    lib.box(0.3, 1.52, 0.7, 1.2, 1.56, 0.72, M["wood"], bevel=0)
    potted_plant(1.6, 1.7, M)
    potted_plant(1.8, 1.65, M)


def pleb_6(rng, M):
    lib.ground_plane(0.02, 0.02, 1.98, 1.98, M["travertine"])
    wall = rng.choice(["plaster_red", "plaster_ochre", "plaster_red"])
    x0, y0, x1, y1 = 0.08, 0.08, 1.92, 1.72
    lib.box(x0, y0, 0, x1, y1, 0.42, M["brick"])
    lib.box(x0, y0, 0.42, x1, y1, 1.5, M[wall])
    lib.box(x0 - 0.02, y0 - 0.02, 0.42, x1 + 0.02, y1 + 0.02, 0.46, M["stone"])
    lib.hip_roof(x0, y0, x1, y1, 1.5, 0.3, M["tiles"])
    # Tabernae (Läden) im Erdgeschoss mit Markisen
    for i in range(3):
        cx = x0 + (x1 - x0) * (i + 0.5) / 3
        lib.box(cx - 0.17, y1 - 0.01, 0, cx + 0.17, y1 + 0.015, 0.32, M["wood_dark"], bevel=0)
        awn = rng.choice(["canvas_red", "canvas", "cloth_blue"])
        lib.mesh("awning", [(cx - 0.2, y1, 0.36), (cx + 0.2, y1, 0.36), (cx + 0.2, y1 + 0.18, 0.28), (cx - 0.2, y1 + 0.18, 0.28)],
                 [(0, 1, 2, 3)], M[awn], recalc=False)
    for i in range(2):
        cy = y0 + (y1 - y0) * (i + 0.5) / 2
        lib.box(x1 - 0.01, cy - 0.17, 0, x1 + 0.015, cy + 0.17, 0.32, M["wood_dark"], bevel=0)
    for z in [0.62, 0.95, 1.25]:
        windows_y(x0, x1, y1, z, 5, M, w=0.09, h=0.15)
        windows_x(y0, y1, x1, z, 4, M, w=0.09, h=0.15)
    # Holzbalkon im ersten Stock
    lib.box(x0 + 0.2, y1, 0.78, x1 - 0.2, y1 + 0.12, 0.81, M["wood"])
    lib.box(x0 + 0.2, y1 + 0.1, 0.81, x1 - 0.2, y1 + 0.12, 0.92, M["wood"], bevel=0)
    amphora(1.8, 1.88, M)
    crate(0.2, 1.88, M, 0.06)


def pleb_7(rng, M):
    lib.ground_plane(0.0, 0.0, 2.0, 2.0, M["travertine"])
    wall = rng.choice(["plaster_ochre", "plaster_red", "plaster"])
    x0, y0, x1, y1 = 0.06, 0.06, 1.94, 1.6
    lib.box(x0, y0, 0, x1, y1, 0.45, M["brick"])
    lib.box(x0, y0, 0.45, x1, y1, 1.95, M[wall])
    for z in [0.45, 0.95, 1.45]:
        lib.box(x0 - 0.02, y0 - 0.02, z, x1 + 0.02, y1 + 0.02, z + 0.04, M["stone"])
    lib.hip_roof(x0, y0, x1, y1, 1.95, 0.28, M["tiles"])
    # Arkade vor dem Haus
    lib.box(x0, y1, 0.42, x1, 1.94, 0.48, M["stone"])
    lib.columns_row(x0 + 0.08, 1.88, x1 - 0.08, 1.88, 6, 0.0, 0.42, 0.035, M["travertine"])
    lib.columns_row(x1 - 0.06, y1 + 0.05, x1 - 0.06, 1.88, 2, 0.0, 0.42, 0.035, M["travertine"])
    for i in range(4):
        cx = x0 + (x1 - x0) * (i + 0.5) / 4
        lib.box(cx - 0.13, y1 - 0.01, 0, cx + 0.13, y1 + 0.015, 0.34, M["wood_dark"], bevel=0)
    for z in [0.62, 1.1, 1.6]:
        windows_y(x0, x1, y1, z, 6, M, w=0.08, h=0.16)
        windows_x(y0, y1, x1, z, 5, M, w=0.08, h=0.16)
    # Dachgarten
    for i in range(3):
        potted_plant(0.4 + i * 0.5, 1.55, M)
    lib.box(x1 - 0.3, y0 + 0.2, 1.95, x1 - 0.1, y0 + 0.4, 2.15, M["brick"])  # Kamin


# ------------------------------------------------------------------ Patrizier
def villa_0(rng, M):
    lib.ground_plane(0.12, 0.12, 2.88, 2.88, M["dirt"])
    stakes(0.15, 0.15, 2.85, 2.85, M)
    sign(2.7, 2.75, M)
    for (x, y) in [(0.8, 0.8), (1.0, 0.85), (0.9, 1.05)]:
        lib.box(x - 0.1, y - 0.07, 0, x + 0.1, y + 0.07, 0.12, M["marble"])
    lib.box(1.5, 1.4, 0, 2.0, 1.55, 0.05, M["wood_light"])


def _atrium_house(x0, y0, x1, y1, h, wall, M):
    """Rechteckiges Haus mit Atrium-Öffnung (Compluvium) und Wasserbecken."""
    lib.box(x0, y0, 0, x1, y1, h, M[wall])
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    hw, hd = (x1 - x0) / 2, (y1 - y0) / 2
    o = 0.1
    rh = 0.32
    # Vier nach innen geneigte Dachflächen um die Öffnung
    ix0, ix1, iy0, iy1 = cx - hw * 0.3, cx + hw * 0.3, cy - hd * 0.3, cy + hd * 0.3
    ox0, ox1, oy0, oy1 = x0 - o, x1 + o, y0 - o, y1 + o
    z0 = h
    v = [(ox0, oy0, z0), (ox1, oy0, z0), (ox1, oy1, z0), (ox0, oy1, z0),
         (ix0, iy0, z0 + rh), (ix1, iy0, z0 + rh), (ix1, iy1, z0 + rh), (ix0, iy1, z0 + rh)]
    faces = [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    lib.mesh("atrium_roof", v, faces, M["tiles"])
    # Innenhof sichtbar
    lib.box(ix0, iy0, h - 0.02, ix1, iy1, h + 0.01, M["travertine"], bevel=0)
    lib.box(cx - hw * 0.15, cy - hd * 0.15, h + 0.0, cx + hw * 0.15, cy + hd * 0.15, h + 0.02, M["water"], bevel=0)


def villa_1(rng, M):
    lib.ground_plane(0.06, 0.06, 2.94, 2.94, M["grass"])
    wall = rng.choice(["plaster_white", "plaster", "plaster_ochre"])
    _atrium_house(0.15, 0.15, 2.0, 2.1, 0.62, wall, M)
    door_y(1.0, 2.1, M, w=0.2, h=0.36)
    windows_x(0.15, 2.1, 2.0, 0.32, 3, M)
    # Garten
    fence([(2.1, 0.15), (2.85, 0.15), (2.85, 2.85), (0.15, 2.85), (0.15, 2.3)], M, h=0.12)
    for (x, y) in [(2.5, 0.5), (2.5, 1.2), (2.5, 1.9)]:
        lib.blob(x, y, 0.4, 0.09, M["foliage_dark"], rz=0.38, disp=0.3)
        lib.cylinder(x, y, 0, 0.06, 0.02, M["bark"], seg=6)
    lib.ground_plane(0.4, 2.3, 2.6, 2.6, M["travertine"], z=0.004)
    potted_plant(0.6, 2.45, M)
    potted_plant(1.6, 2.45, M)


def villa_2(rng, M):
    lib.ground_plane(0.04, 0.04, 2.96, 2.96, M["travertine"])
    wall = rng.choice(["plaster_white", "plaster_ochre"])
    _atrium_house(0.1, 0.1, 1.9, 1.7, 0.7, wall, M)
    # Seitenflügel
    lib.box(1.9, 0.1, 0, 2.9, 0.75, 0.6, M[wall])
    lib.gable_roof(1.9, 0.1, 2.9, 0.75, 0.6, 0.28, M["tiles"], axis="x", gable_mat=M[wall])
    # Peristyl-Garten
    lib.ground_plane(0.3, 1.9, 2.7, 2.8, M["grass"], z=0.005)
    lib.columns_row(0.3, 2.82, 2.7, 2.82, 7, 0.0, 0.42, 0.03, M["marble"])
    lib.columns_row(2.82, 0.9, 2.82, 2.7, 5, 0.0, 0.42, 0.03, M["marble"])
    lib.box(0.25, 2.78, 0.42, 2.86, 2.88, 0.47, M["marble"])
    lib.box(2.78, 0.85, 0.42, 2.88, 2.88, 0.47, M["marble"])
    lib.box(1.2, 2.2, 0, 1.8, 2.5, 0.04, M["marble"])
    lib.box(1.25, 2.25, 0.03, 1.75, 2.45, 0.045, M["water"], bevel=0)
    door_y(1.0, 1.7, M, w=0.2, h=0.38)
    windows_x(0.1, 1.7, 1.9, 0.35, 3, M)
    windows_y(1.9, 2.9, 0.75, 0.3, 3, M)
    for (x, y) in [(0.5, 2.3), (2.4, 2.3)]:
        lib.blob(x, y, 0.38, 0.08, M["foliage_dark"], rz=0.35, disp=0.3)


def villa_3(rng, M):
    lib.ground_plane(0.0, 0.0, 3.0, 3.0, M["travertine"])
    wall = rng.choice(["plaster_white", "marble"])
    # Hauptgebäude zweistöckig
    lib.box(0.08, 0.08, 0, 2.0, 1.5, 1.15, M[wall])
    lib.box(0.06, 0.06, 0.55, 2.02, 1.52, 0.6, M["marble"])
    lib.hip_roof(0.08, 0.08, 2.0, 1.5, 1.15, 0.36, M["tiles"])
    # Portikus mit Giebel
    lib.box(0.4, 1.5, 0, 1.7, 1.9, 0.08, M["marble"])
    lib.steps(0.4, 1.5, 1.7, 1.9, 0, 2, 0.04, 0.06, "+y", M["marble"])
    lib.columns_row(0.5, 1.82, 1.6, 1.82, 5, 0.08, 0.72, 0.04, M["marble"])
    lib.box(0.42, 1.5, 0.8, 1.68, 1.9, 0.88, M["marble"])
    lib.gable_roof(0.42, 1.5, 1.68, 1.95, 0.88, 0.2, M["tiles"], axis="y", over=0.02, gable_mat=M["marble"])
    windows_x(0.08, 1.5, 2.0, 0.3, 3, M)
    windows_x(0.08, 1.5, 2.0, 0.78, 3, M)
    # Seitenflügel mit Säulengang
    lib.box(2.0, 0.08, 0, 2.92, 0.9, 0.65, M[wall])
    lib.gable_roof(2.0, 0.08, 2.92, 0.9, 0.65, 0.26, M["tiles"], axis="x", gable_mat=M[wall])
    # Garten mit Becken, Statuen und Zypressen
    lib.ground_plane(2.05, 1.0, 2.95, 2.95, M["grass"], z=0.005)
    lib.ground_plane(0.1, 2.0, 2.0, 2.95, M["grass"], z=0.005)
    lib.box(2.2, 1.3, 0, 2.8, 2.6, 0.05, M["marble"])
    lib.box(2.26, 1.36, 0.04, 2.74, 2.54, 0.055, M["water"], bevel=0)
    for (x, y) in [(0.3, 2.3), (0.3, 2.75), (1.8, 2.75), (2.9, 1.05)]:
        lib.blob(x, y, 0.42, 0.09, M["foliage_dark"], rz=0.4, disp=0.3)
    for (x, y) in [(0.9, 2.5), (1.4, 2.5)]:
        lib.box(x - 0.05, y - 0.05, 0, x + 0.05, y + 0.05, 0.12, M["marble"])
        lib.cylinder(x, y, 0.12, 0.3, 0.025, M["bronze"], seg=8)
        lib.sphere(x, y, 0.33, 0.03, M["bronze"])


PLEB = [pleb_0, pleb_1, pleb_2, pleb_3, pleb_4, pleb_5, pleb_6, pleb_7]
VILLA = [villa_0, villa_1, villa_2, villa_3]


def render_all(out_dir, manifest, only=None):
    M = lib.M()
    for lvl, fn in enumerate(PLEB):
        for var in range(1 if lvl == 0 else 2):
            key = "house_pleb_%d_%d" % (lvl, var)
            if only and not key.startswith(only):
                continue
            lib.clear()
            fn(random.Random(lvl * 31 + var * 7 + 3), M)
            anchor, size = lib.render(out_dir + key + ".png", (2, 2))
            manifest.add(key, key + ".png", anchor, size, [2, 2])
    for lvl, fn in enumerate(VILLA):
        for var in range(1 if lvl == 0 else 2):
            key = "house_villa_%d_%d" % (lvl, var)
            if only and not key.startswith(only):
                continue
            lib.clear()
            fn(random.Random(lvl * 53 + var * 11 + 5), M)
            anchor, size = lib.render(out_dir + key + ".png", (3, 3))
            manifest.add(key, key + ".png", anchor, size, [3, 3])
