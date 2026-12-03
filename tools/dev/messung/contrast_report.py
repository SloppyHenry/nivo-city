#!/usr/bin/env python3
# Figuren-Lesbarkeit: die Figur muss heller sein als der Boden hinter ihr.
# Nutzt den PNG-Leser aus lum_report.py (gleicher Ordner).
#
#   python3 tools/dev/messung/contrast_report.py            # alle figures_-Screenshots
#   python3 tools/dev/messung/contrast_report.py shot.png   # ein Bild
#
# Ziel laut Phase 10.C: mindestens das 1,6-fache der Umgebung.
# Die Kamera in figure_shot.gd zielt auf eine Figur, die füllt etwa ein Fünftel
# der Bildhöhe. Der Streifen unter der Figur ist der Boden hinter ihr.
import sys
from pathlib import Path

from lum_report import SHOT_DIR, percentile, read_png

# Zielwert als Faktor.
CONTRAST_MIN = 1.6
# Seite des Mittelfelds als Anteil der Bildbreite.
BOX_FACTOR = 0.22
# Die Figur ist klein, deshalb die hellen Werte; der Boden wird gemittelt.
FIGURE_AT = 0.95


def box_values(values: list[int], width: int, height: int, half: int) -> list[int]:
    """ Luminanzen im Feld um die Bildmitte: die Figur. """
    cx, cy = width // 2, height // 2
    x0, x1 = max(0, cx - half), min(width, cx + half)
    y0, y1 = max(0, cy - half), min(height, cy + half)
    return [values[y * width + x] for y in range(y0, y1) for x in range(x0, x1)]


def band_values(values: list[int], width: int, height: int, half: int) -> list[int]:
    """ Luminanzen im Streifen direkt unter der Figur: der Boden dahinter. """
    cx, cy = width // 2, height // 2
    y0, y1 = min(height, cy + half), min(height, cy + half * 2)
    x0, x1 = max(0, cx - half), min(width, cx + half)
    return [values[y * width + x] for y in range(y0, y1) for x in range(x0, x1)]


def mean(values: list[int]) -> float:
    """ Mittelwert der Luminanz einer Pixelmenge. """
    if not values:
        return 0.0
    return sum(values) / len(values)


def report(path: Path) -> dict[str, float]:
    """ Figur, Boden und Kontrast eines Bildes. """
    width, height, values = read_png(path)
    half = int(width * BOX_FACTOR / 2.0)
    figure = percentile(box_values(values, width, height, half), FIGURE_AT)
    ground = mean(band_values(values, width, height, half))
    ratio = figure / ground if ground > 0.0 else 0.0
    return {"figure": figure, "ground": ground, "ratio": ratio}


def line(path: Path) -> bool:
    """ Auswertung für ein Bild, true = im Ziel. """
    data = report(path)
    ok = data["ratio"] >= CONTRAST_MIN
    print(f"  {path.name}: Figur {data['figure']:5.0f} / Boden {data['ground']:5.0f}"
          f"  Kontrast {data['ratio']:5.2f}x  {'IM ZIEL' if ok else 'zu dunkel'}")
    return ok


def main(argv: list[str]) -> int:
    shots = [Path(a) for a in argv]
    if not shots:
        shots = sorted(list(SHOT_DIR.glob("figures_*.png")) + list(SHOT_DIR.glob("dogs_*.png")))
        if not shots:
            print("keine figures_/dogs_-Screenshots – figure_shot.gd ausführen")
            return 1
    results = [line(path) for path in shots]
    print(f"Ziel: Kontrast mindestens {CONTRAST_MIN:.1f}x")
    print("alle Bilder im Ziel" if all(results) else "kein Ziel: Figuren aufhellen")
    return 0 if all(results) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
