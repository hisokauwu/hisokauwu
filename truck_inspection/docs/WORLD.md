# World and road system

> **7 Dec 2026:** the regions "Valle Grande" and "Valle Alto" described below were removed; the
> game world is now the Swiss Alpine Map (docs/ALPINE_MAP.md). The shared systems described here
> (roads, profiles, minimap, full map, dust, recovery) are still used by it.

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
    │   └── Water (river, lake, waterfall)
    ├── TimeOfDay (time_of_day.gd)
    ├── WorldHud  (world_hud.gd)
    │   └── WorldMinimap (world_minimap.gd)  circular GPS map, top right
    └── TruckRecovery (truck_recovery.gd)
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
| `region_registry.gd` | RegionRegistry | Region id → script. Default `valle_grande` |
| `regions/region_valle_grande.gd` | – | The current region (5.6 × 5.6 km, see below) |
| `regions/region_valle_alto.gd` | – | The first region (still available with `-- --region=valle_alto`) |
| `region_natural_cache.gd` | RegionNaturalCache | Baked natural terrain layers (`data/regions/<id>_natural.res`) |
| `route_planner.gd` | RoutePlanner | Shortest route over the road network (junction graph, Dijkstra; roundabouts one-way) |
| `world_minimap.gd` | WorldMinimap | Circular GPS minimap (feathered edge, full-map badge) |
| `world_full_map.gd` | WorldFullMap | Full-screen map from the region's data: places, route, truck; zoom, pan, close; pauses the game |
| `wheel_dust.gd` | WheelDust | Dust behind the wheels on dirt and gravel (GPU particles, one emitter per wheel) |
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
| `truck_recovery.gd` | TruckRecovery | Puts a rolled-over truck back on the nearest lane (asks first) |
| `world_test.gd` | WorldTest | Automated world checks (`--worldtest`) and screenshots (`--worldshots=<dir>`) |

### Shaders (`materials/world/`)
`road`, `lot`, `terrain` (with crop fields), `water`, `waterfall`, `foliage`, `grass`, `building`,
`roof`, `lamp` (`.gdshader`).

### Tools (`tools/`, not exported)
| File | Purpose |
|---|---|
| `bake_region.gd` | `godot --headless --path . -s tools/bake_region.gd` bakes the natural terrain layers of every region into `data/regions/<id>_natural.res`. **Run it after changing a region's landscape functions.** The files are not in git; CI bakes them before the tests and the export, and the APK contains them. Without a cache the region is computed at start-up (slower, same result; the world test checks they match) |
| `region_probe.gd` | Builds a region without the driving scene, prints build times, road lengths, grades, bridges and tunnels, and saves a top-down PNG |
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
- **Spans** mark stretches as `bridge`, `flat`, `no_verge`, `no_edge`, `no_guard`, `no_markings`,
  `median_gap` or `solid` (no-passing line). No-passing zones on curves tighter than the profile's
  `no_passing_radius` are added automatically.
- **Coordinate convention:** `frame_at(s, lateral, dir)` returns a transform with x = left,
  y = up, z = forward, the same convention as the truck. Lateral + is to the right of +s.

### Road classes (`RoadProfile`)
| | Highway `highway()` | Main road `main_road()` | Secondary `secondary()` | Rural `rural()` |
|---|---|---|---|---|
| Valle Grande | Autopista del Valle | Ruta Central | Acceso Parador, Calle Industrial, Rotonda Este | Calle Mayor, Camino del Río, Camino del Mirador |
| Valle Alto | – | Carretera del Valle | Camino Los Álamos | – |
| Lanes | 2 + 2 × 3.65 m | 1 + 1 × 3.65 m | 1 + 1 × 4.35 m | 1 + 1 × 3.6 m |
| Median | 1.2 m, concrete barrier 0.8 m high (open at junctions) | – | – | – |
| Paved shoulder (outside the edge line) | 3.0 m | 2.5 m | 0.4 m | 0.4 m |
| Paved width | 21.8 m | 12.3 m | 9.5 m | 8.0 m |
| Speed limit | 90 km/h (trucks 80) | 90 km/h (trucks 80) | 60 km/h | 60 km/h |
| Guardrails | fills over 2.5 m, outside of tight curves | same | fills over 2.5 m | fills over 2.5 m |

`lane_offset(lane, dir)` gives the lateral of a lane centre (lane 0 = next to the centre or the
median; `dir` +1 = right of +s) and `drive_lane(dir)` the outer (slow, truck) lane. The asphalt
cross-section is still three vertices wide (edge, axis, edge), so wider roads add no triangles:
the markings (median lines, dashed lane dividers, edge lines, wheel tracks) are painted by
`road.gdshader` from the `median_half` and `lanes` uniforms. The median barrier is part of the
furniture chunk meshes (3 faces per 2 m, end caps at the gaps) and of the guardrail collision body
(boxes every 8 m on layer 2). `add_junction` opens it with a `median_gap` span (`NO_MEDIAN` rows)
of the junction mouth plus 12 m either way, so a truck can turn across.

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
| Detailed trees (7 species), bushes, rocks | 256 m | up to 400 m | conifer 76, broadleaf 132, bush 20, rock 80 |
| Simple trees | 512 m | 320–1500 m | 8–20 |
| Grass clumps (near roads only) | 128 m | up to 150 m | 7 |

Placement is deterministic and avoids roads, flat areas, buildings, water, steep slopes and the
tree line. Only trees cast shadows.

## Region "Valle Grande" (default)
A fictional mountain valley, 5.6 × 5.6 km, laid out after the owner's reference map. Spanish
signs, right-hand traffic.
- **Highway loop** (10.9 km, 44–113 m): sweeping curves, 7 bridges, **5 tunnels** (918 m in all)
  through the northern spurs, guardrails, shoulders, markings; steepest 9.7 %.
- **Roundabout** (R 30 m, one-way anticlockwise) joining the highway, the central road and the
  industrial road.
- **Central road** (3.2 km) with a 246 m viaduct over the river; **village road** (0.9 km) past
  the church plaza; **access road** (1.9 km) to the truck stop; **river road** (1.8 km) with a
  182 m bridge; **industrial road** (0.75 km) with two loading yards.
- **Mirador road** (1.4 km, 113–196 m): hairpins built as pairs of 90° corners, up to 10.1 %, a
  viewpoint lay-by at the top.
- **River** from the north lake (with a **waterfall**) down the valley, rocky banks; **lake**.
- **Village** with church (tower and spire), houses on pads, plaza, benches, lamps; **3 farms**
  with crop fields (drawn by the terrain shader).
- **Industrial park**: warehouses, factory with chimneys, silos, containers, parked trucks.
- **Truck stop** (spawn): 112 × 260 m lot with truck bays, fuel canopy and pumps, shop, lamps.
- **Forests**: about 66,000 trees of 7 species (spruce, pine, birch, 2 conifers, 2 broadleaf),
  chosen by noise patches and altitude, plus bushes, rocks and grass.

### Tunnels
`r.add_tunnel(road, s0, s1)`. The road profile through a tunnel is smooth (soft keys at the
portals); the portals move inwards until at least 9 m of rock cover them. The terrain is kept at
least 8.5 m over the tube, but only between the portals, so the approach cuttings stay at road
level. At each portal the terrain has a hole (NaN vertices: no mesh, no collision) as wide as the
portal blocks that hide its edges. Inside: an arched concrete tube, lights every 12 m, wall
collision on layer 2. The tests check the paved surface and both lanes of every portal.

### Rollover and recovery
`truck_vehicle.gd` (the one driving file allowed to change, at the owner's request): a tyre only
carries load from ground it faces (hits steeper than ~70° to the wheel axis are ignored, so the
suspension cannot shove a truck lying on its side back up or fire the bump stop), the damper uses
the real, unclamped compression speed, the rubber bump stop gives back only part of its energy,
the anti-roll bar only acts with both wheels of an axle on the ground, and thin plates on the
outer face of each wheel let an overturned truck lie on the cab and the tyre sidewalls instead of
rocking back onto its wheels by itself. `TruckRecovery` shows a button once the truck
lies overturned and still; it asks for confirmation (game paused) and puts the truck upright on
the nearest lane.

### Baked terrain
The natural height, forest, wetness and field layers are baked by `tools/bake_region.gd`
(`data/regions/valle_grande_natural.res`, about 3 MB). Start-up: about 4 s on the CI machine
(vegetation 2.2 s is the largest step).

## Minimap (`WorldMinimap`)
- Top right, 145 px at 1280×720 (scaled with the controls), placed automatically in the
  right-most free spot along the top edge, clear of every visible control, the dashboard and the
  clock (re-checked on resize and after the layout editor).
- No frame: the map fades out over the outer 13 % of its radius (an alpha mask, the map itself
  is not blurred) over a soft dark halo. Inside: terrain colours (grass, forest, fields, rock, snow, water, hill
  shading) from the region's own terrain arrays, the lake and rivers, lay-bys, and every road at
  its real paved width with bridges, tunnels and centre-line dashes when zoomed in.
- The truck is an arrow at the centre. Heading-up (map turns) or north-up.
- A **red route** to the current destination (truck stop, village, industrial park, viewpoint),
  computed by `RoutePlanner` (Dijkstra over the junction graph; roundabouts one-way) and
  recomputed when the truck leaves it; the remaining distance is shown at the bottom. On arrival
  the next destination is chosen.
- **Progressive route:** at 20 Hz the truck is projected onto the route (searched 300 m ahead of
  the last progress; never backwards). The line is drawn only from that point to the
  destination, so the driven part disappears, and the distance to go is the remaining route
  length. The destination flag stays. More than 30 m off the route nothing is erased; the 2 s
  check then recomputes the route from the truck. The full map draws the same route layer, so
  both always show the same remaining route.
- Touch: **tap** = zoom (220 / 450 / 900 m); **tap the N** = heading-up / north-up; **tap the
  map badge** (lower left) = full map; **hold** = next destination. Saved in
  `user://settings.cfg` `[minimap]`.

## Full map (`WorldFullMap`)
- Opened from the minimap's map badge. Full screen, north up, drawn with the minimap's own layers
  (terrain texture, water, lay-bys, every road with bridges and tunnels): no image.
- Shows the truck (arrow along its heading), the red route and the destination flag, and the
  places from `RegionDefinition.map_places()`: fuel, rest areas, towns, industrial areas,
  viewpoints (Valle Grande: Parador La Cascada, San Isidro, the industrial estate, the mirador).
  Legend and scale bar.
- Touch: drag = pan, pinch = zoom, + / − = zoom, truck button = centre on the truck, tap a place
  that is a destination = route there, X / Esc / Android back = close.
- The game is paused while it is open (vehicle physics, audio and driving input stop; held
  controls are released), as with the pause menu.
- Cost: nothing while closed; open, the map is redrawn only when the zoom changed by more than
  ×1.35 (line widths), otherwise panning and zooming only move a transform.

## Wheel dust (`WheelDust`)
- One GPUParticles3D per wheel (rear 28 particles, front 10), soft unshaded billboards that fade
  out; global coordinates so the trail stays behind.
- Surface from a ray under each tyre every 3 ticks: terrain = dirt (less where wet or grassy),
  verge gravel and batters = gravel (paler, lighter), asphalt / paved areas / bridges = none.
- Intensity from speed, wheel slip, lateral sliding and throttle on the driven wheels; rear
  wheels raise more than the front ones.
- Cost: the map is drawn once in world coordinates; following the truck only changes a Node2D
  transform. The frame and arrow redraw at 20 Hz, the route check runs every 2 s.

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
Prints `WORLDTEST: PASS (N checks, 0 failed)` (see the latest report in `docs/informes/` for the
count and timings). It runs in CI before the APK is exported. Development helpers:
`-- --wtonly=test_surface_sweep,test_minimap` runs only those checks; `WT_ROUTE=2,3` drives only
those test routes; `WT_TRACE=1` prints the autopilot every 0.5 s.

| Check | What it does |
|---|---|
| Natural cache | The baked layers match a fresh computation at 3000 vertices |
| Road network | Every road reachable from the highway; the test routes drive ≥ 90 % of every road (roundabouts: half a lap) |
| Spawn | Truck rests at the truck stop: 4/4 wheels down, level, not moving |
| Collision sweep | Rays down on every road row, at mid-row and 2 cm either side of every row (every chunk seam), at 5 lateral positions across the paved width, and a grid over every lay-by. Every ray must hit layer 1 within 5 cm of the road surface (about 160,000 rays) |
| Lanes clear | Rays along the centre of every lane (both lanes of each direction on the highway) at 1.2 m and 3.6 m height: nothing in the way (terrain, walls, portals, signs, median barrier) |
| Tunnel portals | Every lane open at 1 / 2.5 / 4.5 m height through every portal |
| Road classes | Lanes 3.2–4.35 m; paved widths fixed (21.8 / 12.3 / 9.5 / 8.0 m) and edge lines 0.4 m from the edge on secondary and rural roads; the highway 2+2 with a median barrier and shoulders ≥ 2.5 m; highway > main > secondary > rural; every road material matches its profile; a truck centred in the inner lane clears the barrier by ≥ 0.4 m |
| Median barrier | Rays across the median every 10 m hit the barrier on the axis wherever it should be and nothing in the junction gaps; every gap is wider than the branch plus both corner radii |
| Highway lanes | Inner lane through the tightest curve at 80 km/h and over the longest bridge at 70 km/h; a lane change outer → inner → outer at 80 km/h: on line, all wheels down, no contact with the barrier |
| Drops | Truck dropped from 0.5 m on chunk seams and the middle of every bridge: lands, rests on the road |
| Hill start | On the steepest grade of the highway and of the steepest other road: parking brake holds in D, then it pulls away with no rollback and reaches 20 km/h |
| Downhill braking | Full braking from 60 km/h on the steepest descent; then the parking brake holds |
| Curves | Tightest highway curve at 40, 60 and 80 km/h: stays in lane, all wheels down, roll |
| Routes | 6 autopilot routes from the region (`test_routes`): truck stop → full highway lap (through all 5 tunnels and 7 bridges), the village, the roundabout and the industrial park, the river road, up and down the mirador hairpins. Lane keeping (0.45 m on roads; 1.2 m in junction turns, roundabouts and hairpins; 1.5 m in lots), wheel contact, chassis contact, never below the surface, roll |
| Minimap | Placement on 7 screen shapes (incl. 2436×1080) clear of every control and the clock; truck at the centre and heading up/north up on 18 road positions; route from the truck to the destination; a route to every destination; the distance shrinks as the truck advances; **progressive route** on 3 routes (truck stop → industrial park, highway → viewpoint through the hairpins, and the other way): the drawn route only shortens, starts at the truck, ends at the destination and equals the distance to go (sharp junction corners judged by their geometric bound); off the route nothing is erased and the route is recomputed from the truck; the full map shows the same remaining route |
| Rollovers and recovery | Dropped on its side and on its roof, tipping while sliding at 40 km/h, rollover at 80 km/h on the highway, across a 20° hillside, off a 1.3 m embankment, into a guardrail at 60 km/h: the truck settles without bouncing, energy gain or endless spinning, and tipped tyres carry no load. Then the recovery button: shown only when overturned and still, asks for confirmation (game paused), Cancel leaves everything, Accept puts the truck upright in a lane at rest |

### Screenshots (`--worldshots=<dir>`, needs a display)
```
xvfb-run -a -s "-screen 0 1280x720x24" godot --path truck_inspection --rendering-method mobile \
  --resolution 1280x720 --fixed-fps 30 res://scenes/world_drive.tscn -- --worldshots=/abs/dir
```
Minimap views (`m01…m02`, cropped at every zoom and north-up), then driving-camera views of the
region's `shot_spots` (truck stop, village, church, viaduct, tunnel portal and inside, roundabout,
industrial park, hairpins, viewpoint, bridges, waterfall, forest), the cabin view, night, sunset,
a straight-down map of the whole region and an oblique overview. `-- --minimaponly` stops after
the minimap views; `-- --breakdownonly` prints only the render cost per world layer and per
vegetation group. The current set is in `docs/screenshots/world_grande/` (with `render_stats.log`). It also prints draws, objects and
primitives per view, and a primitive breakdown per world layer.

### The existing driving test suite
It is unchanged and still runs on `driving.tscn` (`--drivetest`, 140 checks).


## Truck workshop near Lüen (phase E, 15 Dec 2026)

A real building in the world, reached by driving; the workshop screen (Phase D) opens only inside it.

- **Where**: Lüen di Horgenstein (industrial place of IMAGE 3, master (19200, 6336)) lies on a
  hillside ~900 m from the nearest road. The workshop stands on the flat valley floor beside it:
  hall centre master (19150, 6702) = Godot (−2034, 583.7, −12306), 369 m from Lüen's point. A new
  rural road **"Acceso al taller"** (`M_TALLER`, 9.6 m paved, 464 m, grade ≤ 5.1 %) leaves the A1
  (`M_A1_S38_S29`, flat and straight there) in a T-junction built by the same layout code as the
  map's other junctions (`WorkshopSite.inject`: a virtual graph node on the A1's chain) and ends in
  the yard. On the full map and minimap as "Taller de camiones" (also a GPS destination).
- **Code**: `scripts/world/workshop/` — `workshop_site.gd` (place, road), `workshop_builder.gd`
  (hall, interior, yard, fence, signs, lights; called from `MasterLandmarks.build_static`),
  `workshop_pit.gd` (pit), `workshop_kit.gd` (merged meshes and colliders), `workshop_materials.gd`,
  `workshop_bay.gd` (service positions and the button), `pit_test.gd`, `workshop_test.gd`.
- **Hall**: 44 × 30 m steel portal frame, eaves 8 m, ridge 10 m; concrete plinth, cladding, ribbon
  windows, roof lights, gutters; two drive-through lanes with doors 5.0 × 5.5 m at both ends (lane
  z +7: inspection pit; lane z −7: flat bay with four mobile column lifts). Inside: racks, benches with
  tool boards, tool cabinets, oil station, parts washer, tyre rack, compressor, engine crane, jacks,
  glazed office, fire extinguishers, walkway and lane markings, LED high-bay lamps.
- **Pit**: 0.70 m wide, 12 m open + 2 m grates at both ends, 1.5 m deep, steel edge angles and
  safety stripes, wall lights, ladder, pit jack; guide kerbs at ±1.30 m (0.35 m high, frictionless:
  they steer the tyre, never catch it) opening to ±2.30 m over 6 m at both ends.
- **Yard**: 110 × 84 m concrete, 12 truck stalls, fence with an open sliding gate, totem sign, wall
  sign, light poles (night lights), containers, AdBlue/diesel tanks, skip.
- **Ground**: two flat areas: the hall's (lowered 1.9 m: the terrain stays under the pit) and the
  yard's; trees and town buildings keep off them like other paved areas.
- **Service positions** (`WorkshopBay`): in the hall, in a lane; over the pit both axles between the
  marks at the pit's open ends (±5.5 m) and the axles' centre ≤ 0.15 m from the pit's line, or in the
  bay between the lifts (±3.6 m, ≤ 0.5 m off); square (≤ 3°, either way round); four wheels on the
  ground; stopped (< 0.5 km/h) for 1 s. Then **ABRIR TALLER** at the top centre, under the money;
  otherwise a hint (line up / straighten / drive forward / back up / stop). Nothing anywhere else.
- **Cost**: ~26 000 triangles in a few merged meshes per visibility group: shell 3 km, yard 1.5 km,
  props 600 m, fence 400 m, interior 300 m, small details 140 m; 4 hall lights (no shadows) fade out
  from 70 m; ~90 box colliders. Nothing is computed by the bay detector further than 90 m away.
