#!/usr/bin/env python3
"""Seam meter for the loops of the sound assets (standard library).

For every loop file, measures the jump between the last and the
first sample (the jump across the loop seam) and the largest
jump along the signal. If the seam is larger than the largest inner jump,
every loop start is heard as a click. The return value is 0 in
both cases; only the message counts.
"""
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent / "assets" / "audio"

# The project's three loops.
FILES = [
    "sfx/engine_loop.wav",
    "sfx/ambience_city.wav",
    "music/synthwave_loop.wav",
]


def read(path: Path) -> tuple:
    """(left, duration): left-channel values and duration of a 16-bit WAV in s."""
    with wave.open(str(path), "rb") as w:
        ch = w.getnchannels()
        n = w.getnframes()
        rate = w.getframerate()
        vals = struct.unpack("<%dh" % (n * ch), w.readframes(n))
    # The left channel; for mono the list itself is the channel.
    return vals[::ch], n / rate


def seams(link: list) -> tuple:
    """(seam, internal): jump across the seam and largest jump along the signal."""
    naht = abs(link[0] - link[-1])
    intern = max(abs(link[i + 1] - link[i]) for i in range(len(link) - 1))
    return naht, intern


def main() -> None:
    """Reports the jumps per file and ok or FEHLER at the end."""
    alles_ok = True
    for rel in FILES:
        link, dauer = read(ROOT / rel)
        naht, intern = seams(link)
        print("%s: naht=%d intern=%d  (Dauer %.2f s)" % (rel, naht, intern, dauer))
        if naht > intern:
            alles_ok = False
    if alles_ok:
        print("ok")
    else:
        print("FEHLER: Naht zu unstetig")


if __name__ == "__main__":
    main()
