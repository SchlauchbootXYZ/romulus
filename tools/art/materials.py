"""Prozedurale Materialien für die Sprites: Putz, Ziegel, Quader, Marmor, Holz, Stroh, Erde …

Alle Muster arbeiten in Feldeinheiten. Mauerwerk, Bretter und Dachziegel folgen den UV-Koordinaten
aus lib._project_uv (u = waagerecht, v = Wandhöhe bzw. Dachneigung), Flecken und Rauschen der
Weltposition. Jede Oberfläche erhält Schmutz in Ecken (Umgebungsverdeckung) und am Boden.
"""
import bpy

_seed_nodes = []
FINE = False        # Bilder der Grafikstufe Ultra (hd.py): ruhigere Ziegel, mehr Verwitterung


def lin(c):
    """sRGB (wie in Bildbearbeitung gewählt) -> linear (Blender-intern)."""
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


def set_seed(k):
    """Verschiebt alle Rauschmuster, damit Varianten eines Gebäudes unterschiedlich altern."""
    for n in _seed_nodes:
        n.inputs[1].default_value = (k * 3.71, k * 1.93, 0.0)


class Graph:
    """Kleine Hilfe, um Knotengraphen als Ausdrücke zu schreiben."""

    def __init__(self, name):
        self.mat = bpy.data.materials.new(name)
        self.mat.use_nodes = True
        self.nodes = self.mat.node_tree.nodes
        self.links = self.mat.node_tree.links
        self.bsdf = self.nodes["Principled BSDF"]
        geo = self.nodes.new("ShaderNodeNewGeometry")
        off = self.nodes.new("ShaderNodeVectorMath")
        off.inputs[1].default_value = (0, 0, 0)
        self.links.new(geo.outputs["Position"], off.inputs[0])
        _seed_nodes.append(off)
        self.raw_pos = geo.outputs["Position"]
        self.pos = off.outputs[0]
        self.uv = self.nodes.new("ShaderNodeTexCoord").outputs["UV"]

    def put(self, sock, v):
        if isinstance(v, bpy.types.NodeSocket):
            self.links.new(v, sock)
        elif isinstance(v, tuple) and len(v) == 3 and sock.type == "RGBA":
            sock.default_value = (*v, 1.0)
        else:
            sock.default_value = v

    def scale(self, vec, s):
        n = self.nodes.new("ShaderNodeVectorMath")
        n.operation = "MULTIPLY"
        self.put(n.inputs[0], vec)
        n.inputs[1].default_value = s if isinstance(s, tuple) else (s, s, s)
        return n.outputs[0]

    def noise(self, vec, scale, detail=5.0, rough=0.55, distort=0.0):
        n = self.nodes.new("ShaderNodeTexNoise")
        self.put(n.inputs["Vector"], vec)
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        n.inputs["Roughness"].default_value = rough
        n.inputs["Distortion"].default_value = distort
        return n.outputs[0]

    def voronoi(self, vec, scale, feature="F1", out="Distance"):
        n = self.nodes.new("ShaderNodeTexVoronoi")
        n.feature = feature
        self.put(n.inputs["Vector"], vec)
        n.inputs["Scale"].default_value = scale
        return n.outputs[out]

    def math(self, op, a, b=0.0):
        n = self.nodes.new("ShaderNodeMath")
        n.operation = op
        self.put(n.inputs[0], a)
        self.put(n.inputs[1], b)
        return n.outputs[0]

    def rng(self, v, lo, hi, a=0.0, b=1.0):
        """Weicher Übergang: v von lo..hi auf a..b."""
        n = self.nodes.new("ShaderNodeMapRange")
        n.interpolation_type = "SMOOTHSTEP"
        self.put(n.inputs[0], v)
        for i, x in enumerate((lo, hi, a, b)):
            n.inputs[i + 1].default_value = x
        return n.outputs[0]

    def mix(self, fac, a, b, blend="MIX"):
        n = self.nodes.new("ShaderNodeMix")
        n.data_type = "RGBA"
        n.blend_type = blend
        self.put(n.inputs[0], fac)
        self.put(n.inputs[6], a)
        self.put(n.inputs[7], b)
        return n.outputs[2]

    def shade(self, col, v):
        """Farbe mit einem Helligkeitswert multiplizieren."""
        n = self.nodes.new("ShaderNodeVectorMath")
        n.operation = "SCALE"
        self.put(n.inputs[0], col)
        self.put(n.inputs["Scale"], v)
        return n.outputs[0]

    def sep(self, vec, i):
        n = self.nodes.new("ShaderNodeSeparateXYZ")
        self.put(n.inputs[0], vec)
        return n.outputs[i]

    def bricks(self, w, h, mortar, vec=None, offset=0.5, smooth=0.25):
        """Verband: (Zufallswert je Stein 0..1, Fugenmaske)."""
        n = self.nodes.new("ShaderNodeTexBrick")
        n.offset = offset
        self.put(n.inputs["Vector"], self.uv if vec is None else vec)
        self.put(n.inputs["Color1"], (0.0, 0.0, 0.0))
        self.put(n.inputs["Color2"], (1.0, 1.0, 1.0))
        self.put(n.inputs["Mortar"], (0.5, 0.5, 0.5))
        n.inputs["Scale"].default_value = 1.0
        n.inputs["Mortar Size"].default_value = mortar
        n.inputs["Mortar Smooth"].default_value = smooth
        n.inputs["Brick Width"].default_value = w
        n.inputs["Row Height"].default_value = h
        return self.math("MULTIPLY", n.outputs["Color"], 1.0), n.outputs["Fac"]

    def attr(self, name):
        n = self.nodes.new("ShaderNodeAttribute")
        n.attribute_name = name
        return n.outputs["Fac"]

    def finish(self, col, height=None, relief=0.01, rough=0.8, spec=0.3, grime=0.55, ground=0.45, streaks=0.0):
        """Verwitterung ergänzen und an den Shader anschließen. relief = Höhe des Reliefs in Feldern."""
        if streaks > 0:
            s = self.noise(self.scale(self.pos, (16.0, 16.0, 1.1)), 1.0, 4.0)
            col = self.mix(self.math("MULTIPLY", self.rng(s, 0.5, 0.74), streaks), col, self.shade(col, 0.5))
        if ground > 0:
            z = self.math("ADD", self.sep(self.raw_pos, 2), self.math("MULTIPLY", self.noise(self.pos, 9.0), -0.22))
            g = self.math("MULTIPLY", self.rng(z, -0.08, 0.14, 1.0, 0.0), ground)
            col = self.mix(g, col, self.mix(0.65, self.shade(col, 0.55), lin((0.44, 0.34, 0.22))))
        if grime > 0:
            ao = self.nodes.new("ShaderNodeAmbientOcclusion")
            ao.samples = 4
            ao.inputs["Distance"].default_value = 0.14
            col = self.mix(self.math("MULTIPLY", self.rng(ao.outputs["AO"], 0.35, 0.95, 1.0, 0.0), grime), col,
                           self.shade(col, 0.42))
        self.put(self.bsdf.inputs["Base Color"], col)
        self.put(self.bsdf.inputs["Roughness"], rough)
        self.bsdf.inputs["Specular IOR Level"].default_value = spec
        if height is not None:
            b = self.nodes.new("ShaderNodeBump")
            b.inputs["Strength"].default_value = 1.0
            b.inputs["Distance"].default_value = relief
            self.put(b.inputs["Height"], height)
            self.links.new(b.outputs["Normal"], self.bsdf.inputs["Normal"])
        return self.mat

    def ragged_edge(self, width=0.10):
        """Fläche am Rand unregelmäßig auslaufen lassen (für Erd- und Grasflächen)."""
        edge = self.attr("edge")
        n = self.math("MULTIPLY", self.noise(self.pos, 13.0, 5.0, 0.65), width * 2.0)
        a = self.rng(self.math("SUBTRACT", edge, n), -width * 0.55, -width * 0.25)
        self.put(self.bsdf.inputs["Alpha"], a)


# ------------------------------------------------------------------ Wände
def _brickwork(g, color=(0.66, 0.36, 0.24)):
    v, m = g.bricks(0.105, 0.036, 0.0045)
    c = g.mix(v, lin(tuple(x * 0.74 for x in color)), lin(tuple(min(1, x * 1.18) for x in color)))
    c = g.mix(g.rng(g.noise(g.pos, 5.0), 0.45, 0.75, 0.0, 0.35), c, lin((0.80, 0.58, 0.40)))
    c = g.mix(m, c, lin((0.70, 0.63, 0.52)))
    return c, g.math("SUBTRACT", 1.0, m)


def plaster(color, name="plaster", damage=1.0):
    g = Graph(name)
    c = lin(color)
    base = g.mix(g.rng(g.noise(g.pos, 3.2, 6.0), 0.3, 0.7), tuple(x * 0.80 for x in c), tuple(min(1.0, x * 1.10) for x in c))
    fine = g.noise(g.pos, 55.0, 4.0, 0.7)
    base = g.shade(base, g.rng(fine, 0.25, 0.75, 0.86, 1.08))
    if FINE:
        # ausgewaschene, wolkige Schichten: frischer Anstrich neben altem, unten vom Spritzwasser verfärbt
        base = g.mix(g.rng(g.noise(g.pos, 1.5, 7.0, 0.65), 0.46, 0.60, 0.0, 0.42), base, tuple(min(1.0, x * 1.05 + 0.06) for x in c))
        base = g.mix(g.rng(g.noise(g.scale(g.pos, (1.0, 1.0, 0.55)), 6.5, 7.0, 0.7), 0.54, 0.66, 0.0, 0.30), base, g.shade(base, 0.66))
        splash = g.math("ADD", g.sep(g.raw_pos, 2), g.math("MULTIPLY", g.noise(g.pos, 7.0, 6.0), -0.42))
        base = g.mix(g.rng(splash, -0.10, 0.08, 0.55, 0.0), base, lin((0.47, 0.38, 0.28)))
    # Haarrisse
    warp = g.mix(0.06, g.pos, g.noise(g.pos, 7.0), "ADD")
    crack = g.rng(g.voronoi(warp, 4.5, "DISTANCE_TO_EDGE"), 0.0, 0.022, 1.0, 0.0)
    crack = g.math("MULTIPLY", crack, g.rng(g.noise(g.pos, 2.6), 0.5, 0.62))
    base = g.mix(g.math("MULTIPLY", crack, 0.6), base, g.shade(base, 0.35))
    # abgeplatzter Putz, darunter Ziegel – vor allem in Bodennähe
    bc, bh = _brickwork(g)
    z = g.rng(g.sep(g.raw_pos, 2), 0.0, 0.9, 0.055, -0.03)
    spot = g.math("ADD", g.noise(g.pos, 4.6, 6.0, 0.6), g.math("MULTIPLY", z, damage))
    hole = g.rng(spot, 0.650, 0.664)
    rim = g.math("SUBTRACT", g.rng(spot, 0.632, 0.650), hole)
    col = g.mix(hole, base, g.shade(bc, 0.9))
    col = g.mix(g.math("MULTIPLY", rim, 0.5), col, tuple(min(1.0, x * 1.25) for x in c))
    h = g.math("ADD", g.math("MULTIPLY", fine, 0.25), g.math("MULTIPLY", g.math("SUBTRACT", 1.0, hole), 1.0))
    h = g.math("ADD", h, g.math("MULTIPLY", g.math("MULTIPLY", hole, bh), 0.5))
    h = g.math("SUBTRACT", h, g.math("MULTIPLY", crack, 0.4))
    return g.finish(col, h, 0.012, rough=0.9, streaks=0.42)


def brick(color=(0.66, 0.36, 0.24)):
    g = Graph("brick")
    c, h = _brickwork(g, color)
    h = g.math("ADD", h, g.math("MULTIPLY", g.noise(g.pos, 60.0), 0.35))
    return g.finish(c, h, 0.010, rough=0.9, streaks=0.35)


def ashlar(color, name, w=0.24, h=0.11, vary=0.2, joint=0.006, pits=0.0, veins=0.0, rough=0.75, spec=0.3, streaks=0.35):
    """Quadermauerwerk bzw. Plattenbelag aus Travertin, Marmor oder Bruchstein."""
    g = Graph(name)
    c = lin(color)
    v, m = g.bricks(w, h, joint)
    base = g.mix(v, tuple(x * (1.0 - vary) for x in c), tuple(min(1.0, x * (1.0 + vary * 0.55)) for x in c))
    n = g.noise(g.pos, 7.0, 7.0, 0.62)
    base = g.shade(base, g.rng(n, 0.25, 0.75, 1.0 - vary * 0.9, 1.0 + vary * 0.35))
    height = g.math("MULTIPLY", g.noise(g.pos, 32.0, 5.0, 0.65), 0.4)
    if pits > 0:
        # löchrige Bänder des Travertins
        band = g.noise(g.scale(g.pos, (7.0, 7.0, 46.0)), 1.0, 4.0, 0.7)
        p = g.math("MULTIPLY", g.rng(band, 0.56, 0.68), pits)
        base = g.mix(p, base, g.shade(base, 0.62))
        height = g.math("SUBTRACT", height, p)
    if veins > 0:
        w1 = g.math("ABSOLUTE", g.math("SUBTRACT", g.noise(g.pos, 3.4, 7.0, 0.6, 1.6), 0.5))
        vein = g.math("MULTIPLY", g.rng(w1, 0.0, 0.035, 1.0, 0.0), veins)
        base = g.mix(vein, base, lin((0.60, 0.58, 0.58)))
        base = g.mix(g.rng(g.noise(g.pos, 1.7), 0.48, 0.72, 0.0, 0.32), base, lin((0.86, 0.76, 0.60)))
    base = g.mix(m, base, g.shade(base, 0.40))
    height = g.math("SUBTRACT", height, m)
    return g.finish(base, height, 0.009, rough=rough, spec=spec, streaks=streaks)


def mudbrick(color):
    g = Graph("mud")
    c = lin(color)
    v, m = g.bricks(0.15, 0.07, 0.006, smooth=0.8)
    base = g.mix(v, tuple(x * 0.82 for x in c), tuple(x * 1.15 for x in c))
    render = g.rng(g.noise(g.pos, 4.0, 5.0), 0.44, 0.52)  # Lehmverputz
    base = g.mix(render, g.mix(m, base, g.shade(base, 0.6)), g.shade(c, g.rng(g.noise(g.pos, 9.0), 0.2, 0.8, 0.82, 1.14)))
    fleck = g.rng(g.noise(g.scale(g.pos, (60.0, 60.0, 16.0)), 1.0, 2.0), 0.64, 0.70)
    base = g.mix(g.math("MULTIPLY", fleck, 0.6), base, lin((0.84, 0.70, 0.42)))
    h = g.math("SUBTRACT", g.math("MULTIPLY", g.noise(g.pos, 28.0), 0.8), g.math("MULTIPLY", m, 0.7))
    h = g.math("ADD", h, g.math("MULTIPLY", render, 0.6))
    return g.finish(base, h, 0.014, rough=0.95, streaks=0.3)


# ------------------------------------------------------------------ Holz, Stroh, Stoff
def wood(color, name="wood", plank=0.062):
    g = Graph(name)
    c = lin(color)
    v, m = g.bricks(0.9, plank, 0.0035, offset=0.37)
    grain = g.noise(g.scale(g.uv, (7.0, 95.0, 1.0)), 1.0, 5.0, 0.6, 0.4)
    base = g.mix(v, tuple(x * 0.62 for x in c), tuple(x * 1.35 for x in c))
    base = g.shade(base, g.rng(grain, 0.3, 0.7, 0.62, 1.22))
    base = g.mix(g.rng(g.noise(g.pos, 5.0), 0.5, 0.75, 0.0, 0.4), base, lin((0.52, 0.47, 0.40)))  # vergraut
    base = g.mix(m, base, g.shade(base, 0.25))
    h = g.math("SUBTRACT", g.math("MULTIPLY", grain, 0.6), m)
    return g.finish(base, h, 0.008, rough=0.85)


def straw(color):
    g = Graph("straw")
    c = lin(color)
    strand = g.noise(g.scale(g.uv, (120.0, 9.0, 1.0)), 1.0, 4.0, 0.7, 0.3)
    wob = g.math("MULTIPLY", g.noise(g.scale(g.uv, (16.0, 2.0, 1.0)), 1.0, 3.0), 0.09)
    row = g.math("FRACT", g.math("MULTIPLY", g.math("ADD", g.sep(g.uv, 1), wob), 6.5))
    base = g.mix(g.rng(strand, 0.28, 0.72), tuple(x * 0.42 for x in c), tuple(min(1.0, x * 1.2) for x in c))
    base = g.mix(g.rng(g.noise(g.pos, 3.0, 5.0), 0.45, 0.72, 0.0, 0.6), base, g.shade(base, 0.6))
    base = g.shade(base, g.rng(row, 0.78, 1.0, 1.0, 0.55))
    h = g.math("ADD", g.math("MULTIPLY", strand, 0.6), g.math("SUBTRACT", 1.0, row))
    return g.finish(base, h, 0.022, rough=0.95, ground=0.0)


def cloth(color, name="cloth", stripes=False):
    g = Graph(name)
    c = lin(color)
    fold = g.noise(g.scale(g.uv, (9.0, 1.6, 1.0)), 1.0, 3.0)
    weave = g.noise(g.pos, 140.0, 2.0)
    if FINE:        # Pflanzenfarben in der Sonne verblichen
        grey = 0.3 * c[0] + 0.55 * c[1] + 0.15 * c[2]
        c = tuple(0.68 * x + 0.32 * (0.6 * grey + 0.4 * k) * 1.05 for x, k in zip(c, (0.40, 0.33, 0.22)))
    base = c
    if stripes:
        s = g.math("FRACT", g.math("MULTIPLY", g.sep(g.uv, 0), 7.0))
        base = g.mix(g.math("GREATER_THAN", s, 0.5), c, lin((0.90, 0.85, 0.72)))
    base = g.shade(base, g.rng(fold, 0.25, 0.75, 0.74, 1.12))
    base = g.shade(base, g.rng(weave, 0.3, 0.7, 0.92, 1.06))
    base = g.mix(g.rng(g.noise(g.pos, 6.0), 0.52, 0.75, 0.0, 0.3), base, g.shade(base, 0.6))
    return g.finish(base, fold, 0.02, rough=0.95, grime=0.3, ground=0.2)


_garments = {}


def garment(color, name):
    """Kleiderstoff für Figuren: feiner Faden, kleine Knitter, dunkle Tiefen in den Falten, verblasste Grate."""
    if name in _garments:
        return _garments[name]
    g = Graph("garment_" + name)
    c = lin(color)
    crease = g.noise(g.scale(g.pos, (60.0, 60.0, 14.0)), 1.0, 4.0, 0.6)
    thread = g.noise(g.scale(g.pos, (340.0, 340.0, 520.0)), 1.0, 1.0)
    base = g.shade(c, g.rng(crease, 0.28, 0.72, 0.82, 1.12))
    base = g.shade(base, g.rng(thread, 0.3, 0.7, 0.93, 1.06))
    ao = g.nodes.new("ShaderNodeAmbientOcclusion")
    ao.samples = 4
    ao.inputs["Distance"].default_value = 0.030
    base = g.mix(g.rng(ao.outputs["AO"], 0.30, 0.92, 0.62, 0.0), base, g.shade(base, 0.34))
    height = g.math("ADD", crease, g.math("MULTIPLY", thread, 0.25))
    _garments[name] = g.finish(base, height, 0.0045, rough=0.92, grime=0.0, ground=0.22)
    return _garments[name]


# ------------------------------------------------------------------ Dach
def roof_tiles(color):
    """Ziegel sind Geometrie (lib.tile_face); das Attribut „tv“ gibt jedem Ziegel seinen Farbton."""
    g = Graph("roof_tiles")
    tv = g.attr("tv")
    c = lin(color)
    if FINE:
        # Farben wechseln von Fläche zu Fläche weich, einzelne Ziegel weichen ab; Flechten und Ruß in Bahnen
        c = tuple(x * k for x, k in zip(c, (0.80, 0.98, 1.22)))
        base = g.mix(g.rng(tv, 0.0, 0.9), tuple(x * 0.74 for x in c), tuple(x * 1.12 for x in c))
        base = g.mix(g.rng(g.noise(g.pos, 1.9, 5.0), 0.38, 0.68, 0.0, 0.55), base, lin((0.72, 0.50, 0.37)))
        base = g.mix(g.rng(tv, 0.90, 0.93, 0.0, 0.60), base, lin((0.79, 0.58, 0.42)))
        base = g.mix(g.rng(tv, 0.05, 0.02, 0.0, 0.60), base, lin((0.36, 0.24, 0.19)))
        base = g.shade(base, g.rng(g.noise(g.pos, 42.0, 4.0, 0.7), 0.25, 0.75, 0.80, 1.14))
        run = g.noise(g.scale(g.uv, (9.0, 1.3, 1.0)), 1.0, 5.0, 0.6)
        base = g.mix(g.rng(run, 0.50, 0.72, 0.0, 0.42), base, g.shade(base, 0.50))
        lichen = g.math("MULTIPLY", g.rng(g.noise(g.pos, 13.0, 7.0, 0.7), 0.56, 0.64, 0.0, 0.55), g.rng(g.noise(g.pos, 2.1), 0.42, 0.60))
        base = g.mix(lichen, base, lin((0.62, 0.60, 0.46)))
        return g.finish(base, g.noise(g.pos, 60.0), 0.004, rough=0.85, grime=0.75, ground=0.0)
    base = g.mix(g.rng(tv, 0.0, 0.55), tuple(x * 0.66 for x in c), c)
    base = g.mix(g.rng(tv, 0.6, 1.0, 0.0, 0.75), base, lin((0.80, 0.50, 0.32)))
    base = g.shade(base, g.rng(g.noise(g.pos, 42.0, 4.0, 0.7), 0.25, 0.75, 0.80, 1.14))
    base = g.mix(g.rng(g.noise(g.pos, 2.7, 6.0, 0.6), 0.5, 0.72, 0.0, 0.5), base, g.shade(base, 0.52))  # Ruß
    moss = g.rng(g.noise(g.pos, 6.5, 6.0, 0.65), 0.61, 0.70, 0.0, 0.5)
    base = g.mix(moss, base, lin((0.42, 0.42, 0.24)))
    return g.finish(base, g.noise(g.pos, 60.0), 0.004, rough=0.85, grime=0.75, ground=0.0)


# ------------------------------------------------------------------ Boden und Pflanzen
def earth(color, name="dirt", pebbles=0.6, tufts=0.0, ragged=False):
    g = Graph(name)
    c = lin(color)
    n = g.noise(g.pos, 5.0, 7.0, 0.62)
    base = g.mix(g.rng(n, 0.3, 0.7), tuple(x * 0.68 for x in c), tuple(min(1.0, x * 1.2) for x in c))
    base = g.shade(base, g.rng(g.noise(g.pos, 70.0, 3.0, 0.7), 0.25, 0.75, 0.80, 1.14))
    d = g.voronoi(g.pos, 26.0)
    pick = g.sep(g.voronoi(g.pos, 26.0, out="Color"), 0)
    stone = g.math("MULTIPLY", g.rng(d, 0.16, 0.26, 1.0, 0.0), g.math("GREATER_THAN", pick, 0.80))
    base = g.mix(g.math("MULTIPLY", stone, pebbles), base, lin((0.72, 0.66, 0.55)))
    if tufts > 0:
        t = g.rng(g.noise(g.pos, 8.0, 7.0, 0.72), 0.57, 0.64, 0.0, tufts)
        base = g.mix(t, base, g.shade(lin((0.42, 0.46, 0.20)), g.rng(g.noise(g.pos, 90.0), 0.3, 0.7, 0.6, 1.3)))
    h = g.math("ADD", g.math("MULTIPLY", n, 1.2), g.math("ADD", stone, g.math("MULTIPLY", g.noise(g.pos, 45.0), 0.5)))
    if ragged:
        g.ragged_edge()
    return g.finish(base, h, 0.012, rough=0.97, grime=0.5, ground=0.0)


def leaves(color, name="foliage", size=48.0):
    g = Graph(name)
    c = lin(color)
    tone = g.sep(g.voronoi(g.pos, size, out="Color"), 1)
    d = g.voronoi(g.pos, size)
    base = g.mix(tone, tuple(x * 0.50 for x in c), tuple(min(1.0, x * 1.45) for x in c))
    base = g.shade(base, g.rng(d, 0.15, 0.75, 1.15, 0.45))
    base = g.mix(g.rng(g.noise(g.pos, 6.0), 0.5, 0.75, 0.0, 0.35), base, lin((0.60, 0.58, 0.28)))
    return g.finish(base, g.math("SUBTRACT", 1.0, d), 0.022, rough=0.8, grime=0.6, ground=0.0)


def leaf_cards(color, name):
    """Einzelne Blätter aus lib.scatter_leaves; „tv“ ist der Ton je Blatt, innen dunkler als außen."""
    g = Graph(name)
    c = lin(color)
    tv = g.attr("tv")
    base = g.mix(g.rng(tv, 0.0, 0.6), tuple(x * 0.34 for x in c), c)
    base = g.mix(g.rng(tv, 0.6, 1.0, 0.0, 0.8), base, tuple(min(1.0, x * 1.75 + 0.02) for x in c))
    base = g.mix(g.rng(g.noise(g.pos, 5.0), 0.52, 0.78, 0.0, 0.2), base, lin((0.58, 0.58, 0.26)))
    m = g.finish(base, None, rough=0.62, spec=0.25, grime=0.35, ground=0.0)
    # Licht scheint durch die Blätter
    tr = g.nodes.new("ShaderNodeBsdfTranslucent")
    g.links.new(g.bsdf.inputs["Base Color"].links[0].from_socket, tr.inputs["Color"])
    mix = g.nodes.new("ShaderNodeMixShader")
    mix.inputs[0].default_value = 0.28
    out = g.nodes["Material Output"]
    g.links.new(g.bsdf.outputs[0], mix.inputs[1])
    g.links.new(tr.outputs[0], mix.inputs[2])
    g.links.new(mix.outputs[0], out.inputs["Surface"])
    return m


def grass(color, ragged=False):
    g = Graph("grass")
    c = lin(color)
    blade = g.noise(g.pos, 85.0, 4.0, 0.75)
    base = g.mix(g.rng(g.noise(g.pos, 6.0, 5.0), 0.3, 0.7), tuple(x * 0.70 for x in c), tuple(x * 1.25 for x in c))
    base = g.shade(base, g.rng(blade, 0.28, 0.72, 0.58, 1.32))
    if ragged:
        g.ragged_edge()
    return g.finish(base, blade, 0.018, rough=0.95, grime=0.4, ground=0.0)


def stalks(low, high, name):
    """Halme: unten dunkel, oben hell; „tv“ gibt jedem Halm einen eigenen Ton."""
    g = Graph(name)
    tv = g.attr("tv")
    z = g.rng(g.sep(g.raw_pos, 2), 0.0, 0.2)
    base = g.shade(g.mix(z, lin(low), lin(high)), g.rng(tv, 0.0, 1.0, 0.66, 1.3))
    return g.finish(base, None, rough=0.9, grime=0.35, ground=0.0)


def rock(color, name="rock", accent=None, cracks=0.55):
    """Verwitterter Fels: Schichtung, feine Klüfte, Flechten; oben ausgeblichen, in Spalten dunkel."""
    g = Graph(name)
    c = lin(color)
    n = g.noise(g.pos, 6.0, 9.0, 0.66, 0.4)
    fine = g.noise(g.pos, 34.0, 7.0, 0.72)
    layer = g.noise(g.scale(g.pos, (2.2, 2.2, 26.0)), 1.0, 6.0, 0.6, 0.5)
    base = g.mix(g.rng(n, 0.3, 0.7), tuple(x * 0.66 for x in c), tuple(min(1.0, x * 1.22) for x in c))
    base = g.shade(base, g.rng(layer, 0.32, 0.68, 0.80, 1.10))
    base = g.shade(base, g.rng(fine, 0.3, 0.7, 0.80, 1.14))
    # Klüfte folgen verzerrtem Rauschen statt einem Zellmuster
    w = g.math("ABSOLUTE", g.math("SUBTRACT", g.noise(g.scale(g.pos, (1.0, 1.0, 0.6)), 5.0, 6.0, 0.62, 1.2), 0.5))
    crack = g.math("MULTIPLY", g.rng(w, 0.0, 0.018, 1.0, 0.0), g.rng(n, 0.40, 0.55))
    base = g.mix(g.math("MULTIPLY", crack, cracks), base, g.shade(base, 0.40))
    if accent:
        base = g.mix(g.rng(g.noise(g.pos, 7.0, 7.0, 0.65), 0.50, 0.66, 0.0, 0.7), base, lin(accent))
    else:
        base = g.mix(g.rng(g.noise(g.pos, 8.0, 8.0, 0.72), 0.56, 0.66, 0.0, 0.45), base, lin((0.55, 0.54, 0.36)))
    h = g.math("ADD", g.math("MULTIPLY", n, 1.6), g.math("ADD", g.math("MULTIPLY", fine, 0.7), g.math("MULTIPLY", layer, 0.7)))
    h = g.math("SUBTRACT", h, g.math("MULTIPLY", crack, 0.6))
    return g.finish(base, h, 0.03, rough=0.92, grime=0.7, ground=0.3)


def bark(color):
    """Rinde: längs gefurcht, in den Furchen dunkel."""
    g = Graph("bark")
    c = lin(color)
    f = g.noise(g.scale(g.pos, (34.0, 34.0, 5.0)), 1.0, 6.0, 0.65, 0.8)
    base = g.mix(g.rng(f, 0.34, 0.66), tuple(x * 0.45 for x in c), tuple(min(1.0, x * 1.35) for x in c))
    base = g.mix(g.rng(g.noise(g.pos, 9.0, 5.0), 0.55, 0.72, 0.0, 0.4), base, lin((0.45, 0.46, 0.30)))
    return g.finish(base, f, 0.018, rough=0.95, grime=0.5, ground=0.3)


def terracotta(color, name="terracotta"):
    g = Graph(name)
    c = lin(color)
    n = g.noise(g.pos, 24.0, 5.0)
    base = g.mix(g.rng(n, 0.3, 0.7), tuple(x * 0.70 for x in c), tuple(min(1.0, x * 1.2) for x in c))
    return g.finish(base, n, 0.004, rough=0.75, ground=0.2)


def water(color, name="water"):
    g = Graph(name)
    c = lin(color)
    w = g.noise(g.pos, 11.0, 4.0, 0.6, 1.2)
    base = g.mix(g.rng(w, 0.3, 0.7), tuple(x * 0.72 for x in c), tuple(min(1.0, x * 1.5) for x in c))
    base = g.mix(g.rng(w, 0.60, 0.68, 0.0, 0.45), base, lin((0.66, 0.84, 0.86)))
    return g.finish(base, w, 0.012, rough=0.08, spec=0.8, grime=0.5, ground=0.0)
