#!/usr/bin/env python3
"""Generates the two-tone siren of ambulance and police synthetically.

Call: python3 tools/gen_siren_audio.py
Writes assets/audio/sfx/siren_loop.wav. Pure standard library, deterministic and our own
work (no CREDITS entry needed).
"""
import math
import struct
import wave
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "assets" / "audio" / "sfx" / "siren_loop.wav"
RATE = 22050
# Low and high tone (Hz), each this long (s); four tones make one signal.
TONES = (440.0, 585.0, 440.0, 585.0)
LENGTH = 0.75


def main() -> None:
    samples, phase = [], 0.0
    for f in TONES:
        n = int(LENGTH * RATE)
        for i in range(n):
            phase += math.tau * f / RATE
            edge = min(1.0, i / 200.0, (n - i) / 200.0)
            horn = sum(math.sin(phase * k) / k for k in (1, 2, 3, 4, 5))
            samples.append(horn * (0.25 + 0.75 * edge))
    peak = max(abs(s) for s in samples)
    with wave.open(str(OUT), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(s / peak * 0.5 * 32000)) for s in samples))


if __name__ == "__main__":
    main()
