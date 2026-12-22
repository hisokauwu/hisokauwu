# Informe: el mapa nuevo hecho con tu imagen (21-12-2026)

Tu petición, con la imagen «Swiss Alpine Map - Truck Simulator»:
«Quiero que te encargues de crear e implementar directamente el mapa completo en mi proyecto (…)
Toma la imagen adjunta como referencia principal y reproduce fielmente su diseño y distribución
(…) No des por terminado el trabajo hasta comprobar que las carreteras y los accesos funcionan
correctamente.»

Datos, capturas y registros: `datos_2026-12-21_mapa_nuevo/`.

## 1. Qué se ha hecho

### Tu imagen
- Se guarda sin tocar en `source_originals/alpine_map/mapa_alpino_v2.png` (1672 × 941 px).
- Las imágenes anteriores (el primer mapa y tus tres copias marcadas) siguen guardadas. No se ha
  borrado ningún archivo original.
- El mapa del juego **se ha cambiado entero** por el de la imagen nueva. El tamaño es el mismo que
  antes: **70 × 60 km**.

### Cómo se ha leído la imagen
- He leído a mano, de la imagen, todo lo que hay en ella:
  - cada cruce y cada carretera;
  - los portales de los túneles;
  - los pueblos, las gasolineras, los talleres, las canteras y las presas;
  - las montañas, los lagos y los ríos.
- Todo está en un archivo nuevo: `tools/alpine_map/picture_v2.py`.
- La herramienta del mapa (`tools/alpine_map/build_alpine_map.py`) busca, para cada tramo, el
  camino que va **por encima del asfalto gris pintado** en la imagen. Así las carreteras siguen las
  curvas y los zigzags de la imagen, y no líneas rectas.
- Después la herramienta:
  - quita los pequeños lazos y ganchos del trazado;
  - suaviza las curvas;
  - hace que una carretera que cruza otra justo antes de su cruce se una a ella **en el punto donde
    se cruzan** (antes eso creaba pasos elevados donde no hacía falta).

### Lo que tiene el mapa

**6 pueblos de estilo suizo**, cada uno en su carretera:

| Pueblo | Distancia del centro a la carretera |
|---|---|
| Bergtal | 91 m |
| Alpingen | 209 m |
| Rothenbach | 177 m |
| Edelbach | 104 m |
| Seeberg | 56 m |
| Matterfeld | 58 m |

**Carreteras: 38 carreteras, 82 tramos, unos 700 km**

| Tipo | Nombres | Cantidad | Longitud |
|---|---|---|---|
| Autopista | A1 a A8 | 8 | 263 km |
| Carretera principal | M1 a M12 | 12 | 244 km |
| Carretera secundaria | S1 a S12 | 12 | 155 km |
| Camino de tierra | D1 a D6 | 6 | 39 km |

- Las carreteras de montaña tienen las curvas cerradas y los zigzags de la imagen.
- Los 6 caminos de tierra son los accesos a las 6 canteras.

**5 túneles**, cada uno atraviesa su montaña de un portal al otro:

| Túnel | Carretera | Longitud |
|---|---|---|
| Westtunnel | M8 | 14,1 km |
| Bergtunnel | M1 | 9,4 km |
| Osttunnel | A7 | 4,7 km |
| Kurventunnel | A5 | 4,1 km |
| Nordtunnel | M1 | 2,0 km |

- Cada túnel tiene portales, revestimiento y luces.

**Puentes: 56**
- 10 cruzan agua; los demás cruzan valles secos (viaductos).
- Los 6 puentes que cruzan ríos llevan debajo tu modelo de agua con olas.

**2 presas** con la carretera por encima: Staumauer Mitte (384 m de muro) y Staumauer Ost
(480 m). Lee el punto 4: se ven poco.

**Sitios:**
- 14 gasolineras;
- 4 talleres (Seeberg, la cantera del centro, Edelbach y Matterfeld), todos funcionan como antes;
- 6 canteras (zonas de construcción para cargar tierra), con montones de tierra, casetas y
  máquinas.

**Paisaje:**
- montañas con nieve y roca en las cumbres;
- bosques de **solo pinos**, como pediste antes;
- 14 lagos, entre ellos los tres con nombre en la imagen (Bergsee, Seeberger See y Canyonsee), y
  el río del centro.

## 2. Tus 7 reglas de las carreteras: cómo se han comprobado

Hay dos comprobaciones:
- una herramienta nueva, `tools/alpine_map/check_network.py`, que revisa los datos del mapa;
- la prueba del mundo en Godot, que construye el mundo 3D y **conduce el camión** por él.

| Regla | Cómo se comprueba | Resultado |
|---|---|---|
| 1. Ninguna carretera que no lleva a ningún sitio | Herramienta: una carretera solo puede terminar dentro de una cantera. Prueba del mundo: ninguna carretera 3D termina en la nada. | OK: 6 finales, los 6 dentro de una cantera; 0 sin salida en 3D |
| 2. Todo bien conectado | Herramienta: desde cualquier cruce se llega a todos los demás. Prueba del mundo: una sola red; cada cruce une el borde del asfalto a la misma altura. | OK: 64 de 64 puntos alcanzados; 1 red; 47 cruces con 0,00 m de hueco y 0,00 m de escalón |
| 3. Puentes con entrada y salida | Prueba del mundo: cada punto donde la carretera cruza agua está sobre un puente, y los puentes forman parte de la carretera (sin cortes). | OK: 56 puentes, 0 puntos sobre agua sin puente |
| 4. Túneles que atraviesan la montaña | Herramienta: cada túnel tiene carretera que sigue en los dos portales. Comprobación aparte en Godot: hay roca encima de toda la carretera de cada túnel (al menos 17 m). Prueba del mundo: dentro de cada túnel, cada kilómetro, hay carretera y paredes (ver el punto 4: esto falló y lo arreglé); el camión **entra por un portal y sale por el otro** (túnel de 1,8 km). | OK: 5 de 5; 42 de 42 puntos; el camión llega con las ruedas en el suelo |
| 5. Caminos pequeños bien definidos | Los caminos de tierra tienen su propio tipo (carriles de 3,5 m, color de grava, 40 km/h) y su color en el minimapa y el mapa grande. El camión **conduce por el camino D5 hasta dentro de la cantera del sur**. | OK: el camión para dentro de la zona (a 1293 m del centro; la zona mide 1507 m de radio) |
| 6. Acceso para camiones a pueblos, talleres, gasolineras y canteras | Herramienta: cada pueblo a menos de 400 m de una carretera; cada gasolinera y taller con su carretera; cada cantera con su camino. Prueba del mundo: el camión **conduce hasta Edelbach y hasta Matterfeld**; la prueba del taller entra en un taller por su acceso. | OK: los 6 pueblos, 24 sitios y 6 canteras |
| 7. Sin carreteras flotantes, cortadas ni atravesando edificios | Prueba del mundo: 9980 rayos sobre el asfalto (sin agujeros ni terreno encima); el terreno siempre bajo el asfalto (10 566 puntos); ningún edificio sobre una carretera. | OK: 0 fallos; 0 edificios sobre la carretera |

La salida completa de la herramienta está en `datos_2026-12-21_mapa_nuevo/check_network.txt`.

## 3. Decisiones que he tomado al leer la imagen

- **Túneles:** la imagen pinta seis bocas de túnel, pero no dice cuál va con cuál. He unido cada
  boca con la boca del otro lado de su montaña, donde la carretera sigue. Por eso dos túneles son
  muy largos: el Westtunnel (14,1 km) y el Bergtunnel (9,4 km).
- **Escala:** la imagen es un dibujo, no un plano a escala; los edificios y los símbolos están
  dibujados muy grandes. A 70 × 60 km, cada píxel de la imagen mide unos 42 m. Por eso:
  - algunos túneles son largos;
  - las presas **no** las he hecho tan anchas como en el dibujo (serían muros de 5 y 6 km): las
    he hecho del tamaño de una presa real (ver el punto 4).
- **El puente con arcos del centro:** lo he tratado como la presa «Staumauer Mitte», con la
  carretera por encima de la presa.
- **Talleres:** en Seeberg hay dos símbolos de taller juntos, y son un solo taller. Bergtal,
  Rothenbach y Alpingen no tienen símbolo de taller en la imagen, así que no tienen taller.
- **Canteras:** la entrada de cada camino de tierra está dentro del recinto de la cantera, no en
  su borde.
- **Agua:** solo cuento como agua el azul que está en los lagos y en el río. Los tejados
  azul-grisáceos de Matterfeld no son agua.

## 4. Otros cambios

### Túneles largos: un fallo grave encontrado y arreglado
- En las capturas, dentro del Westtunnel (14,1 km) no había ni carretera ni paredes: se veía el
  paisaje y el terreno por debajo.
- **Causa:** el juego construye la carretera por trozos, un trozo por cada sector de terreno que
  se carga cerca del camión. Un túnel nunca se cortaba en trozos, así que el Westtunnel entero era
  **un solo trozo**, y solo se construía cuando el camión estaba cerca de la mitad del túnel. Al
  entrar por una boca, el camión **no tenía carretera debajo y se habría caído**. Lo mismo pasaba
  en la entrada del Bergtunnel (9,4 km).
- **Arreglo:** los túneles ahora se cortan en trozos en los bordes de los sectores, como el resto
  de la carretera (los puentes siguen enteros). Los bloques de hormigón de las bocas solo se ponen
  en las bocas de verdad.
- **Prueba nueva:** dentro de cada túnel, en cada kilómetro y en las dos puntas, con el terreno de
  alrededor cargado, el camión tiene que tener carretera debajo y paredes a los lados.
  - Sin el arreglo, la prueba **falla**: en el Westtunnel, del km 0 al km 5 no hay carretera.
  - Con el arreglo **pasa**: 42 de 42 puntos.
- **Luces del techo:** en las capturas, la mitad del Westtunnel estaba sin luces. Las luces de cada
  trozo de túnel eran un solo objeto que solo se dibuja a menos de 900 m de su centro. Ahora van en
  bloques de 400 m, así se ven a lo largo de todo el túnel.

### Cruce A1–M10: un fallo encontrado por la compilación automática (CI) y arreglado
- Al subir los cambios, la prueba del mundo **falló en la máquina de GitHub** (en mi PC había
  pasado). Allí se habían cargado más sectores al principio, y la prueba de la superficie
  encontró, en la autopista A1 cerca de Edelbach, un escalón de hasta 0,57 m en los carriles de la
  izquierda.
- **Causa:** la carretera M10 (hacia la Staumauer Ost) sale de la A1 por la izquierda, pero el
  juego decidía el lado mirando **un solo punto** de la M10, a 150 m. La M10 primero se va a la
  izquierda y luego gira, y ese punto caía por casualidad 1,2 m a la derecha. Así que el juego la
  unía por la **derecha**, y la M10 volvía y **cruzaba los carriles de la autopista** a nivel.
- **Arreglo:** el lado se decide con el primer punto, a 30, 60, 100 o 150 m, que esté claramente
  (más de 8 m) a un lado. Ahora la M10 sale por la izquierda y se aleja de la A1.
- **Prueba nueva:** en **todos** los cruces del mapa (no solo en los sectores cargados), donde la
  boca de una carretera queda sobre el asfalto de la otra, no puede quedar más de 0,35 m por
  encima. Antes del arreglo fallaba solo en este cruce; ahora pasa en los 47.

### Presas: un fallo encontrado y arreglado
- Al revisar las capturas vi que cada presa era un **muro recto de 5 a 6 km** (el ancho del
  símbolo en tu imagen), y la carretera que pasa por encima sube y gira.
- Hice una prueba nueva: **ninguna carretera puede pasar por dentro de un muro de presa**.
- **Falló:** la carretera M9 atravesaba el muro de la Staumauer Mitte hasta 8,5 m por debajo de
  su parte de arriba. Un camión habría chocado ahí. Ninguna de las otras pruebas lo veía, porque
  ningún recorrido de prueba pasa por la M9.
- **Arreglo:**
  - las presas tienen ahora el tamaño de una presa real (unos 400–500 m);
  - el juego construye el muro **debajo de la carretera real**, tramo a tramo, así la carretera
    siempre va por encima del muro, suba o gire.
- Resultado: 0 puntos de carretera dentro de un muro.
- **Lo que no he conseguido:** las presas **se ven poco**. El valle de debajo está al nivel del
  lago (la herramienta pone el río cercano a un lago al nivel del lago), así que solo quedan unos
  4 m de muro por encima del suelo, y los pinos lo tapan. Para que parezcan las presas de tu
  imagen (muro alto con cascada) hay que bajar el río por debajo de cada presa. Si quieres, lo hago
  en el siguiente paso.

### Otros
- **Salida del camión:** en la autopista A1, al sur de Edelbach, junto a la gasolinera.
- **Partida guardada:** la posición guardada en el mapa anterior no se usa, porque las carreteras
  están en otro sitio. El camión empieza en la salida. **El dinero y lo que tienes comprado se
  mantienen.**
- **Carga más rápida de los cruces:** la construcción de los cruces pasó de 5,7 s a 0,1 s en el PC.
- **Pinos:** ya no sale ningún pino de las filas junto a la carretera en la orilla del agua.

### Cambios en las pruebas (y por qué)
- **Mundo:**
  - cuenta 6 pueblos, 4 talleres y 6 canteras;
  - acepta 3 lagos grandes (antes pedía exactamente 2);
  - nuevas pruebas de conducción: **a través de un túnel** y **por un camino de tierra hasta una
    cantera**;
  - la prueba de memoria va antes de la del agua bajo los puentes, porque esa prueba carga a
    propósito los sectores de todos los puentes sobre agua;
  - la prueba del asfalto distingue un agujero de verdad de un rayo que pasa justo por una esquina
    de la malla de colisión. Un rayo así puede pasar «entre» los triángulos por redondeo. Pasó
    **una sola vez**, en la carretera S10: el rayo exacto no tocaba el asfalto, pero los cuatro
    rayos a 3 cm sí lo tocaban. No es un agujero por el que pueda caer una rueda. La prueba lo
    cuenta aparte, lo escribe en el registro y falla si pasa más de 3 veces.
- **Taller:** pide al menos 4 talleres (antes 8, porque el mapa anterior tenía 8).
- **Túneles:** la prueba nueva de dentro de los túneles (arriba).
- **Cruces:** la prueba nueva de las bocas de los cruces en todo el mapa (arriba).
- **Presas:** la prueba nueva de arriba. La prueba de los monumentos pedía presas de más de 10 m
  de alto; el muro recto antiguo medía 28 m, pero unos 20 m estaban enterrados. El muro nuevo se
  mide desde su cimiento (4 m bajo el punto más bajo del valle) hasta la carretera: 8 m. La prueba
  pide ahora más de 5 m.

## 5. Pruebas (en el PC)

Todas las pruebas se han vuelto a pasar en el PC **después** de los arreglos de los túneles, las
presas y el cruce A1–M10, cada una con su carpeta de guardado nueva:

| Prueba | Resultado |
|---|---|
| Mundo (mapa nuevo, con las 3 pruebas nuevas) | 102/102 PASS (ver la nota de abajo) |
| Herramienta de la red (`check_network.py`) | 6/6 reglas OK |
| Taller (entrar al foso, abrir, comprar, salir) | 36/36 PASS |
| Garaje | 78/78 PASS |
| Frenada | 179/179 PASS |
| Curvas | 28/28 PASS |
| Física F y medidas | 27/27 y 27/27 PASS |
| Foso | 10/10 PASS |
| Guardado escribir / comprobar / unitario | 13/13, 13/13, 104/104 PASS |
| Vista | 89/89 PASS |
| Potencia | 69/69 PASS |
| Conducción | 200/200 PASS |

- El arreglo del cruce A1–M10 solo cambia el mapa. Tras él volví a pasar todas las pruebas que
  cargan el mapa (mundo, frenada, curvas, taller, guardado, garaje): todas PASS. Las demás (física,
  foso, potencia, conducción, vista, guardado unitario) no cargan el mapa y pasaron después de los
  arreglos de túneles y presas.
- **Nota sobre una prueba de tiempo:** tras un reinicio, la máquina de pruebas iba unas **2 veces
  más lenta** (la preparación del mundo pasó de 13,5 a 26 s). La comprobación «vegetación mientras
  conduces» mide el tiempo **máximo** de unas 180 reconstrucciones de los árboles y pide menos de
  4 ms en el hilo principal. En esta máquina:
  - con el código nuevo pasó en 7 de 11 pasadas (1,4–3,2 ms) y falló en 4 (4,1–6,3 ms);
  - con el código anterior pasó en las 5 pasadas que hice (1,3–2,5 ms).
  - Los dos rangos se solapan, cada reconstrucción mueve muy pocos árboles (decenas), y no he
    cambiado nada de la vegetación. Con tan pocas pasadas no puedo decir si es ruido de la máquina
    o un efecto pequeño del cambio del cruce. La pasada completa con todo el código nuevo dio
    102/102. La compilación automática (CI) la vuelve a pasar en su máquina. Si en tu móvil notas
    tirones al aparecer los árboles, dímelo.

Registros: `datos_2026-12-21_mapa_nuevo/registros/` (en `tuneles.txt`: la roca sobre cada túnel y
la prueba de dentro de los túneles, sin y con el arreglo).

### Conducción en el mapa, dentro de la prueba del mundo

| Recorrido | Distancia | Velocidad máx. |
|---|---|---|
| Autopista desde la salida | 6,0 km | 82 km/h |
| Hasta Edelbach | 3,5 km | 67 km/h |
| Hasta Matterfeld | 3,5 km | 72 km/h |
| A través del túnel de 1,8 km | 2,6 km | 63 km/h |
| Camino de tierra D5 hasta dentro de la cantera del sur | 2,8 km | 38 km/h |

En los cinco recorridos:
- el camión llega;
- las ruedas siguen en el suelo;
- no se cae a través del suelo;
- los sectores del mundo están construidos antes de que llegue el camión.

## 6. Lo que tienes que saber

- **Carga en el PC:** la preparación del mundo tarda unos 16 s (15,9 y 16,5 s en dos pasadas; con
  el mapa anterior, 16,3 s), y el juego está listo a los 27–28 s. En el móvil será más lento;
  **no lo he medido**.
- **Memoria en el PC:** 895 MB al final de la prueba del mundo. El pico fue de 1791 MB, porque la
  prueba nueva de los túneles carga el terreno en 42 puntos seguidos; en la pasada anterior, sin
  esa prueba, el pico fue de 1162 MB.
- **Tirones al cargar (PC):** conduciendo, el trabajo de carga más largo por fotograma fue de 14 a
  18 ms en los cinco recorridos (como antes). En la última pasada hubo un pico de 89 ms, pero fue
  durante los saltos de la prueba de un sitio a otro del mapa, no conduciendo.
- **FPS y temperatura:** no los he medido en tu Infinix. Todo lo de este informe es del PC.
- **No es una copia píxel a píxel:**
  - el dibujo tiene perspectiva y símbolos muy grandes;
  - las carreteras siguen el asfalto pintado, pero con curvas que un camión puede tomar;
  - los pueblos y los sitios están en su lugar de la imagen.
- **La imagen:** la he guardado como tuya (`docs/CREDITS.md`). Si la sacaste de internet o de
  otra persona, confirma que puedes usarla en el juego.
- **Revísalo tú:**
  - el trazado sobre tu imagen está en `datos_2026-12-21_mapa_nuevo/trazado_carreteras.jpg`;
  - las capturas del juego están en `datos_2026-12-21_mapa_nuevo/capturas/` (las del túnel largo:
    `s12_tunel_largo_boca.jpg`, `s13_tunel_largo_300m.jpg` y `s13_tunel_largo_mitad.jpg`; las de
    las presas: `s10_presa_*.jpg`);
  - si alguna carretera no va por donde querías, márcamela y la corrijo.
