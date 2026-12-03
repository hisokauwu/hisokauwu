"""Texturas para los árboles 3D (copas redondeadas hechas con racimos de hojas).

A partir de las texturas que salen de la lámina de naturaleza (tools/preparar_naturaleza.py):
- Racimos de hojas (256 x 256, con transparencia): se reparten muchas copias de las hojas del usuario
  (leaf_oak, leaf_ash, leaf_maple, leaf_pine) giradas y de distintos tamaños, y se colorean con los
  colores reales de la copa de cada foto de árbol para que el árbol 3D y su versión lejana coincidan.
    vegetacion/cluster_oak.png, cluster_birch.png, cluster_shrub.png, cluster_pine.png, cluster_spruce.png
- Cortezas que se repiten (128 x 256): vegetacion/bark_oak.png, bark_birch.png, bark_pine.png

Uso (desde la carpeta del proyecto):  python3 tools/preparar_arboles.py
Necesita: pip install pillow numpy scipy
"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage as nd

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VEG = os.path.join(ROOT, "textures", "vegetacion")
SIZE = 256

# racimo: (foto del árbol para el color, hojas que se usan, nº de hojas, tamaño de hoja en px, forma)
CLUSTERS = {
    "cluster_oak": ("tree_oak", ["leaf_oak", "leaf_ash"], 70, (34, 58), "round"),
    "cluster_birch": ("tree_birch", ["leaf_ash", "leaf_oak"], 95, (22, 38), "round"),
    "cluster_shrub": ("tree_shrub", ["leaf_maple", "leaf_oak"], 70, (32, 54), "round"),
    "cluster_pine": ("tree_pine", ["leaf_pine"], 46, (60, 96), "spray"),
    "cluster_spruce": ("tree_spruce", ["leaf_pine"], 60, (52, 84), "spray"),
}
BARKS = {
    "bark_oak": ((92, 78, 64), (52, 44, 37), "fissured"),
    "bark_pine": ((128, 82, 56), (70, 48, 36), "plates"),
    "bark_birch": ((222, 220, 212), (40, 38, 36), "birch"),
}


def load_rgba(name):
    return np.asarray(Image.open(os.path.join(VEG, name + ".png")).convert("RGBA")).astype(np.float64)


def crown_palette(tree):
    """Colores de la copa (parte superior opaca de la foto del árbol)."""
    a = load_rgba(tree)
    h = a.shape[0]
    top = a[: int(h * 0.6)]
    px = top[top[..., 3] > 200][:, :3]
    lum = px.mean(1)
    px = px[(lum > np.percentile(lum, 15)) & (lum < np.percentile(lum, 97))]
    return px


def make_cluster(name, tree, leaves, count, size_rng, shape, rng):
    pal = crown_palette(tree)
    pal_mean = pal.mean(0)
    canvas = np.zeros((SIZE, SIZE, 4))
    leaf_imgs = [Image.open(os.path.join(VEG, l + ".png")).convert("RGBA") for l in leaves]
    c = SIZE / 2
    order = []
    for i in range(count):
        if shape == "round":
            # más hojas hacia el centro, borde irregular
            ang = rng.uniform(0, 2 * np.pi)
            rad = (rng.uniform(0, 1) ** 0.6) * SIZE * 0.36
            x, y = c + np.cos(ang) * rad, c + np.sin(ang) * rad
            rot = rng.uniform(0, 360)
        else:
            # ramita de pino: agujas en abanico a lo largo de una rama horizontal
            t = rng.uniform(0.05, 1.0)
            x = SIZE * (0.12 + 0.76 * t)
            y = c + rng.normal(0, SIZE * 0.07) * (0.4 + t)
            rot = rng.uniform(-60, 60) + (90 if rng.uniform() < 0.5 else -90)
        order.append((rad if shape == "round" else -y, x, y, rot))
    order.sort(key=lambda o: -o[0])        # las de fuera primero, las del centro encima
    for _, x, y, rot in order:
        src = leaf_imgs[rng.integers(len(leaf_imgs))]
        s = rng.uniform(*size_rng)
        k = s / max(src.size)
        im = src.resize((max(2, int(src.size[0] * k)), max(2, int(src.size[1] * k))), Image.LANCZOS)
        im = im.rotate(rot, expand=True, resample=Image.BICUBIC)
        a = np.asarray(im).astype(np.float64)
        # color de una hoja de la copa real (variación natural) y un poco de luz/sombra
        target = pal[rng.integers(len(pal))] * 0.5 + pal_mean * 0.5
        leaf_mean = a[a[..., 3] > 128][:, :3].mean(0) + 1e-3
        a[..., :3] = np.clip(a[..., :3] / leaf_mean * target * rng.uniform(0.85, 1.12), 0, 255)
        h, w = a.shape[:2]
        x0, y0 = int(x - w / 2), int(y - h / 2)
        xs0, ys0 = max(0, -x0), max(0, -y0)
        xs1, ys1 = min(w, SIZE - x0), min(h, SIZE - y0)
        if xs1 <= xs0 or ys1 <= ys0:
            continue
        dst = canvas[y0 + ys0 : y0 + ys1, x0 + xs0 : x0 + xs1]
        srcp = a[ys0:ys1, xs0:xs1]
        al = srcp[..., 3:4] / 255.0
        dst[..., :3] = dst[..., :3] * (1 - al) + srcp[..., :3] * al
        dst[..., 3:4] = np.maximum(dst[..., 3:4], srcp[..., 3:4])
    # sombra interior suave: las hojas del borde quedan algo más claras
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    r = np.hypot(xx - c, yy - c) / (SIZE * 0.5)
    if shape == "round":
        canvas[..., :3] *= (0.85 + 0.25 * np.clip(r, 0, 1))[..., None]
    # rellena el color bajo las zonas transparentes (evita bordes oscuros con mipmaps)
    mask = canvas[..., 3] > 10
    if mask.any():
        idx = nd.distance_transform_edt(~mask, return_distances=False, return_indices=True)
        filled = canvas[idx[0], idx[1]]
        canvas[..., :3] = np.where(mask[..., None], canvas[..., :3], filled[..., :3])
    Image.fromarray(np.clip(canvas, 0, 255).astype(np.uint8), "RGBA").save(os.path.join(VEG, name + ".png"), optimize=True)
    print("racimo", name, "(%d hojas)" % count)


def tile_noise(shape, sigma, rng):
    n = rng.normal(0, 1, shape)
    n = nd.gaussian_filter(n, sigma, mode="wrap")
    return (n - n.min()) / (n.max() - n.min() + 1e-9)


def make_bark(name, light, dark, kind, rng):
    w, h = 128, 256
    light = np.array(light, float)
    dark = np.array(dark, float)
    if kind == "birch":
        base = tile_noise((h, w), (6, 3), rng)
        img = light[None, None] * (0.9 + 0.12 * base[..., None])
        # lenticelas horizontales y manchas oscuras
        for _ in range(70):
            y = rng.integers(h)
            x = rng.integers(w)
            L = rng.integers(6, 30)
            t = rng.integers(1, 3)
            for dx in range(L):
                img[(y + np.arange(t)) % h, (x + dx) % w] = dark * rng.uniform(0.8, 1.3)
        blot = tile_noise((h, w), (10, 6), rng) > 0.78
        img[blot] = img[blot] * 0.35 + dark * 0.65
    else:
        # surcos verticales (roble) o placas (pino)
        v = tile_noise((h, w), (18 if kind == "fissured" else 10, 2.2 if kind == "fissured" else 5), rng)
        f = tile_noise((h, w), (2, 1), rng)
        ridges = np.clip((v - 0.35) * 2.2, 0, 1) * 0.8 + f * 0.2
        if kind == "plates":
            cracks = tile_noise((h, w), (4, 9), rng)
            ridges = ridges * (0.6 + 0.4 * (cracks > 0.4))
        img = dark[None, None] + (light - dark)[None, None] * ridges[..., None]
    Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).save(os.path.join(VEG, name + ".png"), optimize=True)
    print("corteza", name)


def main():
    rng = np.random.default_rng(31)
    for name, (tree, leaves, count, sz, shape) in CLUSTERS.items():
        make_cluster(name, tree, leaves, count, sz, shape, rng)
    for name, (light, dark, kind) in BARKS.items():
        make_bark(name, light, dark, kind, rng)


if __name__ == "__main__":
    main()
