"""Builds the weather sounds (rain and wind loops, thunder) from filtered noise.

Run from the project root: python3 tools/dev/klang/wetter_klaenge.py
Writes 16-bit mono WAVs to assets/audio/sfx/. Loops cross-fade their end into the start.
"""

import math
import random
import struct
import wave

RATE = 22050
OUT = "assets/audio/sfx/"


def write(name, samples):
    peak = max(1e-9, max(abs(s) for s in samples))
    with wave.open(OUT + name, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(s / peak * 0.9 * 32767)) for s in samples))


def lowpass(samples, cutoff):
    a = math.exp(-2.0 * math.pi * cutoff / RATE)
    out, y = [], 0.0
    for s in samples:
        y = (1.0 - a) * s + a * y
        out.append(y)
    return out


def loop(samples, fade):
    """Cross-fades the last [fade] samples into the start for a seamless loop."""
    body = samples[: len(samples) - fade]
    for i in range(fade):
        t = i / fade
        body[i] = body[i] * t + samples[len(samples) - fade + i] * (1.0 - t)
    return body


def rain(rng):
    n = RATE * 6
    hiss = [rng.uniform(-1, 1) for _ in range(n)]
    soft = lowpass(hiss, 3500)
    bright = [h - l for h, l in zip(hiss, lowpass(hiss, 900))]
    out = [0.55 * s + 0.25 * b for s, b in zip(soft, bright)]
    # Single drops: short ticks on top of the hiss.
    for _ in range(900):
        at = rng.randrange(n - 200)
        amp = rng.uniform(0.2, 0.7)
        for k in range(120):
            out[at + k] += amp * math.exp(-k / 18.0) * rng.uniform(-1, 1)
    return loop(out, RATE // 2)


def wind(rng):
    n = RATE * 8
    noise = lowpass(lowpass([rng.uniform(-1, 1) for _ in range(n)], 500), 500)
    out = []
    for i, s in enumerate(noise):
        t = i / RATE
        swell = 0.55 + 0.3 * math.sin(t * 0.9) + 0.15 * math.sin(t * 2.3 + 1.0)
        out.append(s * swell)
    return loop(out, RATE)


def thunder(rng):
    n = int(RATE * 5.5)
    rumble = lowpass(lowpass([rng.uniform(-1, 1) for _ in range(n)], 160), 120)
    crack = lowpass([rng.uniform(-1, 1) for _ in range(n)], 2500)
    out = []
    for i in range(n):
        t = i / RATE
        attack = min(t / 0.08, 1.0)
        roll = 1.0 + 0.5 * math.sin(t * 5.0) * math.exp(-t * 0.6)
        body = rumble[i] * attack * math.exp(-t * 0.7) * roll
        snap = crack[i] * math.exp(-t * 9.0) * 0.35
        out.append(body * 6.0 + snap)
    return out


if __name__ == "__main__":
    rng = random.Random(7)
    write("rain_loop.wav", rain(rng))
    write("wind_loop.wav", wind(rng))
    write("thunder.wav", thunder(rng))
