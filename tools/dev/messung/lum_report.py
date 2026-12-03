#!/usr/bin/env python3
# Helligkeits-Messer für Screenshots: Mittel, 95.-Perzentil, Glow-Anteil je Bild und je Viertel.
# PNG wird ohne externe Bibliothek gelesen (stdlib: zlib + struct).
#
#   python3 tools/dev/messung/lum_report.py                    # Referenz gegen Spielbild
#   python3 tools/dev/messung/lum_report.py a.png b.png        # zwei Bilder direkt vergleichen
#   python3 tools/dev/messung/lum_report.py --glow 200 img.png # nur ein Bild, andere Glow-Schwelle
#
# Ziel laut Phase 10: mittlere Helligkeit höchstens ±25 %, Glow-Anteil höchstens ±40 %.
import struct
import sys
import zlib
from pathlib import Path

REF_DIR = Path("docs/referenz")
SHOT_DIR = Path(".gyro_tmp/shots")
VIEWS = ("uebersicht", "strasse", "kreuzung", "skyline")

DEFAULT_GLOW = 200  # von 255: Pixel ab diesem Wert zählen als sehr hell
GLOW_TOLERANCE = 40.0  # %
MEAN_TOLERANCE = 25.0  # %

# Perzeptuelle Gewichte auf gamma-kodierten Werten: beide Bilder sind sRGB-Ausgabe,
# also ist dieselbe Rechnung für beide vergleichbar.
LUMA_W = (0.2126, 0.7151, 0.0722)

CHANNELS = {0: 1, 2: 3, 4: 2, 6: 4, 3: 1}


class PngError(Exception):
    pass


def read_png(path: Path) -> tuple[int, int, list[int]]:
    """ gibt Breite, Höhe und die Luminanz jedes Pixels (0..255) zurück. """
    data = path.read_bytes()
    if not data.startswith(b"\x89PNG\r\n\x1a\n"):
        raise PngError(f"{path}: kein PNG")
    pos = 8
    width = height = depth = ctype = None
    idat = bytearray()
    plte: bytes | None = None
    while pos < len(data):
        length = struct.unpack(">I", data[pos:pos + 4])[0]
        kind = data[pos + 4:pos + 8]
        body = data[pos + 8:pos + 8 + length]
        if kind == b"IHDR":
            width, height, depth, ctype, comp, filt, interlace = struct.unpack(">IIBBBBB", body)
            if depth != 8 or interlace != 0 or comp != 0 or filt != 0:
                raise PngError(f"{path}: nur 8-Bit-PNG ohne Interlace möglich (Typ {ctype}, Tiefe {depth})")
        elif kind == b"PLTE":
            plte = body
        elif kind == b"IDAT":
            idat += body
        elif kind == b"IEND":
            break
        pos += 12 + length
    if width is None or not idat:
        raise PngError(f"{path}: keine Bilddaten")
    raw = zlib.decompress(bytes(idat))
    bpp = CHANNELS[ctype]
    stride = width * bpp
    if ctype == 3:
        if plte is None:
            raise PngError(f"{path}: Palette fehlt")
        raw = _unfilter(raw, stride, height, bpp)
        px = _expand_palette(raw, plte, width, height)
    else:
        px = _unfilter(raw, stride, height, bpp)
    return width, height, _luminance(px, ctype, width, height)


def _unfilter(raw: bytes, stride: int, height: int, bpp: int) -> bytearray:
    """ Filtertypen 0..4 rückgängig machen (Sub, Up, Avg, Paeth). """
    out = bytearray(stride * height)
    prev = bytearray(stride)
    at = 0
    for row in range(height):
        mode = raw[at]
        at += 1
        line = bytearray(raw[at:at + stride])
        at += stride
        if mode == 1:
            for i in range(bpp, stride):
                line[i] = (line[i] + line[i - bpp]) & 0xFF
        elif mode == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 0xFF
        elif mode == 3:
            for i in range(stride):
                a = line[i - bpp] if i >= bpp else 0
                line[i] = (line[i] + (a + prev[i]) // 2) & 0xFF
        elif mode == 4:
            for i in range(stride):
                a = line[i - bpp] if i >= bpp else 0
                b = prev[i]
                c = prev[i - bpp] if i >= bpp else 0
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                pick = a if pa <= pb and pa <= pc else (b if pb <= pc else c)
                line[i] = (line[i] + pick) & 0xFF
        elif mode != 0:
            raise PngError(f"unknown filter mode {mode}")
        out[row * stride:(row + 1) * stride] = line
        prev = line
    return out


def _expand_palette(raw: bytearray, plte: bytes, width: int, height: int) -> bytearray:
    """ Indizes in RGB-Daten wandeln; alpha wird nicht gebraucht. """
    px = bytearray(width * height * 3)
    for i, idx in enumerate(raw):
        px[i * 3] = plte[idx * 3]
        px[i * 3 + 1] = plte[idx * 3 + 1]
        px[i * 3 + 2] = plte[idx * 3 + 2]
    return px


def _luminance(px: bytearray, ctype: int, width: int, height: int) -> list[int]:
    """ Eine Luminanz pro Pixel: Grau take den einen Wert, RGB die Gewichte. """
    count = width * height
    out = [0] * count
    if ctype in (0, 4):
        step = 1 if ctype == 0 else 2
        for i in range(count):
            out[i] = px[i * step]
        return out
    step = 4 if ctype == 6 else 3
    for i in range(count):
        base = i * step
        out[i] = int(px[base] * LUMA_W[0] + px[base + 1] * LUMA_W[1] + px[base + 2] * LUMA_W[2])
    return out


def percentile(values: list[int], q: float) -> int:
    """ Wert an der Stelle q der sortierten Liste. """
    if not values:
        return 0
    idx = min(len(values) - 1, max(0, int(round(q * (len(values) - 1)))))
    return sorted(values)[idx]

def stats(values: list[int], glow_at: int) -> dict[str, float]:
    """ Mittel, 95.-Perzentil und Anteil der sehr hellen Pixel. """
    if not values:
        return {"mean": 0.0, "p95": 0.0, "glow": 0.0}
    bright = sum(1 for v in values if v >= glow_at)
    return {
        "mean": sum(values) / len(values),
        "p95": float(percentile(values, 0.95)),
        "glow": 100.0 * bright / len(values),
    }


def quarters(width: int, height: int, values: list[int], glow_at: int) -> list[dict[str, float]]:
    """ die vier Viertel: oben links, oben rechts, unten links, unten rechts. """
    hw, hh = width // 2, height // 2
    boxes = [(0, 0), (hw, 0), (0, hh), (hw, hh)]
    result = []
    for x0, y0 in boxes:
        part = [values[y * width + x] for y in range(y0, y0 + hh) for x in range(x0, x0 + hw)]
        result.append(stats(part, glow_at))
    return result


def report(path: Path, glow_at: int) -> dict[str, object]:
    width, height, values = read_png(path)
    return {
        "path": str(path),
        "size": (width, height),
        "whole": stats(values, glow_at),
        "quarters": quarters(width, height, values, glow_at),
    }


def deviation(ref: float, game: float) -> float:
    """ Abweichung des Spielbilds zur Referenz in Prozent (Referenz = 100 %). """
    if ref <= 0.0:
        return 0.0
    return 100.0 * (game - ref) / ref


def line(row: dict[str, float]) -> str:
    return f"{row['mean']:6.1f}  p95 {row['p95']:3.0f}  glow {row['glow']:5.2f} %"


def compare_view(name: str, glow_at: int) -> bool:
    ref_path = REF_DIR / f"{name}.png"
    game_path = SHOT_DIR / f"{name}.png"
    if not ref_path.exists() or not game_path.exists():
        print(f"{name}: Referenz oder Spielbild fehlt ({ref_path} / {game_path})")
        return False
    ref = report(ref_path, glow_at)
    game = report(game_path, glow_at)
    d_mean = deviation(ref["whole"]["mean"], game["whole"]["mean"])
    d_glow = deviation(ref["whole"]["glow"], game["whole"]["glow"])
    ok = abs(d_mean) <= MEAN_TOLERANCE and abs(d_glow) <= GLOW_TOLERANCE
    print(f"  {name}")
    print(f"    Referenz: {line(ref['whole'])}")
    print(f"    Spiel:    {line(game['whole'])}")
    print(f"    mittlere Helligkeit {d_mean:+.1f} %   Glow-Anteil {d_glow:+.1f} %   {'IM ZIEL' if ok else 'außerhalb'}")
    for i, label in enumerate(("oben links", "oben rechts", "unten links", "unten rechts")):
        q_ref = ref["quarters"][i]
        q_game = game["quarters"][i]
        print(f"    Viertel {label}: Ref {q_ref['mean']:6.1f} / Spiel {q_game['mean']:6.1f}"
              f"   ({deviation(q_ref['mean'], q_game['mean']):+.1f} %)")
    return ok


def main(argv: list[str]) -> int:
    glow_at = DEFAULT_GLOW
    args = []
    skip_next = False
    for a in argv:
        if skip_next:
            glow_at = int(a)
            skip_next = False
            continue
        if a == "--glow":
            skip_next = True
            continue
        args.append(a)
    if args:
        for path in args:
            print(f"  {path}")
            print(f"    {line(report(Path(path), glow_at)['whole'])}")
        return 0
    if not REF_DIR.is_dir():
        print("kein Ordner docs/referenz – Referenzbilder fehlen")
        return 1
    good = True
    for name in VIEWS:
        good = compare_view(name, glow_at) and good
    print("Zielkorridor: mittlere Helligkeit ±"
          f"{MEAN_TOLERANCE:.0f} %, Glow-Anteil ±{GLOW_TOLERANCE:.0f} % (Glow-Schwelle {glow_at}/255)")
    if good:
        print("alle vier Bilder im Zielkorridor")
        return 0
    print("kein Zielkorridor: nachjustieren mit den Werten aus docs/technik/MOCKUP_MASSE.md")
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
