"""Titelbild des Hauptmenüs: Küstenstadt mit Aquädukt im Abendlicht -> assets/ui/title.jpg.

Stellt die Gebäude des Spiels als Instanzen in eine perspektivische Landschaft.
Aufruf: python3 tools/art/keyart.py [breite [samples [ausgabe]]]
"""
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector, noise
from PIL import Image

import buildings
import houses
import lib
import materials as mt
import nature
import waterworks

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
WIDTH = int(sys.argv[1]) if len(sys.argv) > 1 else 2880
SAMPLES = int(sys.argv[2]) if len(sys.argv) > 2 else 72
OUT = sys.argv[3] if len(sys.argv) > 3 else os.path.join(ROOT, "assets", "ui", "title.jpg")
SUN_AZ, SUN_EL = math.radians(66), math.radians(17)   # Azimut rechts der Blickrichtung (+y)
SEA = -0.55


def capture(name, size, fn):
    """Baut ein Modell und verschiebt es als eigene Sammlung (Mittelpunkt im Ursprung)."""
    lib.clear()
    fn()
    src = bpy.data.collections[lib.ASSET_COLLECTION]
    col = bpy.data.collections.new(name)
    shift = Matrix.Translation((-size / 2, size / 2, 0))
    bpy.context.view_layer.update()
    for ob in list(src.objects):
        ob.matrix_world = shift @ ob.matrix_world
        src.objects.unlink(ob)
        col.objects.link(ob)
    return col


def put(col, x, y, z=0.0, turn=0.0, s=1.0):
    e = bpy.data.objects.new(col.name + "_i", None)
    e.instance_type = "COLLECTION"
    e.instance_collection = col
    e.location = (x, y, z)
    e.rotation_euler = (0, 0, turn)
    e.scale = (s, s, s)
    bpy.context.scene.collection.objects.link(e)


def smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def height(x, y):
    """Gelände: ebene Stadt an der Bucht, Tempelhügel rechts, Hang links vorn, Berge am Horizont"""
    n = noise.fractal(Vector((x * 0.07, y * 0.07, 3.1)), 1.0, 2.0, 5)
    h = 0.0
    out = smooth(17, 32, math.hypot(x - 3, (y - 4) * 0.95))
    h += out * (0.9 + 1.6 * n)
    h += 3.4 * smooth(9.0, 2.6, math.hypot((x - 15.0) * 0.9, y - 13.5)) * (1 + 0.22 * n)          # Tempelhügel
    h += 4.2 * smooth(14, 2, math.hypot((x + 17) * 0.8, y + 13)) * (1 + 0.15 * n)  # Hang links vorn
    # Bucht: hinter der Stadt fällt das Land zum Meer ab
    shore = 25 + 3.0 * math.sin(x * 0.11) + 2.5 * n
    h -= smooth(shore - 3, shore + 5, y) * (h + 2.2)
    # Landzungen und Berge in der Ferne
    m = noise.fractal(Vector((x * 0.022, y * 0.03, 9.0)), 0.9, 2.1, 6)
    h += smooth(60, 105, y) * smooth(-10, -65, x - (y - 90) * 0.3) * (13 + 13 * m)
    h += smooth(85, 130, y) * smooth(25, 95, x) * (9 + 12 * m)
    return h


def grid(x0, x1, y0, y1, nx, ny, material, name):
    v = []
    for j in range(ny + 1):
        for i in range(nx + 1):
            x, y = x0 + (x1 - x0) * i / nx, y0 + (y1 - y0) * j / ny
            v.append((x, y, height(x, y) - 0.012))
    f = [(j * (nx + 1) + i, j * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i) for j in range(ny) for i in range(nx)]
    me = bpy.data.meshes.new(name)
    me.from_pydata(v, [], f)
    me.materials.append(material)
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def land_material():
    m, n, l = lib._node_mat("land")
    bs = n["Principled BSDF"]
    bs.inputs["Roughness"].default_value = 0.95
    geo = n.new("ShaderNodeNewGeometry")
    tex = [n.new("ShaderNodeTexNoise") for _ in range(3)]
    for t, sc in zip(tex, (0.35, 2.4, 22.0)):
        t.inputs["Scale"].default_value = sc
        t.inputs["Detail"].default_value = 8
        l.new(geo.outputs["Position"], t.inputs["Vector"])
    ramp = n.new("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    cr.elements[0].position, cr.elements[0].color = 0.32, (*mt.lin((0.30, 0.36, 0.15)), 1)
    cr.elements[1].position, cr.elements[1].color = 0.70, (*mt.lin((0.66, 0.56, 0.32)), 1)
    e = cr.elements.new(0.52)
    e.color = (*mt.lin((0.46, 0.47, 0.20)), 1)
    mix = n.new("ShaderNodeMath")
    mix.operation = "MULTIPLY_ADD"
    mix.inputs[1].default_value = 0.45
    l.new(tex[1].outputs["Fac"], mix.inputs[0])
    half = n.new("ShaderNodeMath")
    half.operation = "MULTIPLY"
    half.inputs[1].default_value = 0.55
    l.new(tex[0].outputs["Fac"], half.inputs[0])
    l.new(half.outputs[0], mix.inputs[2])
    l.new(mix.outputs[0], ramp.inputs[0])
    # Steile Stellen zeigen Fels, Uferstreifen Sand
    sep = n.new("ShaderNodeSeparateXYZ")
    l.new(geo.outputs["Normal"], sep.inputs[0])
    steep = n.new("ShaderNodeMapRange")
    steep.inputs[1].default_value, steep.inputs[2].default_value = 0.86, 0.70
    l.new(sep.outputs["Z"], steep.inputs[0])
    rock = n.new("ShaderNodeMix")
    rock.data_type = "RGBA"
    l.new(steep.outputs[0], rock.inputs[0])
    l.new(ramp.outputs[0], rock.inputs[6])
    rock.inputs[7].default_value = (*mt.lin((0.55, 0.47, 0.38)), 1)
    pos = n.new("ShaderNodeSeparateXYZ")
    l.new(geo.outputs["Position"], pos.inputs[0])
    beach = n.new("ShaderNodeMapRange")
    beach.inputs[1].default_value, beach.inputs[2].default_value = -0.15, -0.45
    l.new(pos.outputs["Z"], beach.inputs[0])
    sand = n.new("ShaderNodeMix")
    sand.data_type = "RGBA"
    l.new(beach.outputs[0], sand.inputs[0])
    l.new(rock.outputs[2], sand.inputs[6])
    sand.inputs[7].default_value = (*mt.lin((0.82, 0.70, 0.50)), 1)
    # In der Stadt: festgetretene Erde und Pflaster
    off = n.new("ShaderNodeVectorMath")
    off.operation = "MULTIPLY_ADD"
    off.inputs[1].default_value, off.inputs[2].default_value = (1 / 16.5, 1 / 15.0, 0), (-2 / 16.5, -5.0 / 15.0, 0)
    l.new(geo.outputs["Position"], off.inputs[0])
    dist = n.new("ShaderNodeVectorMath")
    dist.operation = "LENGTH"
    l.new(off.outputs[0], dist.inputs[0])
    fray = n.new("ShaderNodeMath")
    fray.operation = "MULTIPLY_ADD"
    fray.inputs[1].default_value = 0.7
    l.new(tex[1].outputs["Fac"], fray.inputs[0])
    l.new(dist.outputs["Value"], fray.inputs[2])
    town = n.new("ShaderNodeMapRange")
    town.inputs[1].default_value, town.inputs[2].default_value = 1.42, 1.22
    l.new(fray.outputs[0], town.inputs[0])
    flat = n.new("ShaderNodeMapRange")
    flat.inputs[1].default_value, flat.inputs[2].default_value = 0.5, 0.1
    l.new(pos.outputs["Z"], flat.inputs[0])
    both = n.new("ShaderNodeMath")
    both.operation = "MULTIPLY"
    l.new(town.outputs[0], both.inputs[0])
    l.new(flat.outputs[0], both.inputs[1])
    vor = n.new("ShaderNodeTexVoronoi")
    vor.feature = "DISTANCE_TO_EDGE"
    vor.inputs["Scale"].default_value = 3.6
    l.new(geo.outputs["Position"], vor.inputs["Vector"])
    joint = n.new("ShaderNodeMapRange")
    joint.inputs[1].default_value, joint.inputs[2].default_value = 0.02, 0.07
    l.new(vor.outputs["Distance"], joint.inputs[0])
    pave = n.new("ShaderNodeMix")
    pave.data_type = "RGBA"
    l.new(joint.outputs[0], pave.inputs[0])
    pave.inputs[6].default_value = (*mt.lin((0.42, 0.31, 0.21)), 1)
    pave.inputs[7].default_value = (*mt.lin((0.74, 0.60, 0.44)), 1)
    city = n.new("ShaderNodeMix")
    city.data_type = "RGBA"
    l.new(both.outputs[0], city.inputs[0])
    l.new(sand.outputs[2], city.inputs[6])
    l.new(pave.outputs[2], city.inputs[7])
    l.new(city.outputs[2], bs.inputs["Base Color"])
    bump = n.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.5
    bump.inputs["Distance"].default_value = 0.08
    l.new(tex[2].outputs["Fac"], bump.inputs["Height"])
    l.new(bump.outputs[0], bs.inputs["Normal"])
    return m


def sea_material():
    m, n, l = lib._node_mat("sea")
    bs = n["Principled BSDF"]
    bs.inputs["Base Color"].default_value = (*mt.lin((0.06, 0.25, 0.33)), 1)
    bs.inputs["Roughness"].default_value = 0.12
    geo = n.new("ShaderNodeNewGeometry")
    mp = n.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (0.8, 2.2, 1.0)
    t = n.new("ShaderNodeTexNoise")
    t.inputs["Scale"].default_value = 1.5
    t.inputs["Detail"].default_value = 6
    l.new(geo.outputs["Position"], mp.inputs[0])
    l.new(mp.outputs[0], t.inputs["Vector"])
    b = n.new("ShaderNodeBump")
    b.inputs["Strength"].default_value = 0.35
    b.inputs["Distance"].default_value = 0.12
    l.new(t.outputs["Fac"], b.inputs["Height"])
    l.new(b.outputs[0], bs.inputs["Normal"])
    return m


def sun_dir():
    return Vector((math.sin(SUN_AZ) * math.cos(SUN_EL), math.cos(SUN_AZ) * math.cos(SUN_EL), math.sin(SUN_EL)))


def world():
    """Abendhimmel: Verlauf, Glut um die Sonne und Wolkenbänder"""
    w = bpy.data.worlds.new("dusk")
    w.use_nodes = True
    n, l = w.node_tree.nodes, w.node_tree.links
    tc = n.new("ShaderNodeTexCoord")
    sep = n.new("ShaderNodeSeparateXYZ")
    l.new(tc.outputs["Generated"], sep.inputs[0])
    ramp = n.new("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    cr.elements[0].position, cr.elements[0].color = 0.0, (*mt.lin((1.0, 0.74, 0.46)), 1)
    cr.elements[1].position, cr.elements[1].color = 0.75, (*mt.lin((0.20, 0.36, 0.60)), 1)
    for p, c in ((0.06, (1.0, 0.80, 0.56)), (0.16, (0.90, 0.80, 0.70)), (0.32, (0.54, 0.67, 0.78))):
        cr.elements.new(p).color = (*mt.lin(c), 1)
    l.new(sep.outputs["Z"], ramp.inputs[0])
    dot = n.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    dot.inputs[1].default_value = sun_dir()
    l.new(tc.outputs["Generated"], dot.inputs[0])
    glow = n.new("ShaderNodeMapRange")
    glow.interpolation_type = "SMOOTHERSTEP"
    glow.inputs[1].default_value, glow.inputs[2].default_value = 0.62, 1.0
    l.new(dot.outputs["Value"], glow.inputs[0])
    add = n.new("ShaderNodeMix")
    add.data_type, add.blend_type = "RGBA", "ADD"
    l.new(glow.outputs[0], add.inputs[0])
    l.new(ramp.outputs[0], add.inputs[6])
    add.inputs[7].default_value = (1.1, 0.55, 0.20, 1)
    # Wolken auf einer gedachten Ebene: Richtung durch die Höhe teilen
    div = n.new("ShaderNodeMath")
    div.operation = "ADD"
    div.inputs[1].default_value = 0.10
    l.new(sep.outputs["Z"], div.inputs[0])
    plane = n.new("ShaderNodeVectorMath")
    plane.operation = "DIVIDE"
    comb = n.new("ShaderNodeCombineXYZ")
    for i in range(3):
        l.new(div.outputs[0], comb.inputs[i])
    l.new(tc.outputs["Generated"], plane.inputs[0])
    l.new(comb.outputs[0], plane.inputs[1])
    mp = n.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (0.42, 0.85, 1.0)
    mp.inputs["Location"].default_value = (3.7, 1.2, 0)
    l.new(plane.outputs[0], mp.inputs[0])
    t = n.new("ShaderNodeTexNoise")
    t.inputs["Detail"].default_value = 9
    t.inputs["Roughness"].default_value = 0.58
    t.inputs["Distortion"].default_value = 0.35
    l.new(mp.outputs[0], t.inputs["Vector"])
    cov = n.new("ShaderNodeMapRange")
    cov.interpolation_type = "SMOOTHSTEP"
    cov.inputs[1].default_value, cov.inputs[2].default_value = 0.47, 0.72
    cov.inputs[4].default_value = 0.85
    l.new(t.outputs["Fac"], cov.inputs[0])
    lit = n.new("ShaderNodeMix")
    lit.data_type = "RGBA"
    l.new(glow.outputs[0], lit.inputs[0])
    lit.inputs[6].default_value = (*mt.lin((0.86, 0.70, 0.66)), 1)
    lit.inputs[7].default_value = (1.7, 1.15, 0.66, 1)
    mix = n.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    l.new(cov.outputs[0], mix.inputs[0])
    l.new(add.outputs[2], mix.inputs[6])
    l.new(lit.outputs[2], mix.inputs[7])
    l.new(mix.outputs[2], n["Background"].inputs[0])
    n["Background"].inputs[1].default_value = 0.85
    bpy.context.scene.world = w


def assets():
    M = dict(lib.M())
    M["ochre_cloth"] = mt.cloth((0.80, 0.56, 0.32), "ochre")
    rng = random.Random(8)
    a = {"house": [], "tree": []}
    for lvl in (4, 5, 6, 7):
        for k in range(4):
            lib.set_variant(k)
            a["house"].append(capture("h%d%d" % (lvl, k), 2, lambda: houses.PLEB[lvl](houses.look(rng, M, k, lvl + 2), k)))
    for k in range(3):
        lib.set_variant(k)
        a["villa%d" % k] = capture("v%d" % k, 3, lambda: houses.VILLA[3](houses.look(rng, M, k, 6), k))
    lib.set_variant(0)
    M = lib.M()
    for key, size, fn in (("theater", 3, buildings.theater), ("amphitheater", 4, buildings.amphitheater), ("baths", 3, buildings.baths),
                          ("forum", 2, buildings.forum), ("market", 2, buildings.market), ("park", 3, buildings.park),
                          ("senate", 4, buildings.senate), ("arch", 3, buildings.triumphal_arch), ("dock", 3, buildings.dock),
                          ("temple", 2, buildings.temple("jupiter")), ("temple2", 2, buildings.temple("venus")), ("nymphaeum", 2, waterworks.nymphaeum)):
        a[key] = capture(key, size, lambda: fn(random.Random(5), M))
    a["span"] = capture("span", 1, lambda: waterworks.aqueduct(5, True, M))
    for k in range(3):
        a["tree"].append(capture("pine%d" % k, 1, lambda: nature.umbrella_pine(random.Random(k), M, 0.5, 0.5)))
        a["tree"].append(capture("cyp%d" % k, 1, lambda: nature.cypress(random.Random(k), M, 0.5, 0.5)))
        a["tree"].append(capture("oak%d" % k, 1, lambda: nature.oak(random.Random(k), M, 0.5, 0.5)))
    a["rock"] = [capture("rock%d" % k, 1, lambda: nature.rocks(random.Random(k), M, "rock")) for k in range(3)]
    lib.clear()
    return a


AQ_A, AQ_B = Vector((19.0, -13.5)), Vector((-13.0, 7.5))     # Verlauf der Leitung quer durchs Bild
AQ_S = 2.1


def near_aqueduct(x, y, d):
    ab = AQ_B - AQ_A
    p = Vector((x, y)) - AQ_A
    t = max(0.0, min(1.0, p.dot(ab) / ab.length_squared))
    return (p - ab * t).length < d


def build(a):
    rng = random.Random(21)
    taken = []

    def free(x, y, r):
        return all((x - u) ** 2 + (y - v) ** 2 > (r + s) ** 2 for (u, v, s) in taken)
    # Tempelbezirk auf dem Hügel, große Bauten in der Stadt
    top = height(15.0, 13.5)
    put(a["temple"], 14.6, 13.6, top, math.radians(-22), 1.9)
    put(a["temple2"], 18.4, 15.2, height(18.4, 15.2), math.radians(-22), 1.2)
    for key, x, y, r, t in (("amphitheater", 4.5, 15.5, 2.9, 0), ("theater", -4.5, 13.0, 2.2, 0), ("senate", 5.2, 5.5, 2.9, 0), ("baths", -1.2, 8.0, 2.2, 0),
                            ("forum", 1.6, 2.0, 1.5, 0), ("arch", 8.6, -2.4, 2.1, 0), ("market", 1.4, -2.6, 1.5, 0), ("park", -7.0, 1.2, 2.2, 0),
                            ("nymphaeum", 5.2, -4.4, 1.5, 0), ("villa0", -9.5, 11.8, 2.2, 1), ("villa1", 11.6, 4.0, 2.2, 1), ("villa2", 9.6, 9.6, 2.2, 0)):
        put(a[key], x, y, 0, math.radians(90 * t + rng.uniform(-4, 4)))
        taken.append((x, y, r * 0.62))
    for i in range(3):
        x = -2 + i * 7
        put(a["dock"], x, 23.6 + 3.0 * math.sin(x * 0.11), -0.25, math.pi)
    # Wohnviertel im lockeren Raster
    j = 0
    y = -8.5
    while y < 21:
        x = -15.0
        while x < 20:
            px, py = x + rng.uniform(-0.07, 0.07), y + rng.uniform(-0.07, 0.07)
            edge = math.hypot((px - 2) / 15.5, (py - 5.5) / 14.5)
            if edge < 1 and abs(height(px, py)) < 0.1 and free(px, py, 0.93) and not near_aqueduct(px, py, 1.55) and rng.random() > edge ** 9:
                hi = 1.0 - edge
                pick = min(15, int((rng.random() * 0.7 + hi * 0.55) * 16))
                put(a["house"][pick], px, py, 0, math.radians(90 * rng.choice((0, 0, 1, 3))))
                taken.append((px, py, 0.9))
            x += 2.02 if int((x + 15) / 2.02) % 3 else 2.7
        y += 2.04 if j % 2 else 2.8
        j += 1
    # Bäume und Beete in den Lücken, Felsen am Tempelhügel
    for _ in range(26):
        an, d = rng.uniform(0, 6.28), rng.uniform(3.2, 8.0)
        x, y = 15 + math.cos(an) * d, 13.5 + math.sin(an) * d
        put(a["rock"][rng.randrange(3)], x, y, height(x, y) - 0.12, an, rng.uniform(0.7, 1.7))
    # Aquädukt
    ab = AQ_B - AQ_A
    n = int(ab.length / AQ_S)
    for i in range(-4, n + 1):
        p = AQ_A + ab.normalized() * AQ_S * i
        put(a["span"], p.x, p.y, min(0.0, height(p.x, p.y)) if i > 0 else 0.0, math.atan2(ab.y, ab.x), AQ_S)
    # Bäume: Pinien am Hang vorn, Haine am Stadtrand, Zypressen am Tempelhügel
    count = 0
    while count < 800:
        x, y = rng.uniform(-48, 52), rng.uniform(-19, 40)
        h = height(x, y)
        if h < -0.05 or not free(x, y, 0.35) or near_aqueduct(x, y, 1.0):
            continue
        clump = noise.noise(Vector((x * 0.16, y * 0.16, 1.0)))
        hill = math.hypot(x - 15, y - 13.5) < 7.5
        town = math.hypot((x - 2) / 15.5, (y - 5.5) / 14.5) < 1.0
        if clump < (0.12 if town else -0.02) and not (hill and rng.random() < 0.4):
            continue
        k = 1 if hill or rng.random() < 0.25 else rng.choice((0, 0, 2))
        put(a["tree"][rng.randrange(3) * 3 + k], x, y, h - 0.03, rng.uniform(0, 6.28), rng.uniform(1.0, 1.7))
        count += 1
    for (x, y, s) in ((-9.6, -15.2, 2.5), (-11.6, -13.4, 2.9), (-14.2, -11.5, 2.6), (-7.9, -16.4, 1.9)):
        put(a["tree"][0], x, y, height(x, y) - 0.05, x, s)


def main():
    lib.init(SAMPLES)
    sc = bpy.context.scene
    a = assets()
    grid(-55, 60, -26, 42, 420, 260, land_material(), "land")
    grid(-190, 230, 42, 190, 260, 100, bpy.data.materials["land"], "far")
    sea = bpy.data.meshes.new("sea")
    sea.from_pydata([(-900, 14, SEA), (900, 14, SEA), (900, 1500, SEA), (-900, 1500, SEA)], [], [(0, 1, 2, 3)])
    sea.materials.append(sea_material())
    sc.collection.objects.link(bpy.data.objects.new("sea", sea))
    build(a)
    world()
    sun = bpy.data.objects["sun"]
    sun.data.energy, sun.data.angle, sun.data.color = 4.6, math.radians(1.2), (1.0, 0.70, 0.42)
    sun.rotation_euler = sun_dir().to_track_quat("Z", "Y").to_euler()
    cam = sc.camera
    cam.data.type = "PERSP"
    cam.data.lens = 36
    cam.data.clip_end = 3000
    cam.location = (-2.5, -23.5, 9.2)
    cam.rotation_euler = (Vector((2.2, 8.0, 2.7)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.film_transparent = False
    sc.render.resolution_x, sc.render.resolution_y = WIDTH, WIDTH * 9 // 16
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast"
    sc.view_settings.exposure = 0.65
    sc.render.filepath = "/tmp/romulus_title.png"
    bpy.ops.render.render(write_still=True)
    # Entfernung als Graustufe: daraus entsteht der Dunst
    dm, n, l = lib._node_mat("depth")
    cd, mr, em = n.new("ShaderNodeCameraData"), n.new("ShaderNodeMapRange"), n.new("ShaderNodeEmission")
    mr.inputs[1].default_value, mr.inputs[2].default_value = 0.0, 260.0
    l.new(cd.outputs["View Distance"], mr.inputs[0])
    l.new(mr.outputs[0], em.inputs[0])
    l.new(em.outputs[0], n["Material Output"].inputs[0])
    bpy.context.view_layer.material_override = dm
    sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0.0
    sun.hide_render = True
    sc.cycles.samples = 8
    sc.cycles.use_denoising = False
    sc.view_settings.view_transform, sc.view_settings.look = "Raw", "None"
    sc.view_settings.exposure = 0
    sc.render.image_settings.color_depth = "16"
    sc.render.filepath = "/tmp/romulus_depth.png"
    bpy.ops.render.render(write_still=True)
    grade()


def grade():
    """Dunst nach Entfernung, Lichtschein um die Sonne, leichte Randabdunklung"""
    img = np.asarray(Image.open("/tmp/romulus_title.png").convert("RGB")).astype(np.float32) / 255
    d = np.asarray(Image.open("/tmp/romulus_depth.png"))
    d = (d[..., 0] if d.ndim == 3 else d).astype(np.float32)
    d = d / (65535 if d.max() > 255 else 255) * 260
    h, w = d.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    sky = d < 0.5
    haze = 1 - np.exp(-np.maximum(d - 22, 0) / 120)
    haze[sky] = 0
    side = np.clip(xx / w, 0, 1)[..., None]
    tone = np.array([0.80, 0.70, 0.64], np.float32) * (1 - side) + np.array([1.0, 0.80, 0.56], np.float32) * side
    img = img * (1 - haze[..., None] * 0.86) + tone * haze[..., None] * 0.86
    gx, gy = 1.04 * w, 0.20 * h
    glow = np.exp(-(((xx - gx) / (0.42 * w)) ** 2 + ((yy - gy) / (0.55 * h)) ** 2))[..., None]
    img = 1 - (1 - img) * (1 - glow * np.array([0.38, 0.22, 0.08], np.float32))
    v = 1 - 0.28 * np.clip((((xx / w - 0.5) / 0.62) ** 2 + ((yy / h - 0.5) / 0.62) ** 2) - 0.45, 0, 1)
    img = np.clip(img * v[..., None], 0, 1)
    Image.fromarray((img * 255 + 0.5).astype(np.uint8)).save(OUT, quality=92, subsampling=0)


if __name__ == "__main__":
    main()
