# Fase F — tercera corrección: capacidad de giro y dirección (15 dic 2026)

Datos y registros: `datos_2026-12-15_fase_f_correccion3/`.

## Resumen corto

- **Causa real (medida, no supuesta):** había dos fallos y un límite físico.
  1. **Una fuerza falsa empujaba el camión hacia fuera de la curva.** La suspensión aplicaba la carga de cada rueda en el eje "arriba" de la cabina. En curva, la cabina se inclina hacia fuera, y parte de esa carga (≈ 0,05 g a 0,8 g) empujaba el camión hacia el exterior. Medido: los neumáticos daban 0,84 g, pero la trayectoria solo 0,79 g.
  2. **El volante táctil daba poco giro hasta el 70 % y luego un salto.** A 90 km/h, con el volante a 25 / 50 / 70 / 85 / 100 % se obtenían 0,18 / 0,34 / 0,46 / 0,74 / 0,79 g. El último 10 % solo llevaba las ruedas delanteras a 11° de deslizamiento, más allá de su pico (~9,5°): más ángulo de rueda, pero no más giro.
  3. **Límite físico (no lo cambié):** con todo el volante, el eje delantero usa el 100 % de su agarre y el trasero solo el ~75 %. Es un tractor con el 60 % del peso delante, así que subvira en el límite. Agarre, curva del neumático, peso, centro de masas, batalla y Ackermann están revisados y no cambian.
- **Arreglo:** la carga de la suspensión ahora va según la normal de la carretera. El rango normal del volante llega a 0,8 g (antes 0,66 g). El extra final es +4° desde el 80 % del volante (antes +8° desde el 70 %). **No añadí fuerzas laterales ni más agarre.**
- **Resultado (medido en el ordenador):**
  - a 90 km/h, 0,24 / 0,47 / 0,61 / 0,72 / 0,84 g (antes 0,18 / 0,34 / 0,46 / 0,74 / 0,79);
  - con todo el volante, radio 74 → 71 m; deslizamiento delantero 11,2° → 8,2° (en el pico); subviraje 8,1° → 5,0°;
  - en las curvas del mapa se necesita menos volante y el camión se desvía menos del centro del carril en las 35 pruebas.
- **Todas las pruebas pasan** (sección 7). **No probado en el móvil** y **no comparado con Truckers of Europe 3**: no tengo ese juego para medirlo.

## 1. Cómo lo investigué

Prueba nueva `--physfmeasure --physfonly=corner`:

- velocidad mantenida 7 s a 30 / 50 / 70 / 80 / 90 / 120 km/h, con el volante fijo al 25 / 50 / 70 / 85 / 100 %;
- se promedian los últimos 2 s;
- para cada eje se mide: deslizamiento, % de agarre usado, reparto de carga, fuerza lateral de los neumáticos y carga mínima de rueda;
- además, rampas del 0 al 100 % del volante en 8 s a 70 y 90 km/h.

Revisé toda la cadena:

| Pieza | Qué encontré |
|---|---|
| Entrada (volante táctil → `vehicle_input` → camión) | Pasa el valor tal cual. Ninguna ayuda toca la dirección (`driver_assists` no tiene código de dirección). |
| Ángulo máximo | 35° parado. A velocidad, el límite es `atan(L·a/v²)` más el subviraje esperado, con `a` = `max_lateral_g`. Con 0,66 g, el 70 % del volante solo pedía 0,46 g. |
| Saturación | Al 100 %, el extra de +8° llevaba la rueda delantera a 11° de deslizamiento, pasado el pico (~9,5°). |
| Agarre delantero y trasero | Delante 0,9; detrás 0,9 × 1,15 (ruedas gemelas, menos carga por rueda). Al límite: delante 100 %, detrás 75 %. |
| Reparto de peso y centro de masas | 60 % delante (4.958 / 3.242 kg), sin cambio en curva (60–61 %). Centro de masas (0; 1,1; −0,49). |
| Batalla y ejes | 3,642 m; vías 2,049 / 1,794 m. Ackermann correcto (interior > exterior; rueda 3D = física, 0,00°). |
| Fuerzas laterales | Fuerza de los neumáticos 0,84 g frente a trayectoria 0,79 g. La diferencia venía de la suspensión aplicada inclinada: **esta es la causa 1**. |

## 2. Cambios

| Archivo | Cambio |
|---|---|
| `scripts/driving/vehicle_config.gd` | `load_along_ground_normal = true` (nuevo); `max_lateral_g` 0,66 → 0,8; `steer_overlimit_from` 0,7 → 0,8; `steer_overlimit_deg` 8 → 4 |
| `scripts/driving/truck_vehicle.gd` | la fuerza de cada muelle va según la normal del suelo, no según el eje inclinado de la cabina |
| `scripts/physics_f/physics_f_test.gd` | medida nueva `corner` (estable + rampas, por eje) |
| `scripts/driving/drive_test.gd` | valores de referencia y límites nuevos, con los valores antiguos en comentarios (sección 7) |
| `docs/DRIVING.md`, `docs/TESTING.md` | documentación de la ronda y de la prueba nueva |

**Sin cambios:**

- noche, luz ambiente, faros, salpicadero;
- reparto de frenada / EBS, ABS, retardador;
- motor, caja de cambios, economía, guardado, taller, foso, mapa, carreteras, vegetación;
- dimensiones del camión y distancia de cámara.

## 3. Dirección: antes y después (volante fijo, velocidad mantenida)

Formato: ángulo de rueda / aceleración lateral / radio. "Desl. del." = deslizamiento de la rueda delantera.

| Velocidad | Volante | Antes | Después |
|---|---|---|---|
| 30 km/h | 50 % | 6,26° / 0,21 g / 34 m | 7,63° / 0,26 g / 28 m |
| 30 km/h | 100 % | 28,1° / 0,73 g / 9 m (desl. del. 9,4°) | 28,3° / 0,77 g / 9 m (8,5°) |
| 50 km/h | 50 % | 3,06° / 0,27 g / 72 m | 3,90° / 0,35 g / 57 m |
| 50 km/h | 100 % | 15,9° / 0,78 g / 24 m (10,3°) | 14,0° / 0,83 g / 23 m (7,9°) |
| 70 km/h | 50 % | 2,02° / 0,33 g / 116 m | 2,68° / 0,43 g / 88 m |
| 70 km/h | 100 % | 12,4° / 0,78 g / 46 m (11,0°) | 9,7° / 0,84 g / 44 m (8,0°) |
| 80 km/h | 50 % | 1,66° / 0,34 g / 146 m | 2,26° / 0,46 g / 109 m |
| 80 km/h | 100 % | 11,5° / 0,78 g / 61 m (11,3°) | 8,6° / 0,84 g / 57 m (8,1°) |
| 90 km/h | 25 % | 0,69° / 0,18 g / 359 m | 0,95° / 0,24 g / 257 m |
| 90 km/h | 50 % | 1,37° / 0,34 g / 184 m | 1,91° / 0,47 g / 134 m |
| 90 km/h | 70 % | 1,93° / 0,46 g / 136 m | 2,69° / 0,61 g / 102 m |
| 90 km/h | 85 % | 4,38° / 0,74 g / 83 m | 3,53° / 0,72 g / 87 m |
| 90 km/h | 100 % | 10,9° / 0,79 g / 74 m (11,2°) | 7,9° / 0,84 g / 71 m (8,2°) |
| 120 km/h | 50 % | 0,90° / 0,34 g / 323 m | 1,34° / 0,49 g / 226 m |
| 120 km/h | 100 % | 10,0° / 0,79 g / 120 m (11,4°) | 6,8° / 0,85 g / 120 m (8,2°) |

**Cómo leer esta tabla:**

- **Ahora el giro crece de forma regular con el volante.** Antes había una zona floja (0–70 %), un salto (70–90 %) y un final inútil.
- **Con todo el volante gira más con menos ángulo de rueda.** Las ruedas quedan en su pico de agarre en vez de pasarse. Por eso el ángulo "baja" (10,9° → 7,9° a 90 km/h), pero el camión gira más (0,79 → 0,84 g).
- **Subviraje** con todo el volante (ángulo de rueda menos ángulo geométrico): 6,8–8,3° → 4,8–6,0°.
- **Al 85 %, a 70–120 km/h, sale un poco menos** (por ejemplo 0,74 → 0,72 g a 90 km/h). El extra ahora empieza en el 80 % y no en el 70 %. A cambio, del 25 al 70 % gira bastante más.
- **Lo que no cambia** (es físico):
  - en el límite, el eje delantero usa el 100 % y el trasero ≤ 76 %;
  - el reparto de carga se queda en el 60–61 % delante;
  - la carga mínima de rueda es ≥ 4,6 kN (ninguna rueda se levanta);
  - la rueda 3D coincide con la física en 0,00°.

**Rampa del 0 al 100 % en 8 s a 70 km/h** (aceleración lateral cada 1 s):

| | 1 s | 2 s | 3 s | 4 s | 5 s | 6 s |
|---|---|---|---|---|---|---|
| Antes | 0,06 g | 0,16 g | 0,24 g | 0,32 g | 0,40 g | 0,49 g |
| Después | 0,08 g | 0,21 g | 0,32 g | 0,42 g | 0,52 g | 0,61 g |

La respuesta es progresiva, sin saltos.

## 4. Curvas reales del mapa (`--curvetest`, 35/35 antes y después)

Formato: distancia máxima al centro del carril / volante usado.

| Curva | Antes | Después |
|---|---|---|
| R 59 m a 70 km/h | 0,94 m / 79 % | 0,87 m / 72 % |
| R 59 m a 80 km/h | 1,83 m / 85 % (invade carril) | 1,57 m / 87 % (invade carril) |
| R 59 m a 90 km/h (necesita 1,07 g: imposible) | 7,2 m | 5,9 m |
| R 59 m, frenando de 90 a 47 km/h al entrar | 0,38 m / 54 % | 0,28 m / 44 % |
| R 100 m a 80 km/h | 0,77 m / 73 % | 0,71 m / 54 % |
| R 100 m a 90 km/h | 1,06 m / 77 % (invade carril) | **0,95 m / 64 % (sigue su carril)** |
| R 100 m a 120 km/h (necesita 1,13 g) | 1,88 m | 1,87 m |
| R 150 m a 90 km/h | 0,72 m / 78 % | 0,67 m / 62 % |
| R 150 m a 120 km/h | 2,25 m / 100 % | 1,98 m / 100 % |
| R 242 m a 120 km/h | 0,84 m / 66 % | 0,77 m / 44 % |
| R 330 m a 120 km/h | 0,64 m / 79 % | 0,60 m / 67 % |

- En **todas** las curvas se necesita menos volante y el camión se aleja igual o menos del centro.
- Las curvas cerradas a velocidad excesiva siguen sin poder tomarse: piden más de 1 g, y un camión real tampoco puede. Ninguna prueba hace trampa para pasarlas.

## 5. Estabilidad

| Prueba | Antes | Después |
|---|---|---|
| Cambio de carril ±22 % a 80 km/h | 3,65 m lateral, deriva 0,10°, se asienta (0,00 °/s) | 5,02 m, 0,10°, se asienta |
| Cambio de carril ±22 % a 90 km/h | 3,55 m, 0,18° | 5,13 m, 0,20°, se asienta |
| Escalón del 30 % a 80 km/h | 90 % del giro en 0,30 s, sin rebote | 0,32 s, sin rebote |
| Curva fija a 70 km/h | constante (variación 0,00 °/s) | constante (0,00 °/s) |
| Frenada de emergencia a 90 + 25 % de volante | 49,4 m, gira 12,5°, deriva 1,27° | 48,8 m, gira 15,0°, deriva 1,38° |
| Frenar al 50 % + todo el volante desde 90 | deslizamiento trasero 4,01° | 3,85° (sin trompo) |
| Cambio de carril a fondo a 80 km/h (`drivetest`) | sin trompo | sin trompo (pasa) |
| Volante a fondo a 90 km/h | deriva 1,41° | 1,40° |

**Ojo:** con la misma cantidad de volante, el cambio de carril es ahora más amplio (3,6 → 5,0 m). Para un carril (3,5–3,75 m) bastará con menos volante que antes.

**Efecto en el frenado.** Viene de la suspensión según la normal: antes, la cabina inclinada hacia delante también empujaba un poco el camión hacia delante.

- Distancias 0–3 % más cortas: 90 → 0 km/h en llano 49,9 → 49,1 m; en el mapa, 88 km/h 48,6 → 47,7 m y bajada 91 km/h 58,5 → 57,3 m.
- El reparto delante sigue en el 72–73 %.
- Ninguna rueda bloqueada y sin necesitar el ABS.
- El camión sigue en su carril (≤ 0,1 m).
- `--braketest` sigue en **179/179**.

## 6. Lo que no he podido hacer

- **No probado en el móvil** (Infinix GT30 Pro). Todo es en el ordenador.
- **No comparado con Truckers of Europe 3.** No puedo medir ese juego, así que no digo que se parezca. Lo que sí digo: la dirección es más directa y progresiva, con los números de arriba.
- **El rendimiento (FPS) no cambia** por esto: es la misma cantidad de cálculo por rueda. No lo he medido en el móvil.

## 7. Pruebas (en el ordenador)

| Suite | Resultado |
|---|---|
| `drivetest` (conducción, dirección, agarre) | **PASS 197/197** |
| `viewtest` (controles táctiles, cámaras, interfaz) | **PASS 89/89** |
| `worldtest` (mapa, noche, luna) | **PASS 96/96** |
| Guardado (escribir / leer) | **PASS 13/13 y 13/13** |
| Guardado unitario | **PASS 104/104** |
| Motor y cajas (`powertest`) | **PASS 69/69** |
| Foso (`pittest`) | **PASS 10/10** |
| Garaje / personalización | **PASS 78/78** |
| Física (`physftest`) | **PASS 27/27** |
| Taller (`workshoptest`) | **PASS 36/36** |
| Frenado en el mapa (`braketest`) | **PASS 179/179** |
| Curvas del mapa (`curvetest`) | **PASS 35/35** |
| Medidas (`--measure`) | completada; vuelco contra bordillo igual que antes (es una prueba de choque lateral, no de conducción normal) |

**Pruebas que tuve que actualizar (cambio esperado, no error):**

- `drivetest`, "ángulo y giro idénticos a antes": la prueba fija los valores exactos de cada caso, así que tenía que fallar al cambiar la dirección. Puse los valores nuevos y dejé los antiguos en un comentario. Ejemplo a 90 km/h con todo el volante: 12,47° / 0,423 rad/s → 9,49° / 0,436 rad/s.
- `drivetest`, límites de aceleración lateral:
  - el máximo era 0,75–0,85 g; ahora es 0,9 g, el coeficiente de agarre de los neumáticos, que no se puede superar;
  - sin la fuerza falsa hacia fuera, el pico real es 0,86 g en una prueba a 70 km/h;
  - deriva y deslizamiento trasero siguen dentro de sus límites (2,6° y 4,7°).
- `drivetest`, "corrección pequeña" (27° del volante táctil a 80–90 km/h):
  - ahora da 0,10 g (radio ≈ 600 m, curva suave de autovía); antes daba 0,04–0,05 g;
  - el límite pasa de ≤ 0,08 a ≤ 0,12 g.
- `drivetest`, 54° del volante a 90 km/h: ahora da 0,20 g (radio 284 m). El límite superior pasa de 0,2 a 0,25 g.

## 8. Commit, push y APK

- Commit del trabajo: `992b9d5` (rama `ccr-1eff2db8-f8t7ff`). Este informe con el enlace va en un commit aparte, solo de documentación.
- CI: ejecución 49646274445, **éxito**.
- **APK:** https://github.com/hisokauwu/hisokauwu/actions/runs/49646274445/artifacts/16930966611

Comprobación de rutas protegidas: solo cambié archivos permitidos (`truck_vehicle.gd`, `vehicle_config.gd`, `drive_test.gd`) y no protegidos (`physics_f/`, `docs/`). No toqué:

- escenas, assets ni `export_presets.cfg`;
- workflows ni la lista de CI;
- el tamaño del camión.

## 9. Lo que necesito de ti

1. Prueba el APK en curvas de autovía y en rotondas. ¿Gira ya lo suficiente? ¿O ahora es demasiado sensible cerca del centro?
2. Si quieres aún más giro con todo el volante, el siguiente paso sería físico (más agarre delantero o menos peso delante). No lo he hecho porque no está justificado con los datos del camión.

**Me detengo aquí. No empiezo la Fase G sin tu autorización.**
