"""Placeholder music + sound effects synthesised from scratch (numpy only, no samples).

Music loops (seamless): assets/music/day.wav, night.wav, combat.wav
SFX: assets/sfx/*.wav
Replace the music with your own compositions any time – the game only needs files at the paths in data/music.json.

Run: python3 make_audio.py
"""
import os, wave
import numpy as np

GAME = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SR = 22050
rng = np.random.default_rng(3)

NOTE = {n: i for i, n in enumerate(["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"])}


def hz(name):
    """'D4' -> frequency."""
    n, octave = name[:-1], int(name[-1])
    return 440.0 * 2 ** ((NOTE[n] + 12 * (octave + 1) - 69) / 12)


def t_axis(sec):
    return np.arange(int(sec * SR)) / SR


def env(n, a=0.01, d=0.1, s=0.7, r=0.2):
    """ADSR envelope over n samples (r = release at the end)."""
    e = np.ones(n) * s
    A, D, R = int(a * SR), int(d * SR), int(r * SR)
    A = min(A, n); e[:A] = np.linspace(0, 1, A, endpoint=False)
    D = min(D, max(0, n - A)); e[A:A + D] = np.linspace(1, s, D, endpoint=False)
    if R > 0 and n > R:
        e[-R:] *= np.linspace(1, 0, R)
    return e


def pluck(f, sec, bright=1.0):
    t = t_axis(sec)
    w = sum(np.sin(2 * np.pi * f * k * t) * (bright ** (k - 1)) / k for k in range(1, 6))
    return w * np.exp(-t * 4.5) * 0.5


def pad(freqs, sec):
    t = t_axis(sec)
    w = sum(2 / np.pi * np.arcsin(np.sin(2 * np.pi * f * t + rng.random() * 6)) for f in freqs) / len(freqs)
    return w * env(len(t), a=sec * 0.3, d=0.1, s=1.0, r=sec * 0.3) * 0.22


def flute(f, sec):
    t = t_axis(sec)
    vib = 1 + 0.004 * np.sin(2 * np.pi * 5 * t) * np.clip(t * 2, 0, 1)
    w = np.sin(2 * np.pi * f * t * vib) + 0.15 * np.sin(4 * np.pi * f * t * vib)
    w += rng.normal(0, 0.03, len(t))          # breath
    return w * env(len(t), a=0.08, d=0.1, s=0.8, r=min(0.25, sec * 0.4)) * 0.28


def bell(f, sec):
    t = t_axis(sec)
    w = np.sin(2 * np.pi * f * t) + 0.5 * np.sin(2 * np.pi * f * 2.76 * t) * np.exp(-t * 3) + 0.25 * np.sin(2 * np.pi * f * 5.4 * t) * np.exp(-t * 6)
    return w * np.exp(-t * 1.2) * 0.3


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.zeros_like(x)
    acc = 0.0
    for i in range(len(x)):          # simple one-pole
        acc = (1 - a) * x[i] + a * acc
        y[i] = acc
    return y


def reverb(x, mix=0.3):
    out = x.copy()
    for delay, gain in [(0.031, 0.5), (0.047, 0.42), (0.071, 0.35), (0.113, 0.28), (0.173, 0.2), (0.257, 0.14)]:
        d = int(delay * SR)
        out[d:] += x[:-d] * gain * mix
    return out


def put(buf, sig, at):
    i = int(at * SR)
    j = min(len(buf), i + len(sig))
    buf[i:j] += sig[:j - i]


def loop_render(build, sec):
    """Render twice and keep the second copy, so reverb tails and decays wrap around seamlessly."""
    n = int(sec * SR)
    buf = np.zeros(n * 2 + SR * 4)
    build(buf, 0.0)
    build(buf, sec)
    buf = reverb(buf, 0.35)
    out = buf[n:2 * n].copy()
    out[: SR * 4] += buf[2 * n: 2 * n + SR * 4][: min(SR * 4, n)] * 0   # (tail past the loop end is dropped)
    return out


def save(path, x, peak=0.85):
    x = x / (np.max(np.abs(x)) + 1e-9) * peak
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())


# ------------------------------------------------------------------ music
CHORDS = [["D3", "F3", "A3"], ["A#2", "D3", "F3"], ["F2", "A2", "C3"], ["C3", "E3", "G3"]]   # Dm Bb F C


def day_music():
    beat = 0.75
    bars = 16
    # 32 melody steps of 2 beats each ("-" = hold previous note)
    melody = ["-", "-", "-", "-", "-", "-", "-", "-", "-", "-", "-", "-", "-", "-", "-", "-",
              "A4", "G4", "F4", "E4", "D4", "-", "F4", "A4", "G4", "F4", "E4", "C4", "D4", "-", "-", "-"]

    def build(buf, off):
        for bar in range(bars):
            chord = CHORDS[(bar // 2) % 4]
            t0 = off + bar * 4 * beat
            if bar % 2 == 0:
                put(buf, pad([hz(n) for n in chord], 8 * beat), t0)
                bass = chord[0][:-1] + str(int(chord[0][-1]) - 1)
                put(buf, pluck(hz(bass), 2.0, 0.5) * 0.9, t0)
            for k, idx in enumerate([0, 1, 2, 1, 0, 2, 1, 2]):
                n = chord[idx]
                put(buf, pluck(hz(n[:-1] + str(int(n[-1]) + 1)), 1.2, 0.6) * 0.45, t0 + k * beat / 2)
        for k, n in enumerate(melody):
            if n == "-":
                continue
            hold = 1
            while k + hold < len(melody) and melody[k + hold] == "-":
                hold += 1
            # a plucked lute line, not a sine "flute": the whistling vibrato sounded like howling
            put(buf, pluck(hz(n), min(beat * 2 * hold, 2.5), 0.75) * 0.75, off + k * beat * 2)
    return loop_render(build, bars * 4 * beat)


def night_music():
    sec = 48.0
    notes = ["D4", "F4", "G4", "A4", "C5", "D5"]

    def build(buf, off):
        t = t_axis(sec)
        # a low, steady drone (no swelling, no wind noise: both read as a howl)
        drone = (np.sin(2 * np.pi * hz("D2") * t) + 0.5 * np.sin(2 * np.pi * hz("A2") * t)) * 0.12
        put(buf, lowpass(drone, 300), off)
        at = 1.0
        r = np.random.default_rng(11)
        while at < sec - 2:
            put(buf, bell(hz(r.choice(notes)), 3.5), off + at)
            at += r.uniform(2.0, 4.5)
    return loop_render(build, sec)


def combat_music():
    beat = 0.5          # 120 bpm
    bars = 8
    sec = bars * 4 * beat

    def kick():
        t = t_axis(0.35)
        f = 120 * np.exp(-t * 18) + 40
        return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 9) * 0.9

    def snare():
        t = t_axis(0.25)
        return (rng.normal(0, 1, len(t)) * 0.6 + np.sin(2 * np.pi * 190 * t) * 0.4) * np.exp(-t * 16) * 0.6

    def build(buf, off):
        ost = ["D2", "D2", "F2", "D2", "D2", "G2", "F2", "E2"]
        for bar in range(bars):
            t0 = off + bar * 4 * beat
            for k in range(8):
                n = ost[k]
                if bar % 4 == 3 and k >= 4:
                    n = ["A2", "G2", "F2", "E2"][k - 4]
                t = t_axis(beat / 2)
                saw = 2 * ((hz(n) * t) % 1) - 1
                put(buf, lowpass(saw, 700) * env(len(t), 0.005, 0.05, 0.6, 0.05) * 0.45, t0 + k * beat / 2)
            put(buf, kick(), t0)
            put(buf, kick(), t0 + 2 * beat)
            put(buf, snare(), t0 + beat)
            put(buf, snare(), t0 + 3 * beat)
            if bar % 2 == 1:
                stab = pad([hz("D4"), hz("F4"), hz("A4")], beat * 2) * 1.4
                put(buf, stab, t0 + 2 * beat)
    return loop_render(build, sec)


# ------------------------------------------------------------------ sfx
def sfx():
    out = {}
    t = t_axis(0.18)
    out["swing"] = lowpass(rng.normal(0, 1, len(t)), 2500) * np.sin(np.pi * t / t[-1]) ** 2 * 0.8
    t = t_axis(0.22)
    out["hit"] = (np.sin(2 * np.pi * (90 * np.exp(-t * 10) + 50) * t) * 0.8 + rng.normal(0, 1, len(t)) * np.exp(-t * 30) * 0.5) * np.exp(-t * 12)
    t = t_axis(0.15)
    out["bone_hit"] = sum(np.sin(2 * np.pi * f * t) for f in (900, 1460, 2300)) * np.exp(-t * 35) * 0.5 + rng.normal(0, 1, len(t)) * np.exp(-t * 60) * 0.4
    death = np.zeros(int(0.9 * SR))
    for k in range(9):
        tt = t_axis(0.12)
        put(death, sum(np.sin(2 * np.pi * f * tt) for f in rng.uniform(600, 2400, 3)) * np.exp(-tt * 40) * 0.4, k * 0.08 + rng.uniform(0, 0.03))
    out["bone_death"] = death
    t = t_axis(0.16)
    out["pickup"] = np.sin(2 * np.pi * (600 + 900 * t / t[-1]) * t) * env(len(t), 0.005, 0.05, 0.6, 0.06) * 0.6
    t = t_axis(0.3)
    coin = np.zeros(len(t))
    put(coin, np.sin(2 * np.pi * 1320 * t_axis(0.12)) * np.exp(-t_axis(0.12) * 20), 0)
    put(coin, np.sin(2 * np.pi * 1760 * t_axis(0.2)) * np.exp(-t_axis(0.2) * 14), 0.06)
    out["coin"] = coin * 0.6
    t = t_axis(0.05)
    out["ui_move"] = np.sin(2 * np.pi * 880 * t) * np.exp(-t * 60) * 0.35
    t = t_axis(0.18)
    out["ui_open"] = lowpass(rng.normal(0, 1, len(t)), 1800) * np.exp(-t * 18) * 0.5
    out["ui_close"] = out["ui_open"][::-1] * np.linspace(0.3, 1, len(t))
    lv = np.zeros(int(0.9 * SR))
    for k, n in enumerate(["D5", "F5", "A5", "D6"]):
        put(lv, pluck(hz(n), 0.6, 0.7), k * 0.11)
    out["level_up"] = lv
    q = np.zeros(int(0.8 * SR))
    for k, n in enumerate(["A4", "D5"]):
        put(q, bell(hz(n), 0.7), k * 0.15)
    out["quest"] = q
    t = t_axis(0.3)
    out["block"] = sum(np.sin(2 * np.pi * f * t) for f in (520, 1310, 2870)) * np.exp(-t * 16) * 0.5
    t = t_axis(0.22)
    out["dodge"] = lowpass(rng.normal(0, 1, len(t)), 1200) * np.sin(np.pi * t / t[-1]) * 0.7
    t = t_axis(0.6)
    out["fire_rest"] = lowpass(rng.normal(0, 1, len(t)), 900) * np.exp(-t * 4) * 0.6
    t = t_axis(0.45)
    f = 1400 + 500 * np.sin(np.pi * t / t[-1]) - 600 * t
    out["mewa"] = np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * 0.25 * env(len(t), 0.02, 0.1, 0.6, 0.15) + \
        np.sin(4 * np.pi * np.cumsum(f) / SR) * 0.2 * env(len(t), 0.02, 0.1, 0.6, 0.15)
    t = t_axis(0.09)
    out["crab"] = (rng.normal(0, 1, len(t)) * 0.5 + np.sin(2 * np.pi * 2600 * t) * 0.4) * np.exp(-t * 70)
    return out


if __name__ == "__main__":
    save(os.path.join(GAME, "assets/music/day.wav"), day_music(), 0.7)
    save(os.path.join(GAME, "assets/music/night.wav"), night_music(), 0.6)
    save(os.path.join(GAME, "assets/music/combat.wav"), combat_music(), 0.75)
    for name, x in sfx().items():
        fade = min(len(x) // 4, int(0.012 * SR))          # avoid clicks at the start/end
        x[:32] *= np.linspace(0, 1, 32)
        x[-fade:] *= np.linspace(1, 0, fade)
        save(os.path.join(GAME, "assets/sfx", name + ".wav"), x)
    print("audio ok")
