# Informe – F4 Física del camión (5 de diciembre de 2026)

Rama: `ccr-1eff2db8-f8t7ff`.

**Archivos autorizados:**
- `vehicle_config.gd` y `truck_drivetrain.gd`: añadidos a la lista de seguridad de la CI.
- `truck_vehicle.gd`: ya estaba en la lista.
- **El resto del guardián de la CI no ha cambiado.**

**No se han tocado:** `truck_wheel.gd`, `driver_assists.gd`, el mundo ni la cámara.

> **La física NO está terminada** hasta que la pruebes y la apruebes en tu Infinix GT30 Pro. Todo lo de abajo está medido en el PC de pruebas, no en el móvil.

---

## 1. Resultados medidos: antes → ahora (tractora sola, 8,2 t)

| Prueba | Antes | Ahora | Objetivo | Estado |
|---|---|---|---|---|
| 0–80 km/h en llano | 12,9 s | **20,4 s** | 18–25 s | ✅ |
| Velocidad máxima en llano (limitador) | 89,2 km/h | **88,8 km/h** | 90 ± 2 | ✅ |
| **Bajada del 7 % de 3,5 km sin pedales** | 121 km/h y subiendo | **91 km/h estable** (retardador al 16 %) | ≤ 92 km/h | ✅ |
| Bajada del 7 % sujetando 80 km/h con el freno | 80 km/h | 80 km/h | – | ✅ |
| Frenada de emergencia en recta, 80 → 0 | 35,1 m, 6,93 m/s² | **38,2 m, 6,39 m/s²**, sin bloqueo, desvío 0,00 m | 5,5–6,5 m/s² | ✅ |
| Subida de presión de freno al 90 % | 0,40 s | 0,40 s | 0,35–0,5 s | ✅ (sin cambio) |
| **Frenada fuerte en curva R 250 m a 80 km/h** | **trompo: 52°**, rumbo girado 68° | **2,7°, sin trompo**, rumbo 13° | < 3°, sin trompo | ✅ |
| Frenada a fondo + volante al 50 % a 80 km/h | trompo: 38° por encima de 30 km/h | **1,6°** | sin trompo | ✅ |
| Frenada a fondo + volante al 100 % a 80 km/h | trompo: 36° | **2,0°** | sin trompo | ✅ |
| Velocidad de giro de las ruedas | 40 °/s a cualquier velocidad | **40 °/s a 10 km/h, 25 a 50 km/h, 10 a 80 km/h** | 6–10 °/s a 80 km/h | ✅ |
| Ángulo de las ruedas al frenar en curva con el volante quieto | 0,8° → 4,1° (se cerraba la curva) | **0,8° → 1,1° por encima de 30 km/h** | sin cambios bruscos | ✅ |
| Giro estable (volante a fondo, 80 km/h) | 0,65 g | 0,65 g | – | sin cambio, a propósito (ver punto 4) |
| Vuelco al chocar de lado contra un bordillo a 50 km/h | vuelca | **vuelca** | debe seguir siendo posible | ✅ igual que antes |

---

## 2. Qué se cambió y por qué

| Mejora pedida | Cambio | Archivo |
|---|---|---|
| 1. Frenos equilibrados | Traseros 13 000 → **5000 N·m** por rueda, delanteros 11 000 → **10 500 N·m**. La tractora vacía lleva el 60 % del peso delante. | `vehicle_config.gd` |
| 2. Sin trompos al frenar girando | Lo anterior, más el ABS con "círculo de fricción" (punto 5) | – |
| 3. Dirección más lenta con la velocidad | 40 °/s hasta 20 km/h, bajando suavemente a **10 °/s a 80 km/h** | `truck_vehicle.gd`, `vehicle_config.gd` |
| 4. Sin cambios bruscos del ángulo al frenar | Al frenar por encima de 30 km/h, el límite de giro casi no se abre (0,5 °/s). Antes, con el volante quieto, las ruedas giraban más al bajar la velocidad y el camión "se metía" en la curva. Por debajo de 10–30 km/h se abre normalmente, para poder girar en un cruce después de frenar. | `truck_vehicle.gd` |
| 5. Mejor agarre al frenar y girar a la vez | El ABS limita la frenada de cada rueda al agarre que le queda después de la fuerza lateral que ya usa en la curva | `truck_vehicle.gd` |
| 6. Menos aceleración | Par máximo 2500 → **1800 N·m** (unos 240 kW). El recorte está sobre todo por encima de 1400 rpm, así que arrancar y subir cuestas siguen bien. Cambio de marcha 0,45 → **0,7 s**. | `vehicle_config.gd` |
| 7. Retardador | **Nuevo retardador de transmisión** de 2500 N·m. Al soltar el acelerador entra solo por encima de 90,5 km/h y está a pleno a 93 km/h. | `truck_drivetrain.gd`, `vehicle_config.gd` |
| 8. Limitador de 90 km/h | Sin cambios; sigue funcionando (88,8 km/h) | – |
| 9. Peso, suspensión y vuelco | Masa, centro de gravedad, suspensión y neumáticos **sin cambios** | – |
| 10. No "apagar" la dinámica | No se ha desactivado nada: el camión sigue derrapando si se fuerza (por ejemplo, a 3 km/h con el volante a fondo) y sigue volcando contra un bordillo | – |

**Ajustes que salieron de las pruebas:**

**Primera marcha para arrancar (antes 2.ª).**
- Con menos par, en 2.ª el motor se ahogaba y la caja bajaba a 1.ª y volvía a subir (2-1-2): la prueba "sin hunting" falló.
- En 1.ª arranca limpio: 1-2-3…11.
- En la cuesta del 8 % sube 18,8 m en 6 s (antes 13 m).

**Embrague 3500 → 2500 N·m.**
- En 1.ª, el arranque tras cambiar de R a D daba un tirón de 27,2 m/s³ (el límite es 25).
- Con 2500 da 23,8 m/s³.
- Se mantiene la misma proporción que antes: 1,4 veces el par del motor.

**Cambio de marcha de 0,7 s (no 0,9).** Con 0,9 s el camión casi se paraba en la cuesta del 8 % durante el cambio.

---

## 3. Pruebas (en el contenedor, no en el móvil)

| Suite | Resultado |
|---|---|
| DRIVETEST | **162/162 OK** (150 + 12 nuevas) |
| VIEWTEST | **79/79 OK** |
| WORLDTEST | **122/122 OK** (las 6 rutas automáticas por todo el valle siguen dentro de su carril) |

**12 comprobaciones nuevas (`test_handling`):**
- 0–80 km/h entre 18 y 25 s;
- limitador a 90 ± 2 km/h;
- bajada del 7 % sin pedales ≤ 92 km/h, con el retardador activo;
- frenada de emergencia entre 5,5 y 6,5 m/s², sin ruedas bloqueadas y recta;
- presión de freno al 90 % en 0,35–0,5 s;
- frenada en curva R 250 m con menos de 3° de derrape, sin trompo;
- el ángulo de las ruedas no se abre al frenar en curva;
- frenada a fondo con giro al 50 % y al 100 % sin trompo;
- dirección más lenta con la velocidad;
- volantazos en llano sin volcar;
- **el vuelco sigue siendo posible**: contra un bordillo a 50 km/h vuelca; a 20 km/h no.

**Pruebas existentes que se ajustaron (revísalas, por favor):**

1. **"Ángulo y giro idénticos a antes" a 50, 70 y 90 km/h (3 valores de referencia).**
   - Las ruedas ahora llegan al tope más despacio a velocidad (mejora 3), y el ángulo final sale entre 0,02° y 0,04° más bajo.
   - Esas referencias venían de un cambio anterior que debía ser solo visual. Ahora la física cambia a propósito, así que he puesto los valores nuevos con **la misma tolerancia estricta**.
   - Las otras 5 referencias no cambian.

2. **"Tracción solo trasera".** Antes medía el par en un único instante, a los 3 s. Con el cambio de marcha más largo, ese instante caía justo en medio de un cambio (par 0). Ahora se mira en cada instante durante 3 s, lo que es **más estricto**.

3. **VIEWTEST: control de crucero y pausa.**
   - Después de la prueba de los intermitentes, el camión iba algo torcido. Con la aceleración más lenta llegaba a chocar con el lateral del bloque de la cuesta de la pista de pruebas (a 38 km/h bajaba de golpe a 31 km/h).
   - Ahora se vuelve a poner en la recta, a la misma velocidad, antes de esas pruebas.
   - Los límites son los mismos.

**Ningún límite se ha hecho más permisivo.**

---

## 4. Lo que debes saber (honestamente)

**El vuelco sigue siendo posible, pero solo "tropezando".** Contra un bordillo, un desnivel o un obstáculo de lado, a partir de unos 50 km/h vuelca.
- Con volantazos en llano no vuelca, ni antes ni ahora. El límite de giro de 0,66 g que ya existía lo mantiene por debajo del punto de vuelco.
- En cuestas laterales tampoco vuelca: desliza antes. El modelo aplica las fuerzas de los neumáticos 0,35 m por encima del suelo (una simplificación de un arreglo anterior), y eso sube el punto de vuelco por encima del agarre.
- No lo he cambiado porque pediste conservar el comportamiento. Si quieres que pueda volcar en curvas muy rápidas, sería un ajuste aparte.

**No he bajado `max_lateral_g`** (de 0,66 a 0,5, como propuse en F2) porque no estaba en tu lista. Además, las pruebas existentes exigen 0,55–0,72 g con el volante a fondo a 90 km/h. El giro rápido sigue igual de "fuerte"; lo que cambia es que las ruedas giran más despacio.

**Derrape al final de la frenada.** Con el volante a fondo hasta pararse, cerca de 3 km/h la medida marca "derrape" de 21°. No es un trompo: es la geometría de un giro muy cerrado a paso de peatón, con las ruedas a 32°. Por encima de 30 km/h el derrape es de 2,0°.

**Sensación al conducir:**
- El camión acelera más despacio: 0–30 km/h en 6,4 s.
- Frena algo menos fuerte que antes: 38 m desde 80 km/h, antes 35 m.
- A velocidad, la dirección responde más suave.
- En bajadas, al soltar el acelerador, el retardador sujeta solo a unos 91 km/h.

**Pendiente:**
- Todavía no hay un indicador del retardador en el salpicadero.
- No se puede activar a mano.
- No actúa con el control de crucero por debajo de 90 km/h: eso está en `driver_assists.gd`, que no está autorizado.

**Rendimiento:** el cálculo añadido es mínimo (unas operaciones por rueda). La prueba de coste da 99 µs por tick en el PC (límite 1 ms). **No lo he medido en el móvil.**

---

## 5. Archivos modificados

- `scripts/driving/vehicle_config.gd`: valores nuevos, todos comentados con el valor anterior.
- `scripts/driving/truck_drivetrain.gd`: retardador.
- `scripts/driving/truck_vehicle.gd`: velocidad de giro según la velocidad, ángulo retenido al frenar y ABS con círculo de fricción.
- `scripts/driving/drive_test.gd`: `test_handling`, mediciones de vuelco (bordillo, cuestas laterales, volantazos) y de velocidad de giro, además de `--dtonly=` y `--whatif=`.
- `scripts/driving/drive_view_test.gd`: recolocación antes del control de crucero y más datos en los mensajes de fallo.
- `.github/workflows/godot-android-debug.yml`: 2 archivos añadidos a la lista permitida, con comentario.
- `docs/DRIVING.md`, `docs/CHANGES.md` y este informe.

---

## 6. Cómo probarlo en el Infinix GT30 Pro

1. Instala el APK ARM64 de GitHub Actions (enlace en el mensaje de entrega).
2. **Aceleración:** acelera a fondo en llano. Debería tardar unos 20 s en llegar a 80 km/h.
3. **Frenada en curva:** en una curva de la autopista a unos 80 km/h, frena fuerte sin mover el volante. El camión debe seguir la curva, sin girar de golpe ni cruzarse.
4. **Frenada con giro:** a 80 km/h en recta, frena a fondo y gira el volante a la vez. No debe hacer un trompo.
5. **Dirección:** a 80 km/h, gira el volante: las ruedas responden más suaves que antes. Despacio, en el parador, la dirección sigue rápida.
6. **Bajada:** en la bajada más larga, suelta el acelerador. Debe quedarse en unos 90–91 km/h sin tocar el freno.
7. Toca el reloj dos veces y apunta los FPS.

## 7. Mensaje listo para copiar en Claude

> He probado la física de F4 en el móvil. Aceleración: [bien / demasiado lenta / rápida]. Frenada en curva: [bien / problema: ___]. Dirección a 80 km/h: [bien / demasiado lenta / rápida]. Retardador en bajada: [bien / problema: ___]. FPS: __. [Apruebo la física / Ajusta esto: ___]. No empieces el mundo nuevo hasta que yo lo diga.
