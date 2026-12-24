#!/usr/bin/env python3
"""Rendert zu Gebäuden, Bäumen, Felsen und Schmuck ein Formbild: assets/sprites/<Bild>_g.webp.

Rot und Grün tragen die Flächenrichtung im Bild (rechts, oben), Blau die Höhe über dem Boden in Spielpixeln. Damit
beleuchtet das Spiel in der Grafikstufe Ultra (src/view/relight.gd). Halbe Kantenlänge genügt, die Farbe bleibt scharf.
Die Szenen entstehen aus denselben Skripten und Zufallswerten wie die Bilder; geprüft wird, dass die Umrisse passen.

    python tools/art/relief.py                       # alles
    python tools/art/relief.py house_pleb_4 temple   # nur Schlüssel mit diesen Präfixen (mehrere Aufrufe parallel möglich)
    python tools/art/relief.py --index               # danach, vor und nach dem ersten Import: Manifest und Importregeln
"""
import json
import os
import sys
import tempfile

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "sprites")) + "/"
MODULES = ["nature", "houses", "buildings", "games", "waterworks", "ornaments"]


def halve(a):
    h, w = a.shape[:2]
    a = np.pad(a, ((0, h % 2), (0, w % 2), (0, 0)), mode="edge")
    return a.reshape(a.shape[0] // 2, 2, a.shape[1] // 2, 2, -1).mean(axis=(1, 3))


def bleed(rgb, solid, rounds=6):
    """Zieht die Werte über den Umriss hinaus, damit am Rand nichts Fremdes hineingemischt wird."""
    rgb = rgb * solid[..., None]
    w = solid.astype(np.float32)
    for _ in range(rounds):
        s, c = np.zeros_like(rgb), np.zeros_like(w)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            s += np.roll(rgb, (dy, dx), (0, 1))
            c += np.roll(w, (dy, dx), (0, 1))
        grow = (w == 0) & (c > 0)
        rgb[grow] = s[grow] / c[grow][:, None]
        w[grow] = 1
    rgb[w == 0] = (128, 128, 0)
    return rgb


def pack(src, key, entry, anchor):
    im = Image.open(src).convert("RGBA")
    ref = np.asarray(Image.open(OUT + entry["file"]).convert("RGBA"))
    # Je nach Blender-Fassung rundet die Bildgröße um ein, zwei Punkte anders: am Ankerpunkt ausrichten
    dx, dy = (round(entry["anchor"][i] - anchor[i]) for i in (0, 1))
    if im.size != ref.shape[1::-1] and max(abs(dx), abs(dy), abs(im.width - ref.shape[1]), abs(im.height - ref.shape[0])) <= 4:
        moved = Image.new("RGBA", ref.shape[1::-1])
        moved.paste(im, (dx, dy))
        im = moved
    a = np.asarray(im).astype(np.float32)
    if a.shape != ref.shape:
        return "Größe %s statt %s" % (a.shape[1::-1], ref.shape[1::-1])
    mine, theirs = a[..., 3] > 200, ref[..., 3] > 252
    off = float((mine != theirs)[2:-2, 2:-2].sum()) / max(theirs.sum(), 1)
    alpha = a[..., 3:] / 255.0
    small = halve(np.concatenate([a[..., :3] * alpha, alpha], axis=2))
    cover = small[..., 3]
    rgb = small[..., :3] / np.maximum(cover, 1e-3)[..., None]
    rgb = bleed(rgb, cover > 0.3)
    # Richtung in 64, Höhe in 256 Stufen: mehr nutzt der Shader nicht, und die Datei bleibt klein
    rgb[..., :2] = np.round(rgb[..., :2] / 4.0) * 4.0
    Image.fromarray(np.clip(np.round(rgb), 0, 255).astype(np.uint8), "RGB").save(OUT + key + "_g.webp", lossless=True, quality=100, method=6)
    return "Umriss weicht um %.1f %% ab" % (off * 100) if off > 0.06 else ""


class Sink:
    """Nimmt die Einträge der Skripte entgegen, statt sie ins Manifest zu schreiben."""

    def __init__(self, folder, known):
        self.folder, self.known, self.data = folder, known, dict(known)

    def add(self, key, file, anchor, size, footprint, **extra):
        path = self.folder + file
        if key in self.known and not key.endswith("_s") and "frame" not in extra:
            note = pack(path, key, self.known[key], anchor)
            print("%-28s %s" % (key, note or "ok"), flush=True)
        if os.path.exists(path):
            os.remove(path)

    def save(self):
        pass


def index():
    with open(OUT + "manifest.json") as f:
        data = json.load(f)
    count = 0
    for key, e in data.items():
        e.pop("relief", None)
        if os.path.exists(OUT + key + "_g.webp"):
            e["relief"] = True
            count += 1
            # Verlustfrei einlesen: Verwaschene Richtungen ergäben Flecken im Licht
            note = OUT + key + "_g.webp.import"
            if os.path.exists(note):
                with open(note) as f:
                    text = f.read()
                if "compress/mode=1" in text:
                    with open(note, "w") as f:
                        f.write(text.replace("compress/mode=1", "compress/mode=0"))
    with open(OUT + "manifest.json", "w") as f:
        json.dump(data, f, indent=1, sort_keys=True)
    print(count, "Formbilder")


def main():
    if "--index" in sys.argv:
        return index()
    import lib
    lib.RELIEF = True
    lib.init()
    only = tuple(sys.argv[1:]) or None
    with open(OUT + "manifest.json") as f:
        known = json.load(f)
    with tempfile.TemporaryDirectory() as folder:
        sink = Sink(folder + "/", known)
        for name in MODULES:
            __import__(name).render_all(folder + "/", sink, only)


if __name__ == "__main__":
    main()
