# Filas de 4 árboles a cada lado de la carretera y color igual de cerca y de lejos (11 dic 2026)

No se cambiaron el camión, la física, los controles, la cámara, el HUD, el minimapa ni el mapa. La carretera, el terreno y las reglas de plantación siguen igual. No se quitó densidad ni distancia de vegetación.

## 1. Filas de 4 árboles en horizontal, a cada lado

**Qué hay ahora**
- Cada **60 m** de carretera, a cada lado, hay una **fila de 4 árboles en horizontal**, en perpendicular a la carretera y con **8 m** entre árbol y árbol. No están uno detrás de otro a lo largo de la carretera: forman una fila que se aleja de la carretera hacia el campo.
- El primer árbol está a **8,5 m** del borde de la carretera (cuneta incluida). Es la misma distancia mínima que ya tenían los árboles (7 m) más 1,5 m de margen.
- Hay filas en **todas las carreteras** del mapa, por los dos lados. Cada fila tiene su especie (pino o frondoso, según la zona) y su tamaño. Se mueven unos centímetros al azar para que no parezcan de regla.

**Dónde no se ponen** (las mismas reglas de siempre)
- Pueblos y zonas urbanas, canteras, agua y orillas de lagos.
- Por encima del límite del bosque, y en laderas muy empinadas.
- Cerca de cruces, para no tapar la visibilidad.
- En puentes, túneles y sus accesos.
- Demasiado cerca de otra carretera.
- A menos de 7 m (más su borde) de una zona asfaltada: accesos, aparcamientos o gasolineras.

**De lejos hacia cerca**
- Las filas se ven desde **unos 4,6 km** por delante. Al principio son imágenes lejanas del horizonte. Luego pasan a las imágenes lejanas de los sectores (hasta 2,4 km) y después a los modelos 3D.
- Es **el mismo árbol en todos los niveles**: mismo sitio, misma especie, mismo tamaño. No cambia ni aparece de golpe.
- Las filas **nunca se aclaran** de lejos. Los bosques lejanos quitan parte de sus imágenes para no parpadear, pero las filas se quedan siempre completas.
- Al avanzar, van entrando filas nuevas por el horizonte. Cuando el camión llega, los árboles cercanos ya están cargados.

**Rendimiento**
- No hay nodos ni draw calls nuevos: las filas van dentro de los mismos MultiMesh que ya dibujaban los árboles.
- En las capturas de prueba hay 563–603 draw calls, en la misma línea que en la ronda anterior.
- Solo hay unos cientos de árboles más por cada pocos km de carretera. En el tramo de prueba son 390 árboles de fila en los 5 km por delante.

## 2. Sin siluetas oscuras: el mismo color de cerca y de lejos

**El problema (medido)**
- Se dibujó cada árbol en cada nivel con la misma luz del juego, y se comparó el brillo con el del modelo 3D de cerca.
- La imagen lejana salía mucho **más clara** que el modelo:
  - a las 11:00: pinos 1,97×, olmos 2,04×;
  - a las 8:00: 1,5×;
  - a las 17:00: 1,25×.
- O sea: de lejos el bosque era verde claro, y al acercarse los árboles pasaban a un verde oscuro casi negro.
- La causa: la imagen lejana se iluminaba como **una superficie plana mirando al cielo**, y el modelo 3D como **una copa redonda** (un lado al sol, otro en sombra, la base más oscura).

**El arreglo**
- La imagen lejana (`veg_impostor.gdshader`) ahora usa **la misma luz que las copas de los modelos**:
  - la misma luz suave del sol y la luz que pasa entre las hojas;
  - la copa como una masa redonda, con lado iluminado y lado en sombra;
  - menos luz del cielo en la parte baja de la copa.
- Los frondosos: un pequeño ajuste del tono de su imagen lejana. Su **modelo ligero** (de 40 a 110 m) ya salía un 21–27 % más claro que el completo (eso venía de antes) y ahora tiene su propio ajuste (`LIGHT_LEVEL_SHADE`).

**Resultado (brillo comparado con el modelo de cerca; 1,00 = igual)**

| Hora | Pino: modelo ligero | Pino: imagen lejana | Pino: imagen horizonte | Olmo: modelo ligero | Olmo: imagen lejana | Olmo: imagen horizonte |
|---|---|---|---|---|---|---|
| 08:00 | 0,99 | 1,01 | 1,00 | 1,03 | 1,05 | 1,04 |
| 11:00 | 1,00 | 1,02 | 1,02 | 1,05 | 1,10 | 1,09 |
| 14:00 | 1,03 | 1,03 | 1,02 | 1,05 | 1,07 | 1,06 |
| 17:00 | 1,05 | 1,00 | 0,99 | 1,06 | 1,00 | 0,99 |

Antes la peor diferencia era del **104 %**. Ahora es del **10 %**. Todos los niveles son verdes y llevan la textura de las hojas.

## 3. Capturas (cámara normal de conducción, 11:00, perfil BALANCED)

- `capturas_2026-12-11/fila_tramo1_conduccion.jpg`, `fila_tramo2_…`, `fila_tramo3_…`: tres puntos de la misma carretera, separados 1,2 km.
  - La prueba busca la primera fila entera por delante y cuenta dónde cae cada árbol en pantalla.
  - En los tres tramos sale **4 a la izquierda y 4 a la derecha** de la carretera (a 124 m, 124 m y 304 m).
- `capturas_2026-12-11/color_antes_despues_tramo1.jpg` (y 2 y 3): arriba antes del arreglo de color, abajo después.
- `capturas_2026-12-11/niveles_color_antes_despues.jpg`: el pino y el olmo en sus cuatro niveles (modelo, modelo ligero, imagen lejana, imagen del horizonte), antes y después.

## 4. Pruebas

| Prueba | Resultado |
|---|---|
| Filas, con ventana y la cámara de conducción (3 tramos, `--mtonly=row_trees_check`) | **OK 4/4**. Filas hasta 4,63 / 4,64 / 4,67 km; cada árbol en su nivel; mismo tamaño en todos los niveles; 4 + 4 en pantalla |
| Color por niveles, 8/11/14/17 h (`--mtonly=lod_colour_check`) | **OK**. Peor diferencia 10 % (límite de la prueba: 15 %) |
| worldtest completo sin ventana (como en CI), con la nueva prueba de filas | **PASS 81/81** |
| drivetest | **PASS 199/199** |
| viewtest (`--fixed-fps 30`) | **PASS 88/88** |

**Cambio en una prueba antigua**
- "Ningún árbol a menos de 7 m de la carretera" mide la distancia en el punto de la malla del suelo más cercano al árbol. Ese punto puede estar a varios metros.
- Los árboles de siempre se colocan con esa misma malla, así que para ellos la medida vale y no se ha tocado.
- Los árboles de las filas se colocan con la línea central de la carretera. Para ellos, la prueba ahora usa **la misma fórmula que el terreno, pero en el sitio exacto del árbol**.
  - Con la malla salían a 3,8–6,5 m.
  - Medidos en su sitio exacto están a 7,0–8,4 m, cumpliendo la regla de 7 m.
  - El error venía de celdas donde la carretera hace curva.
- La comprobación también encontró una cosa real: la regla de las filas no miraba las **zonas asfaltadas** (accesos, aparcamientos). Ahora sí, en los sectores y en el horizonte por igual.

## 5. Lo que no se ha probado

- **No se probó en el teléfono** (Infinix GT30 Pro). No puedo afirmar nada sobre los FPS en el móvil.
- La luz nueva de las imágenes lejanas hace algo más de cálculo por píxel, pero con el mismo número de draw calls. Hay que mirarlo en el teléfono.

## Archivos cambiados

- `scripts/world/master_sector/master_vegetation.gd`: la regla de las filas (`roadside_rows`) y su plantación en los sectores.
- `scripts/world/master_sector/master_horizon.gd`: las mismas filas en el horizonte (2,4–5 km).
- `scripts/world/master_sector/veg_sector.gd`: las filas nunca se quitan al limitar las imágenes lejanas.
- `scripts/world/master_sector/master_sector_region.gd`: pasa las zonas asfaltadas a la regla de las filas.
- `scripts/world/road_path.gd`: el rectángulo que ocupa cada carretera (`bounds`), para buscar más rápido.
- `materials/world/veg_impostor.gdshader`: luz de copa en las imágenes lejanas; las filas no se aclaran.
- `scripts/world/master_sector/veg_library.gd`: tonos ajustados (`IMPOSTOR_TINT` de frondosos, `LIGHT_LEVEL_SHADE`).
- `scripts/world/swiss_world_test.gd`: pruebas nuevas (`test_roadside_rows` en la batería, `row_trees_check`, `lod_colour_check`) y el ajuste de la prueba de distancia.
