# Fase F — ronda de corrección: dirección, tamaño del camión y noche (15 dic 2026)

Hice **solo esta ronda de corrección**. **No empecé la Fase G.**

## Resumen corto

- **Dirección: encontré la causa y la corregí.** A velocidad, el volante al máximo tenía un **tope** que dejaba las ruedas **por debajo del ángulo que la propia curva necesita**. Ahora el último 30 % del volante pasa ese tope (hasta 8° más), así que el camión siempre puede girar más; si vas demasiado rápido, **se abre de la curva** (subviraje), como un camión real, en vez de "bloquearse".
- **Tamaño del camión: no lo cambié.** El modelo ya está a **escala real** (4,05 m de alto, 6,18 m de largo, 2,5 m de ancho). Agrandarlo **rompe el foso del taller** por encima de un 7 % y obliga a tocar un archivo protegido. Te explico los números y **te pido permiso** abajo. **La cámara no la toqué.**
- **Noche: más visible, sin convertirla en día.** Luces de cruce y luces largas con alcance distinto (85 m y 190 m), líneas de la carretera que brillan con los faros, más luz ambiente de luna, y una luz tenue en la cabina.
- **Todas las pruebas pasan** (fases A–F + pruebas nuevas). **No lo probé en el móvil**: no digo nada de FPS.
- **No recibí ningún vídeo.** En el entorno no había ningún vídeo, así que trabajé con mediciones, no con el vídeo.
- **No comparo con Truckers of Europe 3**: no hice ninguna comparación real con ese juego.

## 1. Dirección

### 1.1 Toda la cadena, revisada

| Paso | Resultado |
|---|---|
| Volante táctil (`ui_steering_wheel.gd`) | Llega a 1,0 al girarlo del todo. Bien. |
| Entrada (`vehicle_input.gd`) | Pasa el valor tal cual. Bien. |
| **Tope por velocidad** (`truck_vehicle.gd`, `steer_normal_max`) | **AQUÍ estaba el problema.** |
| Ackermann | Correcto (rueda interior gira más). |
| Ruedas 3D | Muestran exactamente el ángulo de la física (diferencia 0,00°). |
| Neumático (fuerza lateral) | Pico de agarre ≈ 0,8 g, ángulo de pico ≈ 9,6°. |

**La causa:** al girar del todo, el ángulo máximo se calculaba para no pasar de **0,66 g** de aceleración lateral. En las curvas cerradas del mapa, ese tope queda **por debajo del ángulo geométrico de la curva**.

Ejemplo medido en una curva real del mapa (R 59 m, carretera secundaria) a 80 km/h:

- La curva necesita **3,51°** solo por geometría (sin contar el deslizamiento del neumático).
- El volante al máximo daba **3,38°**, durante **5 segundos** seguidos.
- Resultado: el camión **salió 6,1 m** del centro del carril.

Además, **muchas curvas del mapa son físicamente imposibles a la velocidad límite** (medido en todo el mapa, curvas de 10 m o más):

| Tipo | Límite | Curvas | Radio mínimo | Necesitan más de 0,45 g al límite |
|---|---|---|---|---|
| Autopista | 90 km/h | 366 | 25 m | 79 |
| Principal | 90 km/h | 551 | 9 m | 150 |
| Secundaria | 60 km/h | 3.377 | 6 m | 200 |
| Rural | 60 km/h | 31 | 25 m | 4 |

En esas curvas hay que frenar antes, como con un camión de verdad.

### 1.2 La corrección

- Por debajo del **70 %** del volante: **nada cambia**.
- Del 70 % al 100 %: el ángulo **sube suavemente** hasta **8° más** que el tope antiguo (nunca más de 35°).
- 8° es aproximadamente el ángulo de pico del neumático: con el volante al máximo usas **todo el agarre**; más allá, el camión **subvira** (se abre), no gira de golpe ni hace trompo.
- Archivos: `truck_vehicle.gd` (`steer_target`), `vehicle_config.gd` (`steer_overlimit_deg` = 8, `steer_overlimit_from` = 0,7).

### 1.3 Medidas antes → después

**Curvas reales del mapa** (prueba nueva `--curvetest`, mismo conductor automático, mismas velocidades):

| Curva / velocidad | Ruedas máx. | Tiempo con volante al máximo | Fuera del centro del carril |
|---|---|---|---|
| R 59 m a 80 km/h | 3,38° → **4,79°** | 5,0 s → **0 s** | 6,1 m → **1,8 m** |
| R 59 m a 90 km/h | 24,5°* → 11,1° | 4,0 s → 1,2 s | 16,0 m → 7,2 m |
| R 100 m a 120 km/h | 2,07° → **3,55°** | 2,7 s → **0 s** | 2,7 m → 1,9 m |
| R 150 m a 120 km/h | 1,78° → **4,37°** | 4,2 s → **0 s** | 3,3 m → 2,3 m |
| R 242 m a 120 km/h | 1,21° → 1,21° | 0 s | 0,8 m → 0,8 m (sigue el carril) |

\* *antes, a 90 km/h, el camión ya se había salido y las ruedas giraron a tope cuando ya iba por fuera.*

- Hasta 0,45 g (curvas razonables): el camión **sigue el carril** en todas (menos de 1 m del centro).
- Frenando desde 90 km/h antes de la curva: **sigue el carril** en todas las curvas, antes y después.
- Resultado: **antes 2 fallos de 28 → después 0 de 28**.

**Volante al máximo en recta larga** (prueba `--physftest`, ángulo de las ruedas / aceleración lateral):

| Velocidad | Antes | Después |
|---|---|---|
| 30 km/h | 19,5° | 28,1° (0,73 g) |
| 50 km/h | 7,6° | 15,9° (0,78 g) |
| 70 km/h | 4,2° | 12,4° (0,78 g) |
| 80 km/h | 3,4° | 11,5° (0,78 g) |
| 90 km/h | 2,8° | 10,9° (0,79 g, deslizamiento del chasis 1,4°) |

Con medio volante (50 %) **no cambia nada** (por ejemplo 90 km/h: 1,37°).

**Estabilidad** (no vuelca ni hace trompo):

- Maniobra en escalón y "fishhook" a 50–90 km/h: inclinación máx. **3,2°**, carga mínima de rueda **5,4 kN** (lejos del vuelco).
- Frenada a fondo con volante al 100 % a 80 km/h: deslizamiento 5,6° (un trompo eran 37°).
- Las ruedas 3D siguen mostrando el ángulo exacto de la física.

### 1.4 Pruebas que ajusté (con explicación en el código)

Estas pruebas exigían "volante al máximo = límite de 0,66–0,72 g". **Eso era precisamente el bloqueo** que pediste quitar, así que las cambié, dejando escrito el valor antiguo:

- Referencias de volante al máximo a 50/70/90 km/h: valores nuevos.
- Límite de aceleración lateral con volante al máximo: 0,72–0,75 g → **0,85 g** (pico del neumático).
- Deslizamiento trasero en cambio de carril y giro con volante al máximo: < 3–4° → **< 6°**, sin trompo, se estabiliza.
- Frenada a fondo con 100 % de volante: < 5° → **< 7°**.
- Fase F: 90 km/h volante máximo 0,45–0,75 g → **0,45–0,85 g**, y ahora también comprueba que no derrapa (< 3°).

## 2. Tamaño del camión (NO cambiado — te pido permiso)

### 2.1 Medidas actuales (`--sizemeasure`)

| Medida | Valor |
|---|---|
| Escala del modelo | 0,0744 (ajustada para que el neumático mida 0,52 m de radio) |
| Largo | 6,18 m |
| Alto | 4,05 m |
| Ancho carrocería | 2,43–2,50 m (3,12 m con espejos) |
| Distancia entre ejes | 3,642 m |
| Vía delantera / trasera | 2,049 m / 1,794 m |
| Colisión cabina | caja 2,5 × 2,5 × 2,2 m |
| Colisión chasis | caja 1,2 × 0,65 × 5,85 m |
| Cámara exterior | 8 m detrás, 2,7 m de altura, FOV 60° (**sin tocar**) |
| En pantalla (vista exterior, parado, 16:9) | ~87 % del alto, ~46 % del ancho (~37 % en un móvil 20:9) |

Un Scania real de este tipo mide unos 3,9–4,0 m de alto, 2,5 m de ancho y 3,7 m entre ejes. **Ya está a escala real.**

### 2.2 Qué pasaría si lo agrando

| | ×1,00 (ahora) | ×1,15 | ×1,25 |
|---|---|---|---|
| Alto | 4,05 m | 4,66 m | 5,06 m |
| Puerta del taller (5,5 m) — margen arriba | 1,45 m | 0,84 m | 0,44 m (justo) |
| Ancho carrocería | 2,50 m | 2,88 m | 3,13 m |
| Carril de autopista 3,65 m — margen total | 1,15 m | 0,77 m | 0,52 m |
| Ruedas delanteras (exterior a exterior) | 2,43 m | 2,80 m | 3,04 m |
| **Bordillos del foso (2,60 m entre ellos)** | ✅ cabe | ❌ **las ruedas pisan los bordillos** | ❌ |
| Distancia entre ejes | 3,64 m | 4,19 m | 4,55 m |
| Radio de giro mínimo | 5,2 m | 6,0 m | 6,5 m |

- **El foso del taller deja de funcionar por encima de +7 %.**
- Hay que cambiar a la vez ruedas, ejes, vías, suspensión, centro de masas **y las cajas de colisión**, que están en **`scenes/driving.tscn` (archivo protegido)**.
- El manejo cambia (gira más lento, radio mayor) y habría que re-ajustar las pruebas.

**Por eso no lo hice.** Si quieres que lo haga, necesito:
1. tu permiso para modificar `scenes/driving.tscn` (cajas de colisión) y que se añada a la lista permitida de la CI, y
2. decidir qué hacer con el foso (ensancharlo o aceptar un aumento ≤ 7 %).

## 3. Noche

### 3.1 Qué cambié

| Cosa | Antes | Después |
|---|---|---|
| Luz ambiente de noche | 0,35 (solo del cielo negro) | 0,55, mezclada 60 % con un gris azulado de luna |
| Luz de la luna | 0,22 | 0,30 |
| **Luces de cruce** | 95 m, 32°, energía 11 | 85 m, 33°, energía 12, apuntan un poco abajo |
| **Luces largas** | no existían | 190 m, 24°, energía 26, apuntan rectas |
| Botón de luces | encender / apagar | apagadas → cruce → largas → apagadas |
| Líneas de la carretera | igual que el asfalto | **brillan con los faros** (como pintura reflectante), solo dentro del haz y del alcance |
| Cabina | negra | luz tenue y cálida (1,6 m, sin sombra) |

- Sin sombras nuevas. Solo **una luz nueva pequeña** (la de la cabina). El brillo de las líneas es un cálculo en el shader, no una luz.
- Archivos: `scripts/world/headlight_beams.gd` (nuevo), `time_of_day.gd`, `materials/world/road.gdshader`, `vehicle_input.gd`, `i18n.gd` ("Luces largas", "Luces de cruce", "Luces apagadas").

### 3.2 Medido en las capturas (23:00, despejado, recta de autopista)

Brillo medio (0 = negro, 1 = blanco):

| Captura | Imagen entera | Carretera delante | Borde izquierdo | Píxeles quemados |
|---|---|---|---|---|
| Antes, cruce, exterior | 0,055 | 0,005 | 0,017 | 0 % |
| Después, cruce, exterior | 0,062 | 0,017 | 0,035 | 0 % |
| Después, largas, exterior | 0,069 | 0,013 | 0,052 | 0,01 % |
| Antes, cruce, cabina | 0,055 | 0,041 | 0,000 | 0 % |
| Después, cruce, cabina | 0,064 | 0,066 | 0,005 | 0 % |
| Después, largas, cabina | 0,070 | 0,110 | 0,005 | 0 % |

- Sigue siendo **de noche** (imagen media ~0,06) y **no hay deslumbramiento** (0–0,01 % de píxeles quemados).
- Con las **largas** se ven los árboles y la carretera mucho más lejos; con las **cortas** no.
- Las **líneas del borde** se ven claramente hasta lejos.
- Capturas y registros en `docs/informes/datos_2026-12-15_fase_f_correccion/` (antes/después, cruce/largas, exterior/cabina; también la vista exterior de día para el tamaño y los registros de la prueba de curvas antes y después).
- Las capturas son del ordenador (renderizado por software), no del móvil.

### 3.3 Lo que no pude arreglar sin tu permiso

- **La parte de atrás del camión se ve negra de noche** en la vista exterior. Causa: la pintura por defecto es **100 % metálica** (`truck_looks.gd`, `paint_metallic` 1,0), así que solo refleja el cielo, y de noche el cielo es negro. Más luz ambiente no lo arregla.
- Propuesta: bajar la pintura de serie a metálico ~0,5 (sigue brillando de día). Cambia el aspecto de día del camión original, así que **no lo hice sin preguntarte**.

## 4. Rendimiento

- No probado en el Infinix GT30 Pro. **No digo nada de FPS.**
- Coste añadido: 1 luz omni pequeña sin sombra (solo de noche con luces encendidas) y unas pocas instrucciones en el shader de la carretera (solo cuando `retro` > 0). Ninguna sombra nueva, ninguna pasada de pantalla completa.
- No toqué vegetación, carreteras, generación del mapa ni tráfico.

## 5. Pruebas (todas pasan)

| Suite | Resultado |
|---|---|
| drive (`--drivetest`) | 197 / 197 |
| view (`--viewtest`) | 89 / 89 |
| world (`--worldtest`) | 96 / 96 |
| save (escribir + comprobar) | 13 + 13 |
| unit (guardado) | 104 / 104 |
| power (motores, cajas) | 69 / 69 |
| pit (foso) | 10 / 10 |
| garage (personalización) | 78 / 78 |
| workshop (taller) | 36 / 36 |
| Fase F (`--physftest`) | 26 / 26 |
| **Curvas reales (`--curvetest`) — nueva** | **28 / 28** |
| measure (vuelco, fishhook) | informativa, sin vuelcos en las maniobras |

Pruebas nuevas: `road_curve_test.gd` (curvas del mapa), `truck_size_measure.gd` (dimensiones y pantalla), `night_shots.gd` (capturas y brillo de noche, antes/después).

## 6. Archivos protegidos

- **No modifiqué ningún archivo protegido.** Todos los archivos cambiados en `scripts/driving` están en la lista permitida (`truck_vehicle.gd`, `vehicle_config.gd`, `vehicle_input.gd`, `i18n.gd`, `drive_test.gd`).
- **No toqué:** la cámara (`driving_camera.gd`), el modelo (`truck_model.gd`), las luces (`truck_lights.gd`: las luces largas se ajustan en tiempo de ejecución desde `headlight_beams.gd`), las escenas, los assets, la CI ni `export_presets.cfg`.
- **Archivos protegidos que te pido** (solo si quieres agrandar el camión): `scenes/driving.tscn` (cajas de colisión), y quizá `truck_model.gd`.

## 7. Commit, push y APK

- Commits: `3192b47` (cambios y pruebas) y `1dae0db` (informe, capturas y registros), rama `ccr-1eff2db8-f8t7ff`.
- CI: ejecución 49572680197, **correcta** (la protección de archivos también pasó).
- APK: https://github.com/hisokauwu/hisokauwu/actions/runs/49572680197/artifacts/16896398049

**Me detengo aquí. No empiezo la Fase G sin tu autorización.**
