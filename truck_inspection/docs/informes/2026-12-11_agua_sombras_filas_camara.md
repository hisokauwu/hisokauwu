# Informe – 11 dic 2026 (b): filas más anchas, sombras, agua bajo los puentes y cámara a la derecha

Capturas en `docs/informes/capturas_2026-12-11b/`.

**Importante:** no lo he probado en el Infinix GT30 Pro. No digo nada de los FPS en el móvil hasta
que lo pruebes tú. Todo lo de abajo se ha probado en el ordenador (Linux, renderizador Mobile).

---

## 1. Filas de árboles más anchas

- Cada fila tiene ahora **8 árboles a cada lado** (antes 4), perpendicular a la carretera.
  Van de 8,5 m a 64,5 m del arcén, con 8 m entre árboles y una pequeña variación natural de sitio y tamaño.
- Mismas reglas que antes: no salen en pueblos, canteras, agua, cruces, puentes, túneles,
  cuestas fuertes ni zonas asfaltadas. Densidad y distancias de vegetación sin cambios.
- Se cargan desde el horizonte (más de 4,5 km) hacia el camión, siempre verdes y con hojas.
- Prueba desde la cámara de conducción, en 3 tramos (0, 1,2 y 2,4 km): **OK**.
  - 8 árboles a la izquierda y 8 a la derecha en la primera fila completa de la pantalla.
  - Se ven desde 4 636 / 4 644 / 4 677 m.
  - Mismo árbol en todos los niveles de detalle.
- Capturas: `fila_0_conduccion.jpg`, `fila_1_conduccion.jpg`, `fila_2_conduccion.jpg`.

## 2. Sombras

**Cerca (sombra real del sol, hasta 35 m):**
- El mapa de sombras pasa de 1024 a **4096 píxeles**: 16 veces más detalle.
- El filtro pasa de duro a **suave** (bordes suaves, sin escalones).
- No he difuminado la sombra vieja: es una resolución real más alta.
- El alcance sigue en 35 m para no subir el coste en el móvil.

**Media y lejos (26 m a 2 km): sombras simuladas con forma de árbol.**
- Cada sombra es la silueta del propio árbol (la misma imagen que el árbol lejano), echada en el suelo según la posición del sol.
- Los pinos dan sombra en punta y los frondosos una copa redonda, más suave hacia la punta.
- Se van apagando con la niebla y, más allá de 2 km, se funden con ella.

**Fallo encontrado y arreglado (era el de los "cuadrados"):**
- Las sombras simuladas salían como **rectángulos oscuros**, también antes de esta ronda.
- La causa: el modo de mezcla "multiplicar" en el renderizador Mobile oscurecía todo el rectángulo, aunque la sombra estuviera en blanco.
- Ahora se dibujan como negro con transparencia igual a la forma del árbol. Ya no hay cuadrados.

Capturas de antes y después (izquierda antes, derecha ahora):
- `sombras_antes_despues_conduccion.jpg`, `..._cerca.jpg`, `..._media.jpg`, `..._lejos.jpg`;
- `sombras_desde_arriba_despues.jpg`: vista desde arriba, cada sombra con su forma de árbol.

Coste: un mapa de 4096 usa más memoria y GPU que uno de 1024. Hay que comprobarlo en el móvil.

## 3. Agua bajo los puentes (tu modelo)

- Uso tu modelo exacto: "ocean wave" de Andrea Marziano (CC BY 4.0). Es `Wave.fbx`, con su textura `woter.jpg` y su animación de olas (20 formas, ciclo de 4 s).
  - Copiado en `assets/water/ocean_wave/`, con los créditos en `CREDITS.txt` y en `docs/CREDITS.md`.
- He revisado **todos los puentes del mapa: 84**.
  - **10 cruzan agua.** Los otros 74 cruzan valles secos o carreteras: no llevan agua.
  - **Puentes actualizados: 10 de 10.**

| # | Carretera | Río (ancho) | Tablero sobre el agua |
|---|---|---|---|
| 1 | M_S03 (km 9,1) | 54 m | 10,5 m |
| 2 | M_S08_S46 (km 13,3) | 93 m | 10,5 m |
| 3 | M_S16 (km 13,8) | 86 m | 12,2 m |
| 4 | M_S30_S42_S32_a (km 14,8) | 84 m | 10,5 m |
| 5 | M_N3_S41_S31_b (km 0,1) | 86 m | 10,5 m |
| 6 | M_N3_S41_S31_b (km 14,5) | 146 m | 10,4 m |
| 7 | M_S11_S12_S43_S45_S14_b_a (km 23,0) | 66 m | 10,6 m |
| 8 | M_S17_S40_S21_a_b (km 5,0) | 94 m | 11,2 m |
| 9 | M_S25_S37_S28_b_a (km 9,4) | 58 m | 10,5 m |
| 10 | M_S25_S37_S28_b_a (km 12,5, sobre un lago) | 800 m | 72,7 m |

Cómo se coloca el agua:
- Se pone al nivel del agua y orientada en la dirección del río.
- Cubre el río desde unos 80 m antes del puente hasta unos 80 m después.
- Una máscara del borde del agua la recorta a la **forma real del río**: no queda agua sobre la orilla ni sobre tierra.
- Donde estaba el agua plana antigua a trozos (los triángulos con césped bajo el puente), ahora está tu agua.
- No he cambiado los puentes, las carreteras, el terreno ni el mapa.

Prueba automática (`test_bridge_water`): **OK**. En los 10 puentes:
- el nivel del agua es correcto;
- el tablero queda al menos 4 m por encima (10,4–72,7 m);
- hay 0 puntos de agua sobre tierra seca;
- hay 0 huecos bajo el tablero;
- hay 0 carreteras bajo el agua;
- cada parche lo construye su sector.

Capturas:
- `agua_puente_M_S16_antes_despues.jpg`: antes, agua a trozos con césped; ahora, el río entero;
- `agua_01_...jpg` a `agua_10_...jpg`: los 10 puentes.

A tener en cuenta:
- Cada parche usa la malla original de tu modelo, de 80 000 triángulos, y se dibuja hasta 1,6 km. Hay que comprobar el coste en el móvil.
- Al final de cada parche (unos 80 m del puente), el río sigue con el agua antigua: se nota el cambio de color.

## 4. Cámara: solo desde la derecha

- El botón de cámara (icono de vídeo) se ha movido a la **columna derecha**, junto al control de crucero. Sigue alternando las mismas vistas.
  - Antes no había ningún control de cámara a la derecha, por eso lo he movido.
- La **mitad izquierda** de la pantalla ya no cambia ni gira la cámara: un toque o un arrastre ahí no hace nada con la vista.
- Los botones de la izquierda (volante, intermitentes, claxon, luces, etc.) siguen funcionando, porque están por encima de esa zona.
- Si tenías guardada una disposición con el botón de cámara a la izquierda, vuelve a la derecha.
- La tecla C sigue funcionando.
- Prueba nueva: **OK**. El botón está en x = 1081 de 1280; un arrastre a la izquierda mueve la cámara 0,00, y uno a la derecha la gira 0,75 rad.

## 5. Lo que no se ha tocado

- Camión e interior, física, dirección, frenos, suspensión y transmisión.
- Mapa, carreteras, ciudades y puentes.
- Minimapa, HUD, salpicadero, tiempo y día/noche.
- Densidad y distancias de la vegetación.
- La comprobación de archivos protegidos (escenas, cámara de conducción, inspección, export) está limpia.

## 6. Pruebas

| Prueba | Resultado |
|---|---|
| Mundo completo (worldtest) | **82/82 OK** (pasada final, con la prueba ajustada; ver nota) |
| Conducción (drivetest) | **199/199 OK** |
| Vista y controles (viewtest) | **89/89 OK** (88 + la nueva de la cámara) |
| Filas en ventana (row_trees_check) | **4/4 OK** |
| Color de árboles por nivel (lod_colour_check) | **OK** (peor diferencia 10 %) |
| Agua bajo los puentes (test_bridge_water) | **OK** |

Nota sobre el worldtest (la prueba "vegetación mientras conduces"):
- La primera pasada completa dio **82/82 OK**.
- En dos pasadas después falló esa prueba a 144 km/h: los anillos de árboles cercanos quedaban 29–37 m detrás del camión, y el límite es 24 m.
- La causa es el propio ritmo de la prueba, no el juego:
  - sin pantalla, cada fotograma duraba unos 2 ms en vez de 16,7 ms;
  - así, el camión hacía los 500 m en un segundo real, muchas veces más rápido que 144 km/h de verdad;
  - y el hilo que recorta los árboles no tenía tiempo.
- Este ordenador además va más lento que en la ronda 12: con 4 árboles por fila el recorte también tarda 31 ms (antes 15 ms). Las filas de 8 añaden algo más (hasta unos 40 ms).
- He cambiado la prueba: ahora cada fotograma dura al menos lo de un fotograma real a 60 FPS. El límite (24 m) es el mismo.
- Pasada completa final con el cambio: **82/82 OK**.
- En esa prueba, como mucho: 15 m detrás a 36 km/h, 7,5 m a 90 km/h y 9 m a 144 km/h.
- En el móvil el recorte será más lento que aquí: hay que mirar si aparecen árboles tarde a mucha velocidad.

**No probado en el Infinix GT30 Pro.** No digo que vaya más rápido ni igual en el móvil.
