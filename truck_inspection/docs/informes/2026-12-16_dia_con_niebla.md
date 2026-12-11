# Día con niebla: luz de DESPEJADO + niebla completa de NIEBLA (ronda 18)

Fecha: 2026-12-10 (el archivo lleva el número 16 para que salga después de los informes anteriores).

## Resumen corto

- **Nuevo tiempo: DÍA CON NIEBLA.** Es el tiempo por defecto en una partida nueva.
- **Luz**: es exactamente la de DESPEJADO, con los mismos valores:
  - sol y luz ambiente al 100 %;
  - sombras completas y sombras de las nubes activas;
  - sin el "oscurecido" de NIEBLA.
- **Niebla**: es exactamente la de NIEBLA, con los mismos valores:
  - mismo comienzo (15 m), mismo final (1900 m), misma curva y misma densidad;
  - mismo color;
  - mismo recorte de lo lejano: árboles del horizonte apagados, árboles lejanos hasta 1950 m, vista hasta 2150 m.
  - No es "bruma" ni una niebla más corta o más débil.
- **Cielo**: es azul de día, con las nubes bien visibles (no un cielo gris oscuro). Abajo, en el horizonte, hay una franja de niebla del mismo color que la niebla del suelo, para que todo se una sin cortes.
- **Las otras opciones siguen igual**: DESPEJADO, NUBLADO, LLUVIA y NIEBLA no se han tocado.
- **Sin coste extra grande**: no hay niebla volumétrica, ni nubes volumétricas, ni pasadas nuevas. Solo hay unas pocas operaciones más en el shader del cielo.
- **Pruebas**: drivetest, worldtest y viewtest (resultado en el apartado 6).
- **Probado en el Infinix GT30 Pro: NO.** No tengo medidas de FPS en el móvil. Todo se probó en la máquina de pruebas, que no tiene tarjeta gráfica.

## 1. Cómo se hizo (valores reales reutilizados)

Primero miré la configuración real de DESPEJADO y de NIEBLA en `scripts/world/time_of_day.gd` (diccionario `WEATHER`). Después creé la entrada `day_fog`, copiando cada grupo de valores del tiempo correcto:

| Valor | DESPEJADO | NIEBLA | **DÍA CON NIEBLA** | De dónde sale |
|---|---|---|---|---|
| Energía del sol | 1.0 | 0.45 | **1.0** | DESPEJADO |
| Luz ambiente | 1.0 | 0.92 | **1.0** | DESPEJADO |
| Opacidad de sombras | 1.0 | 0.35 | **1.0** | DESPEJADO |
| Nubes (cantidad y sombras de nubes) | 1.0 | 0 | **1.0** | DESPEJADO |
| Cielo cubierto (gris) | 0 | 0.75 | **0** | DESPEJADO |
| Niebla: comienzo / final | 40 m / 14 km | 15 m / 1900 m | **15 m / 1900 m** | NIEBLA |
| Niebla: curva / densidad | 0.36 / 0.78 | 0.6 / 1.0 | **0.6 / 1.0** | NIEBLA |
| Color de la niebla | azulado | (0.74, 0.76, 0.78) | **(0.74, 0.76, 0.78)** | NIEBLA |
| Árboles del horizonte | sí | no | **no** | NIEBLA |
| Árboles lejanos hasta | normal | 1950 m | **1950 m** | NIEBLA |
| Distancia de vista | normal | 2150 m | **2150 m** | NIEBLA |
| Niebla sobre el cielo (`fog_sky_affect`) | 0.4 | 0.95 | **0.12** | ver apartado 2 |

No he cambiado solo el color de la niebla: se combinan la luz completa de un tiempo con la niebla completa del otro.

## 2. El cielo: nubes visibles sobre un cielo claro

**El problema**: en Godot, la niebla del mundo también cubre el cielo de forma uniforme (`fog_sky_affect`). Con el valor de NIEBLA (0.95) el cielo queda gris y las nubes desaparecen.

**La solución**:
- `fog_sky_affect` baja a **0.12**. El cielo sigue azul y las nubes se ven.
- En el shader del cielo (`materials/world/panorama_sky.gdshader`) hay una **franja de niebla en el horizonte** (hasta unos 12° de altura) que usa el **mismo color que la niebla del suelo**. Así, el suelo con niebla y el cielo se juntan sin una línea dura.
- Las nubes tienen un poco **más de contraste**: el cielo azul entre las nubes es algo más azul y las nubes algo más blancas. Así se ven bien a pesar de la luz brillante.
- En el amanecer y el atardecer este ajuste se apaga solo, para no estropear los colores de la puesta de sol.

Mi primer intento ponía la franja hasta unos 20° con más niebla sobre el cielo, y el cielo salía demasiado pálido. Se bajó a 12°.

## 3. Por defecto y opciones

- En **Ajustes gráficos → Tiempo**, el orden ahora es: **DÍA CON NIEBLA**, DESPEJADO, NUBLADO, LLUVIA, NIEBLA.
- Una partida nueva empieza con **DÍA CON NIEBLA**.
- **Ajustes ya guardados**: los móviles que ya tenían el juego guardaban "DESPEJADO". Una sola vez, al cargar, el tiempo guardado con la versión anterior se ignora (`weather_rev`), y entra DÍA CON NIEBLA. Si después eliges otro tiempo, se guarda y se respeta.
- El resto de ajustes guardados (calidad, resolución, etc.) no cambia.

## 4. Capturas (en `capturas_2026-12-16/`)

| Archivo | Qué muestra |
|---|---|
| `1_carretera_3_tiempos.jpg` | Desde la carretera: DESPEJADO, NIEBLA y DÍA CON NIEBLA |
| `2_bosque_3_tiempos.jpg` | Bosque y prado a media distancia, con los 3 tiempos |
| `3_valle_desde_arriba_3_tiempos.jpg` | El valle visto desde arriba, con los 3 tiempos |
| `4_dia_con_niebla_nubes.jpg` | DÍA CON NIEBLA: cielo con nubes y vista desde la carretera |
| `5_menu_tiempo.jpg` | Menú de gráficos con el tiempo por defecto (la prueba corre en inglés: "WEATHER: DAY WITH FOG"; en español sale "DÍA CON NIEBLA") |

Qué se ve:
- La hierba, los árboles, la carretera y las montañas cercanas tienen la misma luz que en DESPEJADO.
- La niebla tapa lo lejano igual que en NIEBLA.
- Arriba, el cielo es azul con nubes.

**Algo a tener en cuenta**: las cumbres muy altas, que quedan por encima de la niebla, se ven como siluetas claras y suaves, como montañas reales detrás de la niebla del valle. Me parece natural. Si prefieres que desaparezcan del todo, se puede subir la franja del horizonte.

## 5. Archivos cambiados

- `scripts/world/time_of_day.gd`:
  - nueva entrada `day_fog` en `WEATHER`;
  - se pasan al cielo la franja de niebla, su color (el mismo que la niebla) y el contraste de las nubes.
- `materials/world/panorama_sky.gdshader`: uniforms `horizon_haze`, `haze_color` y `cloud_boost` (valen 0 en los otros tiempos, así que esos no cambian).
- `scripts/graphics_settings.gd`:
  - nueva opción y valor por defecto;
  - migración `WEATHER_REV`.
- `scripts/driving/i18n.gd`: el texto "DÍA CON NIEBLA".
- `scripts/world/swiss_world_test.gd`: prueba nueva dentro de `test_fog_weather`.

**No tocado**: mapa, terreno, vegetación, camión, física, controles, HUD, minimapa, ni el renderizador (sigue en Mobile).

## 6. Pruebas

La prueba nueva (dentro de `test_fog_weather`) comprueba:
- que la luz de DÍA CON NIEBLA (sol, ambiente, sombras, nubes) es **igual** a la de DESPEJADO;
- que la niebla (comienzo, final, curva, densidad, color, distancia de cámara, árboles del horizonte, alcance de árboles lejanos) es **igual** a la de NIEBLA;
- que el cielo no está cubierto, que la franja de niebla usa el color de la niebla y que hay contraste en las nubes;
- que la niebla sobre el cielo es baja (las nubes se ven);
- que el valor por defecto es DÍA CON NIEBLA y que el texto en español es "DÍA CON NIEBLA".

Resultados:

| Prueba | Resultado |
|---|---|
| drivetest | **PASS** (199 comprobaciones, 0 fallos) |
| worldtest | **PASS** (85 comprobaciones, 0 fallos), incluida la prueba nueva de DÍA CON NIEBLA |
| viewtest | **PASS** (89 comprobaciones, 0 fallos) |

Nota sincera sobre las pruebas:
- **Primera pasada en mi máquina**: el worldtest falló en 5 comprobaciones del horizonte (vista a 10 km, árboles del horizonte, filas de árboles hasta 4,5 km). No era un error del juego: esas pruebas están escritas para DESPEJADO y, como el juego ahora empieza con niebla, veían solo hasta 2,15 km.
- **Primer arreglo**: cambiar a DESPEJADO al empezar la prueba. En mi máquina pasó, pero en GitHub (CI) falló 1 comprobación de vegetación. El mundo ya se había construido con niebla y, al cambiar de tiempo, se cargaron más sectores que antes (36 159 plantas en vez de 27 334). En uno de esos sectores la medida aproximada dio una planta "demasiado cerca" de la carretera.
- **Arreglo final**:
  - en modo worldtest, el mundo se construye desde el principio con DESPEJADO, igual que antes de este cambio (solo en la prueba; el juego normal empieza con DÍA CON NIEBLA y nada se guarda);
  - la comprobación de vegetación ahora vuelve a medir con exactitud, en la propia planta, cuando la medida aproximada dice "demasiado cerca", y escribe cuál es.
- Después del arreglo, el worldtest pasa entero otra vez, con las mismas 27 334 plantas de siempre.
- Cada tiempo, incluidos DÍA CON NIEBLA y el valor por defecto, se sigue comprobando en `test_fog_weather`.

## 7. Rendimiento

- No hay efectos volumétricos ni pasadas nuevas.
- El cielo hace unas pocas operaciones más por píxel. El terreno, los árboles y la niebla cuestan lo mismo que en NIEBLA.
- Como en NIEBLA, lo lejano se recorta antes (vista hasta 2150 m y sin árboles del horizonte), así que se dibujan menos cosas lejanas que en DESPEJADO.
- **No lo he medido en el Infinix GT30 Pro.** No puedo decir si da más o menos FPS en el móvil.

## 8. APK

- Prueba en GitHub (CI): **PASS** (run 48682302642, commit `80e2604`).
- APK (arm64, debug): https://github.com/hisokauwu/hisokauwu/actions/runs/48682302642/artifacts/16473547365
