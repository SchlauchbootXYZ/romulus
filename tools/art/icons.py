"""Warensymbole (64 × 64 px) für die Oberfläche."""
import math
import os
import lib
from PIL import Image
from houses import amphora, sack


def _wheat(M):
    ear = lib.mat("ear", (0.90, 0.72, 0.30), bump=1.0, scale=40)
    lib.cylinder(0, 0, 0, 0.45, 0.09, M["straw"], seg=12, r_top=0.14)
    lib.cylinder(0, 0, 0.17, 0.23, 0.085, M["canvas_red"], seg=12)
    for i in range(14):
        a = i * 2.4
        r = 0.04 + 0.1 * ((i * 7) % 10) / 10
        lib.blob(math.cos(a) * r, math.sin(a) * r, 0.5 + 0.06 * ((i * 3) % 4) / 3, 0.035, ear, rz=0.08, disp=0.3, subdiv=2)


def _vegetables(M):
    lib.cylinder(0, 0, 0, 0.14, 0.24, M["straw"], seg=14, r_top=0.28)
    lib.blob(-0.08, 0.02, 0.2, 0.11, lib.mat("cabbage2", (0.50, 0.68, 0.38), scale=12, bump=1.0), disp=0.4)
    lib.blob(0.1, -0.06, 0.18, 0.07, M["terracotta"], disp=0.1)
    lib.blob(0.08, 0.12, 0.17, 0.06, lib.mat("onion", (0.80, 0.62, 0.40)), disp=0.1)


def _fish(M):
    fishm = lib.mat("fish", (0.62, 0.68, 0.72), rough=0.3, metallic=0.4, noise=0.2)
    for k, (dx, dz) in enumerate([(0, 0.05), (0.05, 0.15)]):
        lib.blob(dx, 0, dz + 0.05, 0.28, fishm, ry=0.07, rz=0.07, disp=0)
        lib.cone(dx - 0.3, 0, dz + 0.05, dz + 0.14, 0.06, fishm, seg=4)


def _meat(M):
    meatm = lib.mat("meat", (0.72, 0.30, 0.26), rough=0.5)
    lib.blob(0, 0, 0.14, 0.2, meatm, ry=0.15, rz=0.14, disp=0.1)
    lib.cylinder(0.22, 0, 0.12, 0.17, 0.035, lib.mat("bone", (0.92, 0.88, 0.80)), seg=8)


def _olives(M):
    lib.cylinder(0, 0, 0, 0.1, 0.22, M["terracotta"], seg=16, r_top=0.28)
    om = lib.mat("olive", (0.34, 0.38, 0.18), rough=0.3)
    for i in range(10):
        a = i * 2.39
        r = 0.05 + 0.15 * ((i * 37) % 10) / 10
        lib.blob(math.cos(a) * r, math.sin(a) * r, 0.12 + 0.02 * (i % 3), 0.045, om if i % 3 else M["black"], rz=0.035, disp=0)


def _grapes(M):
    gm = lib.mat("grape", (0.36, 0.16, 0.36), rough=0.25)
    k = 0
    for layer in range(5):
        n = 5 - layer
        for i in range(n):
            a = i / n * math.tau + layer
            r = 0.02 * n
            lib.sphere(math.cos(a) * r, math.sin(a) * r, 0.5 - layer * 0.08, 0.05, gm, seg=8, rings=6)
    lib.box(-0.01, -0.01, 0.5, 0.01, 0.01, 0.62, M["wood"], bevel=0)
    lib.blob(0.08, 0, 0.6, 0.09, M["foliage"], ry=0.06, rz=0.02, disp=0)


def _clay(M):
    cm = lib.mat("clay2", (0.66, 0.44, 0.30), bump=0.8)
    lib.blob(0, 0, 0.1, 0.22, cm, rz=0.12, disp=0.4)
    for i in range(3):
        lib.box(-0.25 + i * 0.17, 0.2, 0, -0.12 + i * 0.17, 0.32, 0.06, cm)


def _timber(M):
    from buildings import log
    for row in range(3):
        for k in range(3 - row):
            y = (k - (2 - row) / 2) * 0.12
            log(-0.3, 0.3, y, 0.05 + row * 0.1, M)


def _iron(M):
    for i, (x, y, r) in enumerate([(0, 0, 0.16), (0.16, 0.1, 0.1), (-0.12, 0.14, 0.09)]):
        lib.blob(x, y, r * 0.6, r, M["rock_ore"], disp=0.8, subdiv=2)


def _stone(M):
    for (x, y, z, w, d, h) in [(-0.15, 0.0, 0, 0.13, 0.15, 0.17), (0.14, -0.04, 0, 0.13, 0.17, 0.15), (0.0, 0.0, 0.17, 0.15, 0.12, 0.15)]:
        lib.box(x - w, y - d, z, x + w, y + d, z + h, M["stone_cut"], bevel=0.02)


def _marble(M):
    lib.box(-0.25, -0.18, 0, 0.25, 0.18, 0.3, M["marble"], bevel=0.02)


def _pottery(M):
    amphora(0, 0, M, s=3.0)


def _oil(M):
    lib.blob(0, 0, 0.18, 0.14, lib.mat("oiljar", (0.78, 0.66, 0.42), rough=0.4), rz=0.18, disp=0)
    lib.cylinder(0, 0, 0.33, 0.42, 0.04, lib.mat("oiljar", (0.78, 0.66, 0.42), rough=0.4), seg=10)
    lib.cylinder(0, 0, 0.4, 0.43, 0.03, lib.mat("oil", (0.75, 0.62, 0.12), rough=0.1), seg=10)


def _furniture(M):
    w = M["wood"]
    lib.box(-0.2, -0.2, 0.25, 0.2, 0.2, 0.3, w)
    for (x, y) in [(-0.17, -0.17), (0.17, -0.17), (-0.17, 0.17), (0.17, 0.17)]:
        lib.box(x - 0.025, y - 0.025, 0, x + 0.025, y + 0.025, 0.25, w, bevel=0.005)
    lib.box(-0.2, -0.2, 0.3, -0.16, 0.2, 0.65, w)
    lib.box(-0.21, -0.2, 0.55, -0.15, 0.2, 0.62, M["wood_light"])


def _wine(M):
    wm = lib.mat("winejar", (0.45, 0.22, 0.16), rough=0.4)
    lib.blob(0, 0, 0.2, 0.13, wm, rz=0.2, disp=0)
    lib.cylinder(0, 0, 0.38, 0.5, 0.035, wm, seg=10)
    lib.box(-0.13, -0.01, 0.3, -0.1, 0.01, 0.46, wm, bevel=0)
    lib.cylinder(0.2, 0.05, 0, 0.12, 0.05, M["terracotta"], seg=10, r_top=0.07)


def _weapons(M):
    lib.box(-0.02, -0.25, 0.02, 0.02, 0.25, 0.05, M["iron"], bevel=0.003)
    lib.box(-0.05, 0.22, 0.02, 0.05, 0.25, 0.06, M["bronze"], bevel=0.003)
    lib.box(0.05, -0.2, 0.0, 0.3, 0.2, 0.06, M["canvas_red"], bevel=0.01)
    lib.cylinder(0.175, 0, 0.06, 0.09, 0.05, M["bronze"], seg=10)


def _flour(M):
    c = lib.mat("floursack", (0.70, 0.56, 0.36), bump=0.6, scale=30)
    lib.blob(0, 0, 0.18, 0.22, c, rz=0.20, disp=0.12)
    lib.cylinder(0, 0, 0.30, 0.42, 0.13, c, seg=18, r_top=0.17)
    lib.blob(0, 0, 0.42, 0.155, lib.mat("flour", (0.97, 0.95, 0.90), noise=0.04), rz=0.09, disp=0.12)
    lib.cylinder(0, 0, 0.29, 0.32, 0.145, M["canvas_red"], seg=18)


def _bread(M):
    import crafts
    crafts.loaf(0, 0, 0, 0.24, M)
    crafts.loaf(0.26, 0.20, 0, 0.17, M)


def _wool(M):
    import crafts
    w = crafts.wool(M)
    for i, (x, y, z, r) in enumerate([(0, 0, 0.14, 0.17), (-0.15, 0.08, 0.10, 0.12), (0.15, 0.06, 0.11, 0.13), (0.02, 0.17, 0.09, 0.12), (0.0, 0.02, 0.27, 0.11)]):
        lib.blob(x, y, z, r, w, rz=r * 0.85, disp=0.5, subdiv=4, tex_scale=0.10, seed=i)


def _cloth(M):
    import crafts
    from buildings import limb
    for (x, z, c) in [(-0.12, 0.10, "canvas"), (0.12, 0.10, "cloth_blue"), (0.0, 0.29, "canvas_red")]:
        limb((x, -0.24, z), (x, 0.24, z), 0.105, crafts.dye(c), 0.105)
        limb((x, 0.24, z), (x, 0.262, z), 0.030, M["wood"], 0.030)


def _clothes(M):
    import crafts
    w, p = crafts.dye("canvas"), crafts.dye("cloth_purple")
    def flat(pts, m, y0, y1):       # Tunika, dem Betrachter zugewandt
        n = len(pts)
        lib.mesh("tunic", [(x, y0, z) for (x, z) in pts] + [(x, y1, z) for (x, z) in pts],
                 [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], m, bevel=0.01)
    flat([(-0.17, 0.0), (0.17, 0.0), (0.13, 0.36), (0.27, 0.32), (0.29, 0.45), (0.10, 0.56), (-0.10, 0.56), (-0.29, 0.45), (-0.27, 0.32), (-0.13, 0.36)], w, -0.04, 0.04)
    for x in (-0.085, 0.045):
        lib.box(x, 0.040, 0.0, x + 0.04, 0.052, 0.55, p, bevel=0)
    lib.box(-0.14, 0.03, 0.27, 0.14, 0.058, 0.31, M["leather"], bevel=0.004)


def _charcoal(M):
    for i, (x, y, z, r) in enumerate([(-0.12, 0, 0.09, 0.13), (0.13, -0.03, 0.09, 0.12), (0.02, 0.14, 0.08, 0.11), (0.0, 0.02, 0.21, 0.12)]):
        lib.blob(x, y, z, r, lib.mat("coal_icon", (0.13, 0.125, 0.13), rough=0.55, noise=0.5, scale=30, bump=0.8), disp=0.8, subdiv=2, seed=i)
    lib.sphere(0.05, 0.13, 0.17, 0.028, M["fire"])


def _ingots(M):
    m = lib.mat("ingot", (0.52, 0.54, 0.58), rough=0.35, metallic=0.7, noise=0.15, scale=20)
    for (x, z) in [(-0.14, 0), (0.14, 0), (0.0, 0.13)]:
        lib.box(x - 0.11, -0.24, z, x + 0.11, 0.24, z + 0.11, m, bevel=0.025)


ICONS = {
    "flour": _flour, "bread": _bread, "wool": _wool, "cloth": _cloth, "clothes": _clothes, "charcoal": _charcoal, "ingots": _ingots,
    "wheat": _wheat, "vegetables": _vegetables, "fish": _fish, "meat": _meat, "olives": _olives, "grapes": _grapes,
    "clay": _clay, "timber": _timber, "iron": _iron, "stone": _stone, "marble": _marble, "pottery": _pottery, "oil": _oil,
    "furniture": _furniture, "wine": _wine, "weapons": _weapons,
}


def render_all(out_dir, manifest, only=None):
    lib.set_resolution(2)
    lib.set_variant(0)
    M = lib.M()
    for good, fn in ICONS.items():
        key = "icon_" + good
        if only and not key.startswith(only):
            continue
        lib.clear()
        fn(M)
        path = out_dir + key + ".png"
        lib.render(path, (0, 0), shadow=False, margin=4)
        im = Image.open(path).convert("RGBA")
        bbox = im.getbbox()
        if bbox:
            im = im.crop(bbox)
        size = 96
        scale = min((size - 8) / im.width, (size - 8) / im.height)
        im = im.resize((max(1, int(im.width * scale)), max(1, int(im.height * scale))), Image.LANCZOS)
        out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        out.alpha_composite(im, ((size - im.width) // 2, (size - im.height) // 2))
        out.save(path, optimize=True)
        manifest.add(key, key + ".png", [size / 2, size / 2], [size, size], [0, 0])
