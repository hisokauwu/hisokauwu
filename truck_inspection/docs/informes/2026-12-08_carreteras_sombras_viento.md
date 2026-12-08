# Informe: carreteras conectadas, sombras, viento y calor del celular (8 de diciembre de 2026)

## Qué pediste
1. Conectar las carreteras que no van a ninguna parte.
2. El celular se calienta.
3. Sombras dinámicas en todo.
4. Árboles que se muevan con el viento.

## Qué hice

### 1. Carreteras: ya ninguna termina en la nada
Antes había **22 carreteras sin salida**: unas cortadas en el borde del mapa y otras en un callejón dentro del mapa. Ahora hay **0**: toda la red está unida.

Agregué **12 carreteras nuevas** (S35 a S46). Su camino se buscó sobre el mapa:
- siguen las líneas blancas y los valles de la imagen de carreteras;
- no pasan encima ni al lado de otra carretera;
- no se pegan al borde del mapa;
- no cruzan lagos.

Uniones:
- **Oeste:** W_EDGE2 con W_EDGE (S35).
- **Norte:**
  - N_EDGE2 con N_END4 (S36);
  - N_EDGE3 con N_EDGE5 (S37);
  - N_EDGE7 con NE_EDGE (S38).
- **Este:**
  - E_EDGE3 con N_END_DV (S39);
  - E_EDGE2 con Davos sur (S40);
  - E_EDGE con S_EDGE3 (S41).
- **Sur:**
  - S_EDGE2 con S_END1 (S42);
  - Zermatt con S_EDGE1 (S43);
  - W_END_S con el cruce de Zermatt (S44);
  - W_EDGE3 con Zermatt (S45).
- **Centro:** de la presa de Altiga al puerto de Furka (S46).

Además:
- Quité un tramo corto al norte del lago del noroeste (S01) que no iba a ningún lado. Unirlo habría cruzado la carretera S02 tres veces junto al lago.
- Donde una carretera nueva cruza otra, el cruce se hace como un **cruce de verdad**.
- La red pasó de 499 km a **584 km**.
- El mapa grande, el minimapa y el GPS ya muestran las carreteras nuevas.

### 2. Calor del celular
- En el celular, la imagen 3D se dibuja al **75 % de la resolución** y se agranda con **AMD FSR 1**, que la mantiene nítida.
  - Los botones y los menús siguen a resolución completa.
  - En la pantalla del Infinix GT30 Pro son unos **44 % menos píxeles** por cuadro.
  - Ese ahorro paga las sombras nuevas y el viento.
- El límite de **30 FPS** sigue igual.
- Al salir del mundo, la resolución vuelve a ser completa.

### 3. Sombras dinámicas
- El sol hace sombra hasta **90 m** del camión. Antes llegaba a 35 m. Usa 2 zonas: los primeros 22 m nítidos y después hasta 90 m.
- En el último cuarto la sombra se desvanece poco a poco, así que ninguna sombra aparece de golpe.
- Ahora hacen sombra:
  - **los árboles y los arbustos** (antes no hacían);
  - el camión;
  - los edificios;
  - los puentes.
- Las sombras se mueven con el viento.
- La **grama pequeña no** hace sombra: son miles de matas, y el teléfono se calentaría más.
- El terreno tampoco proyecta sombra, por la misma razón.

### 4. Viento
- Todos los **árboles, arbustos y la grama se mueven con el viento**.
- Hay ráfagas que cruzan el paisaje como olas.
- Cada planta se mece a su ritmo, más en la punta que en la base.
- Las hojas tiemblan un poco.
- Los pinos son más duros, los árboles de hoja se mueven más y la grama es la que más se dobla.
- Se calcula en la tarjeta gráfica y casi no gasta.

## Pruebas (hechas, todas pasaron)
| Prueba | Resultado |
|---|---|
| Mundo (`--worldtest`) | **58 de 58 OK** |
| Manejo (`--drivetest`) | **197 de 197 OK** |
| Capturas del mundo | Sin errores de shader |

Las 4 pruebas nuevas del mundo comprueban:
- que ninguna carretera termina en la nada y que la red es una sola;
- que la sombra del sol tiene 2 zonas, llega a 90 m y se desvanece;
- que todos los niveles de árboles y arbustos hacen sombra y la grama no;
- que todos los materiales de plantas tienen viento.

Los recorridos de manejo por el mundo siguen pasando con las carreteras nuevas:
- por la autopista A1;
- hasta Zermatt (ahora por la carretera nueva S43);
- hasta Geristein.

## Archivos
- `tools/swiss_map/build_swiss_map.py`: las uniones nuevas (LINKS) y su búsqueda de camino.
- `data/swiss_map/`: mapa, alturas y colores regenerados.
- `docs/swiss_map/`: dibujo del trazado y de las alturas, actualizados.
- `materials/world/foliage.gdshaderinc` y `scripts/world/master_sector/veg_library.gd`: el viento.
- `scripts/world/master_sector/master_vegetation.gd`: las sombras de árboles y arbustos.
- `scripts/world/world_drive.gd`: la sombra del sol a 90 m y la resolución del celular.
- `scripts/world/swiss_world_test.gd`: las pruebas nuevas.

## Capturas
- `capturas_2026-12-08e/01_mapa_grande.jpg`: el mapa grande con las carreteras.
- `capturas_2026-12-08e/02_salida.jpg`: la salida por la A1.
- `capturas_2026-12-08e/03_arboles_sombra.jpg`: los árboles con sombra.

## Por favor, prueba en el Infinix GT30 Pro
- Si el celular se sigue calentando, puedo:
  - bajar la resolución al 66 %;
  - acortar las sombras a 60 m;
  - o poner una opción de "gráficos bajos" en el menú.
- Si ves los árboles moverse demasiado o muy poco, dime y ajusto la fuerza del viento.
