# Hierba y tierra PBR: tierra nueva y transiciones naturales (ronda 17)

Fecha: 2026-12-10 (el archivo lleva el número 15 para que salga después de los informes anteriores).

## Resumen corto

- **Hierba**: Grass001 y Wild Meadow Grass **ya estaban puestas desde la ronda 15**. Comparé los archivos que mandaste ahora con los del juego y son idénticos byte a byte, así que no hacía falta cambiarlos.
- **Tierra nueva**: la tierra vieja (`GroundDirtRocky020`, la "tierra pedregosa" del 8 de diciembre) se ha **sustituido por la tierra de Poly Haven** que mandaste, con color, normal GL, rugosidad y altura.
- **Transiciones naturales entre hierba y tierra**:
  - la hierba y la tierra se juntan siguiendo la altura de la tierra: las piedras y terrones salen primero entre la hierba;
  - en el borde, la hierba se vuelve más fina, de color oliva y verde amarillento;
  - hay calvas pequeñas de tierra en los prados (1-5 m), más en la pradera salvaje que en el césped;
  - en las laderas de hierba algo empinadas se ve la tierra (antes de la roca).
- **Los archivos EXR se convirtieron** a PNG de 8 bits, sin perder datos útiles (motivo en el apartado 3).
- **No se añade geometría**: la altura (displacement) solo se usa para mezclar hierba y tierra, no para mover el terreno.
- **Pruebas**: drivetest, worldtest y viewtest pasan (detalle en el apartado 7).
- **Probado en el Infinix GT30 Pro: NO.** No tengo medidas de FPS ni de temperatura del móvil. Todo se probó en la máquina de pruebas, que no tiene tarjeta gráfica.

## 1. Lo que había y lo que se cambió

| Qué | Antes | Ahora |
|---|---|---|
| Hierba verde general | Grass001 (ronda 15) | igual, sin cambios (los archivos son los mismos) |
| Pradera salvaje | Wild Meadow Grass (ronda 15) | igual, sin cambios |
| Tierra / suelo desnudo | `assets/textures/ground_dirt_rocky020/` (color y normal, 1K, sin rugosidad ni altura) | **Poly Haven dirt 2K**: color, normal GL, rugosidad y altura |
| Hierba vieja (Poliigon, matojos 3D "grama") | ya quitada en la ronda 15 | — |

**Borrado** (después de comprobar que nada más lo usaba):
- `assets/textures/ground_dirt_rocky020/GroundDirtRocky020_COL_1K.jpg` y `GroundDirtRocky020_NRM_1K.jpg`, con sus `.import`.
- Solo los usaba el material del terreno (`master_sector_region.gd`).

**No toqué**: árboles, arbustos, flores y plantas, rocas, geometría del terreno, carreteras, puentes, túneles, agua, camión, física, controles, cámara, HUD, minimapa, tiempo, niebla, paisaje lejano.

**Copia de seguridad**: el estado anterior está guardado en git (commit `2907fff`, en la misma rama). Si algo no te gusta, se puede volver a la tierra vieja desde ahí.

## 2. Texturas nuevas integradas

| Archivo tuyo | Uso en el juego |
|---|---|
| `dirt_diff_2k.jpg` | Color (albedo) de la tierra |
| `dirt_nor_gl_2k.exr` | Mapa de normales (convención OpenGL), importado como normal map |
| `dirt_rough_2k.exr` | Rugosidad de la tierra |
| `dirt_disp_2k.png` | Altura: solo para mezclar hierba y tierra, **sin geometría extra** |
| Grass001 (`Color`, `NormalGL`, `Roughness`) | Ya en uso desde la ronda 15. Grass001 no trae mapa AO en tu archivo. |
| Wild Meadow (`color`, `normalgl`, `roughness`, `ambientocclusion`) | Ya en uso desde la ronda 15. El `displacement` no se usa. |

## 3. Conversiones de texturas

- **EXR → PNG de 8 bits**:
  - Godot puede abrir EXR, pero los importaría como textura de coma flotante sin comprimir: unos 43 MB solo el mapa de normales en el móvil.
  - Los valores de tus EXR están entre 0 y 1, así que 8 bits por canal guardan todo lo útil. Es lo mismo que usan todos los mapas de normales del juego.
- **Empaquetado para no usar más "huecos" de textura**: el material del suelo ya usa 14 texturas, y en el móvil hay un límite por shader.
  - `dirt_diff_height_2k.png`: el color de la tierra (sin cambios) con la **altura en el canal alfa**.
  - `dirt_nor_gl_2k.png`: el mapa de normales GL.
  - `grass_rough_ao.png`: la textura de grises de la hierba ya existía. Su canal alfa estaba libre y ahora guarda la **rugosidad de la tierra**.
- Herramienta: `tools/pack_dirt_textures.py`. Hace falta `pip install OpenEXR`.
- Importación: compresión VRAM (ETC2/ASTC en Android, S3TC en PC) con mipmaps. La normal está marcada como normal map.
- **No hubo texturas que no se pudieran importar.**

**Un detalle**: tu foto de tierra es un tercio más clara que la tierra vieja. Las montañas también usan esta tierra, así que la oscurecí un poco para que las montañas tengan el mismo tono que antes. Lo puedes ver en la captura `7_montanas.jpg`.

## 4. Cómo se mezclan hierba y tierra

- **Dónde sale tierra**:
  - cunetas (la franja junto al asfalto);
  - suelo del bosque;
  - zonas gastadas grandes en los prados;
  - **nuevo**: calvas pequeñas en los prados;
  - **nuevo**: laderas de hierba algo empinadas;
  - lo que el mapa de referencia muestra marrón.
- **Nada sobre carreteras, agua ni edificios**: las carreteras y el agua son mallas aparte por encima del terreno, y no hay edificios en el mapa actual.
- **Borde por altura**: en el borde decide la altura de la tierra. Donde hay una piedra o un terrón sale tierra; en los huecos sigue la hierba. Cada punto es hierba o tierra, no una mezcla borrosa, así que las briznas siguen nítidas.
- **Borde oliva**: justo antes de la tierra, la hierba toma un tono oliva y verde amarillento (hierba más seca y fina).
- **Sin repetición**: la tierra se lee a dos escalas (2,2 m y 5,9 m, la segunda girada), como antes. Las calvas siguen un ruido, así que no forman rectángulos ni rejillas.

## 5. Por distancia (coste en el móvil)

| Distancia | Hierba | Tierra |
|---|---|---|
| Hasta 70 m | dos lecturas por hierba, normales completas (igual que antes) | color + altura, normal y rugosidad de su mapa |
| 70-260 m | una lectura por hierba (igual que antes) | igual; la rugosidad se va fundiendo con su valor medio |
| Más de 260 m | colores medios, sin texturas de hierba (igual que antes) | color con mipmaps; la mezcla por altura se apaga sola (los mipmaps la promedian); rugosidad media fija |

- **Coste extra en el shader**: una lectura de textura más en todo el terreno (el ruido de las calvas) y otra solo hasta 260 m (la rugosidad de la tierra). Ninguna textura nueva ocupa un hueco más.
- **Memoria de texturas en el móvil**: unos 4,9 MB antes y 16,8 MB ahora (+12 MB). La tierra vieja era de 1K y la nueva es de 2K, como pediste. Con 12 GB de RAM es poco, pero es un aumento real.
- No hay hierba 3D nueva ni MultiMesh. No hace falta: la hierba de cerca es la textura PBR.
- Los árboles de las 4 filas junto a la carretera no cambian.

## 6. Capturas

Carpeta: `capturas_2026-12-15/`. En cada imagen, ANTES a la izquierda y DESPUÉS a la derecha.

- `1_cuneta_desde_el_camion.jpg`: hierba junto a la carretera desde la cámara del camión.
- `2_prado_junto_a_la_carretera.jpg`: el prado visto de pie desde la cuneta, con calvas de tierra a lo lejos.
- `3_hierba_y_tierra_de_cerca.jpg`: el suelo a los pies. Las briznas siguen igual de nítidas.
- `4_borde_del_bosque_y_prado.jpg`: transición entre bosque, tierra y prado.
- `5_prados_a_media_distancia.jpg`: prados a media distancia.
- `6_colinas_lejanas.jpg`: colinas lejanas.
- `7_montanas.jpg`: montañas, con el mismo tono que antes.
- `textura_tierra_nueva.jpg`: la textura de tierra de Poly Haven.

## 7. Pruebas

- **worldtest**: PASS (85 comprobaciones, 0 fallos).
  - **Lo cuento tal cual**: en dos pasadas completas falló una comprobación de tiempo, "vegetación mientras conduces, menos de 4 ms en el hilo principal" (4,8 y 5,3 ms).
    - Es una medida de CPU al colocar árboles, que no he tocado. En modo de pruebas Godot ni siquiera dibuja ni carga texturas en una tarjeta gráfica.
    - Sola, esa prueba pasó 6 veces de 7 con mis cambios (1,3 a 2,8 ms; la otra vez dio 6,4 ms) y 3 de 3 con el código anterior (2,3 a 3,2 ms). Ya era inestable en esta máquina en la ronda 15.
    - Aun así, cambié mi prueba nueva para que no descomprima dos imágenes de 2K (ahora solo lee la cabecera del PNG). Con eso, la pasada completa salió PASS (3,3 ms).
  - Prueba nueva `test_dirt_pbr`. Comprueba que:
    - la tierra nueva está en el material;
    - el color y la normal son de 2048 px, con compresión VRAM y mipmaps;
    - la normal está marcada como normal map;
    - la altura y la rugosidad están en los canales alfa;
    - el shader las lee;
    - la carpeta de la tierra vieja ya no existe.
  - La prueba de la hierba (`test_grass_pbr`) sigue pasando.
- **drivetest**: PASS (199 comprobaciones, 0 fallos).
- **viewtest**: PASS (89 comprobaciones, 0 fallos).
- **CI en GitHub** (compila el APK de Android): éxito (run 48668815410, con drivetest y worldtest completos; el APK de Android se compiló).

**APK**: https://github.com/hisokauwu/hisokauwu/actions/runs/48668815410/artifacts/16466018428

## 8. Qué probar en el móvil

1. Instala el APK.
2. Conduce por los prados y fíjate en:
   - la hierba junto a la carretera;
   - las calvas de tierra;
   - los bordes del bosque.
3. Mira los FPS y si el móvil se calienta más que con la versión anterior, en el mismo sitio y con los mismos ajustes.
4. Dime si quieres más tierra o menos, o más verde o más amarillo, y lo ajusto.
