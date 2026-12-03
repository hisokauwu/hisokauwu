"""Prepara la textura de asfalto a partir de la foto de carretera del usuario
(assets_originales/carretera.jpg: asfalto con líneas blancas en los bordes y discontinua amarilla).

- Separa el asfalto de las marcas viales: coge solo las franjas de asfalto limpio (sin pintura),
  quita las manchas grandes de luz y sombra y las une en una loseta de 1024 x 512 que se repite
  sin costuras -> textures/asphalt.png
- Calcula el relieve del asfalto (grietas y árido) -> textures/asphalt_normal.png
- Mide las marcas (ancho de las líneas y largo de las discontinuas) para dibujarlas en el juego
  con las mismas proporciones; el sombreador shaders/road.gdshader las pinta encima del asfalto.

Uso (desde la carpeta del proyecto):  python3 tools/preparar_carretera.py
Necesita: pip install pillow numpy scipy
"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage as nd

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets_originales", "carretera.jpg")
OUT = os.path.join(ROOT, "textures")

# Franjas de asfalto sin pintura (filas de la foto): entre la línea blanca de arriba y la amarilla,
# y entre la amarilla y la blanca de abajo.
BANDS = [(44, 332), (380, 656)]
TILE_W, TILE_H = 1024, 512
BLEND = 160          # ancho del fundido para que la loseta se repita sin costuras


def flatten_light(a, sigma=55.0):
    """Quita las variaciones grandes de luz (la loseta repetida no debe mostrar manchas)."""
    low = nd.gaussian_filter(a, (sigma, sigma, 0))
    mean = a.reshape(-1, 3).mean(0)
    return np.clip(a / (low + 1e-3) * mean, 0, 255)


def wrap_seamless(a, w, h, b):
    """Recorta w x h y funde cada borde con lo que hay justo después -> se repite sin costuras."""
    a = a[: h + b, : w + b]
    out = a[:h, :w].copy()
    # horizontal
    t = np.linspace(0, 1, b)[None, :, None]
    out[:, :b] = a[:h, w : w + b] * (1 - t) + a[:h, :b] * t
    full = np.concatenate([out, a[h : h + b, :w]], axis=0)
    full[h:, :b] = a[h : h + b, w : w + b] * (1 - t) + a[h : h + b, :b] * t
    # vertical
    t = np.linspace(0, 1, b)[:, None, None]
    out = full[:h].copy()
    out[:b] = full[h : h + b] * (1 - t) + full[:b] * t
    return out


def main():
    img = np.asarray(Image.open(SRC).convert("RGB")).astype(np.float64)
    H, W, _ = img.shape
    lum = img.mean(2)
    sat = img.max(2) - img.min(2)

    # --- Medidas de las marcas (para el sombreador)
    rows_l = lum.mean(1)
    white_rows = np.where(rows_l > 150)[0]
    yellow_rows = np.where(sat.mean(1) > 30)[0]
    top = white_rows[white_rows < H // 2]
    road_px = (white_rows.max() - top.min())
    m_per_px = 14.0 / road_px                   # en el juego la calzada mide 14 m
    ycols = sat[yellow_rows.min() : yellow_rows.max()].mean(0) > 40
    edges = np.flatnonzero(np.diff(ycols.astype(int)))
    dashes = [(edges[i], edges[i + 1]) for i in range(len(edges) - 1) if ycols[edges[i] + 1]]
    if len(dashes) >= 2:
        dash = np.mean([d[1] - d[0] for d in dashes]) * m_per_px
        period = np.mean(np.diff([d[0] for d in dashes])) * m_per_px
        print("Marcas: línea de borde %.2f m, discontinua %.1f m cada %.1f m, línea central %.2f m"
              % ((top.max() - top.min()) * m_per_px, dash, period, (yellow_rows.max() - yellow_rows.min()) * m_per_px))

    # --- Asfalto limpio: franjas sin pintura, luz igualada y unidas con un fundido
    strips = [flatten_light(img[a:b]) for a, b in BANDS]
    ov = 24
    t = np.linspace(0, 1, ov)[:, None, None]
    joined = np.concatenate([strips[0][:-ov], strips[0][-ov:] * (1 - t) + strips[1][:ov] * t, strips[1][ov:]], 0)
    # Si faltan filas para la loseta, repetimos la franja en espejo (no se nota en el asfalto)
    while joined.shape[0] < TILE_H + BLEND:
        joined = np.concatenate([joined, joined[::-1]], 0)
    tile = wrap_seamless(joined, TILE_W, TILE_H, BLEND)
    # Un poco más oscuro y neutro (asfalto europeo) y con algo más de contraste en el árido
    g = tile.mean(2, keepdims=True)
    tile = g + (tile - g) * 0.6
    tile = (tile - tile.mean()) * 1.15 + tile.mean() * 0.92
    tile = np.clip(tile, 0, 255).astype(np.uint8)
    Image.fromarray(tile).save(os.path.join(OUT, "asphalt.png"), optimize=True)

    # --- Relieve: altura = detalle fino de la luminancia
    h = tile.mean(2).astype(np.float64)
    h = h - nd.gaussian_filter(h, 6, mode="wrap")
    h = nd.gaussian_filter(h, 0.7, mode="wrap")
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    k = 2.5 / 255.0 * 4.0
    n = np.dstack([-dx * k, dy * k, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    nimg = ((n * 0.5 + 0.5) * 255).astype(np.uint8)
    Image.fromarray(nimg).save(os.path.join(OUT, "asphalt_normal.png"), optimize=True)
    print("Hecho: textures/asphalt.png y textures/asphalt_normal.png (%dx%d)" % (TILE_W, TILE_H))


if __name__ == "__main__":
    main()
