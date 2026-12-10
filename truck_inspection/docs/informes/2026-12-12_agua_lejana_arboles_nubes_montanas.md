# Ronda 14 — Agua lejana, árboles optimizados, sombras de nubes y sombreado de montañas

Fecha: 12-12-2026. Capturas en `capturas_2026-12-12/`. Todas son de PC (Linux, sin GPU, en una ventana virtual), **no del móvil**.

> **Importante:** nada de esto se ha probado en el Infinix GT30 Pro. No puedo decir que el rendimiento en el móvil esté verificado ni que los FPS hayan mejorado. Hay que probar el APK en el teléfono.

## Resumen corto

| Punto pedido | Qué hice | Resultado en PC |
|---|---|---|
| 1. Agua lejana | Misma agua, mismo modelo, misma forma de ríos y lagos. Corregí el material y el sombreado | Ya no se ve blanca ni cian plana a lo lejos: azul verdoso, con textura y oleaje suave a todas las distancias |
| 2. Árboles | Modelos completos solo para los árboles junto a la carretera (hasta 26 m). Los del bosque de detrás pasan antes a la copia ligera y a la imagen | −25 % a −28 % de triángulos en bosque. Filas de la carretera intactas. Mismo color en todos los niveles |
| 3. Sombras de nubes | Sombras suaves que se mueven con el viento sobre prados, bosques, colinas, carreteras y agua | Se ven desde la cámara de conducción. Sin rectángulos ni patrones repetidos |
| 4. Sombreado de montañas | Sombras proyectadas por las montañas, según la posición real del sol, y luz/sombra según la orientación de cada ladera | Por la mañana se ilumina una ladera y por la tarde la contraria |

## 1. Agua lejana

**Problema:** a lo lejos el agua se veía blanca o cian clara. El agua lisa refleja cada vez más cielo cuando se mira de lado, y de lejos siempre se mira de lado. Además, la textura del agua se repetía y, como la foto original pasa de oscuro (arriba) a claro (abajo), se veían rayas regulares.

**Qué cambié (sin tocar el modelo de agua ni dónde está el agua):**
- Nuevo `materials/world/water_look.gdshaderinc`: el mismo aspecto del agua para los ríos y lagos cercanos y para los lagos del horizonte, así el paso de cerca a lejos no se nota.
- **La textura del agua es la tuya** (`woter.jpg`, la misma del modelo de olas bajo los puentes). Para ríos y lagos uso una copia hecha con `tools/flatten_water_texture.py`, que se guarda como `woter_tile.png`. Esa copia:
  - quita el degradado oscuro/claro;
  - tiene bordes que encajan, así que no hay rayas;
  - tiene mipmaps, así que de lejos no parpadea.

  El modelo de olas bajo los puentes sigue con la textura original.
- Dos capas de textura que se mueven despacio, más manchas grandes (como el viento sobre el agua) que se ven de lejos. Al alejarse, el agua se vuelve un poco más azul verdosa.
- La rugosidad sube con la distancia: de lejos refleja menos el cielo claro y no se sobreexpone. Las ondas del mapa de normales se suavizan lejos para que no brillen en rayas.

Capturas:
- `01_agua_cerca.jpg`: agua cerca del camión, el modelo de olas bajo el puente, sin cambios.
- `02_agua_media_antes_despues.jpg`: arriba antes (lago gris claro con rayas), abajo ahora (azul con textura).
- `03_agua_lejana_antes_despues.jpg`: arriba antes, abajo ahora.
- `04_agua_horizonte_camara_conduccion.jpg`: el lago hacia el horizonte desde la cámara normal.

## 2. Árboles: detalle junto a la carretera, ligeros detrás

- Junto a la carretera (hasta 26 m): árbol completo, con los mismos cambios de nivel de antes (pinos: modelo 90 m, copia ligera 200 m; olmos: 40/110 m).
- Bosque de detrás: el mismo árbol (misma especie, tamaño e imagen lejana), pero:
  - **pinos**: copia ligera desde 30 m e imagen desde 120 m;
  - **olmos**: copia ligera desde 20 m e imagen desde 70 m.
- La distancia máxima de los árboles (2,4 km en el sector y el horizonte hasta ~5 km) no cambia. Tampoco cambia cuántos árboles hay ni dónde están.
- Todo sigue con MultiMesh, materiales compartidos e imágenes en atlas (impostores).
- Las filas de 8 árboles a cada lado de la carretera siguen iguales: la prueba de filas encuentra cada árbol en su sitio y en su nivel hasta 4,6 km.
- El color es igual en todos los niveles (modelo, copia ligera, imagen lejana, imagen del horizonte): diferencia máxima del 5 %, sin siluetas negras.

**Arreglo extra:** al tener más especies, el recorte de los anillos de árboles tras un teletransporte subió a 30 ms. Lo optimicé y ahora tarda **10,3 ms**, menos que antes de esta ronda (12–20 ms).

Capturas:
- `05_arboles_junto_carretera.jpg`: árboles detallados a ambos lados.
- `06_bosques_lejanos_y_sombras_nubes.jpg`: bosques lejanos verdes, con sombras de nubes en los prados.

## 3. Sombras de nubes

- Ahora son manchas de 300 a 900 m con bordes suaves. Salen de dos capas de ruido giradas entre sí, así que no se ven repetidas ni cuadradas.
- Se mueven con el viento (9 y 5 m/s, la misma dirección que el viento de los árboles).
- Se ven sobre el terreno, los prados, los bosques (cerca y lejos), las carreteras y el agua.
- Están integradas con el sistema de nubes y con el día/noche existentes: la cantidad de nubes ya existente decide lo oscuras que son, y de noche siguen a la luna.
- **Nota:** el juego no tiene un sistema de lluvia o tiempo meteorológico activo, así que no hay nada más con lo que integrarlas.
- El camión y lo cercano también se oscurecen cuando están bajo una nube: la luz del sol baja según la luz que llega a la cámara. Una nube quita el 65 % del sol, así que el camión mantiene una sombra suave.
- La sombra la calcula el propio shader con una textura pequeña (ruido), sin geometría extra. En el procesador solo se calcula un punto por fotograma.

Captura: `07_sombras_nubes_0s_y_60s.jpg`. Es la misma vista con las nubes 60 s más adelante (unos 620 m de viento); las zonas de sombra se han desplazado. En la prueba adelanté el reloj de las nubes para no esperar 60 s de render lento.

## 4. Sombreado de montañas

**Problema:** el terreno lejano sí recibía luz, pero no tenía sombras proyectadas (las sombras de Godot solo llegan a unos cientos de metros). Además, la luz del cielo era igual en todas las laderas, así que todas se veían planas.

**Qué cambié (sin cambiar el sistema de terreno):**
- Nuevo `scripts/world/master_sector/terrain_light.gd` (TerrainLight).
  - Toma la altura de todo el mapa cada 64 m, en un hilo aparte, al empezar.
  - Calcula un mapa de sombras de las montañas para la dirección actual del sol, en un hilo aparte (130–350 ms en PC).
  - Lo rehace cada 0,8° que se mueve el sol y pasa de un mapa al otro poco a poco (2,5 s), para que no se vean saltos.
  - Calcula una vez la luz de cielo más baja en el fondo de los valles.
- `terrain_shade()`: cada ladera se ilumina según su orientación al sol. Las laderas de cara al sol quedan un poco más claras, las de espaldas más oscuras y el terreno llano al sol queda igual que antes. **No oscurece todas las montañas por igual.**
- El terreno cercano y el del horizonte usan el mismo material, así que las sombras siguen hasta el horizonte.

Captura: `08_laderas_manana_y_tarde.jpg`. Es el mismo valle a las 8:30 (arriba: ladera derecha al sol, izquierda en sombra) y a las 16:30 (abajo: se invierte).

**Límite honesto:** con el sol bajo y detrás de la cámara (o de frente), casi todas las caras visibles reciben la misma luz. En esas vistas el cambio es pequeño, y eso es lo correcto físicamente. Donde mejor se nota es con el sol de lado.

## Pruebas (todas ejecutadas en esta sesión)

| Prueba | Resultado |
|---|---|
| Mundo (`--worldtest`), incluida la nueva "prioridad de árboles" | **PASS 83/83** |
| Conducción (`--drivetest`) | **PASS 199/199** |
| Vista (`--viewtest`) | **PASS 89/89** |
| Filas de árboles desde la cámara (`row_trees_check`) | **PASS 4/4** |
| Color de árboles por nivel (`lod_colour_check`) | **PASS 1/1** |

Prueba nueva, "prioridad de árboles":
- 2065 árboles junto a la carretera tienen el modelo completo;
- 20 118 árboles del bosque de detrás usan la variante ligera (91 %);
- 0 árboles mal colocados.

## Rendimiento (aparte; medido en PC sin GPU, **no es el móvil**)

Bosque medido en el mismo punto antes y después (cámara de conducción, sombras del móvil):

| | Pinar antes | Pinar ahora | Frondoso antes | Frondoso ahora |
|---|---|---|---|---|
| Triángulos cámara | 1,66 M | **1,24 M (−25 %)** | 2,42 M | **1,73 M (−28 %)** |
| Llamadas de dibujo cámara | 294 | 310 (+5 %) | 238 | 253 (+6 %) |
| Triángulos sombra | 0,35 M | 0,35 M | 0,81 M | 0,81 M |
| Llamadas de dibujo sombra | 54 | 68 | 56 | 70 |
| CPU de render | 3,2 ms | 3,7 ms | 2,9 ms | 3,1 ms |

- Hay algunas llamadas de dibujo más porque las variantes del bosque son mallas aparte.
- Una primera versión subía la CPU de render a ~7,6 ms porque actualizaba varios parámetros en todos los materiales en cada fotograma. Lo cambié a parámetros globales de shader, que se registran desde el código al arrancar (`TerrainLight.register_globals`, sin tocar `project.godot`). Con eso volvió a ~3 ms.
- Coste nuevo de las sombras de montaña:
  - alturas al empezar: entre 3 y 73 s en PC según lo ocupado que esté el procesador cargando sectores, en un hilo aparte, sin parar el juego. Hasta que terminan no hay sombras de montaña, pero sí sombras de nubes. En el móvil puede tardar más;
  - cada mapa de sombras: 130–350 ms, también en un hilo aparte;
  - en el hilo principal solo se lee un punto del mapa por fotograma.
- El "gpu_ms" de estas pruebas no sirve (render por software), así que no lo uso para sacar conclusiones.
- **Rendimiento en el móvil: no verificado.** Hay que probar el APK en el Infinix GT30 Pro.

## Qué no se ha tocado

Camión e interior, física, tamaño y trazado del mapa, carreteras, ciudades, puentes, modelo de agua y dónde está el agua, posición de los árboles de la carretera, cámara, HUD, minimapa, controles, nubes y ciclo de día y noche existentes, y distancias de visibilidad de la vegetación.

## Archivos

- **Nuevos:**
  - `materials/world/water_look.gdshaderinc`
  - `scripts/world/master_sector/terrain_light.gd`
  - `tools/flatten_water_texture.py`
  - `assets/water/ocean_wave/woter_tile.png`
- **Cambiados:**
  - `materials/world/{water.gdshader, cloud_shadow.gdshaderinc, alpine_terrain.gdshaderinc}`
  - `scripts/world/{time_of_day.gd, world_materials.gd}`
  - `scripts/world/master_sector/{master_horizon.gd, master_vegetation.gd, veg_library.gd}`
  - `scripts/world/swiss_world_test.gd`
- `project.godot` no se toca. La comprobación de CI lo impide; el primer intento de CI falló por eso y lo corregí.
