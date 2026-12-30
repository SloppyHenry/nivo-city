#!/usr/bin/env python3
"""Makes a 16-bit WAV loop seamless: its last seconds fade into its first ones.

Call: python3 tools/audio_seam_fade.py <file.wav> <seconds>
The file is replaced and gets shorter by <seconds>. The fade keeps the power constant
(sine and cosine), so noise such as rain does not dip at the seam. Everything between the
two ends stays as it was, sample by sample.
"""
import math
import struct
import sys
import wave


def fade(vals: list, ch: int, n: int) -> list:
    """The frames without the last n; the first n are mixed with those cut off."""
    out = list(vals[: len(vals) - n * ch])
    tail = vals[len(vals) - n * ch :]
    for i in range(n * ch):
        a = 0.5 * math.pi * (i // ch) / n
        v = out[i] * math.sin(a) + tail[i] * math.cos(a)
        out[i] = max(-32768, min(32767, round(v)))
    return out


def main() -> None:
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    path = sys.argv[1]
    with wave.open(path, "rb") as w:
        p = w.getparams()
        raw = w.readframes(p.nframes)
    if p.sampwidth != 2:
        raise SystemExit(f"{path}: expected 16 bit")
    n = int(float(sys.argv[2]) * p.framerate)
    if n < 1 or 2 * n > p.nframes:
        raise SystemExit(f"{path}: too short for this fade")
    vals = struct.unpack("<%dh" % (p.nframes * p.nchannels), raw)
    out = fade(vals, p.nchannels, n)
    with wave.open(path, "wb") as w:
        w.setnchannels(p.nchannels)
        w.setsampwidth(2)
        w.setframerate(p.framerate)
        w.writeframes(struct.pack("<%dh" % len(out), *out))


if __name__ == "__main__":
    main()
