# Master world map V2.0 (phases 1–3: data only)

Source image: `source_originals/master_map_v2/truck_drive_mapa_general_v2.png` (1536 × 1024 px,
MD5 49004d6e79d0d69755715d8d4a0bc4e1). Nothing of this is drawn in the game yet.

## Frame
- 120 000 m (X, east) × 110 000 m (Z, south), origin at the north-west corner, 1 unit = 1 m, 13 200 km².
- The whole image is the whole world: 78.125 m/px in X, 107.42 m/px in Z (the image is stretched
  differently in each axis). The image's scale bar (50 km = 288 px) would make the world 267 km wide;
  it contradicts the stated size and is ignored.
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

## Roads (traced, km)
| Type | Traced | Map legend | Speed car/truck | Lanes |
|---|---|---|---|---|
| highway (A1–A4) | 294.1 | 198 | 120/90 | 2+2 |
| main (N1–N7) | 339.8 | 276 | 90/80 | 1+1 |
| secondary (S1–S17) | 358.5 | 342 | 70/60 | 1+1 |
| rural (R1–R12) | 196.9 | 410 | 40/40 (gravel) | 1+1 |
| **total** | **1 189.3** | **1 226** | | |

About 211 km of that is not on a visible line (under labels/icons, or straight gaps where the trace
failed). Network: 69 nodes, 82 segments, 1 component, 4 crossings (1 grade-separated), 8 bridges,
2 tunnels (A2 1.4 km, A4 1.2 km), 16 dead ends. The legend's per-type km do not match the drawn
lines at 120 km wide; the total does (−3 %).

## Not done yet (phases 4–8)
3D terrain per sector, road meshes, sector streaming + LOD, origin shifting (float32), traffic,
economy/cargo, regional weather, in-game GPS screen.
