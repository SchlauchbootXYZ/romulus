#!/usr/bin/env python3
"""Rendert alle Sprites nach assets/sprites und schreibt manifest.json.

Aufruf (mit Blender als Python-Modul, `pip install bpy`):
    python tools/art/render_all.py              # alles
    python tools/art/render_all.py tree_ farm_  # nur Schlüssel mit diesen Präfixen
"""
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lib  # noqa: E402

OUT = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "sprites")) + "/"


def main():
    args = sys.argv[1:]
    lib.LIGHTS = "--lights" in args   # Nachtbilder der Gebäude (Schlüssel mit Endung _n)
    lib.MASKS = "--masks" in args     # Farbflächen der Wohnhäuser (Endung _m)
    only = tuple(a for a in args if not a.startswith("--")) or None
    os.makedirs(OUT, exist_ok=True)
    lib.init()
    manifest = lib.Manifest(OUT + "manifest.json")
    start = time.time()
    if not lib.LIGHTS and not lib.MASKS:
        import nature
        nature.render_all(OUT, manifest, only)
    for modname in ["houses"] if lib.MASKS else ["houses", "buildings", "games", "waterworks"] if lib.LIGHTS else ["houses", "buildings", "games", "waterworks", "ornaments", "walkers", "vessels", "people", "icons"]:
        path = os.path.join(HERE, modname + ".py")
        if os.path.exists(path):
            mod = __import__(modname)
            mod.render_all(OUT, manifest, only)
    manifest.save()
    import heights
    heights.main()
    print("Fertig in %.1f s, %d Einträge" % (time.time() - start, len(manifest.data)))


if __name__ == "__main__":
    main()
