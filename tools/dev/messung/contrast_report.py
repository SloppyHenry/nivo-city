#!/usr/bin/env python3
# Figure legibility: the figure must be brighter than the ground behind it.
# Uses the PNG reader from lum_report.py (same folder).
#
#   python3 tools/dev/messung/contrast_report.py            # all figures_ screenshots
#   python3 tools/dev/messung/contrast_report.py shot.png   # one image
#
# Target: at least 1.6 times the surroundings.
# The camera in figure_shot.gd aims at a figure that fills about a fifth
# of the image height. The strip under the figure is the ground behind it.
import sys
from pathlib import Path

from lum_report import SHOT_DIR, percentile, read_png

# Target value as a factor.
CONTRAST_MIN = 1.6
# Side of the center field as a share of the image width.
BOX_FACTOR = 0.22
# The figure is small, hence the bright values; the ground is averaged.
FIGURE_AT = 0.95


def box_values(values: list[int], width: int, height: int, half: int) -> list[int]:
    """ Luminances in the field around the image center: the figure. """
    cx, cy = width // 2, height // 2
    x0, x1 = max(0, cx - half), min(width, cx + half)
    y0, y1 = max(0, cy - half), min(height, cy + half)
    return [values[y * width + x] for y in range(y0, y1) for x in range(x0, x1)]


def band_values(values: list[int], width: int, height: int, half: int) -> list[int]:
    """ Luminances in the strip directly under the figure: the ground behind it. """
    cx, cy = width // 2, height // 2
    y0, y1 = min(height, cy + half), min(height, cy + half * 2)
    x0, x1 = max(0, cx - half), min(width, cx + half)
    return [values[y * width + x] for y in range(y0, y1) for x in range(x0, x1)]


def mean(values: list[int]) -> float:
    """ Mean luminance of a set of pixels. """
    if not values:
        return 0.0
    return sum(values) / len(values)


def report(path: Path) -> dict[str, float]:
    """ Figure, ground and contrast of an image. """
    width, height, values = read_png(path)
    half = int(width * BOX_FACTOR / 2.0)
    figure = percentile(box_values(values, width, height, half), FIGURE_AT)
    ground = mean(band_values(values, width, height, half))
    ratio = figure / ground if ground > 0.0 else 0.0
    return {"figure": figure, "ground": ground, "ratio": ratio}


def line(path: Path) -> bool:
    """ Evaluation for an image, true = on target. """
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
