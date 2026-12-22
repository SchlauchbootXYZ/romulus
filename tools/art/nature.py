"""Bäume, Felsen und Ruinen."""
import math
import random
import zlib
import lib
import numpy as np
from buildings import limb


def tufts(rng, x, y, r, M, n=60, h=0.07):
    """Gras um den Stammfuß."""
    lib.stalks(x - r, y - r, x + r, y + r, n, h, M["leaf_grass"], rng, width=0.012)


def branches(rng, x, y, z0, z1, r, reach, M, count=5):
    for i in range(count):
        a = i / count * math.tau + rng.uniform(-0.4, 0.4)
        limb((x, y, z0 + rng.uniform(-0.04, 0.06)), (x + math.cos(a) * reach, y + math.sin(a) * reach, z1 + rng.uniform(-0.05, 0.05)),
             r, M["bark"], r * 0.45)


def canopy(rng, cx, cy, cz, w, h, M, count=10, mats=("foliage", "foliage_dark"), blob_r=(0.12, 0.2)):
    """Baumkrone aus Laubbüscheln, zwischen denen Lücken und Äste sichtbar bleiben."""
    lib.blob(cx, cy, cz, w * 0.6, M[mats[-1]], rz=h * 0.6, disp=0.3, subdiv=2)
    for i in range(count):
        a = i * 2.4 + rng.uniform(-0.3, 0.3)
        d = math.sqrt((i + 0.6) / count) * w * 0.82
        z = cz + (1 - (d / w) ** 2) * h * rng.uniform(0.35, 0.95) - h * 0.25
        r = rng.uniform(*blob_r)
        lib.blob(cx + math.cos(a) * d, cy + math.sin(a) * d, z, r, M[mats[i % len(mats)]], rz=r * rng.uniform(0.68, 0.85),
                 disp=0.3, subdiv=2, seed=i)


def umbrella_pine(rng, M, x=None, y=None, s=1.0):
    x = 0.5 + rng.uniform(-0.08, 0.08) if x is None else x
    y = 0.5 + rng.uniform(-0.08, 0.08) if y is None else y
    h = rng.uniform(1.05, 1.35) * s
    lean = (rng.uniform(-0.12, 0.12) * s, rng.uniform(-0.12, 0.12) * s)
    limb((x, y, 0), (x + lean[0] * 0.4, y + lean[1] * 0.4, h * 0.55), 0.052 * s, M["bark"], 0.042 * s)
    limb((x + lean[0] * 0.4, y + lean[1] * 0.4, h * 0.54), (x + lean[0], y + lean[1], h), 0.042 * s, M["bark"], 0.028 * s)
    tx, ty = x + lean[0], y + lean[1]
    w = rng.uniform(0.44, 0.54) * s
    branches(rng, tx, ty, h * 0.86, h + 0.02, 0.022 * s, w * 0.62, M, 7)
    lib.blob(tx, ty, h + 0.06 * s, w * 0.62, M["foliage_dark"], rz=0.075 * s, disp=0.2, subdiv=2)
    for i in range(15):
        a = i * 2.4 + rng.uniform(-0.3, 0.3)
        d = math.sqrt((i + 0.4) / 15) * w * 0.86
        r = rng.uniform(0.10, 0.15) * s
        lib.blob(tx + math.cos(a) * d, ty + math.sin(a) * d, h + (0.13 - 0.10 * (d / w) ** 2) * s + rng.uniform(-0.01, 0.02), r,
                 M["foliage"] if i % 3 == 0 else M["foliage_dark"], rz=r * 0.5, disp=0.3, subdiv=2, seed=i)
    tufts(rng, x, y, 0.13 * s, M)


def cypress(rng, M, x=None, y=None, h=None, r=0.13):
    x = 0.5 + rng.uniform(-0.1, 0.1) if x is None else x
    y = 0.5 + rng.uniform(-0.1, 0.1) if y is None else y
    h = rng.uniform(1.2, 1.6) if h is None else h
    lib.cylinder(x, y, 0, 0.15, 0.035, M["bark"], seg=8)
    # schlanke Flamme aus gestapelten, nach oben schmaler werdenden Büscheln
    n = max(5, int(h * 7))
    for i in range(n):
        t = (i + 0.5) / n
        rr = r * (math.sin(math.pi * min(1.0, 0.22 + t * 0.80)) ** 0.8) * rng.uniform(0.9, 1.08)
        lib.blob(x + rng.uniform(-0.012, 0.012), y + rng.uniform(-0.012, 0.012), 0.08 + t * h, max(rr, 0.02), M["foliage_dark"],
                 rz=h / n * 1.25, disp=0.2, subdiv=2, seed=i)
    tufts(rng, x, y, 0.1, M, 40)


def cypress_pair(rng, M):
    for (dx, dy) in [(-0.18, 0.12), (0.16, -0.14)]:
        cypress(rng, M, 0.5 + dx, 0.5 + dy, rng.uniform(1.0, 1.4), 0.11)


def oak(rng, M, x=None, y=None, s=1.0, mats=None):
    x = 0.5 + rng.uniform(-0.06, 0.06) if x is None else x
    y = 0.5 + rng.uniform(-0.06, 0.06) if y is None else y
    mats = rng.choice([("foliage", "foliage_light", "foliage"), ("foliage", "foliage", "foliage_dark")]) if mats is None else mats
    h = rng.uniform(0.28, 0.38) * s
    limb((x, y, 0), (x, y, 0.08 * s), 0.10 * s, M["bark"], 0.07 * s)
    limb((x, y, 0.05 * s), (x + rng.uniform(-0.03, 0.03), y + rng.uniform(-0.03, 0.03), h + 0.2 * s), 0.07 * s, M["bark"], 0.045 * s)
    branches(rng, x, y, h, h + 0.32 * s, 0.032 * s, 0.24 * s, M, 6)
    canopy(rng, x, y, h + 0.40 * s, 0.42 * s, 0.34 * s, M, count=17, mats=mats, blob_r=(0.11 * s, 0.17 * s))
    tufts(rng, x, y, 0.16 * s, M)


def olive_tree(rng, M, x=None, y=None, s=1.0):
    x = 0.5 + rng.uniform(-0.06, 0.06) if x is None else x
    y = 0.5 + rng.uniform(-0.06, 0.06) if y is None else y
    # knorriger, gegabelter Stamm
    a = rng.uniform(0, 6.28)
    kx, ky = x + math.cos(a) * 0.05 * s, y + math.sin(a) * 0.05 * s
    limb((x, y, 0), (kx, ky, 0.17 * s), 0.065 * s, M["bark"], 0.05 * s)
    for side in (-1, 1):
        ex, ey = kx + math.cos(a + side) * 0.13 * s, ky + math.sin(a + side) * 0.13 * s
        limb((kx, ky, 0.15 * s), (ex, ey, 0.38 * s), 0.04 * s, M["bark"], 0.022 * s)
        canopy(rng, ex, ey, 0.46 * s, 0.22 * s, 0.17 * s, M, count=7, mats=("foliage_olive",), blob_r=(0.08 * s, 0.12 * s))
    tufts(rng, x, y, 0.13 * s, M, 40)


def blossom_tree(rng, M, x=0.5, y=0.5, s=1.0, petal="petal_pink"):
    """Mandelbaum in Blüte."""
    limb((x, y, 0), (x + 0.02, y, 0.34 * s), 0.05 * s, M["bark"], 0.035 * s)
    branches(rng, x, y, 0.3 * s, 0.55 * s, 0.025 * s, 0.22 * s, M, 6)
    for i in range(13):
        a = i * 2.4
        d = math.sqrt((i + 0.5) / 13) * 0.32 * s
        r = rng.uniform(0.10, 0.14) * s
        z = (0.72 - 0.9 * d * d / s) * s + rng.uniform(-0.06, 0.06)
        cx, cy = x + math.cos(a) * d, y + math.sin(a) * d
        lib.blob(cx, cy, z, r * 0.8, M["foliage_light"], rz=r * 0.6, disp=0.2, subdiv=2, seed=i)
        lib.scatter_leaves(cx, cy, z, r, r, r * 0.8, 0.022, M[petal], 0.9, 0.55, seed=i * 17)
    tufts(rng, x, y, 0.14 * s, M)


def palm(rng, M, x=None, y=None, s=1.0):
    x = 0.5 + rng.uniform(-0.08, 0.08) if x is None else x
    y = 0.5 + rng.uniform(-0.08, 0.08) if y is None else y
    h = rng.uniform(1.0, 1.4) * s
    bend = (rng.uniform(-0.22, 0.22) * s, rng.uniform(-0.22, 0.22) * s)
    segs = 16
    px, py, pz = x, y, 0.0
    for i in range(segs):  # schuppiger Stamm
        t = (i + 1) / segs
        nx, ny, nz = x + bend[0] * t * t, y + bend[1] * t * t, h * t
        r = (0.050 - 0.016 * t) * s
        limb((px, py, pz), (nx, ny, nz + 0.012), r * 0.84, M["bark"], r * 1.12)
        px, py, pz = nx, ny, nz
    c, d, n, sz, tone = [], [], [], [], []
    count = 19
    for i in range(count):
        a = i * 2.4 + rng.uniform(-0.15, 0.15)
        el = 1.15 - 1.5 * i / count
        length = rng.uniform(0.46, 0.58) * s
        cx, cy, cz = px, py, pz
        dirx, diry = math.cos(a), math.sin(a)
        steps = 15
        prev = (cx, cy, cz)
        for k in range(steps):
            t = (k + 1) / steps
            ang = el - 1.55 * t * t
            cx += dirx * math.cos(ang) * length / steps
            cy += diry * math.cos(ang) * length / steps
            cz += math.sin(ang) * length / steps
            if k % 5 == 4:
                limb(prev, (cx, cy, cz), 0.007 * s, M["leaf_palm"], 0.004 * s)
                prev = (cx, cy, cz)
            w = 0.16 * s * math.sin(math.pi * min(1.0, 0.12 + t * 0.86)) ** 0.7
            for side in (-1, 1):  # Fiederblätter
                sx, sy = -diry * side, dirx * side
                v = (sx * 0.85 + dirx * 0.55, sy * 0.85 + diry * 0.55, -0.35 + 0.2 * math.sin(ang))
                q = math.sqrt(sum(e * e for e in v))
                c.append((cx, cy, cz))
                d.append(tuple(e / q for e in v))
                n.append((0.0, 0.0, 1.0))
                sz.append(w)
                tone.append(min(1.0, max(0.0, 0.62 - 0.35 * i / count + rng.uniform(-0.15, 0.2))))
    lib.quad_mesh(lib.leaf_quads(np.array(c), np.array(d), np.array(n), np.array(sz), 0.17), np.array(tone), M["leaf_palm"], "fronds")
    for i in range(3):  # Dattelbüschel
        a = i * 2.1 + 0.5
        lib.blob(px + math.cos(a) * 0.05 * s, py + math.sin(a) * 0.05 * s, pz - 0.05 * s, 0.028 * s, M["terracotta"], rz=0.05 * s, disp=0.5, subdiv=2)
    tufts(rng, x, y, 0.12 * s, M, 40)


def bush(rng, M, x=0.5, y=0.5, s=1.0, petal=None):
    for i in range(rng.randint(3, 4)):
        r = rng.uniform(0.11, 0.17) * s
        bx, by = x + rng.uniform(-0.18, 0.18) * s, y + rng.uniform(-0.18, 0.18) * s
        lib.blob(bx, by, r * 0.62, r, M["foliage"], rz=r * 0.8, disp=0.3, subdiv=2, seed=i)
        if petal:
            lib.scatter_leaves(bx, by, r * 0.68, r, r, r * 0.8, 0.020, M[petal], 0.9, 0.16, seed=i * 13)


def rocks(rng, M, kind):
    mat = {"rock": M["rock"], "ore": M["rock_ore"], "marble": M["rock_marble"]}[kind]
    # Großer Hauptfels und kleinere Brocken, die das Feld weitgehend ausfüllen
    lib.blob(0.5 + rng.uniform(-0.06, 0.06), 0.5 + rng.uniform(-0.06, 0.06), 0.12, rng.uniform(0.34, 0.42), mat,
             rz=rng.uniform(0.32, 0.5), disp=0.8, subdiv=3, tex_scale=0.25)
    for i in range(rng.randint(3, 5)):
        a = rng.uniform(0, math.tau)
        d = rng.uniform(0.25, 0.36)
        r = rng.uniform(0.1, 0.18)
        lib.blob(0.5 + math.cos(a) * d, 0.5 + math.sin(a) * d, r * 0.3, r, mat, rz=r * rng.uniform(0.6, 1.0),
                 disp=0.8, subdiv=2, tex_scale=0.25)
    if kind == "ore":
        for i in range(4):
            lib.blob(0.5 + rng.uniform(-0.35, 0.35), 0.5 + rng.uniform(-0.35, 0.35), 0.02, 0.05, M["rock_ore"], disp=0.5, subdiv=1)


def ruin(rng, M):
    lib.ground_plane(0.05, 0.05, 0.95, 0.95, M["soil_dark"])
    for i in range(6):
        x = 0.5 + rng.uniform(-0.3, 0.3)
        y = 0.5 + rng.uniform(-0.3, 0.3)
        s = rng.uniform(0.06, 0.14)
        lib.box(x - s, y - s * 0.7, 0, x + s, y + s * 0.7, s * rng.uniform(0.6, 1.2), M["stone"] if i % 2 else M["stone_dark"])
    for i in range(3):
        x = 0.5 + rng.uniform(-0.3, 0.3)
        y = 0.5 + rng.uniform(-0.3, 0.3)
        lib.box(x - 0.2, y - 0.025, 0.02, x + 0.2, y + 0.025, 0.07, M["wood_dark"])
    # Mauerreste
    lib.box(0.12, 0.12, 0, 0.22, 0.6, 0.35, M["stone"])
    lib.box(0.12, 0.12, 0, 0.55, 0.2, 0.22, M["stone"])


TREES = {
    "mixed": [oak, oak, umbrella_pine, cypress, oak, umbrella_pine],
    "pine": [umbrella_pine, umbrella_pine, cypress, cypress_pair, umbrella_pine, olive_tree],
    "palm": [palm, palm, palm, olive_tree, palm, bush],
}


# ------------------------------------------------------------------ Kleinkram am Wegrand
def prop(kind, rng, M):
    """Streuobjekte ohne Spielwirkung, die harte Kanten zwischen Straße, Haus und Wiese auflockern."""
    g = M["leaf_grass"]
    if kind == "tuft":
        for i in range(3):
            x, y = rng.uniform(-0.12, 0.12), rng.uniform(-0.12, 0.12)
            lib.stalks(x - 0.05, y - 0.05, x + 0.05, y + 0.05, 45, rng.uniform(0.06, 0.12), g, rng, width=0.012)
    elif kind == "flowers":
        lib.flowers(-0.13, -0.10, 0.13, 0.10, 16, 0.08, rng, [["red", "white"], ["yellow", "violet"]][lib.VARIANT % 2], 0.020)
    elif kind == "bush":
        for i in range(3):
            r = rng.uniform(0.06, 0.11)
            lib.blob(rng.uniform(-0.09, 0.09), rng.uniform(-0.09, 0.09), r * 0.6, r, M[["foliage", "foliage_dark", "foliage_light"][lib.VARIANT % 3]], rz=r * 0.8, disp=0.3, subdiv=2, seed=i)
        lib.stalks(-0.13, -0.13, 0.13, 0.13, 50, 0.07, g, rng, width=0.012)
    elif kind == "stones":
        for i in range(5):
            r = rng.uniform(0.02, 0.055)
            lib.blob(rng.uniform(-0.13, 0.13), rng.uniform(-0.12, 0.12), r * 0.3, r, M["rock"], rz=r * 0.7, disp=0.5, subdiv=2, seed=i)
        lib.stalks(-0.12, -0.12, 0.12, 0.12, 40, 0.06, g, rng, width=0.011)
    elif kind == "barrels":
        for (x, y) in [(-0.05, -0.04), (0.07, 0.02)]:
            lib.cylinder(x, y, 0, 0.14, 0.052, M["wood"], seg=16)
            for z in (0.03, 0.10):
                lib.cylinder(x, y, z, z + 0.012, 0.054, M["iron"], seg=16)
            lib.cylinder(x, y, 0.135, 0.142, 0.045, M["wood_light"], seg=16)
    elif kind == "amphorae":
        from houses import amphora
        for (x, y) in [(-0.08, -0.03), (0.02, 0.03), (0.09, -0.04)]:
            amphora(x, y, M, rng.uniform(0.85, 1.05))
    elif kind == "woodpile":
        for k, (y, z) in enumerate([(-0.07, 0.025), (0, 0.025), (0.07, 0.025), (-0.035, 0.075), (0.035, 0.075), (0, 0.125)]):
            limb((-0.12, y, z), (0.12, y + 0.004, z), 0.027, M["bark"], 0.027)
            limb((0.119, y, z), (0.122, y, z), 0.023, M["wood_light"], 0.023)
    elif kind == "crates":
        from houses import crate, sack
        crate(-0.05, 0.0, M, 0.055)
        crate(0.08, 0.04, M, 0.04)
        sack(0.04, -0.09, M)


PROPS = {"tuft": 3, "flowers": 2, "bush": 3, "stones": 2, "barrels": 1, "amphorae": 1, "woodpile": 1, "crates": 1}


def render_all(out_dir, manifest, only=None):
    lib.set_resolution(4)
    lib.set_variant(0)
    M = lib.M()
    for style, funcs in TREES.items():
        for i, fn in enumerate(funcs):
            key = "tree_%s_%d" % (style, i + 1)
            if only and not key.startswith(only):
                continue
            lib.clear()
            fn(random.Random(zlib.crc32(key.encode())), M)
            anchor, size = lib.render(out_dir + key + ".png", (1, 1))
            manifest.add(key, key + ".png", anchor, size, [1, 1])
    for kind in ["rock", "ore", "marble"]:
        for i in range(4):
            key = "rock_%s_%d" % (kind, i + 1)
            if only and not key.startswith(only):
                continue
            lib.clear()
            rocks(random.Random(100 + i * 7 + len(kind)), M, kind)
            anchor, size = lib.render(out_dir + key + ".png", (1, 1))
            manifest.add(key, key + ".png", anchor, size, [1, 1])
    for i in range(2):
        key = "ruin_%d" % (i + 1)
        if only and not key.startswith(only):
            continue
        lib.clear()
        ruin(random.Random(300 + i), M)
        anchor, size = lib.render(out_dir + key + ".png", (1, 1))
        manifest.add(key, key + ".png", anchor, size, [1, 1])
    lib.set_resolution(3)
    for kind, count in PROPS.items():
        for i in range(count):
            key = "prop_%s_%d" % (kind, i)
            if only and not key.startswith(only):
                continue
            lib.clear()
            lib.set_variant(i)
            prop(kind, random.Random(len(kind) * 13 + i), M)
            anchor, size = lib.render(out_dir + key + ".webp", (0, 0), margin=2, catcher_pad=0.5)
            manifest.add(key, key + ".webp", anchor, size, [0, 0])
    lib.set_variant(0)
