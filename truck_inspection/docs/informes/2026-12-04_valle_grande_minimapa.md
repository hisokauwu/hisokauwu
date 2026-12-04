# Informe – Vuelcos, mundo "Valle Grande", minimapa y optimización Android (2026-12-04)

Rama: `ccr-1eff2db8-f8t7ff` · Proyecto: `truck_inspection/` (Godot 4.5.1, Android ARM64)

## 1. Resumen
- Las 4 tareas están hechas:
  1. física de vuelco;
  2. mundo nuevo;
  3. minimapa;
  4. optimización.
- Todas las pruebas pasan, en el contenedor y en GitHub Actions:
  - **WORLDTEST 82/82**;
  - **DRIVETEST 140/140**.
- El APK ARM64 nuevo se compila en GitHub Actions solo después de que pasan las pruebas.
- **El rendimiento en el Infinix GT30 Pro NO se ha medido.** No tengo el teléfono. Los números de
  este informe vienen del contenedor Linux, que dibuja por software.
- No se reconstruyó nada desde cero. La conducción, los controles, el idioma y la arquitectura del
  mundo siguen igual.
  - El único archivo de conducción modificado es `truck_vehicle.gd`: es el arreglo de vuelco que
    pediste.
  - El CI falla si cambia cualquier otro archivo de conducción.

## 2. APK
Los enlaces del último commit (`326f9e2`) están en el mensaje del chat, porque la compilación
terminó después de escribir este archivo.

Compilación anterior ya terminada (commit `682c419`, con todo el mundo y el minimapa):
- Ejecución: https://github.com/hisokauwu/hisokauwu/actions/runs/47407481194 → **success**.
- Artefacto: `truck_drive_debug-arm64-682c4193ea0069c8ab90dbf130e1a40e83dc3b3d` (44 MB).
- Lo que comprobó el CI:
  - bake del terreno OK;
  - DRIVETEST 140/140 y WORLDTEST 82/82;
  - firma válida y `arm64-v8a`;
  - el APK contiene el minimapa y `data/regions/valle_grande_natural`;
  - el juego arranca en `world_drive.tscn`.

El commit `326f9e2` solo aligera la vegetación (además de documentación y capturas).

## 3. Lo que se hizo

### Tarea 1 – Vuelco (commit `38068d0`, de antes en esta misma sesión)
- **Problema:** con el camión de lado, las ruedas "empujaban" contra el suelo. El camión rebotaba,
  giraba sin parar o se levantaba solo.
- **Arreglos en `truck_vehicle.gd`:**
  - Un neumático solo carga peso si el suelo está "debajo" de él. Si el suelo forma más de ~70°
    con el eje de la rueda, no carga.
  - El amortiguador usa la velocidad real de compresión.
  - El tope de goma devuelve solo parte de la energía.
  - La barra estabilizadora actúa solo con las dos ruedas del eje en el suelo.
  - Placas finas en la cara exterior de cada rueda: el camión volcado se apoya en la cabina y en
    los flancos.
- **Recuperación (`truck_recovery.gd`):**
  - Cuando el camión está volcado y quieto aparece un botón.
  - Antes de actuar pide confirmación, con el juego en pausa.
  - "Cancelar" lo deja todo como estaba.
  - "Aceptar" lo pone derecho en el carril más cercano.
- **Pruebas:** 7 tipos de vuelco y 4 de recuperación. Todas OK.

### Tarea 2 – Mundo "Valle Grande" (nuevo, región por defecto)
- **Tamaño:** 5,6 × 5,6 km, siguiendo tu mapa grande.
- **Carreteras** (todas conectadas, todas recorridas por el piloto automático en las pruebas):

  | Carretera | Longitud | Qué tiene |
  |---|---|---|
  | Autopista en anillo | 10,9 km | 5 túneles (918 m en total), 7 puentes, guardarraíles, arcenes, marcas viales; pendiente máxima 9,7 % |
  | Central | 3,2 km | viaducto de 246 m sobre el río |
  | Pueblo | 0,9 km | pasa por la plaza de la iglesia |
  | Acceso | 1,9 km | lleva al parador de camiones |
  | Río | 1,8 km | puente de 182 m |
  | Industrial | 0,75 km | dos patios de carga |
  | Mirador | 1,4 km | curvas de herradura hasta 196 m de altura, 10,1 % |

  Además hay una **rotonda** (radio 30 m, sentido antihorario).
- **Paisaje:**
  - un río desde el lago del norte, con **cascada** y orillas de rocas;
  - **lago**;
  - pueblo con iglesia (torre y aguja), casas y plaza;
  - 3 granjas con campos de cultivo;
  - polígono industrial con naves, fábrica con chimeneas, silos, contenedores y camiones aparcados;
  - parador de camiones (punto de salida) con surtidores, tienda, farolas y plazas para camiones;
  - unos 66.000 árboles de 7 especies (abeto, pino, abedul y otras), más arbustos, rocas y hierba.
- **Túneles:** tubo con arco de hormigón, luces cada 12 m y bocas con muro.
  - Las paredes tienen colisión.
  - Las bocas están limpias: el terreno no tapa la carretera.
- **Errores encontrados por las pruebas y corregidos en esta parte:**
  1. **Bocas de túnel:** el terreno sobre el túnel "se salía" hasta 14 m fuera de la boca y
     levantaba la carretera hasta 4 m. Ahora el terreno elevado empieza en la boca. El hueco del
     terreno es tan ancho como los muros de la boca (`world_terrain.gd`).
  2. **Rotonda:** entre el borde curvo de la rotonda y las esquinas rectas de los cruces quedaba una
     ranura de 0,25–0,6 m. Las ruedas caían dentro y la carrocería tocaba.
     - Ahora las esquinas siguen el borde curvo y se rellena la boca (`road_builder.gd`).
     - Al borde de cada esquina se añadió una franja de grava a nivel.
  3. **Piloto automático de las pruebas, bajando el mirador:**
     - frena antes en bajadas fuertes;
     - en las horquillas se le permite usar el ancho del carril, como en los cruces.
- **Terreno precalculado:** `tools/bake_region.gd` genera `data/regions/*_natural.res`.
  - El CI lo genera antes de las pruebas y lo mete en el APK.
  - Construcción del mundo: unos 4,2 s en el contenedor.

### Tarea 3 – Minimapa circular (`world_minimap.gd`, `route_planner.gd`)
- **Posición:** arriba a la derecha, 145 px a 1280×720, escalado con la pantalla.
  - Se coloca solo en el hueco libre: no tapa ningún botón, ni el tablero, ni el reloj.
  - Se recoloca si cambias la disposición con el editor.
- **Aspecto:** marco metálico oscuro semitransparente.
- **Contenido (dibujado con los datos reales):**
  - terreno con bosques, campos, roca, nieve y relieve;
  - el lago y el río;
  - las zonas de aparcamiento;
  - cada carretera con su ancho real, puentes, túneles y la línea central discontinua al acercar.
- **El camión:** una flecha en el centro.
  - Modo "rumbo arriba" (el mapa gira) o "norte arriba".
  - La N marca el norte.
- **Ruta y destino:**
  - ruta roja al destino: parador, pueblo, polígono o mirador;
  - distancia restante abajo;
  - se recalcula si te sales de la ruta;
  - al llegar pasa al siguiente destino.
- **Táctil:**
  - tocar = zoom (220 / 450 / 900 m);
  - tocar la N = cambiar de modo;
  - mantener pulsado = siguiente destino.
- **Coste:** el mapa se dibuja una vez. Seguir al camión solo mueve y gira una capa. El marco se
  redibuja 20 veces por segundo y la ruta se revisa cada 2 s.
- **Funciona en tercera persona y en cabina.**

### Tarea 4 – Optimización Android
- Se añadió un desglose del coste de dibujo por capa y por tipo de vegetación (`--breakdownonly`).
- Lo más caro eran los árboles lejanos simplificados.
  - Ahora se ven hasta 1,5 km (antes 2 km); la niebla tapa el resto.
  - Los árboles detallados se ven hasta 400 m (antes 480 m).
- **Resultado en la vista más cargada:** de 821.000 a 726.000 primitivas. Solo la vegetación: de
  371.000 a 276.000.
- Lo que ya había y se mantiene:
  - sombras solo del sol y solo hasta 35 m del camión;
  - límite de 30 FPS con opción de 60 en el menú;
  - distancias de visibilidad en todo.
- **Sin medir en el teléfono** (ver punto 5).

## 4. Resultados de las pruebas (contenedor, `--fixed-fps 60`)
- `--worldtest`: **PASS 82/82** (95 s). Incluye:
  - colisión bajo todo el asfalto (unos 160.000 rayos);
  - carriles libres;
  - bocas de túnel;
  - caídas sobre puentes;
  - arranque en subida al 9,7 % y al 10,1 %;
  - frenada en bajada;
  - curvas;
  - **6 rutas con piloto automático** (27 km en total, todas las carreteras, túneles, puentes,
    rotonda y horquillas) sin salirse del carril, sin perder ruedas y sin tocar nada;
  - **6 pruebas del minimapa**:
    - posición en 7 formatos de pantalla, incluido el 2436×1080 del GT30 Pro;
    - camión centrado (error 0,00 px) y rumbo correcto (0,00°);
    - ruta desde el camión hasta el destino;
    - ruta a los 4 destinos;
    - la distancia baja al avanzar;
  - 11 pruebas de vuelco y recuperación.
- `--drivetest`: **PASS 140/140** (sin cambios).
- Capturas: 30 imágenes en `docs/screenshots/world_grande/`, más `render_stats.log`.
  - `m01…m02`: minimapa a pantalla completa y recortes ×2 en cada zoom y en norte arriba.
  - `g02…g15`: parador, pueblo, iglesia, viaducto, túnel (boca y dentro), rotonda, polígono,
    horquillas, mirador, puentes, cascada, bosque.
  - `w20`: cabina. `w21`: noche.
  - `w30`: vista desde arriba. `w31`: vista general.
  - La de atardecer se quitó: salió casi de noche. Ya está corregida para la próxima pasada (17:30).

## 5. Rendimiento (contenedor con render por software, NO es el teléfono)
- Vista más cargada: unas 430 llamadas de dibujo y 726.000 primitivas (camión incluido).
- Construcción del mundo: 4,2 s en el contenedor. En el teléfono puede tardar más.
- **No puedo afirmar que vaya a 30 FPS en el GT30 Pro hasta que lo pruebes.**

## 6. Archivos
- **Nuevos:**
  - `scripts/world/regions/region_valle_grande.gd`;
  - `scripts/world/world_minimap.gd`;
  - `scripts/world/route_planner.gd`;
  - `scripts/world/region_natural_cache.gd`;
  - `materials/world/waterfall.gdshader`;
  - `tools/bake_region.gd`;
  - `tools/region_probe.gd`;
  - `docs/screenshots/world_grande/`.
- **Modificados (solo del mundo):**
  - `world_region.gd`, `world_terrain.gd`, `road_builder.gd`, `road_path.gd`;
  - `vegetation_builder.gd`, `prop_meshes.gd`, `world_materials.gd`;
  - `region_definition.gd`, `region_registry.gd`, `region_valle_alto.gd`;
  - `world_drive.gd`, `world_test.gd`;
  - `materials/world/terrain.gdshader`, `.gitignore`.
- **CI:** `.github/workflows/godot-android-debug.yml`. Cambios:
  - paso de bake del terreno;
  - tiempo máximo de 60 min;
  - comprobación de los archivos nuevos dentro del APK.
- **Documentación:** `docs/WORLD.md`, `docs/HANDOFF.md`, este informe.
- **Tarea 1 (commit anterior):** `scripts/driving/truck_vehicle.gd`, `scripts/world/truck_recovery.gd`.

## 7. Commits
- `38068d0`: física de vuelco y botón de recuperación con confirmación.
- `682c419`: Valle Grande, túneles, cruces de la rotonda, caché del terreno, minimapa con rutas y pruebas.
- `326f9e2`: vegetación más ligera, desglose de coste, documentación y capturas.
- (este informe va en un commit aparte).

## 8. Pendiente
- **Probar en el Infinix GT30 Pro:**
  - FPS en tercera persona y en cabina;
  - temperatura;
  - tiempo de carga;
  - tacto del minimapa.
- Si en el teléfono no llega a 30 FPS, ajustes posibles:
  - menos árboles lejanos, o árboles lejanos a menos distancia;
  - sombras de árboles desactivadas;
  - celdas de vegetación más grandes.
- Mensajes del juego: el texto "Presiona ARRANQUE…" pasa por encima del minimapa unos segundos al
  empezar. El mensaje está en un archivo de conducción protegido, así que no lo toqué.
- Pendientes de antes: limpiaparabrisas sin animar y medidor de combustible solo decorativo.

## 9. Qué hacer tú
1. Descarga el artefacto del último run (enlace en el chat) e instálalo en el GT30 Pro.
2. Toca el reloj de arriba dos veces para ver FPS, llamadas de dibujo y triángulos.
3. Conduce:
   - por los túneles;
   - por la rotonda;
   - subiendo al mirador.
4. Prueba el minimapa: tocar (zoom), tocar la N, mantener pulsado.
5. Mándame los FPS y cualquier cosa rara (capturas si puedes).

## 10. Mensaje listo para copiar
```
Instalé el APK del commit 326f9e2 en el Infinix GT30 Pro.
FPS en tercera persona: __ / en cabina: __ / en el pueblo: __ / en el bosque del norte: __
Tiempo de carga del mundo: __ s. ¿Se calienta?: __
Minimapa (zoom, N, cambiar destino): __
Problemas encontrados: __
Sigue con lo siguiente sin reconstruir nada ni tocar la física ni los controles que funcionan:
si no llega a 30 FPS, optimiza primero la vegetación lejana y las sombras; enséñame pruebas y
el APK nuevo de GitHub Actions.
```
