# Informe – Ampliación de carreteras (5 de diciembre de 2026)

Rama: `ccr-1eff2db8-f8t7ff`. Región probada: **Valle Grande**.

## 1. Resumen

- La **autopista** tiene ahora **2 carriles por sentido**, una **mediana con barrera de hormigón** y arcenes más anchos.
- La **Ruta Central** conserva la sección de la antigua autopista.
- Las **carreteras secundarias** son más anchas.
- Las **calles de pueblo y los caminos rurales** siguen estrechos.
- Se ha modificado el mundo existente, sin crear uno nuevo: se mantienen los mismos trazados, curvas, puentes, túneles, cruces y pendientes.
- **No se ha tocado** la física del camión, la transmisión, la suspensión ni los controles.
- **No hay tráfico IA** ni adelantamientos (eso será la siguiente etapa).

## 2. Medidas nuevas

| Clase | Carreteras | Carriles | Mediana | Arcén | Ancho asfaltado |
|---|---|---|---|---|---|
| Autopista `highway()` | Autopista del Valle | 2 + 2 × 3,65 m | 1,2 m con barrera de 0,8 m | 3,0 m | 21,8 m (antes 12,3 m) |
| Carretera principal `main_road()` | Ruta Central | 1 + 1 × 3,65 m | – | 2,5 m | 12,3 m (igual que antes) |
| Secundaria `secondary()` | Acceso Parador, Calle Industrial, Rotonda Este | 1 + 1 × 3,5 m | – | 1,25 m | 9,5 m (antes 8,0 m) |
| Rural `rural()` | Calle Mayor, Camino del Río, Camino del Mirador | 1 + 1 × 3,25 m | – | 0,75 m | 8,0 m (igual que antes) |

En **Valle Alto** (la región antigua, que no está cubierta por las pruebas):
- su carretera principal pasa a `main_road()`, con las mismas medidas que antes;
- su camino secundario se ensancha 0,25 m por carril.

## 3. Qué se cambió (archivos)

**Perfiles** (`scripts/world/road_profile.gd`)
- Mediana y funciones de carril: `lane_offset(carril, sentido)` y `drive_lane(sentido)`.
- Clases nuevas: `main_road()` y `rural()`.

**Pintura de la carretera** (`materials/world/road.gdshader`, `world_materials.gd`)
- Doble línea continua junto a la mediana.
- Líneas discontinuas entre carriles.
- Rodadas oscuras en cada carril.
- Sigue sin geometría extra.

**Barrera de mediana** (`road_builder.gd`, `road_path.gd`, `world_region.gd`)
- Va dentro de las mallas de mobiliario que ya existían, sin nodos nuevos.
- Su colisión va en la capa de barreras (la misma que los guardarraíles).
- **Se abre en cada cruce** (boca del cruce + 12 m a cada lado), para poder girar a la izquierda.

**Minimapa y mapa completo** (`world_minimap.gd`)
- El ancho sale del perfil, así que la autopista se ve más ancha.
- Se dibujan la línea de la mediana, con sus huecos en los cruces, y los separadores de carril.

**Colocación en carril**
- `truck_recovery.gd` (recuperación tras vuelco) y los puntos de captura de las regiones usan el carril correcto.
- En la autopista se usa el carril derecho: antes el valor fijo de 1,8 m habría caído sobre la mediana.

**Pruebas** (`world_test.gd`): pruebas nuevas y ajustes (ver secciones 4 y 5).

**Documentación**: `docs/WORLD.md`, `docs/HANDOFF.md`, capturas en `docs/screenshots/carreteras_2026-12-05/`.

## 4. Pruebas (ejecutadas en el contenedor, no en el móvil)

| Suite | Resultado |
|---|---|
| WORLDTEST (mundo completo) | **113/113 OK** (antes 103; 10 comprobaciones nuevas) |
| DRIVETEST (conducción) | **150/150 OK** |
| VIEWTEST (pantalla e interfaz) | **79/79 OK** |
| Capturas | 6/6 OK |

**Comprobaciones nuevas**
- **Clases de carretera:**
  - carriles de 3,2 a 3,75 m;
  - autopista 2+2 con barrera y arcenes de al menos 2,5 m;
  - orden de anchos: autopista > principal > secundaria > rural;
  - el material pintado coincide con cada perfil.
- **Holgura:** un camión centrado en el carril interior queda a 0,82 m de la barrera.
- **Barrera:**
  - continua en 1066 rayos, siempre en el eje;
  - abierta en todos los cruces;
  - cada hueco es más ancho que la carretera que entra más sus dos radios de giro.
- **Carril interior:**
  - curva más cerrada (R 320 m) a 80 km/h: desvío máximo 0,20 m, 0 contactos;
  - puente más largo (306 m) a 70 km/h: desvío máximo 0,11 m, 0 contactos.
- **Cambio de carril** exterior → interior → exterior a 80 km/h: desvío 0,13 m, balanceo 0,1°, 0 contactos.
- **Carriles despejados:** ahora se comprueba **cada carril** (en la autopista, 21 800 rayos). Antes solo se comprobaba un carril por sentido.
- **Túneles:** las bocas de los 5 túneles están libres en todos los carriles.

**Recorrido por todo lo modificado**
- Las 6 rutas automáticas recorren todas las carreteras: autopista 112 %, central 185 %, pueblo 100 %, acceso 155 %, río 119 %, industrial 100 %, mirador 178 %, rotonda 75 % (media vuelta).
- Pasan por todas las curvas, pendientes, 10 puentes, 5 túneles y todos los cruces, incluidos los giros que cruzan la mediana.
- Resultado en las 6 rutas: 0 ruedas en el aire, 0 contactos de la carrocería y balanceo máximo de 2,9°.

**Superficie y bordes**
- Colisión bajo todo el asfalto ensanchado, en 8 carreteras: 0 huecos y error máximo de 1 cm.
- Ningún escalón de más de 10 cm entre asfalto, arcén y terreno (3383 secciones).

## 5. Fallos encontrados y cómo se resolvieron (sin rebajar límites)

La primera ejecución completa dio **3 fallos de 103**:

1. **Vegetación junto a puentes.** «13 plantas a menos de 20 m» en 4 puentes de la autopista.
   - Causa: la prueba contaba plantas a 20 m del **eje**, y el tablero de la autopista mide ahora 21,8 m, así que ese círculo era casi todo tablero.
   - Arreglo: el radio pasa a ser 20 m, o 14 m más allá del borde si la carretera es más ancha. Para las demás carreteras sigue siendo 20 m.
   - Mínimos sin cambios: 20 plantas por puente, 5 debajo y 400 en total.
   - Resultado: 450 plantas (antes del cambio había 445).
2. **Salida de la carretera a 50 y 80 km/h con 30°.** «did not finish» (no terminó).
   - Causa: la prueba colocaba el camión a 1,5 m del eje, que ahora es **la barrera de la mediana**. El camión no podía moverse.
   - Arreglo: el camión sale desde fuera de la mediana, con su parte trasera libre aunque vaya girado 30°.
3. **Volver a la carretera a 50 km/h con 10°.** Las 4 ruedas en el aire durante 5–6 ticks.
   - Medí el terreno en ese punto: es suave y no hay ningún escalón.
   - Las ruedas se levantaban justo al empezar la medición (0,8 s después de colocar el camión a 50 km/h sobre el campo). Era la caída al colocarlo, no el borde de la carretera.
   - Arreglo: el camión sale 3 m más lejos y apoyado en la pendiente del terreno. La zona medida y los límites (15 m/s², 0 ticks en el aire) son los mismos.
   - Resultado: pico de 7,8 m/s² (antes del cambio era 11,6 m/s²).

Además corregí un error de compilación en mi propia prueba nueva (tipo de una variable), antes de ejecutarla.

**Revisa estos tres cambios de prueba.** Cambian el montaje de la prueba (dónde empieza el camión y el radio para contar plantas), pero no los umbrales.

## 6. Rendimiento (medido en el PC de pruebas, NO en el móvil)

| Dato | Antes | Ahora |
|---|---|---|
| Triángulos del asfalto | 153 872 | 153 672 (la sección sigue teniendo 3 vértices de ancho) |
| Trozos de carretera | 216 | 216 |
| Barrera de mediana | – | 31 686 triángulos en 10,55 km, dentro de las mallas existentes (0 nodos nuevos) |
| Cajas de colisión de la barrera | – | unas 1 300 (una cada 8 m), en el cuerpo de colisión de guardarraíles que ya existía |
| Árboles | 65 906 | 65 468 (−438, por el ensanche) |

- El mobiliario se deja de dibujar a 700 m.
- **No he medido FPS, temperatura ni memoria en el Infinix GT30 Pro.** Para hacerlo, toca el reloj dos veces en el juego y mira FPS, llamadas de dibujo y triángulos.

## 7. Limitaciones conocidas

- Los cruces de la autopista siguen siendo a nivel (en forma de T), con un hueco en la mediana. No hay enlaces con rampas.
- Valle Alto no está cubierto por las pruebas.
- Siguen pendientes las limitaciones de informes anteriores (flechas pequeñas en el modo B y pequeños escalones en las esquinas de 4 cruces).

## 8. Qué revisar en el móvil (pasos sencillos)

1. Instala el APK ARM64 de GitHub Actions (enlace en el mensaje de entrega).
2. Conduce por la autopista: se ven 2 carriles por sentido, la barrera central y líneas dobles junto a ella.
3. Cambia de carril a 80 km/h y entra y sal de un cruce girando a la izquierda (por el hueco de la barrera).
4. Abre el mapa completo: la autopista se ve más ancha, con la línea de la mediana.
5. Toca el reloj dos veces y apunta los FPS en la autopista y en el pueblo.

## 9. Mensaje listo para copiar en Claude

> Revisa el informe `docs/informes/2026-12-05_carreteras_ampliadas.md`. En el móvil la autopista da __ FPS y el pueblo __ FPS. [Describe aquí cualquier problema que veas.] No pases al tráfico IA hasta que te lo diga.
