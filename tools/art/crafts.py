"""Betriebe der mehrstufigen Produktionsketten: Mühle, Bäckerei, Weberei, Walkerei, Köhlerei, Schmelzhütte und Schafweide.

Bausteine kommen aus industry.py. Die Standorte der Arbeiter stehen in src/view/work_scenes.gd; dort bleibt der Boden frei.
"""
import math
import lib
from buildings import limb, basket, farmhouse, lawn
from houses import Look, block, sack, crate, fence, ivy, grass_edge
from industry import TAU, yard, heap, logs, planks, chips, posts, leanto, pot, ladder, trough, handcart

DYES = ["canvas_red", "cloth_blue", "cloth_yellow", "cloth_purple", "cloth_green", "canvas"]


def dye(name):
    """Gefärbter Stoff; die Farben passen zu den Gewändern der Figuren."""
    c = {"canvas_red": (0.66, 0.20, 0.16), "cloth_blue": (0.24, 0.36, 0.58), "cloth_yellow": (0.84, 0.64, 0.28), "cloth_purple": (0.46, 0.16, 0.42),
         "cloth_green": (0.36, 0.47, 0.27), "canvas": (0.90, 0.86, 0.76)}[name]
    return lib.mat("dye_" + name, c, rough=0.9, noise=0.18, scale=30, bump=0.3)


def wool(M):
    return lib.mat("fleece", (0.90, 0.86, 0.77), rough=1.0, noise=0.25, scale=34, bump=1.0)


def bread(M):
    return lib.mat("crust", (0.74, 0.46, 0.20), rough=0.7, noise=0.35, scale=30, bump=0.5)


def loaf(x, y, z, r, M):
    """Rundes Brot mit eingeritztem Kreuz, wie in Pompeji."""
    lib.blob(x, y, z + r * 0.42, r, bread(M), rz=r * 0.55, disp=0.05, subdiv=2)
    dark = lib.mat("crust_dark", (0.46, 0.25, 0.10), rough=0.8)
    for a in (0.4, 0.4 + math.pi / 2):
        pts = [(x + math.cos(a) * r * q, y + math.sin(a) * r * q, z + r * (0.42 + 0.55 * math.sqrt(1 - q * q))) for q in (-0.75, -0.45, -0.15, 0.15, 0.45, 0.75)]
        for p, q in zip(pts, pts[1:]):
            limb(p, q, r * 0.055, dark, r * 0.055)


def hourglass_mill(x, y, M):
    """Eselsmühle: Sockel, kegeliger Unterstein und sanduhrförmiger Läufer mit Holzrahmen."""
    lib.cylinder(x, y, 0, 0.008, 0.415, M["travertine"], seg=36)
    lib.cylinder(x, y, 0, 0.09, 0.24, M["stone"], seg=30, r_top=0.25)
    lib.cylinder(x, y, 0.088, 0.100, 0.20, lib.mat("flourdust", (0.94, 0.90, 0.80), noise=0.1), seg=28)
    lava = M["stone_dark"]
    lib.cylinder(x, y, 0.09, 0.27, 0.165, lava, seg=26, r_top=0.075)
    lib.cylinder(x, y, 0.27, 0.45, 0.075, lava, seg=26, r_top=0.155)
    lib.cylinder(x, y, 0.445, 0.455, 0.125, M["cloth_yellow"] if "cloth_yellow" in M else dye("cloth_yellow"), seg=24)
    for s in (-1, 1):
        lib.box(x + s * 0.105 - 0.014, y - 0.02, 0.22, x + s * 0.105 + 0.014, y + 0.02, 0.31, M["wood"], bevel=0.003)
    limb((x - 0.24, y, 0.265), (x + 0.24, y, 0.265), 0.016, M["wood_light"], 0.014)


def mill(rng, M):
    yard(M)
    L = Look(rng, M, "plaster")
    block(L, 0.10, 0.10, 0.90, 1.14, 1, "gy", rh=0.30, gaps=[("+y", 0.25, 0.7)])
    lib.door(0.48, 1.14, 0.18, 0.33, "+y")
    hourglass_mill(1.42, 0.62, M)
    hourglass_mill(1.38, 1.46, M)
    # Kornsäcke an der Wand, Mehlsiebe, Tränke
    for (x, y) in [(0.16, 1.22), (0.26, 1.24), (0.70, 1.22), (0.80, 1.23)]:
        sack(x, y, M)
    for k in range(3):
        lib.cylinder(1.86, 0.14 + k * 0.13, 0, 0.035, 0.058, M["wood_light"], seg=18)
        lib.cylinder(1.86, 0.14 + k * 0.13, 0.030, 0.038, 0.050, lib.mat("flourdust", (0.94, 0.90, 0.80)), seg=18)
    trough(1.84, 0.92, 1.96, 1.24, M, 0.08)
    lib.blob(0.14, 1.80, 0.0, 0.13, M["straw"], rz=0.15, disp=0.2, subdiv=3)
    chips(1.42, 0.62, 0.40, 26, M["straw"], rng, 0.008)
    chips(0.30, 1.72, 0.22, 40, M["straw"], rng, 0.009)


def bakery(rng, M):
    yard(M)
    L = Look(rng, M, "plaster_ochre")
    block(L, 0.10, 0.10, 1.00, 1.10, 1, "gy", rh=0.30, gaps=[("+y", 0.3, 0.7)])
    lib.door(0.54, 1.10, 0.18, 0.33, "+y")
    # Kuppelofen mit gemauertem Vorbau und Abzug
    ox, oy = 1.48, 0.48
    lib.box(ox - 0.34, oy - 0.32, 0, ox + 0.34, oy + 0.34, 0.20, M["brick"], bevel=0.010)
    lib.box(ox - 0.36, oy - 0.34, 0.20, ox + 0.36, oy + 0.38, 0.225, M["stone"], bevel=0.006)
    lib.blob(ox, oy - 0.02, 0.22, 0.29, M["mud"], rz=0.27, disp=0.03, subdiv=4)
    lib.box(ox - 0.13, oy + 0.16, 0.225, ox + 0.13, oy + 0.31, 0.42, M["brick"], bevel=0.008)
    lib.box(ox - 0.085, oy + 0.300, 0.225, ox + 0.085, oy + 0.314, 0.36, M["black"], bevel=0)
    lib.cone(ox - 0.02, oy + 0.300, 0.225, 0.30, 0.040, M["fire"], seg=7)
    lib.cylinder(ox, oy - 0.02, 0.46, 0.60, 0.060, M["brick"], seg=16, r_top=0.050)
    lib.cylinder(ox, oy - 0.02, 0.598, 0.603, 0.036, M["black"], seg=14)
    for r in range(2):          # Brennholz im Sockel
        for k in range(5):
            limb((ox + 0.10 + k * 0.045, oy + 0.33, 0.028 + r * 0.045), (ox + 0.10 + k * 0.045, oy + 0.45, 0.028 + r * 0.045), 0.021, M["bark"], 0.020)
    # Verkaufstheke unter Markise mit frischen Broten
    lib.box(0.28, 1.50, 0, 0.88, 1.68, 0.17, M["brick"], bevel=0.006)
    lib.box(0.26, 1.48, 0.17, 0.90, 1.70, 0.190, M["travertine"], bevel=0.005)
    for k in range(6):
        for q in range(2):
            loaf(0.33 + k * 0.098, 1.545 + q * 0.09, 0.190, 0.040, M)
    for k in range(3):
        loaf(0.38 + k * 0.098, 1.59, 0.226, 0.038, M)
    for x in (0.24, 0.92):
        limb((x, 1.72, 0), (x, 1.72, 0.44), 0.012, M["wood"], 0.011)
    lib.mesh("awning", [(0.20, 1.22, 0.54), (0.96, 1.22, 0.54), (0.96, 1.76, 0.43), (0.20, 1.76, 0.43)], [(0, 1, 2, 3)], M["canvas_red"], recalc=False)
    # Knettrog, Körbe mit Broten, Mehlsäcke
    lib.box(1.70, 1.10, 0.07, 1.94, 1.26, 0.15, M["wood"], bevel=0.008)
    lib.box(1.72, 1.12, 0.145, 1.92, 1.24, 0.156, lib.mat("dough", (0.93, 0.87, 0.72), noise=0.1), bevel=0)
    for (x, y) in [(1.08, 0.94), (1.90, 1.40)]:
        basket(x, y, M, None, 1.25)
        for q in range(3):
            loaf(x + 0.03 * math.cos(q * 2.1), y + 0.03 * math.sin(q * 2.1), 0.075, 0.036, M)
    for (x, y) in [(1.12, 0.16), (1.10, 0.28)]:
        sack(x, y, M)
    ivy(L, (0.10, 0.10, 1.00, 1.10), "+y", 0.16, 0.05, 0.44)


def loom(x, y, M, color):
    """Gewichtswebstuhl, Vorderseite nach +y, mit halbfertigem Tuch."""
    w, h = 0.20, 0.56
    for s in (-1, 1):
        limb((x + s * w, y + 0.05, 0), (x + s * w, y - 0.03, h), 0.015, M["wood"], 0.013)
        limb((x + s * w, y - 0.13, 0), (x + s * w, y - 0.03, h * 0.8), 0.011, M["wood_dark"], 0.010)
    limb((x - w - 0.04, y - 0.025, h), (x + w + 0.04, y - 0.025, h), 0.018, M["wood_light"], 0.018)
    limb((x - w, y + 0.03, 0.20), (x + w, y + 0.03, 0.20), 0.009, M["wood_light"], 0.009)
    c = dye(color)
    lib.mesh("cloth", [(x - w + 0.03, y - 0.004, h), (x + w - 0.03, y - 0.004, h), (x + w - 0.03, y + 0.028, h * 0.52), (x - w + 0.03, y + 0.028, h * 0.52)], [(0, 1, 2, 3)], c, recalc=False)
    for k in range(3):       # Zierstreifen
        z = h * (0.62 + 0.10 * k)
        yy = y - 0.004 + 0.032 * (h - z) / (h * 0.48) + 0.003
        lib.box(x - w + 0.03, yy, z, x + w - 0.03, yy + 0.003, z + 0.012, dye("canvas"), bevel=0)
    thread = dye("canvas")
    for k in range(13):
        q = x - w + 0.035 + k * (2 * w - 0.07) / 12
        limb((q, y + 0.028, h * 0.52), (q, y + 0.045, 0.09), 0.0028, thread, 0.0028)
        lib.sphere(q, y + 0.045, 0.075, 0.014, M["terracotta"], seg=8, rings=6)


def weaver(rng, M):
    yard(M)
    L = Look(rng, M, "plaster")
    block(L, 0.10, 0.10, 0.98, 1.12, 1, "gy", rh=0.30, gaps=[("+y", 0.3, 0.7), ("+x", 0.1, 1.2)])
    lib.door(0.52, 1.12, 0.18, 0.33, "+y")
    loom(1.52, 0.42, M, "canvas_red")
    loom(1.52, 1.22, M, "cloth_blue")
    # Vordach über dem hinteren Webstuhl
    for (x, y, h) in [(1.12, 0.10, 0.74), (1.92, 0.10, 0.74), (1.12, 0.56, 0.70), (1.92, 0.56, 0.70)]:
        limb((x, y, 0), (x, y, h), 0.014, M["wood"], 0.012)
    lib.mesh("awning", [(1.06, 0.04, 0.78), (1.98, 0.04, 0.78), (1.98, 0.40, 0.74), (1.06, 0.40, 0.74)], [(0, 1, 2, 3)], M["canvas"], recalc=False)
    # Körbe mit Vlies, bunte Garnstränge auf der Stange, Tuchballen
    fl = wool(M)
    for (x, y, s) in [(0.18, 1.24, 1.3), (0.32, 1.25, 1.2), (1.86, 1.62, 1.3)]:
        basket(x, y, M, None, s)
        for q in range(4):
            lib.blob(x + 0.025 * math.cos(q * 1.6), y + 0.025 * math.sin(q * 1.6), 0.10, 0.040, fl, rz=0.032, disp=0.4, subdiv=2, seed=q)
    for x in (0.80, 1.36):
        limb((x, 1.84, 0), (x, 1.84, 0.34), 0.012, M["wood_dark"], 0.011)
    limb((0.76, 1.84, 0.335), (1.40, 1.84, 0.335), 0.010, M["wood_light"], 0.010)
    for k in range(6):
        limb((0.86 + k * 0.088, 1.84, 0.34), (0.86 + k * 0.088, 1.85, 0.15), 0.026, dye(DYES[k]), 0.030)
    lib.box(1.70, 1.80, 0, 1.96, 1.96, 0.05, M["wood"], bevel=0.004)
    for k in range(4):
        limb((1.72 + (k % 2) * 0.12, 1.80, 0.085 + (k // 2) * 0.065), (1.72 + (k % 2) * 0.12, 1.96, 0.085 + (k // 2) * 0.065), 0.036, dye(DYES[(k * 2 + 1) % 6]), 0.036)


def fullery(rng, M):
    yard(M)
    L = Look(rng, M, "plaster_red")
    block(L, 0.10, 0.10, 0.94, 1.12, 1, "gy", rh=0.29, gaps=[("+y", 0.3, 0.7), ("+x", 0.1, 1.2)])
    lib.door(0.50, 1.12, 0.18, 0.33, "+y")
    # Tretbecken zwischen niedrigen Mauern; darin stampfen die Walker
    lye = lib.mat("lye", (0.72, 0.74, 0.66), rough=0.15, noise=0.2, scale=20)
    lib.box(1.10, 0.14, 0, 1.64, 1.14, 0.06, M["travertine"], bevel=0.006)
    for y in (0.16, 0.62, 1.08):
        lib.box(1.10, y - 0.025, 0.06, 1.64, y + 0.025, 0.26, M["plaster"] if "plaster" in M else M["stone"], bevel=0.008)
    for y in (0.42, 0.88):
        lib.cylinder(1.36, y, 0.06, 0.15, 0.17, M["terracotta"], seg=26, r_top=0.185)
        lib.cylinder(1.36, y, 0.14, 0.153, 0.165, lye, seg=26)
        lib.blob(1.36, y + 0.02, 0.14, 0.09, dye("canvas"), rz=0.03, disp=0.5, subdiv=3)
    # Farbbottiche
    for (x, y, c) in [(1.36, 1.46, "cloth_purple"), (1.62, 1.52, "cloth_blue"), (1.44, 1.76, "canvas_red")]:
        lib.cylinder(x, y, 0, 0.14, 0.105, M["wood"], seg=22, r_top=0.115)
        lib.cylinder(x, y, 0.05, 0.062, 0.117, M["iron"], seg=22)
        lib.cylinder(x, y, 0.13, 0.143, 0.100, lib.mat("bath_" + c, tuple(v * 0.7 for v in ((0.46, 0.16, 0.42) if c == "cloth_purple" else (0.24, 0.36, 0.58) if c == "cloth_blue" else (0.66, 0.20, 0.16))), rough=0.12), seg=22)
    # Trockengestelle mit gefärbtem Tuch
    for y in (0.14, 0.66, 1.18):
        limb((1.84, y, 0), (1.84, y, 0.50), 0.013, M["wood"], 0.012)
    limb((1.84, 0.10, 0.495), (1.84, 1.22, 0.495), 0.011, M["wood_light"], 0.011)
    for k, c in enumerate(["cloth_purple", "canvas", "cloth_blue", "canvas_red"]):
        y = 0.17 + k * 0.255
        n = 8
        front = [(1.855 + 0.012 * math.sin(i * 1.9 + k), y + 0.22 * i / n, z) for z in (0.505, 0.13 + 0.03 * (k % 2)) for i in range(n + 1)]
        lib.mesh("hang", front, [(i, i + 1, n + 2 + i, n + 1 + i) for i in range(n)], dye(c), smooth=True, recalc=False)
    # gefaltete Gewänder auf der Bank, Krüge mit Lauge
    lib.box(0.12, 1.22, 0.09, 0.42, 1.34, 0.11, M["wood_light"], bevel=0.003)
    for x in (0.15, 0.39):
        lib.box(x - 0.012, 1.24, 0, x + 0.012, 1.32, 0.09, M["wood_dark"], bevel=0)
    for k in range(3):
        for q in range(3):
            lib.box(0.135 + k * 0.095, 1.235, 0.11 + q * 0.024, 0.215 + k * 0.095, 1.325, 0.132 + q * 0.024, dye(DYES[(k + q * 2) % 6]), bevel=0.006)
    for k in range(4):
        pot(1.02 + (k % 2) * 0.10, 1.68 + (k // 2) * 0.11, 0, 0.14, M["terracotta"], 0.42)


def charcoal_kiln(rng, M):
    yard(M)
    ash = lib.mat("sods", (0.27, 0.22, 0.17), rough=1.0, noise=0.5, scale=16, bump=1.0)
    # schwelender Meiler unter Erde und Grassoden
    x, y = 0.62, 0.62
    lib.cylinder(x, y, 0, 0.010, 0.56, M["charcoal"], seg=34)
    lib.blob(x, y, 0.0, 0.46, ash, rz=0.46, disp=0.10, subdiv=4)
    for k in range(18):
        a = TAU * k / 18
        limb((x + math.cos(a) * 0.47, y + math.sin(a) * 0.47, 0), (x + math.cos(a) * 0.43, y + math.sin(a) * 0.43, 0.13), 0.026, M["bark"], 0.022)
    for k in range(7):
        a = TAU * k / 7 + 0.3
        lib.sphere(x + math.cos(a) * 0.40, y + math.sin(a) * 0.40, 0.21, 0.018, M["fire" if k % 2 else "black"], seg=8, rings=6)
    lib.cylinder(x, y, 0.42, 0.475, 0.055, M["black"], seg=14, r_top=0.045)
    ladder((1.10, 0.86, 0.0), (0.80, 0.74, 0.40), M, 0.05)
    # offener Meiler im Aufbau: Scheite stehen um den Pfahl
    x, y = 1.52, 0.50
    lib.cylinder(x, y, 0, 0.008, 0.40, M["soil_dark"], seg=28)
    for (n, r, h, lean) in [(24, 0.30, 0.30, 0.07), (16, 0.20, 0.38, 0.05), (9, 0.10, 0.44, 0.03)]:
        for k in range(n):
            a = TAU * k / n + r
            hh = h * rng.uniform(0.92, 1.06)
            p, q = (x + math.cos(a) * r, y + math.sin(a) * r, 0), (x + math.cos(a) * (r - lean), y + math.sin(a) * (r - lean), hh)
            limb(p, q, 0.034, M["bark" if k % 3 else "wood"], 0.030)
            limb(q, (q[0], q[1], hh + 0.004), 0.026, M["wood_light"], 0.026)
    limb((x, y, 0), (x, y, 0.60), 0.014, M["wood_light"], 0.012)
    # Holzpolter, Kohlehaufen, Körbe, Schaufel
    logs(0.14, 0.78, 1.36, 4, 2, M, rng, 0.042)
    heap(1.44, 1.58, 0.16, 0.13, M["charcoal"], rng, 40, 0.026)
    for (bx, by) in [(1.88, 1.10), (1.90, 1.26)]:
        basket(bx, by, M, "charcoal", 1.3)
    limb((1.28, 1.44, 0.0), (1.20, 1.30, 0.34), 0.007, M["wood_light"], 0.007)
    handcart(0.62, 1.90, M, "charcoal", rng)
    chips(0.62, 1.20, 0.35, 40, M["wood_light"], rng, 0.010)
    chips(1.40, 1.30, 0.40, 60, M["charcoal"], rng, 0.010)
    grass_edge(Look(rng, M, "wood"), 0.02, 0.02, 0.10, 1.20, 40)


def furnace(x, y, r, h, M):
    """Schachtofen aus Lehm und Ziegeln, Abstichloch nach +y."""
    lib.cylinder(x, y, 0, 0.10, r * 1.30, M["stone"], seg=26, r_top=r * 1.22)
    lib.cylinder(x, y, 0.10, h, r * 1.12, M["brick"], seg=28, r_top=r * 0.66)
    for q in (0.35, 0.68):
        rr = r * (1.12 - 0.46 * q)
        lib.cylinder(x, y, 0.10 + (h - 0.10) * q, 0.128 + (h - 0.10) * q, rr + 0.012, M["iron"], seg=28, r_top=rr + 0.006)
    lib.cylinder(x, y, h, h + 0.035, r * 0.74, M["mud"], seg=24)
    lib.cylinder(x, y, h + 0.030, h + 0.038, r * 0.50, M["black"], seg=20)
    lib.cylinder(x, y, h + 0.034, h + 0.041, r * 0.34, M["fire"], seg=16)
    f = y + r * 1.02
    lib.box(x - r * 0.62, y, 0, x + r * 0.62, f + 0.10, 0.24, M["brick"], bevel=0.008)
    lib.box(x - r * 0.38, f + 0.094, 0.0, x + r * 0.38, f + 0.104, 0.16, M["black"], bevel=0)
    lib.cone(x, f + 0.095, 0.0, 0.10, r * 0.24, M["fire"], seg=7)
    lib.box(x - 0.022, f + 0.10, 0.0, x + 0.022, f + 0.27, 0.010, M["fire"], bevel=0)


def smelter(rng, M):
    yard(M)
    L = Look(rng, M, "stone", "tiles_dark")
    block(L, 0.10, 0.10, 0.92, 1.02, 1, "gx", rh=0.27, gaps=[("+y", 0.3, 0.75), ("+x", 0.1, 1.1)])
    lib.door(0.50, 1.02, 0.19, 0.33, "+y")
    furnace(1.42, 0.55, 0.22, 0.86, M)
    furnace(1.84, 0.34, 0.12, 0.52, M)
    # Blasebälge mit Düse
    for (x, y, tx, ty) in [(1.08, 0.66, 1.20, 0.60), (1.80, 0.86, 1.62, 0.70)]:
        lib.box(x - 0.10, y - 0.07, 0.05, x + 0.10, y + 0.07, 0.085, M["wood"], bevel=0.008)
        lib.blob(x, y, 0.12, 0.095, M["leather"], ry=0.068, rz=0.05, disp=0.04, subdiv=3)
        lib.box(x - 0.10, y - 0.06, 0.155, x + 0.10, y + 0.06, 0.172, M["wood_light"], bevel=0.005)
        limb((x, y, 0.09), (tx, ty, 0.09), 0.014, M["iron"], 0.010)
    # Erz, Kohle, Schlacke, Barrenstapel
    heap(0.20, 1.18, 0.10, 0.09, M["rock_ore"], rng, 22, 0.030)
    heap(1.12, 0.20, 0.11, 0.10, M["charcoal"], rng, 26, 0.024)
    for k in range(12):
        lib.blob(1.62 + rng.uniform(-0.10, 0.12), 1.16 + rng.uniform(-0.07, 0.07), 0.01, rng.uniform(0.02, 0.04), M["charcoal" if k % 3 else "iron"], disp=0.6, subdiv=1, seed=k % 9)
    for r in range(3):
        for k in range(5 - r):
            lib.box(1.02 + k * 0.060 + r * 0.030, 1.74, r * 0.030, 1.066 + k * 0.060 + r * 0.030, 1.92, 0.026 + r * 0.030, M["iron"], bevel=0.004)
    trough(1.72, 1.32, 1.94, 1.46, M, 0.11)
    for k in range(3):       # Schürstangen
        limb((0.98 + k * 0.03, 1.08, 0.0), (0.945 + k * 0.012, 0.98, 0.42), 0.006, M["iron"], 0.006)
    chips(1.42, 1.10, 0.25, 40, M["charcoal"], rng, 0.009)


def sheep_farm(rng, M):
    lib.ground_plane(0.0, 0.0, 3.0, 3.0, M["dirt"])
    farmhouse(M)
    lib.ground_plane(1.08, 0.12, 2.90, 2.90, M["lawn"], z=0.004)
    lib.ground_plane(0.12, 1.24, 1.08, 2.90, M["lawn"], z=0.004)
    lawn(1.10, 0.14, 2.88, 2.88, M, rng, 900)
    lawn(0.14, 1.26, 1.10, 2.88, M, rng, 420)
    fence([(1.06, 0.10), (2.92, 0.10), (2.92, 2.92), (0.10, 2.92), (0.10, 1.22), (0.70, 1.22)], M, h=0.15)
    fence([(1.06, 1.22), (1.06, 0.10)], M, h=0.15)
    # Unterstand mit Heu, Raufe und Tränke
    x0, y0, x1, y1 = 1.90, 0.18, 2.78, 0.58
    posts((x0, y0, x1, y1), 0.36, M)
    lib.box(x0, y0 - 0.012, 0, x1, y0 + 0.012, 0.34, M["wood"], bevel=0)
    lib.gable_roof(x0 - 0.02, y0 - 0.03, x1 + 0.02, y1 + 0.02, 0.36, 0.20, M["straw"], axis="x", gable_mat=M["wood"])
    for k in range(3):
        lib.blob(2.08 + k * 0.26, 0.36, 0.0, 0.12, M["straw"], rz=0.13, disp=0.2, subdiv=3, seed=k)
    trough(1.24, 2.70, 1.72, 2.82, M, 0.07)
    lib.box(2.10, 2.66, 0.06, 2.62, 2.80, 0.08, M["wood_dark"], bevel=0)
    lib.blob(2.36, 2.73, 0.11, 0.22, M["straw"], ry=0.07, rz=0.07, disp=0.25, subdiv=3)
    for x in (2.10, 2.36, 2.62):
        limb((x, 2.64, 0), (x, 2.70, 0.22), 0.010, M["wood"], 0.009)
        limb((x, 2.82, 0), (x, 2.76, 0.22), 0.010, M["wood"], 0.009)
    # Schurplatz vor dem Hof: Bank und Körbe voller Vlies
    fl = wool(M)
    lib.box(0.40, 1.02, 0.07, 0.60, 1.10, 0.09, M["wood_light"], bevel=0.003)
    for (x, y) in [(0.18, 1.02), (0.28, 1.08)]:
        basket(x, y, M, None, 1.3)
        for q in range(4):
            lib.blob(x + 0.025 * math.cos(q * 1.6), y + 0.025 * math.sin(q * 1.6), 0.10, 0.042, fl, rz=0.034, disp=0.4, subdiv=2, seed=q)
    lib.flowers(1.3, 1.4, 2.7, 2.5, 26, 0.06, rng, ["white", "yellow"])


CATALOG = {
    "mill": (mill, 2), "bakery": (bakery, 2), "weaver": (weaver, 2), "fullery": (fullery, 2), "charcoal_kiln": (charcoal_kiln, 2), "smelter": (smelter, 2),
    "sheep_farm": (sheep_farm, 3),
}
