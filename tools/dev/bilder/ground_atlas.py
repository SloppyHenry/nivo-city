"""Ground patterns as two layered images: colour with the height in alpha, and relief.

    uv run --with pillow --with numpy python tools/dev/bilder/ground_atlas.py <folder with boden_*.webp/png>

Writes assets/textures/ground/ground_patterns.png and ground_normals.png, one 256 px layer below
the other (imported as 2d_array_texture, layer = kind * 2 + variant), and prints the mean colour
of every kind for `TerrainGround.MEANS`.
"""

import pathlib
import sys

import numpy as np
from PIL import Image

KINDS = ["wiese", "erde", "kies", "sand", "fels_steil", "asphalt", "asphalt_flicken"]
SIZE = 256
OUT = pathlib.Path("assets/textures/ground")


def quiet_line(height: np.ndarray, axis: int) -> int:
    """Row or column of blocks with the least relief: there the tile border hurts least."""
    rough = np.abs(height - np.median(height)).max(axis=axis)
    wide = np.minimum(rough, 9.0)
    for step in (-1, 1):
        wide = np.maximum(wide, np.roll(rough, step))
    return int(np.argmin(wide))


def layer(folder: pathlib.Path, kind: str, variant: str) -> tuple[np.ndarray, np.ndarray]:
    stem = folder / f"boden_{kind}_{variant}"
    colour = np.asarray(Image.open(f"{stem}_albedo.webp").convert("RGB"))
    normal = np.asarray(Image.open(f"{stem}_normal.png").convert("RGB"))
    height = np.asarray(Image.open(f"{stem}_hoehe.png").convert("L"))
    height = height.repeat(2, 0).repeat(2, 1)
    if kind == "asphalt_flicken":
        # Single tiles lie on plain asphalt: no patch may reach across the tile border.
        smooth = height.astype(float)
        for axis in (1, 0):
            shift = -quiet_line(smooth, axis) // 2 * 2
            colour, normal, height, smooth = (
                np.roll(a, shift, 1 - axis) for a in (colour, normal, height, smooth)
            )
    return np.dstack([colour, height]), normal


def main() -> None:
    folder = pathlib.Path(sys.argv[1])
    layers = [layer(folder, k, v) for k in KINDS for v in "ab"]
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.vstack([a for a, _ in layers])).save(OUT / "ground_patterns.png")
    Image.fromarray(np.vstack([n for _, n in layers])).save(OUT / "ground_normals.png")
    for i, kind in enumerate(KINDS):
        both = np.vstack([layers[i * 2][0], layers[i * 2 + 1][0]])[..., :3] / 255.0
        linear = np.where(both <= 0.04045, both / 12.92, ((both + 0.055) / 1.055) ** 2.4)
        print(kind, np.round(linear.reshape(-1, 3).mean(0), 4).tolist())


if __name__ == "__main__":
    main()
