# Ronda 19: caídas de FPS en carreteras con bosque denso

Fecha: 17-12-2026 · Rama: `ccr-1eff2db8-f8t7ff`

## 1. Resumen corto

- **Medí primero y cambié después.** Revisé cada grupo de árboles por separado y lo apagué y encendí uno a uno, varias veces.
- **El problema principal en el bosque denso son las sombras de las hojas.** No son los árboles que se ven. En la carretera del bosque denso ("vista_montes", cámara de persecución), las hojas que se dibujan en el mapa de sombras eran **~70 % del tiempo del fotograma**. Son pocos triángulos (97 000) y solo 35 llamadas de dibujo: el coste es de **relleno de píxeles** (fill), no de geometría.
- **Cambio 1:** un shader de hojas "solo sombra" más ligero. Da la misma sombra (comparación de imágenes más abajo).
  - **Medido en el PC: el fotograma del bosque denso pasa de ~1890 ms a ~1090 ms (−42 %).**
- **Segundo problema: tirones al cargar a velocidad alta.** Algunos viaductos de 3–6 km se construían en un solo paso de 155–220 ms. Eso es un fotograma congelado.
- **Cambio 2:** los puentes se construyen por tramos y el mobiliario (vallas, postes, balizas) por trozos.
  - **Medido: el peor fotograma al conducir pasa de 160,7 ms a 18,9 ms.**
- **No toqué:**
  - las 4 primeras filas de árboles a cada lado;
  - los bosques lejanos;
  - la cantidad de árboles;
  - el mapa de sombras de 4096;
  - la distancia de sombras;
  - mapa, carreteras, terreno, camión, cámara, HUD, minimapa, tiempo, niebla y luz.
- **Pruebas:** worldtest **87/87**, drivetest **199/199**, viewtest **89/89**.
- ⚠️ **No está probado en el Infinix GT30 Pro.** Las cifras son del PC de pruebas, que **no tiene tarjeta gráfica** (dibuja por software). Sirven para comparar antes y después, **no** son los FPS del móvil.

## 2. Qué es medido y qué es estimado

| Tipo | Qué |
|---|---|
| **Medido** (PC de pruebas, render por software) | Tiempo de fotograma por lugar, apagando cada grupo; triángulos y llamadas de dibujo; instancias por grupo; overdraw; tiempos de construcción de sectores; peor fotograma conduciendo (CPU, sin pantalla). |
| **Medido** (imágenes) | La sombra con el shader nuevo y con el viejo es igual: diferencia media de 0,38 sobre 255. |
| **Estimado** | Que en el móvil la mejora también sea grande. Lo pienso porque en los móviles el relleno de píxeles del mapa de sombras suele costar mucho. Pero **no lo he medido en el teléfono**. |
| **No medido** | FPS reales en el Infinix GT30 Pro, temperatura y batería. |

## 3. Auditoría (antes de cambiar nada)

### 3.1 Qué scripts controlan los árboles

| Parte | Script | Qué hace |
|---|---|---|
| Árboles cercanos (3D) | `scripts/world/master_sector/master_vegetation.gd` | Anillos de MultiMesh por especie y cuadrante. Tiene tres niveles: modelo completo, modelo ligero y nivel **solo sombra** (hasta 45 m). Se recalculan en otro hilo cada ~15 m. Dan prioridad a lo que hay delante. |
| Modelos y materiales | `scripts/world/master_sector/veg_library.gd` | Carga especies, LOD y shaders de hojas. |
| Filas junto a la carretera | `scripts/world/master_sector/veg_sector.gd` | 8 árboles por lado cada 60 m. Modelos completos hasta 26 m de la carretera. |
| Fotos lejanas | `FarTrees_*` | Quads de impostor por trozos de 1 km, hasta 2,4 km. |
| Sombras simuladas lejanas | `TreeShadows_*` | Manchas en el suelo hasta 2 km. Son baratas. |
| Árboles del horizonte | `MasterHorizon` (`HorizonTrees_*`) | De 2,4 a 5 km. |
| Carga de sectores | `master_sector_region.gd` | Trabajos en el hilo principal, con un presupuesto de 6 ms por fotograma. |

### 3.2 Tiempo de fotograma por lugar (ms, render por software; preset Equilibrado; tiempo despejado)

| Lugar | Tipo | Antes | Después |
|---|---|---|---|
| salida | carretera abierta | 379 | 390 (igual, dentro del ruido) |
| pinar | bosque, poco denso junto a la carretera | 379 | 378 |
| frondoso | bosque con montes lejanos | 429 | 438 (igual, dentro del ruido) |
| **vista_montes** | **carretera con bosque denso** (221 modelos completos + 959 ligeros cerca) | **1839–1959** | **1084–1097** |

En la carretera abierta y en el bosque poco denso no había un problema de árboles, y por eso no cambian.

### 3.3 Qué cuesta cada grupo en el bosque denso

Antes, apagando cada grupo y comparando (pruebas A/B alternadas, dos veces cada una):

| Grupo apagado | Fotograma | Ahorro |
|---|---|---|
| (todo encendido) | ~1890 ms | — |
| **nivel solo sombra (hojas en el mapa de sombras)** | ~550 ms | **~1340 ms (~70 %)** |
| modelos completos cercanos | ~1790 ms | ~100 ms |
| modelos ligeros | ~1845 ms | ~45 ms |
| fotos lejanas / sombras simuladas / árboles del horizonte | cada uno ≤ ~50 ms | dentro del ruido |

- **Triángulos en el bosque denso:**
  - cámara: 1,06 millones en 304 llamadas de dibujo;
  - sombras: 159 000–183 000, de los que el nivel de hojas son 97 000 en 35 llamadas.
- **Overdraw** (capas medias por píxel; 1 = cada píxel se pinta una vez):
  - salida 0,44 (0,41 sin vegetación);
  - frondoso 0,54 (0,49 sin vegetación);
  - vista_montes 0,57 (0,44 sin vegetación).
  - Es moderado. Las hojas de la cámara no son el problema.
- **Memoria:** unos 670–730 MB fijos, igual antes y después. No hay presión de memoria.
- **Conclusión:** el bosque denso estaba limitado por la **GPU, en el relleno del mapa de sombras**. El shader de hojas completo (con filtro anisótropo, color y luz) se ejecutaba para cada píxel del mapa de sombras, aunque allí solo hace falta saber "hay hoja / no hay hoja".

### 3.4 Pruebas de opciones (bosque denso, antes de elegir)

| Opción probada | Fotograma | ¿La usé? |
|---|---|---|
| **Shader ligero para la sombra de las hojas** | ~1090 ms | **Sí.** La sombra es igual. |
| Mapa de sombras 2048 en vez de 4096 | ~900 ms | **No.** Bajaría la nitidez que elegiste en la ronda 13. |
| Alcance de la sombra de las hojas 36 m en vez de 45 m | ~1655 ms | **No.** Las sombras podrían aparecer de golpe. |
| La mitad de instancias con sombra | ~1115 ms | **No.** Cambia cómo se ve el bosque. |
| Sin filtro anisótropo | ~1767 ms | **No** para la cámara. Solo se quitó en el shader de sombra, donde no se ve. |

## 4. Cambios hechos

### 4.1 Shader de hojas solo para sombras (nuevo)

- **Nuevo:** `materials/world/foliage_shadow.gdshader`.
  - Usa el **mismo código de vértices** que las hojas normales (viento, bandas, fundido entre LOD). La silueta de la sombra se mueve igual.
  - En el fragmento solo lee la transparencia de la hoja, aplica el mismo corte y la misma nitidez por mipmap, y descarta. No calcula color ni luz.
  - En la textura usa filtro normal en vez de anisótropo. En una sombra no se nota.
- **Cambiado:**
  - `materials/world/foliage.gdshaderinc`: la línea de la textura elige el filtro según `FOLIAGE_SHADOW`. Las hojas que se ven siguen con el filtro anisótropo de siempre.
  - `scripts/world/master_sector/veg_library.gd`: el nivel "solo sombra" usa este shader. Los niveles que ve la cámara usan el de siempre.
- **Misma sombra:** comparé imágenes con el viento parado.
  - Diferencia media: 0,38 sobre 255.
  - Solo el 0,77 % de los píxeles cambia más de 3/255. Son puntitos sueltos en el borde de las sombras de hojas.
  - Capturas: `sombra_shader_viejo.jpg`, `sombra_shader_nuevo.jpg` y `sombra_diferencia_x8.png` (diferencia ×8, casi negra).
- **Reversible:** basta con volver a poner `cut` en lugar de `leaf_shadow` en `veg_library.gd`. La prueba A/B lo hace y vuelve a ~1850–1890 ms.

### 4.2 Sin tirones al cargar puentes largos y mobiliario

- **El problema:**
  - Al conducir rápido, la carga de un sector tenía un único trabajo "puentes y túneles". En un viaducto de 3211 filas (unos 6,4 km) tardaba **155–220 ms seguidos**, y el presupuesto de 6 ms por fotograma no puede partir un trabajo.
  - El mobiliario de la carretera también era un solo trabajo de 22–26 ms.
- **El cambio** (`scripts/world/road_builder.gd` y `master_sector_region.gd`):
  - Cada puente se construye en **tramos de 160 filas**, un trabajo por tramo. Los pilares se calculan sobre el puente entero y cada tramo coge los suyos, así que la geometría es la misma.
  - El mobiliario se construye en un trabajo por trozo de 50 filas.
  - `build_bridges` y `build_furniture` siguen existiendo y hacen lo mismo que antes, ahora llamando a los trozos.
- **Medido** (conducción sin pantalla, solo CPU, 4000 m a 90 km/h):

| Ruta | Medida | Antes | Después |
|---|---|---|---|
| pinar (S10, con viaducto) | media | 4,07 ms | 3,07 ms |
| | p99 | 13,7 ms | 10,6 ms |
| | **peor fotograma** | **160,7 ms** | **18,9 ms** |
| | fotogramas > 33 ms | 2 | 0 |
| | trabajo más largo | 154,8 ms (puentes) | 11,7 ms (un tramo de puente) |
| frondoso (N4/S44) | media | 3,30 ms | 2,72 ms |
| | p99 | 13,0 ms | 9,85 ms |
| | peor fotograma | 31,6 ms | 26,7 ms |
| | trabajo más largo | 26,3 ms (mobiliario) | 20,1 ms (pueblo, no lo toqué) |

- Las cifras de CPU sin pantalla no incluyen el coste de dibujar.
- Recalcular los árboles cercanos en otro hilo no da tirones: aplicarlo cuesta como máximo 2,3 ms.

## 5. Lo que NO cambié, y por qué

- **Las 4 primeras filas de árboles a cada lado de la carretera:** intactas. Siguen con el modelo completo, sin imágenes planas cerca, con los mismos colores y la misma colocación. Las capturas de antes y después son iguales.
- **Bosques lejanos de las montañas** (fotos lejanas, sombras simuladas, árboles del horizonte): intactos. Medí que cuestan poco (≤ ~50 ms cada grupo en el peor caso, dentro del ruido). No se ven pálidos ni desaparecen.
- **Densidad de árboles:** igual.
- **Sombras:** el mapa de 4096, la distancia de 35 m, los 2 cortes y el alcance de 45 m del nivel de sombra siguen igual. No subí la resolución.
- **Mapa, carreteras, ciudades, terreno, ríos, camión, física, cámara, HUD, minimapa, tiempo, niebla y luz:** sin cambios. Los puentes son los mismos, solo se construyen por tramos.
- **Un hallazgo que no toqué:** en un recorrido vi tirones periódicos de 20–26 ms cada 50–100 m. Con la comprobación de ruta del minimapa apagada (solo para diagnóstico) desaparecieron. En otro recorrido normal no volvieron a salir, así que **no es concluyente**. El minimapa está protegido y no lo cambié. Si en el móvil notas un tirón pequeño y regular, dímelo y lo miramos.
- **El pueblo** (un trabajo de ~20 ms al cargarse): no lo toqué, porque no tiene que ver con los árboles.

## 6. Capturas (`docs/informes/capturas_2026-12-17/`)

| Archivo | Qué es |
|---|---|
| `antes_*.jpg` / `despues_*.jpg` | Misma posición y cámara en salida, pinar, frondoso y vista_montes (bosque denso). Son iguales: no cambia nada visible. |
| `sombra_shader_viejo.jpg` / `sombra_shader_nuevo.jpg` | La sombra de las hojas con el shader anterior y con el nuevo. |
| `sombra_diferencia_x8.png` | Diferencia entre las dos, multiplicada por 8. Casi negra. |
| `overdraw_vista_montes.png` | Mapa de capas por píxel en el bosque denso. |

## 7. Pruebas automáticas

| Prueba | Resultado |
|---|---|
| worldtest | **PASS, 87 de 87** |
| drivetest | **PASS, 199 de 199** |
| viewtest | **PASS, 89 de 89** (con `--fixed-fps 30`, como en rondas anteriores; la 1.ª vez, a 60, se quedó sin tiempo en este PC lento y fallaron 6 comprobaciones de controles por tiempos) |

El worldtest tiene **2 comprobaciones nuevas**:

1. **"forest frame rate":** las hojas del nivel de sombra usan el shader ligero (14 de 14), y ningún nivel que ve la cámara lo usa.
2. **"loading spikes":** ningún tramo de puente pasa de 160 filas, cada fila de cada puente está en un tramo (84 puentes, el mayor de 3211 filas) y el mobiliario va en un trabajo por trozo.

Herramientas de medida nuevas en `swiss_world_test.gd`:

- `--mtonly=forest_audit`: auditoría por lugar y recorrido conduciendo.
- `--mtonly=forest_ab`: grupos apagados uno a uno y comparación de la sombra.

## 8. Cómo comprobarlo en el Infinix GT30 Pro

1. Instala el APK de abajo.
2. Usa el preset **Equilibrado** y tiempo despejado, como en las medidas.
3. Conduce por una carretera con bosque denso, por ejemplo la que sale de "vista_montes". Mira el contador de **FPS** arriba en el centro.
4. Compara con el APK de la ronda 18 en el mismo sitio.
5. Conduce rápido (90 km/h o más) por una carretera con un viaducto largo. Antes podía haber un parón corto al cargar; ahora no debería.
6. Dime los FPS de cada versión en el bosque denso y en carretera abierta. Con eso puedo decir si la mejora es real en el teléfono.

## 9. APK

CI correcto (run 48706527846, todas las pruebas en verde): https://github.com/hisokauwu/hisokauwu/actions/runs/48706527846/artifacts/16484234700
