#!/usr/bin/env python3
"""Generates the project's own sound assets (pure Python standard library).

Call: python3 tools/gen_audio.py
Writes WAV files to assets/audio/music and assets/audio/sfx. All sounds
are synthetic and deterministic (fixed random seed), hence license-free.
"""
import math
import random
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent / "assets" / "audio"
RATE = 44100
TAU = math.tau


def save(path: Path, left: list, right: list = None) -> None:
    """Schreibt 16-Bit-WAV (mono, wenn right fehlt)."""
    path.parent.mkdir(parents=True, exist_ok=True)
    right = right if right is not None else left
    stereo = right is not left
    with wave.open(str(path), "wb") as w:
        w.setnchannels(2 if stereo else 1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        frames = bytearray()
        for i in range(len(left)):
            a = max(-1.0, min(1.0, left[i]))
            frames += struct.pack("<h", int(a * 32000))
            if stereo:
                b = max(-1.0, min(1.0, right[i]))
                frames += struct.pack("<h", int(b * 32000))
        w.writeframes(bytes(frames))


def saw(phase: float) -> float:
    return 2.0 * (phase - math.floor(phase + 0.5))


def square(phase: float, duty: float = 0.5) -> float:
    return 1.0 if (phase % 1.0) < duty else -1.0


def freq(note: int) -> float:
    """MIDI-Note in Hertz."""
    return 440.0 * 2.0 ** ((note - 69) / 12.0)


def lowpass(buf: list, k: float) -> list:
    out = []
    y = 0.0
    for x in buf:
        y += k * (x - y)
        out.append(y)
    return out


def add(dst: list, src: list, start: int, gain: float) -> None:
    """Adds a tone; if it runs past the end of the buffer, the tail is
    written back to the start. This way a tone in the loop keeps sounding
    across the seam instead of being cut off hard there."""
    for i, v in enumerate(src):
        j = start + i
        if j >= len(dst):
            j %= len(dst)
        dst[j] += v * gain


def tone(note: int, secs: float, kind: str, attack: float, decay: float) -> list:
    n = int(secs * RATE)
    f = freq(note)
    out = []
    for i in range(n):
        t = i / RATE
        env = min(1.0, t / attack) * math.exp(-t * decay)
        ph = f * t
        if kind == "saw":
            v = saw(ph)
        elif kind == "pulse":
            v = square(ph, 0.35)
        else:
            v = math.sin(TAU * ph)
        out.append(v * env)
    return out


def kick(secs: float = 0.3) -> list:
    n = int(secs * RATE)
    out = []
    ph = 0.0
    for i in range(n):
        t = i / RATE
        f = 45.0 + 110.0 * math.exp(-t * 28.0)
        ph += f / RATE
        out.append(math.sin(TAU * ph) * math.exp(-t * 11.0))
    return out


def noise_hit(secs: float, decay: float, rng: random.Random, hp: float) -> list:
    n = int(secs * RATE)
    out = []
    prev = 0.0
    for i in range(n):
        x = rng.uniform(-1.0, 1.0)
        v = x - prev * hp
        prev = x
        out.append(v * math.exp(-(i / RATE) * decay))
    return out


def music() -> None:
    """Synthwave-Schleife: a-Moll, 100 BPM, 16 Takte."""
    rng = random.Random(7)
    bpm = 100.0
    beat = 60.0 / bpm
    bar = beat * 4.0
    bars = 16
    n = int(bar * bars * RATE)
    left = [0.0] * n
    right = [0.0] * n
    # Chords per bar: Am, F, C, G (root as a MIDI note, third-fifth offsets)
    chords = [(57, (0, 3, 7)), (53, (0, 4, 7)), (60, (0, 4, 7)), (55, (0, 4, 7))]
    bass = [0.0] * n
    pad = [0.0] * n
    arp_l = [0.0] * n
    arp_r = [0.0] * n
    drums = [0.0] * n
    for b in range(bars):
        root, ints = chords[b % 4]
        t0 = int(b * bar * RATE)
        # Bass: eighth notes, root with octave jump
        for e in range(8):
            note = root - 12 + (12 if e % 4 == 3 else 0)
            add(bass, tone(note, beat * 0.45, "saw", 0.005, 6.0), t0 + int(e * beat * 0.5 * RATE), 0.55)
        # Pad: long chord tones, slightly detuned
        for k in ints:
            add(pad, tone(root + k, bar * 1.05, "saw", 0.5, 0.25), t0, 0.10)
            add(pad, tone(root + k + 12, bar * 1.05, "saw", 0.7, 0.3), t0, 0.05)
        # Arpeggio in Sechzehnteln
        seq = [ints[0], ints[1], ints[2], ints[1] + 12, ints[2], ints[1], ints[0] + 12, ints[2]]
        for s in range(16):
            note = root + 12 + seq[s % 8]
            hit = tone(note, beat * 0.5, "pulse", 0.002, 9.0)
            dst = arp_l if s % 2 == 0 else arp_r
            add(dst, hit, t0 + int(s * beat * 0.25 * RATE), 0.16)
        # Schlagzeug
        for q in range(4):
            add(drums, kick(), t0 + int(q * beat * RATE), 0.9)
            if q % 2 == 1:
                add(drums, noise_hit(0.2, 18.0, rng, 0.4), t0 + int(q * beat * RATE), 0.35)
        for e in range(8):
            add(drums, noise_hit(0.05, 70.0, rng, 0.9), t0 + int((e + 0.5) * beat * 0.5 * RATE), 0.12)
    bass = lowpass(bass, 0.12)
    pad = lowpass(pad, 0.10)
    delay = int(beat * 0.75 * RATE)
    for i in range(n):
        j = i - delay
        el = arp_l[j] * 0.45 if j >= 0 else 0.0
        er = arp_r[j] * 0.45 if j >= 0 else 0.0
        arp_l[i] += el + (arp_r[j] * 0.2 if j >= 0 else 0.0)
        arp_r[i] += er + (arp_l[j] * 0.2 if j >= 0 else 0.0)
    for i in range(n):
        base = bass[i] + pad[i] + drums[i]
        left[i] = math.tanh((base + arp_l[i]) * 0.8) * 0.6
        right[i] = math.tanh((base + arp_r[i]) * 0.8) * 0.6
    save(ROOT / "music" / "synthwave_loop.wav", left, right)


def ui_click() -> None:
    out = [math.sin(TAU * 880 * i / RATE) * math.exp(-i / RATE * 60) * 0.5 for i in range(int(0.08 * RATE))]
    save(ROOT / "sfx" / "ui_click.wav", out)


def ui_hover() -> None:
    out = [math.sin(TAU * 1320 * i / RATE) * math.exp(-i / RATE * 90) * 0.25 for i in range(int(0.05 * RATE))]
    save(ROOT / "sfx" / "ui_hover.wav", out)


def engine_loop() -> None:
    """Engine hum, one second, seamless (whole periods).

    The first period is warm-up of the filter, the second is saved.
    """
    secs = 1.0
    n = int(secs * RATE)
    base = 50.0
    out = []
    # Two identical periods: the first only as warm-up of the IIR filter.
    for i in range(2 * n):
        t = i / RATE
        v = 0.0
        for h, g in ((1, 1.0), (2, 0.6), (3, 0.45), (4, 0.3), (6, 0.2)):
            v += g * math.sin(TAU * base * h * t)
        v *= 0.8 + 0.2 * math.sin(TAU * 25 * t)
        out.append(v * 0.18)
    warm = lowpass(out, 0.35)
    save(ROOT / "sfx" / "engine_loop.wav", warm[n:2 * n])


def ambience() -> None:
    """City noise: deep, soft noise, 8 s, with a crossfade at the seam."""
    rng = random.Random(3)
    secs = 8.0
    n = int(secs * RATE)
    raw = lowpass([rng.uniform(-1, 1) for _ in range(n)], 0.04)
    raw = lowpass(raw, 0.08)
    fade = int(0.5 * RATE)
    for i in range(fade):
        k = i / fade
        raw[i] = raw[i] * k + raw[n - fade + i] * (1.0 - k)
    out = [v * 2.2 for v in raw[: n - fade]]
    save(ROOT / "sfx" / "ambience_city.wav", out)


def horn() -> None:
    secs = 0.6
    n = int(secs * RATE)
    out = []
    for i in range(n):
        t = i / RATE
        env = min(1.0, t / 0.02) * (1.0 if t < 0.5 else math.exp(-(t - 0.5) * 40))
        v = 0.5 * square(440.0 * t) + 0.5 * square(554.0 * t)
        out.append(v * env * 0.25)
    save(ROOT / "sfx" / "horn.wav", lowpass(out, 0.5))


def dog_bark() -> None:
    """Two short barks: falling pitch with a breathy edge."""
    rng = random.Random(7)
    out = [0.0] * int(0.45 * RATE)
    for start, f0 in ((0.0, 620.0), (0.22, 560.0)):
        n = int(0.14 * RATE)
        phase = 0.0
        for i in range(n):
            t = i / RATE
            phase += (f0 - 1900.0 * t) / RATE
            env = min(1.0, t / 0.008) * math.exp(-t * 22)
            v = 0.7 * saw(phase) + 0.3 * (rng.random() * 2.0 - 1.0)
            out[int(start * RATE) + i] += v * env * 0.5
    save(ROOT / "sfx" / "dog_bark.wav", lowpass(out, 0.35))


if __name__ == "__main__":
    dog_bark()
    ui_click()
    ui_hover()
    engine_loop()
    ambience()
    horn()
    music()
    print("fertig:", ROOT)
