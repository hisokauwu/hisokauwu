# Informe: carreteras, agua y puentes sacados de tus dibujos (19-12-2026)

Tu petición, con las tres copias del mapa que marcaste:
«Los rojos son carretera y los verdes son carreteras de tierra, identifica las aguas, ahí te las
marqué en azul, identifica los puentes y las carreteras flotantes, lo marqué en amarillo, solo
identifica y créalo, no lo hagas exacto a como te lo marqué porque está irregular, guíate con el
mapa original».

Datos, capturas y registros: `datos_2026-12-19_mapa_dibujo/`.

## 1. Qué se ha hecho

### Tus dibujos
- Las tres imágenes se guardan sin tocar en `source_originals/alpine_map/`:
  - `marcas_carreteras.jpg` (rojo y verde);
  - `marcas_agua.jpg` (azul);
  - `marcas_puentes.jpg` (amarillo).
- Una herramienta nueva (`tools/alpine_map/drawing.py`) lee cada color comparando tu copia con el
  mapa original:
  1. reduce cada trazo a una línea central;
  2. cierra los pequeños huecos del dibujo a mano;
  3. encuentra los cruces y los finales;
  4. quita los trocitos sueltos.
- Como pediste, **no copio tu trazo exacto**. Tu dibujo dice por dónde va cada carretera, y la
  carretera final sigue la carretera pintada en el mapa original cerca de tu línea. Así quedan
  curvas suaves y en su sitio.

### Carreteras (rojo y verde)
- **66 carreteras, unos 666 km:**
  - autopista: 256 km;
  - principal: 341 km;
  - secundaria: 11 km;
  - de tierra: 58 km.
- **Cómo decido el tipo:**
  - un trazo rojo que va casi todo por las bandas grises anchas del mapa es **autopista**;
  - un trazo rojo largo es **carretera principal**;
  - un trazo rojo corto es **secundaria**;
  - un trazo verde es **camino de tierra**.
- **Camino de tierra (tipo nuevo):**
  - carriles de 3,5 m, sin arcén ni postes;
  - color de grava;
  - 40 km/h;
  - con su propio color en el minimapa y en el mapa grande, y en la leyenda.

### Puentes y carreteras elevadas (amarillo)
- Donde marcaste en amarillo, y en **todos** los sitios donde una autopista cruza otra carretera,
  las carreteras **no se cruzan a nivel**: una pasa por encima de la otra, con 8 m libres debajo.
  Hay 3 pasos elevados.
  - Lo de las autopistas lo añadí porque, en la primera prueba, el camión chocó con los
    guardarraíles en un cruce a nivel de la autopista cerca de Edelbach.
- Los puentes se ponen donde una carretera cruza el agua, un valle o una zona amarilla.
  - Hay 34 puentes en total.
  - 3 cruzan agua.
  - Uno lleva el agua animada debajo.

### Agua (azul)
- Tus contornos azules deciden qué agua del mapa original es agua de verdad (lagos y ríos).
- Donde dibujaste un trazo azul estrecho, se añade un río.

### Otros ajustes
- **Cruces:** las carreteras que salen de un mismo cruce y se cruzaban entre sí se han
  desenredado.
- **Cruces mal colocados:**
  - en 17 cruces, el punto donde se unían las carreteras quedaba de 64 a 224 m desplazado del
    sitio donde se juntan en tu dibujo;
  - las carreteras salían de él una encima de otra y luego se separaban. Por ejemplo, en R019 la
    autopista recta A13–A11 hacía un giro en U, y el camión de prueba chocó con el guardarraíl;
  - la herramienta ahora mueve el cruce al punto donde las carreteras de verdad se separan y quita
    los trozos que iban encima;
  - en 3 sitios donde eso no basta, la carretera menor sale con su propio cruce más adelante.
- **Talleres:** el acceso de cada taller queda al menos a 250 m de los cruces del mapa.
- **Salida:** el camión empieza en la autopista, junto a la gasolinera al este de Seeberg, en un
  tramo recto y llano.
- **Puerta de los talleres:** la rueda podía perder el suelo durante un instante justo en la junta
  entre el patio y el suelo de la nave. Ahora hay una franja bajo el umbral de cada puerta (2 mm
  más alta, tapada por la rejilla del desagüe) y la rueda siempre pisa suelo.

### Lo que ha desaparecido (porque no estaba en tus dibujos)
- **Túneles:** no dibujaste ninguno, así que ya no hay túneles.
- **Gasolineras:** `fuel_01` y `fuel_02` se han quitado porque no tienen ninguna carretera tuya a
  menos de 2,6 km. Quedan 11.
- **Presas:** las dos presas siguen, con la carretera que dibujaste por encima.
- **Pueblos, talleres y zonas de construcción:** los 6 pueblos, los 8 talleres y las 5 zonas de
  construcción siguen, todos unidos a la red.

## 2. Pruebas (en el PC)

| Prueba | Resultado |
|---|---|
| Mundo (red nueva) | 96/96 PASS |
| Taller (entrar al foso, abrir, comprar, salir) | 36/36 PASS |
| Garaje | 78/78 PASS |
| Frenada (179 frenadas: el número depende de los tramos del mapa) | 179/179 PASS |
| Curvas | 28/28 PASS |
| Física F | 27/27 PASS |
| Foso | 10/10 PASS |
| Guardado escribir / comprobar / unitario | 13/13, 13/13, 104/104 PASS |
| Vista | 89/89 PASS |
| Potencia | 69/69 PASS |
| Conducción | 200/200 PASS |

Conducción en el mapa, dentro de la prueba del mundo:
- desde la salida por la autopista;
- hasta Edelbach;
- hasta Matterfeld.

En los tres recorridos el camión llega, con las ruedas en el suelo y sin tocar nada con la
carrocería.

### Cambios en las pruebas (y por qué)
- **Mundo:**
  - acepta el camino de tierra (sin línea blanca de borde en la comprobación de líneas);
  - solo admite carreteras sin salida en las zonas de construcción;
  - pide al menos 15 puentes y al menos 1 sobre agua;
  - los recorridos van a Edelbach y Matterfeld por cualquier carretera asfaltada larga.
- **Curvas:**
  - la prueba elige una curva real del mapa de radio unos 60 m. Con la red nueva es un quiebro
    corto de una carretera principal.
  - A 120 km/h (casi el doble de lo seguro), el camión se sale, choca con el talud y **vuelca**.
  - Ya tumbado, se deslizaba de vuelta hacia el carril, y la prueba contaba ese deslizamiento
    como un trompo (47°).
  - El propio comentario de la prueba dice que el derrape se mide «en la carretera, no después
    de un choque». Ahora deja de medir en cuanto el camión está volcado.
  - Antes de volcar, el derrape trasero era de 3,6°: no hay trompo.
- **Taller:** escribe en el registro dónde pierde el suelo una rueda, si pasa.
- **Teletransporte (solo en la prueba con capturas):**
  - con el renderizado por software de las capturas, cada fotograma es muy lento, y la carga del
    teletransporte terminaba dentro de los 2 fotogramas que espera la prueba;
  - en ese momento el juego ya está en el último paso (corre de nuevo bajo el panel de carga) y la
    prueba exigía que siguiera en pausa;
  - ahora exige «mapa cerrado y panel de carga visible»;
  - en la prueba normal la carga se ve con el juego en pausa, como antes.

## 3. Lo que tienes que saber

- **Quiebros en algunas carreteras:**
  - en algunos tramos, la carretera tiene curvas cerradas donde el mapa original tiene un
    quiebro (por ejemplo, una curva de 59 m de radio en una carretera principal de 90 km/h);
  - la cantidad es parecida a la del mapa anterior: en autopista, el 10 % de las curvas baja de
    112 m (antes 115 m).
- **Carga:** en el PC, la preparación del mundo tarda 16,3 s (antes 22,9 s), y el juego está listo
  a los 25,4 s. En el móvil será más lento; no lo he medido.
- **FPS y temperatura:** no los he medido en tu Infinix. Todo lo de este informe es del PC.
- **Revísalo tú:**
  - el trazado sobre el mapa está en `datos_2026-12-19_mapa_dibujo/trazado_carreteras.jpg`;
  - si alguna carretera no va por donde querías, márcamela y la corrijo.
