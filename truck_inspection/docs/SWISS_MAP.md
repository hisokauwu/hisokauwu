# Swiss Alps world (the game's world since 7 Dec 2026)

The game's only world is the Swiss Alps map rebuilt from the owner's three reference images
(`source_originals/swiss_map/`, not exported):

| Image | File | Role |
|---|---|---|
| IMAGE 1 | `imagen1_relieve_color.png` | Look of the 3D world: meadows, forests, rock, snow, lakes, rivers, settlements |
| IMAGE 2 | `imagen2_carreteras.png` | Road geometry: every road, hairpin, pass and tunnel is traced from it |
| IMAGE 3 | `imagen3_nombres_leyenda.png` | Names, legend, markers: the full map shows it as it is |

All three are 1324 × 1188 px and aligned pixel for pixel.

## Removed maps

- The old regions world "Valle Grande" / "Valle Alto": `scripts/world/regions/*`,
  `scripts/world/region_registry.gd`, `tools/bake_region.gd`, `tools/region_probe.gd`, the baked
  `data/regions/*_natural.res` (CI artefacts), the old `world_drive.gd` body.
- The master map V2 and its test sector (Ciudad Central, airport, port): `data/master_map/*`,
  `tools/master_map/*`, `source_originals/master_map_v2/*`, `master_map_test.gd`,
  `master_airport.gd`, `master_sector_drive.gd/.tscn`, `docs/MASTER_MAP.md`, `docs/master_map/`.
- Kept as shared infrastructure: `WorldRegion`, `RoadPath`, `RoadProfile`, `RoadBuilder`,
  `StructureBuilder`, `WorldTerrain`, `RegionDefinition`, `RegionNaturalCache` (used by
  `WorldTerrain`), `WorldMinimap`, `WorldFullMap`, `RoutePlanner`, `TimeOfDay`, `TruckRecovery`,
  `WheelDust`, `WorldHud`, the master-sector streaming (`MasterSectorRegion`, `MasterTileTerrain`,
  `MasterTownPlanner`, `MasterVegetation`, `VegLibrary`, `VegSector`), `MasterWorld`,
  `MasterRoadGraph`, and `WorldTest` (the truck-driving test helpers that `SwissWorldTest` extends).
- The checkpoint before the rebuild is commit `a31c25b`.

## Scale and frame

- 32 m per image pixel: the world is 42 368 × 38 016 m (1 610 km²), streamed in 22 × 20 sectors of
  2 km. The map and the 3D world use one frame: image pixel (px, py) is world (px·32, py·32);
  the scene works in local metres = world − (21 184, 19 008) (the map's centre), so the physics
  stays within ±21 km of the origin.
- IMAGE 3's scale bar (about 79 m per pixel) would make a 105 × 94 km map. 32 m/px was chosen to
  keep loading time, memory and float precision suitable for a phone while keeping the roads'
  shapes (hairpins included) at truck scale. The images are never stretched or rotated.

## Build pipeline

`python3 tools/swiss_map/build_swiss_map.py source_originals/swiss_map data/swiss_map docs/swiss_map`
(about 25 s; numpy, scipy, Pillow) writes:

- `data/swiss_map/swiss_map.json`: nodes (88), the 39 roads (A1, A7, N1–N4, S01–S33) and their 112
  segments (points in metres), tunnels, places (31, from IMAGE 3), labels, lakes, land cover
  (32 m cells, the classes of IMAGE 1; its bright patches below 1 500 m, sunlit rock of the painted
  relief, are rock, not snow).
- `data/swiss_map/swiss_terrain.json`: 32 m grids: land height, water level, signed distance to
  water, distance to the nearest road, "high" (snow / rock share); reservoir, dam, tunnel ridges.
- `terrain_color.png`: the ground colour of the 3D world: IMAGE 1's land-cover classes with IMAGE 1's
  own hue, without its painted relief shading (that shading lit again in 3D gave dark blotches and
  washed-out slopes). Roads, symbols and drawn rivers are painted out with the class around them.
- `map_big.png` (IMAGE 3, the full map). The minimap draws `terrain_color.png` (at the 1–2 km the
  minimap shows, IMAGE 1's painted symbols would be 32 m blocks) with the roads as lines in IMAGE 3's
  colours.
- `docs/swiss_map/trazado_carreteras.jpg` (the traced roads over IMAGE 2) and `alturas.jpg`.

Road tracing: hand-placed nodes and via points on IMAGE 2's roads; A* between them over a cost map
(IMAGE 2's road band 1, its edge 4, grey valley 10, elsewhere 40) inside a corridor; loops removed,
smoothed, resampled to 8 m; the 1-pixel staircase's back-and-forth steps removed (`unzig`). At
the nodes the traces ran into the node pixel from both sides and made hooks (turns of 90-175° in
20 m, even on the A1): where a road goes on through a node, the stretch within 60-170 m of it is
one smooth curve and the node moves onto it (`fair_nodes`; where the road turns back at the node, a half circle of at least 22 m); the other roads at the node start
there. Where IMAGE 2 draws a lower road in the same band as a higher one, its line is pushed out
beside it (`separate_roads`), and where two roads still cross away from a node the crossing becomes
a node of both, built as a crossroads (`split_crossings`, 10 of them). Heights: node heights relaxed until every road meets its grade
(highway 4.5 %, main 6 %, secondary 7 %, rural 8 %); valley floors from the roads; mountains rise
from IMAGE 2's grey valley areas, higher where IMAGE 1 shows rock and snow; lakes and rivers where
IMAGE 1 has them (no water under a road that runs along a shore or river for more than a few
pixels, nor at a node: embankments, not bridges hundreds of metres long); ridges over the four tunnels; the Altiga dam.

## In the game

- `scenes/world_drive.tscn` → `WorldDrive` (`scripts/world/world_drive.gd`): loading screen, static
  steps of `MasterSectorRegion` (materials, overview terrain, layout from the road graph, vertical
  profiles, junctions, road pieces per sector, landmarks), the sectors around the start, then the
  unchanged driving scene. Sectors stream around the truck (built within 2.6 km, freed past 3.8 km).
- Terrain shader `materials/world/alpine_terrain.gdshader`: `terrain_color.png` as the large-scale
  albedo, noise detail, rock on steep slopes, snow above about 2 350 m and on IMAGE 1's snowfields.
- Roads: `RoadProfile` highway (2+2 with median barrier, openings at the junctions and designated
  U-turn crossovers only), main, secondary, rural (no median barrier); automatic bridges, the four
  tunnels of the map (lit), guardrails, markings.
- Buildings: `AlpineBuildings` (`scripts/world/master_sector/alpine_buildings.gd`) builds every
  plot of `MasterTownPlanner` procedurally: chalets, village houses, apartments, hotels, shops,
  restaurants, workshops, barns, farms, warehouses, industry, fuel stations, a truck stop. One mesh
  and one material (`materials/world/alpine_building.gdshader`) per sector, one collision box per
  body, drawn up to 2.4 km.
- Vegetation: the owner's packs only (`data/vegetation/`, built from
  `assets/models/vegetation/`); leafy and mixed woods in the low valleys, conifers above about
  1 300 m, up to the tree line (1 950 m); forest density from IMAGE 1.
- Maps: the minimap draws IMAGE 1's landscape colours, the full map IMAGE 3 with a legend in IMAGE 3's style; roads on
  top in IMAGE 3's colours; GPS routes run on the road graph.
- Exterior camera: `WorldDrive` sets the chase camera's exported distance 8 m (was 11) and height
  2.7 (was 3.6) at runtime; `driving_camera.gd`, the truck and the cabin view are unchanged.

## Tests

`godot --headless --path . --fixed-fps 60 res://scenes/world_drive.tscn -- --worldtest`
(`SwissWorldTest`, `scripts/world/swiss_world_test.gd`); screenshots with
`-- --worldshots=<dir>` (needs a display).
