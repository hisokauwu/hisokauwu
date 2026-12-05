# Cabina Scania Truck+Interior, fase 2: integración visual en el juego

Fecha: 2026-12-05 · Rama: `ccr-1eff2db8-f8t7ff`

## 1. Resumen

- El camión del juego ahora usa el modelo **"Scania Truck+Interior" de jsa201077** (Sketchfab, licencia **CC BY 4.0**).
- La cabina tiene interior completo: salpicadero, volante que gira, asientos, puertas, pilares, pared trasera, litera y techo.
- La **física no cambia**: mismas ruedas físicas, suspensión, motor, caja de cambios y la física F4. El modelo nuevo es solo visual y se ajusta a las ruedas físicas.
- La cámara de cabina sube **22 cm** (medido en el asiento del modelo, no supuesto) y avanza 18 cm.
- Las tres baterías de pruebas pasan: **185/185, 122/122 y 83/83**.
- **No** se ha hecho todavía: GPS, botones del salpicadero, retrovisores con reflejo. Eso es la fase 3.

## 2. Licencia y créditos (CC BY 4.0)

- Crédito en el juego (texto de la pantalla de conducción): `Model: "Scania Truck+Interior" by jsa201077 (Sketchfab) - CC BY 4.0`.
- `assets/models/scania_interior/license.txt`: autor, enlace a su perfil (https://sketchfab.com/unityjsa7), licencia, enlace al modelo y lista de cambios hechos (la CC BY pide indicar los cambios).
- `docs/CREDITS.md`: nueva sección del modelo. El Scania S730 anterior queda como modelo de reserva, con sus créditos.
- El archivo original **no se ha tocado**: `source_originals/scania_truckinterior/scania_truckinterior.glb` sigue igual (no va en el APK).

## 3. Qué se ha hecho

### 3.1 Modelo procesado

Un script (`tools/cabina/build_scania_interior.py`) lee el GLB original y genera `assets/models/scania_interior/` (scene.gltf + scene.bin + las 8 texturas, copiadas byte a byte). El script:

1. Separa las **4 ruedas** (`WHEEL_LF/RF/LR/RR`) con su centro como pivote, para que giren y suban/bajen con la suspensión.
2. Separa el **volante** (`VolanteCabina`) con su eje en la columna, para que gire con la dirección (relación 18:1, como antes).
3. Separa las **11 piezas interiores** de la fase 1 con sus nombres: `INT_salpicadero`, `INT_cuadro_instrumentos`, `INT_consola_central`, `INT_puerta_conductor`, `INT_puerta_acompanante`, `INT_pilares_a_marco_parabrisas`, `INT_pared_trasera`, `INT_paneles_interiores_otros`, `INT_asiento_conductor`, `INT_asiento_acompanante`, `INT_litera_y_estante`. Usan las **mismas UV** de las plantillas de la fase 1, así que lo que se pinte en el atlas aparece en el juego.
4. Pone dos marcas: `DriverEye` (ojos del conductor) y `CabLight` (centro de la cabina).
5. Comprueba que salen los mismos **204 840 triángulos** del original (no se pierde ni se duplica nada).

### 3.2 Materiales

- Exterior: los **12 materiales originales** sin cambios (pintura plata, cristales tintados, faros, cromados, ruedas…).
- Interior: las 11 piezas usan la **textura original** del atlas (`img6_New_Material01.png`), pero con material propio:
  - no metálico (el original era metálico y dentro de la cabina se veía casi negro);
  - rugosidad 0.72 para plásticos y 0.95 para tela (asientos, litera, pared trasera).
- Volante: textura original `0___Default`, no metálico, rugosidad 0.55.
- Techo y suelo: en el atlas no tienen textura útil, así que llevan color liso (techo beige 0.42/0.41/0.39, suelo casi negro).

### 3.3 Luz de cabina

Sin iluminación global, el interior solo recibía la luz ambiente del cielo y salía casi negro (brillo del salpicadero 0.064). Se añadió `CabFillLight`: una luz suave **solo para la capa del interior** (no ilumina la carretera ni el exterior), sin sombras, que sigue al sol: de día se ve, de noche se apaga. Ahora el salpicadero tiene brillo 0.151 y sigue siendo más oscuro que el parabrisas (0.493), como en la realidad.

### 3.4 Cámara de cabina (posición de los ojos)

Pediste unos 25 cm más alta, pero comprobando los ojos reales. Se midió así: parte alta del cojín del asiento del conductor + 79 cm (altura de ojos de un adulto sentado), y 17 cm delante del respaldo.

| | Antes | Ahora |
|---|---|---|
| Ojos (x, y, z) en metros | 0.62, 2.45, 1.10 | 0.62, 2.67, 1.28 |
| Altura | | **+22 cm** |
| Hacia delante | | +18 cm |
| Inclinación hacia abajo | 0.34 rad (19°) | 0.21 rad (12°) |

- Los ojos quedan **33 cm por debajo del techo** (3.00 m) y sobre el asiento.
- El volante queda entre el asiento y el salpicadero (0.57, 2.21, 1.59).
- 22 cm en vez de 25 cm: es lo que sale al medir el asiento de este modelo. Si lo prefieres más alto, se cambia un solo número en el script.
- `driving_camera.gd` **no se ha modificado** (está protegido): la cámara recibe los ojos del modelo desde `driving_main.gd`.

### 3.5 Ajuste a la física

- Escala del modelo: 0.0746 (el radio de la rueda del modelo se iguala al radio de la rueda física, 0.52 m).
- Tamaño en el juego: 6.15 m de largo, 4.06 m de alto, 3.00 m de ancho con espejos.
- La distancia entre ejes del modelo es **7.5 cm más larga** que la física (3.72 m frente a 3.64 m). Las ruedas traseras visuales se mueven 7.5 cm para quedar sobre las físicas. No se nota a la vista y la física no cambia.
- Coste de dibujo (vista exterior): 275 140 triángulos en 114 llamadas de dibujo (el S730 anterior: 193 714 / 61).

### 3.6 Lo que NO cambia

Física (masa, suspensión, ruedas, motor, cambios, F4), colisión, mapa, carreteras, terreno, clima y posición de los controles. No se modificaron `truck_wheel.gd`, `driver_assists.gd`, `driving_camera.gd` ni `scenes/`. El modelo S730 anterior sigue en el proyecto como reserva (`visual_model = "scania_s730"` en `vehicle_config.gd`).

## 4. Pruebas

| Batería | Resultado |
|---|---|
| Conducción (`--drivetest`) | **PASS 185/185** |
| Mundo / mapa (`--worldtest`) | **PASS 122/122** |
| Vista y capturas (`--viewtest`, renderer Mobile) | **PASS 83/83** |

Comprobaciones nuevas de esta fase:

- archivos del modelo, licencia y 8 texturas presentes;
- 12 materiales originales + 14 del interior, ninguna superficie sin material, 204 840 triángulos;
- las 11 piezas usan el atlas original, no son metálicas y están en la capa de la luz de cabina;
- tamaño y posición respecto a las ruedas físicas (±3 cm);
- ojos sobre el asiento, bajo el techo y entre 15 y 35 cm más altos que antes; la cámara usa esos ojos;
- volante entre asiento y salpicadero, y **gira hacia el lado correcto** (dirección 5.3° → volante 95°);
- brillo del salpicadero (con y sin luz de cabina);
- el modelo S730 de reserva todavía se construye bien.

## 5. Capturas

Carpeta: `docs/screenshots/cabina_fase2_2026-12-05/` (renderer Mobile, 1280×720).

**Exterior**

![Exterior frontal](../screenshots/cabina_fase2_2026-12-05/p2_exterior_front.jpg)
![Exterior lateral](../screenshots/cabina_fase2_2026-12-05/p2_exterior_side.jpg)
![Exterior trasero](../screenshots/cabina_fase2_2026-12-05/p2_exterior_rear.jpg)

**Cabina en primera persona**

![Cabina](../screenshots/cabina_fase2_2026-12-05/p2_cockpit.jpg)
![Cabina con interfaz](../screenshots/cabina_fase2_2026-12-05/p2_cockpit_ui.jpg)

**Salpicadero**

![Salpicadero](../screenshots/cabina_fase2_2026-12-05/p2_dashboard.jpg)

**Volante (recto y girado a la izquierda)**

![Volante](../screenshots/cabina_fase2_2026-12-05/p2_steering_wheel.jpg)
![Volante girado](../screenshots/cabina_fase2_2026-12-05/p2_steering_wheel_left.jpg)

**Asiento del conductor**

![Asiento](../screenshots/cabina_fase2_2026-12-05/p2_driver_seat.jpg)

**Retrovisores**

![Espejo conductor](../screenshots/cabina_fase2_2026-12-05/p2_mirror_driver.jpg)
![Espejo acompañante](../screenshots/cabina_fase2_2026-12-05/p2_mirror_passenger.jpg)

**Materiales del interior**

![Materiales](../screenshots/cabina_fase2_2026-12-05/p2_interior_materials.jpg)

## 6. Limitaciones (sinceras)

1. **Los retrovisores no reflejan**: se ven como piezas oscuras. Reflejo real = fase 3 (cuesta rendimiento).
2. **El interior del modelo es de poco detalle**: el salpicadero es una foto en la textura (pantalla e interruptores pintados), no botones 3D. El techo y el suelo son de color liso.
3. **Sin GPS ni botones**: como pediste, quedan para la fase 3.
4. **No se ha probado en el Infinix GT30 Pro real**. Se probó con el renderer Mobile (el de Android) en el contenedor, y el CI genera el APK. Falta tu prueba en el móvil: fluidez (FPS) y aspecto de la cabina.
5. El modelo dibuja unos 80 000 triángulos más que el S730. En PC va bien; en el móvil hay que mirar los FPS.

## 7. Archivos

- Nuevos: `assets/models/scania_interior/` (modelo, texturas, license.txt), `scripts/driving/cab_fill_light.gd`, `tools/cabina/build_scania_interior.py`, capturas y este informe.
- Modificados: `truck_model.gd`, `vehicle_config.gd`, `driving_main.gd`, `drive_test.gd`, `drive_view_test.gd`, `docs/CREDITS.md`, `docs/DRIVING.md`, `docs/CHANGES.md`.

## 8. Qué probar en el móvil

1. Instala el APK nuevo del CI.
2. Conduce y cambia a la cámara de cabina.
3. Mira: ¿la altura de los ojos está bien? ¿se ve bien el salpicadero? ¿el volante gira hacia el lado correcto? ¿va fluido?
4. Dime qué ajustar. Cuando apruebes, empezamos la fase 3.

## 9. CI y APK de Android

- Ejecución: https://github.com/hisokauwu/hisokauwu/actions/runs/47537949181 → **success**.
- Guard de archivos protegidos: **OK** (no se tocó nada protegido).
- En el CI también pasan: **DRIVETEST 185/185** y **WORLDTEST 122/122**.
- Artefacto: `truck_drive_debug-arm64-edfff5c…` (APK arm64, zip de 118.1 MB; antes 107.6 MB). Los +10.4 MB son el modelo nuevo y sus texturas: confirma que el camión nuevo va dentro del APK.
- Descarga: en la página de la ejecución, apartado **Artifacts**.
- Desde aquí no se puede descargar el APK (la red del contenedor lo bloquea), así que no he abierto el paquete por dentro; la prueba en el Infinix GT30 Pro queda pendiente.
