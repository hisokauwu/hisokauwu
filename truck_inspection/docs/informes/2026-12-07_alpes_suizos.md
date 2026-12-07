# Mapa de los Alpes suizos reconstruido desde tus tres imágenes (7-12-2026)

## Qué pediste
1. Quitar los mapas viejos, con un punto de control antes.
2. Hacer del mapa suizo el mundo principal, reconstruido desde tus 3 imágenes:
   - IMAGEN 1: relieve y colores;
   - IMAGEN 2: carreteras;
   - IMAGEN 3: nombres y leyenda.
3. Terreno, carreteras con curvas de herradura, puentes y túneles iluminados, con pendientes seguras.
4. Edificios alpinos hechos por código, sin cubos.
5. Mapa grande y minimapa como la IMAGEN 3, con las mismas coordenadas que el mundo 3D. GPS funcionando.
6. Vegetación solo con tus modelos, y quitar el parpadeo de los árboles después de encontrar la causa.
7. Cámara exterior más cerca (como Truckers of Europe 3) sin agrandar el camión; la cámara de cabina igual.
8. Mediana solo en autopistas, con aperturas solo en cruces y cambios de sentido.
9. Optimizar para Android y validar cada etapa.

## 1. Mapas borrados
Antes de borrar nada guardé un punto de control: el commit `a31c25b`. Si hace falta, se puede volver a él.

| Mapa borrado | Archivos |
|---|---|
| Mundo de regiones "Valle Grande" / "Valle Alto" | `scripts/world/regions/region_valle_grande.gd`, `region_valle_alto.gd`, `scripts/world/region_registry.gd`, `tools/bake_region.gd`, `tools/region_probe.gd` y los `data/regions/*_natural.res` que hacía la CI |
| Mapa maestro V2 y su sector de prueba (Ciudad Central, aeropuerto, puerto) | `data/master_map/*`, `tools/master_map/*`, `source_originals/master_map_v2/*`, `master_map_test.gd`, `master_airport.gd`, `master_sector_drive.gd/.tscn`, `docs/MASTER_MAP.md`, `docs/master_map/*` |

Una prueba comprueba en cada ejecución que ya no existen.

## 2. Cómo se construye el mapa desde tus imágenes
Las tres imágenes miden 1324 × 1188 píxeles y coinciden píxel a píxel. Un programa (`tools/swiss_map/build_swiss_map.py`) las lee y genera los datos del mundo.

- **Escala: 32 m por píxel.** El mundo mide 42,4 × 38,0 km (1610 km²).
  - La barra de escala de la IMAGEN 3 daría unos 79 m por píxel (105 × 94 km). Elegí 32 m para que el móvil cargue rápido, use poca memoria y las curvas de herradura tengan tamaño de camión.
  - Las imágenes nunca se estiran ni se giran.
- **Carreteras (IMAGEN 2):** 39 carreteras (A1, A7, N1–N4, S01–S33), 112 tramos, 88 nudos, unos 499 km.
  - Seguí cada carretera sobre el dibujo, con puntos de paso puestos a mano.
  - Donde un nudo dejaba un "gancho" (giro de 90 a 175° en 20 m, incluso en la A1), la unión es ahora una curva suave.
  - Las herraduras de verdad tienen un arco de al menos 22 m de radio.
  - Donde la IMAGEN 2 dibuja dos carreteras en la misma franja, la de menor categoría se aparta.
  - Donde dos carreteras se cruzan sin nudo, ahora hay un cruce (10 cruces nuevos).
  - El cruce FURKE estaba mal colocado: lo moví a la bifurcación real de la IMAGEN 2, y la S10 baja ahora por sus dos herraduras.
- **Pendientes máximas:** autopista 4,5 %, nacional 6 %, secundaria 7 %, rural 8 %.
- **Lugares (IMAGEN 3):** 31 pueblos y ciudades en su posición exacta, por ejemplo Samedan, Arosa, Thusis, Biasca, Andermatt y Zermatt.
- **Terreno (IMAGEN 1):**
  - Los fondos de valle salen de las carreteras.
  - Las montañas suben donde la IMAGEN 2 tiene zonas grises, y más altas donde la IMAGEN 1 muestra roca y nieve.
  - Los lagos y ríos están donde los pinta la IMAGEN 1.
  - Hay una presa (Altiga) y relieve sobre los 4 túneles.
- **Colores del suelo:** son los de la IMAGEN 1, sin su sombreado pintado. Ese sombreado, iluminado otra vez en 3D, daba manchas oscuras.

## 3. Mundo 3D
- **Carreteras:**
  - autopista de 2+2 carriles con mediana;
  - nacional, secundaria y rural;
  - 91 puentes (10 sobre agua, el resto viaductos);
  - 4 túneles iluminados (en la A7 y la N2);
  - quitamiedos y marcas viales.
- **Cruces:** 68. Cada ramal termina justo en el borde del asfalto de la carretera principal, a su misma altura (diferencia máxima medida: 0,89 m en el plano, 0,00 m en altura).
- **Edificios alpinos por código:**
  - 11 tipos: chalés, casas de pueblo, pisos, hoteles, tiendas, restaurantes, talleres, graneros, granjas, naves, industria, gasolineras y un área de camiones;
  - madera, piedra, revoco, contraventanas pintadas y ventanas que se encienden de noche;
  - ningún cubo;
  - ningún edificio sobre una carretera ni bajo un puente (antes uno bajo un puente golpeaba el camión en la S27).
- **Vegetación (solo tus 3 paquetes: `pinos.glb`, `realistic_trees_collection.glb`, `plantas.glb`):**
  - bosques de hoja y mixtos en los valles bajos;
  - abetos y pinos desde unos 1300 m hasta el límite del bosque (1950 m);
  - la densidad sale de la IMAGEN 1;
  - unos 640.000 árboles en todo el mapa.
- **Mediana:**
  - solo en autopistas;
  - 10 aperturas en cruces y 3 cambios de sentido en tramos rectos y llanos;
  - ningún hueco al azar;
  - extremos en rampa.
- **Cámara exterior:**
  - a 8 m del camión (antes 11) y a 2,7 m de altura (antes 3,6);
  - el camión no cambia de tamaño;
  - la cabina queda igual: la prueba compara la posición del ojo antes y después.
- **Mapas:**
  - el mapa grande es la IMAGEN 3 tal cual, con leyenda;
  - el minimapa usa los colores de la IMAGEN 1, con las carreteras en los colores de la IMAGEN 3;
  - los dos usan las mismas coordenadas que el mundo 3D (error medido: 0,00 m);
  - el GPS calcula ruta a los 31 lugares.

## 4. Parpadeo de los árboles: causa y arreglo
No subí la distancia de dibujo. Busqué las causas:

| Causa | Arreglo |
|---|---|
| Las hojas recibían la sombra del sol. Esa sombra solo llega a 35 m de la cámara y se desliza sobre miles de hojas pequeñas al moverse: brillo que "hierve". Además, una copa se oscurecía de golpe al entrar en esos 35 m. | Las hojas de árboles y arbustos se iluminan como una copa (luz suave y luz a través de la hoja), sin recibir esa sombra. Los árboles siguen proyectando su sombra en el suelo. |
| El paso de un nivel de detalle a otro usaba un patrón fijo en la pantalla, y el patrón "corría" sobre el árbol al moverse. | El patrón va pegado a cada hoja del árbol: cada hoja aparece o desaparece entera. |
| Zonas de transición muy estrechas cerca del camión (4 m): el cambio se veía en un par de metros. | Mínimo 6 m. |

## 5. Rendimiento (medido en el ordenador, en las pruebas automáticas)
| Medida | Valor |
|---|---|
| Construcción inicial (pantalla de carga) | 35,8 s + 12,3 s de los sectores alrededor del camión |
| Memoria | 633 MB (pico 783 MB). El Infinix GT30 Pro tiene 12 GB. |
| Sectores cargados a la vez | 18 (de 2 km). Se liberan detrás del camión. |
| Cálculo de un sector | 370 ms de media, en otro hilo |
| Trabajo por fotograma al cargar sectores | normalmente 0,7 ms; picos de hasta 48 ms (un tirón corto al construir un sector) |
| Vegetación en el hilo principal, conduciendo a 36/90/144 km/h | 3,3 ms como máximo |

Arreglos de rendimiento de esta etapa:
- La vegetación ya no vuelve a enviar a la tarjeta gráfica los grupos de árboles que no han cambiado.
- Los cilindros de colisión de los troncos que ya están bien colocados no se mueven.
- Como mucho se colocan 32 troncos nuevos por actualización, primero los más cercanos.

Dos arreglos más, encontrados por la CI:
- **El juego se colgaba si se cerraba durante la pantalla de carga.** Esperaba a los sectores en otro hilo cuando ese hilo ya estaba parado. Ahora espera y libera los sectores al cerrarse, y sale en seguida. En el móvil, salir de la app mientras carga también podía dejarla colgada.
- **6942 avisos al cargar** ("curvas acortadas", cada uno con su traza). Es normal en carreteras con puntos cada 8 m. Ahora solo se cuentan, sin escribir nada, y la carga no pierde tiempo en eso.

Las capturas dicen "15 FPS" porque se hacen sin tarjeta gráfica (el procesador dibuja todo). **No es la velocidad del móvil.**

## 6. Pruebas
Prueba completa del mundo (`--worldtest`): **46 de 46 correctas.**

Comprueba, entre otras cosas:
- coordenadas del mapa y lugares;
- carreteras sobre el trazado de la IMAGEN 2;
- cruces, túneles, puentes y presa;
- terreno y superficie de la carretera (más de 33.000 rayos, ninguno fuera);
- 3 viajes en camión (por la A1, a Zermatt y a Geristein), con las ruedas siempre en el suelo y vuelco máximo de 2,7°;
- edificios a escala real;
- que los mapas viejos están borrados;
- mapa grande, minimapa y GPS;
- cámara;
- mediana;
- vegetación;
- carga y descarga de sectores.

No toqué los archivos protegidos:
- la física del camión y F4;
- el modelo Scania;
- los controles;
- el motor y el audio;
- el tráfico.

La protección de la CI sigue igual. Solo cambié dos cosas:
- quité de la lista de archivos del APK uno que ya no existe (`map_mini`);
- la prueba de arranque del juego deja ahora 2400 fotogramas en vez de 240, porque la carga del mapa suizo usa más fotogramas. Sigue exigiendo que el mundo se construya y que se cargue la escena de conducción.

## 7. Capturas y vídeo
En `docs/screenshots/alpes_suizos_2026-12-07/`:
- `s01` salida en la A1 (cámara exterior nueva);
- `s02` cabina;
- `s03`–`s09` Samedan, Arosa, Thusis, Biasca, Andermatt, Zermatt y el paso de la Furka;
- `s10` presa de Altiga;
- `s11` un cruce;
- `s12`–`s13` entrada y dentro de los túneles;
- `s14` puentes;
- `s15`–`s18` vistas aéreas y cenitales;
- `s19` minimapa;
- `s20` mapa grande.

Vídeo de conducción: `docs/screenshots/alpes_suizos_2026-12-07/video_conduccion.mp4`.

## 8. Archivos
**Nuevos:**
- `tools/swiss_map/build_swiss_map.py`;
- `data/swiss_map/` (`swiss_map.json`, `swiss_terrain.json`, `terrain_color.png`, `map_big.png`);
- `scripts/world/master_sector/alpine_buildings.gd`;
- `materials/world/alpine_building.gdshader` y `alpine_terrain.gdshader`;
- `scripts/world/swiss_world_test.gd` (sustituye a la prueba del sector maestro);
- `docs/SWISS_MAP.md` y `docs/swiss_map/`;
- tus imágenes en `source_originals/swiss_map/`.

**Modificados:**
- `scripts/world/world_drive.gd`, `world_region.gd`, `world_full_map.gd`, `world_minimap.gd`;
- `scripts/world/master_map/master_world.gd`;
- en `scripts/world/master_sector/`: `master_sector_definition.gd`, `master_sector_region.gd`, `master_terrain_model.gd`, `master_town_planner.gd`, `master_vegetation.gd`, `master_landmarks.gd`, `town_layout.gd`, `veg_library.gd`;
- en `materials/world/`: `foliage.gdshaderinc`, `foliage_cut.gdshader`, `foliage_opaque.gdshader`, `veg_dither.gdshaderinc`, `veg_impostor.gdshader`;
- `docs/WORLD.md`;
- `.github/workflows/godot-android-debug.yml`: quité los pasos de los mapas borrados, puse la prueba del mundo suizo y actualicé la lista de archivos del APK.

## 9. Lo que queda pendiente (con sinceridad)
- **No está probado en tu móvil.** No puedo decir que la optimización para Android esté terminada hasta que lo pruebes en el Infinix GT30 Pro. Por favor, mira sobre todo:
  - **Tiempo de carga:** en el ordenador son unos 48 s. En el móvil puede ser más. Si es demasiado, el siguiente paso es guardar el trazado ya calculado dentro del APK.
  - **Tirones al cargar un sector**, de hasta unos 48 ms en el ordenador.
  - **FPS en los bosques y en las vistas amplias.**
- **Nieve pintada en zonas bajas:** en la IMAGEN 1, algunas manchas claras por debajo de 1500 m son roca iluminada del relieve pintado, no nieve. Las traté como roca.
- **Cruces nuevos:** 10 sitios donde la IMAGEN 2 dibuja carreteras que se cruzan sin nudo ahora son cruces. Si alguno debería ser un paso elevado, dime cuál.
- **Escala:** 32 m por píxel, no la de la barra de la IMAGEN 3 (ver el apartado 2).
- **Detalle lejano:** a lo lejos el terreno se ve suave y algo borroso (se ve en la captura de la Furka). La IMAGEN 1 tiene píxeles de 32 m.
- **Accesos a parcelas:** algunas parcelas de los pueblos (unas 600 de 1500) no tienen camino de acceso propio, porque están junto a una calle o en zonas sin sitio.

## 10. Resultado de la CI
- Compilación `d1fdf35`: **correcta**. Han pasado:
  - las pruebas de conducción;
  - las 46 pruebas del mundo suizo;
  - la exportación del APK;
  - la comprobación de su contenido;
  - el arranque del juego.
- APK de depuración ARM64: artefacto `truck_drive_debug-arm64-d1fdf359b696a033c2a415a6538da6e621be932e` (unos 161 MB), en GitHub → Actions → la última ejecución de la rama `ccr-1eff2db8-f8t7ff`.
