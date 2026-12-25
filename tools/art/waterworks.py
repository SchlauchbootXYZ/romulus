"""Wasserversorgung: Aquädukt in allen Anschlussformen, Schöpfwerk, Quellfassung und Nymphäum.

Ein Aquädukt-Feld kennt seine Nachbarn als Bitmaske: 1 = +x, 2 = +y, 4 = -x, 8 = -y (Reihenfolge wie Walker.DIRS).
Je Maske entstehen drei Bilder: aqueduct_<m> (trocken), aqueduct_<m>_w (Wasser in der Rinne) und
aqueduct_<m>_s (nur der Schlagschatten; er liegt im Spiel flach unter allen Objekten).
Nach hinten (-x, -y) ragt jeder Bogen um SEAM über sein Feld hinaus und blendet dort weich ein. Das Nachbarfeld liegt im Spiel
dahinter, so geht das Mauerwerk ohne Naht ineinander über.
"""
import math
import random

import bpy

import lib
from buildings import figure, limb
from houses import potted_plant
from nature import boulder

HALF = 0.13          # halbe Mauerdicke
TOP = 1.06           # Unterkante der Wasserrinne
SEAM = 0.10          # Breite der Überblendung ins Nachbarfeld; so weit reicht dort jeder Pfeiler
DIRS = [(1, 0), (0, 1), (-1, 0), (0, -1)]


def arch_wall(place, u0, u1, open0, open1, spring, z1, half, material, seg=16):
    """Mauerscheibe von u0 bis u1 mit Rundbogenöffnung open0..open1; place(u, d, z) setzt Punkte ins Modell."""
    r = (open1 - open0) / 2
    c = (open0 + open1) / 2
    arc = [(c - math.cos(math.pi * i / seg) * r, spring + math.sin(math.pi * i / seg) * r) for i in range(seg + 1)]
    # Pfeiler links und rechts, darüber ein Streifen je Bogenabschnitt: nur Vierecke, damit nichts flimmert
    quads = [[(u0, 0), (open0, 0), (open0, spring), (u0, spring)], [(open1, 0), (u1, 0), (u1, spring), (open1, spring)],
             [(u0, spring), (open0, spring), (open0, z1), (u0, z1)], [(open1, spring), (u1, spring), (u1, z1), (open1, z1)]]
    for (a, b) in zip(arc, arc[1:]):
        quads.append([a, b, (b[0], z1), (a[0], z1)])
    v, f = [], []

    def face(pts):
        f.append(tuple(range(len(v), len(v) + len(pts))))
        v.extend(pts)
    for q in quads:
        if q[1][0] - q[0][0] < 1e-6:
            continue
        face([place(u, half, z) for (u, z) in q])
        face([place(u, -half, z) for (u, z) in reversed(q)])
    # Laibung, Pfeilerinnenseiten, Stirnseiten, Oberseite
    inner = [(open0, 0)] + arc + [(open1, 0)]
    for (a, b) in zip(inner, inner[1:]):
        if abs(a[0] - b[0]) + abs(a[1] - b[1]) > 1e-6:
            face([place(a[0], half, a[1]), place(b[0], half, b[1]), place(b[0], -half, b[1]), place(a[0], -half, a[1])])
    for u in (u0, u1):
        face([place(u, -half, 0), place(u, half, 0), place(u, half, z1), place(u, -half, z1)])
    face([place(u0, -half, z1), place(u1, -half, z1), place(u1, half, z1), place(u0, half, z1)])
    lib.mesh("arch_wall", v, f, material)
    # Keilsteine als leicht vorstehender Ring auf beiden Seiten
    for side in (1, -1):
        for i in range(0, seg, 2):
            a0, a1 = math.pi * (i + 0.06) / seg, math.pi * (i + 1.94) / seg
            r2 = r + 0.055
            pts = [(c - math.cos(a0) * r, spring + math.sin(a0) * r), (c - math.cos(a1) * r, spring + math.sin(a1) * r),
                   (c - math.cos(a1) * r2, spring + math.sin(a1) * r2), (c - math.cos(a0) * r2, spring + math.sin(a0) * r2)]
            if r2 > (u1 - u0) / 2 + 0.01:
                continue
            v = [place(u, side * (half + 0.012), z) for (u, z) in pts] + [place(u, side * (half - 0.004), z) for (u, z) in pts]
            lib.mesh("voussoir", v, [(0, 1, 2, 3), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], lib.M()["travertine"])


def placer(d):
    dx, dy = d
    return lambda u, w, z: (0.5 + dx * u - dy * w, 0.5 + dy * u + dx * w, z)


def bar(place, u0, u1, w0, w1, z0, z1, material, bevel=0.0):
    a, b = place(u0, w0, z0), place(u1, w1, z1)
    lib.box(min(a[0], b[0]), min(a[1], b[1]), z0, max(a[0], b[0]), max(a[1], b[1]), z1, material, bevel=bevel)


def channel(place, u0, u1, M, wet, half=HALF, ledge=0.0):
    """Gesims und offene Rinne; ledge: so viel später beginnt das Gesims"""
    bar(place, u0 + ledge, u1, -half - 0.035, half + 0.035, TOP - 0.02, TOP + 0.035, M["travertine"])
    bar(place, u0, u1, -half, half, TOP + 0.03, TOP + 0.075, M["stone"])
    for s in (1, -1):
        bar(place, u0, u1, *sorted((s * half, s * (half - 0.045))), TOP + 0.03, TOP + 0.17, M["travertine"])
    if wet:
        bar(place, u0, u1, -half + 0.04, half - 0.04, TOP + 0.06, TOP + 0.135, M["water"])


def aqueduct(mask, wet, M, seam=SEAM):
    arms = [d for i, d in enumerate(DIRS) if mask >> i & 1]
    if mask in (5, 10):
        p = placer((1, 0) if mask == 5 else (0, 1))
        arch_wall(p, -0.5 - seam, 0.5, -0.36, 0.36, 0.56, TOP, HALF, M["travertine"])
        for s in (-1, 1):   # Kämpfergesims und Sockel an den halben Pfeilern
            u = sorted((s * (0.5 + (seam if s < 0 else 0)), s * 0.345))
            bar(p, *u, -HALF - 0.02, HALF + 0.02, 0.52, 0.565, M["travertine"])
            bar(p, *u, -HALF - 0.03, HALF + 0.03, 0, 0.09, M["stone"])
        channel(p, -0.5 - seam, 0.5, M, wet)
        return
    c = HALF + 0.03
    lib.box(0.5 - c, 0.5 - c, 0, 0.5 + c, 0.5 + c, TOP, M["travertine"])
    lib.box(0.5 - c - 0.03, 0.5 - c - 0.03, 0, 0.5 + c + 0.03, 0.5 + c + 0.03, 0.09, M["stone"])
    lib.box(0.5 - c - 0.02, 0.5 - c - 0.02, 0.6, 0.5 + c + 0.02, 0.5 + c + 0.02, 0.645, M["travertine"])
    for d in arms:
        p = placer(d)
        end = 0.5 + (seam if min(d) < 0 else 0)
        arch_wall(p, c - 0.01, end, c + 0.02, 0.40, 0.70, TOP, HALF, M["travertine"], seg=10)
        bar(p, 0.385, end, -HALF - 0.03, HALF + 0.03, 0, 0.09, M["stone"])
        channel(p, HALF, end, M, wet, ledge=0.035)   # stößt an das Verteilerbecken, ohne es zu durchdringen
    # Verteilerbecken über dem Pfeiler; Wände nur dort, wo keine Rinne anschließt
    e = HALF + 0.035
    lib.box(0.5 - e, 0.5 - e, TOP - 0.02, 0.5 + e, 0.5 + e, TOP + 0.035, M["travertine"])
    lib.box(0.5 - HALF, 0.5 - HALF, TOP + 0.03, 0.5 + HALF, 0.5 + HALF, TOP + 0.075, M["stone"])
    if wet:
        lib.box(0.5 - HALF + 0.04, 0.5 - HALF + 0.04, TOP + 0.06, 0.5 + HALF - 0.04, 0.5 + HALF - 0.04, TOP + 0.135, M["water"])
        for d in arms:
            bar(placer(d), HALF - 0.04, HALF, -HALF + 0.04, HALF - 0.04, TOP + 0.06, TOP + 0.135, M["water"])
    post = HALF - 0.045
    for d in DIRS:
        bar(placer(d), post, HALF, post, HALF, TOP + 0.03, TOP + 0.17, M["travertine"])
        if d not in arms:
            bar(placer(d), post, HALF, -post, post, TOP + 0.03, TOP + 0.17, M["travertine"])


# ------------------------------------------------------------------ Schöpfwerk
WHEEL_FRAMES = 8     # Bilder, bis das Rad um einen Schöpfkasten weiter ist; danach beginnt die Folge von vorn


def wheel(cx, y, cz, r, M, turn=0.0):
    """Schöpfrad in der x-z-Ebene mit Speichen und Kästen; turn: Drehung in Schöpfkästen (0..1)"""
    # unsichtbarer Kasten: hält Bildgröße und Anker in jeder Stellung gleich
    lib.box(cx - r - 0.1, y - 0.12, max(cz - r - 0.1, 0), cx + r + 0.1, y + 0.12, cz + r + 0.1, M["wood"], name="wheel_bounds").hide_render = True
    turn *= math.tau / 16
    seg = 24
    for dy in (-0.085, 0.085):
        for i in range(seg):
            a, b = math.tau * i / seg, math.tau * (i + 1) / seg
            limb((cx + math.cos(a) * r, y + dy, cz + math.sin(a) * r), (cx + math.cos(b) * r, y + dy, cz + math.sin(b) * r), 0.022, M["wood"], 0.022)
        for i in range(16):
            a = math.tau * i / 16 + turn
            limb((cx, y + dy, cz), (cx + math.cos(a) * r, y + dy, cz + math.sin(a) * r), 0.012, M["wood_light"], 0.012)
    for i in range(16):
        a = math.tau * i / 16 + turn
        x, z = cx + math.cos(a) * r, cz + math.sin(a) * r
        lib.box(x - 0.045, y - 0.1, z - 0.04, x + 0.045, y + 0.1, z + 0.04, M["wood_dark"])
    limb((cx, y - 0.2, cz), (cx, y + 0.2, cz), 0.035, M["wood_dark"], 0.035)


def waterwheel(rng, M, turn=0.0):
    lib.ground_plane(0, 0, 2, 2, M["travertine"])
    # Turm mit Hochbecken
    lib.box(0.05, 0.05, 0, 1.95, 0.98, 0.12, M["stone_dark"])
    p = lambda u, w, z: (1.0 + u, 0.50 + w, z)
    for (a, b) in [(-0.92, -0.31), (-0.31, 0.31), (0.31, 0.92)]:
        arch_wall(p, a, b, a + 0.11, b - 0.11, 0.62, TOP, 0.42, M["travertine"])
    lib.box(0.2, 0.2, 0.1, 1.8, 0.8, TOP - 0.05, M["stone_dark"])
    lib.box(0.03, 0.03, TOP - 0.02, 1.97, 0.99, TOP + 0.05, M["travertine"])
    for (x0, y0, x1, y1) in [(0.06, 0.06, 1.94, 0.14), (0.06, 0.87, 1.94, 0.95), (0.06, 0.14, 0.14, 0.87), (1.86, 0.14, 1.94, 0.87)]:
        lib.box(x0, y0, TOP + 0.04, x1, y1, TOP + 0.17, M["travertine"])
    lib.box(0.13, 0.13, TOP + 0.04, 1.87, 0.88, TOP + 0.135, M["water"])
    # Becken und Rad davor
    for (x0, y0, x1, y1) in [(0.14, 1.08, 1.86, 1.17), (0.14, 1.71, 1.86, 1.8), (0.14, 1.08, 0.23, 1.8), (1.77, 1.08, 1.86, 1.8)]:
        lib.box(x0, y0, 0, x1, y1, 0.19, M["travertine"])
    lib.box(0.2, 1.14, 0.01, 1.8, 1.74, 0.13, M["water"])
    wheel(1.0, 1.42, 0.74, 0.62, M, turn)
    for y in (1.21, 1.63):   # Lagerböcke
        for s in (-1, 1):
            limb((1.0 + s * 0.24, y, 0.05), (1.0, y, 0.78), 0.028, M["wood"], 0.028)
    # Zulauf: hölzerne Rinne vom Rad zum Hochbecken
    lib.box(0.86, 0.9, TOP + 0.16, 1.14, 1.34, TOP + 0.19, M["wood_light"])
    for x in (0.86, 1.115):
        lib.box(x, 0.9, TOP + 0.17, x + 0.025, 1.34, TOP + 0.25, M["wood"])
    lib.box(0.89, 0.9, TOP + 0.18, 1.11, 1.33, TOP + 0.215, M["water"])
    potted_plant(0.1, 1.9, M)
    potted_plant(1.9, 1.9, M)


# ------------------------------------------------------------------ Quellfassung
def spring_house(rng, M):
    """Gefasste Bergquelle: Wasser tritt aus dem Fels in ein Hochbecken. Es reicht fast bis an den Rand der Grundfläche,
    damit eine Leitung von jeder Seite bündig anschließt."""
    lib.ground_plane(0, 0, 2, 2, M["travertine"])
    # Fels im Rücken, aus dem die Quelle kommt
    for (x, y, r, h) in [(0.55, 0.30, 0.32, 1.45), (1.05, 0.30, 0.36, 2.0), (1.52, 0.32, 0.30, 1.6), (0.80, 0.42, 0.30, 1.8), (1.32, 0.42, 0.26, 1.7)]:
        boulder(rng, x, y, h * 0.32, r, M["rock"], h * 0.72, seed=int(x * 100))
    for (x, y, z, r) in [(0.5, 0.22, 1.36, 0.12), (1.5, 0.24, 1.55, 0.11), (0.84, 0.2, 1.62, 0.1)]:
        lib.blob(x, y, z, r, M["foliage_olive"], rz=r * 0.7, disp=0.3, subdiv=2, seed=int(x * 100))
    # Hochbecken auf Bögen, auf Höhe der Leitungsrinne
    x0, x1, y0, y1 = 0.06, 1.94, 0.34, 1.76
    lib.box(x0 + 0.02, y0 + 0.02, 0, x1 - 0.02, y1 - 0.02, TOP - 0.05, M["stone_dark"])
    front = lambda u, w, z: (1.0 + u, y1 - 0.1 + w, z)
    for (a, b) in [(-0.94, -0.32), (-0.32, 0.32), (0.32, 0.94)]:
        arch_wall(front, a, b, a + 0.11, b - 0.11, 0.62, TOP, 0.1, M["travertine"])
    for x in (x0 + 0.1, x1 - 0.1):
        side = lambda u, w, z, x=x: (x - w, (y0 + y1) / 2 - 0.1 + u, z)
        for (a, b) in [(-0.61, 0.0), (0.0, 0.61)]:   # stößt an die Vorderwand
            arch_wall(side, a, b, a + 0.12, b - 0.12, 0.60, TOP, 0.1, M["travertine"])
    lib.box(x0 - 0.03, y0, TOP - 0.02, x1 + 0.03, y1 + 0.03, TOP + 0.05, M["travertine"])
    for q in [(x0, y0, x1, y0 + 0.08), (x0, y1 - 0.08, x1, y1), (x0, y0 + 0.08, x0 + 0.08, y1 - 0.08), (x1 - 0.08, y0 + 0.08, x1, y1 - 0.08)]:
        lib.box(q[0], q[1], TOP + 0.04, q[2], q[3], TOP + 0.17, M["travertine"])
    lib.box(x0 + 0.07, y0 + 0.07, TOP + 0.04, x1 - 0.07, y1 - 0.07, TOP + 0.135, M["water"])
    # Quellmund: das Wasser schießt aus dem Fels ins Becken
    lib.box(0.90, 0.5, TOP + 0.36, 1.14, 0.84, TOP + 0.42, M["stone_cut"])
    lib.box(0.93, 0.5, TOP + 0.41, 1.11, 0.86, TOP + 0.445, M["water"])
    for x in (0.96, 1.0, 1.04, 1.08):
        jet(x, 0.84, TOP + 0.42, 0.14, 0.3, M, 0.02)
    # Schöpftrog mit Wasserspeier an der Vorderseite
    for q in [(0.7, 1.78, 1.3, 1.82), (0.7, 1.93, 1.3, 1.98), (0.7, 1.82, 0.75, 1.93), (1.25, 1.82, 1.3, 1.93)]:
        lib.box(q[0], q[1], 0, q[2], q[3], 0.26, M["travertine"])
    lib.box(0.74, 1.81, 0.01, 1.26, 1.94, 0.2, M["water"])
    lib.box(0.95, 1.7, 0.62, 1.05, 1.80, 0.7, M["bronze"])
    jet(1.0, 1.78, 0.66, 0.1, 0.44, M, 0.018)


# ------------------------------------------------------------------ Nymphäum
def jet(x, y, z, reach, drop, M, r=0.012):
    """Wasserstrahl nach vorn (+y)"""
    pts = [(x, y + reach * t, z + 0.05 * math.sin(math.pi * t) - drop * t * t) for t in (0, 0.2, 0.4, 0.6, 0.8, 1.0)]
    for (a, b) in zip(pts, pts[1:]):
        limb(a, b, r, M["water_jet"], r)


def nymphaeum(rng, M):
    lib.ground_plane(0, 0, 2, 2, M["travertine"])
    lib.box(0.1, 0.08, 0, 1.9, 1.72, 0.07, M["marble"])
    # Schauwand mit drei Nischen
    lib.box(0.18, 0.14, 0.05, 1.82, 0.32, 1.2, M["marble"])
    p = lambda u, w, z: (1.0 + u, 0.40 + w, z + 0.05)
    for (a, b, spring) in [(-0.82, -0.3, 0.68), (-0.3, 0.3, 0.72), (0.3, 0.82, 0.68)]:
        arch_wall(p, a, b, a + 0.1, b - 0.1, spring, 1.15, 0.09, M["plaster_red"])
    for (x, s, metal) in [(0.44, 0.95, "marble"), (1.0, 1.2, "bronze"), (1.56, 0.95, "marble")]:
        lib.box(x - 0.09, 0.32, 0.05, x + 0.09, 0.5, 0.42, M["marble"])
        figure(x, 0.41, 0.42, M, metal, s=s, arm=x == 1.0)
    for x in (0.2, 0.7, 1.3, 1.8):
        lib.column(x, 0.6, 0.3, 0.86, 0.05, M["marble"])
        lib.box(x - 0.075, 0.52, 0.05, x + 0.075, 0.68, 0.3, M["marble"])
    lib.box(0.08, 0.1, 1.16, 1.92, 0.7, 1.26, M["marble"])
    lib.box(0.05, 0.07, 1.25, 1.95, 0.73, 1.30, M["travertine"])
    # Aufsatz mit Giebel, dahinter das Wasser der Leitung
    lib.box(0.2, 0.14, 1.28, 1.8, 0.24, 1.36, M["marble"])
    lib.box(0.2, 0.44, 1.28, 1.8, 0.52, 1.36, M["marble"])
    lib.box(0.22, 0.22, 1.28, 1.78, 0.46, 1.33, M["water"])
    lib.mesh("pediment", [(0.6, 0.73, 1.29), (1.4, 0.73, 1.29), (1.0, 0.73, 1.52), (0.6, 0.58, 1.29), (1.4, 0.58, 1.29), (1.0, 0.58, 1.52)],
             [(0, 1, 2), (5, 4, 3), (0, 2, 5, 3), (1, 4, 5, 2)], M["marble"])
    lib.box(0.93, 0.725, 1.335, 1.07, 0.745, 1.42, M["gold"])
    # Oberes und unteres Becken
    for (x0, y0, x1, y1, z) in [(0.22, 0.66, 1.78, 0.92, 0.36), (0.14, 0.92, 1.86, 1.62, 0.22)]:
        w = 0.06
        for q in [(x0, y0, x1, y0 + w), (x0, y1 - w, x1, y1), (x0, y0, x0 + w, y1), (x1 - w, y0, x1, y1)]:
            lib.box(q[0], q[1], 0.05, q[2], q[3], z, M["marble"])
        lib.box(x0 + 0.03, y0 + 0.03, 0.05, x1 - 0.03, y1 - 0.03, z - 0.045, M["water"])
    for x in (0.44, 0.72, 1.0, 1.28, 1.56):
        jet(x, 0.88, 0.335, 0.2, 0.17, M)
    for x in (0.44, 1.0, 1.56):
        jet(x, 0.52, 0.56 if x != 1.0 else 0.6, 0.2, 0.27, M, 0.009)
    for (x, y) in [(0.16, 1.84), (1.84, 1.84), (1.0, 1.84)]:
        potted_plant(x, y, M)


# ------------------------------------------------------------------ Ausgabe
# ------------------------------------------------------------------ Brücken
BRIDGE_TOP = 0.22        # Scheitelhöhe der Fahrbahn; object_layer.gd hebt Figuren um denselben Verlauf an
BRIDGE_HALF = 0.41


def bridge_deck(part, u):
    """Höhe der Fahrbahn: 0 Einzelfeld (Buckel), 1 Auffahrt, 2 Mitte, 3 Abfahrt."""
    if part == 0:
        return BRIDGE_TOP * math.sin(math.pi * u)
    if part == 2:
        return BRIDGE_TOP
    return BRIDGE_TOP * math.sin(math.pi / 2 * (u if part == 1 else 1 - u))


def bridge(part, along_y, M):
    """Steinbrücke über ein Feld mit einem Bogen, gepflasterter Fahrbahn und Brüstung."""
    lo, hi = {0: (0.20, 0.80), 1: (0.34, 0.94), 2: (0.12, 0.88), 3: (0.06, 0.66)}[part]
    seg = 40
    us = sorted(set([i / seg for i in range(seg + 1)] + [lo, hi]))

    def place(u, d, z):
        return (0.5 + d, u, z) if along_y else (u, 0.5 + d, z)

    def under(u):
        if u <= lo or u >= hi:
            return -0.10
        t = (u - lo) / (hi - lo) * 2 - 1
        return (BRIDGE_TOP - 0.075) * math.sqrt(max(0.0, 1 - t * t))

    def band(d0, d1, z0, z1, mat, name):
        v, f = [], []
        for u in us:
            a, b = z0(u), max(z1(u), z0(u) + 0.002)
            v += [place(u, d0, a), place(u, d1, a), place(u, d1, b), place(u, d0, b)]
        for i in range(len(us) - 1):
            k = i * 4
            for j in range(4):
                f.append((k + j, k + (j + 1) % 4, k + 4 + (j + 1) % 4, k + 4 + j))
        f += [(0, 1, 2, 3), (len(v) - 4, len(v) - 3, len(v) - 2, len(v) - 1)]
        lib.mesh(name, v, f, mat)
    deck = lambda u: bridge_deck(part, u)
    band(-BRIDGE_HALF, BRIDGE_HALF, under, deck, M["travertine"], "arch")
    band(-BRIDGE_HALF + 0.05, BRIDGE_HALF - 0.05, deck, lambda u: deck(u) + 0.008, M["paving"], "deck")
    for side in (-1, 1):
        a, b = sorted((side * BRIDGE_HALF, side * (BRIDGE_HALF - 0.055)))
        band(a, b, deck, lambda u: deck(u) + 0.075, M["travertine"], "parapet")
        band(a - 0.012, b + 0.012, lambda u: deck(u) + 0.075, lambda u: deck(u) + 0.092, M["stone"], "coping")
        # Gesims unter der Fahrbahn und Keilsteine um den Bogen
        c = side * (BRIDGE_HALF + 0.008)
        band(*sorted((c, side * (BRIDGE_HALF - 0.01))), lambda u: deck(u) - 0.022, deck, M["stone"], "cornice")
        for i in range(13):
            t0, t1 = math.pi * (i + 0.08) / 13, math.pi * (i + 0.92) / 13
            mid, r = (lo + hi) / 2, (hi - lo) / 2
            pts = []
            for (t, q) in [(t0, 1.0), (t1, 1.0), (t1, 1.13), (t0, 1.13)]:
                pts.append((mid - math.cos(t) * r * q, math.sin(t) * (BRIDGE_TOP - 0.075) * (q + (q - 1) * 0.6)))
            if any(not 0 <= u <= 1 or z > deck(min(1, max(0, u))) - 0.02 for (u, z) in pts):
                continue
            v = [place(u, c + side * 0.004, z) for (u, z) in pts] + [place(u, side * (BRIDGE_HALF - 0.004), z) for (u, z) in pts]
            lib.mesh("voussoir", v, [(0, 1, 2, 3), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], M["stone"])
    # Wellenbrecher am Pfeiler zwischen zwei Bögen
    for u in {0: (), 1: (1.0,), 2: (0.0, 1.0), 3: (0.0,)}[part]:
        for side in (-1, 1):
            w = 0.07
            base = [(max(0, u - w), side * BRIDGE_HALF), (min(1, u + w), side * BRIDGE_HALF), (u, side * (BRIDGE_HALF + 0.12))]
            v = [place(a, d, z) for z in (-0.05, 0.13) for (a, d) in base] + [place(u, side * BRIDGE_HALF, 0.18)]
            lib.mesh("cutwater", v, [(0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5), (3, 4, 6), (4, 5, 6), (5, 3, 6)], M["stone"])


# ------------------------------------------------------------------ Kaimauern
QUAY_TOP = 0.10         # Höhe der Fläche; object_layer.gd hebt Figuren um denselben Betrag an


def quay(mask, variant, M):
    """Ein Feld Kaimauer. mask: an welchen Seiten es weitergeht (1 +x, 2 +y, 4 -x, 8 -y); an den übrigen steht die Mauer im
    Wasser. Unterschiede zwischen den Fassungen: Poller auf der Krone oder eine Steinschüttung vor der Wand."""
    rng = random.Random(100 * variant + mask)
    inset = 0.05
    go = [bool(mask >> k & 1) for k in range(4)]
    x0, y0 = (0.0 if go[2] else inset), (0.0 if go[3] else inset)
    x1, y1 = (1.0 if go[0] else 1.0 - inset), (1.0 if go[1] else 1.0 - inset)
    # Der Kern endet knapp vor der Nahtstelle, der Belag reicht etwas darüber: So stoßen Nachbarfelder ohne dunkle Fuge aneinander
    lib.box(x0 + 0.01 * go[2], y0 + 0.01 * go[3], -0.09, x1 - 0.01 * go[0], y1 - 0.01 * go[1], QUAY_TOP - 0.012, M["stone"], bevel=0.0)
    # Belag aus Platten in versetzten Reihen, an den Fugen leicht verschieden hoch; über Feldgrenzen läuft das Raster weiter
    rows = 4
    for i in range(rows):
        a, b = max(x0, i / rows), min(x1, (i + 1) / rows)
        cuts = sorted({y0, y1} | {c for c in ((0.17, 0.50, 0.83) if i % 2 else (0.33, 0.67)) if y0 < c < y1})
        if i % 2 == 0:
            cuts = sorted(set(cuts) | {0.0 if go[3] else y0, 1.0 if go[1] else y1})
        for c, d in zip(cuts, cuts[1:]):
            up = rng.uniform(-0.003, 0.003)
            over = [0.006 if t in (0.0, 1.0) else -0.004 for t in (a, c, b, d)]
            lib.box(a - over[0], c - over[1], QUAY_TOP - 0.03, b + over[2], d + over[3], QUAY_TOP + up, M["travertine" if rng.random() < 0.72 else "stone"], bevel=0.004)
    # Decksteine auf der Mauerkrone, darunter ein Sims und eine Lage grober Quader knapp über dem Wasser
    w = 0.115
    for k in range(4):
        if go[k]:
            continue
        n = 4
        along_x = k in (1, 3)
        lo, hi = (x0, x1) if along_x else (y0, y1)
        edge = {0: x1, 1: y1, 2: x0, 3: y0}[k]
        inner = edge - w if k < 2 else edge + w
        lip = edge + (0.014 if k < 2 else -0.014)
        foot = edge + (0.030 if k < 2 else -0.030)

        def put(p0, p1, q0, q1, z0, z1, mat, bevel):
            q0, q1 = min(q0, q1), max(q0, q1)
            if along_x:
                lib.box(p0, q0, z0, p1, q1, z1, mat, bevel=bevel)
            else:
                lib.box(q0, p0, z0, q1, p1, z1, mat, bevel=bevel)
        for i in range(n):
            a, b = lo + (hi - lo) * i / n, lo + (hi - lo) * (i + 1) / n
            a, b = a - 0.008 * (a == 0.0), b + 0.008 * (b == 1.0)
            put(a + 0.003, b - 0.003, inner, lip, QUAY_TOP - 0.018, QUAY_TOP + 0.022 + rng.uniform(-0.003, 0.003), M["travertine"], 0.007)
            put(a + 0.004, b - 0.004, edge, foot, -0.09, 0.022 + rng.uniform(-0.006, 0.006), M["stone_dark" if rng.random() < 0.3 else "stone"], 0.008)
        mid = (lo + hi) / 2
        at = (lambda p, q: (p, q)) if along_x else (lambda p, q: (q, p))
        sign = 1 if k < 2 else -1
        if variant % 2 == 0:
            # Poller auf der Krone
            px, py = at(mid, edge - sign * 0.058)
            lib.cylinder(px, py, QUAY_TOP + 0.02, QUAY_TOP + 0.095, 0.026, M["stone_dark"], seg=14, r_top=0.022)
            lib.cylinder(px, py, QUAY_TOP + 0.092, QUAY_TOP + 0.115, 0.036, M["stone_dark"], seg=14)
        else:
            # Schüttung aus groben Steinen vor der Wand, unregelmäßig verteilt
            for i in range(7):
                px, py = at(lo + (hi - lo) * (i + 0.5 + rng.uniform(-0.25, 0.25)) / 7, edge + sign * 0.05)
                boulder(rng, px, py, -0.012 + rng.uniform(-0.015, 0.012), rng.uniform(0.045, 0.075), M["rock"], planes=13)


def _loose_slab(q, u0, u1, w0, w1, rise, M, rng, mat=None, jitter=0.012):
    """Eine Platte mit leicht schiefem Umriss, die der Schräge rise(u) folgt"""
    c = [(u, w) for u, w in ((u0, w0), (u1, w0), (u1, w1), (u0, w1))]
    c = [(u + rng.uniform(-jitter, jitter), w + rng.uniform(-jitter, jitter)) for u, w in c]
    mid = (sum(u for u, _ in c) / 4, sum(w for _, w in c) / 4)
    up = rng.uniform(-0.002, 0.003)
    v = [(*q(u, w), rise(u) - 0.05) for u, w in c]
    v += [(*q(u, w), rise(u) + up - 0.005) for u, w in c]
    v += [(*q(u + (mid[0] - u) * 0.07, w + (mid[1] - w) * 0.07), rise(u) + up) for u, w in c]
    f = [(i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i) for i in range(4)] + [(4 + i, 4 + (i + 1) % 4, 8 + (i + 1) % 4, 8 + i) for i in range(4)] + [(8, 9, 10, 11)]
    area = sum(v[i][0] * v[(i + 1) % 4][1] - v[(i + 1) % 4][0] * v[i][1] for i in range(4))
    if area < 0:
        f = [tuple(reversed(t)) for t in f]
    lib.mesh("slab", v, f, mat or M["travertine" if rng.random() < 0.6 else "stone"])


def quay_end(kind, k, variant, M):
    """Übergang vom Kai auf das Nachbarfeld in Richtung k; u läuft vom Kai weg, w quer dazu.
    land: Pflaster, das sich auf die Straße neigt und in einzelne Platten auflöst. bank: Steine und Gras am bloßen Ufer.
    step: niedrige Stufen auf ein Grundstück an Land. join: verzahnte Platten zum Kai eines Hafengebäudes."""
    rng = random.Random(1000 * len(kind) + 10 * k + variant)
    q = {0: lambda u, w: (u, w + 0.5), 1: lambda u, w: (w + 0.5, u), 2: lambda u, w: (1 - u, w + 0.5), 3: lambda u, w: (w + 0.5, 1 - u)}[k]
    flat = lambda u: QUAY_TOP + 0.003

    def ramp(u):
        t = min(max(u / 0.46, 0.0), 1.0)
        return 0.008 + (QUAY_TOP - 0.005) * (1 - t * t * (3 - 2 * t))

    def row(u0, depth, width, keep, rise, ragged=0.0, half=0.5):
        w = -half + rng.uniform(-0.6, 0.0) * width
        while w < half:
            b = w + width * rng.uniform(0.75, 1.3)
            lo, hi = max(w, -half), min(b, half)
            if hi - lo > 0.035 and rng.random() < keep:
                _loose_slab(q, u0 + 0.004, u0 + depth - 0.004 + rng.uniform(0, ragged), lo + 0.004, hi - 0.004, rise, M, rng, jitter=0.004 + ragged * 0.12)
            w = b

    def stones(n, u0, u1, r0, r1, side=None):
        for i in range(n):
            w = rng.uniform(-0.46, 0.46) if side is None else side * rng.uniform(0.42, 0.52)
            x, y = q(rng.uniform(u0, u1), w)
            r = rng.uniform(r0, r1)
            boulder(rng, x, y, r * 0.25, r, M["rock"], planes=13)

    def tufts(n, u0, u1):
        for i in range(n):
            x, y = q(rng.uniform(u0, u1), rng.choice((-1, 1)) * rng.uniform(0.30, 0.49))
            for j in range(4):
                lib.blob(x + rng.uniform(-0.02, 0.02), y + rng.uniform(-0.02, 0.02), 0.014, 0.017, M["foliage_light" if j % 2 else "foliage"], disp=0.35, subdiv=2, seed=j)

    if kind == "land":
        # fester Kern unter der Schräge, damit zwischen den Fugen kein Boden durchscheint
        for i in range(6):
            a, b = i * 0.055, (i + 1) * 0.055 + 0.002
            c, d = q(a, -0.49), q(b, 0.49)
            lib.box(min(c[0], d[0]), min(c[1], d[1]), -0.03, max(c[0], d[0]), max(c[1], d[1]), ramp(b) - 0.012, M["stone_dark"], bevel=0.0)
        row(-0.05, 0.16, 0.24, 1.0, ramp)
        row(0.11, 0.13, 0.20, 1.0, ramp)
        row(0.24, 0.12, 0.19, 1.0, ramp, 0.03)
        row(0.37, 0.12, 0.17, 0.80, ramp, 0.05)
        row(0.51, 0.11, 0.15, 0.50, ramp, 0.05, 0.44)
        row(0.65, 0.10, 0.13, 0.24, ramp, 0.05, 0.38)
        stones(3, 0.02, 0.35, 0.022, 0.050, 1)
        stones(3, 0.02, 0.35, 0.022, 0.050, -1)
        stones(7, 0.45, 0.75, 0.010, 0.020)
        tufts(4, 0.10, 0.60)
    elif kind == "bank":
        row(-0.05, 0.13, 0.20, 1.0, lambda u: QUAY_TOP - 0.2 * max(u, 0.0), 0.05)
        stones(15, 0.05, 0.20, 0.030, 0.062)
        stones(10, 0.16, 0.36, 0.012, 0.032)
        tufts(6, 0.12, 0.34)
    elif kind == "step":
        for i, (u0, depth, z) in enumerate(((-0.05, 0.12, QUAY_TOP + 0.002), (0.06, 0.09, 0.066), (0.14, 0.09, 0.034))):
            row(u0, depth, 0.26, 1.0, lambda u, z=z: z, 0.012)
        stones(4, 0.16, 0.28, 0.010, 0.020)
    else:
        c, d = q(-0.09, -0.49), q(0.10, 0.49)
        lib.box(min(c[0], d[0]), min(c[1], d[1]), QUAY_TOP - 0.001, max(c[0], d[0]), max(c[1], d[1]), QUAY_TOP + 0.0005, M["stone_dark"], bevel=0.0)
        row(-0.10, 0.12, 0.20, 1.0, flat, 0.0)
        row(0.02, 0.09, 0.15, 1.0, flat, 0.09)
    # Was unter dem Boden oder unter der Fläche des Kais läge, würde im Spiel darüber gezeichnet
    low = QUAY_TOP - 0.001 if kind == "join" else 0.0
    for ob in bpy.data.collections[lib.ASSET_COLLECTION].objects:
        for v in ob.data.vertices:
            v.co.z = max(v.co.z, low)


def render_all(out_dir, manifest, only=None):
    lib.set_resolution(3)
    lib.set_variant(0)
    M = lib.M()
    for mask in range(0 if lib.LIGHTS else 16):
        key = "aqueduct_%d" % mask
        if only and not key.startswith(only):
            continue
        for suffix, wet in (("", False), ("_w", True)):
            lib.clear()
            aqueduct(mask, wet, M)
            anchor, sz = lib.render(out_dir + key + suffix + ".webp", (1, 1), shadow=False, fade=SEAM)
            manifest.add(key + suffix, key + suffix + ".webp", anchor, sz, [1, 1])
        lib.clear()
        aqueduct(mask, False, M, 0.0)
        for ob in bpy.data.collections[lib.ASSET_COLLECTION].objects:
            ob.visible_camera = False
        anchor, sz = lib.render(out_dir + key + "_s.webp", (1, 1))
        manifest.add(key + "_s", key + "_s.webp", anchor, sz, [1, 1])
    lib.set_resolution(4)
    for axis in "" if lib.LIGHTS else "xy":
        for part in range(4):
            key = "bridge_%s_%d" % (axis, part)
            if only and not key.startswith(only):
                continue
            lib.clear()
            bridge(part, axis == "y", M)
            anchor, sz = lib.render(out_dir + key + ".webp", (1, 1), shade=0.45)
            manifest.add(key, key + ".webp", anchor, sz, [1, 1])
    for mask in range(0 if lib.LIGHTS else 16):
        for variant in range(2):
            key = "quay_%d_%d" % (mask, variant)
            if only and not key.startswith(only):
                continue
            lib.clear()
            quay(mask, variant, M)
            anchor, sz = lib.render(out_dir + key + ".webp", (1, 1), shade=0.45)
            manifest.add(key, key + ".webp", anchor, sz, [1, 1])
    for kind in () if lib.LIGHTS else ("land", "bank", "step", "join"):
        for k in range(4):
            for variant in range(2):
                key = "quay_%s_%d_%d" % (kind, k, variant)
                if only and not key.startswith(only):
                    continue
                lib.clear()
                quay_end(kind, k, variant, M)
                anchor, sz = lib.render(out_dir + key + ".webp", (1, 1), shadow=False)
                manifest.add(key, key + ".webp", anchor, sz, [1, 1])
    lib.set_resolution(3)
    for key, fn in (("waterwheel", waterwheel), ("nymphaeum", nymphaeum), ("spring_house", spring_house)):
        if only and not key.startswith(only):
            continue
        lib.clear()
        fn(random.Random(5), M)
        lib.render_turned(out_dir, manifest, key, 2)
    if lib.LIGHTS or lib.RELIEF:      # Formbild und Nachtlicht gelten für jede Stellung des Rades
        return
    for i in range(1, WHEEL_FRAMES):
        key = "waterwheel_f%d" % i
        if only and not key.startswith(only):
            continue
        lib.clear()
        waterwheel(random.Random(5), M, i / WHEEL_FRAMES)
        lib.render_turned(out_dir, manifest, key, 2)
