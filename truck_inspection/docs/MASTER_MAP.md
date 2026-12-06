# Master world map V2.1 (phases 1–3 data, phases 4–5 first 3D test sector)

Source image: `source_originals/master_map_v2/truck_drive_mapa_general_v2.png` (1536 × 1024 px,
MD5 49004d6e79d0d69755715d8d4a0bc4e1). The current playable world is unchanged and stays the start
scene; one 38 × 36 km test sector of the master map is built in 3D (see below). The full map is **not**
built in 3D yet.

## Frame (V2.1, isotropic fit)
- 120 000 m (X, east) × 110 000 m (Z, south), origin at the north-west corner, 1 unit = 1 m, 13 200 km².
- V2.0 stretched the image 37 % in Z (78.125 m/px in X, 107.42 m/px in Z). V2.1 keeps its proportions:
  78.125 m/px in both axes, so the 1536 × 1024 px image covers X 0–120 km, Z 15–95 km.
  The 15 km strips north (Z 0–15) and south (Z 95–110) are outside the image: land cover continues the
  image's first / last row, with no roads or places. Old → new: X unchanged, Z = 15 000 + 0.7273 · Z_old.
  The V2.0 data is kept in `source_originals/master_map_v2/backup_v2.0_stretched/`.
- The image's scale bar (50 km = 288 px) would make the world 267 km wide; it contradicts the stated
  size and is ignored.
- Sectors: 60 × 55 of 2 × 2 km (`MasterWorld.sector_of / sector_rect / sectors_around`).
- Land cover: 240 × 220 cells of 500 m, 11 classes (sea, lake_river, snow, urban, quarry, beach,
  mountain, forest, grassland, fields, no_data). `no_data` = under the legend, title and photo inset.

## Files
| File | What |
|---|---|
| `tools/master_map/trace_master_map.py` | Traces the image → JSON + overlay + reconstruction |
| `data/master_map/master_map_v2.json` | Places, nodes, roads, segments, crossings, bridges, tunnels, land cover (RLE) |
| `scripts/world/master_map/master_world.gd` | `MasterWorld`: frame, sectors, places, land cover |
| `scripts/world/master_map/master_road_graph.gd` | `MasterRoadGraph`: segments, km, components, A* GPS |
| `scripts/world/master_map/master_map_test.gd` | 23 checks (also run in CI) |
| `docs/master_map/trace_overlay.jpg` | Traced roads over the image |
| `docs/master_map/mundo_maestro_reconstruido.png` | Map rebuilt from the data only |

Regenerate: `python3 tools/master_map/trace_master_map.py source_originals/master_map_v2/truck_drive_mapa_general_v2.png data/master_map`
(numpy, Pillow, scipy, scikit-image). Test: `godot --headless --path . -s res://scripts/world/master_map/master_map_test.gd`.

## Roads (traced, km, V2.1)
The graph is identical to V2.0 (69 nodes, 82 segments, same ids, ends and categories, tested); only the
lengths change with the Z scale. No road was added to match the legend.

| Type | Traced V2.1 | (V2.0 stretched) | Map legend | Speed car/truck | Lanes |
|---|---|---|---|---|---|
| highway (A1–A4) | 256.3 | 294.1 | 198 | 120/90 | 2+2 |
| main (N1–N7) | 298.6 | 339.8 | 276 | 90/80 | 1+1 |
| secondary (S1–S17) | 310.2 | 358.5 | 342 | 70/60 | 1+1 |
| rural (R1–R12) | 173.2 | 196.9 | 410 | 40/40 (gravel) | 1+1 |
| **total** | **1 038.3** | 1 189.3 | **1 226** | | |

About 182 km of that is not on a visible line (under labels/icons, or straight gaps where the trace
failed). Total vs legend: −15 %. Highway +29 %, rural −58 % (the image does not show more rural roads).
Network: 1 component, 4 crossings (1 grade-separated), 8 bridges, 2 tunnels, 16 dead ends.

## Terrain model (phase 4)
`tools/master_map/build_master_terrain.py` → `data/master_map/master_terrain_v2.json` (0.5 MB) and
`docs/master_map/modelo_terreno.jpg`. Built from the land cover and the image colours only:
- coarse height grid (base heights per class, smoothed): snow range in the north up to 1165 m, sea
  down to −40 m, reservoir level 55 m, coastal cliffs where mountain meets the sea (99 km²);
- road valleys: within ~1 km of a graph road the land eases towards a 3 km smoothed surface
  (factor `0.75·exp(-(d/900)²)`), and a `road_dist` grid (312.5 m cells) lets GDScript calm the detail
  noise near roads. Without this the roads needed 55 viaducts in the test sector; now 10;
- `MasterTerrainModel` (GDScript) adds detail noise per class (mountains, cliffs, beaches, fields,
  quarries, urban flats) and gives `height(x, z)` and `class(x, z)` for any master point.

## Test sector 3D (phase 5)
Zone X 80–118 km, Z 36–72 km (38 × 36 km): Ciudad Central, Aeropuerto, Puerto Comercial, Villa Verde,
Represa del Norte. Code in `scripts/world/master_sector/`:

| File | What |
|---|---|
| `master_sector_definition.gd` | zone, local origin (99 000, 54 000), graph roads → 3D road chains, crossing splits, T junctions, spawn |
| `master_sector_region.gd` | static build (layout, profiles, junctions, pieces, landmarks) + streaming of 2 × 2 km sectors |
| `master_tile_terrain.gd` | one sector: 8 m grid (model sampled every 16 m), collision, meshes, water |
| `master_landmarks.gd` | runway pad (3 200 × 45 m), port (yard, 161 containers, 3 cranes), dam (540 × 50 m), barriers at the zone edge |
| `master_airport.gd` | the complete airport: taxiway A + 4 connectors, apron with 6 contact stands, 3 remote and 2 cargo stands, 12 parked aircraft, drop-off kerb, 2 car parks, cargo yard (no buildings since 2026-12-06); runway markings (piano keys, 09/27, touchdown zone, aiming point, edge lines), taxiway lines and holding positions, edge / threshold / taxiway / approach lights, signs, windsocks; the landside road from the end of S9 (`M_AEROPUERTO_ACCESO`, 2.6 km, not a graph road) |
| `master_town_planner.gd` | the plots of the urban zones (no buildings), pavements, town streets and access roads (a network joined to the map's roads) |
| `town_layout.gd` | one sector's town streets and access roads as data (worker thread) → draped asphalt strips |
| `veg_library.gd`, `veg_sector.gd`, `master_vegetation.gd` | the vegetation (below) |
| `materials/world/foliage_*.gdshader`, `veg_impostor.gdshader` | the vegetation's materials (distance bands, far pictures) |
| `master_sector_drive.gd/.tscn` | playable scene: same truck, controls, HUD, minimap, full map, dust, recovery as the current world |
| `master_sector_test.gd` | 21 checks (`--mastertest`), also run in CI |

Roads reuse `RoadBuilder` (same profiles, markings, guardrails, bridges, tunnels as the current world).
Streaming: sectors within ~3 km are computed on worker threads; their nodes (collision, meshes, roads,
furniture, streets, vegetation) are built on the main thread in jobs of ≤ 6 ms per frame; sectors behind
the truck are freed.

Open: full map → "Probar sector del mapa maestro" (back: "Volver al mundo actual").
Test: `godot --headless --path . --fixed-fps 60 res://scripts/world/master_sector/master_sector_drive.tscn -- --mastertest`.
Screenshots: `… -- --mastershots=<absolute dir>` (in `docs/screenshots/master_sector/`).

Results (desktop, 4 cores; no Android device test yet):
- 11 roads, 180.7 km in 3D (highway 65.0, main 48.1, secondary 67.7) of 181.0 km of graph in the zone;
  max offset from the graph 34.9 m (A4 curve), mean ≤ 0.5 m; 9 T junctions (gap ≤ 0.16 m, step 0 m);
  9 zone-edge exits matched; 123 pieces over 109 sectors; 10 bridges (all over dry valleys), A4 tunnel
  272 m (graph marks ~470 m).
- Drives (highway 6 km, to Aeropuerto 3.5 km, to Puerto 3.5 km): lane deviation ≤ 0.21 m, 0 frames
  over an unbuilt sector, sector edges identical (0.0000 m), road collision on the surface (6 470 rays).
- Static build ~10 s, start sectors ~3.5 s, ~600 ms per sector on a worker, largest main-thread job
  11 ms, `stream()` max 52 ms (one spike), memory 317 MB (peak 419 MB).

Limits: no device test; thin rivers of the image are not in the land cover; highway interchanges are
at-grade T junctions; the A4 tunnel is shorter than on the graph (trimmed to rock cover); the port's
road node is 667 m from the port symbol; the rest of the map (≈ 12 000 km²) is not built in 3D.

## Buildings and airport (2026-12-05; the buildings were removed on 2026-12-06, see below)
The user's models are the main source in the city and the town centres: Ciudad Central's core is
towers (scale 0.8–1.2), the rings and Villa Verde's centre brick buildings and the brick block, all
turned to their street with one of a few realistic tints. Houses, farms, warehouses, shops, offices
and apartment blocks are not in the packs and are made by `BuildingKit` (per-type palettes, no random
colours). The urban zones get a 128 m grid of 7 m town streets (stops at the map roads), and each
building gets an asphalt access road (draped on the terrain, visual only) to the nearest road, town
street or a neighbour's access road (about 90 % joined; the rest are blocked by other buildings). The airport is `master_airport.gd` (above).

Recorded for the next phase (NOT done yet, waiting for the building review):
- A: the white edge lines sit too far inside the road: move them to the real edge of the driving lane
  and keep a paved shoulder outside them.
- B: the central concrete barrier is continuous: openings only at interchanges, ramps or designated
  crossovers (about every 5–8 km, adapted to the layout) with safe U-turns; none for lane changes.

## Not done yet (phases 6–8)
3D for the other sectors, LOD for distant sectors, origin shifting (float32), traffic, economy/cargo,
regional weather, in-game GPS screen.

## No buildings, vegetation (2026-12-06)
Every building was removed from the master map: the city and town buildings (the user's three packs
and the made types), the farms, and the airport's terminal, jet bridges, tower, hangars, fire
station, cargo terminal, warehouse and fuel tanks; the packs and the building scripts are deleted.
Kept: roads, bridges, tunnels, rivers, the dam, terrain, the town streets, the access roads (to the
empty plots), the runway, taxiway, aprons, stands, markings, lights, aircraft and car parks.

The vegetation uses only the user's three packs (`assets/models/vegetation/`, CC BY 4.0), prepared
by `tools/build_vegetation.gd` (16 species, `data/vegetation/`). Per sector, on the worker thread,
`MasterVegetation.plan` visits every 8 m terrain vertex and decides from the master map's land
cover, height, slope, water and roads:
- region (biome noise, several km across, + height): pine forests (≈96 % pines, all above 620 m),
  leafy forests (≈96 % leafy), mixed forests; riverside trees and bushes (rivers and lakes, not
  the sea); open parks in the urban zones; hedgerows of bushes and a few trees along the rural
  roads; copses, bushes and plants on open land; few on fields; small plants under the trees;
- nothing on roads (trees ≥ 7 m, bushes ≥ 4 m from the paved edge), paved areas, the airfield,
  water, beaches, quarries, slopes over ~44°, above 920 m; only grass within 35 m of paved areas
  and junction fillets and within 50 m of a junction's centre (sight lines).
Drawing (main thread): one MultiMeshInstance3D per species and level of detail; the shaders draw
each instance only in its distance band from the truck (models up to 70 m for pines / 22 m for
leafy trees, the lighter copies up to 200 / 80 m, then the far pictures up to 3.2 km in one
MultiMesh per 1 km chunk, every second one left out beyond 1.6 km); the rings are cut again when
the truck has moved 12 m (≈ 3 ms); grass in 16 m cells within 55 m of the truck; trunk collision
from a pool of 160 cylinders (layer 2) within 45 m. Freed with the sectors.

Measured (desktop, `--mastertest` run, 56 sectors): ~0.74 million trees, 1 km regions 25 pine / 54
leafy / 133 mixed; plan ~0.3 s per sector (worker thread), memory 476 MB (peak 659 MB); in the
screenshots 160–380 draw calls and 0.3–1.9 million triangles per frame (the densest leafy forest).
