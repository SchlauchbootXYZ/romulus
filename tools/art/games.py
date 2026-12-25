"""Sportstätten (Ballspielplatz, Palaestra, Stadion, Circus) und das Publikum auf den Rängen.

Das Publikum liegt als eigene Bildfolge über dem Gebäude (Schlüssel <Gebäude>_crowd, je Ausrichtung _r1 … _r3):
Das Gebäude selbst ist dabei nur Aussparung, verdeckte Zuschauer fehlen also von allein."""
import math
import os
import random
import numpy as np
import bpy
from mathutils import Matrix, Vector
from PIL import Image
import lib
import walkers
from walkers import Rig, person, TAU
from buildings import (figure, bench, potted_plant, cypress_small, fountain, amphora, lawn, limb, horse)

CROWD_FRAMES = 4
PARTS = {}      # Bauteile des Circus, die eigene Ebenen bekommen (siehe render_layers)


class part:
    """Merkt sich alle Objekte, die im with-Block entstehen."""

    def __init__(self, name):
        self.name = name

    def __enter__(self):
        self.before = set(bpy.data.collections[lib.ASSET_COLLECTION].objects)

    def __exit__(self, *_):
        PARTS[self.name] = [o for o in bpy.data.collections[lib.ASSET_COLLECTION].objects if o not in self.before]


# ================================================================ Bausteine
def sand(M, x0, y0, x1, y1, z=0.006, color=(0.84, 0.73, 0.52), name="court_sand"):
    lib.ground_plane(x0, y0, x1, y1, lib.mat(name, color, noise=0.16, scale=14, bump=0.3), z=z)


def disc(cx, cy, r, z, material, seg=48):
    lib.mesh("disc", [(cx + math.cos(TAU * i / seg) * r, cy + math.sin(TAU * i / seg) * r, z) for i in range(seg)], [tuple(range(seg))], material, recalc=False)


def curb(x0, y0, x1, y1, M, w=0.05, h=0.06, m="marble"):
    """Niedrige Einfassung um ein Rechteck."""
    for (a, b, c, d) in ((x0, y0, x1, y0 + w), (x0, y1 - w, x1, y1), (x0, y0 + w, x0 + w, y1 - w), (x1 - w, y0 + w, x1, y1 - w)):
        lib.box(a, b, 0, c, d, h, M[m], bevel=0.006)


def portico(x0, y0, x1, y1, M, side, h=0.52, gap=0.30, wall="plaster_red"):
    """Säulenhalle mit Rückwand und Pultdach; side = Seite, zu der sie offen ist (+x oder +y)."""
    if side == "+y":
        lib.box(x0, y0, 0, x1, y0 + 0.06, h + 0.205, M[wall])
        lib.columns_row(x0 + 0.06, y1 - 0.05, x1 - 0.06, y1 - 0.05, max(2, round((x1 - x0) / gap)), 0.03, h - 0.03, 0.032, M["marble"])
        lib.box(x0, y1 - 0.09, h, x1, y1 - 0.01, h + 0.05, M["marble"], bevel=0.005)
        v = [(x0 - 0.02, y0 - 0.03, h + 0.24), (x1 + 0.02, y0 - 0.03, h + 0.24), (x1 + 0.02, y1 + 0.03, h + 0.05), (x0 - 0.02, y1 + 0.03, h + 0.05)]
    else:
        lib.box(x0, y0, 0, x0 + 0.06, y1, h + 0.205, M[wall])
        lib.columns_row(x1 - 0.05, y0 + 0.06, x1 - 0.05, y1 - 0.06, max(2, round((y1 - y0) / gap)), 0.03, h - 0.03, 0.032, M["marble"])
        lib.box(x1 - 0.09, y0, h, x1 - 0.01, y1, h + 0.05, M["marble"], bevel=0.005)
        v = [(x0 - 0.03, y0 - 0.02, h + 0.24), (x0 - 0.03, y1 + 0.02, h + 0.24), (x1 + 0.03, y1 + 0.02, h + 0.05), (x1 + 0.03, y0 - 0.02, h + 0.05)]
    lib.box(x0, y0, 0, x1, y1, 0.03, M["marble"], bevel=0.005)
    lib.mesh("roof", v, [(0, 1, 2, 3)], M["tiles"], recalc=False)
    # Stirnmauer am freien Ende
    hb, hf = h + 0.215, h + 0.062
    if side == "+y":
        lib.end_wall([(x1 - 0.06, y0, hb), (x1 - 0.06, y1, hf), (x1, y1, hf), (x1, y0, hb)], 0.0, M[wall])
    else:
        lib.end_wall([(x0, y1 - 0.06, hb), (x1, y1 - 0.06, hf), (x1, y1, hf), (x0, y1, hb)], 0.0, M[wall])


def horseshoe(xl, xr, cy, r, n=28):
    """U-förmige Linie: gerade von xl nach xr, Bogen, zurück. Liefert [(x, y, nx, ny)], Normale nach außen."""
    pts = [(xl + (xr - xl) * i / n, cy + r, 0.0, 1.0) for i in range(n)]
    pts += [(xr + math.sin(math.pi * i / n) * r, cy + math.cos(math.pi * i / n) * r, math.sin(math.pi * i / n), math.cos(math.pi * i / n)) for i in range(n + 1)]
    pts += [(xr + (xl - xr) * i / n, cy - r, 0.0, -1.0) for i in range(1, n + 1)]
    return pts


def stands(xl, xr, cy, r, rows, d, h0, h, mats, outer):
    """Sitzreihen entlang der U-Form: Reihe k hat Tiefe d und liegt auf h0 + k·h."""
    base = horseshoe(xl, xr, cy, r)
    for k in range(rows + 1):
        top = h0 + k * h if k < rows else h0 + rows * h + 0.09
        bottom = 0.0 if k == 0 else h0 + (k - 1) * h
        depth = d if k < rows else 0.07       # außen eine Brüstung
        v, f = [], []
        for (x, y, nx, ny) in base:
            a, b = k * d, k * d + depth
            v += [(x + nx * a, y + ny * a, bottom), (x + nx * a, y + ny * a, top), (x + nx * b, y + ny * b, top), (x + nx * b, y + ny * b, 0.0)]
        for i in range(len(base) - 1):
            for q in range(3 if k == rows else 2):
                f.append((i * 4 + q, i * 4 + 4 + q, i * 4 + 5 + q, i * 4 + 1 + q))
        # Stirnseiten bis zum Boden schließen, sonst sieht man unter die Ränge
        for (x, y, nx, ny) in (base[0], base[-1]):
            q = len(v)
            v += [(x + nx * a, y + ny * a, 0.0), (x + nx * a, y + ny * a, top), (x + nx * b, y + ny * b, top), (x + nx * b, y + ny * b, 0.0)]
            f.append((q, q + 1, q + 2, q + 3))
        lib.mesh("stand", v, f, outer if k == rows else mats[k % len(mats)])


def stand_seats(xl, xr, cy, r, rows, d, h0, h, step=0.150):
    """Sitzplätze zu stands(): (x, y, z der Füße, Blickwinkel, Sitzhöhe)."""
    out = []
    for k in range(rows):
        a = k * d + 0.055
        line = horseshoe(xl, xr, cy, r, 200)
        run = 0.0
        for i in range(1, len(line)):
            (x0, y0, ax, ay), (x1, y1, nx, ny) = line[i - 1], line[i]
            x, y = x1 + nx * a, y1 + ny * a
            run += math.hypot(x - x0 - ax * a, y - y0 - ay * a)
            if run >= step:
                run = 0.0
                out.append((x, y, h0 + (k - 1) * h, math.atan2(-ny, -nx), h))
    return out


# ================================================================ Gebäude
def ball_court(rng, M):
    """Ballspielplatz 2×2: Sandplatz mit Laube, Bänken und Korb voller Bälle."""
    lib.ground_plane(0.0, 0.0, 2.0, 2.0, M["paving"])
    sand(M, 0.22, 0.50, 1.86, 1.86)
    curb(0.17, 0.45, 1.91, 1.91, M, 0.05, 0.05, "travertine")
    for t in (0.0, 1.0):
        lib.box(0.22, 1.17 - 0.01, 0.0, 1.86, 1.17 + 0.01, 0.009, M["marble"], bevel=0)
    # Laube mit Weinranken
    for x in (0.25, 0.75, 1.25, 1.75):
        for y in (0.10, 0.36):
            lib.box(x - 0.018, y - 0.018, 0, x + 0.018, y + 0.018, 0.46, M["wood"], bevel=0.003)
    for x in np.linspace(0.18, 1.82, 13):
        lib.box(x - 0.010, 0.05, 0.47, x + 0.010, 0.41, 0.485, M["wood_light"], bevel=0)
    for y in (0.10, 0.36):
        lib.box(0.18, y - 0.014, 0.455, 1.82, y + 0.014, 0.475, M["wood"], bevel=0)
    for i in range(7):
        lib.blob(0.28 + i * 0.25, 0.22 + 0.05 * (i % 2), 0.50, 0.12, M["foliage" if i % 2 else "foliage_light"], rz=0.035, disp=0.2, seed=i)
    bench(0.55, 0.24, M)
    bench(1.45, 0.24, M)
    lib.cylinder(1.0, 0.25, 0, 0.09, 0.07, M["straw"], r_top=0.09, seg=16)
    for i in range(6):
        lib.sphere(1.0 + math.cos(i * 1.1) * 0.045, 0.25 + math.sin(i * 1.1) * 0.045, 0.10, 0.032, M[["canvas_red", "cloth_white", "cloth_yellow"][i % 3]])
    potted_plant(0.09, 1.88, M)
    potted_plant(1.92, 0.12, M)


def palaestra(rng, M):
    """Palaestra 3×3: Übungshof mit Säulenhallen, Ringplatz, Hanteln und Waschbecken."""
    lib.ground_plane(0.0, 0.0, 3.0, 3.0, M["travertine"])
    portico(0.06, 0.06, 2.94, 0.56, M, "+y")
    portico(0.06, 0.06, 0.56, 2.94, M, "+x")
    import monuments
    monuments.hall_front(0.06, 0.0, 0.06, 2.94, 0.68, 7, M, rear=7, x_end=2.94)
    sand(M, 0.66, 0.66, 2.90, 2.90)
    curb(0.61, 0.61, 2.95, 2.95, M, 0.05, 0.045)
    disc(1.36, 1.36, 0.47, 0.010, M["marble"])
    disc(1.36, 1.36, 0.44, 0.012, lib.mat("ring_sand", (0.70, 0.54, 0.34), noise=0.2, scale=18, bump=0.4))
    # Sprunggrube
    lib.box(2.10, 0.78, 0, 2.70, 1.10, 0.02, M["wood"], bevel=0.004)
    sand(M, 2.13, 0.81, 2.67, 1.07, 0.024, (0.93, 0.84, 0.66), "pit_sand")
    # Hanteln und Disken
    lib.box(0.72, 2.20, 0, 0.92, 2.62, 0.10, M["wood_light"])
    for i in range(4):
        y = 2.26 + i * 0.10
        limb((0.76, y, 0.125), (0.88, y, 0.125), 0.010, M["iron"])
        for x in (0.76, 0.88):
            lib.sphere(x, y, 0.125, 0.024, M["iron"], seg=10)
    for i in range(3):
        lib.cylinder(0.80, 2.72 + i * 0.012, 0.0 + i * 0.012, 0.012 + i * 0.012, 0.055, M["bronze"], seg=20)
    # Ölgefäße und Waschbecken
    for i in range(4):
        amphora(1.0 + i * 0.09, 0.30 + 0.03 * (i % 2), M)
    lib.cylinder(2.68, 2.70, 0, 0.16, 0.05, M["marble"], seg=16)
    lib.cylinder(2.68, 2.70, 0.14, 0.20, 0.08, M["marble"], seg=28, r_top=0.15)
    lib.cylinder(2.68, 2.70, 0.185, 0.203, 0.135, M["water"], seg=28)
    # Siegerstandbild
    lib.box(2.62, 1.52, 0, 2.82, 1.72, 0.22, M["marble"])
    figure(2.72, 1.62, 0.22, M, s=1.25)
    bench(1.7, 0.42, M)
    bench(2.4, 0.42, M)
    bench(0.42, 1.8, M, "y")


STADIUM = dict(xl=0.30, xr=2.02, cy=2.0, r=1.17, rows=4, d=0.145, h0=0.10, h=0.085)
CIRCUS = dict(xl=0.50, xr=3.02, cy=1.95, r=1.22, rows=4, d=0.140, h0=0.12, h=0.090)


def stadium(rng, M):
    """Stadion 4×4: Laufbahn mit Rasenmitte, umgeben von einem Hufeisen aus Sitzstufen."""
    s = STADIUM
    lib.ground_plane(0.0, 0.0, 4.0, 4.0, M["paving"])
    track = lib.mat("track", (0.74, 0.46, 0.30), noise=0.16, scale=16, bump=0.3)
    v = [(x, y, 0.008) for (x, y, _a, _b) in horseshoe(s["xl"] - 0.18, s["xr"], s["cy"], s["r"])]
    lib.mesh("track", v, [tuple(range(len(v)))], track, recalc=False)
    # Bahnmarkierungen
    for r in (0.72, 0.87, 1.02):
        lv, f = [], []
        pts = horseshoe(1.22, s["xr"], s["cy"], r)
        pts += [(1.22 - math.sin(math.pi * i / 28) * r * 0.98, s["cy"] - math.cos(math.pi * i / 28) * r, -math.sin(math.pi * i / 28), -math.cos(math.pi * i / 28)) for i in range(1, 29)]
        for (x, y, nx, ny) in pts:
            lv += [(x, y, 0.012), (x + nx * 0.011, y + ny * 0.011, 0.012)]
        for i in range(len(pts) - 1):
            f.append((i * 2, i * 2 + 1, i * 2 + 3, i * 2 + 2))
        lib.mesh("lane", lv, f, M["marble"], recalc=False)
    # Rasenmitte
    pts = [(x, y, 0.012) for (x, y, _a, _b) in horseshoe(1.22, s["xr"], s["cy"], 0.60)]
    pts += [(1.22 - math.sin(math.pi * i / 20) * 0.60, s["cy"] - math.cos(math.pi * i / 20) * 0.60, 0.012) for i in range(1, 20)]
    lib.mesh("infield", pts, [tuple(range(len(pts)))], M["lawn"], recalc=False)
    lib.stalks(1.22, s["cy"] - 0.56, s["xr"], s["cy"] + 0.56, 1500, 0.026, M["leaf_grass"], rng, width=0.010)
    disc(1.30, 2.0, 0.17, 0.020, M["marble"])
    disc(1.30, 2.0, 0.15, 0.024, track)
    stands(**s, mats=[M["travertine"], M["marble"]], outer=M["travertine"])
    # Start- und Zielpfosten am offenen Ende
    for y in (1.02, 1.28, 2.72, 2.98):
        lib.box(0.26, y - 0.03, 0, 0.32, y + 0.03, 0.34, M["marble"], bevel=0.006)
        lib.sphere(0.29, y, 0.375, 0.035, M["gold"])
    lib.box(0.28, 1.28, 0.30, 0.30, 2.72, 0.32, M["canvas_red"], bevel=0)
    for y in (1.7, 2.3):
        lib.box(0.05, y - 0.10, 0, 0.25, y + 0.10, 0.18, M["marble"])
        figure(0.15, y, 0.18, M, s=1.2)
    # Fahnen und Zypressen außen
    for (x, y, c) in ((0.45, 0.10, "canvas_red"), (1.35, 0.10, "cloth_yellow"), (2.2, 0.10, "canvas_red"), (0.45, 3.90, "canvas_red"), (1.35, 3.90, "cloth_yellow"), (2.2, 3.90, "canvas_red")):
        flag(x, y, 0.95, M, c)
    for (x, y) in ((3.80, 0.22), (3.80, 3.78), (3.42, 0.14), (3.42, 3.86)):
        cypress_small(x, y, M, 0.75)


def flag(x, y, h, M, cloth):
    lib.cylinder(x, y, 0, h, 0.012, M["wood"], seg=8)
    lib.sphere(x, y, h + 0.012, 0.020, M["gold"], seg=10)
    n = 7
    v = [(x + 0.012 + 0.22 * i / n, y + 0.018 * math.sin(i * 1.3), z - 0.03 * i / n) for z in (h - 0.02, h - 0.17) for i in range(n + 1)]
    lib.mesh("banner", v, [(i, i + 1, n + 2 + i, n + 1 + i) for i in range(n)], M[cloth], smooth=True, recalc=False)


def _spina(M, cy):
    """Mittelstreifen: Sockel, Obelisk, Rundenzähler, Standbilder, Wendesäulen."""
    x0, x1 = 1.45, 3.02
    lib.box(x0, cy - 0.13, 0, x1, cy + 0.13, 0.10, M["marble"])
    lib.box(x0 + 0.05, cy - 0.09, 0.09, x1 - 0.05, cy + 0.09, 0.115, M["water"], bevel=0)
    mid = (x0 + x1) / 2
    lib.box(mid - 0.10, cy - 0.10, 0.10, mid + 0.10, cy + 0.10, 0.24, M["marble"])
    ob = [(mid + sx * q, cy + sy * q, z) for (q, z) in ((0.055, 0.24), (0.036, 1.02)) for (sx, sy) in ((-1, -1), (1, -1), (1, 1), (-1, 1))] + [(mid, cy, 1.10)]
    lib.mesh("obelisk", ob, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 8), (5, 6, 8), (6, 7, 8), (7, 4, 8)], lib.mat("granite", (0.72, 0.45, 0.36), rough=0.4, noise=0.3, scale=60))
    lib.sphere(mid, cy, 1.12, 0.028, M["gold"])
    for x in (mid - 0.42, mid + 0.42):
        for y in (-0.05, 0.05):
            lib.cylinder(x - 0.11, cy + y, 0.10, 0.36, 0.013, M["marble"], seg=10)
            lib.cylinder(x + 0.11, cy + y, 0.10, 0.36, 0.013, M["marble"], seg=10)
        lib.box(x - 0.14, cy - 0.07, 0.36, x + 0.14, cy + 0.07, 0.385, M["marble"], bevel=0.004)
        for i in range(4):
            lib.sphere(x - 0.10 + i * 0.067, cy, 0.415, 0.024, M["gold" if x > mid else "marble"], rz=0.032, seg=10)
    figure(mid - 0.20, cy, 0.115, M, s=0.95)
    figure(mid + 0.20, cy, 0.115, M, "marble", s=0.95)
    for x in (x0 - 0.10, x1 + 0.10):
        lib.cylinder(x, cy, 0, 0.09, 0.11, M["marble"], seg=20)
        for (dx, dy) in ((0.045, 0), (-0.03, 0.04), (-0.03, -0.04)):
            lib.cone(x + dx, cy + dy, 0.09, 0.36, 0.033, M["gold"], seg=12)



def _gates(M, cy):
    """Startboxen (Carceres) mit Bögen und Attika."""
    lib.box(0.10, cy - 1.22, 0, 0.42, cy + 1.22, 0.42, M["travertine"])
    lib.box(0.07, cy - 1.25, 0.42, 0.45, cy + 1.25, 0.47, M["marble"], bevel=0.006)
    for i in range(8):
        y = cy - 1.05 + i * 0.30
        for (x, face) in ((0.42, "+x"), (0.10, "-x")):
            lib.wall_box(x, y, -0.085, 0.085, 0.0, 0.006, 0.0, 0.29, face, M["wood_dark"])
        lib.box(0.42, y - 0.115, 0, 0.45, y - 0.095, 0.40, M["marble"], bevel=0)
        lib.box(0.42, y + 0.095, 0, 0.45, y + 0.115, 0.40, M["marble"], bevel=0)
    horse(0.26, cy, 0.47, M["gold"], s=0.55)



def _imperial_box(M):
    """Kaiserloge auf der Rückseite."""
    px, py = 2.30, 0.20
    lib.box(px - 0.28, py - 0.14, 0, px + 0.28, py + 0.24, 0.52, M["marble"])
    for x in (px - 0.24, px, px + 0.24):
        for y in (py - 0.10, py + 0.20):
            lib.cylinder(x, y, 0.52, 0.86, 0.020, M["marble"], seg=12)
    lib.box(px - 0.30, py - 0.16, 0.86, px + 0.30, py + 0.26, 0.91, M["marble"], bevel=0.005)
    lib.gable_roof(px - 0.29, py - 0.15, px + 0.29, py + 0.25, 0.91, 0.14, M["tiles"], axis="y", over=0.02, gable_mat=M["marble"])
    lib.box(px - 0.27, py + 0.24, 0.40, px + 0.27, py + 0.255, 0.60, M["canvas_red"], bevel=0)



def circus(rng, M):
    """Circus 5×5: Wagenrennbahn mit Spina, Startboxen, Kaiserloge und belebtem Vorplatz."""
    s = CIRCUS
    cy = s["cy"]
    lib.ground_plane(0.0, 0.0, 5.0, 5.0, M["paving"])
    v = [(x, y, 0.008) for (x, y, _a, _b) in horseshoe(s["xl"] - 0.05, s["xr"], cy, s["r"] + 0.01)]
    lib.mesh("track", v, [tuple(range(len(v)))], lib.mat("circus_sand", (0.86, 0.74, 0.52), noise=0.2, scale=10, bump=0.45), recalc=False)
    stands(**s, mats=[M["marble"], M["travertine"]], outer=M["brick"])
    with part("spina"):
        _spina(M, cy)
    with part("gates"):
        _gates(M, cy)
    with part("box"):
        _imperial_box(M)
    for (x, c) in ((0.75, "canvas_red"), (1.35, "cloth_white"), (3.05, "cloth_green"), (3.70, "cloth_blue")):
        flag(x, 0.10 if x < 3.5 else 0.30, 1.0, M, c)
        flag(x, 3.80 if x < 3.5 else 3.60, 1.0, M, c)
    # Vorplatz: Siegerdenkmal, Buden, Bäume, Brunnen
    lib.box(2.20, 4.20, 0, 2.80, 4.60, 0.26, M["marble"])
    lib.box(2.17, 4.17, 0.24, 2.83, 4.63, 0.29, M["marble"], bevel=0.006)
    for k in range(4):
        horse(2.58, 4.26 + k * 0.095, 0.29, M["bronze"], s=0.62)
    lib.box(2.26, 4.33, 0.33, 2.38, 4.50, 0.46, M["gold"])
    figure(2.31, 4.41, 0.36, M, "gold", s=1.0)
    for (x, c) in ((0.75, "canvas_red"), (1.45, "cloth_blue"), (3.55, "cloth_yellow")):
        for (dx, dy) in ((-0.25, -0.17), (0.25, -0.17), (-0.25, 0.17), (0.25, 0.17)):
            lib.box(x + dx - 0.012, 4.45 + dy - 0.012, 0, x + dx + 0.012, 4.45 + dy + 0.012, 0.42, M["wood"], bevel=0)
        lib.mesh("awning", [(x - 0.30, 4.22, 0.50), (x + 0.30, 4.22, 0.50), (x + 0.30, 4.69, 0.40), (x - 0.30, 4.69, 0.40)], [(0, 1, 2, 3)], M[c], recalc=False)
        lib.box(x - 0.22, 4.40, 0, x + 0.22, 4.56, 0.19, M["wood_light"])
        for i in range(5):
            lib.sphere(x - 0.17 + i * 0.085, 4.48, 0.215, 0.032, M[["terracotta", "cloth_yellow", "cabbage_fruit"][i % 3]], seg=10)
    fountain(4.40, 4.42, 0.27, M)
    for (x, y) in ((4.80, 3.72), (4.82, 0.28), (4.50, 0.16), (4.84, 4.86), (0.20, 4.84), (4.46, 3.86)):
        cypress_small(x, y, M, 0.8)


def catalog():
    return {"ball_court": (ball_court, 2), "palaestra": (palaestra, 3), "stadium": (stadium, 4), "circus": (circus, 5)}


# ================================================================ Publikum
def theater_seats():
    out = []
    for r in range(1, 7):
        rad = 0.7 + r * 0.25 + 0.06
        n = int(rad * math.radians(92) / 0.150)
        for i in range(n):
            a = 179 + 92 * (i + 0.5) / n
            if min(abs(a - 200), abs(a - 250)) * rad < 4.0:
                continue    # Treppen frei lassen
            a = math.radians(a)
            out.append((2.55 + math.cos(a) * rad, 2.55 + math.sin(a) * rad, 0.08 + (r - 1) * 0.11, a + math.pi, 0.11))
    return out


def amphitheater_seats():
    out = []
    for r in range(6):
        f = 1.0 - (r + 1) * 0.09 + 0.032
        n = int(math.pi * (1.85 + 1.55) * f / 0.150)
        for i in range(n):
            a = TAU * (i + 0.5 * (r % 2)) / n
            x, y = math.cos(a) * 1.85 * f, math.sin(a) * 1.55 * f
            out.append((2.0 + x, 2.0 + y, 1.0 - (r + 1) * 0.15, math.atan2(-y, -x), 0.15))
    return out


SEATS = {"theater": (theater_seats, 0.80), "amphitheater": (amphitheater_seats, 0.86), "stadium": (lambda: stand_seats(**STADIUM), 0.62), "circus": (lambda: stand_seats(**CIRCUS), 0.86)}

LOOKS = [dict(cloth="cloth_white"), dict(cloth="ochre", skin="skin_dark"), dict(cloth="cloth_white", sash="cloth_purple", hair_mat="hair_grey"), dict(cloth="canvas_red", hair_mat="hair_red"),
         dict(cloth="cloth_yellow", hair="bun"), dict(cloth="cloth_blue", hair="bun", sash="cloth_white"), dict(cloth="grey", beard=True), dict(cloth="cloth_green"),
         dict(cloth="brown", hair="hat"), dict(cloth="cloth_white", sash="canvas_red", hair_mat="hair_red")]
# Haltungen: ruhig, vorgebeugt, klatschend, jubelnd
POSES = [(((0.12, -0.04, 0.0), (0.12, 0.04, 0.0)), 0.04), (((0.13, -0.06, 0.03), (0.10, 0.05, 0.0)), 0.20), (((0.13, -0.015, 0.15), (0.13, 0.015, 0.14)), 0.08), (((0.05, -0.12, 0.40), (0.05, 0.12, 0.39)), 0.0)]
# Abfolge der Haltungen über die vier Bilder
MOODS = [(0, 0, 0, 0), (0, 0, 1, 1), (0, 2, 0, 2), (3, 0, 0, 3), (0, 3, 3, 0), (1, 1, 1, 0), (2, 0, 2, 0), (0, 0, 0, 0)]


def _spectators(M, seat_h):
    """Ein zusammengefasstes Netz je Aussehen und Haltung, im Ursprung, Blick nach +x."""
    out = {}
    coll = bpy.data.collections[lib.ASSET_COLLECTION]
    for i, look in enumerate(LOOKS):
        for p, (hands, lean) in enumerate(POSES):
            before = set(coll.objects)
            hip = seat_h / walkers_scale() + 0.018
            hs = tuple((f, r, hip + 0.055 + z) for (f, r, z) in hands)
            person(M, 0, rig=Rig(s=walkers_scale()), feet=((0.125, -0.036), (0.120, 0.036)), squat=0.293 - hip, hands=hs, lean=lean, **look)
            parts = [o for o in coll.objects if o not in before]
            verts, faces, mats, idx, base = [], [], [], [], 0
            for o in parts:
                me = o.data
                if me.materials[0] not in mats:
                    mats.append(me.materials[0])
                verts += [tuple(v.co) for v in me.vertices]
                faces += [tuple(base + q for q in f.vertices) for f in me.polygons]
                idx += [mats.index(me.materials[0])] * len(me.polygons)
                base += len(me.vertices)
                bpy.data.objects.remove(o, do_unlink=True)
            me = bpy.data.meshes.new("spectator")
            me.from_pydata(verts, [], faces)
            for m in mats:
                me.materials.append(m)
            me.polygons.foreach_set("material_index", idx)
            me.polygons.foreach_set("use_smooth", [True] * len(faces))
            me.use_fake_user = True
            me.update()
            out[i, p] = me
    return out


def walkers_scale():
    return 0.78     # wie PEOPLE_SCALE im Spiel


def render_crowd(key, fn, size, out_dir, manifest):
    seats, fill = SEATS[key]
    seats = seats()
    rng = random.Random(len(seats))
    M = {**walkers.clothing()}
    meshes = _spectators(M, seats[0][4])
    coll = bpy.data.collections[lib.ASSET_COLLECTION]
    fn(random.Random(len(key) * 17 + ord(key[0])), lib.M())
    for o in coll.objects:
        o.is_holdout = True
    people = []
    for (x, y, z, a, _h) in seats:
        if rng.random() > fill:
            continue
        look, mood = rng.randrange(len(LOOKS)), MOODS[rng.randrange(len(MOODS))]
        o = bpy.data.objects.new("spectator", meshes[look, 0])
        o.matrix_world = Matrix.Translation(Vector(lib.g2b(x, y, z))) @ Matrix.Rotation(-(a + rng.uniform(-0.25, 0.25)), 4, "Z") @ Matrix.Scale(rng.uniform(0.94, 1.05), 4)
        coll.objects.link(o)
        people.append((o, look, mood))
    bpy.context.view_layer.update()
    tmp = out_dir + "_tmp_%s_crowd.png" % key
    for r in range(4):
        if key == "amphitheater":
            # Die vorderen Ränge bleiben leer: Ihre Köpfe würden über den Mauerrand ragen und die Arena verdecken
            for (o, _l, _m) in people:
                d = o.matrix_world.translation - Vector(lib.g2b(size / 2, size / 2, 0))
                o.hide_render = d.x - d.y > 1.15
        frames, forms, anchor = [], [], None
        for f in range(CROWD_FRAMES):
            for (o, look, mood) in people:
                o.data = meshes[look, mood[f]]
            # feste Bildgrenzen, damit alle Bilder deckungsgleich sind
            anchor, _ = lib.render(tmp, (size, size), shadow=False, extra_bounds=[(0, 0, 1.7), (size, size, 1.7), (-0.3, -0.3, 0), (size + 0.3, size + 0.3, 0)])
            if lib.HD:
                frames.append((Image.fromarray(lib.HD.color, "RGBA"), anchor))
                forms.append(Image.fromarray(lib.HD.form, "RGBA"))
                continue
            frames.append((Image.open(tmp).convert("RGBA"), anchor))
        k = key + "_crowd" + ("" if r == 0 else "_r%d" % r)
        boxes = [im.getchannel("A").point(lambda v: 255 if v > 3 else 0).getbbox() for im, _ in frames]
        b = (min(q[0] for q in boxes), min(q[1] for q in boxes), max(q[2] for q in boxes), max(q[3] for q in boxes))
        if lib.HD:      # gerade Grenzen, das Formbild ist halb so groß
            b = tuple(v // 2 * 2 for v in b[:2]) + tuple((v + 1) // 2 * 2 for v in b[2:])
        fw, fh = b[2] - b[0], b[3] - b[1]
        sheet = Image.new("RGBA", (fw * CROWD_FRAMES, fh), (0, 0, 0, 0))
        for i, (im, a) in enumerate(frames):
            assert a == anchor and im.size == frames[0][0].size
            sheet.paste(im.crop(b), (i * fw, 0))
        if forms:
            form = Image.new("RGBA", (fw * CROWD_FRAMES // 2, fh // 2))
            for i, im in enumerate(forms):
                form.paste(im.crop(tuple(v // 2 for v in b)), (i * fw // 2, 0))
            form.save(out_dir + k + "_f.webp", lossless=True, quality=60, method=4, exact=True)
        sheet.save(out_dir + k + ".webp", quality=88, alpha_quality=95, method=5)
        manifest.add(k, k + ".webp", [round(anchor[0] - b[0], 2), round(anchor[1] - b[1], 2)], [fw * CROWD_FRAMES, fh], [size, size], frame=[fw, fh], frames=CROWD_FRAMES)
        lib.rotate_all(90, size / 2, size / 2)
    if not lib.HD:
        os.remove(tmp)
    for me in meshes.values():
        me.use_fake_user = False


def render_layers(out_dir, manifest):
    """Spina und vorn liegende Aufbauten des Circus als eigene Bilder: Die Gespanne fahren dahinter vorbei."""
    size = 5
    coll = bpy.data.collections[lib.ASSET_COLLECTION]
    # nach r Vierteldrehungen steht die Loge (-y) bei 2 und 3 vorn, die Startboxen (-x) bei 1 und 2
    for r in range(4):
        front = (PARTS["box"] if r in (2, 3) else []) + (PARTS["gates"] if r in (1, 2) else [])
        for name, group in (("spina", PARTS["spina"]), ("front", front)):
            if not group:
                continue
            for o in coll.objects:
                o.visible_camera = o in group
            k = "circus_%s%s" % (name, "" if r == 0 else "_r%d" % r)
            anchor, sz = lib.render(out_dir + k + ".webp", (size, size), shadow=False)
            if lib.HD:
                manifest.add(k, k + ".webp", *(lib.HD.trim(k, anchor, sz) if anchor else (None, None)), [size, size])
                continue
            im = Image.open(out_dir + k + ".webp").convert("RGBA")
            b = im.getchannel("A").point(lambda v: 255 if v > 3 else 0).getbbox()
            im.crop(b).save(out_dir + k + ".webp", quality=92, alpha_quality=100, method=5)
            manifest.add(k, k + ".webp", [round(anchor[0] - b[0], 2), round(anchor[1] - b[1], 2)], [b[2] - b[0], b[3] - b[1]], [size, size])
        lib.rotate_all(90, size / 2, size / 2)


def render_all(out_dir, manifest, only=None):
    import buildings
    lib.set_resolution(3)
    lib.set_variant(0)
    M = lib.M()
    items = catalog()
    for key, (fn, size) in items.items():
        if only and not key.startswith(only):
            continue
        lib.clear()
        fn(random.Random(len(key) * 17 + ord(key[0])), M)
        lib.render_turned(out_dir, manifest, key, size)
        if key == "circus" and not lib.LIGHTS:
            render_layers(out_dir, manifest)
    if lib.LIGHTS or lib.RELIEF or lib.HD:      # Zuschauer in Ultra: hd_figures.py
        return
    scene = bpy.context.scene
    old = scene.cycles.samples
    scene.cycles.samples = 14
    for key in SEATS:
        if only and not (key + "_crowd").startswith(only):
            continue
        lib.clear()
        fn, size = items[key] if key in items else buildings.catalog()[key]
        render_crowd(key, fn, size, out_dir, manifest)
    scene.cycles.samples = old
