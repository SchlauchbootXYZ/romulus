#!/usr/bin/env python3
"""Rendert die Bodentexturen aus echter Geometrie: Halme, Laub, Kiesel, Risse, Pflastersteine.

Kamera und Sonne sind dieselben wie bei den Gebäuden. Jede Textur ist ein kachelbares Bildschirmrechteck
von 512 × 256 Spielpixeln (Feldachsen: x = 8(u+v), y = 8(v-u)) in vierfacher Auflösung. Im Alphakanal steht
die Höhe des Bodens (zum Überblenden) oder beim Pflaster ein Zufallswert je Stein.

Aufruf: python tools/art/ground.py [name …]   (benötigt Blender als Python-Modul)
        python tools/art/ground.py --hd [name …]   für die Grafikstufe Ultra: sechsfache Auflösung ohne eingemaltes Licht,
        dazu assets/hd/ground_<name>_f.webp mit Flächenrichtung im Bild (Rot rechts, Grün oben) und offenem Himmel (Blau)
"""
import math
import os
import sys
import time

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bpy  # noqa: E402
import lib  # noqa: E402
from PIL import Image  # noqa: E402

OUT = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "textures")) + "/"
HD = "--hd" in sys.argv
RES = 6 if HD else 4
W, H = 512 * RES, 256 * RES
SPAN = 8.0          # Felder je Periode entlang u und v
MARGIN = 0.05


def lin(c):
    c = np.asarray(c, np.float64)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


# ------------------------------------------------------------------ Kachelbares Rauschen
def noise(n, lo, hi, seed, beta=1.6):
    """Periodisches Rauschen n × n mit Wellenzahlen lo..hi je Periode, Mittel 0, Streuung 1."""
    rng = np.random.default_rng(seed)
    f = np.fft.fft2(rng.standard_normal((n, n)))
    k = np.fft.fftfreq(n) * n
    r = np.hypot(*np.meshgrid(k, k))
    amp = np.where((r >= lo) & (r <= hi), 1.0 / np.maximum(r, 1) ** (beta / 1.0), 0)
    out = np.real(np.fft.ifft2(f * amp))
    return ((out - out.mean()) / out.std()).astype(np.float32)


def sample(a, u, v):
    n = a.shape[0]
    return a[(np.floor(v * n).astype(int)) % n, (np.floor(u * n).astype(int)) % n]


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def blend(a, b, t):
    return a + (b - a) * t[..., None]


def world(u, v, z):
    """Periodenkoordinaten -> Blender (y gespiegelt wie in lib)."""
    return np.stack([SPAN * (u + v), -SPAN * (v - u), z], -1)


# ------------------------------------------------------------------ Netze
_material = None


def material(rough=0.9):
    m = bpy.data.materials.new("ground")
    m.use_nodes = True
    n = m.node_tree.nodes
    b = n["Principled BSDF"]
    b.inputs["Roughness"].default_value = rough
    b.inputs["Specular IOR Level"].default_value = 0.25
    a = n.new("ShaderNodeVertexColor")
    a.layer_name = "Col"
    m.node_tree.links.new(a.outputs[0], b.inputs["Base Color"])
    return m


def mesh(co, faces, col, mat, flat=False):
    """co: V × 3, faces: F × k, col: V × 3 (sRGB)."""
    me = bpy.data.meshes.new("g")
    k = faces.shape[1]
    me.vertices.add(len(co))
    me.vertices.foreach_set("co", co.astype(np.float32).ravel())
    me.loops.add(faces.size)
    me.loops.foreach_set("vertex_index", faces.astype(np.int32).ravel())
    me.polygons.add(len(faces))
    me.polygons.foreach_set("loop_start", np.arange(0, faces.size, k, dtype=np.int32))
    me.polygons.foreach_set("use_smooth", np.full(len(faces), not flat))
    attr = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    rgba = np.ones((len(co), 4), np.float32)
    rgba[:, :3] = lin(np.clip(col, 0, 1))
    attr.data.foreach_set("color", rgba.ravel())
    me.update()
    me.materials.append(mat)
    lib._link(bpy.data.objects.new("g", me))


def relief(h, col, mat):
    """Bodenfläche aus einem periodischen Höhenfeld (in Feldern) mit Farbe je Punkt."""
    n = h.shape[0]
    m = int(n * MARGIN)
    i = np.arange(-m, n + m + 1)
    vv, uu = np.meshgrid(i, i, indexing="ij")
    co = world(uu / n, vv / n, h[vv % n, uu % n]).reshape(-1, 3)
    c = col[vv % n, uu % n].reshape(-1, 3)
    s = len(i)
    a = (np.arange(s - 1)[:, None] * s + np.arange(s - 1)[None, :]).ravel()
    mesh(co, np.stack([a, a + s, a + s + 1, a + 1], -1), c, mat)


def spread(rng, count, density=None):
    """Zufallsorte (u, v); density: periodisches Feld 0..1, das die Dichte steuert."""
    u, v = rng.random(count), rng.random(count)
    if density is not None:
        keep = rng.random(count) < sample(density, u, v)
        u, v = u[keep], v[keep]
    return u, v


def wrapped(u, v):
    """Kopien über den Kachelrand; liefert u, v und den Index des Originals."""
    us, vs, ids = [], [], []
    for du in (-1, 0, 1):
        for dv in (-1, 0, 1):
            a, b = u + du, v + dv
            k = np.nonzero((a > -MARGIN) & (a < 1 + MARGIN) & (b > -MARGIN) & (b < 1 + MARGIN))[0]
            us.append(a[k]); vs.append(b[k]); ids.append(k)
    return np.concatenate(us), np.concatenate(vs), np.concatenate(ids)


def blades(rng, u, v, ground, length, width, base, tip, mat, lean=0.55, seg=3):
    """Grashalme: gebogene, spitz zulaufende Streifen. length/width/base/tip je Halm."""
    n = len(u)
    ang, lean = rng.random(n) * math.tau, lean * (0.3 + rng.random(n))
    face = ang + math.pi / 2 + rng.normal(0, 0.5, n)
    uu, vv, k = wrapped(u, v)
    root = world(uu, vv, sample(ground, uu, vv) - 0.003)
    t = np.linspace(0, 1, seg + 1)
    d = np.stack([np.cos(ang), np.sin(ang), np.zeros(n)], -1)[k]
    s = np.stack([np.cos(face), np.sin(face), np.zeros(n)], -1)[k]
    co, col = [], []
    for ti in t:
        out = d * (length * lean * ti ** 1.7)[k, None]
        out[:, 2] += (length * (ti - 0.32 * lean * ti ** 2))[k]
        half = s * (width * 0.5 * (1 - ti ** 1.5 * 0.92))[k, None]
        c = base + (tip - base) * ti ** 0.8
        co += [root + out - half, root + out + half]
        col += [c[k], c[k]]
    m = len(uu)
    co = np.stack(co, 1).reshape(-1, 3)
    col = np.stack(col, 1).reshape(-1, 3)
    o = np.arange(m)[:, None] * 2 * (seg + 1)
    f = np.concatenate([o + np.array([[2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2]]) for i in range(seg)])
    mesh(co, f, col, mat)


def leaves(rng, u, v, ground, size, color, mat, lift=0.01, tilt=0.35, aspect=0.55):
    """Flache Blätter oder Blüten als leicht gekippte Rauten mit Mittelrippe."""
    n = len(u)
    ang = rng.random(n) * math.tau
    ax = np.stack([np.cos(ang), np.sin(ang), rng.normal(0, tilt, n)], -1)
    ay = np.stack([-np.sin(ang), np.cos(ang), rng.normal(0, tilt, n)], -1) * aspect
    uu, vv, k = wrapped(u, v)
    c = world(uu, vv, sample(ground, uu, vv) + (lift * (0.4 + rng.random(n)))[k])
    s = (size * 0.5)[k, None]
    up = np.array([0, 0, 1.0]) * s * 0.25
    pts = [c - ax[k] * s, c - ay[k] * s + up, c + ax[k] * s, c + ay[k] * s + up, c]
    m = len(uu)
    co = np.stack(pts, 1).reshape(-1, 3)
    col = np.repeat(color[k], 5, 0)
    col[4::5] *= 0.86
    o = np.arange(m)[:, None] * 5
    mesh(co, np.concatenate([o + np.array([[0, 1, 4]]), o + np.array([[1, 2, 4]]), o + np.array([[2, 3, 4]]), o + np.array([[3, 0, 4]])]), col, mat, True)


def _ico():
    import bmesh
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
    co = np.array([p.co[:] for p in bm.verts])
    f = np.array([[p.index for p in q.verts] for q in bm.faces])
    bm.free()
    return co, f


def pebbles(rng, u, v, ground, size, color, mat, flatness=0.6, sink=0.25, rough=0.16):
    """Kiesel und Steine: verformte Kugeln."""
    base, f = _ico()
    n, p = len(u), len(base)
    ang = rng.random(n) * math.tau
    sc = np.stack([1 + rng.normal(0, 0.18, n), 0.78 + rng.normal(0, 0.12, n), flatness * (0.8 + 0.4 * rng.random(n))], -1)
    shape = base[None] * sc[:, None] * (1 + rng.normal(0, rough, (n, p, 1)) * 0.5)
    x = shape[..., 0] * np.cos(ang)[:, None] - shape[..., 1] * np.sin(ang)[:, None]
    y = shape[..., 0] * np.sin(ang)[:, None] + shape[..., 1] * np.cos(ang)[:, None]
    shape = np.stack([x, y, shape[..., 2] + flatness * (1 - 2 * sink)], -1) * (size * 0.5)[:, None, None]
    uu, vv, k = wrapped(u, v)
    co = (shape[k] + world(uu, vv, sample(ground, uu, vv))[:, None]).reshape(-1, 3)
    col = np.repeat(color[k], p, 0) * (0.92 + 0.16 * rng.random((len(k) * p, 1)))
    o = np.arange(len(k))[:, None, None] * p
    mesh(co, (f[None] + o).reshape(-1, 3), col, mat)


def tint(rng, n, color, spread_=0.10, hue=0.03):
    """n Farben um einen Mittelwert: Helligkeit und Farbton streuen."""
    return np.clip(np.asarray(color) * (1 + rng.normal(0, spread_, (n, 1))) + rng.normal(0, hue, (n, 3)), 0.02, 0.98)


def pick(rng, n, colors, weights=None):
    return np.asarray(colors)[rng.choice(len(colors), n, p=weights)]


# ------------------------------------------------------------------ Zellmuster (Pflaster, Risse, Fels)
def cells(n, count, seed, jitter=0.36, relax=2):
    """Periodisches Voronoi: Abstand zur Zellgrenze (in Feldern) und Zellnummer je Bildpunkt."""
    rng = np.random.default_rng(seed)
    gx, gy = np.meshgrid(np.arange(count), np.arange(count))
    pts = np.stack([(gx + 0.5 + 0.5 * (gy % 2) + rng.uniform(-jitter, jitter, gx.shape)) / count,
                    (gy + 0.5 + rng.uniform(-jitter, jitter, gx.shape)) / count], -1).reshape(-1, 2)
    yy, xx = np.meshgrid((np.arange(n) + 0.5) / n, (np.arange(n) + 0.5) / n, indexing="ij")
    cy, cx = (yy * count).astype(int), (xx * count).astype(int)

    def search(border):
        best, best_id = np.full((n, n), 9.0), np.zeros((n, n), int)
        rel = {}
        for j in range(-2, 3):
            for i in range(-2, 3):
                k = ((cy + j) % count) * count + (cx + i) % count
                dx = (pts[k, 0] - xx + 0.5) % 1.0 - 0.5
                dy = (pts[k, 1] - yy + 0.5) % 1.0 - 0.5
                d = dx * dx + dy * dy
                m = d < best
                best, best_id = np.where(m, d, best), np.where(m, k, best_id)
                if border:
                    rel[(j, i)] = (k, dx, dy)
        if not border:
            return best_id
        ox = (pts[best_id, 0] - xx + 0.5) % 1.0 - 0.5
        oy = (pts[best_id, 1] - yy + 0.5) % 1.0 - 0.5
        edge = np.full((n, n), 9.0)
        for k, dx, dy in rel.values():
            ex, ey = dx - ox, dy - oy
            ln = np.hypot(ex, ey)
            d = ((ox + dx) * 0.5 * ex + (oy + dy) * 0.5 * ey) / np.maximum(ln, 1e-6)
            edge = np.where(k != best_id, np.minimum(edge, d), edge)
        return edge * SPAN * math.sqrt(2), best_id
    for _ in range(relax):
        ids = search(False).ravel()
        dx = (xx.ravel() - pts[ids, 0] + 0.5) % 1.0 - 0.5
        dy = (yy.ravel() - pts[ids, 1] + 0.5) % 1.0 - 0.5
        cnt = np.maximum(np.bincount(ids, minlength=len(pts)), 1)
        pts[:, 0] += 0.6 * np.bincount(ids, dx, len(pts)) / cnt
        pts[:, 1] += 0.6 * np.bincount(ids, dy, len(pts)) / cnt
    return search(True)


# ------------------------------------------------------------------ Böden
def grass(rng, m, lush=False):
    n = 1000
    big, mid, fine = noise(n, 1, 7, 11 + lush), noise(n, 6, 40, 12 + lush), noise(n, 40, 300, 13)
    h = mid * 0.012 + fine * 0.003
    soil = np.array([0.33, 0.31, 0.15]) if not lush else np.array([0.26, 0.28, 0.12])
    relief(h, blend(np.broadcast_to(soil, (n, n, 3)), np.array([0.30, 0.36, 0.14]), smooth(mid, -0.6, 1.0)) * (1 + 0.10 * fine[..., None]), m)
    dens = np.clip(0.99 + 0.05 * mid + 0.03 * big, 0.80, 1)
    u, v = spread(rng, 560000 if lush else 520000, dens)
    k = len(u)
    patch = sample(big, u, v) + rng.normal(0, 0.5, k)
    cool, warm, dry = (np.array(c) for c in (((0.37, 0.47, 0.17), (0.45, 0.52, 0.20), (0.66, 0.62, 0.34)) if not lush else ((0.30, 0.46, 0.15), (0.38, 0.52, 0.18), (0.58, 0.62, 0.30))))
    tip = blend(np.broadcast_to(cool, (k, 3)), warm, smooth(patch, -1.2, 1.2))
    straw = rng.random(k) < np.where(patch > 0.6, 0.15, 0.08) * (0.5 if lush else 1)
    tip = np.where(straw[:, None], dry, tip) * (1 + rng.normal(0, 0.12, (k, 1)))
    ln = (0.070 if lush else 0.055) * (0.55 + 0.9 * rng.random(k)) * (1 + 0.25 * sample(mid, u, v))
    blades(rng, u, v, h, ln, np.full(k, 0.0085), tip * 0.70, tip, m)
    # einzelne höhere Büschel
    cu, cv = spread(rng, 700 if lush else 520, np.clip(0.4 + 0.5 * big, 0, 1))
    tu, tv = np.repeat(cu, 34) + rng.normal(0, 0.0016, len(cu) * 34), np.repeat(cv, 34) + rng.normal(0, 0.0016, len(cu) * 34)
    c = np.repeat(tint(rng, len(cu), (0.39, 0.50, 0.18), 0.10, 0.02), 34, 0)
    blades(rng, tu % 1, tv % 1, h, 0.10 * (0.6 + 0.6 * rng.random(len(tu))), np.full(len(tu), 0.009), c * 0.7, c * 1.06, m, 0.8)
    # Klee und Kräuter
    u, v = spread(rng, 26000 if lush else 12000, smooth(mid - 0.3 * big, 0.2, 1.4))
    leaves(rng, u, v, h, 0.024 + 0.018 * rng.random(len(u)), tint(rng, len(u), (0.28, 0.46, 0.17)), m, 0.05, 0.25, 0.8)
    # Blüten
    spots = smooth(noise(n, 5, 18, 21 + lush), 0.9, 2.0)
    u, v = spread(rng, 9000 if lush else 3000, spots)
    leaves(rng, u, v, h, 0.020 + 0.012 * rng.random(len(u)), pick(rng, len(u), [(0.96, 0.94, 0.86), (0.95, 0.82, 0.30), (0.80, 0.55, 0.72), (0.86, 0.28, 0.18)], [0.5, 0.3, 0.12, 0.08]), m, 0.085, 0.2, 1.0)
    u, v = spread(rng, 900, np.clip(0.5 - 0.4 * mid, 0, 1))
    pebbles(rng, u, v, h, 0.02 + 0.03 * rng.random(len(u)) ** 2, tint(rng, len(u), (0.60, 0.55, 0.46)), m)
    return mid


def meadow(rng, m):
    return grass(rng, m, True)


def forest(rng, m):
    n = 1000
    big, mid, fine = noise(n, 1, 8, 31), noise(n, 6, 40, 32), noise(n, 40, 300, 33)
    h = mid * 0.018 + fine * 0.004
    moss = smooth(big + mid * 0.6, -0.9, 1.1)
    relief(h, blend(np.broadcast_to(np.array([0.30, 0.24, 0.14]), (n, n, 3)), np.array([0.27, 0.33, 0.14]), moss) * (1 + 0.12 * fine[..., None]), m)
    u, v = spread(rng, 60000, np.clip(0.95 - 0.7 * moss, 0.15, 1))
    leaves(rng, u, v, h, 0.040 + 0.035 * rng.random(len(u)), np.clip(pick(rng, len(u), [(0.42, 0.31, 0.17), (0.50, 0.38, 0.20), (0.35, 0.26, 0.15), (0.54, 0.44, 0.24), (0.37, 0.38, 0.17)]) * (1 + rng.normal(0, 0.14, (len(u), 1))), 0, 1), m, 0.022, 0.45)
    # Zweige und Nadeln
    u, v = spread(rng, 26000)
    c = tint(rng, len(u), (0.42, 0.29, 0.17))
    blades(rng, u, v, h + 0.012, 0.05 + 0.05 * rng.random(len(u)), np.full(len(u), 0.004), c, c, m, 3.0, 2)
    u, v = spread(rng, 900)
    c = tint(rng, len(u), (0.33, 0.24, 0.16))
    blades(rng, u, v, h + 0.02, 0.16 + 0.16 * rng.random(len(u)), np.full(len(u), 0.014), c, c * 1.1, m, 3.0, 3)
    # Moos, Gras, Farne
    u, v = spread(rng, 130000, moss * 0.9)
    c = tint(rng, len(u), (0.33, 0.43, 0.14), 0.14)
    blades(rng, u, v, h, 0.022 + 0.026 * rng.random(len(u)), np.full(len(u), 0.008), c * 0.55, c, m)
    cu, cv = spread(rng, 700, smooth(mid, -0.4, 1.0))
    tu, tv = (np.repeat(a, 22) + rng.normal(0, 0.0018, len(cu) * 22) for a in (cu, cv))
    c = np.repeat(tint(rng, len(cu), (0.30, 0.42, 0.14)), 22, 0)
    blades(rng, tu % 1, tv % 1, h, 0.11 * (0.6 + 0.6 * rng.random(len(tu))), np.full(len(tu), 0.013), c * 0.5, c, m, 1.0)
    u, v = spread(rng, 1000)
    pebbles(rng, u, v, h, 0.03 + 0.07 * rng.random(len(u)) ** 3, tint(rng, len(u), (0.47, 0.44, 0.37)), m)
    return mid


def rock(rng, m):
    n = 1400
    e1, id1 = cells(n, 11, 41, 0.42, 0)
    e2, id2 = cells(n, 34, 42, 0.42, 0)
    mid, fine = noise(n, 5, 40, 43), noise(n, 40, 500, 44, 1.2)
    r1, r2 = np.random.default_rng(1).random((3, 121)), np.random.default_rng(2).random((3, 1156))
    yy, xx = np.meshgrid(np.arange(n) / n, np.arange(n) / n, indexing="ij")
    # geneigte Platten mit Klüften
    face = 0.03 * np.sin(math.tau * (xx * 11 + r1[0][id1])) * (r1[1][id1] - 0.5)
    h = 0.13 * r1[2][id1] * smooth(e1, 0, 0.14) + 0.05 * r2[0][id2] * smooth(e2, 0, 0.05) + face + 0.018 * mid + 0.006 * fine
    base = blend(np.broadcast_to(np.array([0.50, 0.46, 0.40]), (n, n, 3)), np.array([0.66, 0.62, 0.54]), r2[1][id2])
    base = blend(base, np.array([0.56, 0.47, 0.35]), smooth(mid, 0.5, 2.0) * 0.6)
    lichen = smooth(noise(n, 12, 90, 45), 1.0, 1.7) * smooth(e2, 0.02, 0.08)
    base = blend(base, np.array([0.63, 0.62, 0.38]), lichen * 0.6)
    crack = 1 - smooth(e1, 0.0, 0.05) * smooth(e2, 0.0, 0.025)
    base = blend(base, np.array([0.30, 0.25, 0.19]), crack * 0.8)
    relief(h, base * (1 + 0.07 * fine[..., None]), m)
    u, v = spread(rng, 16000, np.clip(crack + 0.06, 0, 1))
    pebbles(rng, u, v, h, 0.015 + 0.05 * rng.random(len(u)) ** 2, tint(rng, len(u), (0.58, 0.54, 0.46)), m)
    u, v = spread(rng, 60000, smooth(crack, 0.3, 0.9) * smooth(mid, -0.3, 0.8))
    c = tint(rng, len(u), (0.45, 0.50, 0.21))
    blades(rng, u, v, h, 0.05 * (0.5 + rng.random(len(u))), np.full(len(u), 0.008), c * 0.55, c, m)
    return h / h.std()


def sand(rng, m):
    n = 1400
    big, mid, fine = noise(n, 1, 7, 51), noise(n, 6, 40, 52), noise(n, 80, 600, 53, 0.8)
    yy, xx = np.meshgrid(np.arange(n) / n, np.arange(n) / n, indexing="ij")
    phase = math.tau * (xx * 6 + yy * 44) + big * 1.7 + mid * 0.9
    ripple = (np.sin(phase) + 0.35 * np.sin(phase * 2 + 0.8)) * np.clip(0.55 + 0.45 * noise(n, 2, 9, 54), 0.05, 1.2)
    h = 0.0075 * ripple + 0.014 * mid + 0.0011 * fine
    c = blend(np.broadcast_to(np.array([0.80, 0.69, 0.47]), (n, n, 3)), np.array([0.88, 0.79, 0.59]), smooth(big + 0.5 * mid, -1.2, 1.2))
    relief(h, c * (1 + 0.05 * fine[..., None]), m)
    u, v = spread(rng, 5000, np.clip(0.5 - 0.3 * mid, 0, 1))
    pebbles(rng, u, v, h, 0.010 + 0.035 * rng.random(len(u)) ** 3, pick(rng, len(u), [(0.72, 0.62, 0.48), (0.55, 0.48, 0.40), (0.93, 0.88, 0.78)]), m)
    u, v = spread(rng, 900)
    leaves(rng, u, v, h, 0.02 + 0.015 * rng.random(len(u)), tint(rng, len(u), (0.95, 0.88, 0.76), 0.05), m, 0.006, 0.3, 0.8)
    cu, cv = spread(rng, 60, smooth(big, 0.4, 1.5))
    tu, tv = (np.repeat(a, 26) + rng.normal(0, 0.0022, len(cu) * 26) for a in (cu, cv))
    c = tint(rng, len(tu), (0.66, 0.62, 0.34))
    blades(rng, tu % 1, tv % 1, h, 0.11 * (0.6 + 0.6 * rng.random(len(tu))), np.full(len(tu), 0.008), c * 0.6, c, m, 0.8)
    return mid + ripple


def dry(rng, m):
    n = 1400
    big, mid, fine = noise(n, 1, 7, 61), noise(n, 6, 40, 62), noise(n, 50, 500, 63, 1.0)
    e, ids = cells(n, 46, 64, 0.40, 1)
    e2, _ = cells(n, 110, 65, 0.42, 0)
    warp = smooth(mid + big, -0.6, 0.8)
    crack = (1 - smooth(e, 0.004, 0.022)) * warp
    small = (1 - smooth(e2, 0.002, 0.010)) * warp * 0.6
    h = 0.012 * mid + 0.002 * fine - 0.028 * crack - 0.008 * small + 0.006 * np.random.default_rng(3).random(2116)[ids] * warp
    c = blend(np.broadcast_to(np.array([0.60, 0.46, 0.28]), (n, n, 3)), np.array([0.74, 0.60, 0.40]), smooth(big * 0.6 + mid * 0.6, -1.2, 1.3))
    c = blend(c, np.array([0.33, 0.23, 0.14]), np.clip(crack + small * 0.6, 0, 1) * 0.8)
    relief(h, c * (1 + 0.06 * fine[..., None]), m)
    u, v = spread(rng, 9000, np.clip(0.55 - 0.35 * mid, 0.05, 1))
    pebbles(rng, u, v, h, 0.012 + 0.05 * rng.random(len(u)) ** 3, tint(rng, len(u), (0.66, 0.55, 0.40)), m)
    cu, cv = spread(rng, 1500, smooth(mid - 0.4 * big, 0.0, 1.4))
    k = 30
    tu, tv = (np.repeat(a, k) + rng.normal(0, 0.0022, len(cu) * k) for a in (cu, cv))
    c = np.repeat(pick(rng, len(cu), [(0.74, 0.65, 0.36), (0.62, 0.58, 0.29), (0.80, 0.70, 0.44)]), k, 0) * (1 + rng.normal(0, 0.1, (len(tu), 1)))
    blades(rng, tu % 1, tv % 1, h, 0.075 * (0.5 + 0.7 * rng.random(len(tu))), np.full(len(tu), 0.007), c * 0.6, c, m, 0.9)
    return mid


def bed(rng, m):
    """Grund des flachen Wassers: Kies und Schlick."""
    n = 1000
    mid, fine = noise(n, 5, 40, 71), noise(n, 40, 400, 72, 1.1)
    h = 0.02 * mid + 0.003 * fine
    relief(h, blend(np.broadcast_to(np.array([0.44, 0.39, 0.27]), (n, n, 3)), np.array([0.66, 0.58, 0.41]), smooth(mid, -1, 1)) * (1 + 0.06 * fine[..., None]), m)
    u, v = spread(rng, 30000, np.clip(0.5 + 0.4 * mid, 0.05, 1))
    pebbles(rng, u, v, h, 0.03 + 0.09 * rng.random(len(u)) ** 2.5, pick(rng, len(u), [(0.55, 0.51, 0.42), (0.68, 0.62, 0.50), (0.42, 0.41, 0.36), (0.62, 0.50, 0.37)]), m, 0.5)
    return mid


def earth(rng, m):
    """Festgetretene Erde um Häuser und auf Feldwegen."""
    n = 1400
    big, mid, fine = noise(n, 1, 8, 81), noise(n, 6, 50, 82), noise(n, 50, 600, 83, 1.0)
    dents = noise(n, 26, 70, 84, 0.4)
    h = 0.010 * mid + 0.0016 * fine - 0.006 * smooth(dents, 1.0, 2.2)
    c = blend(np.broadcast_to(np.array([0.61, 0.49, 0.33]), (n, n, 3)), np.array([0.70, 0.58, 0.41]), smooth(big * 0.5 + mid * 0.7, -1.6, 1.6))
    c = blend(c, np.array([0.44, 0.32, 0.20]), smooth(dents, 1.0, 2.2) * 0.4)
    relief(h, c * (1 + 0.06 * fine[..., None]), m)
    u, v = spread(rng, 26000, np.clip(0.45 - 0.35 * mid, 0.05, 1))
    pebbles(rng, u, v, h, 0.008 + 0.040 * rng.random(len(u)) ** 4, pick(rng, len(u), [(0.72, 0.62, 0.48), (0.60, 0.50, 0.38), (0.80, 0.72, 0.60)]), m, 0.55, 0.35)
    u, v = spread(rng, 7000)
    c = pick(rng, len(u), [(0.80, 0.68, 0.40), (0.62, 0.48, 0.28)])
    blades(rng, u, v, h + 0.006, 0.03 + 0.05 * rng.random(len(u)), np.full(len(u), 0.004), c, c, m, 3.0, 2)
    cu, cv = spread(rng, 260, smooth(big, 0.2, 1.4))
    tu, tv = (np.repeat(a, 18) + rng.normal(0, 0.0014, len(cu) * 18) for a in (cu, cv))
    c = tint(rng, len(tu), (0.46, 0.52, 0.22))
    blades(rng, tu % 1, tv % 1, h, 0.04 * (0.6 + 0.6 * rng.random(len(tu))), np.full(len(tu), 0.007), c * 0.6, c, m, 0.9)
    return mid


def paving(rng, m):
    """Vieleckpflaster einer römischen Straße, abgefahren und mit Erde in den Fugen."""
    n = 2200
    count = 80
    e, ids = cells(n, count, 91, 0.40, 2)
    mid, fine = noise(n, 5, 40, 92), noise(n, 60, 700, 93, 1.0)
    chip = noise(n, 90, 300, 94, 0.6)
    r = np.random.default_rng(5).random((6, count * count))
    e = e + 0.0016 * chip
    stone = smooth(e, 0.003, 0.017)
    yy, xx = np.meshgrid(np.arange(n) / n, np.arange(n) / n, indexing="ij")
    tilt = (np.sin(math.tau * (xx * 7 + r[0][ids])) * (r[1][ids] - 0.5) + np.sin(math.tau * (yy * 7 + r[2][ids])) * (r[3][ids] - 0.5)) * 0.012
    dome = 0.014 * np.sqrt(np.clip(e / 0.05, 0, 1))
    h = stone * (0.020 + 0.010 * r[4][ids] + dome + tilt + 0.0022 * fine) + (1 - stone) * (0.012 + 0.004 * fine) + 0.008 * mid
    pal = np.array([(0.71, 0.61, 0.47), (0.62, 0.53, 0.41), (0.77, 0.68, 0.54), (0.68, 0.55, 0.40), (0.58, 0.52, 0.44)])
    c = pal[(r[5] * 4.999).astype(int)][ids] * (0.93 + 0.14 * r[1][ids])[..., None]
    c = c * (1 + 0.07 * fine + 0.05 * chip)[..., None]
    c = blend(c, np.array([0.80, 0.70, 0.55]), smooth(e, 0.02, 0.06) * 0.22)
    dirt = np.array([0.53, 0.42, 0.29]) * (1 + 0.08 * fine[..., None])
    c = blend(dirt, c, stone)
    c = blend(c, np.array([0.60, 0.46, 0.31]), smooth(mid, 0.6, 2.2) * 0.45)
    relief(h, c, m)
    joint = (1 - stone)
    u, v = spread(rng, 30000, joint * 0.8)
    pebbles(rng, u, v, h, 0.008 + 0.018 * rng.random(len(u)) ** 2, tint(rng, len(u), (0.66, 0.54, 0.40)), m)
    u, v = spread(rng, 110000, joint * smooth(noise(n, 3, 14, 95), 0.5, 1.5))
    col = tint(rng, len(u), (0.44, 0.50, 0.20))
    blades(rng, u, v, h, 0.028 * (0.5 + rng.random(len(u))), np.full(len(u), 0.006), col * 0.6, col, m)
    return r[0][ids]


# Name -> (Funktion, mittlere Farbe im Spiel, Alpha ist Zufallswert statt Höhe)
LAYERS = {
    "grass": (grass, (0.440, 0.468, 0.222), False), "meadow": (meadow, (0.392, 0.468, 0.200), False), "forest": (forest, (0.315, 0.325, 0.165), False),
    "rock": (rock, (0.570, 0.530, 0.460), False), "sand": (sand, (0.800, 0.700, 0.500), False), "dry": (dry, (0.620, 0.500, 0.320), False),
    "bed": (bed, (0.580, 0.530, 0.400), False), "earth": (earth, (0.640, 0.525, 0.375), False), "paving": (paving, (0.665, 0.570, 0.445), True),
}

# In der Grafikstufe Ultra kommt die Wärme vom Licht, darum sind die Stoffe selbst kühler
HD_MEANS = {
    "grass": (0.425, 0.488, 0.215), "meadow": (0.372, 0.482, 0.190), "earth": (0.610, 0.525, 0.410), "paving": (0.660, 0.612, 0.530),
    "bed": (0.560, 0.530, 0.430), "sand": (0.800, 0.722, 0.555), "dry": (0.610, 0.515, 0.360),
}


def save_hd(name, exr, mean, a, raw):
    """Farbe ohne Licht (auf denselben Mittelwert gebracht wie sonst), Richtung und Umgebungsverdeckung aus einem Lauf."""
    import hd
    get = hd.layers(exr)
    albedo = get("Diffuse Color", "RGB")
    combined, normal = get("Combined", "RGB"), get("Normal", "XYZ")
    lum = np.array([0.25, 0.6, 0.15], np.float32)
    sky = np.clip((combined @ lum) / np.maximum(albedo @ lum, 0.004), 0, 1)
    right, up, fwd = (np.array(v) for v in lib._cam_basis())
    n = normal / np.maximum(np.linalg.norm(normal, axis=2, keepdims=True), 1e-4)
    n = np.where((n @ fwd)[..., None] > 0, -n, n)
    img = hd.srgb(albedo)
    for _ in range(3):      # mehrmals, weil helle Stellen anstoßen
        img = np.clip(img * (np.asarray(mean) / img.reshape(-1, 3).mean(0)), 0, 1)
    if not raw:
        a = np.clip(0.5 + a / 5.0, 0, 1)
    alpha = np.asarray(Image.fromarray((a * 255).astype(np.uint8)).resize((W, H), Image.NEAREST if raw else Image.BICUBIC))
    Image.fromarray(np.dstack([(img * 255 + 0.5).astype(np.uint8), np.maximum(alpha, 1)]), "RGBA").save(
        hd.OUT + "ground_%s.webp" % name, quality=96, method=4, exact=True)
    if name in ("grass", "meadow", "forest"):
        # Halme lassen Licht durch: Richtung und Schatten zwischen ihnen wirken nur gedämpft
        n = n * 0.45 + np.array([0.0, 0.0, 0.55])
        n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-4)
        sky = 0.40 + 0.60 * sky / sky.mean()
    sky = np.clip(sky * 0.88 / sky.mean(), 0, 1)        # im Mittel wie freier Himmel über ebenem Grund, siehe EVEN in terrain.gdshader
    form = hd.halve(np.dstack([(n @ right) * 0.5 + 0.5, (n @ up) * 0.5 + 0.5, sky]))
    print(name, "Form Mittel", form.reshape(-1, 3).mean(0).round(3), flush=True)
    Image.fromarray((np.clip(form, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB").save(hd.OUT + "ground_%s_f.webp" % name, lossless=True, quality=60, method=4)


def render(name):
    fn, mean, raw = LAYERS[name]
    lib.clear()
    start = time.time()
    a = fn(np.random.default_rng(len(name) * 7 + 1), material())
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = W, H
    sc.render.film_transparent = False
    sc.cycles.samples = 48
    cam = sc.camera
    cam.data.ortho_scale = W / lib.PPU
    cam.data.sensor_fit = "HORIZONTAL"
    back = cam.rotation_euler.to_matrix().col[2]
    cam.location = [SPAN + back[0] * 40, back[1] * 40, back[2] * 40]
    if HD:
        import hd
        hd.prepare(sc)
        # die Verdeckung wird danach auf halbe Kantenlänge gemittelt, das ersetzt Strahlen
        sc.cycles.samples = 24
        sc.cycles.max_bounces = sc.cycles.diffuse_bounces = 1
        exr = "/tmp/ground_%s.exr" % name
        sc.render.filepath = exr
        bpy.ops.render.render(write_still=True)
        save_hd(name, exr, HD_MEANS.get(name, mean), a, raw)
        os.remove(exr)
        print(name, "%.0f s" % (time.time() - start), flush=True)
        return
    tmp = "/tmp/ground_%s.png" % name
    sc.render.filepath = tmp
    bpy.ops.render.render(write_still=True)
    img = np.asarray(Image.open(tmp).convert("RGB"), np.float32) / 255
    print(name, "Mittel vorher", img.reshape(-1, 3).mean(0).round(3), flush=True)
    img = np.clip(img * (np.asarray(mean) / img.reshape(-1, 3).mean(0)), 0, 1)
    if not raw:
        a = np.clip(0.5 + a / 5.0, 0, 1)
    alpha = np.asarray(Image.fromarray((a * 255).astype(np.uint8)).resize((W, H), Image.NEAREST if raw else Image.BICUBIC))
    out = np.dstack([(img * 255 + 0.5).astype(np.uint8), np.maximum(alpha, 1)])
    Image.fromarray(out, "RGBA").save(OUT + "ground_%s.webp" % name, quality=94, method=4, exact=True)
    print(name, "%.0f s" % (time.time() - start), flush=True)


if __name__ == "__main__":
    lib.init()
    lib.set_resolution(RES)
    for key in [a for a in sys.argv[1:] if a != "--hd"] or LAYERS:
        render(key)
