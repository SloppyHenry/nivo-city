#!/usr/bin/env python3
"""Nahtmesser für die Schleifen der Klang-Assets (Standardbibliothek).

Misst für jede Schleifendatei den Sprung zwischen dem letzten und dem
ersten Abtastwert (der Sprung über die Schleifnaht) und den größten
Sprung im Verlauf. Ist die Naht größer als der größte innere Sprung,
hört man jeden Schleifenstart als Knackser. Der Rückgabewert ist in
beiden Fällen 0; nur die Meldung ist maßgeblich.
"""
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent / "assets" / "audio"

# Die drei Schleifen des Projekts.
FILES = [
    "sfx/engine_loop.wav",
    "sfx/ambience_city.wav",
    "music/synthwave_loop.wav",
]


def read(path: Path) -> tuple:
    """(link, dauer): linke Kanal-Werte und Dauer einer 16-Bit-WAV in s."""
    with wave.open(str(path), "rb") as w:
        ch = w.getnchannels()
        n = w.getnframes()
        rate = w.getframerate()
        vals = struct.unpack("<%dh" % (n * ch), w.readframes(n))
    # Der linke Kanal; bei mono ist die Liste selbst der Kanal.
    return vals[::ch], n / rate


def seams(link: list) -> tuple:
    """(naht, intern): Sprung über die Naht und größter Sprung im Verlauf."""
    naht = abs(link[0] - link[-1])
    intern = max(abs(link[i + 1] - link[i]) for i in range(len(link) - 1))
    return naht, intern


def main() -> None:
    """Meldet je Datei die Sprünge und am Ende ok oder FEHLER."""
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
