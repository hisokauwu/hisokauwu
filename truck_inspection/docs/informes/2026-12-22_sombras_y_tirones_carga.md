# Ronda 22: sombras más baratas en la GPU y tirones al cargar el bosque

Fecha: 22-12-2026 · Rama: `ccr-1eff2db8-f8t7ff`

## 1. Lo más importante, en corto

- ⚠️ **No tengo tu Infinix GT30 Pro.** Todo lo medido aquí es **en el PC**, con renderizado por software (llvmpipe). **No puedo decir cuántos FPS ganas en el móvil, ni que llegue a 60 FPS.** Para saberlo hay que repetir la PRUEBA DE RENDIMIENTO en el teléfono (apartado 7).
- **Tirón de ~1 s al cargar (problema B): encontrado y quitado.**
  - El congelón largo **no lo causaba** el borrado de los 17–18 grupos. Lo causaba **la física**.
  - Mientras carga, el juego está en pausa y el motor de física (Jolt) no trabaja. Al quitar la pausa, en su primer paso construye **todas las colisiones nuevas de golpe**: **1,3 s en un solo fotograma** en el PC.
  - Ahora ese primer paso ocurre **detrás de la pantalla de carga** (3 fotogramas) y no se ve.
  - Además, los sectores lejanos ya **no se borran todos a la vez**: como mucho 2 por fotograma, y sus piezas se liberan poco a poco (1,5 ms por fotograma como máximo).
  - Los sectores nuevos se empiezan 2 por fotograma, los más cercanos primero.
  - Los trabajos más grandes de construir un sector se han partido en trozos más pequeños.
  - **En el PC, el peor fotograma tras la carga del bosque pasa de 918 ms a 26,7 ms.** No queda ningún fotograma de más de 50 ms.
- **Sombras (problema A):**
  - El mapa de sombras pasa de **4096 a 2048**: tiene **4 veces menos puntos** que rellenar.
  - Para que la sombra junto al camión no pierda nitidez, el corte entre la zona cercana y la lejana pasa de 17,5 m a **10,5 m**. Cerca del camión, cada punto de sombra mide casi lo mismo que antes.
  - La sombra de las hojas lee su textura **un nivel más pequeño** (la cuarta parte de datos por lectura). La forma de la hoja en la sombra es la misma.
  - En el PC, el fotograma del bosque tarda **un 15–18 % menos**: de 6417 a 5282 ms en una vista, y de 6246 a 5328 ms en la otra (renderizado por software, muy lento; solo sirve para comparar).
  - **La imagen es prácticamente igual** (apartado 5). La diferencia media es menor que 1/255 y no hay bosque más pálido ni más plano.
- **No he apagado ninguna sombra.** No he tocado:
  - la resolución, el MSAA, el VSync, Swappy ni el límite de FPS;
  - la densidad, las 4 filas de árboles junto a la carretera ni la distancia;
  - los modelos, el mapa, las carreteras, el camión, los controles, la cámara, el HUD, el minimapa, el audio ni el tiempo.
- **Pruebas automáticas:** worldtest **95/95** (1 nueva), drivetest **199/199**, viewtest **89/89**.
- **Además, he arreglado un fallo que mis propios cambios habían provocado** y que encontraron las pruebas: tras teletransportarte, el camión podía caer a través del suelo (apartado 3.5).

## 2. Qué revisé antes de cambiar nada

### Sombras (cómo estaban)

| Ajuste | Valor |
|---|---|
| Sombra del sol | 2 zonas (cerca / lejos), hasta 35 m del camión |
| Mapa de sombras | **4096 × 4096** (16,8 millones de puntos), cada zona 4096 × 2048 |
| Corte entre zonas | a la mitad: 17,5 m |
| Filtro | suave, calidad "baja" (2) |
| Hojas en la sombra | copia ligera de cada árbol, solo el contorno de la hoja; textura sin filtro anisótropo |
| Filtro de vista (ronda 21) | solo se dibujan en la sombra los árboles cuya sombra puede verse |

- Tus datos del móvil decían: sin la sombra del sol, la GPU ahorra de **6 a 9 ms**; sin la sombra de las hojas, también se gana mucho; y **con el mapa de 2048 va mejor que con el actual**.
- En un móvil, el coste de la sombra es **rellenar el mapa**: cada hoja recortada se pinta punto a punto. Con 4096, son 16,8 millones de puntos por fotograma (32 MB escritos); con 2048, 4,2 millones.
- El problema del 2048 era la calidad: en noviembre dijiste que la sombra de 1024 se veía "pixelada, en cuadros". Por eso no basta con bajar el número.

Calculé el tamaño de cada punto de sombra en el suelo (pantalla 20:9, cámara de persecución):

| Mapa | Corte | Zona cercana | Zona lejana |
|---|---|---|---|
| 4096 (antes) | 17,5 m | 1,3 × 2,6 cm (hasta 17,5 m) | 2,4 × 4,9 cm |
| 2048 con el mismo corte | 17,5 m | 2,6 × 5,1 cm | 4,9 × 9,8 cm |
| **2048 con corte a 10,5 m (ahora)** | **10,5 m** | **1,5 × 3,1 cm** (hasta 10,5 m) | 5,0 × 9,9 cm |

- Con el corte más cerca, la zona junto al camión (donde más se nota) queda **casi igual que antes**.
- De 10,5 a 35 m, los puntos son más grandes. Pero ahí cada píxel de pantalla también cubre más suelo (unos 1,5–5 cm), y el filtro suave los difumina. En las capturas no se nota (apartado 5).

### Carga del bosque (cómo estaba)

He añadido al worldtest una prueba nueva, `stream_audit`:

1. salta al bosque de la prueba del teléfono;
2. conduce 60 s a 90 km/h;
3. vuelve al principio y conduce otros 60 s;
4. mide cada fotograma, qué hacía el juego en él, cuántos sectores se liberaban, la física y la memoria.

| Antes (PC) | Ida al bosque | Vuelta |
|---|---|---|
| Peor fotograma | **918 ms** | **112,8 ms** |
| Sectores liberados en un solo fotograma | **17** | **21** |
| Tiempo solo en "qué sectores hacen falta" | 41 ms | 41 ms |
| p99 | 17,25 ms | 13,0 ms |

Al quitar solo el borrado en bloque, el peor fotograma **seguía en ~1 s**. Lo seguí fotograma a fotograma:

- si el juego sigue en pausa, no hay tirón;
- al quitar la pausa, el primer paso de física tarda **1297 ms**: Jolt construye ahí las colisiones de todos los sectores nuevos.

## 3. Cambios de esta ronda

### 3.1 La física arranca detrás de la pantalla de carga (`world_drive.gd`)

- Tras un salto (teletransporte, volver al inicio, la prueba del teléfono), cuando todo está puesto, el juego corre **3 fotogramas más bajo la pantalla de carga**. Ahí Jolt construye las colisiones y después se quita la pantalla.
- El camión ya está colocado en su sitio antes de esos 3 fotogramas, con el freno de mano puesto y en punto muerto.

### 3.2 Los sectores lejanos se liberan poco a poco (`master_sector_region.gd`)

- Como mucho **2 sectores por fotograma**, los más lejanos primero.
- Un sector liberado se esconde enseguida (ya está a más de 3,8 km y no se ve). Sus piezas se borran de una en una, con un tope de **1,5 ms por fotograma**.
- Un sector que se está construyendo o calculando no se borra; se deja para un fotograma posterior.
- Ya existía una distancia de margen (se carga a 2,6 km y se libera a 3,8 km), así que un sector no se carga y libera una y otra vez al ir y venir.
- Las pruebas comprueban que **no se pierde nada ni queda nada colgado**:
  - nodos después de volver: **2766**, igual que antes (2762);
  - memoria: ~690–696 MB, igual que antes;
  - papelera vacía al final.

### 3.3 Los sectores nuevos se empiezan poco a poco y por cercanía

- Como mucho **2 sectores nuevos por fotograma**, el más cercano primero (antes eran hasta ~15 en el mismo fotograma: 41–61 ms).
- Un sector no se construye hasta que estén calculados también los vecinos que leen sus carreteras.

### 3.4 Trabajos más pequeños al construir un sector

| Trabajo | Antes | Ahora |
|---|---|---|
| Malla del terreno | 5 trozos por paso (15–19 ms) | 2 trozos por paso |
| Alturas de la colisión del terreno | en el hilo principal (~17 ms) | en el hilo de fondo, con el resto de datos del sector |
| Viaductos | tramos de 320 m (18–27 ms) | tramos de 160 m |
| Guardarraíles de una carretera | junto con el primer trozo (15–20 ms) | paso propio |

Todo se construye **igual**; solo está repartido en más fotogramas.

### 3.5 Fallo encontrado por las pruebas y arreglado

- La primera vez que pasé el worldtest completo, falló el teletransporte: **el camión caía 43 m a través del suelo**.
- Causa: durante los 3 fotogramas nuevos bajo la pantalla de carga, el camión seguía en su sitio anterior. La carga veía los sectores nuevos como "lejanos" y empezaba a liberarlos.
- Arreglo: el camión se coloca en el destino **antes** de esos 3 fotogramas.
- La prueba ahora pasa. Además, he añadido una comprobación nueva: tras el teletransporte se liberan como mucho 2 sectores por fotograma, y el sector bajo el camión sigue construido.

### 3.6 Sombras (`graphics_settings.gd`, `foliage_shadow.gdshader`, `veg_library.gd`)

- Mapa de sombras **2048** y corte a **10,5 m** (30 % de los 35 m); mismo filtro suave y misma distancia de 35 m.
- Las hojas en la sombra leen la textura **un nivel de mip más pequeño**. El "afilado" del contorno sigue a ese nivel, así que la hoja no adelgaza.
- El filtro de vista y por zona de la ronda 21 sigue funcionando con el corte nuevo (lo comprueba el worldtest).

### 3.7 La prueba del teléfono tiene dos A/B nuevos (`phone_benchmark.gd`)

En el bosque:

- **"ronda 22: mapa de sombras 4096 como antes (ahora 2048)"**: vuelve un momento al mapa y corte anteriores;
- **"ronda 22: hojas en la sombra sin la textura reducida"**: vuelve a la lectura anterior de las hojas.

El antiguo "(diagnóstico) mapa de sombras 2048" ya no hace falta, porque 2048 es ahora lo normal.

## 4. Antes / después (PC, software)

### Carga del bosque (`stream_audit`: salto + 60 s a 90 km/h, ida y vuelta)

Las dos primeras columnas son **en la misma máquina** (la comparación justa). La última es la pasada final con todos los cambios, hecha otro día en una máquina de pruebas **más rápida** (el salto tardó 23 s en vez de 38 s), así que sus números salen más bajos también por eso.

| | Antes | Ahora (misma máquina) | Pasada final (máquina más rápida) |
|---|---|---|---|
| Peor fotograma, ida al bosque | **918 ms** | **26,7 ms** | 16,0 ms |
| Peor fotograma, vuelta | **112,8 ms** | **23,6 ms** | 14,3 ms |
| Fotogramas de más de 50 ms (ida + vuelta) | 2 | **0** | 0 |
| Sectores liberados en un fotograma (máx.) | 17 / 21 | **2 / 2** | 2 / 2 |
| p99 ida / vuelta | 17,25 / 13,0 ms | 14,1 / 11,27 ms | 9,81 / 6,21 ms |
| Mediana ida / vuelta | 3,51 / 4,3 ms | 3,3 / 4,01 ms | 1,81 / 2,13 ms |
| Nodos tras volver | 2762 | 2766 | 2766 |
| Papelera al final | — | 0 | 0 |
| Paso de física más lento | (1297 ms al quitar la pausa) | 5,4 / 8,5 ms | 5,3 / 5,5 ms |

### Sombra, sitio del bosque (camión parado, viento congelado)

| | Antes (4096, corte 17,5 m) | Ahora (2048, corte 10,5 m, hojas mip+1) |
|---|---|---|
| Fotograma (software), vista 1, 11:00 | 6417 ms | **5282 ms (−18 %)** |
| Fotograma (software), vista 2, 16:00 | 6246 ms | **5328 ms (−15 %)** |
| Brillo medio de la imagen (R, G, B), vista 1 | 58,8 / 70,4 / 51,9 | 58,4 / 70,0 / 51,7 |
| Diferencia media de píxeles | — | 0,67 / 255 (vista 1), 0,33 / 255 (vista 2) |
| Triángulos en la sombra | 156 538 / 131 915 | 166 779 / 162 728 |

- Hay algunos triángulos más en la sombra porque, con el corte más cerca, algunos árboles caen en las dos zonas. En un móvil, lo caro es rellenar el mapa (4 veces menos ahora), no los triángulos. Pero **eso hay que confirmarlo en el Infinix**.
- El software del PC no se comporta como una GPU Mali. Esta comparación solo dice que **no va peor y que la imagen es la misma**.

## 5. Capturas (antes arriba, ahora abajo)

En `capturas_2026-12-22/`:

- `sombras_antes_despues_1_mediodia.jpg`: cámara de persecución, 11:00.
- `sombras_antes_despues_2_tarde.jpg`: el camión mirando al otro lado, 16:00 (el sol por el otro lado).
- Sueltas: `sombra_1_mediodia_antes/ahora.jpg`, `sombra_2_tarde_antes/ahora.jpg`.

![mediodía](capturas_2026-12-22/sombras_antes_despues_1_mediodia.jpg)
![tarde](capturas_2026-12-22/sombras_antes_despues_2_tarde.jpg)

La sombra del camión, la de los árboles sobre la carretera y el césped, el verde del bosque y la luz se ven igual. No hay bosque plano ni pálido.

## 6. Archivos modificados

| Archivo | Qué |
|---|---|
| `scripts/world/world_drive.gd` | 3 fotogramas de física bajo la pantalla de carga; el camión se coloca antes |
| `scripts/world/master_sector/master_sector_region.gd` | liberar 2 sectores por fotograma + papelera con tope de tiempo; empezar 2 sectores por fotograma; trabajos de terreno más pequeños; alturas de colisión en el hilo de fondo |
| `scripts/world/master_sector/master_tile_terrain.gd` | alturas de la colisión calculadas en el hilo de fondo |
| `scripts/world/master_sector/master_vegetation.gd` | al liberar un sector lejano no se rehacen los anillos de árboles |
| `scripts/world/road_builder.gd` | tramos de viaducto de 160 m; guardarraíles en un paso propio |
| `scripts/graphics_settings.gd` | mapa de sombras 2048, corte a 10,5 m; A/B del mapa anterior |
| `materials/world/foliage_shadow.gdshader` | hojas en la sombra: textura un mip más pequeña |
| `scripts/world/master_sector/veg_library.gd` | interruptor de ese mip (para la prueba del teléfono) |
| `scripts/world/phone_benchmark.gd` | A/B nuevos: "mapa 4096 como antes" y "hojas sin textura reducida" |
| `scripts/world/swiss_world_test.gd` | `stream_audit`, comprobación nueva de liberación por fotograma, diagnóstico del teletransporte, A/B de sombras en `shadow_audit` |

No he tocado nada de: `scenes/`, física del camión, dirección, frenos, transmisión, controles, cámara, HUD, minimapa, audio, tiempo, edificios, mapa ni assets.

## 7. Qué hay que medir en el Infinix (lo que falta)

1. Instala la APK nueva (enlace abajo).
2. **Tirones al cargar:**
   - usa el teletransporte al bosque (o a cualquier sitio) varias veces y conduce 1–2 minutos por bosque denso;
   - dime si todavía notas el parón de ~1 s al terminar la carga o al entrar en el bosque.
3. **PRUEBA DE RENDIMIENTO:**
   - abre **Menú → PRUEBA DE RENDIMIENTO…**;
   - haz **PRUEBA RÁPIDA** con el móvil frío y después **CON CALENTAMIENTO**;
   - pulsa **COMPARTIR INFORME COMPLETO** (o COPIAR) y pásamelo.
4. En el bosque, lo importante es comparar:
   - **"todo como está"** contra **"ronda 22: mapa de sombras 4096 como antes"**: es la ganancia real del mapa 2048 en tu GPU (GPU ms, FPS, 1 % bajo);
   - **"ronda 22: hojas en la sombra sin la textura reducida"**: cuánto aporta el cambio de las hojas;
   - **"sin sombra del sol"** y **"sin la sombra de las hojas"**: cuánto cuesta todavía la sombra;
   - la lista de **"Tirones"** al final: si aún sale algún fotograma lento al cargar, dirá qué hacía el juego en ese momento.
5. **Mira también la sombra junto al camión y en la cuneta**, sobre todo entre 10 y 35 m. Si notas que se ve más borrosa o "en cuadros" que antes, dímelo: se puede subir solo la zona lejana.

Hasta tener esos números **no puedo decir que el móvil vaya más rápido ni a cuántos FPS**.

## 8. Pruebas

| Prueba | Resultado |
|---|---|
| worldtest (mundo, carga, teletransporte, sombras, árboles…) | **95/95** ✅ (1 nueva) |
| drivetest (conducción) | **199/199** ✅ |
| viewtest (vista, con ventana) | **89/89** ✅ |
| stream_audit (carga del bosque, ida y vuelta) | ver apartado 4 |
| shadow_audit (sombra antes/ahora, 2 vistas) | imagen igual (diferencia media < 1/255) |

## 9. APK

APK ARM64 (debug), compilada por CI (run 49382959365, todo en verde):

https://github.com/hisokauwu/hisokauwu/actions/runs/49382959365/artifacts/16806815613
