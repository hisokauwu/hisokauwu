# Informe: una sola línea central, menú de gráficos y rendimiento (9 de diciembre de 2026)

> **Importante, antes de leer:**
> - **No recibí la captura que mencionas** ("latest attached screenshot"). Solo llegó el texto. Me guie por tu descripción: dos líneas blancas paralelas en el centro. Esas líneas existían en las carreteras de dos sentidos con mediana (autopista).
> - **No probé nada en tu Infinix GT30 Pro.** Todas las medidas son de este servidor, que dibuja **por software** (sin tarjeta gráfica): un cuadro tarda unos 300 ms aquí. Por eso los milisegundos **solo sirven para comparar antes y después**, no para saber los FPS del teléfono. Las cifras de triángulos, llamadas de dibujo y sombras sí son las mismas que en el teléfono.

## Qué pediste y qué hice

### 1. Una sola línea central
- **Quité las dos líneas** paralelas del centro: ya no se dibujan. Antes estaban a ±0,60 m del centro, a los lados de la mediana. También quité el color de la mediana entre ellas.
- En su lugar se dibuja **una sola línea blanca continua en el centro exacto** de la carretera:
  - de 0,11 m de ancho, el mismo que las otras líneas;
  - sigue las curvas y las pendientes, porque se pinta en el mismo asfalto (no es un objeto aparte que pueda flotar);
  - no queda nada debajo: las dos líneas viejas se borraron del sombreador, no se taparon.
- **Sin cambios:** las líneas discontinuas entre carriles y las líneas de borde.
- Archivo: `materials/world/road.gdshader`.

### 2. Menú de GRÁFICOS
Está en **MENÚ → GRÁFICOS…**. Con muchos botones se ordena en dos columnas para caber en la pantalla del celular. Cada toque cambia la opción al siguiente valor **y se aplica al instante**.

| Opción | Valores | Qué cambia de verdad |
|---|---|---|
| Densidad de árboles | Baja / Media / Alta | Cuántos árboles se dibujan (ver punto 3) |
| Distancia de árboles | Corta / Media / Larga | Dónde terminan los árboles lejanos: 1032 / 1677 / 2550 m |
| Filtro anisotrópico | No / 2x / 4x / 8x / 16x | Nitidez del asfalto y del suelo vistos de lado |
| Sombras | No / Baja / Media / Alta | Distancia de las sombras 35 / 60 / 90 m (Baja: el primer tramo llega a 21 m), tamaño del mapa de sombras 1024 / 2048 / 4096, suavizado |
| Texturas | Baja / Media / Alta | Usa niveles de textura más pequeños (más borrosos y más baratos de leer) |
| Resolución 3D | 50 / 75 / 100 % | Solo el mundo 3D; **los botones y el texto siguen nítidos** |
| Antialiasing | No / FXAA / MSAA 2x / MSAA 4x | Suavizado de bordes |
| Límite FPS | 30 / 45 / 60 | Tope de cuadros por segundo |
| Resolución auto | No / Sí | Ver punto 5 |

- **Perfiles rápidos:** RENDIMIENTO, EQUILIBRADO y CALIDAD (ver punto 6). Después puedes cambiar cualquier opción suelta.
- **Se guarda** en `user://settings.cfg`, en la sección `[graphics]`. **Al abrir el juego se recupera.**
- **No toca otras opciones:** el archivo se lee entero antes de guardar, así que el idioma, los controles y lo demás se conservan. Está probado con el idioma.
- **Seguro en Android (renderizador Mobile):**
  - **FSR no funciona en Mobile.** Godot lo rechaza con el mensaje "FSR1 is only available when using the Forward+ renderer". O sea, **el teléfono ya escalaba con filtro bilineal**, no con FSR. Ahora el juego usa bilineal en Mobile y FSR solo en ordenador.
  - El filtro anisotrópico, MSAA y FXAA sí existen en Mobile.
- Valores la **primera vez**:
  - teléfono: **EQUILIBRADO**;
  - ordenador: **CALIDAD**;
  - límite 30 FPS;
  - resolución automática apagada.

### 3. Vegetación
Ya había, de rondas anteriores:
- árboles cercanos con el modelo completo;
- copias más ligeras a media distancia;
- imágenes planas (impostores) a lo lejos, sin sombra;
- todo dibujado con MultiMesh, por trozos del mapa, con cálculo de lo que ve la cámara.

**Nuevo en esta ronda:**
- **La densidad cambia de verdad cuántos árboles se dibujan, siempre los mismos.**
  - Cada árbol recibe un número fijo calculado a partir de su posición en el mapa.
  - Una densidad menor deja los árboles con número más bajo de cada zona.
  - Por eso no aparecen ni desaparecen árboles al azar mientras conduces, y los árboles de "Baja" son parte de los de "Media" y "Alta".
- Medido en un sitio de bosque (árboles detallados cerca / imágenes lejanas):

| Densidad | Árboles detallados cerca | Árboles lejanos (imágenes) |
|---|---|---|
| Alta | 41 | 59 232 |
| Media | 41 (todos los de cerca se quedan) | 35 674 (60 %) |
| Baja | 22 | 18 064 (30 %) |

- **La distancia** acorta dónde terminan las imágenes lejanas y las copias ligeras. Antes los trozos lejanos seguían "vivos" hasta 4000 m aunque su imagen terminaba antes. Ahora terminan donde termina la imagen, lo que ahorra entre 46 000 y 76 000 triángulos según el sitio.
- Las imágenes lejanas no tienen sombra, como antes.

### 4. Rendimiento: medí primero y luego corregí lo que más pesaba
Medí en 4 sitios fijos, con la misma cámara y las mismas condiciones del teléfono (70 % de resolución, sombra a 60 m, MSAA 2x):
- **salida**: el punto de inicio;
- **pinar**: dentro de un bosque de pinos;
- **frondoso**: dentro de un bosque de hojas anchas;
- **vista_montes**: mirando las montañas.

Después hice un recorrido de 300 m.

**Qué encontré (antes):**
- **El camión era lo más caro de la sombra.** El modelo tiene 315 560 triángulos; solo las 4 ruedas suman 146 000. Su sombra costaba entre 136 000 y 168 000 triángulos: en el pinar era **toda** la sombra del cuadro.
- **Los árboles lejanos** costaban 165 000–261 000 triángulos y **los anillos de vegetación cercana** 148 000–797 000. En la vista de montañas los anillos eran lo más caro: 797 000.
- No eran el problema:
  - el procesador de la escena (unos 2,5 ms);
  - la física (unos 1 ms);
  - la memoria (sin saltos: el mayor aumento en un cuadro fue de 1,3 MB);
  - las texturas (86 MB).

**Qué corregí:**
- **Niveles de detalle del camión** (`tools/build_truck_lods.gd` → `data/truck_lods.res`, cargado por `scripts/truck_lods.gd`):
  - las 14 piezas más pesadas reciben versiones simplificadas, que se usan cuando el camión se ve pequeño;
  - **el modelo original no cambia**, y de cerca se ve igual.
- **Sombra del camión con una copia ligera:**
  - la sombra se calcula con la versión más simple de cada pieza pesada, sin colores ni texturas, porque la sombra no los necesita;
  - la pieza original ya no proyecta sombra, solo la copia.
- **Trozos de árboles lejanos** que terminan donde termina su imagen, en vez de a 4000 m.
- **Filtro anisotrópico real** en el asfalto, el suelo de los aparcamientos y el terreno. Antes ese ajuste no llegaba a esas texturas.

### 5. Resolución automática (opcional, apagada de serie)
- Mide cada segundo el tiempo de los cuadros con el objetivo del límite de FPS (30 por defecto).
- **Baja la resolución 3D**, 5 % cada vez, solo si va lenta **2 segundos seguidos**. Nunca baja más de 50 % y cambia como mucho una vez cada 3 segundos.
- **La sube otra vez**, poco a poco, cuando va sobrada durante varios segundos, hasta llegar a la resolución que elegiste.
- **No cambia los botones ni el texto**: solo el mundo 3D.
- **Si está apagada no toca nada**, y tu "Resolución 3D" manual se respeta.

### 6. Perfiles

| | RENDIMIENTO | EQUILIBRADO | CALIDAD |
|---|---|---|---|
| Densidad árboles | Baja | Media | Alta |
| Distancia árboles | Corta | Media | Larga |
| Sombras | Baja | Media | Alta |
| Anisotrópico | 2x | 4x | 16x |
| Texturas | Media | Alta | Alta |
| Resolución 3D | 50 % | 75 % | 100 % |
| Antialiasing | No | MSAA 2x | MSAA 4x |

## Medidas antes y después (mismo sitio, misma cámara, mismas condiciones)
Condiciones: las del teléfono antes de esta ronda (70 %, sombra a 60 m, MSAA 2x, densidad y distancia altas). Un "triángulo" es el trozo más pequeño que dibuja la GPU.

| Sitio | Triángulos cámara antes → después | Triángulos sombra antes → después | ms por cuadro antes → después* |
|---|---|---|---|
| salida | 561 856 → 516 190 (−8 %) | 179 177 → 89 826 (**−50 %**) | 323,7 → 281,3 (−13 %) |
| pinar | 765 876 → 723 452 (−6 %) | 135 808 → 61 614 (**−55 %**) | 299,2 → 280,2 (−6 %) |
| frondoso | 690 458 → 618 882 (−10 %) | 182 488 → 108 294 (**−41 %**) | 339,6 → 337,0 (−1 %) |
| vista_montes | 1 195 302 → 1 119 062 (−6 %) | 0 → 0 | 413,6 → 380,1 (−8 %) |

| Recorrido de 300 m | Antes | Después* |
|---|---|---|
| Mediana del cuadro | 328,2 ms | 322,1 ms |
| Peor 5 % (p95) | 586,3 ms | 524,2 ms |
| Peor cuadro | 661,4 ms | 583,7 ms |
| Mayor aumento de memoria en un cuadro | 1,3 MB | 1,3 MB |

\* Milisegundos de este servidor sin tarjeta gráfica. Hay ruido de ±10 %, así que **no son los FPS del teléfono**.

Llamadas de dibujo: 235 / 185 / 187 / 246 antes y 232 / 181 / 182 / 241 después. Memoria de texturas: 86,1 → 84,8 MB.

**El camión por distancia** (triángulos de cámara / de sombra):

| Distancia | 8 m | 25 m | 60 m | 150 m |
|---|---|---|---|---|
| Cámara | 121 390 | 108 414 | 92 474 | 80 766 |
| Sombra, antes de las copias ligeras | 191 000 | 227 000 | 95 000 | 0 |
| Sombra, después | 90 467 | 117 564 | 58 746 | 0 |

**Los perfiles nuevos**, en los mismos 4 sitios y con la misma cámara. Formato: triángulos de cámara / triángulos de sombra / ms por cuadro*.

| Sitio | "Después" (condiciones viejas del teléfono) | RENDIMIENTO | EQUILIBRADO |
|---|---|---|---|
| salida | 516 190 / 89 826 / 281 | 368 486 / 83 835 / 222 | 430 272 / 89 826 / 330 |
| pinar | 723 452 / 61 614 / 280 | 403 794 / 61 614 / 230 | 588 676 / 61 614 / 313 |
| frondoso | 618 882 / 108 294 / 337 | 348 590 / 65 558 / 192 | 512 254 / 108 294 / 353 |
| vista_montes | 1 119 062 / 0 / 380 | 563 518 / 0 / 216 | 1 034 484 / 0 / 412 |
| Recorrido: mediana / p95 | 322 / 524 ms | **218 / 281 ms** | 366 / 604 ms |

- **RENDIMIENTO** dibuja entre un 30 % y un 50 % menos de triángulos que antes y es el más rápido en todos los sitios. En el recorrido el p95 baja de 524 a 281 ms.
- **EQUILIBRADO** dibuja menos triángulos, entre un 8 % y un 19 % menos, pero en este servidor tarda algo más. Las razones:
  - dibuja al 75 % y no al 70 %;
  - usa filtro anisotrópico 4x, que aquí se calcula sin tarjeta gráfica y es muy caro.

  En un teléfono el filtro cuesta mucho menos, pero no lo pude medir allí. **Si notas caídas de FPS, usa RENDIMIENTO**, o EQUILIBRADO con el filtro en 2x.
- **Corregido durante la medición:** con la sombra "Baja", el camión se dibujaba dos veces en la sombra. El primer tramo de la sombra terminaba a 14 m y el camión quedaba en los dos tramos. Ahora ese tramo llega a 21 m: la sombra en RENDIMIENTO pasó de 103 350 / 97 150 / 101 094 triángulos a 83 835 / 61 614 / 65 558.

## Pruebas (todas ejecutadas)

| Prueba | Resultado |
|---|---|
| Conducción (`--drivetest`) | **198 de 198 OK** |
| Vista con ventana (`--viewtest`), con la prueba nueva del límite 30→45→60 desde el menú | **86 de 86 OK** |
| Mundo (`--worldtest`) | **72 de 73** con otra prueba corriendo a la vez. La que falló: vegetación a 144 km/h, 26,7 m atrás con límite de 24. **Repetida sola: 5 de 5 OK** (18,7 m). Fue por compartir el procesador. |
| Línea central, leyendo píxeles de la imagen (autopista, principal, secundaria, rural) | **4 de 4 OK.** Autopista: 1 línea en las 9 filas medidas, 0,11 m, 0 cm fuera del centro; bordes y líneas discontinuas presentes. Con el sombreador viejo la misma prueba **falla**: ve las dos líneas. |
| Ajustes de gráficos (anisotrópico, AA, escala, texturas, FPS, sombras, densidad, distancia, perfiles, resolución automática) | **5 de 5 OK** |
| Guardar y recuperar: dos arranques separados del juego, con el idioma conservado | **OK** |
| Niveles de detalle del camión | **OK** |

Cómo repetir las pruebas nuevas (con ventana):
```
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 --fixed-fps 30 res://scenes/world_drive.tscn -- --worldtest --mtonly=centre_line_check
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 --fixed-fps 30 res://scenes/world_drive.tscn -- --worldtest --mtonly=graphics_settings_check
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 --fixed-fps 60 res://scenes/world_drive.tscn -- --worldtest --mtonly=frame_profile
```

## Capturas (`capturas_2026-12-08k/`)
- `centro_antes_despues.jpg`: autopista vista desde arriba, antes (dos líneas) y después (una).
- `centro_highway_despues.jpg`, `centro_main.jpg`, `centro_secondary.jpg`, `centro_rural.jpg`: cada tipo de carretera.
- `g_menu.jpg` y `g_menu_graficos.jpg`: el menú y la pantalla de gráficos.
- `g_densidad_high/medium/low.jpg`: el mismo bosque con densidad alta, media y baja.
- `g_distancia_long/medium/short.jpg`: el mismo bosque con distancia larga, media y corta.
- `g_perfil_performance/balanced/quality.jpg`: los tres perfiles.
- `g_camion_sombra.jpg` y `g_cabina.jpg`: la sombra del camión con la copia ligera (se ve igual) y la cabina.

## Archivos
**Nuevos:**
- `scripts/graphics_settings.gd`: ajustes, perfiles, guardado y aplicación.
- `scripts/auto_resolution.gd`: la resolución automática.
- `scripts/truck_lods.gd`: carga los niveles de detalle del camión y la copia para la sombra.
- `tools/build_truck_lods.gd`: genera esos niveles.
- `data/truck_lods.res`: los niveles (909 KB).

**Cambiados:**
- `materials/world/road.gdshader`: una sola línea central y filtro anisotrópico.
- `materials/world/lot.gdshader` y `materials/world/alpine_terrain.gdshader`: filtro anisotrópico.
- `materials/world/veg_impostor.gdshader`: distancia de las imágenes lejanas.
- `scripts/world/master_sector/veg_sector.gd`, `master_vegetation.gd`, `veg_library.gd` y `master_sector_region.gd`: densidad estable y distancia.
- `scripts/world/world_drive.gd` y `scripts/world/time_of_day.gd`: sombras y ajustes en el mundo.
- `scripts/driving/driving_main.gd`, `ui/ui_menu.gd`, `i18n.gd` y `vehicle_input.gd`: el menú de gráficos, el texto en español y el límite de FPS.
- Pruebas: `scripts/driving/drive_test.gd` (ignora las copias de sombra al contar los triángulos del modelo original), `drive_view_test.gd` y `scripts/world/swiss_world_test.gd`.

**Sin cambios:** el camión, su física, los controles, la cámara, el HUD, el minimapa, las escenas y `export_presets.cfg`.

## Lo que queda pendiente (con sinceridad)
1. **No está probado en el Infinix.** No puedo decir cuántos FPS tendrás. Lo que sí está medido es que el teléfono dibuja menos: la mitad de triángulos de sombra del camión y menos árboles lejanos. Con "Equilibrado", además, la densidad media quita el 40 % de los árboles lejanos.
2. **La vista de montañas sigue siendo la más cara:** los anillos de vegetación dibujan 797 000 triángulos con densidad Alta y Media. Con densidad Baja (perfil RENDIMIENTO) bajan a 367 000. Es lo próximo que conviene optimizar.
3. **De cerca, la cámara ve el camión casi igual que antes** (unos 136 000 triángulos a la distancia de la cámara de persecución). La simplificación automática no reduce más sin deformar las piezas. El ahorro grande está en la sombra.
4. **"Texturas" cambia el nivel de detalle que se lee, no la memoria.** Las texturas se siguen cargando enteras. Para ahorrar memoria habría que reimportarlas más pequeñas.
5. **No recibí tu captura.** Si las dos líneas que ves están en otra carretera que no sea la autopista, mándame otra captura con el nombre de la carretera o el sitio.
6. **Hay que comprobarlo en el teléfono:** "No hay árboles que aparezcan de golpe" y "todas las opciones funcionan en Android" están probados en este servidor con el renderizador Mobile, pero no en el teléfono.
