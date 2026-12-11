# Ronda 21: sombras del bosque y tirones (Android)

Fecha: 21-12-2026 · Rama: `ccr-1eff2db8-f8t7ff`

## 1. Lo más importante, en corto

- ⚠️ **No tengo tu Infinix GT30 Pro.** Todo lo de este informe está medido **en el PC**, con un render por software (llvmpipe). **No puedo decir cuántos FPS ganas en el móvil.** Para saberlo hay que repetir la PRUEBA DE RENDIMIENTO en el teléfono (apartado 7).
- **Encontré un fallo real que hacía que la sombra del sol dibujara de más:**
  - Godot 4.5 calcula la "caja" de cada grupo de árboles incluyendo los huecos vacíos de reserva.
  - Esos huecos estaban en el punto (0, 0, 0) del mundo, así que **cada caja medía unos 10,8 km**.
  - Ni la cámara ni la sombra podían descartar ningún grupo de árboles, aunque estuviera detrás o muy lejos.
  - Ahora los huecos copian un árbol del propio grupo y las cajas miden **2–95 m** (en el nivel de sombra).
- **La sombra de las hojas solo se dibuja donde se puede ver:**
  - Antes, la sombra de cada árbol cercano se dibujaba aunque cayera detrás de la cámara o fuera del tramo de sombra.
  - Ahora el shader lo comprueba para cada árbol y cada tramo de sombra.
  - En el sitio del bosque de la prueba: **116 dibujos de árbol en vez de 350 (−67 %)**.
- **Tirones:** encontré un tirón periódico.
  - El minimapa recalculaba la ruta cada 2 s en el hilo principal: **20–40 ms** cada vez en el PC.
  - Ahora se calcula en otro hilo.
- **La prueba del teléfono ahora apunta los tirones:** cada fotograma de más de 50 ms sale con qué estaba haciendo el juego (carga de sectores, árboles, paisaje lejano, CPU y GPU, memoria).
- **No cambié nada visible.** Las capturas antes y después son iguales píxel a píxel (dentro del ruido normal, apartado 5).
  - Se mantienen igual: árboles, densidad, las 4 filas a cada lado, los bosques de montaña, las distancias, los modelos, las sombras, el mapa, el camión, la cámara, el HUD y el minimapa.
- **Pruebas automáticas:** worldtest **93/93** (4 nuevas), drivetest **199/199**, viewtest **89/89**.

## 2. Qué medí (en el PC) y qué encontré

Lugar: el sitio del bosque de la prueba del teléfono, camión parado, cámara de persecución, 11:00, viento congelado. Son contadores de Godot (triángulos y llamadas de dibujo); no dependen del PC.

| | Cámara: triángulos / dibujos | Sombra del sol: triángulos / dibujos | Tamaño de las cajas de los árboles (nivel de sombra) |
|---|---|---|---|
| Antes (ronda 20) | 1 035 048 / 298 | 178 744 – 189 754 / 60 – 63 | **~10 761 – 10 896 m** |
| Ahora (ronda 21) | **893 170 / 263** | **145 528 – 157 978 / 45 – 48** | **2 – 95 m** |

- **Cámara:** −14 % de triángulos y −35 llamadas de dibujo.
- **Sombra del sol:** −17 a −19 % de triángulos y −15 llamadas de dibujo.
- **Sombra de las hojas:** el número de árboles que se dibujan en la sombra de verdad baja mucho más.
  - Godot no lo cuenta, porque el shader "aplasta" el árbol a un punto y la GPU no pinta nada.
  - Lo cuenta el test:

| Sombra de hojas (175 árboles cercanos en ese sitio) | Tramo 1 (cerca) | Tramo 2 (lejos) | Total |
|---|---|---|---|
| Antes: se dibujaban | 175 | 175 | 350 |
| Ahora: se dibujan | 53 | 63 | **116 (−67 %)** |

> El tiempo de render en el PC **no sirve** para esto: llvmpipe es muy lento y muy ruidoso (2 830 – 3 210 ms por fotograma). Por eso no doy ms del PC como ganancia.

## 3. Cambios de esta ronda

### 3.1 Cajas ajustadas de los grupos de árboles (P1: sombra del sol)

- **Archivo:** `scripts/world/master_sector/master_vegetation.gd`.
- **El fallo:** cada grupo de árboles reserva sitio de 256 en 256. En Godot 4.5, al cargar los datos, la caja del grupo se calcula con **todos** los sitios, también los vacíos (en 0, 0, 0).
- **El arreglo:** los sitios vacíos se rellenan con una copia del primer árbol del grupo.
  - Siguen sin verse, porque Godot solo dibuja los árboles que cuentan.
  - La caja vuelve a ser la del grupo.
- **Qué gana:** la cámara y cada tramo de sombra pueden descartar los grupos que no tocan.
- **Se ve igual:** sí.

### 3.2 La sombra de las hojas solo donde se puede ver (P1 y P2)

- **Archivos:**
  - `scripts/world/shadow_view_cull.gd` (nuevo);
  - `materials/world/foliage.gdshaderinc` (solo la parte de la sombra, `FOLIAGE_SHADOW`);
  - `scripts/world/master_sector/veg_library.gd` y `scripts/world/world_drive.gd` (conexión).
- **Cada fotograma**, el juego manda al shader de sombra:
  - la vista de la cámara (con un margen de 0,1 rad a cada lado y 3 m);
  - la dirección del sol;
  - el tamaño de los dos tramos de sombra.
- **Para cada árbol**, el shader mira si su sombra (la copa y la línea de su sombra hacia el suelo) puede caer dentro de lo que ve la cámara, en ese tramo de sombra.
  - Si no puede, lo aplasta y no se pinta nada: **menos relleno y menos lectura de textura de hojas en la GPU**.
  - Si puede, se dibuja **exactamente igual que antes**.
- **También se salta el viento** de los árboles descartados, para ahorrar cálculo.
- **Qué no cambia:**
  - la distancia de las sombras, la resolución, el número de tramos;
  - los árboles que dan sombra cerca de la carretera (siguen con todo el detalle);
  - los árboles lejanos (siguen con su sombra simulada de siempre).
- **Sin parpadeos:** el margen es amplio y la prueba con el sol bajo (17:30 y 08:00) da la misma imagen.

### 3.3 Tirones: la ruta del minimapa en otro hilo (P3)

- **Archivo:** `scripts/world/world_minimap.gd`.
- **El fallo:** cuando el camión se sale de la ruta (o al teletransportarte), el minimapa recalculaba la ruta cada 2 s **en el hilo principal**. Eso supone buscar la carretera más cercana entre todas y calcular el camino más corto: **20–40 ms** en el PC, y en el móvil probablemente más.
- **El arreglo:** la ruta se calcula en otro hilo, con prioridad alta, y se pone cuando está lista.
  - El test mide **0,03–0,10 ms** en el hilo principal.
  - La ruta llega en **33 ms**.
  - Sin la prioridad alta tardaba 12 s si había muchos sectores cargando, por eso se la di.
- **Lo que ves es igual:** misma ruta y mismo minimapa.

### 3.4 La prueba del teléfono apunta los tirones

- **Archivos:**
  - `scripts/world/phone_benchmark.gd`;
  - `scripts/world/master_sector/master_sector_region.gd` (registro de qué hizo la carga de sectores en cada fotograma).
- **Al final del texto de la prueba** sale: "Tirones (fotogramas de más de 50 ms) en toda la prueba: N. Los peores:". Debajo van los 15 peores. Cada uno dice:
  - en qué parte de la prueba pasó;
  - ms del juego;
  - carga de sectores (liberar, trabajos con su nombre y ms, árboles cercanos, paisaje lejano);
  - CPU de render, GPU y memoria.
- **Con esto sabremos si los tirones de 200–500 ms del móvil vienen de:**
  - la carga;
  - el shader;
  - la memoria;
  - la GPU.

### 3.5 Interruptores A/B en la prueba del bosque

En la parte del bosque, la prueba mide ahora también:

| Nombre en la prueba | Qué hace |
|---|---|
| **ronda 21 desactivada (como la APK anterior)** | apaga 3.1 y 3.2: como la ronda 20 |
| sin cajas ajustadas de los árboles | apaga solo 3.1 |
| sin filtro de vista en la sombra de las hojas | apaga solo 3.2 |
| sin filtro por corte de sombra | deja la vista, pero sin separar los dos tramos |
| (diagnóstico) filtro de sombra duro | sombra sin suavizado: para saber cuánto cuesta el filtro |
| (diagnóstico) mapa de sombras 2048 | mapa de sombras más pequeño: para saber cuánto cuesta la resolución |

Cada uno se apaga, se mide y se vuelve a dejar como estaba. Las dos de "diagnóstico" **no cambian el juego**: solo miden.

## 4. Tirones: qué revisé

Recorrido de 6 km por el bosque, sin ventana, en el PC:

| | Peor fotograma | Fotogramas > 20 ms | p99 |
|---|---|---|---|
| Antes | 38,6 ms | 7 (cada ~480 m, uno cada ~4 s) | — |
| Sin la comprobación de ruta (diagnóstico) | 21,9 ms | 1 | 9,2 ms |
| Ahora (ruta en otro hilo) | 30,2 ms | 2 | 10,8 ms |

- En esos fotogramas la carga de sectores solo gastaba 0,4–2 ms: **no era la carga**.
- El peor que queda (30 ms, a 450 m) no tiene causa clara. Puede ser ruido del PC; la prueba del móvil lo dirá.
- **Revisado y sin cambios:**
  - **Compilación de shaders:** no la he cambiado y en el PC no se puede medir como en el móvil. Si un tirón del móvil es por esto, en la lista saldrá con la carga de sectores casi a 0 y la CPU de render alta.
  - **Carga y descarga de sectores:** el trabajo más largo fue de unos 16 ms (muebles de carretera y puentes), en otro hilo.
  - **Reconstrucción de grupos de árboles:** 0,3–1,8 ms.
  - **Textura de la luz del terreno:** su mapa es pequeño (663 × 595).
  - **Mapa de sombras:** Godot redibuja la sombra del sol en cada fotograma por diseño (no hay caché). Lo que sí se puede es **dibujar menos en ella**, que es lo que hacen 3.1 y 3.2.
  - **Memoria:** sale ahora en cada tirón de la prueba del móvil.
- **No supongo que sea solo calor del móvil:** la nueva lista de tirones dirá qué pasa en cada uno.

## 5. Cambios visibles: ninguno (comparación píxel a píxel)

Mismo sitio, misma hora y viento congelado. "Ruido" es comparar "antes" con otra captura de "antes": es lo que cambia solo, sin tocar nada.

| Vista | Ahora vs antes (media / máx / % píxeles) | Ruido (antes vs antes) |
|---|---|---|
| Persecución 11:00 | 0,01 / 3 / 0,00 % | 0,01 / 3 / 0,00 % |
| Persecución 17:30 (sol bajo) | 0 / 0 / 0 % | 0 / 0 / 0 % |
| Persecución 08:00 (sol bajo) | 0 / 0 / 0 % | 0 / 0 / 0 % |
| Cabina 11:00 | 0,02 / 3 / 0,01 % | 0,02 / 3 / 0,01 % |
| Desde atrás 11:00 (ronda anterior) | 0,01 / 3 / 0,01 % | — |

**"Ahora" es igual que el ruido:** no hay ningún cambio que se vea.

Para comprobar que el shader de verdad recibe los datos, hice pruebas de diagnóstico (no van en el juego):

- "quitar todas" da la misma imagen que apagar la sombra de las hojas;
- quitar solo el tramo 1 borra las sombras cercanas (11,6 % de píxeles);
- quitar solo el tramo 2 borra las lejanas (2,6 %).

### Capturas (`docs/informes/capturas_2026-12-21/`)

| Archivo | Qué es |
|---|---|
| `01_bosque_11h_antes.png` / `02_bosque_11h_ahora.png` | bosque, 11:00, antes / ahora |
| `03_bosque_11h_diferencia_x8.png` | diferencia ×8 (negra = igual) |
| `04_bosque_1730_antes.png` / `05_bosque_1730_ahora.png` | sol bajo, 17:30 |
| `06_bosque_08h_ahora.png` | sol bajo, 08:00 |
| `07_cabina_11h_antes.png` / `08_cabina_11h_ahora.png` / `09_…diferencia_x8.png` | vista de cabina |
| `10_prueba_sin_sombra_de_hojas.png` / `11_prueba_shader_quita_todas.png` | diagnóstico: son iguales, así que el shader lee los datos |
| `12_…tramo1…` / `13_…tramo2…` | diagnóstico: el shader distingue los dos tramos de sombra |

## 6. Archivos modificados

| Archivo | Cambio |
|---|---|
| `scripts/world/master_sector/master_vegetation.gd` | huecos de reserva con copia de un árbol (cajas ajustadas); interruptor A/B |
| `scripts/world/shadow_view_cull.gd` (**nuevo**) | manda vista, sol y tramos de sombra al shader; interruptores A/B |
| `materials/world/foliage.gdshaderinc` | solo en la sombra de las hojas: descarta árboles cuya sombra no se ve |
| `scripts/world/master_sector/veg_library.gd` | registra los datos globales del shader |
| `scripts/world/world_drive.gd` | crea el nodo `ShadowViewCull` junto al sol |
| `scripts/world/world_minimap.gd` | ruta recalculada en otro hilo (prioridad alta) |
| `scripts/world/master_sector/master_sector_region.gd` | registro por fotograma de la carga de sectores |
| `scripts/world/phone_benchmark.gd` | lista de tirones con causa; nuevas pruebas A/B del bosque |
| `scripts/world/swiss_world_test.gd` | 4 tests nuevos; prueba de sombras con capturas (`--mtonly=shadow_audit`) |

**No he tocado:** el mapa, el terreno, los modelos, la densidad, la colocación, las distancias, `scenes/`, la física, la cámara, los controles, el HUD, `project.godot`, `export_presets.cfg`.

## 7. Qué hay que medir en el Infinix (lo que falta)

1. Instala la APK nueva (enlace abajo).
2. Abre **Menú → PRUEBA DE RENDIMIENTO…**.
3. Haz primero **PRUEBA RÁPIDA (≈3 MIN)** con el móvil frío.
4. Después haz **CON CALENTAMIENTO (≈12 MIN)**.
5. Pulsa **COPIAR** y pégame los dos textos.

En el bosque, compara:

- **"todo como está"** contra **"ronda 21 desactivada (como la APK anterior)"**: es la ganancia real de esta ronda en tu móvil (GPU ms, FPS, 1 % bajo, p95, p99, peor fotograma);
- **"sin cajas ajustadas…"**, **"sin filtro de vista…"** y **"sin filtro por corte…"**: cuánto aporta cada parte;
- **"sin sombra del sol"** y **"sin la sombra de las hojas"**: cuánto cuesta todavía la sombra;
- **"(diagnóstico) filtro de sombra duro"** y **"mapa de sombras 2048"**: qué parte del coste de la sombra es el suavizado y la resolución. Con esto decidimos el siguiente paso sin tocar el aspecto.
- Al final, la lista de **"Tirones"**: dirá qué hacía el juego en cada fotograma lento.

Hasta tener esos números **no puedo decir que el móvil vaya más rápido**. Lo único seguro es que ahora se dibuja bastante menos en la sombra y en la cámara, y la imagen es igual.

## 8. Pruebas

| Prueba | Resultado |
|---|---|
| worldtest (mundo) | **93/93** ✅ (4 nuevas: cajas ajustadas, filtro de sombra por vista y tramo, ruta en otro hilo, lista de tirones + A/B) |
| drivetest (conducción) | **199/199** ✅ |
| viewtest (vistas, con ventana) | **89/89** ✅ |
| Prueba de sombras con capturas | imágenes iguales (apartado 5) |

## 9. APK

APK de esta ronda (CI correcto, run 48796768708): https://github.com/hisokauwu/hisokauwu/actions/runs/48796768708/artifacts/16527928973
