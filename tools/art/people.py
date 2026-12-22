"""Leben in der Stadt: Passanten, Besucher der öffentlichen Gebäude, Sportler, Schauspieler und Rennwagen.
Gebaut aus den Figuren in walkers.py; Schlüssel walker_… laufen umher, worker_… bleiben an ihrem Ort."""
import math
import numpy as np
import lib
import walkers as w
from walkers import Rig, person, ring, lerp, TAU

STAND = ((0.01, -0.040), (0.0, 0.040))


def wave(phase, k=1, off=0.0):
    return math.sin(phase * TAU * k + off)


# ================================================================ Passanten
def child(cloth, hair_mat="hair", long=False):
    """Rennendes Kind."""
    def fn(M, phase, facing):
        person(M, phase, cloth, rig=Rig(facing=facing, s=0.66), stride=1.0 if long else 1.45, long=long, lean=0.14, hair_mat=hair_mat, hair="bun" if long else "short")
    return fn


def dog(M, phase, facing):
    w.quadruped(M, Rig(facing=facing), phase, M["dog"], h=0.130, L=0.095, w=0.036, neck=0.05, neck_up=0.055, head_l=0.036, ears=0.030, stride=1.3, tail=-0.07, hoof="dog")


def spear_prop(M, R, phase, k):
    R.tube([(0.075, -0.10, 0.02), (0.075, -0.10, 0.74)], 0.0065, M["wood"], seg=7)
    R.tube([(0.075, -0.10, 0.74), (0.075, -0.10, 0.77), (0.075, -0.10, 0.83)], [0.007, 0.014, 0.001], M["blade"], seg=6, flat=0.4)


def soldier_props(M, R, phase, k):
    spear_prop(M, R, phase, k)
    z = k["waist"] - 0.01
    rows = [[(0.045 + a * 0.066, 0.112 + 0.022 * (1 - a * a) - o, z + h) for (a, o) in [(q, 0) for q in np.linspace(-1, 1, 9)] + [(q, 0.006) for q in np.linspace(1, -1, 9)]]
            for h in np.linspace(-0.12, 0.12, 5)]
    R.loft(rows, M["canvas_red"])
    R.ball(0.045, 0.138, z, 0.020, M["gold"], rr=0.012)


def pedestrians():
    r = w.resident
    return {
        "citizen_0": r(cloth="cloth_white", long=True, toga="cloth_white", hair_mat="hair"),
        "citizen_1": r(cloth="cloth_green", sash="ochre", hair_mat="hair_red"),
        "citizen_2": r(cloth="cloth_yellow", long=True, sash="canvas_red", hair="bun"),
        "citizen_3": r(cloth="cloth_blue", long=True, cloak="cloth_white", hair="veil"),
        "citizen_4": r(cloth="ochre", skin="skin_dark", hair="hat", prop=w.hand_prop("bag")),
        "citizen_5": r(cloth="canvas_red", sash="cloth_white", beard=True),
        "citizen_6": r(cloth="cloth_purple", long=True, sash="cloth_white", hair="bun", hair_mat="hair_red"),
        "citizen_7": r(cloth="grey", long=True, cloak="brown", hair="bald", hair_mat="hair_grey", beard=True, hands=((0.085, -0.10, 0.36), None), prop=w.staff_prop()),
        "citizen_8": r(cloth="brown", skin="skin_dark", hands=(w.UP_R, w.UP_L), prop=w.head_load("basket")),
        "soldier": r(cloth="canvas_red", armor="iron", hair="helmet", hair_mat="bronze", hands=((0.075, -0.10, 0.37), (0.045, 0.100, 0.33)), prop=soldier_props),
        "child_0": child("cloth_yellow"), "child_1": child("cloth_blue", "hair_red"), "child_2": child("canvas_red", long=True),
        "athlete": r(cloth="cloth_white", sleeves=False, stride=1.25, skin="skin_dark", hair="wreath", prop=w.hand_prop("bag")),
        "charioteer": r(cloth="canvas_red", armor="leather", hair="helmet", hair_mat="leather"),
        "dog": dog,
    }


# ================================================================ Besucher und Bedienstete
def talker(cloth, toga=None, long=True, hair="short", hair_mat="hair", beard=False, sash=None, skin="skin"):
    """Stehende Figur im Gespräch: redet mit den Händen, verlagert das Gewicht."""
    def fn(M, phase, facing):
        a, b = wave(phase), wave(phase, 2, 0.7)
        person(M, 0, cloth, rig=Rig(facing=facing), long=long, toga=toga, feet=STAND, hands=((0.115, -0.085 - 0.02 * b, 0.375 + 0.055 * max(0, a)), (0.07, 0.085, 0.30 + 0.015 * b)),
               lean=0.02 + 0.025 * a, hair=hair, hair_mat=hair_mat, beard=beard, sash=sash, skin=skin)
    return fn


def seated(R, M, cloth, hands, hip=0.150, lean=0.0, **kw):
    """Auf einer Bank oder Stufe sitzend; hip = Sitzhöhe über den Füßen."""
    return person(M, 0, cloth, rig=R, feet=((0.125, -0.036), (0.120, 0.036)), squat=0.293 - hip, hands=hands, lean=lean, **kw)


def sitter(cloth, **kw):
    def fn(M, phase, facing):
        a = wave(phase)
        seated(Rig(facing=facing), M, cloth, ((0.12, -0.05, 0.25 + 0.05 * max(0, a)), (0.11, 0.04, 0.20)), lean=0.05 + 0.03 * a, **kw)
    return fn


def pupil(M, phase, facing):
    """Schulkind mit Wachstafel auf den Knien."""
    R = Rig(facing=facing, s=0.74)
    a = wave(phase, 2)
    seated(R, M, "cloth_white", ((0.12, -0.02 + 0.02 * a, 0.245), (0.12, 0.055, 0.215)), lean=0.22, sleeves=True)
    R.tube([(0.10, -0.05, 0.222), (0.10, 0.05, 0.222)], 0.03, M["wood_light"], seg=4, flat=0.2)


def lecturer(M, phase, facing):
    """Lehrer mit Zeigestab."""
    R = Rig(facing=facing)
    u = 0.5 + 0.5 * wave(phase)
    hand = (0.12, -0.06, 0.38 + 0.09 * u)
    person(M, 0, "grey", rig=R, long=True, toga="cloth_white", feet=STAND, hands=(hand, (0.09, 0.05, 0.31)), hair="bald", hair_mat="hair_grey", beard=True, lean=0.03)
    R.tube([hand, (0.27, -0.03, 0.42 + 0.16 * u)], 0.005, M["wood"], seg=5)


def reader(M, phase, facing):
    """Liest im Stehen eine Schriftrolle, die sich langsam weiterdreht."""
    R = Rig(facing=facing)
    o = 0.012 * wave(phase)
    person(M, 0, "cloth_white", rig=R, long=True, toga="ochre", feet=STAND, hands=((0.12, -0.05 + o, 0.36), (0.12, 0.05 + o, 0.36)), lean=0.07, beard=True)
    for r in (-0.05, 0.05):
        R.tube([(0.125, r + o, 0.335), (0.135, r + o, 0.415)], 0.011, M["cloth_white"], seg=9)
    R.slab(0.124, -0.05 + o, 0.342, 0.128, 0.05 + o, 0.405, M["cloth_white"])


def worshipper(M, phase, facing):
    """Betende mit erhobenen Händen."""
    u = 0.5 + 0.5 * wave(phase)
    person(M, 0, "cloth_blue", rig=Rig(facing=facing), long=True, sash="cloth_white", feet=STAND, hands=((0.09, -0.12, 0.42 + 0.10 * u), (0.09, 0.12, 0.42 + 0.10 * u)), hair="veil", lean=0.10 - 0.12 * u)


def offering(M, phase, facing):
    """Priester gießt am Altar aus einer Schale."""
    R = Rig(facing=facing)
    u = 0.5 + 0.5 * wave(phase)
    h = (0.15, -0.04, 0.33 + 0.05 * u)
    person(M, 0, "cloth_white", rig=R, long=True, toga="canvas_red", feet=STAND, hands=(h, (0.10, 0.08, 0.40)), hair="wreath", hair_mat="hair_grey", beard=True, lean=0.08)
    R.loft([ring(h[2] + z, q, q, h[0] + 0.02, h[1], seg=14) for (z, q) in ((0.0, 0.014), (0.016, 0.034))], M["gold"])
    if u < 0.5:
        R.tube([(h[0] + 0.05, h[1], h[2] + 0.01), (h[0] + 0.075, h[1], h[2] - 0.06), (h[0] + 0.08, h[1], h[2] - 0.15)], [0.005, 0.006, 0.004], M["canvas_red"], seg=5)


def swimmer(M, phase, facing):
    """Badender im Becken, nur Schultern, Kopf und Arme über Wasser."""
    R = Rig(facing=facing)
    a = wave(phase)
    skin = M["skin"]
    z = 0.006 * wave(phase, 2)
    R.ball(0, 0, 0.012 + z, 0.040, skin, rr=0.072, rz=0.034)
    R.tube([(0.004, 0, 0.03 + z), (0.010, 0, 0.07 + z)], 0.019, skin)
    R.ball(0.014, 0, 0.100 + z, 0.036, skin, rr=0.031, rz=0.042, seg=16, rings=12)
    R.ball(0.004, 0, 0.114 + z, 0.038, M["hair"], rr=0.034, rz=0.034)
    for k in (-1, 1):
        R.tube([(0.0, k * 0.066, 0.02 + z), (0.05, k * (0.105 + 0.015 * a), 0.022), (0.12 + 0.02 * a, k * (0.075 + 0.035 * a), 0.008)], [0.020, 0.015, 0.010], skin)
    n = 26
    q = 0.10 + 0.045 * phase
    R.loft([[(math.cos(t) * r_, math.sin(t) * r_, 0.0015) for t in np.linspace(0, TAU, n, endpoint=False)] for r_ in (q, q + 0.0035)], M["cloth_white"], cap=False)


def bather(M, phase, facing):
    """Sitzt mit Handtuch am Beckenrand und plantscht mit den Füßen."""
    R = Rig(facing=facing)
    a = wave(phase)
    person(M, 0, "cloth_white", rig=R, feet=((0.13, -0.036, 0.03 + 0.02 * a), (0.13, 0.036, 0.03 - 0.02 * a)), squat=0.150, hands=((-0.05, -0.11, 0.16), (0.10, 0.05, 0.22)), sleeves=False, lean=-0.05)


def water_girl(M, phase, facing):
    """Zieht am Brunnen das Seil hoch."""
    R = Rig(facing=facing)
    u = phase
    a = (0.14, -0.03, 0.44 - 0.14 * ((u * 2) % 1))
    b = (0.14, 0.03, 0.44 - 0.14 * ((u * 2 + 0.5) % 1))
    person(M, 0, "cloth_blue", rig=R, long=True, feet=STAND, hands=(a, b), hair="bun", sash="cloth_white", lean=0.10 + 0.04 * wave(phase, 2))
    R.tube([(0.145, 0, 0.62), (0.145, 0, 0.16)], 0.004, M["canvas"], seg=5)


def guard(M, phase, facing):
    """Wachposten mit Speer und Schild, dreht nur leicht den Oberkörper."""
    R = Rig(facing=facing)
    k = person(M, 0, "canvas_red", rig=R, armor="iron", hair="crest", hair_mat="bronze", feet=STAND, hands=((0.075, -0.10, 0.37), (0.045, 0.100, 0.33)), lean=0.015 * wave(phase))
    soldier_props(M, R, 0, k)


def helper(kind):
    """Handlanger: fegt, rührt oder schleppt an Ort und Stelle."""
    def fn(M, phase, facing):
        R = Rig(facing=facing)
        a = wave(phase)
        h = (0.13 + 0.02 * a, -0.05 + 0.05 * a, 0.36)
        person(M, 0, "ochre" if kind == "broom" else "cloth_blue", rig=R, feet=STAND, hands=(h, (0.11, 0.04 + 0.03 * a, 0.26)), lean=0.22, skin="skin_dark", sash="brown")
        tip = (0.22, 0.10 * a, 0.03 if kind == "broom" else 0.12)
        R.tube([(h[0] - 0.015, h[1] * 1.2, h[2] + 0.08), tip], 0.006, M["wood_light"], seg=6)
        if kind == "broom":
            R.tube([(tip[0] - 0.01, tip[1], 0.075), (tip[0], tip[1], 0.035), (tip[0] + 0.02, tip[1] * 1.15, 0.002)], [0.010, 0.026, 0.036], M["straw"], seg=8, flat=0.7)
        else:
            R.loft([ring(z, q, q, 0.23, 0, seg=20) for (z, q) in ((0.0, 0.070), (0.09, 0.088), (0.13, 0.086))], M["terracotta"])
            R.loft([ring(z, 0.078, 0.078, 0.23, 0, seg=20) for z in (0.11, 0.132)], M["clay_wet"])
    return fn


# ================================================================ Sport und Spiele
def runner(cloth, skin="skin"):
    def fn(M, phase, facing):
        person(M, phase, cloth, rig=Rig(facing=facing), stride=1.75, lean=0.20, sleeves=False, skin=skin, legs=skin)
    return fn


def discus(M, phase, facing):
    """Diskuswerfer: ausholen, drehen, werfen."""
    R = Rig(facing=facing)
    u = 0.5 - 0.5 * math.cos(phase * TAU)
    ang = -2.4 + 2.9 * u ** 1.5
    hd = (math.cos(ang) * 0.17, math.sin(ang) * 0.17 - 0.02, 0.30 + 0.20 * u)
    person(M, 0, "cloth_white", rig=R, feet=((0.06, -0.05), (-0.05, 0.05)), hands=(hd, (0.08 - 0.12 * u, 0.12, 0.30)), lean=0.30 - 0.25 * u, squat=0.03 * (1 - u), sleeves=False, skin="skin_dark", legs="skin_dark", hair="wreath")
    if u < 0.93:
        R.ball(hd[0] * 1.15, hd[1] * 1.15, hd[2] - 0.01, 0.036, M["bronze"], rz=0.009, tilt=0.5)


def javelin(M, phase, facing):
    R = Rig(facing=facing)
    u = 0.5 - 0.5 * math.cos(phase * TAU)
    hd = (-0.10 + 0.20 * u, -0.09, 0.50 + 0.05 * u)
    person(M, 0, "cloth_yellow", rig=R, feet=((-0.07, -0.04), (0.08, 0.04)), hands=(hd, (0.14 - 0.08 * u, 0.09, 0.42 - 0.12 * u)), lean=-0.12 + 0.28 * u, sleeves=False)
    if u < 0.95:
        R.tube([(hd[0] - 0.24, hd[1], hd[2] - 0.05), (hd[0] + 0.28, hd[1], hd[2] + 0.075)], 0.005, M["wood_light"], seg=5)


def wrestlers(M, phase, facing):
    """Zwei Ringer im Griff, die sich gegenseitig schieben."""
    a = wave(phase) * 0.030
    b = wave(phase, 2)
    A = Rig(facing=facing).sub(f=-0.125 + a)
    x, y, _ = Rig(facing=facing).p(0.125 + a, 0, 0)
    B = Rig(x, y, (-facing[0], -facing[1]))
    for R, cloth, skin, s in ((A, "canvas_red", "skin", 1), (B, "cloth_blue", "skin_dark", -1)):
        person(M, 0, cloth, rig=R, feet=((-0.07 + 0.015 * b * s, -0.055), (0.035, 0.055)), hands=((0.175, -0.05, 0.38), (0.17, 0.065, 0.30 + 0.02 * b)), lean=0.55, squat=0.035, sleeves=False, skin=skin, legs=skin)


def weights(M, phase, facing):
    """Stemmt zwei Halteren über den Kopf."""
    R = Rig(facing=facing)
    u = 0.5 - 0.5 * math.cos(phase * TAU)
    z = 0.34 + 0.29 * u
    person(M, 0, "ochre", rig=R, feet=((0.0, -0.06), (0.0, 0.06)), hands=((0.05 * (1 - u) + 0.02, -0.12, z), (0.05 * (1 - u) + 0.02, 0.12, z)), squat=0.025 * (1 - u), sleeves=False, skin="skin_dark", legs="skin_dark", beard=True)
    for k in (-1, 1):
        f = 0.05 * (1 - u) + 0.02
        R.tube([(f - 0.055, k * 0.125, z + 0.012), (f + 0.055, k * 0.125, z + 0.012)], 0.008, M["iron"], seg=7)
        for q in (-0.055, 0.055):
            R.ball(f + q, k * 0.125, z + 0.012, 0.024, M["iron"])


def ballplayer(cloth, skin="skin"):
    """Fängt den Ball (Bild 0) und wirft ihn hoch zurück (Bild 4)."""
    def fn(M, phase, facing):
        u = 0.5 + 0.5 * math.cos(phase * TAU)
        person(M, 0, cloth, rig=Rig(facing=facing), feet=((0.03, -0.05), (-0.03, 0.05)), hands=((0.12, -0.05, 0.50 - 0.20 * u), (0.12, 0.05, 0.50 - 0.20 * u)), squat=0.03 * u, lean=0.16 * u, sleeves=False, skin=skin, legs=skin)
    return fn


def ball(M, phase, facing):
    R = Rig(facing=facing)
    R.ball(0, 0, 0, 0.036, M["canvas_red"], seg=18, rings=12)
    a = phase * TAU
    R.loft([[(math.cos(t) * 0.037 * math.cos(a) - q * math.sin(a), math.sin(t) * 0.037, math.cos(t) * 0.037 * math.sin(a) + q * math.cos(a)) for t in np.linspace(0, TAU, 20, endpoint=False)] for q in (-0.006, 0.006)],
           M["cloth_white"], cap=False)


def duel(armed):
    """Zwei Gladiatoren: einer schlägt, der andere fängt mit dem Schild ab, dann umgekehrt."""
    def fighter(M, R, u, cloth, crest, skin):
        hr = lerp((0.02, -0.12, 0.50), (0.20, -0.02, 0.36), u)
        hl = lerp((0.13, 0.06, 0.36), (0.09, 0.11, 0.30), u)
        k = person(M, 0, cloth, rig=R, feet=((-0.06, -0.05), (0.07, 0.05)), hands=(hr, hl), lean=0.05 + 0.20 * u, squat=0.015, hair=crest, hair_mat="bronze", armor="leather" if armed else None, sleeves=False, skin=skin, legs=skin)
        d = np.array(lerp((-0.35, 0.0, 0.93), (0.99, 0.0, 0.05), u))
        a = np.array(hr)
        R.tube([a - d * 0.02, a + d * 0.05, a + d * 0.17, a + d * 0.20], [0.009, 0.012, 0.010, 0.001], M["blade"], seg=6, flat=0.4)
        R.loft([[(hl[0] + 0.03 + q, hl[1] + math.cos(t) * 0.085 * m, hl[2] + math.sin(t) * 0.10 * m) for t in np.linspace(0, TAU, 20, endpoint=False)] for (q, m) in ((0.0, 1.0), (0.012, 0.95), (0.026, 0.4))], M["canvas_red" if crest == "crest" else "bronze"])
        return k

    def fn(M, phase, facing):
        u = max(0.0, wave(phase)) ** 0.6
        v = max(0.0, -wave(phase)) ** 0.6
        o = Rig(facing=facing)
        fighter(M, o.sub(f=-0.20 + 0.03 * u), u, "canvas_red", "crest", "skin")
        x, y, _ = o.p(0.20 - 0.03 * v, 0, 0)
        fighter(M, Rig(x, y, (-facing[0], -facing[1])), v, "cloth_blue", "helmet", "skin_dark")
    return fn


def performer(tragic):
    """Schauspieler mit Maske und großer Geste."""
    def fn(M, phase, facing):
        R = Rig(facing=facing)
        a, b = wave(phase), wave(phase, 1, 1.4)
        k = person(M, 0, "cloth_yellow" if tragic else "cloth_green", rig=R, long=True, cloak="canvas_red" if tragic else "cloth_blue", feet=STAND, sash=None if tragic else "cloth_white",
                   hands=((0.10, -0.15, 0.42 + 0.13 * a), (0.10, 0.14, 0.40 + 0.10 * b)), lean=0.06 * a, hair="curly", hair_mat="hair_red" if tragic else "hair")
        h = k["head"]
        R.ball(h[0] + 0.024, 0, h[2] - 0.002, 0.018, M["bone"], rr=0.036, rz=0.050)
        for q in (-0.014, 0.014):
            R.ball(h[0] + 0.040, q, h[2] + 0.010, 0.005, M["black"], rr=0.008, rz=0.006)
        R.ball(h[0] + 0.039, 0, h[2] - 0.020, 0.005, M["black"], rr=0.014, rz=0.010 if tragic else 0.006)
    return fn


def musician(M, phase, facing):
    """Spielt den Aulos, die Doppelflöte."""
    R = Rig(facing=facing)
    a = wave(phase, 2)
    k = person(M, 0, "cloth_white", rig=R, long=True, sash="cloth_purple", feet=STAND, hands=((0.13, -0.045, 0.405 + 0.01 * a), (0.13, 0.045, 0.405 - 0.01 * a)), lean=0.04 + 0.03 * a, hair="wreath")
    h = k["head"]
    for q in (-1, 1):
        R.tube([(h[0] + 0.036, q * 0.004, h[2] - 0.020), (0.20, q * 0.065, 0.385)], [0.005, 0.009], M["wood_light"], seg=7)


FACTIONS = {"red": ("canvas_red", "horse_brown"), "white": ("cloth_white", "horse_white"), "green": ("cloth_green", "horse_black"), "blue": ("cloth_blue", "horse_brown")}


def chariot(faction):
    """Quadriga im Galopp in den Farben einer der vier Rennparteien."""
    cloth, coat = FACTIONS[faction]

    def fn(M, phase, facing):
        R = Rig(facing=facing)
        for i, r in enumerate((-0.195, -0.065, 0.065, 0.195)):
            H = R.sub(f=0.26 - 0.025 * abs(i - 1.5), r=r)
            w.quadruped(M, H, phase + i * 0.13, M[coat], h=0.265, L=0.165, w=0.050, neck=0.12, neck_up=0.135, head_l=0.050, ears=0.030, mane="hair" if coat != "horse_white" else "cloth_white", stride=1.75, tail=0.10)
            H.tube([(0.085, -0.052, 0.27), (0.095, 0, 0.215), (0.085, 0.052, 0.27)], 0.009, M[cloth], seg=6)
        R.tube([(-0.16, 0, 0.13), (0.10, 0, 0.21), (0.32, 0, 0.27)], 0.009, M["wood"], seg=7)
        R.tube([(0.31, -0.22, 0.345), (0.31, 0.22, 0.345)], 0.008, M["wood"], seg=7)
        # Wagenkorb mit gerundeter Brüstung
        R.slab(-0.34, -0.085, 0.115, -0.15, 0.085, 0.130, M["wood"])
        arc = np.linspace(-1.75, 1.75, 17)
        rows = [[(-0.235 + math.cos(t) * q, math.sin(t) * q * 0.98, z) for t in arc] + [(-0.235 + math.cos(t) * (q - 0.007), math.sin(t) * (q - 0.007) * 0.98, z) for t in arc[::-1]]
                for (z, q) in ((0.115, 0.090), (0.20, 0.098), (0.275, 0.104))]
        R.loft(rows, M[cloth])
        R.tube([(-0.235 + math.cos(t) * 0.103, math.sin(t) * 0.101, 0.278) for t in arc], 0.0075, M["gold"], seg=6)
        spin = phase * TAU / 8
        for r in (-0.115, 0.115):
            w.wheel(R, -0.25, r, 0.095, spin, M)
        # Lenker mit Zügeln und Peitsche
        D = R.sub(f=-0.27, z=0.130)
        a = wave(phase, 2)
        person(M, 0, cloth, rig=D, feet=((0.03, -0.04), (-0.03, 0.04)), hands=((0.15, -0.05 - 0.02 * a, 0.36 + 0.03 * a), (0.15, 0.05, 0.34)), lean=0.28, squat=0.03, hair="helmet", hair_mat="leather", sleeves=False)
        for r in (-0.16, 0.16):
            R.tube([(-0.12, math.copysign(0.05, r), 0.475), (0.10, r * 0.7, 0.42), (0.40, r, 0.415)], 0.0035, M["leather"], seg=4)
        R.tube([(-0.12, -0.07, 0.49 + 0.03 * a), (0.02, -0.10, 0.58 + 0.03 * a), (0.16, -0.12, 0.54 - 0.03 * a)], [0.005, 0.003, 0.002], M["wood"], seg=4)
    return fn


def visitors():
    """(Schlüssel, Funktion, Radius, Optionen)"""
    eight = {"facings": w.FACINGS_8}
    out = [
        ("talker_0", talker("cloth_white", toga="cloth_white", beard=True), 0.42, {}), ("talker_1", talker("cloth_white", toga="cloth_purple", hair_mat="hair_grey"), 0.42, {}),
        ("talker_2", talker("cloth_green", hair="bun", sash="cloth_yellow"), 0.42, {}), ("talker_3", talker("ochre", long=False, skin="skin_dark", sash="canvas_red"), 0.42, {}),
        ("sitter_0", sitter("cloth_white", toga=None, beard=True, sash="canvas_red"), 0.42, {}), ("sitter_1", sitter("cloth_yellow", hair="bun", sash="cloth_blue"), 0.42, {}),
        ("pupil", pupil, 0.40, {}), ("lecturer", lecturer, 0.45, {}), ("reader", reader, 0.42, {}), ("worshipper", worshipper, 0.42, {}), ("offering", offering, 0.42, {}),
        ("swimmer", swimmer, 0.30, {"shadow": False}), ("bather", bather, 0.42, {}), ("water_girl", water_girl, 0.42, {}), ("guard", guard, 0.42, {}),
        ("broom", helper("broom"), 0.45, {}), ("stirrer", helper("stir"), 0.45, {}),
        ("runner_0", runner("canvas_red"), 0.45, eight), ("runner_1", runner("cloth_blue", "skin_dark"), 0.45, eight), ("runner_2", runner("cloth_white"), 0.45, eight),
        ("discus", discus, 0.45, {}), ("javelin", javelin, 0.50, {}), ("wrestlers", wrestlers, 0.55, {}), ("weights", weights, 0.45, {}),
        ("ballplayer_0", ballplayer("cloth_yellow"), 0.42, {}), ("ballplayer_1", ballplayer("cloth_blue", "skin_dark"), 0.42, {}), ("ball", ball, 0.12, {"shadow": False}),
        ("duel_0", duel(True), 0.65, {}), ("duel_1", duel(False), 0.65, {}),
        ("performer_0", performer(True), 0.45, {}), ("performer_1", performer(False), 0.45, {}), ("musician", musician, 0.45, {}),
    ]
    return out + [("chariot_" + f, chariot(f), 0.75, eight) for f in FACTIONS]


def render_all(out_dir, manifest, only=None):
    import bpy
    lib.set_variant(0)
    scene = bpy.context.scene
    old = scene.cycles.samples
    scene.cycles.samples = 16
    M = w.clothing()
    items = [("walker_" + k, fn, 0.45, {}) for k, fn in pedestrians().items()] + [("worker_" + k, fn, r, o) for (k, fn, r, o) in visitors()]
    for key, fn, radius, opts in items:
        if only and not key.startswith(only):
            continue
        lib.set_resolution(3 if "chariot_" in key else 4)
        w.render_sheet(key, lambda _m, p, f, fn=fn: fn(M, p, f), out_dir, manifest, radius, height=0.85, ext=".webp", **opts)
    scene.cycles.samples = old
