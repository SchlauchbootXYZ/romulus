"""Betriebe: Gewinnung (Holz, Ton, Stein, Marmor, Erz) und Werkstätten mit Einrichtung, Vorräten und Gebrauchsspuren.

Vorn liegen +x und +y. Die Standorte der Arbeiter stehen in src/view/work_scenes.gd; dort bleibt der Boden frei.
"""
import math
import random
from mathutils import noise, Vector
import lib
from buildings import limb, house, basket, back_windows
from houses import Look, block, amphora, crate, sack, fence, door_y, door_x, ivy, plant, grass_edge

TAU = math.tau


# ------------------------------------------------------------------ Bausteine
def heightfield(x0, y0, x1, y1, n, fn, m, name="relief"):
    """Geländestück über einem Raster; fn(x, y) gibt die Höhe."""
    verts = [(x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * j / n, 0.0) for j in range(n + 1) for i in range(n + 1)]
    verts = [(x, y, max(-0.01, fn(x, y))) for (x, y, _z) in verts]
    faces = [(j * (n + 1) + i, j * (n + 1) + i + 1, (j + 1) * (n + 1) + i + 1, (j + 1) * (n + 1) + i) for j in range(n) for i in range(n)]
    faces = [f for f in faces if max(verts[k][2] for k in f) > 0.004]
    return lib.mesh(name, verts, faces, m, smooth=True)


def wobble(seed, k=1.0):
    """Glattes Rauschen aus wenigen Sinuswellen, Bereich etwa -1..1."""
    r = random.Random(seed)
    w = [(r.uniform(2.5, 9.0) * k, r.uniform(2.5, 9.0) * k, r.uniform(0, TAU), r.uniform(0.5, 1.0)) for _ in range(7)]
    s = sum(q[3] for q in w) * 0.5
    return lambda x, y: sum(a * math.sin(fx * x + fy * y * (1 if i % 2 else -1) + p) for i, (fx, fy, p, a) in enumerate(w)) / s


def smooth(a, b, v):
    t = max(0.0, min(1.0, (v - a) / (b - a)))
    return t * t * (3 - 2 * t)


def crag(x, y, h, seed):
    """Macht aus einer glatten Höhe h zerklüfteten Fels: Bänke mit senkrechten Brüchen, Rinnen und Grate."""
    if h <= 0.01:
        return h
    p = Vector((x + seed * 3.7, y - seed * 1.9, seed * 0.5))
    ridge = 1.0 - abs(noise.fractal(p * 2.2, 1.0, 2.1, 4)) * 2.0
    h *= 0.88 + 0.18 * ridge
    h += 0.045 * noise.fractal(p * 6.0, 1.0, 2.2, 4) * min(1.0, h * 4)
    step = 0.085 + 0.02 * noise.noise(p * 1.7)
    t = h / step + 0.45 * noise.noise(p * 3.0)
    q = math.floor(t)
    return max(0.0, h * 0.45 + 0.55 * step * (q + smooth(0.40, 0.95, t - q)))


def heap(x, y, r, h, m, rng, n=26, size=0.035):
    """Schüttung: flacher Kegel aus Brocken."""
    lib.blob(x, y, 0.0, r * 0.85, m, rz=h * 0.85, disp=0.3, subdiv=3, seed=rng.randrange(9))
    for _ in range(n):
        a, q = rng.uniform(0, TAU), math.sqrt(rng.random())
        s = size * rng.uniform(0.6, 1.25)
        lib.blob(x + math.cos(a) * r * q, y + math.sin(a) * r * q, h * (1 - q) * 0.9 + s * 0.3, s, m, rz=s * 0.75, disp=0.5, subdiv=1, seed=rng.randrange(9))


def logs(x0, x1, y0, count, rows, M, rng, r=0.045, z0=0.0, axis="x"):
    """Polterstapel aus unterschiedlich dicken Stämmen."""
    for row in range(rows):
        for k in range(count - row):
            rr = r * rng.uniform(0.84, 1.10)
            y = y0 + (k + row * 0.5) * r * 2.02
            z = z0 + r + row * r * 1.72
            a, b = x0 + rng.uniform(-0.05, 0.03), x1 + rng.uniform(-0.03, 0.05)
            p, q = ((a, y, z), (b, y, z)) if axis == "x" else ((y, a, z), (y, b, z))
            limb(p, q, rr, M["bark"], rr * 0.95)
            for (c, d) in ((p, -1), (q, 1)):
                e = tuple(c[i] + (0.0025 * d if i == (0 if axis == "x" else 1) else 0) for i in range(3))
                f = tuple(c[i] - (0.002 * d if i == (0 if axis == "x" else 1) else 0) for i in range(3))
                limb(f, e, rr * 0.86, M["wood_light"], rr * 0.86)


def planks(x, y, w, d, n, M, rng, z=0.03, axis="x"):
    """Bretterstapel mit Lagerhölzern."""
    for k in range(n):
        q = z + k * 0.026
        if k % 3 == 0:
            for t in (0.18, 0.82):
                a = (x + w * t - 0.012, y, q - 0.012, x + w * t + 0.012, y + d, q) if axis == "x" else (x, y + d * t - 0.012, q - 0.012, x + w, y + d * t + 0.012, q)
                lib.box(*a, M["wood_dark"], bevel=0)
        m = 3
        for i in range(m):
            e = rng.uniform(-0.02, 0.02)
            if axis == "x":
                lib.box(x + e, y + d * i / m + 0.004, q, x + w + e, y + d * (i + 1) / m - 0.004, q + 0.017, M["wood_light"], bevel=0.002)
            else:
                lib.box(x + w * i / m + 0.004, y + e, q, x + w * (i + 1) / m - 0.004, y + d + e, q + 0.017, M["wood_light"], bevel=0.002)


def chips(x, y, r, n, m, rng, s=0.013):
    """Späne, Splitter, Scherben am Boden."""
    for _ in range(n):
        a, q = rng.uniform(0, TAU), r * math.sqrt(rng.random())
        px, py = x + math.cos(a) * q, y + math.sin(a) * q
        w = s * rng.uniform(0.5, 1.4)
        lib.box(px - w, py - w * 0.45, 0.002, px + w, py + w * 0.45, 0.008, m, bevel=0)


def posts(rect, h, M, r=0.018, m="wood", z=0.0):
    x0, y0, x1, y1 = rect
    for (x, y) in [(x0, y0), (x1, y0), (x0, y1), (x1, y1)]:
        limb((x, y, z), (x, y, h), r, M[m], r * 0.9)


def leanto(x0, y0, x1, y1, h_back, h_front, M, side="+x", tiles="tiles", mid=0):
    """Pultdach auf Pfosten vor einer Wand; side = Traufseite."""
    dz = h_back - h_front
    if side == "+x":
        z = lambda x, y: h_back - dz * (x - x0) / (x1 - x0)
        front = [(x1 - 0.03, y0 + 0.04 + (y1 - y0 - 0.08) * k / (mid + 1)) for k in range(mid + 2)]
    else:
        z = lambda x, y: h_back - dz * (y - y0) / (y1 - y0)
        front = [(x0 + 0.04 + (x1 - x0 - 0.08) * k / (mid + 1), y1 - 0.03) for k in range(mid + 2)]
    for (x, y) in front:
        limb((x, y, 0), (x, y, h_front - 0.01), 0.020, M["wood"], 0.017)
        lib.box(x - 0.035, y - 0.035, 0, x + 0.035, y + 0.035, 0.03, M["stone"])
    a, b = front[0], front[-1]
    limb((a[0], a[1], h_front - 0.015), (b[0], b[1], h_front - 0.015), 0.016, M["wood"], 0.016)
    n = 6
    for k in range(n + 1):
        if side == "+x":
            y = y0 + (y1 - y0) * k / n
            limb((x0, y, h_back - 0.02), (x1 + 0.05, y, h_front - 0.02 - dz * 0.05 / (x1 - x0)), 0.010, M["wood_dark"], 0.010)
        else:
            x = x0 + (x1 - x0) * k / n
            limb((x, y0, h_back - 0.02), (x, y1 + 0.05, h_front - 0.02 - dz * 0.05 / (y1 - y0)), 0.010, M["wood_dark"], 0.010)
    ov = 0.05
    if side == "+x":
        c = [(x0, y0 - ov), (x1 + ov, y0 - ov), (x1 + ov, y1 + ov), (x0, y1 + ov)]
    else:
        c = [(x0 - ov, y0), (x1 + ov, y0), (x1 + ov, y1 + ov), (x0 - ov, y1 + ov)]
    lib.mesh("leanto", [(x, y, z(x, y)) for (x, y) in c], [(0, 1, 2, 3)], M[tiles], recalc=False)


def pot(x, y, z, h, m, w=0.46, seg=14):
    """Gedrehtes Gefäß mit Bauch, Hals und Rand."""
    prof = [(0.45, 0.0), (0.85, 0.22), (1.0, 0.48), (0.80, 0.74), (0.46, 0.86), (0.58, 1.0)]
    r = h * w
    verts, faces = [], []
    for (q, t) in prof:
        verts += [(x + math.cos(TAU * i / seg) * r * q, y + math.sin(TAU * i / seg) * r * q, z + h * t) for i in range(seg)]
    for k in range(len(prof) - 1):
        faces += [(k * seg + i, k * seg + (i + 1) % seg, (k + 1) * seg + (i + 1) % seg, (k + 1) * seg + i) for i in range(seg)]
    lib.mesh("pot", verts, faces, m, smooth=True)
    lib.cylinder(x, y, z + h * 0.93, z + h * 0.94, r * 0.50, lib.M()["black"], seg=seg)


def dolium(x, y, M, r=0.10, h=0.17, lid=True):
    """In die Erde eingelassenes Vorratsgefäß."""
    lib.blob(x, y, h * 0.35, r, M["terracotta"], rz=h * 0.62, disp=0, subdiv=3)
    lib.cylinder(x, y, h * 0.84, h * 1.02, r * 0.58, M["terracotta"], seg=18, r_top=r * 0.66)
    if lid:
        lib.cylinder(x, y, h * 1.02, h * 1.10, r * 0.72, M["wood_light"], seg=18)
        lib.box(x - r * 0.5, y - 0.010, h * 1.10, x + r * 0.5, y + 0.010, h * 1.17, M["wood_dark"], bevel=0)
    else:
        lib.cylinder(x, y, h * 1.0, h * 1.025, r * 0.55, M["grape"], seg=18)


def wheel(x, y, z, r, M, axis="y"):
    """Speichenrad."""
    n = 18
    p = lambda a, q: (x + math.cos(a) * q, y, z + math.sin(a) * q) if axis == "y" else (x, y + math.cos(a) * q, z + math.sin(a) * q)
    for i in range(n):
        limb(p(TAU * i / n, r), p(TAU * (i + 1) / n, r), r * 0.10, M["wood_dark"], r * 0.10)
    for i in range(4):
        limb(p(math.pi * i / 4, r), p(math.pi * i / 4 + math.pi, r), r * 0.07, M["wood"], r * 0.07)
    a, b = ((x, y - 0.03, z), (x, y + 0.03, z)) if axis == "y" else ((x - 0.03, y, z), (x + 0.03, y, z))
    limb(a, b, r * 0.18, M["wood_dark"], r * 0.18)


def handcart(x, y, M, load=None, rng=None):
    """Abgestellter Karren, Deichsel am Boden nach +x."""
    for s in (-1, 1):
        wheel(x, y + s * 0.115, 0.085, 0.085, M)
        limb((x - 0.14, y + s * 0.075, 0.115), (x + 0.36, y + s * 0.055, 0.02), 0.011, M["wood"], 0.009)
    lib.box(x - 0.15, y - 0.085, 0.105, x + 0.14, y + 0.085, 0.122, M["wood_light"], bevel=0.002)
    for s in (-1, 1):
        lib.box(x - 0.15, y + s * 0.085 - 0.006, 0.12, x + 0.14, y + s * 0.085 + 0.006, 0.175, M["wood"], bevel=0)
    if load:
        for _ in range(12):
            q = rng.uniform(0.022, 0.036)
            lib.blob(x + rng.uniform(-0.11, 0.10), y + rng.uniform(-0.055, 0.055), 0.14 + rng.uniform(0, 0.03), q, M[load], rz=q * 0.8, disp=0.5, subdiv=1, seed=rng.randrange(9))


def crane(x, y, h, M, reach, tread=False):
    """Zweibeiniger Bockkran mit Seil, Block und (groß) Tretrad. reach = Versatz der Spitze (dx, dy)."""
    dx, dy = reach
    k = math.hypot(dx, dy)
    px, py = -dy / k * 0.17, dx / k * 0.17
    top = (x + dx, y + dy, h)
    for s in (-1, 1):
        limb((x + px * s, y + py * s, 0), (top[0] + px * s * 0.10, top[1] + py * s * 0.10, h + 0.03), 0.026, M["wood"], 0.018)
        lib.box(x + px * s - 0.05, y + py * s - 0.05, 0, x + px * s + 0.05, y + py * s + 0.05, 0.035, M["wood_dark"])
    for t in (0.35, 0.68):
        a = tuple((x + px * (1 - t * 0.9), y + py * (1 - t * 0.9), 0)[i] + (dx * t, dy * t, h * t)[i] for i in range(3))
        b = tuple((x - px * (1 - t * 0.9), y - py * (1 - t * 0.9), 0)[i] + (dx * t, dy * t, h * t)[i] for i in range(3))
        limb(a, b, 0.012, M["wood"], 0.012)
    rope = M["straw"]
    # Abspannung nach hinten und Lastseil
    limb(top, (x - dx * 1.15, y - dy * 1.15, 0.02), 0.0055, rope, 0.0055)
    limb((x - dx * 1.15, y - dy * 1.15, 0), (x - dx * 1.18, y - dy * 1.18, 0.09), 0.014, M["wood_dark"], 0.012)
    limb(top, (top[0], top[1], h * 0.42), 0.0055, rope, 0.0055)
    lib.box(top[0] - 0.022, top[1] - 0.014, h - 0.10, top[0] + 0.022, top[1] + 0.014, h - 0.03, M["wood_dark"], bevel=0.004)
    if tread:
        a = "y" if abs(dy) < abs(dx) else "x"
        for s in (-0.055, 0.055):
            wheel(x + (s if a == "x" else 0), y + (s if a == "y" else 0), 0.24, 0.215, M, a)
        for i in range(16):
            q = TAU * i / 16
            c, z = math.cos(q) * 0.21, 0.24 + math.sin(q) * 0.21
            if a == "y":
                lib.box(x + c - 0.012, y - 0.055, z - 0.005, x + c + 0.012, y + 0.055, z + 0.005, M["wood_light"], bevel=0)
            else:
                lib.box(x - 0.055, y + c - 0.012, z - 0.005, x + 0.055, y + c + 0.012, z + 0.005, M["wood_light"], bevel=0)
    return top


def ladder(a, b, M, w=0.05):
    """Leiter von a nach b."""
    d = (b[0] - a[0], b[1] - a[1])
    k = max(1e-6, math.hypot(*d))
    px, py = -d[1] / k * w, d[0] / k * w
    for s in (-1, 1):
        limb((a[0] + px * s, a[1] + py * s, a[2]), (b[0] + px * s, b[1] + py * s, b[2]), 0.009, M["wood"], 0.008)
    for i in range(1, 7):
        t = i / 7
        c = [a[j] + (b[j] - a[j]) * t for j in range(3)]
        limb((c[0] - px, c[1] - py, c[2]), (c[0] + px, c[1] + py, c[2]), 0.006, M["wood_light"], 0.006)


def trough(x0, y0, x1, y1, M, h=0.10, fill="water"):
    lib.box(x0, y0, 0, x1, y1, h, M["stone"], bevel=0.01)
    lib.box(x0 + 0.025, y0 + 0.025, h - 0.004, x1 - 0.025, y1 - 0.025, h + 0.003, M[fill], bevel=0)


def log_wall(x0, y0, x1, y1, h, M, rng):
    """Blockhaus aus Rundstämmen mit überstehenden Köpfen."""
    r = 0.030
    n = int(h / (r * 1.9))
    lib.box(x0 + 0.02, y0 + 0.02, 0, x1 - 0.02, y1 - 0.02, h, M["wood_dark"], bevel=0)
    for k in range(n):
        z = r + k * r * 1.9
        for y in (y0, y1):
            limb((x0 - 0.06, y, z), (x1 + 0.06, y, z), r * rng.uniform(0.92, 1.05), M["bark" if k % 5 == 0 else "wood"], r)
        for x in (x0, x1):
            limb((x, y0 - 0.06, z + r * 0.95), (x, y1 + 0.06, z + r * 0.95), r * rng.uniform(0.92, 1.05), M["wood"], r)


# ------------------------------------------------------------------ Gewinnung
def lumber_camp(rng, M):
    lib.ground_plane(0.0, 0.0, 2.0, 2.0, M["dirt"])
    x0, y0, x1, y1 = 0.16, 0.18, 0.96, 0.82
    log_wall(x0, y0, x1, y1, 0.42, M, rng)
    lib.gable_roof(x0, y0, x1, y1, 0.42, 0.27, M["tiles_brown"], axis="x", gable_mat=M["wood"])
    for x in (x0 + 0.02, x1 - 0.05):      # Giebel bis unter die Dachhaut verbrettern
        lib.mesh("gable", [(x + d, y, z) for d in (0.0, 0.03) for (y, z) in ((y0, 0.40), (y1, 0.40), (y1, 0.465), ((y0 + y1) / 2, 0.68), (y0, 0.465))], [(0, 1, 2, 3, 4), (9, 8, 7, 6, 5)], M["wood_dark"])
    lib.door(0.56, y1 + 0.028, 0.15, 0.29, "+y")
    lib.window(x1 + 0.028, 0.5, 0.20, 0.10, 0.13, "+x", M["wood_dark"])
    # Schleppdach mit gespaltenem Holz
    leanto(1.0, 0.20, 1.34, 0.80, 0.40, 0.28, M, "+x", "tiles_brown")
    for r in range(4):
        for k in range(9):
            y = 0.25 + k * 0.058 + rng.uniform(-0.005, 0.005)
            limb((1.05, y, 0.03 + r * 0.05), (1.26, y, 0.03 + r * 0.05), 0.025, M["bark" if (k + r) % 3 else "wood_light"], 0.025)
            limb((1.255, y, 0.03 + r * 0.05), (1.264, y, 0.03 + r * 0.05), 0.021, M["wood_light"], 0.021)
    # Polter mit Rungen
    logs(0.18, 1.02, 1.06, 5, 3, M, rng, 0.046)
    for x in (0.34, 0.88):
        limb((x, 1.00, 0), (x, 0.98, 0.26), 0.012, M["wood_dark"], 0.010)
        limb((x, 1.50, 0), (x, 1.52, 0.18), 0.012, M["wood_dark"], 0.010)
    # Sägebock mit halb zersägtem Stamm
    for x in (1.02, 1.36):
        limb((x, 1.86, 0), (x, 1.98, 0.17), 0.012, M["wood"], 0.012)
        limb((x, 1.98, 0), (x, 1.86, 0.17), 0.012, M["wood"], 0.012)
    limb((0.90, 1.92, 0.165), (1.48, 1.92, 0.165), 0.046, M["bark"], 0.043)
    limb((1.478, 1.92, 0.165), (1.484, 1.92, 0.165), 0.038, M["wood_light"], 0.038)
    planks(1.48, 1.18, 0.40, 0.16, 7, M, rng)
    # Stubben, Reisig, Späne
    for (x, y, r) in [(1.55, 0.40, 0.075), (1.82, 0.30, 0.062), (1.74, 0.74, 0.082), (1.88, 1.02, 0.055)]:
        lib.cylinder(x, y, 0, 0.09, r * 1.18, M["bark"], seg=14, r_top=r)
        lib.cylinder(x, y, 0.088, 0.093, r * 0.88, M["wood_light"], seg=14)
        for q in range(4):
            a = q * 1.6 + x * 5
            limb((x, y, 0.035), (x + math.cos(a) * r * 1.9, y + math.sin(a) * r * 1.9, 0.0), r * 0.35, M["bark"], 0.008)
    limb((1.74, 0.74, 0.09), (1.83, 0.71, 0.22), 0.008, M["wood_light"], 0.007)
    lib.box(1.705, 0.735, 0.085, 1.765, 0.748, 0.125, M["iron"], bevel=0.002)
    for k in range(5):
        lib.blob(1.52 + 0.08 * k, 0.12 + 0.03 * (k % 2), 0.05, 0.10, M["foliage_dark"], rz=0.055, disp=0.4, subdiv=2, seed=k)
        limb((1.46 + 0.08 * k, 0.05, 0.04), (1.56 + 0.08 * k, 0.24, 0.08), 0.008, M["bark"], 0.005)
    chips(1.45, 1.22, 0.24, 40, M["wood_light"], rng)
    chips(1.15, 1.80, 0.26, 46, M["wood_light"], rng, 0.010)
    chips(0.80, 1.78, 0.2, 24, M["wood_light"], rng)
    grass_edge(Look(rng, M, "wood"), 0.02, 0.02, 0.14, 1.0, 50)


def clay_pit(rng, M):
    lib.ground_plane(0.0, 0.0, 2.0, 2.0, M["dirt"])
    clay = M["clay_bank"]
    n1 = wobble(4)
    cx, cy = 0.74, 0.70

    def z(x, y):
        # aufgeworfener Rand, innen drei abgestochene Stufen bis zum Wasser
        d = math.hypot((x - cx) / 0.62, (y - cy) / 0.58) + 0.07 * n1(x * 1.3, y * 1.3)
        rim = 0.24 * smooth(1.18, 0.96, d) * (0.62 + 0.38 * smooth(1.5, 0.2, x + y - 0.4))
        for (r, h) in [(0.90, 0.065), (0.72, 0.065), (0.55, 0.08)]:
            rim -= h * smooth(r + 0.015, r - 0.03, d)
        return (rim + 0.010 * n1(x * 4, y * 4) * smooth(1.25, 1.0, d)) * smooth(0.02, 0.10, min(x, y))
    heightfield(0.02, 0.02, 1.46, 1.40, 90, z, clay, "clay")
    lib.cylinder(cx, cy, 0.0, 0.034, 0.35, M["mudwater"], seg=40)
    # Bohlenrampe und Leiter
    for k in range(3):
        limb((1.36 + 0.02 * k, 1.02 + k * 0.045, 0.03), (0.92 + 0.02 * k, 0.78 + k * 0.045, 0.10), 0.014, M["wood_light"], 0.014)
    ladder((0.34, 0.62, 0.05), (0.22, 0.44, 0.34), M)
    for (x, y, r) in [(0.50, 1.02, 0.07), (0.98, 0.46, 0.055), (1.10, 0.62, 0.05)]:
        lib.blob(x, y, z(x, y) + 0.01, r, clay, rz=r * 0.7, disp=0.35, subdiv=2)
    # Trockengestell für Ziegel unter Schilfdach
    posts((1.52, 0.14, 1.90, 0.96), 0.34, M)
    lib.gable_roof(1.50, 0.12, 1.92, 0.98, 0.34, 0.13, M["straw"], axis="y", gable_mat=M["straw"])
    for r in range(3):
        lib.box(1.53, 0.16, 0.04 + r * 0.095, 1.89, 0.94, 0.052 + r * 0.095, M["wood_light"], bevel=0)
        for k in range(9):
            for q in range(2):
                if rng.random() < 0.88:
                    y = 0.21 + k * 0.083
                    x = 1.62 + q * 0.17
                    lib.box(x - 0.062, y - 0.026, 0.052 + r * 0.095, x + 0.062, y + 0.026, 0.085 + r * 0.095, M["brick_raw"], bevel=0.004)
    # frische Ziegel am Boden, Formkasten
    for r in range(2):
        for k in range(5):
            lib.box(1.36 + r * 0.14, 1.30 + k * 0.070 - 0.02, 0, 1.47 + r * 0.14, 1.345 + k * 0.070 - 0.02, 0.03, M["brick_raw"], bevel=0.004)
    # Hütte aus Flechtwerk
    house(0.14, 1.46, 0.62, 1.86, 0.30, "mud", M, axis="x", roof_h=0.19, roof_mat="straw")
    lib.door(0.38, 1.86, 0.13, 0.22, "+y")
    heap(1.14, 1.72, 0.11, 0.10, clay, rng, 16, 0.03)
    handcart(0.92, 1.92, M, "clay_bank", rng)
    grass_edge(Look(rng, M, "mud"), 0.02, 0.10, 0.10, 1.40, 60)


def quarry(material, block_mat, big):
    """Steinbruch: Bruchwand mit Absätzen, Keillöchern, Blöcken, Kran und Schutt."""
    def fn(rng, M):
        lib.ground_plane(0.0, 0.0, 2.0, 2.0, M["dirt"])
        rock, cut = M[material], M[block_mat]
        # gewachsener Fels als Rückwand
        n1 = wobble(7 if big else 12)

        def z(x, y):
            d = min(x, y) + 0.05 * n1(x * 2, y * 2)
            h = (0.84 if big else 0.72) * smooth(0.48, 0.12, d) * (0.80 + 0.20 * n1(x * 1.1 + 2, y * 1.1)) * smooth(2.0, 1.30, max(x, y))
            # nach hinten fällt der Fels steil ab, sonst stünde dort nur eine dünne Schale
            return crag(x, y, h * smooth(0.03, 0.17 + 0.03 * n1(x * 3, y * 3), min(x, y)), 5 if big else 9)
        heightfield(0.02, 0.02, 1.98, 1.98, 230, z, rock, "cliff")
        # abgebaute Stufen
        s = 0.205
        for i in range(6):
            for j in range(6):
                k = i + j
                h = [0.70, 0.62, 0.48, 0.34, 0.20, 0.10][k] if k < 6 else 0
                h *= (1.0 if big else 0.86)
                if h <= 0 or rng.random() < 0.07 * k:
                    continue
                h *= rng.uniform(0.86, 1.06)
                x, y = 0.24 + i * s, 0.24 + j * s
                lib.box(x + rng.uniform(0, 0.012), y + rng.uniform(0, 0.012), 0, x + s - 0.004, y + s - 0.004, h, cut if rng.random() < 0.55 else rock, bevel=0.012)
                if rng.random() < 0.4:   # Keillöcher
                    for q in range(4):
                        lib.box(x + 0.03 + q * 0.045, y + s - 0.030, h, x + 0.045 + q * 0.045, y + s - 0.022, h + 0.003, M["black"], bevel=0)
        # Blöcke auf Lagerhölzern
        for (x, y, w, d, h) in ([(1.56, 0.30, 0.17, 0.11, 0.17), (1.62, 0.66, 0.14, 0.10, 0.14), (1.58, 1.45, 0.16, 0.11, 0.15)] if big
                                else [(1.60, 0.28, 0.12, 0.09, 0.11), (1.66, 0.52, 0.10, 0.08, 0.10), (1.60, 0.74, 0.12, 0.08, 0.09), (1.58, 1.45, 0.14, 0.09, 0.11), (1.60, 1.46, 0.10, 0.075, 0.21)]):
            for q in (-0.6, 0.6):
                lib.box(x + w * q - 0.014, y - d - 0.03, 0, x + w * q + 0.014, y + d + 0.03, 0.028, M["wood_dark"], bevel=0)
            z0 = 0.028 if h < 0.2 else 0.11
            lib.box(x - w, y - d, z0, x + w, y + d, h + 0.028, cut, bevel=0.010)
        if big:
            top = crane(0.98, 1.34, 0.98, M, (-0.20, 0.30), tread=True)
            lib.box(top[0] - 0.10, top[1] - 0.075, 0.27, top[0] + 0.10, top[1] + 0.075, 0.41, cut, bevel=0.008)
            # halbfertige Säulentrommel und liegender Schaft
            limb((0.22, 1.72, 0.085), (0.62, 1.88, 0.085), 0.075, cut, 0.075)
            lib.cylinder(1.86, 1.12, 0, 0.09, 0.085, cut, seg=26)
            lib.cylinder(1.86, 1.12, 0.09, 0.17, 0.083, cut, seg=26)
        else:
            top = crane(0.92, 1.36, 0.80, M, (-0.12, 0.26))
            lib.box(top[0] - 0.075, top[1] - 0.06, 0.24, top[0] + 0.075, top[1] + 0.06, 0.34, cut, bevel=0.008)
            handcart(0.34, 1.80, M, material, rng)
        limb((top[0], top[1], 0.46), (top[0], top[1], 0.33), 0.006, M["straw"], 0.006)
        # Bude, Schutt, Werkzeug
        posts((1.64, 1.66, 1.92, 1.92), 0.32, M)
        lib.mesh("awning", [(1.60, 1.62, 0.36), (1.96, 1.62, 0.36), (1.96, 1.96, 0.29), (1.60, 1.96, 0.29)], [(0, 1, 2, 3)], M["canvas"], recalc=False)
        lib.box(1.68, 1.70, 0.12, 1.90, 1.82, 0.14, M["wood_light"], bevel=0)
        for q in range(3):
            limb((1.70 + q * 0.06, 1.72, 0.15), (1.72 + q * 0.06, 1.81, 0.15), 0.007, M["iron" if q % 2 else "wood"], 0.007)
        heap(1.36, 0.16, 0.12, 0.10, rock, rng, 22, 0.036)
        heap(0.14, 1.36, 0.10, 0.08, rock, rng, 16, 0.032)
        for _ in range(46):
            x, y = rng.uniform(0.3, 1.9), rng.uniform(0.3, 1.9)
            if x + y > 1.75:
                q = rng.uniform(0.007, 0.018)
                lib.blob(x, y, q * 0.3, q, rock, rz=q * 0.7, disp=0.5, subdiv=1, seed=_ % 9)
    return fn


def iron_mine(rng, M):
    lib.ground_plane(0.0, 0.0, 2.0, 2.0, M["dirt"])
    n1 = wobble(21)

    def z(x, y):
        d = math.hypot((x - 0.62) / 0.74, (y - 0.56) / 0.62) + 0.16 * n1(x * 1.4, y * 1.4)
        h = 0.74 * smooth(1.06, 0.0, d)
        # Vorplatz vor dem Stollen bleibt eben
        h *= smooth(0.03, 0.22, min(x, y))      # ringsum bis zum Boden schließen
        return crag(x, y, h * (smooth(1.10, 0.92, y) if 0.78 < x < 1.28 else smooth(1.30, 1.00, y)), 3)
    heightfield(0.02, 0.02, 1.60, 1.40, 200, z, M["rock_ore"], "hill")
    for (x, y, r) in [(0.18, 1.10, 0.09), (0.36, 1.22, 0.06), (1.34, 0.98, 0.07), (1.42, 0.16, 0.08)]:
        lib.blob(x, y, 0.02, r, M["rock_ore"], rz=r * 0.7, disp=0.8, subdiv=3, tex_scale=0.12, seed=int(x * 9))
    # Stollenmund: Türstöcke, dunkler Gang, Kappe
    lib.box(0.88, 0.62, 0, 1.18, 1.02, 0.36, M["wood_dark"], bevel=0)
    lib.box(0.905, 1.00, 0, 1.155, 1.028, 0.335, M["black"], bevel=0)
    for q in range(3):
        y = 1.04 + q * 0.07
        for x in (0.875, 1.185):
            limb((x, y, 0), (x + (0.012 if x < 1 else -0.012), y, 0.37), 0.022, M["wood"], 0.020)
        limb((0.83, y, 0.385), (1.23, y, 0.385), 0.024, M["wood"], 0.022)
    for k in range(6):
        limb((0.86 + k * 0.065, 1.02, 0.415), (0.86 + k * 0.065, 1.22, 0.412), 0.018, M["bark"], 0.018)
    # Bohlenbahn für den Karren
    for x in (0.965, 1.095):
        lib.box(x - 0.012, 1.03, 0, x + 0.012, 1.96, 0.014, M["wood_light"], bevel=0)
    for k in range(9):
        lib.box(0.92, 1.12 + k * 0.10, 0, 1.14, 1.145 + k * 0.10, 0.008, M["wood_dark"], bevel=0)
    # Rennofen mit Glut und Schlacke
    lib.cylinder(1.62, 0.46, 0, 0.40, 0.155, M["mud"], seg=22, r_top=0.090)
    lib.cylinder(1.62, 0.46, 0.39, 0.415, 0.075, M["black"], seg=18)
    lib.cylinder(1.62, 0.46, 0.10, 0.125, 0.160, M["iron"], seg=22, r_top=0.155)
    lib.box(1.56, 0.58, 0, 1.68, 0.635, 0.11, M["black"], bevel=0)
    lib.cone(1.62, 0.63, 0.0, 0.075, 0.045, M["fire"], seg=7)
    for k in range(9):
        lib.blob(1.50 + rng.uniform(0, 0.28), 0.72 + rng.uniform(0, 0.12), 0.01, rng.uniform(0.02, 0.04), M["charcoal"], disp=0.6, subdiv=1, seed=k)
    # Blasebalg
    lib.box(1.80, 0.40, 0.05, 1.96, 0.52, 0.10, M["wood"], bevel=0.01)
    lib.blob(1.88, 0.46, 0.12, 0.075, M["leather"], rz=0.04, disp=0.05, subdiv=2)
    limb((1.80, 0.46, 0.08), (1.73, 0.46, 0.06), 0.012, M["iron"], 0.008)
    # Schmelzhütte
    house(1.36, 1.20, 1.90, 1.52, 0.30, "wood", M, axis="x", roof_h=0.15, roof_mat="tiles_brown")
    lib.door(1.62, 1.52, 0.13, 0.22, "+y")
    heap(0.26, 1.60, 0.15, 0.13, M["rock_ore"], rng, 34, 0.036)
    heap(1.84, 0.94, 0.12, 0.11, M["charcoal"], rng, 26, 0.026)
    for k in range(4):
        basket(1.30 + 0.12 * k, 1.90, M, None, 0.9)
        lib.blob(1.30 + 0.12 * k, 1.90, 0.07, 0.048, M["rock_ore"], rz=0.03, disp=0.6, subdiv=2, seed=k)
    limb((1.26, 1.30, 0), (1.33, 1.24, 0.27), 0.007, M["wood_light"], 0.007)


# ------------------------------------------------------------------ Werkstätten
def yard(M):
    lib.ground_plane(0.0, 0.0, 2.0, 2.0, M["dirt"])


def pottery(rng, M):
    yard(M)
    L = Look(rng, M, "plaster_ochre")
    block(L, 0.10, 0.10, 0.98, 1.12, 1, "gy", rh=0.30, gaps=[("+y", 0.34, 0.68), ("+x", 0.1, 1.2)])
    lib.door(0.50, 1.12, 0.17, 0.32, "+y")
    # offene Werkhalle mit Trockenregalen
    leanto(1.0, 0.12, 1.28, 0.96, 0.46, 0.35, M, "+x", "tiles", 1)
    for r in range(3):
        z = 0.06 + r * 0.11
        lib.box(1.03, 0.16, z, 1.17, 0.92, z + 0.010, M["wood_light"], bevel=0)
        for k in range(10):
            pot(1.10, 0.20 + k * 0.074, z + 0.010, 0.058 + 0.018 * ((k + r) % 2), M["terracotta"] if (k + r) % 3 else M["brick_raw"], 0.44 + 0.08 * (k % 2), 10)
    # großer Kuppelofen: Lochtenne, Schürloch, Putz mit Rußspuren
    ox, oy = 1.64, 0.50
    lib.cylinder(ox, oy, 0, 0.17, 0.30, M["brick"], seg=32, r_top=0.29)
    lib.cylinder(ox, oy, 0.165, 0.185, 0.305, M["stone"], seg=32)
    lib.blob(ox, oy, 0.18, 0.27, M["mud"], rz=0.27, disp=0.035, subdiv=4)
    lib.cylinder(ox, oy, 0.42, 0.50, 0.065, M["brick"], seg=16, r_top=0.055)
    lib.cylinder(ox, oy, 0.498, 0.503, 0.040, M["black"], seg=14)
    lib.box(ox - 0.075, oy + 0.24, 0, ox + 0.075, oy + 0.36, 0.16, M["brick"], bevel=0.006)
    lib.box(ox - 0.045, oy + 0.355, 0.0, ox + 0.045, oy + 0.365, 0.11, M["black"], bevel=0)
    lib.cone(ox, oy + 0.375, 0.0, 0.07, 0.038, M["fire"], seg=7)
    lib.box(ox + 0.255, oy - 0.06, 0.20, ox + 0.268, oy + 0.06, 0.33, M["black"], bevel=0.0)
    # Brennholz, Tonvorrat, fertige Ware
    for r in range(3):
        for k in range(6 - r):
            limb((1.80, 0.95 + k * 0.05 + r * 0.025, 0.024 + r * 0.043), (1.97, 0.95 + k * 0.05 + r * 0.025, 0.024 + r * 0.043), 0.022, M["bark"], 0.020)
    trough(0.10, 1.26, 0.40, 1.46, M, 0.09, "clay_bank")
    for k in range(3):
        lib.blob(0.18 + k * 0.08, 1.36, 0.10, 0.045, M["clay_bank"], rz=0.035, disp=0.2, subdiv=2, seed=k)
    for k in range(7):
        pot(0.14 + (k % 4) * 0.085, 1.60 + (k // 4) * 0.095, 0, 0.115 + 0.02 * (k % 2), M["terracotta"], 0.44)
    for k in range(3):      # große Vorratsgefäße an der Wand
        pot(0.80 + k * 0.13, 1.20, 0, 0.17 - 0.02 * (k % 2), M["terracotta"], 0.40)
    chips(1.45, 1.30, 0.20, 22, M["terracotta"], rng, 0.010)
    ivy(L, (0.10, 0.10, 0.98, 1.12), "+y", 0.18, 0.05, 0.42)


def oil_press(rng, M):
    yard(M)
    L = Look(rng, M, "plaster")
    block(L, 0.10, 0.10, 0.92, 1.14, 1, "gy", rh=0.29, gaps=[("+y", 0.3, 0.7)])
    lib.door(0.50, 1.14, 0.17, 0.32, "+y")
    # Mühle (der Müller läuft im Spiel im Kreis um 1.45, 0.70)
    lib.cylinder(1.45, 0.70, 0, 0.008, 0.49, M["travertine"], seg=36)
    lib.cylinder(1.45, 0.70, 0, 0.13, 0.255, M["stone"], seg=32, r_top=0.265)
    lib.cylinder(1.45, 0.70, 0.12, 0.137, 0.225, M["olive_fruit"], seg=32)
    for k in range(40):
        a, q = rng.uniform(0, TAU), rng.uniform(0.14, 0.215)
        lib.blob(1.45 + math.cos(a) * q, 0.70 + math.sin(a) * q, 0.139, 0.011, M["olive_fruit"], disp=0, subdiv=1)
    lib.cylinder(1.45, 0.70, 0.12, 0.24, 0.080, M["stone_dark"], seg=22, r_top=0.070)
    limb((1.45, 0.70, 0.2), (1.45, 0.70, 0.45), 0.018, M["wood"], 0.016)
    for s in (-1, 1):       # zwei Läufersteine auf der Achse
        limb((1.45 + s * 0.095, 0.70 - s * 0.06, 0.225), (1.45 + s * 0.165, 0.70 - s * 0.105, 0.225), 0.092, M["stone_dark"], 0.080)
    limb((1.24, 0.834, 0.235), (1.66, 0.566, 0.235), 0.012, M["wood_light"], 0.012)
    # Hebelpresse: Baum, Ständer, Korbstapel, Gegengewicht
    for y in (1.36, 1.50):
        lib.box(0.12, y - 0.018, 0, 0.16, y + 0.018, 0.56, M["wood"], bevel=0.004)
    lib.box(0.10, 1.33, 0.50, 0.18, 1.53, 0.545, M["wood_dark"], bevel=0.004)
    limb((0.12, 1.43, 0.42), (1.16, 1.43, 0.33), 0.034, M["wood"], 0.026)
    lib.cylinder(0.36, 1.43, 0, 0.035, 0.145, M["stone"], seg=26)
    for k in range(6):
        lib.cylinder(0.36, 1.43, 0.035 + k * 0.045, 0.074 + k * 0.045, 0.092 - 0.003 * (k % 2), M["straw"], seg=22)
    lib.cylinder(0.36, 1.43, 0.305, 0.345, 0.085, M["wood_light"], seg=20)
    limb((1.12, 1.43, 0.33), (1.12, 1.43, 0.13), 0.006, M["straw"], 0.006)
    lib.box(1.04, 1.36, 0, 1.20, 1.50, 0.15, M["stone"], bevel=0.012)
    trough(0.52, 1.36, 0.66, 1.50, M, 0.055, "oil")
    # Krüge in Gestell, Olivenkörbe, Strohmatten
    lib.box(1.26, 1.22, 0.075, 1.94, 1.36, 0.09, M["wood"], bevel=0)
    for x in (1.28, 1.60, 1.92):
        lib.box(x - 0.012, 1.22, 0, x + 0.012, 1.36, 0.08, M["wood_dark"], bevel=0)
    for k in range(7):
        pot(1.31 + k * 0.095, 1.29, 0.0, 0.19, M["oiljar"], 0.30)
    for (x, y) in [(1.84, 0.16), (1.70, 0.12), (1.90, 0.30)]:
        basket(x, y, M, "olive_fruit", 1.25)
    for k in range(4):
        lib.cylinder(1.10, 0.18, k * 0.02, k * 0.02 + 0.016, 0.085, M["straw"], seg=20)
    plant(1.02, 1.12, M)


def winery(rng, M):
    yard(M)
    L = Look(rng, M, "plaster_red")
    block(L, 0.10, 0.10, 1.00, 1.12, 1, "gy", rh=0.30, gaps=[("+y", 0.3, 0.75)])
    lib.door(0.52, 1.12, 0.18, 0.33, "+y")
    # Dolienkeller unter der Weinlaube
    lib.ground_plane(1.10, 0.10, 1.96, 0.96, M["soil"], z=0.006)
    for r in range(3):
        for k in range(4):
            dolium(1.22 + k * 0.205, 0.24 + r * 0.25, M, 0.085, 0.15, not (r == 2 and k == 1))
    for x in (1.09, 1.94):
        for y in (0.10, 0.52, 0.95):
            limb((x, y, 0), (x, y, 0.56), 0.014, M["wood"], 0.012)
        limb((x, 0.05, 0.565), (x, 1.00, 0.565), 0.013, M["wood"], 0.013)
    for k in range(6):
        limb((1.04, 0.10 + k * 0.17, 0.58), (1.99, 0.10 + k * 0.17, 0.58), 0.009, M["wood_light"], 0.009)
    for k in range(9):      # lichte Ranken, die Gefäße bleiben sichtbar
        x = rng.choice([1.09, 1.94]) + rng.uniform(-0.05, 0.05) if k < 5 else rng.uniform(1.15, 1.9)
        y = rng.uniform(0.08, 0.30) if k >= 5 else 0.08 + k * 0.2
        lib.scatter_leaves(x, y, 0.60, 0.11, 0.11, 0.035, 0.026, M["leaf_foliage"], 0.8, 0.9, seed=k)
        if k % 2:
            for q in range(7):
                lib.blob(x + rng.uniform(-0.018, 0.018), y + rng.uniform(-0.018, 0.018), 0.55 - q * 0.010, 0.011, M["grape"], disp=0, subdiv=1)
    # Tretbecken mit Auslauf; darin stampfen die Winzer
    lib.cylinder(1.60, 1.50, 0, 0.045, 0.31, M["travertine"], seg=32)
    lib.cylinder(1.60, 1.50, 0.04, 0.185, 0.265, M["wood"], seg=30, r_top=0.275)
    for q in (0.07, 0.145):
        lib.cylinder(1.60, 1.50, q, q + 0.014, 0.276, M["iron"], seg=30, r_top=0.278)
    lib.cylinder(1.60, 1.50, 0.17, 0.188, 0.245, M["must"], seg=30)
    for k in range(70):
        a, q = rng.uniform(0, TAU), 0.235 * math.sqrt(rng.random())
        lib.blob(1.60 + math.cos(a) * q, 1.50 + math.sin(a) * q, 0.190, 0.012, M["must"], disp=0, subdiv=1)
    limb((1.35, 1.60, 0.075), (1.24, 1.65, 0.055), 0.016, M["wood_light"], 0.016)
    lib.cylinder(1.18, 1.68, 0, 0.055, 0.060, M["terracotta"], seg=18, r_top=0.075)
    lib.cylinder(1.18, 1.68, 0.045, 0.052, 0.062, M["must"], seg=18)
    # Traubenkörbe, Weinkrüge im Sand, Korkbank
    for (x, y) in [(1.90, 1.82), (1.78, 1.90), (1.93, 1.68)]:
        basket(x, y, M, "grape", 1.2)
    lib.box(0.10, 1.24, 0, 0.40, 1.44, 0.05, M["wood"], bevel=0.004)
    for k in range(8):
        pot(0.145 + (k % 4) * 0.072, 1.29 + (k // 4) * 0.095, 0.03, 0.19, M["winejar"], 0.24, 12)
    ivy(L, (0.10, 0.10, 1.00, 1.12), "+y", 0.20, 0.05, 0.46)
    ivy(L, (0.10, 0.10, 1.00, 1.12), "+x", 0.90, 0.10, 0.46)


def carpenter(rng, M):
    yard(M)
    L = Look(rng, M, "plaster")
    block(L, 0.10, 0.10, 1.00, 1.10, 1, "gy", rh=0.29, gaps=[("+y", 0.3, 0.7), ("+x", 0.1, 1.1)])
    lib.door(0.50, 1.10, 0.19, 0.33, "+y")
    # Werkhalle: Hobelbank, Werkzeugwand, Holzregal
    leanto(1.02, 0.12, 1.50, 1.06, 0.53, 0.42, M, "+x", "tiles", 1)
    lib.box(1.03, 0.20, 0.17, 1.045, 0.98, 0.42, M["wood_light"], bevel=0)
    for k in range(9):
        y = 0.25 + k * 0.085
        limb((1.055, y, 0.36), (1.055, y, 0.24 + 0.03 * (k % 3)), 0.008, M["wood" if k % 2 else "iron"], 0.006)
        lib.box(1.047, y - 0.022, 0.22 + 0.03 * (k % 3), 1.060, y + 0.022, 0.25 + 0.03 * (k % 3), M["iron"], bevel=0)
    lib.box(1.40, 0.24, 0.155, 1.92, 0.44, 0.185, M["wood_light"], bevel=0.004)
    for (x, y) in [(1.44, 0.27), (1.88, 0.27), (1.44, 0.41), (1.88, 0.41)]:
        lib.box(x - 0.016, y - 0.016, 0, x + 0.016, y + 0.016, 0.155, M["wood"], bevel=0)
    lib.box(1.62, 0.32, 0.185, 1.74, 0.36, 0.215, M["wood"], bevel=0.004)
    limb((1.78, 0.30, 0.192), (1.88, 0.38, 0.192), 0.008, M["iron"], 0.008)
    planks(1.22, 0.62, 0.70, 0.30, 9, M, rng)
    # fertige Möbel: Tisch, Kline, Truhe, Hocker
    def table(x, y, w, d, h, m="wood"):
        for (a, b) in [(-1, -1), (1, -1), (-1, 1), (1, 1)]:
            lib.box(x + a * (w - 0.02) - 0.011, y + b * (d - 0.02) - 0.011, 0, x + a * (w - 0.02) + 0.011, y + b * (d - 0.02) + 0.011, h, M[m], bevel=0)
        lib.box(x - w, y - d, h, x + w, y + d, h + 0.018, M[m], bevel=0.004)
    table(1.86, 1.36, 0.075, 0.10, 0.13)
    table(1.62, 1.28, 0.05, 0.05, 0.08, "wood_light")
    lib.box(1.78, 1.62, 0.05, 1.95, 1.95, 0.075, M["wood"], bevel=0.004)
    lib.box(1.79, 1.63, 0.075, 1.94, 1.94, 0.095, M["canvas_red"], bevel=0.010)
    lib.box(1.78, 1.60, 0.05, 1.95, 1.63, 0.16, M["wood"], bevel=0.004)
    for y in (1.63, 1.93):
        for x in (1.80, 1.93):
            lib.box(x - 0.01, y - 0.01, 0, x + 0.01, y + 0.01, 0.05, M["wood_dark"], bevel=0)
    # Bohlen an der Wand, Rad in Arbeit, Späne
    for k in range(7):
        limb((0.14 + k * 0.034, 1.22, 0), (0.14 + k * 0.034, 1.12, 0.42 + 0.04 * (k % 3)), 0.013, M["wood_light" if k % 2 else "wood"], 0.012)
    wheel(0.84, 1.19, 0.115, 0.105, M)
    logs(0.10, 0.36, 1.36, 3, 2, M, rng, 0.034)
    chips(0.98, 1.50, 0.22, 60, M["wood_light"], rng, 0.009)
    chips(1.48, 0.58, 0.18, 34, M["wood_light"], rng, 0.009)


def smithy(rng, M):
    yard(M)
    L = Look(rng, M, "stone", "tiles_dark")
    block(L, 0.10, 0.10, 1.10, 1.08, 1, "gx", rh=0.29, gaps=[("+y", 0.3, 0.75), ("+x", 0.1, 1.1)])
    lib.door(0.52, 1.08, 0.19, 0.33, "+y")
    # Esse mit gemauertem Rauchfang
    lib.box(0.82, 0.28, 0.45, 1.06, 0.52, 1.10, M["brick"], bevel=0.006)
    lib.box(0.79, 0.25, 1.05, 1.09, 0.55, 1.10, M["stone"], bevel=0.006)
    lib.box(0.84, 0.30, 1.10, 1.04, 0.50, 1.17, M["brick"], bevel=0.006)
    lib.box(0.88, 0.34, 1.168, 1.00, 0.46, 1.173, M["black"], bevel=0)
    # offene Schmiede
    leanto(1.10, 0.14, 1.52, 1.02, 0.53, 0.43, M, "+x", "tiles_dark", 1)
    lib.box(1.46, 0.40, 0, 1.84, 0.80, 0.20, M["brick"], bevel=0.008)
    lib.box(1.45, 0.39, 0.20, 1.85, 0.81, 0.225, M["stone_dark"], bevel=0.006)
    lib.box(1.54, 0.50, 0.222, 1.78, 0.72, 0.232, M["charcoal"], bevel=0)
    for k in range(16):
        lib.blob(1.66 + rng.uniform(-0.09, 0.09), 0.61 + rng.uniform(-0.08, 0.08), 0.235, 0.018, M["fire" if k % 2 else "charcoal"], disp=0.4, subdiv=1, seed=k)
    lib.cone(1.66, 0.61, 0.23, 0.31, 0.030, M["fire"], seg=7)
    lib.box(1.60, 0.12, 0.10, 1.82, 0.28, 0.135, M["wood"], bevel=0.008)
    lib.blob(1.71, 0.20, 0.16, 0.10, M["leather"], ry=0.07, rz=0.05, disp=0.04, subdiv=3)
    limb((1.71, 0.28, 0.15), (1.68, 0.40, 0.21), 0.014, M["iron"], 0.009)
    # Amboss, Löschtrog, Zangen, Kohle, Barren
    lib.cylinder(1.62, 1.00, 0, 0.11, 0.075, M["bark"], seg=16)
    lib.box(1.57, 0.975, 0.11, 1.68, 1.025, 0.150, M["iron"], bevel=0.006)
    limb((1.68, 1.00, 0.140), (1.75, 1.00, 0.145), 0.020, M["iron"], 0.004)
    trough(1.18, 0.74, 1.42, 0.90, M, 0.12)
    heap(1.86, 1.22, 0.10, 0.10, M["charcoal"], rng, 26, 0.024)
    for r in range(3):
        for k in range(4 - r):
            lib.box(1.16 + k * 0.055 + r * 0.027, 1.12, r * 0.026, 1.20 + k * 0.055 + r * 0.027, 1.26, 0.022 + r * 0.026, M["iron"], bevel=0.003)
    # Waffengestell: Schwerter, Speere, Schilde
    lib.box(0.10, 1.40, 0.24, 0.78, 1.425, 0.265, M["wood"], bevel=0)
    for x in (0.12, 0.44, 0.76):
        limb((x, 1.38, 0), (x, 1.42, 0.30), 0.012, M["wood_dark"], 0.012)
    for k in range(6):
        x = 0.17 + k * 0.045
        limb((x, 1.47, 0.0), (x, 1.41, 0.40), 0.0055, M["wood_light"], 0.005)
        limb((x, 1.41, 0.40), (x, 1.40, 0.47), 0.013, M["iron"], 0.001)
    for k in range(3):
        x = 0.52 + k * 0.095
        limb((x, 1.452, 0.13), (x, 1.468, 0.135), 0.062, M["canvas_red"], 0.056)
        limb((x, 1.468, 0.135), (x, 1.482, 0.137), 0.018, M["bronze"], 0.010)
    chips(1.45, 1.05, 0.15, 14, M["iron"], rng, 0.008)


CATALOG = {
    "lumber_camp": (lumber_camp, 2), "clay_pit": (clay_pit, 2), "iron_mine": (iron_mine, 2),
    "stone_quarry": (quarry("rock", "stone_cut", False), 2), "marble_quarry": (quarry("rock_marble", "marble_cut", True), 2),
    "pottery": (pottery, 2), "oil_press": (oil_press, 2), "winery": (winery, 2), "carpenter": (carpenter, 2), "smithy": (smithy, 2),
}
