# Fase D: taller, personalización, compras y dinero en pantalla (15 dic 2026)

Hice **solo la Fase D**. No empecé la Fase E ni la F.

## Resumen corto

- **Dinero en pantalla:** arriba al centro, debajo del reloj, sin tapar ningún control. Muestra el saldo real de la partida. Una partida nueva empieza con **$ 50 000**. Al cargar una partida se ve el saldo guardado. Después de cada compra cambia al instante.
- **Taller:** se abre en el menú de pausa con **TALLER…**. Tiene 9 categorías: Motores, Cajas de cambios, Retarder, Pintura de cabina, Pintura del chasis, Ruedas, Interior, Accesorios y Más piezas.
- **Vista 3D:** usa el mismo camión, en un mundo aparte. El camión que manejas no cambia hasta que confirmas. Puedes girarlo con el dedo y acercarlo o alejarlo. Hay vistas 3/4, frente, lado, atrás, arriba y cabina.
- **Compra:**
  - Antes de pagar ves el precio de cada cambio, el total y cuánto te queda.
  - Hay que confirmar.
  - Se cobra una sola vez.
  - Si no te alcanza, no se cobra nada y nada cambia.
  - Lo que ya compraste se instala gratis.
  - SALIR o el botón atrás de Android cancela sin cobrar.
- **Guardado:** todo queda guardado (dinero, piezas compradas, motor, caja, retarder, pinturas, llantas, interior y accesorios) y vuelve igual al reiniciar el juego. Está probado con dos arranques reales.

## Archivos

**Nuevos**
- `scripts/game/money_hud.gd`: el dinero en pantalla.
- `scripts/game/garage_ui.gd`: la pantalla del taller, con los textos en español.
- `scripts/game/garage_preview.gd`: el camión 3D del taller, en su propio mundo.
- `scripts/game/truck_looks.gd`: pone la pintura, las franjas o llamas, las llantas, la parrilla, la visera, los vidrios, los faros y el interior sobre el modelo.
- `scripts/game/truck_accessories.gd`: los 10 accesorios, hechos con formas simples, sin recursos externos.
- `materials/garage/truck_paint.gdshader`: el shader de pintura. Respeta las sombras y líneas de la textura original.
- `scripts/game/garage_test.gd`: la prueba del taller (77 comprobaciones).
- `docs/GARAGE.md`: la documentación técnica.

**Modificados** (ninguno está protegido)
- `scripts/game/game_state.gd`: `apply_looks()`. La apariencia comprada se pone en el camión al arrancar, al cargar y después de cada compra.
- `scripts/world/world_drive.gd`: la entrada TALLER… del menú, el dinero en pantalla y el arranque de la prueba.
- `scripts/game/save_world_test.gd`: la prueba de reinicio ahora también revisa la apariencia y el dinero en pantalla.
- `docs/TESTING.md` y `docs/SAVEGAME.md`.

**No toqué**
- La física, la dirección, la suspensión, los frenos ni el agarre.
- La cámara, el mapa, las carreteras, la vegetación ni el tráfico.
- Los controles de manejo, los workflows, la allowlist del CI ni `export_presets.cfg`.
- `driving_camera.gd`, `truck_model.gd`, `truck_wheel.gd`, `driver_assists.gd`, `ui_dashboard.gd`, `cab_instrument_cluster.gd` ni `engine_audio.gd`.
- El modelo del camión y sus archivos.

## Categorías que funcionan

Solo aparecen piezas que existen en el catálogo y que el modelo puede mostrar de verdad.

| Categoría | Qué hay |
|---|---|
| Motores | 10 motores: nombre, precio, CV, par, comprado, instalado y si es compatible con la caja elegida |
| Cajas de cambios | 4 cajas: marchas, todas las relaciones, par máximo, si trae retarder, comprada e instalada |
| Retarder | 1. No se puede poner con la caja de 12 directa, porque ya trae uno |
| Pintura de cabina | 12 colores u original. Franjas (rojo, azul, negro, blanco). Llamas (naranja, azul) |
| Pintura del chasis | 12 colores u original |
| Ruedas | Color de llantas (12 colores u original) |
| Interior | Tablero, asientos (cuero negro, marrón o rojo; tela gris o azul), puertas y techo, volante (cuero o madera), luz de las pantallas, luz de la cabina |
| Accesorios | Barra de luces, deflector, baliza, bocinas, faros auxiliares, defensa, faldones, luces LED, faldillas, escapes verticales |
| Más piezas | Parrilla y parrilla inferior (cromo, negro o color cabina), color de visera, polarizado, tono de faros. El chasis 4x2 y la cabina alta aparecen como "de serie", porque son los únicos que existen |

Si eliges un motor que la caja no aguanta, la fila lo dice claro: "Demasiado par para la Caja de 12 directa (máx. 2800 N·m): elige antes una caja más fuerte". El botón ELEGIR queda apagado y no se puede comprar.

## Capturas

Todas son de la prueba automática en el mundo real, a 1280×720 (`capturas_2026-12-15_fase_d/`).

| Captura | Qué muestra |
|---|---|
| `01_conduccion_dinero.jpg` | Manejando: $ 50 000 arriba, sin tapar controles |
| `03_taller_engines.jpg` | Taller: motores con CV, par, precio e INSTALADO |
| `04_taller_gearboxes.jpg` | Cajas con relaciones y par máximo |
| `06_taller_cab_paint.jpg` | Pintura, franjas y llamas |
| `09_taller_interior.jpg` | Interior |
| `10_taller_accessories.jpg` | Accesorios |
| `11_taller_more.jpg` | Más piezas |
| `12_incompatible.jpg` | Aviso de motor incompatible |
| `13_vista_previa_cambios.jpg` | Vista previa: cabina roja, franjas, defensa, barra de luces, llantas doradas |
| `14_vista_frente.jpg`, `15_vista_atras.jpg`, `17_vista_girada.jpg` | Otros ángulos |
| `16_vista_cabina.jpg` | Interior con asientos de cuero marrón |
| `18_sin_dinero.jpg` | No alcanza el dinero: falta $ 1 500 y CONFIRMAR está apagado |
| `19_confirmar_compra.jpg` | Confirmación con cada precio, el total y el saldo después |
| `20_compra_hecha.jpg` | Compra hecha |
| `21_conduccion_camion_nuevo.jpg` | Manejando el camión rojo con $ 32 000 |
| `22_apariencias_4_vistas.jpg` | De serie y tres combinaciones, en 4 vistas |
| `23_frentes_parrilla.jpg` | Parrilla cromo y negra; el emblema no se pinta |

## Pruebas y resultados

Todas las pruebas se corrieron en este entorno, una por una (nunca dos Godot a la vez):

| Prueba | Resultado |
|---|---|
| Taller (nueva, `--garagetest`) | **PASS 77/77** |
| Guardado en el mundo, escritura (`--savetest=write`) | **PASS 13/13** |
| Guardado en el mundo, después de reiniciar (`--savetest=check`) | **PASS 13/13** |
| Guardado, prueba unitaria (`game_save_test.gd`) | **PASS 104/104** |
| Motores y cajas, Fase C (`--powertest`) | **PASS 69/69** |
| Conducción (`--drivetest`) | **PASS 199/199** |
| Vista y cabina (`--viewtest`) | **PASS 89/89** |
| Mundo (`--worldtest`) | **PASS 95/95** |

Qué prueba cada punto pedido:

1. Dinero en pantalla: muestra $ 50 000 en partida nueva y cambia al momento después de comprar (prueba del taller y guardado).
2. Categorías: solo salen las que existen en el catálogo (prueba del taller).
3. Precios: cada pieza muestra el precio exacto del catálogo (prueba del taller).
4. Compatibilidad: un motor que la caja no aguanta sale con aviso y no se puede elegir ni comprar (prueba del taller).
5. Vista previa: los cambios se ven en el camión pequeño y no en el camión de manejo (prueba del taller).
6. Cancelar: se restaura todo y no se cobra nada (prueba del taller).
7. Dinero insuficiente: $ 51 500 con $ 50 000 se rechaza sin cambios (prueba del taller).
8. Compra: se cobra una sola vez, $ 18 000 deja $ 32 000; repetir no cobra otra vez (prueba del taller).
9. Piezas propias: se montan gratis (prueba del taller).
10. Botón atrás: cierra primero la confirmación y luego el taller (prueba del taller).
11. Guardado: dinero, piezas, pintura y accesorios siguen igual después de reiniciar (savetest write y check).
12. Camión de manejo: después de confirmar se ve la cabina roja y el accesorio (savetest).
13. Fases A, B y C: drivetest, viewtest, worldtest, powertest y la prueba unitaria siguen pasando.

Nota: en una primera vuelta el worldtest dio 94/95 por una medida de tiempo de la vegetación (fuera del código de la Fase D, que no se activa en esa prueba). Al repetirlo pasó 95/95; el tiempo máximo en el hilo principal fue 2.86 ms, bajo el límite de 4 ms. La prueba de guardado falló una vez porque leía el dinero en pantalla un fotograma antes de tiempo; ahora espera 3 fotogramas y pasa.

## Límites conocidos

- El emblema de la parrilla trae el nombre de la marca dentro de la textura original del modelo. Estaba así antes de esta fase y no lo cambié, porque no era parte de la Fase D.
- Solo existen una cabina y un chasis. No ofrezco otras cabinas, chasis ni versiones de más ejes.
- La pintura respeta las sombras de la textura original, así que los colores muy oscuros brillan menos que el blanco metálico de serie.
- Los accesorios son solo visuales: no cambian el peso ni la física.
- Los velocímetros siguen llegando a 120 km/h, porque son archivos protegidos (igual que en la Fase C).
- No medí FPS en tu Infinix GT30 Pro. Mientras el taller está abierto no se dibuja el mundo de fondo, solo el camión pequeño, pero no afirmo nada de FPS sin medirlo en tu teléfono.

## Commit, push y APK

- Commit: `870cca2` en la rama `ccr-1eff2db8-f8t7ff`.
- Push: hecho.
- APK: la compilación de GitHub Actions terminó bien (corrida 49437258622).
- Enlace del APK: https://github.com/hisokauwu/hisokauwu/actions/runs/49437258622/artifacts/16833095093
- Este informe se agregó en un commit aparte, después del APK.

Me detengo aquí. No empiezo la Fase E ni la Fase F sin tu autorización.
