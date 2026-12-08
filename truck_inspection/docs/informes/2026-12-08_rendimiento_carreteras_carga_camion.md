# Informe – Rendimiento, líneas de la carretera, tiempo de carga y camión (ronda 7)

Fecha: 8 de diciembre de 2026
Rama: `ccr-1eff2db8-f8t7ff`
Capturas: `docs/informes/capturas_2026-12-08j/`

## Aviso importante

- **No he recibido las capturas ni el vídeo** que mencionabas en el mensaje. Por eso:
  - el punto exacto donde debe empezar la línea central no lo he podido copiar de tu captura;
  - he dejado la línea central como estaba: empieza y acaba donde la carretera tiene marcas, y se corta en los cruces.
  - Si me envías la captura, lo ajusto.
- **No he probado en el Infinix GT30 Pro.** Todas las medidas son de este ordenador (sin tarjeta gráfica: el dibujo se hace por software, mucho más lento que un móvil). Las cifras sirven para comparar **antes y después**, no son los FPS del móvil.
- No he reconstruido el juego: el camión, los controles, la cámara, el HUD, el minimapa, las escenas y el renderizador Mobile (70 % de escala, sombras a 60 m) siguen igual.

## 1. Archivos modificados

| Archivo | Para qué |
|---|---|
| `scripts/world/road_path.gd` | Carga más rápida: cálculo del trazado de carreteras mucho más rápido (mismo resultado exacto) |
| `scripts/world/world_drive.gd` | La escena del camión se carga en un hilo aparte mientras se construyen las carreteras; mide el tiempo hasta poder conducir |
| `scripts/world/master_sector/master_tile_terrain.gd` | El terreno lejano ya no sale por encima del asfalto |
| `materials/world/road.gdshader` | Quitada la línea interior vieja; una sola línea de borde, en el borde del asfalto |
| `scripts/world/road_profile.gd` | Posición de la línea de borde (5 cm dentro del asfalto) |
| `scripts/world/world_region.gd` | En los cruces, la línea de borde llega justo hasta el arco de la esquina |
| `tools/build_vegetation.gd` + `data/vegetation/elm_{a,b,c}_lod1.res` + `species.json` | Olmos a media distancia (LOD1) con la mitad de triángulos |
| `scripts/world/master_sector/veg_library.gd` | Los pinos pasan a la versión simplificada a 200 m (antes 260 m) |
| `scripts/driving/vehicle_config.gd` | Motor más fuerte, límite de velocidad configurable (120 km/h para pruebas) |
| `scripts/driving/truck_drivetrain.gd` | El retardador en bajada usa su propio ajuste (90 km/h), separado del límite |
| `scripts/driving/drive_test.gd` | Pruebas nuevas/actualizadas del camión |
| `scripts/world/swiss_world_test.gd` | Prueba nueva: el terreno nunca por encima del asfalto; prueba de líneas actualizada |

## 2. Qué se corrigió

### 2.1 Árboles (LOD, distancia, sombras)
Ya existía: 3 niveles (cerca con todo el detalle, media distancia simplificado, lejos en imagen plana), fundido suave entre niveles, MultiMesh por especie y por zona, imágenes lejanas en bloques de 1 km hasta 2,4 km, sombras solo cerca.
Cambios de esta ronda:
- **Olmos a media distancia**: de unos 2 300 a unos 1 000–1 200 triángulos cada uno (hojas en tarjetas más grandes y ramitas finas quitadas). Los árboles cercanos **no cambian** (se ve en `comparacion_bosque_antes_despues.jpg`).
- **Pinos**: pasan al nivel simplificado a 200 m en vez de 260 m.

### 2.2 Líneas de la carretera
- **Quitada la línea interior vieja** del sombreador (no se ha puesto otra encima): ahora hay **una sola línea blanca a cada lado**, pegada al borde del asfalto (su borde exterior queda 5 cm dentro).
- El borde suave de la línea ya no se sale de su ancho, así que **nada blanco sale fuera del asfalto**.
- Las líneas siguen las curvas (se dibujan en las coordenadas de la propia carretera) y en los cruces la línea de borde llega **justo hasta el arco** de la esquina.
- Medido: el 99,6–100 % del borde de cada tipo de carretera tiene su línea; 64 cruces tienen la línea en las esquinas.
- Línea central: ver el aviso de arriba (captura no recibida).

### 2.3 Terreno contra la carretera
- Problema encontrado: el **terreno lejano** (malla simplificada de 40 m) pasaba por encima del asfalto en **4 562 puntos** (por eso se veían manchas verdes/marrones sobre la carretera a lo lejos).
- Arreglo en la malla (no tapando): las esquinas de la malla lejana junto a terreno modificado por la carretera bajan a la altura mínima del terreno fino de alrededor.
- Resultado: **0 puntos** del terreno (cercano o lejano) por encima o a menos de 2 cm del asfalto. Prueba nueva que lo comprueba en todas las carreteras.

### 2.4 Tiempo de carga
- Ya había pantalla de carga con barra de progreso.
- El trazado de carreteras se calculaba con bucles lentos; ahora usa sumas acumuladas, ventanas deslizantes y búsqueda por bloques. **Resultado idéntico** (comprobado con una huella numérica de alturas, peraltes, líneas y cruces).
- La escena del camión se carga en un **hilo aparte** mientras tanto.
- Las zonas cercanas siguen cargándose completas (con colisión) antes de cerrar la pantalla de carga, así que no hay carretera a medias ni falta de colisión.

### 2.5 Camión
- **Causa del tope de 80–90 km/h**: el limitador de velocidad estaba en 90 km/h y empezaba a cerrar el acelerador 3 km/h antes. Además el motor era flojo (1 800 N·m).
- Ahora:
  - **límite configurable** (`speed_limit_kmh`, 120 km/h como techo de pruebas; pon 90 para un camión europeo legal);
  - **motor más fuerte**: 2 200 N·m máximo, unos 320 kW (curva de un diésel de 13 litros). El par a bajas vueltas casi no cambia, para que arrancar siga siendo suave;
  - por encima de 80 km/h acelera más despacio de forma natural por el aire (no se multiplica la velocidad);
  - el retardador en bajada sigue sujetando 90 km/h (ajuste aparte, `retarder_set_kmh`).
- Embrague automático ajustado (2 700 N·m) para que arrancar después de ir marcha atrás no dé tirón.
- Frenos y dirección: sin cambios (ya pasaban sus pruebas).

### 2.6 Modo 30/60 FPS
Ya existe: el juego va limitado a 30 FPS al conducir y en el **menú** hay el botón «LÍMITE: 30 FPS» (pulsa para 60) para cambiar a 60. Lo comprueba la prueba de vista.

## 3. Medidas antes y después (este ordenador)

| Medida | Antes | Después |
|---|---|---|
| Desde abrir hasta poder conducir | 47,8 s | 22,4 s |
| Construcción del mundo fijo | 36,6–38,7 s | 12,9–16 s |
| Cálculo del trazado de carreteras | 21,4 s | 3,6–5,5 s |
| Camión 0–80 km/h | 20,4 s | 17,0 s |
| Camión 0–100 km/h | no llegaba (limitador) | 23,5 s |
| Velocidad máxima en llano | 88,8 km/h | 118,4 km/h (techo 120) |
| Terreno lejano por encima del asfalto | 4 562 puntos | 0 |
| Bosque de pinos: triángulos en cámara | 1,70 M | 1,39 M |
| Bosque de pinos: tiempo de GPU (software) | 1 251 ms | 1 127 ms |
| Bosque frondoso: triángulos en cámara | 2,44 M | 1,86 M |
| Bosque frondoso: triángulos de sombra | 1,37 M | 0,87 M |
| Bosque frondoso: tiempo de GPU (software) | 938 ms | 788 ms |

Otras medidas del camión (después):
- Acelerador al 25 % / 50 % / 100 % durante 25 s: 41 / 69 / 104 km/h; cambia de marcha en orden (hasta la 9.ª, 11.ª y 12.ª).
- Frenada total 80 → 0 km/h: 38,1 m, 3,3 s, sin bloquear ruedas (igual que antes).
- Bajada del 7 % sin pedales: se sujeta en 91 km/h con el retardador.

## 4. Resultados de las pruebas

| Prueba | Resultado |
|---|---|
| Mundo (`--worldtest`) | **73/73 OK** (incluye la nueva del terreno bajo las carreteras) |
| Conducción (`--drivetest`) | **198/198 OK** (incluye la nueva de distintos niveles de acelerador) |
| Vista y controles táctiles (`--viewtest`) | **86/86 OK** |
| APK de Android (CI de GitHub) | ver el enlace en el mensaje |

## 5. Problemas pendientes

- **Sin prueba en el Infinix**: no puedo decir cuántos FPS da en tu móvil. Hay que probarlo ahí.
- **Capturas y vídeo no recibidos**: la posición de inicio de la línea central no está ajustada a tu captura.
- El arranque sigue tardando unos 8–9 s en cargar las zonas iniciales del mapa (eso no ha bajado).
- La sacudida al pasar de marcha atrás a D rodando queda en 24,7 m/s³, justo por debajo del límite de la prueba (25).
- En este ordenador el dibujo es por software, así que los tiempos de GPU solo sirven para comparar.

## Capturas (`capturas_2026-12-08j/`)

- `lineas_e_curva_*.jpg`, `lineas_e_cruce_*.jpg`: líneas de borde en curvas y cruces, desde la cabina y desde arriba.
- `antes_forest_*.jpg` / `despues_forest_*.jpg` y `comparacion_bosque_antes_despues.jpg`: bosque antes (izquierda) y después (derecha); los árboles cercanos se ven igual.
