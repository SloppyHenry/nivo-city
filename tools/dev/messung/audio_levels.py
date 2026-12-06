#!/usr/bin/env python3
# Call: python3 tools/dev/messung/audio_levels.py
# Measures peak and RMS of every sound file in dB (mean of the channels, value 0..1) and
# shows the playback levels from src/core/audio/sound_paths.gd next to them.
import math
import pathlib
import wave

FILES = {
    "music": "assets/audio/music/synthwave_loop.wav",
    "ambience": "assets/audio/sfx/ambience_city.wav",
    "engine": "assets/audio/sfx/engine_loop.wav",
    "horn": "assets/audio/sfx/horn.wav",
    "ui_click": "assets/audio/sfx/ui_click.wav",
    "ui_hover": "assets/audio/sfx/ui_hover.wav",
}
# Wiedergabe-Pegel in dB (SoundPaths.MUSIC_DB, AMBIENCE_DB, ENGINE_DB).
PLAY_DB = {"music": -6.0, "ambience": -12.0, "engine": -10.0}
# Full scale of a 16-bit sample.
FULL = 32768.0


def db(value: float) -> float:
    """Linear value in dB, with a floor against -INF."""
    return 20.0 * math.log10(max(value, 1e-9))


def linear(db_value: float) -> float:
    """dB in Linearwert, 0 dB = 1,0 (Vollwert)."""
    return 10.0 ** (db_value / 20.0)


def levels(path: pathlib.Path) -> tuple:
    """Peak, RMS and length of a 16-bit WAV file."""
    with wave.open(str(path), "rb") as w:
        if w.getsampwidth() != 2:
            raise SystemExit(f"{path}: nur 16-Bit erwartet")
        channels = w.getnchannels()
        rate = w.getframerate()
        frames = w.readframes(w.getnframes())
    step = 2 * channels
    peak = 0.0
    total = 0.0
    count = 0
    for i in range(0, len(frames) - 1, step):
        values = [int.from_bytes(frames[i + 2 * c : i + 2 * c + 2], "little")
                  for c in range(channels)]
        avg = sum(v - 65536 if v >= 32768 else v for v in values) / (FULL * channels)
        peak = max(peak, abs(avg))
        total += avg * avg
        count += 1
    rms = math.sqrt(total / max(count, 1))
    return peak, rms, count / rate


def main() -> None:
    peaks: dict = {}
    for name, rel in FILES.items():
        peak, rms, secs = levels(pathlib.Path(rel))
        peaks[name] = peak
        offset = PLAY_DB.get(name)
        hint = "" if offset is None else f"  Playback {offset:+.1f} dB"
        print(f"{name:9s} peak {db(peak):6.1f} dB   rms {db(rms):6.1f} dB   {secs:.2f}s{hint}")

    # Worst-case mix: all sources at once, each at its playback level.
    total: float = 0.0
    for name, offset in PLAY_DB.items():
        total += peaks[name] * linear(offset)
    total += peaks["horn"] * linear(0.0)
    print(f"master peak im Worst-case ( Musik + Ambience + Motor + Hupe ): {db(total):+.1f} dB")


main()
