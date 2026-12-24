#!/usr/bin/env python3
"""Bars and loudness of every radio track, measured once so that all players get the same
light show (native/rust/src/show). Writes resources/musik/takt.json: per track the start of
each bar of four beats (ms) and how strong it is (one digit per bar, 0 to 9).

  uv run --with librosa python tools/musik_takt.py <folder with the MP3s of the catalog>

Only tracks missing in the file are measured; delete an entry to measure it again.
"""

import json
import sys
from pathlib import Path

import librosa
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
CATALOG = ROOT / "resources/musik/katalog.json"
OUT = ROOT / "resources/musik/takt.json"
RATE = 22050
HOP = 256
# Beats this close (s) to an even grid are taken as the grid itself.
EVEN_S = 0.045
# Half width (beats) of the straight line that smooths an uneven tempo.
SMOOTH = 8
MEDIUM = 5


def grid(beats: np.ndarray, length: float) -> np.ndarray:
    """Beat times over the whole track: an even grid if the tempo holds, else smoothed."""
    n = np.arange(len(beats))
    step, start = np.polyfit(n, beats, 1)
    if np.median(np.abs(beats - (start + step * n))) < EVEN_S:
        first = -int(start // step)
        return start + step * np.arange(first, int((length - start) / step) + 1)
    out = []
    for i in n:
        near = slice(max(i - SMOOTH, 0), i + SMOOTH + 1)
        a, b = np.polyfit(n[near], beats[near], 1)
        out.append(a * i + b)
    out = np.maximum.accumulate(np.array(out))
    step = float(np.median(np.diff(out)))
    before = np.arange(out[0] - step, 0, -step)[::-1]
    after = np.arange(out[-1] + step, length, step)
    return np.concatenate([before, out, after])


def measure(path: Path) -> dict:
    y, _ = librosa.load(path, sr=RATE, mono=True)
    onset = librosa.onset.onset_strength(y=y, sr=RATE, hop_length=HOP)
    _, beats = librosa.beat.beat_track(
        onset_envelope=onset, sr=RATE, hop_length=HOP, start_bpm=110, units="time"
    )
    length = len(y) / RATE
    if len(beats) < 16:
        beats = np.arange(0, length, 0.6)
    beats = grid(beats, length)
    mel = librosa.feature.melspectrogram(y=y, sr=RATE, hop_length=HOP, n_mels=64, fmax=8000)
    low = np.maximum(np.diff(np.log1p(mel[:8].sum(axis=0)), prepend=0), 0)
    frame = np.clip((beats * RATE / HOP).astype(int), 0, len(low) - 1)
    hit = np.array([low[max(f - 3, 0) : f + 4].max() for f in frame])
    first = int(np.argmax([hit[k::4].mean() for k in range(4)]))
    bars = beats[first::4]
    edges = np.clip((np.append(bars, length) * RATE / HOP).astype(int), 0, mel.shape[1])
    loud = np.log1p(mel.sum(axis=0)) + 0.5 * np.log1p(mel[:8].sum(axis=0))
    power = np.array([loud[a : max(b, a + 1)].mean() if a < len(loud) else 0.0
                      for a, b in zip(edges, edges[1:])])
    lo, hi = np.percentile(power, [8, 92])
    digits = np.clip((power - lo) / max(hi - lo, 0.8) * 9, 0, 9).round().astype(int)
    # An even track counts as medium throughout, not as quiet.
    digits = np.minimum(digits + max(MEDIUM - int(np.median(digits)), 0), 9)
    return {
        "takte": [int(round(b * 1000)) for b in bars],
        "kraft": "".join(map(str, digits)),
    }


def main() -> None:
    folder = Path(sys.argv[1])
    done = json.loads(OUT.read_text()) if OUT.exists() else {}
    tracks = json.loads(CATALOG.read_text())["titel"]
    for i, t in enumerate(tracks):
        if t["id"] not in done:
            done[t["id"]] = measure(folder / t["datei"])
            b = done[t["id"]]["takte"]
            print(i, t["id"], round(240000 / np.median(np.diff(b)), 1), flush=True)
        if i % 10 == 9 or i == len(tracks) - 1:
            rows = [f"{json.dumps(k)}: {json.dumps(v, separators=(',', ':'))}"
                    for k, v in sorted(done.items())]
            OUT.write_text("{\n" + ",\n".join(rows) + "\n}\n")


main()
