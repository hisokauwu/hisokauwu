# Fase 1: edificios y aeropuerto (6-12-2026)

## Qué pediste
1. Usar tus 3 paquetes de edificios como base (no edificios dibujados por mí).
2. Añadir calles y accesos asfaltados a los edificios.
3. Variedad por tipo, con colores reales.
4. Aeropuerto completo.
5. No tocar el mapa, las carreteras, el camión, los controles, las cámaras, el GPS ni la interfaz.
6. Apuntar los problemas de carretera A y B, pero **no** arreglarlos todavía.

## Qué está hecho

### Tus modelos como base
- Se usan los 3 paquetes que me diste:
  - "Low-poly City Buildings": 20 torres.
  - "Realistic building": edificio de ladrillo de 4 plantas.
  - "City_building": manzana de ladrillo en L.
- Cada copia se gira hacia su calle, cambia un poco de tamaño y lleva uno de pocos tonos reales.
- En todo el recorrido de la prueba se construyeron:
  - **2465 copias de tus modelos**: 818 torres, 1552 de ladrillo y 99 manzanas;
  - **1658 bloques hechos por código** en la ciudad: pisos, tiendas y oficinas.
  - Tus modelos son la mayoría en el centro de Ciudad Central y de Villa Verde.
- Lo que **no** viene en tus paquetes se hace por código, con colores reales por tipo:
  - casas, naves industriales, granjas, tiendas, oficinas y bloques de pisos.
- Los créditos (CC BY 4.0) están en `docs/CREDITS.md` y junto a cada archivo.

### Calles y accesos
- **Calles de ciudad**: una cuadrícula de calles de 7 m, cada 128 m, en todas las zonas urbanas.
  - Incluye la ciudad, los pueblos, los polígonos y la zona del puerto.
  - La cuadrícula se corta al llegar a una carretera del mapa y se une a ella.
- **Accesos**: cada edificio tiene un camino de asfalto hasta la calle o carretera más cercana.
- En todo el recorrido de la prueba:
  - 1296 km de calles y 158 km de accesos;
  - **10 445 edificios unidos y 631 sin acceso (94 %)**;
  - los que no tienen acceso es porque otro edificio les tapa el paso.
- He arreglado un fallo: las calles se dibujaban boca abajo y no se veían. Ahora se ven (captura b17).

### Aeropuerto completo
- Edificios:
  - terminal con 6 pasarelas para subir al avión;
  - torre de control;
  - 3 hangares y un parque de bomberos;
  - terminal de carga con 37 muelles para camiones, oficina, almacén y 4 depósitos de combustible.
- Pista y calles de rodaje:
  - plataforma con 11 puestos de avión y 12 aviones aparcados;
  - calle de rodaje y conexiones;
  - marcas de pista: números 09/27, umbral, zona de toma y líneas amarillas.
- Luces: borde de pista, umbral, aproximación, rodaje, farolas y luces de noche.
- Lado de los coches:
  - 2 aparcamientos con 2220 coches;
  - acera de llegadas y señales.
- Carretera de acceso de 2,6 km. Empieza en el final de la S9 y pasa por la terminal de carga hasta la terminal.
  - El camión la recorre en la prueba sin problemas.

## Pruebas (todas en este ordenador, antes de subir)
| Prueba | Resultado |
|---|---|
| mastertest (mapa, carreteras, edificios, aeropuerto, rendimiento) | **PASS, 31 de 31** |
| drivetest (conducción del camión) | **PASS, 197 de 197** |
| worldtest (mundo de prueba) | **PASS, 122 de 122** |

Las pruebas de edificios comprueban lo siguiente:
- Tus modelos están cargados y son mayoría frente a los bloques hechos por código.
- Hay todos los tipos de edificio.
- Ningún edificio está sobre una carretera, una zona asfaltada ni el aeródromo.
- No hay árboles dentro de los edificios.
- Todos los edificios tienen colisión.
- Al menos el 80 % tienen acceso (sale un 94 %).

Rendimiento medido en la prueba:
- memoria 425 MB (pico 596 MB);
- trabajo más largo en el hilo principal 18,5 ms;
- streaming máx. 39,9 ms en un fotograma.

## Capturas
Están en `docs/screenshots/edificios_2026-12-06/`:
- b01, b02, b14: torres de Ciudad Central (tus modelos), vista aérea.
- b04, b05: pisos y tiendas.
- b06, b07, b16: tus edificios de ladrillo (Ciudad Central y Villa Verde).
- b09, b10: naves industriales y puerto.
- b11: casas de Villa Verde.
- b12: granja.
- b13: de noche.
- b17: calles y accesos vistos desde arriba.
- a01 a a09: aeropuerto. Incluye vista aérea, acera de la terminal, aviones, torre, hangares, carga, marcas de pista, acceso desde la S9 y noche.

## Archivos cambiados (resumen)
- Nuevos:
  - `master_town_planner.gd` (dónde va cada edificio, las calles y los accesos);
  - `building_models.gd` (carga tus modelos);
  - `building_set.gd`;
  - `building_kit.gd`;
  - `master_airport.gd`;
  - `materials/world/facade.gdshader`;
  - `tools/building_showcase.*`.
- Cambiados:
  - `master_landmarks.gd`, `master_sector_region.gd`, `master_sector_definition.gd`;
  - `master_terrain_model.gd` (terreno llano del aeropuerto);
  - `master_tile_terrain.gd`;
  - `master_sector_test.gd` (pruebas nuevas).
- Añadidos: `assets/models/buildings/` (tus 3 paquetes, sin cambiar).
- Documentos: `docs/CREDITS.md`, `docs/MASTER_MAP.md`, `docs/CHANGES.md`.
- **No tocado:**
  - escenas, física, camión Scania, controles, cámaras, GPS e interfaz;
  - `export_presets.cfg`;
  - el mapa, las ciudades y las carreteras.

## Problemas que quedan (honesto)
1. Calles y accesos: solo se ven, no tienen colisión propia. El camión rueda sobre el terreno, que está a la misma altura.
2. La parte de atrás de la manzana de ladrillo ("City_building") es lisa, porque el modelo original viene así.
3. 631 edificios (6 %) no tienen acceso, porque otro edificio les tapa el camino.
4. 2220 coches en el aeropuerto pueden pesar en móviles lentos. Hay que probarlo en el Infinix GT30 Pro.
5. La vista aérea nocturna del aeropuerto es muy oscura.
6. Casas, granjas y naves no vienen en tus paquetes, así que siguen hechas por código. Si me pasas modelos de esos tipos, los pongo.
7. No he probado en el móvil real; solo en el ordenador, con el renderizador móvil.

## Apuntado para la siguiente fase (NO hecho)
- **A**: las líneas blancas de borde están demasiado dentro de la carretera. Hay que llevarlas al borde real del carril y dejar arcén asfaltado por fuera.
- **B**: hay que abrir la mediana solo en enlaces, rampas o pasos marcados (cada 5–8 km), con cambios de sentido seguros.
- Espero tu revisión de los edificios antes de empezar A y B.

## Mensaje para copiar
> Fase 1 de edificios lista. Ya uso mis 3 paquetes como base: 818 torres, 1552 edificios de ladrillo y 99 manzanas en el recorrido de prueba. He puesto una cuadrícula de calles en las zonas urbanas y accesos asfaltados al 94 % de los edificios. El aeropuerto está completo: terminal, torre, hangares, carga, aviones, aparcamientos, luces y marcas. Pruebas: mastertest 31/31, drivetest 197/197 y worldtest 122/122. Pendiente: probar en el Infinix y arreglar las líneas de borde (A) y las aperturas de la mediana (B) cuando dé el visto bueno a los edificios.

## CI (compilación en línea)
- Commit d6aa13d: **éxito**. Las pruebas en línea han pasado y el APK está generado.
- Enlace: https://github.com/hisokauwu/hisokauwu/actions/runs/47586900643 (el APK está en "Artifacts").
