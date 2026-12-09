# Paisaje lejano: árboles a 5 km, prados a 8 km, montañas a 10 km, sombras a 2 km (10 dic 2026)

Prioridad de esta ronda: **ver lo más lejos posible**. No se bajó ningún ajuste gráfico, ninguna densidad ni ninguna textura. Tampoco se acortó ninguna distancia. El camión, la física, los controles, la cámara de conducción, el HUD, el minimapa y la forma del mapa **no se tocaron**.

## Distancias nuevas (perfil BALANCED, distancia de árboles LARGA)

| Qué | Antes | Ahora |
|---|---|---|
| La cámara ve hasta | 4 km | **10,5 km** |
| Suelo y montañas | ~4 km (lo que cargaban los sectores) | **10 km**, en todas las direcciones |
| Árboles (imágenes lejanas) | 2,55 km | **5,15 km** |
| Prados con su textura de hierba y bosques como copas | ~4 km | **8 km** |
| Sombras de los árboles en el suelo | 35 m (sombra real) | 35 m sombra real **+ sombra simulada de 35 m a 2 km** |

Los árboles de cerca, la hierba, la densidad de árboles, las sombras reales, las texturas y los ajustes del menú siguen **igual**.

La distancia de árboles del menú se respeta: con LARGA los árboles llegan a 5 km. Con MUY LARGA llegan un 15 % más lejos; con MEDIA o CORTA, menos.

## Cómo se hizo (LOD e impostores)

### 1. Suelo y montañas hasta 10 km (`master_horizon.gd`, nuevo)
- Por cada sector de 2 km que está a menos de 10 km, se hace **una sola malla** de suelo con puntos cada 80 m, sacada del mismo modelo de terreno que usan los sectores. Es 1 draw call por sector.
- Se calcula en hilos aparte (2 a la vez) y se crea como mucho una malla por fotograma, así no se para el juego.
- Usa el mismo material alpino del suelo (`horizon_terrain.gdshader`, que comparte el código con `alpine_terrain.gdshader`): prados, roca, nieve, lagos y bosques con sus colores.
- **Encima de un sector ya cargado**, el horizonte solo se dibuja desde 3,9 km. Ahí acaba el suelo detallado del sector, y queda 4 m por debajo para no taparlo. Así no hay huecos ni costuras.
- **Al final (10 km)** el suelo se deshace poco a poco en el cielo (tramado), sin una banda de niebla de otro color y sin bordes en escalera.
- La cámara ve hasta 10,5 km. La niebla es un poco más suave (0,0001 en vez de 0,00012) para que las montañas lejanas se vean.

### 2. Árboles hasta 5 km
- Las imágenes lejanas de los sectores siguen igual hasta 2,4 km.
- De 2,4 a 5 km hay **imágenes lejanas del horizonte**: un MultiMesh por sector de 2 km, con las mismas reglas de plantación que los sectores (pinar, frondoso, ribera, prados, límite del bosque en altura, nada sobre carreteras ni agua). Un bosque lejano es tan denso como el de cerca.
- Entre 2,4 km y 2,5 km pasan de una a otra con fundido (sin saltos).
- A partir de 3,4 km, de cada dos árboles queda uno, pero el doble de grande. Así no parpadean los árboles de menos de un píxel y el bosque se ve igual de lleno.

### 3. Prados y bosques hasta 8 km
- Más allá de los árboles, el suelo del horizonte pinta los **bosques como copas oscuras** con manchas (pino arriba, frondoso abajo) y los **prados con las vetas de la hierba**, hasta 8 km.
- Los lagos lejanos se ven como agua lisa que refleja el cielo.

### 4. Sombras simuladas hasta 2 km (`tree_shadow.gdshader`, nuevo)
- Cada árbol lejano tiene una mancha de sombra en el suelo, alargada hacia donde da el sol y oscureciendo el suelo debajo.
- Sigue al sol a lo largo del día, desaparece de noche y con el sol bajo, y se funde con la niebla.
- Empieza donde acaba la sombra real (35 m) y llega a 2 km.
- Reutiliza las mismas filas de las imágenes lejanas, así que no añade otra plantación.

## Pruebas (todas pasadas)

| Prueba | Resultado |
|---|---|
| Mundo completo (`--worldtest`) | **PASS, 73 de 73** |
| Distancias nuevas (`--mtonly=test_horizon`, nueva y ya incluida en la suite normal) | **PASS, 7 de 7** |
| Conducción (`--drivetest`) | **PASS, 199 de 199** |
| Vistas del camión (`--viewtest`) | 1.ª vez 86 de 88; repetida con tiempo fijo (`--fixed-fps 30`): **PASS, 88 de 88** |

Las 2 fallas de la primera vez (botón de giro ◀ ▶ a los 0,15 s, y freno en cuesta) son de tiempo de esta máquina. Con fotogramas lentos (dibujo por software), la física da varios pasos de golpe. Esa escena (`driving.tscn`) no carga el mundo ni el horizonte, y los controles no se tocaron. Ya habían fallado igual en rondas anteriores. Con tiempo fijo pasan las dos.

La prueba nueva `test_horizon` comprueba:
- la cámara ve 10 km;
- hay suelo en **todos** los sectores a menos de 10 km (95 de 95);
- sobre los sectores cargados, el horizonte empieza justo donde acaba su suelo;
- hay árboles hasta 5 km (el más lejano a 5150 m);
- hay árboles en los anillos de 2,6 a 5,5 km delante;
- los prados y los bosques llegan a 8 km;
- las sombras simuladas llegan a 2 km.

## Medidas (BALANCED, mismas 4 posiciones, antes y después en esta misma máquina)

Imágenes lejanas de árboles **delante** de la cámara, de 2,6 km en adelante:

| Lugar | Árbol más lejano | Árboles delante a más de 2,6 km | Total árboles lejanos | Sectores con suelo de horizonte | Sombras simuladas |
|---|---|---|---|---|---|
| salida | 2550 → **5150 m** | 0 → **64644** | 45900 → 196976 | 0 → 91 | 0 → 21865 |
| pinar | 2550 → **5150 m** | 0 → **83106** | 59159 → 230958 | 0 → 103 | 0 → 36621 |
| frondoso | 2550 → **5150 m** | 0 → **56403** | 70468 → 221379 | 0 → 107 | 0 → 48157 |
| vista_montes | 2550 → **5150 m** | 0 → **59803** | 82854 → 220968 | 0 → 109 | 0 → 58594 |

Coste de dibujo (vista panorámica desde 250 m de alto, que es la que más paisaje ve):

| Lugar | Triángulos | Draw calls | Memoria (estática / vídeo) |
|---|---|---|---|
| salida | 251532 → 614018 | 180 → 233 | 522 → 701 MB / 281 → 327 MB |
| pinar | 290694 → 706968 | 131 → 183 | 547 → 758 MB / 274 → 327 MB |
| frondoso | 163736 → 572470 | 113 → 162 | 557 → 802 MB / 284 → 341 MB |
| vista_montes | 1057388 → 1513238 | 206 → 264 | 518 → 732 MB / 269 → 322 MB |

(La memoria se midió antes de un último arreglo: ya no se guarda en memoria una segunda copia de los árboles del horizonte, porque viven en el MultiMesh. El aumento real ahora es algo menor.)

Coste por fotograma con la cámara normal del juego (`frame_profile`, BALANCED, antes y después medidos uno detrás de otro en esta máquina):

| Lugar | Fotograma (ms) | Triángulos | Draw calls |
|---|---|---|---|
| salida | 401,7 → 411,9 (+2,5 %) | 476746 → 817757 | 228 → 270 |
| pinar | 429,0 → 438,6 (+2,2 %) | 650798 → 1073465 | 151 → 191 |
| frondoso | 456,0 → 435,7 (−4,4 %, ruido de la máquina) | 556939 → 961774 | 182 → 228 |
| vista_montes | 457,7 → 509,9 (+11,4 %) | 1079512 → 1515758 | 241 → 293 |

El tiempo de la CPU para preparar el dibujo casi no cambia (2,7–3,1 ms antes y después).

**Trabajo del horizonte al conducir:** en la prueba se avanza 3 km a 25 m por fotograma, mucho más rápido que el camión. El trabajo del horizonte en el hilo principal fue de 0,56 ms de mediana, 0,76 ms en el 95 % de los fotogramas y 1,09 ms como máximo. El cálculo pesado (suelo y árboles de cada sector) va en hilos aparte: hasta 12 ms por suelo y 188 ms por los árboles de un sector, sin parar el juego. Crear una malla en el hilo principal tarda como mucho 0,3 ms (suelo) y 2 ms (árboles).

**Sobre los FPS:** estas medidas son de esta máquina, que dibuja **por software, sin tarjeta gráfica**. Los milisegundos de aquí no son los del móvil. **No lo he probado en el Infinix GT30 Pro**, así que no puedo decir cuántos FPS da allí. Las mejoras de FPS anteriores siguen todas (sombras bajas fijas, densidad media fija, LOD de los árboles, cortes por cuadrantes, etc.). Lo nuevo **añade** dibujo lejano: unos 50–60 draw calls más, más triángulos (casi todos de los árboles lejanos, que son cuadrados de 2 triángulos) y unos 200 MB más de memoria. En un móvil de 12 GB la memoria no es problema. Si en el móvil baja de 30 FPS, el primer ajuste es bajar la opción DISTANCIA DE ÁRBOLES (que ya existe): acorta los árboles lejanos sin tocar lo de cerca.

## Capturas (`capturas_2026-12-10b/`)
Cada imagen tiene **ANTES** arriba y **DESPUÉS** abajo:
- `*_panorama.jpg`: vista desde 250 m de alto hacia 6 km adelante (montañas, bosques y prados lejanos).
- `*_alto.jpg`: vista desde 45 m de alto.
- `*_chase.jpg`: cámara normal detrás del camión.
- `*_sombras.jpg`: a las 16:00, sombras simuladas bajo los árboles.

Lugares: `salida`, `pinar`, `frondoso`, `vista_montes`.

## Problemas que quedan
- **Acantilados con rayas verticales:** las paredes casi verticales de roca se ven con rayas (la textura se estira en vertical). Ya pasaba antes en los sectores (se ve en `frondoso_panorama.jpg`, arriba). Ahora, al verse más lejos, se ven más.
- **Carga del horizonte:** al empezar o al teletransportarse, el horizonte tarda unos segundos en llenarse (2,7 a 5,9 s en esta máquina). Se va llenando del más cercano al más lejano, en segundo plano.
- **Árboles flotando muy lejos:** más allá de 4 km un árbol puede quedar hasta 4 m por encima del suelo del horizonte. A esa distancia es menos de un píxel.
- **Sin probar en el móvil:** hay que comprobar los FPS en el Infinix GT30 Pro.

## Archivos
- Nuevos:
  - `scripts/world/master_sector/master_horizon.gd`
  - `materials/world/alpine_terrain.gdshaderinc`
  - `materials/world/horizon_terrain.gdshader`
  - `materials/world/tree_shadow.gdshader`
- Cambiados:
  - `materials/world/alpine_terrain.gdshader` (ahora usa el include)
  - `materials/world/veg_impostor.gdshader` (unión de árboles lejanos)
  - `scripts/world/master_sector/veg_library.gd` (material del horizonte, sombras simuladas, sol)
  - `scripts/world/master_sector/master_vegetation.gd` (sombras simuladas por trozo)
  - `scripts/world/master_sector/master_sector_region.gd` (crea y actualiza el horizonte)
  - `scripts/world/world_drive.gd` (cámara a 10,5 km)
  - `scripts/world/master_sector/master_sector_definition.gd` (niebla)
  - `scripts/world/time_of_day.gd` (dirección del sol para las sombras)
  - `scripts/world/swiss_world_test.gd` (pruebas `test_horizon` y `horizon_shots`)
