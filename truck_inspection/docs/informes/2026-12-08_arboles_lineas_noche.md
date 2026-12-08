# Informe del 8 de diciembre de 2026 (segunda parte): árboles, líneas, brillo de noche y carga

Esto es lo que reportaste con las 4 capturas y lo que se hizo.

## 1. No había árboles en la mayoría de las colinas
- **Causa:** la vegetación usaba un límite de altura viejo de 880 m. Por encima de esa altura no crecía ningún árbol, y casi todos los Alpes están más arriba.
- **Arreglo:** ahora usa el mismo límite que el terreno, 1 950 m (el límite real de los bosques en Suiza). Los pinos se vuelven más escasos solo en los últimos 250 m antes de ese límite.
- **Resultado en las pruebas:** en las mismas 62 zonas del mapa hay ahora **1 855 206 árboles** (antes 728 993, unas 2,5 veces más).
- Captura: `capturas_2026-12-08b/s09_paso_furka.jpg` y `s16_vista_aerea_sur.jpg`.

## 2. Las líneas de algunas carreteras no se ampliaron
- **Causa:** el ancho extra de la vez pasada se había ido al arcén (la parte de asfalto fuera de la línea blanca). Por eso la carretera era más ancha, pero las líneas seguían en el mismo lugar.
- **Arreglo:** ahora el ancho va a los carriles. Las líneas blancas del borde se movieron hacia afuera:
  - Autopista: carriles de 3,65 m a 4,15 m; arcén de 3,0 m a 2,0 m (ancho total igual, 21,8 m).
  - Nacional: carriles de 4,0 m a 5,2 m; arcén de 2,8 m a 1,6 m.
  - Secundaria: carriles de 4,8 m a 5,0 m; arcén de 0,8 m a 0,6 m.
  - Rural: carriles de 4,2 m a 4,4 m; arcén de 0,6 m a 0,4 m.

## 3. Plantas y arbustos que brillan amarillo de noche
- **Causa:** las hojas de plantas y arbustos miran hacia el camión y recibían toda la luz de los faros. Además, la luz del faro casi no se apagaba con la distancia, así que se iluminaban plantas a 90 m.
- **Arreglo:**
  - Las hojas reciben ahora solo un tercio de la luz de los faros y de las farolas. El sol y la luna no cambian.
  - La luz del faro se apaga con la distancia de forma normal. El alcance sigue siendo de 95 m.
- Captura: `capturas_2026-12-08b/s23_noche_1918.jpg`.

## 4. Árboles y maleza que parpadean
- **Arreglo 1:** el trabajo que coloca los árboles alrededor del camión ahora tiene prioridad alta. Antes esperaba detrás de la construcción del terreno y, en el teléfono, los árboles cercanos se quedaban atrás y aparecían de golpe.
- **Arreglo 2:** el margen de árboles ya colocados alrededor del camión pasó de 12 m a 20 m.
- **Medido a 144 km/h:** el trabajo tarda como máximo 6,7 ms, y los árboles van como máximo 20 m detrás del camión, dentro del margen nuevo.
- **No pude ver el parpadeo en la PC.** Si sigue en el teléfono, me ayudaría mucho un video corto donde se vea.

## 5. El juego tarda mucho en entrar
- **Sigue lento. No lo pude arreglar en esta ronda.**
- En la PC:
  - El mapa fijo tarda unos 26 s. Lo más lento es el trazado de carreteras (unos 13,5 s) y sus perfiles (unos 8 s).
  - Las zonas de salida tardan unos 9 s. Ahora tienen prioridad alta.
- La solución de verdad es guardar el mapa ya calculado dentro del juego, para no calcularlo cada vez. Es un cambio grande y queda pendiente.

## Costo de tener más árboles (importante para el teléfono)
Medido en la PC, antes y después:
- Memoria: de 636 MB a 702 MB (pico de 833 MB a 947 MB).
- Cálculo de cada zona: de 350 ms a 714 ms (en segundo plano).
- Trabajo más largo en un solo cuadro: de 18 ms a 29 ms. Esto puede notarse como un pequeño tirón.

Si en el Infinix GT30 Pro ves tirones o baja el rendimiento, puedo bajar la cantidad de árboles en la montaña alta.

## Pruebas
- **Mundo suizo:** 51 de 51 aprobadas en la batería completa.
- **Conducción:** 197 de 197 aprobadas.
- No se tocaron la física del camión, los controles, el motor, el audio ni el tráfico.

## Lo que falta confirmar en tu teléfono
- Que las plantas ya no brillen de noche.
- Que los árboles ya no parpadeen.
- Que el rendimiento siga bien con más árboles.
