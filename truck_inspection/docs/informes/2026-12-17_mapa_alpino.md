# Informe: el mapa nuevo «Swiss Alpine Map» (17-12-2026)

Tu petición: «borrar el mapa que está ahorita y hacer este nuevo, solo pon pinos, quítale los
árboles y deja todo lo demás tal y como está».
Tus elecciones:
- Tamaño: **70 × 60 km**, como dice la imagen.
- Talleres: **todos los talleres funcionan**.

Datos, capturas y registros: `datos_2026-12-17_mapa_alpino/`.

## 1. Qué se ha hecho

### Mapa viejo borrado
- Se han quitado los datos, la herramienta y las imágenes generadas del mapa anterior.
- Las tres imágenes originales de ese mapa siguen guardadas en `source_originals/swiss_map/`,
  porque los originales no se borran nunca.
- Tu imagen nueva se guarda sin tocar en `source_originals/alpine_map/`.

### Mapa nuevo, sacado de tu imagen
- **Tamaño:** 70 × 60 km (4.200 km²).
  - La imagen está dibujada en perspectiva (vista inclinada). La herramienta la «endereza» a una
    vista desde arriba, así que el mapa del juego se ve un poco estirado de norte a sur.
  - La barra de escala dibujada en la imagen no coincide con «70 km × 60 km»; he usado lo que pone
    el texto de la imagen.
- **Carreteras:** unos 740 km, trazadas sobre las carreteras pintadas en la imagen.
  - Autopistas A1–A5, incluido el enlace junto a Seeberg y la autopista a Matterfeld.
  - Carreteras principales y secundarias entre todos los pueblos.
- **Pueblos:** los 6 de la imagen (Bergtal, Alpingen, Rothenbach, Edelbach, Seeberg y Matterfeld),
  con casas alpinas.
- **Gasolineras:** 13, cada una donde está su icono en la imagen. Ya no se ponen gasolineras en
  otros sitios.
- **Talleres:** 8, todos con nave, foso, bahía y el botón ABRIR TALLER.
  - Los dos iconos juntos de Seeberg son un solo taller.
  - Cada taller está junto a su carretera, en terreno seco, y con un camino de acceso.
  - En el mapa y en el GPS aparecen como «Taller de camiones · <pueblo>».
- **Zonas de construcción:** 5, con fosa de tierra, montones, casetas, excavadoras y volquetes, y un
  cartel. Son escenario: en el juego no hay trabajo de transporte de tierra.
- **Agua y presas:**
  - los 2 lagos y sus ríos;
  - las 2 presas, cada una con una carretera por encima.
- **Túneles:** 4.
  - Uno atraviesa la montaña al norte.
  - Uno lleva de la A5 a la carretera de la presa del este.
  - Dos están en el borde oeste. Esos terminan dentro del túnel con una barrera de «fin de la
    carretera», porque en la imagen se van fuera del mapa.
- **Montañas:** los picos nevados de la imagen llegan a unos 3.000 m. El borde del mapa es de
  colinas con bosque.

### Solo pinos
- Todos los árboles del mundo son pinos: los de los bosques, las filas junto a las carreteras, los
  de los pueblos y los del horizonte.
- Al ser todo pinar, el bosque habría cargado más árboles. He quitado la densidad extra que antes
  tenían solo los pinares, para que la cantidad de árboles quede como antes.
  - En la prueba del PC, el trabajo de los árboles al conducir es de 3,6 ms, por debajo del límite
    de 4 ms.

### Otros cambios
- **Salida:** el camión empieza en la A2, al este de Seeberg, en dirección a Matterfeld.
- **Partida guardada:** la posición guardada en el mapa viejo no se usa, así que empiezas en la
  salida. El dinero y lo que tengas comprado se mantienen.
- **CI:** he cambiado en la comprobación del APK los nombres de los archivos del mapa. No he
  tocado la protección de la CI ni la lista de archivos permitidos.

## 2. Pruebas (en el PC)

| Prueba | Resultado |
|---|---|
| Mundo (mapa nuevo) | 96/96 PASS |
| Taller (entrar conduciendo al foso, abrir, comprar, salir) | 36/36 PASS |
| Garaje | 78/78 PASS |
| Frenada | 190/190 PASS |
| Curvas | 28/28 PASS |
| Física F | 27/27 PASS |
| Foso | 10/10 PASS |
| Guardado escribir / comprobar / unitario | 13/13, 13/13, 104/104 PASS |
| Vista | 89/89 PASS |
| Potencia | 69/69 PASS |
| Conducción | 200/200 PASS |

### Ajustes a las pruebas (y por qué)
La prueba del mundo comprobaba datos del mapa viejo y ahora comprueba los del mapa nuevo:
- su tamaño y sus pueblos;
- que todos los árboles son pinos;
- las 2 presas y las 5 zonas de construcción;
- que hay un taller en cada icono de taller;
- las carreteras que acaban a propósito (en las zonas de construcción, en los túneles del borde y
  la A4 en el borde norte).

También he cambiado el número mínimo de puentes, porque el mapa nuevo tiene 26 y no más de 50.

En la prueba de las filas de árboles se permite que falte como mucho un 1 %. Los pocos que faltan
caen dentro de las gasolineras que hay junto a la A2.

## 3. Lo que tienes que saber

- **Carga más larga:** en el PC, la preparación del mundo tarda unos 23 s; con el mapa anterior era
  bastante menos. En el móvil tardará más. No lo he medido en tu Infinix.
- **FPS y temperatura:** no los he medido en el móvil. Las medidas de este informe son solo del PC.
- **Distancia al centro del mapa:** al ser un mapa más grande, en las esquinas el camión está a
  hasta 35 km del centro. La precisión sigue siendo de unos 4 mm.
- **Trazado aproximado:** las carreteras siguen la imagen, pero algunos caminos pequeños pintados
  no están, y unos pocos tramos van por donde la búsqueda encontró paso. El trazado sobre la imagen
  está en `datos_2026-12-17_mapa_alpino/trazado_carreteras.jpg`.
- **Licencia de la imagen:** no sé de dónde viene tu imagen ni qué licencia tiene. Revísalo antes
  de publicar el juego; lo he anotado en `CREDITS.md`.
