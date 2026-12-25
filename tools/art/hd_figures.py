"""Figuren, Wagen und Schiffe für die Grafikstufe Ultra: Farbe ohne Licht und Formbild wie bei den Gebäuden (hd.py),
dazu 16 Bewegungsbilder. Was unterwegs ist, kennt acht Blickrichtungen (fünf Zeilen, drei davon spiegelt das Spiel), wer am
Platz arbeitet, zwei.

Aufruf: python tools/art/hd_figures.py [Anfang des Schlüssels …]; danach hd.py --index."""
import os
import sys

import bpy
import numpy as np
from PIL import Image

import hd

RES = 5            # im Spiel um PEOPLE_SCALE verkleinert, also 6,4 Bildpunkte je Spielpixel
RES_SHIP = 6
FRAMES = int(os.environ.get("HD_FRAMES", 16))
TRAVEL = ("walker_", "worker_runner", "worker_chariot")
GAP = 4            # Rand um jedes Bild, damit die Verkleinerungen nichts vom Nachbarn aufnehmen


def muted(c):
    """Pflanzenfarben statt Leuchtfarben: Krapp, Waid und Wau sind gedeckter, als die älteren Bilder sie zeigen."""
    grey = (c @ np.array([0.25, 0.6, 0.15], np.float32))[..., None]
    top = c.max(axis=2, keepdims=True)
    vivid = np.clip((top - c.min(axis=2, keepdims=True)) / np.maximum(top, 0.004) * 1.6 - 0.6, 0, 1)
    cool = c[..., :1] < top * 0.98
    blue = c[..., 2:] > np.maximum(c[..., :1], c[..., 1:2]) * 0.98      # Blau und Purpur stechen sonst aus dem Bild
    return c + (grey * 1.15 - c) * vivid * np.where(blue, 0.60, np.where(cool, 0.42, 0.16))


class Catcher:
    """Nimmt lib.render() die Ebenen ab, statt sie einzeln zu speichern."""

    prepare = staticmethod(hd.prepare)

    @staticmethod
    def mark(lib):
        pass

    RES = RES

    def save(self, lib, exr, key, size):
        _, alpha, albedo, n, sky, pos, solid, _ = hd.surface(lib, exr, key)
        if key.startswith("walker_ship") or key.startswith("walker_boat"):
            alpha = alpha * np.clip(1.0 + pos[..., 2] / np.maximum(alpha, 0.05) / 0.07, 0, 1) ** 1.5      # der Rumpf taucht ins Wasser
        rgb, _ = hd.bleed(muted(albedo), solid, 6)
        self.color = (np.clip(np.dstack([hd.srgb(rgb), alpha]), 0, 1) * 255 + 0.5).astype(np.uint8)
        self.form = hd.shape(lib, n, pos, sky, solid)


def catalog(walkers):
    """(Schlüssel, Funktion, Radius, Höhe) aller Figuren und Schiffe."""
    import people
    import vessels
    yield from walkers.catalog_items()
    for k, fn in people.pedestrians().items():
        yield "walker_" + k, fn, 0.45, 0.85
    for k, fn, radius, _ in people.visitors():
        yield "worker_" + k, fn, radius, 0.85
    for key, (fn, radius, height, _) in vessels.CATALOG.items():
        yield key, fn, radius, height


def sheet(lib, walkers, sink, catcher, key, fn, radius, height):
    facings = walkers.FACINGS_8 if key.startswith(TRAVEL) else walkers.FACINGS
    M = walkers.clothing()
    M["iron"] = lib.mat("steel", (0.46, 0.47, 0.50), rough=0.4, noise=0.25, scale=30)      # blankes Eisen; Spiegelungen gibt es hier nicht
    bounds = [(-radius, -radius, 0), (radius, radius, 0), (0, 0, height)]
    shots, box, at = [], None, None
    for facing in facings:
        for f in range(FRAMES):
            lib.clear()
            fn(M, f / FRAMES, facing)
            a, size = lib.render(key + ".webp", (0, 0), margin=2, extra_bounds=bounds)
            c = catcher.color
            # Alle Bilder auf denselben Anker legen; gerade Werte, weil das Formbild halb so groß ist
            x, y = (int(round(v / 2)) * 2 for v in a)
            at = at or a
            rows, cols = np.where(c[..., 3].max(axis=1) > 3)[0], np.where(c[..., 3].max(axis=0) > 3)[0]
            b = (cols[0] - x, rows[0] - y, cols[-1] + 1 - x, rows[-1] + 1 - y)
            box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
            shots.append((c, catcher.form, x, y))
    left, top = (int(np.floor((v - GAP) / 2)) * 2 for v in box[:2])
    fw, fh = (int(np.ceil((v + GAP - o) / 2)) * 2 for v, o in ((box[2], left), (box[3], top)))
    n = len(facings)
    color = np.zeros((fh * n, fw * FRAMES, 4), np.uint8)
    form = np.zeros((fh * n // 2, fw * FRAMES // 2, 4), np.uint8)
    form[:] = (128, 128, 0, 231)
    for i, (c, f, x, y) in enumerate(shots):
        ox, oy = (i % FRAMES) * fw, (i // FRAMES) * fh
        for sheet_, im, k in ((color, c, 1), (form, f, 2)):
            u, v = (x + left) // k, (y + top) // k
            u0, v0 = max(u, 0), max(v, 0)
            part = im[v0:v + fh // k, u0:u + fw // k]
            py, px = oy // k + v0 - v, ox // k + u0 - u
            sheet_[py:py + part.shape[0], px:px + part.shape[1]] = part
    Image.fromarray(color, "RGBA").save(hd.OUT + key + ".webp", quality=95, alpha_quality=100, method=5)
    Image.fromarray(form, "RGBA").save(hd.OUT + key + "_f.webp", lossless=True, quality=60, method=4, exact=True)
    sink.add(key, None, [-left, -top], [fw * FRAMES, fh * n], [0, 0], frame=[fw, fh], frames=FRAMES, dirs=["se", "ne", "s", "n", "e"][:n], res=catcher.RES)


def crowds(lib, sink, catcher, wanted):
    """Zuschauer auf den Rängen, vier Bilder je Blickrichtung"""
    import buildings
    import games
    items = {**buildings.catalog(), **games.catalog()}
    for key in games.SEATS:
        if not wanted(key + "_crowd"):
            continue
        catcher.RES = sink.res = RES
        lib.set_resolution(RES)
        lib.clear()
        fn, size = items[key]
        games.render_crowd(key, fn, size, hd.OUT, sink)


def main():
    import lib
    import walkers
    only = tuple(sys.argv[1:]) or None
    catcher = Catcher()
    lib.HD = catcher
    lib.mt.FINE = True
    lib.init()
    lib.set_variant(0)
    bpy.context.scene.render.use_persistent_data = True      # Werkstoffe zwischen den Bildern behalten: dreimal so schnell
    if "HD_THREADS" in os.environ:
        bpy.context.scene.render.threads_mode = "FIXED"
        bpy.context.scene.render.threads = int(os.environ["HD_THREADS"])
    sink = hd.Sink(lib, only)
    done = set(sink.data) if "HD_KEEP" in os.environ else ()
    only_exact = "HD_EXACT" in os.environ

    def wanted(key):
        if key in done:
            return False
        return not only or (key in only if only_exact else key.startswith(only))

    for key, fn, radius, height in catalog(walkers):
        if wanted(key):
            catcher.RES = RES_SHIP if key.startswith("walker_ship") else RES
            lib.set_resolution(catcher.RES)
            sheet(lib, walkers, sink, catcher, key, fn, radius, height)
    crowds(lib, sink, catcher, wanted)


if __name__ == "__main__":
    main()
