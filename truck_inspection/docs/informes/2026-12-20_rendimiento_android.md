# Ronda 20: 45 FPS de base y caídas en el bosque (Android)

Fecha: 20-12-2026 · Rama: `ccr-1eff2db8-f8t7ff`

## 1. Lo más importante, en corto

- ⚠️ **No tengo acceso a tu Infinix GT30 Pro.** Desde aquí no puedo medir el teléfono, así que **no puedo decir que haya 60 FPS**, ni dar FPS del móvil.
- Por eso esta ronda hace tres cosas:
  1. **Investigar el código del juego y de Godot 4.5.1** para buscar la causa de los 45 FPS. Encontré dos causas muy probables (apartado 2).
  2. **Una PRUEBA DE RENDIMIENTO dentro del juego** para hacer en el teléfono. Mide lo que hace falta para confirmar la causa: frecuencia real de la pantalla, tiempo de CPU y GPU, bosque contra carretera abierta, temperatura, y qué cuesta cada parte. Al final pulsas COPIAR y me pegas el texto.
  3. **Un arreglo medido de CPU:** el paisaje lejano recalculaba unos 80 sectores en cada fotograma. Ahora solo lo hace cuando hace falta: **0,54 ms → 0,05 ms por fotograma** (medido en el PC). Lo que se ve es igual.
- **No cambié nada visible:** las 4 filas de árboles, los bosques, la densidad, los modelos, los colores, el mapa, el camión, la cámara, el HUD, el minimapa, el tiempo y la luz están igual.
- Pruebas automáticas: worldtest **89/89** (2 nuevas), drivetest **199/199**, viewtest **89/89**.

## 2. Problema 1: ¿por qué 45 FPS con el límite en 60? (revisión del código)

Esto es **lo que dice el código**. Lo que pasa de verdad en tu teléfono lo confirmará la prueba.

### 2.1 Ajustes revisados

| Ajuste | Valor | Fuente |
|---|---|---|
| Límite de FPS | 30 por defecto; tú elegiste 60 | `GraphicsSettings` → `Engine.max_fps` |
| VSync | encendido (por defecto) | `project.godot` no lo cambia |
| Ritmo de fotogramas de Android (Swappy) | encendido, modo 2 (por defecto en Godot 4.5) | `display/window/frame_pacing/android/*` |
| Física | 60 Hz, hasta 4 pasos por fotograma | `project.godot` |
| Render | Mobile, en el hilo principal ("safe") | `rendering/driver/threads/thread_model` = 1 |
| Resolución 3D | 75 % de la pantalla (Equilibrado) + MSAA 2x | si la pantalla es de 2800 × 1260, son 2100 × 945 (~2 Mpx); la prueba da la cifra real |
| Límite oculto de 45 FPS | **no hay ninguno** en el juego | revisado: solo existen 30, 45 y 60 elegibles |

### 2.2 Causa probable A: la frecuencia de la pantalla

He leído el código de Godot 4.5.1 (`drivers/vulkan/rendering_device_driver_vulkan.cpp`):

- Con Swappy activo, el límite de FPS se convierte en un **intervalo de presentación**: `MAX(período de refresco, 1/límite)`.
- Cada fotograma se muestra durante un **número entero de refrescos** de la pantalla:

| Pantalla | Con límite 60 |
|---|---|
| 60 Hz o 120 Hz | 60 FPS posibles (1 o 2 refrescos de 16,7 ms) |
| **90 Hz** | 60 no cabe: 16,7 ms son 1,5 refrescos y sube a **2 → 45 FPS** |
| **144 Hz** | 2,4 refrescos sube a **3 → 48 FPS** |

Tu pantalla es de hasta 144 Hz. Si el sistema (XOS) pone el juego a **90 Hz** o 144 Hz, salen 45–48 FPS aunque la GPU pudiera hacer 60. Swappy intenta pedir una frecuencia compatible, pero el fabricante puede ignorarlo.

### 2.3 Causa probable B: el límite de FPS actúa dos veces

En Godot 4.5.1, `Engine.max_fps` limita **dos veces a la vez**:

1. Un **sueño de la CPU** en el bucle principal (`core/os/os.cpp`, `add_frame_delay`).
2. El **intervalo de Swappy**.

Los dos apuntan exactamente a 16,67 ms, **sin margen**. Si un fotograma llega un poco tarde, pierde su hueco y espera un refresco entero más. A 120 Hz, una mezcla de fotogramas de 16,7 y 25 ms da unos 45–50 FPS de media.

### 2.4 Qué decide entre A, B o la GPU

La prueba del teléfono mide:

- la **frecuencia real** de la pantalla y sus modos;
- **cuántos refrescos dura cada fotograma**, por ejemplo "2:40 % 3:60 %";
- el **tiempo de GPU** y de CPU;
- y luego, con el juego parado, compara cuatro casos: *sin límite*, *VSync apagado*, *límite 62* (margen para el doble límite) y *límite = Hz de la pantalla*.

| Si la prueba muestra… | La causa es… | El arreglo sería… |
|---|---|---|
| GPU ~10 ms y pantalla a 90 Hz | A | pedir 60/120 Hz al sistema |
| "Límite 62" da ~60 FPS | B | dar margen al límite |
| GPU ≥ 16 ms en carretera abierta | la GPU está llena | bajar el coste del dibujo (resolución 3D / MSAA / sombras, según la prueba A/B) |

**No apliqué ningún arreglo de ritmo de fotogramas a ciegas.** Elegir mal podría empeorar la fluidez o calentar más el móvil. Además, una de las opciones (apagar Swappy) está en `project.godot`, que está protegido.

## 3. Problema 2: el bosque (qué mide la prueba)

En el bosque denso (el mismo sitio de la ronda 19: ~250 modelos completos y ~1000 ligeros alrededor), la prueba apaga una cosa cada vez, dos veces, y da cuántos ms de GPU cuesta cada una **en tu teléfono**:

- la sombra de las hojas (el nivel de sombra con el shader nuevo `foliage_shadow.gdshader`);
- la sombra del sol entera;
- los modelos completos cercanos;
- los modelos ligeros;
- los árboles lejanos (fotos, sombras simuladas y horizonte);
- la resolución 3D al 50 %;
- el MSAA.

Con eso sabremos si en el teléfono manda la sombra, el relleno de las hojas (overdraw), la resolución o la CPU. **Después** optimizaré solo eso, sin quitar árboles.

El cambio de la ronda 19 mejoró el render por software del PC, pero **no se ha medido en el teléfono**. Esta prueba lo dirá.

## 4. Arreglo hecho: menos cálculo de CPU en cada fotograma (medido en el PC)

**Auditoría de CPU** (`--mtonly=cpu_audit`, sin pantalla):

- El camión va a 90 km/h por la carretera de salida.
- Se apaga un sistema cada vez, en dos vueltas alternas.
- Sin el sueño que Godot añade cuando no hay pantalla, el trabajo del juego es **~1,3 ms por fotograma** en este PC.
- **~1,2 ms de eso es la carga del mundo** (streaming).
- Minimapa, HUD, hora del día, polvo, luces, controles, cámara y audio: cada uno por debajo del ruido de medida (< ~0,3 ms).

Dentro de la carga del mundo, medido sección por sección:

| Parte | ms por fotograma (PC) |
|---|---|
| **paisaje lejano (`MasterHorizon.update`)** | **0,54** |
| árboles cercanos (`MasterVegetation.update`) | 0,44 |
| elegir sectores | 0,11 |
| resto | < 0,06 |

**El cambio** (`master_horizon.gd`, y un contador en `master_sector_region.gd`):

- Antes, el paisaje lejano recorría **~80 sectores en 10 km en cada fotograma**, aunque no hubiera nada nuevo.
- Ahora solo vuelve a planificar cuando:
  - el camión se ha movido **10 m**;
  - un sector se ha colocado o liberado;
  - termina un trabajo en segundo plano;
  - queda una malla por hacer;
  - o, como mínimo, cada 0,5 s.
- **No cambia lo que se ve:** el horizonte se solapa 300 m con el suelo de los sectores, y 10 m es mucho menos que eso.

**Medido** (misma prueba, mismo recorrido, 600 llamadas en movimiento):

| | Antes | Después |
|---|---|---|
| `MasterHorizon.update` por fotograma | **0,543 ms** | **0,050 ms** (−91 %) |

**Estimado, no medido:** en el teléfono la CPU es más lenta que la de este PC, así que el ahorro por fotograma debería ser mayor (quizá 1–1,5 ms). Hay que confirmarlo con la prueba.

**No toqué los árboles cercanos** (0,44 ms). Ese código mueve los puntos de "delante del camión" para que los árboles carguen antes de verse. Recortarlo podría causar que aparezcan de golpe (pop-in), y eso está prohibido.

## 5. La PRUEBA DE RENDIMIENTO (nueva, en el menú de pausa)

**Menú → PRUEBA DE RENDIMIENTO…**

- **PRUEBA RÁPIDA (≈3 min):** una vuelta.
- **CON CALENTAMIENTO (4 vueltas, ≈12 min):** la misma prueba 4 veces seguidas, para ver cómo cambia con el calor.
- **ÚLTIMOS RESULTADOS:** vuelve a mostrar el último informe.

**Qué hace cada vuelta, siempre igual:**

1. Carretera abierta (la salida) y bosque denso (vista_montes), a las 11:00, con tus ajustes y tu tiempo.
2. En cada sitio: 20 s conduciendo a 90 km/h (el camión va llevado por la carretera, sin tocar su física) y 6 s parado.
3. Pruebas A/B paradas: una cosa cada vez, dos veces.
4. Al terminar, todo vuelve como estaba y el camión queda parado con el freno de mano.

**Qué apunta:**

- **Datos del teléfono:** modelo, CPU, GPU, pantalla y **frecuencia (Hz)**, **modos de la pantalla de Android**, límite de FPS, VSync, Swappy, resolución 3D, ajustes, memoria.
- **Por fase:**
  - FPS medio y 1 % bajo;
  - fotograma p50 / p95 / p99 / peor;
  - fotogramas por encima de 20 y 33 ms;
  - **refrescos por fotograma**;
  - **CPU del juego** (medida entre el primer y el último nodo de cada fotograma);
  - **CPU del render**;
  - **GPU** (medias y p95, con las marcas de tiempo de Godot);
  - draws y triángulos.
- **Temperatura**, si Android la deja leer: estado térmico y margen térmico (PowerManager), batería y zonas térmicas. Si no deja, pone "no disponible".

**Dónde queda:** se guarda en `Imágenes/TruckDrive/rendimiento_<fecha>.txt` (o en la carpeta interna del juego), y el botón **COPIAR** lo pone en el portapapeles.

Capturas (del PC, con render por software; los números de la captura **no** son del teléfono):

- `capturas_2026-12-20/prueba_menu.jpg`: el menú de la prueba.
- `capturas_2026-12-20/prueba_en_marcha.jpg`: la prueba en marcha (barra de arriba con CANCELAR).
- `capturas_2026-12-20/prueba_resultados.jpg`: los resultados con COPIAR / CERRAR.

## 6. Qué es medido y qué es estimado

| Tipo | Qué |
|---|---|
| **Medido en el PC** | Coste de CPU del paisaje lejano: 0,543 → 0,050 ms; reparto del trabajo de CPU por sistema. |
| **Leído en el código de Godot 4.5.1** | Swappy y el intervalo de presentación; el doble límite de FPS; que `TIME_PROCESS` incluye el render. |
| **Estimado** | Que la causa de los 45 FPS sea la pantalla a 90/144 Hz o el doble límite; que el ahorro de CPU sea mayor en el teléfono. |
| **No medido** | FPS, tiempos de GPU y CPU, temperatura y bosque **en el Infinix GT30 Pro**. Eso lo da la prueba nueva. |

## 7. Pruebas automáticas

| Prueba | Resultado |
|---|---|
| worldtest | **PASS 89/89** |
| drivetest | **PASS 199/199** |
| viewtest (`--fixed-fps 30`) | **PASS 89/89** |

Nuevas en el worldtest:

1. **"phone performance test":** la opción está en el menú de pausa; el informe lee el teléfono (8 líneas) y suma bien los fotogramas (comprobado con datos de ejemplo: 53,3 FPS y GPU 9,4 ms exactos).
2. **"far landscape":** el paisaje lejano no vuelve a planificar a los 5 m, sí a los 15 m, y sí cuando cambia un sector.

Herramientas nuevas en `swiss_world_test.gd`:

- `--mtonly=cpu_audit`: auditoría de CPU.
- `--mtonly=bench_shots`: capturas de la prueba.

Y en la línea de comandos: `-- --benchmark[=warm] [--bench-time=X] [--benchmark-quit]`.

## 8. Qué tienes que hacer en el teléfono (el paso que falta)

1. Instala el APK de abajo.
2. Abre el juego **con el teléfono frío** (después de un rato sin usarlo).
3. Menú → **PRUEBA DE RENDIMIENTO… → PRUEBA RÁPIDA**. No toques la pantalla durante unos 3 minutos.
4. Pulsa **COPIAR** y pégame el texto en el chat.
5. Después juega unos 10–15 minutos (o usa **CON CALENTAMIENTO**) y repite la prueba. Pégame también ese texto.
6. Si puedes, dime en qué está la frecuencia de pantalla en Ajustes → Pantalla (Auto / 60 / 90 / 120 / 144 Hz).

Con esos textos haré **solo** los arreglos que los números justifiquen:

- el ritmo de fotogramas (para los 45 FPS);
- y lo que más cueste en el bosque (sombra, hojas, resolución o CPU).

Después lo compararemos con la misma prueba, antes y después.

## 9. APK

https://github.com/hisokauwu/hisokauwu/actions/runs/48770097023/artifacts/16515807509
