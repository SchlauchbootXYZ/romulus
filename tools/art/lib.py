"""Gemeinsame Werkzeuge für das Vorrendern isometrischer Sprites mit Blender (bpy).

Koordinaten: Modelle werden in Spielkoordinaten (x, y, z) beschrieben – x und y sind Feldachsen
(1 Einheit = 1 Feld), z zeigt nach oben. Spiel-x -> Blender-x, Spiel-y -> Blender -y.
Die Kamera ist orthografisch (60°, 0, 45°) und erzeugt die 2:1-Isometrie des Spiels.
Auflösung: set_resolution(4) rendert ein Feld mit 256 × 128 px (vierfache Größe im Spiel bei Zoom 1),
Figuren und Symbole bleiben bei 2 (128 × 64 px). Der Faktor steht als „res“ im Manifest.
"""
import math
import os
import json
import random
import sys
import tempfile
import bpy
import bmesh
import addon_utils
import numpy as np
from PIL import Image
from mathutils import Vector, Matrix
import materials as mt
from materials import lin

RES = 2
PPU = 64.0 / math.sqrt(2.0) * RES  # Pixel pro Blender-Einheit in der Bildebene
SAMPLES = 20
VARIANT = 0

_mats = {}
_initialized = False
ASSET_COLLECTION = "asset"


MASKS = False       # Farbflächen: Dachziegel rot, Putz grün, damit das Spiel beides umfärben kann (render_all.py --masks)
RELIEF = False      # Formbilder: Richtung und Höhe jeder Fläche statt ihrer Farbe (relief.py)
HD = None           # Bilder der Grafikstufe Ultra: Ebenen ohne eingemaltes Licht (hd.py)
LIGHTS = False      # Nachtbilder: nur das Licht aus Fenstern, Laternen und Feuern (render_all.py --lights)


def set_resolution(res):
    global RES, PPU
    if LIGHTS:
        res = 2     # weiches Licht braucht keine feinere Auflösung
    if HD:
        res = HD.RES
    RES = res
    PPU = 64.0 / math.sqrt(2.0) * res


def set_variant(k):
    """Variante eines Gebäudes: andere Farben (siehe variant) und andere Verwitterung."""
    global VARIANT
    VARIANT = k
    mt.set_seed(k)


def variant(options):
    return options[VARIANT % len(options)]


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
    scene.cycles.adaptive_threshold = 0.02
    # Albedo und Normalen an den Entrauscher geben, sonst verwischt er feine Texturen
    scene.cycles.denoising_input_passes = "RGB_ALBEDO_NORMAL"
    scene.cycles.max_bounces = 4
    scene.cycles.diffuse_bounces = 2
    scene.cycles.glossy_bounces = 2
    scene.cycles.transparent_max_bounces = 8
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.compression = 90
    scene.render.threads_mode = "AUTO"
    # AgX rollt helle Flächen weich ab: Marmor und Putz behalten Zeichnung statt auszubrennen
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = 0.45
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
    sun_data.energy = 4.6
    sun_data.angle = math.radians(3.5)
    sun_data.color = (1.0, 0.87, 0.68)
    sun = bpy.data.objects.new("sun", sun_data)
    sun.rotation_euler = (math.radians(30), 0, math.radians(-35))
    scene.collection.objects.link(sun)
    # Himmel als Umgebungslicht
    world = bpy.data.worlds.new("world")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.52, 0.68, 0.95, 1.0)
    bg.inputs[1].default_value = 0.72
    scene.world = world
    coll = bpy.data.collections.new(ASSET_COLLECTION)
    scene.collection.children.link(coll)


def clear():
    coll = bpy.data.collections[ASSET_COLLECTION]
    bpy.data.batch_remove(list(coll.objects))
    bpy.data.batch_remove([m for m in bpy.data.meshes if m.users == 0])


def _link(ob):
    bpy.data.collections[ASSET_COLLECTION].objects.link(ob)
    return ob


# ------------------------------------------------------------------ Materialien
def _node_mat(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    return m, m.node_tree.nodes, m.node_tree.links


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


def shadow_catcher_mat():
    if "catcher" in _mats:
        return _mats["catcher"]
    m, nodes, links = _node_mat("catcher")
    _mats["catcher"] = m
    return m


# Häufige Materialien
def M():
    if "M" in _mats:
        return _mats["M"]
    cloths = {"canvas": (0.86, 0.80, 0.66), "canvas_red": (0.70, 0.20, 0.14), "cloth_blue": (0.18, 0.30, 0.55),
              "cloth_green": (0.22, 0.45, 0.22), "cloth_yellow": (0.85, 0.66, 0.20), "cloth_purple": (0.42, 0.14, 0.38),
              "cloth_white": (0.90, 0.88, 0.82)}
    out = {
        "plaster": mt.plaster((0.88, 0.80, 0.66)),
        "plaster_ochre": mt.plaster((0.85, 0.62, 0.37), "plaster_ochre"),
        "plaster_red": mt.plaster((0.72, 0.36, 0.26), "plaster_red"),
        "plaster_white": mt.plaster((0.90, 0.84, 0.73), "plaster_white", damage=0.6),
        "marble": mt.ashlar((0.93, 0.90, 0.84), "marble", 0.34, 0.17, vary=0.09, joint=0.004, veins=0.45, rough=0.4, spec=0.5, streaks=0.3),
        "travertine": mt.ashlar((0.85, 0.76, 0.61), "travertine", 0.25, 0.125, vary=0.17, pits=0.55),
        "stone": mt.ashlar((0.66, 0.60, 0.51), "stone", 0.17, 0.085, vary=0.32, joint=0.008, rough=0.9),
        "stone_dark": mt.ashlar((0.46, 0.42, 0.37), "stone_dark", 0.15, 0.08, vary=0.34, joint=0.008, rough=0.9),
        "paving": mt.ashlar((0.72, 0.62, 0.48), "paving", 0.13, 0.10, vary=0.22, joint=0.007, rough=0.9),
        "plaster_rose": mt.plaster((0.86, 0.60, 0.48), "plaster_rose"),
        "plaster_yellow": mt.plaster((0.90, 0.74, 0.44), "plaster_yellow"),
        "plaster_grey": mt.plaster((0.76, 0.71, 0.62), "plaster_grey"),
        "brick": mt.brick(),
        "tiles_light": mt.roof_tiles((0.76, 0.46, 0.29)),
        "tiles_brown": mt.roof_tiles((0.50, 0.32, 0.22)),
        "mud": mt.mudbrick((0.68, 0.52, 0.34)),
        "wood": mt.wood((0.46, 0.31, 0.18)),
        "wood_light": mt.wood((0.66, 0.49, 0.30), "wood_light"),
        "wood_dark": mt.wood((0.29, 0.19, 0.11), "wood_dark", plank=0.045),
        "straw": mt.straw((0.62, 0.53, 0.37) if HD else (0.74, 0.60, 0.36)),
        "tiles": mt.roof_tiles((0.66, 0.35, 0.22)),
        "tiles_dark": mt.roof_tiles((0.55, 0.27, 0.18)),
        "bronze": mat("bronze", (0.55, 0.38, 0.18), rough=0.35, metallic=0.9, noise=0.35, scale=18),
        "gold": mat("gold", (0.85, 0.62, 0.22), rough=0.3, metallic=1.0, noise=0.1),
        "iron": mat("iron", (0.30, 0.30, 0.32), rough=0.5, metallic=0.8),
        "water": mt.water((0.18, 0.42, 0.50)),
        "water_jet": mat("water_jet", (0.42, 0.78, 0.95), rough=0.2, noise=0.05, emission=((0.42, 0.78, 0.95), 0.35)),   # fallendes Wasser, siehe pools in solid.gdshader
        # Kern der Laubmassen; die sichtbaren Blätter legt scatter_leaves darüber
        "foliage": mt.leaves((0.27, 0.36, 0.15)),
        "foliage_light": mt.leaves((0.34, 0.42, 0.17), "foliage_light"),
        "foliage_dark": mt.leaves((0.17, 0.27, 0.12), "foliage_dark", 60.0),
        "foliage_olive": mt.leaves((0.36, 0.41, 0.27), "foliage_olive", 60.0),
        "leaf_foliage": mt.leaf_cards((0.37, 0.49, 0.19), "leaf_foliage"),
        "leaf_foliage_light": mt.leaf_cards((0.46, 0.56, 0.23), "leaf_foliage_light"),
        "leaf_foliage_dark": mt.leaf_cards((0.27, 0.40, 0.18), "leaf_foliage_dark"),
        "leaf_foliage_olive": mt.leaf_cards((0.56, 0.62, 0.45), "leaf_foliage_olive"),
        "leaf_grass": mt.leaf_cards((0.45, 0.54, 0.22), "leaf_grass"),
        "leaf_cabbage": mt.leaf_cards((0.55, 0.70, 0.46), "leaf_cabbage"),
        "leaf_palm": mt.leaf_cards((0.42, 0.54, 0.22), "leaf_palm"),
        "petal_pink": mt.leaf_cards((0.92, 0.52, 0.62), "petal_pink"),
        "petal_red": mt.leaf_cards((0.86, 0.16, 0.14), "petal_red"),
        "petal_white": mt.leaf_cards((0.96, 0.93, 0.86), "petal_white"),
        "petal_yellow": mt.leaf_cards((0.96, 0.78, 0.22), "petal_yellow"),
        "petal_violet": mt.leaf_cards((0.56, 0.32, 0.74), "petal_violet"),
        "bark": mt.bark((0.42, 0.33, 0.24)),
        "soil": mt.earth((0.44, 0.32, 0.21), "soil", pebbles=0.35),
        "soil_dark": mt.earth((0.34, 0.25, 0.16), "soil_dark", pebbles=0.3),
        "dirt": mt.earth((0.65, 0.52, 0.35), "dirt", tufts=0.75, ragged=True),
        "grass": mt.grass((0.40, 0.47, 0.20), ragged=True),
        "field": mt.earth((0.47, 0.35, 0.23), "field", pebbles=0.35, tufts=0.25, ragged=True),
        "lawn": mt.grass((0.42, 0.50, 0.20)),
        "cabbage_fruit": mat("cabbage_fruit", (0.66, 0.78, 0.52), noise=0.2, scale=30),
        "grape": mat("grape", (0.34, 0.14, 0.36), rough=0.3, noise=0.2, scale=30),
        "must": mat("must", (0.24, 0.075, 0.15), rough=0.25, noise=0.35, scale=26),
        "olive_fruit": mat("olive_fruit", (0.27, 0.25, 0.14), rough=0.35, noise=0.3, scale=30),
        "skin": mat("skin", (0.78, 0.56, 0.40), rough=0.6, noise=0.04),
        "hair": mat("hair", (0.18, 0.12, 0.08), noise=0.1),
        "clay_bank": mt.rock((0.60, 0.40, 0.27), "clay_bank", accent=(0.68, 0.48, 0.32), cracks=0.25),
        "brick_raw": mat("brick_raw", (0.66, 0.46, 0.32), rough=0.95, noise=0.3, scale=22, bump=0.4),
        "mudwater": mt.water((0.36, 0.34, 0.24), "mudwater"),
        "charcoal": mat("charcoal", (0.075, 0.07, 0.07), rough=0.85, noise=0.5, scale=40, bump=0.6),
        "leather": mat("leather_hide", (0.40, 0.25, 0.15), rough=0.6, noise=0.25, scale=14),
        "oiljar": mt.terracotta((0.76, 0.62, 0.40), "oiljar"),
        "winejar": mt.terracotta((0.52, 0.27, 0.18), "winejar"),
        "oil": mat("oil", (0.55, 0.47, 0.10), rough=0.08, noise=0.1, spec=0.8),
        "stone_cut": mt.rock((0.68, 0.63, 0.54), "stone_cut", cracks=0.15),
        "marble_cut": mt.rock((0.92, 0.90, 0.85), "marble_cut", accent=(0.78, 0.78, 0.78), cracks=0.12),
        "terracotta": mt.terracotta((0.72, 0.38, 0.22)),
        "fire": mat("fire", (1.0, 0.5, 0.1), emission=((1.0, 0.36, 0.03), 30.0 if LIGHTS else 2.4)),
        "lamp": mat("lamp", (0.9, 0.6, 0.3), emission=((1.0, 0.50, 0.14), 3.6)),
        "black": mat("black", (0.05, 0.05, 0.05)),
        "rock": mt.rock((0.58, 0.54, 0.47)),
        "rock_ore": mt.rock((0.47, 0.38, 0.32), "rock_ore", accent=(0.50, 0.31, 0.22)),
        "rock_marble": mt.rock((0.80, 0.77, 0.70), "rock_marble", accent=(0.88, 0.85, 0.79), cracks=0.4),
    }
    for name, color in cloths.items():
        out[name] = mt.cloth(color, name)
        STRIPED[name] = mt.cloth(color, name + "_striped", stripes=True)
    _mats["M"] = out
    return out


STRIPED = {}


# ------------------------------------------------------------------ Geometrie
def mesh(name, verts, faces, material, smooth=False, bevel=0.0, recalc=True):
    if name == "awning":
        material = STRIPED.get(material.name, material)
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
    _link(ob)
    _project_uv(me)
    if material is not None and material.name.startswith("roof_tiles"):
        _tile_roof(verts, faces, material)
    return ob


def _face_frame(n):
    """Waagerechte Achse und Falllinie einer Fläche mit Normale n (Blender-Koordinaten)."""
    if n.z < 0:
        n = -n
    t = Vector((0, 0, 1)).cross(n)
    if t.length < 0.05:
        return Vector((1, 0, 0)), Vector((0, 1, 0))
    t.normalize()
    return t, n.cross(t)


def _project_uv(me):
    """u läuft waagerecht, v an Wänden senkrecht und auf Dächern die Falllinie hinauf (in Feldern)."""
    if not me.uv_layers:
        me.uv_layers.new()
    uv = me.uv_layers.active.data
    for poly in me.polygons:
        t, s = _face_frame(poly.normal)
        for li in poly.loop_indices:
            v = me.vertices[me.loops[li].vertex_index].co
            uv[li].uv = (v.dot(t), v.dot(s))


# ------------------------------------------------------------------ Dachziegel als Geometrie
TILE_W = 0.074
TILE_L = 0.115


def _raw_mesh(name, verts, faces, tones, material, smooth=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    at = me.attributes.new("tv", "FLOAT", "POINT")
    at.data.foreach_set("value", tones)
    me.materials.append(material)
    me.polygons.foreach_set("use_smooth", [smooth] * len(me.polygons))
    me.update()
    return _link(bpy.data.objects.new(name, me))


def _tile_roof(verts, faces, material):
    """Deckt alle Dachflächen mit Leisten- und Hohlziegeln, Grate erhalten Firstziegel."""
    pts = [Vector(g2b(*v)) for v in verts]
    rng = random.Random(len(verts) * 7 + int(abs(pts[0].x * 100 + pts[0].z * 37)) + VARIANT * 101)
    edges = {}
    for f in faces:
        poly = [pts[i] for i in f]
        # Summe über alle Ecken: beim quadratischen Walmdach fallen zwei Firstpunkte zusammen, drei Ecken genügen dann nicht
        n = sum(((poly[k] - poly[0]).cross(poly[k + 1] - poly[0]) for k in range(1, len(poly) - 1)), Vector())
        if n.length < 1e-6:
            continue
        n.normalize()
        if n.z < 0:
            n = -n
        if n.z < 0.2 or n.z > 0.999:
            continue
        _tile_face(poly, n, material, rng)
        for k in range(len(f)):
            edges.setdefault(tuple(sorted((f[k], f[(k + 1) % len(f)]))), []).append(n)
    for (a, b), ns in edges.items():
        if len(ns) == 2:
            _ridge(pts[a], pts[b], material, rng)


def _tile_face(poly, n, material, rng):
    t, s = _face_frame(n)
    o = poly[0]
    p2 = [((p - o).dot(t), (p - o).dot(s)) for p in poly]
    amin, amax = min(p[0] for p in p2), max(p[0] for p in p2)
    bmin = min(p[1] for p in p2)
    count = max(1, round((amax - amin) / TILE_W))
    w = (amax - amin) / count

    def span(a):
        hits = []
        for i in range(len(p2)):
            (a0, b0), (a1, b1) = p2[i], p2[(i + 1) % len(p2)]
            if (a0 <= a <= a1 or a1 <= a <= a0) and abs(a1 - a0) > 1e-9:
                hits.append(b0 + (b1 - b0) * (a - a0) / (a1 - a0))
        return (min(hits), max(hits)) if hits else None

    verts, faces, tones = [], [], []

    def add(profile_lo, profile_hi, b0, b1, tone):
        base = len(verts)
        m = len(profile_lo)
        for prof, b in ((profile_lo, b0), (profile_hi, b1)):
            for (a, z) in prof:
                verts.append(o + t * a + s * b + n * z)
                tones.append(tone)
        for i in range(m - 1):
            faces.append((base + i, base + i + 1, base + m + i + 1, base + m + i))
        faces.append(tuple(range(base + m - 1, base - 1, -1)))

    def rows(ac):
        sp = span(ac)
        if sp is None:
            return
        j = int((sp[0] - bmin) / TILE_L)
        while bmin + j * TILE_L < sp[1] - 0.004:
            b0 = max(sp[0], bmin + j * TILE_L)
            b1 = min(sp[1], bmin + (j + 1.12) * TILE_L)
            if b1 - b0 > 0.012:
                yield b0, b1
            j += 1

    arc = [math.pi * k / 6 for k in range(7)]
    for i in range(count):
        # Leistenziegel (flach), leicht unregelmäßig verlegt
        ac = amin + (i + 0.5) * w
        for b0, b1 in rows(ac):
            z = 0.014 + rng.uniform(-0.002, 0.003)
            lo = [(ac - w / 2, 0.0), (ac - w / 2, z), (ac + w / 2, z), (ac + w / 2, 0.0)]
            hi = [(ac - w / 2, 0.0), (ac - w / 2, 0.003), (ac + w / 2, 0.003), (ac + w / 2, 0.0)]
            add(lo, hi, b0, b1, rng.random())
    for i in range(count + 1):
        # Hohlziegel über den Stößen
        ac = min(max(amin + i * w, amin + 0.012), amax - 0.012)
        for b0, b1 in rows(ac):
            c = ac + rng.uniform(-0.002, 0.002)
            r0, r1 = 0.0225, 0.017
            lo = [(c - math.cos(x) * r0, 0.012 + math.sin(x) * r0) for x in arc]
            hi = [(c - math.cos(x) * r1, 0.004 + math.sin(x) * r1) for x in arc]
            add(lo, hi, b0, b1, rng.random())
    if verts:
        _raw_mesh("tiles", verts, faces, tones, material, smooth=False)


def _ridge(a, b, material, rng):
    """Firstziegel als überlappende Halbrohre entlang einer Kante."""
    d = b - a
    length = d.length
    if length < 0.03:
        return
    d.normalize()
    side = d.cross(Vector((0, 0, 1))).normalized()
    up = side.cross(d)
    count = max(1, round(length / 0.12))
    verts, faces, tones = [], [], []
    for i in range(count):
        p0 = a + d * (length * i / count)
        p1 = a + d * min(length, length * (i + 1.12) / count)
        tone = rng.random()
        base = len(verts)
        for p, r in ((p0, 0.036), (p1, 0.029)):
            for k in range(8):
                x = math.pi * k / 7
                verts.append(p + side * math.cos(x) * r + up * (0.008 + math.sin(x) * r))
                tones.append(tone)
        for k in range(7):
            faces.append((base + k, base + k + 1, base + 9 + k, base + 8 + k))
        faces.append(tuple(range(base, base + 8)))
        faces.append(tuple(range(base + 15, base + 7, -1)))
    _raw_mesh("ridge", verts, faces, tones, material, smooth=False)


_box_count = 0


def box(x0, y0, z0, x1, y1, z1, material, bevel=0.015, name="box"):
    # winzig unterschiedliche Größen: deckungsgleiche Flächen zweier Quader würden schwarz gerendert
    global _box_count
    _box_count += 1
    e = 0.0002 + 0.00013 * (_box_count % 7)
    x0 -= e; y0 -= e; x1 += e; y1 += e; z1 += e
    v = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
         (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]
    # Spiel-y wird gespiegelt -> Flächenreihenfolge so wählen, dass Normalen nach außen zeigen
    f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    f = [tuple(reversed(face)) for face in f]
    return mesh(name, v, f, material, bevel=bevel)


def stalks(x0, y0, x1, y1, count, h, material, rng, ear=0.0, width=0.006):
    """Dichtes Feld aus einzelnen, leicht geneigten Halmen, wahlweise mit Ähren."""
    verts, faces, tones = [], [], []
    for _ in range(count):
        x, y = rng.uniform(x0, x1), rng.uniform(y0, y1)
        a = rng.uniform(0, math.pi)
        hh = h * rng.uniform(0.78, 1.12)
        dx, dy = math.cos(a) * width / 2, math.sin(a) * width / 2
        lx, ly = rng.uniform(-0.12, 0.22) * hh, rng.uniform(-0.15, 0.15) * hh
        tone = rng.random()
        b = len(verts)
        verts += [g2b(x - dx, y - dy, 0), g2b(x + dx, y + dy, 0), g2b(x + lx + dx * 0.6, y + ly + dy * 0.6, hh),
                  g2b(x + lx - dx * 0.6, y + ly - dy * 0.6, hh)]
        faces.append((b, b + 1, b + 2, b + 3))
        tones += [tone * 0.7] * 4
        if ear > 0:
            ex, ey = x + lx, y + ly
            e = width * 1.5
            b = len(verts)
            verts += [g2b(ex - dx * 0.4, ey - dy * 0.4, hh - ear * 0.2), g2b(ex + e * math.cos(a), ey + e * math.sin(a), hh + ear * 0.35),
                      g2b(ex + lx * 0.25, ey + ly * 0.25, hh + ear), g2b(ex - e * math.cos(a), ey - e * math.sin(a), hh + ear * 0.35)]
            faces.append((b, b + 1, b + 2, b + 3))
            tones += [0.55 + tone * 0.45] * 4
    return _raw_mesh("stalks", verts, faces, tones, material, smooth=False)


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

# Laubmaterial -> (Breite/Länge des Blatts, Blattgröße je Radius, Dichte)
LEAF_SHAPE = {"foliage": (0.62, 0.17, 1.0), "foliage_light": (0.62, 0.17, 1.0), "foliage_dark": (0.34, 0.20, 1.5),
              "foliage_olive": (0.30, 0.22, 1.3)}


def leaf_quads(c, d, n, size, aspect):
    """Rautenförmige Blätter: Ansatz c, Richtung d, Flächennormale n (Felder der Form (k, 3)), Länge size (k,)."""
    side = np.cross(d, n)
    side /= np.linalg.norm(side, axis=1, keepdims=True) + 1e-9
    s = size[:, None]
    v = np.empty((len(c), 4, 3))
    v[:, 0] = c
    v[:, 1] = c + d * s * 0.45 + side * s * aspect * 0.5
    v[:, 2] = c + d * s
    v[:, 3] = c + d * s * 0.45 - side * s * aspect * 0.5
    return v.reshape(-1, 3)


def quad_mesh(verts, tones, material, name="leaves"):
    """Vierecke mit einem Ton je Viereck; verts in Spielkoordinaten."""
    k = len(tones)
    v = np.asarray(verts, dtype=np.float64) * (1, -1, 1)
    return _raw_mesh(name, v.tolist(), np.arange(k * 4).reshape(-1, 4).tolist(), np.repeat(tones, 4).astype(np.float32), material, smooth=False)


def scatter_leaves(cx, cy, cz, rx, ry, rz, size, material, aspect=0.6, density=1.0, seed=0, droop=0.15, up=0.35):
    """Belaubt ein Ellipsoid mit einzelnen, unregelmäßig gestellten Blättern."""
    g = np.random.default_rng(abs(seed) + VARIANT * 977)
    p = 1.6
    area = 4 * math.pi * (((rx * ry) ** p + (rx * rz) ** p + (ry * rz) ** p) / 3) ** (1 / p)
    k = int(min(24000 if HD else 9000, max(24, (1.7 if HD else 1.0) * density * area * 2.6 / (size * size * aspect))))
    u = g.normal(size=(k, 3))
    u /= np.linalg.norm(u, axis=1, keepdims=True)
    # Büschel: Dellen und Buckel auf der Oberfläche
    f = 2.3 + g.random(3) * 1.5
    ph = g.random(3) * 6.28
    lump = np.sin(u[:, 0] * f[0] * 2 + ph[0]) * np.sin(u[:, 1] * f[1] * 2 + ph[1]) * np.cos(u[:, 2] * f[2] * 2 + ph[2])
    depth = g.random(k) ** 2
    rad = 1.0 + 0.16 * lump - 0.22 * depth + 0.05 * g.normal(size=k)
    c = np.array([cx, cy, cz]) + u * rad[:, None] * (rx, ry, rz)
    d = u * 0.6 + g.normal(size=(k, 3)) * 0.55 + np.array([0, 0, up - droop])
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    n = u + g.normal(size=(k, 3)) * 0.55 + np.array([0, 0, 0.4])
    c = c - d * size * 0.5
    c[:, 2] = np.maximum(c[:, 2], 0.004)
    tone = np.clip(0.52 + 0.28 * lump - 0.35 * depth + g.normal(size=k) * 0.17 + 0.10 * u[:, 2], 0, 1)
    quad_mesh(leaf_quads(c, d, n, size * g.uniform(0.7, 1.3, k) * (0.80 if HD else 1.0), aspect), tone, material)


def flowers(x0, y0, x1, y1, count, h, rng, colors, size=0.022):
    """Blütenteppich: Grün mit fünfblättrigen Blüten."""
    m = M()
    stalks(x0, y0, x1, y1, int(count * 6), h * 0.8, m["leaf_foliage"], rng, width=0.012)
    pts = {}
    for _ in range(count):
        pts.setdefault(rng.choice(colors), []).append((rng.uniform(x0, x1), rng.uniform(y0, y1), h * rng.uniform(0.75, 1.15)))
    for col, ps in pts.items():
        c, d, n = [], [], []
        for (x, y, z) in ps:
            t0 = rng.uniform(0, 6.28)
            for k in range(5):
                a = t0 + k * math.tau / 5
                c.append((x, y, z))
                d.append((math.cos(a) * 0.9, math.sin(a) * 0.9, 0.35))
                n.append((0.0, 0.0, 1.0))
        k = len(c)
        d = np.array(d)
        d /= np.linalg.norm(d, axis=1, keepdims=True)
        tone = np.repeat([rng.uniform(0.45, 1.0) for _ in ps], 5)
        quad_mesh(leaf_quads(np.array(c), d, np.array(n), np.full(k, size), 0.85), tone, m["petal_" + col], "petals")


def rosette(x, y, r, material, rng, leaves=16, rise=0.7):
    """Blattrosette (Kohl, Salat, Agave): außen flach, innen steil."""
    c, d, n, sz, tone = [], [], [], [], []
    for k in range(leaves):
        t = k / leaves
        a = k * 2.4 + rng.uniform(-0.2, 0.2)
        el = 0.15 + t * 1.15 * rise
        dx, dy, dz = math.cos(a) * math.cos(el), math.sin(a) * math.cos(el), math.sin(el)
        c.append((x + dx * r * 0.06, y + dy * r * 0.06, 0.012 + r * 0.25 * t))
        d.append((dx, dy, dz))
        n.append((-dx * dz, -dy * dz, math.cos(el)))
        sz.append(r * (1.0 - 0.35 * t))
        tone.append(min(1.0, 0.35 + 0.6 * t + rng.uniform(-0.12, 0.12)))
    quad_mesh(leaf_quads(np.array(c), np.array(d), np.array(n), np.array(sz), 0.95), np.array(tone), material, "rosette")


def blob(cx, cy, cz, r, material, rz=None, disp=0.25, subdiv=3, tex_scale=0.35, name="blob", seed=0, ry=None):
    """Organische Kugel (Ikosaeder + Verschiebung) für Baumkronen, Büsche und Felsen."""
    rz = r if rz is None else rz
    ry = r if ry is None else ry
    if material.name in LEAF_SHAPE:
        aspect, rel, dens = LEAF_SHAPE[material.name]
        size = min(0.040, max(0.011, r * rel))
        scatter_leaves(cx, cy, cz, r, ry, rz, size, M()["leaf_" + material.name], aspect, dens, seed + int((cx * 97 + cy * 57 + cz * 31) * 100))
        r, ry, rz, disp = r * 0.86, ry * 0.86, rz * 0.86, disp * 0.4
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
    uvl = bm.loops.layers.uv.new("uv")
    for f in bm.faces:
        ref = math.atan2(f.calc_center_median().y, f.calc_center_median().x)
        for lp in f.loops:
            c = lp.vert.co
            a = math.atan2(c.y, c.x)
            a += math.tau * round((ref - a) / math.tau)
            lp[uvl].uv = (a * r, math.asin(max(-1.0, min(1.0, c.z))) * rz)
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


def end_wall(c, z0, material, name="end_wall"):
    """Schließt das offene Ende einer Halle unter einem Pultdach. c: vier Ecken im Grundriss mit Wandhöhe (x, y, z)."""
    v = [(x, y, z0) for (x, y, _z) in c] + list(c)
    return mesh(name, v, [(3, 2, 1, 0), (4, 5, 6, 7)] + [(i, (i + 1) % 4, (i + 1) % 4 + 4, i + 4) for i in range(4)], material)


def ground_plane(x0, y0, x1, y1, material, z=0.002, name="ground"):
    """Bodenfläche. Der Punktwert „edge“ (Abstand zum Rand) lässt Erde und Gras unregelmäßig auslaufen."""
    inset = min(0.25, (x1 - x0) * 0.49, (y1 - y0) * 0.49)
    v = [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z),
         (x0 + inset, y0 + inset, z), (x1 - inset, y0 + inset, z), (x1 - inset, y1 - inset, z), (x0 + inset, y1 - inset, z)]
    ob = mesh(name, v, [(7, 6, 5, 4), (4, 5, 1, 0), (5, 6, 2, 1), (6, 7, 3, 2), (7, 4, 0, 3)], material, recalc=False)
    at = ob.data.attributes.new("edge", "FLOAT", "POINT")
    at.data.foreach_set("value", [0.0] * 4 + [inset] * 4)
    return ob


def column(cx, cy, z0, h, r, material, name="col"):
    """Kannelierte Säule mit Schwellung, Basis und Kapitell."""
    seg = 32
    zb, zt = z0 + 0.045, z0 + h - 0.05
    levels = [(0.0, 1.0), (0.35, 1.02), (0.7, 0.95), (1.0, 0.86)]
    verts, faces = [], []
    for (t, f) in levels:
        for i in range(seg):
            a = 2 * math.pi * i / seg
            rr = r * f * (0.88 if i % 2 else 1.0)
            verts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr, zb + (zt - zb) * t))
    for l in range(len(levels) - 1):
        for i in range(seg):
            j = (i + 1) % seg
            faces.append((l * seg + i, l * seg + j, (l + 1) * seg + j, (l + 1) * seg + i))
    mesh(name, verts, faces, material)
    q = r * 1.35
    box(cx - q, cy - q, z0, cx + q, cy + q, z0 + 0.02, material, bevel=0.003)
    cylinder(cx, cy, z0 + 0.02, z0 + 0.046, r * 1.25, material, seg=20, r_top=r * 1.05)
    if HD and r > 0.028:
        tall = r * 2.1
        capital(cx, cy, z0 + h - tall, tall + 0.004, r * 0.92, material)
        return
    cylinder(cx, cy, zt, z0 + h - 0.012, r * 0.88, material, seg=20, r_top=r * 1.3)
    box(cx - q, cy - q, z0 + h - 0.018, cx + q, cy + q, z0 + h + 0.03, material, bevel=0.003)


def capital(cx, cy, z0, h, r, material):
    """Korinthisches Kapitell: zwei Kränze aus Akanthusblättern, Eckvoluten und geschweifte Deckplatte."""
    # heller als der Schaft: Zwischen den Blättern liegt genug eigener Schatten
    tone = {"marble": (0.96, 0.94, 0.88), "travertine": (0.90, 0.82, 0.68), "stone": (0.74, 0.68, 0.58)}.get(material.name.split(".")[0], (0.90, 0.85, 0.75))
    material = mat("capital", tone, rough=0.6, noise=0.08, scale=30.0, bump=0.0)
    cylinder(cx, cy, z0, z0 + h * 0.86, r * 0.84, material, seg=16, r_top=r * 1.08)
    c, d, n, sz = [], [], [], []
    for row, (z, size, count) in enumerate(((0.02, 0.62, 8), (0.30, 0.66, 8))):
        for i in range(count):
            a = math.tau * (i + 0.5 * row) / count
            dx, dy = math.cos(a), math.sin(a)
            for lean, part in ((0.22, 1.0), (0.95, 0.55)):      # Blatt steigt auf, die Spitze rollt nach außen
                rr = r * (0.88 + (0.22 if part < 1 else 0.0))
                c.append((cx + dx * rr, cy + dy * rr, z0 + h * (z + (size * 0.62 if part < 1 else 0.0))))
                v = np.array((dx * lean, dy * lean, 1.0 - lean * 0.6))
                d.append(v / np.linalg.norm(v))
                n.append((dx, dy, 0.25))
                sz.append(h * size * part)
    quad_mesh(leaf_quads(np.array(c), np.array(d), np.array(n), np.array(sz), 0.95), np.full(len(c), 0.6), material, "acanthus")
    q = r * 1.30
    for a in range(4):
        ang = math.pi / 4 + a * math.pi / 2
        sphere(cx + math.cos(ang) * q * 1.12, cy + math.sin(ang) * q * 1.12, z0 + h * 0.78, r * 0.24, material, seg=10, rings=6)
    box(cx - q, cy - q, z0 + h * 0.86, cx + q, cy + q, z0 + h, material, bevel=0.003)


def dentils(x0, y0, x1, y1, z, material, size=0.016, gap=0.030, depth=0.020):
    """Zahnschnitt rings um einen Baukörper, als ein Netz."""
    verts, faces = [], []

    def tooth(ax, ay, bx, by):
        b = len(verts)
        for zz in (z, z + size * 1.25):
            verts.extend([(ax, ay, zz), (bx, ay, zz), (bx, by, zz), (ax, by, zz)])
        faces.extend([(b, b + 1, b + 2, b + 3), (b + 4, b + 7, b + 6, b + 5)] + [(b + i, b + 4 + i, b + 4 + (i + 1) % 4, b + (i + 1) % 4) for i in range(4)])
    for i in range(int((x1 - x0) / gap)):
        u = x0 + gap * (i + 0.5)
        tooth(u - size / 2, y1 - 0.002, u + size / 2, y1 + depth)
        tooth(u - size / 2, y0 - depth, u + size / 2, y0 + 0.002)
    for i in range(int((y1 - y0) / gap)):
        u = y0 + gap * (i + 0.5)
        tooth(x1 - 0.002, u - size / 2, x1 + depth, u + size / 2)
        tooth(x0 - depth, u - size / 2, x0 + 0.002, u + size / 2)
    return mesh("dentils", verts, faces, material)


def cornice(x0, y0, x1, y1, z, material, out=0.05, h=0.05):
    """Gestuftes Kranzgesims mit Zahnschnitt."""
    for k, (t0, t1, o) in enumerate(((0.0, 0.34, 0.35), (0.62, 0.80, 0.80), (0.80, 1.0, 1.0))):
        box(x0 - out * o, y0 - out * o, z + h * t0, x1 + out * o, y1 + out * o, z + h * t1, material, bevel=0.002)
    dentils(x0 - out * 0.2, y0 - out * 0.2, x1 + out * 0.2, y1 + out * 0.2, z + h * 0.34, material, size=h * 0.24, gap=h * 0.52, depth=out * 0.40)


def columns_row(xa, ya, xb, yb, count, z0, h, r, material, name="col"):
    for i in range(count):
        t = i / max(count - 1, 1)
        column(xa + (xb - xa) * t, ya + (yb - ya) * t, z0, h, r, material, name)


def steps(x0, y0, x1, y1, z0, count, step_h, step_d, side, material):
    """Treppe vor einer Kante. side: '+x', '-x', '+y', '-y' (Richtung zum Betrachter = +x/+y)."""
    for i in range(count):
        zb = z0 + step_h * i
        d = step_d * (count - i)
        if side == "+y":
            box(x0, y1, zb, x1, y1 + d, zb + step_h, material, bevel=0.004)
        elif side == "+x":
            box(x1, y0, zb, x1 + d, y1, zb + step_h, material, bevel=0.004)


def wall_box(x, y, u0, u1, d0, d1, z0, z1, face, material, bevel=0.0):
    """Quader an einer Wand: u entlang der Wand, d nach außen (relativ zu x, y)."""
    if face == "+y":
        return box(x + u0, y + d0, z0, x + u1, y + d1, z1, material, bevel=bevel)
    if face == "-y":
        return box(x + u0, y - d1, z0, x + u1, y - d0, z1, material, bevel=bevel)
    if face == "-x":
        return box(x - d1, y + u0, z0, x - d0, y + u1, z1, material, bevel=bevel)
    return box(x + d0, y + u0, z0, x + d1, y + u1, z1, material, bevel=bevel)


def window(x, y, z, w, h, face, material):
    """Fenster mit Laibung, Sprossen, Sims, Sturz und (meist) offenen Läden."""
    m = M()
    lit = LIGHTS and int(abs(x * 53 + y * 91 + z * 37) * 10 + VARIANT) % 10 < 7
    wall_box(x, y, -w / 2, w / 2, -0.02, 0.004, z, z + h, face, m["lamp" if lit else "black"])
    f = 0.012
    for (u0, u1, z0, z1) in [(-w / 2 - f, -w / 2, z, z + h), (w / 2, w / 2 + f, z, z + h), (-0.004, 0.004, z, z + h),
                             (-w / 2, w / 2, z + h * 0.52, z + h * 0.52 + 0.008)]:
        wall_box(x, y, u0, u1, -0.005, 0.012, z0, z1, face, m["wood_light"])
    wall_box(x, y, -w / 2 - 0.025, w / 2 + 0.025, -0.005, 0.03, z - 0.018, z, face, m["travertine"], bevel=0.003)
    wall_box(x, y, -w / 2 - 0.02, w / 2 + 0.02, -0.005, 0.018, z + h, z + h + 0.02, face, m["wood"], bevel=0.002)
    pick = int(x * 31 + y * 57 + z * 71) % 4
    if pick < 3 and w >= 0.08:
        s = w * 0.5
        shutter = m["wood"] if VARIANT % 2 else m["wood_dark"]
        wall_box(x, y, -w / 2 - f - s, -w / 2 - f, 0.002, 0.014, z, z + h, face, shutter, bevel=0.002)
        wall_box(x, y, w / 2 + f, w / 2 + f + s, 0.002, 0.014, z, z + h, face, shutter, bevel=0.002)


def door(x, y, w, h, face, z=0.0):
    """Zweiflüglige Brettertür mit Gewände, Sturz, Beschlägen und Schwelle."""
    m = M()
    wall_box(x, y, -w / 2, w / 2, -0.01, 0.010, z, z + h, face, m["wood_dark"])
    for k in range(4):
        u = -w / 2 + w * (k + 0.5) / 4
        wall_box(x, y, u - w * 0.105, u + w * 0.105, 0.0, 0.017, z + 0.005, z + h - 0.004, face, m["wood"], bevel=0.002)
    for zz in (0.22, 0.75):
        wall_box(x, y, -w / 2, w / 2, 0.0, 0.021, z + h * zz, z + h * zz + 0.012, face, m["iron"])
    for u in (-w / 2 - 0.022, w / 2):
        wall_box(x, y, u, u + 0.022, -0.005, 0.026, z, z + h, face, m["travertine"], bevel=0.003)
    wall_box(x, y, -w / 2 - 0.035, w / 2 + 0.035, -0.005, 0.032, z + h, z + h + 0.03, face, m["travertine"], bevel=0.003)
    wall_box(x, y, -w / 2 - 0.02, w / 2 + 0.02, 0.0, 0.07, z, z + 0.018, face, m["stone"], bevel=0.004)


def walls(x0, y0, x1, y1, h, material, plinth="stone", z0=0.0, rafters=True):
    """Baukörper mit Sockel, Balkenköpfen unter der Traufe und Traufbrett."""
    m = M()
    box(x0, y0, z0, x1, y1, h, material)
    if plinth:
        box(x0 - 0.012, y0 - 0.012, z0, x1 + 0.012, y1 + 0.012, z0 + 0.075, m[plinth], bevel=0.004)
    if rafters:
        n = max(2, int((x1 - x0) / 0.11))
        for i in range(n):
            u = x0 + (x1 - x0) * (i + 0.5) / n
            box(u - 0.011, y1 - 0.02, h - 0.035, u + 0.011, y1 + 0.055, h - 0.008, m["wood_dark"], bevel=0)
            box(u - 0.011, y0 - 0.055, h - 0.035, u + 0.011, y0 + 0.02, h - 0.008, m["wood_dark"], bevel=0)
        n = max(2, int((y1 - y0) / 0.11))
        for i in range(n):
            u = y0 + (y1 - y0) * (i + 0.5) / n
            box(x1 - 0.02, u - 0.011, h - 0.035, x1 + 0.055, u + 0.011, h - 0.008, m["wood_dark"], bevel=0)
            box(x0 - 0.055, u - 0.011, h - 0.035, x0 + 0.02, u + 0.011, h - 0.008, m["wood_dark"], bevel=0)


def lift_last(z):
    """Hebt das zuletzt gebaute Teil an."""
    bpy.data.collections[ASSET_COLLECTION].objects[-1].location.z += z


def rotate_all(angle_deg, cx, cy):
    """Dreht alle Objekte um die Mitte der Grundfläche (für Gebäude am Ufer)."""
    rot = Matrix.Rotation(math.radians(angle_deg), 4, "Z")
    c = Vector(g2b(cx, cy, 0))
    for ob in bpy.data.collections[ASSET_COLLECTION].objects:
        ob.matrix_world = Matrix.Translation(c) @ rot @ Matrix.Translation(-c) @ ob.matrix_world


def skew(angle_deg, cx, cy, scale=1.0):
    """Stellt alles außer dem Boden leicht schräg auf sein Grundstück, wie es in einer gewachsenen Stadt steht."""
    bpy.context.view_layer.update()
    turn = Matrix.Rotation(math.radians(angle_deg), 4, "Z") @ Matrix.Diagonal((scale, scale, scale, 1.0))
    c = Vector(g2b(cx, cy, 0))
    for ob in bpy.data.collections[ASSET_COLLECTION].objects:
        if not ob.name.startswith("ground"):
            ob.matrix_world = Matrix.Translation(c) @ turn @ Matrix.Translation(-c) @ ob.matrix_world


def render_turned(out_dir, manifest, key, size):
    """Rendert die aktuelle Szene in vier Ausrichtungen. Schlüssel: key, key_r1, key_r2, key_r3.
    Drehung r stellt die Vorderseite von +y nach +x, -y und -x."""
    if LIGHTS:
        # Laternen neben dem Eingang
        for px, py in ((0.28 * size, size - 0.04), (0.72 * size, size - 0.04), (size - 0.04, 0.5 * size)):
            data = bpy.data.lights.new("lantern", "POINT")
            data.energy = 1.4 if key.startswith("house") else 2.6
            data.color = (1.0, 0.58, 0.22)
            data.shadow_soft_size = 0.04
            ob = _link(bpy.data.objects.new("lantern", data))
            ob.location = g2b(px, py, 0.40)
            bpy.context.view_layer.update()
    for r in range(4):
        k = key if r == 0 else "%s_r%d" % (key, r)
        anchor, sz = render(out_dir + k + ".webp", (size, size))
        manifest.add(k, k + ".webp", anchor, sz, [size, size])
        rotate_all(90, size / 2, size / 2)


# ------------------------------------------------------------------ Rendern
def _cam_basis():
    cam = bpy.context.scene.camera
    m = cam.rotation_euler.to_matrix()
    right = m @ Vector((1, 0, 0))
    up = m @ Vector((0, 1, 0))
    fwd = m @ Vector((0, 0, -1))
    return right, up, fwd


def _soften_shadow(path, strength):
    """Hellt den Schlagschatten auf, damit er Nachbargebäude und Straßen nicht verschluckt."""
    px = np.array(Image.open(path).convert("RGBA"))
    shadow = (px[..., :3].max(axis=2) < 14) & (px[..., 3] < 252)
    px[..., 3][shadow] = (px[..., 3][shadow] * strength).astype(np.uint8)
    Image.fromarray(px, "RGBA").save(path)


def render(out_path, footprint, shadow=True, margin=6, extra_bounds=None, catcher_pad=2.5, shade=0.62, fade=0.0):
    """Rendert die aktuelle Szene. footprint = (w, h) in Feldern.
    fade: Was nach hinten über die Grundfläche ragt, blendet auf dieser Breite (in Feldern) aus.
    Gibt den Anker zurück: Pixelposition der oberen Ecke der Grundfläche (Spielfeld 0,0)."""
    scene = bpy.context.scene
    w, h = footprint
    catcher = None
    if LIGHTS:
        pad = 1.2
        catcher = ground_plane(-pad, -pad, w + pad, h + pad, M()["mud"], z=0.0, name="catcher")
        bpy.data.objects["sun"].hide_render = True
        scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.0
        scene.render.film_transparent = False
        scene.cycles.samples = 24
    elif shadow and not RELIEF and not HD:
        pad = catcher_pad
        catcher = ground_plane(-pad, -pad, w + pad, h + pad, shadow_catcher_mat(), z=0.0, name="catcher")
        catcher.is_shadow_catcher = True
    if MASKS:
        _paint_masks(scene, catcher)
    if RELIEF:
        _shape_only(scene)
    if HD:
        shadow = False
        HD.prepare(scene)
        HD.mark(sys.modules[__name__])
    right, up, fwd = _cam_basis()
    pts = []
    for ob in bpy.data.collections[ASSET_COLLECTION].objects:
        if ob == catcher or ob.type != "MESH":
            continue
        dg = bpy.context.evaluated_depsgraph_get()
        ev = ob.evaluated_get(dg)
        for corner in ev.bound_box:
            pts.append(ob.matrix_world @ Vector(corner))
    # Grundfläche immer einschließen (Schatten fallen dorthin)
    for (gx, gy) in [(0, 0), (w, 0), (w, h), (0, h)]:
        pts.append(Vector(g2b(gx, gy, 0)))
    if shadow:
        # Schattenwurf jeder Ecke auf den Boden, damit kein Schatten am Bildrand abgeschnitten wird
        sun = bpy.data.objects["sun"].rotation_euler.to_matrix() @ Vector((0, 0, -1))
        for p in list(pts):
            if p.z > 0.0:
                pts.append(p + sun * (p.z / -sun.z) * 1.08)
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
    if HD:
        key = os.path.basename(out_path).rsplit(".", 1)[0]
        with tempfile.TemporaryDirectory() as folder:
            scene.render.filepath = folder + "/layers.exr"
            bpy.ops.render.render(write_still=True)
            HD.save(sys.modules[__name__], folder + "/layers.exr", key, footprint)
        o = Vector((0, 0, 0))
        return [round((o.dot(right) - cx) * PPU + res_x / 2, 2), round(res_y / 2 - (o.dot(up) - cy) * PPU, 2)], [res_x, res_y]
    png = out_path[:-5] + "_tmp.png" if out_path.endswith(".webp") else out_path
    scene.render.filepath = png
    bpy.ops.render.render(write_still=True)
    if fade and not RELIEF:
        _fade_back(scene, png, fade)
    if LIGHTS:
        o = Vector((0, 0, 0))
        px = (o.dot(right) - cx) * PPU + res_x / 2
        py = res_y / 2 - (o.dot(up) - cy) * PPU
        bpy.data.objects.remove(catcher, do_unlink=True)
        return _save_lights(png, out_path[:-5] + "_n.webp", px, py)
    if MASKS:
        if catcher:
            bpy.data.objects.remove(catcher, do_unlink=True)
        a = np.asarray(Image.open(png).convert("RGB"))
        os.remove(png)
        Image.fromarray(np.where(a > 60, a, 0).astype(np.uint8), "RGB").save(out_path[:-5] + "_m.webp", quality=70, method=5)
        return [0, 0], [res_x, res_y]
    if shadow and not RELIEF:
        _soften_shadow(png, shade)
    if png != out_path:
        if RELIEF:
            Image.open(png).save(out_path, lossless=True, method=0, exact=True)
        else:
            Image.open(png).save(out_path, quality=92, alpha_quality=100, method=5)
        os.remove(png)
    # Anker berechnen: Ursprung (0,0,0) in Pixel
    o = Vector((0, 0, 0))
    px = (o.dot(right) - cx) * PPU + res_x / 2
    py = res_y / 2 - (o.dot(up) - cy) * PPU
    if catcher:
        bpy.data.objects.remove(catcher, do_unlink=True)
    return [round(px, 2), round(py, 2)], [res_x, res_y]


def _fade_back(scene, png, width):
    """Blendet die Bildpunkte aus, die hinter der Grundfläche liegen (x oder y unter 0): voll am Rand, weg bei -width."""
    m = bpy.data.materials.get("fade_back")
    if m is None:
        m = bpy.data.materials.new("fade_back")
        m.use_nodes = True
        t = m.node_tree
        t.nodes.clear()
        geo, pos = t.nodes.new("ShaderNodeNewGeometry"), t.nodes.new("ShaderNodeSeparateXYZ")
        t.links.new(geo.outputs["Position"], pos.inputs[0])
        both = t.nodes.new("ShaderNodeCombineColor")
        for i, sign in enumerate((1, -1)):      # y zeigt in Blender nach hinten, siehe g2b
            n = t.nodes.new("ShaderNodeMapRange")
            t.links.new(pos.outputs[i], n.inputs[0])
            n.inputs[1].default_value, n.inputs[2].default_value = -width * sign, 0.0
            t.links.new(n.outputs[0], both.inputs[i])
        e = t.nodes.new("ShaderNodeEmission")
        t.links.new(both.outputs[0], e.inputs[0])
        t.links.new(e.outputs[0], t.nodes.new("ShaderNodeOutputMaterial").inputs[0])
    layer, view, cycles = scene.view_layers[0], scene.view_settings, scene.cycles
    was = view.view_transform, view.look, view.exposure, cycles.samples, cycles.use_denoising
    layer.material_override = m
    view.view_transform, view.look, view.exposure, cycles.samples, cycles.use_denoising = "Raw", "None", 0.0, 16, False
    scene.render.filepath = png[:-4] + "_fade.png"
    bpy.ops.render.render(write_still=True)
    layer.material_override = None
    view.view_transform, view.look, view.exposure, cycles.samples, cycles.use_denoising = was
    scene.render.filepath = png
    ramp = np.asarray(Image.open(png[:-4] + "_fade.png").convert("RGB")).astype(np.float32)[..., :2].min(axis=2) / 255.0
    os.remove(png[:-4] + "_fade.png")
    px = np.array(Image.open(png).convert("RGBA"))
    px[..., 3] = np.round(px[..., 3] * ramp).astype(np.uint8)
    Image.fromarray(px, "RGBA").save(png)


TILE_Z = 39.2       # Bildhöhe eines Feldes senkrecht nach oben, wie Defs.TILE_Z


def _shape_only(scene):
    """Ein Werkstoff für alles: Rot und Grün tragen die Flächenrichtung im Bild (rechts, oben), Blau die Höhe in Spielpixeln."""
    if scene.view_layers[0].material_override:
        return
    m = bpy.data.materials.new("shape")
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    new, link = t.nodes.new, t.links.new

    def calc(op, a, b):
        n = new("ShaderNodeMath")
        n.operation = op
        for i, v in enumerate((a, b)):
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                link(v, n.inputs[i])
        return n.outputs[0]

    geo = new("ShaderNodeNewGeometry")

    def along(axis):
        n = new("ShaderNodeVectorMath")
        n.operation = "DOT_PRODUCT"
        link(geo.outputs["Normal"], n.inputs[0])
        n.inputs[1].default_value = axis
        return n.outputs["Value"]

    right, up, fwd = _cam_basis()
    # dünne Blätter zeigen immer die Seite, die man sieht
    seen = calc("SUBTRACT", calc("MULTIPLY", calc("LESS_THAN", along(fwd), 0.0), 2.0), 1.0)
    pos = new("ShaderNodeSeparateXYZ")
    link(geo.outputs["Position"], pos.inputs[0])
    out = new("ShaderNodeCombineColor")
    for i, axis in enumerate((right, up)):
        link(calc("ADD", calc("MULTIPLY", calc("MULTIPLY", along(axis), seen), 0.5), 0.5), out.inputs[i])
    link(calc("MULTIPLY", pos.outputs[2], TILE_Z / 255.0), out.inputs[2])
    e = new("ShaderNodeEmission")
    link(out.outputs[0], e.inputs[0])
    link(e.outputs[0], new("ShaderNodeOutputMaterial").inputs[0])
    scene.view_layers[0].material_override = m
    bpy.data.objects["sun"].hide_render = True
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.0
    scene.view_settings.view_transform = "Raw"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    scene.cycles.samples = 8
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 0
    scene.render.dither_intensity = 0.0
    scene.render.image_settings.compression = 10


def _flat(name, color):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        t = m.node_tree
        t.nodes.clear()
        e = t.nodes.new("ShaderNodeEmission")
        e.inputs[0].default_value = (*color, 1.0)
        t.links.new(e.outputs[0], t.nodes.new("ShaderNodeOutputMaterial").inputs[0])
    return m


def _paint_masks(scene, catcher):
    """Ersetzt alle Werkstoffe durch reine Farben: Ziegel rot, Putz grün, der Rest schwarz."""
    if catcher:
        catcher.hide_render = True
    bpy.data.objects["sun"].hide_render = True
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.0
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.render.film_transparent = False
    scene.cycles.samples = 12
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 0
    names = {m.name: k for k, m in M().items() if m is not None}
    for ob in bpy.data.collections[ASSET_COLLECTION].objects:
        if ob.type != "MESH" or ob == catcher:
            continue
        for i, m in enumerate(ob.data.materials):
            if m is None or m.name.startswith("mask_"):
                continue
            k = names.get(m.name, m.name)
            ob.data.materials[i] = _flat("mask_roof", (1, 0, 0)) if k.startswith("tiles") else _flat("mask_wall", (0, 1, 0)) if k.startswith("plaster") else _flat("mask_none", (0, 0, 0))


def _save_lights(png, out_path, px, py):
    """Schneidet ein Nachtbild auf den beleuchteten Teil zu; es wird im Spiel auf die Stadt addiert."""
    a = np.asarray(Image.open(png).convert("RGB")).astype(np.float32)
    os.remove(png)
    a = np.clip((a - 7.0) * (255.0 / 248.0), 0, 255)
    # Lichthof um helle Fenster und Flammen
    glow = Image.fromarray(np.where(a.max(axis=2, keepdims=True) > 150, a, 0).astype(np.uint8), "RGB")
    from PIL import ImageFilter
    for radius, gain in ((3, 0.55), (11, 0.9)):
        a = np.minimum(a + gain * np.asarray(glow.filter(ImageFilter.GaussianBlur(radius)), np.float32) * (1.0, 0.72, 0.42), 255)
    # zum Bildrand hin auslaufen lassen, damit kein Lichtkegel abgeschnitten wirkt
    H, W = a.shape[:2]
    y, x = np.mgrid[0:H, 0:W]
    a *= np.clip(np.minimum(np.minimum(x, W - 1 - x), np.minimum(y, H - 1 - y)) / 14.0, 0, 1)[..., None]
    lit = np.argwhere(a.max(axis=2) > 5)
    if len(lit) == 0:
        return None, None
    y0, x0 = lit.min(axis=0)
    y1, x1 = lit.max(axis=0) + 1
    Image.fromarray(a[y0:y1, x0:x1].astype(np.uint8), "RGB").save(out_path, quality=86, method=5)
    return [round(px - float(x0), 2), round(py - float(y0), 2)], [int(x1 - x0), int(y1 - y0)]


class Manifest:
    def __init__(self, path):
        self.path = path
        self.data = {}
        self.fresh = {}
        if os.path.exists(path):
            with open(path) as f:
                self.data = json.load(f)

    def add(self, key, file, anchor, size, footprint, **extra):
        if LIGHTS:
            if anchor is None:
                return
            key, file = key + "_n", file[:-5] + "_n.webp"
        if MASKS:
            key, file = key + "_m", file[:-5] + "_m.webp"
        e = {"file": file, "anchor": anchor, "size": size, "footprint": footprint, "res": RES}
        e.update(extra)
        self.data[key] = e
        self.fresh[key] = e

    def save(self):
        """Schreibt nur die eigenen Einträge, damit mehrere Renderprozesse parallel laufen können."""
        import fcntl
        with open(self.path + ".lock", "w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            data = {}
            if os.path.exists(self.path):
                with open(self.path) as f:
                    data = json.load(f)
            data.update(self.fresh)
            with open(self.path + ".neu", "w") as f:
                json.dump(data, f, indent=1, sort_keys=True)
            os.replace(self.path + ".neu", self.path)      # wer gerade liest, sieht nie eine halbe Datei
