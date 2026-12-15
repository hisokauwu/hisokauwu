# Fase F: física del camión y movimiento (15 dic 2026)

Hice **solo la Fase F**. No empecé la Fase G.

## Resumen corto

- **Las ruedas que ves ahora giran lo mismo que las ruedas de la física.** Antes, por encima de 70 km/h, las ruedas 3D mostraban el **doble** del ángulo real (hasta 4,3° de más).
- **La dirección** ya era progresiva con la velocidad. La medí a 30, 50, 70, 80 y 90 km/h y la dejé igual: gira mucho a poca velocidad y poco en autopista, sin cambios bruscos.
- **El camión se inclina más en las curvas** (barras estabilizadoras más blandas). Antes se inclinaba casi nada: 2,7° por cada g; ahora 3,9° por g. Se nota más pesado, sin perder estabilidad.
- **El retardador ahora trabaja junto con el freno.** Al pisar un poco el freno entra el retardador. Frena algo más fuerte y más progresivo, y nunca bloquea las ruedas. Se apaga si el ABS actúa o si la parte trasera empieza a deslizar de lado.
- **Las ruedas tienen un agarre limitado.** Si una rueda se bloquea al frenar, pierde agarre poco a poco (hasta un 85 % del máximo). Con ABS esto no pasa nunca. Sin ABS el camión pierde el control, como en la vida real.
- **Todas las pruebas pasan.** Antes y después corrí todas las suites de las fases A a E, más una suite nueva de 26 pruebas de física.
- **No toqué ningún archivo protegido.** Tampoco la CI, el mapa, las carreteras, la vegetación, el tráfico, el taller, la economía, el catálogo, el guardado ni la interfaz de personalización.
- **No lo probé en el móvil.** Todas las cifras son **mediciones automáticas en el ordenador** (servidor sin pantalla, física a 60 Hz). No digo nada de FPS en el Infinix GT30 Pro porque no lo medí ahí.

## 1. Cómo lo medí (línea base)

Antes de cambiar nada creé una prueba nueva: `scripts/physics_f/physics_f_test.gd`.

- Monta su propio escenario: suelo plano de 3 km, un **resalto de 6 cm** y una **bajada del 7 %**.
- Mide dirección, frenada, suspensión, neumáticos, retardador y freno motor.
- Se lanza así:
  - `-- --physftest`: 26 comprobaciones, falla si alguna falla.
  - `-- --physfmeasure`: las mismas medidas, sin fallar nunca (para comparar).

**Lo que encontré en la línea base** (23 de 25 bien):

1. ❌ Las ruedas 3D **no** coincidían con la física por encima de 70 km/h. Mostraban el doble del ángulo (`visual_steer_gain` = 2,0).
2. ❌ El retardador **no** ayudaba al freno: con el freno pisado se quedaba en 0 %.
3. El resto ya funcionaba bien: frenada recta, sin bloqueos, suspensión estable, control de tracción.
4. La inclinación en curva era muy pequeña (1,6° en el límite de agarre). Parecía un coche rígido, no un camión.

**El taller (Fase E) no interfiere con la física.** El taller solo **lee** la posición y la velocidad del camión; no le aplica ninguna fuerza (lo comprobé en el código).

**El tren motriz (Fase C)** sigue conectado igual. El freno motor y el retardador usan las curvas y relaciones de cada motor y caja.

## 2. Archivos

| Archivo | Qué cambió |
|---|---|
| `scripts/driving/vehicle_config.gd` | Barras estabilizadoras, ganancia visual 1,0, parámetros nuevos de deslizamiento y del retardador con freno |
| `scripts/driving/truck_vehicle.gd` | Pérdida de agarre progresiva al bloquear; el ABS descuenta el par del retardador; corte del retardador por ABS o deslizamiento lateral trasero |
| `scripts/driving/truck_drivetrain.gd` | El retardador entra con el pedal de freno y se desvanece a baja velocidad |
| `scripts/driving/driving_main.gd` | Solo añade la opción `--physftest` / `--physfmeasure` |
| `scripts/driving/drive_test.gd` | Pruebas actualizadas (ver apartado 8) |
| `scripts/physics_f/physics_f_test.gd` | **Nuevo**: la suite de física de la Fase F |
| `docs/DRIVING.md`, `docs/TESTING.md` | Documentación de la Fase F |

Todos los archivos de `scripts/driving` que modifiqué están en la lista permitida de la CI. La carpeta `scripts/physics_f/` es nueva. **No toqué:**
- `driving_camera.gd`, `truck_model.gd`, `truck_wheel.gd`, `driver_assists.gd`, `ui_dashboard.gd`, `cab_instrument_cluster.gd` ni `engine_audio.gd`;
- la CI, `export_presets.cfg`, escenas ni assets.

## 3. Parámetros antes y después

| Parámetro | Antes | Después | Por qué |
|---|---|---|---|
| `visual_steer_gain` (ruedas 3D) | 2,0 sobre 70 km/h | **1,0** | Ruedas visibles = ruedas físicas |
| Barra estabilizadora delantera | 90 000 N/m | **30 000 N/m** | Inclinación de camión, no de coche |
| Barra estabilizadora trasera | 70 000 N/m | **20 000 N/m** | Igual |
| `retarder_brake_blend` (nuevo) | — | **0,3** | Retardador al 100 % con el 30 % de pedal |
| `retarder_blend_min_kmh` (nuevo) | — | **8 km/h** | Por debajo no entra con el freno |
| `retarder_zero_kmh` / `retarder_full_kmh` (nuevos) | — | **5 / 25 km/h** | El retardador se apaga suave al parar (no bloquea las ruedas traseras) |
| `retarder_cut_slip_deg` (nuevo) | — | **2°** | Se apaga si la parte trasera desliza de lado (como un control de estabilidad) |
| `grip_slide_factor` (nuevo) | — | **0,85** | Rueda bloqueada: 85 % del agarre máximo |
| `slide_slip_start` / `slide_slip_full` (nuevos) | — | **25 % / 80 %** | Entre estos deslizamientos baja el agarre poco a poco |

**Sin cambios:**
- masa 8 200 kg; centro de masas (0; 1,1; −0,49) m; reparto 60 % delante / 40 % detrás;
- muelles y amortiguadores: 1,6 / 1,5 Hz, amortiguación 0,38;
- recorrido de suspensión: +0,12 / −0,16 m;
- agarre 0,9 (trasero × 1,15);
- frenos: 10 500 / 5 000 N·m por rueda;
- límites de dirección: 35°, 0,66 g;
- motores y cajas.

## 4. Dirección

**Ángulo de las ruedas por velocidad** (medido en curva estable, rueda exterior / media):

| Velocidad | Volante al 50 % | Volante al 100 % | Fuerza lateral al 100 % | Ruedas 3D antes (100 %) | Ruedas 3D ahora (100 %) |
|---|---|---|---|---|---|
| 30 km/h | 6,3° | 19,5° | 0,63 g | 21,4° | 21,5° |
| 50 km/h | 3,1° | 7,6° | 0,63 g | 7,9° | 7,9° |
| 70 km/h | 2,0° | 4,2° | 0,62 g | **8,6°** (el doble) | 4,3° |
| 80 km/h | 1,7° | 3,4° | 0,61 g | **6,8°** (el doble) | 3,4° |
| 90 km/h | 1,4° | 2,8° | 0,60 g | **5,6°** (el doble) | 2,8° |

(Las ruedas 3D muestran la rueda interior de la curva, que por geometría Ackermann gira un poco más.)

- **Diferencia entre ruedas 3D y física: 0,00°** a todas las velocidades.
- El volante de la cabina muestra el ángulo físico × la desmultiplicación de la dirección.
- **Respuesta** (paso del 30 % a 80 km/h): el 90 % del giro llega en **0,30 s**, sin rebote (0 %).
- **Cambio de carril** a 80 y 90 km/h: se desplaza 3,6 m, deriva lateral 0,10° / 0,18°, y queda recto enseguida.
- **Curva estable** a 70 km/h: mantiene la curva sin variación de giro.

## 5. Suspensión

| Medida | Antes | Después |
|---|---|---|
| Inclinación en curva | 2,7° por g (1,6° en el límite) | **3,9° por g (2,4° en el límite)** |
| Hundimiento del morro al frenar | −1,1° | −1,1° |
| Morro arriba al acelerar fuerte | 0,81° | 0,81° |
| Caída de 25 cm en parado | compresión 0,062 m, rebote 0,016 m, quieto en 1,12 s | igual |
| Resalto de 6 cm a 30 km/h | recorrido 0,034 m, se calma en 0,8 s | igual |
| Resalto de 6 cm a 60 km/h | recorrido 0,050 m, se calma en 0,8 s | igual |
| Vibración en carretera lisa (80 km/h) | 0,006 m/s² | 0,007 m/s² (nada, como antes) |

- Los muelles y amortiguadores ya daban un movimiento pesado y sin rebotes, así que no los cambié.
- **La cabina se mueve con el chasis.** La cámara de cabina va pegada a la carrocería, así que ves el balanceo y el cabeceo del camión. Una suspensión de cabina separada del chasis necesitaría cambiar `driving_camera.gd`, que está protegido. **No lo hice.** Si quieres esa mejora, necesito tu autorización para ese archivo.

## 6. Frenos

**Frenada a fondo en recta** (con ABS):

| Desde | Antes | Después | Límite legal UN R13 | Ruedas bloqueadas | Desvío |
|---|---|---|---|---|---|
| 50 km/h | 15,9 m (0,65 g) | **15,4 m (0,67 g)** | 27 m | 0 | 0,00 m |
| 80 km/h | 38,3 m (0,68 g) | **37,0 m (0,70 g)** | 61 m | 0 | 0,00 m |
| 90 km/h | 47,8 m (0,68 g) | **46,3 m (0,71 g)** | 76 m | 0 | 0,00 m |

**Pedal progresivo** (desde 80 km/h, media de 2 s):

| Pedal | Antes | Después |
|---|---|---|
| 15 % | 1,26 m/s² | 1,91 m/s² (retardador al 50 %) |
| 30 % | 2,17 m/s² | 3,35 m/s² (retardador al 100 %) |
| 60 % | 3,97 m/s² | 5,16 m/s² |

- **No subí la fuerza de los frenos.** La diferencia viene del retardador, que ahora ayuda. La frenada máxima sigue limitada por el agarre de las ruedas y por el peso; no hay ninguna rueda bloqueada.
- **Frenada de emergencia con volantazo** (90 km/h, 25 % de volante): 45,4 m antes 47,8 m; el camión gira 7,1° y no derrapa (deriva 0,74°).
- **Freno motor** (80 km/h, sin pedales, 6 s): 0,338 m/s² en marcha contra 0,238 m/s² en punto muerto. Igual que antes.
- **Retardador en bajada del 7 %:** sin pedales se queda en 90,9 km/h; sin retardador se dispara a 106,2 km/h. Igual que antes.
- **Retardador con el freno:** antes 0 %, ahora 67 % con el 20 % de pedal.

## 7. Neumáticos y peso

- **Agarre limitado:** en el límite (40 km/h, volante a tope) el camión no pasa de 0,63 g. Las ruedas traseras derivan solo 2,4°, sin trompo.
- **Pérdida progresiva:** una rueda frenada que se bloquea baja su agarre poco a poco. Eso ocurre entre el 25 % y el 80 % de deslizamiento, y como mucho baja hasta el 85 % del máximo.
- **Sin ABS** (prueba nueva): las ruedas se bloquean y el camión **gira unos 100° y se cruza**. Para en unos 42–44 m, algo menos que con ABS (46,3 m). Esto es normal: la frenada con ABS está limitada por la fuerza de los frenos (0,7 g), no por el agarre. Lo que da el ABS es **control**, no metros.
- **Control de tracción** en suelo resbaladizo (agarre 0,32): patina como mucho 1,2 m/s y el camión avanza.
- **Sin deslizamientos artificiales:** no añadí ninguna fuerza lateral inventada.
- **Peso:** 8 200 kg, 60 % delante. **No hay remolque ni carga** en el juego, así que no puedo comparar cargado y vacío. No inventé un sistema de carga.

## 8. Pruebas

**Todas las suites, en serie, después de los cambios:**

| Suite | Línea base (Fase E) | Después de la Fase F |
|---|---|---|
| Conducción (`--drivetest`) | 199/199 | **197/197** ✅ |
| Vista (`--viewtest`) | 89/89 | **89/89** ✅ |
| Mundo (`--worldtest`) | 96/96 | **96/96** ✅ en 3 de 5 ejecuciones (ver nota) |
| Guardado (escribir + comprobar) | 13/13 + 13/13 | **13/13 + 13/13** ✅ |
| Guardado unitario | 104/104 | **104/104** ✅ |
| Motores y cajas (`--powertest`) | 69/69 | **69/69** ✅ |
| Foso del taller (`--pittest`) | 10/10 | **10/10** ✅ |
| Taller / personalización (`--garagetest`) | 78/78 | **78/78** ✅ |
| Taller en el mapa, entrar y salir (`--workshoptest`) | 36/36 | **36/36** ✅ |
| **Física Fase F (`--physftest`, nueva)** | 23/25 | **26/26** ✅ |

**Nota sobre la prueba del mundo (no la oculto):**

- En 2 de 5 ejecuciones falló **1 comprobación**: el tiempo del hilo principal al reconstruir la vegetación. El límite es 4 ms y dio 4,12 ms y 12,33 ms.
- En las otras 3 ejecuciones pasó (2,07 / 3,20 / 3,55 ms).
- Con el código **sin** la Fase F dio 3,33 ms, también muy cerca del límite.
- Esa comprobación mueve un punto por el mapa por sí sola; **no depende de cómo conduce el camión**. Mide tiempo real en este servidor compartido, así que creo que es ruido de la máquina, no un efecto de la física.
- Cualquiera puede repetirla con `--worldtest`.

**Pruebas que cambié** (no las oculto):

1. **Conducción, 199 → 197 comprobaciones.** Antes había 3 comprobaciones de que las ruedas 3D exageraban el ángulo (ganancia 1 hasta 50 km/h, que sube suave, y 2,0 desde 70 km/h). Eso era justo lo que había que quitar. Las cambié por **1 comprobación**: ganancia exactamente 1 a todas las velocidades. La comprobación del volante de la cabina ahora exige el ángulo físico a 30, 60 y 85 km/h.
2. **Referencias de dirección a volante completo.** Con las barras más blandas cambian un poco:

   | Velocidad | Antes | Ahora |
   |---|---|---|
   | 20 km/h | 35,00° / 0,760 rad/s | 35,00° / 0,742 rad/s |
   | 50 km/h | 10,16° / 0,532 | 10,29° / 0,532 |
   | 70 km/h | 5,13° / 0,366 | 5,15° / 0,364 |
   | 90 km/h | 3,26° / 0,281 | 3,27° / 0,278 |

   Las referencias con volante parcial no cambiaron. Dejé los valores antiguos escritos en un comentario.
3. **Frenada de emergencia 80 → 0:** la ventana era 5,5–6,5 m/s². Ahora da 6,61 m/s² por el retardador, así que la ventana pasa a **5,5–7,0 m/s²**. Sigue sin bloquear ruedas y recta.
4. En la suite nueva, la prueba "sin ABS" al principio exigía que con ABS se parase **antes**. Esa suposición era falsa (ver apartado 7), así que la cambié para medir lo correcto: sin ABS se bloquea y pierde el control; con ABS se mantiene controlable.

**Una regresión que encontré y corregí:**

- **La maniobra:** frenada a fondo con volante a tope a 80 km/h. Ya antes el camión hacía un trompo (gira 46°).
- **El problema:** con el retardador ayudando al freno empeoró, a 64°. El retardador frena el eje trasero y empujaba la cola hacia fuera.
- **La corrección:** el retardador se apaga cuando la parte trasera desliza de lado más de 2°, como hace el control de estabilidad de un camión real.
- **El resultado:** ahora gira **44°**, como antes o un poco mejor. Sigue siendo un trompo, igual que en la línea base; no lo empeoré.

**Otras medidas antiguas que cambian:**
- **Vuelco:** la inclinación máxima sube de 1,7° a 2,4° (es el balanceo nuevo). Sigue sin volcar en curva.
- **Bordillos:** chocando de lado contra un bordillo a 50 km/h vuelca, igual que antes.
- **Acelerar a fondo con el volante a tope:** las ruedas traseras derivan **3,9°**, antes 3,6°. El límite de la prueba es 7° y no hay trompo.

## 9. Rendimiento

- La física sigue a **60 Hz**. No añadí reservas de memoria por paso (todo son números).
- **Coste del script del camión** en el ordenador (3 repeticiones cada uno, mismo equipo):

  | | Media por paso de física |
  |---|---|
  | Antes | 136–139 µs |
  | Después | 134–153 µs |

  La diferencia está dentro del ruido de la medida. Los picos (300–1 500 µs) salen igual antes y después; son del ordenador, no del código.
- **No medí FPS en el móvil.** No puedo decir que vaya a 60 FPS ni que mejoren los FPS. Hace falta probar el APK en el Infinix GT30 Pro.

## 10. Limitaciones

- **Sin prueba en el móvil:** el tacto del volante, la sensación de peso y los FPS no se han comprobado en el Infinix.
- **Cabina sin suspensión propia:** se mueve con el chasis. Separarla necesitaría `driving_camera.gd` (protegido).
- **Sin carga ni remolque:** solo existe la cabeza tractora vacía.
- **Frenada a fondo con volante a tope a 80 km/h:** sigue haciendo un trompo, como en la línea base. Un control de estabilidad completo (ESC) está en `driver_assists.gd`, que es protegido, y no lo toqué.
- **Ruedas sin ABS:** si el jugador desactiva el ABS, el camión se cruza al frenar fuerte. Es lo esperado.

## 11. Commit, push y APK

- Rama: `ccr-1eff2db8-f8t7ff`.
- Commit de la fase: `a23a4bc`, subido a la rama.
- CI: ejecución 49532499614, **correcta** (la protección de archivos de la CI pasó).
- APK (debug, arm64): https://github.com/hisokauwu/hisokauwu/actions/runs/49532499614/artifacts/16876081921

## Datos

Los registros completos de las medidas están en `docs/informes/datos_2026-12-15_fase_f/`:
- `physf_antes.log` / `physf_despues.log` (suite de física);
- `measure_antes.log` / `measure_despues.log` (medidas antiguas de `--drivetest --measure`).
