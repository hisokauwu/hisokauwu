# Informe – Modelo Scania S730 y dirección progresiva (5 de diciembre de 2026)

Rama: `ccr-1eff2db8-f8t7ff`.

**Todo lo medido aquí se midió en el contenedor, no en el móvil.** No digo que el modelo o la dirección funcionen bien hasta que los pruebes en el Infinix GT30 Pro.

---

## 1. Informe de compatibilidad del ZIP (inspección previa)

### Contenido del ZIP
| Archivo | Tamaño | Nota |
|---|---|---|
| `scene.gltf` | 443 KB | Archivo principal (Sketchfab 15.55) |
| `scene.bin` | 71,8 MB | Geometría |
| `textures/carpaint_metallicRoughness.png` | 507 KB | Única textura |
| `license.txt` | 0,7 KB | CC BY 4.0, autor Asadawut.Kaewma |

### Estructura
- 593 nodos, 204 mallas, 16 materiales, sin animaciones ni esqueletos.
- Extensiones opcionales (ninguna obligatoria): `KHR_materials_specular` y `KHR_materials_clearcoat`. Godot las ignora; solo cambia un poco el brillo de la pintura y el cromado.
- **2.085.633 triángulos**: 19 veces más que el modelo anterior (109.172).

### Piezas encontradas
- **Ruedas:** 4 nodos separados (`WHEEL_LF`, `WHEEL_RF`, `WHEEL_LR`, `WHEEL_RR`). El origen de cada uno está en el eje de la rueda, así que **pueden girar y orientarse cada una por su cuenta**.
  - Delanteras: neumático sencillo.
  - Traseras: ruedas gemelas.
- **Cabina, chasis, ejes y quinta rueda:** son otras 180 piezas fijas, con nombres genéricos (`desirefx_me_…`).
- **No hay volante como pieza propia.** El interior de la cabina es una sola pieza negra.

### Orientación, escala y origen
- El modelo mira hacia +Z, con la izquierda en +X: el mismo sistema que la física del juego. No hay que girarlo.
- El origen está en el suelo, centrado.
- La escala original viene mal (el camión mediría 5 mm). Se escala para que el neumático delantero tenga el radio de la física (0,52 m): **× 1,2287**.

| Medida (escalado) | Scania | Modelo anterior |
|---|---|---|
| Batalla | **3,642 m** | 3,60 m |
| Vía delantera (centro de los neumáticos) | **2,049 m** | 2,19 m |
| Vía trasera (centro de las ruedas gemelas) | **1,794 m** | 2,19 m |
| Radio neumático delantero / trasero | 0,520 / 0,514 m | 0,52 m |
| Largo / alto / ancho con espejos | 6,15 / 4,08 / 3,00 m | 5,98 / 3,70 / 3,12 m |

---

## 2. Integración del modelo

**Cómo funciona:** la física ya no toma las ruedas del modelo 3D.
- Las posiciones de las ruedas están ahora en `vehicle_config.gd` (grupo Geometry), medidas en el Scania.
- El nuevo `truck_model.gd` carga `scene.gltf` (con `scene.bin` y `textures/` al lado), lo escala y lo coloca sobre esas ruedas.
- Si mañana cambias de modelo, la física no cambia.

**Copia de seguridad:** el modelo anterior sigue en la escena, oculto, sin tocar. Para volver a él basta poner `visual_model = "tractor_unit"` en `vehicle_config.gd`.

### Resultados (prueba `test_scania_model`, 9 comprobaciones, todas OK)
| Comprobación | Resultado |
|---|---|
| Archivos `scene.gltf`, `scene.bin`, `textures/`, `license.txt` en su sitio | OK (idénticos al ZIP, SHA-256 comprobado) |
| Materiales | OK: 204 piezas, 16 materiales, ninguna sin material, la textura carga |
| Rueda 3D sobre la rueda física | OK: delanteras desplazadas 0,2 mm, traseras 7 mm |
| Neumáticos en el suelo, parado | OK: entre 0 y 5,8 mm (el trasero del modelo es 6 mm más pequeño) |
| Neumáticos en el suelo, frenando fuerte desde 60 km/h | OK: entre −1,4 y +8,2 mm. Ni flotan ni atraviesan el suelo |
| Giro de las ruedas al rodar | OK: 15,79 rad en 8,21 m (esperado 15,78) |
| Dirección de las ruedas delanteras | OK: giran sobre su centro (Ackermann 41,1° / 30,3° a tope); las traseras no giran |
| Medidas del modelo | OK: 6,155 × 4,078 m |

**Créditos:**
- en pantalla: «Model: "Scania S730 2-Axle 2016" by Asadawut.Kaewma (Sketchfab) - CC BY 4.0»;
- atribución completa con los enlaces en `docs/CREDITS.md`;
- se conserva el `license.txt` original.

Capturas: `docs/screenshots/scania_2026-12-05/`.

---

## 3. Dirección

### Causa (medida antes de cambiar nada)
Se midió el ángulo de rueda y la aceleración lateral según cuánto se gira el volante táctil (270° = tope):

| 90 km/h, giro táctil | 27° | 68° | 135° | 202° | 270° |
|---|---|---|---|---|---|
| **Antes** | 0,16 g | 0,34 g | 0,52 g | 0,59 g | 0,61 g |
| **Ahora** | 0,04 g | 0,18 g | 0,34 g | 0,49 g | 0,61 g |

1. **A 80–90 km/h:**
   - Una curva de respuesta (`high_speed_response` 2,5) multiplicaba por 2,5 la sensibilidad cerca del centro.
   - Un toque mínimo ya giraba mucho y, a partir de media vuelta, casi no cambiaba nada.
   - Por eso era nervioso en el centro y «duro» al querer girar más: lo contrario de progresivo.
   - Un cambio de carril se hacía con solo 45° de giro táctil.
2. **A baja velocidad:**
   - La respuesta era lineal: 68° de giro táctil ya daban 8,8° de rueda.
   - Las ruedas giraban a 40 °/s, rápido para un camión.
3. La batalla y la vía nuevas apenas cambian la dirección: menos de 0,15° a tope.

### Cambios (no es «más sensibilidad»)
| Valor | Antes | Ahora | Por qué |
|---|---|---|---|
| `high_speed_response` | 2,5 | **1,0** (lineal) | La respuesta crece en proporción al giro |
| nuevo `steer_expo_low` | – | **0,5** | Centro suave a baja velocidad; el tope de 35° no cambia (para maniobrar) |
| nuevo `steer_expo_high` | – | 0,0 | En carretera, lineal |
| `steer_rate_deg` | 40 °/s | **30 °/s** | Velocidad de giro de ruedas de un camión al maniobrar |

No se ha tocado la sensibilidad, el volante táctil ni ningún control.

### Resultados (prueba `test_steering_progressive`, 7 comprobaciones, todas OK)
| Prueba | Resultado |
|---|---|
| Progresiva a 10/30/50/80/90 km/h | ¼ de volante = 13–25 % del ángulo máximo; ½ = 31–49 % (antes, a 90 km/h: 49 % y 80 %) |
| Maniobra a 10 km/h | Tope 35°, radio 5,6 m; ¼ de volante solo 4,6° |
| Cambio de carril de 3,5 m en 3 s a 80 y 90 km/h | Se necesitan **98°** de giro táctil (antes 45°); 0,25 g, derrape 0,2–0,3° |
| Volante a fondo a 80–90 km/h | 0,61–0,62 g (sigue habiendo margen para una emergencia) |
| Respuesta sin retraso | 90 % del giro en 0,18–0,33 s; cambio de lado en 0,15–0,20 s |
| Giro frenando | Ver la tabla de física |

---

## 4. Física: qué se mantiene y qué cambia

**No se ha cambiado:**
- frenos, ABS, reparto de frenada, cambio, embrague, retardador, limitador;
- suspensión, masa, centro de gravedad y tracción;
- `truck_wheel.gd` y `driver_assists.gd`.

**Solo cambian** las posiciones de las ruedas: las medidas reales del Scania.

| Prueba F4 | F4 | Ahora |
|---|---|---|
| 0–80 km/h | 20,4 s | 20,4 s |
| Limitador | 88,8 km/h | 88,8 km/h |
| Bajada 7 % sin pedales (retardador) | 90,9 km/h | 90,9 km/h |
| Frenada de emergencia 80 → 0 | 6,39 m/s², 38,2 m | 6,39 m/s², 38,1 m |
| Frenada fuerte en curva R 250 m | derrape 2,7° | **derrape 1,8°**, sin trompo |
| Frenada a fondo con 50 % / 100 % de giro | 1,6° / 2,0° | 0,7° / 2,1° |
| Vuelco por tropiezo a 50 km/h | vuelca | vuelca |
| Volantazo en llano | no vuelca | no vuelca |

**⚠️ Cambio importante en el vuelco:**
- La vía trasera real es más estrecha (1,79 m frente a 2,19 m).
- Ahora, chocando de lado contra un bordillo de 0,25 m **a 35 km/h el camión vuelca**. Antes llegaba a 71° y volvía.
- A 20 km/h sigue sin volcar.
- Es lo esperable con la medida real, pero revísalo al probar.

---

## 5. Pruebas automáticas

| Suite | Resultado |
|---|---|
| DRIVETEST | **178/178 OK** (antes 162; +9 del modelo, +7 de dirección progresiva) |
| WORLDTEST | **122/122 OK** |
| VIEWTEST | **80/80 OK** (+1: coste de dibujo del modelo) |

### Pruebas cambiadas, y por qué
1. **Referencias exactas de dirección** (8 valores): cambian por diseño. Las anteriores se dejan escritas en un comentario del código.
2. **Tres comprobaciones** de la curva antigua («respuesta lineal a baja velocidad», «≥ 0,15 g con 0,2 a 50 km/h», «0,2–0,5 g con 0,2 a 90 km/h») se cambian por las nuevas bandas progresivas.
3. **Volante de la cabina:** como el Scania no tiene volante como pieza, la comprobación ahora confirma eso. **En la vista de cabina el volante no gira.**
4. **Prueba del soplido del turbo:** fallaba también en el commit anterior al ejecutarla sola (temporización de los cambios de marcha). Ahora espera a que el sonido esté disponible. El sonido no se ha tocado.
5. **WORLDTEST**, conductor automático de las rutas:
   - ahora conoce la nueva curva de entrada;
   - también conoce el límite de giro que se mantiene al frenar (de F4). Sin eso, en las horquillas del mirador se abría 1,33 m;
   - ahora la peor desviación es 0,83 m (límite 1,2 m).

---

## 6. Android y rendimiento

| Medida (vista de persecución, fotograma completo con sombras) | Scania | Modelo anterior |
|---|---|---|
| Triángulos | 886.536 | 193.726 |
| Llamadas de dibujo | 411 | 61 |

**Qué se ha hecho para bajarlo**, sin tocar el archivo del modelo:
- Godot genera versiones simplificadas de cada pieza (LOD) al importar.
- El juego las usa antes (`lod_bias` 0,3).
- Las piezas de menos de 0,4 m no proyectan sombra.
- Así se pasó de 1,21 M a 0,89 M triángulos.

**Riesgos en el móvil:**
- El modelo es **4,6 veces más pesado en triángulos y 6,7 veces en llamadas de dibujo**. **No sé cuántos FPS dará en el Infinix GT30 Pro.**
- **El APK crece mucho:** el artefacto de la CI pesa **107,6 MB** (antes unos 43 MB). `scene.bin` y `license.txt` no entran en el APK; entra la versión importada del modelo (64 MB).
- Si el móvil va lento, el paso siguiente sería una **copia optimizada** del modelo (piezas unidas por material, menos triángulos), guardada aparte y sin tocar el original. Necesita tu aprobación.

---

## APK

- CI: ejecución 47526008658, commit `6c9c44c`. **Todos los pasos OK**, incluidas la protección de archivos, las pruebas de física y del mundo, la exportación y la verificación del APK.
- Artefacto: `truck_drive_debug-arm64-6c9c44c1fe375af425a6af55899b6714444da308` (107,6 MB), en la pestaña *Actions* de GitHub, ejecución del commit `6c9c44c`.

## 7. Archivos

**Añadidos**
- `assets/models/scania_s730/` (`scene.gltf`, `scene.bin`, `textures/carpaint_metallicRoughness.png`, `license.txt` y sus `.import`).
- `scripts/driving/truck_model.gd`.
- `docs/screenshots/scania_2026-12-05/` (4 capturas).
- Este informe.

**Modificados** (todos estaban ya en la lista permitida de la CI; la protección no se ha tocado)
- `scripts/driving/vehicle_config.gd`: geometría y dirección.
- `scripts/driving/truck_vehicle.gd`: ruedas desde la configuración y curva progresiva.
- `scripts/driving/driving_main.gd`: texto del crédito.
- `scripts/driving/drive_test.gd`, `scripts/driving/drive_view_test.gd`: pruebas.
- `scripts/world/world_test.gd`: conductor de prueba (no protegido).
- `docs/CREDITS.md`, `docs/DRIVING.md`, `docs/CHANGES.md`.

**No tocados:** mapa, carreteras, terreno, cámara, interfaz, controles, clima, otros vehículos, `scenes/driving.tscn`, `tractor-unit.glb`.

---

## 8. Problemas pendientes
1. **Rendimiento en el móvil sin medir** (ver punto 6).
2. **Vista de cabina:**
   - El interior del Scania es una sola pieza negra: se ve muy oscura y el volante no gira.
   - La cámara de cabina sigue en la posición del modelo anterior, que cae dentro de la cabina del Scania.
   - No la he movido porque pediste no tocar la cámara. Si quieres, propongo ajustarla en otra fase.
3. **Colisión de la cabina:** sigue siendo la caja anterior (hasta 3,6 m de altura; el Scania mide 4,08 m), porque está en la escena protegida. No afecta a la conducción normal; un puente muy bajo podría atravesar el techo.
4. **Vuelco contra bordillo a 35 km/h** (ver punto 4).
5. **Marca Scania:** la licencia CC BY cubre el modelo, no la marca ni los logotipos. Antes de publicar el juego habría que revisarlo.
6. **Herramienta `--whatif`:** no sirve para la geometría de las ruedas (se lee al arrancar). Lo tengo en cuenta en las medidas.

## Mensaje listo para copiar en Claude

> He probado en el Infinix GT30 Pro el APK del Scania. Rendimiento: [va fluido / va a ___ FPS / se calienta]. Modelo: [se ve bien / problema: ___]. Dirección a baja velocidad: [bien / todavía rápida / demasiado lenta]. A 80–90 km/h para cambiar de carril: [bien / necesito girar demasiado / todavía nervioso]. Vista de cabina: [ajusta la cámara al asiento del Scania / déjala]. [Si va lento: crea la copia optimizada del modelo sin tocar el original.]
