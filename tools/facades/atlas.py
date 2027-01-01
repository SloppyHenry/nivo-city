"""Packs the outside tiles into two texture arrays (red light, green height, blue/alpha normal).

    uv run --no-project --with numpy --with pillow python tools/facades/atlas.py <tile folder>

The folder holds `aussen_<name>_albedo.webp` and `aussen_<name>_normal.png`. The height comes from
the normal picture (tiles repeat, so by Fourier); joints are darkened and edges lightened with it.
"""

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path("assets/textures/facades")
MEAN = 0.604  # linear mean of every tile, see `tile_mean` in the shader
# name: (share of darkness in the joints, depth of the joints in metres)
SMALL = {
    "ziegel": (0.62, 0.03),
    "klinker": (0.6, 0.03),
    "putz_glatt": (0.05, 0.0),
    "rauputz": (0.25, 0.0),
    "sandsteinquader": (0.6, 0.04),
    "tuffstein": (0.55, 0.04),
    "bruchstein": (0.6, 0.035),
    "basalt": (0.6, 0.04),
    "sichtbeton": (0.35, 0.0),
    "betonplatten": (0.5, 0.02),
    "metallpaneel": (0.5, 0.02),
    "trapezblech": (0.5, 0.04),
    "wellblech_rost": (0.5, 0.04),
    "holzverschalung": (0.6, 0.025),
    "holzschindeln": (0.6, 0.03),
    "granitsockel": (0.5, 0.03),
    "natursteinsockel": (0.6, 0.04),
    "hofpflaster": (0.55, 0.02),
    "gehwegplatten": (0.5, 0.015),
    "biberschwanz": (0.6, 0.04),
    "dachpfannen": (0.65, 0.05),
    "schiefer": (0.6, 0.025),
    "stehfalz": (0.5, 0.04),
    "kupfer": (0.45, 0.02),
    "kies": (0.4, 0.0),
    "bitumen": (0.3, 0.0),
}
# Edge of a picture on the wall in metres: `SMALL` 2, `BIG` 8, rubble smaller, or its stones look like boulders.
SIZES = {"bruchstein": 1.2}
BIG = {"ziegel_alt": (0.6, 0.03), "putz_alt": (0.3, 0.0)}


def linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def blur(h, r):
    n = h.shape[0]
    k = np.fft.fftfreq(n) * n
    g = np.exp(-2 * (np.pi * r / n) ** 2 * (k[:, None] ** 2 + k[None, :] ** 2))
    return np.real(np.fft.ifft2(np.fft.fft2(h) * g))


def picture(src: Path, name: str, size: int, cavity: float, soft: float) -> Image.Image:
    img = Image.open(src / f"aussen_{name}_normal.png").convert("RGB")
    n = np.asarray(img.resize((size, size), Image.LANCZOS), float) / 255 * 2 - 1
    n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-6)
    nz = np.clip(n[..., 2], 0.2, 1)
    p, q = -n[..., 0] / nz, n[..., 1] / nz
    k = 2j * np.pi * np.fft.fftfreq(size)
    kx, ky = k[None, :], k[:, None]
    den = np.abs(kx) ** 2 + np.abs(ky) ** 2
    den[0, 0] = 1
    h = np.real(np.fft.ifft2((np.conj(kx) * np.fft.fft2(p) + np.conj(ky) * np.fft.fft2(q)) / den))
    low, high = np.percentile(h, [1, 97])
    h = np.clip((h - low) / max(high - low, 1e-6), 0, 1)
    img = Image.open(src / f"aussen_{name}_albedo.webp").convert("L")
    c = linear(np.asarray(img.resize((size, size), Image.LANCZOS), float) / 255)
    wide = blur(h, soft)
    edge, hollow = np.clip(h - wide, 0, 1), np.clip(wide - h, 0, 1)
    c *= 1 - cavity * (1 - h) ** 1.5 + 0.35 * cavity * edge - 0.5 * cavity * hollow
    c *= MEAN / c.mean()
    out = np.dstack([srgb(c), h, n[..., 0] / 2 + 0.5, n[..., 1] / 2 + 0.5])
    return Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype("uint8"), "RGBA")


def pack(src: Path, tiles: dict, size: int, columns: int, soft: float, file: str) -> None:
    rows = -(-len(tiles) // columns)
    sheet = Image.new("RGBA", (columns * size, rows * size), (200, 255, 128, 128))
    for i, (name, (cavity, _)) in enumerate(tiles.items()):
        spot = (i % columns * size, i // columns * size)
        sheet.paste(picture(src, name, size, cavity, soft), spot)
    sheet.save(OUT / file, optimize=True)
    print(file, sheet.size, f"{(OUT / file).stat().st_size / 1e6:.1f} MB")


def main() -> None:
    src = Path(sys.argv[1])
    pack(src, SMALL, 512, 2, 7.0, "tiles_2m.png")
    pack(src, BIG, 1024, 2, 3.5, "tiles_8m.png")
    layers = [
        {"name": n, "depth": d, "size": SIZES.get(n, 2.0 if n in SMALL else 8.0)}
        for n, (_, d) in {**SMALL, **BIG}.items()
    ]
    text = json.dumps({"small": len(SMALL), "layers": layers}, indent=1)
    (OUT / "layers.json").write_text(text + "\n")


if __name__ == "__main__":
    main()
