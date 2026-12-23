"""Tempelfront des Hauptmenüs: Marmorgiebel, ionische Säulen, rote Cella, Schriftzug in Bronze -> assets/ui/temple.webp.
Dazu die Marmortafel mit Schwalbenschwanzgriffen (tabula ansata) für den wichtigsten Knopf -> assets/ui/tabula.webp.

Die Einträge des Menüs setzt src/ui/main_menu.gd auf die rote Wand. 1 Einheit = 100 Bildpunkte bei Oberflächengröße 100 %.
Braucht `pip install bpy fonttools`.
Aufruf: python3 tools/art/temple.py [faktor [samples [ausgabeordner]]]
"""
import math
import os
import sys

import bpy
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from mathutils import Vector
from PIL import Image, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SCALE = float(sys.argv[1]) if len(sys.argv) > 1 else 2.0
SAMPLES = int(sys.argv[2]) if len(sys.argv) > 2 else 48
OUT = sys.argv[3] if len(sys.argv) > 3 else os.path.join(ROOT, "assets", "ui")
TMP = "/tmp/romulus_temple"
W, H = 6.6, 8.8                                        # Bildausschnitt, wie TEMPLE in src/ui/main_menu.gd
STEP, CAP, APEX = 0.5, 6.0, 8.38                       # Oberkante Stufen, Säulen, Giebel
COL = 2.56                                             # Säulenachse


# ------------------------------------------------------------------ Stoffe
def material(name, color, rough=0.5, metal=0.0, vein=None, bump=0.0, scale=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    b = n["Principled BSDF"]
    b.inputs["Base Color"].default_value = color + (1,)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    geo = n.new("ShaderNodeNewGeometry")
    if vein:
        # Wolken und feine Adern
        tex = n.new("ShaderNodeTexNoise")
        tex.inputs["Scale"].default_value, tex.inputs["Detail"].default_value = scale, 9
        tex.inputs["Distortion"].default_value = 1.6
        l.new(geo.outputs["Position"], tex.inputs["Vector"])
        ramp = n.new("ShaderNodeValToRGB")
        e = ramp.color_ramp.elements
        e[0].position, e[0].color = 0.30, vein + (1,)
        e[1].position, e[1].color = 0.62, color + (1,)
        mid = e.new(0.47)
        mid.color = tuple(c * 0.93 for c in color) + (1,)
        thin = e.new(0.495)
        thin.color = tuple(0.55 * c + 0.45 * v for c, v in zip(color, vein)) + (1,)
        back = e.new(0.52)
        back.color = tuple(c * 0.98 for c in color) + (1,)
        l.new(tex.outputs[0], ramp.inputs[0])
        l.new(ramp.outputs[0], b.inputs["Base Color"])
    if bump:
        fine = n.new("ShaderNodeTexNoise")
        fine.inputs["Scale"].default_value, fine.inputs["Detail"].default_value = 14, 8
        l.new(geo.outputs["Position"], fine.inputs["Vector"])
        bm = n.new("ShaderNodeBump")
        bm.inputs["Strength"].default_value, bm.inputs["Distance"].default_value = bump, 0.02
        l.new(fine.outputs[0], bm.inputs["Height"])
        l.new(bm.outputs[0], b.inputs["Normal"])
    return m


# ------------------------------------------------------------------ Körper
def add(name, verts, faces, mat, smooth=False, bevel=0.0):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.materials.append(mat)
    me.update()
    if smooth:
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if bevel:
        mod = ob.modifiers.new("b", "BEVEL")
        mod.width, mod.segments = bevel, 3
    return ob


def prism(pts, y0, y1, mat, bevel=0.012):
    """Umriss in x/z (gegen den Uhrzeigersinn), in die Tiefe gezogen."""
    n = len(pts)
    v = [(x, y0, z) for x, z in pts] + [(x, y1, z) for x, z in pts]
    f = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
    f += [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
    return add("prism", v, f, mat, bevel=bevel)


def box(x0, x1, z0, z1, y0, y1, mat, bevel=0.012):
    return prism([(x0, z0), (x1, z0), (x1, z1), (x0, z1)], y0, y1, mat, bevel)


def lathe(x, y, rings, mat, flutes=0, seg=192):
    """Drehkörper aus (Höhe, Radius); flutes = Zahl der Kanneluren."""
    v, f = [], []
    for z, r in rings:
        for k in range(seg):
            a = math.tau * k / seg
            q = r - (0.032 * max(0.0, math.sin(a * flutes / 2) ** 2 - 0.12) if flutes else 0)
            v.append((x + math.cos(a) * q, y + math.sin(a) * q, z))
    for i in range(len(rings) - 1):
        for k in range(seg):
            m = (k + 1) % seg
            f.append((i * seg + k, i * seg + m, (i + 1) * seg + m, (i + 1) * seg + k))
    return add("lathe", v, f, mat, smooth=True)


def tube(pts, radius, mat, taper=None):
    cu = bpy.data.curves.new("tube", "CURVE")
    cu.dimensions, cu.bevel_depth, cu.bevel_resolution, cu.use_fill_caps = "3D", radius, 5, True
    s = cu.splines.new("POLY")
    s.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        s.points[i].co = tuple(p) + (1,)
        s.points[i].radius = taper(i / (len(pts) - 1)) if taper else 1.0
    cu.materials.append(mat)
    ob = bpy.data.objects.new("tube", cu)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def leaf(x, y, z, angle, length, width, mat, bulge=0.05):
    """Gewölbtes Blatt in der Frontebene; angle 0 zeigt nach oben."""
    v, f, n, m = [], [], 14, 8
    ca, sa = math.cos(angle), math.sin(angle)
    for i in range(n + 1):
        t = i / n
        half = width * math.sin(math.pi * t ** 0.8) ** 0.9 * 0.5 if 0 < t < 1 else 0.0
        for j in range(m + 1):
            s = j / m * 2 - 1
            px, pz = s * half, t * length
            lift = bulge * (1 - s * s) * math.sin(math.pi * t) - 0.35 * bulge * math.exp(-(s * 6) ** 2) + bulge * 0.25
            v.append((x + px * ca + pz * sa, y - lift, z - px * sa + pz * ca))
    for i in range(n):
        for j in range(m):
            a = i * (m + 1) + j
            f.append((a, a + 1, a + m + 2, a + m + 1))
    return add("leaf", v, f, mat, smooth=True)


def volute(x, y, z, r, side, mat):
    """Schnecke eines ionischen Kapitells."""
    pts = []
    for i in range(121):
        t = i / 120
        a = math.pi / 2 - side * t * math.tau * 2.4
        q = r * (1 - t) ** 0.85 * 0.86 + 0.02
        pts.append((x + math.cos(a) * q, y - 0.05 * t, z + math.sin(a) * q))
    tube(pts, 0.032, mat, lambda t: 1 - 0.45 * t)
    prism([(x + math.cos(k / 48 * math.tau) * r * 0.9, z + math.sin(k / 48 * math.tau) * r * 0.9) for k in range(48)], y, y + 0.5, mat, 0.01)
    tube([(x, y - 0.075, z), (x, y, z)], 0.045, mat)


def column(x, mat):
    y = 0.0
    box(x - 0.39, x + 0.39, STEP, STEP + 0.13, y - 0.39, y + 0.39, mat, 0.015)
    rings = []
    for z0, h, r in [(STEP + 0.13, 0.13, 0.37), (STEP + 0.31, 0.10, 0.335)]:
        rings += [(z0 + h * (0.5 - 0.5 * math.cos(math.pi * i / 12)), r - 0.06 + 0.06 * math.sin(math.pi * i / 12)) for i in range(13)]
    lathe(x, y, rings, mat)
    lo, hi = STEP + 0.40, CAP - 0.36
    # Schaft mit leichter Schwellung
    lathe(x, y, [(lo + (hi - lo) * t / 24, 0.292 - 0.045 * (t / 24) ** 1.8) for t in range(25)], mat, flutes=20, seg=320)
    lathe(x, y, [(hi - 0.03 + 0.05 * i / 8, 0.255 + 0.025 * math.sin(math.pi * i / 8)) for i in range(9)], mat)
    lathe(x, y, [(hi + 0.02 + 0.16 * i / 8, 0.25 + 0.10 * math.sin(math.pi / 2 * i / 8)) for i in range(9)], mat)
    for k in range(-2, 3):                             # Eierstab
        leaf(x + k * 0.085, y - 0.31 + abs(k) * 0.02, hi + 0.17, math.pi, 0.14, 0.085, mat, 0.04)
    box(x - 0.30, x + 0.30, hi + 0.17, hi + 0.27, y - 0.35, y + 0.3, mat, 0.01)
    for side in (-1, 1):
        volute(x + side * 0.30, y - 0.35, hi + 0.10, 0.18, side, mat)
    box(x - 0.42, x + 0.42, CAP - 0.09, CAP, y - 0.42, y + 0.42, mat, 0.02)


def rake(x0, z0, x1, z1, t0, t1, y0, mat, bevel=0.012):
    """Schräges Gesims zwischen zwei Punkten, t = Abstand quer zur Schräge."""
    d = Vector((x1 - x0, z1 - z0)).normalized()
    up = 1 / d.x if d.x > 0 else -1 / d.x              # senkrecht gemessen, damit der First sauber schließt
    pts = [(x0, z0 + t0 * up), (x1, z1 + t0 * up), (x1, z1 + t1 * up), (x0, z0 + t1 * up)]
    if x1 < x0:
        pts.reverse()
    return prism(pts, y0, 0.5, mat, bevel)


def inscription(text, z, height, mat):
    """Schriftzug aus aufgesetzten Bronzebuchstaben."""
    font = instantiateVariableFont(TTFont(os.path.join(ROOT, "assets", "fonts", "Cinzel.ttf")), {"wght": 700})
    font.save(TMP + ".ttf")
    cu = bpy.data.curves.new("text", "FONT")
    cu.font = bpy.data.fonts.load(TMP + ".ttf")
    cu.body, cu.align_x = text, "CENTER"
    cu.size, cu.space_character = 1.0, 1.22
    cu.extrude, cu.bevel_depth, cu.bevel_resolution = 0.05, 0.014, 3
    cu.materials.append(mat)
    ob = bpy.data.objects.new("text", cu)
    bpy.context.scene.collection.objects.link(ob)
    ob.rotation_euler = (math.pi / 2, 0, 0)
    bpy.context.view_layer.update()
    s = height / ob.dimensions.y
    ob.scale = (s, s, 1)
    bpy.context.view_layer.update()
    xs = [(ob.matrix_world @ Vector(c)) for c in ob.bound_box]
    ob.location = (-(min(p.x for p in xs) + max(p.x for p in xs)) / 2, -0.47, z - min(p.z for p in xs))


def stone(vein=(0.40, 0.33, 0.25)):
    return material("marble", (0.66, 0.60, 0.50), 0.42, vein=vein, bump=0.10, scale=0.8)


def metal():
    return material("bronze", (0.36, 0.17, 0.04), 0.34, 0.9, bump=0.15)


def temple():
    """Baut die Front und liefert die Flächen, auf die keine Sonne fällt."""
    marble, bronze = stone(), metal()
    red = material("red", (0.40, 0.042, 0.022), 0.75, vein=(0.31, 0.030, 0.017), bump=0.22, scale=0.9)
    dado = material("dado", (0.045, 0.022, 0.018), 0.6, vein=(0.02, 0.012, 0.01), bump=0.1)
    ochre = material("ochre", (0.62, 0.36, 0.09), 0.7, bump=0.2)

    # Stufen
    box(-3.24, 3.24, -0.3, STEP / 2, -1.0, 1.4, marble, 0.02)
    box(-3.06, 3.06, STEP / 2, STEP, -0.62, 1.4, marble, 0.02)
    # Cella: rote Wand mit Sockel und gemaltem Rahmen, seitlich Pilaster
    wall = [box(-2.6, 2.6, STEP, CAP + 0.1, 0.62, 0.9, red, 0), box(-2.6, 2.6, STEP, STEP + 0.16, 0.60, 0.8, dado, 0)]
    lo, hi = STEP + 0.26, CAP - 0.14
    for z in (lo, hi):
        wall.append(box(-2.07, 2.07, z, z + 0.028, 0.606, 0.7, ochre, 0))
    for x in (-2.07, 2.042):
        wall.append(box(x, x + 0.028, lo + 0.028, hi, 0.606, 0.7, ochre, 0))
    for side in (-1, 1):
        box(min(side * 2.18, side * 3.0), max(side * 2.18, side * 3.0), STEP, CAP, 0.45, 0.9, marble)
        column(side * COL, marble)
    # Gebälk: Architrav in zwei Bändern, Fries, Zahnschnitt, Geison
    box(-3.0, 3.0, CAP, CAP + 0.15, -0.36, 0.9, marble)
    box(-3.02, 3.02, CAP + 0.15, CAP + 0.30, -0.39, 0.9, marble)
    box(-3.06, 3.06, CAP + 0.30, CAP + 0.35, -0.44, 0.9, marble, 0.018)
    box(-3.0, 3.0, CAP + 0.35, CAP + 1.05, -0.36, 0.9, marble, 0)
    inscription("ROMULUS", CAP + 0.45, 0.50, bronze)
    n = 41
    for k in range(n):
        x = -3.0 + 6.0 * (k + 0.5) / n
        box(x - 0.045, x + 0.045, CAP + 1.06, CAP + 1.15, -0.47, 0.2, marble, 0.006)
    box(-3.0, 3.0, CAP + 1.05, CAP + 1.16, -0.38, 0.9, marble, 0)
    base = CAP + 1.16
    box(-3.20, 3.20, base, base + 0.09, -0.62, 0.9, marble, 0.02)
    box(-3.24, 3.24, base + 0.09, base + 0.14, -0.67, 0.9, marble, 0.02)
    base += 0.14
    # Giebel mit Lorbeerkranz
    prism([(-3.1, base), (3.1, base), (0, APEX - 0.12)], -0.30, 0.5, marble, 0)
    for side in (-1, 1):
        rake(side * 3.24, base, 0, APEX - 0.14, -0.10, 0.0, -0.45, marble)
        rake(side * 3.24, base, 0, APEX - 0.14, 0.0, 0.09, -0.62, marble, 0.018)
        rake(side * 3.24, base, 0, APEX - 0.14, 0.09, 0.14, -0.67, marble, 0.018)
    cx, cz, r = 0.0, base + 0.40, 0.26
    for side in (-1, 1):
        for k in range(8):
            a = math.radians(-82 + k * 21)
            px, pz = cx + side * math.cos(a) * r, cz + math.sin(a) * r
            along = -side * a if side > 0 else a
            for off in (-0.55, 0.5):
                leaf(px, -0.32, pz, along + side * off * 1.0, 0.20 - 0.006 * k, 0.085, bronze, 0.045)
        tube([(cx, -0.34, cz - r), (cx + side * 0.16, -0.35, cz - r - 0.05), (cx + side * 0.36, -0.33, cz - r - 0.02), (cx + side * 0.60, -0.34, cz - r - 0.06)],
             0.022, bronze, lambda t: 1.1 - 0.6 * t)
    # Akroterien: Palmetten auf First und Ecken
    for x, z, s in [(0, APEX + 0.0, 1.0), (-3.08, base + 0.14, 0.85), (3.08, base + 0.14, 0.85)]:
        box(x - 0.14 * s, x + 0.14 * s, z - 0.12, z + 0.05 * s, -0.55, -0.25, marble)
        for k in range(-3, 4):
            leaf(x + k * 0.018 * s, -0.42 - 0.01 * (3 - abs(k)), z + 0.03 * s, k * 0.40, (0.36 - 0.035 * abs(k)) * s, 0.12 * s, marble, 0.05)
    return wall


def tabula():
    marble, bronze = stone((0.58, 0.51, 0.41)), metal()       # kaum Adern, damit die Schrift lesbar bleibt
    w, h = 1.66, 0.38                                  # halbe Breite und Höhe der Tafel
    for side in (-1, 1):
        ear = [(side * (w - 0.02), -0.07), (side * (w + 0.30), -0.27), (side * (w + 0.30), 0.27), (side * (w - 0.02), 0.07)]
        prism(ear if side > 0 else ear[::-1], -0.09, 0.05, marble, 0.012)
        nail(side * (w + 0.20), 0.0, 0.045, -0.13, bronze)
    box(-w, w, -h, h, -0.12, 0.05, marble, 0.02)
    # erhabener Rand
    for a in ((-w, w, h - 0.05, h), (-w, w, -h, -h + 0.05), (-w, -w + 0.05, 0.05 - h, h - 0.05), (w - 0.05, w, 0.05 - h, h - 0.05)):
        box(*a, -0.155, -0.10, marble, 0.012)
    return []


def nail(x, z, r, y, mat):
    """Nagelkopf in der Frontebene."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=r, location=(x, y + 0.03, z))
    bpy.context.object.data.materials.append(mat)
    bpy.ops.object.shade_smooth()


def render(name, w, h, mid, shaded, shadow=False):
    sc = bpy.context.scene
    cam = bpy.data.cameras.new("cam")
    cam.type, cam.ortho_scale = "ORTHO", max(w, h)
    ob = bpy.data.objects.new("cam", cam)
    sc.collection.objects.link(ob)
    ob.location, ob.rotation_euler = (0, -30, mid), (math.pi / 2, 0, 0)
    sc.camera = ob
    # Abendsonne von rechts wie im Titelbild, dazu kühles Himmelslicht
    for energy, color, angle, rot in [(4.2, (1.0, 0.80, 0.56), 1.5, (math.radians(58), 0, math.radians(48))), (0.5, (0.75, 0.86, 1.0), 40, (math.radians(70), 0, math.radians(-40)))]:
        la = bpy.data.lights.new("sun", "SUN")
        la.energy, la.color, la.angle = energy, color, math.radians(angle)
        lo = bpy.data.objects.new("sun", la)
        lo.rotation_euler = rot
        sc.collection.objects.link(lo)
        if shaded and energy > 1:
            # die Wand liegt im Schatten der Vorhalle, damit die Schrift darauf ruhig steht
            lit = bpy.data.collections.new("lit")
            for o in sc.collection.objects:
                if o not in shaded:
                    lit.objects.link(o)
            lo.light_linking.receiver_collection = lit
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.66, 0.76, 0.95, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.55
    sc.world = world
    sc.render.engine = "CYCLES"
    sc.cycles.samples, sc.cycles.use_denoising, sc.cycles.max_bounces = SAMPLES, True, 5
    sc.render.film_transparent = True
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = round(w * 100 * SCALE), round(h * 100 * SCALE)
    sc.render.image_settings.file_format, sc.render.image_settings.color_mode = "PNG", "RGBA"
    sc.render.filepath = TMP + ".png"
    bpy.ops.render.render(write_still=True)
    img = Image.open(TMP + ".png").convert("RGBA")
    if shadow:
        soft = Image.new("RGBA", img.size)
        off = round(5 * SCALE)
        soft.paste((20, 4, 2, 150), (-off, off), img.getchannel("A"))
        img = Image.alpha_composite(soft.filter(ImageFilter.GaussianBlur(3 * SCALE)), img)
    img.save(os.path.join(OUT, name), quality=92, method=6)


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    render("temple.webp", W, H, H / 2, temple())
    bpy.ops.wm.read_factory_settings(use_empty=True)
    render("tabula.webp", 4.2, 0.96, 0.0, tabula(), True)
