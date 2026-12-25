"""Prachtbauten und Wahrzeichen: Senat, Palast, Basilika, Rundtempel, Statthaltersitz, Tempelbezirk, Triumphbogen,
Siegessäule, Koloss und Leuchtturm. Schauseite ist +y; alle vier Seiten sind ausgearbeitet, weil sich Gebäude drehen lassen."""
import math
import random

import buildings as bd
import lib
import ornaments as orn
import walkers
import waterworks as ww

TAU = math.tau


# ================================================================ Bauteile
def place(x, y, d=(1, 0)):
    """Setzt u entlang d und w quer dazu, Nullpunkt bei (x, y)"""
    dx, dy = d
    return lambda u, w, z: (x + dx * u - dy * w, y + dy * u + dx * w, z)


def stair(x0, y0, x1, y1, z, n, side, m, tread=0.07):
    """Stufen vor der Kante eines Rechtecks, auf jeder der vier Seiten möglich."""
    for i in range(n):
        d = tread * (n - i)
        z0, z1 = z / n * i, z / n * (i + 1)
        if side == "+y":
            lib.box(x0, y1 - 0.01, z0, x1, y1 + d, z1, m, bevel=0.004)
        elif side == "-y":
            lib.box(x0, y0 - d, z0, x1, y0 + 0.01, z1, m, bevel=0.004)
        elif side == "+x":
            lib.box(x1 - 0.01, y0, z0, x1 + d, y1, z1, m, bevel=0.004)
        else:
            lib.box(x0 - d, y0, z0, x0 + 0.01, y1, z1, m, bevel=0.004)


def cornice(x0, y0, x1, y1, z, M, m="marble", h=0.10, out=0.05, accent=None):
    """Gebälk mit Zahnschnitt und Kranzgesims rund um ein Rechteck"""
    lib.box(x0, y0, z, x1, y1, z + h * 0.55, M[m], bevel=0.004)
    lib.box(x0 - out * 0.35, y0 - out * 0.35, z + h * 0.55, x1 + out * 0.35, y1 + out * 0.35, z + h * 0.68, M[accent or m], bevel=0.002)
    lib.box(x0 - out, y0 - out, z + h * 0.80, x1 + out, y1 + out, z + h, M[m], bevel=0.005)
    s = 0.075
    for (a0, a1, f) in ((x0, x1, "x"), (y0, y1, "y")):
        n = max(2, int((a1 - a0) / s))
        for i in range(n):
            u = a0 + (a1 - a0) * (i + 0.5) / n
            for e in (0, 1):
                if f == "x":
                    y = y1 if e else y0 - out * 0.72
                    lib.box(u - 0.016, y, z + h * 0.62, u + 0.016, y + out * 0.72, z + h * 0.82, M[m], bevel=0)
                else:
                    x = x1 if e else x0 - out * 0.72
                    lib.box(x, u - 0.016, z + h * 0.62, x + out * 0.72, u + 0.016, z + h * 0.82, M[m], bevel=0)


def pilasters(x0, y0, x1, y1, z0, z1, M, pitch=0.42, m="marble", w=0.045):
    for (a0, a1, f) in ((x0, x1, "x"), (y0, y1, "y")):
        n = max(1, int(round((a1 - a0) / pitch)))
        for i in range(n + 1):
            u = a0 + (a1 - a0) * i / n
            for e in (0, 1):
                for (zz0, zz1, ex) in ((z0, z0 + 0.05, 0.012), (z0 + 0.05, z1 - 0.05, 0.0), (z1 - 0.05, z1, 0.014)):
                    q = w + ex
                    if f == "x":
                        y = y1 if e else y0
                        lib.box(u - q, y - 0.024 - ex, zz0, u + q, y + 0.024 + ex, zz1, M[m], bevel=0.003)
                    else:
                        x = x1 if e else x0
                        lib.box(x - 0.024 - ex, u - q, zz0, x + 0.024 + ex, u + q, zz1, M[m], bevel=0.003)


def windows(x0, y0, x1, y1, z, w, h, M, pitch=0.42, sides="xXyY", mat="plaster"):
    """Fenster mittig zwischen den Pilastern; Großbuchstabe = Seite mit der höheren Koordinate"""
    for (a0, a1, f) in ((x0, x1, "x"), (y0, y1, "y")):
        n = max(1, int(round((a1 - a0) / pitch)))
        for i in range(n):
            u = a0 + (a1 - a0) * (i + 0.5) / n
            for e in (0, 1):
                s = ("Y" if e else "y") if f == "x" else ("X" if e else "x")
                if s not in sides:
                    continue
                if f == "x":
                    lib.window(u, y1 if e else y0, z, w, h, "+y" if e else "-y", M[mat])
                else:
                    lib.window(x1 if e else x0, u, z, w, h, "+x" if e else "-x", M[mat])


def pediment(x0, x1, y, z, h, M, d=0.10, m="marble", relief=True, axis="y"):
    """Giebeldreieck mit Rahmen, Relief und Akroterien; y = Vorderkante, bei axis x liegt der Giebel an x = y."""
    P = (lambda a, b, c: (a, b, c)) if axis == "y" else (lambda a, b, c: (b, a, c))
    s = 1 if d > 0 else -1
    xm = (x0 + x1) / 2
    v = [P(x0, y - d, z), P(x1, y - d, z), P(xm, y - d, z + h), P(x0, y - 0.03 * s, z), P(x1, y - 0.03 * s, z), P(xm, y - 0.03 * s, z + h)]
    lib.mesh("pediment", v, [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], M[m])
    r = 0.022
    for (a, b) in (((x0, z), (xm, z + h)), ((x1, z), (xm, z + h)), ((x0, z), (x1, z))):
        bd.limb(P(a[0], y, a[1]), P(b[0], y, b[1]), r, M[m], r)
    if relief:
        n = max(3, int((x1 - x0) / 0.13))
        for i in range(n):
            u = (i + 0.5) / n
            room = h * (1 - abs(u - 0.5) * 2) - 0.05
            if room < 0.05:
                continue
            x = x0 + (x1 - x0) * u
            lib.sphere(*P(x, y - 0.018 * s, z + room * 0.42), 0.030, M["gold" if i == n // 2 else m], rz=room * 0.42, seg=9, rings=7)
            lib.sphere(*P(x, y - 0.010 * s, z + room * 0.92), 0.018, M[m], seg=8, rings=6)
    for (x, zz) in ((x0, z), (x1, z), (xm, z + h)):
        orn.turned(*P(x, y - 0.03 * s, 0)[:2], [(zz + 0.01, 0.030), (zz + 0.03, 0.014), (zz + 0.06, 0.034), (zz + 0.10, 0.026), (zz + 0.15, 0.006)], M["gold"], 12)


def roofed(x0, y0, x1, y1, z, h, M, axis="y", roof="tiles", m="marble", over=0.05, relief=True):
    """Satteldach mit gerahmten Giebeln an beiden Enden"""
    lib.gable_roof(x0, y0, x1, y1, z, h, M[roof], axis=axis, over=over, gable_mat=M[m])
    if axis == "y":
        pediment(x0 - over, x1 + over, y1 + over + 0.012, z, h, M, 0.05, m, relief)
        pediment(x0 - over, x1 + over, y0 - over - 0.012, z, h, M, -0.05, m, relief)
    else:
        pediment(y0 - over, y1 + over, x1 + over + 0.012, z, h, M, 0.05, m, relief, axis="x")
        pediment(y0 - over, y1 + over, x0 - over - 0.012, z, h, M, -0.05, m, relief, axis="x")


def peripteral(x0, y0, x1, y1, z, h, r, nx, ny, M, wall="marble", col="marble"):
    """Säulenkranz um eine Cella"""
    for i in range(nx):
        x = x0 + (x1 - x0) * i / (nx - 1)
        lib.column(x, y0, z, h, r, M[col])
        lib.column(x, y1, z, h, r, M[col])
    for i in range(1, ny - 1):
        y = y0 + (y1 - y0) * i / (ny - 1)
        lib.column(x0, y, z, h, r, M[col])
        lib.column(x1, y, z, h, r, M[col])


def bronze_door(x, y, w, h, z, M, face="+y"):
    lib.wall_box(x, y, -w / 2 - 0.05, w / 2 + 0.05, -0.02, 0.035, z, z + h + 0.06, face, M["marble"], bevel=0.005)
    lib.wall_box(x, y, -w / 2, w / 2, 0.0, 0.042, z, z + h, face, M["bronze"], bevel=0.003)
    for s in (-1, 1):
        for k in range(3):
            u = s * w * 0.25
            lib.wall_box(x, y, u - w * 0.17, u + w * 0.17, 0.03, 0.052, z + h * (0.06 + k * 0.32), z + h * (0.30 + k * 0.32), face, M["bronze"], bevel=0.006)
            lib.wall_box(x, y, u - 0.012, u + 0.012, 0.045, 0.062, z + h * (0.17 + k * 0.32), z + h * (0.19 + k * 0.32), face, M["gold"], bevel=0.003)
    lib.wall_box(x, y, -0.006, 0.006, 0.035, 0.050, z, z + h, face, M["black"])


def paved(size, M, rng, band="travertine", field="marble", inset=0.0):
    """Platz aus Platten mit farbigem Rahmen"""
    lib.ground_plane(inset, inset, size - inset, size - inset, M[band], z=0.004)
    lib.ground_plane(inset + 0.14, inset + 0.14, size - inset - 0.14, size - inset - 0.14, M[field], z=0.008)


def banner(x, y, M, h=1.05, cloth="canvas_red"):
    orn.turned(x, y, [(0, 0.05), (0.03, 0.045), (0.045, 0.02), (0.05, 0.012)], M["stone"], 12)
    lib.cylinder(x, y, 0.03, h, 0.012, M["wood"], seg=8)
    bd.limb((x - 0.10, y, h - 0.10), (x + 0.10, y, h - 0.10), 0.008, M["wood_dark"], 0.008)
    n, k = 10, 8
    v = [(x - 0.09 + 0.18 * i / n, y + 0.015 + 0.012 * math.sin(i * 1.4 + j * 0.4), h - 0.11 - 0.36 * j / k) for j in range(k + 1) for i in range(n + 1)]
    lib.mesh("banner", v, [(j * (n + 1) + i, j * (n + 1) + i + 1, (j + 1) * (n + 1) + i + 1, (j + 1) * (n + 1) + i) for j in range(k) for i in range(n)], M[cloth], smooth=True, recalc=False)
    lib.sphere(x, y, h + 0.02, 0.026, M["gold"], seg=10, rings=8)


def on_plinth(x, y, M, h=0.26, r=0.095, s=0.75, m="marble", facing=(0, 1), kind=0):
    lib.box(x - r * 1.15, y - r * 1.15, 0, x + r * 1.15, y + r * 1.15, 0.04, M["travertine"], bevel=0.005)
    lib.box(x - r * 0.9, y - r * 0.9, 0.04, x + r * 0.9, y + r * 0.9, h - 0.03, M["marble"], bevel=0.005)
    lib.box(x - r * 1.1, y - r * 1.1, h - 0.03, x + r * 1.1, y + r * 1.1, h, M["travertine"], bevel=0.005)
    k = [dict(long=True, toga="x", hands=((0.10, -0.06, 0.40), (0.05, 0.09, 0.28))), dict(sleeves=False, cloak="x", hair="crest", hands=((0.05, -0.14, 0.44), (0.04, 0.10, 0.28))),
         dict(long=True, sleeves=False, hair="bun", sash="x", hands=((0.08, -0.08, 0.34), (0.05, 0.08, 0.28)))][kind % 3]
    orn.statue(x, y, h, M[m], s, facing=facing, **k)


def rider(x, y, M, s=1.0, m="bronze", h=0.34, facing=None):
    lib.box(x - 0.15 * s, y - 0.30 * s, 0, x + 0.15 * s, y + 0.30 * s, 0.05, M["travertine"], bevel=0.006)
    lib.box(x - 0.12 * s, y - 0.27 * s, 0.05, x + 0.12 * s, y + 0.27 * s, h, M["marble"], bevel=0.006)
    lib.box(x - 0.14 * s, y - 0.29 * s, h, x + 0.14 * s, y + 0.29 * s, h + 0.03, M["travertine"], bevel=0.006)
    import bpy
    from mathutils import Matrix, Vector
    before = set(bpy.data.objects)
    bd.horse(x, y, h + 0.03, M[m], s=1.05 * s)
    bpy.context.view_layer.update()
    c = Vector(lib.g2b(x, y, 0))
    rot = Matrix.Translation(c) @ Matrix.Rotation(math.radians(-90), 4, "Z") @ Matrix.Translation(-c)
    for ob in set(bpy.data.objects) - before:
        ob.matrix_world = rot @ ob.matrix_world


def cypress(x, y, M, h=0.95):
    bd.cypress_small(x, y, M, h)


def lawn(x0, y0, x1, y1, M, rng, edge=True):
    bd.lawn(x0, y0, x1, y1, M, rng, 700)
    if edge:
        for (a, b, c, d) in ((x0, y0, x1, y0), (x1, y0, x1, y1), (x1, y1, x0, y1), (x0, y1, x0, y0)):
            bd.hedge(a, b, c, d, M, h=0.10, w=0.035)


def pool(x0, y0, x1, y1, M, h=0.07):
    for (a, b, c, d) in ((x0, y0, x1, y0 + 0.05), (x0, y1 - 0.05, x1, y1), (x0, y0, x0 + 0.05, y1), (x1 - 0.05, y0, x1, y1)):
        lib.box(a, b, 0, c, d, h, M["marble"], bevel=0.006)
    lib.box(x0 + 0.04, y0 + 0.04, 0, x1 - 0.04, y1 - 0.04, h - 0.025, M["water"], bevel=0)


def portico(x0, y0, x1, y1, z, h, M, open_side, pitch=0.26, r=0.036, roof="tiles", wall="plaster_red", back=True, ends=""):
    """Säulenhalle: Rückwand, Säulenreihe zur offenen Seite, Pultdach. open_side: +x -x +y -y
    ends: Schmalseiten mit Stirnmauer, "a" an der kleineren, "b" an der größeren Koordinate"""
    lib.box(x0, y0, 0, x1, y1, z, M["travertine"], bevel=0.005)
    t = 0.05
    along = open_side in ("+y", "-y")
    n = max(2, int(round(((x1 - x0) if along else (y1 - y0)) / pitch)))
    edge = {"+y": y1 - 0.05, "-y": y0 + 0.05, "+x": x1 - 0.05, "-x": x0 + 0.05}[open_side]
    for i in range(n + 1):
        if along:
            lib.column(x0 + 0.05 + (x1 - x0 - 0.10) * i / n, edge, z, h, r, M["marble"])
        else:
            lib.column(edge, y0 + 0.05 + (y1 - y0 - 0.10) * i / n, z, h, r, M["marble"])
    H = z + h + 0.03
    if back:
        bx = {"+y": (x0, y0, x1, y0 + t), "-y": (x0, y1 - t, x1, y1), "+x": (x0, y0, x0 + t, y1), "-x": (x1 - t, y0, x1, y1)}[open_side]
        lib.box(bx[0], bx[1], z, bx[2], bx[3], H + 0.12, M[wall])
        lib.box(bx[0] - 0.008, bx[1] - 0.008, z, bx[2] + 0.008, bx[3] + 0.008, z + 0.10, M["stone"], bevel=0.004)
    e0, e1 = edge - 0.05, edge + 0.05
    if along:
        lib.box(x0, e0, H, x1, e1, H + 0.06, M["marble"], bevel=0.004)
    else:
        lib.box(e0, y0, H, e1, y1, H + 0.06, M["marble"], bevel=0.004)
    lo, hi = H + 0.06, H + 0.24
    o = 0.05
    c = {"+y": [(x0, y0, hi), (x1, y0, hi), (x1, y1 + o, lo), (x0, y1 + o, lo)], "-y": [(x1, y1, hi), (x0, y1, hi), (x0, y0 - o, lo), (x1, y0 - o, lo)],
         "+x": [(x0, y1, hi), (x0, y0, hi), (x1 + o, y0, lo), (x1 + o, y1, lo)], "-x": [(x1, y0, hi), (x1, y1, hi), (x0 - o, y1, lo), (x0 - o, y0, lo)]}[open_side]
    lib.mesh("roof", c, [(3, 2, 1, 0)], M[roof], recalc=False)
    # Rückseite des Pultdachs schließen
    b = {"+y": (x0, y0, x1, y0 + 0.03), "-y": (x0, y1 - 0.03, x1, y1), "+x": (x0, y0, x0 + 0.03, y1), "-x": (x1 - 0.03, y0, x1, y1)}[open_side]
    lib.box(b[0], b[1], H, b[2], b[3], hi - 0.004, M[wall])
    back_at, eave = {"+y": (y0, y1 + o), "-y": (y1, y0 - o), "+x": (x0, x1 + o), "-x": (x1, x0 - o)}[open_side]
    front_at = eave + (o if eave < back_at else -o)
    for e in ends:
        u, q = ((x0 if along else y0), t) if e == "a" else ((x1 if along else y1), -t)
        zf = hi + (lo - hi) * (front_at - back_at) / (eave - back_at) - 0.006
        for (q0, q1, foot, m) in ((0.0, q, 0.0, wall), (-q * 0.16, q * 1.16, 0.10, "stone")):
            c = [(back_at, u + q0, hi - 0.006), (front_at, u + q0, zf), (front_at, u + q1, zf), (back_at, u + q1, hi - 0.006)]
            c = [(u_, v_, z + foot if foot else h_) for (v_, u_, h_) in c] if along else [(v_, u_, z + foot if foot else h_) for (v_, u_, h_) in c]
            lib.end_wall(c, 0.0, M[m])


def dome(cx, cy, z, r, M, m="bronze", rings=9, rise=0.86, oculus=0.16):
    """Kuppel mit Stufenringen und Auge"""
    prof = [(z, r)]
    for i in range(3):
        prof += [(z + 0.05 * (i + 1), r * (1 - 0.035 * i)), (z + 0.05 * (i + 1) + 0.002, r * (1 - 0.035 * (i + 1)))]
    z1, r1 = z + 0.152, r * 0.895
    a0 = 0.20
    for i in range(rings + 1):
        a = a0 + (math.pi / 2 - math.asin(oculus) - a0) * i / rings
        prof.append((z1 + (math.sin(a) - math.sin(a0)) * r1 * rise, r1 * math.cos(a) / math.cos(a0)))
    top = prof[-1]
    prof += [(top[0] + 0.03, top[1]), (top[0] + 0.03, top[1] * 0.75), (top[0] - 0.05, top[1] * 0.72), (top[0] - 0.06, 0.001)]
    orn.turned(cx, cy, prof[:8], M["marble"], 72)
    orn.turned(cx, cy, prof[7:], M[m], 72)
    for k in range(24):      # Rippen
        a = k * TAU / 24
        pts = [(cx + math.cos(a) * rr, cy + math.sin(a) * rr, zz + 0.004) for (zz, rr) in prof[7:8 + rings]]
        for p, q in zip(pts, pts[1:]):
            bd.limb(p, q, 0.012, M[m], 0.012)
    return top[0]


# ================================================================ Prachtbauten
def senate(rng, M):
    paved(4.0, M, rng)
    # Curia: hoher Saal, davor eine Säulenvorhalle
    x0, y0, x1, y1 = 0.98, 0.30, 3.02, 2.15
    z = 0.26
    lib.box(x0 - 0.16, y0 - 0.14, 0, x1 + 0.16, y1 + 0.52, z, M["travertine"], bevel=0.006)
    stair(x0 + 0.10, y0, x1 - 0.10, y1 + 0.52, z, 6, "+y", M["marble"], 0.055)
    lib.box(x0, y0, z, x1, y1, 1.95, M["plaster_white"])
    lib.box(x0 - 0.012, y0 - 0.012, z, x1 + 0.012, y1 + 0.012, z + 0.42, M["marble"], bevel=0.004)
    pilasters(x0, y0, x1, y1, z + 0.42, 1.95, M, 0.51)
    windows(x0, y0, x1, y1, 1.40, 0.17, 0.32, M, 0.51, "xXy")
    for u in (-0.42, 0.0, 0.42):
        lib.window(2.0 + u, y1, 1.42, 0.22, 0.38, "+y", M["plaster_white"])
    cornice(x0, y0, x1, y1, 1.95, M, accent="gold")
    roofed(x0, y0, x1, y1, 2.05, 0.52, M)
    bronze_door(2.0, y1, 0.36, 0.72, z, M)
    # Vorhalle
    for i in range(8):
        if i not in ():
            lib.column(x0 + 0.02 + (x1 - x0 - 0.04) * i / 7, y1 + 0.40, z, 0.82, 0.048, M["marble"])
    cornice(x0 - 0.05, y1 - 0.02, x1 + 0.05, y1 + 0.46, z + 0.85, M, accent="canvas_red")
    lib.mesh("roof", [(x0 - 0.10, y1, 1.38), (x1 + 0.10, y1, 1.38), (x1 + 0.10, y1 + 0.54, 1.20), (x0 - 0.10, y1 + 0.54, 1.20)], [(3, 2, 1, 0)], M["tiles"], recalc=False)
    # Hallen zu beiden Seiten des Vorplatzes
    portico(0.16, 0.30, 0.70, 3.55, 0.10, 0.62, M, "+x", 0.30, ends="ab")
    portico(3.30, 0.30, 3.84, 3.55, 0.10, 0.62, M, "-x", 0.30, ends="ab")
    import monuments
    monuments.hall_front(0.16, 3.84, 0.30, 3.57, 0.90, 7, M)
    for (x, y) in ((1.05, 3.36), (2.95, 3.36)):
        rider(x, y, M, 0.95)
    lib.box(1.86, 3.36, 0, 2.14, 3.60, 0.16, M["marble"], bevel=0.008)
    lib.box(1.83, 3.33, 0.16, 2.17, 3.63, 0.19, M["travertine"], bevel=0.006)
    for (x, y) in ((1.55, 3.66), (2.45, 3.66)):
        orn_brazier(x, y, M, rng)
    for (x, y) in ((1.36, 2.98), (2.64, 2.98)):
        banner(x, y, M, 1.0)


def orn_brazier(x, y, M, rng, s=1.0):
    orn.turned(x, y, [(0, 0.045 * s), (0.02, 0.042 * s), (0.04, 0.018 * s), (0.20 * s, 0.015 * s), (0.22 * s, 0.05 * s), (0.27 * s, 0.085 * s), (0.28 * s, 0.075 * s), (0.255 * s, 0.03 * s)], M["bronze"], 18)
    for i in range(6):
        a = i * TAU / 6
        lib.cone(x + math.cos(a) * 0.026 * s, y + math.sin(a) * 0.026 * s, 0.25 * s, (0.36 + 0.06 * (i % 3)) * s, 0.022 * s, M["fire"], seg=7)


def palace(rng, M):
    S = 6.0
    paved(S, M, rng)
    z = 0.22
    lib.box(0.22, 0.20, 0, 5.78, 2.75, z, M["travertine"], bevel=0.006)
    # Haupthaus: zwei Geschosse, Pilaster, Dachbalustrade
    x0, y0, x1, y1 = 0.45, 0.45, 5.55, 2.25
    lib.box(x0, y0, z, x1, y1, 1.62, M["plaster_white"])
    lib.box(x0 - 0.012, y0 - 0.012, z, x1 + 0.012, y1 + 0.012, z + 0.10, M["stone"], bevel=0.004)
    pilasters(x0, y0, x1, y1, z + 0.10, 0.92, M, 0.425)
    lib.box(x0 - 0.04, y0 - 0.04, 0.92, x1 + 0.04, y1 + 0.04, 0.99, M["marble"], bevel=0.005)
    pilasters(x0, y0, x1, y1, 0.99, 1.62, M, 0.425, w=0.036)
    windows(x0, y0, x1, y1, 0.46, 0.13, 0.26, M, 0.425, mat="plaster_white")
    windows(x0, y0, x1, y1, 1.16, 0.12, 0.24, M, 0.425, mat="plaster_white")
    cornice(x0, y0, x1, y1, 1.62, M, accent="gold")
    lib.hip_roof(x0, y0, x1, y1, 1.72, 0.46, M["tiles"], over=0.06)
    # Mittelbau mit Tempelfront
    a0, a1 = 2.12, 3.88
    lib.box(a0, 0.32, z, a1, 2.42, 2.02, M["marble"])
    pilasters(a0, 0.32, a1, 2.42, z, 2.02, M, 0.44)
    windows(a0, 0.32, a1, 2.42, 1.42, 0.18, 0.34, M, 0.44, "yY", mat="marble")
    windows(a0, 0.32, a1, 2.42, 0.46, 0.13, 0.26, M, 0.44, "y", mat="marble")
    windows(a0, 0.32, a1, 2.42, 0.98, 0.13, 0.26, M, 0.44, "y", mat="marble")
    cornice(a0, 0.32, a1, 2.42, 2.02, M, accent="gold")
    roofed(a0, 0.32, a1, 2.42, 2.12, 0.46, M)
    bronze_door(3.0, 2.42, 0.34, 0.66, z, M)
    lib.box(a0 - 0.05, 2.42, 0, a1 + 0.05, 2.98, z, M["marble"], bevel=0.005)
    stair(a0 + 0.08, 2.4, a1 - 0.08, 2.98, z, 5, "+y", M["marble"], 0.055)
    for i in range(6):
        lib.column(a0 + 0.06 + (a1 - a0 - 0.12) * i / 5, 2.88, z, 0.94, 0.055, M["marble"])
    cornice(a0 - 0.02, 2.40, a1 + 0.02, 2.95, z + 0.97, M, accent="cloth_purple")
    for i in range(8):      # Balkon über der Vorhalle
        orn_x = a0 + 0.04 + (a1 - a0 - 0.08) * i / 7
        orn.turned(orn_x, 2.92, [(1.29, 0.016), (1.33, 0.020), (1.38, 0.010), (1.41, 0.016)], M["marble"], 10)
    lib.box(a0 - 0.02, 2.90, 1.41, a1 + 0.02, 2.95, 1.44, M["marble"], bevel=0.004)
    # Seitenflügel mit Ecktürmen
    for s in (0, 1):
        fx = (lambda v: v) if s == 0 else (lambda v: S - v)
        b0, b1 = sorted((fx(0.45), fx(1.45)))
        lib.box(b0 - 0.08, 2.25, 0, b1 + 0.08, 5.55, 0.14, M["travertine"], bevel=0.006)
        lib.box(b0, 2.25, 0.14, b1, 4.65, 1.02, M["plaster_white"])
        pilasters(b0, 2.45, b1, 4.65, 0.14, 1.02, M, 0.44, w=0.036)
        windows(b0, 2.45, b1, 4.65, 0.50, 0.12, 0.24, M, 0.44, "xX", mat="plaster_white")
        cornice(b0, 2.27, b1, 4.65, 1.02, M)
        lib.hip_roof(b0, 2.20, b1, 4.70, 1.12, 0.32, M["tiles"], over=0.05)
        t0, t1 = b0 - 0.05, b1 + 0.05
        lib.box(t0, 4.45, 0.14, t1, 5.45, 1.62, M["plaster_white"])
        lib.box(t0 - 0.01, 4.44, 0.14, t1 + 0.01, 5.46, 0.42, M["marble"], bevel=0.004)
        pilasters(t0, 4.45, t1, 5.45, 0.42, 1.62, M, 0.55)
        windows(t0, 4.45, t1, 5.45, 0.62, 0.15, 0.28, M, 0.55, mat="plaster_white")
        windows(t0, 4.45, t1, 5.45, 1.16, 0.15, 0.28, M, 0.55, mat="plaster_white")
        cornice(t0, 4.45, t1, 5.45, 1.62, M, accent="gold")
        lib.hip_roof(t0, 4.45, t1, 5.45, 1.72, 0.40, M["tiles_dark"], over=0.05)
        orn.turned((t0 + t1) / 2, 4.95, [(2.10, 0.05), (2.15, 0.025), (2.21, 0.055), (2.30, 0.035), (2.40, 0.006)], M["gold"], 14)
    # vorderer Säulengang mit Tor
    for s in (0, 1):
        c0, c1 = (1.55, 2.55) if s == 0 else (3.45, 4.45)
        lib.box(c0, 5.02, 0, c1, 5.40, 0.10, M["travertine"], bevel=0.005)
        for i in range(5):
            for y in (5.10, 5.32):
                lib.column(c0 + 0.06 + (c1 - c0 - 0.12) * i / 4, y, 0.10, 0.62, 0.036, M["marble"])
        cornice(c0, 5.03, c1, 5.39, 0.75, M)
        lib.gable_roof(c0, 5.03, c1, 5.39, 0.85, 0.13, M["tiles"], axis="x", over=0.04, gable_mat=M["marble"])
    p = place(3.0, 5.21)
    ww.arch_wall(p, -0.46, 0.46, -0.24, 0.24, 0.58, 1.10, 0.20, M["marble"])
    cornice(2.54, 5.01, 3.46, 5.41, 1.10, M, accent="gold")
    roofed(2.54, 5.01, 3.46, 5.41, 1.20, 0.22, M, relief=False)
    # Gartenhof
    for (g0, g1) in ((1.66, 2.42), (3.58, 4.34)):
        lawn(g0, 3.32, g1, 4.82, M, rng)
        for (x, y) in ((g0 + 0.14, 3.48), (g1 - 0.14, 3.48), (g0 + 0.14, 4.66), (g1 - 0.14, 4.66)):
            cypress(x, y, M, 0.72)
        lib.flowers(g0 + 0.22, 3.75, g1 - 0.22, 4.40, 150, 0.075, rng, ["red", "white", "pink"], 0.022)
        on_plinth((g0 + g1) / 2, 4.07, M, 0.24, 0.085, 0.62, kind=int(g0 > 3) + 1)
    pool(2.66, 3.42, 3.34, 4.72, M)
    bd.fountain(3.0, 4.07, 0.16, M, 2)
    for (x, y) in ((2.05, 5.75), (3.95, 5.75)):
        banner(x, y, M, 1.0, "cloth_purple")
    for (x, y) in ((2.40, 5.72), (3.60, 5.72)):
        on_plinth(x, y, M, 0.28, 0.10, 0.75, "bronze", kind=1)
    for (x, y) in ((0.25, 5.75), (5.75, 5.75), (1.25, 5.78), (4.75, 5.78)):
        cypress(x, y, M, 0.8)


def basilica(rng, M):
    paved(4.0, M, rng, field="travertine")
    x0, y0, x1, y1 = 0.35, 0.35, 3.65, 3.05
    z = 0.18
    lib.box(x0 - 0.10, y0 - 0.10, 0, x1 + 0.10, y1 + 0.10, z, M["travertine"], bevel=0.006)
    stair(x0 + 0.3, y0, x1 - 0.3, y1 + 0.10, z, 4, "+y", M["marble"], 0.06)
    # Arkaden in zwei Geschossen ringsum
    def arcade(p, length, n, zb, h, half):
        w = length / n
        for i in range(n):
            u = -length / 2 + w * i
            q = lambda a, b, c, zb=zb: p(a, b, c + zb)
            ww.arch_wall(q, u, u + w, u + w * 0.20, u + w * 0.80, h * 0.52, h, half, M["travertine"])
            for ex in (0, 1):
                a = p(u + w * ex, half + 0.02, 0)
                lib.cylinder(a[0], a[1], zb + 0.04, zb + h - 0.03, 0.030, M["marble"], seg=12, r_top=0.026)
                lib.cylinder(a[0], a[1], zb, zb + 0.04, 0.042, M["marble"], seg=12)
                lib.cylinder(a[0], a[1], zb + h - 0.05, zb + h, 0.030, M["marble"], seg=12, r_top=0.044)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    for (zb, h) in ((z, 0.56), (z + 0.62, 0.42)):
        arcade(place(cx, y1 - 0.05), x1 - x0, 8, zb, h, 0.05)
        arcade(place(cx, y0 + 0.05, (-1, 0)), x1 - x0, 8, zb, h, 0.05)
        arcade(place(x1 - 0.05, cy, (0, -1)), y1 - y0, 6, zb, h, 0.05)
        arcade(place(x0 + 0.05, cy, (0, 1)), y1 - y0, 6, zb, h, 0.05)
        cornice(x0 - 0.02, y0 - 0.02, x1 + 0.02, y1 + 0.02, zb + h, M, h=0.07, out=0.04)
    for x in (x0 + 0.055, x1 - 0.055):      # Eckpfeiler
        for y in (y0 + 0.055, y1 - 0.055):
            lib.box(x - 0.07, y - 0.07, z, x + 0.07, y + 0.07, z + 1.06, M["marble"], bevel=0.005)
    lib.box(x0 + 0.34, y0 + 0.34, z, x1 - 0.34, y1 - 0.34, 1.90, M["plaster_ochre"])
    lib.box(x0 + 0.05, y0 + 0.05, z + 1.09, x1 - 0.05, y1 - 0.05, z + 1.11, M["travertine"])
    # Pultdächer der Seitenschiffe
    a, b = 0.0, 0.40
    zt, zl = 1.58, 1.33
    X0, Y0, X1, Y1 = x0 - 0.06, y0 - 0.06, x1 + 0.06, y1 + 0.06
    I0, J0, I1, J1 = x0 + 0.33, y0 + 0.33, x1 - 0.33, y1 - 0.33
    v = [(X0, Y0, zl), (X1, Y0, zl), (X1, Y1, zl), (X0, Y1, zl), (I0, J0, zt), (I1, J0, zt), (I1, J1, zt), (I0, J1, zt)]
    lib.mesh("aisle_roof", v, [(1, 0, 4, 5), (2, 1, 5, 6), (3, 2, 6, 7), (0, 3, 7, 4)], M["tiles"], recalc=False)
    windows(I0, J0, I1, J1, 1.64, 0.15, 0.17, M, 0.34, mat="plaster_ochre")
    cornice(I0, J0, I1, J1, 1.90, M)
    roofed(I0, J0, I1, J1, 2.00, 0.44, M, axis="x")
    # Vorplatz: Rednerbühne, Standbilder, Händler
    lib.box(1.65, 3.56, 0, 2.35, 3.80, 0.16, M["marble"], bevel=0.006)
    for x in (0.55, 1.15, 2.85, 3.45):
        on_plinth(x, 3.62, M, 0.26, 0.09, 0.70, "bronze" if x in (0.55, 3.45) else "marble", kind=int(x * 3))


def rotunda(rng, M):
    paved(4.0, M, rng)
    cx, cy, R = 2.0, 1.52, 1.30
    lib.cylinder(cx, cy, 0, 0.14, R + 0.12, M["travertine"], seg=80)
    lib.cylinder(cx, cy, 0.14, 1.20, R, M["brick"], seg=80)
    lib.cylinder(cx, cy, 0.14, 0.42, R + 0.012, M["marble"], seg=80)
    for (z, out) in ((0.72, 0.03), (1.20, 0.05)):
        orn.turned(cx, cy, [(z, R + 0.005), (z + 0.03, R + out * 0.5), (z + 0.045, R + out), (z + 0.07, R + out), (z + 0.072, R - 0.02)], M["marble"], 80)
    for k in range(24):      # Blendbögen und Pilaster
        a = k * TAU / 24
        x, y = cx + math.cos(a) * (R + 0.012), cy + math.sin(a) * (R + 0.012)
        lib.cylinder(x, y, 0.79, 1.20, 0.028, M["marble"], seg=10)
        b = a + TAU / 48
        x, y = cx + math.cos(b) * (R - 0.012), cy + math.sin(b) * (R - 0.012)
        lib.sphere(x, y, 1.0, 0.055, M["black"], rz=0.10, seg=12, rings=8)
    lib.cylinder(cx, cy, 1.27, 1.45, R - 0.03, M["plaster_white"], seg=80)
    top = dome(cx, cy, 1.45, R - 0.03, M)
    # Vorhalle mit acht Säulen in drei Reihen
    x0, x1 = 0.92, 3.08
    y0, y1 = 2.55, 3.45
    lib.box(x0 - 0.08, 2.40, 0, x1 + 0.08, y1 + 0.08, 0.14, M["marble"], bevel=0.006)
    stair(x0, 2.4, x1, y1 + 0.08, 0.14, 4, "+y", M["marble"], 0.055)
    lib.box(x0 + 0.02, 2.30, 0.14, x1 - 0.02, 2.75, 1.24, M["marble"])
    bronze_door(2.0, 2.75, 0.40, 0.76, 0.14, M)
    for i in range(8):
        x = x0 + 0.04 + (x1 - x0 - 0.08) * i / 7
        lib.column(x, y1, 0.14, 1.05, 0.058, M["marble"])
        if i in (0, 7):
            for y in (2.92, 3.18):
                lib.column(x, y, 0.14, 1.05, 0.056, M["marble"])
        elif i in (2, 5):
            lib.column(x, 3.10, 0.14, 1.05, 0.056, M["marble"])
    cornice(x0 - 0.04, 2.45, x1 + 0.04, y1 + 0.06, 1.22, M, accent="gold", h=0.14)
    roofed(x0 - 0.04, 2.20, x1 + 0.04, y1 + 0.06, 1.36, 0.44, M, over=0.04)
    for x in (0.42, 3.58):
        on_plinth(x, 3.50, M, 0.34, 0.12, 0.95, "bronze", kind=int(x > 1))
        cypress(x, 0.30, M, 1.0)
        cypress(x, 2.95, M, 0.85)


def residence(rng, M):
    """Amtssitz des Statthalters: Peristylvilla mit Turm und Garten"""
    S = 4.0
    lib.ground_plane(0, 0, S, S, M["travertine"], z=0.004)
    for (x0, y0, x1, y1, h, ax) in ((0.25, 0.25, 3.75, 1.10, 1.02, "x"), (0.29, 1.12, 1.05, 3.05, 0.82, "y"), (2.95, 1.12, 3.71, 3.05, 0.82, "y")):
        lib.box(x0, y0, 0, x1, y1, h, M["plaster_red"])
        lib.box(x0 - 0.012, y0 - 0.012, 0, x1 + 0.012, y1 + 0.012, 0.20, M["marble"], bevel=0.004)
        pilasters(x0, y0, x1, y1, 0.20, h, M, 0.44, w=0.03)
        windows(x0, y0, x1, y1, 0.42, 0.13, 0.24, M, 0.44, "xXyY", mat="plaster_red")
        cornice(x0, y0, x1, y1, h, M, h=0.08)
        lib.hip_roof(x0, y0, x1, y1, h + 0.08, 0.30, M["tiles"], over=0.06)
    # Turm mit Aussichtsloggia
    lib.box(0.32, 0.18, 0, 1.12, 0.98, 1.72, M["plaster_red"])
    lib.box(0.308, 0.168, 0, 1.132, 0.992, 0.20, M["marble"], bevel=0.004)
    pilasters(0.32, 0.18, 1.12, 0.98, 0.20, 1.02, M, 0.40, w=0.03)
    windows(0.32, 0.18, 1.12, 0.98, 0.42, 0.13, 0.24, M, 0.40, "y", mat="plaster_red")
    pilasters(0.32, 0.18, 1.12, 0.98, 1.0, 1.72, M, 0.40, w=0.03)
    windows(0.32, 0.18, 1.12, 0.98, 1.28, 0.13, 0.24, M, 0.40, mat="plaster_red")
    cornice(0.32, 0.18, 1.12, 0.98, 1.72, M, accent="gold")
    for i in range(4):
        for j in range(4):
            if i in (0, 3) or j in (0, 3):
                lib.column(0.37 + i * 0.233, 0.23 + j * 0.233, 1.82, 0.40, 0.024, M["marble"])
    cornice(0.32, 0.18, 1.12, 0.98, 2.24, M, h=0.08)
    lib.hip_roof(0.32, 0.18, 1.12, 0.98, 2.32, 0.28, M["tiles"], over=0.06)
    # Peristyl um den Garten
    portico(1.05, 1.10, 2.95, 1.45, 0.08, 0.52, M, "+y", 0.24, 0.028, back=False)
    portico(1.05, 1.45, 1.38, 3.05, 0.08, 0.52, M, "+x", 0.27, 0.028, back=False)
    portico(2.62, 1.45, 2.95, 3.05, 0.08, 0.52, M, "-x", 0.27, 0.028, back=False)
    lawn(1.52, 1.62, 2.48, 2.95, M, rng)
    pool(1.80, 1.86, 2.20, 2.70, M)
    bd.fountain(2.0, 2.28, 0.11, M, 1)
    lib.flowers(1.58, 1.70, 1.76, 2.88, 90, 0.08, rng, ["red", "yellow", "white"], 0.022)
    lib.flowers(2.24, 1.70, 2.42, 2.88, 90, 0.08, rng, ["violet", "white", "pink"], 0.022)
    # Eingang: Vorhalle mit Giebel, davor Mauer und Bäume
    lib.box(1.38, 3.05, 0, 2.62, 3.18, 0.62, M["plaster_red"])
    lib.box(1.36, 3.03, 0.62, 2.64, 3.20, 0.67, M["marble"], bevel=0.005)
    lib.box(1.62, 3.10, 0, 2.38, 3.52, 0.10, M["marble"], bevel=0.005)
    bronze_door(2.0, 3.18, 0.26, 0.46, 0.10, M)
    for x in (1.68, 1.89, 2.11, 2.32):
        lib.column(x, 3.46, 0.10, 0.62, 0.038, M["marble"])
    cornice(1.62, 3.10, 2.38, 3.51, 0.75, M, h=0.08)
    roofed(1.62, 3.10, 2.38, 3.51, 0.83, 0.22, M)
    for (x0, x1) in ((0.22, 1.40), (2.60, 3.78)):
        lawn(x0, 3.30, x1, 3.82, M, rng)
        for k in range(3):
            cypress(x0 + 0.18 + k * 0.40, 3.56, M, 0.72)
    for x in (1.50, 2.50):
        on_plinth(x, 3.72, M, 0.24, 0.085, 0.64, kind=1)


def temple_precinct(rng, M):
    S = 6.0
    paved(S, M, rng, field="travertine")
    # Hallen an drei Seiten, vorn eine Mauer mit Torbau
    portico(0.15, 0.15, 5.85, 0.72, 0.12, 0.72, M, "+y", 0.32, ends="ab")
    portico(0.15, 0.72, 0.70, 5.55, 0.12, 0.72, M, "+x", 0.32, ends="b")
    portico(5.30, 0.72, 5.85, 5.55, 0.12, 0.72, M, "-x", 0.32, ends="b")
    import monuments
    monuments.hall_front(0.15, 5.85, 0.15, 5.55, 1.02, 11, M, rear=12)
    for (a, b) in ((0.15, 2.25), (3.75, 5.85)):
        lib.box(a, 5.55, 0, b, 5.72, 0.66, M["plaster_red"])
        lib.box(a, 5.54, 0, b, 5.73, 0.12, M["stone"], bevel=0.004)
        lib.box(a - 0.01, 5.52, 0.66, b + 0.01, 5.75, 0.72, M["marble"], bevel=0.005)
    # Propylon
    lib.box(2.20, 5.22, 0, 3.80, 5.84, 0.12, M["marble"], bevel=0.005)
    for x in (2.28, 2.62, 3.38, 3.72):
        for y in (5.30, 5.76):
            lib.column(x, y, 0.12, 0.92, 0.052, M["marble"])
    cornice(2.20, 5.22, 3.80, 5.84, 1.07, M, accent="gold")
    roofed(2.20, 5.22, 3.80, 5.84, 1.17, 0.32, M)
    # Haupttempel auf hohem Podium
    x0, y0, x1, y1 = 1.95, 1.05, 4.05, 3.75
    z = 0.46
    lib.box(x0 - 0.20, y0 - 0.20, 0, x1 + 0.20, y1 + 0.20, 0.06, M["travertine"], bevel=0.006)
    lib.box(x0 - 0.14, y0 - 0.14, 0.06, x1 + 0.14, y1 + 0.14, z - 0.05, M["marble"], bevel=0.005)
    lib.box(x0 - 0.18, y0 - 0.18, z - 0.05, x1 + 0.18, y1 + 0.18, z, M["travertine"], bevel=0.006)
    stair(x0 + 0.22, y0, x1 - 0.22, y1 + 0.18, z, 8, "+y", M["marble"], 0.055)
    for x in (x0 + 0.02, x1 - 0.02):      # Wangen der Treppe
        lib.box(x - 0.16, y1 + 0.14, 0, x + 0.16, y1 + 0.62, z, M["marble"], bevel=0.006)
        orn.statue(x, y1 + 0.42, z, M["gold"], 0.80, long=True, sleeves=False, hair="crest", hands=((0.05, -0.14, 0.46), (0.05, 0.10, 0.28)))
    peripteral(x0, y0, x1, y1, z, 1.12, 0.066, 6, 9, M)
    lib.box(x0 + 0.32, y0 + 0.30, z, x1 - 0.32, y1 - 0.62, z + 1.15, M["marble"])
    pilasters(x0 + 0.32, y0 + 0.30, x1 - 0.32, y1 - 0.62, z, z + 1.12, M, 0.48)
    bronze_door(3.0, y1 - 0.62, 0.38, 0.80, z, M)
    for i in range(2):
        lib.column(x0 + 0.42 + i * (x1 - x0 - 0.84), y1 - 0.32, z, 1.12, 0.062, M["marble"])
    cornice(x0 - 0.09, y0 - 0.09, x1 + 0.09, y1 + 0.09, z + 1.15, M, accent="gold", h=0.16, out=0.06)
    roofed(x0 - 0.09, y0 - 0.09, x1 + 0.09, y1 + 0.09, z + 1.31, 0.56, M, roof="tiles_light", over=0.06)
    # Altar mit Opferfeuer
    lib.box(2.62, 4.46, 0, 3.38, 4.98, 0.08, M["marble"], bevel=0.005)
    lib.box(2.74, 4.56, 0.08, 3.26, 4.88, 0.30, M["marble"], bevel=0.006)
    lib.box(2.70, 4.52, 0.30, 3.30, 4.92, 0.34, M["travertine"], bevel=0.006)
    for i in range(7):
        a = i * TAU / 7
        lib.cone(3.0 + math.cos(a) * 0.07, 4.72 + math.sin(a) * 0.05, 0.33, 0.50 + 0.07 * (i % 3), 0.05, M["fire"], seg=8)
    # zwei Rundtempelchen
    for cx in (1.28, 4.72):
        lib.cylinder(cx, 4.55, 0, 0.10, 0.40, M["marble"], seg=40)
        lib.cylinder(cx, 4.55, 0.10, 0.66, 0.19, M["plaster_white"], seg=32)
        for k in range(9):
            a = k * TAU / 9 + 0.17
            lib.column(cx + math.cos(a) * 0.32, 4.55 + math.sin(a) * 0.32, 0.10, 0.56, 0.028, M["marble"])
        orn.turned(cx, 4.55, [(0.69, 0.36), (0.74, 0.36), (0.75, 0.40), (0.78, 0.40), (0.79, 0.38)], M["marble"], 40)
        orn.turned(cx, 4.55, [(0.79, 0.39), (0.90, 0.24), (1.00, 0.06), (1.02, 0.02)], M["tiles"], 40)
        lib.sphere(cx, 4.55, 1.06, 0.04, M["gold"])
    for (x, y) in ((1.10, 1.25), (1.10, 2.15), (1.10, 3.05), (4.90, 1.25), (4.90, 2.15), (4.90, 3.05)):
        lib.box(x - 0.18, y - 0.18, 0, x + 0.18, y + 0.18, 0.05, M["marble"], bevel=0.005)
        cypress(x, y, M, 1.05)
    for (x, y) in ((2.30, 5.02), (3.70, 5.02)):
        orn_brazier(x, y, M, rng, 1.2)


def quadriga(cx, cy, top, M):
    """Vergoldetes Viergespann, Blick nach +y"""
    import bpy
    from mathutils import Matrix, Vector
    before = set(bpy.data.objects)
    for k in range(4):
        bd.horse(cx + 0.30, cy - 0.27 + k * 0.18, top, M["gold"], s=0.95)
    lib.box(cx - 0.30, cy - 0.14, top + 0.05, cx - 0.02, cy + 0.14, top + 0.12, M["gold"], bevel=0.01)
    lib.box(cx - 0.06, cy - 0.15, top + 0.10, cx - 0.02, cy + 0.15, top + 0.30, M["gold"], bevel=0.012)
    for s in (-1, 1):
        lib.box(cx - 0.28, cy + s * 0.15 - 0.012, top + 0.10, cx - 0.04, cy + s * 0.15 + 0.012, top + 0.24, M["gold"], bevel=0.01)
        n = 20
        for i in range(n):
            a, b = i * TAU / n, (i + 1) * TAU / n
            bd.limb((cx - 0.17 + math.cos(a) * 0.09, cy + s * 0.18, top + 0.09 + math.sin(a) * 0.09), (cx - 0.17 + math.cos(b) * 0.09, cy + s * 0.18, top + 0.09 + math.sin(b) * 0.09), 0.012, M["gold"], 0.012)
    orn.statue(cx - 0.17, cy, top + 0.12, M["gold"], 0.85, facing=(1, 0), long=True, toga="x", hair="wreath", hands=((0.12, -0.05, 0.36), (0.10, 0.10, 0.52)))
    bpy.context.view_layer.update()
    c = Vector(lib.g2b(cx, cy, 0))
    rot = Matrix.Translation(c) @ Matrix.Rotation(math.radians(-90), 4, "Z") @ Matrix.Translation(-c)
    for ob in set(bpy.data.objects) - before:
        ob.matrix_world = rot @ ob.matrix_world


def triumphal_arch(rng, M):
    paved(3.0, M, rng, field="travertine")
    cx, cy = 1.5, 1.5
    half = 0.44
    p = place(cx, cy)
    H = 1.42
    ww.arch_wall(p, -0.46, 0.46, -0.30, 0.30, 0.74, H, half, M["marble"], 24)
    for s in (-1, 1):
        q = place(cx + s * 0.81, cy)
        ww.arch_wall(q, -0.35, 0.35, -0.17, 0.17, 0.46, 0.92, half, M["marble"], 18)
        ww.bar(q, -0.35, 0.35, -half, half, 0.92, H, M["marble"], 0.004)
        for f in (-1, 1):      # Reliefplatte und Rundbilder über den Seitenbögen
            ww.bar(q, -0.23, 0.23, *sorted((f * half, f * (half + 0.018))), 0.98, 1.05, M["travertine"], 0.004)
            for k in (-1, 1):
                x, y, _ = q(k * 0.12, f * (half + 0.004), 0)
                lib.sphere(x, y, 1.20, 0.085, M["travertine"], rz=0.085, seg=20)
                lib.sphere(x, y + f * 0.06, 1.20, 0.040, M["marble"], rz=0.055, seg=12)
    base = 0.26
    for f in (-1, 1):
        for u in (-1.12, -0.40, 0.40, 1.12):      # frei stehende Säulen auf Sockeln, darüber Gefangene
            x, y, _ = p(u, f * (half + 0.13), 0)
            lib.box(x - 0.10, y - 0.10, 0, x + 0.10, y + 0.10, 0.05, M["travertine"], bevel=0.005)
            lib.box(x - 0.08, y - 0.08, 0.05, x + 0.08, y + 0.08, base - 0.03, M["marble"], bevel=0.005)
            lib.box(x - 0.095, y - 0.095, base - 0.03, x + 0.095, y + 0.095, base, M["travertine"], bevel=0.005)
            lib.column(x, y, base, H - base - 0.03, 0.055, M["marble"])
            lib.box(x - 0.085, y - 0.10, H, x + 0.085, y + 0.10, H + 0.14, M["marble"], bevel=0.005)
            orn.statue(x, y, H + 0.14, M["travertine"], 0.62, facing=(0, f), long=True, cloak="x")
    X, Y = 1.18, half
    cornice(cx - X, cy - Y, cx + X, cy + Y, H, M, h=0.14, accent="gold", out=0.07)
    lib.box(cx - X + 0.04, cy - Y + 0.04, H + 0.14, cx + X - 0.04, cy + Y - 0.04, H + 0.66, M["marble"], bevel=0.005)
    for f in (-1, 1):
        ww.bar(p, -0.52, 0.52, *sorted((f * (Y - 0.05), f * (Y - 0.02))), H + 0.22, H + 0.58, M["travertine"], 0.004)
        for r in range(4):      # Inschrift aus Bronzebuchstaben
            z = H + 0.51 - r * 0.075
            u = -0.44
            while u < 0.42:
                w = rng.uniform(0.018, 0.034)
                if rng.random() > 0.16:
                    ww.bar(p, u, u + w, *sorted((f * (Y - 0.03), f * (Y - 0.008))), z - 0.045, z, M["bronze"])
                u += w + 0.013
    cornice(cx - X + 0.04, cy - Y + 0.04, cx + X - 0.04, cy + Y - 0.04, H + 0.66, M, h=0.10)
    top = H + 0.76
    quadriga(cx, cy, top, M)
    for (x, y) in ((0.30, 2.72), (2.70, 2.72), (0.30, 0.28), (2.70, 0.28)):
        orn_brazier(x, y, M, rng, 1.1)
    bpy.context.view_layer.update()


def victory_column(rng, M):
    paved(2.0, M, rng)
    for i in range(3):
        d = 0.62 - i * 0.07
        lib.box(1 - d, 1 - d, i * 0.05, 1 + d, 1 + d, (i + 1) * 0.05, M["travertine"], bevel=0.005)
    lib.box(0.60, 0.60, 0.15, 1.40, 1.40, 0.58, M["marble"], bevel=0.006)
    cornice(0.60, 0.60, 1.40, 1.40, 0.58, M, h=0.09, accent="gold")
    for (x, y) in ((0.58, 0.58), (1.42, 0.58), (0.58, 1.42), (1.42, 1.42)):      # Adler an den Ecken
        lib.sphere(x, y, 0.72, 0.045, M["bronze"], rz=0.07)
        lib.sphere(x, y, 0.81, 0.026, M["bronze"])
        for s in (-1, 1):
            bd.limb((x, y, 0.76), (x + s * 0.07, y - s * 0.07 * (1 if (x - 1) * (y - 1) > 0 else -1), 0.80), 0.026, M["bronze"], 0.008)
    bronze_door(1.0, 1.40, 0.16, 0.28, 0.16, M)
    # Säulenschaft mit umlaufendem Reliefband
    z0, z1 = 0.67, 3.05
    orn.turned(1, 1, [(z0, 0.30), (z0 + 0.05, 0.30), (z0 + 0.08, 0.27), (z0 + 0.12, 0.29), (z0 + 0.15, 0.245)], M["marble"], 48)
    orn.turned(1, 1, [(z0 + 0.14, 0.232), (z1 * 0.6, 0.226), (z1, 0.200)], M["marble"], 48)
    turns = 11
    n = turns * 40
    pts = []
    for i in range(n + 1):
        a, t = i / 40 * TAU, i / n
        r = 0.236 - 0.032 * t
        pts.append((1 + math.cos(a) * r, 1 + math.sin(a) * r, z0 + 0.16 + (z1 - z0 - 0.20) * t))
    for p, q in zip(pts, pts[1:]):
        bd.limb(p, q, 0.0085, M["travertine"], 0.0085)
    pitch = (z1 - z0 - 0.20) / turns
    for i in range(turns * 26):      # Figuren zwischen den Windungen
        a = i / 26 * TAU + 0.1
        t = i / (turns * 26)
        r = 0.231 - 0.030 * t
        z = z0 + 0.16 + (z1 - z0 - 0.20) * (i / 26 / turns) + pitch * 0.45
        if z > z1 - 0.06:
            break
        x, y = 1 + math.cos(a) * r, 1 + math.sin(a) * r
        h = pitch * rng.uniform(0.24, 0.32)
        lib.sphere(x, y, z, 0.014, M["marble"], rz=h, seg=6, rings=5)
        lib.sphere(x, y, z + h * 1.05, 0.011, M["marble"], seg=6, rings=5)
    orn.turned(1, 1, [(z1 - 0.01, 0.205), (z1 + 0.03, 0.215), (z1 + 0.09, 0.285), (z1 + 0.10, 0.285)], M["marble"], 48)
    lib.box(0.70, 0.70, z1 + 0.10, 1.30, 1.30, z1 + 0.15, M["marble"], bevel=0.006)
    lib.cylinder(1, 1, z1 + 0.15, z1 + 0.33, 0.13, M["marble"], seg=28)
    orn.statue(1, 1, z1 + 0.33, M["gold"], 1.05, sleeves=False, cloak="x", hair="wreath", hands=((0.05, -0.15, 0.48), (0.10, 0.08, 0.38)))
    x, y, _ = walkers.Rig(1, 1, (0, 1), 1.05, 0).p(0.055, -0.155, 0)
    bd.limb((x, y, z1 + 0.34), (x, y, z1 + 1.10), 0.009, M["gold"], 0.007)
    for (x, y) in ((0.22, 1.78), (1.78, 1.78), (0.22, 0.22), (1.78, 0.22)):
        lib.box(x - 0.14, y - 0.14, 0, x + 0.14, y + 0.14, 0.06, M["marble"], bevel=0.005)
        lib.blob(x, y, 0.16, 0.12, M["foliage"], rz=0.12, disp=0.08, subdiv=3, seed=int(x * 10 + y))


def colossus(rng, M):
    paved(3.0, M, rng, field="travertine")
    for i in range(5):
        d = 1.18 - i * 0.075
        lib.box(1.5 - d, 1.5 - d, i * 0.055, 1.5 + d, 1.5 + d, (i + 1) * 0.055, M["marble"], bevel=0.005)
    z = 0.275
    lib.box(0.80, 0.80, z, 2.20, 2.20, 1.02, M["marble"], bevel=0.006)
    pilasters(0.80, 0.80, 2.20, 2.20, z, 1.02, M, 0.47)
    for (f, x, y) in (("+y", 1.5, 2.20), ("+x", 2.20, 1.5), ("-y", 1.5, 0.80), ("-x", 0.80, 1.5)):
        lib.wall_box(x, y, -0.16, 0.16, 0.0, 0.022, z + 0.16, z + 0.58, f, M["bronze"], bevel=0.004)
        for k in range(5):
            lib.wall_box(x, y, -0.12, 0.12 - 0.05 * (k % 2), 0.02, 0.030, z + 0.24 + k * 0.06, z + 0.265 + k * 0.06, f, M["gold"])
    cornice(0.80, 0.80, 2.20, 2.20, 1.02, M, h=0.13, accent="gold", out=0.07)
    lib.box(1.02, 1.02, 1.15, 1.98, 1.98, 1.25, M["travertine"], bevel=0.008)
    s = 3.5
    m = orn.OneStone(M["bronze"])
    R = walkers.Rig(1.5, 1.5, (0, 1), s, 1.25)
    k = walkers.person(m, 0.0, "x", rig=R, sleeves=False, cloak="x", hair="curly", feet=((0.045, -0.040), (-0.035, 0.040)), hands=((0.05, -0.12, 0.66), (0.06, 0.13, 0.30)))
    # Strahlenkranz, Fackel, Weltkugel in Gold
    f, _, hz = k["head"]
    for i in range(11):
        a = math.pi * (i + 0.5) / 11
        R.tube([(f - 0.005, math.cos(a) * 0.040, hz + 0.010 + math.sin(a) * 0.045), (f - 0.010, math.cos(a) * 0.082, hz + 0.014 + math.sin(a) * 0.095)], [0.0055, 0.0010], M["gold"], seg=7)
    R.tube([(0.055, -0.125, 0.60), (0.058, -0.128, 0.72)], [0.008, 0.014], M["gold"], seg=12)
    R.tube([(0.058, -0.128, 0.72), (0.058, -0.128, 0.735)], [0.026, 0.028], M["gold"], seg=14)
    for i in range(6):
        a = i * TAU / 6
        x, y, zz = R.p(0.058 + math.cos(a) * 0.010, -0.128 + math.sin(a) * 0.010, 0.735)
        lib.cone(x, y, zz, zz + 0.18 + 0.06 * (i % 3), 0.045, M["fire"], seg=9)
    R.ball(0.075, 0.140, 0.315, 0.032, M["gold"])
    for (x, y) in ((0.28, 2.72), (2.72, 2.72), (0.28, 0.28), (2.72, 0.28)):
        orn_brazier(x, y, M, rng, 1.3)
    for (x, y) in ((1.05, 2.78), (1.95, 2.78)):
        bd.bench(x, y, M)


# ================================================================ Leuchtturm (Ufer: Wasser bei +x)
def lighthouse(rng, M):
    lib.ground_plane(0.0, 0.0, 2.05, 3.0, M["travertine"], z=0.004)
    # Mole aus Quadern ins Wasser, davor Felsblöcke
    lib.box(1.85, 0.16, -0.22, 2.80, 2.84, 0.10, M["stone"], bevel=0.008)
    lib.box(1.80, 0.12, 0.10, 2.84, 2.88, 0.16, M["travertine"], bevel=0.008)
    for i in range(26):
        t = i / 25
        x, y = (2.86 + rng.uniform(-0.02, 0.07), 0.14 + t * 2.72) if i % 5 else (2.1 + rng.uniform(0, 0.6), rng.choice((0.09, 2.91)))
        lib.blob(x, y, -0.04, rng.uniform(0.07, 0.13), M["rock"], rz=0.10, disp=0.35, subdiv=3, seed=i)
    cx, cy = 1.28, 1.5
    lib.box(cx - 0.98, cy - 0.98, 0, cx + 0.98, cy + 0.98, 0.16, M["travertine"], bevel=0.006)
    lib.box(cx - 0.90, cy - 0.90, 0.16, cx + 0.90, cy + 0.90, 0.52, M["stone"], bevel=0.006)
    lib.box(cx - 0.94, cy - 0.94, 0.52, cx + 0.94, cy + 0.94, 0.58, M["marble"], bevel=0.006)
    for (x, y) in ((-0.86, -0.86), (0.86, -0.86), (-0.86, 0.86), (0.86, 0.86)):
        orn.turned(cx + x, cy + y, [(0.58, 0.05), (0.62, 0.05), (0.64, 0.025), (0.70, 0.055), (0.76, 0.05)], M["marble"], 14)
    for s in (-1, 1):      # Brüstung
        for (a, b, c, d) in ((-0.86, s * 0.86, 0.86, s * 0.86), (s * 0.86, -0.86, s * 0.86, 0.86)):
            lib.box(cx + min(a, c) - 0.02, cy + min(b, d) - 0.02, 0.58, cx + max(a, c) + 0.02, cy + max(b, d) + 0.02, 0.68, M["marble"], bevel=0.004)

    def tier(r0, r1, z0, z1, n, mat):
        ph = math.pi / n
        v = [(cx + math.cos(ph + k * TAU / n) * r, cy + math.sin(ph + k * TAU / n) * r, z) for (r, z) in ((r0, z0), (r1, z1)) for k in range(n)]
        lib.mesh("tier", v, [tuple(range(n - 1, -1, -1)), tuple(range(n, 2 * n))] + [(k, (k + 1) % n, n + (k + 1) % n, n + k) for k in range(n)], M[mat])
        return ph
    q = math.sqrt(2)
    tier(0.66 * q, 0.56 * q, 0.58, 1.95, 4, "travertine")
    for f in range(4):      # Fensterreihen, Tür
        d = [(0, 1), (1, 0), (0, -1), (-1, 0)][f]
        face = ["+y", "+x", "-y", "-x"][f]
        for lvl in range(3):
            z = 0.86 + lvl * 0.36
            r = 0.66 - 0.10 * (z - 0.58) / 1.37 - 0.004
            for u in ((-0.26, 0.26) if lvl or f else (-0.34, 0.34)):
                lib.window(cx + d[0] * r + abs(d[1]) * u, cy + d[1] * r + abs(d[0]) * u, z, 0.10, 0.19, face, M["travertine"])
    bronze_door(cx, cy + 0.655, 0.24, 0.44, 0.58, M)
    lib.box(cx - 0.62, cy - 0.62, 1.95, cx + 0.62, cy + 0.62, 2.03, M["marble"], bevel=0.006)
    lib.box(cx - 0.58, cy - 0.58, 2.03, cx + 0.58, cy + 0.58, 2.10, M["marble"], bevel=0.004)
    for (x, y) in ((-0.55, -0.55), (0.55, -0.55), (-0.55, 0.55), (0.55, 0.55)):      # Tritonen auf den Ecken
        orn.statue(cx + x, cy + y, 2.10, M["bronze"], 0.42, facing=(x / 0.55, 0), sleeves=False, hands=((0.10, -0.03, 0.44), None))
    tier(0.44, 0.38, 2.10, 2.95, 8, "marble")
    for k in range(8):
        a = k * TAU / 8
        x, y = cx + math.cos(a) * 0.385, cy + math.sin(a) * 0.385
        lib.sphere(x, y, 2.58, 0.040, M["lamp" if lib.LIGHTS else "black"], rz=0.095, seg=12)
    orn.turned(cx, cy, [(2.95, 0.40), (2.98, 0.45), (3.03, 0.45), (3.035, 0.28)], M["marble"], 32)
    for k in range(14):
        a = k * TAU / 14
        lib.cylinder(cx + math.cos(a) * 0.42, cy + math.sin(a) * 0.42, 3.03, 3.13, 0.012, M["bronze"], seg=6)
        b = (k + 1) * TAU / 14
        bd.limb((cx + math.cos(a) * 0.42, cy + math.sin(a) * 0.42, 3.13), (cx + math.cos(b) * 0.42, cy + math.sin(b) * 0.42, 3.13), 0.010, M["bronze"], 0.010)
    # Laterne: Säulenkranz, Feuer, Kegeldach, Standbild
    lib.cylinder(cx, cy, 3.03, 3.12, 0.25, M["marble"], seg=28)
    for k in range(8):
        a = k * TAU / 8 + 0.2
        lib.column(cx + math.cos(a) * 0.205, cy + math.sin(a) * 0.205, 3.12, 0.40, 0.026, M["marble"])
    orn.turned(cx, cy, [(3.12, 0.05), (3.18, 0.11), (3.21, 0.11), (3.19, 0.05)], M["bronze"], 18)
    for i in range(9):
        a = i * TAU / 9
        lib.cone(cx + math.cos(a) * 0.045, cy + math.sin(a) * 0.045, 3.18, 3.34 + 0.05 * (i % 3), 0.05, M["fire"], seg=8)
    orn.turned(cx, cy, [(3.55, 0.26), (3.60, 0.27), (3.61, 0.25), (3.72, 0.12), (3.78, 0.05), (3.80, 0.05)], M["bronze"], 28)
    orn.statue(cx, cy, 3.80, M["gold"], 0.62, facing=(1, 0), sleeves=False, cloak="x", hands=((0.05, -0.14, 0.46), None))
    for (x, y) in ((2.62, 0.45), (2.62, 2.55)):
        lib.cylinder(x, y, 0.16, 0.27, 0.045, M["stone_dark"], seg=12, r_top=0.055)
    for k in range(5):
        bd.crate(2.12 + (k % 3) * 0.15, 0.42 + (k // 3) * 0.16, M, 0.055)


CATALOG = {"senate": (senate, 4), "palace": (palace, 6), "basilica": (basilica, 4), "rotunda": (rotunda, 4), "residence": (residence, 4), "temple_precinct": (temple_precinct, 6),
           "triumphal_arch": (triumphal_arch, 3), "victory_column": (victory_column, 2), "colossus": (colossus, 3)}
SHORE = {"lighthouse": (lighthouse, 3)}
