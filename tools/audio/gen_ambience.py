"""Erzeugt die Umgebungsklänge der Stadtansicht: Schleifen und einzelne Laute (siehe src/view/soundscape.gd).

Aufruf: /opt/artenv/bin/python tools/audio/gen_ambience.py [Name …]
Ergebnis: assets/audio/amb_*.ogg (Schleifen) und assets/audio/spot_*.ogg (Einzellaute)
"""
import sys

import numpy as np
from scipy import signal

from gen_audio import SR, bandpass, bell, drum, highpass, lowpass, pluck, reverb, save, t

SEAM = 1.5          # Überblendung an der Nahtstelle der Schleifen (Sekunden)
LOUD = 0.085        # Effektivwert aller Schleifen; die Mischung macht das Spiel


def rand(seed):
    return np.random.default_rng(seed)


def noise(r, n):
    return r.standard_normal(n)


def put(out, s, at, gain=1.0):
    """Legt s ab at (Sekunden) auf out; was hinten übersteht, läuft vorn weiter."""
    i = int(at * SR) % len(out)
    head = min(len(s), len(out) - i)
    out[i:i + head] += s[:head] * gain
    if head < len(s):
        rest = s[head:head + len(out)]
        out[:len(rest)] += rest * gain


def drift(r, n, period, lo=0.0, hi=1.0):
    """Langsame Zufallskurve, die am Ende wieder am Anfang ankommt."""
    knots = max(3, int(n / SR / period))
    k = r.uniform(lo, hi, knots)
    x = np.arange(n) / n * knots
    i = x.astype(int) % knots
    f = 0.5 - 0.5 * np.cos(np.pi * (x % 1.0))
    return k[i] * (1 - f) + k[(i + 1) % knots] * f


def seamless(make, dur):
    """Ruft make(n) mit Überlänge auf und blendet den Überhang in den Anfang."""
    n, f = int(dur * SR), int(SEAM * SR)
    x = make(n + f)
    u = np.linspace(0, np.pi / 2, f)
    x[:f] = x[:f] * np.sin(u) + x[n:] * np.cos(u)
    return x[:n]


def bed(r, dur, lo, hi):
    """Nahtloses Rauschband, auf Effektivwert 1 gebracht."""
    x = seamless(lambda n: bandpass(noise(r, n), lo, hi), dur)
    return x / np.sqrt(np.mean(x ** 2))


def save_loop(name, x, loud=LOUD):
    x = x - np.mean(x, axis=0)
    x = x * loud / np.sqrt(np.mean(x ** 2))
    peak = np.max(np.abs(x))
    if peak > 0.85:                      # Spitzen weich abfangen, statt die ganze Schleife leiser zu machen
        x = np.tanh(x / 0.85) * 0.85
    save("amb_" + name, x, min(peak, 0.85))


def ring(effect, x):
    """Wendet einen Effekt so an, dass Nachhall und Filter über die Nahtstelle hinweg weiterlaufen."""
    return effect(np.concatenate([x, x]))[len(x):]


def wide(make):
    """Zwei unabhängige Kanäle"""
    return np.stack([make(0), make(1)], 1)


# ------------------------------------------------------------------ Stimmen
VOWELS = [(730, 1090, 2440), (530, 1840, 2480), (390, 1990, 2550), (570, 840, 2410), (440, 1020, 2240), (640, 1190, 2390)]


def voice(r, dur, pitch, vowel, bend=0.0, breath=0.02):
    """Ein gesungener oder gerufener Vokal: Stimmbandimpulse durch drei Formanten."""
    x = t(dur)
    f = pitch * (1 + bend * np.sin(np.pi * x / dur) + 0.012 * np.sin(2 * np.pi * r.uniform(4.5, 6) * x + r.uniform(0, 6)))
    src = signal.sawtooth(2 * np.pi * np.cumsum(f) / SR + r.uniform(0, 6)) + noise(r, len(x)) * breath
    out = np.zeros(len(x))
    for k, (centre, gain) in enumerate(zip(vowel, (1.0, 0.55, 0.22))):
        w = 70 + 40 * k
        b, a = signal.iirpeak(centre, centre / w, SR)
        out += signal.lfilter(b, a, src) * gain
    e = np.clip(np.minimum(x / 0.03, (dur - x) / 0.06), 0, 1)
    return out * e


def babble(seed, dur, talkers, low=95, high=235):
    """Stimmengewirr: jede Person redet in Sätzen aus Silben, verständlich ist niemand."""
    r = rand(seed)
    out = np.zeros(int(dur * SR))
    for _ in range(talkers):
        pitch = r.uniform(low, high)
        size = r.uniform(0.92, 1.18)
        gain = r.uniform(0.35, 1.0) ** 1.5
        at = r.uniform(0, 2)
        while at < dur:
            for k in range(r.integers(4, 13)):       # ein Satz, der zum Ende hin absinkt
                d = r.uniform(0.09, 0.22)
                v = VOWELS[r.integers(len(VOWELS))]
                put(out, voice(r, d, pitch * r.uniform(0.92, 1.12) * (1 - 0.01 * k), [q * size for q in v], 0.04), at, gain * r.uniform(0.5, 1))
                if r.random() < 0.4:                 # Zischlaut
                    n = int(0.05 * SR)
                    put(out, bandpass(noise(r, n), 2500, 6500) * np.hanning(n), at + d, gain * 0.10)
                at += d + r.uniform(0.01, 0.07)
            at += r.uniform(0.4, 2.2)
    return ring(lambda x: lowpass(x, 3200), out)


def crowd_roar(r, dur, voices):
    """Jubel: viele langgezogene Rufe übereinander, dazu Rauschen."""
    out = np.zeros(int((dur + 0.6) * SR))
    for _ in range(voices):
        d = dur * r.uniform(0.45, 0.95)
        s = voice(r, d, r.uniform(150, 420), [q * r.uniform(0.95, 1.2) for q in VOWELS[r.choice([0, 3, 5])]], r.uniform(0.05, 0.25), 0.15)
        s *= np.sin(np.pi * np.linspace(0, 1, len(s)) ** 0.6)
        i = int(r.uniform(0, dur - d) * SR)
        out[i:i + len(s)] += s
    hiss = bandpass(noise(r, len(out)), 500, 3500) * np.sin(np.pi * np.linspace(0, 1, len(out)) ** 0.5) ** 2
    return out / np.max(np.abs(out)) + hiss * 0.10


# ------------------------------------------------------------------ Natur
def wind():
    """Wind über offenem Land; liegt unter allem anderen."""
    dur = 24.0

    def side(c):
        r = rand(11 + c)
        n = int(dur * SR)
        gust = drift(rand(5), n, 3.4, 0.35, 1.0)
        return bed(r, dur, 60, 320) * gust + bed(r, dur, 350, 900) * gust ** 3 * 0.35 + bed(r, dur, 1800, 5000) * gust ** 4 * 0.05
    save_loop("wind", wide(side))


def chirp(r, f0, f1, d, wobble=0.0, rate=30.0):
    x = t(d)
    f = f0 + (f1 - f0) * x / d + wobble * np.sin(2 * np.pi * rate * x)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return (np.sin(ph) + 0.12 * np.sin(2 * ph)) * np.sin(np.pi * x / d) ** 1.4


def bird_song(r, kind):
    """Drei Arten: Fink (absteigende Strophe), Meise (Zweitonruf), Lerche (Triller)"""
    out = np.zeros(int(2.6 * SR))
    at = 0.0
    if kind == 0:
        f = r.uniform(4300, 5000)
        for k in range(r.integers(7, 12)):
            put(out, chirp(r, f * 1.06, f * 0.9, 0.07), at, 0.6 + 0.05 * k)
            at += 0.115 - 0.004 * k
            f *= 0.955
        put(out, chirp(r, f, f * 1.5, 0.16, 250), at, 1.1)
    elif kind == 1:
        f = r.uniform(3500, 4200)
        for _ in range(r.integers(3, 6)):
            put(out, chirp(r, f * 1.22, f * 1.2, 0.10), at, 0.9)
            put(out, chirp(r, f, f * 0.98, 0.14), at + 0.13, 0.8)
            at += 0.36
    else:
        for _ in range(r.integers(3, 6)):
            f = r.uniform(3000, 5200)
            put(out, chirp(r, f, f * r.uniform(0.85, 1.2), r.uniform(0.16, 0.34), f * 0.10, r.uniform(22, 38)), at, 0.8)
            at += r.uniform(0.22, 0.42)
    return out


def birds():
    dur = 30.0
    r = rand(21)
    out = np.zeros((int(dur * SR), 2))
    for k in range(17):
        s = bird_song(r, r.integers(3))
        far = r.uniform(0.12, 1.0) ** 1.6
        s = reverb(s, 1.1, 0.35 + 0.35 * (1 - far), k)
        s = lowpass(s, 4500 + 6000 * far)
        pan = r.uniform(-0.8, 0.8)
        at = dur * (k + r.uniform(0, 0.8)) / 17
        for c, g in enumerate(((1 - pan) / 2, (1 + pan) / 2)):
            line = np.zeros(len(out))
            put(line, s, at + c * 0.0004 * pan, far * g)
            out[:, c] += line
    save_loop("birds", out, 0.05)


def night():
    """Grillen: jede zirpt in Dreiergruppen auf eigener Tonhöhe, eine Zikade hält den Ton."""
    dur = 24.0
    r = rand(31)
    n = int(dur * SR)
    out = np.zeros((n, 2))
    for k in range(9):
        f = r.uniform(3900, 4900)
        beats = int(dur / r.uniform(0.55, 0.95))         # ganze Zahl von Rufen je Schleife
        line = np.zeros(n)
        call = np.zeros(int(0.13 * SR))
        for p in range(3):
            x = t(0.026)
            put(call, np.sin(2 * np.pi * f * x) * np.sin(np.pi * x / 0.026) ** 2, p * 0.042)
        quiet = drift(r, n, 5.0, -0.5, 1.0).clip(0, 1)   # zwischendurch schweigt sie
        for b in range(beats):
            put(line, call, b * dur / beats + r.uniform(0, 0.02))
        far = r.uniform(0.15, 1.0)
        pan = r.uniform(-0.9, 0.9)
        out += np.outer(line * quiet * far, [(1 - pan) / 2, (1 + pan) / 2])
    air = np.stack([bed(r, dur, 5200, 7800), bed(r, dur, 5200, 7800)], 1)
    tremble = 0.6 + 0.4 * np.sin(2 * np.pi * 38 * np.arange(n) / SR)
    out = out / np.sqrt(np.mean(out ** 2)) + air * (tremble * drift(r, n, 6.0, 0.1, 0.5))[:, None] * 0.6
    save_loop("night", out, 0.035)


def sea():
    """Brandung: Wellen laufen auf, brechen und ziehen sich über den Kies zurück."""
    dur = 27.0

    def side(c):
        r = rand(41 + c)
        n = int(dur * SR)
        out = bed(r, dur, 50, 260) * 0.35
        breaker, wash = bed(r, dur, 180, 1100), bed(r, dur, 1200, 6500)
        swell, foam = np.zeros(n), np.zeros(n)
        w = rand(9)                                      # beide Kanäle hören dieselben Wellen
        for k in range(5):
            at = k * dur / 5 + w.uniform(0, 1.2) + c * 0.25
            g = w.uniform(0.6, 1.0)
            x = t(5.6)
            put(swell, np.interp(x, [0, 1.6, 2.1, 3.4, 5.6], [0, 0.55, 1, 0.3, 0]), at, g)
            put(foam, np.interp(x, [0, 1.8, 2.4, 3.6, 5.6], [0, 0.1, 1, 0.55, 0]) ** 1.3, at, g)
        return out + breaker * swell + wash * foam * 0.42
    save_loop("sea", wide(side))


def bubbles(r, dur, count, lo, hi, gain):
    """Glucksen: aufsteigende Luftblasen (kurze Töne, deren Höhe anzieht)"""
    out = np.zeros(int(dur * SR))
    for _ in range(count):
        d = r.uniform(0.02, 0.07)
        x = t(d)
        f = r.uniform(lo, hi)
        s = np.sin(2 * np.pi * np.cumsum(f * (1 + 0.35 * x / d)) / SR) * np.exp(-x * 4.5 / d) * np.minimum(1, x / 0.002)
        put(out, s, r.uniform(0, dur), gain * r.uniform(0.2, 1) ** 2)
    return out


def river():
    dur = 18.0

    def side(c):
        r = rand(51 + c)
        n = int(dur * SR)
        return (bed(r, dur, 250, 900) * drift(r, n, 2.0, 0.6, 1.0) + bed(r, dur, 1200, 4200) * drift(r, n, 1.2, 0.25, 0.6)
                + bubbles(r, dur, 1500, 380, 1500, 3.2))
    save_loop("river", wide(side))


def fountain():
    """Springbrunnen: heller Strahl, der ins Becken plätschert"""
    dur = 12.0
    r = rand(61)
    n = int(dur * SR)
    out = bed(r, dur, 1500, 7000) * drift(r, n, 0.7, 0.55, 0.85) + bed(r, dur, 400, 1300) * 0.4
    save_loop("fountain", out + bubbles(r, dur, 1900, 700, 2600, 3.0))


def fire():
    dur = 14.0
    r = rand(71)
    n = int(dur * SR)
    out = bed(r, dur, 45, 240) * drift(r, n, 0.5, 0.5, 1.0) + bed(r, dur, 400, 1800) * drift(r, n, 0.3, 0.1, 0.35)
    for _ in range(420):                                 # Knacken im Gebälk
        d = r.uniform(0.003, 0.018)
        x = t(d * 3)
        put(out, highpass(noise(r, len(x)), 900) * np.exp(-x / d * 2.5), r.uniform(0, dur), r.uniform(0.2, 1) ** 3 * 6)
    save_loop("fire", out)


# ------------------------------------------------------------------ Stadt
def street():
    """Gemurmel und Schritte auf Pflaster"""
    dur = 22.0
    r = rand(81)
    talk = babble(82, dur, 9)
    out = talk / np.sqrt(np.mean(talk ** 2))
    for _ in range(14):
        at, pace, g = r.uniform(0, dur), r.uniform(0.46, 0.62), r.uniform(0.3, 1.0)
        for k in range(r.integers(6, 14)):
            x = t(0.09)
            s = bandpass(noise(r, len(x)), 300, 2200) * np.exp(-x * 55) + np.sin(2 * np.pi * 95 * x) * np.exp(-x * 45) * 0.6
            put(out, s, at + k * pace + r.uniform(0, 0.03), g * 1.5 * np.sin(np.pi * (k + 1) / 15))
    save_loop("street", ring(lambda x: reverb(x, 0.9, 0.35, 8), out))


def market():
    """Dichtes Gedränge, Händler rufen ihre Ware aus, Geschirr und Münzen klirren, Hühner gackern."""
    dur = 26.0
    r = rand(91)
    talk = babble(92, dur, 20)
    out = talk / np.sqrt(np.mean(talk ** 2))
    for k in range(7):                                   # Marktschreier: Auftakt, langer Ton, Abfall
        at, pitch = dur * (k + r.uniform(0, 0.6)) / 7, r.choice([165, 190, 260, 290])
        call = np.zeros(int(1.9 * SR))
        tune = [(0.18, 1.0), (0.16, 1.12), (0.62, 1.33), (0.42, 1.0)] if k % 2 else [(0.30, 1.25), (0.16, 1.12), (0.55, 1.0)]
        pos = 0.0
        for d, ratio in tune:
            put(call, voice(r, d, pitch * ratio, VOWELS[r.integers(len(VOWELS))], 0.03, 0.08), pos)
            pos += d + 0.03
        put(out, call / np.max(np.abs(call)), at, r.uniform(1.2, 2.2))
    for _ in range(26):                                  # Krüge und Münzen
        x = t(0.16)
        f = r.choice([r.uniform(900, 1700), r.uniform(3000, 4600)])
        put(out, (np.sin(2 * np.pi * f * x) + 0.5 * np.sin(2 * np.pi * f * 2.31 * x)) * np.exp(-x * 38), r.uniform(0, dur), r.uniform(0.2, 0.8))
    for _ in range(5):                                   # Hühner
        at = r.uniform(0, dur)
        for k in range(r.integers(3, 7)):
            d = 0.07 if k else 0.16
            s = voice(r, d, r.uniform(430, 520), (1100, 2300, 3200), 0.25, 0.2)
            put(out, s / np.max(np.abs(s)), at, 0.55)
            at += r.uniform(0.14, 0.26)
    save_loop("market", ring(lambda x: reverb(x, 0.8, 0.3, 9), out))


def harbour():
    """Hafen: Wasser schlägt an die Kaimauer, Taue und Planken knarren, Holz stößt an Holz."""
    dur = 26.0
    r = rand(101)
    n = int(dur * SR)
    out = bed(r, dur, 120, 700) * drift(r, n, 1.1, 0.1, 0.7) + bubbles(r, dur, 420, 260, 800, 3.0)
    for _ in range(17):                                  # Schwappen
        x = t(0.7)
        put(out, bandpass(noise(r, len(x)), 300, 1800) * np.sin(np.pi * x / 0.7) ** 2 * np.exp(-x * 2), r.uniform(0, dur), r.uniform(1.5, 4))
    for _ in range(9):                                   # Knarren: Haftreiben mit schwankender Rate
        d = r.uniform(0.5, 1.3)
        x = t(d)
        rate = r.uniform(26, 50) * (1 + 0.5 * np.sin(np.pi * x / d + r.uniform(0, 1)))
        tick = np.diff(np.floor(np.cumsum(rate) / SR), prepend=0.0)
        s = sum(bandpass(tick, f * 0.92, f * 1.08) for f in r.uniform(350, 1500, 3))
        put(out, s / np.max(np.abs(s)) * np.sin(np.pi * x / d), r.uniform(0, dur), r.uniform(0.8, 2.0))
    for _ in range(8):                                   # Bootsrumpf am Steg
        x = t(0.4)
        put(out, np.sin(2 * np.pi * r.uniform(75, 130) * x) * np.exp(-x * 16) + bandpass(noise(r, len(x)), 200, 900) * np.exp(-x * 60),
            r.uniform(0, dur), r.uniform(1.0, 2.2))
    save_loop("harbour", ring(lambda x: reverb(x, 1.0, 0.2, 10), out))


def arena():
    """Volle Ränge: Raunen, das immer wieder in Jubel umschlägt"""
    dur = 28.0
    r = rand(111)
    talk = babble(112, dur, 26, 110, 300)
    out = talk / np.sqrt(np.mean(talk ** 2)) * 0.8 + bed(r, dur, 350, 1600) * 0.35
    for at, d, g in [(2.5, 3.2, 3.4), (9.0, 2.0, 1.9), (14.5, 4.4, 4.2), (22.5, 2.6, 2.6)]:
        put(out, crowd_roar(r, d, 42), at, g)
        for _ in range(260):                             # Klatschen
            x = t(0.02)
            put(out, bandpass(noise(r, len(x)), 900, 3800) * np.exp(-x * 220), at + d * r.beta(2, 2), g * r.uniform(0.05, 0.35))
    save_loop("arena", ring(lambda x: reverb(x, 1.6, 0.4, 11), out))


def race():
    """Galopp der Viergespanne auf Sand, mit rollenden Rädern"""
    beat = 0.46
    dur = beat * 32
    r = rand(121)
    out = bed(r, dur, 70, 380) * 0.22
    for team in range(2):
        shift, g = r.uniform(0, beat), r.uniform(0.5, 1.0)
        for k in range(32):
            for hoof, gain in ((0.0, 0.7), (0.10, 0.8), (0.20, 1.0)):
                x = t(0.13)
                s = np.sin(2 * np.pi * np.cumsum(95 * (1 + np.exp(-x * 60))) / SR) * np.exp(-x * 38) + bandpass(noise(r, len(x)), 250, 1400) * np.exp(-x * 60) * 0.7
                put(out, s, shift + k * beat + hoof + r.normal(0, 0.008), g * gain * 1.7)
    save_loop("race", out)


# ------------------------------------------------------------------ Einzellaute
def spot(name, x, peak=0.5):
    n = int(0.02 * SR)
    x = np.array(x)
    x[-n:] *= np.linspace(1, 0, n)
    save("spot_" + name, x, peak)


def gulls():
    """Möwen: klagende Rufe, die hochschnellen und abfallen"""
    for v, (count, base) in enumerate([(1, 1050), (4, 1250), (6, 1150)]):
        r = rand(131 + v)
        out = np.zeros(int((0.5 + count * 0.34 + 0.9) * SR))
        for k in range(count):
            d = 0.75 if count == 1 else r.uniform(0.2, 0.28)
            x = t(d)
            f = base * r.uniform(0.96, 1.04) * np.interp(x / d, [0, 0.18, 0.45, 1], [0.72, 1.18, 1.1, 0.68])
            ph = 2 * np.pi * np.cumsum(f) / SR
            s = sum(np.sin(h * ph) * g for h, g in ((1, 0.7), (2, 1.0), (3, 0.55), (4, 0.25)))
            s *= (1 + 0.25 * np.sin(2 * np.pi * 63 * x)) * np.sin(np.pi * (x / d) ** 0.7)
            put(out, s, 0.05 + k * 0.33, 1 - 0.08 * k)
        spot("gull_%d" % v, reverb(lowpass(out, 6000), 1.2, 0.35, v + 3), 0.35)


def owl():
    r = rand(141)
    out = np.zeros(int(3.6 * SR))
    for at, d, f in [(0.0, 0.42, 370), (0.95, 0.13, 350), (1.16, 0.13, 355), (1.38, 0.85, 372)]:
        x = t(d)
        ph = 2 * np.pi * np.cumsum(f * (1 + 0.05 * np.sin(np.pi * x / d) + 0.012 * np.sin(2 * np.pi * 9 * x))) / SR
        s = (np.sin(ph) + 0.15 * np.sin(2 * ph) + bandpass(noise(r, len(x)), 300, 900) * 0.05) * np.sin(np.pi * x / d) ** 0.7
        put(out, s, at)
    spot("owl", reverb(out, 2.0, 0.45, 5), 0.4)


def dog():
    for v in range(2):
        r = rand(151 + v)
        out = np.zeros(int(1.7 * SR))
        for k in range(2 + v):
            d = r.uniform(0.13, 0.18)
            s = voice(r, d, 330 - 90 * v, (620, 1250, 2600), 0.5, 0.5)
            put(out, np.tanh(s / np.max(np.abs(s)) * 2.5), 0.02 + k * r.uniform(0.3, 0.36))
        spot("dog_%d" % v, reverb(lowpass(out, 3500), 1.3, 0.45, v + 6), 0.4)


def struck(partials, decay, dur, hit, r, hit_band):
    """Angeschlagenes Material: Eigentöne plus kurzer Aufprall"""
    x = t(dur)
    out = sum(a * np.sin(2 * np.pi * f * x + r.uniform(0, 6)) * np.exp(-x * decay * (0.6 + f / partials[0][0] * 0.4)) for f, a in partials)
    return (out + bandpass(noise(r, len(x)), *hit_band) * np.exp(-x * 160) * hit) * np.minimum(1, x / 0.0008)


def tools_at_work():
    r = rand(161)
    anvil = [(1180, 1.0), (2710, 0.7), (3890, 0.55), (5230, 0.35), (7100, 0.2)]
    spot("hammer", reverb(struck(anvil, 9, 0.9, 2.0, r, (800, 6000)), 0.7, 0.2, 2), 0.4)
    stone = [(1900, 0.5), (3300, 0.6), (4700, 0.4)]
    out = struck(stone, 70, 0.5, 2.6, r, (1200, 7000))
    for _ in range(16):                                  # Splitter rieseln nach
        x = t(0.02)
        put(out[: int(0.45 * SR)], bandpass(noise(r, len(x)), 2500, 8000) * np.exp(-x * 260), r.uniform(0.04, 0.3), r.uniform(0.05, 0.3))
    spot("chisel", reverb(out, 0.6, 0.2, 2), 0.4)
    wood = [(210, 1.0), (430, 0.8), (790, 0.5), (1350, 0.25)]
    spot("axe", reverb(struck(wood, 26, 0.6, 2.2, r, (500, 3500)), 1.2, 0.3, 2), 0.5)
    x = t(0.62)                                          # ein Sägezug: hin und zurück
    stroke = np.interp(x, [0, 0.05, 0.27, 0.31, 0.36, 0.56, 0.62], [0, 1, 0.8, 0.05, 0.6, 0.45, 0])
    teeth = 0.55 + 0.45 * signal.sawtooth(2 * np.pi * np.cumsum(np.where(x < 0.31, 105, 82)) / SR)
    spot("saw", lowpass(bandpass(noise(r, len(x)), 700, 4200) * stroke * teeth, 4000), 0.35)


def pig():
    for v in range(2):
        r = rand(171 + v)
        out = np.zeros(int(1.0 * SR))
        at = 0.02
        for _ in range(2 + v):
            d = r.uniform(0.12, 0.22)
            s = voice(r, d, r.uniform(70, 95), (480, 1150, 2300), -0.2, 1.4)
            x = t(d)
            s *= 0.5 + 0.5 * signal.square(2 * np.pi * 31 * x) * 0.6
            put(out, s / np.max(np.abs(s)), at)
            at += d + r.uniform(0.05, 0.12)
        spot("pig_%d" % v, lowpass(out, 3000), 0.4)


def temple():
    """Kleine Bronzeglocke vor dem Opfer"""
    out = np.zeros(int(4.0 * SR))
    for at, g in ((0.0, 1.0), (1.1, 0.75)):
        s = bell(523, 2.8)
        put(out, s, at, g)
    spot("temple", reverb(lowpass(out, 5000), 2.2, 0.4, 4), 0.35)


def ship_bell():
    """Hafenglocke: zwei Doppelschläge"""
    out = np.zeros(int(3.2 * SR))
    for at in (0.0, 0.28, 1.05, 1.33):
        put(out[: int(3.1 * SR)], bell(880, 1.6), at, 0.8)
    spot("ship_bell", reverb(out, 1.6, 0.35, 4), 0.35)


def stage():
    """Aus dem Theater: ein paar Takte Lyra mit Rahmentrommel"""
    out = np.zeros(int(4.6 * SR))
    for k, deg in enumerate([0, 3, 7, 10, 7, 5, 3, 0]):
        put(out, pluck(293.66 * 2 ** (deg / 12), 1.2, 0.6, 180 + k), k * 0.4, 0.8)
        if k % 2 == 0:
            put(out, drum(0.5, 80, 0.4), k * 0.4, 0.5)
    spot("stage", reverb(out, 1.5, 0.35, 4), 0.4)


ALL = [wind, birds, night, sea, river, fountain, fire, street, market, harbour, arena, race,
       gulls, owl, dog, tools_at_work, pig, temple, ship_bell, stage]

if __name__ == "__main__":
    for make in ALL:
        if len(sys.argv) == 1 or make.__name__ in sys.argv[1:]:
            make()
