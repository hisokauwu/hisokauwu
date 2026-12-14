# Fase A: línea base (14 de diciembre de 2026)

**No he cambiado nada del juego:** ni la física, ni el mapa, ni los controles, ni los archivos protegidos. Solo he ejecutado pruebas y mediciones, y he añadido este informe con sus capturas y medidas.

## 1. Estado del proyecto

- Rama `ccr-1eff2db8-f8t7ff`, commit **044f1f1** (ronda 22). Está igual que en GitHub y sin cambios pendientes (`git status` limpio).
- Godot 4.5.1 (stable).

## 2. Pruebas actuales (ejecutadas, resultados reales)

| Batería | Resultado |
|---|---|
| drivetest (física, controles) | **PASS: 199 de 199** |
| viewtest (dibujo, interfaz, cabina) | **PASS: 89 de 89** |
| worldtest (mapa suizo, carga, sombras) | **PASS: 95 de 95** |

## 3. Medidas de la física actual

Las he tomado con el modo de medición del propio proyecto (`--drivetest --measure` y `--dtonly=measure_steering`). Solo mide: no cambia ningún valor. Los datos completos están en `datos_2026-12-14_fase_a/`.

Las medidas son de la cabeza tractora vacía (8 200 kg), en llano y en el PC (prueba automática).

| Medida | Valor medido |
|---|---|
| Potencia máxima | 323 kW |
| 0–30 / 0–50 / 0–80 / 0–100 km/h | 5,9 s / 10,2 s / 17,0 s / 23,5 s |
| Velocidad máxima con el limitador (120) | 118,4 km/h |
| Velocidad máxima sin limitador | **140,0 km/h** (el tope por régimen es 144 km/h) |
| Bajada larga del 7 % sin pedales | El retardador la mantiene en 91 km/h |
| Frenada fuerte 80 → 0 km/h | 38,1 m en 3,3 s, 0,65 g, sin bloqueo y en línea recta |
| Ángulo máximo de las ruedas | 35° a 10 km/h · 20,2° a 30 · 7,8° a 50 · 3,4° a 80 · 2,8° a 90 |
| Cambio de carril de 3,5 m a 90 km/h | 0,25 g, deriva de 0,28° |
| Volantazo a fondo a 80 km/h | 0,64 g, deriva de 0,6° |
| Frenada a fondo + volante a fondo a 80 km/h | **Trompo al final** (deriva de 16,8°, pico a 4 km/h). Ya pasaba antes; lo tendré en cuenta en la fase F |
| Vuelco (volantazos de 50 a 90 km/h) | No vuelca (balanceo máximo 1,7°) |

Estas cifras son la referencia **«antes»** para comparar en las fases C y F.

## 4. APK actual

La CI de GitHub generó la APK del commit 044f1f1 (run 49384553352, **correcto**):
https://github.com/hisokauwu/hisokauwu/actions/runs/49384553352/artifacts/16806526948

## 5. Punto de control

- Etiqueta git local **`checkpoint-antes-fase-b`** en el commit 044f1f1.
- Ese commit ya está en GitHub, así que se puede volver a él aunque se pierda este equipo. No he subido la etiqueta: solo subo a la rama acordada.

## 6. Pendiente

- **Tu informe del Infinix de la ronda 22** (tirón de ~1 s y sombras). Sin él no se empieza la fase F (física).
- No he probado nada en el móvil. Las medidas de este informe son del PC.

## Capturas (viewtest, antes de la fase B)

![Conducción](capturas_2026-12-14_fase_a/m4_chase_driving.jpg)
![Salpicadero](capturas_2026-12-14_fase_a/p2_dashboard.jpg)
![Interfaz con crucero](capturas_2026-12-14_fase_a/ui_cruise_dashboard.jpg)
