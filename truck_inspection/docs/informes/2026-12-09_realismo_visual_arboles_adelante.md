# Informe: realismo visual y árboles que se cargan por delante del camión (9 de diciembre de 2026)

> **Importante, antes de leer:**
> - **No probé nada en tu Infinix GT30 Pro.** Todas las medidas son de este servidor, que dibuja **por software** (sin tarjeta gráfica): un cuadro tarda unos 300 ms aquí. Por eso los milisegundos **solo sirven para comparar antes y después**, no para saber los FPS del teléfono. Los triángulos, llamadas de dibujo, sombras y memoria sí son cifras reales del juego.
> - **No usé nada de fuera:** ni plugins, ni paquetes de modelos, ni texturas descargadas. Todo es de Godot 4.5 y sombreadores propios. La tabla de color (LUT) se crea dentro del juego.
> - **No cambié:** el mapa, las carreteras, la física, el camión (modelo y archivos), los controles, la cámara, el HUD ni el minimapa.

## Resumen corto
1. **Imagen:** nuevo menú **FILTROS DE IMAGEN** con tres estilos (**ORIGINAL**, **REALISTA**, **CINEMATOGRÁFICO**) y cada filtro suelto: tonemapping AgX/ACES, corrección de color, LUT, bloom, viñeta y filtro anisotrópico. Todo se aplica al instante y se guarda.
2. **Camión más realista:** pintura con brillo, cromo de verdad y cristales transparentes (antes eran mates). Las luces del camión son ahora más intensas para que el bloom las encuentre.
3. **Árboles por delante (lo más importante):** el juego mira **hacia dónde va el camión, por la carretera real (curvas incluidas)** y carga los árboles detallados **mucho más lejos por delante**, a **los dos lados**, sin que aparezcan de golpe. Detrás no cambia nada.
4. **Nueva distancia de árboles: MUY LARGA.**
5. **Rendimiento:** mismas llamadas de dibujo; unos pocos triángulos más por los árboles de delante. Ver la sección de medidas.

---

## 1. Imagen (post-procesado)

### Dónde está
**MENÚ → GRÁFICOS… → FILTROS DE IMAGEN…**

| Botón | Valores | Qué hace |
|---|---|---|
| ESTILO: ORIGINAL | — | Pone la imagen como era (AgX, el ajuste de color de antes, sin LUT, sin bloom, sin viñeta) |
| ESTILO: REALISTA | — | ACES, color natural, LUT natural, bloom bajo, sin viñeta |
| ESTILO: CINEMATOGRÁFICO | — | ACES, color de cine, LUT de cine, bloom bajo, viñeta baja |
| TONEMAPPING | AgX / ACES | Cómo se pasan las luces fuertes a la pantalla |
| CORRECCIÓN DE COLOR | NO / ORIGINAL / NATURAL / CINE | Brillo, contraste y saturación |
| LUT | NO / NATURAL / CINE / CÁLIDA / FRÍA | Tabla de color 3D |
| BLOOM | NO / BAJO / MEDIO / ALTO | Halo suave alrededor de las luces |
| VIÑETA | NO / BAJA / MEDIA / ALTA | Oscurece un poco las esquinas |
| FILTRO ANISOTRÓPICO | NO / 2x / 4x / 8x / 16x | Nitidez del asfalto visto de lado |

- El estilo que está activo se ve marcado. Si cambias un filtro suelto, los demás se quedan como estaban.
- **Valor la primera vez:**
  - en ordenador: REALISTA;
  - en teléfono: REALISTA pero con **BLOOM apagado**, porque es el filtro que más cuesta (ver sección 4).

### Tonemapping: comparé AgX (el que ya tenías) con ACES
- **Solo hay uno a la vez.** Nunca se ponen dos encima.
- Medí el brillo medio de la misma vista, de día:

| | Brillo medio (0 a 1) |
|---|---|
| AgX, exposición 1,15 (el de antes) | 0,403 |
| ACES 0,80 | 0,370 |
| ACES 0,90 | 0,397 |
| ACES 0,95 | 0,410 |
| ACES 1,00 | 0,425 |

- Elegí **ACES con exposición 0,93**: queda con el **mismo brillo que antes** (0,405 frente a 0,403), con más contraste en los tonos medios y las luces fuertes (cielo, lados al sol) se suavizan bien.
- **Por qué ACES para REALISTA:** da colores más ricos sin cambiar el brillo general. AgX sigue disponible (estilo ORIGINAL o el botón TONEMAPPING).

### Corrección de color y LUT
- **NATURAL:** baja un poco solo los verdes demasiado chillones (hierba y árboles); **deja neutros el asfalto, el hormigón, el blanco y el metal del camión**; curva en S muy suave.
- **CINE:** sombras un poco azul verdoso y luces un poco cálidas (estilo película), contraste algo mayor.
- **CÁLIDA / FRÍA:** cambia el balance de blancos.
- La LUT es una tabla 3D de 32×32×32 que se crea en código al empezar (no hay archivo descargado). Funciona en el renderizador **Mobile**: se probó que una tabla “sin cambios” deja la imagen igual (diferencia 1,5/255, solo redondeo) y que la de cine cambia la imagen exactamente como dice su regla.

### Bloom
- Solo brilla lo que es **más fuerte que el blanco**: faros, lámparas y el sol bajo. **De día no deja la imagen borrosa** (cambio medido: 0,12/255, nada).
- De noche, mirando los faros, BLOOM ALTO pone un halo suave alrededor (2115 puntos más claros; ver `pp_noche_sin_bloom.jpg` y `pp_noche_bloom_alto.jpg`).
- **Límite que encontré:** en el renderizador Mobile, una luz de solo 2 o 3 píxeles (por ejemplo, los faros vistos de lejos) **no produce halo**. Mobile limita lo brillante que puede ser un píxel, así que una luz muy pequeña desaparece al hacer el halo. De cerca sí se ve.

### Viñeta
- Es un rectángulo 2D encima del mundo y **debajo de los botones**: no tapa ni oscurece el HUD y no recibe toques.
- MEDIA oscurece las esquinas a un 72 % y **el centro no cambia**.

### Coste en el teléfono
- No hay SSAO, ni reflejos en pantalla (SSR), ni pasadas 3D extra.
- El tonemapping, el color y la LUT se hacen en la misma pasada que ya existía.
- El bloom sí es una pasada más. Por eso REALISTA lo trae en **BAJO** y, en el teléfono, empieza apagado.

---

## 2. Materiales (PBR)

Revisé los materiales mientras el juego corría:

| Material | Antes | Ahora |
|---|---|---|
| Pintura blanca de la cabina | rugosidad 1,0 (mate como tiza) | rugosidad 0,32, sin metal: brillo de pintura |
| Cromo | metálico 0, rugosidad 0,83 (plástico gris) | metálico 1, rugosidad 0,16: cromo |
| Cristal de los faros | rugosidad 0,81 (esmerilado) | 0,06: transparente |
| Ventanas | rugosidad 0,82 | 0,05 |
| Luces del camión | color normal (máximo 1,0) | 3 veces más intensas, para que el bloom las encuentre |

- Se cambian **mientras el juego corre**, desde un archivo nuevo (`scripts/truck_pbr.gd`). **Los archivos del modelo del camión no se tocaron.**
- **El resto ya estaba bien** y no lo cambié:
  - asfalto: rugosidad 0,92 y 0,62, con su mapa de relieve;
  - terreno, aparcamientos y hormigón (0,88);
  - metal (0,75 y 0,38);
  - cristales (0,3 y 0,08);
  - agua.
- **No inventé mapas de relieve:** solo se usan los que ya traían las texturas.
- **Reflejos:** los materiales ya reflejan el cielo, y eso funciona en Mobile. No añadí sondas de reflexión ni SSR.
- **Luz y sombras precalculadas:** no se pueden hacer en este juego porque el mundo se genera por código al cargar, no está guardado como escena fija.
- **Nota:** de noche, la parte trasera de la cabina se ve más oscura que antes. La pintura brillante ahora refleja el cielo oscuro en lugar de verse gris mate.

---

## 3. Árboles por delante del camión (lo más importante)

### Qué pasaba
Los árboles detallados se cargaban **en un círculo alrededor del camión**: igual delante que detrás. Por eso los de delante aparecían cerca.

### Qué hace ahora
1. El juego toma la **posición, la velocidad y la dirección** del camión.
2. Busca la **carretera en la que está** y pone **6 puntos por la carretera**, cada 50 m, hasta 300 m por delante. **Siguen las curvas de verdad** (se calculan sobre la carretera real, no en línea recta). Si la carretera se acaba, siguen recto; fuera de carretera, van recto hacia delante.
3. Para cada árbol, la distancia que cuenta es la menor entre:
   - la distancia al camión;
   - la distancia a un punto de delante **más** un “coste” (0,6 × lo lejos que está ese punto por la carretera).

   Así, un árbol junto a la carretera a 250 m por delante “cuenta” como si estuviera mucho más cerca y se dibuja con más detalle. **Detrás del camión no cambia nada.**
4. Los puntos **se deslizan suavemente** cuando cambias de carretera o das la vuelta: como mucho 30 m por segundo. Así ningún árbol cambia de nivel de golpe.
5. Las partes del mundo (sectores) que están **delante se construyen primero**.

### Tres niveles de detalle (como pediste)
| Nivel | Qué es | Sombras |
|---|---|---|
| LOD0 | Modelo completo | Sí (cerca) |
| LOD1 | Modelo reducido | Reducidas o ninguna |
| LOD2 | Imagen plana (impostor) | No |

- Entre niveles hay un **fundido de puntos** (15 % de la distancia, entre 6 y 300 m): un árbol nunca cambia de golpe.
- **Margen para no cambiar constantemente (histéresis):** las listas de árboles solo se rehacen cuando el camión o un punto de delante se movió más de 15 m. Dentro del fundido, el árbol se mezcla poco a poco y no salta de un nivel a otro.
- Se dibujan con **MultiMesh** (pocos nodos), las listas se preparan **en un hilo aparte** (no en el principal), con los recursos en caché. No se crean cientos de nodos por cuadro.

### Distancias (alrededor del camión, distancia LARGA)
| Especie | LOD0 hasta | LOD1 hasta | Imágenes hasta |
|---|---|---|---|
| Pinos | 90 m | 200 m | 2400 m |
| Olmos | 40 m | 110 m | 2400 m |

**Por delante, por la carretera**, los árboles en 3D (LOD0 + LOD1) llegan hasta **1 / 0,6 ≈ 1,7 veces más lejos**, con un tope de unos 300 m:
- pinos: árboles 3D hasta unos 280 m;
- olmos: hasta unos 180 m.

### Ajuste DISTANCIA DE ÁRBOLES
| Valor | LOD0 | LOD1 | Imágenes |
|---|---|---|---|
| CORTA | × 1,0 | × 0,8 | × 0,4 |
| MEDIA | × 1,0 | × 1,0 | × 0,65 |
| LARGA | × 1,0 | × 1,0 | × 1,0 |
| **MUY LARGA (nueva)** | **× 1,3** | **× 1,5** | **× 1,15** (hasta 2,76 km) |

### Pruebas de los árboles (mismos sitios, con y sin la mejora)
Árboles 3D medidos a lo largo de la carretera de delante, a menos de 60 m de ella:

| Sitio | Sin mejora (izq. / der.) | Con mejora (izq. / der.) | Último árbol junto a la carretera |
|---|---|---|---|
| salida | 0 / 0 m | **191** / 0 m | 191 / 215 m |
| pinar (bosque de pinos) | 0 / 0 m | **277 / 276 m** | 297 / 298 m |
| frondoso | 112 / 190 m | **205** / 190 m | 277 / 270 m |

- **Detrás del camión:** exactamente igual con y sin mejora en los tres sitios.
- **Ningún árbol que deba verse falta** en su lista (0 de 0).
- Los puntos de delante están **sobre la carretera** (0,0 m del centro).
- **Conduciendo 1,2 km a 90 km/h y después dando la vuelta (U):** cada punto se mueve como mucho **0,5 m por cuadro** más que el camión. Es una docena de veces menos que el fundido más corto (6 m), así que **no hay apariciones de golpe**.
- Al dar la vuelta, los puntos tardan unos segundos en girar hacia el nuevo frente. No saltan.
- Todas las pruebas de vegetación anteriores siguen pasando: niveles sin huecos ni dobles, nada sobre la carretera ni bajo puentes, cruces despejados, listas hechas en el hilo aparte.

---

## 4. Rendimiento y memoria (medidos, en este servidor)

**Recuerda:** este servidor no tiene tarjeta gráfica. Un cuadro tarda unos 300 ms aquí, frente a unos 33 ms en un teléfono a 30 FPS. Por eso los milisegundos **solo sirven para comparar**, y los efectos de pantalla completa (como el bloom) cuestan aquí proporcionalmente más que en una GPU de verdad. **No son FPS del teléfono.**

### A. Mismos sitios y misma cámara, antes y después
Condiciones de teléfono de antes: resolución 70 %, sombras 60 m, sin MSAA. "Después" con el estilo REALISTA (con bloom bajo).

| Sitio | Cuadro antes | Cuadro después | Triángulos antes → después | Llamadas de dibujo |
|---|---|---|---|---|
| salida (campo abierto) | 281 ms | 336 ms | 516 k → 529 k (+2 %) | 232 → 232 |
| pinar (bosque denso) | 280 ms | 374 ms | 723 k → 779 k (+8 %) | 181 → 181 |
| frondoso (bosque) | 337 ms | 410 ms | 619 k → 627 k (+1 %) | 182 → 182 |
| vista de montes | 380 ms | 468 ms | 1119 k → 1138 k (+2 %) | 241 → 241 |
| conduciendo 300 m (mediana) | 322 ms | 397 ms | | |

Con el perfil **EQUILIBRADO** (el de los teléfonos) también comparé antes y después: salida 330 → 317 ms, pinar 313 → 335 ms, frondoso 353 → 364 ms, montes 412 → 371 ms. Es decir, **sin cambio claro**: entre dos ejecuciones aquí hay ±10 % de ruido.

### B. Cuánto cuesta cada cosa (misma ejecución, perfil EQUILIBRADO)
| Sitio | ORIGINAL | REALISTA | REALISTA sin bloom | REALISTA sin LUT ni color | CINE | ORIGINAL sin árboles de delante |
|---|---|---|---|---|---|---|
| salida | 308 | 346 | 308 | 328 | 320 | 297 |
| pinar | 306 | 334 | 298 | 338 | 329 | 277 |
| frondoso | 342 | 390 | 345 | 353 | 366 | 334 |

Conclusiones:
- **El bloom es lo más caro: unos +12 %** (una pasada de pantalla completa). Por eso **en el teléfono empieza APAGADO**. Se enciende en FILTROS DE IMAGEN → BLOOM.
- La LUT, la corrección de color y la viñeta cuestan muy poco (dentro del ruido).
- Los **árboles de delante cuestan entre +3 % y +10 %**: el máximo en el bosque denso (pinar), donde se dibujan más árboles 3D. Las llamadas de dibujo **no suben**.

### C. Memoria
| | Antes | Después |
|---|---|---|
| Memoria de texturas | 84,8 MB | 91,1 MB (+6,3 MB: LUT y halo del bloom) |
| Memoria de vídeo total | 270–280 MB | 277–288 MB (+8 MB) |
| Memoria del programa en los 4 sitios | 544–590 MB | 544–588 MB (igual) |
| Conduciendo 300 m | 470,7 → 472,1 MB | 470,7 → 472,1 MB (igual) |
| Conduciendo 1,6 km con los puntos de delante (prueba nueva) | — | 560 → 653 MB como máximo |

En la última prueba, la subida viene de los **sectores del mundo nuevos** que se cargan al avanzar 1,6 km, no de los árboles de delante. La memoria del programa en un mismo sitio es igual antes y después.

### D. Teléfono
- **No lo probé en tu Infinix GT30 Pro.** No puedo decir si va a 30 FPS estables.
- El APK de Android se compila en GitHub (enlace en el mensaje).
- Si notas tirones en el bosque, prueba en este orden:
  1. BLOOM: NO (ya viene así en el teléfono);
  2. DISTANCIA DE ÁRBOLES: MEDIA o CORTA;
  3. ESTILO: ORIGINAL.

---

## 5. Guardado de opciones
- Todo se guarda en `user://settings.cfg`, sección `[graphics]`: tonemapping, color, LUT, bloom, viñeta y distancia MUY LARGA.
- **Probado:** una partida elige valores y la siguiente los recupera y los aplica (entorno, viñeta y distancias). Las demás opciones del archivo (idioma, etc.) se conservan.

## 6. Pruebas realizadas
| Prueba | Resultado |
|---|---|
| Prueba de conducción completa | **199 de 199 OK** (incluye la nueva de materiales del camión) |
| Prueba de vista y botones | **87 de 87 OK** (incluye el nuevo menú FILTROS DE IMAGEN) |
| Prueba del mundo completa | **73 de 73 OK** |
| Árboles por delante (3 sitios, con y sin mejora) | OK |
| Árboles por delante conduciendo + vuelta en U | OK (0,5 m por cuadro como máximo) |
| Vegetación y niveles (LOD, fundido, puentes, cruces) | OK |
| Imagen: tonemapping, LUT, bloom, viñeta, estilos | 5 de 5 OK |
| Opciones de gráficos (todas) | 5 de 5 OK |
| Guardar y recuperar al reiniciar | OK |
| Coste de cada efecto | medido (sección 4) |
| APK de Android | compilado en GitHub (ver enlace); **no probado en tu teléfono** |

Lo que comprueba cada prueba de imagen:
- **ACES y AgX:** solo uno activo a la vez; REALISTA con el mismo brillo que ORIGINAL (0,405 frente a 0,403).
- **LUT:** la tabla “sin cambios” no cambia la imagen; la de cine cambia los colores como debe.
- **Bloom:** halo alrededor de los faros de noche; de día no deja la imagen borrosa.
- **Viñeta:** esquinas al 72 %, el centro igual y por debajo de los botones.
- **Estilos:** cada uno pone sus valores, y cambiar un filtro suelto no toca los demás.

## 7. Archivos

**Nuevos:**
- `scripts/world/post_process.gd`: tonemapping, color, LUT generada en código, bloom y viñeta.
- `materials/world/vignette.gdshader`: la viñeta.
- `scripts/truck_pbr.gd`: valores de pintura, cromo y cristal, y luces más intensas.

**Cambiados:**
- `scripts/graphics_settings.gd`: nuevas opciones, estilos y MUY LARGA.
- `scripts/world/world_drive.gd`: aplica la imagen y pasa la dirección del camión.
- `scripts/driving/driving_main.gd`: menú FILTROS DE IMAGEN y llamadas a TruckPbr.
- `scripts/driving/i18n.gd`: textos en español.
- `scripts/world/master_sector/master_vegetation.gd`: los puntos de delante y su suavizado.
- `scripts/world/master_sector/veg_sector.gd`: la distancia “hacia delante” al elegir árboles.
- `scripts/world/master_sector/veg_library.gd`: pasa los puntos de delante a los sombreadores.
- `scripts/world/master_sector/master_sector_region.gd`: construye primero los sectores de delante.
- `materials/world/veg_dither.gdshaderinc`, `foliage.gdshaderinc`, `veg_impostor.gdshader`: el fundido usa la misma distancia hacia delante.
- `scripts/world/swiss_world_test.gd` y `scripts/driving/drive_test.gd`: pruebas nuevas.

## 8. Capturas (`capturas_2026-12-08l/`)
Cada `comparar_*.jpg` tiene 4 imágenes del **mismo sitio y la misma cámara**:
- arriba a la izquierda: **antes** (sin los cambios de hoy);
- arriba a la derecha: ORIGINAL;
- abajo a la izquierda: REALISTA;
- abajo a la derecha: CINEMATOGRÁFICO.

Sitios: salida (11 h, 17:42 atardecer, 22 h noche con faros), pinar, frondoso y vista de montes.

Además:
- `menu_filtros_imagen.jpg`: el menú nuevo, con CINEMATOGRÁFICO activo;
- `pp_noche_sin_bloom.jpg` y `pp_noche_bloom_alto.jpg`: bloom en los faros;
- `pp_vineta_media.jpg`: viñeta;
- `pp_lut_cinematic.jpg`: LUT de cine.

**Ojo:** en las capturas “después”, incluso ORIGINAL ya tiene la pintura brillante del camión y los árboles de delante. ORIGINAL solo devuelve la **imagen** (colores) de antes.

## 9. Problemas que quedan
1. **No probado en tu teléfono.** No sé los FPS reales en el Infinix. Lo más caro de lo nuevo es el bloom: en el teléfono empieza apagado.
2. **Bloom con luces pequeñas:** en Mobile, una luz de 2–3 píxeles (faros lejanos) no hace halo. Es un límite del renderizador.
3. **Olmos por delante:** los olmos tienen niveles más cortos. Por eso por delante se ven en 3D hasta unos 180 m y no 280 m como los pinos. Más lejos se ven como imagen (LOD2), no desaparecen.
4. **Vuelta en U:** los puntos de delante tardan unos segundos en girar hacia el nuevo frente. Es a propósito, para que nada aparezca de golpe.
5. **De noche, la trasera de la cabina se ve más oscura,** porque la pintura brillante refleja el cielo oscuro.
6. **No hay luz ni sombras precalculadas,** porque el mundo se crea por código al cargar.
7. **En el servidor el bosque cuesta más:** los árboles de delante suben el tiempo de cuadro un 3–10 % en el pinar. Si en el teléfono va justo, baja DISTANCIA DE ÁRBOLES.
