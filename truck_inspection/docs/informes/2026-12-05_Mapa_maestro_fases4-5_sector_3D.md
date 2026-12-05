# Informe – Mapa maestro V2.1, fases 4 y 5: terreno y primer sector 3D

Fecha: 2026-12-05 · Rama: `ccr-1eff2db8-f8t7ff`

**Resumen corto:** se corrigió el estiramiento del 37 %, se creó un modelo de terreno de todo el mapa y
se construyó en 3D un sector de prueba de 38 × 36 km (Ciudad Central – Aeropuerto – Puerto Comercial).
Se puede conducir. **El mapa completo NO está construido en 3D**: falta el resto (unos 12 000 km²).
**No se probó en un teléfono.**

## 1. Lo que se corrigió antes de empezar

| Punto pedido | Resultado |
|---|---|
| Mundo de 120 × 110 km | Igual: 120 000 × 110 000 m, 13 200 km² (probado) |
| Sin estirar la imagen un 37 % | Corregido. Ahora 78,125 m por píxel en los dos ejes |
| 15 lugares | Los mismos 15, en los mismos píxeles de la imagen (probado) |
| Grafo de carreteras | Idéntico: 69 nodos, 82 tramos, mismos nombres y uniones (probado) |
| No inventar carreteras | No se añadió ninguna carretera |
| Kilómetros honestos | Ver tabla abajo |

**Cómo se encaja la imagen ahora:** la imagen (1536 × 1024 px) mide 120 km de ancho y 80 km de alto.
El mundo mide 110 km de alto, así que la imagen va centrada: de Z = 15 km a Z = 95 km. Las franjas de
15 km al norte y al sur no están en la imagen: el terreno continúa el borde de la imagen, sin carreteras
ni lugares. Cambio de coordenadas: X igual; Z nueva = 15 000 + 0,7273 × Z antigua.
Los datos antiguos (estirados) están guardados en `source_originals/master_map_v2/backup_v2.0_stretched/`.

**Kilómetros reales de carretera (todo el mapa, del dibujo):**

| Tipo | V2.1 (ahora) | V2.0 (estirado) | Leyenda del mapa | Diferencia con la leyenda |
|---|---|---|---|---|
| Autopista | 256,3 | 294,1 | 198 | +29 % |
| Nacional | 298,6 | 339,8 | 276 | +8 % |
| Secundaria | 310,2 | 358,5 | 342 | −9 % |
| Rural | 173,2 | 196,9 | 410 | −58 % |
| **Total** | **1 038,3** | 1 189,3 | **1 226** | **−15 %** |

La imagen no dibuja tantas carreteras rurales como dice la leyenda. No se inventaron para llegar al número.

## 2. Fase 4: modelo de terreno (todo el mapa)

Hecho a partir de la imagen (colores y tipos de suelo), sin inventar otro mapa:
- Alturas de −40 m (mar) a 1 165 m (cordillera del norte).
- Nieve por encima de 760 m: 631 km², toda en el norte.
- Acantilados en la costa: 99 km². Playas, mar, embalse a 55 m (igual que el dato).
- Bosques, montañas, praderas, cultivos, canteras/minería, ciudades e industria.
- Las carreteras van por valles suaves (el terreno se suaviza cerca de las carreteras del grafo). Así
  el sector necesita 10 puentes en vez de 55.
- Imagen: `docs/master_map/modelo_terreno.jpg`.

## 3. Fase 5: sector de prueba en 3D

Zona: X 80–118 km, Z 36–72 km (38 × 36 km). Lugares dentro: Ciudad Central, Aeropuerto,
Puerto Comercial, Villa Verde y Represa del Norte.

**Kilómetros construidos en 3D:**

| Tipo | Del grafo en la zona | Construido en 3D |
|---|---|---|
| Autopista | 65,0 | 65,0 |
| Nacional | 48,2 | 48,1 |
| Secundaria | 67,9 | 67,7 |
| **Total** | **181,0** | **180,7** |

- 11 carreteras siguen el grafo. Separación máxima 34,9 m (una curva de la A4); media ≤ 0,5 m.
- Sin cubrir: 0,17 km (el final de la S17 en el puerto).
- 9 cruces en T, uno por cada T del grafo. Hueco máximo 0,16 m, escalón 0 m.
- 9 salidas de la zona, todas en su sitio. Cada una tiene una barrera con el cartel
  "FIN DEL SECTOR DE PRUEBA – la carretera sigue en el mapa maestro".
- 10 puentes (todos sobre valles secos; en esta zona ninguna carretera cruza agua).
- Túnel de la A4: 272 m construidos. El grafo marca unos 470 m; se acortó a donde hay roca encima.
- Marcas viales, quitamiedos, arcenes y taludes: los mismos que en el mundo actual.
- Aeropuerto: pista de 3 200 × 45 m con marcas, plataforma, calle de rodaje, terminal y torre.
- Puerto: patio de 620 × 300 m, 161 contenedores con colisión y 3 grúas.
- Presa de la Represa del Norte: 540 m de largo y 50 m de alto.

**Cómo funciona:** el sector se divide en cuadros de 2 × 2 km. Solo se cargan los cercanos al camión
(unos 3 km). Se calculan en otros hilos y se montan poco a poco (máximo 6 ms por fotograma). Los cuadros
de atrás se borran.

## 4. Pruebas (todas en el ordenador, sin teléfono)

| Prueba | Resultado |
|---|---|
| Sector maestro (`--mastertest`) | **PASS 21/21** |
| Datos del mapa maestro | PASS 23/23 |
| Conducción (camión, física) | PASS 197/197 |
| Mundo actual | PASS 122/122 |

Conducción automática dentro del sector:
- Autopista 6 km desde Ciudad Central, 3,5 km hasta el Aeropuerto y 3,5 km hasta el Puerto: llega bien.
- Ruedas en el suelo, sin caídas, desvío del carril máximo 0,21 m.
- 0 fotogramas sobre un cuadro sin construir.
- Bordes entre cuadros: misma altura (diferencia 0,0000 m).
- La colisión está sobre el asfalto en todas las piezas (6 470 rayos).
- El camión para a 12 m del Aeropuerto. En el Puerto para a 679 m, porque el nodo del grafo está a
  667 m del símbolo del puerto (es así en los datos).

**CI de GitHub (commit 803ad7f): todo en verde**: las 4 pruebas, la exportación y la revisión del APK.
APK: artefacto `truck_drive_debug-arm64-803ad7f7d0752d22107a1c17f4b4206486cbabe0` (unos 120 MB) en
https://github.com/hisokauwu/hisokauwu/actions/runs/47573111901

**Fallo encontrado en el CI y corregido:** en el servidor de GitHub, Godot se cerraba con un error al
salir (las pruebas ya habían pasado). La causa era que un cuadro del mapa seguía calculándose en otro
hilo cuando el juego se cerraba. Ahora el sector espera a que terminen esos cálculos antes de cerrarse
(también al pulsar "Volver al mundo actual"). Este botón no tiene una prueba automática.

## 5. Rendimiento (ordenador de 4 núcleos)

- Carga inicial: unos 10 s (parte fija) + 3,5 s (cuadros de salida).
- Cada cuadro: unos 600 ms en un hilo aparte (no frena el juego).
- Trabajo más largo en el hilo principal: 11 ms. `stream()` máximo 52 ms (un pico suelto).
- Memoria: 317 MB (pico 419 MB). Unos 2 150 nodos.
- En capturas: 120–360 llamadas de dibujo, hasta 1,85 millones de triángulos.

**En el Infinix GT30 Pro no se midió.** La carga será más lenta y puede haber tirones al cargar cuadros.
Hay que probarlo en el teléfono.

## 6. Capturas

En `docs/screenshots/master_sector/`:
m01 salida en Ciudad Central · m02 cabina en autopista · m03 Ciudad Central · m04 Aeropuerto ·
m05 Puerto Comercial · m06 presa · m07 cruce · m08 túnel A4 · m09 puente · m10 vista cenital ·
m11 vista oblicua · m12 mapa completo · m13 aeropuerto cenital · m14 puerto cenital.

## 7. Cómo abrirlo

En el juego: abre el **mapa completo** → botón **"Probar sector del mapa maestro"**.
Para volver: mapa completo → **"Volver al mundo actual"**.
El juego sigue empezando en el mundo actual. El camión, la física, los controles y la interfaz no cambian.

## 8. Lo que falta o es limitado (sin esconder nada)

- **No se probó en Android.** Solo en el ordenador.
- **El mapa completo no está hecho en 3D.** Solo este sector (unos 1 370 km² de 13 200 km²).
- Los ríos finos de la imagen no se detectan; solo los ríos anchos, lagos y mar.
- Los enlaces de autopista son cruces en T al mismo nivel (simplificado).
- El túnel de la A4 es más corto que en el grafo (272 m frente a unos 470 m).
- El nodo del Puerto está a 667 m del símbolo del puerto.
- Los edificios de las ciudades son cajas simples.

## 9. Mensaje para copiar

```
Fases 4 y 5 del mapa maestro (V2.1):
- Imagen sin estirar: 78,125 m/px en X y Z, mundo 120 x 110 km, 15 lugares y grafo iguales.
- Km reales: 1 038,3 km (leyenda 1 226 km, -15 %). No se inventaron carreteras.
- Modelo de terreno de todo el mapa: -40 a 1 165 m, nieve 631 km², acantilados 99 km².
- Sector 3D de prueba (38 x 36 km): Ciudad Central, Aeropuerto, Puerto Comercial.
  180,7 km de carretera de 181,0 km del grafo, 9 cruces, 10 puentes, túnel A4, pista 3 200 m,
  161 contenedores, presa 540 m.
- Pruebas: sector 21/21, mapa 23/23, conducción 197/197, mundo 122/122 (en ordenador).
- Memoria 317 MB, carga unos 13 s en ordenador.
- Falta: probar en Android (Infinix GT30 Pro) y construir el resto del mapa.
- Se abre en: mapa completo -> "Probar sector del mapa maestro".
- CI en verde, APK: https://github.com/hisokauwu/hisokauwu/actions/runs/47573111901
```
