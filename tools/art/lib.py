"""Gemeinsame Werkzeuge für das Vorrendern isometrischer Sprites mit Blender (bpy).

Koordinaten: Modelle werden in Spielkoordinaten (x, y, z) beschrieben – x und y sind Feldachsen
(1 Einheit = 1 Feld), z zeigt nach oben. Spiel-x -> Blender-x, Spiel-y -> Blender -y.
Die Kamera ist orthografisch (60°, 0, 45°) und erzeugt die 2:1-Isometrie des Spiels.
Ein Feld ist im Bild 128 × 64 px groß (doppelte Auflösung des Spiels).
"""
import math
import os
import json
import bpy
import bmesh
import addon_utils
from mathutils import Vector, Matrix

PPU = 64.0 / math.sqrt(2.0) * 2.0  # Pixel pro Blender-Einheit in der Bildebene (doppelte Auflösung)
SAMPLES = 40

_mats = {}
_initialized = False
ASSET_COLLECTION = "asset"


def g2b(x, y, z=0.0):
    return (x, -y, z)


def init(samples=SAMPLES):
    global _initialized
    if _initialized:
        return
    _initialized = True
    addon_utils.enable("cycles", default_set=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 4
    scene.cycles.diffuse_bounces = 2
    scene.cycles.glossy_bounces = 2
    scene.cycles.transparent_max_bounces = 4
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.compression = 90
    scene.render.threads_mode = "AUTO"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = -0.1
    scene.view_settings.gamma = 1.0
    # Kamera
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam = bpy.data.objects.new("cam", cam_data)
    cam.rotation_euler = (math.radians(60), 0, math.radians(45))
    scene.collection.objects.link(cam)
    scene.camera = cam
    # Sonne von links oben
    sun_data = bpy.data.lights.new("sun", "SUN")
    sun_data.energy = 3.6
    sun_data.angle = math.radians(5)
    sun_data.color = (1.0, 0.94, 0.82)
    sun = bpy.data.objects.new("sun", sun_data)
    sun.rotation_euler = (math.radians(30), 0, math.radians(-35))
    scene.collection.objects.link(sun)
    # Himmel als Umgebungslicht
    world = bpy.data.worlds.new("world")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.60, 0.70, 0.88, 1.0)
    bg.inputs[1].default_value = 0.55
    scene.world = world
    coll = bpy.data.collections.new(ASSET_COLLECTION)
    scene.collection.children.link(coll)


def clear():
    coll = bpy.data.collections[ASSET_COLLECTION]
    for ob in list(coll.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for m in list(bpy.data.meshes):
        if m.users == 0:
            bpy.data.meshes.remove(m)


def _link(ob):
    bpy.data.collections[ASSET_COLLECTION].objects.link(ob)
    return ob


# ------------------------------------------------------------------ Materialien
def _node_mat(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    return m, m.node_tree.nodes, m.node_tree.links


def lin(c):
    """sRGB (wie in Bildbearbeitung gewählt) -> linear (Blender-intern)."""
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


def mat(name, color, rough=0.8, noise=0.12, scale=6.0, metallic=0.0, bump=0.15, emission=None, spec=0.3):
    """Grundmaterial: Farbe mit leichter Rausch-Variation und Relief."""
    key = (name, tuple(round(c, 3) for c in color), rough, noise, scale, metallic, bump, emission)
    if key in _mats:
        return _mats[key]
    color = lin(color)
    m, nodes, links = _node_mat(name)
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Specular IOR Level"].default_value = spec
    tc = nodes.new("ShaderNodeTexCoord")
    nz = nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = scale
    nz.inputs["Detail"].default_value = 6.0
    links.new(tc.outputs["Object"], nz.inputs["Vector"])
    mix = nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs[0].default_value = 1.0
    mix.inputs[6].default_value = (*color, 1.0)
    ramp = nodes.new("ShaderNodeMapRange")
    ramp.inputs[1].default_value = 0.0
    ramp.inputs[2].default_value = 1.0
    ramp.inputs[3].default_value = 1.0 - noise
    ramp.inputs[4].default_value = 1.0 + noise
    links.new(nz.outputs["Fac"], ramp.inputs[0])
    comb = nodes.new("ShaderNodeCombineColor")
    links.new(ramp.outputs[0], comb.inputs[0])
    links.new(ramp.outputs[0], comb.inputs[1])
    links.new(ramp.outputs[0], comb.inputs[2])
    links.new(comb.outputs[0], mix.inputs[7])
    links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    if bump > 0:
        b = nodes.new("ShaderNodeBump")
        b.inputs["Strength"].default_value = bump
        links.new(nz.outputs["Fac"], b.inputs["Height"])
        links.new(b.outputs["Normal"], bsdf.inputs["Normal"])
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*lin(emission[0]), 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission[1]
    _mats[key] = m
    return m


def tiles_mat(color=(0.58, 0.24, 0.13)):
    """Römische Dachziegel: Rillen entlang der Dachneigung."""
    key = ("tiles", color)
    if key in _mats:
        return _mats[key]
    color = lin(color)
    m, nodes, links = _node_mat("roof_tiles")
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.75
    tc = nodes.new("ShaderNodeTexCoord")
    wave = nodes.new("ShaderNodeTexWave")
    wave.wave_type = "BANDS"
    wave.bands_direction = "X"
    wave.inputs["Scale"].default_value = 3.2
    wave.inputs["Distortion"].default_value = 0.4
    links.new(tc.outputs["UV"], wave.inputs["Vector"])
    nz = nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 18
    links.new(tc.outputs["Object"], nz.inputs["Vector"])
    mix = nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs[0].default_value = 0.35
    mix.inputs[6].default_value = (*color, 1.0)
    mix.inputs[7].default_value = (color[0] * 0.75, color[1] * 0.7, color[2] * 0.7, 1.0)
    links.new(nz.outputs["Fac"], mix.inputs[0])
    links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    b = nodes.new("ShaderNodeBump")
    b.inputs["Strength"].default_value = 0.6
    links.new(wave.outputs["Fac"], b.inputs["Height"])
    links.new(b.outputs["Normal"], bsdf.inputs["Normal"])
    _mats[key] = m
    return m


def shadow_catcher_mat():
    if "catcher" in _mats:
        return _mats["catcher"]
    m, nodes, links = _node_mat("catcher")
    _mats["catcher"] = m
    return m


# Häufige Materialien
def M():
    return {
        "plaster": mat("plaster", (0.86, 0.80, 0.68), noise=0.08, scale=8),
        "plaster_ochre": mat("plaster_ochre", (0.84, 0.62, 0.38), noise=0.08, scale=8),
        "plaster_red": mat("plaster_red", (0.70, 0.36, 0.26), noise=0.08, scale=8),
        "plaster_white": mat("plaster_white", (0.92, 0.90, 0.84), noise=0.06, scale=8),
        "marble": mat("marble", (0.93, 0.91, 0.87), rough=0.35, noise=0.05, scale=3, spec=0.5),
        "travertine": mat("travertine", (0.86, 0.80, 0.68), rough=0.7, noise=0.1, scale=10),
        "stone": mat("stone", (0.62, 0.58, 0.52), noise=0.18, scale=12, bump=0.3),
        "stone_dark": mat("stone_dark", (0.42, 0.40, 0.37), noise=0.2, scale=12, bump=0.3),
        "brick": mat("brick", (0.64, 0.34, 0.22), noise=0.15, scale=20, bump=0.3),
        "mud": mat("mud", (0.62, 0.48, 0.32), noise=0.15, scale=10, bump=0.25),
        "wood": mat("wood", (0.42, 0.28, 0.16), noise=0.2, scale=14, bump=0.2),
        "wood_light": mat("wood_light", (0.62, 0.46, 0.28), noise=0.2, scale=14, bump=0.2),
        "wood_dark": mat("wood_dark", (0.26, 0.17, 0.10), noise=0.2, scale=14),
        "straw": mat("straw", (0.78, 0.64, 0.34), noise=0.25, scale=30, bump=0.5),
        "canvas": mat("canvas", (0.86, 0.80, 0.66), noise=0.08, scale=20),
        "canvas_red": mat("canvas_red", (0.70, 0.20, 0.14), noise=0.08, scale=20),
        "tiles": tiles_mat(),
        "tiles_dark": tiles_mat((0.46, 0.20, 0.12)),
        "bronze": mat("bronze", (0.55, 0.38, 0.18), rough=0.35, metallic=0.9, noise=0.2),
        "gold": mat("gold", (0.85, 0.62, 0.22), rough=0.3, metallic=1.0, noise=0.1),
        "iron": mat("iron", (0.30, 0.30, 0.32), rough=0.5, metallic=0.8),
        "water": mat("water", (0.18, 0.42, 0.50), rough=0.08, noise=0.05, bump=0.05, spec=0.8),
        "foliage": mat("foliage", (0.33, 0.45, 0.20), noise=0.35, scale=9, bump=0.8),
        "foliage_dark": mat("foliage_dark", (0.20, 0.32, 0.15), noise=0.35, scale=9, bump=0.8),
        "foliage_olive": mat("foliage_olive", (0.50, 0.55, 0.40), noise=0.3, scale=9, bump=0.8),
        "bark": mat("bark", (0.32, 0.24, 0.17), noise=0.3, scale=20, bump=0.6),
        "soil": mat("soil", (0.40, 0.30, 0.20), noise=0.25, scale=16, bump=0.4),
        "soil_dark": mat("soil_dark", (0.30, 0.22, 0.15), noise=0.25, scale=16, bump=0.4),
        "dirt": mat("dirt", (0.58, 0.48, 0.34), noise=0.2, scale=12, bump=0.2),
        "grass": mat("grass", (0.36, 0.44, 0.18), noise=0.3, scale=20, bump=0.4),
        "cloth_blue": mat("cloth_blue", (0.18, 0.30, 0.55), noise=0.06, scale=20),
        "cloth_green": mat("cloth_green", (0.22, 0.45, 0.22), noise=0.06, scale=20),
        "cloth_yellow": mat("cloth_yellow", (0.85, 0.66, 0.20), noise=0.06, scale=20),
        "cloth_purple": mat("cloth_purple", (0.42, 0.14, 0.38), noise=0.06, scale=20),
        "cloth_white": mat("cloth_white", (0.90, 0.88, 0.82), noise=0.05, scale=20),
        "skin": mat("skin", (0.78, 0.56, 0.40), rough=0.6, noise=0.04),
        "hair": mat("hair", (0.18, 0.12, 0.08), noise=0.1),
        "terracotta": mat("terracotta", (0.70, 0.36, 0.20), rough=0.7, noise=0.1, scale=10),
        "fire": mat("fire", (1.0, 0.5, 0.1), emission=((1.0, 0.45, 0.08), 6.0)),
        "black": mat("black", (0.05, 0.05, 0.05)),
        "rock": mat("rock", (0.55, 0.52, 0.47), noise=0.35, scale=7, bump=1.5, rough=0.9),
        "rock_ore": mat("rock_ore", (0.55, 0.36, 0.28), noise=0.4, scale=7, bump=1.5, rough=0.9),
        "rock_marble": mat("rock_marble", (0.78, 0.76, 0.72), noise=0.12, scale=5, bump=0.8, rough=0.6),
    }


# ------------------------------------------------------------------ Geometrie
def mesh(name, verts, faces, material, smooth=False, bevel=0.0, recalc=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata([g2b(*v) for v in verts], [], faces)
    me.update()
    if recalc:
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
    ob = bpy.data.objects.new(name, me)
    if material is not None:
        me.materials.append(material)
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    if bevel > 0:
        mod = ob.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
    # Box-UV aus Objektkoordinaten genügt für unsere Materialien
    _link(ob)
    _project_uv(me)
    return ob


def _project_uv(me):
    if not me.uv_layers:
        me.uv_layers.new()
    uv = me.uv_layers.active.data
    for poly in me.polygons:
        n = poly.normal
        for li in poly.loop_indices:
            v = me.vertices[me.loops[li].vertex_index].co
            if abs(n.z) > 0.7:
                uv[li].uv = (v.x, v.y)
            elif abs(n.x) > abs(n.y):
                uv[li].uv = (v.y, v.z)
            else:
                uv[li].uv = (v.x, v.z)


def box(x0, y0, z0, x1, y1, z1, material, bevel=0.015, name="box"):
    v = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
         (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]
    # Spiel-y wird gespiegelt -> Flächenreihenfolge so wählen, dass Normalen nach außen zeigen
    f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    f = [tuple(reversed(face)) for face in f]
    return mesh(name, v, f, material, bevel=bevel)


def cylinder(cx, cy, z0, z1, r, material, seg=12, r_top=None, name="cyl", smooth=True, cap=True):
    r_top = r if r_top is None else r_top
    verts = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        verts.append((cx + math.cos(a) * r, cy + math.sin(a) * r, z0))
    for i in range(seg):
        a = 2 * math.pi * i / seg
        verts.append((cx + math.cos(a) * r_top, cy + math.sin(a) * r_top, z1))
    faces = []
    for i in range(seg):
        j = (i + 1) % seg
        faces.append((i, j, seg + j, seg + i))
    if cap:
        faces.append(tuple(range(seg - 1, -1, -1)))
        faces.append(tuple(range(seg, 2 * seg)))
    faces = [tuple(reversed(f)) for f in faces]
    return mesh(name, verts, faces, material, smooth=smooth)


def cone(cx, cy, z0, z1, r, material, seg=12, name="cone"):
    verts = [(cx + math.cos(2 * math.pi * i / seg) * r, cy + math.sin(2 * math.pi * i / seg) * r, z0) for i in range(seg)]
    verts.append((cx, cy, z1))
    faces = [(i, (i + 1) % seg, seg) for i in range(seg)]
    faces.append(tuple(range(seg - 1, -1, -1)))
    faces = [tuple(reversed(f)) for f in faces]
    return mesh(name, verts, faces, material, smooth=True)


def sphere(cx, cy, cz, r, material, rz=None, seg=12, rings=8, name="sphere"):
    rz = r if rz is None else rz
    verts = []
    for j in range(1, rings):
        phi = math.pi * j / rings
        for i in range(seg):
            th = 2 * math.pi * i / seg
            verts.append((cx + r * math.sin(phi) * math.cos(th), cy + r * math.sin(phi) * math.sin(th), cz + rz * math.cos(phi)))
    top = len(verts)
    verts.append((cx, cy, cz + rz))
    bot = len(verts)
    verts.append((cx, cy, cz - rz))
    faces = []
    for j in range(rings - 2):
        for i in range(seg):
            a = j * seg + i
            b = j * seg + (i + 1) % seg
            faces.append((a, b, b + seg, a + seg))
    for i in range(seg):
        faces.append((top, (i + 1) % seg, i))
        base = (rings - 2) * seg
        faces.append((bot, base + i, base + (i + 1) % seg))
    return mesh(name, verts, faces, material, smooth=True)


_disp_tex = {}


def blob(cx, cy, cz, r, material, rz=None, disp=0.25, subdiv=3, tex_scale=0.35, name="blob", seed=0, ry=None):
    """Organische Kugel (Ikosaeder + Verschiebung) für Baumkronen, Büsche und Felsen."""
    rz = r if rz is None else rz
    ry = r if ry is None else ry
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
    for v in bm.verts:
        v.co.x *= r
        v.co.y *= ry
        v.co.z *= rz
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    ob.location = g2b(cx, cy, cz)
    me.materials.append(material)
    _link(ob)
    if disp > 0:
        key = (round(tex_scale, 3), seed)
        tex = _disp_tex.get(key)
        if tex is None:
            tex = bpy.data.textures.new("disp%d" % len(_disp_tex), "CLOUDS")
            tex.noise_scale = tex_scale
            tex.noise_depth = 2
            _disp_tex[key] = tex
        mod = ob.modifiers.new("disp", "DISPLACE")
        mod.texture = tex
        mod.strength = disp * (r + rz) * 0.8
        mod.mid_level = 0.5
        mod.texture_coords = "GLOBAL"
    return ob


def gable_roof(x0, y0, x1, y1, z, h, material, axis="x", over=0.08, name="roof", gable_mat=None):
    """Satteldach über Rechteck, First entlang 'axis'."""
    x0 -= over; y0 -= over; x1 += over; y1 += over
    if axis == "x":
        ym = (y0 + y1) / 2
        v = [(x0, y0, z), (x1, y0, z), (x1, ym, z + h), (x0, ym, z + h), (x0, y1, z), (x1, y1, z)]
        roof_faces = [(0, 1, 2, 3), (3, 2, 5, 4)]
        gable_faces = [(0, 3, 4), (1, 5, 2)]
    else:
        xm = (x0 + x1) / 2
        v = [(x0, y0, z), (x0, y1, z), (xm, y1, z + h), (xm, y0, z + h), (x1, y0, z), (x1, y1, z)]
        roof_faces = [(1, 0, 3, 2), (2, 3, 4, 5)]
        gable_faces = [(0, 4, 3), (1, 2, 5)]
    roof = mesh(name, v, roof_faces, material)
    if gable_mat is not None:
        # Giebel leicht eingerückt
        inset = over + 0.01
        if axis == "x":
            vg = [(x0 + inset, y0 + over, z), (x0 + inset, (y0 + y1) / 2, z + h - 0.02), (x0 + inset, y1 - over, z),
                  (x1 - inset, y0 + over, z), (x1 - inset, (y0 + y1) / 2, z + h - 0.02), (x1 - inset, y1 - over, z)]
        else:
            vg = [(x0 + over, y0 + inset, z), ((x0 + x1) / 2, y0 + inset, z + h - 0.02), (x1 - over, y0 + inset, z),
                  (x0 + over, y1 - inset, z), ((x0 + x1) / 2, y1 - inset, z + h - 0.02), (x1 - over, y1 - inset, z)]
        mesh(name + "_gable", vg, [(0, 1, 2), (3, 5, 4)], gable_mat, recalc=False)
    return roof


def hip_roof(x0, y0, x1, y1, z, h, material, over=0.08, name="hip"):
    x0 -= over; y0 -= over; x1 += over; y1 += over
    w = x1 - x0
    d = y1 - y0
    if w >= d:
        inset = d / 2
        r0 = (x0 + inset, (y0 + y1) / 2, z + h)
        r1 = (x1 - inset, (y0 + y1) / 2, z + h)
    else:
        inset = w / 2
        r0 = ((x0 + x1) / 2, y0 + inset, z + h)
        r1 = ((x0 + x1) / 2, y1 - inset, z + h)
    v = [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z), r0, r1]
    if w >= d:
        faces = [(0, 1, 5, 4), (1, 2, 5), (2, 3, 4, 5), (3, 0, 4)]
    else:
        faces = [(0, 1, 4), (1, 2, 5, 4), (2, 3, 5), (3, 0, 4, 5)]
    faces = [tuple(reversed(f)) for f in faces]
    return mesh(name, v, faces, material)


def prism(points, z0, z1, material, name="prism", bevel=0.0):
    """Senkrechtes Prisma aus Grundriss-Polygon (Spielkoordinaten, gegen Uhrzeigersinn)."""
    n = len(points)
    v = [(p[0], p[1], z0) for p in points] + [(p[0], p[1], z1) for p in points]
    faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, n + i, n + j, j))
    return mesh(name, v, faces, material, bevel=bevel)


def ground_plane(x0, y0, x1, y1, material, z=0.002, name="ground"):
    v = [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)]
    return mesh(name, v, [(3, 2, 1, 0)], material)


def columns_row(xa, ya, xb, yb, count, z0, h, r, material, name="col"):
    for i in range(count):
        t = i / max(count - 1, 1)
        cx = xa + (xb - xa) * t
        cy = ya + (yb - ya) * t
        cylinder(cx, cy, z0, z0 + h, r, material, seg=10, name=name)
        box(cx - r * 1.3, cy - r * 1.3, z0 + h - 0.03, cx + r * 1.3, cy + r * 1.3, z0 + h + 0.03, material, bevel=0.005)
        box(cx - r * 1.3, cy - r * 1.3, z0, cx + r * 1.3, cy + r * 1.3, z0 + 0.04, material, bevel=0.005)


def steps(x0, y0, x1, y1, z0, count, step_h, step_d, side, material):
    """Treppe vor einer Kante. side: '+x', '-x', '+y', '-y' (Richtung zum Betrachter = +x/+y)."""
    for i in range(count):
        z = z0 + step_h * (i + 1)
        d = step_d * (count - i)
        if side == "+y":
            box(x0, y1, z0, x1, y1 + d, z, material, bevel=0.004)
        elif side == "+x":
            box(x1, y0, z0, x1 + d, y1, z, material, bevel=0.004)


def window(x, y, z, w, h, face, material):
    """Dunkles Fenster auf einer Wand. face '+x' oder '+y' (sichtbare Seiten)."""
    e = 0.012
    if face == "+y":
        box(x - w / 2, y - 0.01, z, x + w / 2, y + e, z + h, material, bevel=0.0)
    else:
        box(x - 0.01, y - w / 2, z, x + e, y + w / 2, z + h, material, bevel=0.0)


def rotate_all(angle_deg, cx, cy):
    """Dreht alle Objekte um die Mitte der Grundfläche (für Gebäude am Ufer)."""
    rot = Matrix.Rotation(math.radians(angle_deg), 4, "Z")
    c = Vector(g2b(cx, cy, 0))
    for ob in bpy.data.collections[ASSET_COLLECTION].objects:
        ob.matrix_world = Matrix.Translation(c) @ rot @ Matrix.Translation(-c) @ ob.matrix_world


# ------------------------------------------------------------------ Rendern
def _cam_basis():
    cam = bpy.context.scene.camera
    m = cam.rotation_euler.to_matrix()
    right = m @ Vector((1, 0, 0))
    up = m @ Vector((0, 1, 0))
    fwd = m @ Vector((0, 0, -1))
    return right, up, fwd


def render(out_path, footprint, shadow=True, margin=6, extra_bounds=None, catcher_pad=1.2):
    """Rendert die aktuelle Szene. footprint = (w, h) in Feldern.
    Gibt den Anker zurück: Pixelposition der oberen Ecke der Grundfläche (Spielfeld 0,0)."""
    scene = bpy.context.scene
    w, h = footprint
    catcher = None
    if shadow:
        pad = catcher_pad
        catcher = ground_plane(-pad, -pad, w + pad, h + pad, shadow_catcher_mat(), z=0.0, name="catcher")
        catcher.is_shadow_catcher = True
    right, up, fwd = _cam_basis()
    pts = []
    for ob in bpy.data.collections[ASSET_COLLECTION].objects:
        if ob == catcher:
            continue
        dg = bpy.context.evaluated_depsgraph_get()
        ev = ob.evaluated_get(dg)
        for corner in ev.bound_box:
            pts.append(ob.matrix_world @ Vector(corner))
    # Grundfläche immer einschließen (Schatten fallen dorthin)
    for (gx, gy) in [(0, 0), (w, 0), (w, h), (0, h)]:
        pts.append(Vector(g2b(gx, gy, 0)))
    if shadow:
        for (gx, gy) in [(w + 0.8, h * 0.5), (w * 0.5, h + 0.8), (w + 0.6, h + 0.6)]:
            pts.append(Vector(g2b(gx, gy, 0)))
    if extra_bounds:
        for p in extra_bounds:
            pts.append(Vector(g2b(*p)))
    xs = [p.dot(right) for p in pts]
    ys = [p.dot(up) for p in pts]
    minx, maxx = min(xs), max(xs)
    miny, maxy = min(ys), max(ys)
    res_x = int(math.ceil((maxx - minx) * PPU)) + margin * 2
    res_y = int(math.ceil((maxy - miny) * PPU)) + margin * 2
    res_x += res_x % 2
    res_y += res_y % 2
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y
    scene.render.resolution_percentage = 100
    cam = scene.camera
    cam.data.ortho_scale = max(res_x, res_y) / PPU
    cx = (minx + maxx) / 2
    cy = (miny + maxy) / 2
    center = right * cx + up * cy
    cam.location = center - fwd * 50.0
    scene.render.filepath = out_path
    bpy.ops.render.render(write_still=True)
    # Anker berechnen: Ursprung (0,0,0) in Pixel
    o = Vector((0, 0, 0))
    px = (o.dot(right) - cx) * PPU + res_x / 2
    py = res_y / 2 - (o.dot(up) - cy) * PPU
    if catcher:
        bpy.data.objects.remove(catcher, do_unlink=True)
    return [round(px, 2), round(py, 2)], [res_x, res_y]


class Manifest:
    def __init__(self, path):
        self.path = path
        self.data = {}
        if os.path.exists(path):
            with open(path) as f:
                self.data = json.load(f)

    def add(self, key, file, anchor, size, footprint, **extra):
        e = {"file": file, "anchor": anchor, "size": size, "footprint": footprint}
        e.update(extra)
        self.data[key] = e

    def save(self):
        with open(self.path, "w") as f:
            json.dump(self.data, f, indent=1, sort_keys=True)
