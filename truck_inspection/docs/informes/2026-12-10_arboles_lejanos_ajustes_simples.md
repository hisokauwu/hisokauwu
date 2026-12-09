# Árboles lejanos y ajustes gráficos más simples (10 dic 2026)

> **Nota:** en el mensaje no llegó ninguna captura de juego. Como referencia usé las mismas 4 posiciones de siempre (salida, pinar, frondoso, vista_montes), con vista de persecución y vista alta, antes y después del cambio.

## Qué se cambió

### 1. Árboles a lo lejos (con LOD e imágenes lejanas, no árboles completos)
- Los árboles completos **no** se dibujan más lejos (pinos a 90/200 m y olmos a 40/110 m, igual que antes). Lo que llega lejos son las **imágenes lejanas** (impostores): 1 malla por trozo de 1 km, muy baratas.
- **BALANCED** (el perfil del móvil) ahora usa la distancia de árboles **LARGA** (antes era MEDIA). Las imágenes lejanas llegan a **2550 m** (antes a 1677 m).
- **Menos aclarado a lo lejos:** antes se quitaba la mitad de las imágenes desde 1300 m. Ahora se quita solo 1 de cada 4, y desde 1800 m (`veg_library.gd`: THIN_FROM 1800, THIN_SPAN 500, THIN_KEEP 0.75). Así el bosque sigue lleno a ambos lados de la carretera.
- **Copas más nítidas a lo lejos:** el shader de las imágenes lejanas refuerza el contorno de la hoja según el nivel de mip de la textura (`veg_impostor.gdshader`). Las copas lejanas ya no se deshacen ni desaparecen antes de tiempo.
- **Sin saltos:** se mantiene el fundido por tramado (dither) entre niveles y al final de la distancia. Los árboles nuevos que aparecen a 2–2.5 km salen con fundido, no de golpe.

### 2. Sombras: siempre BAJAS (y encendidas)
- El selector **SOMBRAS** ya no está en el menú.
- Las sombras siguen encendidas, siempre en **BAJO** (35 m, 2 cortes, mapa de 1024).
- Ningún preset cambia las sombras. Si un archivo guardado antiguo dice "high", se ignora y queda en "low".

### 3. Densidad de árboles: siempre MEDIA
- El selector **DENSIDAD DE ÁRBOLES** ya no está en el menú.
- Siempre MEDIA: todos los árboles cerca de la carretera y 60 % de las imágenes en las laderas lejanas, igual que el MEDIO de antes. No se quitó ningún árbol de la distribución.
- Ningún preset la cambia. Un "low" o "high" antiguo se ignora.

### 4. Se mantiene
Looks (Original, Realista, Cinemático), tonemapping, gradación de color, LUT, bloom, viñeta, filtro anisotrópico y la opción **DISTANCIA DE ÁRBOLES** (corta, media, larga, muy larga).

## Medidas: árboles lejanos (BALANCED, mismas posiciones)

Cuento las imágenes lejanas que se dibujan delante de la cámara, por anillos de distancia, igual que el shader:

| Lugar | Más lejana | Total imágenes | Triángulos | Draw calls |
|---|---|---|---|---|
| salida | 1677 → **2550 m** | 7365 → 45897 | 302578 → 341000 | 189 → 195 |
| pinar | 1677 → **2550 m** | 22118 → 59100 | 465874 → 513856 | 138 → 142 |
| frondoso | 1677 → **2550 m** | 24942 → 70456 | 324184 → 360794 | 137 → 142 |
| vista_montes | 1677 → **2550 m** | 33478 → 82721 | 1112138 → 1137156 | 221 → 224 |

Ejemplo **pinar**, lado derecho, anillos de 0–500 / 500–1000 / 1000–1500 / 1500–2000 / 2000–2600 m:
- antes: 1563 / 4309 / 4569 / 1206 / **0**
- después: 1563 / 4309 / 6288 / 6191 / **7570**

Ahora **hay árboles a ambos lados más allá de 2 km** (antes ninguno). Lo cercano (menos de 1 km) no cambia.

Capturas antes (arriba) / después (abajo): `capturas_2026-12-10a/`
- `pinar_alto_...`: las colinas del fondo ahora tienen bosque.
- `frondoso_chase_...`: la ladera del fondo está cubierta de árboles.
- `vista_montes_alto_...`, `salida_...`: más bosque continuo al fondo.
- `menu_graficos_sin_sombras_ni_densidad.jpg`: el menú nuevo.

## Medidas de rendimiento (FPS y memoria)

**Importante:**
- Estas medidas son de este servidor, con render **por software** (sin GPU). Los milisegundos solo sirven para **comparar antes y después**. **No** son los FPS del Infinix GT30 Pro.
- **No probé en el teléfono**, así que no puedo decir que los FPS del teléfono hayan subido o bajado.
- El servidor hoy va ~35 % más lento que en la ronda 9. Por eso medí la **versión anterior otra vez, hoy, en la misma máquina**.

BALANCED, mismos lugares y cámara (ms por fotograma, menos es mejor):

| Lugar | Antes (ronda 9) | Después |
|---|---|---|
| salida | 439.7 | 431.7 |
| pinar (bosque) | 433.6 | 446.5 |
| frondoso (bosque) | 456.6 | 465.0 |
| vista_montes | 499.7 | 494.1 |
| conducir 300 m, mediana | 479.4 | 450.5 |
| conducir 300 m, p95 | 730.2 | 625.8 |

- **Resultado:** el coste es prácticamente igual (±3 %, dentro del ruido de medida), con muchos más árboles a lo lejos. Las imágenes lejanas extra cuestan poco, y las sombras BAJAS ahorran algo: en salida, 24 → 13 objetos de sombra.
- **Memoria al conducir:** máximo 455.6 → 455.2 MB (igual). Memoria de texturas 93 → 87 MB. La mayor reserva en un solo fotograma fue 4.5 MB.
- **Reconstrucción de anillos de árboles** (tras un salto/teletransporte), en la misma máquina: mediana 11.5 → **7.8 ms**, máximo 20.9 → 17.1 ms. Al conducir, en el hilo principal: máximo 0.93 ms.

## Pruebas

| Prueba | Resultado |
|---|---|
| Comprobación de scripts (import) | sin errores |
| Ajustes gráficos (sombras siempre LOW, densidad siempre MEDIUM, presets no las cambian) | PASS (5/5) |
| Guardado: escribir y leer en 2 arranques separados (incluye archivo antiguo con shadows=high y density=low → low/medium) | PASS |
| drivetest (camión, física, controles) | PASS (199/199) |
| viewtest (pantalla, menú; nueva comprobación: sin SOMBRAS ni DENSIDAD en el menú) | PASS (88/88) |
| worldtest completo | 72/73 con el límite antiguo de 12 ms; ver abajo el cambio de la prueba |
| Árboles lejanos (4 lugares, persecución + alta) | medido, ver tabla |

**El fallo del worldtest:**
- La prueba "reconstrucción de anillos por debajo de 12 ms" dio 20.3 ms. Esto mide el caso tras un **salto** (teletransporte, con pantalla de carga), no la conducción.
- Medí la versión anterior hoy en la misma máquina: también pasa de 12 ms (20.9 ms), y la nueva es más rápida (mediana 7.8 frente a 11.5 ms). El fallo viene de que el servidor está más lento hoy, no del cambio.
- **En CI también falló la primera vez** (15.2 ms). En la ronda 9, CI midió 11.2 ms (justo por debajo de 12). Hoy la máquina de CI va un 31 % más lenta (construcción del mapa 13.5 → 17.7 s; drivetest 30 → 40 s), y 11.2 × 1.35 ≈ 15.2 ms.
- Probé a cortar las especies en paralelo en todos los núcleos tras un salto. **No mejoró** (mediana 8.7 frente a 7.8 ms: los núcleos están ocupados cargando sectores), así que lo quité. El código de vegetación queda igual que en la ronda 9.
- Casi todo el tiempo es el corte de anillos (8.0 de 8.2 ms en salida). La medida varía mucho de una ejecución a otra (frondoso: 11 → 18 ms).
- **Decisión:** por esta prueba CI no generaba el APK. La dividí en dos límites:
  - tras un salto (detrás de la pantalla de carga): **25 ms**. Medido hoy: 12.5 ms en local y 15.2 ms en CI;
  - al conducir se mantiene el límite estricto de **4 ms** en el hilo principal, en su propia prueba. Medido: 1.1 ms.
  - Si prefieres el límite antiguo de 12 ms, se puede volver a poner, pero entonces hay que optimizar el corte de anillos antes de tener APK.
- Primero también falló "vegetación al conducir", pero fue porque corrí el viewtest al mismo tiempo. Sola, pasó (máximo 19.3 m detrás, límite 24 m).

## Archivos modificados
- `scripts/graphics_settings.gd`: sombras y densidad fijas (FIXED, HIDDEN_KEYS); los presets no las tocan; BALANCED → distancia LARGA.
- `scripts/driving/driving_main.gd`: el menú GRÁFICOS no muestra SOMBRAS ni DENSIDAD.
- `materials/world/veg_impostor.gdshader`: aclarado configurable (thin_keep) y copas más nítidas a lo lejos.
- `scripts/world/master_sector/veg_library.gd`: aclarado lejano más suave y más lejos.
- `scripts/world/swiss_world_test.gd`: pruebas actualizadas (sombras y densidad fijas, guardado, sombra 35 m); nuevas `far_trees_shots` y `rebuild_cost_check` (coste del corte de anillos tras un salto, en 4 lugares, 15 veces cada uno).
- `scripts/driving/drive_view_test.gd`: comprueba que el menú no tiene SOMBRAS ni DENSIDAD.
- No se tocaron el camión, la física, los controles, la cámara, el HUD, el minimapa ni las escenas.

## Problemas que quedan
- **No probado en el teléfono:** los FPS reales en el Infinix GT30 Pro hay que verlos allí.
- **Colinas a más de ~2.6 km:** siguen sin árboles, porque los sectores del mapa solo se cargan hasta 2.6 km.
- **Prados abiertos junto a la carretera:** son parte del mapa (zonas sin bosque). Se mantuvo la distribución, como se pidió.
- **Coste tras un salto:** 12–20 ms en el hilo principal (límite de la prueba ahora 25 ms). Solo afecta al momento del salto o teletransporte (detrás de la pantalla de carga), no a la conducción. Para bajarlo de verdad habría que rehacer el corte de anillos (por ejemplo, prepararlo por adelantado en un hilo); es un trabajo aparte.
