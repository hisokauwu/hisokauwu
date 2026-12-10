"""Ground grass of the master map (2026-12-10): the owner's ambientCG grass textures.

Inputs (the owner's archives, unpacked into SRC):
  Grass001_2K-JPG/Grass001_2K-JPG_{Color,NormalGL,Roughness}.jpg      (ambientCG Grass001, CC0)
  wild-meadow-grass_2k_{color,normalgl,roughness,ambientocclusion}.jpg (ambientCG Grass004, CC0)

Outputs in assets/textures/:
  grass001/Grass001_2K-JPG_Color.jpg, Grass001_2K-JPG_NormalGL.jpg      copied unchanged
  wild_meadow_grass/wild-meadow-grass_2k_color.jpg, _normalgl.jpg      copied unchanged
  grass_rough_ao.png  the three grey maps packed into one linear RGB picture (not a colour map):
                        R = Grass001 roughness, G = wild meadow roughness, B = wild meadow AO
                        (A = the dirt's roughness: run tools/pack_dirt_textures.py after this)
The terrain shader reads it twice, once at each layer's own scale, so one texture slot holds
three maps (a mobile GPU's texture slots are few: the ground shader already uses 12).
Grass001 has no ambient occlusion map in the owner's archive (only Color, NormalDX, NormalGL,
Roughness); NormalDX is not used (the GL map is Godot's convention).

  python3 tools/pack_grass_textures.py <SRC>
"""
import shutil
import sys
from pathlib import Path

from PIL import Image

src = Path(sys.argv[1])
out = Path(__file__).resolve().parent.parent / "assets" / "textures"
g1 = src / "Grass001_2K-JPG"
(out / "grass001").mkdir(parents=True, exist_ok=True)
(out / "wild_meadow_grass").mkdir(parents=True, exist_ok=True)
for name in ["Grass001_2K-JPG_Color.jpg", "Grass001_2K-JPG_NormalGL.jpg"]:
    shutil.copyfile(g1 / name, out / "grass001" / name)
for name in ["wild-meadow-grass_2k_color.jpg", "wild-meadow-grass_2k_normalgl.jpg"]:
    shutil.copyfile(src / name, out / "wild_meadow_grass" / name)
r = Image.open(g1 / "Grass001_2K-JPG_Roughness.jpg").convert("L")
g = Image.open(src / "wild-meadow-grass_2k_roughness.jpg").convert("L")
b = Image.open(src / "wild-meadow-grass_2k_ambientocclusion.jpg").convert("L")
assert r.size == g.size == b.size == (2048, 2048)
Image.merge("RGB", (r, g, b)).save(out / "grass_rough_ao.png", optimize=True)
print("written to", out)
