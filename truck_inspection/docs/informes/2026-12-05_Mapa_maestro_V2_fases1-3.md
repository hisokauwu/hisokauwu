# Mapa maestro V2.0: fases 1–3 (coordenadas, trazado, lugares, carreteras y GPS)

Fecha: 2026-12-05 · Rama: `ccr-1eff2db8-f8t7ff`

## 1. Resumen (lo importante)

- He pasado tu imagen del mapa a **datos del juego**: tamaño del mundo, sectores, 15 lugares, tipo de terreno, carreteras, puentes, túneles y GPS.
- **Todavía no se puede conducir por este mapa.** No hay terreno 3D, ni carreteras 3D, ni carga por sectores, ni tráfico, ni economía, ni clima por región. Eso son las fases 4–8.
- El juego actual **no cambia**: camión, Scania, cabina, F4, controles, interfaz, audio, clima y el mundo actual siguen igual. **No he modificado ningún archivo del juego**: todo es nuevo. Por eso no hacía falta copia de seguridad.
- Carreteras trazadas: **1 189,3 km** de los 1 226 km de la leyenda (−3 %). Son **líneas de datos**, no carreteras 3D: **hoy hay 0 km conducibles** de este mapa.
- Pruebas: **mapa maestro 23/23**, conducción **197/197**, mundo **122/122**.

## 2. El tamaño del mundo

| Dato | Valor |
|---|---|
| Ancho (X, oeste → este) | 120 000 m |
| Largo (Z, norte → sur) | 110 000 m |
| Superficie | 13 200 km² |
| Escala | 1 unidad = 1 metro |
| Sectores | 60 × 55 = 3 300 sectores de 2 × 2 km |
| Terreno | 240 × 220 celdas de 500 m, 11 tipos |

**Dos avisos sobre la imagen:**
1. **La barra de escala de la imagen no coincide.** Dice "50 km = 288 px", y con eso el mapa mediría **267 km** de ancho, no 120 km. He seguido tu texto (120 × 110 km) y he ignorado la barra.
2. **La imagen es 1536 × 1024 (3:2) y el mundo es 120 × 110 (12:11).** Para que la imagen entera sea el mundo entero, el mapa se **estira un 37 % más de norte a sur** que de este a oeste: 78 m por píxel en horizontal y 107 m por píxel en vertical. Las formas se ven algo más altas que en la imagen.

## 3. Los 15 lugares

Todos están en su región y en su posición de la imagen (prueba de posición y 14 pruebas de "quién está al norte/este de quién"). Cada uno tiene una entrada a la red de carreteras a menos de 4 km (la más lejana, 3,6 km).

| Lugar | X (km) | Z (km) |
|---|---|---|
| Puerto de Montaña | 63,4 | 10,9 |
| Mina El Cobre | 103,1 | 13,8 |
| Pueblo Alto | 30,6 | 20,6 |
| Mirador del Valle | 58,8 | 30,9 |
| Villa Verde | 83,4 | 31,8 |
| Represa del Norte | 100,2 | 36,1 |
| Ciudad Norte | 34,4 | 36,3 |
| Zona Industrial | 50,0 | 50,5 |
| Ciudad Central | 89,1 | 52,6 |
| Aeropuerto | 84,8 | 64,2 |
| Puerto Comercial | 106,3 | 71,4 |
| Cantera Sur | 30,9 | 71,8 |
| Pueblo del Río | 49,4 | 79,7 |
| Ciudad Costera | 96,9 | 87,5 |
| Parador del Valle | 59,8 | 91,1 |

También se comprueba el terreno de cada lugar: el puerto junto al mar, la represa junto al embalse, nieve cerca del Puerto de Montaña, ciudad en Ciudad Central, cantera y mina a cielo abierto, campos cerca de Pueblo del Río, etc.

## 4. Carreteras (lo que hay de verdad)

| Tipo | Trazado | Leyenda del mapa | Diferencia | Velocidad coche / camión | Carriles |
|---|---|---|---|---|---|
| Autopista (A1–A4) | 294,1 km | 198 km | +49 % | 120 / 90 | 2+2 |
| Principal (N1–N7) | 339,8 km | 276 km | +23 % | 90 / 80 | 1+1 |
| Secundaria (S1–S17) | 358,5 km | 342 km | +5 % | 70 / 60 | 1+1 |
| Rural (R1–R12) | 196,9 km | 410 km | −52 % | 40 / 40 (tierra) | 1+1 |
| **Total** | **1 189,3 km** | **1 226 km** | **−3 %** | | |

**Por qué no coinciden los km por tipo:** he medido las líneas tal como están dibujadas, sobre un mapa de 120 km. Con ese tamaño, la autopista roja dibujada mide ~294 km, no 198. Y en la imagen hay muchos menos caminos rurales dibujados de los que dice la leyenda. **No he inventado carreteras para llegar a la cifra.** Si quieres los km exactos de la leyenda, dime qué prefieres: añadir caminos rurales nuevos, o cambiar la leyenda.

**Partes no seguras (sinceras):**
- Unos **211 km** del trazado no van sobre una línea visible: pasan por debajo de nombres e iconos, o son tramos rectos donde el trazado automático se perdía (16 casos). Siguen la dirección del mapa, pero no la curva exacta.
- Algunas uniones son **deducidas**, por ejemplo la ruta alta de montaña R4 y el acceso al Puerto Comercial (S17).
- El 18 % del mundo está tapado en la imagen por la leyenda, el título y la foto de abajo a la izquierda. Ahí el terreno es "sin datos".

**La red:**
- 69 nodos, 82 tramos, **una sola red conectada** (se llega a todas partes).
- Cada tramo tiene: ID, inicio y fin, tipo, longitud, velocidades, carriles, sentido (doble) y nodos conectados.
- 4 cruces fuera de nudos (1 a distinto nivel), **8 puentes** (todos con río, lago o mar a menos de 1,5 km; revisados a ojo) y **2 túneles**: A2 (1,4 km) y A4 (1,2 km).

## 5. GPS

- Busca la ruta **más rápida** (a la velocidad del camión) o la **más corta**.
- Hay ruta entre **los 15 lugares, todas las parejas (210 rutas)**, en 20 ms en total.
- La ruta más larga: Ciudad Norte → Puerto Comercial, **193,6 km, 142 min**.
- Ejemplo: Pueblo Alto → Ciudad Costera: la más rápida son 165,1 km en 120 min (N7, N1, A1, A3, N6, S15, A2) y la más corta 164,7 km en 122 min.
- Se comprueba que el resultado es el óptimo (420 búsquedas, iguales a Dijkstra).
- **Todavía no se ve en la pantalla GPS de la cabina.**

## 6. Android (Infinix GT30 Pro)

- Los datos ocupan **1,8 MB** de memoria y cargan en **9 ms** (en el contenedor).
- Los datos se pueden guardar con precisión, pero los números de 120 km son demasiado grandes para la física (float32). En la fase de carga por sectores habrá que **mover el origen** del mundo para que el camión esté siempre cerca del 0.
- Aún no hay nada que medir en FPS: nada de esto se dibuja todavía.

## 7. Pruebas

| Batería | Resultado |
|---|---|
| Mapa maestro (nueva) | **PASS 23/23** |
| Conducción (`--drivetest`) | **PASS 197/197** |
| Mundo actual (`--worldtest`) | **PASS 122/122** |

La prueba del mapa maestro comprueba:
- tamaño, superficie y sectores (sin huecos ni solapes);
- los 15 lugares, sus posiciones y su terreno;
- mar al este y nieve solo en el norte;
- los datos de cada tramo, la red conectada y los km;
- puentes y túneles;
- el GPS;
- memoria y tiempo de carga.

He añadido esta prueba al CI. El guard de archivos protegidos no cambia.

**No comprobado todavía** (no existe aún): continuidad del terreno 3D, carga de sectores en marcha, memoria del mundo 3D en el móvil.

## 8. Imágenes

- `docs/master_map/trace_overlay.jpg`: carreteras trazadas encima de tu imagen.
- `docs/master_map/mundo_maestro_reconstruido.png`: el mapa dibujado **solo con los datos** (terreno, carreteras, lugares y rejilla de sectores).

## 9. Archivos

- **Nuevos**:
  - `source_originals/master_map_v2/` (tu imagen, sin tocar);
  - `tools/master_map/trace_master_map.py`;
  - `data/master_map/master_map_v2.json`;
  - `scripts/world/master_map/` (`master_world.gd`, `master_road_graph.gd`, `master_map_test.gd`);
  - `docs/MASTER_MAP.md`, `docs/master_map/` y este informe.
- **Modificados**: el CI (un paso nuevo) y `docs/CHANGES.md`.
- **No tocados**: `truck_wheel.gd`, `driver_assists.gd`, `driving_camera.gd`, `scenes/`, `export_presets.cfg`, y todo el juego actual.

## 10. Siguientes fases (propuesta)

4. Terreno 3D por sectores, con alturas y el tipo de terreno.
5. Carreteras 3D a partir de los tramos, con puentes y túneles.
6. Carga de sectores y LOD, con el origen móvil, y medir en el Infinix.
7. GPS en la pantalla de la cabina, tráfico por tipo de carretera.
8. Economía y cargas por lugar, y clima por región.

Te recomiendo empezar por la fase 4 y 5 en **una sola zona** (por ejemplo Ciudad Central – Aeropuerto – Puerto Comercial) y probarla en el móvil antes de hacer el mundo entero.

## 11. Mensaje listo para copiar

> He revisado el mapa maestro V2.0 (fases 1–3). Los datos están bien. Sobre los km por tipo: [prefiero añadir caminos rurales / acepto los km trazados]. Sobre la barra de escala: [usa 120 × 110 km / usa la barra]. Empieza la fase 4–5 en la zona [Ciudad Central – Aeropuerto – Puerto Comercial / otra zona].

## 12. CI y APK de Android

- Ejecución: https://github.com/hisokauwu/hisokauwu/actions/runs/47556669850 → **success**.
- Pasos: guard de archivos protegidos **OK**, conducción **OK**, mundo **OK**, **mapa maestro OK** (paso nuevo), exportación del APK **OK**, verificación del APK **OK**.
- Artefacto: `truck_drive_debug-arm64-9dcf3bf…` (zip de 119.7 MB, casi igual que antes: el mapa maestro son solo datos).
- El APK no cambia nada al conducir: este mapa todavía no se usa en el juego.
