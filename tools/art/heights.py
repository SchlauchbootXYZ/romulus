#!/usr/bin/env python3
"""Trägt im Manifest je Gebäudebild die oberste deckende Zeile ein („top“). Daraus ergibt sich die Länge der Schatten;
ohne den Eintrag müsste das Spiel jedes Bild beim Bauen aus dem Grafikspeicher zurücklesen und stockte dabei.

Läuft am Ende von render_all.py, einzeln: python tools/art/heights.py
"""
import json
import os

import numpy as np
from PIL import Image

OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "sprites")) + "/"
SKIP = ("walker_", "worker_", "pile_", "prop_", "tree_", "rock_", "crag_", "icon_", "deco_", "bridge_", "quay_", "aqueduct_")


def top_row(img, anchor, size, res):
    """Erste Zeile (in Schritten von 3), in der über der Mitte der Grundfläche etwas Deckendes steht, sonst -1."""
    alpha = np.asarray(img.convert("RGBA"))[:, :, 3]
    h, w = alpha.shape
    x0 = min(max(int(anchor[0] - size * 14.0 * res), 0), w - 1)
    x1 = min(max(int(anchor[0] + size * 14.0 * res), 0), w - 1)
    rows = np.flatnonzero((alpha[::3, x0:x1:5] > 229).any(axis=1))
    return int(rows[0]) * 3 if len(rows) else -1


def main():
    with open(OUT + "manifest.json") as f:
        data = json.load(f)
    for key, e in data.items():
        if key.startswith(SKIP) or key[-2:] in ("_n", "_m", "_s") or "frame" in e or not e["file"].endswith(".webp") or not e["footprint"][0]:
            continue
        with Image.open(OUT + e["file"]) as img:
            e["top"] = top_row(img, e["anchor"], e["footprint"][0], e["res"])
    with open(OUT + "manifest.json", "w") as f:
        json.dump(data, f, indent=1, sort_keys=True)


if __name__ == "__main__":
    main()
