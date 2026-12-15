# Fase F — segunda ronda de corrección: frenado, curvas y noche (15 dic 2026)

Hice **solo esta ronda de corrección**. **No empecé la Fase G.**

## Resumen corto

- **Frenado: encontré la causa y la corregí sin subir la fuerza de freno.** El camión vacío frenaba casi la mitad con el eje trasero (que lleva poco peso), y además el retardador frenaba ese mismo eje sin límite. En bajada, la parte trasera se movía de lado. Ahora cada rueda frena según el peso que lleva (como el EBS de un camión real) y el retardador tiene un límite. **179 de 179 comprobaciones pasan** (antes 174 de 179).
- **Dirección al frenar: corregida.** Si girabas mientras frenabas, el volante "se quedaba corto": al máximo daba solo 12,8° a 30 km/h (sin frenar da 27,3°). Ahora el volante al máximo siempre llega al ángulo completo. **En autopista no aumenté el ángulo** (las curvas dan lo mismo que antes).
- **Noche: se ve el entorno, sigue siendo de noche.** Subí la luz de la luna, la luz ambiente y el color del cielo nocturno. **No toqué los materiales del camión, ni los faros, ni el salpicadero.** El camión **no brilla** (medido).
- **Tamaño: no cambiado.** Sigue igual que en la ronda anterior (escala real). Ver sección 5.
- **No recibí ningún vídeo ni captura** en el entorno. Trabajé con mediciones y con capturas que hice yo.
- **No lo probé en el móvil.** No digo nada de FPS.
- **No comparo con Truckers of Europe 3**: no hice ninguna comparación real con ese juego.

## 1. Causas encontradas

### 1.1 Frenado

| Qué | Causa |
|---|---|
| El reparto del freno | Par fijo por eje: delante 10 500 N·m, detrás 5 000 N·m por rueda. El camión vacío lleva ~40 % del peso detrás, y al frenar ese peso se va hacia delante. Resultado: **el eje trasero hacía el 44–53 % del frenado** con poco peso encima. |
| El retardador | Frena **solo el eje trasero** (≈ 3 280 N·m por rueda) y se sumaba al freno de servicio sin límite. |
| En bajada (−9,7 %) | Frenada progresiva desde 82–91 km/h: neumáticos al **8–9 % de deslizamiento**, la parte trasera se abría (**ángulo de deriva trasero 1,2–1,3°**, carrocería 0,7–0,8°). |
| ABS | Funcionaba: ninguna rueda se bloqueó nunca. El problema no era el ABS, era el reparto. |

### 1.2 Dirección al frenar

Para que el camión no "se meta" en la curva al bajar de velocidad, el ángulo máximo de las ruedas se **congelaba** al frenar y solo se abría a **0,5 °/s**. Eso hacía que, frenando, el volante no girase casi nada:

- Frenando desde 90 km/h con el volante a la mitad: **1,7°** a 30 km/h (sin frenar: 6,3°).
- Con el volante al máximo: **12,8°** a 30 km/h (sin frenar: 27,3°).

La cadena volante → física → ruedas 3D está bien (ya revisada en la ronda anterior: el volante llega a 1,0 y las ruedas 3D muestran el ángulo de la física).

### 1.3 Noche

La luz de la luna (0,3), la luz ambiente (0,55) y el cielo nocturno eran tan oscuros que, fuera del haz de los faros, la hierba, los árboles y las montañas eran casi negros (brillo medio de la tierra lejana desde la cabina: **0,018** sobre 1).

## 2. Cambios

| Archivo | Cambio |
|---|---|
| `scripts/driving/vehicle_config.gd` (permitido) | Nuevos: `ebs_load_sensing` (sí), `ebs_grip_use` 0,8, `ebs_load_tau` 0,12 s, `retarder_grip_share` 0,35, `steer_full_while_braking` (sí). `steer_open_rate_braking_deg` 0,5 → 3 °/s. |
| `scripts/driving/truck_vehicle.gd` (permitido) | Cada rueda frena como máximo el 80 % del agarre que le da su propio peso (EBS). El freno de servicio solo añade lo que el retardador no da (mezcla). Volante al máximo = ángulo completo también frenando. |
| `scripts/driving/truck_vehicle.gd` (2) | El reparto por peso actúa al rodar (entra entre 3 y 6 km/h, como el ABS/EBS real). Parado o a paso de hombre el freno sujeta con toda su fuerza. La mezcla con el retardador solo cuenta el par que va contra el giro de la rueda. |
| `scripts/driving/truck_drivetrain.gd` (permitido) | Límite del retardador por rueda. |
| `scripts/world/time_of_day.gd` | Luna 0,3 → 0,65; ambiente nocturno 0,55 → 1,1; cielo nocturno algo más claro (azul oscuro); la neblina lejana toma ese color. |
| `scripts/world/world_test.gd` | Usa la nueva opción de dirección. |
| `scripts/world/world_drive.gd` | Opción `--braketest` / `--brakemeasure`. |
| `scripts/physics_f/brake_measure.gd` (nuevo) | Prueba de frenado en lugares reales del mapa. |
| `scripts/physics_f/physics_f_test.gd` | Nueva prueba "girar del todo mientras frenas"; opciones `--physfset`, `--physfonly`, `--physftrace`. |
| `scripts/physics_f/night_shots.gd` | Mide también arcén, tierra lejana, montañas/cielo y la carrocería; opción `--nightround1`. |
| `scripts/world/swiss_world_test.gd` | La prueba de la luna aceptaba 0,15–0,35; ahora 0,15–0,7 (la luna es 0,65 por esta ronda). |
| `scripts/driving/drive_test.gd` (permitido) | El detalle de la prueba indica dónde ocurre el tirón máximo. |
| `scripts/physics_f/road_curve_test.gd` | `--curveset` acepta true/false. |
| `docs/DRIVING.md`, `docs/TESTING.md` | Documentado. |

**La fuerza máxima de freno no se subió**: `brake_torque_front` y `brake_torque_rear` son los mismos. Probé también un control de estabilidad (ESC); **lo quité** porque no mejoraba nada medible y se activaba por error en curvas cerradas.

**No toqué**: archivos protegidos fuera de la lista permitida, la lista de CI, los workflows, `export_presets.cfg`, escenas, assets, ni las dimensiones del camión.

## 3. Frenado: antes y después

Prueba `--brakemeasure` en lugares **reales del mapa**: llano, bajada (−9,7 %), subida (el "peralte" de la prueba: las rectas del mapa no tienen peralte), una curva de radio 180–450 m y frenando antes de entrar en ella. Velocidades 30 / 50 / 80 / 90 km/h. Modos: **normal** (pedal 35 %), **progresivo** (0 → 70 % en 2 s), **emergencia** (100 %). "Antes" = el mismo código con las opciones nuevas apagadas.

### 3.1 Llano

| Desde | Modo | Antes: distancia, media | Después: distancia, media | Reparto delante (antes → después) |
|---|---|---|---|---|
| 30 km/h | normal | 11,6 m, 2,90 m/s² | 15,1 m, 2,38 m/s² | 56 → 65 % |
| 30 km/h | progresivo | 12,7 m, 3,35 m/s² | 14,5 m, 3,02 m/s² | 54 → 63 % |
| 30 km/h | emergencia | 6,0 m, 0,64 g | 6,5 m, 0,60 g | 67 → 72 % |
| 50 km/h | normal | 27,8 m, 3,25 m/s² | 39,2 m, 2,44 m/s² | 50 → 65 % |
| 50 km/h | progresivo | 27,3 m, 4,13 m/s² | 32,5 m, 3,56 m/s² | 53 → 66 % |
| 50 km/h | emergencia | 15,1 m, 0,67 g | 16,4 m, 0,63 g | 67 → 72 % |
| 78 km/h* | normal | 63,9 m, 3,49 m/s² | 93,6 m, 2,49 m/s² | 48 → 64 % |
| 78 km/h* | progresivo | 57,1 m, 4,69 m/s² | 68,6 m, 3,97 m/s² | 54 → 67 % |
| 78 km/h* | emergencia | 35,5 m, 0,70 g | 38,2 m, 0,65 g | 67 → 72 % |
| 88 km/h* | normal | 80,6 m, 3,55 m/s² | 118,4 m, 2,52 m/s² | 47 → 64 % |
| 88 km/h* | progresivo | 70,3 m, 4,83 m/s² | 84,8 m, 4,07 m/s² | 54 → 67 % |
| 88 km/h* | emergencia | 45,1 m, 0,70 g | 48,6 m, 0,65 g | 67 → 72 % |

\* En ese tramo llano el camión llegó a 78 y 88 km/h (no a 80 y 90) en la carrerilla disponible; la prueba lo indica.

### 3.2 Bajada −9,7 % (donde estaba el problema)

| Desde | Modo | Antes | Después |
|---|---|---|---|
| 82 km/h | progresivo | 72,2 m; deslizamiento 9 %; **deriva trasera 1,17°**, carrocería 0,69° | 90,1 m; deslizamiento 3 %; **deriva trasera 0,01°**, carrocería 0,02° |
| 91 km/h | progresivo | 85,6 m; deslizamiento 8 %; **deriva trasera 1,27°**, carrocería 0,82° | 106,8 m; deslizamiento 3 %; **deriva trasera 0,02°**, carrocería 0,15° |
| 91 km/h | emergencia | 53,6 m, 0,63 g | 58,5 m, 0,58 g |
| 91 km/h | normal | 105,2 m, 2,79 m/s² | 177,5 m, 1,76 m/s² |

### 3.3 Lo que se comprueba en las 48 frenadas

| Comprobación | Antes | Después |
|---|---|---|
| Sigue en su carril (< 0,5 m; entrando en curva < 1 m) | todas | todas (máx. 0,13 m) |
| Ninguna rueda bloqueada | todas | todas |
| Sin derrape (carrocería < 2°, trasera < 3°) | todas | todas |
| Deslizamiento del neumático por encima de 10 km/h ≤ 6 % (≤ 15 % emergencia) | **3 fallos** (bajada progresiva) | todas (máx. 5 %) |
| Quieto después de parar (pedal pisado < 5 cm) | todas (1 cm) | todas (1 cm) |
| Emergencia dentro de UN R13 y 0,5–0,8 g | todas | todas |
| Frenada normal 1,5–4 m/s² | **2 fallos** (4,10–4,13 m/s² en subida) | todas |
| **Total** | **174 / 179** | **179 / 179** |

**ABS:** en ninguna de las 48 frenadas hizo falta (0,00 s): con el reparto nuevo las ruedas no llegan a bloquearse. Sin ABS (prueba aparte en llano, 90 km/h + 25 % de volante): las ruedas se bloquean y el camión gira 100°. Así se ve que el ABS sigue funcionando.

**Retardador + freno:** el retardador sigue manteniendo 90,9 km/h en la bajada larga (prueba physf). Ahora nunca usa más del 35 % del agarre de las ruedas traseras, y el freno de servicio solo añade lo que falta.

### 3.4 Lo que cambia al conducir (honesto)

- **Emergencia:** frena un poco menos fuerte (0,65 g en lugar de 0,70 g en llano; de 90 km/h, 48,6 m en lugar de 45,1 m). A cambio, la parte trasera no se mueve y las ruedas delanteras guardan agarre para girar.
- **Pedal suave (35 %):** frena menos que antes (≈ 2,5 m/s² en lugar de 3,5), porque antes el retardador añadía mucho freno trasero sin límite. Para frenar igual que antes hay que pisar algo más. Si lo quieres más fuerte con poco pedal, se puede subir `retarder_grip_share`, pero eso vuelve a cargar el eje trasero.

## 4. Dirección y curvas

### 4.1 Girar mientras frenas (prueba physf, 90 km/h, pedal 50 %)

| Volante | Velocidad | Antes | Después | Sin frenar |
|---|---|---|---|---|
| 0,5 | 70 km/h | 1,6° | 2,0° | 2,0° |
| 0,5 | 50 km/h | 1,6° | 3,1° | 3,1° |
| 0,5 | 30 km/h | 1,5° | 4,1° | 6,3° |
| 1,0 | 70 km/h | 11,4° | 12,1° | 12,1° |
| 1,0 | 50 km/h | 12,1° | 15,5° | 15,5° |
| 1,0 | 30 km/h | **12,8°** | **27,1°** | 27,3° |

Con el volante a medias, el ángulo sube poco a poco (3 °/s) para que el camión no se "meta" en la curva al frenar. Con el volante al máximo, ahora sí llega al ángulo completo.

### 4.2 Curvas reales del mapa (`--curvetest`, 30–120 km/h)

**35 de 35 comprobaciones pasan antes y después.** Los ángulos en autopista **no cambian** (diferencias ≤ 0,15°). Algunos datos del "después":

| Curva | Velocidad | Ángulo de ruedas | Se sale del centro del carril | Resultado |
|---|---|---|---|---|
| R 59 m | 30 km/h | 3,66° | 0,13 m | sigue el carril |
| R 59 m | 50 km/h | 3,65° | 0,36 m | sigue el carril |
| R 59 m | 70 km/h | 3,99° | 0,94 m | sigue el carril |
| R 59 m | 80 km/h | 4,79° | 1,83 m | se abre al otro carril (necesita 0,85 g) |
| R 59 m frenando desde 90 | → 47 km/h | 3,58° | 0,38 m | sigue el carril |
| R 100 m | 90 km/h | 2,47° | 1,06 m | se abre un poco |
| R 150 m | 90 km/h | 2,16° | 0,72 m | sigue el carril |
| R 242 m | 90 km/h | 0,99° | 0,32 m | sigue el carril |
| R 330 m | 50 km/h | 0,62° | 0,05 m | sigue el carril |

Las curvas muy cerradas a mucha velocidad (R 59 m a 80–120 km/h) piden más agarre del que tiene un camión. En esos casos se abre de la curva, como un camión real; hay que entrar más despacio.

## 5. Tamaño del camión (sin cambios)

- Medidas del modelo (escala real, ajustado a la rueda de 0,52 m): **largo 6,18 m, alto 4,05 m, ancho de carrocería 2,43–2,50 m (3,12 m con espejos), batalla 3,642 m.**
- Agrandarlo necesita tocar `scenes/driving.tscn` (protegido, cajas de colisión) y la lista de CI. Además, por encima de +7 % las ruedas delanteras (2,43 m por fuera) ya no caben entre los bordillos del foso (2,60 m).
- **No cambié las dimensiones ni la cámara.** Sigue pendiente tu decisión de la ronda anterior.

## 6. Noche

Lugar: autopista A7 a 2 400 m, recta, a las 23:00, cielo despejado. Brillo medio (0 = negro, 1 = blanco) medido en zonas de la imagen:

| Zona | Vista | Ronda 1 (antes) | Ahora |
|---|---|---|---|
| Arcén / hierba cercana | exterior, luz de cruce | 0,138 | 0,190 |
| Tierra lejana (100–300 m) | exterior, cruce | 0,103 | 0,149 |
| Montañas y cielo | exterior, cruce | 0,028 | 0,074 |
| Arcén / hierba cercana | cabina, cruce | 0,057 | 0,092 |
| Tierra lejana | cabina, cruce | 0,018 | 0,054 |
| Montañas y cielo | cabina, cruce | 0,008 | 0,031 |
| Tierra lejana | exterior, largas | 0,187 | 0,229 |
| Tierra lejana | cabina, largas | 0,095 | 0,128 |
| **Carrocería del camión** | exterior | **0,000** | **0,002** (no brilla) |
| Píxeles quemados (blancos) | todas | 0,00 % | 0,00 % |

- Hice un paso intermedio (luna 0,5, ambiente 0,8): seguía demasiado oscuro desde la cabina (tierra lejana 0,039). Por eso subí un paso más.
- Se ven la hierba, los árboles, las laderas y el perfil de las montañas contra un cielo azul oscuro. **Sigue siendo de noche**, y las sombras de la luna se mantienen.
- **Edificios y señales:** en este punto de prueba no hay. La luz es la misma para todo el mundo (luna + ambiente), así que se iluminan igual que la hierba y los árboles. No lo comprobé con capturas en un pueblo.
- **Faros y salpicadero sin cambios.** La carrocería sigue oscura porque la pintura por defecto es totalmente metálica (sigue pendiente tu decisión de bajar `paint_metallic`).

Capturas antes/después: `docs/informes/datos_2026-12-15_fase_f_correccion2/noche/` (`round1_*` = antes, `after_*` = ahora; cruce/largas, exterior/cabina).

## 7. Rendimiento

- **No añadí luces, sombras, shaders ni geometría.** La noche solo cambia valores de luz que ya existían.
- El EBS añade unos cálculos por rueda (6 ruedas) en cada paso de física (60 Hz): coste despreciable.
- Renderer Mobile y física a 60 Hz: sin cambios.
- **No medido en el Infinix GT30 Pro.** No digo nada de FPS.

## 8. Pruebas (en el ordenador, no en el móvil)

Todas con el código final:

| Prueba | Resultado |
|---|---|
| **Frenado en el mapa** (`--braketest`, nueva) | **PASS 179 / 179** (antes de la ronda: 174 / 179) |
| **Curvas reales del mapa** (`--curvetest`) | **PASS 35 / 35** (antes también 35 / 35) |
| Física fase F (`--physftest`, con la prueba nueva de girar frenando) | PASS 27 / 27 (antes de la ronda: 26 / 27, fallaba "girar del todo frenando") |
| Conducción (`--drivetest`) | PASS 197 / 197 |
| Vistas y controles (`--viewtest`) | PASS 89 / 89 |
| Mundo (`--worldtest`) | PASS 96 / 96 |
| Guardado escribir / comprobar | PASS 13 / 13 y 13 / 13 |
| Guardado unitario | PASS 104 / 104 |
| Motores y cajas (`--powertest`) | PASS 69 / 69 |
| Foso (`--pittest`) | PASS 10 / 10 |
| Taller visual (`--garagetest`) | PASS 78 / 78 |
| Taller en el mundo (`--workshoptest`) | PASS 36 / 36 |
| Medidas (`--measure`) | completada |
| Noche (`--nightshots`, antes y después) | capturas y medidas, sección 6 |

**Fallos que encontré por el camino (y corregí):**

1. `drivetest` "D mientras ruedas hacia atrás": con el reparto por peso activo también a paso de hombre, el tirón al arrancar hacia delante subió a 26,7 m/s³ (límite 25; sin el cambio, 24,7). Ahora el reparto se activa entre 3 y 6 km/h, como el ABS/EBS real, y el tirón vuelve a 24,7. Corregí también la mezcla con el retardador: ahora solo cuenta el par que va contra el giro de la rueda.
2. `worldtest` "luna": la prueba exigía una luz de luna de 0,15–0,35. La subí a 0,65 a propósito (lo pediste en esta ronda), así que amplié el rango a 0,15–0,7. El resto de la prueba (luna visible, color azul frío, sombras suaves, cambios graduales) no cambia.
3. En mis pruebas nuevas, la primera versión contaba como "deslizamiento" el último metro antes de parar (a 3–4 km/h). Ahora mide por encima de 10 km/h y el último tramo se indica aparte.

**No probado en el móvil.** Todo esto es en el ordenador (Godot sin pantalla y con pantalla virtual).

## 9. Commit, push y APK

- Commit del trabajo: `e878d10` (rama `ccr-1eff2db8-f8t7ff`). Este informe con el enlace va en un commit aparte, solo de documentación.
- CI: ejecución 49623241181, **éxito**.
- **APK:** https://github.com/hisokauwu/hisokauwu/actions/runs/49623241181/artifacts/16919223971
- Comprobación de rutas protegidas: solo cambié archivos de la lista permitida (`truck_vehicle.gd`, `vehicle_config.gd`, `truck_drivetrain.gd`, `drive_test.gd`). No toqué escenas, assets, `export_presets.cfg`, workflows ni la lista de CI.

## 10. Lo que necesito de ti

1. Prueba el APK de noche y frenando (bajadas, frenadas fuertes, girar mientras frenas).
2. ¿El pedal suave te parece ahora poco freno? Se puede ajustar.
3. Siguen pendientes: agrandar el camión (necesita permiso para `scenes/driving.tscn` y la lista de CI), bajar `paint_metallic` (1,0 → 0,5), y autorizar la Fase G.

**Me detengo aquí. No empiezo la Fase G sin tu autorización.**
