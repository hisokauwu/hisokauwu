# Informe: líneas que parpadean, roca en la carretera, sombras de nubes y árboles (8 de diciembre de 2026)

## Qué pediste
1. Las líneas de la carretera parpadean en el cruce de tu video. Revisar si hay más.
2. La carretera está tapada por una roca (tu mapa: al norte, cerca de S23/S24).
3. Sombras de las nubes.
4. Árboles lejanos y de difícil acceso con menos detalle, para no cargar el celular.
5. La grama, los árboles, etc. se ven con demasiada nitidez.
6. Los árboles se ven verde demasiado claro, poco realista.

## Qué hice

### 1. Líneas que parpadean en los cruces
- **La causa:** en los cruces, dos carreteras se montan una sobre la otra a la misma altura. Por ejemplo, en el cruce de tu video se montan la autopista A1 y la S24. Cada una pinta sus propias líneas, y la tarjeta gráfica no sabía cuál dibujar encima: por eso parpadeaban.
- **El arreglo:** cada carretera tiene ahora una **prioridad**.
  - La más grande queda siempre encima: autopista, luego principal, secundaria y rural.
  - Si dos del mismo tipo se montan, el juego les da prioridades distintas.
  - La imagen no se mueve: solo cambia cuál se dibuja encima.
- **Revisé todo el mapa:** hay **76 lugares** donde dos carreteras se montan. Ahora ninguno tiene dos carreteras con la misma prioridad, así que ninguno parpadea.

### 2. La roca que tapaba la carretera
- **La causa:** las montañas se levantan lejos de los valles de la imagen. Algunas carreteras nuevas pasan por un collado, fuera de esos valles, y la montaña subía justo al lado del asfalto, como una pared.
- **El arreglo:** ahora cada carretera tiene su propio fondo de valle, de unos 64 m a cada lado. Ya no hay paredes de roca encima de la carretera.

Revisando esto encontré otro problema, más grave:
- Varias carreteras **no se unían de verdad en 3D**, aunque en el mapa se veían unidas. Quedaba un hueco de tierra o de grama entre las dos puntas.
- Pasaba en **18 lugares**:
  - 5 dentro del mapa: N_END4 (tu foto), N_EDGE2, N_END_DV, W_END_S y S_END1;
  - 13 en el borde del mapa, como el final de la A1 (NE_EDGE).
- Lo arreglé de tres maneras:
  - Si dos carreteras de distinto tipo terminan en el mismo punto, ahora se unen en una sola.
  - Los puntos de unión que estaban justo en el borde del mapa se movieron 320 m hacia adentro. El juego corta las carreteras 120 m antes del borde, y por eso nunca se tocaban.
  - Donde una carretera da la vuelta en U, la curva es cerrada (30 m), como una curva de montaña. Antes la curva se abría cientos de metros y se salía del punto de unión.

### 3. Sombras de las nubes
- Ahora pasan **manchas de sombra de nubes** por el suelo, las carreteras y los árboles.
- Se mueven despacio con el viento, en la misma dirección que mueve los árboles.
- De día oscurecen un 36 %. Al atardecer se desvanecen, y de noche no hay.
- Casi no gasta: es una sola imagen pequeña que se lee una vez por píxel.

### 4. Árboles lejanos y de difícil acceso
- Los bosques a **más de 350 m de cualquier carretera** solo se ven de lejos, así que ahora:
  - no se guarda el modelo 3D de esos árboles, solo su foto lejana;
  - hay un 40 % menos de árboles, un poco más grandes, para que el bosque siga viéndose cerrado;
  - no hay arbustos ni plantas pequeñas allí.
- Cerca de las carreteras todo sigue igual.

### 5. Menos nitidez
- En el celular, el afilado de FSR pasa de **0,4 a 1,6**. Es más suave: 0 es lo más afilado y 2 lo más suave.
- Las texturas (grama, hojas, tierra) usan una versión un poco más suave. Antes, al dibujar al 75 %, Godot las afilaba de más.
- Resultado: la grama y las hojas ya no brillan ni "chispean" tanto.

### 6. Árboles más oscuros y realistas
- Las hojas de pinos, árboles de hoja y arbustos son ahora de un **verde más oscuro y menos chillón**: menos rojo y menos brillo.
  - Pinos: un 20 % más oscuros.
  - Árboles de hoja: un 30 % más oscuros.
- Menos saturación: antes se subía el color de la textura y ahora se baja un poco.
- La luz que atraviesa las hojas a contraluz bajó de 0,35 a 0,22. Antes las copas se veían verde claro contra el sol.
- Las fotos lejanas de los árboles cambian igual, así que el árbol no cambia de color al alejarte.

## Pruebas
| Prueba | Resultado |
|---|---|
| Mundo (`--worldtest`) | **64 de 64 OK** |
| Manejo (`--drivetest`) | **197 de 197 OK** |
| Capturas del mundo | Sin errores de shader |

Pruebas nuevas:
- **Cruces:** las 76 carreteras que se montan nunca tienen la misma prioridad (sin parpadeo).
- **Uniones:** en todo punto del mapa donde se unen carreteras pasa una carretera 3D, sin hueco.
- **Nubes:** todas las texturas del suelo, las carreteras y las plantas tienen sombra de nubes de día, y de noche no hay.
- **Árboles:** todas las hojas de árboles y arbustos tienen el verde más oscuro.
- **Imagen:** las texturas son más suaves y el afilado del celular también.

## Archivos
- `materials/world/road.gdshader`, `scripts/world/road_builder.gd`, `road_path.gd`, `master_sector/road_piece.gd`: la prioridad de las carreteras en los cruces.
- `scripts/world/master_sector/master_sector_definition.gd`: las uniones de carreteras y las curvas en U.
- `tools/swiss_map/build_swiss_map.py` y `data/swiss_map/`: el valle propio de cada carretera, los tipos de las carreteras nuevas y los puntos de unión fuera del borde.
- `materials/world/cloud_shadow.gdshaderinc` (nuevo) y `scripts/world/time_of_day.gd`: las sombras de nubes.
- `scripts/world/master_sector/master_vegetation.gd`: los bosques lejanos.
- `foliage.gdshaderinc` y `veg_library.gd`: el color de los árboles.
- `scripts/world/world_drive.gd`: la nitidez.

## Capturas
- `capturas_2026-12-08f/01_cruce_J_N4_lineas.jpg`: el cruce de tu video, con las líneas enteras.
- `capturas_2026-12-08f/02_N_END4_sin_roca.jpg`: el lugar de la roca, ya despejado y unido.
- `capturas_2026-12-08f/03_NE_EDGE_unida.jpg`: el final de la A1, unido con la carretera nueva.
- `capturas_2026-12-08f/04_sombras_nubes_con_y_sin.jpg`: con sombras de nubes (izquierda) y sin ellas (derecha).
- `capturas_2026-12-08f/05_salida_arboles.jpg` y `06_arosa.jpg`: árboles con el verde nuevo.

## Por favor, prueba en el Infinix GT30 Pro
- Pasa por el cruce del video y dime si las líneas siguen parpadeando.
- Si las nubes se ven muy fuertes o muy suaves, dime y ajusto el número (ahora 36 %).
- Si la imagen ahora se ve borrosa, puedo dejar el afilado en 1,2.
