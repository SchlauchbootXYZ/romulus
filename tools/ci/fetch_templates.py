#!/usr/bin/env python3
"""Lädt nur die benötigten Godot-Exportvorlagen (Linux, mit --macos auch macOS).

Das offizielle Vorlagenarchiv (.tpz) ist über 1 GB groß und enthält alle
Plattformen. Weil es ein ZIP ist, lassen sich einzelne Einträge per
HTTP-Range-Anfrage gezielt lesen; so wird nur ein Bruchteil übertragen.

Aufruf: python3 tools/ci/fetch_templates.py [--macos] [Version, z. B. 4.8-stable]
"""
import io
import os
import ssl
import sys
import urllib.request
import zipfile

WANTED = ["version.txt", "linux_release.x86_64", "linux_debug.x86_64"]


class RangeFile(io.RawIOBase):
    """Nur-Lese-Datei, die Bytes bei Bedarf per HTTP-Range nachlädt."""

    def __init__(self, url: str):
        cafile = os.environ.get("SSL_CERT_FILE")
        self.ctx = ssl.create_default_context(cafile=cafile) if cafile else ssl.create_default_context()
        with urllib.request.urlopen(urllib.request.Request(url, method="HEAD"), context=self.ctx) as r:
            self.url = r.geturl()
            self.size = int(r.headers["Content-Length"])
        self.pos = 0

    def readable(self):
        return True

    def seekable(self):
        return True

    def tell(self):
        return self.pos

    def seek(self, off, whence=0):
        self.pos = off if whence == 0 else self.pos + off if whence == 1 else self.size + off
        return self.pos

    def readinto(self, b):
        n = min(len(b), self.size - self.pos)
        if n <= 0:
            return 0
        req = urllib.request.Request(self.url, headers={"Range": f"bytes={self.pos}-{self.pos + n - 1}"})
        with urllib.request.urlopen(req, context=self.ctx) as r:
            if r.status != 206:
                raise RuntimeError("Server unterstützt keine Range-Anfragen")
            data = r.read()
        b[: len(data)] = data
        self.pos += len(data)
        return len(data)


def main() -> None:
    args = [a for a in sys.argv[1:] if a != "--macos"]
    wanted = WANTED + (["macos.zip"] if "--macos" in sys.argv else [])
    release = args[0] if args else os.environ.get("GODOT_RELEASE", "4.8-stable")
    url = f"https://github.com/godotengine/godot/releases/download/{release}/Godot_v{release}_export_templates.tpz"
    version = release.replace("-", ".")
    dest = os.path.join(os.path.expanduser("~"), ".local", "share", "godot", "export_templates", version)
    os.makedirs(dest, exist_ok=True)
    archive = zipfile.ZipFile(io.BufferedReader(RangeFile(url), buffer_size=1 << 20))
    for name in wanted:
        info = archive.getinfo("templates/" + name)
        print(f"{name}: {info.file_size / (1 << 20):.0f} MiB", flush=True)
        target = os.path.join(dest, name)
        with archive.open(info) as src, open(target, "wb") as out:
            while chunk := src.read(8 << 20):
                out.write(chunk)
        if name.startswith("linux_"):
            os.chmod(target, 0o755)
    print("Vorlagen in", dest)


if __name__ == "__main__":
    main()
