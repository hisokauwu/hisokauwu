# Fase C: motores, cajas de cambios y limitador de velocidad (14 de diciembre de 2026)

## 1. Resumen

- **Cada motor del catálogo** tiene ahora su propia curva de par, su potencia, su corte de revoluciones, su freno motor y su inercia. El motor montado cambia de verdad cómo anda el camión.
- **Cada caja del catálogo** tiene sus marchas y relaciones, su marcha atrás, su tiempo de cambio y sus puntos de cambio. Las 4 funcionan en automático (D) y en manual (+/−).
  - La automática de 6 velocidades lleva **convertidor de par**.
  - La caja de serie trae el **retardador**. En las otras cajas, el retardador se puede comprar aparte.
- **Limitador de velocidad**:
  - viene a 120 km/h por defecto;
  - se ajusta de 5 en 5 km/h, entre 40 y 180;
  - se puede apagar del todo;
  - se guarda en la partida.

  Apagado, no queda ningún tope oculto de 120.
- El motor, la caja y el limitador se guardan y se recuperan al volver a abrir el juego. Solo se pueden montar piezas compradas:
  - comprar cobra una sola vez;
  - volver a montar una pieza que ya tienes es gratis.
- **No he probado nada en el móvil.** Todo lo de este informe se probó en el ordenador, con la física real del juego.

No he tocado:
- la dirección, la suspensión, los frenos, el agarre, el peso, la cámara ni los controles;
- el mapa ni el modelo;
- el catálogo: nombres, precios, relaciones y límites de par;
- los archivos protegidos, la lista permitida del CI ni `export_presets.cfg`.

## 2. Motores (curvas estimadas, nombres genéricos)

Todas las curvas se construyen igual a partir de los CV y el par del catálogo:
1. el par sube desde las 500 rpm;
2. hay una meseta de par máximo;
3. después, potencia constante hasta las 1.900 rpm;
4. al final, el corte: no hay potencia por encima del corte.

Los V8 dan más par abajo y cortan un poco antes. El freno motor y la inercia crecen con el tamaño del motor. **Son valores estimados para un juego, no datos de motores reales.**

![Curvas de par](capturas_2026-12-14_fase_c/curvas_de_par.jpg)

| Motor | CV | Par | Par máximo entre | Potencia máxima medida | Corte | Freno motor (N·m) |
|---|---|---|---|---|---|---|
| L6 420 | 420 | 2.100 N·m | 1.100 y 1.405 rpm | 420,5 CV | 2.100 rpm | 87,9 + 0,0879 × rpm |
| **L6 450 (de serie)** | 450 | 2.200 N·m | 1.100 y 1.437 rpm | 450,5 CV | 2.100 rpm | 90,0 + 0,0900 × rpm |
| L6 475 | 475 | 2.300 N·m | 1.100 y 1.450 rpm | 475,5 CV | 2.100 rpm | 92,0 + 0,0920 × rpm |
| L6 510 | 510 | 2.500 N·m | 1.100 y 1.433 rpm | 510,5 CV | 2.100 rpm | 95,9 + 0,0959 × rpm |
| L6 520 | 520 | 2.600 N·m | 1.100 y 1.405 rpm | 520,6 CV | 2.100 rpm | 97,8 + 0,0978 × rpm |
| L6 580 | 580 | 2.800 N·m | 1.100 y 1.455 rpm | 580,6 CV | 2.100 rpm | 101,5 + 0,1015 × rpm |
| V8 625 | 625 | 3.000 N·m | 950 y 1.463 rpm | 625,7 CV | 2.050 rpm | 105,1 + 0,1051 × rpm |
| V8 750 Custom | 750 | 3.600 N·m | 950 y 1.463 rpm | 750,8 CV | 2.050 rpm | 115,1 + 0,1151 × rpm |
| V8 750 Open Exhaust | 750 | 3.550 N·m | 950 y 1.484 rpm | 750,8 CV | 2.050 rpm | 114,3 + 0,1143 × rpm |
| V8 770 Custom | 770 | 3.700 N·m | 950 y 1.462 rpm | 770,8 CV | 2.050 rpm | 116,7 + 0,1167 × rpm |

**Cambio en el motor de serie:** antes de esta fase, la curva del juego daba como mucho 441 CV, aunque el catálogo dice 450. Ahora da 450 CV, igual que los demás motores, que se construyen con la misma regla. Por eso el camión de serie acelera un poco más arriba de vueltas. Los puntos de cada curva están en `datos_2026-12-14_fase_c/prueba_motores_cajas.txt`.

## 3. Cajas de cambios

Todas usan el mismo eje trasero, con relación 2,85: el eje no es una pieza del catálogo.

| Caja | Marchas | Relaciones (del catálogo) | Marcha atrás | Par máximo | Cambio | Otros |
|---|---|---|---|---|---|---|
| **12 directa (de serie)** | 12 | 14,93 … 1,00 | 13,0 | 2.800 N·m | 0,7 s | retardador incluido |
| 12 overdrive | 12 | 11,64 … 0,77 *(estimadas)* | 10,1 *(est.)* | 3.300 N·m | 0,7 s | retardador opcional |
| 6 automática | 6 | 4,70 · 2,21 · 1,53 · 1,00 · 0,76 · 0,67 *(estimadas)* | 4,8 *(est.)* | 2.400 N·m | 0,25 s | convertidor de par (× 1,9 al arrancar) |
| 16 overdrive | 16 | 11,72 … 0,69 *(estimadas)* | 10,2 *(est.)* | 3.800 N·m | 0,6 s | retardador opcional |

Compatibilidad, como ya estaba en la fase B:
- No se puede montar un motor con más par del que admite la caja. Por ejemplo, el V8 770 no va con la de 12 directa.
- No se puede añadir un retardador a la caja que ya lo trae.

## 4. Limitador

- Se cambia en el menú de pausa → **LIMITADOR DE VELOCIDAD…**. Tiene: ENCENDIDO / APAGADO, −5 / +5 km/h y VOLVER.
- Cada cambio se aplica al momento y se guarda en la partida.
- Apagado: no hay límite de velocidad. La máxima la deciden el motor, las marchas y el aire.
- Se mantienen el límite de la marcha atrás (12 km/h) y la velocidad que sujeta el retardador cuesta abajo (90 km/h).

![Limitador a 120](capturas_2026-12-14_fase_c/limitador_120.jpg)

![Limitador apagado](capturas_2026-12-14_fase_c/limitador_apagado.jpg)

En las capturas se ve el velocímetro del tablero, que solo llega a 120. Es uno de los archivos protegidos (ver la sección 7).

## 5. Pruebas (resultados reales)

### 5.1 Prueba nueva de motores y cajas: **PASA 69/69**

La primera vez dio **1 fallo**: la automática de 6 velocidades se quedaba en 1.ª. Después de 1.ª el motor caía a unas 900 rpm, y la regla de cambio no lo dejaba subir de marcha.

Lo arreglé así:
- en esa caja, la reducción automática empieza más abajo: a 800 rpm;
- la caja automática ya no reduce a una marcha de la que volvería a subir en seguida.

En las otras cajas, sus puntos de cambio siguen igual. La segunda pasada dio 64/64.

Después añadí 5 comprobaciones de la página del limitador:
- se abre con ENCENDIDO iluminado;
- 4 × −5 lo dejan en 100 km/h, aplicado y guardado cada vez;
- APAGADO quita el límite;
- +5 con el limitador apagado lo enciende a 105;
- nunca pasa de 180.

La pasada final, con todo, dio **69/69**.

**Aceleración de cada motor**, todos con la misma caja (16 overdrive), en llano y con el acelerador a fondo:

| Motor | 0–60 km/h | 0–80 km/h | 0–100 km/h |
|---|---|---|---|
| L6 420 | 12,7 s | 17,4 s | 23,8 s |
| L6 450 (serie) | 12,4 s | 16,8 s | 22,7 s |
| L6 475 | 12,2 s | 16,3 s | 22,0 s |
| L6 510 | 11,9 s | 15,8 s | 21,0 s |
| L6 520 | 11,8 s | 15,6 s | 20,7 s |
| L6 580 | 11,5 s | 14,9 s | 19,5 s |
| V8 625 | 11,4 s | 14,6 s | 18,8 s |
| V8 750 Custom | 10,9 s | 13,7 s | 17,2 s |
| V8 750 Open Exhaust | 10,9 s | 13,7 s | 17,2 s |
| V8 770 Custom | 10,9 s | 13,6 s | 17,0 s |

- Cada motor más fuerte es más rápido. Ninguno pasa de su corte de revoluciones.
- Por debajo de 30 km/h casi no hay diferencia, porque las ruedas no tienen agarre para más (el control de tracción lo frena).

**Subida al 7 %**, partiendo de 80 km/h, con 40 s a fondo:

| Motor | Velocidad al final |
|---|---|
| L6 420 | 104,6 km/h |
| L6 450 | 109,5 km/h |
| L6 580 | 124,0 km/h |
| V8 770 | 146,5 km/h |

El motor más fuerte mantiene más velocidad. Es una tractora sola, sin remolque: por eso sube tan rápido.

**Cada caja con el motor de serie**, en llano y a fondo:

| Caja | 0–80 km/h | 0–100 km/h | Marchas usadas hasta ~100 |
|---|---|---|---|
| 12 directa (serie) | 16,7 s | 22,9 s | 1 a 12 |
| 12 overdrive | 15,9 s | 21,1 s | 1 a 10 |
| 6 automática | 10,1 s | 16,2 s | 1 a 4 |
| 16 overdrive | 16,8 s | 22,7 s | 1 a 13 |

- La automática arranca mucho más fuerte, por el convertidor de par, y cambia sin cortar la fuerza: 0,25 s en vez de 0,7 s.
- Las revoluciones del motor coinciden con velocidad × marcha × eje en todas las cajas, con un error de 1 rpm o menos.

**Modo manual, en las 4 cajas:**
- + y − cambian una marcha cada vez;
- mientras estás en manual, la caja no cambia sola;
- no deja subir más allá de la última marcha;
- no deja reducir si el motor se pasaría de vueltas.

**Marcha atrás y punto muerto, en las 4 cajas:**
- en N, con el acelerador a fondo, el camión no se mueve y el motor sube libre a 2.105 rpm;
- en R va hacia atrás y se queda en el límite: entre 11,1 y 11,7 km/h.

**Limitador** (V8 770 con la 16 overdrive, a fondo):

| Ajuste | Velocidad |
|---|---|
| 120 (por defecto) | 119,0 km/h |
| 80 | 79,5 km/h |
| 80, en manual | 79,5 km/h |
| apagado | 170,5 km/h y seguía subiendo |

Una partida nueva empieza con el limitador encendido a 120.

**Freno motor**, soltando el acelerador 10 s desde 80 km/h, en llano:

| Situación | Pérdida de velocidad |
|---|---|
| L6 420 en marcha | −11,6 km/h |
| V8 770 en marcha | −12,0 km/h |
| en N | −8,0 km/h |

La diferencia entre motores existe, pero es **pequeña**.

**Retardador**, 40 s cuesta abajo al 7 % sin pedales, desde 85 km/h:

| Caja | Velocidad al final |
|---|---|
| 12 directa (retardador incluido) | 90,9 km/h |
| 12 overdrive sin retardador | 113,5 km/h |
| 12 overdrive con el retardador comprado | 90,9 km/h |

**Velocidad máxima sin limitador**, comparada con el cálculo (debía quedar a menos del 3 %):

| Combinación | Medida | Calculada |
|---|---|---|
| L6 450 + 12 directa (serie) | 138,9 km/h | 139,1 km/h |
| L6 420 + 6 automática | 153,7 km/h | 155,2 km/h |
| L6 580 + 12 directa | 142,0 km/h | 142,2 km/h |
| V8 625 + 12 overdrive | 172,1 km/h | 172,4 km/h |
| V8 770 + 16 overdrive | 189,6 km/h | 190,3 km/h |

El camión de serie no pasa de 144 km/h, porque llega al corte del motor en 12.ª.

### 5.2 Economía y guardado: **PASA 104/104**

Son las 84 comprobaciones de la fase B más 20 nuevas:
- se compran el V8 770 y la 16 overdrive y se cobran **una sola vez** 45.000;
- el camión las lleva al momento;
- volver a montar el motor y la caja de serie, o el V8 ya comprado, es **gratis**;
- sin dinero no se monta nada;
- una caja demasiado débil para el V8 se rechaza;
- el limitador apagado / a 95 / el máximo de 180 se guarda y se recupera tras reiniciar;
- una partida de la fase B, sin ajustes, carga con el limitador a 120 sin perder dinero;
- valores raros en el archivo se ignoran.

### 5.3 Reinicio en el mundo real (dos arranques del juego): **PASA 11/11 y 11/11**

**Primer arranque:**
1. Es una partida nueva, con 50.000.
2. Compro pintura y baliza, por 1.600.
3. Compro el L6 510 y la 16 overdrive, por 24.000; quedan 24.400.
4. El camión los lleva al momento: 2.500 N·m y 16 marchas.
5. Con el **menú de pausa real** pongo el limitador a 100 km/h.

**Segundo arranque**, con la misma partida:
- el saldo sigue en 24.400;
- se recuperan las piezas, el motor y la caja, y el limitador a 100;
- el camión está en su sitio, con 0,00 m y 0,0° de diferencia;
- **arranca en D con la caja de 16**: 19,6 km/h en 6.ª tras 6 s.

### 5.4 Pruebas de siempre, después de la fase C

| Prueba | Resultado | Fase A |
|---|---|---|
| drivetest (física y controles) | **PASA 199/199** | 199/199 |
| viewtest (cámaras, cabina, HUD) | **PASA 89/89** | 89/89 |
| worldtest (mapa, carreteras, árboles) | **PASA 95/95** | 95/95 |

- Todas se ejecutaron una detrás de otra, sin dos Godot a la vez.
- Ninguna creó la partida real del juego (`savegame.cfg`).

El camión de serie, comparado con la medida de la fase A:

| Medida | Fase A | Fase C |
|---|---|---|
| 0–80 km/h | 17,0 s | 16,7 s |
| 0–100 km/h | 23,5 s | 22,9 s |
| Máxima sin limitador | 140,0 km/h | 138,9 km/h |

Son diferencias pequeñas, por la curva del motor de serie, que ahora da 450 CV.

Listados completos en `datos_2026-12-14_fase_c/`.

## 6. Archivos

**Nuevos:**
- `truck_inspection/scripts/game/powertrain.gd`: datos de motores y cajas, y cómo se montan en el camión.
- `truck_inspection/scripts/game/limiter_menu.gd`: la página del limitador en el menú de pausa.
- `truck_inspection/scripts/game/powertrain_test.gd`: la prueba nueva (`--drivetest --powertest`).
- Los archivos `.uid` de esos 3, que crea Godot.
- `truck_inspection/docs/POWERTRAIN.md`: documentación técnica.
- Este informe, con `capturas_2026-12-14_fase_c/` y `datos_2026-12-14_fase_c/`.

**Modificados:**

| Archivo | Cambio |
|---|---|
| `scripts/driving/truck_drivetrain.gd` | convertidor de par, cambio de caja en marcha (`on_config_changed`), regla anti-vaivén de la caja automática |
| `scripts/driving/vehicle_config.gd` | curva del motor de serie a 450 CV; 2 valores nuevos del convertidor (apagado por defecto) |
| `scripts/driving/drive_test.gd` | solo la entrada `--powertest` |
| `scripts/game/game_state.gd` | aplica motor, caja y limitador al camión; guarda el limitador |
| `scripts/game/save_game.gd` | sección nueva `[settings]` |
| `scripts/game/game_save_test.gd` | 20 comprobaciones nuevas |
| `scripts/game/save_world_test.gd` | motor, caja y limitador en la prueba de reinicio |
| `scripts/world/world_drive.gd` | entrada del limitador en el menú y montaje del motor y la caja al empezar |
| `docs/SAVEGAME.md`, `docs/TESTING.md` | documentación |

Los 3 primeros están en la lista permitida del CI. Los demás no están protegidos.

## 7. Limitaciones

- **Velocímetros y sonido:** el velocímetro de la cabina, el del HUD y el sonido del V8 están en archivos protegidos que no he tocado. Por eso:
  - con el limitador apagado, los relojes pueden no marcar por encima de su escala;
  - todos los motores suenan como el actual.

  Para arreglarlo necesito tu permiso para añadir esos 3 archivos a la lista permitida del CI.
- **Sin taller todavía:** las compras aún no se hacen en el juego, porque falta la pantalla del taller (fase D). Lo que sí se puede usar ya es el limitador, desde el menú de pausa.
- **Freno motor:** la diferencia entre motores es pequeña: 0,4 km/h en 10 s entre el L6 420 y el V8 770.
- **Valores estimados:** las relaciones de 3 cajas, sus marchas atrás y todas las curvas de motor son estimaciones.
- **Sin probar en el móvil:** no he probado nada en el Infinix. Faltan el tacto, el rendimiento y cómo se siente cada motor.

## 8. Git y APK

- Rama: `ccr-1eff2db8-f8t7ff`. En el mensaje del chat te doy el número del commit, el estado del push y el enlace de la APK.
- La APK, solo si la compilación de GitHub termina bien.

**Me detengo aquí.** No empiezo la fase D ni la F sin tu autorización.
