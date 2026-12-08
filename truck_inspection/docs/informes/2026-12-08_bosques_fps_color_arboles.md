# Informe: FPS en los bosques y realismo de los árboles (8 de diciembre de 2026, segunda parte)

## Qué pediste
1. Encontrar por qué bajan los FPS en los bosques densos y arreglarlo sin bajar la calidad de todo el mundo.
2. Árboles más realistas: verde natural y fuerte, pinos verde oscuro, copas con volumen, sin verde amarillento.
3. Los árboles lejanos se ven pálidos y lavados: arreglarlo sin cambiar el color de todo el juego.
4. No tocar: el renderizador Mobile, la física, el volante, los frenos, el motor, los controles, la cámara, el HUD, el minimapa, las carreteras, los edificios, el clima ni el día y la noche.
5. Medir antes y después, pasar las pruebas y no decir que el Infinix va mejor sin probarlo en él.

## Primero medí (antes de cambiar nada)
Hice una prueba nueva, `--mtonly=forest_cost`:
- pone el camión en la carretera con más árboles del bosque de pinos más denso y del bosque de hoja más denso;
- usa la sombra del celular (60 m);
- cuenta lo que dibuja la tarjeta gráfica en la imagen y en el mapa de sombras.

**Lo que ya estaba bien** (no hacía falta cambiarlo):
- todos los árboles, arbustos y la hierba ya usan MultiMesh: una sola orden de dibujo por especie y nivel en cada cuarto alrededor del camión;
- ya hay 3 niveles de detalle (el modelo, una copia más ligera y una foto lejana), con un cambio suave entre ellos;
- los sectores ya se cargan y se liberan por detrás del camión.

**El problema encontrado: la sombra.**
- Un MultiMesh que hace sombra manda **todos** sus árboles al mapa de sombras. La sombra solo llega a 60 m, pero se mandaban también:
  - los árboles de hoja con el modelo completo (de 7 000 a 42 000 triángulos cada uno);
  - las copias ligeras hasta 110 m (árboles de hoja) y 260 m (pinos);
  - todo eso dos veces, porque la sombra tiene dos zonas.
- En el bosque de hoja, la sombra costaba **más que la imagen misma**:

| Bosque de hoja, por cuadro | Imagen | Sombra |
|---|---|---|
| Triángulos | 3,19 millones | **5,57 millones** |
| Objetos dibujados | 273 | 104 |

| Bosque de pinos, por cuadro | Imagen | Sombra |
|---|---|---|
| Triángulos | 0,77 millones | **0,94 millones** |

## Qué cambié

### 1. Sombras: un nivel solo para la sombra
- Los árboles que ve la cámara **ya no hacen sombra**.
- La sombra la hace un nivel aparte, que no se ve en la imagen:
  - usa la copia ligera del árbol, con la misma forma de copa y tronco y menos hojas;
  - solo incluye los árboles a menos de **70 m** del camión (la sombra de 60 m + 10 m);
  - se mueve con el mismo viento, así que la sombra se mece con el árbol.
- Los árboles cercanos se ven **igual de detallados que antes**. No cambié ninguna distancia de detalle.
- La sombra sigue en 60 m y la resolución en 70 %, como pediste.

| Por cuadro, sombra | Antes | Después |
|---|---|---|
| Bosque de hoja: triángulos | 5,57 millones | **1,56 millones (−72 %)** |
| Bosque de hoja: objetos | 104 | 69 |
| Bosque de pinos: triángulos | 0,94 millones | **0,39 millones (−59 %)** |
| Bosque de pinos: objetos | 50 | 37 |

- En total (imagen + sombra), el bosque de hoja pasa de **8,8 a 4,7 millones** de triángulos por cuadro. El de pinos pasa de **1,7 a 1,2 millones**.
- En mi computadora (sin tarjeta gráfica, todo por procesador) el cuadro del bosque de hoja tarda **1 747 ms → 1 174 ms**. El de pinos tarda **639 ms → 559 ms**.
- **Esto no es el FPS del celular.** Solo dice que la tarjeta gráfica tiene mucho menos trabajo. **No lo he probado en el Infinix GT30 Pro.**

### 2. Árboles más realistas (colores medidos en las texturas)
| Especie | Antes | Después |
|---|---|---|
| Pinos | tono 101°, brillo 0,33 | **tono 113°, brillo 0,30**: verde oscuro azulado, como un abeto |
| Árboles de hoja | tono 93–98° (algo amarillento) | **tono 99–104°**: verde natural |
| Arbusto | tono 85° (amarillento) | **tono 91°** |
| Planta amarilla y planta pequeña | sin cambio | sin cambio (la amarilla es así a propósito) |

- Cada especie usa su propia textura, así que las diferencias entre especies se mantienen.
- **Copas con más volumen:** el lado de sombra es más oscuro (luz envolvente 0,35 → 0,25) y las hojas siguen más la forma redonda de la copa (0,55 → 0,7). Se ve un lado iluminado y un lado en sombra.
- No subí la saturación: no hay verde neón.

### 3. Árboles lejanos menos pálidos
- **La causa:** la niebla del juego pone un gris azulado claro sobre todo lo lejano. Sobre un bosque oscuro, a 4–5 km tapaba más de la mitad del verde.
- **El arreglo:** las plantas (modelos, copias ligeras y fotos lejanas) calculan su propia niebla:
  - con el **mismo color** que la niebla del juego, que también cambia al atardecer y de noche;
  - pero con solo el **55 % de su densidad**.
- El terreno, las carreteras, el cielo y el filtro de color del juego **no cambian**.

| Bosque a varios km, medido en la captura | Antes | Después |
|---|---|---|
| Saturación (más lejos → más cerca) | 0,06 → 0,14 | **0,09 → 0,20** |
| Luminosidad del más lejano | 0,49 | **0,43** |

## Pruebas
| Prueba | Resultado |
|---|---|
| Mundo (`--worldtest`) | **68 de 68 OK** (una prueba nueva) |
| Manejo (`--drivetest`) | **197 de 197 OK** |
| Capturas con ventana | Sin errores de shader |

- Las pruebas del mundo incluyen las carreteras, los cruces, los puentes, los túneles, los lugares, la noche y los niveles de detalle de los árboles. En esta última, cada árbol suma siempre un árbol entero entre sus niveles: nunca falta y nunca está dos veces.
- Pruebas nuevas o cambiadas:
  - **Sombras:** ningún nivel visible hace sombra. Cada especie de árbol, arbusto y planta (12) tiene su nivel de sombra, y llega a la distancia de la sombra + 10 m.
  - **Árboles lejanos:** las 80 materiales de plantas tienen el color y la densidad de la niebla del juego, y usan solo una parte.
- **Costo de cargar los árboles mientras manejas** (en el hilo principal): 3,5 ms → 2,3 ms. Los saltos de lugar (teletransporte) suben de 4,0 a 6,4 ms, por debajo del límite de 12 ms.
- **Lo que no pude comprobar aquí:** el parpadeo o la aparición de árboles se ve en movimiento, no en fotos. Las pruebas de los niveles pasan. El nivel de sombra aparece y desaparece suave a 70 m, donde la sombra ya se ha desvanecido. Por favor, míralo al manejar.

## Archivos cambiados y por qué
- `scripts/world/master_sector/veg_library.gd`: el nivel de sombra de cada especie, su alcance, la niebla de las plantas (`set_fog`), los colores nuevos de las hojas (`LEAF_TINT`) y la copa más redonda (`CROWN_ROUND`).
- `scripts/world/master_sector/master_vegetation.gd`: dibuja el nivel de sombra (solo sombra) y quita la sombra de los niveles visibles.
- `scripts/world/world_drive.gd`: el alcance de la sombra de las plantas sigue a la sombra del sol (+10 m).
- `scripts/world/time_of_day.gd`: pasa el color y la densidad de la niebla a las plantas.
- `materials/world/veg_fog.gdshaderinc` (nuevo): la niebla de las plantas.
- `materials/world/foliage.gdshaderinc`, `foliage_cut.gdshader`, `foliage_opaque.gdshader` y `veg_impostor.gdshader`: usan esa niebla. El lado de sombra de la copa es más oscuro.
- `scripts/world/swiss_world_test.gd`: la medición `forest_cost`, la prueba de sombras y la prueba de árboles lejanos.

No toqué: la física, los controles, el motor, la cámara, el HUD, el minimapa, las carreteras, los edificios, el clima, el día y la noche, ni las escenas.

## Capturas (`capturas_2026-12-08h/`)
- `01_bosque_lejano_antes_despues.jpg` y `02_bosque_lejano_bajo_antes_despues.jpg`: los bosques lejanos, más verdes y menos lavados.
- `03_cabina_bosque_antes_despues.jpg`: desde la cabina, en el bosque de hoja.
- `04_sombras_siguen_antes_despues.jpg`: las sombras de los árboles siguen ahí con el nivel de sombra.
- `05_arbol_de_hoja_cerca.jpg`: un árbol de hoja de cerca, con lado iluminado y lado en sombra.
- `06_pinos_cerca.jpg`: pinos de cerca, verde oscuro.

El número de FPS que sale en las capturas (15) es de mi computadora sin tarjeta gráfica. No dice nada del celular.

## Por favor, prueba en el Infinix GT30 Pro
- Ve al bosque donde bajaba a 15–16 FPS y dime cuántos FPS ves ahora.
- Si quieres más FPS todavía: lo siguiente más caro son los árboles de hoja con todo su detalle hasta 40 m. Se puede bajar a 30 m, pero se notaría un poco el cambio de detalle cerca del camión. No lo cambié porque pediste conservar el detalle cerca.
- Si los pinos se ven muy oscuros o los bosques lejanos demasiado verdes, dime y ajusto los números.
