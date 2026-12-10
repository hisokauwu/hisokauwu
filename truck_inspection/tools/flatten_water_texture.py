"""Makes the tiling copy of the owner's water texture that the rivers and lakes use far away.

The owner's texture (assets/water/ocean_wave/woter.jpg, kept as it is for the wave model under the
bridges) is a photo: dark at the top, light at the bottom, and its edges do not meet. Repeated every
few metres over a lake this showed as regular light and dark stripes. This copy:
  - takes out the slow light-to-dark gradient (each pixel divided by a heavy blur, then times the
    photo's mean colour), so only the waves' own detail is left;
  - makes the edges meet (each half crossfaded with the texture moved by half a tile);
  - is imported with mipmaps (woter_tile.png.import), so far away it blurs into its mean colour
    instead of shimmering.

Run from truck_inspection/: python3 tools/flatten_water_texture.py
"""
import numpy as np
from PIL import Image, ImageFilter

SRC = "assets/water/ocean_wave/woter.jpg"
OUT = "assets/water/ocean_wave/woter_tile.png"
SIZE = 512


def main() -> None:
    im = Image.open(SRC).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
    a = np.asarray(im).astype(np.float64) / 255.0
    mean = a.reshape(-1, 3).mean(axis=0)
    blur = np.asarray(im.filter(ImageFilter.GaussianBlur(SIZE / 8))).astype(np.float64) / 255.0
    flat = a / np.maximum(blur, 0.02) * mean
    # seamless: crossfade with the copy moved by half a tile, the weight 0 at the edges
    moved = np.roll(np.roll(flat, SIZE // 2, axis=0), SIZE // 2, axis=1)
    t = np.abs(np.linspace(-1.0, 1.0, SIZE))
    w1 = np.clip(1.0 - t, 0.0, 1.0)
    w = np.sqrt(np.outer(w1, w1))[..., None]  # 1 in the middle, 0 at the edges
    out = flat * w + moved * (1.0 - w)
    # the crossfade softens the detail where both halves meet: give back its contrast
    m = out.reshape(-1, 3).mean(axis=0)
    k = (flat.std() / max(out.std(), 1e-6))
    out = m + (out - m) * k
    Image.fromarray((np.clip(out, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)).save(OUT)
    print("mean", np.round(mean, 3), "->", np.round(out.reshape(-1, 3).mean(axis=0), 3))


if __name__ == "__main__":
    main()
