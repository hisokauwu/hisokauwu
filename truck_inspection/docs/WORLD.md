# World and road system

The game starts in `scenes/world_drive.tscn`. That scene builds a region procedurally at start-up,
then loads the **unchanged** driving scene (`scenes/driving.tscn`: truck, physics, controls, camera,
audio) into it. Only the driving scene's flat `TestTrack` is removed. The truck, the physics and
the controls are the same as in the driving-only APK.

```
WorldDrive (world_drive.gd)
├── loading screen (removed when the build finishes)
└── driving.tscn instance (driving_main.gd, untouched)
    ├── Truck, Camera3D, Sun, WorldEnvironment, UI ...  (as before)
    ├── WorldRegion (world_region.gd) ← replaces TestTrack
    │   ├── Terrain   (chunk meshes + one HeightMapShape3D)
    │   ├── Roads     (road chunks, bridges, guardrails, fillets, lay-bys)
    │   ├── Structures (buildings, signs, lamps, poles; batched per cluster and material)
    │   ├── Vegetation (MultiMeshes)
    │   └── Water
    ├── TimeOfDay (time_of_day.gd)
    └── WorldHud  (world_hud.gd)
```

## Files

### Scenes
| File | Purpose |
|---|---|
| `scenes/world_drive.tscn` | Entry scene: a Node3D with `world_drive.gd` |

### Scripts (`scripts/world/`)
| File | Class | Purpose |
|---|---|---|
| `world_drive.gd` | WorldDrive | Loading screen; builds the region step by step; instances `driving.tscn` and removes its test track; places the truck at the spawn; adds TimeOfDay and WorldHud; runs `WorldTest` when asked |
| `world_region.gd` | WorldRegion | Builds a region in steps. Holds the API that regions use (roads, junctions, flat sections, lay-bys, pads, roadside placement) |
| `region_definition.gd` | RegionDefinition | Base class of a region: landscape functions, `layout()`, `decorate()`, `spawn()`, sky and fog colours |
| `region_registry.gd` | RegionRegistry | Region id → script. Default `valle_alto` |
| `regions/region_valle_alto.gd` | – | The first region |
| `country_style.gd` | CountryStyle | Sign colours, sign words, marking colours, traffic side, per country |
| `road_profile.gd` | RoadProfile | Cross-section and rules of a road class (`highway()`, `secondary()`) |
| `road_path.gd` | RoadPath | Road geometry: alignment, vertical profile, superelevation, rows, spans, queries |
| `road_builder.gd` | RoadBuilder | Road chunks and collision, bridges, guardrails, delineators, junction fillets, paved areas |
| `world_terrain.gd` | WorldTerrain | Height field, conformed to roads and flat areas; chunk meshes with 2 LODs; collision |
| `structure_builder.gd` | StructureBuilder | Buildings, fuel station, lamps, furniture, poles and wires, signs (Label3D text) |
| `vegetation_builder.gd` | VegetationBuilder | Trees, bushes, rocks and grass in MultiMeshes with distance LODs |
| `prop_meshes.gd` | PropMeshes | Procedural meshes (boxes, cylinders, roofs, rocks, trees, grass) |
| `mesh_data.gd` | MeshData | Mesh and collision-face builder |
| `world_materials.gd` | WorldMaterials | Shared materials with runtime noise textures; `set_night()`, `set_wetness()` |
| `time_of_day.gd` | TimeOfDay | Day/night cycle |
| `world_hud.gd` | WorldHud | Clock and on-device performance readout |
| `world_test.gd` | WorldTest | Automated world checks (`--worldtest`) and screenshots (`--worldshots=<dir>`) |

### Shaders (`materials/world/`)
`road`, `lot`, `terrain`, `water`, `foliage`, `grass`, `building`, `roof`, `lamp` (`.gdshader`).
Every texture is a `NoiseTexture2D` generated at runtime. There are **no image assets and no
third-party assets** in the world.

## Roads

### Geometry (`RoadPath`)
- **Alignment:** control points (x, z) with a radius per corner. Each corner becomes a circular
  arc between straights. Open and closed (loop) roads are supported.
- **Vertical profile:** height keys taken from the terrain (averaged along the road), joined by a
  monotone cubic (no overshoot).
  - Key-to-key grade limit: 6.5 % on the highway, 8.5 % on the secondary road.
  - Between keys the smooth curve can be locally steeper. **Measured maxima: highway 8.6 %,
    secondary 9.2 %.** Both are tested (hill start, downhill braking).
- **Superelevation** (cross slope) follows the curvature: up to 5 % on curves of 300 m or less.
  It is smoothed along the road and is zero on flat spans (junctions, lay-bys).
- **Rows:** the road is sampled about every 2 m. The road mesh, its collision, the terrain cut, the
  signs and the tests all use the same rows, so the surfaces cannot leave gaps.
- **Spans** mark stretches as `bridge`, `flat`, `no_verge`, `no_edge`, `no_guard`, `no_markings`
  or `solid` (no-passing line). No-passing zones on curves tighter than the profile's
  `no_passing_radius` are added automatically.
- **Coordinate convention:** `frame_at(s, lateral, dir)` returns a transform with x = left,
  y = up, z = forward, the same convention as the truck. Lateral + is to the right of +s.

### Road classes (`RoadProfile`)
| | Highway | Secondary |
|---|---|---|
| Lanes | 2 × 3.65 m | 2 × 3.25 m |
| Paved shoulder | 2.5 m | 0.75 m |
| Speed limit | 90 km/h (trucks 80) | 60 km/h |
| Guardrails | fills over 2.5 m, outside of tight curves | fills over 2.5 m |

New classes are a new `RoadProfile` preset. Width, markings, dash pattern, colours, banking and
guardrail rules are all fields of the profile.

### Building (`RoadBuilder`)
- **Road chunks** are 100 m long. Each is one mesh (markings drawn in the shader from the UVs;
  per-vertex flags select solid or dashed centre line and edge lines) plus a trimesh collision on
  **layer 1**, the layer the truck's wheel rays read.
- **Bridges** are added automatically where the road runs more than 7.5 m above the natural
  ground. They have New Jersey parapets, a deck and piers. Parapet collision is on **layer 2**: the
  truck body hits it, the wheel rays ignore it. The terrain is kept at least 2.2 m below the deck.
- **Guardrails** (W-beam and posts) and white **delineator posts** every 50 m. Collision on layer 2.
- **T-junctions**: fillets with a 16 m radius, flat approaches, stop sign and lamps.
- **Lay-bys / parking areas**: flat paved rectangles with optional truck bays.

## Terrain (`WorldTerrain`)
- 4096 × 4096 m, a vertex every 8 m (513 × 513).
- Conformed to the roads: flat and 0.6 m under the verge, then 1:2 cut and fill slopes blended
  into the natural ground. Flat areas (lay-by, junction corners, building pads) are conformed the
  same way.
- Rendered as 512 m chunks with two LODs: an 8 m grid nearer than 900 m and a 32 m grid with
  skirts beyond, switched with visibility ranges.
- Collision: one `HeightMapShape3D` on layer 1.

## Vegetation (`VegetationBuilder`)
| Layer | Cells | Visible | Triangles per instance |
|---|---|---|---|
| Detailed trees (2 conifers, 2 broadleaf), bushes, rocks | 256 m | up to 480 m | conifer 76, broadleaf 132, bush 20, rock 80 |
| Simple trees | 512 m | 380–2000 m | 8–20 |
| Grass clumps (near roads only) | 128 m | up to 150 m | 7 |

Placement is deterministic and avoids roads, flat areas, buildings, water, steep slopes and the
tree line. Only trees cast shadows.

## Region "Valle Alto"
A fictional South American mountain valley with Spanish signs and right-hand traffic.
- **Highway "Carretera del Valle":** an 8.4 km loop from −12 m to 69 m height.
  - 4 automatic bridges, among them an 813 m viaduct over the Río Claro valley.
  - Climbs and descents up to 8.6 %, curves from 220 m to 900 m radius.
- **Secondary road "Camino Los Álamos":** 2.4 km. It joins the highway at two T-junctions.
- **Rest area "Valle Alto"** (spawn point): 140 × 100 m lay-by beside the secondary road.
  - Truck bays, a fuel canopy with pumps, a shop and a toilet block.
  - Lamps (lit at night), picnic tables, benches and bins.
- **Hamlet "Los Álamos":** 5 houses, a barn, a water tank, a fence, a bus shelter, a 40 km/h zone,
  utility poles with wires.
- **Signs:**
  - Speed limits, curve warnings with an advisory speed, chevrons, stop signs.
  - Direction and service boards, km markers.

## Time of day, weather hooks, HUD
- `TimeOfDay`: 1 game hour = 1 real minute, updated once a second (cheap).
  - Moves the sun (or the moon), and blends the sky, ambient light and fog.
  - Switches the lamps and the lit windows on and off.
- Prepared but not used yet: the `wetness` shader uniform (road, terrain) via
  `WorldMaterials.set_wetness()`, the fog density per region, and the per-region sky colours.
  Rain, wet roads, seasons and weather states can be driven from these without changing the road
  or terrain code.
- `WorldHud`: clock at the top centre.
  - Tap it to show FPS, worst frame time, draw calls, triangles, RAM and VRAM.
  - The button next to it sets the day cycle to x1, x20 or pause.
  - Use this readout to measure performance on the phone.

## Adding a region or a country
1. Create `scripts/world/regions/region_<id>.gd`, extending `RegionDefinition`. Implement:
   - `natural_height`, `forest_density`, `wetness` and `rivers` (the landscape);
   - `layout(r)`: `r.add_road(...)`, `r.add_junction(...)`, `r.add_lay_by(...)`, `r.add_pad(...)`;
   - `decorate(r)`: buildings and signs through `r.structures`;
   - `spawn(r)`.
2. Register it in `RegionRegistry.REGIONS`.
3. For a new country:
   - Add or complete a `CountryStyle.preset()`: sign colours, words, marking colours, traffic side.
   - Set `country` in the region.
   - Road classes that differ go in new `RoadProfile` presets.

Planned countries: Germany, France, Switzerland, Spain, Italy, Chile, Argentina, Brazil, Peru and
Bolivia. Only the generic South American style is used now. The other presets are **placeholders
whose colours and words still need checking against each country's rules**.

## Tests

### World tests (`--worldtest`)
```
godot --headless --path truck_inspection --fixed-fps 60 res://scenes/world_drive.tscn -- --worldtest
```
24 checks; prints `WORLDTEST: PASS (24 checks, 0 failed)`. It runs in CI before the APK is exported.

| Check | What it does |
|---|---|
| Spawn | Truck rests in the rest area: 4/4 wheels down, level, not moving |
| Collision sweep | Rays down on every road row, at mid-row and 2 cm either side of every row (every chunk seam), at 5 lateral positions across the paved width. Every ray must hit layer 1 within 5 cm of the road surface. Highway 63,315 rays, secondary 18,120 rays, plus the lay-by grid (3,500 rays) |
| Drops | Truck dropped from 0.5 m on 3 chunk seams and the middle of every bridge: lands, rests on the road |
| Hill start | On the steepest grade of each road: the parking brake holds in D, then it pulls away with no rollback and reaches 20 km/h |
| Downhill braking | Full braking from 60 km/h on the steepest descent: distance and lane keeping; then the parking brake holds |
| Curves | Tightest highway curve (R 220 m) at 40, 60 and 80 km/h: stays in lane, all wheels down, roll |
| Route | Autopilot (pure pursuit + PI speed control) drives 17 km: out of the rest area (U-turn over the bays), secondary road to junction 1, a full highway lap and on to junction 2, then the whole secondary road through the hamlet back to the rest area. Checks lane keeping, wheel contact, chassis contact (lamp posts, buildings, parapets, guardrails), never below the surface, roll |

### Screenshots (`--worldshots=<dir>`, needs a display)
```
xvfb-run -a -s "-screen 0 1280x720x24" godot --path truck_inspection --rendering-method mobile \
  --resolution 1280x720 --fixed-fps 30 res://scenes/world_drive.tscn -- --worldshots=/abs/dir
```
Driving-camera views of the rest area, the junctions, the highway, the hamlet, every bridge, the
climb, the pass and the descent; night, sunset and an overview. It also prints draws, objects and
primitives per view, and a primitive breakdown per world layer.

### The existing driving test suite
It is unchanged and still runs on `driving.tscn` (`--drivetest`, 140 checks).
