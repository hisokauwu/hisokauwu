#!/usr/bin/env python3
"""Build Android-friendly derived textures from the untouched originals.

Reads only from  source_originals/textures/  (verbatim copy of S770_02_TEXTURAS.zip)
Writes only to    assets/textures/

What it does (and nothing else):
  * downsizes to the resolution actually needed on screen (see SIZES);
  * converts 16-bit normal maps to 8-bit (GPU compression is 8-bit anyway);
  * packs AO / Roughness / Metalness greyscale maps into a single ORM texture
    (R = AO, G = Roughness, B = Metallic) - the layout Godot's ORMMaterial3D reads,
    so each material needs 1 sampler instead of 3.
Colour/height values are never edited; only resampled with a Lanczos filter.

Usage (from the truck_inspection folder):
    python3 tools/prepare_textures.py
"""
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(ROOT, "source_originals", "textures", "ón")  # folder name kept as delivered
DST = os.path.join(ROOT, "assets", "textures")


def load_gray(path, size):
    im = Image.open(path)
    if im.mode in ("I;16", "I"):
        im = im.point(lambda v: v / 257).convert("L")
    return im.convert("L").resize((size, size), Image.LANCZOS)


def load_rgb(path, size):
    im = Image.open(path)
    if im.mode == "RGB" and im.getextrema()[0][1] > 255:  # defensive, PIL already reduces 16-bit RGB to 8-bit
        pass
    return im.convert("RGB").resize((size, size), Image.LANCZOS)


def white(size):
    return Image.new("L", (size, size), 255)


def black(size):
    return Image.new("L", (size, size), 0)


def orm(ao, rough, metal):
    return Image.merge("RGB", (ao, rough, metal))


def save(im, *parts):
    path = os.path.join(DST, *parts)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path, optimize=True)
    print("wrote", os.path.relpath(path, ROOT), im.size, im.mode)


def main():
    if not os.path.isdir(SRC):
        sys.exit("original textures not found: " + SRC)

    # --- Fabric049 (delivered in folder 'cuero' = leather, but it is a quilted FABRIC) -> Seat_Insert
    s = 512
    d = os.path.join(SRC, "cuero")
    save(load_rgb(os.path.join(d, "Fabric049_1K-PNG_Color.png"), s), "fabric049_quilted", "fabric049_albedo.png")
    save(load_rgb(os.path.join(d, "Fabric049_1K-PNG_NormalGL.png"), s), "fabric049_quilted", "fabric049_normal_gl.png")
    save(orm(load_gray(os.path.join(d, "Fabric049_1K-PNG_AmbientOcclusion.png"), s),
             load_gray(os.path.join(d, "Fabric049_1K-PNG_Roughness.png"), s), black(s)),
         "fabric049_quilted", "fabric049_orm.png")

    # --- Metal055A (folder 'aluminio') -> 'Alu' surfaces (tanks), triplanar because they have no UVs
    s = 512
    d = os.path.join(SRC, "aluminio")
    save(load_rgb(os.path.join(d, "Metal055A_1K-PNG_Color.png"), s), "metal055a_aluminium", "metal055a_albedo.png")
    save(orm(white(s), load_gray(os.path.join(d, "Metal055A_1K-PNG_Roughness.png"), s),
             load_gray(os.path.join(d, "Metal055A_1K-PNG_Metalness.png"), s)),
         "metal055a_aluminium", "metal055a_orm.png")
    # NormalGL is practically flat (checked: no visible relief) -> not used, saves a sampler.

    # --- Metal059A 2K (polished metal) -> 'Chrome' surfaces, triplanar (no UVs). Nearly uniform: 256 px is enough
    s = 256
    d = os.path.join(SRC, "Metal059A_2K-PNG")
    save(load_rgb(os.path.join(d, "Metal059A_2K-PNG_Color.png"), s), "metal059a_polished", "metal059a_albedo.png")
    save(orm(white(s), load_gray(os.path.join(d, "Metal059A_2K-PNG_Roughness.png"), s),
             load_gray(os.path.join(d, "Metal059A_2K-PNG_Metalness.png"), s)),
         "metal059a_polished", "metal059a_orm.png")

    # --- Rubber tyre tread block pattern (folder 'caucho') -> Tread_Drive (has UVs: u 0..8 around, v 0..1 across)
    d = os.path.join(SRC, "caucho", "rubber-tire-tread-block-pattern-black-matte", "Textures")
    pre = "T_rubber-tire-tread-block-pattern-black-matte_"
    save(load_rgb(os.path.join(d, pre + "BaseColor.png"), 64), "rubber_tread_block", "rubber_tread_albedo.png")  # flat colour
    save(load_rgb(os.path.join(d, pre + "Normal.png"), 512), "rubber_tread_block", "rubber_tread_normal.png")
    src_orm = Image.open(os.path.join(d, pre + "ORM.png")).convert("RGB").resize((512, 512), Image.LANCZOS)
    _, rough, metal = src_orm.split()  # delivered ORM has R = 255 everywhere: real AO is in the separate _AO map
    ao = load_gray(os.path.join(d, pre + "AO.png"), 512)
    save(orm(ao, rough, metal), "rubber_tread_block", "rubber_tread_orm.png")

    # --- Fingerprints007 (folder 'glaas'): smudge overlay, not a glass material. NOT exported (see docs).


if __name__ == "__main__":
    main()
