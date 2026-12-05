# Cabina Scania: texturas V2, cuadro de instrumentos, GPS, volante y cámara

Fecha: 2026-12-05 · Rama: `ccr-1eff2db8-f8t7ff`

## 1. Resumen

- Las **texturas V2** ya están en la cabina del Scania. El **exterior no cambia**.
- **Cuadro de instrumentos nuevo** detrás del volante. Las agujas, la velocidad y la marcha son **en vivo**.
- **Pantalla GPS** encima de la pantalla del modelo. Solo se ve el marco con su dibujo: **todavía no hay mapa real**.
- **Panel de mandos** debajo del GPS. Por ahora es solo dibujo: **los botones aún no funcionan**.
- **Volante corregido**:
  - el centro de giro está en el centro del aro;
  - gira sobre el eje de la columna;
  - relación 20:1;
  - se mueve suave y vuelve al centro.
- **Cámara del conductor** colocada sobre la columna del volante, 0.80 m por encima del asiento.
- **La física no cambia**: F4, controles, mapa, carreteras y cambio de cámaras siguen igual.
- Resultado de las pruebas: **197/197, 122/122 y 86/86**.
- **Falta probarlo en el Infinix GT30 Pro.**

## 2. Qué se ha hecho, punto por punto

### 2.1 Atlas interior V2 (`scania_interior_atlas_materials_2048.png`)
- Se aplica solo a las **11 piezas interiores** (`INT_*`). Se usan **sus mismas UV**, sin tocarlas.
- Comparé el atlas V2 con el original. Solo cambia el **2.3 %** de los píxeles, y todos están dentro de las zonas UV del interior. Por eso las islas UV que se solapan con el exterior no se ven afectadas.
- El exterior sigue con el atlas original (`img6_New_Material01.png`). Una prueba lo comprueba.
- **No se reemplazó nada para siempre**:
  - los archivos originales siguen igual (las pruebas comprueban su MD5);
  - la opción `cabin_textures = "original"` en `vehicle_config.gd` vuelve al aspecto anterior, también en marcha (probado).

### 2.2 Geometría nueva y UV (punto 5)
El modelo **no tiene** cuadro, pantalla ni botones de verdad: el salpicadero es una foto pequeña dentro del atlas. Por eso he creado **3 paneles finos nuevos**. Cada uno tiene sus propias UV 0..1 y está colocado sobre la cara del salpicadero, 4 mm por delante.

| Panel | Imagen | Tamaño | Dónde está |
|---|---|---|---|
| `PANEL_cuadro` | cuadro de instrumentos | 27 × 15 cm | Detrás del volante. Se ve por el hueco de arriba del volante |
| `PANEL_gps` | pantalla GPS | 19 × 13 cm | Encima de la pantalla de la foto del modelo |
| `PANEL_mandos` | panel de mandos | 18 × 11 cm | Debajo del GPS (consola central) |

- Ninguna imagen se estira por toda la cabina. Cada imagen va solo en su panel.
- Los paneles siguen la forma del salpicadero, así que desde el asiento se ven sin deformar.
- Las dos pantallas (cuadro y GPS) son **retroiluminadas**: se ven con su brillo propio, no oscurecidas por la luz de la cabina.
- Una primera versión dejaba las pantallas **blancas, como lavadas**. Lo vi en las capturas y lo corregí.

### 2.3 Cuadro de instrumentos en vivo
- Uso la imagen del cuadro y dibujo encima, 20 veces por segundo:
  - las **agujas**: revoluciones de 0 a 3000 rpm y velocidad de 0 a 120 km/h. Los ángulos están medidos sobre la imagen;
  - la **velocidad**;
  - la **marcha** (A1…A12, M…, N, R, P).
- Probado con el motor encendido, en D:

| Velocidad del camión | Marcha | Revoluciones | Lo que muestra el cuadro |
|---|---|---|---|
| 0 km/h | N | 624 rpm | 0 km/h, N, 624 rpm |
| 47 km/h | A10 | 1143 rpm | 47 km/h, A10, 1142 rpm |
| 82 km/h | A12 | 1187 rpm | 82 km/h, A12, 1187 rpm |

- Las luces de aviso y los textos de abajo (ENGINE, AIR, FUEL, WARNINGS) son **solo dibujo**: todavía no funcionan.

### 2.4 Volante (punto 7)
- **Centro de giro**:
  - antes estaba unos 5 cm por debajo del centro del aro;
  - ahora está en el centro real. Lo calculé ajustando un círculo al aro, con un error de 0.1 mm;
  - eje de giro = eje de la columna (desviación de 0.05°).
- **Columna**: la incliné 7° hacia abajo para que el cuadro se vea por el hueco de arriba del volante. El volante bajó 2.8 cm.
- **Relación**: 20:1. Antes era 18:1, y los camiones pesados usan de 17 a 24:1. Son 3.9 vueltas de tope a tope.
- **Sincronización**:
  - sigue al ángulo real de las ruedas de la física;
  - al girar va como mucho 25° de volante por detrás, durante 0.05 s;
  - con el giro mantenido, error 0°.
- **Vuelta al centro**: al soltar, vuelve al centro con las ruedas sin pasarse (0.00°).
- **La física de dirección no se ha modificado.**

### 2.5 Cámara del conductor (punto 8)

| | Fase 2 | Ahora |
|---|---|---|
| Ojos (x, y, z) en metros | 0.62, 2.67, 1.28 | **0.59, 2.65, 1.28** |
| Alineación | 3 cm fuera del volante | **Justo sobre la columna del volante** |
| Altura sobre el asiento | 0.79 m | **0.80 m** (medido con un rayo hasta el cojín) |

La cámara usa estos ojos del modelo. No se modificó `driving_camera.gd`, que está protegido.

### 2.6 Problema encontrado y resuelto
- Al poner las imágenes de los paneles dentro del modelo (glTF), el renderer Mobile, que es el de Android, **se quedaba colgado** en el primer fotograma.
- Ahora el juego pone las imágenes al cargar el camión, y ya no se cuelga.
- Lo comprobé con la batería de vista, que usa el renderer Mobile.

## 3. Pruebas

| Batería | Resultado |
|---|---|
| Conducción (`--drivetest`) | **PASS 197/197** |
| Mundo / mapa / carreteras (`--worldtest`) | **PASS 122/122** |
| Vista y capturas (`--viewtest`, renderer Mobile) | **PASS 86/86** |

Comprobaciones nuevas:
- archivos V2 iguales a los recibidos (MD5);
- el exterior usa el atlas original y el interior el V2;
- la opción "original" funciona sin reconstruir nada;
- paneles:
  - son visibles y tienen UV 0..1;
  - están sobre el salpicadero y miran al conductor;
  - no se solapan (separación mínima de 1 cm entre el GPS y los mandos);
- el cuadro se ve por el hueco del volante desde los ojos, del 13 % al 100 % de su altura;
- centro y eje del volante, relación, suavidad y vuelta al centro;
- agujas, velocidad, marcha y revoluciones del cuadro a 0, 47 y 82 km/h;
- las agujas se ven en la captura y el interior V2 es más oscuro que el original (medido en píxeles).

## 4. Capturas (renderer Mobile, 1280×720)

Carpeta: `docs/screenshots/cabina_v2_2026-12-05/`

![Cabina conduciendo a 45 km/h](../screenshots/cabina_v2_2026-12-05/v2_cockpit_driving.jpg)
![Cabina con la interfaz](../screenshots/cabina_v2_2026-12-05/v2_cockpit_ui.jpg)
![Volante girado](../screenshots/cabina_v2_2026-12-05/v2_cockpit_steering_left.jpg)
![Cuadro de instrumentos](../screenshots/cabina_v2_2026-12-05/v2_cluster.jpg)
![Pantalla GPS](../screenshots/cabina_v2_2026-12-05/v2_gps_screen.jpg)
![Panel de mandos](../screenshots/cabina_v2_2026-12-05/v2_control_panel.jpg)
![Salpicadero](../screenshots/cabina_v2_2026-12-05/v2_dashboard.jpg)
![Interior original](../screenshots/cabina_v2_2026-12-05/v2_interior_compare_original.jpg)
![Interior V2](../screenshots/cabina_v2_2026-12-05/v2_interior_compare_v2.jpg)

## 5. Limitaciones (sinceras)

1. **El GPS no tiene mapa real**: se ve el marco con su dibujo y el texto "LIVE MAP DATA REQUIRED". El mapa en vivo queda para la fase 3.
2. **Los botones del panel de mandos no funcionan**: por ahora son solo dibujo. Los scripts de interacción quedan para la fase 3, como dijiste antes.
3. Las luces de aviso del cuadro y los relojes de aire y combustible no funcionan: solo hay agujas, velocidad y marcha.
4. La franja más baja del cuadro (el texto "ENGINE • AIR • FUEL • WARNINGS") puede quedar tapada en parte por el centro del volante. Los dos relojes y la pantalla central sí se ven enteros.
5. El salpicadero del modelo es una foto de baja resolución, así que alrededor de los paneles se sigue viendo borroso.
6. **No se ha probado en el Infinix GT30 Pro real.** Se probó con el renderer Mobile en el contenedor, y el APK lo genera el CI. El cuadro en vivo es una textura pequeña (768×384) que se actualiza 20 veces por segundo: falta medir los FPS en el móvil.

## 6. Archivos

- **Nuevos**:
  - `scripts/driving/cab_instrument_cluster.gd`;
  - `assets/models/scania_interior/textures_v2/`: las 4 imágenes, iguales a las recibidas;
  - `source_originals/scania_cabin_textures_v2/`: el paquete recibido;
  - capturas y este informe.
- **Modificados**:
  - `tools/cabina/build_scania_interior.py` y el modelo regenerado;
  - `truck_model.gd`, `truck_vehicle.gd`, `vehicle_config.gd`;
  - `drive_test.gd`, `drive_view_test.gd`;
  - `license.txt`, `CREDITS.md`, `DRIVING.md`, `CHANGES.md`.
- **No tocados**: `truck_wheel.gd`, `driver_assists.gd`, `driving_camera.gd`, `scenes/`, `export_presets.cfg`.

## 7. Qué probar en el móvil

1. Instala el APK nuevo del CI.
2. Conduce y cambia a la cámara de cabina.
3. Mira:
   - ¿ves bien el cuadro por el hueco del volante?
   - ¿suben las agujas y cambia la marcha?
   - ¿la altura de los ojos está bien?
   - ¿el volante gira suave y vuelve al centro?
   - ¿va fluido?
4. Dime qué ajustar.

## 8. CI y APK de Android

- Ejecución: https://github.com/hisokauwu/hisokauwu/actions/runs/47549582093 → **success**.
- Guard de archivos protegidos: **OK** (no se tocó nada protegido).
- En el CI también pasan las pruebas de conducción y de mundo, la exportación del APK, la verificación del APK y el arranque sin pantalla.
- Artefacto: `truck_drive_debug-arm64-cbe5b0c…` (APK arm64, zip de 119.6 MB; antes 118.1 MB). Los +1.5 MB son las texturas V2 y confirman que van dentro del APK.
- Descarga: en la página de la ejecución, apartado **Artifacts**.
- Desde aquí no se puede descargar el APK (la red lo bloquea), así que la prueba en el Infinix GT30 Pro queda pendiente.
