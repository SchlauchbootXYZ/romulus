"""Erzeugt alle Klänge und die Musik von Romulus synthetisch (eigene Kompositionen).

Aufruf: /opt/artenv/bin/python tools/audio/gen_audio.py
Ergebnis: assets/audio/*.ogg
"""
import os

import numpy as np
import soundfile as sf
from scipy import signal

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets/audio")
rng = np.random.default_rng(753)


def t(dur):
    return np.arange(int(dur * SR)) / SR


def env(n, a=0.005, d=0.2, s=0.0, r=0.0, total=None):
    """Einfache Hüllkurve (Attack, exponentieller Abfall)."""
    x = np.arange(n) / SR
    e = np.minimum(1.0, x / max(a, 1e-4))
    e *= np.exp(-np.maximum(0, x - a) / max(d, 1e-4)) * (1 - s) + s
    if r > 0:
        tail = int(r * SR)
        e[-tail:] *= np.linspace(1, 0, tail)
    return e


def lowpass(x, cutoff, order=2):
    b, a = signal.butter(order, cutoff / (SR / 2), "low")
    return signal.lfilter(b, a, x)


def highpass(x, cutoff, order=2):
    b, a = signal.butter(order, cutoff / (SR / 2), "high")
    return signal.lfilter(b, a, x)


def bandpass(x, lo, hi, order=2):
    b, a = signal.butter(order, [lo / (SR / 2), hi / (SR / 2)], "band")
    return signal.lfilter(b, a, x)


def norm(x, peak=0.9):
    m = np.max(np.abs(x))
    return x * (peak / m) if m > 0 else x


def reverb(x, room=1.6, mix=0.25, seed=1):
    """Faltungshall mit synthetischer Impulsantwort."""
    r = np.random.default_rng(seed)
    n = int(room * SR)
    ir = r.standard_normal(n) * np.exp(-np.arange(n) / SR * 4.5 / room)
    ir = lowpass(ir, 5000)
    ir[0] = 0
    ir = ir / np.sqrt(np.sum(ir ** 2))
    if x.ndim == 1:
        wet = signal.fftconvolve(x, ir)[: len(x)]
    else:
        ir2 = np.roll(ir, 37)
        wet = np.stack([signal.fftconvolve(x[:, 0], ir)[: len(x)], signal.fftconvolve(x[:, 1], ir2)[: len(x)]], 1)
    return x * (1 - mix) + wet * mix * 0.6


def save(name, x, peak=0.85):
    x = norm(np.asarray(x, np.float64), peak).astype(np.float32)
    channels = 1 if x.ndim == 1 else x.shape[1]
    # in Blöcken schreiben (libsndfile/Vorbis verträgt keine riesigen Einzelaufrufe)
    with sf.SoundFile(os.path.join(OUT, name + ".ogg"), "w", SR, channels, format="OGG", subtype="VORBIS") as f:
        for i in range(0, len(x), 8192):
            f.write(x[i:i + 8192])
    print(name, f"{len(x) / SR:.1f}s")


# ------------------------------------------------------------------ Instrumente
def pluck(freq, dur, bright=0.5, seed=0):
    """Karplus-Strong-Saite (Lyra/Kithara)."""
    n = int(dur * SR)
    period = int(SR / freq)
    r = np.random.default_rng(seed)
    burst = r.uniform(-1, 1, period)
    burst = lowpass(burst, 1500 + bright * 6000) if period > 8 else burst
    excite = np.zeros(n)
    excite[:period] = burst
    damp = 0.996 - (1 - bright) * 0.004
    a = np.zeros(period + 2)
    a[0] = 1.0
    a[period] = -damp * 0.5
    a[period + 1] = -damp * 0.5
    out = signal.lfilter([1.0], a, excite)
    # Körper der Lyra
    body = bandpass(out, 180, 3500)
    return (out * 0.6 + body * 0.4) * env(n, 0.002, dur * 0.6, r=0.05)


def flute(freq, dur, vib=5.0):
    x = t(dur)
    f = freq * (1 + 0.006 * np.sin(2 * np.pi * vib * x) * np.minimum(1, x / 0.4))
    ph = 2 * np.pi * np.cumsum(f) / SR
    tone = np.sin(ph) + 0.18 * np.sin(2 * ph) + 0.06 * np.sin(3 * ph)
    breath = bandpass(rng.standard_normal(len(x)), freq * 0.8, freq * 3.0) * 0.12
    e = np.minimum(1, x / 0.08) * np.minimum(1, (dur - x) / 0.15)
    return (tone + breath) * np.clip(e, 0, 1)


def drone(freqs, dur):
    x = t(dur)
    out = np.zeros(len(x))
    for k, f in enumerate(freqs):
        for det in (-0.6, 0.0, 0.7):
            ph = 2 * np.pi * (f + det) * x + k
            out += np.sin(ph) * 0.5 + 0.15 * np.sin(2 * ph) + 0.06 * np.sin(3 * ph)
    out = lowpass(out, 900)
    slow = 0.75 + 0.25 * np.sin(2 * np.pi * x / 9.0)
    return out * slow


def drum(dur=0.6, pitch=70, noise=0.25):
    x = t(dur)
    f = pitch * (1 + 1.5 * np.exp(-x * 30))
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-x * 7)
    skin = bandpass(rng.standard_normal(len(x)), 200, 2500) * np.exp(-x * 35) * noise
    return body + skin


def frame_tick(dur=0.15):
    x = t(dur)
    return bandpass(rng.standard_normal(len(x)), 1500, 6000) * np.exp(-x * 60) * 0.5


# ------------------------------------------------------------------ Musik
DORIAN = [0, 2, 3, 5, 7, 9, 10]


def note_freq(root, degree, octave=0):
    o, d = divmod(degree, 7)
    return root * 2 ** ((DORIAN[d] + 12 * (o + octave)) / 12)


def compose(seed, root, bpm, bars, melody_density, title):
    r = np.random.default_rng(seed)
    beat = 60 / bpm
    bar = beat * 4
    total = bars * bar + 3.0
    n = int(total * SR)
    L = np.zeros(n)
    R = np.zeros(n)

    def add(sig, start, pan=0.0, gain=1.0):
        i = int(start * SR)
        if i >= n:
            return
        sig = sig[: n - i] * gain
        L[i:i + len(sig)] += sig * (1 - pan) * 0.7
        R[i:i + len(sig)] += sig * (1 + pan) * 0.7

    # Bordun über die ganze Länge
    d = drone([root / 2, root * 3 / 4], total)
    fade = np.minimum(1, np.arange(n) / (SR * 4)) * np.minimum(1, (n - np.arange(n)) / (SR * 4))
    add(d * fade, 0, 0, 0.11)
    # Harmonie: Stufenfolge je zwei Takte
    prog = [0, 0, 6, 3, 0, 4, 6, 0] if seed % 2 else [0, 3, 0, 6, 0, 3, 4, 0]
    for b in range(bars):
        deg = prog[(b // 2) % len(prog)]
        # Lyra-Arpeggio
        pattern = [0, 2, 4, 7, 4, 2, 4, 2] if b % 2 == 0 else [0, 4, 2, 4, 7, 4, 2, 4]
        for k, p in enumerate(pattern):
            if b < 2 and k % 2:
                continue
            f = note_freq(root, deg + p, -1)
            add(pluck(f, 1.6, 0.45, seed * 100 + b * 8 + k), b * bar + k * beat / 2, -0.35 + 0.1 * (k % 3), 0.32)
        # Trommel ab Takt 4
        if b >= 4 and b < bars - 2:
            add(drum(), b * bar, 0.1, 0.32)
            add(drum(pitch=95), b * bar + beat * 2.5, 0.1, 0.18)
            for k in range(4):
                add(frame_tick(), b * bar + beat * (k + 0.5), 0.3, 0.12)
    # Melodie (Flöte im A-Teil, Lyra hoch im B-Teil)
    pos = 0
    b = 4
    phrase_len = 4
    while b < bars - 2:
        in_b = ((b - 4) // 8) % 2 == 1
        deg_prog = prog[(b // 2) % len(prog)]
        start = b * bar
        tcur = 0.0
        while tcur < phrase_len * bar - beat:
            choices = [-2, -1, -1, 1, 1, 2, 0, 3, -3]
            pos = int(np.clip(pos + r.choice(choices), -2, 9))
            dur = r.choice([beat, beat, beat * 2, beat / 2, beat * 1.5], p=[0.35, 0.15, 0.2, 0.2, 0.1])
            if r.random() < melody_density:
                if tcur + dur >= phrase_len * bar - beat * 1.5:
                    pos = 0 if r.random() < 0.6 else 4
                    dur = phrase_len * bar - tcur
                f = note_freq(root, deg_prog * 0 + pos, 0)
                if in_b:
                    add(pluck(f * 2, 1.8, 0.7, int(start * 100 + tcur * 10)), start + tcur, 0.3, 0.3)
                else:
                    add(flute(f * 2, dur * 0.95), start + tcur, 0.25, 0.16)
            tcur += dur
        b += phrase_len
    mix = np.stack([L, R], 1)
    mix = reverb(mix, 2.2, 0.32, seed)
    end = np.minimum(1, (n - np.arange(n)) / (SR * 3))[:, None]
    save(title, mix * end, 0.8)


# ------------------------------------------------------------------ Geräusche
def sfx_click():
    x = t(0.09)
    s = np.sin(2 * np.pi * 1100 * x) * np.exp(-x * 70) + bandpass(rng.standard_normal(len(x)), 1500, 6000) * np.exp(-x * 120) * 0.6
    save("click", s, 0.5)


def sfx_hover():
    x = t(0.05)
    save("hover", np.sin(2 * np.pi * 620 * x) * np.exp(-x * 110) * np.minimum(1, x * 900), 0.25)


def sfx_rankup():
    """Rangaufstieg: Cornu-Akkord, der sich aufbaut, mit Paukenschlag"""
    out = np.zeros(int(4.2 * SR))
    for k, (st, f) in enumerate([(0.0, 146.8), (0.28, 220.0), (0.56, 293.7), (0.84, 370.0), (1.12, 440.0)]):
        x = t(3.6 - st)
        env = np.minimum(1, x * 9) * np.exp(-x * 0.75)
        s = sum(np.sin(2 * np.pi * f * h * x + 0.02 * np.sin(2 * np.pi * 5 * x)) / h ** 1.5 for h in range(1, 7)) * env
        i = int(st * SR)
        out[i:i + len(s)] += s * 0.4
    for st in (0.0, 1.12):
        x = t(1.2)
        i = int(st * SR)
        out[i:i + len(x)] += np.sin(2 * np.pi * (62 * x + 5 * (1 - np.exp(-x * 12)))) * np.exp(-x * 4.5) * 1.3
    save("rankup", reverb(out, 1.8, 0.3), 0.7)


def knock(dur=0.25, pitch=140):
    x = t(dur)
    body = np.sin(2 * np.pi * pitch * x) * np.exp(-x * 30)
    hit = bandpass(rng.standard_normal(len(x)), 400, 3000) * np.exp(-x * 80)
    return body + hit * 0.8


def sfx_build():
    out = np.zeros(int(0.8 * SR))
    for k, (st, p) in enumerate([(0.0, 150), (0.22, 135), (0.44, 160)]):
        s = knock(0.3, p)
        i = int(st * SR)
        out[i:i + len(s)] += s * (1.0 - k * 0.15)
    save("build", reverb(out, 0.6, 0.15), 0.6)


def sfx_demolish():
    x = t(1.2)
    rumble = lowpass(rng.standard_normal(len(x)), 300) * np.exp(-x * 3) * 2.0
    out = rumble
    for k in range(14):
        st = rng.uniform(0, 0.8)
        s = knock(0.18, rng.uniform(180, 420)) * rng.uniform(0.2, 0.6)
        i = int(st * SR)
        out[i:i + len(s)] += s[: len(out) - i]
    save("demolish", reverb(out, 0.8, 0.2), 0.6)


def bell(freq, dur=2.5):
    x = t(dur)
    partials = [(0.5, 1.0, 1.2), (1.0, 0.8, 2.0), (1.19, 0.5, 2.6), (1.56, 0.4, 3.2), (2.0, 0.35, 3.5), (2.74, 0.25, 4.5), (3.76, 0.15, 6.0)]
    out = sum(a * np.sin(2 * np.pi * freq * p * x) * np.exp(-x * dcy) for p, a, dcy in partials)
    return out * np.minimum(1, x / 0.002)


def sfx_alarm():
    out = np.zeros(int(2.6 * SR))
    for k in range(3):
        s = bell(620, 2.0)
        i = int(k * 0.32 * SR)
        out[i:i + len(s)] += s[: len(out) - i]
    save("alarm", reverb(out, 1.2, 0.25), 0.55)


def brass(freq, dur):
    x = t(dur)
    saw = signal.sawtooth(2 * np.pi * freq * x * (1 + 0.003 * np.sin(2 * np.pi * 5 * x)))
    e = np.minimum(1, x / 0.04) * np.minimum(1, (dur - x) / 0.12)
    cutoff_env = 600 + 2800 * np.minimum(1, x / 0.1)
    y = lowpass(saw, 2200) * 0.7 + lowpass(saw, 900) * 0.5
    return y * np.clip(e, 0, 1) * (0.8 + 0.2 * np.minimum(1, cutoff_env / 3400))


def sfx_fanfare():
    root = 293.66
    notes = [(0.0, 1.0, 0.22), (0.22, 1.25, 0.22), (0.44, 1.5, 0.22), (0.66, 2.0, 1.0)]
    out = np.zeros(int(2.2 * SR))
    for st, ratio, dur in notes:
        s = brass(root * ratio, dur) + brass(root * ratio * 1.005, dur) * 0.6
        i = int(st * SR)
        out[i:i + len(s)] += s
    chord = sum(brass(root * r, 1.2) for r in (1.0, 1.25, 1.5)) * 0.5
    i = int(0.66 * SR)
    out[i:i + len(chord)] += chord
    save("fanfare", reverb(out, 1.5, 0.3), 0.6)


def sfx_coins():
    out = np.zeros(int(0.9 * SR))
    for k in range(7):
        st = k * 0.07 + rng.uniform(0, 0.03)
        f = rng.uniform(2600, 4200)
        x = t(0.35)
        s = (np.sin(2 * np.pi * f * x) + 0.5 * np.sin(2 * np.pi * f * 1.47 * x)) * np.exp(-x * 18) * 0.5
        i = int(st * SR)
        out[i:i + len(s)] += s[: len(out) - i]
    save("coins", reverb(out, 0.5, 0.2), 0.45)


def sfx_road():
    x = t(0.35)
    s = bandpass(rng.standard_normal(len(x)), 300, 2500) * np.exp(-x * 14)
    s += knock(0.35, 110) * 0.6
    save("road", s, 0.5)


def ambience():
    dur = 40.0
    x = t(dur)
    wind = lowpass(rng.standard_normal(len(x)), 500) * (0.6 + 0.4 * np.sin(2 * np.pi * x / 13.0))
    murmur = bandpass(rng.standard_normal(len(x)), 250, 900) * (0.5 + 0.5 * np.sin(2 * np.pi * x / 7.0 + 1)) * 0.6
    out = wind * 0.5 + murmur * 0.25
    # Vogelgezwitscher
    for k in range(26):
        st = rng.uniform(0.5, dur - 2)
        f0 = rng.uniform(2800, 4800)
        n_ch = rng.integers(2, 6)
        for c in range(n_ch):
            d = rng.uniform(0.05, 0.12)
            xx = t(d)
            f = f0 * (1 + rng.uniform(-0.3, 0.3) * xx / d)
            s = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * xx / d) ** 2 * 0.25
            i = int((st + c * rng.uniform(0.09, 0.16)) * SR)
            out[i:i + len(s)] += s[: len(out) - i]
    # nahtlose Schleife
    fade = int(2 * SR)
    out[:fade] = out[:fade] * np.linspace(0, 1, fade) + out[-fade:] * np.linspace(1, 0, fade)
    out = out[:-fade]
    st = np.stack([out, np.roll(out, 900)], 1)
    save("ambience", st, 0.4)


def rain():
    """Schauer: Rauschen, das atmet, dazu einzelne Tropfen auf Dach und Stein."""
    dur = 20.0
    x = t(dur)
    r = np.random.default_rng(41)
    out = bandpass(r.standard_normal(len(x)), 900, 7000) * (0.8 + 0.2 * np.sin(2 * np.pi * x / 6.3)) * 0.30
    out += lowpass(r.standard_normal(len(x)), 420) * 0.35
    for k in range(900):
        d = r.uniform(0.008, 0.03)
        xx = t(d)
        s = np.sin(2 * np.pi * r.uniform(700, 2600) * xx) * np.exp(-xx * 220) * r.uniform(0.05, 0.32)
        i = int(r.uniform(0, dur - 0.1) * SR)
        out[i:i + len(s)] += s
    fade = int(2 * SR)
    out[:fade] = out[:fade] * np.linspace(0, 1, fade) + out[-fade:] * np.linspace(1, 0, fade)
    out = out[:-fade]
    save("rain", np.stack([out, np.roll(out, 1300)], 1), 0.4)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    sfx_click()
    sfx_hover()
    sfx_rankup()
    sfx_build()
    sfx_demolish()
    sfx_alarm()
    sfx_fanfare()
    sfx_coins()
    sfx_road()
    ambience()
    rain()
    compose(7, 146.83, 72, 44, 0.85, "music_via_appia")      # D-Dorisch, ruhig
    compose(12, 164.81, 88, 48, 0.9, "music_forum")          # E-Dorisch, lebhafter
