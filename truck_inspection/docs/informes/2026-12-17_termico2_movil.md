# Ronda térmica 2 — resultado en el móvil (17 dic 2026)

Prueba térmica 4×15 min (61 minutos) en el Infinix GT30 Pro con el APK del commit `c0a9d85`,
protección térmica **encendida**. Mismos ajustes que en la prueba anterior: 3D 75 %, MSAA 2x,
sombras "bajas", FPS elegido 60 (en 90 Hz → límite 30), árboles "largos", densidad media.
Archivo: `datos_2026-12-16_termico2/movil_proteccion_ON_2026-12-17.txt`.
Antes: `datos_2026-12-15_termico/movil_proteccion_ON_2026-12-16.txt` (APK anterior).

## 1. Antes y después (las dos con la protección encendida)

| | Antes (16 dic) | Después (17 dic) |
|---|---|---|
| Batería al empezar | 36,8 °C | **26,1 °C** (móvil mucho más frío) |
| Batería al final de cada vuelta | 43,3 / 46,4 / 47,7 / 47,3 °C | 37,0 / 36,2 / 36,5 / 38,6 °C |
| Batería máxima | 47,7 °C | **38,6 °C** |
| Estado de Android | MODERADO desde el minuto ~15 hasta el final | NINGUNO casi siempre (LIGERO 2 veces); **nunca MODERADO** |
| Margen térmico al final | 0,98 | 0,63–0,73 |
| Nivel de la protección (minutos) | nivel 8 (3D 64 %, sombra 23 m) 41 de 60 min | nivel 3–4 (3D 68–71 %, sombra 28 m) casi todo; nivel 8 nunca |
| FPS por vuelta | 30,9 / 31,0 / 29,1 / 29,0 | 30,3 / 30,1 / 30,0 / 29,9 |
| 1 % bajo | 21 / 19 / 15 / 15 FPS | 20 / 19 / 19 / 16 FPS |
| GPU por vuelta | 15,5 / 14,3 / 18,8 / 17,5 ms | 18,0 / 16,9 / 19,8 / 18,2 ms |
| Tirones > 50 ms (toda la prueba) | 1708 | **542** |
| Tirones por el agua | 426 ms, 258 ms | **ninguno** |
| Reintentos de 45 FPS en 1 hora | ~12 (cada 5 min) | **3** (a los 5, 10 y 20 min de espera) |
| Consumo medio por vuelta | (no se medía) | 4,68 / 5,10 / 5,60 / 4,67 W |

## 2. Qué significa

- **Mucho menos calor que antes, con mejor imagen.** Antes, con la batería a 36,8 °C, el móvil
  llegó a 43 °C en 15 minutos y luego a 47,7 °C, en MODERADO, con la protección en su nivel
  máximo (3D 64 %). Ahora, en las vueltas 2–4 empezando con la batería a 36–37 °C (la misma
  temperatura de partida de antes), se quedó entre 35,6 y 38,6 °C durante 45 minutos, sin que
  Android avisara de calor, y con la imagen menos recortada (3D 68–71 %, sombra 28 m).
- **Tirones del agua: desaparecidos.** No hay ningún tirón por agua en toda la prueba.
- **Reintento de 45 FPS: arreglado.** 3 intentos en una hora en lugar de uno cada 5 minutos, con
  las esperas crecientes previstas.
- **FPS estables a 30**, sin bajar a 29 en las últimas vueltas como antes.
- La GPU tarda 1–2 ms más por fotograma que antes; es porque la imagen está **menos recortada**
  (antes 64 % de resolución, ahora 68–71 %). Aun así sigue con margen para 30 FPS (carga de la
  GPU 41–72 %).

## 3. Cuidado con la comparación (honestidad)

- **El móvil empezó 10 °C más frío** (26,1 °C, a las 5:39). Probablemente la habitación también
  estaba más fría, y eso ayuda a enfriar. La primera vuelta no es comparable. Las vueltas 2–4 sí
  empiezan a la misma temperatura de batería que antes (36–37 °C), pero la temperatura del
  ambiente no la conozco.
- Para estar seguros del todo: repetir la prueba empezando con la batería a ~37 °C, a una hora
  con la habitación a temperatura normal; o hacer la prueba con la protección **apagada** en las
  mismas condiciones de hoy, para separar el efecto de la protección del efecto del ambiente.
- No hay "antes" de consumo en vatios: es la primera prueba que lo mide. Las lecturas sueltas
  varían mucho (1,4–11 W), pero las medias por minuto (3,4–6,7 W) y por vuelta (4,7–5,6 W) son
  útiles para comparar las próximas pruebas.

## 4. Problemas que quedan

- **Tirón de 3,6 s** en la conducción nocturna, minuto 7. El juego no muestra la causa (el hilo
  principal y la carga de zonas estaban normales: 9,7 ms y 5,9 ms). Puede venir de fuera del
  juego (Android, una notificación, un toque en la pantalla). Si se repite, lo investigo.
- Tirones de 100–165 ms en el **minuto 8 de cada vuelta**: es la captura de pantalla que hace la
  propia prueba (solo pasa en la prueba, no al jugar).
- Las pantallas de carga entre vueltas (10–11 s) cuentan como "tirones" en la lista; son el
  teletransporte de la prueba, no juego normal (antes eran 15–18 s).
- La carga de zonas sigue costando a veces 20–30 ms en un fotograma al llegar a un sitio nuevo.
- La protección sube y baja entre los niveles 2 y 5 con calma (cada 1–3 minutos); no salta.

## 5. Conclusión

En esta prueba el móvil no pasó de 38,6 °C en 61 minutos (antes 47,7 °C), Android no avisó de
calor, los tirones del agua desaparecieron y el reintento de FPS funciona como debe. Es una
mejora clara **en esta prueba**, pero como el móvil empezó mucho más frío, recomiendo una
segunda prueba empezando más caliente para confirmarlo.
