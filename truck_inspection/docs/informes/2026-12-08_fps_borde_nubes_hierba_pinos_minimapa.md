# Informe: FPS, borde verde, nubes, hierba, árboles, zonas de pinos y minimapa (8 de diciembre de 2026)

## Qué pediste
1. En algunas partes los FPS bajan mucho (15–16 en los bosques).
2. El borde verde que sale por fuera de la carretera se ve feo.
3. No se veían las sombras de las nubes.
4. La hierba debe aparecer desde más lejos.
5. Los árboles se ven poco realistas por la iluminación: usar un filtro más realista.
6. Los pinos no deben estar mezclados con los otros árboles: hacer zonas de pinos.
7. Al tocar el minimapa se debe abrir el mapa de rutas.

## Qué hice

### 1. FPS en los bosques
- **La causa más probable:** cada árbol a menos de 90 m se dibuja dos veces, una para verlo y otra para su sombra. En un bosque son muchísimos.
- **Lo que cambié (solo en el celular):**
  - Las sombras llegan a **60 m** (antes 90 m). Cerca del camión todo sigue con sombra.
  - Los arbustos y plantas lejanos ya no hacen sombra. Los cercanos sí.
  - La imagen se dibuja al **70 %** del tamaño de la pantalla (antes 75 %) y FSR la agranda.
- **Importante:** aquí no puedo medir los FPS de tu Infinix. No sé cuánto sube. Por favor, mira el número de FPS en el mismo bosque y dime.

### 2. El borde verde de la carretera
- **La causa:** a cada lado del asfalto hay una franja de tierra que une la carretera con el terreno. Esa franja tenía un tono de "orilla mojada" que la hacía más oscura y de otro verde, y por eso se veía como una banda.
- **El arreglo:** quité ese tono. Ahora la franja tiene el mismo color que el terreno de al lado y solo un poco de tierra junto al asfalto.
- Captura: `01_borde_carretera.jpg`.

### 3. Sombras de las nubes
- Antes eran manchas pequeñas y suaves, por eso casi no se notaban.
- Ahora son **manchas grandes, de 1 a 2 km**, como nubes de verdad, con bordes suaves.
- Oscurecen un **42 %** (antes 36 %).
- Se ven mejor desde lo alto o mirando las montañas: pasan despacio por el valle.
- Al atardecer se desvanecen, y de noche no hay.
- Captura: `02_sombras_nubes.jpg` (las zonas oscuras en las laderas).

### 4. La hierba aparece desde más lejos
- La hierba se ve ahora hasta **78 m** (antes 55 m) y aparece del todo desde 72 m.

### 5. Árboles más realistas: luz y filtro
- **Copas redondas:** antes cada hoja se iluminaba sola, como una tarjeta plana. Ahora la luz cae sobre el árbol como si la copa fuera una bola: el lado del sol es claro y el otro lado y el interior quedan en sombra.
- **Filtro realista (AgX):** cambié el filtro de color de la imagen por uno parecido a una cámara de verdad:
  - el cielo y las hojas al sol ya no se ponen blanco-amarillos;
  - un poco más de contraste (+8 %);
  - colores un poco menos chillones (−10 %).
- Capturas: `03_zona_de_pinos.jpg` y `04_zona_arboles_de_hoja.jpg`.

### 6. Zonas de pinos separadas
- Antes los pinos y los árboles de hoja se mezclaban en el mismo bosque.
- Ahora el mapa está dividido en **zonas grandes, de 3 a 6 km**:
  - zonas de **pinos** (96 % pinos);
  - zonas de **árboles de hoja** (solo 4 % pinos).
- Por encima de **1 500 m** solo hay pinos, como en los Alpes.
- Las orillas de los ríos tienen los árboles de su zona. Los parques de los pueblos son de árboles de hoja.
- Medido en todo el recorrido de la prueba, en cuadros de 1 km con bosque:
  - 35 cuadros de pinos;
  - 73 de árboles de hoja;
  - 30 mezclados. Son los cuadros donde se tocan dos zonas; antes eran 65.
- Captura: `06_pinos_junto_a_arboles_de_hoja.jpg` (el bosque oscuro de pinos al lado de una zona de hoja).

### 7. El minimapa abre el mapa de rutas
- Al tocar el minimapa se abre ahora el **Mapa de rutas**: el mismo mapa transparente con los nombres de las carreteras y de los pueblos.
- Captura: `05_minimapa_abre_rutas.jpg`.

## Pruebas
| Prueba | Resultado |
|---|---|
| Mundo (`--worldtest`) | **67 de 67 OK** |
| Manejo (`--drivetest`) | **197 de 197 OK** |
| Capturas del mundo | Sin errores de shader |

Pruebas nuevas o cambiadas:
- **Sombras:** los arbustos y plantas lejanos no hacen sombra.
- **Zonas:** hay zonas de solo pinos y zonas de solo árboles de hoja, y los cuadros mezclados son menos de un tercio.
- **Minimapa:** al tocarlo se abre el mapa de rutas.
- **Imagen:** las copas son redondas, el filtro es AgX, y la hierba llega a 78 m.
- **Nubes:** hay sombra de nubes de día y no de noche.

## Archivos
- `scripts/world/road_builder.gd`: el color de la franja junto a la carretera.
- `materials/world/cloud_shadow.gdshaderinc` y `scripts/world/time_of_day.gd`: las nubes grandes.
- `scripts/world/master_sector/master_vegetation.gd`: las zonas de pinos, el alcance de la hierba y las sombras de los arbustos.
- `scripts/world/master_sector/veg_library.gd`, `materials/world/foliage.gdshaderinc` y `foliage_cut.gdshader`: la luz de las copas.
- `scripts/world/world_drive.gd`: las sombras y la resolución en el celular, y el filtro AgX.
- `scripts/world/world_full_map.gd`: el minimapa abre el mapa de rutas.
- `scripts/world/swiss_world_test.gd`: las pruebas.

## Capturas (`capturas_2026-12-08g/`)
- `01_borde_carretera.jpg`: la autopista sin la banda verde.
- `02_sombras_nubes.jpg`: las sombras de nubes sobre las laderas.
- `03_zona_de_pinos.jpg`: una zona de pinos (Zermatt).
- `04_zona_arboles_de_hoja.jpg`: una zona de árboles de hoja (Andermatt), con la luz y el filtro nuevos.
- `05_minimapa_abre_rutas.jpg`: el mapa de rutas que se abre al tocar el minimapa.
- `06_pinos_junto_a_arboles_de_hoja.jpg`: el paso de la Furka, donde una zona de pinos toca una de hoja.

Nota: las capturas se hacen en una computadora sin tarjeta gráfica, así que el número de FPS que se ve en ellas (15) no dice nada del celular.

## Por favor, prueba en el Infinix GT30 Pro
- Ve al bosque donde bajaba a 15–16 FPS y dime cuántos FPS ves ahora.
- Si las nubes se ven muy fuertes o muy suaves, dime y ajusto el número (ahora 42 %).
- Si la imagen se ve muy oscura o muy clara con el filtro nuevo, puedo cambiar la exposición (ahora 1,15).
