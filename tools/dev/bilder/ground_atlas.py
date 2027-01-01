"""Ground patterns as two layered images: colour with the height in alpha, and relief.
Asphalt with patches has a mask of its patches and cracks in alpha instead.

    uv run --with pillow --with numpy python tools/dev/bilder/ground_atlas.py <folders with boden_*.webp/png>

Writes assets/textures/ground/ground_patterns.png and ground_normals.png, one 256 px layer below
the other (imported as 2d_array_texture, layer = kind * 2 + variant), and prints the mean colour
of every kind for `TerrainGround.MEANS`. The covers of the asphalt go the same way into
road_covers.png and road_covers_normals.png, with their outline in alpha.
"""

import pathlib
import sys

import numpy as np
from PIL import Image

# New kinds go to the end: the shaders know the layers of the others by number.
KINDS = [
    "wiese", "erde2", "kies", "sand", "fels_steil", "asphalt", "asphalt_flicken",
    "waldboden", "pfad", "uferschlamm",
]
COVERS = ["schachtdeckel", "gullydeckel", "riss", "flicken"]
# Size in blocks and mask value of the two patches in asphalt_flicken.
PATCHES = [((31, 20), 64), ((15, 27), 192)]
# Contrast of a kind against its mean colour, where the original is too busy on a large area.
CALM = {"waldboden": 0.5}
OUT = pathlib.Path("assets/textures/ground")


def quiet_line(height: np.ndarray, axis: int) -> int:
    """Row or column of blocks with the least relief: there the tile border hurts least."""
    rough = np.abs(height - np.median(height)).max(axis=axis)
    wide = np.minimum(rough, 9.0)
    for step in (-1, 1):
        wide = np.maximum(wide, np.roll(rough, step))
    return int(np.argmin(wide))


def patch_mask(colour: np.ndarray, height: np.ndarray) -> np.ndarray:
    """Patches without the speckle: 128 plain, 64 darker patch, 192 lighter patch, 0 crack.

    Every variant holds one patch of each size in PATCHES; its dark rim gives the place away.
    """
    grey = colour[::2, ::2].mean(2)
    out = np.full(grey.shape, 128, np.uint8)
    out[height[::2, ::2] < 60] = 0
    for (wide, high), value in PATCHES:
        rim = np.zeros(grey.shape)
        rim[:high, :wide] = 1.0
        rim[1 : high - 1, 1 : wide - 1] = 0.0
        # Mean of the rim for every place of the patch (circular correlation).
        found = np.fft.ifft2(np.fft.fft2(grey) * np.conj(np.fft.fft2(rim))).real
        y, x = np.unravel_index(np.argmin(found), found.shape)
        rows, cols = (np.arange(high) + y) % len(out), (np.arange(wide) + x) % len(out)
        out[np.ix_(rows, cols)] = value
        grey[np.ix_(rows, cols)] = grey.max()  # the next patch lies elsewhere
    return out.repeat(2, 0).repeat(2, 1)


def linear_of(colour: np.ndarray) -> np.ndarray:
    part = colour / 255.0
    return np.where(part <= 0.04045, part / 12.92, ((part + 0.055) / 1.055) ** 2.4)


def calmed(colour: np.ndarray, contrast: float) -> np.ndarray:
    """Less contrast at the same mean (in linear light)."""
    linear = linear_of(colour)
    mean = linear.reshape(-1, 3).mean(0)
    linear = mean + (linear - mean) * contrast
    part = np.where(linear <= 0.0031308, linear * 12.92, 1.055 * linear ** (1 / 2.4) - 0.055)
    return np.round(part * 255.0).clip(0, 255).astype(np.uint8)


def layer(folders: list[pathlib.Path], kind: str, variant: str) -> tuple[np.ndarray, np.ndarray]:
    name = f"boden_{kind}_{variant}"
    stem = next(f / name for f in folders if (f / f"{name}_albedo.webp").exists())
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
        height = patch_mask(colour, height)
    if kind in CALM:
        colour = calmed(colour, CALM[kind])
    return np.dstack([colour, height]), normal


def cover(folders: list[pathlib.Path], kind: str, variant: str) -> tuple[np.ndarray, np.ndarray]:
    name = f"boden_{kind}_{variant}"
    stem = next(f / name for f in folders if (f / f"{name}_albedo.webp").exists())
    colour = np.asarray(Image.open(f"{stem}_albedo.webp").convert("RGBA"))
    return colour, np.asarray(Image.open(f"{stem}_normal.png").convert("RGB"))


def main() -> None:
    folders = [pathlib.Path(a) for a in sys.argv[1:]]
    layers = [layer(folders, k, v) for k in KINDS for v in "ab"]
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.vstack([a for a, _ in layers])).save(OUT / "ground_patterns.png")
    Image.fromarray(np.vstack([n for _, n in layers])).save(OUT / "ground_normals.png")
    covers = [cover(folders, k, v) for k in COVERS for v in "ab"]
    Image.fromarray(np.vstack([c for c, _ in covers])).save(OUT / "road_covers.png")
    Image.fromarray(np.vstack([n for _, n in covers])).save(OUT / "road_covers_normals.png")
    for i, kind in enumerate(KINDS):
        linear = linear_of(np.vstack([layers[i * 2][0], layers[i * 2 + 1][0]])[..., :3])
        print(kind, np.round(linear.reshape(-1, 3).mean(0), 4).tolist())


if __name__ == "__main__":
    main()
