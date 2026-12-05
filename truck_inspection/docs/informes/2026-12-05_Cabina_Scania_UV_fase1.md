# Cabina Scania: inspección del GLB, plantillas UV, GPS y cámara (FASE 1, solo entrega de análisis)

Fecha: 2026-12-05 · Modelo: `scania_truckinterior.glb` (13.9 MB) · Rama: `ccr-1eff2db8-f8t7ff`

## 0. Resumen rápido

- **El juego no se ha tocado.** No ha cambiado ningún script, escena, física, freno, cambio, dirección, mapa, carretera, terreno ni clima, y la cámara sigue igual. El camión del juego sigue siendo el Scania S730, con el tractor original como respaldo. Esta fase **solo añade archivos** de documentación y la copia de seguridad del modelo.
- He inspeccionado el GLB completo: 67 nodos, 31 mallas, 13 materiales, 8 imágenes y 204 840 triángulos. No tiene animaciones ni UV2.
- He exportado y **verificado** las plantillas UV reales: 11 piezas interiores a 4096 px, sus ampliaciones, el atlas completo y el volante.
- Como el modelo no trae cuadro de instrumentos ni pantalla GPS, he creado plantillas **propuestas y nuevas** para ellos, marcadas siempre como "PROPUESTA".
- **Conclusión principal:** el interior sí tiene UV, pero son de **muy baja resolución** (0.6–1.3 px por cm) y **se solapan mucho**. Las dos puertas comparten la misma imagen, los dos asientos también, y el salpicadero pisa el capó del cuadro. Las UV originales sirven para cambiar colores y materiales, **no para pintar botones, símbolos ni esferas**. Para eso hará falta en la fase 2 un juego de UV nuevo (UV2 o material propio) en las piezas del salpicadero, o bien paneles nuevos encima. Las UV originales no se tocan.
- **Dos avisos de origen**:
  1. Los metadatos del archivo dicen que el autor es **"jsa201077 (sketchfab.com/unityjsa7)"**, no "r34maxpro". Hay que comprobarlo en Sketchfab antes de poner la atribución CC BY 4.0.
  2. Por dentro el archivo se llama "Scania_R440". Es un **Scania serie R de la generación anterior**, no un S730. El salpicadero es genérico y muy simplificado.

## 1. Dónde está todo

| Qué | Dónde |
|---|---|
| GLB original, idéntico byte a byte (SHA-256 `03c40dce…94bbcb7`) | `truck_inspection/source_originals/scania_truckinterior/scania_truckinterior.glb` y `ORIGEN.md` |
| Plantillas, texturas extraídas, listas y propuestas | `truck_inspection/docs/cabina_scania_interior/`, con índice en `LEEME.md` |
| Este informe | `truck_inspection/docs/informes/2026-12-05_Cabina_Scania_UV_fase1.md` |

Godot ignora las dos carpetas (`.gdignore`) y el APK no las incluye (`exclude_filter`). **No hacen el APK más grande** ni cambian nada en el juego.

## 2. Estructura del GLB (fase 1)

**Unidades.** El modelo no viene en metros. El neumático mide 14.03 unidades de diámetro y en el juego debe tener 0.52 m de radio, así que la escala es **0.0741 m por unidad**. El modelo mide unos 4.06 m de alto y la cabina 2.2 m de ancho. La parte delantera está hacia +z y el conductor a +x, que es la izquierda: el volante va a la izquierda, como en Europa.

| Nodo | Material | Pieza |
|---|---|---|
| 28 | New_Material01 | Carrocería de la cabina, con el hueco de la trampilla del techo |
| 30 | New_Material01 | Frente, calandra y puertas por fuera. También incluye el **techo interior** (comp. 2668) y el **suelo** (comp. 1624) |
| 32 | New_Material01 | Molduras y limpiaparabrisas |
| 34 | New_Material01 | Chasis |
| 36 | New_Material01 | **Interior**: forro de la cabina (salpicadero, pilares, puertas por dentro y pared trasera, todo en una sola malla, comp. 1711), los dos asientos, la consola central, la litera y el estante |
| 14 | 0___Default | **Aro y radios del volante**: malla separada, así que se puede girar |
| 38 | 0___Default | **Columna, buje y palancas** del volante |
| 20 | 5___Default (BLEND) | Parabrisas y ventanillas laterales, en una sola malla y tintados |
| 16 | 3___Default | Espejos exteriores: los principales, los gran angulares, el de bordillo y el delantero |
| 18 | 4___Default | Visera exterior y barra de luces |
| 6 / 8 / 22 / 24 / 26 | Chrome / HL_Glass / 6 / 7 / 9 | Cromados, cristal de faros, emblema, laterales y pilotos |
| 40–66 | 2___Default | Ruedas. **Están mezcladas:** un mismo nodo contiene ruedas delanteras y traseras, y suman 146 086 triángulos, el 71 % del modelo |

La imagen `docs/cabina_scania_interior/identificacion_piezas_3d.png` muestra la cabina en cuatro vistas, con cada pieza interior coloreada.

## 3. Componentes interiores: qué hay

Las medidas están a escala de juego. "px/m" es la densidad de la textura en el atlas de 2048.

| Pieza | Triángulos | Caja en el atlas 2048 (x0, y0, x1, y1) | Área | Densidad | Solape |
|---|---|---|---|---|---|
| Salpicadero | 196 | 419, 0, 862, 385 | 3.74 m² | 91 px/m | Comparte 2 546 px con otras piezas y 8 331 px consigo mismo |
| Capó del cuadro de instrumentos | 125 | 383, 5, 858, 286 | 1.01 m² | 131 px/m | Comparte 8 577 px (con el salpicadero y otros) |
| Consola central (túnel entre asientos) | 20 | 797, 342, 867, 411 | 1.48 m² | 57 px/m | Ninguno con otras piezas |
| Puerta del conductor (cara interior) | 83 | 466, 87, 715, 286 | 1.06 m² | 117 px/m | **Es idéntica a la del acompañante** |
| Puerta del acompañante | 83 | igual | 1.06 m² | 117 px/m | **Es idéntica a la del conductor** |
| Pilares A y marco del parabrisas | 245 | 419, 18, 757, 303 | 0.94 m² | 86 px/m | 6 638 px consigo misma |
| Pared trasera | 48 | 405, 0, 673, 259 | 8.22 m² | 57 px/m | Todos sus píxeles se usan más de una vez |
| Otros paneles (techo del forro y laterales) | 62 | 383, 0, 680, 206 | 2.92 m² | 71 px/m | Comparte 6 316 px |
| Asiento del conductor | 200 | 424, 302, 709, 536 | 1.44 m² | 121 px/m | **Es idéntico al del acompañante** |
| Asiento del acompañante | 200 | igual | 1.44 m² | 121 px/m | **Es idéntico al del conductor** |
| Litera y estante | 36 | 863, 231, 931, 377 | 4.78 m² | 39 px/m | Ninguno con otras piezas |
| Volante (aro y radios) | 3 130 | UV en mosaico (−41..41) | ø 0.49 m | — | No se puede usar para dibujar |
| Columna, buje y palancas | 3 889 | UV en mosaico | — | — | No se puede usar para dibujar |
| Techo interior | 41 | **Todas sus UV están en un solo punto** (0.188, 0.632) | 3.5 m² | 0 | Solo admite un color liso |
| Suelo | 14 | **Todas sus UV están en un solo punto** (1, 1) | 2.7 m² | 0 | Solo admite un color liso |

- **Exterior:** ningún píxel del interior se solapa con el exterior. Medido sobre el atlas completo: 0 píxeles. Se puede repintar el interior sin estropear la carrocería.
- **Textura actual:** el atlas lleva fotos "horneadas" de un interior (rejillas, radio y paneles). Por eso desde lejos parece un interior, aunque no hay botones modelados.

## 4. ¿Se pueden usar las UV del salpicadero y del interior? (fase 1)

**Para colores y materiales, sí. Para detalle realista, no.**

1. **Resolución.** El salpicadero recibe unos 0.9 px por cm. Un botón real de 2 cm quedaría en unos 2 px. Para que se lean los símbolos hacen falta unos 10 px por cm (1 000 px/m), así que **faltan unas 10 veces**. La cara del salpicadero bajo el capó del cuadro mide solo **unos 22×90 px** del atlas.
2. **Solapes.** Las puertas, los asientos y parte del salpicadero comparten píxeles. Si pintas un elevalunas en la puerta del conductor, también aparece en la del acompañante.
3. **Atlas compartido.** El mismo atlas sirve para la carrocería, el chasis y los faros. Pasarlo a 4096 cuadruplicaría la memoria de todo el camión solo por el interior.

**Recomendación para la fase 2:** no tocar las UV originales y añadir un **segundo material** con UV nuevas, solo en las piezas de delante que ve el conductor: el salpicadero, el capó del cuadro, la consola, la puerta del conductor y el volante. Hay dos formas de hacerlo:

- **A.** Paneles nuevos y finos (quads) pegados delante de la superficie original: el cuadro, la pantalla GPS, la botonera central y el panel de la puerta. Es lo más seguro, porque el GLB original no cambia.
- **B.** Duplicar en Blender solo esas mallas, con una UV2 propia.

## 5. Plantillas UV exportadas (fase 2)

Todas están en `docs/cabina_scania_interior/` y conservan las UV originales sin ningún cambio.

| Lo que pediste | Archivo |
|---|---|
| Salpicadero completo | `plantillas_uv_4096/uv_salpicadero_4096.png` y `plantillas_uv_zoom/uv_salpicadero_zoom.png` |
| Cuadro de instrumentos, UV original (el capó) | `plantillas_uv_4096/uv_cuadro_instrumentos_4096.png` y su `_zoom` |
| Cuadro de instrumentos, propuesta nueva | `cuadro_instrumentos/cuadro_instrumentos_plantilla_propuesta_2048x1024.png` y `…_uv_quad_2048x1024.png` |
| Volante, UV original | `volante/volante_uv_original_envuelto_2048.png` (muestra que está en mosaico) |
| Volante, propuesta | `volante/volante_uv_propuesta_2048.png`, con las zonas de los botones que ya están modelados |
| Consola central | `plantillas_uv_4096/uv_consola_central_4096.png` y su `_zoom` |
| Puerta del conductor | `plantillas_uv_4096/uv_puerta_conductor_4096.png` y su `_zoom` |
| Puerta del acompañante | `plantillas_uv_4096/uv_puerta_acompanante_4096.png` y su `_zoom` (es la misma isla que la del conductor) |
| Paneles interiores | `uv_pared_trasera_*`, `uv_paneles_interiores_otros_*` y `uv_pilares_a_marco_parabrisas_*` |
| Otras superficies | `uv_asiento_conductor_*`, `uv_asiento_acompanante_*` y `uv_litera_y_estante_*` |
| Atlas completo | `plantillas_uv_4096/uv_atlas_completo_interior_4096.png` y `sobre_textura_2048/…` |
| Pantalla GPS (nueva) | `pantalla_gps/pantalla_gps_plantilla_propuesta_1024x600.png` y `…_uv_quad_1024x600.png` |
| Lista de materiales | `lista_materiales.json`, con una tabla en `LEEME.md` |
| Texturas originales | `texturas_originales/`: las 8 imágenes extraídas tal cual |

**Comprobaciones hechas:**

- Abrí las 39 imágenes y tienen el tamaño esperado.
- En las 11 plantillas de 4096, la zona pintada coincide con la caja calculada desde el GLB con un margen de 3 px o menos: **11 de 11 bien**.
- Las vi una a una: el salpicadero sobre la textura, el atlas completo, el volante, el cuadro y el GPS.
- La copia del GLB tiene el mismo SHA-256 que el archivo que subiste.

## 6. Diseño para un interior Scania serie S (fase 3)

Esto es solo preparación; no hay nada pintado todavía.

- **Salpicadero.** Botonera central con climatizador A/C (temperatura, ventilador, reparto, desempañado), luces (posición, cruce, antiniebla), warning, limpias (en la palanca y en el panel), multimedia y una pantalla de 7–12". Va en un **panel nuevo de 2048×1024**, a 1 000 px/m.
- **Cuadro de instrumentos.** Ya está propuesto: velocímetro de 0 a 125 km/h y cuentavueltas de 0 a 3 000 rpm con zona verde de 1 000 a 1 500 y roja desde 2 500. Lleva combustible, AdBlue, temperatura y aceite, presión de aire de los circuitos 1 y 2, 16 testigos, y una pantalla central con la marcha, la gama, el retarder, el crucero y los mensajes.
- **Volante.** La geometría ya tiene modelados los pulsadores de los dos radios y un panel inferior de 4 teclas. La propuesta pone ahí crucero y limitador (radio izquierdo), radio, teléfono y pantalla (radio derecho), y retarder, modo y menú (panel inferior).
- **Materiales del interior.** Plástico gris grafito rugoso para el salpicadero, cuero o tela para los asientos, goma para las alfombrillas, metal satinado para los tiradores y cuero para el aro del volante. La textura repetible original `0___Default` sirve de grano.

## 7. Pantalla GPS funcional (fase 4: plan, sin implementar)

- **El modelo no tiene pantalla**, así que hay que añadir una nueva. Propuesta: 0.26×0.152 m (unas 12"), en el centro del salpicadero, girada unos 10° hacia el conductor. A escala de juego, su centro queda más o menos en x = +0.12, y = 2.12, z = 1.86 m.
- Se dibuja **en tiempo real** en un `SubViewport` de 1024×600 aplicado como textura del panel; **no es una imagen fija**.
- **Usará los sistemas que ya existen, sin duplicarlos:**
  - el dibujo del mapa y de la ruta roja de `WorldMinimap`, con `remaining_points()`, `destination()` y la progresión de la ruta;
  - `RoutePlanner` para la ruta;
  - la posición y el rumbo del camión, y la velocidad de `TruckVehicle`.
- En pantalla: mapa con el rumbo hacia arriba, flecha del camión, ruta, próximo giro con su distancia, nombre de la carretera, llegada, kilómetros y minutos restantes, límite de velocidad y velocidad actual.
- **Rendimiento en el Infinix GT30 Pro:** se actualiza a unos 10 Hz y solo cuando la cámara de cabina está activa. Si hace falta, se puede pintar a 768×450.

## 8. Mandos funcionales (fase 5: plan)

Cada mando tendrá una zona táctil propia y una posición en el panel, con su símbolo en la textura nueva. Se conectará **a las funciones que ya existen**, sin crear sistemas nuevos: luces (`truck_lights`), warning, crucero, retarder y freno de estacionamiento, que ya están en `TruckVehicle` o en los controles. **No se cambian las posiciones de los controles táctiles actuales.**

## 9. Cámara de cabina (fase 6: preparada, sin aplicar)

La cámara actual está en `driving_camera.gd`: `CABIN_EYE = (0.62, 2.45, 1.10)` m, con inclinación −0.34 rad (−19.5°) y FOV de 80°. Con el modelo nuevo a escala de juego:

| Referencia | Posición (x, y, z) en metros |
|---|---|
| Punto H del asiento del conductor (cadera) | 0.62, 1.89, 1.17 |
| Centro del volante | 0.56, 2.22, 1.59 (inclinado 47°, ø 0.49 m) |
| Borde superior del aro | y 2.40, z 1.76 |
| Parte alta del salpicadero | y 2.31 aprox. |
| Parabrisas | y 2.11 a 2.94 |
| Techo interior | y 3.01 |
| Espejo principal del conductor | x 1.21–1.49, y 2.11–2.80, z 1.68–1.95 |
| Espejo principal del acompañante | x −1.21 a −1.49 (misma altura) |
| Espejo de bordillo / delantero | x −0.51 a −0.81, y 2.66–2.89, z 2.19–2.48 |

**Ojo recomendado: (0.62, 2.65, 1.25) m**, con una inclinación de **−0.21 rad (−12°)**.

- Queda 0.76 m por encima del punto H, que es la altura real del ojo de un conductor sentado, y alineado con el volante en x.
- Es **20 cm más alto** que la cámara actual, lo que confirma que ahora está baja.
- El ojo queda a media altura del parabrisas.
- Se ve la parte alta del salpicadero a unos 24° por debajo del centro de la vista y el aro del volante a unos 27°.
- El espejo del conductor queda a unos 52° a la izquierda, dentro del campo horizontal de unos 113° en 16:9.
- El espejo del acompañante queda a unos 74° a la derecha; para verlo hay que girar la vista.

Solo valen para este modelo. Se aplicarán cuando el modelo entre en el juego, y la prueba de vista (VIEWTEST) ya comprueba que la cámara esté dentro de la cabina.

## 10. Lo que falta en el modelo (fase 8, punto 9)

| Falta o es insuficiente | Detalle |
|---|---|
| Cuadro de instrumentos | No hay esferas, agujas ni pantalla. Solo está el capó y una franja de unos 22×90 px |
| Pantalla GPS / multimedia | No existe |
| Botones y mandos del salpicadero | No están modelados; solo hay fotos horneadas en el atlas, a muy baja resolución |
| Pedales | No hay (revisado el hueco de los pies del conductor) |
| Paneles de puerta | Solo la cara plana, idéntica en las dos puertas. Faltan tiradores, reposabrazos y elevalunas |
| Palanca o selector de cambio y freno de mano | No hay piezas propias |
| Parasoles interiores y retrovisor interior | No hay |
| Techo interior y suelo | Tienen geometría pero las UV están en un solo punto: solo admiten un color liso |
| Asientos | Muy simples (unos 200 triángulos cada uno), con la misma UV los dos y sin cinturones |
| Cristales | Una sola malla tintada, sin textura y sin cara interior aparte |
| Ruedas | No están separadas: un nodo mezcla ruedas delanteras y traseras y son 146 000 triángulos. Para usarlo como camión del juego habrá que separarlas, igual que se hizo con el S730 |
| UV2 | No existe. Hay que crearla, o usar paneles nuevos, para el detalle |
| Volante | **Sí está bien**: aro y columna separados, girable, con pulsadores modelados. Solo necesita UV nuevas para los símbolos |

## 11. Tamaños de textura recomendados (fase 8, punto 10)

Pensados para el móvil (Infinix GT30 Pro, renderer Mobile, compresión ETC2/ASTC):

| Textura | Tamaño | Formato de origen | Memoria aprox. con compresión |
|---|---|---|---|
| Atlas original `New_Material01` | **Se queda en 2048×2048** | PNG | ~5.3 MB |
| Panel nuevo del salpicadero (botonera, A/C, luces, multimedia) | 2048×1024 | PNG | ~2.7 MB |
| Esfera del cuadro (estática) | 2048×1024 | PNG | ~2.7 MB |
| Pantalla central del cuadro (dinámica, SubViewport) | 512×640 | En tiempo real | ~1.3 MB |
| Pantalla GPS (dinámica, SubViewport) | 1024×600 (o 768×450) | En tiempo real | ~2.4 MB |
| Botones del volante | 1024×1024 | PNG | ~1.3 MB |
| Aro del volante | La original 2048 JPEG; se puede bajar a 1024 | JPEG | ~1.3 MB |
| Panel interior de las puertas (con UV nuevas) | 1024×1024 cada una | PNG | ~1.3 MB |
| Mapas de normales (opcional, más adelante) | 1024 | PNG | ~1.3 MB cada uno |

Las texturas se pintan en PNG a 2× (4096 o 2048) y se exportan al tamaño de la tabla. No pongo 4096 en el juego: en el móvil gasta 4 veces más memoria y no se notaría desde el asiento.

## 12. Lo que NO se ha hecho (por instrucciones)

- No he reconstruido la cabina ni he metido el modelo nuevo en el juego.
- No he cambiado las UV originales ni el GLB.
- No he tocado mapa, carreteras, terreno, clima, física F4, frenos, cambio, dirección, cámara ni posiciones de los controles.
- El Scania S730 y el tractor original siguen como están.
- No hacía falta ejecutar las pruebas del juego, porque no cambió nada de él. El CI de GitHub las pasa igualmente con el push y compila el APK, que será igual al anterior.

## 13. Próximo paso propuesto (cuando lo apruebes)

1. Confirmar quién es el autor del modelo (jsa201077 o r34maxpro).
2. Fase 2 de cabina:
   - meter el modelo nuevo en el juego, con las ruedas separadas y ajustado a la física igual que el S730;
   - el S730 y el tractor se quedan como respaldo;
   - mover la cámara al ojo recomendado.
3. Panel de cuadro y pantalla GPS en vivo con los sistemas que ya existen. Después, los mandos.
