# HANDOFF – World and road system (phase W1, paused)

Written 2026-12-04, when the session was paused because of usage limits. **Read this file first in
the next session.**

## 0. Update 2026-12-04 (second session): steps 5.1 and 5.2 done

Branch `ccr-620a4a26-q949lo` (starts from `772d0af` on `ccr-1eff2db8-f8t7ff`).

- **5.1** `scenes/world_drive.tscn` + `scripts/world/world_drive.gd` (class `WorldDrive`), as planned
  in §5.1. User args: `--region=<id>`, `--worldreport` (build times and statistics, 3 s settle check,
  then quit), `--worldtest` (loads `scripts/world/world_test.gd` if it exists; until then prints
  `WORLDTEST: FAIL (no test script)` and exits 1).
  `godot --headless --path truck_inspection res://scenes/world_drive.tscn -- --worldreport`
- **5.2** Fixes:
  - 37 untyped `for x in [literal list]` loops broke type inference (`Cannot infer the type`): the
    loop variables are now typed (`for side: int in [-1, 1]`).
  - Grade limit: the cubic profile was up to 4/3 steeper than the key secants at crests and sags
    (8.7 % on the highway, 9.2 % on the secondary road). `_profile()` now measures the real grade
    and lowers the limit per interval until it holds (now 6.5 % / 8.6 %).
  - `HIGHWAY_POINTS[4]` (1050,650) → (1000,650) and `[5]` (1250,1150) → (1100,1150): the road ran
    up the massif flank (31 m cut, then an 812 m viaduct 20–27 m high straight down the fall line).
- Result: no script errors or warnings. Build ≈ 2.5 s on the container CPU (vegetation 1.1 s,
  natural terrain 0.6 s, terrain mesh 0.3 s). Highway 8.34 km, secondary 2.42 km.
  5 bridges on the highway (632 m): both Río Claro crossings (64 m, 156 m), a 276 m viaduct
  9–13 m high on the pass descent, and 92 m + 44 m over noise dips. Max fill off bridges 6.7 m,
  max cut 17.5 m. Guardrail 7.1 km (rule: fill > 2.5 m or outside curves < 320 m).
  Vegetation 22k trees, 8k bushes, 31k rocks, 66k grass in 1657 MultiMeshes (perf to check, §5.7).
  Truck at the spawn after 3 s: 4/4 wheels in contact, upright, 0 m/s.
  `DRIVETEST: PASS (140 checks, 0 failed)`; driving files unchanged since `6dda37d`.
- Next: §5.3 screenshots.

## 1. Where the project is

| | |
|---|---|
| Repository | `hisokauwu/hisokauwu` |
| Godot project | `truck_inspection/` (Godot **4.5.1**, Mobile renderer, Jolt physics) |
| Working branch | **`ccr-1eff2db8-f8t7ff`**. This is the world work. It starts from `6dda37d`. |
| Last driving-only commit | `6dda37d` on `claude/preserve-tire-wheel-physics-jnqsil`. This is the APK that works on the Infinix GT30 Pro: steering, 270° wheel, language, reverse while rolling. |
| Commit with this handoff | see `git log -1` on `ccr-1eff2db8-f8t7ff`. Its message starts with "World W1 (paused)". |
| Test device | Infinix GT30 Pro, Android 16, 12 GB RAM |

### Status in one sentence
About 3,000 lines of **new, untested world code** are committed. No existing file was modified, the
game still starts in the driving scene as before, and the existing driving test suite still passes.

## 2. What is protected / unchanged

- **No existing file was modified.** This covers `driving.tscn`, all `scripts/driving/*`, the
  truck physics, steering, controls, gearbox, reverse, `project.godot` and the CI workflow.
  - The only extra file is `scripts/driving/i18n.gd.uid`. Godot generated it during import; it
    holds metadata only and changes no behaviour.
- `project.godot` still has `run/main_scene="res://scenes/driving.tscn"`. The APK would still
  open the test track, not the new world. That change is deliberately left for later, once the
  world is tested.
- Checked in this session (Godot 4.5.1 headless, Linux container, with the new files present):
  - `godot --headless --path truck_inspection --import`: no SCRIPT ERROR or Parse Error
  - `godot --headless --path truck_inspection --fixed-fps 60 res://scenes/driving.tscn -- --drivetest` → **`DRIVETEST: PASS (140 checks, 0 failed)`**.
    The same result as the baseline before any world work.

## 3. What was built (new files only)

### Shaders – `truck_inspection/materials/world/`
| File | Purpose |
|---|---|
| `road.gdshader` | Asphalt plus painted markings computed from the UVs: centre line dashed or solid, edge lines, wheel tracks, wear, `wetness` uniform for future rain |
| `lot.gdshader` | Rest-area or parking asphalt with bay lines |
| `terrain.gdshader` | Grass in two tones, dirt (vertex colour r), rock on steep slopes, snow on peaks, wetness |
| `water.gdshader` | Opaque river with moving normals and a Fresnel rim (cheap on mobile) |
| `foliage.gdshader`, `grass.gdshader` | Vertex-coloured plants, wind sway, per-instance tint |
| `building.gdshader` | Walls with a procedural window grid; windows lit at night |
| `roof.gdshader` | Tiled pitched roofs |
| `lamp.gdshader` | Emissive lamps, switched on by `night` |

All textures are **NoiseTexture2D generated at runtime**: no image files and no licences.

### Scripts – `truck_inspection/scripts/world/`
| File | Class | Purpose |
|---|---|---|
| `mesh_data.gd` | MeshData | Fast ArrayMesh and collision-face builder |
| `road_profile.gd` | RoadProfile | Cross-section and rules per road class. Presets: `highway()` (2×3.65 m lanes, 2.5 m shoulders, 90 km/h) and `secondary()` (2×3.25 m, 60 km/h) |
| `road_path.gd` | RoadPath | Road geometry (details in §4) |
| `world_materials.gd` | WorldMaterials | Shared materials, noise textures, `set_night()`, `set_wetness()` |
| `world_terrain.gd` | WorldTerrain | 4096 m height-field at 8 m spacing, shaped to the roads (details in §4) |
| `prop_meshes.gd` | PropMeshes | Procedural boxes, cylinders, cones, gable roofs, discs, rings, rocks, trees (two LODs), bushes, grass clumps |
| `road_builder.gd` | RoadBuilder | Road chunks, bridges, guardrails, delineators, junction fillets, paved areas |
| `structure_builder.gd` | StructureBuilder | Houses, flat buildings, fuel canopy, pumps, lamp posts, night lights, benches, picnic tables, bins, water tank, fences, utility poles with wires; signs (details in §4) |
| `vegetation_builder.gd` | VegetationBuilder | Trees, bushes, rocks and grass in MultiMeshes (details in §4) |
| `country_style.gd` | CountryStyle | Per-country sign colours, words, marking colours and traffic side. The generic South America preset is used; DE/FR/CH/ES/IT/BR/CL/AR/PE/BO are placeholders that still need checking |
| `region_definition.gd` | RegionDefinition | Base class for a region: landscape functions, `layout()`, `decorate()`, `spawn()`, environment colours |
| `region_registry.gd` | RegionRegistry | Region id → script. Default is `valle_alto` |
| `world_region.gd` | WorldRegion | Orchestrator node that builds the region in steps, plus the API regions use (details in §4) |
| `regions/region_valle_alto.gd` | – | The first region (layout in §4) |
| `time_of_day.gd` | TimeOfDay | Basic day/night cycle (details in §4) |
| `world_hud.gd` | WorldHud | Clock at the top centre plus an on-device performance readout (details in §4) |

## 4. Architecture (summary)

### Road geometry (`RoadPath`)
- **Horizontal alignment:** control points with corner radii. Corners become circular arcs joined
  by straights. Closed loops and open roads are supported. Radii that do not fit are clamped
  automatically, with a warning.
- **Vertical profile:** height keys joined by a monotone cubic, so there is no overshoot.
- **Superelevation:** follows curvature, is smoothed over ±30 m, and is zero on "flat" spans
  (junctions and lay-bys).
- **Rows:** the road is sampled every ~2 m. The mesh, collision, terrain, signs and tests all use
  the same rows, so there are no gaps by construction.
- **Spans** flag stretches as `bridge`, `no_verge`, `no_edge`, `no_guard`, `flat`, `no_markings`
  or `solid` (no passing). No-passing zones on tight curves are added automatically.

### Road building (`RoadBuilder`)
- Roads are built in 100 m chunks. Each chunk has a paved surface (markings in the shader, flags
  in vertex colours), verges and a trimesh collision on **layer 1** (the layer the wheel rays read).
- **Bridges:** New Jersey parapets, a deck and piers. Parapet collision is on **layer 2**, which
  the truck body hits but the wheel rays ignore.
- **Guardrails** are a W-beam plus posts. They are placed on high fills and on the outside of
  tight curves, with collision on layer 2.
- **Delineator posts** every 50 m.
- **T-junction fillets:** radius 16 m, with skirts and collision.
- **Rectangular lay-bys** with skirts and collision.

### Terrain (`WorldTerrain`)
- Under each road it is flat and 0.6 m below the surface, with cut and fill slopes of 1:2 beyond.
- Flat areas are used for junction corners, lay-bys and building pads.
- Rendering uses 512 m chunks with two LODs (8 m and 32 m with skirts), switched by visibility
  range.
- Collision is one HeightMapShape3D on layer 1.

### Signs (`StructureBuilder`)
- Speed limit with an optional extra plate ("CAMIONES 80"), PARE, curve warning with advisory
  speed, chevrons, text boards and km markers.
- All text uses Label3D.

### Vegetation (`VegetationBuilder`)
- Detailed plants are grouped in 256 m cells, shown within 560 m.
- Simple trees are grouped in 512 m chunks, shown from 380 m to 2000 m.
- Grass grows only near roads, in 128 m cells shown within 150 m.
- Plants avoid roads, buildings, water and steep slopes.

### `WorldRegion` build steps and API
- **Steps:** materials → natural terrain → `def.layout()` → profiles (automatic heights from the
  terrain with a grade limit of 6.5 % on the highway and 8.5 % on the secondary road, junction and
  lay-by flats, and **automatic bridges where the road runs more than 7.5 m above the ground**) →
  terrain conform → terrain meshes → roads, bridges and furniture → `def.decorate()` plus automatic
  curve signs and km markers → vegetation → water.
- **API for regions:** `add_road`, `add_junction`, `add_flat_section`, `add_lay_by`,
  `lay_by_point`, `add_pad`, `roadside`, `ground`, `s_near`, `edge_point`, `away_from`.

### Region "Valle Alto" (fictional, Spanish signs, right-hand traffic)
- **Highway "Carretera del Valle":** a loop of about 10.5 km over 10 control points (`HIGHWAY_POINTS`).
  - It climbs the north-east massif to the "Paso del Cóndor".
  - It crosses the Río Claro twice; those crossings should become automatic bridges.
- **Secondary road "Camino Los Álamos":** about 2.8 km.
  - It meets the highway at two T-junctions, both on the right side of the highway.
  - Rest area with fuel station (lay-by 140 × 100 m, truck bays, shop, toilets, canopy, pumps,
    lamps, picnic tables), on the west side of the secondary road between s = 70 and s = 210 m.
  - Hamlet "Los Álamos": 5 houses, a barn, a water tank, a fence, hay bales, a bus shelter,
    40 km/h zone, utility poles with wires.
- **Spawn:** inside the rest area, facing north.

### Time of day and HUD
- **`TimeOfDay`:** 1 game hour = 1 real minute. It moves the sun (or the moon), blends the sky,
  ambient light and fog, and switches lamps and lit windows. It updates once per second.
- **`WorldHud`:** clock at the top centre. Tap it to show FPS, worst frame time, draw calls,
  triangles, RAM and VRAM. A second button switches the day cycle between x1, x20 and pause.

## 5. NOT done yet (exact next steps)

1. **Create `scripts/world/world_drive.gd` and `scenes/world_drive.tscn`**, the new entry scene.
   This was the next file to write. Plan:
   - Show a loading label.
   - `var def := RegionRegistry.create(id)`; `region := WorldRegion.new(); region.setup(def)`.
   - Run each `region.build_steps()` entry with `region.run_step(step)`, waiting two frames between
     steps so the loading progress is visible.
   - `driving := load("res://scenes/driving.tscn").instantiate()`.
   - Remove its `TestTrack` child **before** adding it to the tree (`remove_child` + `free`).
   - `driving.add_child(region)`.
   - `driving.get_node("Truck").transform = region.spawn_xf`.
   - `add_child(driving)`. `driving_main._ready()` then records the spawn as the reset point and
     builds the UI exactly as now.
   - After that:
     - Set `driving.get_node("Camera3D").far = 4000`.
     - Create `TimeOfDay` with `setup($Sun, $WorldEnvironment.environment, region)`.
     - Create `WorldHud` with `setup(tod)`.
     - If `--worldtest` is among the user arguments, run `WorldTest`.
   - **Do not modify `driving.tscn` or any `scripts/driving/*` file.**
2. **First headless run.** Expect GDScript errors in the untested code: fix them, and look out
   especially for typed-array and Variant type inference.
   - Print the step times (`region.step_ms`).
   - Print the road length, bridges, guardrail metres and tree counts.
   - Check that the highway really gets bridges over the river, and that there are no absurd
     fills or cuts. Tune `HIGHWAY_POINTS` and the terrain if needed.
3. **Screenshots** (needs `apt-get install -y mesa-vulkan-drivers` in the container, then
   `xvfb-run -a -s "-screen 0 1280x720x24" godot --path truck_inspection --rendering-method mobile --resolution 1280x720 res://scenes/world_drive.tscn -- --worldshots=/abs/dir`).
   - Check road and terrain seams, junctions, the rest area, bridges, signs (and whether the
     default font shows "Á"), vegetation, and night.
4. **Write `scripts/world/world_test.gd`** (`--worldtest`, headless, prints `WORLDTEST: OK|FAIL` and
   `WORLDTEST: PASS/FAIL`):
   - Truck spawns and settles in the rest area: all wheels in contact, upright, not moving.
   - Ray sweeps every 1 m along all roads and lanes, the junction fillets and the lay-by: every
     ray hits layer 1 at the expected height (±5 cm) and there are no height jumps. This is the
     gap and collision test.
   - Drop tests from 1 m on chunk boundaries and on bridges.
   - Autopilot drive (pure pursuit; servo `steer_input` on `truck.steer_angle`; PI speed control):
     rest area → secondary road → hamlet → junction 2 → a full highway lap.
     - Record maximum lane deviation, roll, and whether any wheel loses contact or the truck falls.
   - Uphill start on the steepest highway grade (no roll-back, speed reached).
   - Downhill: brake from 60 km/h to a stop (measure the distance), then hold on the parking brake.
   - A tight curve at 40, 60 and 80 km/h.
5. **CI.** `.github/workflows/godot-android-debug.yml` only runs on pushes to
   `claude/preserve-tire-wheel-physics-jnqsil`. Its "allowed files" check would **fail** with the
   new world files. Update it on purpose:
   - Add `ccr-1eff2db8-f8t7ff` to `on.push.branches`.
   - Replace the allowed-files check with a **protected-files check**:
     `git diff --quiet 6dda37d HEAD -- truck_inspection/scenes/driving.tscn truck_inspection/scripts/driving/`
     must report no changes.
   - Add a world test step.
   - Expect `res://scenes/world_drive.tscn` as the first loaded scene.
6. Only after the world tests pass: set `run/main_scene="res://scenes/world_drive.tscn"`. This is
   the only allowed `project.godot` change. Then let CI build the ARM64 debug APK.
7. **On the phone:**
   - Install the APK and open the HUD readout (tap the clock).
   - Note FPS, draw calls, triangles and RAM at the rest area, in the forest and on the bridge.
   - Tuning levers: vegetation ranges and densities in `vegetation_builder.gd`, `NEAR_RANGE` in
     `world_terrain.gd`, and the camera far plane.
   - **Mobile performance has NOT been measured on any device yet.**
8. Docs: write `truck_inspection/docs/WORLD.md` (architecture, how to add a region or country) and
   take screenshots for the README.

## 6. Notes and risks

- Building the world takes CPU time at start-up (GDScript generates the terrain grid of 263k
  vertices, the roads and the vegetation). This has not been measured yet. If it is slow on the
  phone, options are threading the steps or caching the generated data in `user://`.
- The terrain HeightMapShape3D may split cells along a different diagonal than the render mesh.
  Off-road this gives small height differences of a few cm on slopes. Check it in the ray test.
- The default Label3D font may not include "→"; the signs therefore use ">" and "<" instead.
- Old Kotlin project and root `scripts/`/`shaders/`: **not used** (owner's rule).
- Asset rules from `truck_inspection/docs/HANDOFF.md` still apply:
  - The truck is a **generic tractor unit (CC BY 4.0), not a Scania**.
  - Ask before adding any external asset. Everything here is procedural.

## 7. Suggested first message for the next session

> Continue the world phase from HANDOFF.md on branch `ccr-1eff2db8-f8t7ff`. Do step 5.1 (world_drive
> entry scene) and 5.2 (headless run and fix errors). Don't touch driving.tscn or scripts/driving.
> Then report before going on.
