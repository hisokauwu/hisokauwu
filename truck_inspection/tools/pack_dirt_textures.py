"""Bare ground of the master map (2026-12-14): the owner's Poly Haven "dirt" texture (CC0).

Input (the owner's dirt_2k.blend.zip, unpacked), the folder dirt_2k.blend/textures/:
  dirt_diff_2k.jpg      colour (albedo, sRGB)
  dirt_nor_gl_2k.exr    OpenGL normal map, half-float RGB (linear, 0..1)
  dirt_rough_2k.exr     roughness, half-float grey (linear)
  dirt_disp_2k.png      height, 16-bit grey

Outputs:
  assets/textures/dirt_polyhaven/dirt_diff_height_2k.png
        RGB = the colour, unchanged (sRGB); A = the height (displacement, linear, 8 bits)
  assets/textures/dirt_polyhaven/dirt_nor_gl_2k.png
        the normal map as 8-bit RGB: EXR half floats would be imported as an uncompressed
        float texture (about 43 MB with mips) on the phone; 8 bits per channel is what every
        normal map of the game uses
  assets/textures/grass_rough_ao.png  (made by tools/pack_grass_textures.py)
        its alpha, free until now, gets the dirt's roughness (R, G, B stay the grasses' maps)
No new texture slot: the ground shader already uses 14 textures, and a phone GPU's limit per
shader is near. The height is not used to move vertices (no extra geometry): the terrain shader
uses it to blend grass and soil (the stones and clods stand out of the grass first at an edge).

  pip install OpenEXR numpy pillow
  python3 tools/pack_dirt_textures.py <dirt_2k.blend/textures>
"""
import sys
from pathlib import Path

import numpy as np
import OpenEXR
from PIL import Image

src = Path(sys.argv[1])
out = Path(__file__).resolve().parent.parent / "assets" / "textures" / "dirt_polyhaven"
out.mkdir(parents=True, exist_ok=True)


def exr(name: str, key: str) -> np.ndarray:
    with OpenEXR.File(str(src / name)) as f:
        return f.channels()[key].pixels.astype(np.float32)


def to8(a: np.ndarray) -> np.ndarray:
    return (np.clip(a, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)


nrm = exr("dirt_nor_gl_2k.exr", "RGB")
assert nrm.shape == (2048, 2048, 3)
Image.fromarray(to8(nrm), "RGB").save(out / "dirt_nor_gl_2k.png", optimize=True)

rough = exr("dirt_rough_2k.exr", "Y")
disp = np.asarray(Image.open(src / "dirt_disp_2k.png"), dtype=np.float32)
disp = (disp - disp.min()) / max(float(disp.max() - disp.min()), 1.0)
col = np.asarray(Image.open(src / "dirt_diff_2k.jpg").convert("RGB"))
assert rough.shape == disp.shape == col.shape[:2] == (2048, 2048)
Image.fromarray(np.dstack([col, to8(disp)]), "RGBA").save(out / "dirt_diff_height_2k.png", optimize=True)
gp = out.parent / "grass_rough_ao.png"
g = np.asarray(Image.open(gp).convert("RGB"))
assert g.shape[:2] == (2048, 2048)
Image.fromarray(np.dstack([g, to8(rough)]), "RGBA").save(gp, optimize=True)
print("written to", out, "roughness %.3f-%.3f" % (rough.min(), rough.max()))
