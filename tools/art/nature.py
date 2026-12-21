"""Bäume, Felsen und Ruinen."""
import math
import random
import zlib
import lib


def _trunk(x, y, h, r, M, lean=(0.0, 0.0), segs=3):
    px, py, pz = x, y, 0.0
    for i in range(segs):
        nx = x + lean[0] * (i + 1) / segs
        ny = y + lean[1] * (i + 1) / segs
        nz = h * (i + 1) / segs
        rr = r * (1.0 - 0.25 * i / segs)
        # Segment als schräger Zylinder: wir nähern mit Box-Folge
        lib.cylinder((px + nx) / 2, (py + ny) / 2, pz, nz + 0.02, rr, M["bark"], seg=8, r_top=rr * 0.85)
        px, py, pz = nx, ny, nz
    return px, py, pz


def canopy(rng, cx, cy, cz, w, h, M, count=10, mats=("foliage", "foliage_dark"), blob_r=(0.12, 0.2)):
    """Baumkrone aus vielen kleinen, verformten Blättermassen."""
    lib.blob(cx, cy, cz, w * 0.8, M[mats[-1]], rz=h * 0.8, disp=0.35, tex_scale=0.2)
    for i in range(count):
        a = rng.uniform(0, math.tau)
        d = rng.uniform(0.3, 1.0) * w * 0.8
        z = cz + rng.uniform(-0.5, 0.8) * h
        r = rng.uniform(*blob_r)
        lib.blob(cx + math.cos(a) * d, cy + math.sin(a) * d, z, r, M[mats[i % len(mats)]], rz=r * 0.85,
                 disp=0.45, subdiv=2, tex_scale=0.12)


def umbrella_pine(rng, M):
    x, y = 0.5 + rng.uniform(-0.08, 0.08), 0.5 + rng.uniform(-0.08, 0.08)
    h = rng.uniform(1.05, 1.35)
    lean = (rng.uniform(-0.12, 0.12), rng.uniform(-0.12, 0.12))
    tx, ty, tz = _trunk(x, y, h, 0.045, M, lean)
    w = rng.uniform(0.42, 0.52)
    lib.blob(tx, ty, tz + 0.04, w * 0.85, M["foliage_dark"], rz=0.1, disp=0.3, tex_scale=0.2)
    for i in range(12):
        a = rng.uniform(0, math.tau)
        d = rng.uniform(0.1, 1.0) * w * 0.85
        r = rng.uniform(0.11, 0.17)
        lib.blob(tx + math.cos(a) * d, ty + math.sin(a) * d, tz + rng.uniform(0.02, 0.12), r,
                 M["foliage"] if i % 3 else M["foliage_dark"], rz=r * 0.55, disp=0.45, subdiv=2, tex_scale=0.12)


def cypress(rng, M):
    x, y = 0.5 + rng.uniform(-0.1, 0.1), 0.5 + rng.uniform(-0.1, 0.1)
    h = rng.uniform(1.2, 1.6)
    lib.cylinder(x, y, 0, 0.15, 0.04, M["bark"], seg=6)
    lib.blob(x, y, h * 0.5 + 0.08, 0.16, M["foliage_dark"], rz=h * 0.5, disp=0.35, tex_scale=0.1)


def cypress_pair(rng, M):
    for (dx, dy) in [(-0.18, 0.12), (0.16, -0.14)]:
        x, y = 0.5 + dx, 0.5 + dy
        h = rng.uniform(1.0, 1.45)
        lib.cylinder(x, y, 0, 0.12, 0.035, M["bark"], seg=6)
        lib.blob(x, y, h * 0.5 + 0.06, 0.13, M["foliage_dark"], rz=h * 0.5, disp=0.35, tex_scale=0.1)


def oak(rng, M):
    x, y = 0.5 + rng.uniform(-0.06, 0.06), 0.5 + rng.uniform(-0.06, 0.06)
    h = rng.uniform(0.25, 0.35)
    lib.cylinder(x, y, 0, h + 0.25, 0.07, M["bark"], seg=8, r_top=0.05)
    cz = h + 0.42
    canopy(rng, x, y, cz, 0.4, 0.3, M, count=12)


def olive_tree(rng, M):
    x, y = 0.5 + rng.uniform(-0.06, 0.06), 0.5 + rng.uniform(-0.06, 0.06)
    lean = (rng.uniform(-0.1, 0.1), rng.uniform(-0.1, 0.1))
    tx, ty, tz = _trunk(x, y, 0.35, 0.06, M, lean, segs=2)
    canopy(rng, tx, ty, tz + 0.12, 0.3, 0.14, M, count=9, mats=("foliage_olive",), blob_r=(0.09, 0.14))


def palm(rng, M):
    x, y = 0.5 + rng.uniform(-0.08, 0.08), 0.5 + rng.uniform(-0.08, 0.08)
    h = rng.uniform(1.1, 1.5)
    bend = (rng.uniform(-0.25, 0.25), rng.uniform(-0.25, 0.25))
    segs = 6
    px, py, pz = x, y, 0.0
    for i in range(segs):
        t = (i + 1) / segs
        nx = x + bend[0] * t * t
        ny = y + bend[1] * t * t
        nz = h * t
        lib.cylinder((px + nx) / 2, (py + ny) / 2, pz, nz + 0.03, 0.045 - 0.01 * t, M["bark"], seg=7)
        px, py, pz = nx, ny, nz
    # Wedel: flache, hängende Blätter
    leaf = M["foliage"]
    for i in range(9):
        a = i / 9 * math.tau + rng.uniform(-0.2, 0.2)
        length = rng.uniform(0.45, 0.6)
        verts = []
        faces = []
        steps = 5
        for s in range(steps + 1):
            t = s / steps
            r = length * t
            droop = -0.35 * t * t + 0.12 * t
            w = 0.09 * math.sin(math.pi * min(t * 1.2, 1.0))
            cx = px + math.cos(a) * r
            cy = py + math.sin(a) * r
            nx_, ny_ = -math.sin(a) * w, math.cos(a) * w
            verts.append((cx + nx_, cy + ny_, pz + droop - abs(w) * 0.3))
            verts.append((cx - nx_, cy - ny_, pz + droop - abs(w) * 0.3))
            verts.append((cx, cy, pz + droop + 0.02))
        for s in range(steps):
            b = s * 3
            faces.append((b, b + 3, b + 5, b + 2))
            faces.append((b + 2, b + 5, b + 4, b + 1))
        lib.mesh("leaf", verts, faces, leaf, smooth=True, recalc=False)
    lib.blob(px, py, pz - 0.03, 0.07, M["bark"], disp=0.2)


def bush(rng, M):
    for i in range(rng.randint(2, 3)):
        lib.blob(0.5 + rng.uniform(-0.2, 0.2), 0.5 + rng.uniform(-0.2, 0.2), 0.1, rng.uniform(0.14, 0.22), M["foliage"],
                 rz=0.14, disp=0.6, tex_scale=0.15)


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
