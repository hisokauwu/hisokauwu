# Informe del 8 de diciembre de 2026: árboles, carreteras, mapas, teletransporte y noche

Esto es lo que pediste y lo que se hizo, punto por punto.

## 1. Árboles que parpadean y aparecen de golpe
- **Parpadeo:** la vegetación ya no proyecta sombra. El parpadeo venía del borde de la sombra del sol, que está a 35 m y se movía con el camión.
- **Árboles que aparecen de golpe:** los árboles de hoja conservan su modelo completo hasta 40 m (antes, 22 m). El cambio al modelo lejano se hace con un fundido suave, no de golpe.
- Esto se revisó en las pruebas, pero **hay que confirmarlo en tu teléfono**.

## 2. Árboles que atraviesan los puentes
- Ya no nace ningún árbol ni arbusto a menos de 9 m del borde de un puente.
- Una prueba nueva lo verifica: 316 plantas cerca de puentes revisadas, la más cercana a 13,4 m, y ninguna dentro de la zona prohibida.

## 3. Árboles y maleza muy brillantes con los faros
- Las hojas ahora respetan cómo se apaga la luz del faro con la distancia y fuera del cono. Ya no se ven blancas de noche.

## 4. Carreteras
- **División quitada:** ya no hay muro de concreto en el centro de ninguna autopista. Quedan solo las líneas pintadas.
- **Carreteras más anchas:**
  - Nacional: de 12,3 m a 13,6 m.
  - Secundaria: de 9,5 m a 11,2 m.
  - Rural: de 8,0 m a 9,6 m.
- **La autopista conserva su ancho de 21,8 m** (2 carriles por sentido). Al ensancharla a 23,2 m, las curvas de entrada de las autopistas quedaban con el talud encima del asfalto, así que la dejé como estaba.
- Se corrigió una unión de carreteras en curva que quedaba 1,25 m metida en el asfalto. Ahora las 68 uniones terminan justo en el borde, con 0,00 m de error.

## 5. Mapa grande corregido
- Antes el mapa mostraba el dibujo de la imagen 3 con sus propias carreteras y, encima, las carreteras del juego, un poco corridas: se veían dos redes de carreteras.
- Ahora muestra el paisaje (colores de la imagen 1) con **solo las carreteras reales del juego**, más gruesas según su tipo, los nombres de los pueblos y el número de cada carretera (A1, N1, S03…).

## 6. Mapa de rutas nuevo (transparente)
- Está en el menú de pausa: **MAPA DE RUTAS**.
- Muestra solo las carreteras, con colores por tipo, los números de carretera y los nombres de los lugares.
- El fondo es transparente (32 %), así que se ve el juego detrás.
- Se puede tocar un destino para trazar la ruta, igual que en el mapa grande.

## 7. Teletransporte
- Está en el menú de pausa: **TELETRANSPORTE…**. Se abre el mapa con el aviso "Toca el mapa donde quieras ir".
- Tocas cualquier punto y el camión aparece en el carril de la carretera más cercana, orientado hacia ella, detenido y con freno de mano.
- Mientras se construye el terreno del destino aparece "Teletransportando…" con una barra de progreso, sin congelar la pantalla.
  - En la PC tarda unos 15–20 segundos, porque hay que construir unos 26 sectores. En el teléfono puede tardar más.
- **Reiniciar el camión** después de teletransportarte también carga primero el suelo de la salida. Antes el camión podía caerse o volcarse ahí.

## 8. Anochecer más suave
- El cielo, la niebla, la luz ambiental y el sol cambian con bandas mucho más anchas: el atardecer dura más y se mezcla mejor.
- El sol, la luz ambiental y la niebla se actualizan **en cada cuadro**, no a saltos cada segundo. La prueba mide como máximo 0,0016 de cambio de luz por cuadro.
- La luna ya no aparece de golpe: entra poco a poco cuando el sol ya se apagó. También está más alta, para que ilumine más.

## 9. Faros del camión más fuertes
- Alcance de 45 m a 95 m.
- Apertura de 24° a 32°.
- Potencia de 6 a 11.
- Siguen sin sombras, para no gastar rendimiento en el teléfono.

## 10. Carga del juego ("tarda en abrir")
- Ya se había bajado antes: en la PC el mapa fijo pasó de unos 36 s a unos 23 s, más unos 11–14 s de los sectores de salida.
- **Todavía tarda.** Lo más lento es el trazado de carreteras (unos 11 s) y sus perfiles (unos 8 s). Bajarlo más requiere guardar el mapa ya calculado, y eso queda pendiente.

## Pruebas
- Pruebas nuevas:
  - mapa de rutas transparente;
  - teletransporte;
  - reinicio después de teletransportarse;
  - anochecer sin saltos;
  - faros más fuertes;
  - nada creciendo bajo los puentes;
  - sin muro central;
  - carreteras más anchas.
- **Una prueba se ajustó:** en la boca de una unión, donde el asfalto de un camino entra sobre el de la carretera principal, la prueba de superficie ahora acepta hasta 0,35 m de diferencia. Es la misma tolerancia que ya usa la prueba de uniones. En el caso medido es una rampa suave de 0,20 m en 8 m, no un escalón.
- **Mundo suizo:** 51 de 51 pruebas aprobadas en la batería completa.
  - En una corrida anterior falló una sola: la vegetación a 144 km/h se retrasó 17,3 m (límite 16 m).
  - Sola pasó dos veces (12,7 y 14,7 m) y en la batería final dio 12,7 m. Depende de cuánto trabaja la PC en ese momento.
- **Conducción:** 197 de 197 aprobadas.
- **Vista y controles:** 80 de 86. Los mismos 6 fallos, con los mismos valores, aparecen también en la versión anterior a estos cambios: ya existían y no los causó este trabajo. Son:
  - el regreso de la mirada;
  - el tono del interior V2;
  - el cambio manual + / −;
  - el modo de dirección con flechas;
  - el volante dibujado;
  - las flechas progresivas.

## Lo que falta confirmar en tu teléfono
- Que los árboles ya no parpadeen ni aparezcan de golpe.
- Cómo se ve la noche con los faros nuevos.
- Cuánto tarda el teletransporte en el Infinix GT30 Pro.
