"""Walker-Figuren mit Laufanimation (8 Frames, Richtungen SE = +x und NE = -y).
SW und NW entstehen im Spiel durch horizontales Spiegeln."""
import math
import os
import random
import lib
import materials as mt
from PIL import Image

FRAMES = 8


def limb(px, py, pz, length, r, angle, facing, material, r_end=None):
    """Zylinder von einem Gelenk nach unten, um 'angle' (Grad) nach vorne geschwenkt."""
    a = math.radians(angle)
    fx, fy = facing
    dx = fx * math.sin(a) * length
    dy = fy * math.sin(a) * length
    dz = -math.cos(a) * length
    ex, ey, ez = px + dx, py + dy, pz + dz
    seg = 6
    r_end = r if r_end is None else r_end
    # orthonormale Basis um die Achse
    ax = (dx / length, dy / length, dz / length)
    up = (0, 0, 1) if abs(ax[2]) < 0.9 else (1, 0, 0)
    u = (ax[1] * up[2] - ax[2] * up[1], ax[2] * up[0] - ax[0] * up[2], ax[0] * up[1] - ax[1] * up[0])
    ul = math.sqrt(sum(c * c for c in u))
    u = tuple(c / ul for c in u)
    w = (ax[1] * u[2] - ax[2] * u[1], ax[2] * u[0] - ax[0] * u[2], ax[0] * u[1] - ax[1] * u[0])
    verts = []
    for (cx, cy, cz, rr) in [(px, py, pz, r), (ex, ey, ez, r_end)]:
        for i in range(seg):
            t = 2 * math.pi * i / seg
            verts.append((cx + (u[0] * math.cos(t) + w[0] * math.sin(t)) * rr,
                          cy + (u[1] * math.cos(t) + w[1] * math.sin(t)) * rr,
                          cz + (u[2] * math.cos(t) + w[2] * math.sin(t)) * rr))
    faces = [(i, (i + 1) % seg, seg + (i + 1) % seg, seg + i) for i in range(seg)]
    faces.append(tuple(range(seg - 1, -1, -1)))
    faces.append(tuple(range(seg, 2 * seg)))
    lib.mesh("limb", verts, faces, material, smooth=True)
    return ex, ey, ez


def person(M, phase, cloth, x=0.0, y=0.0, facing=(1, 0), skirt=False, toga=None, s=1.0, arms_forward=False,
           carry_head=None, hair="hair", legs_mat="skin"):
    fx, fy = facing
    sx, sy = -fy, fx  # Seitenvektor
    swing = math.sin(phase * 2 * math.pi) * 28
    bob = abs(math.cos(phase * 2 * math.pi)) * 0.012 * s
    hip = 0.27 * s + bob
    # Beine
    for side, sgn in [(-1, 1), (1, -1)]:
        limb(x + sx * 0.03 * s * side, y + sy * 0.03 * s * side, hip, 0.27 * s, 0.022 * s, swing * sgn, facing, M[legs_mat],
             r_end=0.018 * s)
    # Körper
    if skirt:
        lib.cylinder(x, y, 0.09 * s + bob, 0.47 * s + bob, 0.085 * s, cloth, seg=10, r_top=0.055 * s)
    else:
        lib.cylinder(x, y, 0.17 * s + bob, 0.47 * s + bob, 0.075 * s, cloth, seg=10, r_top=0.058 * s)
    if toga is not None:
        # Schärpe der Toga über die Schulter
        lib.box(x - 0.06 * s, y - 0.065 * s, 0.2 * s + bob, x + 0.06 * s, y + 0.065 * s, 0.46 * s + bob, toga, bevel=0.01)
    # Arme
    for side, sgn in [(-1, -1), (1, 1)]:
        ang = 70 if arms_forward else swing * sgn * 0.8
        limb(x + sx * 0.075 * s * side, y + sy * 0.075 * s * side, 0.45 * s + bob, 0.2 * s, 0.02 * s, ang, facing, cloth,
             r_end=0.016 * s)
    # Kopf
    lib.sphere(x, y, 0.53 * s + bob, 0.05 * s, M["skin"], seg=10, rings=7)
    lib.sphere(x - fx * 0.01 * s, y - fy * 0.01 * s, 0.555 * s + bob, 0.047 * s, M[hair], rz=0.032 * s, seg=10, rings=6)
    if carry_head == "amphora":
        lib.blob(x, y, 0.64 * s + bob, 0.045 * s, M["terracotta"], rz=0.065 * s, disp=0, subdiv=2)
    elif carry_head == "basket":
        lib.cylinder(x, y, 0.58 * s + bob, 0.64 * s + bob, 0.07 * s, M["straw"], seg=10, r_top=0.08 * s)
        lib.blob(x, y, 0.645 * s + bob, 0.06 * s, M["cloth_yellow"], rz=0.025 * s, disp=0.3, subdiv=1)
    return bob


def prop_side(x, y, z, facing, side, M, kind, s=1.0):
    """Gegenstand in der Hand (seitlich)."""
    fx, fy = facing
    sx, sy = -fy, fx
    px, py = x + sx * 0.1 * s * side, y + sy * 0.1 * s * side
    if kind == "bucket":
        lib.cylinder(px, py, z, z + 0.07 * s, 0.03 * s, M["wood"], seg=8, r_top=0.035 * s)
    elif kind == "bag":
        lib.blob(px, py, z + 0.03 * s, 0.035 * s, M["wood"], rz=0.04 * s, disp=0, subdiv=1)
    elif kind == "coins":
        lib.blob(px, py, z + 0.03 * s, 0.03 * s, M["cloth_purple"], rz=0.035 * s, disp=0, subdiv=1)
    elif kind == "scroll":
        lib.cylinder(px, py, z + 0.02 * s, z + 0.1 * s, 0.015 * s, M["canvas"], seg=6)
    elif kind == "hammer":
        lib.box(px - 0.008 * s, py - 0.008 * s, z - 0.02 * s, px + 0.008 * s, py + 0.008 * s, z + 0.15 * s, M["wood"], bevel=0)
        lib.box(px - 0.03 * s, py - 0.015 * s, z + 0.13 * s, px + 0.03 * s, py + 0.015 * s, z + 0.17 * s, M["iron"], bevel=0)
    elif kind == "shield":
        lib.box(px - 0.012 * s * abs(sx) - 0.004, py - 0.012 * s * abs(sy) - 0.004, z - 0.05 * s,
                px + 0.012 * s * abs(sx) + 0.004 + 0.07 * s * abs(fx), py + 0.012 * s * abs(sy) + 0.004 + 0.07 * s * abs(fy),
                z + 0.15 * s, M["canvas_red"], bevel=0.005)
    elif kind == "staff":
        lib.box(px - 0.008, py - 0.008, 0.0, px + 0.008, py + 0.008, 0.68 * s, M["wood"], bevel=0)
    elif kind == "mask":
        lib.sphere(px, py, z + 0.04 * s, 0.03 * s, M["cloth_yellow"])


def bundle_back(x, y, facing, M, s=1.0):
    fx, fy = facing
    lib.blob(x - fx * 0.08 * s, y - fy * 0.08 * s, 0.42 * s, 0.06 * s, M["canvas"], rz=0.07 * s, disp=0.2, subdiv=2)


def handcart(x, y, facing, phase, M, s=1.0):
    fx, fy = facing
    sx, sy = -fy, fx
    cx, cy = x + fx * 0.28 * s, y + fy * 0.28 * s
    # Ladefläche
    hw, hl = 0.11 * s, 0.17 * s
    x0 = cx - abs(fx) * hl - abs(sx) * hw
    x1 = cx + abs(fx) * hl + abs(sx) * hw
    y0 = cy - abs(fy) * hl - abs(sy) * hw
    y1 = cy + abs(fy) * hl + abs(sy) * hw
    lib.box(x0, y0, 0.12 * s, x1, y1, 0.2 * s, M["wood_light"])
    # Räder
    for side in [-1, 1]:
        wx, wy = cx + sx * (hw + 0.015 * s) * side, cy + sy * (hw + 0.015 * s) * side
        seg = 10
        r = 0.085 * s
        verts = []
        for i in range(seg):
            t = 2 * math.pi * i / seg + phase * 2
            verts.append((wx + fx * math.cos(t) * r, wy + fy * math.cos(t) * r, 0.09 * s + math.sin(t) * r))
        lib.mesh("wheel", verts, [tuple(range(seg))], M["wood_dark"], recalc=False)
    # Ladung
    for k in range(3):
        lib.blob(cx + fx * (k - 1) * 0.1 * s, cy + fy * (k - 1) * 0.1 * s, 0.25 * s, 0.05 * s, M["canvas"], rz=0.05 * s, disp=0.2, subdiv=1)
    lib.blob(cx, cy, 0.3 * s, 0.035 * s, M["terracotta"], rz=0.05 * s, disp=0, subdiv=1)
    # Griffe
    for side in [-1, 1]:
        gx, gy = cx - fx * hl + sx * hw * 0.7 * side, cy - fy * hl + sy * hw * 0.7 * side
        lib.box(min(gx, gx - fx * 0.12 * s) - 0.008, min(gy, gy - fy * 0.12 * s) - 0.008, 0.2 * s,
                max(gx, gx - fx * 0.12 * s) + 0.008, max(gy, gy - fy * 0.12 * s) + 0.008, 0.22 * s, M["wood"], bevel=0)


def mule(x, y, facing, phase, M, s=1.0, camel=False):
    fx, fy = facing
    sx, sy = -fy, fx
    body = lib.mat("mule", (0.50, 0.40, 0.30), noise=0.1) if not camel else lib.mat("camel", (0.76, 0.62, 0.42), noise=0.1)
    h = 0.3 * s if not camel else 0.42 * s
    rl, rw = 0.2 * s, 0.085 * s
    rx = rl if fx != 0 else rw
    ry = rl if fy != 0 else rw
    lib.blob(x, y, h, rx, body, ry=ry, rz=0.1 * s, disp=0, subdiv=2)
    if camel:
        lib.blob(x, y, h + 0.1 * s, 0.07 * s, body, rz=0.08 * s, disp=0, subdiv=2)
    # Hals und Kopf
    lib.blob(x + fx * 0.2 * s, y + fy * 0.2 * s, h + 0.08 * s, 0.045 * s, body, rz=0.09 * s, disp=0, subdiv=2)
    lib.blob(x + fx * 0.27 * s, y + fy * 0.27 * s, h + 0.15 * s, 0.07 * s if fx else 0.035 * s, body,
             ry=0.07 * s if fy else 0.035 * s, rz=0.035 * s, disp=0, subdiv=2)
    if not camel:
        for side in [-1, 1]:
            lib.cone(x + fx * 0.24 * s + sx * 0.02 * side, y + fy * 0.24 * s + sy * 0.02 * side, h + 0.17 * s, h + 0.25 * s, 0.012, body, seg=5)
    swing = math.sin(phase * 2 * math.pi) * 22
    for (lx, sg) in [(0.12, 1), (-0.12, -1)]:
        for side in [-1, 1]:
            limb(x + fx * lx * s + sx * 0.05 * s * side, y + fy * lx * s + sy * 0.05 * s * side, h - 0.05 * s, h - 0.05 * s,
                 0.02 * s, swing * sg * side, facing, body, r_end=0.014 * s)
    # Packtaschen
    for side in [-1, 1]:
        lib.blob(x + sx * 0.1 * s * side, y + sy * 0.1 * s * side, h - 0.02 * s, 0.07 * s, M["canvas"], rz=0.07 * s, disp=0.2, subdiv=1)
    lib.blob(x, y, h + 0.09 * s, 0.06 * s, M["canvas_red"], rz=0.04 * s, disp=0.2, subdiv=1)


def ship(M, phase, facing=(1, 0), s=1.0):
    fx, fy = facing
    sx, sy = -fy, fx
    L, W = 0.8 * s, 0.24 * s
    bob = math.sin(phase * 2 * math.pi) * 0.01
    pts = []
    for (l, w, z) in [(-L, 0, 0.22), (-L * 0.6, W, 0.12), (L * 0.6, W, 0.12), (L, 0, 0.26), (L * 0.6, -W, 0.12), (-L * 0.6, -W, 0.12),
                      (-L * 0.55, W * 0.6, -0.05), (L * 0.55, W * 0.6, -0.05), (L * 0.55, -W * 0.6, -0.05), (-L * 0.55, -W * 0.6, -0.05)]:
        pts.append((fx * l + sx * w, fy * l + sy * w, z + bob + 0.05))
    f = [(0, 1, 6), (1, 2, 7, 6), (2, 3, 7), (3, 4, 8, 7), (4, 5, 9, 8), (5, 0, 9), (6, 7, 8, 9), (0, 6, 9)]
    lib.mesh("hull", pts, f, M["wood"])
    deck = [(fx * l + sx * w, fy * l + sy * w, 0.14 + bob + 0.05) for (l, w) in [(-L * 0.6, W * 0.9), (L * 0.6, W * 0.9), (L * 0.6, -W * 0.9), (-L * 0.6, -W * 0.9)]]
    lib.mesh("deck", deck, [(0, 1, 2, 3)], M["wood_light"], recalc=False)
    lib.cylinder(0, 0, 0.14, 1.2 * s, 0.02 * s, M["wood_dark"], seg=6)
    # Rahsegel quer zur Fahrtrichtung, leicht gebläht
    sail = []
    for (w, z) in [(-0.38, 1.1), (0.38, 1.1), (0.38, 0.45), (-0.38, 0.45)]:
        sail.append((sx * w * s + fx * 0.05 * s, sy * w * s + fy * 0.05 * s, z * s + bob))
    sm = lib.mat("sail", (0.90, 0.84, 0.70), noise=0.05, scale=20)
    lib.mesh("sail", sail, [(0, 1, 2, 3)], sm, recalc=False)
    lib.box(-0.4 * abs(sx) * s - 0.01, -0.4 * abs(sy) * s - 0.01, 1.1 * s, 0.4 * abs(sx) * s + 0.01, 0.4 * abs(sy) * s + 0.01, 1.12 * s, M["wood_dark"], bevel=0)
    # Heckaufbau
    hx, hy = -fx * L * 0.55, -fy * L * 0.55
    lib.box(hx - 0.12 * s, hy - 0.12 * s, 0.14 + bob, hx + 0.12 * s, hy + 0.12 * s, 0.32 + bob, M["wood"])
    for k in range(3):
        lib.blob(fx * (0.15 + k * 0.15) * s, fy * (0.15 + k * 0.15) * s, 0.2 + bob, 0.05 * s, M["terracotta"], rz=0.07 * s, disp=0, subdiv=1)


# Walker-Definitionen: Funktion(M, phase, facing)
def make_person(cloth, **kw):
    def fn(M, phase, facing):
        extra = kw.copy()
        side_prop = extra.pop("prop", None)
        back = extra.pop("back", False)
        cl = M[cloth] if isinstance(cloth, str) else cloth
        if "toga" in extra and isinstance(extra["toga"], str):
            extra["toga"] = M[extra["toga"]]
        person(M, phase, cl, facing=facing, **extra)
        if side_prop:
            prop_side(0, 0, 0.27, facing, 1, M, side_prop)
        if back:
            bundle_back(0, 0, facing, M)
    return fn


def cart_walker(M, phase, facing):
    fx, fy = facing
    person(M, phase, M["cloth_white"], x=-fx * 0.12, y=-fy * 0.12, facing=facing, arms_forward=True)
    handcart(-fx * 0.12, -fy * 0.12, facing, phase, M)


def caravan(camel):
    def fn(M, phase, facing):
        fx, fy = facing
        person(M, phase, M["cloth_yellow"] if camel else M["cloth_blue"], x=fx * 0.28, y=fy * 0.28, facing=facing,
               hair="cloth_white" if camel else "hair")
        mule(-fx * 0.12, -fy * 0.12, facing, phase, M, camel=camel)
    return fn


def walker_catalog():
    return {
        "immigrant": (make_person("canvas", back=True), 0.45),
        "emigrant": (make_person("stone", back=True), 0.45),
        "water_carrier": (make_person("cloth_blue", skirt=True, carry_head="amphora"), 0.45),
        "market_lady": (make_person("cloth_green", skirt=True, carry_head="basket"), 0.45),
        "market_buyer": (make_person("plaster_ochre", skirt=True, carry_head="basket"), 0.45),
        "priest": (make_person("cloth_white", toga="canvas_red", skirt=True, prop="staff"), 0.45),
        "doctor": (make_person("cloth_white", prop="bag", hair="stone"), 0.45),
        "bath_attendant": (make_person("cloth_white", toga="cloth_blue", prop="bucket"), 0.45),
        "teacher": (make_person("stone", toga="cloth_white", skirt=True, prop="scroll"), 0.45),
        "librarian": (make_person("wood_light", skirt=True, prop="scroll"), 0.45),
        "actor": (make_person("cloth_yellow", toga="canvas_red", prop="mask"), 0.45),
        "gladiator": (make_person("iron", prop="shield", hair="iron", legs_mat="skin"), 0.45),
        "tax_collector": (make_person("cloth_white", toga="cloth_purple", skirt=True, prop="coins"), 0.45),
        "prefect": (make_person("canvas_red", prop="bucket", hair="bronze"), 0.45),
        "engineer": (make_person("cloth_yellow", prop="hammer"), 0.45),
        "cart": (cart_walker, 0.6),
        "caravan": (caravan(False), 0.65),
        "caravan_camel": (caravan(True), 0.7),
    }


def clothing():
    """Figuren tragen Stoff, wo der Katalog Gebäudematerialien als Farbnamen nutzt."""
    return {**lib.M(), "plaster_ochre": mt.cloth((0.84, 0.62, 0.38), "ochre"), "stone": mt.cloth((0.62, 0.58, 0.52), "grey"),
            "wood_light": mt.cloth((0.62, 0.46, 0.28), "brown")}


def render_sheet(key, fn, out_dir, manifest, radius, height=1.0, samples=None):
    M = clothing()
    frames = []
    anchor = None
    tmp = out_dir + "_tmp_%s.png"
    bounds = [(-radius, -radius, 0), (radius, radius, 0), (-radius, radius, 0), (radius, -radius, 0),
              (-radius, -radius, height), (radius, radius, height)]
    for d, facing in enumerate([(1, 0), (0, -1)]):
        row = []
        for f in range(FRAMES):
            lib.clear()
            fn(M, f / FRAMES, facing)
            path = tmp % ("%d_%d" % (d, f))
            a, size = lib.render(path, (0, 0), shadow=True, margin=2, extra_bounds=bounds, catcher_pad=radius)
            anchor = a
            row.append(path)
        frames.append(row)
    fw, fh = Image.open(frames[0][0]).size
    sheet = Image.new("RGBA", (fw * FRAMES, fh * 2), (0, 0, 0, 0))
    for d in range(2):
        for f in range(FRAMES):
            im = Image.open(frames[d][f]).convert("RGBA")
            sheet.paste(im, (f * fw, d * fh))
            os.remove(frames[d][f])
    sheet.save(out_dir + key + ".png", optimize=True)
    manifest.add(key, key + ".png", anchor, [fw * FRAMES, fh * 2], [0, 0], frame=[fw, fh], frames=FRAMES, dirs=["se", "ne"])


def render_all(out_dir, manifest, only=None):
    lib.set_resolution(2)
    lib.set_variant(0)
    import bpy
    scene = bpy.context.scene
    old = scene.cycles.samples
    scene.cycles.samples = 20
    for key, (fn, radius) in walker_catalog().items():
        k = "walker_" + key
        if only and not k.startswith(only):
            continue
        render_sheet(k, fn, out_dir, manifest, radius, height=0.8)
    if not only or "walker_ship".startswith(only) or only.startswith("walker_ship"):
        render_sheet("walker_ship", lambda M, p, f: ship(M, p, f), out_dir, manifest, 0.95, height=1.3)
    scene.cycles.samples = old
