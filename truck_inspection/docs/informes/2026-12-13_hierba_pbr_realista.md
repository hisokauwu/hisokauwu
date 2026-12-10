# Hierba realista con texturas PBR (ronda 15)

Fecha: 2026-12-10 (el archivo lleva el número 13 para que salga después de los informes anteriores).

## Resumen corto

- **Fuera la hierba vieja**: los matojos 3D (grass.glb) que salían hasta 78 m del camión, la textura vieja del suelo (Poliigon) y todos sus restos.
- **Hierba nueva**: el suelo usa ahora dos texturas PBR que mandaste:
  - **Grass001**: césped corto y denso.
  - **wild meadow grass**: pradera alta y seca.
  Se mezclan entre sí para que el campo no se vea igual por todas partes.
- **Tres niveles por distancia**: cerca, el máximo detalle; a media distancia, menos lecturas de textura; lejos, ninguna lectura de hierba, solo un color medio calculado de las propias texturas.
  - La distancia de visión no cambia.
- **Quité la textura de agua que me mandaste** (`woter.jpg`) y su copia. El agua ahora tiene un color hecho por código.
- **Probado en el Infinix GT30 Pro: NO.** Todo se probó en la máquina de pruebas (sin tarjeta gráfica). No puedo decir nada de los FPS en tu móvil.

## 1. Lo que se quitó

| Qué | Archivos |
|---|---|
| Matojos 3D de hierba "grama" | `assets/models/vegetation/grama/` entera: `grass.glb`, `grass_0.png` … `grass_15.png`, sus `.import` y `creditos.txt` |
| Mallas y tarjetas de hierba ya preparadas | `data/vegetation/grass_a…d_lod0.res`, `grass_a…d_lod1.res`, `grass_card_grass_a…d.res` (12 archivos) |
| Textura vieja de hierba del suelo | `assets/textures/grass_patchy_ground_4585/` (BaseColor y Normal de Poliigon, con sus `.import`) |
| Especies `grass_a…d` | Borradas de `data/vegetation/species.json` (quedan 8 especies: pinos, olmos, arbustos y plantas) |
| Código de los matojos | `master_vegetation.gd` (celdas de hierba, `_update_grass`), `veg_library.gd` (especies y luz de las tarjetas), `tools/build_vegetation.gd` (generación de las tarjetas) |
| Textura de agua que mandaste | `assets/water/ocean_wave/woter.jpg`, su copia repetible `woter_tile.png`, sus `.import` y `tools/flatten_water_texture.py` |

En total son unos 13,7 MB menos de archivos viejos.

**No toqué**:
- árboles, arbustos y plantas (pinos, olmos, `small_plant`, `yellow_plant`);
- rocas, nieve y tierra del suelo;
- la forma del terreno.

**Sobre el agua**: entendí que "esa textura de agua que te acabo de mandar" es `woter.jpg` (del `agua.zip`). Es la única textura de agua tuya que estaba en el juego.
- El modelo `Wave.fbx` se queda. Al importarlo, Godot avisa de que falta `woter.jpg`, pero el juego no usa la textura del modelo.
- El agua de los puentes, los ríos y los lagos lejanos ahora tiene un color hecho por código: ondas pequeñas cerca y manchas grandes lejos. Se mantienen el brillo, las olas y el color de antes.
- Si te referías a otra textura, dímelo y la quito.

**Hierba vieja que sigue en el código pero no se ve**: el mundo de pruebas antiguo (WorldRegion) tiene su propia hierba hecha por código (`vegetation_builder.gd`, `grass.gdshader`). El mapa de Suiza no la usa y no se dibuja en ningún momento. No la borré porque el sistema de pruebas protege esos archivos.

## 2. Texturas nuevas y dónde va cada mapa

| Mapa | Archivo en el juego | Uso en el shader | Tipo |
|---|---|---|---|
| Grass001 Color | `assets/textures/grass001/Grass001_2K-JPG_Color.jpg` | `grass_a_col`, albedo | color (sRGB) |
| Grass001 **NormalGL** | `assets/textures/grass001/Grass001_2K-JPG_NormalGL.jpg` | `grass_a_nrm`, normal map | normal (formato OpenGL, comprimido como normal map) |
| Grass001 Roughness | canal **R** de `assets/textures/grass_rough_ao.png` | rugosidad | lineal (no color) |
| Pradera Color | `assets/textures/wild_meadow_grass/wild-meadow-grass_2k_color.jpg` | `grass_b_col`, albedo | color (sRGB) |
| Pradera **NormalGL** | `assets/textures/wild_meadow_grass/wild-meadow-grass_2k_normalgl.jpg` | `grass_b_nrm`, normal map | normal (OpenGL) |
| Pradera Roughness | canal **G** de `grass_rough_ao.png` | rugosidad | lineal |
| Pradera AmbientOcclusion | canal **B** de `grass_rough_ao.png` | AO | lineal |

- **NormalDX no se usa.** Se usa NormalGL, como pediste.
- **Grass001 no trae mapa AO.** Tu archivo `Grass001_2K-JPG.7z` solo tiene Color, NormalDX, NormalGL y Roughness. El AO viene del mapa de la pradera, que sí lo trae.
- **¿Por qué juntar tres mapas en un PNG?** En Android cada textura ocupa un "hueco" del shader y hay pocos. Rugosidad y AO son mapas grises, así que caben juntos en los tres canales de una imagen. Se guardan como datos lineales, no como color.
  - El script `tools/pack_grass_textures.py` hace esta unión.
  - Las texturas de color y normal se copian sin tocar.
- Todas las texturas son de 2048 px, con mipmaps y compresión para móvil (ETC2 en Android).
- **Rugosidad de la pradera**: su mapa es muy brillante (media 0,26, como si estuviera mojada). La ajusté a 0,62–1,0 para que la hierba seca no brille como plástico al sol.
- **Foliage001 no se usa.** Son hojas sueltas para hacer hierba 3D, y pediste no poner hierba 3D por todo el terreno.
- **Licencias**: las dos texturas son de ambientCG, con licencia CC0 (dominio público). Están anotadas en `docs/CREDITS.md`.

## 3. Cómo se ve natural

- **Tamaño real**:
  - el césped (Grass001) se repite cada 2,2 m;
  - la pradera, cada 3,4 m, girada para que sus repeticiones no coincidan con las del césped.
- **Sin repetición visible**:
  - cerca del camión se lee cada textura dos veces, a otra escala y otro giro, y una mancha de ruido de 9 m las mezcla;
  - encima va un moteado de matas (ruido a 5 m y 2 m);
  - y una variación amplia de 500 m.
- **Variación de color**:
  - césped verde y pradera seca se mezclan por zonas grandes del terreno;
  - las zonas olivas del mapa pasan a pradera más seca;
  - el verde está bajado para no quedar chillón (antes: amarillo verdoso fuerte).
- **Relieve y luz**: la normal de la hierba da relieve con el sol y el AO de la pradera oscurece entre las matas. La sombra de nubes y de montañas de la ronda 14 sigue igual.
- **Dos arreglos que salieron al mirar las capturas**:
  1. **Franja marrón junto a las carreteras**: la tierra del arcén se extendía 8–15 m por la malla del terreno. Ahora la tierra solo aparece pegada al asfalto.
  2. **Zonas verde oliva del mapa pintadas como tierra marrón**: más de la mitad del mapa tiene ese verde apagado. Ahora se pintan como pradera seca.

## 4. Niveles por distancia (Android)

| Distancia a la cámara | Qué lee el shader por píxel de hierba |
|---|---|
| **Cerca (0–70 m)** | las dos texturas ×2 (anti-repetición) + normales + rugosidad/AO + matas: ~13 lecturas |
| **Media (70–260 m)** | las dos texturas una vez + normales + rugosidad/AO: ~9 lecturas; el relieve se suaviza con la distancia |
| **Lejos (> 260 m)** | **ninguna textura de hierba**: color medio de las dos texturas, con la variación amplia y las manchas de color del mapa (no un verde plano) |
| **Horizonte (hasta 10 km)** | igual que lejos; el shader del horizonte ni siquiera tiene estas texturas |

- Entre niveles hay fundido suave; no se ve un corte.
- **Ya no hay hierba en 3D en ninguna parte.** Antes había miles de tarjetas hasta 78 m del camión.
- La distancia de visión no cambió.

## 5. Capturas antes / después

Todas son del mismo sitio, hora y cámara, a 1280×720 en la máquina de pruebas.

1. `capturas_2026-12-13/01_hierba_junto_carretera.jpg`: hierba al lado de la carretera, vista desde la cabina.
2. `capturas_2026-12-13/02_suelo_primer_plano.jpg`: suelo de cerca, a la altura de una persona. Antes: tierra marrón con matojos sueltos. Después: hierba continua con hojas visibles.
3. `capturas_2026-12-13/03_prados_media_distancia.jpg`: prados a media distancia (dos sitios).
4. `capturas_2026-12-13/04_transiciones_desde_arriba.jpg`: transición cerca → media → lejos, vista desde arriba.
5. `capturas_2026-12-13/05_colinas_lejanas.jpg`: colinas lejanas, desde la carretera y desde arriba.
6. `capturas_2026-12-13/06_montanas_y_agua.jpg`: montañas, lago y horizonte, con el agua ya sin la textura `woter`.

![](capturas_2026-12-13/01_hierba_junto_carretera.jpg)
![](capturas_2026-12-13/02_suelo_primer_plano.jpg)
![](capturas_2026-12-13/03_prados_media_distancia.jpg)
![](capturas_2026-12-13/04_transiciones_desde_arriba.jpg)
![](capturas_2026-12-13/05_colinas_lejanas.jpg)
![](capturas_2026-12-13/06_montanas_y_agua.jpg)

**Algo honesto sobre las capturas**: a 1280×720 y con la cámara rasante, la hierba lejana se ve bastante lisa. La tarjeta de vídeo promedia la textura (mipmaps), y es normal. En el primer plano (captura 2) se ven las hojas. En tu móvil la resolución es mayor, así que debería verse algo más de detalle, pero eso no lo he podido comprobar.

## 6. Rendimiento (medido en la máquina de pruebas, no en el móvil)

Medido en dos sitios, con 30 fotogramas cada uno, antes y después:

| Sitio | Triángulos (cámara) | Llamadas de dibujo | Sombras (triángulos) | CPU del render |
|---|---|---|---|---|
| Prado junto a la carretera, antes | 879.552 | 251 | 169.522 | 2,72 ms |
| Prado junto a la carretera, después | 766.782 (**−13 %**) | 247 | 169.522 | 3,01 ms |
| Prado medio, antes | 858.866 | 298 | 194.706 | 2,87 ms |
| Prado medio, después | 788.882 (**−8 %**) | 294 | 194.706 | 3,32 ms |

- **Menos geometría**: sin los matojos 3D hay 70.000–113.000 triángulos menos y 4 dibujos menos.
- **Más trabajo por píxel de hierba cerca**: antes, 4 lecturas de textura; ahora, ~13 de cerca y ~9 a media distancia. Lejos, 0.
  - En la máquina de pruebas el render se hace en la CPU, así que ese trabajo sale como CPU: +0,3 a +0,45 ms.
  - En un móvil lo hace la GPU, y no sé si el balance (menos triángulos, más lecturas) será mejor o peor.
- **No afirmo que vaya más rápido ni igual en el Infinix GT30 Pro: no está probado.**
  - Si notas que va más lento en el móvil, dímelo. Puedo bajar el nivel "cerca" a una sola lectura por textura, o acortar los 70 m.
- **Tamaño**:
  - texturas nuevas: unos 43 MB en el repositorio (en el APK van comprimidas para móvil);
  - archivos viejos borrados: unos 14 MB.

## 7. Pruebas

Pruebas hechas en la máquina de pruebas:

| Prueba | Resultado |
|---|---|
| `drivetest` (física y conducción del camión) | **PASS**: 199 de 199 |
| `viewtest` (cámara, HUD, controles, capturas) | **PASS**: 89 de 89 |
| `worldtest` (mapa de Suiza) | **82 de 83 OK, 1 FAIL** (explicado abajo) |

**Nuevas comprobaciones en `worldtest`** (todas OK):
- cada hueco de textura de hierba apunta al archivo correcto, con mipmaps y 2048 px;
- las dos normales se importan como normal map; color, rugosidad y AO no;
- el shader declara color como `source_color`, normales como `hint_normal` y rugosidad/AO como datos;
- ya no existen `grass.glb`, la textura Poliigon, `grass_a_lod0` ni `woter.jpg` / `woter_tile.png`;
- no se dibuja ningún nodo de matojos de hierba;
- el horizonte no carga las texturas de hierba.

**El único fallo**: "vegetación mientras conduces: menos de 4 ms en el hilo principal". Es una prueba de tiempo, y esta máquina iba lenta hoy:
- con la versión anterior (la de la ronda 14, que pasó en el CI) también falla ahora aquí: 4,52 ms;
- repetí solo esa prueba varias veces:

  | Versión | Tiempo |
  |---|---|
  | Nueva | 3,23 ms y 3,03 ms (pasa) |
  | Anterior | 3,08 ms y 2,60 ms (pasa) |

- mi cambio en ese código solo quita trabajo (los matojos).

**En el CI (run 48618315847) pasaron todas**: drivetest, worldtest completo (incluida esa prueba de tiempo), la comprobación de que el juego original no cambió y la verificación del APK.

APK: https://github.com/hisokauwu/hisokauwu/actions/runs/48618315847/artifacts/16440121286

## 8. Lo que no cambió

Mapa, forma del terreno, carreteras, puentes, ciudades, ríos, lagos, árboles, camión, física, cámara, HUD, minimapa, controles, tiempo, día y noche, y sombras.
- La prueba automática del CI comprueba que el juego de conducción original sigue igual.
- `worldtest` comprueba carreteras, puentes, terreno, vegetación, minimapa, mapa de rutas y teletransporte.

## 9. Probado en el Infinix GT30 Pro

**No.** No tengo acceso a tu móvil. Para comprobarlo:
1. Instala el APK.
2. Conduce por los prados de Samedan.
3. Mira si los FPS bajan respecto a la versión anterior.
