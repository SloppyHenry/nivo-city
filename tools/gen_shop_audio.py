#!/usr/bin/env python3
"""Generates the shop sounds (door chime, till, vending machine) synthetically.

Call: python3 tools/gen_shop_audio.py
Writes WAV files to assets/audio/sfx. Pure standard library, fixed random seed, so the
result is deterministic and our own work (no CREDITS entry needed).
"""
import math
import random
import struct
import wave
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "assets" / "audio" / "sfx"
RATE = 22050


def save(name: str, samples: list) -> None:
    peak = max(1e-9, max(abs(s) for s in samples))
    with wave.open(str(OUT / name), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(s / peak * 0.7 * 32000)) for s in samples))


def bell(freq: float, start: float, length: float, total: float, decay: float) -> list:
    """A struck bell: inharmonic partials with their own decay."""
    out = [0.0] * int(total * RATE)
    partials = [(1.0, 1.0), (2.0, 0.5), (2.76, 0.3), (5.4, 0.12)]
    for i in range(int(length * RATE)):
        t = i / RATE
        v = sum(a * math.sin(math.tau * freq * r * t) * math.exp(-t * decay * r) for r, a in partials)
        j = int(start * RATE) + i
        if j < len(out):
            out[j] += v * min(1.0, t * 400.0)
    return out


def mix(*tracks: list) -> list:
    n = max(len(t) for t in tracks)
    return [sum(t[i] for t in tracks if i < len(t)) for i in range(n)]


def door_chime() -> list:
    return mix(bell(1318.5, 0.0, 0.9, 1.1, 4.0), bell(1046.5, 0.22, 0.85, 1.1, 4.0))


def till(rng: random.Random) -> list:
    total = 0.75
    click = [0.0] * int(total * RATE)
    for i in range(int(0.03 * RATE)):
        click[i] = rng.uniform(-1, 1) * math.exp(-i / RATE * 160.0) * 0.8
    drawer = [0.0] * int(total * RATE)
    for i in range(int(0.12 * RATE)):
        t = i / RATE
        j = int(0.05 * RATE) + i
        drawer[j] = rng.uniform(-1, 1) * 0.35 * math.exp(-t * 30.0) * (1 + math.sin(t * 900.0))
    coins = [0.0] * int(total * RATE)
    for k in range(5):
        start = 0.18 + k * 0.045 + rng.uniform(0, 0.02)
        coins = mix(coins, [0.25 * s for s in bell(2600 + rng.uniform(-300, 400), start, 0.3, total, 14.0)])
    ding = bell(2093.0, 0.12, 0.6, total, 5.0)
    return mix(click, drawer, coins, ding)


def vending_clunk(rng: random.Random) -> list:
    total = 0.5
    out = [0.0] * int(total * RATE)
    for i in range(int(0.25 * RATE)):
        t = i / RATE
        thud = math.sin(math.tau * (90 - 40 * t) * t) * math.exp(-t * 18.0)
        out[i] += thud
    for k in range(3):
        start = int((0.06 + k * 0.05) * RATE)
        for i in range(int(0.05 * RATE)):
            t = i / RATE
            if start + i < len(out):
                out[start + i] += rng.uniform(-1, 1) * 0.4 * math.exp(-t * 70.0)
    return out


def main() -> None:
    rng = random.Random(67)
    save("shop_bell.wav", door_chime())
    save("shop_till.wav", till(rng))
    save("vending_clunk.wav", vending_clunk(rng))


if __name__ == "__main__":
    main()
