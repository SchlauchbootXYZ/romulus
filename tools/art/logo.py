"""Schriftzug „ROMULUS“ aus poliertem Gold mit Lorbeerzweigen -> assets/ui/logo.png (transparent).

Aufruf: python3 tools/art/logo.py   (zusätzlich nötig: pip install fonttools skia-pathops)
"""
import math
import os
import random

import bpy
from mathutils import Vector
from PIL import Image

import lib

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "ui", "logo.png")


def title_font():
    """Fetter Schnitt der variablen Schrift mit verschmolzenen Konturen; sonst bricht die Fase an den Überlappungen."""
    from fontTools.ttLib import TTFont
    from fontTools.varLib import instancer
    f = TTFont(os.path.join(ROOT, "assets", "fonts", "Cinzel.ttf"))
    f = instancer.instantiateVariableFont(f, {"wght": 640}, overlap=instancer.OverlapMode.REMOVE)
    f.save("/tmp/romulus_title.ttf")
    return bpy.data.fonts.load("/tmp/romulus_title.ttf")


def gold(name, color, rough):
    m = lib.mat(name, color, rough=rough, metallic=1.0, noise=0.06, scale=9.0, bump=0.04)
    return m


def leaf_mesh(m):
    """Lorbeerblatt mit gefalteter Mittelrippe, Länge 1 entlang +x"""
    v, f, n = [], [], 12
    for i in range(n + 1):
        t = i / n
        w = math.sin(math.pi * t ** 0.85) * 0.17
        bend = 0.10 * math.sin(math.pi * t)
        v += [(t, -w, bend - w * 0.5), (t, 0, bend), (t, w, bend - w * 0.5)]
    for i in range(n):
        a = i * 3
        f += [(a, a + 3, a + 4, a + 1), (a + 1, a + 4, a + 5, a + 2)]
    me = bpy.data.meshes.new("laurel")
    me.from_pydata(v, [], f)
    me.materials.append(m)
    for p in me.polygons:
        p.use_smooth = True
    return me


def branch(side, m, stem_m, rng):
    """Zweig unter dem Schriftzug, von der Mitte nach außen geschwungen"""
    me = leaf_mesh(m)
    n = 15
    pts = []
    for i in range(n + 1):
        t = i / n
        pts.append(Vector((side * (0.34 + 2.05 * t), -0.92 - 0.10 * math.sin(math.pi * t) + 0.20 * t * t, 0.03)))
    for (a, b) in zip(pts, pts[1:]):
        cu = bpy.data.curves.new("stem", "CURVE")
        cu.dimensions = "3D"
        cu.bevel_depth = 0.010
        s = cu.splines.new("POLY")
        s.points.add(1)
        s.points[0].co = (*a, 1)
        s.points[1].co = (*b, 1)
        cu.materials.append(stem_m)
        bpy.context.scene.collection.objects.link(bpy.data.objects.new("stem", cu))
    for i in range(1, n + 1):
        d = (pts[i] - pts[i - 1]).normalized()
        base = math.atan2(d.y, d.x)
        for s in ((1, -1) if i < n else (0,)):
            ob = bpy.data.objects.new("leaf", me)
            ob.location = pts[i] + Vector((0, 0, 0.02 + 0.01 * s))
            ob.rotation_euler = (rng.uniform(-0.35, 0.35), rng.uniform(-0.25, -0.05), base + s * 0.62)
            k = 0.235 * (1.0 - 0.35 * i / n)
            ob.scale = (k, k, k)
            bpy.context.scene.collection.objects.link(ob)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 96
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    sc.view_settings.view_transform = "Standard"
    rng = random.Random(4)
    font = title_font()
    face = gold("logo_face", (0.97, 0.76, 0.36), 0.24)
    cu = bpy.data.curves.new("title", "FONT")
    cu.body = "ROMULUS"
    cu.font = font
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    cu.size = 1.35
    cu.space_character = 1.06
    cu.offset = -0.012           # gleicht die Fase aus
    cu.extrude = 0.07
    cu.bevel_depth = 0.022
    cu.bevel_resolution = 3
    cu.materials.append(face)
    sc.collection.objects.link(bpy.data.objects.new("title", cu))
    laurel = gold("logo_leaf", (0.90, 0.68, 0.30), 0.32)
    branch(1, laurel, face, rng)
    branch(-1, laurel, face, rng)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.075, location=(0, -0.92, 0.05), segments=32, ring_count=16)
    bpy.context.object.data.materials.append(gold("logo_ruby", (0.62, 0.08, 0.05), 0.2))
    bpy.ops.object.shade_smooth()
    # Spiegelnde Umgebung: warmes Licht von oben, dunkler Boden, damit das Gold Tiefe bekommt
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    n, l = w.node_tree.nodes, w.node_tree.links
    tc = n.new("ShaderNodeTexCoord")
    sep = n.new("ShaderNodeSeparateXYZ")
    ramp = n.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.28
    ramp.color_ramp.elements[0].color = (0.06, 0.02, 0.01, 1)
    ramp.color_ramp.elements[1].position = 0.80
    ramp.color_ramp.elements[1].color = (1.0, 0.94, 0.80, 1)
    e = ramp.color_ramp.elements.new(0.52)
    e.color = (0.52, 0.30, 0.12, 1)
    ma = n.new("ShaderNodeMapRange")
    ma.inputs[1].default_value, ma.inputs[2].default_value = -1.0, 1.0
    l.new(tc.outputs["Generated"], sep.inputs[0])
    l.new(sep.outputs["Y"], ma.inputs[0])
    l.new(ma.outputs[0], ramp.inputs[0])
    l.new(ramp.outputs[0], n["Background"].inputs[0])
    n["Background"].inputs[1].default_value = 1.0
    sc.world = w
    for (loc, e, size, col) in [((-3, 3.5, 5), 260, 3.0, (1, 0.93, 0.8)), ((4, 1.5, 4), 110, 2.0, (1, 0.8, 0.55))]:
        li = bpy.data.lights.new("a", "AREA")
        li.energy, li.size, li.color = e, size, col
        ob = bpy.data.objects.new("a", li)
        ob.location = loc
        ob.rotation_euler = (Vector((0, 0, 0)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(ob)
    cam = bpy.data.cameras.new("c")
    cam.lens = 70
    ob = bpy.data.objects.new("c", cam)
    ob.location = (0, -1.6, 14)
    ob.rotation_euler = (Vector((0, -0.12, 0)) - ob.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(ob)
    sc.camera = ob
    sc.render.resolution_x, sc.render.resolution_y = 2000, 760
    sc.render.filepath = "/tmp/romulus_logo.png"
    bpy.ops.render.render(write_still=True)
    img = Image.open("/tmp/romulus_logo.png").convert("RGBA")
    img = img.crop(img.getbbox())
    img.thumbnail((1500, 700), Image.LANCZOS)
    img.save(OUT)
    # Startbild, das die Engine beim Laden zeigt
    small = img.resize((820, img.height * 820 // img.width), Image.LANCZOS)
    splash = Image.new("RGB", (1920, 1080), (18, 14, 11))
    splash.paste(small, ((1920 - small.width) // 2, (1080 - small.height) // 2), small)
    splash.save(OUT.replace("logo.png", "splash.png"))


if __name__ == "__main__":
    main()
