"""Separa la lámina de naturaleza (assets_originales/naturaleza.png) en texturas listas para el juego.

- 4 losetas de hierba y 4 de roca -> texturas cuadradas de 512 px que se repiten sin costuras,
  más mapas de normales (relieve) generados a partir de la imagen.
- 5 árboles, 5 arbustos y 4 hojas -> recortes con transparencia (se quita el fondo negro).

Uso (desde la carpeta del proyecto):  python3 tools/preparar_naturaleza.py
Necesita: pip install pillow numpy scipy
Si cambias la lámina por otra con la misma distribución, vuelve a ejecutarlo.
"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage as nd

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets_originales", "naturaleza.png")
OUT = os.path.join(ROOT, "textures")
VEG = os.path.join(OUT, "vegetacion")

# Losetas (x0, y0, x1, y1), con un margen para no coger las líneas blancas de separación
COLS = [(6, 377), (390, 761), (774, 1146), (1159, 1530)]
GRASS_ROW = (6, 341)
ROCK_ROW = (354, 670)
TILES = {
    # nombre del archivo: (columna, fila)
    "grass": (0, "g"),          # hierba verde densa
    "dirt": (1, "g"),           # hierba con calvas de tierra
    "grass_flowers": (2, "g"),  # pradera con flores
    "grass_dry": (3, "g"),      # hierba seca
    "rock_moss": (0, "r"),      # roca con musgo
    "rock": (1, "r"),           # roca gris clara
    "rock_warm": (2, "r"),      # roca con musgo y tonos ocres
    "rock_rust": (3, "r"),      # roca oscura con óxido
}
NORMALS = {"grass": 3.0, "rock": 6.0, "rock_moss": 6.0}

# Recortes sobre fondo negro: (zona de búsqueda, nombre por orden de izquierda a derecha / arriba a abajo)
TREES = ["tree_oak", "tree_birch", "tree_spruce", "tree_pine", "tree_shrub"]
LEAVES = ["leaf_ash", "leaf_oak", "leaf_maple", "leaf_pine"]
BUSHES = ["bush_tall", "bush_round", "bush_flowers_yellow", "bush_yellow", "bush_flowers_white"]


def seamless(img: np.ndarray, band: float = 0.22) -> np.ndarray:
    """Hace que una imagen se repita sin costura: desplaza media imagen y funde la junta con el original."""
    def one_axis(a, axis):
        n = a.shape[axis]
        rolled = np.roll(a, n // 2, axis=axis)
        d = np.abs(np.arange(n) - n / 2.0) / (n * band)
        w = np.clip(1.0 - d, 0.0, 1.0)
        w = w * w * (3.0 - 2.0 * w)
        shape = [1, 1, 1]
        shape[axis] = n
        w = w.reshape(shape)
        return rolled * (1.0 - w) + a * w
    return one_axis(one_axis(img, 1), 0)


def normal_map(rgb: np.ndarray, strength: float) -> np.ndarray:
    h = rgb.mean(2) / 255.0
    h = nd.gaussian_filter(h, 1.0, mode="wrap")
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    drow = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    n = np.dstack([-dx, drow, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return ((n * 0.5 + 0.5) * 255).astype(np.uint8)


def save(arr, path, mode="RGB"):
    Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), mode).save(path, optimize=True)
    print("  ", os.path.relpath(path, ROOT), Image.open(path).size)


def cutouts(src, box, names, target_h, order="x"):
    x0, y0, x1, y1 = box
    region = src[y0:y1, x0:x1].astype(float)
    m = region.max(2)
    mask = nd.binary_closing(m > 30, iterations=2)
    lab, _ = nd.label(mask)
    objs = [(i + 1, s) for i, s in enumerate(nd.find_objects(lab)) if (lab[s] == i + 1).sum() > 400]
    if order == "x":
        objs.sort(key=lambda o: o[1][1].start)
    else:  # filas de arriba a abajo y luego de izquierda a derecha
        objs.sort(key=lambda o: (o[1][0].start // 60, o[1][1].start))
    assert len(objs) == len(names), f"esperaba {len(names)} recortes y hay {len(objs)}"
    for (idx, s), name in zip(objs, names):
        pad = 4
        ys = slice(max(s[0].start - pad, 0), min(s[0].stop + pad, region.shape[0]))
        xs = slice(max(s[1].start - pad, 0), min(s[1].stop + pad, region.shape[1]))
        rgb = region[ys, xs]
        own = nd.binary_dilation(lab[ys, xs] == idx, iterations=3)
        alpha = np.clip((rgb.max(2) - 12.0) / 26.0, 0.0, 1.0) * own
        # Rellena el fondo transparente con el color del borde más cercano (evita halos negros al alejarse)
        solid = alpha > 0.6
        _, (iy, ix) = nd.distance_transform_edt(~solid, return_indices=True)
        rgb = rgb[iy, ix]
        # Compensa el oscurecimiento del borde (el fondo negro se mezcló con las hojas)
        img = Image.fromarray(np.dstack([rgb, alpha * 255]).astype(np.uint8), "RGBA")
        scale = target_h / img.height
        img = img.resize((max(8, round(img.width * scale)), target_h), Image.LANCZOS)
        path = os.path.join(VEG, name + ".png")
        img.save(path, optimize=True)
        print("  ", os.path.relpath(path, ROOT), img.size)


IMPORT_TEMPLATE = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://{res}"

[params]

compress/mode=2
compress/high_quality=false
compress/lossy_quality=0.7
compress/normal_map={normal}
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/size_limit=0
detect_3d/compress_to=0
"""


def write_imports():
    """Ajustes de importación para Godot: compresión de GPU para móvil (ETC2/ASTC), mipmaps y bordes limpios."""
    for folder in (OUT, VEG):
        for f in sorted(os.listdir(folder)):
            if not f.endswith(".png"):
                continue
            path = os.path.join(folder, f)
            res = os.path.relpath(path, ROOT).replace(os.sep, "/")
            normal = 1 if f.endswith("_normal.png") else 0
            with open(path + ".import", "w") as fh:
                fh.write(IMPORT_TEMPLATE.format(res=res, normal=normal))


def main():
    os.makedirs(VEG, exist_ok=True)
    src = np.asarray(Image.open(SRC).convert("RGB"))
    print("Losetas de terreno:")
    for name, (c, row) in TILES.items():
        x0, x1 = COLS[c]
        y0, y1 = GRASS_ROW if row == "g" else ROCK_ROW
        tile = src[y0:y1, x0:x1].astype(float)
        side = min(tile.shape[0], tile.shape[1])
        tile = tile[:side, :side]
        tile = seamless(tile)
        img = Image.fromarray(np.clip(tile, 0, 255).astype(np.uint8)).resize((512, 512), Image.LANCZOS)
        img.save(os.path.join(OUT, name + ".png"), optimize=True)
        print("  ", f"textures/{name}.png", img.size)
        if name in NORMALS:
            save(normal_map(np.asarray(img).astype(float), NORMALS[name]), os.path.join(OUT, name + "_normal.png"))
    print("Árboles:")
    cutouts(src, (0, 679, 1119, 1024), TREES, 512)
    print("Hojas y arbustos:")
    x0, y0, x1, y1 = 1125, 679, 1536, 1024
    cutouts(src, (x0, y0, x1, 805), LEAVES, 128)
    cutouts(src, (x0, 810, x1, y1), BUSHES, 256, order="xy")
    write_imports()
    print("Ajustes de importación escritos (.import)")


if __name__ == "__main__":
    main()
