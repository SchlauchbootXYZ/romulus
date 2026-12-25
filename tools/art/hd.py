#!/usr/bin/env python3
"""Rendert die Bilder der Grafikstufe Ultra: jedes Bild als Ebenen ohne eingemaltes Licht, damit das Spiel sie beleuchtet.

Für jeden Schlüssel entstehen in assets/hd zwei Dateien:
    <Bild>.webp     Farbe ohne Licht und Schatten, Alpha = Umriss
    <Bild>_f.webp   Form: Rot und Grün Flächenrichtung im Bild (rechts, oben), Blau Höhe über dem Boden in Spielpixeln,
                    Alpha offener Himmel (Umgebungsverdeckung mit Lichtrückwurf vom Boden); halbe Kantenlänge
    <Bild>_m.webp   nur Wohnhäuser: Farbflächen für Dach und Putz, siehe solid.gdshader
Die Szenen kommen aus denselben Skripten wie die übrigen Bilder; ein einziger Cycles-Lauf liefert alle Ebenen.

    python tools/art/hd.py house_pleb_6 temple_ tree_mixed_1     # Schlüssel mit diesen Präfixen, mehrere Aufrufe parallel möglich
    HD_KEEP=1 python tools/art/hd.py …                           # lässt stehen, was im Verzeichnis schon verzeichnet ist
    python tools/art/hd.py --index                               # danach, vor dem Import in Godot
"""
import json
import os
import re
import sys
import tempfile
import zlib

import bpy
import numpy as np
from mathutils import Vector
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "hd")) + "/"
OUT = os.environ.get("HD_OUT", OUT)       # Proben woandershin
RES = 6                 # Bildpunkte je Spielpixel: Beim nächsten Zoom in 4K (Faktor 6) liegt ein Bildpunkt auf einem
SAMPLES = int(os.environ.get("HD_SAMPLES", 24))
MODULES = ["nature", "houses", "buildings", "games", "waterworks", "ornaments"]
LAWNS = ("garden_", "park", "rose_garden", "sacred_grove", "flowerbed_", "meadow_", "horti", "pond_garden", "orchard", "grotto", "copse", "temple_diana", "mausoleum")
PLANTS = ("tree_", "plant_")
HARD = ("tree_", "rock_", "crag_", "prop_", "aqueduct", "bridge_", "quay_", "wall_stone", "hedge_row", "fence", "balustrade", "colonnade", "garden_wall", "box_hedge", "archway", "ruin_",
        "dock_", "fishing_wharf_", "jetty_", "lighthouse_", "naval_harbour_", "promenade_", "shipyard_", "deco_", "circus_spina", "circus_front")

SHORE = ("bridge_", "quay_", "dock_", "fishing_wharf_", "jetty_", "lighthouse_", "naval_harbour_", "promenade_", "shipyard_")


def prepare(scene):
    """Licht nur noch als gleichmäßiger Himmel mit warmem Rückwurf vom Boden; alle Ebenen in eine EXR-Datei."""
    if scene.get("hd"):
        return
    scene["hd"] = True
    bpy.data.objects["sun"].hide_render = True
    t = scene.world.node_tree
    bg = t.nodes["Background"]
    pos, sep, ramp = t.nodes.new("ShaderNodeTexCoord"), t.nodes.new("ShaderNodeSeparateXYZ"), t.nodes.new("ShaderNodeMapRange")
    t.links.new(pos.outputs["Generated"], sep.inputs[0])
    t.links.new(sep.outputs[2], ramp.inputs[0])
    for i, v in enumerate((-0.05, 0.10, 0.34, 1.0)):
        ramp.inputs[i + 1].default_value = v
    t.links.new(ramp.outputs[0], bg.inputs[0])
    bg.inputs[1].default_value = 1.0
    c = scene.cycles
    c.samples = SAMPLES
    c.use_adaptive_sampling = False
    c.max_bounces, c.diffuse_bounces, c.glossy_bounces = 2, 2, 1
    v = scene.view_layers[0]
    v.use_pass_diffuse_color = v.use_pass_glossy_color = v.use_pass_normal = v.use_pass_position = v.use_pass_object_index = v.use_pass_material_index = True
    s = scene.render.image_settings
    if hasattr(s, "media_type"):
        s.media_type = "MULTI_LAYER_IMAGE"
    s.file_format = "OPEN_EXR_MULTILAYER"
    s.color_depth = "32"


def layers(path):
    import OpenEXR
    with OpenEXR.File(path, separate_channels=True) as f:
        ch = {".".join(k.split(".")[-2:]): v.pixels for part in f.parts for k, v in part.channels.items()}
    if os.environ.get("HD_DEBUG"):
        print(sorted(ch), flush=True)
    return lambda name, parts: np.dstack([ch["%s.%s" % (name, p)] for p in parts]).astype(np.float32)


def srgb(x):
    x = np.clip(x, 0, 1)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * x ** (1 / 2.4) - 0.055)


def bleed(a, solid, rounds):
    """Zieht Werte über den Umriss hinaus, damit am Rand nichts Fremdes hineingemischt wird."""
    a = a * solid[..., None]
    w = solid.astype(np.float32)
    for _ in range(rounds):
        s, c = np.zeros_like(a), np.zeros_like(w)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            s += np.roll(a, (dy, dx), (0, 1))
            c += np.roll(w, (dy, dx), (0, 1))
        grow = (w == 0) & (c > 0)
        a[grow] = s[grow] / c[grow][:, None]
        w[grow] = 1
    return a, w > 0


def halve(a):
    a = np.pad(a, ((0, a.shape[0] % 2), (0, a.shape[1] % 2), (0, 0)), mode="edge")
    return a.reshape(a.shape[0] // 2, 2, a.shape[1] // 2, 2, -1).mean(axis=(1, 3))


def worn_edge(key, pos, size):
    """Deckung des mitgebauten Bodens: läuft zum Rand des Grundstücks unregelmäßig aus."""
    from soften import noise
    h, w = pos.shape[:2]
    rng = np.random.default_rng(zlib.crc32(re.sub(r"_r\d$", "", key).encode()))
    tile = 32.0 * RES
    n = 0.50 * noise(w, h, tile * 0.42, rng) + 0.30 * noise(w, h, tile * 0.15, rng) + 0.20 * noise(w, h, tile * 0.045, rng)
    x, y = pos[..., 0], -pos[..., 1]
    d = np.minimum(np.minimum(x, size - x), np.minimum(y, size - y))
    reach = min(0.13 + 0.05 * size, 0.34) * (1.45 if key.startswith(LAWNS) else 1.0)
    t = np.clip((d + (n - 0.62) * reach * 1.9) / (reach * 0.62) + 0.10, 0, 1)
    return t * t * (3 - 2 * t)


def mark(lib):
    """Kennzahlen je Objekt und Werkstoff, damit Boden, Dach und Putz im Bild wiederzufinden sind."""
    for ob in bpy.data.collections[lib.ASSET_COLLECTION].objects:
        ob.pass_index = 1 if ob.name.startswith("ground") else 0
    names = {m.name: k for k, m in lib.M().items() if isinstance(m, bpy.types.Material)}
    for m in bpy.data.materials:
        k = names.get(m.name, m.name)
        m.pass_index = 1 if k.startswith("tiles") or k.startswith("roof_tiles") else 2 if k.startswith("plaster") else 0


def surface(lib, exr, key):
    """Farbe des Stoffs, Flächenrichtung, offener Himmel und Ort jedes Bildpunkts."""
    get = layers(exr)
    combined = get("Combined", "RGBA")
    alpha = combined[..., 3]
    albedo = get("Diffuse Color", "RGB")
    normal, pos = get("Normal", "XYZ"), get("Position", "XYZ")
    solid = alpha > 0.5
    ground = get("Object Index", "X")[..., 0] == 1
    # Metall streut nicht: seine Farbe steckt im Glanz
    gloss = get("Glossy Color", "RGB")
    metal = (gloss.max(axis=2) > 0.12) & (gloss.max(axis=2) > albedo.max(axis=2)) & (combined[..., :3].max(axis=2) > 0.01)
    albedo[metal] = np.maximum(albedo, gloss * 0.80)[metal]
    lum = np.array([0.25, 0.6, 0.15], np.float32)
    sky = np.clip((combined[..., :3] @ lum) / np.maximum(albedo @ lum, 0.004), 0, 1)
    sky[metal] = 0.8

    right, up, fwd = (np.array(v) for v in lib._cam_basis())
    n = normal / np.maximum(np.linalg.norm(normal, axis=2, keepdims=True), 1e-4)
    n = np.where((n @ fwd)[..., None] > 0, -n, n)
    if key.startswith(PLANTS):
        # Laub leuchtet als Ganzes: Die Richtung der Blätter mischt sich mit der Rundung der Krone
        crown = solid & (pos[..., 2] > 0.25)
        if crown.any():
            c = pos[crown]
            mid = np.array([c[:, 0].mean(), c[:, 1].mean(), c[:, 2].min() * 0.55 + c[:, 2].mean() * 0.45])
            spread = np.maximum(c.std(axis=0), 0.05)
            r = (c - mid) / spread
            r /= np.maximum(np.linalg.norm(r, axis=1, keepdims=True), 1e-3)
            m = n[crown] * 0.55 + r * 0.75
            n[crown] = m / np.maximum(np.linalg.norm(m, axis=1, keepdims=True), 1e-3)
    return get, alpha, albedo, n, sky, pos, solid, ground


def shape(lib, n, pos, sky, solid):
    """Formbild in halber Auflösung: Richtung im Bild (RG), Höhe (B), offener Himmel (A)."""
    right, up, _ = (np.array(v) for v in lib._cam_basis())
    form = np.dstack([(n @ right) * 0.5 + 0.5, (n @ up) * 0.5 + 0.5, np.clip(pos[..., 2] * lib.TILE_Z, 0, 254) / 255.0, sky]) * solid[..., None]
    small = halve(np.dstack([form, solid.astype(np.float32)]))
    cover = small[..., 4]
    f, filled = bleed(small[..., :4] / np.maximum(cover, 1e-3)[..., None], cover > 0.3, 6)
    f[~filled] = (0.5, 0.5, 0.0, 0.9)
    f[..., 3] = np.minimum(f[..., 3], 0.97)         # 1 heißt im Spiel: älteres Bild mit eingemaltem Licht
    f = np.clip(np.round(f * 255), 0, 255)
    f[..., 3] = np.round(f[..., 3] / 3.0) * 3.0      # feinere Stufen sieht niemand
    return np.clip(f, 0, 255).astype(np.uint8)


def standing_crop(key, color, form):
    """Halme und Reben fangen das Licht als dichter Bestand von oben, nicht jedes Blatt für sich. color, form: 0..255."""
    r, g, b = (color[..., i].astype(np.float32) for i in range(3))
    tall = form[..., 2]
    leaf = (g > r * 0.98) & (g > b * 1.18) & (tall < 45)
    ripe = (g > r * 0.74) & (r > b * 1.5) & (r > 95) & (tall < 13) if key.startswith("farm_wheat") else np.zeros_like(leaf)
    f = form.astype(np.float32) / 255.0
    n = f[..., :2] * 2 - 1
    n = n * 0.45 + np.array([0.0, 0.64 * 0.866], np.float32)
    light = np.clip(0.26 + 0.68 * f[..., 3], 0, 0.95)
    new = np.dstack([n * 0.5 + 0.5, f[..., 2], light])
    w = (leaf | ripe) & (form[..., 3] > 0)
    out = form.copy()
    out[w] = np.clip(np.round(new[w] * 255), 0, 255).astype(np.uint8)
    return out


def save(lib, exr, key, size):
    get, alpha, albedo, n, sky, pos, solid, ground = surface(lib, exr, key)
    out = alpha.copy()
    if key.startswith(SHORE):
        # Was unter der Wasserlinie steht, verliert sich im Wasser
        out *= np.clip(1.0 + pos[..., 2] / np.maximum(alpha, 0.05) / (0.06 if key.startswith("quay_") else 0.16), 0, 1) ** 1.5
    if not key.startswith(HARD) and size[0] >= 1:
        flat = Image.fromarray(((ground | (pos[..., 2] < (0.11 if key.startswith(LAWNS) else 0.03)) & solid) * 255).astype(np.uint8))
        flat = np.asarray(flat.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(1.5))).astype(np.float32) / 255.0
        # die geglätteten Bildpunkte am Umriss des Bodens gehören dazu, sonst bliebe seine Raute als feine Linie stehen
        near = np.asarray(Image.fromarray((ground * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(7))) > 0
        wall = np.asarray(Image.fromarray((solid & ~ground & (pos[..., 2] > 0.03)).astype(np.uint8) * 255).filter(ImageFilter.MaxFilter(3))) > 0
        x, y = pos[..., 0], -pos[..., 1]
        inner = np.minimum(np.minimum(x, size[0] - x), np.minimum(y, size[0] - y))
        rim = near & ((alpha < 0.999) | (inner < 0.05)) & ~wall
        flat[rim] = 1.0
        edge = worn_edge(key, pos, size[0]) * np.clip((inner - 0.02) / 0.05, 0, 1)
        edge[near & (alpha < 0.999) & ~wall] = 0.0
        out = out * (1 - flat * (1 - edge))
    rgb, _ = bleed(albedo.copy(), alpha > 0.9, 10)
    img = np.dstack([srgb(rgb), out])
    img[out < 0.004] = 0
    Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT + key + ".webp", quality=97, alpha_quality=100, method=5)

    form = shape(lib, n, pos, sky, solid)
    if key.startswith("farm_"):
        form = standing_crop(key, halve(srgb(rgb) * 255), form)
    Image.fromarray(form, "RGBA").save(OUT + key + "_f.webp", lossless=True, quality=60, method=4, exact=True)
    if key.startswith("house_"):
        what = get("Material Index", "X")[..., 0]
        m = np.dstack([(what == 1) & solid, (what == 2) & solid, np.zeros_like(solid)]).astype(np.float32)
        Image.fromarray((halve(m) * 255).astype(np.uint8), "RGB").save(OUT + key + "_m.webp", quality=70, method=5)


def trim(key, anchor, size):
    """Schneidet leeren Rand ab und gibt den neuen Anker und die Größe zurück."""
    with Image.open(OUT + key + ".webp") as im:
        im = im.convert("RGBA")
    b = im.getchannel("A").getbbox()
    b = tuple(v // 2 * 2 for v in b[:2]) + tuple((v + 1) // 2 * 2 for v in b[2:])
    im.crop(b).save(OUT + key + ".webp", quality=97, alpha_quality=100, method=5)
    with Image.open(OUT + key + "_f.webp") as f:
        f = f.convert("RGBA")
    f.crop(tuple(v // 2 for v in b)).save(OUT + key + "_f.webp", lossless=True, quality=60, method=4, exact=True)
    return [round(anchor[0] - b[0], 2), round(anchor[1] - b[1], 2)], [b[2] - b[0], b[3] - b[1]]


class Sink:
    """Nimmt die Einträge der Skripte entgegen und schreibt sie ins Verzeichnis der Ultra-Bilder."""

    def __init__(self, lib, only):
        self.book = lib.Manifest(OUT + "manifest.json")
        self.data = self.book.data
        self.res = RES

    def add(self, key, file, anchor, size, footprint, **extra):
        if anchor is not None:
            self.book.fresh[key] = {"anchor": anchor, "size": size, "footprint": footprint, "res": self.res, **extra}
            self.book.save()
            import_rules(f for f in (key + ".webp", key + "_f.webp", key + "_m.webp") if os.path.exists(OUT + f))
            print(key, size, flush=True)

    def save(self):
        self.book.save()


IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://assets/hd/%s"

[params]

compress/mode=%d
mipmaps/generate=true
process/fix_alpha_border=%s
detect_3d/compress_to=1
"""


def import_rules(files):
    """Alles verlustfrei einlesen, bei Formbildern die Farben nicht an den Umriss anpassen: Alpha ist dort kein Umriss."""
    for f in files:
        note = OUT + f + ".import"
        if not os.path.exists(note):
            form = f.endswith("_f.webp")
            with open(note, "w") as out:
                out.write(IMPORT % (f, 0, "false" if form else "true"))


def level():
    """Alle Stellungen eines Schöpfrads bekommen dieselbe Bildgröße: Im Spiel wechselt nur das Bild, nicht sein Platz."""
    with open(OUT + "manifest.json") as f:
        data = json.load(f)
    for suffix in ("", "_r1", "_r2", "_r3"):
        keys = [k for k in ["waterwheel" + suffix] + ["waterwheel_f%d%s" % (i, suffix) for i in range(1, 8)] if k in data]
        above = max((data[k]["anchor"][1] for k in keys), default=0)
        tall = max((data[k]["size"][1] for k in keys), default=0)
        for k in keys:
            e = data[k]
            top, more = int(round(above - e["anchor"][1])), tall - e["size"][1]
            if more <= 0:
                continue
            for file, y, n in ((k + ".webp", top, more), (k + "_f.webp", top // 2, more // 2)):
                with Image.open(OUT + file) as im:
                    im = im.convert("RGBA")
                big = Image.new("RGBA", (im.width, im.height + n), im.getpixel((0, 0)))
                big.paste(im, (0, y))
                big.save(OUT + file, lossless=True, quality=60, method=4, exact=True)
            e["anchor"][1] = round(e["anchor"][1] + top, 2)
            e["size"][1] = tall
    with open(OUT + "manifest.json", "w") as f:
        json.dump(data, f, indent=1, sort_keys=True)


def index():
    """Einmal nach mehreren Läufen: Importregeln ergänzen und Himmelswerte begrenzen."""
    names = sorted(f for f in os.listdir(OUT) if f.endswith(".webp"))
    for f in names:
        if f.endswith("_f.webp") and not f.startswith("ground_"):
            with Image.open(OUT + f) as im:
                a = np.array(im.convert("RGBA"))
            if a[..., 3].max() > 247:
                a[..., 3] = np.minimum(a[..., 3], 247)
                Image.fromarray(a, "RGBA").save(OUT + f, lossless=True, quality=60, method=4, exact=True)
    level()
    import_rules(names)
    print(len(names), "Dateien,", sum(os.path.getsize(OUT + f) for f in names) // 1000000, "MB")


def main():
    if "--index" in sys.argv:
        return index()
    import lib
    only = tuple(sys.argv[1:]) or None
    os.makedirs(OUT, exist_ok=True)
    lib.HD = sys.modules["__main__"]
    lib.mt.FINE = True
    lib.init()
    lib.set_resolution(RES)
    bpy.context.scene.render.use_persistent_data = True      # Werkstoffe zwischen den Bildern behalten
    if "HD_THREADS" in os.environ:          # mehrere Läufe nebeneinander
        bpy.context.scene.render.threads_mode = "FIXED"
        bpy.context.scene.render.threads = int(os.environ["HD_THREADS"])
    sink = Sink(lib, only)
    if "HD_KEEP" in os.environ:
        done, fresh = dict(sink.data), lib.render

        def render(path, *args, **kw):
            old = done.get(os.path.basename(path)[:-5])
            return (None, None) if old else fresh(path, *args, **kw)
        lib.render = render
    for name in MODULES:
        __import__(name).render_all("", sink, only)


if __name__ == "__main__":
    main()
