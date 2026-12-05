# Informe – F1 Ruta progresiva y F2 Medición de la física (5 de diciembre de 2026)

Rama: `ccr-1eff2db8-f8t7ff`. Solo F1 y F2, como pediste. **No se ha cambiado ningún valor de física**. Tampoco se ha tocado la cámara, la lista de seguridad de la CI ni el mundo. No se ha empezado F3 ni las fases siguientes.

---

## F1 – Ruta del minimapa que se borra al avanzar

### Qué hace ahora
- La línea roja se dibuja **solo desde el camión hasta el destino**: lo ya recorrido desaparece poco a poco.
- **La bandera del destino se sigue viendo siempre.**
- La distancia que se muestra abajo es la longitud de la ruta que queda.
- **Si te sales de la ruta** (más de 30 m):
  - no se borra nada;
  - a los 2 s la ruta se recalcula desde donde está el camión.
- **El mapa completo usa la misma capa de ruta** que el minimapa, así que los dos muestran siempre lo mismo.
- **Cómo funciona por dentro:** 20 veces por segundo se busca el punto de la ruta más cercano al camión. La búsqueda mira solo los 300 m siguientes y nunca vuelve hacia atrás, así que una carretera paralela o un cruce no pueden "robar" el progreso.

### Archivo modificado
`scripts/world/world_minimap.gd` (no está protegido).

### Pruebas nuevas (`test_route_progress`, 8 comprobaciones)
Se recorren 3 rutas en pasos de 4 m, con el camión a 3 m del eje (en su carril):

| Ruta | Resultado |
|---|---|
| Parador → polígono industrial (3,1 km) | OK: solo se acorta, ≤ 4,0 m por paso, empieza a ≤ 3,0 m del camión, distancia exacta (0,00 m de error) |
| Autopista → mirador por las horquillas (1,5 km) | OK: ≤ 4,61 m por paso, ≤ 3,01 m del camión |
| La misma ruta en sentido contrario | OK: ≤ 4,24 m por paso, ≤ 3,01 m del camión |
| Fuera de la ruta (150 m) | OK: no se borra nada y se recalcula desde el camión (0,0 m) |
| Mapa completo | OK: 2976 m en el minimapa = 2976 m en el mapa completo = 2976 m por recorrer |

### Fallos encontrados y corregidos
1. **Ruta que empezaba lejos del camión (hasta 410 m)** al cambiar de destino justo después de mover el camión.
   - Causa: la posición del camión que usa el minimapa era del fotograma anterior.
   - Arreglo: al calcular la ruta se toma la posición actual. Es un fallo real del juego (por ejemplo, tras la recuperación de un vuelco).
2. **Inicio de la ruta a 7,9 m del camión en un cruce.**
   - Causa: si el punto más cercano quedaba unos centímetros por detrás del progreso, se descartaba y se tomaba otro más adelante.
   - Arreglo: ahora se mantiene en el progreso actual.
3. **Esquinas cerradas de los cruces.** En cada giro de un cruce, la línea de ruta forma un ángulo de unos 90°. Un camión que va 3 m por dentro de esa esquina está a la misma distancia de los dos tramos, así que la ruta puede saltar 2 × 3 × tan(θ/2) m de golpe. Es pura geometría, no un fallo.
   - En esas esquinas (giros de más de 45°) la prueba usa ese límite geométrico.
   - En el resto se mantiene el límite de 7 m por paso.
   - Se cumple con margen: el peor caso queda 0,95 m por debajo del límite.
   - **Revisa este punto:** es la única regla de la prueba que distingue un caso.

---

## F2 – Medición de la física actual (sin cambiar nada)

**Cómo se mide:**
- Con `-- --drivetest --measure`. Imprime las medidas y no suma comprobaciones: las 150 de DRIVETEST siguen igual.
- Las medidas usan pistas propias: una recta de 10 km, una bajada del 7 % de 4 km y una curva de R 250 m.
- `--whatif=nombre=valor` permite medir una propuesta **solo en memoria, durante la prueba**. No se guarda nada y los archivos protegidos no cambian.

### Resultados frente a los objetivos (tractora sola, 8,2 t)

| Prueba | Medido ahora | Objetivo | Estado |
|---|---|---|---|
| 0–80 km/h en llano | **12,9 s** (0–60 en 9,3 s; 155 m) | 18–25 s | ❌ demasiado rápido |
| Velocidad máxima en llano | 89,2 km/h | 90 ± 2 | ✅ |
| Sin limitador | 142,5 km/h | – | (dato) |
| **Bajada del 7 %, sin frenar** | **121 km/h** a los 3,5 km (sigue subiendo) | ≤ 92 km/h | ❌ no hay retardador |
| Bajada del 7 %, frenando | Mantiene 80 km/h con el 2 % de freno | – | ✅ |
| Subida de presión de freno al 90 % | 0,40 s | 0,35–0,5 s | ✅ (no hace falta cambiarlo) |
| Frenada fuerte en recta, 80 → 0 km/h | 35,1 m, **6,93 m/s²**, sin bloqueo, desvío 0,00 m | 5,5–6,5 m/s² | ⚠️ algo fuerte |
| **Frenada a fondo con giro al 50 %** | **Trompo**: derrape de 38° ya por encima de 30 km/h | sin trompo | ❌ |
| **Frenada fuerte en curva R 250 m** | **Trompo**: derrape de 52°, rumbo girado 68° | derrape < 3°, sin trompo | ❌ |
| Aceleración lateral con el volante a fondo a 80 km/h | **0,65 g** | 0,5 g (tractora) | ❌ demasiado agarre / desliza |
| Velocidad de giro de las ruedas a 80 km/h | **40 °/s** | 6–10 °/s | ❌ demasiado brusco |

### Diagnóstico

**1. Cambio de dirección brusco al frenar en curva (lo más grave)**
- La tractora vacía lleva poco peso atrás (60 % delante).
- Aun así, los frenos traseros (13 000 N·m por rueda) son más fuertes que los delanteros (11 000 N·m).
- Medido: en la frenada en recta las ruedas traseras ya usan todo su agarre para frenar, por eso nunca actúa el ABS.
- En curva no queda agarre lateral atrás y el camión hace un trompo.

**2. Velocidad en bajada.** No hay retardador ni freno de escape: en una bajada del 7 % el camión pasa de 120 km/h. El limitador solo corta el acelerador.

**3. Aceleración.** Unos 49 kW/t (400 kW para 8,2 t). Es correcto para una tractora real vacía. La sensación de peso de los juegos de camiones viene sobre todo del remolque cargado (fase futura).

**4. Dirección.**
- El límite de giro deja llegar a 0,65 g.
- Las ruedas giran a 40 °/s a cualquier velocidad.
- Resultado: a 80 km/h el giro es casi instantáneo.

**5. Corrección sobre lo que dije en el plan.** La subida de presión de freno (0,40 s al 90 %) ya está dentro del objetivo: no propongo cambiarla.

---

## Propuesta exacta de cambios (NO aplicada: espera tu aprobación)

### `vehicle_config.gd`
| Valor | Ahora | Propuesto | Efecto medido (en memoria, con `--whatif`) |
|---|---|---|---|
| `brake_torque_rear` | 13000 | **5000** | **Curva R 250:** derrape de 52° → 2,6°, sin trompo.<br>**Frenada + giro:** derrape por encima de 30 km/h de 38° → 5°.<br>**Recta:** 6,93 → 6,57 m/s², 35,1 → 37,0 m, sin bloqueo |
| `torque_nm` (curva de par) | pico 2500 N·m | **× 0,8** (pico 2000 N·m, unos 320 kW) | **0–80 km/h:** 12,9 → **18,4 s**, junto con `shift_time` |
| `shift_time` | 0,45 s | **0,9 s** | Cambio de marcha más pesado (incluido en la medida de arriba) |
| `max_lateral_g` | 0,66 | **0,5** | Volante a fondo a 80 km/h: 0,65 → **0,49 g** |
| nuevo `steer_rate_high_deg` | – | **10 °/s a 80 km/h** (40 °/s por debajo de 20 km/h, con transición suave) | Probado con 10 °/s fijo: las ruedas giran a 10 °/s. Falta el código de la transición. |
| nuevo `retarder_torque` | – | **2500 N·m** en la transmisión | **Sin medir** (necesita código nuevo) |

### `truck_drivetrain.gd`
- **Retardador:** se activa solo al soltar el acelerador por encima del límite + 1 km/h, y frena por la transmisión.
- Cálculo: el 7 % con 8,2 t pide unos 1000 N·m en la transmisión, así que 2500 N·m tienen margen de sobra.
- Se medirá con la prueba de bajada (objetivo ≤ 92 km/h).

### `truck_vehicle.gd` (ya está en la lista permitida, pero es física: también espera tu aprobación)
**1. Transición de la velocidad de giro según la velocidad** (punto anterior).

**2. El ángulo máximo de giro no se abre de golpe al frenar.**
- Ahora, con el volante quieto, el ángulo permitido crece al bajar la velocidad: en la curva pasa de 0,8° a 4,1°, y con el volante a fondo de 3,4° a 35°.
- Por eso el camión "se mete" hacia dentro: en la medida, 3,3 m hacia el interior con la propuesta de frenos.
- Propuesta: que el límite crezca como mucho a unos 4 °/s.
- **Sin medir todavía.**

### `truck_wheel.gd` y `driver_assists.gd`
**Sin cambios propuestos.** Las mediciones no muestran problemas en esa parte.

### Lista de seguridad de la CI
Para F4 habría que añadir `vehicle_config.gd` y `truck_drivetrain.gd` a la lista de archivos permitidos. **No se ha tocado.**

**Cómo se haría F4:**
- se aplica cada cambio y se mide de nuevo con `--measure`;
- se añaden pruebas de aprobado/suspenso con estos objetivos: frenada en curva, bajada y 0–80;
- las 150 pruebas actuales deben seguir pasando.

---

## Pruebas (en el contenedor, no en el móvil)

| Suite | Resultado |
|---|---|
| WORLDTEST | **122/122 OK** (114 + 8 nuevas) |
| DRIVETEST | **150/150 OK** (sin cambios en las comprobaciones) |
| VIEWTEST | **79/79 OK** |
| Medición F2 | Completa (17 medidas) |

**Error mío durante el trabajo:**
- Uno de los commits (3597f2c) tenía un error de sintaxis en el modo de medición, y su APK falló en la CI.
- Lo corregí en 940f17a y la suite de conducción volvió a dar 150/150.
- También corregí el control de la prueba de curva: oscilaba, y la primera medida en curva no era válida. La versión válida es la de este informe.

## Archivos modificados
- `scripts/world/world_minimap.gd`: ruta progresiva.
- `scripts/world/world_test.gd`: pruebas de F1.
- `scripts/driving/drive_test.gd`: modo de medición; está en la lista permitida y no cambia ninguna comprobación.
- `docs/WORLD.md`, `docs/CHANGES.md`, este informe.

## Problemas pendientes
- **No he medido nada en el Infinix GT30 Pro.**
- El retardador y el límite de giro al frenar están propuestos, pero sin medir: necesitan código en archivos protegidos.
- Con la propuesta, la frenada fuerte con giro deja todavía unos 5° de derrape por encima de 30 km/h (el objetivo es menos de 3°). Lo ajustaría en F4 junto con el límite de giro.
- La cámara (F3) sigue pendiente de que tú lo autorices.

## Mensaje listo para copiar en Claude

> He revisado el informe de F1 y F2. En el móvil, la ruta del minimapa [se borra bien / tiene este problema: ___]. Apruebo los cambios de física propuestos [todos / solo: ___] y añadir `vehicle_config.gd` y `truck_drivetrain.gd` a la lista permitida para F4. [O bien: pasa primero a F5 (trazado del mapa en blueprint.json).]
