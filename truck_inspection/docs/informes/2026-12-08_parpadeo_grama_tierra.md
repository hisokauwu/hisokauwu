# Informe del 8 de diciembre de 2026 (tercera parte): parpadeo de árboles, tu grama y tu tierra

## 1. El parpadeo de árboles y maleza: encontré la causa
- Revisé tu video cuadro por cuadro. Se ven matas de hierba que aparecen **un solo cuadro sobre el asfalto** y desaparecen.
- **Causa:** mientras manejas, el juego suaviza el movimiento entre los pasos de la física (para que el camión se vea fluido). Godot también aplicaba ese suavizado a la vegetación.
  - Cuando se actualiza la lista de plantas alrededor del camión, una misma posición de la lista pasa a ser otra planta.
  - Durante un cuadro, el juego dibujaba esa planta **a mitad de camino** entre la planta vieja y la nueva: en el asfalto, en el aire o en otro lugar. Eso es el parpadeo.
- **Arreglo:** la vegetación ya no se suaviza (nunca se mueve, así que no lo necesita). El camión y la cámara siguen suavizados igual que antes.
- Lo comprobé con una prueba pequeña en Godot: con el suavizado, un objeto que cambia de lugar pasa por posiciones intermedias; sin él, salta directo a su lugar.
- **Prueba nueva:** ninguna planta, mata de hierba ni árbol lejano se suaviza mientras manejas (156 grupos de vegetación revisados).

## 2. Brillo de los árboles y de la noche: devuelto a como estaba
- Me dijiste que eso ya estaba bien. Las hojas y los faros vuelven a estar **exactamente como en la versión anterior** a mi último cambio.

## 3. Tu grama (grass.glb)
- Ahora es la **única hierba del juego**. Reemplaza las 4 matas que había antes.
- Usé sus 3 modelos: la mata, la mata pequeña de otoño y el parche de césped (dividido en dos tipos según sus hojas).
- **Cómo se hizo:** tu modelo completo pesa hasta 55 000 triángulos por mata, demasiado para el teléfono.
  - Primero probé quitándole hojas, pero se veía ralo, con hojas sueltas.
  - Al final, el programa toma una **foto de tu modelo completo** y la pone en tarjetas cruzadas, como hacen muchos juegos de móvil. Así se ve tupida como tu modelo, con solo 6 a 54 triángulos por mata.
  - Aclaré un poco el color de la foto (tu modelo sale verde oliva oscuro) para que combine con el prado.
- Hay unas 1 400–1 800 matas alrededor del camión, hasta unos 48 m.
- Ninguna mata toca el asfalto. Una **prueba nueva** lo revisa: 1 427 matas, ninguna sobre la carretera.
- Capturas: `capturas_2026-12-08c/v06_hierba_parque.jpg` y `s01_salida_A1.jpg`.

## 4. Tu tierra (GroundDirtRocky020)
- Su color y su relieve se usan en el suelo:
  - las orillas de tierra de las carreteras;
  - el suelo bajo los bosques;
  - manchas de tierra gastada en los prados;
  - un poco de su grano dentro de la roca de la montaña.
- La textura se mezcla a dos tamaños para que no se note que se repite.
- Captura: `capturas_2026-12-08c/v01_suelo_bosque.jpg`.

## Pruebas
- **Mundo suizo:** 53 de 53 aprobadas, incluidas las 2 nuevas.
- **Conducción:** 197 de 197 aprobadas.
- No toqué la física del camión, los controles, el motor, el audio ni el tráfico.

## Créditos
- "Grass" de **Cosmic_dust** (CC BY 4.0) quedó anotado en `docs/CREDITS.md`.
- La textura de tierra no traía licencia en el archivo. Si es de Poliigon, se puede usar gratis en juegos, pero conviene confirmarlo.

## Lo que falta confirmar en tu teléfono
- Que ya no aparezcan plantas sobre el asfalto ni árboles que parpadeen.
- Cómo se ven la grama y la tierra en tu pantalla.
