# Informe – Fase "Mundo y carreteras" (2026-12-04)

Rama: `ccr-1eff2db8-f8t7ff` · Proyecto: `truck_inspection/` (Godot 4.5.1, Android ARM64)

## 1. Resumen
- La fase "Mundo y carreteras" está terminada y el APK ARM64 nuevo está compilado.
- Todas las pruebas pasan, en el contenedor Linux y en GitHub Actions.
- **El rendimiento en Android NO se ha medido todavía en ningún teléfono.** Falta probarlo en el Infinix GT30 Pro.

## 2. APK
- Ejecución de GitHub Actions: https://github.com/hisokauwu/hisokauwu/actions/runs/47389929380 (resultado: success)
- Artefacto: `truck_drive_debug-arm64-e238aebbff67c04f7057f448815c06b6e7f68d53` (unos 38 MB)
- Abre directamente el mapa "Valle Alto" con el camión y los controles de siempre.
- Lo que comprobó el CI:
  - firma válida;
  - `native-code: 'arm64-v8a'`;
  - primera escena cargada `world_drive.tscn`;
  - el registro muestra "WORLD: built valle_alto in 2800 ms".
- El commit `f369ecc` (solo documentación y capturas) lanza otra compilación con el mismo contenido de juego.

## 3. Lo que se hizo en esta sesión
1. **Pruebas automáticas del mundo** (`scripts/world/world_test.gd`, opción `--worldtest`):
   - **Colisión:** rayos por toda la superficie asfaltada, incluidas las uniones entre tramos y el área de descanso.
   - **Caídas desde 0,5 m:** sobre uniones de tramos y sobre los 4 puentes.
   - **Arranque en subida:** en la pendiente máxima de la autopista y de la secundaria.
   - **Frenada en bajada:** desde 60 km/h, y después el freno de estacionamiento.
   - **Curva más cerrada:** a 40, 60 y 80 km/h.
   - **Recorrido de 17 km con piloto automático:** área de descanso → cruce 1 → vuelta completa a la autopista → cruce 2 → caserío.
2. **Errores encontrados por las pruebas y corregidos:**
   - El terreno asomaba 11 cm sobre el inicio del viaducto. Ahora el terreno queda siempre al menos 2,2 m por debajo de los puentes (`world_terrain.gd`).
   - Las farolas no tenían colisión. Ahora la tienen (`structure_builder.gd`).
3. **Optimización para el móvil:**
   - Árboles de hoja ancha: de 252 a 132 triángulos. Arbustos: de 80 a 20.
   - Vegetación detallada visible hasta 480 m (antes 560 m).
   - Rocas: de 31.000 a 19.000.
   - Resultado: la vegetación en pantalla bajó de 357.000 a 205.000 primitivas.
4. **Capturas:**
   - Se corrigió la vista general (la niebla la tapaba).
   - Se añadió un desglose de primitivas por capa del mundo.
5. **Escena de inicio:** `project.godot` ahora arranca en `res://scenes/world_drive.tscn`. Es el único cambio en ese archivo.
6. **CI** (`.github/workflows/godot-android-debug.yml`):
   - se ejecuta también en esta rama;
   - comprueba que el juego de conducción no cambió desde `6dda37d`;
   - ejecuta las pruebas del mundo antes de exportar;
   - verifica que la escena inicial es la del mundo.
7. **Documentación:**
   - `docs/WORLD.md` (arquitectura completa);
   - `HANDOFF.md` actualizado;
   - capturas en `docs/screenshots/world/`.

## 4. Resultados de las pruebas
| Prueba | Resultado |
|---|---|
| Juego de conducción sin modificar desde `6dda37d` | ✅ |
| Pruebas existentes del camión (`--drivetest`) | ✅ 140/140 |
| Pruebas del mundo (`--worldtest`) | ✅ 24/24 |

Detalles:
- **Colisión:**
  - Autopista: 63.315 rayos, 0 fallos, error máximo 2 mm.
  - Secundaria: 18.120 rayos, 0 fallos, error máximo 4 mm.
  - Área de descanso: 3.500 rayos, plana.
- **Caídas:** 7 de 7 aterrizan y quedan apoyadas en la carretera.
- **Subidas:**
  - Autopista al 8,6 %: no retrocede, llega a 20 km/h en 2,8 s.
  - Secundaria al 9,2 %: no retrocede, llega a 20 km/h en 2,9 s.
- **Bajada al 8,6 %:**
  - Frena de 60 km/h a 0 en 22,1 m.
  - El freno de estacionamiento lo sujeta (se mueve 0,037 m).
- **Curva R 220 m:** desvío máximo del carril de 0,08 / 0,15 / 0,31 m a 40 / 60 / 80 km/h. Las 4 ruedas siempre apoyadas.
- **Recorrido de 17 km:**
  - Desvío máximo: autopista 0,17 m, secundaria 0,29 m, giros en cruces 0,52 m, área de descanso 0,45 m.
  - Ningún momento sin todas las ruedas en el suelo y ningún choque.
  - Inclinación lateral máxima 2,7°.

## 5. Rendimiento (contenedor Linux con render por software, NO es el teléfono)
- El mundo tarda unos 2,6–2,8 s en generarse.
- Por vista, a 1280×720:
  - 139–293 llamadas de dibujo;
  - 0,37–0,56 millones de primitivas.
- Desglose en la vista de la autopista:

  | Capa | Primitivas |
  |---|---|
  | Vegetación | 205k |
  | Terreno | 60k |
  | Carreteras | 19k |
  | Edificios | 15k |
  | Camión + interfaz + cielo (no es el mundo) | unos 190k |
- Los "30 FPS" que aparecen en las capturas son un ajuste fijo de la prueba, no una medición.

## 6. Archivos
- **Nuevos:**
  - `scenes/world_drive.tscn`;
  - 19 scripts en `scripts/world/`;
  - 9 shaders en `materials/world/`;
  - `docs/WORLD.md`;
  - `docs/screenshots/world/*`;
  - este informe.
- **Modificados:**
  - `project.godot` (solo la escena de inicio);
  - el workflow de CI;
  - `HANDOFF.md`.
- **Sin tocar:** `driving.tscn`, `scripts/driving/*`, los recursos y `export_presets.cfg`.
  - La única adición ahí es `i18n.gd.uid`, generado por Godot.

## 7. Commits
| Commit | Contenido |
|---|---|
| `4df1212` | Pasada de capturas |
| `e89b940` | Pruebas del mundo; terreno bajo los puentes; colisión de farolas |
| `e238aeb` | Escena de inicio = mundo; vegetación más ligera; CI con pruebas del mundo (**este es el APK**) |
| `f369ecc` | Documentación, capturas, handoff |
| (siguiente) | Este informe |

## 8. Pendiente
- Medir en el GT30 Pro: tiempo de carga, FPS, peor tiempo de fotograma, triángulos y RAM, en tres sitios: el área de descanso, el bosque de la subida y el viaducto.
- Pendientes de las carreteras:
  - La autopista llega al 8,6 % (el límite diseñado era 6,5 %) y la secundaria al 9,2 %.
  - Bajar el límite alargaba el viaducto hasta 1 km, así que se dejó así; está documentado y probado.
- Aspecto:
  - los edificios del área de descanso son cajas simples;
  - el texto de los carteles se ve pequeño;
  - la vista general no tiene color de cielo.

## 9. Qué hacer tú
1. Descarga el APK desde el enlace de la sección 2 e instálalo.
2. Cronometra la pantalla de carga.
3. Toca el reloj de arriba al centro para que aparezcan los datos de rendimiento.
4. Anota los datos en los tres sitios de la sección 8.

## 10. Mensaje listo para copiar
> Continúa desde HANDOFF.md en la rama `ccr-1eff2db8-f8t7ff`. Mis mediciones en el GT30 Pro: carga ___ s; área de descanso ___ FPS / ___ ms / ___ triángulos / ___ MB; bosque ___; viaducto ___. Ajusta el rendimiento sin tocar los sistemas de conducción y mantén WORLDTEST y DRIVETEST pasando.
