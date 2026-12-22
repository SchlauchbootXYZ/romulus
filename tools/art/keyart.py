"""Titelbild des Hauptmenüs: römische Küstenlandschaft im Abendlicht -> assets/ui/title.jpg.

Eigene Szene in Metern, ohne Bilder aus dem Spiel: Gräser, Ähren, Stroh, Laub und Steine sind echte Geometrie, Menschen
und Tiere entstehen als weich verschmolzene Körper (Abstandsfelder), der Himmel rechnet die Streuung der Luft.
Braucht zusätzlich `pip install scikit-image`.
Aufruf: python3 tools/art/keyart.py [breite [samples [ausgabe]]]
"""
import math
import os
import random
import sys

import bpy                                             # muss vor addon_utils geladen sein
import addon_utils
import numpy as np
from mathutils import Euler, Matrix, Vector
from PIL import Image, ImageFilter
from skimage import measure

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
WIDTH = int(sys.argv[1]) if len(sys.argv) > 1 else 3840
SAMPLES = int(sys.argv[2]) if len(sys.argv) > 2 else 64
OUT = sys.argv[3] if len(sys.argv) > 3 else os.path.join(ROOT, "assets", "ui", "title.jpg")
TMP = "/tmp/romulus_title"
EYE = 2.9                                             # Augenhöhe über dem Boden
SUN_AZ, SUN_EL = math.radians(58), math.radians(15)    # rechts der Blickrichtung (+y), tief
SEA = -15.0
G = np.random.default_rng(753)


# ------------------------------------------------------------------ Rauschen
_PERM = np.random.default_rng(4).permutation(4096)


def _hash(*c):
    h = np.zeros_like(c[0])
    for v in c:
        h = _PERM[(h + v) & 4095]
    return h / 4095.0


def noise(*p):
    """Weiches Rauschen -1..1 über 2 oder 3 Koordinaten."""
    p = [np.asarray(q, np.float64) for q in p]
    p = np.broadcast_arrays(*p)
    i = [np.floor(q).astype(np.int64) for q in p]
    f = [q - k for q, k in zip(p, i)]
    f = [t * t * t * (t * (t * 6 - 15) + 10) for t in f]
    out = 0
    for corner in range(1 << len(p)):
        w, idx = 1.0, []
        for k in range(len(p)):
            b = corner >> k & 1
            w = w * (f[k] if b else 1 - f[k])
            idx.append(i[k] + b)
        out = out + w * _hash(*idx)
    return out * 2 - 1


def fbm(*p, octaves=5, gain=0.5):
    out, amp, s = 0, 1.0, 1.0
    for o in range(octaves):
        out = out + amp * noise(*[np.asarray(q) * s + o * 17.3 for q in p])
        amp *= gain
        s *= 2.03
    return out


def smooth(a, b, x):
    t = np.clip((np.asarray(x, np.float64) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# ------------------------------------------------------------------ Gelände
def path_x(y):
    """Verlauf des Feldwegs: vom Betrachter rechts zum Hof und weiter zum Strand."""
    y = np.asarray(y, np.float64)
    return 2.2 + 1.5 * np.sin(y * 0.115) + 4.2 * smooth(12, 34, y) - 9.0 * smooth(46, 105, y)


def height(x, y):
    x, y = np.asarray(x, np.float64), np.asarray(y, np.float64)
    r = np.hypot(x, y)
    h = 0.10 * fbm(x * 0.35, y * 0.35, octaves=4) * smooth(1, 6, r) + 0.55 * fbm(x * 0.045, y * 0.045, octaves=3)
    # sanfter Abhang bis zum Strand, links steiler
    h = h - 14.6 * smooth(6, 128, y + 0.12 * -x) ** 1.05
    # Terrasse des Hofs und leichter Rücken rechts
    farm = np.exp(-(((x - 14) / 18) ** 2 + ((y - 42) / 12) ** 2) ** 2)
    h = h * (1 - farm) + (-0.75 + 0.05 * fbm(x * 0.3, y * 0.3, octaves=3)) * farm
    h = h + 7.5 * smooth(20, 75, x) * smooth(15, 60, y) * (1 + 0.25 * fbm(x * 0.03, y * 0.03, octaves=4))
    # Weg leicht eingetieft
    d = np.abs(x - path_x(y))
    h = h - 0.13 * smooth(1.5, 0.7, d) * smooth(120, 90, y)
    # Bucht: Ufer in weitem Bogen, danach fällt der Grund ab
    shore = 118 + 0.0042 * (x + 25) ** 2 + 9 * fbm(x * 0.012, x * 0.0 + 3, octaves=3)
    h = np.where(y > shore - 14, h * (1 - smooth(shore - 14, shore + 2, y)) + (SEA + 0.02) * smooth(shore - 14, shore + 2, y), h)
    h = h - 9 * smooth(shore, shore + 90, y)
    # Vorgebirge rechts hinter der Bucht, Berge und eine Insel in der Ferne
    m = fbm(x * 0.0042, y * 0.0042, octaves=7, gain=0.52)
    cape = smooth(120, 520, x - (y - 420) * 0.10) * smooth(210, 430, y) * smooth(1500, 900, y)
    h = h + cape * (62 + 78 * np.abs(m) + 34 * m)
    ridge = np.maximum(1 - np.abs(fbm(x * 0.00055, y * 0.00055 + 5, octaves=5, gain=0.42)), 0)
    far = smooth(2600, 4600, y) * smooth(9000, 6500, y) * smooth(-2300, 1700, x + 0.12 * (y - 4000))
    h = h + far * (ridge ** 1.7 * 560 - 90)
    isle = np.exp(-(((x + 1450) / 420) ** 2 + ((y - 2900) / 300) ** 2))
    h = h + isle * (150 + 60 * m)
    return h


def ground(x, y):
    return float(height(np.array([x]), np.array([y]))[0])


# ------------------------------------------------------------------ Blender-Helfer
def lin(c):
    return tuple(((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92 for v in c) + (1.0,)


def link(ob, col=None):
    (col or bpy.context.scene.collection).objects.link(ob)
    return ob


def mesh(name, v, f, mats, col=None, smooth_=True, mat_index=None):
    me = bpy.data.meshes.new(name)
    v = np.asarray(v, np.float32)
    f = np.asarray(f, np.int32)
    k = f.shape[1]
    me.vertices.add(len(v))
    me.vertices.foreach_set("co", v.ravel())
    me.loops.add(f.size)
    me.loops.foreach_set("vertex_index", f.ravel())
    me.polygons.add(len(f))
    me.polygons.foreach_set("loop_start", np.arange(len(f), dtype=np.int32) * k)
    me.polygons.foreach_set("use_smooth", np.full(len(f), smooth_))
    for m in mats if isinstance(mats, (list, tuple)) else [mats]:
        me.materials.append(m)
    if mat_index is not None:
        me.polygons.foreach_set("material_index", np.asarray(mat_index, np.int32))
    me.update(calc_edges=True)
    return link(bpy.data.objects.new(name, me), col)


def attribute(ob, name, values):
    a = ob.data.attributes.new(name, "FLOAT", "POINT")
    a.data.foreach_set("value", np.asarray(values, np.float32))


def collection(name):
    """Sammlung, die nur als Vorlage für Instanzen dient."""
    return bpy.data.collections.new(name)


def put(col, x, y, z, turn=0.0, s=1.0, tilt=(0.0, 0.0)):
    e = bpy.data.objects.new(col.name + "_i", None)
    e.instance_type = "COLLECTION"
    e.instance_collection = col
    e.location, e.rotation_euler, e.scale = (x, y, z), (tilt[0], tilt[1], turn), (s, s, s)
    return link(e)


def scatter(ob, col, density, scale=(0.8, 1.2), attr=None, seed=0, tilt=0.18, along=0.0, keep=False):
    """Verteilt die Objekte einer Sammlung zufällig auf den Flächen von ob. along = Ausrichtung nach der Flächennormale."""
    g = bpy.data.node_groups.new("scatter", "GeometryNodeTree")
    g.interface.new_socket("Geometry", in_out="INPUT", socket_type="NodeSocketGeometry")
    g.interface.new_socket("Geometry", in_out="OUTPUT", socket_type="NodeSocketGeometry")
    n, l = g.nodes, g.links
    gi, go = n.new("NodeGroupInput"), n.new("NodeGroupOutput")
    dist = n.new("GeometryNodeDistributePointsOnFaces")
    dist.inputs["Seed"].default_value = seed
    l.new(gi.outputs[0], dist.inputs["Mesh"])
    if attr:
        a = n.new("GeometryNodeInputNamedAttribute")
        a.data_type = "FLOAT"
        a.inputs["Name"].default_value = attr
        mul = n.new("ShaderNodeMath")
        mul.operation = "MULTIPLY"
        mul.inputs[1].default_value = density
        l.new(a.outputs["Attribute"], mul.inputs[0])
        l.new(mul.outputs[0], dist.inputs["Density"])
    else:
        dist.inputs["Density"].default_value = density
    info = n.new("GeometryNodeCollectionInfo")
    info.inputs["Collection"].default_value = col
    info.inputs["Separate Children"].default_value = True
    info.inputs["Reset Children"].default_value = True
    inst = n.new("GeometryNodeInstanceOnPoints")
    inst.inputs["Pick Instance"].default_value = True
    l.new(dist.outputs["Points"], inst.inputs["Points"])
    l.new(info.outputs[0], inst.inputs["Instance"])
    rnd = n.new("FunctionNodeRandomValue")
    rnd.data_type = "FLOAT_VECTOR"
    rnd.inputs[0].default_value, rnd.inputs[1].default_value = (-tilt, -tilt, 0), (tilt, tilt, math.tau)
    rnd.inputs["Seed"].default_value = seed + 1
    if along > 0:
        # auf die Fläche gestellt, dann um die eigene Achse gedreht
        e2r = n.new("FunctionNodeEulerToRotation")
        l.new(rnd.outputs[0], e2r.inputs[0])
        rot = n.new("FunctionNodeRotateRotation")
        rot.rotation_space = "LOCAL"
        l.new(dist.outputs["Rotation"], rot.inputs[0])
        l.new(e2r.outputs[0], rot.inputs[1])
        l.new(rot.outputs[0], inst.inputs["Rotation"])
    else:
        l.new(rnd.outputs[0], inst.inputs["Rotation"])
    size = n.new("FunctionNodeRandomValue")
    size.data_type = "FLOAT"
    size.inputs[0].default_value, size.inputs[1].default_value = scale
    size.inputs["Seed"].default_value = seed + 2
    l.new(size.outputs[0], inst.inputs["Scale"])
    if keep:
        join = n.new("GeometryNodeJoinGeometry")
        l.new(inst.outputs[0], join.inputs[0])
        l.new(gi.outputs[0], join.inputs[0])
        l.new(join.outputs[0], go.inputs[0])
    else:
        l.new(inst.outputs[0], go.inputs[0])
    if not keep and ob.name.startswith("land"):
        ob = link(ob.copy())                                  # die Vorlage selbst bleibt sichtbar
        ob.modifiers.clear()
    m = ob.modifiers.new("scatter", "NODES")
    m.node_group = g


# ------------------------------------------------------------------ Materialien
class Mat:
    """Kleiner Baukasten für Knotenmaterialien."""

    def __init__(self, name, color=(0.5, 0.5, 0.5), rough=0.85, spec=0.3):
        self.m = bpy.data.materials.new(name)
        self.m.use_nodes = True
        self.n, self.l = self.m.node_tree.nodes, self.m.node_tree.links
        self.bs = self.n["Principled BSDF"]
        self.bs.inputs["Base Color"].default_value = lin(color)
        self.bs.inputs["Roughness"].default_value = rough
        self.bs.inputs["Specular IOR Level"].default_value = spec
        self.geo = self.n.new("ShaderNodeNewGeometry")
        self.info = self.n.new("ShaderNodeObjectInfo")
        self.height = None

    def noise(self, scale, detail=6, rough=0.55, stretch=(1, 1, 1), local=False, distortion=0.0):
        t = self.n.new("ShaderNodeTexNoise")
        t.inputs["Scale"].default_value, t.inputs["Detail"].default_value, t.inputs["Roughness"].default_value = scale, detail, rough
        t.inputs["Distortion"].default_value = distortion
        src = self.geo.outputs["Position"]
        if local:
            src = self.n.new("ShaderNodeTexCoord").outputs["Object"]
        mp = self.n.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = stretch
        self.l.new(src, mp.inputs[0])
        self.l.new(mp.outputs[0], t.inputs["Vector"])
        return t.outputs["Fac"]

    def ramp(self, fac, stops):
        r = self.n.new("ShaderNodeValToRGB")
        e = r.color_ramp.elements
        while len(e) > 1:
            e.remove(e[-1])
        e[0].position, e[0].color = stops[0][0], lin(stops[0][1])
        for p, c in stops[1:]:
            e.new(p).color = lin(c)
        self.l.new(fac, r.inputs[0])
        return r.outputs[0]

    def span(self, v, a, b, lo=0.0, hi=1.0):
        r = self.n.new("ShaderNodeMapRange")
        r.interpolation_type = "SMOOTHSTEP"
        for k, x in zip((1, 2, 3, 4), (a, b, lo, hi)):
            r.inputs[k].default_value = x
        self.l.new(v, r.inputs[0])
        return r.outputs[0]

    def math(self, op, a, b):
        r = self.n.new("ShaderNodeMath")
        r.operation = op
        for i, v in enumerate((a, b)):
            if isinstance(v, (int, float)):
                r.inputs[i].default_value = v
            else:
                self.l.new(v, r.inputs[i])
        return r.outputs[0]

    def mix(self, fac, a, b, blend="MIX"):
        r = self.n.new("ShaderNodeMix")
        r.data_type, r.blend_type = "RGBA", blend
        for i, v in ((0, fac), (6, a), (7, b)):
            if isinstance(v, (int, float)):
                r.inputs[i].default_value = v
            elif isinstance(v, tuple):
                r.inputs[i].default_value = lin(v)
            else:
                self.l.new(v, r.inputs[i])
        return r.outputs[2]

    def attr(self, name):
        a = self.n.new("ShaderNodeAttribute")
        a.attribute_name = name
        return a.outputs["Fac"]

    def color(self, c):
        self.l.new(c, self.bs.inputs["Base Color"])
        self.last = c
        return self

    def bump(self, h, strength=0.5, dist=0.02):
        b = self.n.new("ShaderNodeBump")
        b.inputs["Strength"].default_value, b.inputs["Distance"].default_value = strength, dist
        self.l.new(h, b.inputs["Height"])
        self.l.new(b.outputs[0], self.bs.inputs["Normal"])
        return self

    def leafy(self, amount=0.45, warm=(1.25, 1.12, 0.55)):
        """Blätter und Halme lassen Gegenlicht durch."""
        t = self.n.new("ShaderNodeBsdfTranslucent")
        c = self.n.new("ShaderNodeMix")
        c.data_type, c.blend_type = "RGBA", "MULTIPLY"
        c.inputs[0].default_value = 1.0
        self.l.new(self.last, c.inputs[6])
        c.inputs[7].default_value = (*warm, 1)
        self.l.new(c.outputs[2], t.inputs[0])
        s = self.n.new("ShaderNodeMixShader")
        s.inputs[0].default_value = amount
        self.l.new(self.bs.outputs[0], s.inputs[1])
        self.l.new(t.outputs[0], s.inputs[2])
        self.l.new(s.outputs[0], self.n["Material Output"].inputs[0])
        return self


def leaf_mat(name, stops, amount=0.45, tip=None, rough=0.6):
    """Farbe je Halm oder Blatt verschieden; tip = Farbe zur Spitze hin (Attribut t)."""
    k = Mat(name, rough=rough, spec=0.35)
    r = k.n.new("ShaderNodeMath")
    r.operation = "FRACT"
    s = k.math("ADD", k.info.outputs["Random"], k.geo.outputs["Random Per Island"])
    k.l.new(s, r.inputs[0])
    c = k.ramp(r.outputs[0], stops)
    if tip:
        c = k.mix(k.span(k.attr("t"), 0.35, 1.0), c, tip)
    c = k.mix(k.span(k.attr("t"), 0.45, 0.0, 0.0, 0.55), c, (0.10, 0.10, 0.04))
    return k.color(c).leafy(amount).m


MATS = {}


def materials():
    M = MATS
    M["grass"] = leaf_mat("grass", [(0, (0.24, 0.36, 0.11)), (0.5, (0.36, 0.46, 0.16)), (0.82, (0.54, 0.55, 0.25)), (1, (0.74, 0.65, 0.40))], 0.5, (0.58, 0.58, 0.28))
    M["straw_grass"] = leaf_mat("straw_grass", [(0, (0.72, 0.60, 0.34)), (1, (0.86, 0.75, 0.50))], 0.45)
    M["wheat"] = leaf_mat("wheat", [(0, (0.78, 0.58, 0.26)), (0.5, (0.86, 0.68, 0.34)), (1, (0.92, 0.78, 0.46))], 0.40)
    M["poppy"] = leaf_mat("poppy", [(0, (0.80, 0.10, 0.05)), (1, (0.90, 0.20, 0.07))], 0.6)
    M["daisy"] = leaf_mat("daisy", [(0, (0.92, 0.90, 0.84)), (1, (0.98, 0.95, 0.86))], 0.4)
    M["lavender"] = leaf_mat("lavender", [(0, (0.42, 0.30, 0.62)), (1, (0.60, 0.44, 0.78))], 0.4)
    M["olive"] = leaf_mat("olive", [(0, (0.25, 0.31, 0.17)), (0.6, (0.40, 0.45, 0.29)), (1, (0.62, 0.66, 0.52))], 0.32, rough=0.42)
    M["needle"] = leaf_mat("needle", [(0, (0.12, 0.20, 0.07)), (0.7, (0.21, 0.30, 0.10)), (1, (0.34, 0.40, 0.15))], 0.3)
    M["cypress"] = leaf_mat("cypress", [(0, (0.07, 0.13, 0.05)), (1, (0.18, 0.25, 0.09))], 0.25)
    M["shrub"] = leaf_mat("shrub", [(0, (0.18, 0.25, 0.09)), (0.6, (0.32, 0.38, 0.15)), (1, (0.48, 0.48, 0.22))], 0.35)
    M["thatch"] = leaf_mat("thatch", [(0, (0.42, 0.33, 0.20)), (0.5, (0.60, 0.48, 0.29)), (1, (0.76, 0.63, 0.40))], 0.12, rough=0.9)

    t = M["thatch"].node_tree
    k = Mat.__new__(Mat)
    k.m, k.n, k.l, k.bs = M["thatch"], t.nodes, t.links, t.nodes["Principled BSDF"]
    k.geo = k.n.new("ShaderNodeNewGeometry")
    old = k.bs.inputs["Base Color"].links[0].from_socket
    k.l.new(k.mix(k.span(k.noise(0.8, 8, 0.7, (1.6, 1, 0.5)), 0.42, 0.66, 0, 0.75), old, (0.34, 0.30, 0.24)), k.bs.inputs["Base Color"])

    k = Mat("bark", rough=0.95)
    t = k.noise(9, 9, 0.65, (3.2, 3.2, 0.5), True, 0.6)
    k.color(k.ramp(t, [(0.28, (0.17, 0.12, 0.08)), (0.55, (0.38, 0.30, 0.22)), (0.8, (0.56, 0.48, 0.38))])).bump(t, 1.0, 0.05)
    M["bark"] = k.m

    k = Mat("stone", rough=0.92)
    t = k.noise(5, 9, 0.65, local=False)
    c = k.ramp(k.info.outputs["Random"], [(0, (0.42, 0.37, 0.30)), (0.4, (0.60, 0.54, 0.44)), (0.75, (0.70, 0.63, 0.51)), (1, (0.50, 0.42, 0.33))])
    c = k.mix(k.span(t, 0.40, 0.72), c, (0.33, 0.29, 0.23))
    c = k.mix(k.span(k.noise(2.2, 8, 0.7), 0.60, 0.70, 0, 0.7), c, (0.62, 0.58, 0.36))      # Flechten
    k.color(c).bump(t, 0.9, 0.03)
    M["stone"] = k.m

    k = Mat("daub", rough=0.96)
    t = k.noise(3, 10, 0.68)
    c = k.ramp(t, [(0.30, (0.52, 0.42, 0.30)), (0.52, (0.76, 0.66, 0.50)), (0.75, (0.88, 0.80, 0.66))])
    k.color(c).bump(t, 0.8, 0.03)
    M["daub"] = k.m

    k = Mat("wood", rough=0.85)
    t = k.noise(8, 8, 0.6, (5, 5, 0.4), True)
    k.color(k.ramp(t, [(0.3, (0.20, 0.13, 0.08)), (0.7, (0.46, 0.34, 0.22))])).bump(t, 0.7, 0.015)
    M["wood"] = k.m

    k = Mat("skin", (0.62, 0.40, 0.27), 0.55, 0.35)
    k.bs.inputs["Subsurface Weight"].default_value = 0.12
    k.bs.inputs["Subsurface Radius"].default_value = (0.02, 0.008, 0.004)
    M["skin"] = k.m
    M["hair"] = Mat("hair", (0.12, 0.08, 0.05), 0.6).m
    for name, col in (("linen", (0.80, 0.73, 0.58)), ("rust", (0.52, 0.29, 0.19)), ("blue", (0.36, 0.39, 0.42)), ("ochre", (0.70, 0.50, 0.24)), ("brown", (0.36, 0.25, 0.17))):
        k = Mat(name, col, 0.95, 0.15)
        t = k.noise(3.0, 6, 0.6, local=True)
        weave = k.math("ADD", k.math("MULTIPLY", k.noise(260, 2, 0.5, local=True), 0.12), k.noise(17, 5, 0.6, (1, 1, 0.22), True, 0.8))
        k.color(k.mix(k.span(t, 0.35, 0.75, 0.0, 0.45), col, tuple(v * 0.62 for v in col))).bump(weave, 0.9, 0.035)
        k.bs.inputs["Sheen Weight"].default_value = 0.08
        M[name] = k.m
    k = Mat("wool", (0.80, 0.74, 0.62), 1.0, 0.05)
    c = k.ramp(k.info.outputs["Random"], [(0, (0.88, 0.81, 0.69)), (0.5, (0.93, 0.88, 0.77)), (1, (0.97, 0.93, 0.84))])
    k.color(c)
    k.bs.inputs["Sheen Weight"].default_value = 0.5
    k.leafy(0.45, (1.1, 1.0, 0.85))
    M["wool"] = k.m
    k = Mat("face", (0.50, 0.40, 0.31), 0.85)
    M["face"] = k.m
    k = Mat("cattle", rough=0.75, spec=0.25)
    t = k.noise(1.6, 6, 0.6, local=True)
    fur = k.noise(60, 4, 0.7, (1, 0.25, 0.25), True)
    c = k.ramp(t, [(0.32, (0.50, 0.46, 0.41)), (0.62, (0.80, 0.76, 0.69))])
    k.color(k.mix(k.span(fur, 0.3, 0.8, 0, 0.3), c, (0.42, 0.37, 0.31))).bump(fur, 0.35, 0.006)
    k.bs.inputs["Sheen Weight"].default_value = 0.3
    M["cattle"] = k.m
    k = Mat("donkey", rough=0.8, spec=0.2)
    fur = k.noise(60, 4, 0.7, (1, 0.25, 0.25), True)
    k.color(k.ramp(fur, [(0.3, (0.27, 0.22, 0.18)), (0.8, (0.45, 0.38, 0.32))])).bump(fur, 0.35, 0.006)
    M["donkey"] = k.m
    M["horn"] = Mat("horn", (0.55, 0.47, 0.36), 0.35, 0.5).m
    M["dark"] = Mat("dark", (0.045, 0.035, 0.03), 0.9).m
    M["iron"] = Mat("iron", (0.30, 0.29, 0.28), 0.4, 0.6).m
    M["clay"] = Mat("clay", (0.62, 0.34, 0.20), 0.8).m
    M["sail"] = Mat("sail", (0.84, 0.72, 0.54), 0.9).m
    land_material()
    sea_material()


def land_material():
    k = Mat("land", rough=0.97, spec=0.2)
    a, b, c3 = k.noise(0.16, 8, 0.6), k.noise(1.4, 8, 0.62), k.noise(26, 6, 0.6)
    pos = k.n.new("ShaderNodeSeparateXYZ")
    k.l.new(k.geo.outputs["Position"], pos.inputs[0])
    nor = k.n.new("ShaderNodeSeparateXYZ")
    k.l.new(k.geo.outputs["Normal"], nor.inputs[0])
    turf = k.ramp(k.math("ADD", k.math("MULTIPLY", a, 0.55), k.math("MULTIPLY", b, 0.45)),
                  [(0.32, (0.27, 0.29, 0.12)), (0.50, (0.42, 0.40, 0.18)), (0.66, (0.62, 0.53, 0.29)), (0.8, (0.70, 0.60, 0.38))])
    soil = k.ramp(k.math("ADD", k.math("MULTIPLY", b, 0.5), k.math("MULTIPLY", c3, 0.5)), [(0.35, (0.38, 0.27, 0.17)), (0.65, (0.66, 0.51, 0.35))])
    col = k.mix(k.attr("bare"), turf, soil)
    # Ferne: Macchia als dunkle Flecken auf hellem Kalk
    maquis = k.ramp(k.noise(0.035, 12, 0.72), [(0.40, (0.17, 0.22, 0.10)), (0.52, (0.33, 0.35, 0.17)), (0.64, (0.62, 0.55, 0.40))])
    dist = k.n.new("ShaderNodeCameraData").outputs["View Distance"]
    col = k.mix(k.span(dist, 90, 260), col, maquis)
    rock = k.ramp(k.noise(0.09, 12, 0.7, (1, 1, 3.2)), [(0.35, (0.40, 0.34, 0.27)), (0.65, (0.76, 0.69, 0.57))])
    col = k.mix(k.span(nor.outputs["Z"], 0.83, 0.66), col, rock)
    sand = k.ramp(k.math("ADD", k.math("MULTIPLY", b, 0.6), k.math("MULTIPLY", c3, 0.4)), [(0.35, (0.66, 0.54, 0.38)), (0.65, (0.86, 0.76, 0.58))])
    beach = k.math("ADD", k.math("ADD", pos.outputs["Z"], k.math("MULTIPLY", a, 1.6)), k.span(dist, 250, 600, 0, 5))
    col = k.mix(k.span(beach, SEA + 2.9, SEA + 1.7), col, sand)
    col = k.mix(k.span(pos.outputs["Z"], SEA + 0.28, SEA + 0.08), col, (0.42, 0.33, 0.23))
    k.color(col).bump(k.math("ADD", c3, k.math("MULTIPLY", b, 2.0)), 0.8, 0.04)
    MATS["land"] = k.m


def sea_material():
    k = Mat("sea", (0.02, 0.10, 0.14), 0.06, 0.5)
    k.bs.inputs["IOR"].default_value = 1.33
    depth = k.attr("depth")
    c = k.ramp(depth, [(0.0, (0.36, 0.60, 0.56)), (0.10, (0.12, 0.44, 0.47)), (0.35, (0.045, 0.24, 0.33)), (1.0, (0.02, 0.12, 0.21))])
    foam = k.math("MULTIPLY", k.span(k.noise(0.9, 9, 0.7, (0.55, 1.6, 1)), 0.44, 0.56), k.attr("foam"))
    k.color(k.mix(foam, c, (0.93, 0.93, 0.90)))
    k.l.new(k.math("ADD", 0.07, k.math("MULTIPLY", foam, 0.8)), k.bs.inputs["Roughness"])
    waves = k.math("ADD", k.noise(0.55, 10, 0.62, (0.45, 1.5, 1)), k.math("MULTIPLY", k.noise(0.06, 5, 0.5, (0.4, 1.6, 1)), 2.4))
    k.bump(waves, 0.42, 0.55)
    MATS["sea"] = k.m


# ------------------------------------------------------------------ Körper aus Abstandsfeldern
def capsule(p, a, b, ra, rb):
    a, b = np.asarray(a, float), np.asarray(b, float)
    ab = b - a
    t = np.clip(((p - a) @ ab) / max(ab @ ab, 1e-9), 0, 1)
    return np.linalg.norm(p - a - t[..., None] * ab, axis=-1) - (ra + (rb - ra) * t)


def ellipsoid(p, c, r, turn=0.0):
    """turn dreht um die Querachse (y)."""
    q = p - np.asarray(c, float)
    if turn:
        co, si = math.cos(turn), math.sin(turn)
        q = np.stack([q[..., 0] * co - q[..., 2] * si, q[..., 1], q[..., 0] * si + q[..., 2] * co], -1)
    r = np.asarray(r, float)
    k0, k1 = np.linalg.norm(q / r, axis=-1), np.linalg.norm(q / (r * r), axis=-1)
    return k0 * (k0 - 1) / np.maximum(k1, 1e-9)


def body(name, parts, res, soft, mat, col, move=None):
    """parts: ("c", a, b, ra, rb) oder ("e", Mitte, Radien[, Drehung]); soft = Weichheit der Übergänge in Metern."""
    lo, hi = np.full(3, 1e9), np.full(3, -1e9)
    for q in parts:
        ends = [(np.array(q[1]), q[3]), (np.array(q[2]), q[4])] if q[0] == "c" else [(np.array(q[1]), max(q[2]))]
        for c, r in ends:
            lo, hi = np.minimum(lo, c - r), np.maximum(hi, c + r)
    lo, hi = lo - 4 * res - soft, hi + 4 * res + soft
    ax = [np.arange(lo[i], hi[i], res) for i in range(3)]
    p = np.stack(np.meshgrid(*ax, indexing="ij"), -1).astype(np.float32)
    acc = np.zeros(p.shape[:3], np.float32)
    for q in parts:
        d = capsule(p, *q[1:]) if q[0] == "c" else ellipsoid(p, *q[1:])
        acc += np.exp(-np.clip(d / soft, -40, 40))
    d = -soft * np.log(np.maximum(acc, 1e-30))
    v, f, _, _ = measure.marching_cubes(d, 0.0, spacing=(res,) * 3)
    v = v + lo
    if move is not None:
        v = move(v)
    return mesh(name, v, f[:, ::-1], MATS[mat], col)


def tube(name, pts, radii, mat, col, seg=10):
    """Schlauch entlang eines Linienzugs, für Hörner, Seile, Stiele und Äste."""
    pts = np.asarray(pts, float)
    radii = np.broadcast_to(np.asarray(radii, float), len(pts))
    v, f = [], []
    n = len(pts)
    for i in range(n):
        d = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
        d /= np.linalg.norm(d) + 1e-9
        u = np.cross(d, (0.31, 0.87, 0.4) if abs(d[2]) > 0.9 else (0, 0, 1))
        u /= np.linalg.norm(u)
        w = np.cross(d, u)
        for k in range(seg):
            a = k / seg * math.tau
            v.append(pts[i] + radii[i] * (math.cos(a) * u + math.sin(a) * w))
    for i in range(n - 1):
        for k in range(seg):
            a, b = i * seg + k, i * seg + (k + 1) % seg
            f.append((a, b, b + seg, a + seg))
    return mesh(name, v, f, MATS[mat], col)


def bezier(a, b, c, n=10):
    a, b, c = (np.asarray(q, float) for q in (a, b, c))
    t = np.linspace(0, 1, n)[:, None]
    return (1 - t) ** 2 * a + 2 * t * (1 - t) * b + t * t * c


# ------------------------------------------------------------------ Pflanzen
def blades(name, count, spread, h, w, mat, col, rng, bend=0.35, seg=4, tuft=True):
    """Büschel gebogener Halme; Attribut t läuft vom Fuß (0) zur Spitze (1)."""
    v, f, ts = [], [], []
    for _ in range(count):
        a, d = rng.uniform(0, math.tau), spread * math.sqrt(rng.random())
        x, y = math.cos(a) * d, math.sin(a) * d
        lean = a + rng.uniform(-0.8, 0.8) if tuft else rng.uniform(0, math.tau)
        hh, ww, bb = h * rng.uniform(0.55, 1.15), w * rng.uniform(0.7, 1.3), bend * rng.uniform(0.3, 1.5)
        side = rng.uniform(0, math.tau)
        sx, sy = math.cos(side), math.sin(side)
        base = len(v)
        for i in range(seg + 1):
            t = i / seg
            out = bb * hh * t * t
            px, py, pz = x + math.cos(lean) * out, y + math.sin(lean) * out, hh * (t - 0.28 * bb * t * t)
            q = ww * (1 - t ** 1.8) * 0.5 + 0.0002
            v += [(px - sx * q, py - sy * q, pz), (px + sx * q, py + sy * q, pz)]
            ts += [t, t]
        f += [(base + 2 * i, base + 2 * i + 1, base + 2 * i + 3, base + 2 * i + 2) for i in range(seg)]
    ob = mesh(name, v, f, MATS[mat], col)
    attribute(ob, "t", ts)
    return ob


def wheat(name, count, spread, h, col, rng):
    """Weizen: Halm, zwei Blätter, nickende Ähre aus Körnern mit Grannen."""
    v, f, ts = [], [], []

    def strip(pts, w, side, t0=0.4, t1=1.0):
        base = len(v)
        n = len(pts)
        for i, p in enumerate(pts):
            q = (w if np.isscalar(w) else w[i]) * 0.5
            v.append(tuple(p - side * q))
            v.append(tuple(p + side * q))
            ts.extend([t0 + (t1 - t0) * i / (n - 1)] * 2)
        f.extend((base + 2 * i, base + 2 * i + 1, base + 2 * i + 3, base + 2 * i + 2) for i in range(n - 1))
    for _ in range(count):
        a, d = rng.uniform(0, math.tau), spread * math.sqrt(rng.random())
        foot = np.array([math.cos(a) * d, math.sin(a) * d, 0])
        hh = h * rng.uniform(0.86, 1.1)
        la = rng.gauss(0.6, 0.7)
        ld = np.array([math.cos(la), math.sin(la), 0])
        top = foot + ld * 0.10 * hh + np.array([0, 0, hh])
        side = np.array([-ld[1], ld[0], 0])
        strip(bezier(foot, foot + (0, 0, hh * 0.6), top, 5), 0.0042, side, 0.0, 0.8)
        for s in range(2):
            z = hh * rng.uniform(0.25, 0.65)
            b = rng.uniform(0, math.tau)
            o = np.array([math.cos(b), math.sin(b), 0])
            p = foot + ld * 0.1 * hh * (z / hh) ** 2 + np.array([0, 0, z])
            strip(bezier(p, p + o * 0.07 + (0, 0, 0.10), p + o * 0.19 + (0, 0, -0.02), 5), [0.004, 0.008, 0.008, 0.005, 0.0005], np.array([-o[1], o[0], 0.2]))
        ear = bezier(top, top + ld * 0.03 + (0, 0, 0.055), top + ld * 0.085 + (0, 0, 0.055), 9)
        for i in range(8):
            for q in range(3):
                b = q / 3 * math.tau + i * 1.1
                o = side * math.cos(b) + np.array([0, 0, 1]) * math.sin(b) * 0.6 + ld * 0.2 * math.sin(b)
                g0 = ear[i] + o * 0.003
                strip([g0, g0 + o * 0.0065 + (ear[i + 1] - ear[i]) * 0.8, g0 + o * 0.004 + (ear[i + 1] - ear[i]) * 1.7], [0.004, 0.0085, 0.001], np.cross(o, ld) + 1e-3, 0.8)
                if q != 1:
                    strip([g0, g0 + o * 0.022 + (ear[i + 1] - ear[i]) * 5.5], [0.0012, 0.0002], side, 0.9)
    ob = mesh(name, v, f, MATS["wheat"], col)
    attribute(ob, "t", ts)
    return ob


def flower(name, mat, petals, r, h, col, rng, cup=0.5, count=1):
    v, f, ts, idx = [], [], [], []
    for _ in range(count):
        x, y = rng.uniform(-0.05, 0.05) * (count > 1), rng.uniform(-0.05, 0.05) * (count > 1)
        hh = h * rng.uniform(0.75, 1.15)
        lx, ly = rng.uniform(-0.06, 0.06), rng.uniform(-0.06, 0.06)
        st = bezier((x, y, 0), (x, y, hh * 0.6), (x + lx, y + ly, hh), 5)
        for ang in (0, 1.57):
            b = len(v)
            for i, p in enumerate(st):
                o = np.array([math.cos(ang), math.sin(ang), 0]) * 0.0014
                v += [tuple(p - o), tuple(p + o)]
                ts += [i / 5] * 2
            for i in range(4):
                f.append((b + 2 * i, b + 2 * i + 1, b + 2 * i + 3, b + 2 * i + 2))
                idx.append(1)
        c = st[-1]
        for k in range(petals):
            a = k / petals * math.tau + rng.uniform(-0.15, 0.15)
            o, s = np.array([math.cos(a), math.sin(a), 0]), np.array([-math.sin(a), math.cos(a), 0])
            wide = r * math.pi / petals * (1.5 if petals < 8 else 0.9)
            b = len(v)
            for i, (d, w, z) in enumerate(((0.05, 0.25, 0), (0.5, 0.95, 0.35 * cup), (0.85, 1.0, 0.85 * cup), (1.0, 0.6, 1.1 * cup))):
                p = c + o * r * d + (0, 0, r * z)
                v += [tuple(p - s * wide * w), tuple(p + s * wide * w)]
                ts += [0.7, 0.7]
            for i in range(3):
                f.append((b + 2 * i, b + 2 * i + 1, b + 2 * i + 3, b + 2 * i + 2))
                idx.append(0)
        b = len(v)                                            # Blütenmitte
        for i in range(6):
            a = i / 6 * math.tau
            v.append((c[0] + math.cos(a) * r * 0.20, c[1] + math.sin(a) * r * 0.20, c[2] + r * 0.12))
            ts.append(0.7)
        f += [(b, b + 1, b + 2, b + 3), (b, b + 3, b + 4, b + 5)]
        idx += [2, 2]
    ob = mesh(name, v, f, [MATS[mat], MATS["grass"], MATS["dark" if mat == "poppy" else "wheat"]], col, True, idx)
    attribute(ob, "t", ts)
    return ob


def leaf_cloud(name, tips, count, size, aspect, mat, col, rng, r=(0.16, 0.12), up=0.2):
    """Einzelne, gefaltete Blätter um die Zweigspitzen."""
    g = np.random.default_rng(rng.randrange(1 << 30))
    tips = np.asarray(tips, float)
    k = g.integers(0, len(tips), count)
    c = tips[k] + g.normal(size=(count, 3)) * (r[0], r[0], r[1])
    d = g.normal(size=(count, 3)) + (0, 0, up)
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    s = np.cross(d, g.normal(size=(count, 3)))
    s /= np.linalg.norm(s, axis=1, keepdims=True)
    n = np.cross(d, s)
    L = (size * g.uniform(0.7, 1.3, count))[:, None]
    W = L * aspect * 0.5
    pts = np.stack([c, c + d * L * 0.5 + s * W + n * W * 0.4, c + d * L, c + d * L * 0.5 - s * W + n * W * 0.4], 1)
    f = np.arange(count * 4).reshape(-1, 4)
    ob = mesh(name, pts.reshape(-1, 3), f, MATS[mat], col, False)
    attribute(ob, "t", np.full(count * 4, 0.6))
    return ob


def branches(rng, start, direction, length, r, depth, fork, wander, lift, tips, tubes, shrink=0.72):
    p, d = np.array(start, float), np.array(direction, float)
    pts, rad = [p.copy()], [r]
    n = 7
    for i in range(n):
        d = d + np.array([rng.gauss(0, wander), rng.gauss(0, wander), rng.gauss(0, wander) + lift])
        d /= np.linalg.norm(d)
        p = p + d * length / n
        pts.append(p.copy())
        rad.append(r * (1 - 0.38 * (i + 1) / n))
    tubes.append((pts, rad))
    if depth <= 1:
        tips.extend(pts[3:])
    if depth == 0:
        return
    for k in range(fork):
        at = pts[-1] if k == 0 else pts[rng.randint(4, 6)]
        a = rng.uniform(0, math.tau)
        side = np.array([math.cos(a), math.sin(a), rng.uniform(-0.1, 0.5)])
        branches(rng, at, d * 0.75 + side * 0.75, length * shrink * rng.uniform(0.8, 1.15), rad[-1] * 0.78, depth - 1, fork, wander, lift, tips, tubes, shrink)


def olive_tree(name, seed, leaves=42000):
    """Alter Ölbaum: gedrehter, aufgerissener Stamm, silbriges Laub."""
    col, rng = collection(name), random.Random(seed)
    tips, tubes = [], []
    for k in range(3):
        a = k * 2.1 + rng.uniform(-0.3, 0.3)
        branches(rng, (math.cos(a) * 0.10, math.sin(a) * 0.10, 1.15), (math.cos(a) * 0.75, math.sin(a) * 0.75, 0.9), 1.25, 0.15, 3, 3, 0.16, 0.05, tips, tubes)
    parts = []
    for k in range(5):                                         # Stamm aus umeinander gewundenen Strängen
        a0, prev = k / 5 * math.tau, None
        for i in range(9):
            t = i / 8
            a = a0 + t * 1.5
            rr = 0.34 * (1 - t) ** 1.6 + 0.12
            q = (math.cos(a) * rr + 0.10 * math.sin(t * 3), math.sin(a) * rr, 1.35 * t - 0.1)
            if prev:
                parts.append(("c", prev, q, 0.17 * (1 - 0.45 * t), 0.165 * (1 - 0.45 * t)))
            prev = q
    body("trunk", parts, 0.022, 0.025, "bark", col, lambda v: v + 0.03 * np.stack([noise(v[:, 0] * 9, v[:, 1] * 9, v[:, 2] * 3 + q) for q in (0, 20, 40)], 1))
    for i, (p, r) in enumerate(tubes):
        tube("b%d" % i, p, r, "bark", col, 8)
    leaf_cloud("leaves", tips, leaves, 0.062, 0.24, "olive", col, rng, (0.17, 0.13))
    return col


def umbrella_pine(name, seed, h=11.0, leaves=60000):
    col, rng = collection(name), random.Random(seed)
    lean = rng.uniform(-0.9, 0.9)
    trunk = bezier((0, 0, -0.2), (lean * 0.2, 0, h * 0.5), (lean, 0, h * 0.80), 12)
    tube("trunk", trunk, np.linspace(0.30, 0.17, 12), "bark", col, 12)
    tips, tubes = [], []
    for k in range(9):
        a = k / 9 * math.tau + rng.uniform(-0.2, 0.2)
        branches(rng, trunk[-1 - (k % 3)], (math.cos(a), math.sin(a), 0.62), h * 0.23, 0.10, 2, 3, 0.10, 0.05, tips, tubes, 0.62)
    for i, (p, r) in enumerate(tubes):
        tube("b%d" % i, p, r, "bark", col, 6)
    tips = np.array(tips)
    # Dach flach zusammendrücken: oben gewölbt, unten fast eben
    top = trunk[-1] + (0, 0, h * 0.15)
    rr = np.hypot(tips[:, 0] - top[0], tips[:, 1] - top[1])
    tips[:, 2] = np.clip(tips[:, 2], top[2] - 0.6, top[2] + h * 0.09 - 0.05 * rr ** 1.6)
    leaf_cloud("needles", tips, leaves, 0.20, 0.10, "needle", col, rng, (0.34, 0.17), 0.8)
    return col


def cypress(name, seed, h=9.0, leaves=52000):
    col, rng = collection(name), random.Random(seed)
    tube("trunk", [(0, 0, -0.1), (0, 0, h * 0.7)], [0.14, 0.04], "bark", col)
    g = np.random.default_rng(seed)
    t = g.random(900) ** 0.9
    a = g.uniform(0, math.tau, 900)
    r = 0.62 * np.sin(np.pi * np.clip(0.14 + t * 0.84, 0, 1)) ** 0.75 * (0.82 + 0.25 * noise(a * 1.5, t * 14))
    tips = np.stack([np.cos(a) * r, np.sin(a) * r, 0.35 + t * h], 1)
    leaf_cloud("leaves", tips, leaves, 0.17, 0.16, "cypress", col, rng, (0.07, 0.16), 2.6)
    return col


def shrub(name, seed, r=0.7, leaves=9000, mat="shrub"):
    col, rng = collection(name), random.Random(seed)
    tips, tubes = [], []
    for k in range(7):
        a = k / 7 * math.tau
        branches(rng, (0, 0, 0), (math.cos(a) * 0.8, math.sin(a) * 0.8, 0.8), r * 0.75, 0.015, 1, 3, 0.2, 0.04, tips, tubes)
    leaf_cloud("leaves", tips, leaves, 0.045 if mat == "shrub" else 0.03, 0.5, mat, col, rng, (0.10 * r, 0.08 * r))
    return col


# ------------------------------------------------------------------ Tiere
def legs(parts, spots, foot, top, r, hoof=None):
    """Beine mit Knie; spots = [(x, y, Schritt)]"""
    for (x, y, st) in spots:
        back = x < 0
        knee = (x + st * 0.45 + (0.05 if not back else -0.07) * top, y, top * 0.50)
        parts += [("c", (x, y * 0.85, top), knee, r * 1.9, r * 0.98), ("c", knee, (x + st, y, foot), r * 0.92, r * 0.72), ("e", (x + st + r * 0.5, y, foot + 0.005), (r * 1.35, r * 1.05, r * 1.0))]


def sheep(name, grazing, seed):
    """Schaf, blickt nach +x."""
    col, rng = collection(name), random.Random(seed)
    top = 0.50
    head = (0.72, 0.03, 0.17) if grazing else (0.66, 0.02, 0.84)
    neck = (0.40, 0, 0.60)
    s = [rng.uniform(-0.07, 0.07) for _ in range(4)]
    skin = []
    legs(skin, [(0.30, 0.12, s[0]), (0.32, -0.12, s[1]), (-0.34, 0.13, s[2]), (-0.32, -0.13, s[3])], 0.03, top, 0.026)
    dx, dz = (0.09, -0.09) if grazing else (0.13, -0.07)
    skin += [("c", (head[0] - 0.03, head[1], head[2] + 0.03), (head[0] + dx, head[1], head[2] + dz), 0.078, 0.050), ("e", (head[0] + dx * 1.25, head[1], head[2] + dz * 1.2), (0.045, 0.042, 0.036))]
    ear = (head[0] - 0.05, head[1], head[2] + 0.05)
    for q in (-1, 1):
        skin.append(("c", ear, (ear[0] - 0.03, ear[1] + q * 0.215, ear[2] - 0.04), 0.034, 0.020))
        body("eye%d" % q, [("e", (head[0] + 0.035, head[1] + q * 0.066, head[2] + 0.028), (0.014, 0.010, 0.012))], 0.005, 0.004, "dark", col)
    body("skin", skin, 0.011, 0.012, "face", col)
    fleece = [("e", (0.0, 0, 0.66), (0.46, 0.215, 0.205)), ("e", (-0.30, 0, 0.65), (0.23, 0.215, 0.215)), ("e", (0.27, 0, 0.66), (0.21, 0.185, 0.215)),
              ("c", neck, (head[0] - 0.09, head[1], head[2] + 0.06), 0.135, 0.070), ("c", (-0.49, 0, 0.66), (-0.57, 0, 0.42), 0.042, 0.03)]
    for (x, y) in ((0.30, 0.12), (0.32, -0.12), (-0.34, 0.13), (-0.32, -0.13)):
        fleece.append(("c", (x, y, 0.54), (x, y, 0.40), 0.085, 0.045))

    def lumps(v):
        n = v - np.array([0, 0, 0.6])
        n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9
        d = 0.018 * noise(v[:, 0] * 22 + seed, v[:, 1] * 22, v[:, 2] * 22) + 0.014 * noise(v[:, 0] * 9, v[:, 1] * 9 + seed, v[:, 2] * 9)
        return v + n * d[:, None]
    coat = body("fleece", fleece, 0.014, 0.05, "wool", col, lumps)
    body("cap", [("e", (head[0] - 0.045, head[1], head[2] + 0.075), (0.075, 0.068, 0.045))], 0.011, 0.02, "wool", col, lumps)
    curls = collection(name + "_curls")
    for k in range(4):
        pts = [(0.012 * math.cos(a) * (1 - a / 16), 0.012 * math.sin(a) * (1 - a / 16), 0.0042 * a) for a in np.linspace(0, 8, 9)]
        tube("curl%d" % k, pts, np.linspace(0.0042, 0.0012, 9), "wool", curls, 4)
    scatter(coat, curls, 6500, (0.6, 1.25), seed=seed, tilt=0.8, along=1, keep=True)
    return col


def ox(name, seed, grazing=False, mat="cattle"):
    """Maremmana-Rind mit weit geschwungenen Hörnern, blickt nach +x."""
    col, rng = collection(name), random.Random(seed)
    s = [rng.uniform(-0.16, 0.16) for _ in range(4)]
    parts = [("e", (-0.05, 0, 1.02), (0.88, 0.36, 0.39)), ("e", (0.52, 0, 1.10), (0.38, 0.30, 0.42)), ("e", (-0.68, 0, 1.06), (0.33, 0.31, 0.33)), ("e", (0.0, 0, 0.86), (0.60, 0.33, 0.30))]
    legs(parts, [(0.55, 0.20, s[0]), (0.58, -0.20, s[1]), (-0.76, 0.22, s[2]), (-0.72, -0.22, s[3])], 0.05, 0.82, 0.062)
    head = np.array((1.42, 0.05, 0.62) if grazing else (1.30, 0.06, 1.34))
    parts += [("c", (0.62, 0, 1.20), head - (0.10, 0, 0), 0.30, 0.165), ("c", (0.66, 0, 0.92), (1.02, 0.02, 0.92 if not grazing else 0.70), 0.14, 0.08)]
    dr = np.array((0.20, 0.0, -0.36))
    parts += [("c", head, head + dr, 0.135, 0.085), ("e", tuple(head + dr * 1.08), (0.095, 0.09, 0.075))]
    for q in (-1, 1):
        parts.append(("c", tuple(head + (-0.06, q * 0.10, 0.05)), tuple(head + (-0.12, q * 0.33, 0.0)), 0.045, 0.03))
        base = head + (-0.02, q * 0.09, 0.12)
        tube("horn%d" % q, bezier(base, base + (0.02, q * 0.42, 0.02), base + (0.14, q * 0.46, 0.52), 14), np.linspace(0.042, 0.006, 14), "horn", col)
    body("ox", parts, 0.022, 0.045, mat, col, lambda v: v + 0.010 * np.stack([noise(v[:, 0] * 5, v[:, 1] * 5 + q, v[:, 2] * 5) for q in (0, 9, 18)], 1))
    tube("tail", bezier((-1.0, 0, 1.30), (-1.16, 0, 1.1), (-1.08, 0.03, 0.52), 9), np.linspace(0.035, 0.014, 9), mat, col)
    body("brush", [("e", (-1.07, 0.03, 0.42), (0.035, 0.035, 0.13))], 0.012, 0.01, "hair", col)
    return col


def donkey(name, seed):
    col, rng = collection(name), random.Random(seed)
    s = [rng.uniform(-0.12, 0.12) for _ in range(4)]
    parts = [("e", (0, 0, 0.84), (0.60, 0.24, 0.25)), ("e", (0.38, 0, 0.88), (0.24, 0.20, 0.27)), ("e", (-0.46, 0, 0.90), (0.24, 0.215, 0.24))]
    legs(parts, [(0.40, 0.13, s[0]), (0.42, -0.13, s[1]), (-0.52, 0.14, s[2]), (-0.50, -0.14, s[3])], 0.04, 0.68, 0.038)
    parts += [("c", (0.46, 0, 0.98), (0.80, 0, 1.24), 0.17, 0.10), ("c", (0.82, 0, 1.27), (1.06, 0, 1.02), 0.095, 0.06), ("e", (1.08, 0, 1.0), (0.065, 0.058, 0.055))]
    for q in (-1, 1):
        parts.append(("c", (0.78, q * 0.05, 1.33), (0.74, q * 0.13, 1.58), 0.035, 0.018))
    body("donkey", parts, 0.016, 0.03, "donkey", col)
    body("mane", [("c", (0.44, 0, 1.12), (0.76, 0, 1.36), 0.035, 0.03)], 0.012, 0.01, "hair", col)
    tube("tail", bezier((-0.68, 0, 1.0), (-0.80, 0, 0.9), (-0.76, 0, 0.45), 8), np.linspace(0.028, 0.02, 8), "donkey", col)
    for q in (-1, 1):                                         # Körbe
        body("basket%d" % q, [("c", (0.02, q * 0.36, 0.60), (0.02, q * 0.38, 0.92), 0.13, 0.17)], 0.016, 0.01, "wood", col)
        body("hay%d" % q, [("e", (0.02, q * 0.38, 1.05), (0.19, 0.17, 0.12))], 0.02, 0.02, "wheat", col)
    return col


def hen(name, seed):
    col = collection(name)
    body("hen", [("e", (0, 0, 0.17), (0.13, 0.085, 0.09)), ("c", (0.09, 0, 0.20), (0.14, 0, 0.32), 0.05, 0.03), ("c", (-0.10, 0, 0.20), (-0.20, 0, 0.31), 0.05, 0.02)], 0.008, 0.015,
         ("rust", "linen", "brown")[seed % 3], col)
    for q in (-1, 1):
        tube("leg%d" % q, [(0, q * 0.035, 0.1), (0.01, q * 0.035, 0)], 0.006, "ochre", col, 5)
    return col


# ------------------------------------------------------------------ Menschen
def person(name, pose, tunic, seed=0, hat=True, cloak=None, long=False):
    """Bauer in Tunika, blickt nach +x. pose: Gelenke in Metern, siehe POSES."""
    col = collection(name)
    P = {k: np.array(v, float) for k, v in POSES[pose].items()}
    hip, chest, head = P["hip"], P["chest"], P["head"]
    skin = [("c", chest + (head - chest) * 0.25, head - (head - chest) * 0.12, 0.062, 0.054), ("e", head, (0.088, 0.074, 0.112)), ("e", head + (0.022, 0, -0.055), (0.064, 0.054, 0.062)),
            ("e", head + (0.094, 0, -0.012), (0.018, 0.013, 0.022))]
    for q, s in ((-1, "r"), (1, "l")):
        sh = chest + (0, q * 0.185, 0.02)
        el, ha = P["el_" + s], P["ha_" + s]
        skin += [("c", sh, el, 0.054, 0.041), ("c", el, ha, 0.041, 0.026), ("e", ha + (ha - el) * 0.22, (0.046, 0.030, 0.052))]
        kn, fo = P["kn_" + s], P["fo_" + s]
        skin += [("c", hip + (0, q * 0.09, -0.05), kn, 0.082, 0.052), ("c", kn + (-0.012, 0, -0.10), fo + (-0.02, 0, 0.10), 0.054, 0.031), ("c", fo + (-0.03, 0, 0.035), fo + (0.13, q * 0.01, 0.022), 0.035, 0.025)]
    body("skin", skin, 0.010, 0.014, "skin", col)
    hem = P["hem"]
    ax = hem - hip
    r1 = 0.235 if not long else 0.27
    cloth = [("e", chest - (0, 0, 0.03), (0.106, 0.165, 0.150)), ("c", chest - (0, 0.11, 0.0), chest + (0, 0.11, 0.0), 0.082, 0.082),
             ("c", chest - (0, 0, 0.05), hip + (chest - hip) * 0.22, 0.128, 0.122), ("c", hip, hip + ax * 0.92, 0.152, r1 - 0.03),
             ("c", hip + (0, -0.05, 0), hem + (0.02, -0.07, 0.06), 0.13, 0.15), ("c", hip + (0, 0.05, 0), hem + (-0.02, 0.07, 0.06), 0.13, 0.15)]
    for q, s in ((-1, "r"), (1, "l")):
        sh, el = chest + (0, q * 0.17, 0.03), P["el_" + s]
        cloth.append(("c", sh, sh + (el - sh) * 0.62, 0.070, 0.078))
    zc = hip[2]

    def folds(v):
        below = np.clip((zc + 0.10 - v[:, 2]) / (zc - hem[2] + 0.1), 0, 1)
        c = hip + np.clip((v[:, 2] - hip[2]) / (hem[2] - hip[2] - 1e-6), 0, 1)[:, None] * ax
        a = np.arctan2(v[:, 1] - c[:, 1], v[:, 0] - c[:, 0])
        w = np.sin(a * 9 + 2.2 * noise(a * 1.3, v[:, 2] * 3 + seed)) + 0.5 * np.sin(a * 17 + seed)
        o = np.stack([np.cos(a), np.sin(a), a * 0], 1)
        v = v + o * (0.024 * below * w + 0.017 * (1 - below) * noise(v[:, 1] * 19 + 5 * v[:, 2] + seed, v[:, 2] * 5, v[:, 0] * 8) + 0.006 * noise(v[:, 1] * 45, v[:, 2] * 12 + seed, v[:, 0] * 45))[:, None]
        # Gürtel schnürt den Stoff ein
        cinch = np.exp(-((v[:, 2] - zc - 0.10) / 0.030) ** 2) if abs(chest[0] - hip[0]) < 0.2 else 0 * a
        v = v - o * (0.024 * cinch)[:, None]
        # Saum gerade abschneiden
        v[:, 2] = np.maximum(v[:, 2], hem[2] + 0.012 * np.sin(a * 5 + seed) + 0.01 * noise(a * 3, a * 0 + seed))
        return v
    body("tunic", cloth, 0.011, 0.028, tunic, col, folds)
    if cloak:
        back = [("c", chest + (-0.09, -0.13, 0.03), hip + (-0.17, -0.10, -0.25), 0.085, 0.10), ("c", chest + (-0.09, 0.13, 0.03), hip + (-0.17, 0.12, -0.25), 0.085, 0.10),
                ("c", chest + (-0.02, -0.17, 0.09), chest + (-0.02, 0.17, 0.09), 0.075, 0.075), ("c", chest + (-0.12, 0, 0), hip + (-0.2, 0, -0.28), 0.09, 0.12)]
        body("cloak", back, 0.012, 0.03, cloak, col, folds)
    f, d = np.array((1.0, 0, 0)), np.array((0, 0, 1.0))
    if abs(chest[0] - hip[0]) > 0.2:                          # gebückt: Gesicht zeigt schräg nach unten
        f, d = np.array((0.80, 0, -0.60)), np.array((0.60, 0, 0.80))
    for q in (-1, 1):
        body("eye%d" % q, [("e", head + f * 0.083 + d * 0.012 + (0, q * 0.030, 0), (0.009, 0.013, 0.007))], 0.004, 0.003, "dark", col)
        body("brow%d" % q, [("c", head + f * 0.090 + d * 0.031 + (0, q * 0.014, 0), head + f * 0.076 + d * 0.033 + (0, q * 0.050, 0), 0.007, 0.004)], 0.004, 0.004, "hair", col)
    if not long and tunic != "rust":
        body("beard", [("c", head + f * 0.070 - d * 0.075 - (0, 0.035, 0), head + f * 0.070 - d * 0.075 + (0, 0.035, 0), 0.030, 0.030), ("e", head + f * 0.066 - d * 0.105, (0.034, 0.036, 0.036)),
                       ("c", head + f * 0.045 - d * 0.07 - (0, 0.062, 0), head + f * 0.010 - (0, 0.076, 0), 0.020, 0.012), ("c", head + f * 0.045 - d * 0.07 + (0, 0.062, 0), head + f * 0.010 + (0, 0.076, 0), 0.020, 0.012)], 0.006, 0.010, "hair", col)
        body("nape", [("e", head - f * 0.050 - d * 0.02, (0.050, 0.070, 0.062))], 0.008, 0.01, "hair", col)
    elif hat:
        body("nape", [("e", head - f * 0.050 - d * 0.02, (0.050, 0.070, 0.062))], 0.008, 0.01, "hair", col)
    if long:
        body("bun", [("e", head - f * 0.12 + d * 0.02, (0.055, 0.055, 0.050))], 0.008, 0.01, "hair", col)
    up = head - chest
    up /= np.linalg.norm(up)
    if hat:                                                   # flacher Strohhut
        rot = Vector((0, 0, 1)).rotation_difference(Vector(up)).to_matrix()
        v, f = [], []
        prof = [(0.0, 0.105), (0.055, 0.10), (0.088, 0.055), (0.098, 0.018), (0.17, 0.006), (0.235, -0.022), (0.232, -0.030), (0.165, -0.004), (0.09, 0.004)]
        for i, (r, z) in enumerate(prof):
            for k in range(40):
                a = k / 40 * math.tau
                q = rot @ Vector((math.cos(a) * r, math.sin(a) * r, z + 0.012 * math.sin(a * 2 + seed) * (r > 0.15)))
                v.append(tuple(head + up * 0.045 + np.array(q)))
        for i in range(len(prof) - 1):
            f += [(i * 40 + k, i * 40 + (k + 1) % 40, i * 40 + 40 + (k + 1) % 40, i * 40 + 40 + k) for k in range(40)]
        ob = mesh("hat", v, f, MATS["thatch"], col)
        attribute(ob, "t", np.full(len(v), 0.9))
    else:
        body("hair", [("e", head + (-0.020, 0, 0.028), (0.094, 0.084, 0.100)), ("e", head + (-0.075, 0, -0.03), (0.055, 0.06, 0.06))], 0.009, 0.012, "hair", col)
    return col


def _pose(**k):
    base = dict(hip=(0, 0, 0.96), chest=(0.01, 0, 1.36), head=(0.035, 0, 1.64), el_r=(-0.02, -0.25, 1.12), el_l=(-0.02, 0.25, 1.12), ha_r=(0.08, -0.25, 0.88), ha_l=(0.08, 0.25, 0.88),
                kn_r=(0.05, -0.10, 0.50), kn_l=(-0.02, 0.10, 0.50), fo_r=(0.05, -0.11, 0), fo_l=(-0.05, 0.11, 0), hem=(0, 0, 0.50))
    base.update(k)
    return base


POSES = {
    "reap": _pose(hip=(-0.12, 0, 0.88), chest=(0.27, 0.02, 1.13), head=(0.50, 0.03, 1.25), el_r=(0.42, -0.30, 0.88), ha_r=(0.62, -0.18, 0.62), el_l=(0.46, 0.24, 0.90), ha_l=(0.72, 0.12, 0.74),
                  kn_r=(0.14, -0.13, 0.48), kn_l=(-0.12, 0.13, 0.46), fo_r=(0.12, -0.14, 0), fo_l=(-0.34, 0.14, 0.02), hem=(-0.10, 0, 0.46)),
    "stand": _pose(el_r=(0.12, -0.27, 1.16), ha_r=(0.32, -0.24, 1.22)),
    "carry": _pose(chest=(0.03, 0, 1.36), head=(0.07, 0, 1.63), el_r=(0.10, -0.36, 1.45), ha_r=(0.12, -0.33, 1.72), el_l=(-0.10, 0.27, 1.12), ha_l=(0.02, 0.30, 0.90),
                   kn_r=(0.20, -0.10, 0.52), fo_r=(0.30, -0.10, 0.02), kn_l=(-0.06, 0.10, 0.50), fo_l=(-0.32, 0.10, 0.06), hem=(0.01, 0, 0.48)),
    "bind": _pose(hip=(-0.16, 0, 0.82), chest=(0.20, 0, 1.02), head=(0.42, 0.02, 1.12), el_r=(0.34, -0.26, 0.76), ha_r=(0.52, -0.08, 0.52), el_l=(0.34, 0.26, 0.76), ha_l=(0.52, 0.10, 0.54),
                  kn_r=(0.16, -0.16, 0.44), kn_l=(0.14, 0.16, 0.44), fo_r=(0.02, -0.17, 0), fo_l=(-0.02, 0.17, 0), hem=(-0.06, 0, 0.44)),
    "woman": _pose(hem=(0, 0, 0.12), el_l=(0.02, 0.27, 1.12), ha_l=(0.20, 0.16, 1.02), el_r=(0.04, -0.27, 1.12), ha_r=(0.20, -0.12, 1.00)),
}


def sheaf(name, seed, h=0.95):
    """Zusammengebundene Garbe"""
    col, rng = collection(name), random.Random(seed)
    tmp = random.Random(seed)
    w = wheat("sheaf", 150, 0.16, h, col, tmp)
    co = np.empty(len(w.data.vertices) * 3, np.float32)
    w.data.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    pinch = 0.42 + 1.1 * np.abs(co[:, 2] / h - 0.48) ** 1.2 * 2
    co[:, 0] *= pinch
    co[:, 1] *= pinch
    w.data.vertices.foreach_set("co", co.ravel())
    tube("band", [(0.085 * math.cos(a), 0.085 * math.sin(a), h * 0.48) for a in np.linspace(0, math.tau, 20)], 0.016, "thatch", col, 6)
    return col


# ------------------------------------------------------------------ Hof
def stones(name, count=9):
    col = collection(name)
    for k in range(count):
        g = np.random.default_rng(k + 40)
        r = (0.5 * g.uniform(0.8, 1.2), 0.5 * g.uniform(0.7, 1.1), 0.5 * g.uniform(0.7, 1.0))
        u = np.array([(x, y, z) for x in np.linspace(-1, 1, 13) for y in np.linspace(-1, 1, 13) for z in np.linspace(-1, 1, 13)])
        import scipy.spatial as sp
        n = g.normal(size=(16, 3))
        n /= np.linalg.norm(n, axis=1, keepdims=True)
        keep = u[((u @ n.T) < g.uniform(0.85, 1.15, 16)).all(1) & (np.abs(u).max(1) < 0.95)]
        hull = sp.ConvexHull(keep)
        ob = mesh("stone%d" % k, keep * r, hull.simplices, MATS["stone"], col, True)
        b = ob.modifiers.new("r", "REMESH")
        b.mode, b.voxel_size = "VOXEL", 0.045
        s = ob.modifiers.new("s", "SMOOTH")
        s.iterations = 5
        t = bpy.data.textures.new("rough%d" % k, "CLOUDS")
        t.noise_scale = 0.22
        d = ob.modifiers.new("d", "DISPLACE")
        d.texture, d.strength = t, 0.12
        d.texture_coords = "LOCAL"
    return col


def stack(col, src, rng, a, b, h, thick, course=0.17, gap=None):
    """Mauer aus einzelnen Feldsteinen von a nach b (Fußpunkte); gap = [(von, bis, Höhe)] lässt Öffnungen frei."""
    a, b = np.array(a, float), np.array(b, float)
    L = np.linalg.norm(b - a)
    d = (b - a) / L
    turn = math.atan2(d[1], d[0])
    obs = list(src.objects)
    z = 0.0
    while z < h:
        c = course * rng.uniform(0.85, 1.15)
        u = -rng.uniform(0, 0.15)
        while u < L:
            w = c * rng.uniform(1.0, 2.3)
            m = u + w / 2
            if not any(g0 - w * 0.3 < m < g1 + w * 0.3 and z < gh for (g0, g1, gh) in (gap or [])):
                o = bpy.data.objects.new("st", rng.choice(obs).data)
                for md in rng.choice(obs).modifiers:
                    pass
                e = bpy.data.objects.new("st", None)
                p = a + d * m
                e = rng.choice(obs).copy()
                e.location = (p[0] + rng.uniform(-0.02, 0.02), p[1] + rng.uniform(-0.02, 0.02), a[2] + z + c / 2)
                e.rotation_euler = (rng.uniform(-0.08, 0.08), rng.uniform(-0.08, 0.08), turn + rng.choice((0, math.pi)) + rng.uniform(-0.06, 0.06))
                e.scale = (w * 1.12, thick * rng.uniform(1.0, 1.15), c * 1.22)
                bpy.data.objects.remove(o)
                col.objects.link(e)
            u += w
        z += c


def hut(name, w, d, h, rh, src, seed, straws, daub=False):
    """Bauernhaus mit Feldsteinwänden und dickem Strohdach; Mitte im Ursprung, Tür nach -y."""
    col, rng = collection(name), random.Random(seed)
    x, y = w / 2, d / 2
    door = (w * 0.40, w * 0.40 + 0.95, 1.85)
    core = 0.10 if not daub else -0.03
    box = lambda n, x0, y0, z0, x1, y1, z1, m: mesh(n, [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0), (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)],
                                                   [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], MATS[m], col, False)
    # Kern aus Lehmputz, zu beiden Seiten der Tür
    dx0, dx1 = -x + door[0], -x + door[1]
    for (a, b, z0, z1) in ((-x + core, dx0, 0, h), (dx1, x - core, 0, h), (dx0, dx1, door[2], h)):
        box("core", a, -y + core, z0, b, -y + core + 0.3, z1, "daub")
    box("core", -x + core, -y + core + 0.3, 0, x - core, y - core, h, "daub")
    box("inside", dx0 - 0.05, -y + 0.38, 0, dx1 + 0.05, -y + 0.42, door[2], "dark")
    v = [(-x + core, -y + core, h), (-x + core, y - core, h), (-x + core, 0, h + rh * 0.93), (x - core, -y + core, h), (x - core, y - core, h), (x - core, 0, h + rh * 0.93)]
    mesh("gable", v, [(0, 2, 1), (3, 4, 5)], MATS["daub"], col, False)
    if not daub:
        for (a, b, gap) in (((-x, -y), (x, -y), [door]), ((x, -y), (x, y), [(d * 0.45, d * 0.45 + 0.5, 1.75)]), ((-x, y), (-x, -y), [])):
            stack(col, src, rng, (*a, 0), (*b, 0), h, 0.26, 0.19, gap)
    else:
        stack(col, src, rng, (-x, -y, 0), (x, -y, 0), 0.5, 0.2, 0.18, [door])
        stack(col, src, rng, (x, -y, 0), (x, y, 0), 0.5, 0.2, 0.18)
        stack(col, src, rng, (-x, y, 0), (-x, -y, 0), 0.5, 0.2, 0.18)
    for (a, b) in ((dx0 - 0.08, dx0 + 0.05), (dx1 - 0.05, dx1 + 0.08)):
        box("post", a, -y - 0.12, 0, b, -y + 0.2, door[2], "wood")
    box("lintel", dx0 - 0.28, -y - 0.14, door[2], dx1 + 0.28, -y + 0.2, door[2] + 0.17, "wood")
    for k in range(5):                                        # halb offene Brettertür
        a = -0.95
        u0, u1 = 0.19 * k, 0.19 * k + 0.175
        p = [(dx1 + math.cos(a) * u * -1, -y - 0.05 + math.sin(a) * u * 1) for u in (u0, u1)]
        mesh("plank", [(p[0][0], p[0][1], 0.03), (p[1][0], p[1][1], 0.03), (p[1][0], p[1][1], 1.8 - 0.02 * (k % 2)), (p[0][0], p[0][1], 1.8)], [(0, 1, 2, 3)], MATS["wood"], col, False)
    # Dachstuhl schaut unter der Traufe hervor
    ov, eave = 0.55, 0.42
    slope = rh / y
    for i in range(int(w / 0.5) + 1):
        u = -x + 0.1 + (w - 0.2) * i / int(w / 0.5)
        for s in (-1, 1):
            tube("rafter", [(u, 0, h + rh), (u, s * (y + ov * 0.9), h - ov * 0.9 * slope)], 0.045, "wood", col, 7)
    tube("ridge", [(-x - eave, 0, h + rh + 0.02), (x + eave, 0, h + rh + 0.02)], 0.06, "wood", col, 8)
    # Strohdecke: unregelmäßige Fläche, dicht mit Halmen besteckt
    straw = collection(name + "_straw")
    for k in range(6):
        r2 = random.Random(k)
        blades("s%d" % k, 16, 0.05, 0.62, 0.010, "thatch", straw, r2, 0.10, 2)
    nx, ny = 60, 26
    for s in (-1, 1):
        v, f = [], []
        for j in range(ny + 1):
            for i in range(nx + 1):
                u = -x - eave + (w + 2 * eave) * i / nx
                t = j / ny
                q = t * (y + ov)
                z = h + rh + 0.20 - slope * q + 0.07 * float(noise(u * 1.3 + seed, q * 1.3)) - 0.16 * t ** 6 - 0.05 * math.sin(math.pi * i / nx)
                v.append((u, s * q, z))
        for j in range(ny):
            for i in range(nx):
                q = (j * (nx + 1) + i, j * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i)
                f.append(q if s < 0 else q[::-1])
        ob = mesh("thatch", v, f, MATS["thatch"], col)
        attribute(ob, "t", np.full(len(v), 0.35))
        # Halme liegen am Hang, die Spitzen zeigen zur Traufe
        thatch_straws(ob, straw, straws, math.atan(slope), s, seed)
        rim = [(p[0], p[1], p[2] - 0.12) for p in v[-(nx + 1):]]
        tube("rim", rim, 0.11, "thatch", col, 8)
    for q in range(9):
        u = -x + w * q / 8
        for s in (-1, 1):
            tube("cross", [(u - 0.25, -s * 0.32, h + rh + 0.14), (u + 0.25, s * 0.32, h + rh + 0.14 + 0.0)], 0.028, "wood", col, 6)
    return col


def thatch_straws(ob, col, density, pitch, s, seed):
    scatter(ob, col, density, (0.7, 1.15), seed=seed, tilt=0.0)
    n = ob.modifiers["scatter"].node_group.nodes
    l = ob.modifiers["scatter"].node_group.links
    for k in n:
        if k.bl_idname == "FunctionNodeRandomValue" and k.data_type == "FLOAT_VECTOR":
            # Halm (+z) kippt bis auf die Dachfläche: Richtung (0, s, -pitch) mit etwas Streuung
            a = math.pi / 2 + pitch - 0.10
            mid = -a if s > 0 else a
            k.inputs[0].default_value = (mid - 0.10, -0.16, 0.0)
            k.inputs[1].default_value = (mid + 0.10, 0.16, 0.0)
    join = n.new("GeometryNodeJoinGeometry")
    gi, go = next(k for k in n if k.bl_idname == "NodeGroupInput"), next(k for k in n if k.bl_idname == "NodeGroupOutput")
    src = go.inputs[0].links[0].from_socket
    l.new(src, join.inputs[0])
    l.new(gi.outputs[0], join.inputs[0])
    l.new(join.outputs[0], go.inputs[0])


def boat(name):
    """Fischerboot mit Rahsegel"""
    col = collection(name)
    v, f = [], []
    nx, ny = 24, 10
    for i in range(nx + 1):
        t = i / nx * 2 - 1
        wide = 1.15 * (1 - abs(t) ** 2.6)
        for j in range(ny + 1):
            a = j / ny * math.pi
            v.append((t * 4.2, math.cos(a) * wide, -math.sin(a) * 0.75 * (1 - abs(t) ** 4) + 0.75 + 0.75 * abs(t) ** 3))
    for i in range(nx):
        for j in range(ny):
            a = i * (ny + 1) + j
            f.append((a, a + 1, a + ny + 2, a + ny + 1))
    mesh("hull", v, f, MATS["wood"], col)
    tube("mast", [(0.4, 0, 0.2), (0.4, 0, 6.4)], 0.07, "wood", col)
    tube("yard", [(0.4, -2.6, 5.9), (0.4, 2.6, 5.9)], 0.05, "wood", col)
    v, f = [], []
    for j in range(13):
        for i in range(13):
            a, b = i / 12 * 2 - 1, j / 12
            v.append((0.45 + 0.75 * math.sin(math.pi * b) * (1 - a * a * 0.6), a * (2.5 - 0.2 * b), 5.85 - 4.2 * b))
    f = [(j * 13 + i, j * 13 + i + 1, j * 13 + i + 14, j * 13 + i + 13) for j in range(12) for i in range(12)]
    mesh("sail", v, f, MATS["sail"], col)
    return col


# ------------------------------------------------------------------ Szene
def terrain():
    """Netz in Ringen um den Betrachter: vorn Zentimeter, am Horizont Hunderte Meter."""
    rings = np.concatenate([np.linspace(0.8, 60, 900) ** 1.0, 60 * np.geomspace(1.0, 160, 700)[1:]])
    az = np.linspace(math.radians(-44), math.radians(44), 760)
    r, a = np.meshgrid(rings, az, indexing="ij")
    x, y = r * np.sin(a), r * np.cos(a) - 1.0
    z = height(x, y)
    # feine Unebenheit im Nahbereich
    z = z + 0.035 * fbm(x * 2.2, y * 2.2, octaves=4) * smooth(70, 30, r)
    v = np.stack([x, y, z], -1).reshape(-1, 3)
    n, m = r.shape
    i = np.arange((n - 1) * m).reshape(n - 1, m)[:, :-1].ravel()
    f = np.stack([i, i + m, i + m + 1, i + 1], 1)
    ob = mesh("land", v, f, MATS["land"])
    x, y, z, r = v[:, 0], v[:, 1], v[:, 2], r.ravel()
    d = np.abs(x - path_x(y) - 0.25 * noise(x * 0.9, y * 0.9))
    way = smooth(1.25, 0.75, d) * smooth(118, 95, y)
    farm = np.exp(-(((x - 15) / 9.5) ** 2 + ((y - 36.5) / 4.6) ** 2) ** 2)
    field = in_field(x, y)
    bare = np.clip(np.maximum(way, farm * 0.9) + 0.5 * field + 0.25 * noise(x * 1.8, y * 1.8), 0, 1)
    attribute(ob, "bare", bare)
    green = (1 - np.clip(way * 1.1 + farm, 0, 1)) * (1 - field) * smooth(SEA + 1.8, SEA + 3.2, z) * (0.45 + 0.55 * smooth(-0.5, 0.4, fbm(x * 0.35, y * 0.35, octaves=3)))
    grazed = np.exp(-(((x + 0.4) / 7.5) ** 2 + ((y - 15.8) / 4.2) ** 2) ** 2)
    attribute(ob, "short", green * grazed)
    green = green * (1 - grazed)
    attribute(ob, "near", green * smooth(17, 11, r))
    attribute(ob, "mid", green * smooth(9, 14, r) * smooth(48, 34, r))
    attribute(ob, "far", green * smooth(32, 46, r) * smooth(170, 120, r) * (r < 175))
    patch = smooth(0.12, 0.55, fbm(x * 0.22 + 7, y * 0.22, octaves=3))
    attribute(ob, "poppies", green * patch * smooth(40, 24, r))
    attribute(ob, "daisies", green * smooth(0.0, 0.5, fbm(x * 0.3 - 9, y * 0.3, octaves=3)) * smooth(26, 14, r))
    attribute(ob, "bloom", green * smooth(0.25, 0.6, fbm(x * 0.16 + 31, y * 0.16, octaves=2)) * smooth(34, 20, r))
    attribute(ob, "ears", field * uncut(x, y))
    attribute(ob, "stubble", field * (1 - uncut(x, y)) * (r < 60))
    attribute(ob, "pebbles", np.clip(way + farm * 0.5 + 0.03, 0, 1) * smooth(45, 25, r))
    attribute(ob, "bushes", (1 - np.clip(way + farm + field, 0, 1)) * smooth(26, 50, y) * smooth(SEA + 2.5, SEA + 4.5, z) * smooth(260, 200, r) * smooth(-0.05, 0.4, fbm(x * 0.06, y * 0.06 + 3, octaves=3)))
    return ob


FIELD = (7.2, 27.0, 8.8, 7.2)                                  # Weizenfeld: Mitte und Halbachsen, vor dem Hof


def in_field(x, y):
    u, w = np.abs(x - FIELD[0] - 7.0) / FIELD[2], np.abs(y - FIELD[1] + 3.4) / FIELD[3]
    return smooth(1.03, 0.98, np.maximum(u, w) + 0.03 * noise(x * 0.8, y * 0.8)) * smooth(1.3, 1.9, np.abs(x - path_x(y)))


def uncut(x, y):
    """Vorn links ist schon geerntet."""
    return smooth(-0.2, 0.2, (x - 8.6) + 0.35 * (y - 21.0) + 0.5 * noise(x * 0.7, y * 0.7))


def sea():
    rings = 90 * np.geomspace(1.0, 700, 420)
    az = np.linspace(math.radians(-46), math.radians(46), 420)
    r, a = np.meshgrid(rings, az, indexing="ij")
    x, y = r * np.sin(a), r * np.cos(a)
    swell = 0.10 * noise(x * 0.05 + y * 0.02, y * 0.16) + 0.05 * noise(x * 0.2, y * 0.5)
    z = SEA + swell * smooth(4000, 400, r)
    v = np.stack([x, y, z], -1).reshape(-1, 3)
    n, m = r.shape
    i = np.arange((n - 1) * m).reshape(n - 1, m)[:, :-1].ravel()
    ob = mesh("sea", v, np.stack([i, i + m, i + m + 1, i + 1], 1), MATS["sea"])
    depth = np.maximum(SEA - height(x, y), 0).ravel()
    attribute(ob, "depth", np.clip(depth / 9.0, 0, 1) ** 0.8)
    line = np.exp(-(depth / 0.22) ** 2) + 0.75 * np.exp(-((depth - 0.62) / 0.10) ** 2)
    attribute(ob, "foam", np.clip(line, 0, 1))


def build():
    rng = random.Random(11)
    land = terrain()
    sea()
    # Bewuchs: vorn einzelne Büschel, dahinter größere
    c = collection("g_near")
    for k in range(10):
        blades("gn%d" % k, 26, 0.07, (0.13, 0.20, 0.27)[k % 3], 0.0042, "grass", c, rng, 0.55, 5)
    blades("gs", 9, 0.05, 0.42, 0.0022, "straw_grass", c, rng, 0.35, 5)
    scatter(land, c, 520, (0.6, 1.25), "near", 1, 0.22)
    c = collection("g_mid")
    for k in range(6):
        blades("gm%d" % k, 60, 0.22, 0.24, 0.008, "grass", c, rng, 0.5, 3)
    blades("gms", 30, 0.2, 0.40, 0.006, "straw_grass", c, rng, 0.35, 3)
    scatter(land, c, 62, (0.7, 1.35), "mid", 5, 0.12)
    c = collection("g_short")
    for k in range(6):
        blades("gk%d" % k, 60, 0.16, 0.075, 0.006, "grass", c, rng, 0.6, 3)
    scatter(land, c, 130, (0.6, 1.3), "short", 7, 0.12)
    c = collection("g_far")
    for k in range(4):
        blades("gf%d" % k, 90, 0.8, 0.34, 0.03, "grass", c, rng, 0.5, 2)
    scatter(land, c, 3.4, (0.7, 1.4), "far", 9, 0.06)
    for name, mat, pet, r, h, cup, dens, attr in (("poppy", "poppy", 5, 0.036, 0.36, 0.7, 15, "poppies"), ("daisy", "daisy", 13, 0.019, 0.20, 0.12, 34, "daisies"), ("lavender", "lavender", 6, 0.014, 0.30, 0.5, 26, "bloom")):
        c = collection(name)
        for k in range(5):
            flower("%s%d" % (name, k), mat, pet, r, h, c, rng, cup, 1 if mat == "poppy" else 3)
        scatter(land, c, dens, (0.75, 1.25), attr, 20 + dens, 0.2)
    c = collection("wheat")
    for k in range(6):
        wheat("w%d" % k, 15, 0.15, 0.98, c, rng)
    scatter(land, c, 21, (0.88, 1.1), "ears", 31, 0.05)
    c = collection("stubble")
    for k in range(4):
        blades("st%d" % k, 34, 0.2, 0.15, 0.006, "straw_grass", c, rng, 0.1, 1)
    scatter(land, c, 20, (0.7, 1.2), "stubble", 37, 0.1)
    rocks = stones("rocks")
    small = collection("pebbles")
    for o in rocks.objects:
        p = o.copy()
        p.scale = (0.05, 0.05, 0.04)
        small.objects.link(p)
    peb = bpy.data.collections.new("pebbles2")
    for o in list(rocks.objects)[:4]:
        q = o.copy()
        peb.objects.link(q)
    scatter(land, peb, 14, (0.015, 0.075), "pebbles", 41, 0.6)
    c = collection("bushes")
    for k in range(4):
        s = shrub("shrub%d" % k, k + 3, 0.9, 6000, "shrub" if k < 3 else "olive")
        for o in s.objects:
            c.objects.link(o)
    scatter(land, c, 0.055, (0.8, 2.3), "bushes", 47, 0.1)

    # Bäume
    olives = [olive_tree("olive%d" % k, k + 2, 95000) for k in range(3)]
    pines = [umbrella_pine("pine%d" % k, k + 5, 10.5 + k) for k in range(3)]
    cyps = [cypress("cyp%d" % k, k + 9, 8.0 + k) for k in range(3)]

    def plant(col, x, y, s=1.0, sink=0.05):
        put(col, x, y, ground(x, y) - sink, rng.uniform(0, math.tau), s)
    plant(olives[0], 6.5, 12.2, 1.25)
    for (x, y, k, s) in ((25, 27, 1, 1.15), (28.5, 33, 2, 1.0), (31, 25.5, 0, 1.1), (34, 38, 1, 1.2), (-19, 58, 2, 1.1), (-25, 66, 0, 1.0), (-14, 66, 1, 1.15), (-29, 54, 1, 1.05), (-21, 74, 0, 1.1)):
        plant(olives[k], x, y, s)
    for (x, y, k, s) in ((27.5, 55, 0, 1.05), (33, 60, 1, 1.0), (38, 52, 2, 1.1), (45, 66, 0, 1.1), (4, 92, 1, 1.0), (9.5, 97, 2, 0.9), (-1.5, 99, 0, 0.95)):
        plant(pines[k], x, y, s)
    for (x, y, k, s) in ((9.4, 45.5, 0, 1.0), (11.0, 47.2, 1, 1.05), (26.2, 46, 2, 1.0), (28.0, 47.5, 0, 0.9), (22.2, 51.5, 1, 0.95)):
        plant(cyps[k], x, y, s)
    for _ in range(70):
        x, y = rng.uniform(-90, 100), rng.uniform(72, 130)
        z = ground(x, y)
        if z > SEA + 3 and abs(x - path_x(y)) > 5 and not (-24 < x < 30 and y < 90):
            put(rng.choice(pines + cyps + olives), x, y, z - 0.1, rng.uniform(0, 6), rng.uniform(0.7, 1.15))
    # Büsche und Felsen im Vordergrund rahmen das Bild
    for (x, y, s) in ((9.2, 7.0, 0.9), (10.0, 11.5, 1.2), (-12.5, 17, 1.1), (6.0, 6.2, 0.45)):
        plant(bpy.data.collections["shrub%d" % rng.randrange(3)], x, y, s, 0.02)
    obs = list(rocks.objects)
    for (x, y, s) in ((8.2, 8.0, 0.9), (6.55, 8.3, 0.55), (-9.3, 13.5, 0.8), (-10.4, 14.3, 1.25), (-2.2, 6.1, 0.28), (3.0, 5.4, 0.22), (-5.6, 9.0, 0.35), (9.6, 9.4, 1.3), (-15, 24, 1.4)):
        o = rng.choice(obs).copy()
        o.location = (x, y, ground(x, y) + 0.05 * s)
        o.rotation_euler, o.scale = (rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), rng.uniform(0, 6)), (s * 1.3, s, s * 0.75)
        link(o)

    # Hof mit drei Hütten, Trockenmauer und Holzzaun
    yard = ground(16, 40)
    put(hut("hut_a", 7.2, 4.6, 2.35, 1.9, rocks, 1, 330), 13.6, 42.6, yard - 0.05, math.radians(-13))
    put(hut("hut_b", 5.0, 3.8, 2.2, 1.6, rocks, 2, 330, True), 20.8, 40.6, yard - 0.05, math.radians(24))
    put(hut("hut_c", 4.2, 3.4, 2.1, 1.45, rocks, 3, 330), 6.6, 42.5, ground(6.6, 42.5) - 0.3, math.radians(-38))
    wall = collection("wall")
    for (a, b) in (((25.0, 34.0), (18.2, 32.6)), ((16.4, 32.3), (12.9, 32.6)), ((25.0, 34.0), (27.5, 41.0))):
        n = max(1, int(math.hypot(b[0] - a[0], b[1] - a[1]) / 1.5))
        for i in range(n):
            p, q = [(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t) for t in (i / n, (i + 1) / n)]
            stack(wall, rocks, rng, (*p, ground(*p) - 0.1), (*q, ground(*p) - 0.1), rng.uniform(0.75, 0.95), 0.42, 0.19)
    put(wall, 0, 0, 0)
    fence = collection("fence")
    pts = [(-13.0 + 1.9 * i, 25.5 + 1.1 * math.sin(i * 0.5) + 0.25 * i) for i in range(9)]
    for i, (x, y) in enumerate(pts):
        z = ground(x, y)
        tube("p%d" % i, [(x, y, z - 0.2), (x + rng.uniform(-0.05, 0.05), y, z + 1.05)], [0.055, 0.045], "wood", fence, 7)
        if i:
            x0, y0 = pts[i - 1]
            z0 = ground(x0, y0)
            for h in (0.45, 0.85):
                tube("r%d_%d" % (i, int(h * 100)), [(x0 - 0.1, y0, z0 + h + rng.uniform(-0.04, 0.04)), ((x + x0) / 2, (y + y0) / 2 - 0.02, (z + z0) / 2 + h - 0.03), (x + 0.1, y, z + h + rng.uniform(-0.04, 0.04))], 0.035, "wood", fence, 6)
    put(fence, 0, 0, 0)

    # Menschen: Schnitter und Garbenbinderin im Feld, Trägerin auf dem Weg, Hirte bei den Schafen, Frau am Hof
    def stand(col, x, y, turn, s=1.0):
        put(col, x, y, ground(x, y) + 0.01, math.radians(turn), s)
    r1 = person("reaper", "reap", "linen", 1)
    r2 = person("reaper2", "reap", "ochre", 2)
    for c in (r1, r2):
        ha = np.array(POSES["reap"]["ha_r"])
        tube("sickle", [ha + (0.03, 0, -0.03), ha + (0.12, 0, -0.06)] + list(ha + (0.12, 0, -0.06) + bezier((0, 0, 0), (0.20, 0.02, -0.02), (0.22, 0.24, -0.02), 10)), [0.014, 0.013] + list(np.linspace(0.012, 0.003, 10)), "iron", c, 6)
        w = wheat("held", 16, 0.05, 0.8, c, rng)
        w.location = tuple(np.array(POSES["reap"]["ha_l"]) - (0.02, 0, 0.62))
    stand(r1, 7.7, 19.2, 28)
    stand(r2, 6.5, 21.6, 160, 1.03)
    b1 = person("binder", "bind", "rust", 3, hat=False, long=False)
    stand(b1, 5.55, 17.2, -25, 0.97)
    sheaves = [sheaf("sheaf%d" % k, k) for k in range(3)]
    for (x, y, t) in ((6.1, 16.95, 0.0), (9.6, 18.6, 0.1), (9.75, 19.0, -0.12), (9.35, 19.0, 0.12), (7.5, 26.4, 0.05), (7.8, 26.7, -0.1), (5.0, 21.6, 0.1), (5.3, 21.9, -0.1)):
        put(rng.choice(sheaves), x, y, ground(x, y) - 0.02, rng.uniform(0, 6), 1.0, (t, -t))
    ca = person("carrier", "carry", "blue", 4, hat=False, long=False)
    body("amphora", [("e", (0.0, -0.27, 1.62), (0.27, 0.125, 0.125)), ("c", (0.2, -0.27, 1.62), (0.42, -0.27, 1.64), 0.055, 0.04), ("c", (0.42, -0.27, 1.64), (0.45, -0.27, 1.64), 0.055, 0.055),
                     ("c", (-0.2, -0.27, 1.62), (-0.36, -0.27, 1.60), 0.05, 0.02)], 0.009, 0.012, "clay", ca)
    for q in (-1, 1):
        tube("handle%d" % q, bezier((0.40, -0.27 + q * 0.04, 1.64), (0.34, -0.27 + q * 0.17, 1.64), (0.16, -0.27 + q * 0.09, 1.63), 8), 0.013, "clay", ca, 6)
    stand(ca, float(path_x(21.5)) - 0.5, 21.5, 242)
    sh = person("shepherd", "stand", "linen", 5, cloak="brown")
    ha = np.array(POSES["stand"]["ha_r"])
    tube("staff", [(ha[0] + 0.03, ha[1], 0.0), (ha[0] + 0.02, ha[1], 1.75)] + list((ha[0] + 0.02, ha[1], 1.75) + bezier((0, 0, 0), (0.0, 0, 0.16), (0.11, 0, 0.10), 8)), 0.014, "wood", sh, 7)
    stand(sh, 1.6, 17.6, 205, 1.02)
    wo = person("woman", "woman", "rust", 6, hat=False, long=True, cloak="linen")
    body("jar", [("e", (0.30, 0.02, 1.0), (0.12, 0.12, 0.16)), ("c", (0.30, 0.02, 1.14), (0.30, 0.02, 1.22), 0.045, 0.06)], 0.01, 0.02, "clay", wo)
    stand(wo, 10.4, 37.0, -120, 0.96)

    # Tiere
    flock = [sheep("sheep%d" % k, k in (0, 3), k + 1) for k in range(4)]
    for (x, y, t, k, s) in ((-3.3, 12.2, 200, 0, 1.0), (-2.2, 12.9, 160, 2, 0.96), (-5.6, 13.4, 20, 1, 1.02), (-0.7, 14.2, 215, 3, 0.95), (-4.4, 15.2, 340, 3, 1.0), (-7.2, 15.6, 190, 2, 0.98), (-1.9, 15.8, 30, 0, 0.92),
                            (-6.3, 18.4, 150, 1, 1.0), (-8.9, 18.0, 10, 0, 1.0), (0.4, 17.6, 170, 2, 0.62), (0.9, 18.3, 200, 1, 0.66), (-10.6, 20.5, 60, 3, 0.95), (-4.7, 20.9, 200, 0, 0.95)):
        stand(flock[k], x + 2.6, y + 0.8, t, s)
    stand(ox("ox1", 3), -6.8, 31.5, 28)
    stand(ox("ox2", 5, True), -10.6, 33.8, 160, 0.97)
    stand(ox("ox3", 8, True), -2.6, 36.5, 205, 0.95)
    stand(donkey("donkey", 2), float(path_x(24.5)) - 0.2, 24.5, 236)
    hens = [hen("hen%d" % k, k) for k in range(3)]
    for k in range(7):
        x, y = rng.uniform(8, 13), rng.uniform(34.0, 37.8)
        stand(hens[k % 3], x, y, rng.uniform(0, 360), 1.15)
    bt = boat("boat")
    for (x, y, t, s) in ((-78, 215, 24, 1.15), (-190, 380, 200, 1.2), (26, 420, 160, 1.3)):
        put(bt, x, y, SEA - 0.35, math.radians(t), s)


def sun_dir():
    return Vector((math.sin(SUN_AZ) * math.cos(SUN_EL), math.cos(SUN_AZ) * math.cos(SUN_EL), math.sin(SUN_EL)))


def sky():
    """Gestreutes Tageslicht der Atmosphäre, davor leichte Wolken auf einer gedachten Ebene"""
    w = bpy.data.worlds.new("sky")
    w.use_nodes = True
    n, l = w.node_tree.nodes, w.node_tree.links
    t = n.new("ShaderNodeTexSky")
    t.sky_type = "MULTIPLE_SCATTERING"
    t.sun_disc = False
    t.sun_elevation, t.sun_rotation = SUN_EL, SUN_AZ
    t.altitude, t.air_density, t.aerosol_density, t.ozone_density = 30, 1.0, 1.3, 1.6
    tc = n.new("ShaderNodeTexCoord")
    sep = n.new("ShaderNodeSeparateXYZ")
    l.new(tc.outputs["Generated"], sep.inputs[0])

    def math_(op, a, b):
        r = n.new("ShaderNodeMath")
        r.operation = op
        for i, v in enumerate((a, b)):
            if isinstance(v, (int, float)):
                r.inputs[i].default_value = v
            else:
                l.new(v, r.inputs[i])
        return r.outputs[0]

    def span(v, a, b, lo=0.0, hi=1.0):
        r = n.new("ShaderNodeMapRange")
        r.interpolation_type = "SMOOTHSTEP"
        for k, x in zip((1, 2, 3, 4), (a, b, lo, hi)):
            r.inputs[k].default_value = x
        l.new(v, r.inputs[0])
        return r.outputs[0]
    z = math_("ADD", math_("MAXIMUM", sep.outputs["Z"], 0.0), 0.085)
    comb = n.new("ShaderNodeCombineXYZ")
    l.new(math_("DIVIDE", sep.outputs["X"], z), comb.inputs[0])
    l.new(math_("DIVIDE", sep.outputs["Y"], z), comb.inputs[1])

    def cloud(scale, stretch, detail, off, dist):
        mp = n.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = stretch
        mp.inputs["Location"].default_value = off
        l.new(comb.outputs[0], mp.inputs[0])
        k = n.new("ShaderNodeTexNoise")
        k.inputs["Scale"].default_value, k.inputs["Detail"].default_value, k.inputs["Roughness"].default_value, k.inputs["Distortion"].default_value = scale, detail, 0.60, dist
        l.new(mp.outputs[0], k.inputs["Vector"])
        return k.outputs["Fac"]
    puffs = cloud(0.42, (1, 1.25, 1), 14, (3.1, 0.4, 0), 0.25)
    lit = cloud(0.42, (1, 1.25, 1), 14, (3.1 - 0.16, 0.4 - 0.10, 0), 0.25)     # zur Sonne hin versetzt: Selbstschatten
    veil = cloud(0.22, (0.5, 1.9, 1), 12, (8.0, 2.0, 0), 1.2)
    amount = math_("MAXIMUM", span(puffs, 0.49, 0.66, 0, 0.95), span(veil, 0.52, 0.86, 0, 0.42))
    shade = span(math_("SUBTRACT", puffs, lit), -0.05, 0.07)
    dot = n.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    dot.inputs[1].default_value = sun_dir()
    l.new(tc.outputs["Generated"], dot.inputs[0])
    near = span(dot.outputs["Value"], 0.2, 1.0)

    def mix(f, a, b):
        r = n.new("ShaderNodeMix")
        r.data_type = "RGBA"
        r.clamp_factor = True
        for i, v in ((0, f), (6, a), (7, b)):
            if isinstance(v, tuple):
                r.inputs[i].default_value = (*v, 1)
            else:
                l.new(v, r.inputs[i])
        return r.outputs[2]
    tone = mix(shade, (0.42, 0.40, 0.47), mix(near, (1.05, 0.86, 0.70), (2.3, 1.55, 0.92)))
    gain = n.new("ShaderNodeVectorMath")
    gain.operation = "SCALE"
    gain.inputs["Scale"].default_value = SKY_GAIN
    l.new(t.outputs[0], gain.inputs[0])
    l.new(mix(math_("MULTIPLY", amount, span(sep.outputs["Z"], 0.005, 0.07)), gain.outputs[0], tone), n["Background"].inputs[0])
    n["Background"].inputs[1].default_value = 1.0
    bpy.context.scene.world = w
    s = bpy.data.lights.new("sun", "SUN")
    s.energy, s.angle, s.color = 5.6, math.radians(0.9), (1.0, 0.72, 0.44)
    o = link(bpy.data.objects.new("sun", s))
    o.rotation_euler = sun_dir().to_track_quat("Z", "Y").to_euler()


SKY_GAIN = 0.11


def setup():
    addon_utils.enable("cycles", default_set=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    c = sc.cycles
    c.device, c.samples = "CPU", SAMPLES
    c.use_adaptive_sampling, c.adaptive_threshold = True, 0.025
    c.use_denoising, c.denoising_input_passes = True, "RGB_ALBEDO_NORMAL"
    c.max_bounces, c.diffuse_bounces, c.glossy_bounces, c.transmission_bounces, c.transparent_max_bounces = 6, 3, 2, 4, 8
    c.sample_clamp_indirect = 6.0
    sc.render.resolution_x, sc.render.resolution_y = WIDTH, WIDTH * 9 // 16
    sc.view_settings.view_transform, sc.view_settings.look, sc.view_settings.exposure = "AgX", "AgX - Medium High Contrast", 0.6
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    link(cam)
    sc.camera = cam
    cam.data.lens, cam.data.clip_end = 33, 90000
    cam.location = (0, 0, ground(0, 0) + EYE)
    cam.rotation_euler = (math.radians(86.5), 0, 0)
    cam.data.dof.use_dof = True
    cam.data.dof.focus_distance, cam.data.dof.aperture_fstop = 17.0, 1.8


def render():
    sc = bpy.context.scene
    sc.view_layers[0].use_pass_z = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.filepath = TMP + ".png"
    bpy.ops.render.render(write_still=True)
    # Entfernung als Graustufe: daraus entsteht der Dunst
    dm = Mat("depth")
    em = dm.n.new("ShaderNodeEmission")
    dist = dm.n.new("ShaderNodeCameraData").outputs["View Distance"]
    dm.l.new(dm.math("DIVIDE", dm.math("LOGARITHM", dm.math("ADD", dist, 1.0), 10.0), 5.0), em.inputs[0])
    dm.l.new(em.outputs[0], dm.n["Material Output"].inputs[0])
    sc.view_layers[0].material_override = dm.m
    sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0.0
    bpy.data.objects["sun"].hide_render = True
    sc.cycles.samples, sc.cycles.use_denoising, sc.cycles.max_bounces = 8, False, 0
    sc.camera.data.dof.use_dof = False
    sc.view_settings.view_transform, sc.view_settings.look, sc.view_settings.exposure = "Raw", "None", 0
    sc.render.image_settings.color_depth = "16"
    sc.render.filepath = TMP + "_depth.png"
    bpy.ops.render.render(write_still=True)


def grade():
    """Dunst nach Entfernung, Lichtschein, Farbstimmung, feines Korn"""
    img = np.asarray(Image.open(TMP + ".png").convert("RGB")).astype(np.float32) / 255
    d = np.asarray(Image.open(TMP + "_depth.png"))
    d = (d[..., 0] if d.ndim == 3 else d).astype(np.float32)
    d = 10 ** (d / (65535 if d.max() > 255 else 255) * 5) - 1
    h, w = d.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    land = (d > 0.5).astype(np.float32)
    haze = (1 - np.exp(-np.maximum(d - 60, 0) / 3400)) * 0.85 + (1 - np.exp(-np.maximum(d - 40, 0) / 420)) * 0.13
    haze *= land
    side = np.clip(xx / w, 0, 1)[..., None]
    tone = np.array([0.66, 0.70, 0.76], np.float32) * (1 - side) + np.array([1.0, 0.83, 0.62], np.float32) * side
    img = img * (1 - haze[..., None]) + tone * haze[..., None]
    # Überstrahlung heller Stellen
    k = 6
    small = Image.fromarray((np.clip(img - 0.68, 0, 1) * 255 * 1.6).clip(0, 255).astype(np.uint8)).resize((w // k, h // k), Image.LANCZOS)
    for r, a in ((w / k * 0.008, 0.35), (w / k * 0.035, 0.40)):
        b = np.asarray(small.filter(ImageFilter.GaussianBlur(r)).resize((w, h), Image.BICUBIC)).astype(np.float32) / 255
        img = 1 - (1 - img) * (1 - b * a * np.array([1.0, 0.84, 0.62], np.float32))
    gx, gy = 1.08 * w, 0.16 * h
    glow = np.exp(-(((xx - gx) / (0.44 * w)) ** 2 + ((yy - gy) / (0.62 * h)) ** 2))[..., None]
    img = 1 - (1 - img) * (1 - glow * np.array([0.30, 0.17, 0.05], np.float32))
    # kühle Schatten, warme Lichter
    l = (img @ np.array([0.3, 0.59, 0.11], np.float32))[..., None]
    img = img * (np.array([0.955, 0.99, 1.06], np.float32) * (1 - l) + np.array([1.03, 1.0, 0.95], np.float32) * l)
    l = (img @ np.array([0.3, 0.59, 0.11], np.float32))[..., None]
    img = np.clip(l + (img - l) * 1.10, 0, 1)
    img = img + 0.16 * (img - 0.5) * (1 - np.abs(img * 2 - 1)) + 0.012
    v = 1 - 0.24 * np.clip(((xx / w - 0.5) / 0.60) ** 2 + ((yy / h - 0.5) / 0.60) ** 2 - 0.50, 0, 1)
    img = img * v[..., None] + G.normal(size=(h, w, 1)).astype(np.float32) * 0.005
    Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)).save(OUT, quality=90, subsampling=0)


def main():
    setup()
    materials()
    build()
    sky()
    if len(sys.argv) > 4:                                      # Ausschnitt zur Kontrolle: x0,x1,y0,y1 von 0 bis 1
        r = bpy.context.scene.render
        r.use_border = r.use_crop_to_border = True
        r.border_min_x, r.border_max_x, r.border_min_y, r.border_max_y = map(float, sys.argv[4].split(","))
    render()
    grade()


if __name__ == "__main__":
    main()
