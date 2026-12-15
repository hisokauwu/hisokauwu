# Fase E: el taller de camiones en el mapa (15 dic 2026)

Hice **solo la Fase E**. No empecé la Fase F.

## Resumen corto

- El taller ahora es un **lugar real del mapa**: una nave industrial con su patio, su valla y una carretera propia que sale de la A1.
- Ya no está el botón **TALLER…** del menú de pausa. La pantalla del taller (la de la Fase D) **solo se abre dentro de la nave**: hay que meter el camión en un carril, pararlo bien alineado y tocar **ABRIR TALLER**.
- No hay teletransporte ni movimiento automático. En las pruebas el camión llegó **manejado con los mismos controles del jugador** (volante, acelerador, freno), desde la A1 hasta el foso, y volvió a salir.
- El dinero y las compras siguen igual que en la Fase D: se cobra una vez, se guarda, y al salir vuelves al camión en el mismo sitio.

## 1. Dónde está

**Lüen no sirve tal cual.** El punto de Lüen está en una ladera, a unos 900 m de la carretera más cercana. Construir allí obligaba a mover terreno y carreteras, y eso estaba prohibido.

Por eso puse el taller en el **fondo plano del valle, a 369 m del punto de Lüen**:

| Dato | Valor |
|---|---|
| Centro de la nave (mapa maestro) | x 19150, y 6702 |
| Centro de la nave (Godot) | x −2034.0, y 583.71, z −12306.0 |
| Lüen (mapa maestro) | x 19200, y 6336 (a 369 m) |
| Salida de la A1 (mapa maestro) | x 19150, y 7231.9, en el tramo `M_A1_S38_S29` |
| Carretera de acceso | "Acceso al taller", rural, **464 m**, pendiente máxima **5,1 %** |
| Cruce con la A1 | en T, como los demás cruces del mapa; escalón en el borde **0,00 m** |

**No cambié:**
- ninguna ciudad ni ninguna carretera que ya existía;
- la vegetación (el planificador solo deja libre el terreno del taller y su patio);
- el camión.

El taller aparece en el **mapa grande** y en el **minimapa** como "Taller de camiones", y también como destino del GPS.

## 2. El edificio y el patio

- **Nave:** 44 × 30 m, alero a 8 m y cumbrera a 10 m.
  - Muros de hormigón con chapa nervada encima.
  - Ventanales corridos.
  - Techo a dos aguas con lucernarios, canalones y bajantes.
- **4 portones de 5,0 × 5,5 m**, dos en cada fachada corta, con marco amarillo y negro, caja de persiana y lámpara. El camión mide 2,5 m de ancho y 4,08 m de alto, así que pasa con holgura.
- **Cartel** "TALLER DE CAMIONES" en la fachada. Hay un tótem en la entrada y letreros en cada carril, por fuera y por dentro.
- **Patio de hormigón** de 110 × 84 m, con:
  - 12 plazas de aparcamiento, flechas y línea de stop;
  - una valla con portón corredizo abierto;
  - 6 postes de luz;
  - contenedores, tanques de AdBlue y gasóleo, un contenedor de escombros, neumáticos y palés.
- De noche se encienden los postes y las luces de los portones.

## 3. El interior

- **Carril 1, el foso:**
  - 0,70 m de ancho y 1,5 m de profundidad;
  - bordillos a ±1,30 m;
  - rejillas de 2 m en las dos puntas;
  - embudo de entrada de 6 m;
  - bordes de hormigón y luces dentro del foso.
- **Carril 2, la bahía plana:** 4 elevadores de columna.
- **Estructura:** 8 pórticos de acero, correas, campanas LED, extintores y marcas de seguridad en el suelo.
- **Equipos:** estanterías, bancos con panel de herramientas, armarios rojos, estación de aceite, lavapiezas, rack de neumáticos, compresor, grúa de motor, gatos y una oficina.

## 4. Prototipo del foso (se hizo primero, como pediste)

La primera versión **falló**:
- el camión se atascaba en el embudo cuando entraba desviado;
- marcha atrás también se atascaba.

**Arreglo:**
- bordillos sin fricción (guían la rueda sin frenarla);
- embudo más largo (6 m);
- bordillo de 0,35 m de alto.

La segunda versión **pasó todo (10 de 10)**:

| Caso | Resultado |
|---|---|
| Alineación perfecta | pasa; la rueda más cercana queda a 0,24 m del borde del foso |
| 0,30 m desviado, volante recto | pasa; los bordillos lo centran (rueda a 0,15 m del borde) |
| 0,60 m desviado, volante recto | pasa (0,15 m) |
| 0,60 m desviado, el conductor corrige | pasa (0,21 m) |
| −0,60 m (al otro lado) | pasa (0,15 m) |
| Marcha atrás, 0,30 m desviado | pasa (0,14 m) |
| A 10 km/h | pasa; inclinación máx. 0,83° |
| A 10 km/h, 0,30 m desviado | pasa |
| Parado sobre el foso | los dos ejes sobre el hueco y las 4 ruedas en el suelo, nivelado |

En ningún caso una rueda cayó al foso ni perdió contacto con el suelo.

## 5. Cómo se usa

1. Entra al patio y mete el camión por un portón en el carril del foso o en el de los elevadores.
2. Arriba aparecen pistas en español: «Alinea el camión en la bahía», «Endereza el camión», «Avanza hasta la zona marcada», «Retrocede hasta la zona marcada», «Detén el camión».
3. Cuando el camión está alineado y lleva **1 segundo parado**, sale «Camión en posición» y el botón naranja **ABRIR TALLER**.
4. El botón abre la pantalla del taller de la Fase D, con el juego en pausa.
5. **SALIR** te devuelve al camión, en el mismo sitio y manejando (sin menú de pausa).

**Tolerancias:**
- foso: ±0,15 m de lado y 3° de giro;
- bahía: ±0,5 m y 3°;
- en los dos carriles se puede entrar de frente o marcha atrás.

**Lejos del taller no hay botón**, y aunque se llame a su acción no pasa nada.

## 6. Pruebas (todas ejecutadas aquí, una instancia de Godot cada vez)

**Prueba del taller en el mundo** (`--workshoptest`), sin pantalla: **36/36 PASS**. Comprueba:
- la carretera, el cruce y la pendiente;
- que está cerca de Lüen, la escala y que sale en el mapa;
- que lejos del taller no hay botón;
- **la entrada manejando**: A1 → acceso → portón del patio → portón este (desvío en la puerta 0,11 m) → carril del foso → parado con desvío −0,086 m y giro 0,58°. Ninguna rueda perdió contacto; inclinación 0°;
- que el botón no salió mientras el camión se movía, y que tampoco sale al rodar sobre el foso a 2 km/h;
- abrir el taller, comprar la pintura de llantas por 400 (de 50 000 a 49 600), que quede guardado, salir y que el camión no se haya movido (0,00 m);
- **la salida manejando** por el portón oeste, rodeando la nave hasta el patio;
- 9 posiciones: centrado, 0,30 m, 0,80 m, 6° torcido, pasado, corto, marcha atrás, entre carriles.

**La misma prueba con imagen**, para las capturas: pasaron las 35 comprobaciones que alcanzó a hacer. La última (rodar sobre el foso) no llegó a correr por el tiempo límite de la prueba con imagen, que es muy lenta. La prueba sin pantalla sí la hizo y pasó.

**Prototipo del foso** (`--pittest`): ver la tabla de la sección 4 (10/10 en la versión final).

**Suites de las fases A–D** (todas pasan):

| Suite | Resultado |
|---|---|
| Manejo (drive) | 199/199 |
| Vista (view) | 89/89 |
| Mundo (world) | **96/96** |
| Guardado: escribir | 13/13 |
| Guardado: comprobar tras reiniciar | 13/13 |
| Unitarias de guardado | 104/104 |
| Potencia (power) | 69/69 |
| Taller, Fase D (garage) | **78/78** |
| Prototipo del foso (pit) | 10/10 |

Cambios en las pruebas:
- **Mundo:** la primera vez falló 1 de 95 comprobaciones. La regla «cada carretera 3D sigue una carretera del grafo del mapa» no encontraba la carretera de acceso, porque es nueva y no está en el grafo. Ahora esa regla deja fuera solo esa carretera, y una comprobación nueva verifica que es la única carretera añadida, que mide 464 m y que va recta de la A1 al patio (0,0 m de desvío). Así quedan 96. El cruce nuevo con la A1 también pasa las comprobaciones de cruces (escalón 0,00 m) y la del GPS.
- **Taller, Fase D:** una comprobación más (78 en vez de 77): que el menú de pausa ya no tiene TALLER….

## 7. Capturas

Todas están en `docs/informes/capturas_2026-12-15_fase_e/`.

**Fuera**
- `01_acceso_desde_la_A1.jpg`
- `02_en_la_puerta_del_recinto.jpg`
- `15_acceso_y_puerta_del_recinto.jpg`
- `12_exterior_vista_general.jpg`
- `13_exterior_puertas_este.jpg`
- `14_exterior_fachada_norte_cartel.jpg`

**Entrada y aparcado**
- `03_entrando_por_la_puerta.jpg`
- `04_aparcado_sobre_el_foso_boton.jpg` (se ve el botón ABRIR TALLER)

**Foso**
- `05_foso_bajo_el_camion.jpg`
- prototipo: `pit_01…`, `pit_04…` (0,30 m) y `pit_07…` (0,60 m)

**Interior**
- `06_interior_nave_oeste.jpg`
- `07_interior_equipos_norte.jpg`
- `08_interior_equipos_sur_oficina.jpg`
- `09_bahia_2_elevadores.jpg`

**Pantalla y salida**
- `10_pantalla_del_taller.jpg`
- `11_saliendo_por_la_puerta_oeste.jpg`

Nota: en las capturas del prototipo los bordillos amarillos se ven verde oliva por la luz tenue de esa escena de prueba. En el taller se ven amarillos.

## 8. Rendimiento

**Lo que medí:**
- Todo el taller tiene **26 026 triángulos**. Se arma con 2307 piezas simples que se juntan en una sola malla por grupo y material.
- Tiene **87 formas de colisión**, todas estáticas.

**Coste cuando estás lejos:**
- cada grupo deja de dibujarse a una distancia fija: la nave a 3000 m, el patio a 1500 m, los objetos a 600 m, la valla a 400 m, el interior a 300 m y los detalles a 140 m;
- el patio, la valla y los detalles no dan sombra;
- las 4 luces de la nave se apagan solas a más de 70 m;
- el detector del botón no hace nada a más de 90 m.

**Lo que no medí:**
- **No medí FPS en tu Infinix GT30 Pro.** Las capturas dicen 30 FPS porque la prueba corre con los cuadros fijos a 30; eso no es una medida.
- Te pido que lo pruebes en el teléfono, en el patio y dentro de la nave.

## 9. Archivos

**Nuevos** (`scripts/world/workshop/`)
- `workshop_site.gd`: el lugar, la carretera de acceso y su unión con la A1.
- `workshop_builder.gd`: la nave, el interior, el patio, la valla, los objetos, los letreros y las luces.
- `workshop_pit.gd`: el foso, los bordillos, las rejillas y el embudo.
- `workshop_kit.gd`: arma las piezas simples y las junta en pocas mallas.
- `workshop_materials.gd`: los materiales (hormigón, chapa, acero, vidrio, pintura, lámparas).
- `workshop_bay.gd`: el detector de aparcado, las pistas y el botón ABRIR TALLER.
- `workshop_test.gd`: la prueba del taller en el mundo.
- `pit_test.gd`: la prueba del prototipo del foso.

**Modificados** (ninguno protegido; `driving_main.gd` está en la lista permitida del CI)
- `scripts/world/master_sector/master_sector_definition.gd`: mete la carretera de acceso, el destino del GPS y el lugar del mapa.
- `scripts/world/master_sector/master_landmarks.gd`: construye el taller.
- `scripts/world/world_drive.gd`:
  - quita **TALLER…** del menú de pausa;
  - conecta el botón de la nave;
  - al salir del taller vuelves a manejar.
- `scripts/world/swiss_world_test.gd`: la prueba del mundo trata la carretera de acceso aparte (ver sección 6).
- `scripts/game/garage_test.gd`: la prueba de la Fase D ahora abre el taller como el botón de la nave y comprueba que el menú de pausa ya no lo tiene.
- `scripts/driving/driving_main.gd`: solo el arranque de `--pittest`.
- `docs/WORLD.md`, `docs/GARAGE.md` y `docs/TESTING.md`.

**No toqué:**
- la física, los controles de manejo, el camión, la economía ni el catálogo;
- los archivos protegidos, la allowlist del CI ni `export_presets.cfg`.

## 10. Commit y APK

- Commit: `ee4c0f8`, en la rama `ccr-1eff2db8-f8t7ff`.
- CI: run 49483939921, **éxito**.
- APK: https://github.com/hisokauwu/hisokauwu/actions/runs/49483939921/artifacts/16853531534

**Me detengo aquí. No empiezo la Fase F sin tu autorización.**
