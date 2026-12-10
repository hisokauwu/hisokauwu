# Niebla de distancia y perspectiva atmosférica (ronda 16)

Fecha: 2026-12-10 (el archivo lleva el número 14 para que salga después de los informes anteriores).

## Resumen corto

- **Niebla nueva por distancia**: lo cercano se ve nítido y la bruma crece poco a poco con la distancia. Los bosques, colinas y montañas lejanos se funden con el cielo en un gris azulado suave, como en tu vídeo de referencia.
  - La carretera y los árboles cercanos quedan limpios: menos de un 1 % de niebla a 30 m y menos de un 3 % a 60 m, con cualquier tiempo.
  - Con tiempo despejado: más o menos un 1 % a 100 m, un 13 % a 1 km, un 32 % a 3 km y un 73 % a 10 km. Las montañas siguen viéndose.
- **Tiempo**: DESPEJADO, NUBLADO, LLUVIA y NIEBLA, en el menú GRÁFICOS → **TIEMPO**.
  - **Importante**: el juego **no tenía sistema de tiempo**. Lo añadí dentro del ciclo de día y noche que ya existía (`time_of_day.gd`), que ya estaba preparado para eso.
  - **No hay gotas de lluvia ni carretera mojada.** El tiempo solo cambia la niebla, el cielo, el sol, la luz y las sombras.
- **La niebla ahorra trabajo**:
  - los árboles del horizonte llegan ahora hasta donde la niebla los tapa (3,6 km con despejado) y no hasta 5 km;
  - se dibujan por trozos de 1 km, así se quitan los que quedan detrás o lejos.
  - Resultado en el servidor: **−56 % y −58 % de triángulos** en los árboles del horizonte.
  - Con lluvia y niebla también se acorta la distancia de la cámara y de los árboles lejanos, porque la niebla ya los tapa.
- **Sin efectos caros**: sin niebla volumétrica, sin nubes volumétricas, sin pasadas extra a pantalla completa, sin subir sombras ni la densidad de la vegetación.
- **Probado en el Infinix GT30 Pro: NO.** Todo se midió en la máquina de pruebas, que no tiene tarjeta gráfica. No puedo decir nada de los FPS en tu móvil. Por favor, mídelo tú con el APK.

## 1. La niebla nueva

Antes la niebla era "exponencial": empezaba ya en el camión y lo lejano casi no se fundía con el cielo (un 9,5 % a 1 km y un 63 % a 10 km).

Ahora es **niebla por profundidad**, la que trae Godot en el renderizador Mobile:
- empieza en una distancia (40 m con despejado);
- crece suave hasta el final (14 km con despejado);
- usa una curva que hace que la bruma suba poco a poco.

El color de la niebla sigue al cielo y a la hora del día:
- de día es gris azulado;
- al atardecer se vuelve más cálido;
- de noche se oscurece.
- No es blanca: ningún canal de color pasa de 0,86.

Todos los materiales que pintan su propia niebla usan ahora **la misma fórmula** que Godot, así no se ven bordes ni saltos entre ellos:
- árboles cercanos y medios, árboles lejanos en foto (`veg_fog.gdshaderinc`);
- sombras simuladas de los árboles (`tree_shadow.gdshader`);
- terreno del horizonte (`alpine_terrain.gdshaderinc`).

## 2. Los cuatro tiempos

| Tiempo | Empieza | Termina | Niebla a 1 km | Sol | Sombras | Cielo |
|---|---|---|---|---|---|---|
| DESPEJADO | 40 m | 14 km | muy suave | 100 % | 100 % | azul, nubes normales |
| NUBLADO | 35 m | 11 km | un poco más | 70 % | 70 % | grisáceo (45 %) |
| LLUVIA | 25 m | 7 km | más | 32 % | 30 % | gris (85 %), sin sombras de nubes |
| NIEBLA | 15 m | 1,9 km | fuerte pero realista | 45 % | 35 % | gris claro (75 %) |

- El cielo nuevo "cubierto" se mezcla con el cielo de siempre, sin cambiar el mapa ni el paisaje.
- Con cielo cubierto, el brillo del sol en el cielo y la luna se apagan en proporción.
- La opción se guarda como el resto de ajustes gráficos. No forma parte de los perfiles (bajo, medio, alto): se elige aparte.

## 3. La niebla ahorra trabajo lejano

| Qué | DESPEJADO | NUBLADO | LLUVIA | NIEBLA |
|---|---|---|---|---|
| Árboles del horizonte hasta | 3,6 km (antes 5 km) | 3,2 km | 2,8 km | ninguno |
| Árboles lejanos en foto | igual que antes | igual | igual | hasta 1,95 km |
| Distancia de la cámara | igual que antes | igual | 7,3 km | 2,15 km |

- Más allá de donde terminan los árboles del horizonte, el terreno sigue pintado con el **color del bosque**. Por eso los bosques no desaparecen: solo dejan de ser árboles 3D donde la niebla ya los cubre.
- Los árboles del horizonte iban por sectores de 2 km. Ahora van en **4 trozos de 1 km** por sector. Godot mide la distancia al centro de cada trozo, así que se apagan mucho mejor los que están lejos. El reparto se hace en un hilo aparte para no frenar el juego.
- Los árboles cercanos (detallados junto a la carretera), los medios y los lejanos en foto se quedan **igual** con despejado y nublado.

### Medidas (máquina de pruebas, 1280×720, sin tarjeta gráfica; NO es el móvil)

Triángulos dibujados por la cámara, con tiempo despejado:

| Sitio | Total antes | Total después | Árboles del horizonte antes | Árboles del horizonte después |
|---|---|---|---|---|
| Medio (400 m de alto) | 1.069.754 | 917.008 (−14 %) | 275.220 | 122.474 (−56 %) |
| Lejos (2,5 km de alto) | 1.427.368 | 1.328.706 (−7 %) | 170.548 | 71.886 (−58 %) |

- El resto de grupos (árboles cercanos, medios, fotos lejanas, sombras simuladas, sectores) no cambia.
- **Llamadas de dibujo**: subieron un poco (+8 y +7), porque hay más trozos de árboles. Es un coste pequeño, pero existe.
- Estos números son de triángulos, no de FPS. **No digo que los FPS hayan mejorado**: eso solo se sabe midiendo en tu Infinix GT30 Pro.

## 4. Capturas

Carpeta: `capturas_2026-12-14/`.

- `comparar_prado_cerca.jpg`: cerca. La carretera y los árboles cercanos siguen iguales de nítidos.
- `comparar_prado_medio2.jpg` y `comparar_prado_medio2_alto.jpg`: distancia media.
- `comparar_colinas_lejos.jpg` y `comparar_colinas_lejos_alto.jpg`: lejos. Las colinas y montañas lejanas tienen ahora una bruma gris azulada suave.
- `comparar_montanas.jpg` y `comparar_montanas_alto.jpg`: montañas. Se siguen viendo bien.
- `tiempo_4_estados_carretera.jpg` y `tiempo_4_estados_alto.jpg`: los cuatro tiempos.
  - NUBLADO, LLUVIA y NIEBLA están en el mismo sitio. La foto de DESPEJADO es de otro sitio (la de colinas lejanas).
  - En NIEBLA, la carretera y los árboles cercanos siguen claros y lo lejano se pierde en gris.

Cada imagen de comparación tiene ANTES a la izquierda y DESPUÉS a la derecha.

## 5. Lo que NO se tocó

- Mapa, carreteras, agua, texturas de hierba, colocación de árboles, tamaño del mapa.
- Camión, física, controles, cámara, HUD, minimapa.
- Resolución de sombras y densidad de vegetación.

## 6. Pruebas

- **drivetest**: PASS (199 comprobaciones, 0 fallos).
- **worldtest**: PASS (84 comprobaciones, 0 fallos).
  - En la primera pasada falló una comprobación: el terreno del horizonte tardaba hasta medio segundo en recibir la niebla del tiempo nuevo. Ahora la recibe en el mismo momento del cambio. Después de arreglarlo: PASS.
  - Prueba nueva `test_fog_weather`: recorre los 4 tiempos y comprueba:
    - la carretera está limpia (menos de un 1 % de niebla a 30 m y de un 3 % a 60 m);
    - la niebla crece siempre con la distancia;
    - la niebla no es blanca;
    - todos los materiales usan los mismos valores que el entorno;
    - los árboles del horizonte terminan donde ya hay niebla;
    - la cámara no corta nada que se vea;
    - cada tiempo es más denso que el anterior.
- **viewtest** (capturas del menú con la opción TIEMPO): PASS (89 comprobaciones, 0 fallos). Captura del menú: `menu_graficos_tiempo.jpg` (sale en inglés, WEATHER; en español pone TIEMPO).
- **CI en GitHub**: éxito (run 48643947957, con drivetest y worldtest completos).

**APK**: https://github.com/hisokauwu/hisokauwu/actions/runs/48643947957/artifacts/16455152463

## 7. Qué probar en el móvil

1. Instala el APK.
2. Conduce con tiempo DESPEJADO y mira los FPS en el mismo sitio donde los mirabas antes.
3. Cambia a LLUVIA y a NIEBLA en GRÁFICOS → TIEMPO y mira si:
   - la carretera se sigue viendo clara;
   - no aparecen bordes raros ni árboles que salten de golpe;
   - los FPS suben o bajan.
4. Dime los números y lo que veas raro, y lo ajusto.
