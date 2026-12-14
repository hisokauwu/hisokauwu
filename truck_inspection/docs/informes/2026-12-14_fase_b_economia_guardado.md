# Fase B: economía, propiedad de piezas y partida guardada (14 de diciembre de 2026)

**Hecho solo lo autorizado (fases A y B).** No he empezado la fase C.

No he tocado nada de esto:
- física, motor ni cajas (el camión conduce igual);
- archivos protegidos ni la lista de la CI;
- `export_presets.cfg`;
- mapa, carreteras, terreno, vegetación ni tráfico;
- modelo del camión ni controles.

## 1. Qué hace ahora el juego

- **Partida nueva = exactamente 50 000.** Solo cuando no existe ningún archivo de partida. Al cargar una partida (también después de actualizar el juego) el saldo **nunca** se reinicia.
- **Solo economía normal:** no hay modo gratis ni todo desbloqueado. Todo lo que se vende tiene precio. Solo es gratis lo de serie y el aspecto «original» de cada pieza.
- **Compra con vista previa:**
  - se prueban las piezas sobre una copia del camión;
  - **confirmar** cobra el total una sola vez, marca las piezas como tuyas, las monta y **guarda**;
  - **cancelar** no cobra nada y deja el camión como estaba;
  - sin dinero suficiente, no cambia nada.
- **Sin cobros dobles:** una pieza comprada vale 0 si la vuelves a montar, y un color ya pagado es gratis. Además, cada operación tiene un identificador único que nunca se cobra dos veces.
- **Se guarda:**
  - al salir;
  - cuando Android manda el juego al fondo;
  - después de cada compra;
  - **cada 2 minutos**.
- **Contenido de la partida:** dinero, piezas compradas, piezas montadas y **posición del camión**. Al abrir el juego, el camión aparece donde lo dejaste, parado y con el freno de mano. «Reiniciar» del menú sigue llevando al inicio del mapa.
- **Seguridad del archivo** (`user://savegame.cfg`):
  - tiene versión y suma de comprobación;
  - se escribe primero en un temporal, se comprueba, se guarda la copia `.bak` y se reemplaza;
  - si el archivo está dañado o editado a mano, se usa la copia;
  - si está **todo** dañado, **no** se crea una partida nueva con 50 000 encima: no se escribe nada en esa sesión y aparece un aviso;
  - los datos de versiones futuras se conservan.
- **Nombres genéricos** en todo el catálogo (L6 450, V8 770 Custom, 12-speed overdrive…). Los precios son los del plan aprobado.
- **Chasis y cabina:** solo el 4x2 y la cabina actual.
- **Motores y cajas:** de momento **solo se guardan**. No cambian la conducción hasta la fase C.

**Todavía no hay pantalla de taller** (fase D): el dinero y las compras aún no se ven en el juego. El único mensaje visible nuevo es el aviso de partida dañada.

## 2. Archivos

**Creados:**
- `truck_inspection/scripts/game/catalog_item.gd`: una pieza del catálogo (datos)
- `truck_inspection/scripts/game/truck_catalog.gd`: catálogo, precios y nombres genéricos; regla motor ≤ caja
- `truck_inspection/scripts/game/economy.gd`: saldo, cobros con identificador único y registro
- `truck_inspection/scripts/game/ownership.gd`: piezas compradas
- `truck_inspection/scripts/game/truck_setup.gd`: piezas montadas; corrige partidas editadas
- `truck_inspection/scripts/game/purchase_order.gd`: vista previa, total, confirmar y cancelar
- `truck_inspection/scripts/game/save_game.gd`: archivo con versión, escritura segura, `.bak` y recuperación
- `truck_inspection/scripts/game/game_state.gd`: lo une todo; guardado al salir, al ir al fondo, tras comprar y cada 2 minutos
- `truck_inspection/scripts/game/game_save_test.gd`: 84 pruebas automáticas
- `truck_inspection/scripts/game/save_world_test.gd`: prueba de reinicio real en el mapa (2 arranques)
- los `.uid` de esos scripts (los crea Godot)
- `truck_inspection/docs/SAVEGAME.md`: documentación técnica
- este informe y `datos_2026-12-14_fase_b/`

**Modificados:**
- `truck_inspection/scripts/world/world_drive.gd` (no protegido): carga la partida al arrancar, crea el mundo alrededor de la posición guardada y coloca el camión. Las pruebas automáticas no usan nunca la partida del jugador.
- `truck_inspection/docs/TESTING.md`: cómo ejecutar las pruebas nuevas.

**No tocado:** ningún archivo de `scripts/driving/`, `scenes/`, `assets/` ni `export_presets.cfg`, ni la configuración de la CI.

## 3. Pruebas (ejecutadas, resultados reales)

| Prueba | Resultado |
|---|---|
| Pruebas nuevas de economía y guardado (`game_save_test.gd`) | **PASS: 84 de 84** (`datos_2026-12-14_fase_b/pruebas_economia_guardado.txt`) |
| Reinicio real en el mapa: arranque 1 (partida nueva, viaje, compra, salir) | **PASS: 7 de 7** |
| Reinicio real en el mapa: arranque 2 (misma partida) | **PASS: 8 de 8.** Saldo 48 400 conservado, piezas y posición recuperadas (0,00 m y 0,0° de diferencia) |
| drivetest (después de la fase B) | ver sección 4 |
| viewtest (después de la fase B) | ver sección 4 |
| worldtest (después de la fase B) | ver sección 4 |
| La partida real `savegame.cfg` no la crea ninguna prueba | ver sección 4 |

**Lo que cubren las 84 pruebas:**
- catálogo: precios, nombres genéricos, solo el chasis y la cabina que existen;
- partida nueva = 50 000;
- vista previa sin tocar el camión;
- cancelar = 0;
- confirmar cobra exacto;
- confirmar dos veces = un solo cobro;
- pieza comprada = gratis al volver a montarla;
- sin dinero = no cambia nada;
- colores ya pagados;
- accesorios (quitar y volver a poner gratis, sin duplicados);
- reinicio (saldo, piezas y montaje);
- un saldo de 1 234 sigue siendo 1 234;
- guardado a los 2 minutos (y no antes), al ir al fondo y al salir;
- posición y orientación;
- archivo dañado → copia;
- saldo editado a mano → no se acepta;
- todo dañado → sin escribir y archivos intactos;
- falta el archivo principal → copia;
- solo queda el temporal → se usa;
- compatibilidad motor/caja y retardador;
- piezas nunca compradas en una partida editada → se vuelve a lo de serie;
- versión más nueva → se conservan sus datos.

## 4. Pruebas de siempre después de la fase B

Las 3 baterías de siempre, ejecutadas otra vez con el código de la fase B ya puesto:

| Prueba | Resultado | Antes (fase A) |
|---|---|---|
| drivetest (física y controles) | **PASA 199/199**, 0 fallos | 199/199 |
| viewtest (cámaras, cabina, HUD) | **PASA 89/89**, 0 fallos | 89/89 |
| worldtest (mapa, carreteras, árboles) | **PASA 95/95**, 0 fallos | 95/95 |
| game_save_test (nueva) | **PASA 84/84** | — |
| reinicio del mundo (nueva, 2 arranques) | **PASA 7/7 y 8/8** | — |

- Las pruebas de siempre no crean ni tocan la partida real (`savegame.cfg`): lo he comprobado, no existe después de las pruebas.
- Aviso honesto: mientras corrían estas baterías lancé por error una prueba corta de guardado a la vez (la regla es no correr dos Godot juntos). Las tres pasaron igualmente, sin ningún fallo.
- Listado completo de cada comprobación: `datos_2026-12-14_fase_b/suites_despues_fase_b.txt`.

Capturas del viewtest después de la fase B (se ven igual que en la fase A):

![Cámara exterior conduciendo](capturas_2026-12-14_fase_b/m4_chase_driving.jpg)

![Tablero](capturas_2026-12-14_fase_b/p2_dashboard.jpg)

## 5. Git y APK

- Rama: `ccr-1eff2db8-f8t7ff`. En este envío van 2 commits: el informe de la fase A y la fase B.
- El número de commit, el estado del push y el enlace de la APK te los doy en el mensaje del chat. La APK solo si la compilación de GitHub termina bien.
- Sin cambios en archivos protegidos, en la lista permitida del CI ni en `export_presets.cfg`.

## 6. No probado en el móvil

No he probado nada en el Infinix. Cuando instales la APK de esta fase:

1. La primera vez se crea la partida con 50 000.
2. Conduce un poco, cierra el juego (también a la fuerza desde recientes) y vuelve a abrirlo: el camión debe aparecer donde lo dejaste.

Las compras todavía no se ven porque falta la pantalla del taller (fase D).

**Me detengo aquí.** No empiezo la fase C sin tu autorización.
