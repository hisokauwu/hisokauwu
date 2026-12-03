# Texturas

El juego usa automáticamente las imágenes de esta carpeta. Si falta alguna, genera la suya por ordenador.

## Naturaleza (sacadas de tu lámina `assets_originales/naturaleza.png`)

Las crea el script `tools/preparar_naturaleza.py`. Si cambias la lámina, vuelve a ejecutarlo
(o pídeselo a Claude).

| Archivo | De qué parte de la lámina sale | Dónde se usa |
|---|---|---|
| `grass.png` | Hierba 1 (verde densa) | Campos verdes |
| `dirt.png` | Hierba 2 (con calvas de tierra) | Bordes de la carretera, depósitos, cuestas suaves |
| `grass_flowers.png` | Hierba 3 (pradera con flores) | Praderas con flores |
| `grass_dry.png` | Hierba 4 (seca) | Zonas de hierba seca (las matas también amarillean) |
| `rock_moss.png` | Roca 1 (con musgo) | Laderas con musgo y rocas 3D musgosas |
| `rock.png` | Roca 2 (gris) | Laderas, montañas y rocas 3D |
| `rock_warm.png` | Roca 3 (ocre con musgo) | Rocas 3D |
| `rock_rust.png` | Roca 4 (oscura con óxido) | Rocas 3D |
| `grass_normal.png`, `rock_normal.png`, `rock_moss_normal.png` | Calculados de las fotos | Relieve |
| `vegetacion/tree_oak.png` | Árbol 1 | Árbol frondoso |
| `vegetacion/tree_birch.png` | Árbol 2 | Abedul |
| `vegetacion/tree_spruce.png` | Árbol 3 | Abeto (zonas altas y bosques de coníferas) |
| `vegetacion/tree_pine.png` | Árbol 4 | Pino |
| `vegetacion/tree_shrub.png` | Árbol 5 | Arbolillo |
| `vegetacion/bush_*.png` | Los 5 arbustos | Arbustos junto a la carretera y en los bordes del bosque |
| `vegetacion/leaf_*.png` | Las 4 hojas | Se usan para hacer los racimos de los árboles 3D |
| `vegetacion/cluster_*.png` | Hechos con tus hojas y los colores de cada árbol (`tools/preparar_arboles.py`) | Copas de los árboles 3D |
| `vegetacion/bark_*.png` | Generadas (`tools/preparar_arboles.py`) | Troncos y ramas de los árboles 3D |
| `asphalt.png`, `asphalt_normal.png` | Tu foto de carretera sin las marcas (`tools/preparar_carretera.py`) | Asfalto (las marcas se dibujan encima) |

## Otras texturas que puedes añadir

| Archivo | Dónde se usa |
|---|---|
| `gravel.png` | Arcén |
| `grass_blades.png` | Matas de hierba alta (con transparencia) |
| `concrete.png` | Suelo de los depósitos |
| `corrugated.png` | Chapa de las naves |
| `bark.png`, `leaves.png` | Solo para los árboles simples (si quitas las fotos de árboles) |
| `hay.png` | Pacas de heno |

Consejos: imágenes cuadradas que se repitan sin costuras (512, 1024 o 2048 px).
Cada `.png` lleva al lado un `.png.import` con los ajustes para móvil; no lo borres.
