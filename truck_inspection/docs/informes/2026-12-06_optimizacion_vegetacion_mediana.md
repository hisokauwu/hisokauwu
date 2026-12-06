# Vegetación sin parpadeos, más distancia y mediana con aperturas (6-12-2026)

## Qué pediste
1. Quitar el parpadeo y los saltos de los árboles (tu vídeo del móvil).
2. Ver los árboles más lejos, midiendo el rendimiento.
3. Transiciones suaves entre niveles, sin huecos ni árboles dobles.
4. Mejor carga por sectores, usando hilos.
5. Árboles lejanos menos planos y menos repetidos.
6. La mediana de hormigón:
   - solo donde hace falta;
   - aperturas en cruces y en cambios de sentido;
   - nunca huecos al azar.
7. No tocar:
   - los modelos ni el mapa;
   - el camión, los controles, las cámaras, el GPS ni la interfaz.

## 1. Problemas encontrados y su causa
Los encontré viendo tu vídeo fotograma a fotograma y midiendo en el juego.

| Problema | Causa |
|---|---|
| Los árboles "saltan" al acercarte | Cada nivel (modelo, copia ligera, foto) se cortaba de golpe a una distancia fija. |
| Cambio de color al cambiar de nivel | Los modelos se veían casi negros: las hojas se iluminaban según su propia orientación, y la mitad miran hacia el otro lado. Las fotos lejanas salían el doble de claras. |
| Árboles que desaparecen a 1,6 km | A partir de 1,6 km se quitaba de golpe una de cada dos fotos. |
| Árboles que aparecen en el horizonte | Las fotos se dibujaban hasta 3,2 km, pero los sectores solo se cargan hasta 2,6 km. Al cargar un sector, aparecía un bosque entero de golpe. |
| Hojas que brillan y "hierven" a lo lejos | En las texturas pequeñas (lejos), el borde de las hojas se vuelve semitransparente y se cortaba al azar. |
| La hierba termina en una línea | Corte fijo a 55 m. |
| Mediana demasiado larga | Las autopistas solo tenían aperturas en los cruces: hasta más de 20 km de muro seguido, sin cambios de sentido, y terminaba en un corte plano. |

## 2. Qué he cambiado en la vegetación
- **Transición suave entre niveles**:
  - En cada cambio de nivel hay una zona del 15 % de la distancia (entre 4 y 300 m).
  - En esa zona un nivel se deshace píxel a píxel mientras el otro aparece con el dibujo complementario.
  - Las sombras también se deshacen así.
  - En cada distancia, la suma siempre es un árbol entero. Lo comprueba una prueba.
- **Mismo color en todos los niveles**:
  - Las hojas de árboles y arbustos se iluminan como una copa (como hacen los juegos con vegetación).
  - Así se ven con el verde de tu textura, igual que la foto lejana.
  - Medido: diferencia de un 10 % o menos.
  - La hierba y las plantas no cambian, mantienen su luz.
- **Fotos lejanas**:
  - Desaparecen poco a poco entre 2,25 y 2,55 km, antes del borde de carga.
  - Más allá de 1,3 km, la mitad se deshace poco a poco a lo largo de 600 m, sin saltos.
  - Cada foto está o no reflejada (espejo) y es un poco más clara u oscura según su posición, para que el bosque no sea la misma foto repetida.
  - La luz es igual desde todos los lados, así al girar la cámara no cambian.
- **Hojas lejanas estables**: el recorte de las hojas se ajusta según la distancia, así no se adelgazan ni brillan.
- **Menos trabajo para el móvil**:
  - Cada especie y nivel está partido en 4 cuadrantes alrededor del camión.
  - El motor no dibuja los cuadrantes que quedan detrás de la cámara.
  - Los cuadrantes vacíos se ocultan.
- **Hilos**:
  - Cada 9 m, la vegetación cercana se recalcula en otro hilo (también los troncos con colisión).
  - El hilo principal solo la coloca: máximo 1,5–3 ms.
- **Carga en la dirección de marcha**: los sectores de delante se cargan 500 m más lejos que los de los lados.
- **Lo que no he cambiado**:
  - los modelos;
  - dónde está cada árbol (el reparto es el mismo);
  - el mapa y sus coordenadas;
  - no hay edificios.

## 3. Distancias nuevas
| Especie | Modelo completo | Copia ligera | Foto lejana |
|---|---|---|---|
| Pinos | 70 → **90 m** | 200 → **260 m** | 3,2 → **2,4 km** (se deshace hasta 2,55 km) |
| Frondosos | 22 m (igual) | 80 → **90 m** | 3,2 → **2,4 km** |
| Arbusto | 24 → **26 m** | 70 → **80 m** | 700 m |
| Planta amarilla | 40 → **45 m** | 110 → **120 m** | – |
| Planta pequeña | 40 m | 90 → **100 m** | – |
| Hierba | 55 → **48 m** (con transición de 7 m) | – | – |

**Por qué estos valores**:
- Probé primero pinos 140/450 m y frondosos 35/160 m. Daba **5,5 millones** de triángulos dentro del bosque (antes 1,6). Era demasiado para el móvil.
- Los frondosos de tu paquete pesan 7 000–42 000 triángulos cada uno, así que el modelo completo se queda en 22 m.
- Los pinos son ligeros (unos 500 triángulos) y por eso llegan más lejos.
- La foto lejana acaba antes que antes (2,4 km en vez de 3,2 km). Así no aparecen árboles de golpe en el borde de los sectores cargados, que está a 2,6 km.

## 4. Mediana de hormigón
- **Revisada toda la red del mapa maestro**:
  - 4 autopistas (A);
  - 7 nacionales (N);
  - 17 secundarias (S);
  - 12 rurales (R).
- **Solo las autopistas tienen mediana**. Las nacionales, secundarias y rurales no tienen ningún muro (comprobado por una prueba).
- **Aperturas**: solo en los cruces de autopista (como antes) y en **cambios de sentido** nuevos.
- **Cambios de sentido**:
  - Uno por cada tramo de 6 km sin aperturas.
  - Miden 40 m.
  - Solo en tramos rectos (radio de 1,5 km o más) y llanos (pendiente del 4 % o menos), durante 150 m antes y después.
  - A más de 300 m de puentes, túneles y del final de la carretera.
  - Resultado:
    - A2–A3, 45,4 km: 4 aperturas de cruce y 4 cambios de sentido;
    - A4, 19,6 km: 2 cambios de sentido.
  - El tramo cerrado más largo es ahora de 10,2 km.
- **Final en rampa**:
  - En cada apertura, la mediana baja de 0,8 m a 0,12 m a lo largo de 8 m, en vez de acabar en un muro plano.
  - La colisión también es más baja en la rampa.
- **Sin huecos al azar**: una prueba comprueba que cada apertura es un cruce o un cambio de sentido. Los bordes de los sectores no cuentan como final.
- No he movido ninguna carretera ni cambiado su forma ni sus conexiones.

## 5. Rendimiento antes y después
Medido en el ordenador con el renderizador móvil, a 1280×720, en los mismos sitios de las capturas.

| Vista | Triángulos antes | Triángulos después | Llamadas de dibujo |
|---|---|---|---|
| Pinar, suelo | 1,56 M | 2,31 M | 303 → 340 |
| Bosque frondoso, suelo | 1,87 M | **1,63 M** | 181 → 206 |
| Bosque mixto, suelo | 1,65 M | 2,14 M | 201 → 260 |
| Ribera | 0,87 M | **0,71 M** | 220 → 234 |
| Parque | 0,94 M | **0,86 M** | 293 → 303 |
| Cuneta rural | 0,92 M | **0,79 M** | 278 → 287 |
| **Camión en carretera entre pinos** | 1,14 M | **1,13 M** | 317 → 334 |
| **Cabina** | 1,05 M | **1,04 M** | 334 → 351 |
| Paisaje lejano | 0,43 M | 0,43 M | 223 → 229 |

**Resumen**:
- En las vistas de juego (camión y cabina) el coste es **igual que antes**, aunque los árboles se ven más lejos. Esto se debe a los cuadrantes.
- Dentro del bosque, a pie y mirando entre los árboles, sube hasta 2,3 M (antes 1,6 M).

| Medida | Antes | Después |
|---|---|---|
| Recalcular la vegetación cercana | 2,8 ms en el hilo principal | hilo aparte; 1,5–3 ms en el hilo principal |
| Trabajo más largo del hilo principal | 10,7 ms | 11,9 ms |
| Memoria | 476 MB (pico 659 MB) | 491 MB (pico 660 MB) |
| Cálculo de un sector (otro hilo) | 0,3 s | 0,3 s |

Los 15 MB de memoria más vienen de la carga hacia delante (17 sectores cargados en vez de 15).

## 6. Pruebas (en este ordenador, antes de subir)
| Prueba | Resultado |
|---|---|
| mastertest (mapa, carreteras, mediana, vegetación, aeropuerto, rendimiento) | **PASS, 41 de 41** |
| drivetest (conducción del camión) | **PASS, 197 de 197** |
| worldtest (mundo de prueba, incluye la mediana del Valle Grande) | **PASS, 122 de 122** |

**Pruebas nuevas, mediana**:
- solo hay mediana en las autopistas;
- cada apertura es un cruce o un cambio de sentido;
- los cambios de sentido están en tramos rectos y llanos, lejos de puentes y túneles;
- los finales están en rampa.

**Pruebas nuevas, vegetación**:
- **Niveles**: en cada distancia (cada 25 cm), los niveles de cada especie suman exactamente un árbol. Error máximo 0,0000.
- **Borde de sectores**: en la esquina donde se juntan 4 sectores, 556 árboles, ninguno falta y ninguno está repetido.
- **Velocidades**: conduciendo a 36, 90 y 144 km/h, la vegetación va como mucho 11,7 m por detrás del camión y siempre está cubierta.
  - Hilo aparte: máximo 3,4 ms.
  - Hilo principal: máximo 2,9 ms.

## 7. Capturas
Están en `docs/screenshots/optimizacion_2026-12-06/`. Las de antes están en `docs/screenshots/vegetacion_2026-12-06/`, con los mismos nombres.

**Vegetación a distintas distancias**:
- v01 a v06, de cerca (suelo) y desde el aire: pinar, frondoso, mixto, ribera, parque y cuneta;
- v07 y v08: el camión entre pinos;
- v09: la hierba;
- v11: el paisaje lejano.

**Mediana**:
- m01: cambio de sentido en la A2–A3;
- m02: el mismo desde el aire;
- m03: final en rampa de cerca;
- m04: apertura en un cruce de autopista;
- m05: carretera nacional y carretera secundaria sin muro.

## 8. Archivos cambiados
**Vegetación**:
- `scripts/world/master_sector/veg_library.gd`
- `scripts/world/master_sector/master_vegetation.gd`
- `scripts/world/master_sector/veg_sector.gd`
- `materials/world/foliage.gdshaderinc`
- `materials/world/foliage_cut.gdshader`
- `materials/world/foliage_opaque.gdshader`
- `materials/world/veg_impostor.gdshader`
- `materials/world/veg_dither.gdshaderinc` (nuevo)

**Carga de sectores**: `scripts/world/master_sector/master_sector_region.gd`

**Mediana**:
- `scripts/world/world_region.gd` (cambios de sentido)
- `scripts/world/road_builder.gd` (finales en rampa)

**Pruebas**:
- `scripts/world/master_sector/master_sector_test.gd`. Para hacer capturas: `--medianshots=<carpeta>`.
- `scripts/world/world_test.gd` (solo añade el número de cambios de sentido al resultado).

**Documentos**: `docs/MASTER_MAP.md`, `docs/CHANGES.md` y este informe.

**No tocado**:
- modelos de vegetación y datos de `data/vegetation/`;
- mapa, coordenadas y carreteras;
- camión, física, F4, controles, cámaras, GPS e interfaz;
- escenas, `export_presets.cfg` y `project.godot`.

## 9. Problemas que quedan
1. **No lo he probado en el Infinix GT30 Pro**. No puedo decir que esté optimizado para ese móvil hasta que lo pruebes tú. Todo está medido en el ordenador con el renderizador móvil.
2. **Dentro del bosque, a pie**, la vista más pesada tiene 2,3 millones de triángulos (antes 1,6). Si en el móvil va lento ahí, el primer ajuste es bajar la copia ligera de los pinos de 260 m a 200 m (en `veg_library.gd`).
3. **La transición es un tramado de píxeles**: muy de cerca y muy despacio se puede ver un punteado durante el cambio de nivel. Es más suave que un salto, pero no es una transparencia real (en el móvil, una transparencia real costaría mucho más).
4. **Las hojas de los árboles se ven más claras que antes**. Es el verde de tu textura, porque antes salían casi negras. Si las prefieres más oscuras, se ajusta con `CROWN_LIGHT` en `veg_library.gd`.
5. **Las fotos lejanas son de un solo ángulo**. Con el espejo y los cambios de brillo se nota menos la repetición, pero desde el aire siguen pareciendo algo planas.
6. **Los árboles acaban a 2,55 km**. Más lejos solo hay terreno, porque los sectores se cargan hasta 2,6 km (3,1 km delante del camión).
7. **Los cambios de sentido son un hueco de 40 m en la mediana**, sin carril de espera.
8. **Valle Grande**: su autopista (10,9 km) tiene varios cruces y curvas, y ningún tramo cumple las condiciones, así que tiene 0 cambios de sentido. Sí tiene los finales en rampa.

## Mensaje para copiar
> He arreglado el parpadeo de los árboles. Cuando un árbol cambia de nivel ya no salta, se funde poco a poco. Los modelos y las fotos lejanas tienen ahora el mismo color. Las fotos lejanas ya no aparecen ni desaparecen de golpe. Los pinos se ven completos hasta 90 m y con copia ligera hasta 260 m. Los árboles lejanos llegan a 2,4 km y se desvanecen antes del borde de carga. La vegetación se calcula en otro hilo, y por eso las vistas de conducción cuestan lo mismo que antes. En la mediana hay 6 cambios de sentido en tramos rectos y llanos, y la mediana baja en rampa en cada apertura. Las carreteras nacionales, secundarias y rurales no tienen muro. Pruebas: mastertest 41/41, drivetest 197/197 y worldtest 122/122. Falta probarlo en el Infinix GT30 Pro.

## CI (compilación en línea)
- Commit af8c3f4: **éxito**. Las pruebas en línea han pasado y el APK está generado (157 MB).
- Enlace: https://github.com/hisokauwu/hisokauwu/actions/runs/47611024203 (el APK está en "Artifacts").
