"""Figuren, Lasttiere, Karren und Arbeiter mit Animation (8 Bilder, Richtungen SE = +x und NE = -y).
SW und NW entstehen im Spiel durch horizontales Spiegeln.

Alle Figuren werden in einem eigenen Achsensystem gebaut: f = vorwärts, r = zur Seite, z = nach oben."""
import math
import os
import random
import numpy as np
import lib
import materials as mt
from PIL import Image

FRAMES = 8
TAU = math.tau


class Rig:
    """Lokales Achsensystem einer Figur."""

    def __init__(self, x=0.0, y=0.0, facing=(1, 0), s=1.0, z=0.0):
        self.x, self.y, self.z, self.s = x, y, z, s
        self.fx, self.fy = facing

    def p(self, f, r, z):
        s = self.s
        return (self.x + (self.fx * f - self.fy * r) * s, self.y + (self.fy * f + self.fx * r) * s, self.z + z * s)

    def sub(self, f=0.0, r=0.0, z=0.0, s=1.0, turn=False):
        x, y, zz = self.p(f, r, z)
        return Rig(x, y, (-self.fy, self.fx) if turn else (self.fx, self.fy), self.s * s, zz)

    # ---- Grundformen
    def loft(self, rings, mat, smooth=True, cap=True):
        n = len(rings[0])
        verts = [self.p(*v) for ring in rings for v in ring]
        faces = [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i) for k in range(len(rings) - 1) for i in range(n)]
        if cap:
            faces += [tuple(range(n - 1, -1, -1)), tuple(range((len(rings) - 1) * n, len(rings) * n))]
        return lib.mesh("loft", verts, faces, mat, smooth=smooth)

    def tube(self, pts, radii, mat, seg=9, flat=1.0):
        """Glatter Schlauch entlang von Punkten; flat < 1 macht ihn bandförmig."""
        P = np.array(pts, dtype=float)
        rings = []
        for i in range(len(P)):
            t = P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]
            t = t / (np.linalg.norm(t) + 1e-9)
            up = np.array([0, 0, 1.0]) if abs(t[2]) < 0.9 else np.array([1.0, 0, 0])
            u = np.cross(t, up)
            u /= np.linalg.norm(u)
            w = np.cross(t, u)
            rr = radii[i] if hasattr(radii, "__len__") else radii
            rings.append([tuple(P[i] + (u * math.cos(a) * flat + w * math.sin(a)) * rr) for a in np.linspace(0, TAU, seg, endpoint=False)])
        return self.loft(rings, mat)

    def ball(self, f, r, z, rf, mat, rr=None, rz=None, seg=14, rings=10, tilt=0.0):
        rr = rf if rr is None else rr
        rz = rf if rz is None else rz
        rows = []
        for k in range(rings + 1):
            t = -math.pi / 2 + math.pi * k / rings
            c, sn = max(math.cos(t), 0.02), math.sin(t)
            row = []
            for i in range(seg):
                a = TAU * i / seg
                a0, a2 = math.cos(a) * c * rf, sn * rz
                row.append((f + a0 * math.cos(tilt) + a2 * math.sin(tilt), r + math.sin(a) * c * rr, z + a2 * math.cos(tilt) - a0 * math.sin(tilt)))
            rows.append(row)
        return self.loft(rows, mat)

    def slab(self, f0, r0, z0, f1, r1, z1, mat):
        """Quader im lokalen System."""
        if abs(self.fx) > 0.01 and abs(self.fy) > 0.01:   # schräge Blickrichtung
            v = [self.p(f, r, z) for z in (z0, z1) for (f, r) in ((f0, r0), (f1, r0), (f1, r1), (f0, r1))]
            return lib.mesh("slab", v, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], mat)
        a, b = self.p(f0, r0, z0), self.p(f1, r1, z1)
        return lib.box(min(a[0], b[0]), min(a[1], b[1]), min(a[2], b[2]), max(a[0], b[0]), max(a[1], b[1]), max(a[2], b[2]), mat, bevel=0.002 * self.s)

    def pot(self, f, r, z, h, mat, w=1.0, handles=True):
        """Amphore, aufrecht."""
        prof = [(0.0, 0.10), (0.12, 0.17), (0.35, 0.30), (0.58, 0.34), (0.74, 0.24), (0.84, 0.12), (0.93, 0.11), (1.0, 0.15)]
        self.loft([[(f + math.cos(a) * rr * h * w, r + math.sin(a) * rr * h * w, z + t * h) for a in np.linspace(0, TAU, 14, endpoint=False)] for (t, rr) in prof], mat)
        if handles:
            for k in (-1, 1):
                self.tube([(f, r + k * 0.11 * h * w, z + 0.92 * h), (f, r + k * 0.27 * h * w, z + 0.88 * h), (f, r + k * 0.28 * h * w, z + 0.68 * h)],
                          0.028 * h, mat, seg=6)


def ring(z, rf, rr, cf=0.0, cr=0.0, folds=0.0, k=9, ph=0.0, seg=36, dz=0.0):
    out = []
    for i in range(seg):
        a = TAU * i / seg
        m = 1.0 + folds * (0.6 * math.sin(k * a + ph) + 0.4 * math.sin((k * 2 - 3) * a + ph * 1.7))
        out.append((cf + math.cos(a) * rf * m, cr + math.sin(a) * rr * m, z + dz * math.cos(a)))
    return out


def ik(a, b, l1, l2, bend):
    """Zwei-Gelenk-Kette von a nach b; bend zeigt grob in Richtung des mittleren Gelenks."""
    a, b, bend = np.array(a, float), np.array(b, float), np.array(bend, float)
    d = b - a
    L = np.linalg.norm(d) + 1e-9
    m = min(L, (l1 + l2) * 0.999)
    d = d / L
    b = a + d * m
    x = (l1 * l1 - l2 * l2 + m * m) / (2 * m)
    h = math.sqrt(max(0.0, l1 * l1 - x * x))
    n = bend - d * np.dot(bend, d)
    n = n / (np.linalg.norm(n) + 1e-9)
    return a + d * x + n * h, b


def person(M, phase, cloth, rig=None, long=False, toga=None, cloak=None, sash=None, hair="short", hair_mat="hair", hands=None, lean=0.0,
           stride=1.0, sleeves=True, legs="skin", squat=0.0, feet=None, tunic="cloth_white", skin="skin", beard=False, armor=None):
    """Eine Figur, etwa 0,59 Felder hoch. hands: (rechts, links) als Zielpunkte (f, r, z) oder None für Pendeln."""
    R = rig
    w = phase * TAU
    if long and stride == 1.0:
        stride = 0.62  # langes Gewand, kleinere Schritte
    skin_m, cl = M[skin], M[cloth]
    lt, ls = 0.140, 0.135  # Ober-/Unterschenkel
    # --- Beine: Schwung aus der Hüfte, Knie beugt beim Vorholen
    joints = []
    for side, off in ((-1, 0.0), (1, math.pi)):
        if feet is not None:
            joints.append(None)
            continue
        th = math.radians(25 * stride) * math.sin(w + off)
        kn = math.radians(5 + 42 * stride * max(0.0, math.cos(w + off)))
        joints.append((th, kn))
    drop = [0.275 if j is None else math.cos(j[0]) * lt + math.cos(j[0] - j[1]) * ls for j in joints]
    hip = max(drop) + 0.018 - squat
    spread = 0.0
    for i, side in enumerate((-1, 1)):
        h = np.array([0.0, side * 0.030, hip])
        if joints[i] is None:
            foot = np.array([feet[i][0], feet[i][1], (feet[i][2] if len(feet[i]) > 2 else 0.0) + 0.018])
            knee, ank = ik(h, foot, lt, ls, (1, side * 0.2, 0))
            pitch = 0.0
        else:
            th, kn = joints[i]
            knee = h + (math.sin(th) * lt, 0, -math.cos(th) * lt)
            ank = knee + (math.sin(th - kn) * ls, 0, -math.cos(th - kn) * ls)
            pitch = max(-0.3, min(0.9, -(th - kn) * 0.8))
        spread = max(spread, abs(ank[0]))
        mid = (knee + ank) / 2 + np.array([-0.007, 0, 0.018])
        if long and feet is None:
            R.tube([mid, ank], [0.0215, 0.0125], M[legs])  # der Rest steckt unter dem Gewand
        else:
            R.tube([h, (h + knee) / 2 + np.array([0.004, 0, 0]), knee, mid, ank], [0.034, 0.030, 0.0215, 0.0225, 0.0125], M[legs])
        # Sandale: Sohle, Fuß, Riemen
        cf = ank[0] + 0.018 * math.cos(pitch)
        zf = ank[2] - 0.008 - 0.012 * math.sin(pitch)
        R.ball(cf, ank[1], zf, 0.034, skin_m, rr=0.0145, rz=0.012, seg=10, rings=6, tilt=pitch)
        R.ball(cf, ank[1], zf - 0.007, 0.036, M["leather"], rr=0.0165, rz=0.005, seg=10, rings=4, tilt=pitch)
        R.tube([ank + (0, 0, 0.012), ank + (0, 0, 0.024)], 0.0165, M["leather"], seg=8)
    # --- Rumpf (nach vorn geneigt um lean)
    waist = hip + 0.055
    sh = hip + 0.205
    cl_, sl_ = math.cos(lean), math.sin(lean)

    def up(f, r, z):
        """Punkt des Oberkörpers, um die Hüfte geneigt."""
        dz = z - hip
        return (f * cl_ + dz * sl_, r, hip + dz * cl_ - f * sl_)

    def tilt(rg):
        return [up(*v) for v in rg]

    hem = 0.035 if long else hip - 0.135 + squat * 0.4
    sway = math.sin(w) * 0.010 * stride
    hr = 0.062 + (0.022 if long else 0.010)
    legf = min(0.07, spread * (0.55 if long else 0.45))
    rows = [ring(hem, hr + legf, hr + 0.004, sway, 0, 0.10, 9, w * 0.3),
            ring(hem + (hip - hem) * 0.5, 0.066 + legf * 0.8, 0.072, sway * 0.5, 0, 0.075, 9, w * 0.3),
            ring(hip, 0.056, 0.067, 0, 0, 0.045, 9, w * 0.2)]
    top = [ring(waist - 0.004, 0.044, 0.056, 0, 0, 0.03), ring(waist + 0.010, 0.050, 0.063, 0, 0, 0.05, 11), ring(hip + 0.115, 0.054, 0.068, 0.002, 0, 0.03, 11),
           ring(hip + 0.165, 0.050, 0.073, 0, 0, 0.02, 11), ring(sh - 0.012, 0.040, 0.064, 0, 0, 0.015), ring(sh + 0.006, 0.024, 0.034)]
    if armor:
        R.loft(rows, cl)
        a = M[armor]
        for k in range(6):  # Schienenpanzer
            z = waist - 0.006 + k * 0.025
            R.loft([tilt(ring(z, 0.054 + 0.002 * k, 0.068 + 0.001 * k)), tilt(ring(z + 0.022, 0.051 + 0.002 * k, 0.065 + 0.001 * k))], a)
        R.loft([tilt(q) for q in top[3:]], a)
        for k in range(9):  # Lederstreifen
            t = -1.4 + k * 0.35
            R.tube([(math.cos(t) * 0.066, math.sin(t) * 0.072, hip + 0.03), (math.cos(t) * (0.078 + legf * 0.4), math.sin(t) * 0.076, hip - 0.055)], 0.010, M["leather"], seg=5)
    else:
        R.loft(rows + [tilt(q) for q in top], cl)
    R.loft([tilt(ring(waist - 0.009, 0.0475, 0.0595)), tilt(ring(waist + 0.004, 0.0475, 0.0595))], M["leather"])
    # --- Kopf und Hals
    neck = up(0.0, 0.0, sh)
    head = np.array(up(0.010, 0.0, sh + 0.062)) + (0.006, 0, 0)
    R.tube([neck, tuple(head - (0.006, 0, 0.02))], [0.021, 0.018], skin_m)
    R.ball(*head, 0.036, skin_m, rr=0.031, rz=0.043, seg=16, rings=12)
    R.ball(head[0] + 0.012, 0, head[2] - 0.020, 0.024, skin_m, rr=0.020, rz=0.020)  # Kinn
    R.ball(head[0] + 0.037, 0, head[2] - 0.004, 0.007, skin_m, rr=0.0045, rz=0.010, seg=8, rings=6)  # Nase
    for k in (-1, 1):
        R.ball(head[0] + 0.0315, k * 0.0125, head[2] + 0.006, 0.0042, M["black"], rr=0.0045, rz=0.0036, seg=6, rings=5)
        R.ball(head[0] - 0.002, k * 0.031, head[2] - 0.002, 0.007, skin_m, rr=0.004, rz=0.010, seg=6, rings=5)
    hm = M[hair_mat]
    if beard:
        R.ball(head[0] + 0.017, 0, head[2] - 0.027, 0.023, hm, rr=0.022, rz=0.021)
    if hair in ("short", "bun", "wreath", "curly"):
        R.ball(head[0] - 0.007, 0, head[2] + 0.013, 0.0385, hm, rr=0.0345, rz=0.036, seg=16, rings=10)
        for k in range(9):  # Strähnen an der Stirn
            t = -1.1 + k * 0.275
            R.ball(head[0] - 0.004 + math.cos(t) * 0.034, math.sin(t) * 0.031, head[2] + 0.026 + 0.003 * (k % 2), 0.0095, hm, rz=0.010, seg=7, rings=5)
    if hair == "bun":
        R.ball(head[0] - 0.044, 0, head[2] + 0.008, 0.021, hm, rz=0.019)
        R.loft([[(q[0] + head[0] - 0.006, q[1], q[2] + (0.010 if q[0] > 0 else 0)) for q in ring(head[2] + z, 0.0395, 0.0355)] for z in (0.017, 0.023)], M["gold"])
    elif hair == "bald":
        R.ball(head[0] - 0.013, 0, head[2] - 0.004, 0.032, hm, rr=0.0335, rz=0.020)
    elif hair == "wreath":
        for k in range(16):
            t = k * TAU / 16
            R.ball(head[0] - 0.004 + math.cos(t) * 0.038, math.sin(t) * 0.035, head[2] + 0.022, 0.009, M["foliage_core"], rz=0.006, seg=6, rings=5)
    elif hair in ("helmet", "crest"):
        R.ball(head[0] - 0.004, 0, head[2] + 0.012, 0.043, hm, rr=0.039, rz=0.040)
        R.loft([[(q[0] + head[0] - 0.010, q[1], q[2]) for q in ring(head[2] + z, rr, rr * 0.92)] for (z, rr) in ((-0.004, 0.050), (0.003, 0.043))], hm)
        for k in (-1, 1):
            R.ball(head[0] + 0.012, k * 0.031, head[2] - 0.014, 0.012, hm, rr=0.004, rz=0.018, seg=8, rings=6)
        if hair == "crest":
            R.tube([(head[0] + 0.030, 0, head[2] + 0.050), (head[0] + 0.005, 0, head[2] + 0.068), (head[0] - 0.028, 0, head[2] + 0.060), (head[0] - 0.052, 0, head[2] + 0.028)],
                   [0.012, 0.017, 0.017, 0.010], M["canvas_red"], flat=0.45)
    elif hair == "hat":  # Strohhut
        prof = [(0.018, 0.086), (0.024, 0.085), (0.032, 0.044), (0.052, 0.036), (0.058, 0.010)]
        R.loft([[(q[0] + head[0] - 0.004, q[1], q[2]) for q in ring(head[2] + z, rr, rr * 0.95)] for (z, rr) in prof], M["straw"])
        R.ball(head[0] - 0.010, 0, head[2] + 0.006, 0.034, hm, rr=0.033, rz=0.026)
    elif hair == "veil":
        rowsv = [(-0.060, 0.050, 0.060), (-0.020, 0.044, 0.046), (0.018, 0.043, 0.040), (0.045, 0.026, 0.025), (0.052, 0.006, 0.006)]
        R.loft([[(q[0] * (0.42 if q[0] > 0 and z < 0.03 else 1) + head[0] - 0.012, q[1], q[2]) for q in ring(head[2] + z, a, b, 0, 0, 0.03)] for (z, a, b) in rowsv],
               M[cloak or sash or cloth])
    # --- Arme
    for i, side in enumerate((-1, 1)):
        sp = np.array(up(0.0, side * 0.066, sh - 0.022))
        if hands is None or hands[i] is None:
            t = math.radians(24 * stride) * math.sin(w + (math.pi if side < 0 else 0.0))
            hd = sp + (math.sin(t) * 0.165 + 0.028, side * 0.022, -math.cos(t) * 0.168)
        else:
            hd = np.array(hands[i], float)
        elbow, hd = ik(sp, hd, 0.098, 0.098, (-0.9, side * 0.55, -0.45))
        R.tube([sp + (0, 0, 0.006), (sp + elbow) / 2, elbow, (elbow + hd) / 2, hd], [0.022, 0.0195, 0.0155, 0.0155, 0.0100], skin_m)
        d = (hd - elbow) / np.linalg.norm(hd - elbow)
        R.ball(*(hd + d * 0.012), 0.0145, skin_m, rr=0.0125, rz=0.0155, seg=9, rings=7)
        if armor:
            R.ball(*sp, 0.032, M[armor], rr=0.030, rz=0.024)
        elif sleeves:
            q = sp + (elbow - sp) * (0.92 if long else 0.66)
            R.tube([sp + (0, 0, 0.010), sp + (q - sp) * 0.5, q], [0.031, 0.029, 0.031], cl)
    # --- Toga: Stoffbahn um den Körper, Faltenbündel von der rechten Hüfte zur linken Schulter
    if toga:
        tm = M[toga]
        lo = 0.075
        R.loft([ring(lo, 0.086 + legf, 0.090, sway, 0.004, 0.10, 8, 1 + w * 0.3), ring(lo + 0.09, 0.076 + legf * 0.7, 0.084, sway * 0.6, 0.004, 0.08, 8, 1 + w * 0.3),
                ring(hip, 0.067, 0.078, 0, 0.004, 0.06, 8, 1), tilt(ring(waist + 0.022, 0.060, 0.072, 0, 0.004, 0.05, 8, 1))], tm)
        for k in range(6):
            o = (k - 2.5) * 0.017
            pts = []
            for t in np.linspace(-0.1, 1.0, 9):
                a = -2.0 + t * 3.1     # vorne herum von rechts nach links
                rr = 0.066 + 0.006 * math.sin(t * math.pi)
                pts.append(up(math.cos(a) * rr * 0.95, math.sin(a) * rr * 1.10, waist - 0.012 + o * 0.9 + (sh - waist + 0.010) * max(0, t) ** 1.3))
            pts.append(up(0.0, 0.052, sh + 0.004 + o * 0.12))
            pts.append(up(-0.048, 0.044 - o * 0.6, sh - 0.045))
            pts.append(up(-0.062, 0.020 - o, sh - 0.12))
            R.tube(pts, [0.013] * len(pts), tm, seg=7)
        for k in range(4):  # Stoff über dem linken Arm
            R.tube([up(0.012, 0.066 + k * 0.006, sh - 0.01), (0.03 - k * 0.014, 0.090, waist + 0.02), (0.024 - k * 0.016, 0.092, hip - 0.10)], [0.012, 0.016, 0.013], tm, seg=6)
    if sash:
        for k in range(3):
            o = k * 0.013
            R.tube([up(-0.058, -0.02 + o, waist + 0.02 + o), up(0.050, -0.052 + o, waist + 0.012 + o), up(0.066, 0.0 + o, waist + 0.055 + o),
                    up(0.044, 0.044, sh - 0.012 + o * 0.4), up(-0.036, 0.046, sh - 0.012 + o * 0.4), up(-0.064, 0.01, waist + 0.03 + o)], 0.0125, M[sash], seg=7)
    if cloak:
        cm = M[cloak]
        rows = []
        for (z, a, b) in [(max(0.09, hip - 0.16), 0.105, 0.098), (hip, 0.088, 0.090), (hip + 0.10, 0.072, 0.084), (sh - 0.015, 0.052, 0.074), (sh + 0.010, 0.030, 0.040)]:
            row = []
            n = 26
            for layer in (0, 1):
                for i in range(n):
                    t = (i / (n - 1) if layer == 0 else 1 - i / (n - 1)) * 1.24 * math.pi + 0.38 * math.pi
                    m = (1 + (0.07 if z < sh - 0.03 else 0.0) * math.sin(t * 8 + w * 0.5)) * (1.0 if layer == 0 else 0.90)
                    flow = -0.022 * stride * max(0.0, (hip - z) / 0.16) if z < hip else 0.0
                    row.append(up(math.cos(t) * a * m + flow, math.sin(t) * b * m, z))
            rows.append(row)
        R.loft(rows, cm)
        R.ball(*up(0.040, -0.030, sh - 0.010), 0.009, M["gold"])
    return {"hip": hip, "waist": waist, "sh": sh, "head": tuple(head), "up": up}


# ================================================================ Tiere und Wagen
def quadruped(M, R, phase, body, h=0.24, L=0.17, w=0.062, neck=0.13, neck_up=0.12, head_l=0.055, ears=0.055, hump=False, mane=None, stride=1.0, tail=0.13,
              hoof="black", pig=False):
    """Vierbeiner: Rumpf als Profilreihe, zweigliedrige Beine, Hals, Kopf, Ohren, Schwanz."""
    b = body
    t = phase * TAU
    bob = 0.004 * math.sin(2 * t) * stride
    z = h + bob
    prof = [(-1.0, 0.35, 0.01), (-0.92, 0.78, 0.0), (-0.65, 1.02, 0.0), (-0.2, 1.0, -0.010), (0.25, 1.02, -0.012), (0.65, 1.0, 0.0), (0.9, 0.74, 0.012), (1.0, 0.32, 0.02)]
    R.loft([[(L * a, math.cos(q) * w * k, z + dz + math.sin(q) * w * 1.18 * k) for q in np.linspace(0, TAU, 18, endpoint=False)] for (a, k, dz) in prof], b)
    if hump:
        R.ball(-0.01, 0, z + w * 1.25, 0.075, b, rr=0.045, rz=0.080)
    leg = h - 0.03
    for (lf, side, off) in [(0.70, -1, 0.0), (0.70, 1, math.pi), (-0.72, -1, math.pi * 0.5 + math.pi), (-0.72, 1, math.pi * 0.5)]:
        a = math.radians(20 * stride) * math.sin(t + off)
        k = math.radians(4 + 34 * stride * max(0, math.cos(t + off)))
        p0 = np.array([L * lf, side * w * 0.62, h - 0.015])
        p1 = p0 + (math.sin(a) * leg * 0.5, 0, -math.cos(a) * leg * 0.5)
        a2 = a - k
        p2 = p1 + (math.sin(a2) * leg * 0.5, 0, -math.cos(a2) * leg * 0.5)
        q = w / 0.062
        R.tube([p0 + (0, 0, 0.02), p0, p1, (p1 + p2) / 2, p2], [0.036 * q, 0.032 * q, 0.0175 * q, 0.0135 * q, 0.0135 * q], b)
        R.tube([p2 + (0, 0, 0.012), p2 + (0.004, 0, -0.008)], [0.015 * q, 0.019 * q], M[hoof])
    nod = 0.008 * math.sin(2 * t + 0.6) * stride
    n0 = np.array([L * 0.80, 0, z + w * 0.45])
    n1 = np.array([L * 0.80 + neck * 0.72, 0, z + w * 0.45 + neck_up + nod])
    mid = (n0 + n1) / 2 + np.array([0.012, 0, -0.012 if not hump else -0.035])
    R.tube([n0, mid, n1], [w * 0.86, w * 0.62, w * 0.50], b)
    hd = n1 + (head_l * 0.45, 0, -0.006)
    R.ball(*hd, head_l, b, rr=w * 0.46, rz=w * 0.50, tilt=0.45 if not pig else 0.2)
    mz = hd + (head_l * 0.85, 0, -head_l * (0.42 if not pig else 0.2))
    R.ball(*mz, w * 0.36, M["muzzle"] if not pig else b, rr=w * 0.32, rz=w * 0.30)
    for k in (-1, 1):
        e = n1 + (0.004, k * w * 0.34, w * 0.36)
        if pig:
            R.ball(*(e + (0.022, k * 0.004, -0.004)), 0.017, b, rr=0.011, rz=0.006, tilt=0.5)
        else:
            R.tube([e, e + (-0.008, k * 0.010, ears * 0.55), e + (-0.004, k * 0.014, ears)], [0.007, 0.0115, 0.002], b, seg=7)
        R.ball(*(hd + (head_l * 0.25, k * w * 0.40, head_l * 0.10)), 0.0055, M["black"], seg=6, rings=5)
    if mane:
        R.tube([n0 + (-0.02, 0, w * 0.72), mid + (-0.028, 0, w * 0.42), n1 + (-0.012, 0, w * 0.52)], [0.012, 0.015, 0.012], M[mane], flat=0.5)
    sw = 0.02 * math.sin(t)
    tl = np.array([-L * 0.99, 0, z + w * 0.45])
    if pig:
        R.tube([tl, tl + (-0.015, 0.008, 0.012), tl + (-0.024, -0.006, 0.004), tl + (-0.03, 0.006, 0.014)], 0.004, b, seg=6)
    else:
        R.tube([tl, tl + (-0.030, sw * 0.4, -tail * 0.45), tl + (-0.034, sw, -tail)], [0.010, 0.008, 0.015], b if not mane else M[mane], seg=7)
    return z


def donkey(M, R, phase, stride=1.0):
    return quadruped(M, R, phase, M["donkey"], mane="hair", stride=stride)


def pig(M, R, phase, stride=1.0):
    return quadruped(M, R, phase, M["pig"], h=0.115, L=0.12, w=0.056, neck=0.05, neck_up=0.0, head_l=0.042, pig=True, stride=stride)


def wheel(R, f, r, rad, spin, M):
    """Speichenrad in der f-z-Ebene."""
    n = 28
    rim = []
    for (k, off) in [(1.0, -0.011), (1.0, 0.011), (0.82, 0.011), (0.82, -0.011)]:
        rim.append([(f + math.cos(TAU * i / n) * rad * k, r + off, rad + math.sin(TAU * i / n) * rad * k) for i in range(n)])
    rim.append(rim[0])
    R.loft(rim, M["wood"], smooth=False, cap=False)
    for i in range(8):
        a = TAU * i / 8 - spin
        R.tube([(f, r, rad), (f + math.cos(a) * rad * 0.86, r, rad + math.sin(a) * rad * 0.86)], 0.0065, M["wood_light"], seg=5)
    R.tube([(f, r - 0.020, rad), (f, r + 0.020, rad)], 0.021, M["wood_dark"], seg=12)


def load(M, R, good, z=0.0, f0=-0.14, f1=0.14, w=0.10):
    """Sichtbare Ladung: dieselben Stapel liegen auf Karren, in Höfen und auf Traggestellen."""
    rng = random.Random(len(good) * 7 + ord(good[0]))
    cf = (f0 + f1) / 2
    L = f1 - f0

    def heap(mat, r, count, hz=0.07, rz=None):
        for i in range(count):
            t = i * 2.4
            q = math.sqrt((i + 0.4) / count)
            h = z + hz * (1 - q * q)
            for lay in range(2):
                R.ball(cf + math.cos(t + lay) * q * L * 0.44, math.sin(t + lay) * q * w * 0.85, max(z + r * 0.6, h - lay * r), r * rng.uniform(0.85, 1.15), mat,
                       rz=rz, seg=9, rings=6)

    def basket(f, r, rad, fill, h=0.07):
        R.loft([[(f + math.cos(a) * rad * k, r + math.sin(a) * rad * k, z + q) for a in np.linspace(0, TAU, 16, endpoint=False)] for (q, k) in [(0, 0.78), (h * 0.5, 0.95), (h, 1.0), (h, 0.9)]],
               M["straw"])
        for i in range(16):
            t, q = i * 2.4, math.sqrt((i + 0.5) / 16)
            R.ball(f + math.cos(t) * q * rad * 0.78, r + math.sin(t) * q * rad * 0.78, z + h + 0.022 * (1 - q * q), rad * 0.25, M[fill], seg=8, rings=6)

    def grid(nf, nr):
        for i in range(nf):
            for k in range(nr):
                yield f0 + L * (i + 0.5) / nf, -w + 2 * w * (k + 0.5) / nr, i * nr + k

    if good == "wheat":  # Säcke und Garben
        for f, r, i in grid(3, 2):
            R.ball(f, r, z + 0.038, 0.048, M["canvas"], rr=0.046, rz=0.042)
            R.ball(f, r, z + 0.082, 0.013, M["canvas"], rz=0.014, seg=8, rings=5)
        for k in range(26):
            a = rng.uniform(-1, 1)
            R.tube([(cf - L * 0.40, a * 0.03, z + 0.095 + rng.uniform(0, 0.02)), (cf + L * 0.42, a * 0.075, z + 0.105 + rng.uniform(0, 0.035))], [0.0035, 0.007], M["cloth_yellow"], seg=5)
    elif good == "vegetables":
        for i, (f, r) in enumerate([(cf - L * 0.27, -w * 0.45), (cf - L * 0.27, w * 0.5), (cf + L * 0.27, -w * 0.45), (cf + L * 0.27, w * 0.5)]):
            basket(f, r, 0.052, ["cabbage_fruit", "terracotta", "foliage_core", "cloth_white"][i])
    elif good == "olives":
        for f, r, i in grid(2, 2):
            basket(f, r, 0.054, "olive_fruit")
    elif good == "grapes":
        for f, r, i in grid(2, 2):
            basket(f, r, 0.054, "grape")
    elif good == "fish":
        for f, r, i in grid(2, 1):
            basket(f, r, 0.072, "ice", 0.05)
            for k in range(6):
                a = -0.05 + k * 0.02
                R.ball(f + rng.uniform(-0.02, 0.02), a, z + 0.080 + 0.006 * (k % 2), 0.042, M["fishskin"], rr=0.009, rz=0.012, seg=10, rings=7)
                R.ball(f - 0.045, a, z + 0.082, 0.011, M["fishskin"], rr=0.003, rz=0.014, seg=6, rings=5)
    elif good == "meat":
        for f, r, i in grid(3, 2):
            R.ball(f, r, z + 0.040, 0.044, M["meat"], rr=0.030, rz=0.032)
            R.tube([(f + 0.035, r, z + 0.045), (f + 0.068, r, z + 0.058)], [0.008, 0.010], M["bone"], seg=7)
    elif good == "clay":
        heap(M["clay_wet"], 0.040, 16, 0.075)
    elif good == "iron":
        heap(M["ore"], 0.032, 22, 0.075)
    elif good == "timber":
        for (r, h) in [(-0.066, 0), (-0.022, 0), (0.022, 0), (0.066, 0), (-0.044, 1), (0, 1), (0.044, 1), (-0.022, 2), (0.022, 2)]:
            e = rng.uniform(-0.015, 0.015)
            zz = z + 0.022 + h * 0.037
            R.tube([(f0 - 0.05 + e, r, zz), (f1 + 0.05 + e, r, zz)], 0.0215, M["bark"], seg=11)
            for q in (f0 - 0.0515 + e, f1 + 0.0515 + e):
                R.tube([(q - 0.001, r, zz), (q + 0.001, r, zz)], 0.0185, M["wood_light"], seg=11)
    elif good == "stone":
        for k, (a, b, c, d, h) in enumerate([(f0 + 0.005, -w * 0.9, cf - 0.045, -w * 0.05, 0.058), (f0 + 0.01, w * 0.05, cf - 0.03, w * 0.9, 0.064), (cf - 0.035, -w * 0.85, cf + 0.055, 0.0, 0.066),
                                              (cf - 0.02, w * 0.08, cf + 0.06, w * 0.85, 0.055), (cf + 0.065, -w * 0.9, f1 - 0.005, -w * 0.02, 0.060), (cf + 0.07, w * 0.06, f1 - 0.01, w * 0.9, 0.062)]):
            R.slab(a, b, z, c, d, z + h, M["stone"])
        R.slab(cf - 0.10, -w * 0.45, z + 0.066, cf - 0.01, w * 0.40, z + 0.118, M["stone"])
        R.slab(cf + 0.005, -w * 0.38, z + 0.066, cf + 0.09, w * 0.42, z + 0.112, M["stone"])
    elif good == "marble":
        R.slab(f0 + 0.01, -w * 0.85, z, cf - 0.012, w * 0.8, z + 0.085, M["marble"])
        R.slab(cf + 0.006, -w * 0.8, z, f1 - 0.01, w * 0.9, z + 0.075, M["marble"])
        R.slab(cf - 0.08, -w * 0.5, z + 0.088, cf + 0.07, w * 0.5, z + 0.150, M["marble"])
    elif good == "pottery":
        for f, r, i in grid(4, 3):
            R.pot(f, r, z, 0.105 + 0.012 * (i % 2), M["terracotta" if i % 3 else "terracotta_dark"], 0.98)
    elif good in ("oil", "wine"):
        for f, r, i in grid(3, 2):
            R.pot(f, r, z, 0.155, M["oiljar" if good == "oil" else "winejar"], 0.92)
            R.tube([(f, r, z + 0.155), (f, r, z + 0.168)], 0.019, M["cloth_purple" if good == "wine" else "wood_light"], seg=8)
    elif good == "furniture":
        wd, wl = M["wood"], M["wood_light"]
        for k in (-1, 1):  # Truhe und Stühle
            f = cf + k * L * 0.27
            for (a, b) in [(-1, -1), (1, -1), (-1, 1), (1, 1)]:
                R.slab(f + a * 0.045 - 0.006, b * 0.045 - 0.006, z, f + a * 0.045 + 0.006, b * 0.045 + 0.006, z + 0.075, wd)
            R.slab(f - 0.055, -0.055, z + 0.075, f + 0.055, 0.055, z + 0.087, wl)
            R.slab(f - 0.055, -0.055, z + 0.087, f - 0.043, 0.055, z + 0.170, wd)
            R.slab(f - 0.040, -0.040, z + 0.087, f + 0.045, 0.040, z + 0.100, M["canvas_red"])
    elif good == "weapons":
        R.slab(f0 + 0.01, -w * 0.9, z, f1 - 0.01, w * 0.1, z + 0.06, M["wood"])
        for k in range(5):
            r = -w * 0.75 + k * 0.017
            R.slab(f0 - 0.02, r, z + 0.062, f1 - 0.05, r + 0.009, z + 0.068, M["blade"])
            R.slab(f1 - 0.05, r - 0.003, z + 0.060, f1 - 0.005, r + 0.012, z + 0.071, M["leather"])
        for k in range(3):  # Rundschilde
            R.ball(cf - 0.09 + k * 0.085, w * 0.60 + k * 0.004, z + 0.070, 0.066, M["canvas_red"], rr=0.012, rz=0.066, seg=18)
            R.ball(cf - 0.09 + k * 0.085, w * 0.60 + 0.010 + k * 0.004, z + 0.070, 0.018, M["gold"], rr=0.010, rz=0.018)


def cart(M, R, phase, good=None):
    """Zweirädriger Karren, Mitte der Achse im Ursprung, Deichsel nach vorn."""
    zb = 0.115
    wd, wl, dk = M["wood"], M["wood_light"], M["wood_dark"]
    for k in range(5):
        r = -0.115 + k * 0.047
        R.slab(-0.185, r, zb, 0.185, r + 0.042, zb + 0.014, wl)
    for side in (-1, 1):
        r = side * 0.120
        R.slab(-0.19, r - 0.007, zb, 0.19, r + 0.007, zb + 0.024, wd)
        if good != "timber":
            R.slab(-0.19, r - 0.006, zb + 0.040, 0.19, r + 0.006, zb + 0.058, wd)
        for f in (-0.18, -0.06, 0.06, 0.18):
            R.slab(f - 0.007, r - 0.008, zb, f + 0.007, r + 0.008, zb + 0.075, dk)
        wheel(R, 0.0, side * 0.155, 0.100, phase * TAU / 4 * 1.0, M)
        R.tube([(0.10, side * 0.09, zb), (0.30, side * 0.085, zb + 0.050), (0.60, side * 0.080, zb + 0.095)], 0.0085, wd, seg=7)
    R.tube([(0, -0.17, 0.100), (0, 0.17, 0.100)], 0.011, dk)
    if good != "timber":
        for f in (-0.187, 0.187):
            R.slab(f - 0.006, -0.12, zb, f + 0.006, 0.12, zb + 0.05, wd)
    if good:
        load(M, R, good, zb + 0.015, -0.165, 0.165, 0.100)


def cart_walker(good=None):
    """Esel zieht den Karren, der Fuhrmann geht am Zügel nebenher."""
    def fn(M, phase, facing):
        R = Rig(facing=facing, s=1.0)
        cart(M, R.sub(-0.24), phase, good)
        z = donkey(M, R.sub(0.26), phase)
        # Geschirr
        R.loft([[(0.26 + f, q[1], q[2]) for q in [(0, math.cos(a) * 0.068, z + math.sin(a) * 0.079) for a in np.linspace(0, TAU, 20, endpoint=False)]] for f in (0.030, 0.055)], M["leather"])
        P = R.sub(0.36, -0.20)
        person(M, phase, "ochre", rig=P, hands=(None, (0.10, 0.10, 0.36)), hair="hat")
        R.tube([(0.47, -0.10, 0.37), (0.50, -0.05, 0.37), (0.53, -0.01, 0.385)], 0.004, M["leather"], seg=5)
    return fn


def caravan(camel):
    def fn(M, phase, facing):
        R = Rig(facing=facing)
        A = R.sub(-0.12)
        if camel:
            z = quadruped(M, A, phase, M["camel"], h=0.36, L=0.19, w=0.072, neck=0.24, neck_up=0.16, head_l=0.055, ears=0.028, hump=True, mane=None)
        else:
            z = donkey(M, A, phase)
        # Decke, Packsattel, Körbe und Ballen
        A.loft([[(f, math.cos(a) * 0.080, z + math.sin(a) * 0.092) for a in np.linspace(-0.5, math.pi + 0.5, 14)] + [(f, math.cos(a) * 0.070, z + math.sin(a) * 0.080) for a in np.linspace(math.pi + 0.5, -0.5, 14)]
                for f in (-0.105, 0.0, 0.105)], M["cloth_red_striped"])
        for side in (-1, 1):
            A.ball(-0.045, side * 0.108, z + 0.005, 0.052, M["canvas"], rr=0.042, rz=0.062)
            A.ball(0.055, side * 0.108, z + 0.005, 0.048, M["cloth_blue" if side > 0 else "ochre"], rr=0.040, rz=0.058)
            A.pot(0.005, side * 0.100, z + 0.055, 0.115, M["terracotta"])
        A.ball(-0.06, 0, z + 0.125, 0.045, M["canvas_red"], rr=0.065, rz=0.032)
        for f in (-0.07, 0.07):
            A.tube([(f, math.cos(a) * 0.155, z + 0.02 + math.sin(a) * 0.105) for a in np.linspace(0, math.pi, 9)], 0.004, M["wood_light"], seg=5)
        P = R.sub(0.34, -0.03)
        person(M, phase, "cloth_blue" if not camel else "cloth_white", rig=P, long=camel, hands=((0.06, -0.08, 0.36), None),
               cloak="canvas_red" if not camel else "ochre", hair="veil" if camel else "short", beard=True, skin="skin_dark" if camel else "skin")
        P.tube([(0.06, -0.10, 0.0), (0.06, -0.10, 0.60)], 0.007, M["wood"])
    return fn


def ship(M, phase, facing=(1, 0), s=1.0):
    """Rundes Handelsschiff (Corbita) mit Rahsegel, Reling, Heckzier und Ladung."""
    t = phase * TAU
    R = Rig(facing=facing, s=s, z=0.012 * math.sin(t))
    L, W = 0.80, 0.235
    st = np.linspace(-1, 1, 15)

    def half(a):
        return W * (1 - abs(a) ** 2.6) ** 0.6 + 0.004

    def deckz(a):
        return 0.13 + 0.15 * abs(a) ** 2.4 + (0.05 if a < 0 else 0) * abs(a)

    rings = []
    for a in st:
        h, zt = half(a), deckz(a)
        prof = [(1.0, zt), (1.03, zt * 0.62 + 0.0), (0.92, 0.02), (0.62, -0.08), (0.0, -0.11)]
        left = [(a * L * (0.88 + 0.12 * (z + 0.11) / 0.24), k * h, z) for (k, z) in prof]
        right = [(f, -r, z) for (f, r, z) in left[-2::-1]]
        rings.append(left + right)
    R.loft(rings, M["hull"])
    for (k, col, rad) in [(1.0, "wood_light", 0.014), (0.66, "canvas_red", 0.010)]:  # Reling, Farbstreifen
        for side in (-1, 1):
            R.tube([(a * L * 1.0, side * half(a) * 1.03, deckz(a) * k + 0.004) for a in st], rad, M[col], seg=7)
    dk = [(a * L * 0.97, half(a) * 0.93, deckz(a) - 0.035) for a in st] + [(a * L * 0.97, -half(a) * 0.93, deckz(a) - 0.035) for a in st[::-1]]
    lib.mesh("deck", [R.p(*v) for v in dk], [tuple(range(len(dk)))], M["wood_light"], recalc=False)
    # Mast, Rah, geblähtes Segel mit Streifen
    R.tube([(0.05, 0, 0.05), (0.05, 0, 1.18)], [0.024, 0.014], M["wood_dark"], seg=10)
    R.tube([(0.07, -0.44, 1.06), (0.07, 0.44, 1.06)], 0.014, M["wood_dark"], seg=8)
    n, m = 14, 9
    puff = 0.13 + 0.015 * math.sin(t)
    verts, faces = [], []
    for j in range(m + 1):
        for i in range(n + 1):
            u, v = i / n, j / m
            b = math.sin(math.pi * u) ** 0.7 * math.sin(math.pi * min(1, 0.12 + v * 0.82))
            verts.append(R.p(0.085 + puff * b, (u - 0.5) * (0.86 - 0.10 * v), 1.05 - v * 0.60 - 0.02 * math.sin(math.pi * u) * (v > 0.95)))
    for j in range(m):
        for i in range(n):
            q = j * (n + 1) + i
            faces.append((q, q + 1, q + n + 2, q + n + 1))
    for part, matn in ((0, "sail"), (1, "canvas_red")):
        sel = [fc for k, fc in enumerate(faces) if ((k % n) // 2 % 3 == 1) == bool(part)]
        lib.mesh("sail", verts, sel, M[matn], smooth=True, recalc=False)
    for (f, r) in [(0.62, 0.05), (0.62, -0.05), (-0.62, 0.10), (-0.62, -0.10), (0.02, 0.215), (0.02, -0.215)]:
        R.tube([(0.05, 0, 1.12), (f, r, 0.20)], 0.0035, M["canvas"], seg=5)
    for side in (-1, 1):
        R.tube([(0.085, side * 0.38, 0.46), (-0.18, side * 0.20, 0.17)], 0.003, M["canvas"], seg=5)
    # Heckaufbau mit Schwanenhals, Steuerruder
    R.slab(-0.62, -0.125, 0.12, -0.36, 0.125, 0.25, M["wood"])
    R.slab(-0.64, -0.14, 0.25, -0.34, 0.14, 0.27, M["canvas_red"])
    R.tube([(-0.76, 0, 0.30), (-0.86, 0, 0.42), (-0.85, 0, 0.54), (-0.78, 0, 0.56), (-0.75, 0, 0.51)], [0.024, 0.020, 0.016, 0.014, 0.010], M["gold"])
    for side in (-1, 1):
        R.tube([(-0.52, side * 0.20, 0.30), (-0.70, side * 0.25, -0.02)], [0.010, 0.026], M["wood_light"], flat=0.4)
    for k in range(8):
        R.pot(0.20 + (k % 4) * 0.085, -0.055 + (k // 4) * 0.11, 0.095, 0.15, M["terracotta"])
    for (f, r) in [(-0.14, 0.09), (-0.14, -0.05), (-0.23, 0.04)]:
        R.ball(f, r, 0.14, 0.055, M["canvas"], rz=0.045)
    person(M, 0.0, "cloth_blue", rig=R.sub(-0.48, 0, 0.27, 0.8), hands=((0.09, -0.08, 0.36), (0.09, 0.08, 0.36)), feet=((0, -0.03), (0, 0.03)), beard=True)
    person(M, 0.0, "ochre", rig=R.sub(0.56, 0, 0.145, 0.8), hands=((0.10, -0.06, 0.42), None), feet=((0.03, -0.03), (-0.02, 0.03)))


# ================================================================ Stadtbewohner
def resident(**kw):
    """Gehende Figur; prop(M, R, phase, k) ergänzt, was sie trägt."""
    prop = kw.pop("prop", None)

    def fn(M, phase, facing):
        R = Rig(facing=facing)
        k = person(M, phase, rig=R, **kw)
        if prop:
            prop(M, R, phase, k)
    return fn


def head_load(kind):
    def prop(M, R, phase, k):
        f, _, z = k["head"]
        z += 0.050
        if kind == "amphora":
            R.tube([(f, 0, z - 0.004), (f, 0, z + 0.010)], 0.030, M["canvas_red"], seg=12)
            R.pot(f, 0, z + 0.004, 0.17, M["terracotta"], 0.95)
        else:
            R.loft([[(f + math.cos(a) * q, math.sin(a) * q, z + h) for a in np.linspace(0, TAU, 18, endpoint=False)] for (h, q) in [(0, 0.050), (0.030, 0.070), (0.055, 0.078), (0.055, 0.070)]], M["straw"])
            for i in range(20):
                t, q = i * 2.4, math.sqrt((i + 0.5) / 20)
                R.ball(f + math.cos(t) * q * 0.060, math.sin(t) * q * 0.060, z + 0.058 + 0.018 * (1 - q * q), 0.016,
                       M[["cabbage_fruit", "terracotta", "cloth_yellow", "canvas_red"][i % 4] if kind == "basket" else "bread"], seg=8, rings=6)
    return prop


def hand_prop(kind, side=-1):
    def prop(M, R, phase, k):
        t = math.radians(24) * math.sin(phase * TAU + (math.pi if side < 0 else 0.0))
        f, r, z = math.sin(t) * 0.18 + 0.032, side * 0.092, k["sh"] - 0.022 - math.cos(t) * 0.18
        if kind == "bucket":
            R.tube([(f, r - 0.03, z - 0.045), (f, r, z - 0.004), (f, r + 0.03, z - 0.045)], 0.003, M["iron"], seg=5)
            R.loft([ring(z - 0.115, 0.026, 0.026, f, r, 0, seg=14), ring(z - 0.045, 0.034, 0.034, f, r, 0, seg=14)], M["wood"])
            R.loft([ring(z - 0.085, 0.031, 0.031, f, r, 0, seg=14), ring(z - 0.077, 0.032, 0.032, f, r, 0, seg=14)], M["iron"])
            R.loft([ring(z - 0.05, 0.028, 0.028, f, r, 0, seg=14), ring(z - 0.043, 0.028, 0.028, f, r, 0, seg=14)], M["water"])
        elif kind == "bag":
            R.slab(f - 0.045, r - 0.018, z - 0.075, f + 0.045, r + 0.018, z - 0.015, M["leather"])
            R.slab(f - 0.047, r - 0.020, z - 0.030, f + 0.047, r + 0.020, z - 0.013, M["wood_dark"])
        elif kind == "coins":
            R.slab(f - 0.040, r - 0.026, z - 0.060, f + 0.040, r + 0.026, z - 0.014, M["wood"])
            for q in (-0.028, 0.022):
                R.slab(f + q, r - 0.028, z - 0.062, f + q + 0.007, r + 0.028, z - 0.012, M["gold"])
        elif kind == "mask":
            R.ball(f + 0.01, r, z - 0.030, 0.012, M["cloth_yellow"], rr=0.034, rz=0.042)
            for q in (-0.013, 0.013):
                R.ball(f + 0.022, r + q, z - 0.022, 0.004, M["black"], rr=0.007)
            R.ball(f + 0.021, r, z - 0.046, 0.005, M["black"], rr=0.013, rz=0.008)
        elif kind == "hammer":
            R.tube([(f - 0.02, r, z - 0.05), (f + 0.05, r, z + 0.085)], 0.006, M["wood_light"], seg=6)
            R.slab(f + 0.022, r - 0.014, z + 0.075, f + 0.080, r + 0.014, z + 0.105, M["iron"])
    return prop


def both(*fns):
    def prop(M, R, phase, k):
        for fn in fns:
            fn(M, R, phase, k)
    return prop


def staff_prop(gold=False):
    def prop(M, R, phase, k):
        R.tube([(0.085, -0.10, 0.0), (0.085, -0.10, 0.62)], 0.0065, M["wood"], seg=7)
        if gold:
            R.tube([(0.085, -0.10, 0.62), (0.105, -0.10, 0.66), (0.085, -0.10, 0.69), (0.065, -0.10, 0.665), (0.08, -0.10, 0.645)], 0.006, M["gold"], seg=6)
    return prop


def scroll_prop(M, R, phase, k):
    z = k["waist"] + 0.045
    for r in (-0.030, 0.030):
        R.tube([(0.115, r, z - 0.025), (0.125, r, z + 0.055)], 0.010, M["cloth_white"], seg=9)
    R.slab(0.112, -0.028, z - 0.018, 0.116, 0.028, z + 0.045, M["cloth_white"])


def bundle_prop(M, R, phase, k):
    z = k["sh"] - 0.055
    R.ball(-0.098, 0, z, 0.055, M["canvas"], rr=0.080, rz=0.068)
    R.tube([(-0.105, -0.085, z + 0.065), (-0.105, 0.085, z + 0.065)], 0.026, M["cloth_blue"], seg=10)
    for r in (-0.045, 0.045):
        R.tube([(-0.05, r, z + 0.075), (0.02, r, k["sh"] + 0.002), (0.055, r, z + 0.02), (0.03, r * 1.3, z - 0.05)], 0.0055, M["leather"], seg=5)
    R.pot(-0.125, 0.045, z - 0.125, 0.075, M["terracotta"])


def shield_prop(M, R, phase, k):
    z = k["waist"] - 0.01
    rows = []
    for h in np.linspace(-0.105, 0.105, 7):
        rows.append([(0.045 + a * 0.066, 0.112 + 0.022 * (1 - a * a), z + h) for a in np.linspace(-1, 1, 9)] +
                    [(0.045 + a * 0.066, 0.106 + 0.022 * (1 - a * a), z + h) for a in np.linspace(1, -1, 9)])
    R.loft(rows, M["canvas_red"])
    R.ball(0.045, 0.138, z, 0.020, M["gold"], rr=0.012)
    for h in (-0.105, 0.105):
        R.tube([(0.045 + a * 0.067, 0.110 + 0.022 * (1 - a * a), z + h) for a in np.linspace(-1, 1, 7)], 0.0055, M["gold"], seg=5)
    t = math.radians(24) * math.sin(phase * TAU + math.pi)
    f, h = math.sin(t) * 0.18 + 0.03, k["sh"] - 0.022 - math.cos(t) * 0.18
    R.tube([(f - 0.03, -0.092, h - 0.006), (f + 0.03, -0.092, h + 0.008)], 0.008, M["leather"], seg=7)
    R.tube([(f + 0.03, -0.092, h + 0.008), (f + 0.16, -0.092, h + 0.045), (f + 0.185, -0.092, h + 0.052)], [0.012, 0.011, 0.002], M["blade"], seg=6, flat=0.35)


UP_R = (0.02, -0.075, 0.60)   # rechte Hand stützt eine Kopflast
UP_L = (0.02, 0.075, 0.60)


def walker_catalog():
    r = resident
    cat = {
        "immigrant": (r(cloth="ochre", cloak="brown", prop=bundle_prop), 0.45),
        "emigrant": (r(cloth="grey", cloak="brown", hair="veil", prop=bundle_prop), 0.45),
        "water_carrier": (r(cloth="cloth_blue", long=True, sash="cloth_white", hair="bun", hands=(UP_R, None), prop=head_load("amphora")), 0.45),
        "market_lady": (r(cloth="cloth_green", long=True, sash="cloth_yellow", hair="bun", hands=(None, UP_L), prop=head_load("basket")), 0.45),
        "market_buyer": (r(cloth="ochre", long=True, sash="canvas_red", hair="bun", hair_mat="hair_red", hands=(UP_R, None), prop=head_load("bread")), 0.45),
        "priest": (r(cloth="cloth_white", long=True, toga="canvas_red", hair="wreath", hair_mat="hair_grey", hands=((0.085, -0.10, 0.36), None), beard=True,
                     prop=staff_prop(True)), 0.45),
        "doctor": (r(cloth="cloth_white", long=True, sash="cloth_green", hair="bald", hair_mat="hair_grey", beard=True, prop=both(hand_prop("bag"))), 0.45),
        "bath_attendant": (r(cloth="cloth_white", sash="cloth_blue", prop=both(hand_prop("bucket"), hand_prop("bucket", 1))), 0.45),
        "teacher": (r(cloth="grey", long=True, toga="cloth_white", hair="bald", hair_mat="hair_grey", beard=True,
                      hands=((0.11, -0.035, 0.375), (0.11, 0.035, 0.375)), prop=scroll_prop), 0.45),
        "librarian": (r(cloth="brown", long=True, sash="cloth_white", hands=((0.11, -0.035, 0.375), (0.11, 0.035, 0.375)), prop=scroll_prop), 0.45),
        "actor": (r(cloth="cloth_yellow", long=True, cloak="canvas_red", hair="wreath", prop=hand_prop("mask")), 0.45),
        "gladiator": (r(cloth="canvas_red", armor="iron", hair="crest", hair_mat="bronze", hands=(None, (0.045, 0.100, 0.33)), prop=shield_prop, skin="skin_dark"), 0.45),
        "tax_collector": (r(cloth="cloth_white", long=True, toga="cloth_purple", hair_mat="hair_grey", prop=hand_prop("coins")), 0.45),
        "prefect": (r(cloth="canvas_red", armor="leather", hair="helmet", hair_mat="bronze", cloak=None, prop=both(hand_prop("bucket"))), 0.45),
        "engineer": (r(cloth="cloth_yellow", hair="short", cloak=None, sash="brown", prop=hand_prop("hammer")), 0.45),
        "cart": (cart_walker(None), 0.75),
        "caravan": (caravan(False), 0.65),
        "caravan_camel": (caravan(True), 0.70),
    }
    for good in GOODS:
        cat["cart_" + good] = (cart_walker(good), 0.75)
    return cat


GOODS = ["wheat", "vegetables", "fish", "meat", "olives", "grapes", "clay", "timber", "iron", "stone", "marble", "pottery", "oil", "furniture", "wine", "weapons"]


# ================================================================ Arbeiter an Ort und Stelle
def lerp(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(len(a)))


def strike(phase):
    """Schlagbewegung: langsam ausholen (0..0.6), schnell zuschlagen, kurz ruhen. 0 = unten, 1 = oben."""
    if phase < 0.55:
        return 0.5 - 0.5 * math.cos(phase / 0.55 * math.pi)
    if phase < 0.75:
        return 1 - ((phase - 0.55) / 0.20) ** 1.6
    return 0.0


STAND = ((0.045, -0.05), (-0.045, 0.05))


def tool_line(R, a, b, r, mat, seg=7):
    R.tube([a, b], r, mat, seg=seg)


def chop(kind):
    """Beidhändiger Schlag mit Hacke, Spitzhacke oder Axt."""
    def fn(M, phase, facing):
        R = Rig(facing=facing)
        u = strike(phase)
        lo, hi = (0.150, 0.0, 0.235), (0.02, -0.03, 0.60)
        h1 = np.array(lerp(lo, hi, u)) + (0.05 * math.sin(u * math.pi), 0, 0)
        ang = -0.55 + u * 2.5
        d = np.array([math.cos(ang), 0, math.sin(ang)])
        h2 = h1 - d * 0.085
        person(M, 0, {"hoe": "cloth_white", "pickaxe": "brown", "mason": "grey", "axe": "cloth_green"}[kind], rig=R, hands=(tuple(h1 + (0, -0.012, 0)), tuple(h2 + (0, 0.012, 0))), lean=0.38 - 0.42 * u, feet=STAND,
               hair="hat" if kind == "hoe" else "short", skin="skin_dark" if kind == "pickaxe" else "skin", beard=kind == "axe")
        tip = h1 + d * 0.150
        tool_line(R, h2 - d * 0.04, tip, 0.0068, M["wood_light"])
        n = np.array([math.sin(ang), 0, -math.cos(ang)])
        if kind == "hoe":
            R.tube([tip, tip + n * 0.035, tip + n * 0.070 - d * 0.012], [0.010, 0.022, 0.026], M["iron"], flat=1.0, seg=6)
        elif kind in ("pickaxe", "mason"):
            R.tube([tip - n * 0.085 - d * 0.025, tip - n * 0.03, tip + n * 0.03, tip + n * 0.085 - d * 0.025], [0.003, 0.011, 0.011, 0.003], M["iron"], seg=6)
            for i, (f, r, q) in enumerate([(0.31, 0.03, 0.040), (0.36, -0.05, 0.034), (0.28, -0.07, 0.026), (0.35, 0.09, 0.024)]):
                R.ball(f, r, q * 0.5, q, M["ore" if kind == "pickaxe" else "marble"], rz=q * 0.8, seg=7, rings=5)
        else:
            R.tube([tip - d * 0.012, tip - d * 0.012 + n * 0.030, tip - d * 0.012 + n * 0.062], [0.011, 0.020, 0.034], M["iron"], flat=0.25, seg=8)
            R.tube([(0.30, 0, 0.0), (0.30, 0, 0.115)], 0.070, M["bark"], seg=14)
            R.tube([(0.30, 0, 0.114), (0.30, 0, 0.118)], 0.062, M["wood_light"], seg=14)
            sp = 0.0 if u > 0.05 else 0.030
            for k in (-1, 1):
                R.tube([(0.30, k * (0.014 + sp), 0.118), (0.30, k * (0.014 + sp * 1.6), 0.205)], 0.020, M["wood_light"], seg=7)
        if kind == "hoe" and u < 0.05:
            for i in range(5):
                R.ball(0.30 + 0.02 * i, 0.02 * (i % 3 - 1), 0.012, 0.012, M["soil_dark"], seg=6, rings=5)
    return fn


def reaper(M, phase, facing):
    """Schnitter mit Sichel: gebückt, Sichel zieht durch die Halme, linke Hand hält das Bündel."""
    R = Rig(facing=facing)
    t = phase * TAU
    a = math.sin(t)
    hr = (0.17 + 0.03 * math.cos(t), -0.09 + 0.09 * a, 0.17 + 0.012 * a)
    person(M, 0, "ochre", rig=R, hands=(hr, (0.17, 0.075, 0.20)), lean=0.75, feet=STAND, hair="hat", squat=0.012)
    pts = [(hr[0] + 0.01, hr[1], hr[2])] + [(hr[0] + 0.045 + 0.055 * math.sin(q), hr[1] + 0.055 - 0.055 * math.cos(q), hr[2] - 0.01) for q in np.linspace(0.1, 2.7, 9)]
    R.tube(pts, [0.007] + [0.0085] * 7 + [0.005, 0.002], M["blade"], seg=6, flat=0.5)
    rng = random.Random(3)
    for i in range(16):
        f, r = 0.185 + rng.uniform(-0.016, 0.016), 0.080 + rng.uniform(-0.016, 0.016)
        R.tube([(f, r, 0.10), (f + rng.uniform(-0.02, 0.03), r + rng.uniform(-0.02, 0.02), 0.29)], [0.003, 0.0065], M["cloth_yellow"], seg=5)


def picker(fruit):
    """Pflückt mit erhobener Hand und legt die Früchte in den Korb zu Füßen."""
    def fn(M, phase, facing):
        R = Rig(facing=facing)
        u = 0.5 - 0.5 * math.cos(phase * TAU)
        hr = lerp((0.13, -0.05, 0.27), (0.13, -0.045, 0.56), u)
        hl = lerp((0.13, 0.07, 0.52), (0.13, 0.05, 0.30), u)
        person(M, 0, "cloth_green" if fruit == "grape" else "cloth_blue", rig=R, long=True, hands=(hr, hl), feet=STAND, lean=0.16 * (1 - u), hair="veil" if fruit == "grape" else "bun",
               sash="cloth_white")
        R.ball(hr[0] + 0.012, hr[1], hr[2] - 0.012, 0.016, M[fruit], seg=8, rings=6)
        B = R.sub(0.20, 0.0)
        B.loft([[(math.cos(a) * q, math.sin(a) * q, h) for a in np.linspace(0, TAU, 18, endpoint=False)] for (h, q) in [(0, 0.052), (0.05, 0.068), (0.085, 0.072), (0.085, 0.064)]], M["straw"])
        for i in range(18):
            t, q = i * 2.4, math.sqrt((i + 0.5) / 18)
            B.ball(math.cos(t) * q * 0.055, math.sin(t) * q * 0.055, 0.086 + 0.014 * (1 - q * q), 0.0165, M[fruit], seg=8, rings=6)
    return fn


def smith(M, phase, facing):
    """Schmied am Amboss; im Aufschlag glüht das Werkstück heller (Funken zeichnet das Spiel)."""
    R = Rig(facing=facing)
    u = strike(phase)
    hr = np.array(lerp((0.165, -0.035, 0.275), (0.05, -0.08, 0.55), u))
    person(M, 0, "brown", rig=R, hands=(tuple(hr), (0.155, 0.065, 0.255)), feet=STAND, lean=0.22 - 0.2 * u, sleeves=False, beard=True, skin="skin_dark")
    R.slab(0.052, -0.045, 0.14, 0.060, 0.045, 0.36, M["leather"])  # Schürze
    ang = -0.15 + 1.5 * u
    d = np.array([math.cos(ang), 0.12, math.sin(ang)])
    tool_line(R, hr - d * 0.03, hr + d * 0.095, 0.006, M["wood_light"])
    c = hr + d * 0.10
    n = np.array([math.sin(ang), 0, -math.cos(ang)])
    R.tube([c - n * 0.026, c + n * 0.030], 0.0175, M["iron"], seg=8)
    R.tube([(0.27, 0, 0), (0.27, 0, 0.13)], [0.062, 0.055], M["bark"], seg=14)
    R.slab(0.235, -0.030, 0.13, 0.305, 0.030, 0.155, M["iron"])
    R.slab(0.245, -0.018, 0.155, 0.295, 0.018, 0.185, M["iron"])
    R.slab(0.215, -0.034, 0.185, 0.325, 0.034, 0.212, M["iron"])
    R.tube([(0.27, -0.034, 0.199), (0.27, -0.090, 0.206)], [0.014, 0.002], M["iron"])
    R.tube([(0.16, 0.065, 0.255), (0.215, 0.030, 0.222)], 0.005, M["iron"], seg=5)
    R.tube([(0.215, 0.030, 0.220), (0.315, -0.012, 0.219)], 0.0095, M["fire"], seg=6, flat=0.6)


def potter(M, phase, facing):
    """Töpfer sitzt an der Drehscheibe, das Gefäß wächst unter seinen Händen."""
    R = Rig(facing=facing)
    u = 0.5 - 0.5 * math.cos(phase * TAU)
    R.slab(-0.06, -0.07, 0, 0.03, 0.07, 0.125, M["wood"])
    h = 0.055 + 0.060 * u
    person(M, 0, "ochre", rig=R, hands=((0.175, -0.036, 0.215 + h * 0.6), (0.175, 0.036, 0.215 + h * 0.6)), feet=((0.13, -0.085), (0.13, 0.085)), squat=0.125, lean=0.28)
    R.tube([(0.195, 0, 0.0), (0.195, 0, 0.03)], 0.085, M["wood_dark"], seg=20)
    R.tube([(0.195, 0, 0.0), (0.195, 0, 0.185)], 0.014, M["wood_dark"], seg=8)
    R.tube([(0.195, 0, 0.183), (0.195, 0, 0.198)], 0.062, M["wood_light"], seg=22)
    a0 = phase * TAU
    prof = [(0, 0.026), (0.3, 0.036 - 0.004 * u), (0.65, 0.034), (0.85, 0.020 + 0.006 * (1 - u)), (1.0, 0.026)]
    R.loft([[(0.195 + math.cos(a + a0) * q, math.sin(a + a0) * q, 0.198 + t * h) for a in np.linspace(0, TAU, 16, endpoint=False)] for (t, q) in prof], M["clay_wet"])
    for k in range(3):
        R.pot(0.05 + 0.07 * k, 0.17, 0, 0.085, M["terracotta"])


def sawyer(M, phase, facing):
    """Schreiner sägt ein Brett auf dem Bock."""
    R = Rig(facing=facing)
    a = math.sin(phase * TAU)
    hr = (0.115 + 0.045 * a, -0.045, 0.262 - 0.012 * a)
    person(M, 0, "cloth_blue", rig=R, hands=(hr, (0.165, 0.080, 0.215)), feet=STAND, lean=0.42 + 0.06 * a, beard=True, hair_mat="hair_red")
    for r in (-0.13, 0.13):
        for f in (0.12, 0.26):
            R.tube([(f, r, 0), (0.19, r, 0.165)], 0.010, M["wood"], seg=6)
    R.slab(0.135, -0.24, 0.165, 0.245, 0.24, 0.187, M["wood_light"])
    p0, p1 = np.array(hr) + (0.0, 0, -0.012), np.array(hr) + (0.205, 0, -0.085)
    R.tube([p0, (p0 + p1) / 2, p1], [0.022, 0.018, 0.012], M["blade"], seg=6, flat=0.12)
    R.tube([p0 + (-0.015, 0, 0.015), p0 + (0.012, 0, -0.015)], 0.009, M["wood_dark"], seg=6)
    rng = random.Random(5)
    for i in range(14):
        R.ball(0.19 + rng.uniform(-0.05, 0.06), -0.05 + rng.uniform(-0.05, 0.05), 0.004, 0.010, M["wood_light"], rz=0.004, seg=6, rings=4)


def treader(M, phase, facing):
    """Traubenstampfer im Bottich."""
    R = Rig(facing=facing)
    t = phase * TAU
    l, r = max(0, math.sin(t)) * 0.065, max(0, -math.sin(t)) * 0.065
    person(M, 0, "cloth_white", rig=R, feet=((0.02, -0.04, r), (0.02, 0.04, l)), hands=((0.05, -0.15, 0.36 + r), (0.05, 0.15, 0.36 + l)), squat=0.01, legs="skin_wine", hair="wreath")


def miller(M, phase, facing):
    """Arbeiter schiebt den Balken der Ölmühle."""
    R = Rig(facing=facing)
    person(M, phase, "ochre", rig=R, hands=((0.17, -0.05, 0.35), (0.17, 0.05, 0.35)), lean=0.32, stride=0.8)
    R.tube([(0.185, -0.09, 0.355), (0.185, 0.13, 0.355)], 0.011, M["wood"], seg=8)


def porter(good):
    """Träger: Sack, Amphore oder Korb auf der Schulter."""
    def fn(M, phase, facing):
        R = Rig(facing=facing)
        k = person(M, phase, "ochre" if good != "wine" else "cloth_blue", rig=R, hands=((0.055, -0.085, 0.535), None), sleeves=False)
        z = k["sh"] + 0.004
        if good == "wine":
            R.tube([(-0.09, -0.075, z + 0.045), (-0.03, -0.075, z + 0.052), (0.05, -0.075, z + 0.050), (0.09, -0.075, z + 0.048), (0.115, -0.075, z + 0.048)], [0.012, 0.042, 0.046, 0.018, 0.020], M["terracotta"], seg=14)
        else:
            R.ball(-0.01, -0.072, z + 0.045, 0.100, M["canvas"], rr=0.048, rz=0.045)
            R.ball(0.095, -0.072, z + 0.045, 0.018, M["canvas"], seg=8, rings=6)
    return fn


def vendor(cloth, long):
    """Händler oder Kundin am Marktstand, gestikulierend."""
    def fn(M, phase, facing):
        R = Rig(facing=facing)
        a, b = math.sin(phase * TAU), math.cos(phase * TAU)
        person(M, 0, cloth, rig=R, long=long, feet=((0.01, -0.035), (0.0, 0.035)), hands=((0.12, -0.09 - 0.02 * b, 0.40 + 0.045 * a), (0.10, 0.07, 0.33 - 0.02 * a)),
               lean=0.05 + 0.03 * a, hair="bun" if long else "short", sash="canvas_red" if long else "cloth_white", beard=not long)
        if long:
            R.loft([[(0.12 + math.cos(q) * h, 0.075 + math.sin(q) * h, 0.27 + z) for q in np.linspace(0, TAU, 14, endpoint=False)] for (z, h) in [(0, 0.03), (0.045, 0.042), (0.045, 0.036)]], M["straw"])
            for i in range(6):
                R.ball(0.12 + math.cos(i * 1.05) * 0.022, 0.075 + math.sin(i * 1.05) * 0.022, 0.318, 0.014, M["terracotta" if i % 2 else "cabbage_fruit"], seg=7, rings=5)
    return fn


def fisher(M, phase, facing):
    """Fischer zieht das Netz ein."""
    R = Rig(facing=facing)
    u = 0.5 + 0.5 * math.sin(phase * TAU)
    hr, hl = (0.11 + 0.06 * u, -0.05, 0.31 + 0.03 * u), (0.17 - 0.06 * u, 0.05, 0.34 - 0.03 * u)
    person(M, 0, "cloth_blue", rig=R, hands=(hr, hl), feet=STAND, lean=0.30 - 0.22 * u, hair="hat", skin="skin_dark")
    R.tube([hr, hl, (0.26, 0.0, 0.15), (0.34, 0.0, 0.03)], [0.012, 0.018, 0.040, 0.065], M["net"], seg=9)
    for k in range(3):
        R.ball(0.32 + 0.02 * k, -0.03 + 0.03 * k, 0.055 + 0.008 * math.sin(phase * TAU + k * 2), 0.036, M["fishskin"], rr=0.010, rz=0.013, tilt=0.3)


def pig_walk(M, phase, facing):
    pig(M, Rig(facing=facing), phase)


def worker_catalog():
    return {
        "hoe": (chop("hoe"), 0.5), "pickaxe": (chop("pickaxe"), 0.5), "mason": (chop("mason"), 0.5), "axe": (chop("axe"), 0.5), "reaper": (reaper, 0.45),
        "picker_olive": (picker("olive_fruit"), 0.45), "picker_grape": (picker("grape"), 0.45), "smith": (smith, 0.5), "potter": (potter, 0.45),
        "sawyer": (sawyer, 0.5), "treader": (treader, 0.4), "miller": (miller, 0.4), "porter_sack": (porter("wheat"), 0.4), "porter_wine": (porter("wine"), 0.4),
        "vendor": (vendor("cloth_yellow", False), 0.4), "customer": (vendor("cloth_purple", True), 0.4), "fisher": (fisher, 0.5), "pig": (pig_walk, 0.35),
    }


def clothing():
    """Stoffe, Häute und Kleinteile, die nur Figuren brauchen."""
    c, m = mt.cloth, lib.mat
    return {**lib.M(), "ochre": c((0.80, 0.56, 0.32), "ochre"), "grey": c((0.62, 0.58, 0.52), "grey"), "brown": c((0.50, 0.35, 0.22), "brown"),
            "leather": m("leather", (0.36, 0.21, 0.12), rough=0.6, noise=0.2, scale=40), "skin": m("skin2", (0.84, 0.60, 0.45), rough=0.55, noise=0.06, scale=30),
            "skin_dark": m("skin_dark", (0.62, 0.40, 0.27), rough=0.55, noise=0.06, scale=30), "skin_wine": m("skin_wine", (0.52, 0.16, 0.26), rough=0.4, noise=0.3, scale=30),
            "hair": m("hair2", (0.17, 0.10, 0.06), rough=0.6, noise=0.4, scale=90), "hair_red": m("hair_red", (0.42, 0.20, 0.09), rough=0.6, noise=0.4, scale=90),
            "hair_grey": m("hair_grey", (0.66, 0.63, 0.58), rough=0.7, noise=0.3, scale=90), "foliage_core": m("laurel", (0.32, 0.45, 0.18), noise=0.3, scale=40),
            "donkey": m("donkey", (0.47, 0.39, 0.32), noise=0.22, scale=22), "camel": m("camel2", (0.74, 0.56, 0.35), noise=0.2, scale=22),
            "pig": m("pig2", (0.86, 0.60, 0.52), noise=0.2, scale=18), "muzzle": m("muzzle", (0.74, 0.68, 0.60), noise=0.1),
            "hull": m("hull", (0.42, 0.26, 0.15), noise=0.4, scale=26), "sail": c((0.94, 0.87, 0.72), "sail"), "ice": m("fishbed", (0.60, 0.66, 0.62), noise=0.3, scale=40),
            "fishskin": m("fishskin", (0.62, 0.70, 0.74), rough=0.25, noise=0.3, scale=60), "meat": m("meat", (0.70, 0.24, 0.20), rough=0.4, noise=0.35, scale=26),
            "bone": m("bone", (0.92, 0.88, 0.78)), "clay_wet": m("clay_wet", (0.60, 0.38, 0.26), rough=0.45, noise=0.25, scale=20),
            "ore": m("ore2", (0.48, 0.30, 0.24), rough=0.6, noise=0.5, scale=24), "terracotta_dark": m("terra_dark", (0.52, 0.25, 0.16), noise=0.2, scale=20),
            "oiljar": m("oiljar", (0.80, 0.66, 0.42), noise=0.2, scale=20), "winejar": m("winejar", (0.64, 0.33, 0.24), noise=0.2, scale=20),
            "horse_brown": m("horse_brown", (0.40, 0.22, 0.12), rough=0.5, noise=0.2, scale=22), "horse_white": m("horse_white", (0.82, 0.77, 0.70), rough=0.55, noise=0.15, scale=22),
            "horse_black": m("horse_black", (0.16, 0.13, 0.12), rough=0.45, noise=0.2, scale=22), "dog": m("dog", (0.62, 0.44, 0.27), noise=0.35, scale=16),
            "blade": m("blade", (0.80, 0.82, 0.85), rough=0.25, noise=0.1), "bread": m("bread", (0.78, 0.52, 0.26), noise=0.3, scale=30),
            "cloth_red_striped": mt.cloth((0.70, 0.22, 0.16), "saddle", True), "net": m("net2", (0.58, 0.54, 0.42), noise=0.6, scale=110)}


def catalog_items():
    """(Schlüssel, Funktion, Radius, Höhe) aller animierten Figuren."""
    for key, (fn, radius) in walker_catalog().items():
        yield "walker_" + key, fn, radius, 0.8
    yield "walker_ship", lambda M, p, f: ship(M, p, f), 0.95, 1.3
    for key, (fn, radius) in worker_catalog().items():
        yield "worker_" + key, fn, radius, 0.8


D = math.sqrt(0.5)
FACINGS = [(1, 0), (0, -1)]                        # se, ne; sw und nw spiegelt das Spiel
FACINGS_8 = FACINGS + [(D, D), (-D, -D), (D, -D)]  # dazu s, n, e; w spiegelt das Spiel


def render_sheet(key, fn, out_dir, manifest, radius, height=1.0, facings=FACINGS, shadow=True, ext=".png"):
    """Rendert alle Bilder, richtet sie am Anker aus und schneidet gemeinsam leeren Rand ab."""
    M = clothing()
    tmp = out_dir + "_tmp_%s.png" % key
    bounds = [(-radius, -radius, 0), (radius, radius, 0), (0, 0, height)]
    shots = []
    for facing in facings:
        for f in range(FRAMES):
            lib.clear()
            fn(M, f / FRAMES, facing)
            a, _ = lib.render(tmp, (0, 0), shadow=shadow, margin=2, extra_bounds=bounds, catcher_pad=radius)
            im = Image.open(tmp).convert("RGBA")
            shots.append((im, int(round(a[0])), int(round(a[1]))))
    os.remove(tmp)
    ax, ay = max(s[1] for s in shots), max(s[2] for s in shots)
    fw = ax + max(s[0].width - s[1] for s in shots)
    fh = ay + max(s[0].height - s[2] for s in shots)
    frames = []
    box = None
    for (im, x, y) in shots:
        c = Image.new("RGBA", (fw, fh), (0, 0, 0, 0))
        c.paste(im, (ax - x, ay - y))
        frames.append(c)
        b = c.getchannel("A").point(lambda v: 255 if v > 3 else 0).getbbox()
        box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
    fw, fh = box[2] - box[0], box[3] - box[1]
    sheet = Image.new("RGBA", (fw * FRAMES, fh * len(facings)), (0, 0, 0, 0))
    for i, c in enumerate(frames):
        sheet.paste(c.crop(box), ((i % FRAMES) * fw, (i // FRAMES) * fh))
    if ext == ".webp":
        sheet.save(out_dir + key + ext, quality=90, alpha_quality=100, method=5)
    else:
        sheet.save(out_dir + key + ext, optimize=True)
    manifest.add(key, key + ext, [ax - box[0], ay - box[1]], [fw * FRAMES, fh * len(facings)], [0, 0], frame=[fw, fh], frames=FRAMES,
                 dirs=["se", "ne", "s", "n", "e"][:len(facings)])


def render_all(out_dir, manifest, only=None):
    import bpy
    lib.set_variant(0)
    scene = bpy.context.scene
    old = scene.cycles.samples
    scene.cycles.samples = 16
    for key, fn, radius, height in catalog_items():
        if only and not key.startswith(only):
            continue
        # nah herangezoomt sieht man Gesichter und Falten; das große Schiff kommt mit weniger aus
        lib.set_resolution(2 if key == "walker_ship" else 4)
        render_sheet(key, fn, out_dir, manifest, radius, height=height)
    # Warenstapel für Höfe und Rampen
    lib.set_resolution(4)
    for good in GOODS:
        key = "pile_" + good
        if only and not key.startswith(only):
            continue
        lib.clear()
        M = clothing()
        load(M, Rig(), good, 0.0, -0.17, 0.17, 0.12)
        anchor, sz = lib.render(out_dir + key + ".png", (0, 0), margin=2)
        manifest.add(key, key + ".png", anchor, sz, [0, 0])
    scene.cycles.samples = old
