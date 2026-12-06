# Sin edificios y con vegetación de tus modelos (6-12-2026)

## Qué pediste
1. Quitar todos los edificios del mapa (también en sectores no cargados) y sus modelos.
2. Usar solo tus 3 paquetes de vegetación: `pino.zip`, `plantas.zip`, `arboles.7z`.
3. Bosques grandes de pinos, bosques frondosos, bosques mixtos, ribera, laderas, cunetas, hierba y plantas.
4. Seguir el mapa maestro sin moverlo; nada sobre carreteras, puentes, túneles ni cruces.
5. Rendimiento para Android (MultiMesh, LOD, distancia, carga por sectores).
6. No tocar mapa, carreteras, camión, controles, cámaras, GPS, interfaz ni tráfico.

Tus respuestas: quitar los edificios del aeropuerto; mantener calles y accesos; zonas urbanas como parque abierto.
La pregunta de las regiones antiguas (Valle Grande / Valle Alto) quedó sin respuesta, así que **solo he cambiado el mapa maestro**. Las regiones antiguas siguen como estaban.

## 1. Edificios quitados
Se quitan en el código que crea cada sector, así que no aparecen en ningún sector, esté cargado o no.

- **Ciudades y pueblos**:
  - torres de "Low-poly City Buildings";
  - edificio de ladrillo "Realistic building";
  - manzana en L "City_building";
  - pisos, tiendas y oficinas hechos por código.
  - En la última prueba había unos 11 000 edificios en el recorrido, y ahora hay **0**.
- **Casas, naves industriales y granjas** (graneros).
- **Aeropuerto**:
  - terminal y 6 pasarelas;
  - torre de control;
  - 3 hangares;
  - parque de bomberos;
  - terminal de carga con muelles;
  - oficina y almacén;
  - 4 depósitos de combustible.
- **Archivos borrados**:
  - `assets/models/buildings/` (los 3 paquetes);
  - `building_models.gd`, `building_kit.gd`, `building_set.gd`;
  - `facade.gdshader`;
  - `tools/building_showcase.*`.

**Se mantiene**:
- carreteras, puentes, túneles, ríos, presa y terreno;
- calles de pueblo y accesos (ahora llegan a parcelas vacías);
- en el aeropuerto: pista, rodaje, plataformas, puestos, marcas, luces, aviones y aparcamientos.

## 2. Tus modelos de vegetación (inventario)
| Paquete | Autor (CC BY 4.0) | Lo que uso |
|---|---|---|
| `pinos.glb` ("Low Poly Trees Free") | Nicholas-3D | 3 pinos: pine_a, pine_b, pine_c |
| `realistic_trees_collection.glb` ("Realistic Trees Collection") | Jungle Jim | 6 árboles frondosos (3 grandes, 3 medianos) y 1 arbusto |
| `plantas.glb` ("Plants Scene Free!") | Nicholas-3D | 4 matas de hierba, planta pequeña y planta amarilla |

- No he descargado ni dibujado ningún modelo.
- De `plantas.glb` no uso las rocas ni el suelo.
- Los archivos GLB no se han cambiado. Solo varío tamaño, giro, una pequeña inclinación y la posición.
- Para que vaya bien en el móvil, la herramienta `tools/build_vegetation.gd` prepara 3 cosas de cada modelo:
  - el modelo tal cual, para cerca;
  - una copia más ligera, hecha con parte de sus propias hojas;
  - una foto del modelo, para lejos.
- Los créditos están en `docs/CREDITS.md` y en el `creditos.txt` de cada carpeta.

## 3. Cómo se reparte (siguiendo el mapa maestro)
El reparto se calcula cada 8 m del terreno, mirando lo que dice el mapa en ese punto: bosque, ciudad, campo, agua, altura, pendiente y carreteras.

- **Pinares**: más del 96 % pinos. También todo lo que está por encima de 620 m.
- **Bosques frondosos**: más del 96 % árboles de hoja.
- **Bosques mixtos**: mitad y mitad.
- Las regiones miden varios kilómetros, así que no todo es igual.
  - En la prueba salieron 25 zonas de 1 km solo de pinos, 54 solo frondosas y 133 mixtas.
- **Ribera**: árboles y arbustos junto a ríos y lagos (no en el mar).
- **Parques** en las zonas urbanas: hierba, arbustos y árboles sueltos, menos densos que un bosque.
- **Cunetas rurales**: setos de arbustos con huecos y algún árbol.
- **Campo abierto**: bosquetes, arbustos y plantas; casi nada en los campos de cultivo.
- **Hierba** alrededor del camión (55 m) y plantas pequeñas bajo los árboles.
- **Laderas**: hay árboles hasta unos 44° de pendiente; son menos al acercarse al límite de los árboles.

**Dónde no se pone nada**:
- árboles: a menos de 7 m de la carretera;
- arbustos: a menos de 4 m;
- zonas asfaltadas, aeródromo, agua, playas y canteras;
- solo hierba a menos de 35 m de zonas asfaltadas y a menos de 50 m del centro de un cruce, para que se vea el tráfico.

## 4. Rendimiento (Android)
- Un MultiMesh por especie y por nivel, unos 30 nodos para toda la vegetación cercana.
- Las fotos de lejos van en un nodo por cada kilómetro cuadrado.
- Distancias de cada nivel:
  - **pinos**: modelo hasta 70 m, copia ligera hasta 200 m, foto hasta 3,2 km;
  - **frondosos**: modelo hasta 22 m, copia ligera hasta 80 m, foto hasta 3,2 km;
  - más allá de 1,6 km se dibuja una de cada dos fotos.
- Cada árbol aparece en un solo nivel a la vez, sin saltos ni árboles dobles.
- La vegetación se carga y se libera con cada sector de 2 km. El cálculo va en otro hilo.
- Colisión de troncos: 160 cilindros que se colocan solo en los árboles a menos de 45 m del camión.

**Medido en el ordenador** (renderizador móvil, 1280×720):
| Medida | Resultado |
|---|---|
| Cálculo de un sector (otro hilo) | 0,3 s de media, máx. 0,5–0,7 s |
| Recolocar la vegetación al moverse (cada 12 m) | máx. 3,1 ms (prueba) / 8 ms (capturas) |
| Trabajo más largo en el hilo principal | 10,7 ms |
| Memoria | 476 MB (pico 659 MB) |
| Llamadas de dibujo por imagen | 160–380 |
| Triángulos por imagen | 0,3–1,9 millones (lo máximo, dentro de un bosque frondoso) |

## 5. Problemas encontrados y arreglados
1. **Hojas negras** en el renderizador móvil. El recorte de las hojas usaba un ajuste que, con la luz del cielo, las pintaba negras. Ahora uso otro método de recorte y las hojas se ven verdes (capturas v02 y v05).
2. **Árboles lejanos dobles**: las fotos de lejos se dibujaban también encima de los modelos de cerca. Ahora cada especie tiene su propia distancia de inicio.
3. **Fuga de memoria**: los sectores liberados no se borraban (pasaba de 425 a 898 MB). Ahora se borran y queda en 476 MB.
4. **Demasiados triángulos** en bosque frondoso: había 11 millones, ahora 1,9 millones, porque recorto los anillos árbol por árbol y acorté las distancias.
5. **Un árbol a 24 m de un cruce**: ahora hay una zona de 50 m con solo hierba alrededor de cada cruce.

## 6. Pruebas (en este ordenador, antes de subir)
| Prueba | Resultado |
|---|---|
| mastertest (mapa, carreteras, sin edificios, vegetación, aeropuerto, rendimiento) | **PASS, 35 de 35** |
| drivetest (conducción del camión) | **PASS, 197 de 197** |
| worldtest (mundo de prueba) | **PASS, 122 de 122** |

Las pruebas nuevas comprueban lo siguiente:
- No hay edificios en los sectores ni en el aeropuerto, y los paquetes y scripts de edificios ya no existen.
- Las calles y los accesos siguen: 1293 km de calles y 155 km de accesos en el recorrido.
- Solo se usan tus 3 paquetes: 16 especies, cada una con su copia ligera, y 10 fotos de lejos.
- Aparecen todos los tipos (pinar, frondoso, mixto, ribera, parque, cuneta y campo abierto) y todas las especies.
- Hay zonas de 1 km solo de pinos, solo frondosas y mixtas.
- En 187 013 plantas revisadas no hay **ninguna** sobre una carretera, el agua o el asfalto.
- No hay árboles a menos de 45 m de un cruce (el más cercano está a 57 m).
- Los troncos tienen colisión cerca del camión.

## 7. Capturas
Están en `docs/screenshots/vegetacion_2026-12-06/`:
- v01: pinar (suelo y desde el aire).
- v02: bosque frondoso.
- v03: bosque mixto.
- v04: ribera de un lago.
- v05: parque urbano.
- v06: cuneta rural.
- v07, v08: el camión en una carretera entre pinos (cámara de fuera y cabina).
- v09: hierba y plantas de cerca.
- v10: aeropuerto sin edificios.
- v11: paisaje lejano con las fotos de los árboles.

## 8. Archivos
- **Nuevos**:
  - `scripts/world/master_sector/veg_library.gd`, `veg_sector.gd`, `master_vegetation.gd`;
  - `town_layout.gd` (calles y accesos sin edificios);
  - `materials/world/foliage.gdshaderinc`, `foliage_cut.gdshader`, `foliage_opaque.gdshader`, `veg_impostor.gdshader`;
  - `tools/build_vegetation.gd`;
  - `data/vegetation/` (12 MB);
  - `assets/models/vegetation/` (tus paquetes).
- **Cambiados**:
  - `master_sector_region.gd`, `master_town_planner.gd`, `master_airport.gd`, `master_tile_terrain.gd`;
  - `master_sector_test.gd`.
- **Borrados**: los indicados en el punto 1.
- **Documentos**: `docs/CREDITS.md`, `docs/MASTER_MAP.md`, `docs/CHANGES.md`.
- **No tocado**:
  - escenas, física, F4, camión Scania, controles, cámaras, GPS, interfaz y tráfico;
  - `export_presets.cfg`, `project.godot`;
  - mapa, coordenadas y carreteras;
  - las regiones antiguas.

## 9. Problemas que quedan
1. **No lo he probado en el Infinix GT30 Pro**, solo en el ordenador con el renderizador móvil.
   - 1,9 millones de triángulos dentro de un bosque frondoso puede ser mucho para el móvil.
   - Si va lento, el primer ajuste es bajar las distancias de los árboles frondosos.
2. Los árboles frondosos de tu paquete pesan mucho: entre 7 000 y 42 000 triángulos cada uno.
   - Por eso el modelo completo solo se ve hasta 22 m.
   - Más lejos se usa la copia ligera, que tiene menos hojas.
3. En el interior de las curvas no hay una zona libre especial, solo los 7 m de la carretera. En curvas cerradas dentro del bosque se puede ver menos.
4. La foto de lejos de cada árbol se ve igual desde todos los lados. En las vistas aéreas se nota algo plana.
5. Los setos de cuneta son pocos (unos 2500 arbustos en el recorrido), porque casi todas las carreteras rurales pasan por bosque o por campo de cultivo.
6. Las parcelas de las zonas urbanas quedan vacías, con hierba y árboles de parque, y sus accesos llevan a esas parcelas.
7. Las regiones antiguas (Valle Grande / Valle Alto) no se han cambiado.

## Mensaje para copiar
> He quitado todos los edificios del mapa maestro, también los del aeropuerto, y he borrado los paquetes de edificios. Siguen las carreteras, los puentes, los túneles, las calles y los accesos. La vegetación usa solo mis 3 paquetes: 3 pinos, 6 árboles frondosos, 1 arbusto, 2 plantas y 4 hierbas. Hay pinares, bosques frondosos y mixtos grandes, ribera, parques, setos en las cunetas y hierba cerca del camión. No hay nada sobre las carreteras ni en los cruces. Pruebas: mastertest 35/35, drivetest 197/197 y worldtest 122/122. Falta probar el rendimiento en el Infinix GT30 Pro.

## CI (compilación en línea)
- Commit 09d2893: **éxito**. Las pruebas en línea han pasado y el APK está generado.
- Enlace: https://github.com/hisokauwu/hisokauwu/actions/runs/47603884347 (el APK está en "Artifacts").
