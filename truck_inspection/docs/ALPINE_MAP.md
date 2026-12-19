# Swiss Alpine Map (the game's world since 17 Dec 2026)

The game's only world is built from the owner's picture "Swiss Alpine Map – Truck Simulator"
(`source_originals/alpine_map/mapa_alpino_suizo.png`, 1672 × 941 px, not exported). The owner's
words: "borrar el mapa que está ahorita y hacer este nuevo, solo pon pinos, quítale los árboles y
deja todo lo demás tal y como está"; their choices: the picture's own size (70 × 60 km) and a
working workshop at every garage symbol.

## What was removed

- The previous world, the "Swiss Alps" map of three reference images (7 Dec 2026): its data
  `data/swiss_map/`, its builder `tools/swiss_map/build_swiss_map.py` and its pictures
  `docs/swiss_map/`. Its three reference images stay in `source_originals/swiss_map/` (originals
  are never deleted). The checkpoint with that map is the commit before this one.
- The single workshop near Lüen (that place does not exist any more): the same workshop now
  stands at every garage of the new map.

## Scale and frame

- 70 km × 60 km (4 200 km², the picture's caption). The picture is a slanted bird's-eye painting:
  one picture pixel is 41.9 m east–west and 63.8 m north–south. The builder stretches it to a top
  view of 1750 × 1500 px at 40 m per pixel; that top view is the frame of the 3D world, the big map
  and the minimap (X east, Z south, origin at the top-left corner).
- 35 × 30 streaming sectors of 2 km. The scene works in local metres = world − (35 000, 30 000), so
  the physics stays within ±35 km of the origin (float precision better than 4 mm).
- The scale bar painted on the picture (20 km ≈ 300 px) would make a 110 km map; the caption's
  70 × 60 km is used.

## Build pipeline

`python3 tools/alpine_map/build_alpine_map.py source_originals/alpine_map data/alpine_map docs/alpine_map`
(about 3 minutes; numpy, scipy, Pillow) writes:

- `data/alpine_map/alpine_map.json`: nodes, roads and segments (polylines in metres), tunnels, dams,
  places (the 6 towns: Bergtal, Alpingen, Rothenbach, Edelbach, Seeberg, Matterfeld; the 5
  construction zones), sites (the picture's symbols: 13 fuel stations, 8 garages, 5 construction
  zones; for each the nearest road point and direction), labels, lakes, land cover (40 m cells).
- `data/alpine_map/alpine_terrain.json`: 40 m grids (land height, water level, signed distance to
  water, distance to the nearest road, rock/snow share), the two dams, the tunnel ridges.
- `terrain_color.png` (the land's colour, roads, labels and symbols painted out) and `map_big.png`
  (the picture as a top view: the in-game full map with its symbols and legend).
- `docs/alpine_map/trazado_carreteras.jpg` (the traced roads over the picture), `alturas.jpg`,
  `cobertura.png` (land cover).

Roads (since 19 Dec 2026): from the owner's three marked copies of the picture
(`source_originals/alpine_map/marcas_carreteras.jpg`, `marcas_agua.jpg`, `marcas_puentes.jpg`; red =
paved road, green = dirt road, blue = water, yellow = bridges and elevated roads). Their words:
"solo identifica y créalo, no lo hagas exacto a como te lo marqué porque está irregular, guíate con
el mapa original". `tools/alpine_map/drawing.py` takes each colour as the difference between the
marked copy and the original, thins the strokes to centre lines, closes the small gaps of the hand
drawing, builds a graph (junctions, ends, short stubs dropped) and sorts the roads: a red road
mostly on the picture's wide grey bands is a highway, a long red road a main road, a short one a
secondary road, a green road a dirt road (new road type: 3.5 m lanes, no shoulder, gravel colour,
40 km/h). The builder then follows the picture's painted road near each drawn line (12 px
corridor), so the roads are smooth and sit where the picture paints them. 66 roads, about 666 km
(highway 256, main 341, secondary 11, dirt 58).
Crossings: inside a yellow mark, and wherever a highway crosses another road, the roads do not
meet: one passes over the other on a raised deck (8 m clear, `overpasses` in the data, 3);
elsewhere crossing roads meet at a junction. Forks that leave a junction crossing each other are
untangled. A node placed off the real meeting point (two of its roads leave it side by side,
one inside the other, for 64-224 m, then part: 17 nodes) moves to where they part and the shared
stubs go (`relocate_tips`); where that is not enough, the lesser road is detached and meets the
other one in a T-junction where it leaves it (`detach_parallel`, 3 places). Water: the blue outlines decide which of the picture's water is real water (lakes and
rivers), narrow blue strokes add a river line; bridges stand where a road crosses that water or a
yellow mark. No tunnel is drawn, so there are none now; the two dams keep the drawn road that
crosses them on their crest. Sites farther than 2.6 km from a drawn road are left out (fuel_01, fuel_02).

Heights: node heights relaxed until every road meets its grade (highway 4.5 %, main 6 %,
secondary 7 %); valley floors from the roads; the land rises from the meadows, fields, towns and
water; the picture's peaks (rock and snow, and a hand-placed list of its painted mountains) rise to
about 3 000 m; the forested rim of the map is hill country.

## In the game

- Terrain, roads, bridges, tunnels, junctions, buildings, horizon: the same systems as before
  (`MasterSectorRegion` and friends), reading the new data.
- Pines only: `VegLibrary.PINES_ONLY` (every tree of the woods, the roadside rows, the towns and
  the horizon is one of the three pines; the elm stays in the library, unused).
- Towns: the 6 towns of the picture (procedural alpine buildings around their centres).
- Fuel stations: one at each fuel symbol of the picture (`MasterTownPlanner`), none elsewhere.
- Workshops: `WorkshopSite` / `WorkshopBuilder` build the same hall, inspection pit and service bay
  at every garage symbol (8; the two symbols side by side at Seeberg are one), 175 m from its road,
  square to it, on dry ground clear of other roads, with an access road. `WorkshopBay` offers the
  OPEN WORKSHOP button in whichever hall the truck stands. On the maps and in the GPS as
  "Taller de camiones · <town>".
- Construction zones (`ConstructionSites`): a level dirt pit with spoil heaps, gravel, site cabins,
  boxy excavators and dump trucks, and a board at the gate. Scenery only: there is no earth-moving
  job in the game.
- Dams (`MasterLandmarks`): a concrete wall under each crest road.
- The truck starts on the highway next to the fuel station east of Seeberg, on a straight, level stretch. The save keeps the truck's place under
  the scene id "alpine_map": a place saved on the old map is not used (the truck starts at the map
  start), money and owned items are kept.

## Tests

`godot --headless --path . --fixed-fps 60 res://scenes/world_drive.tscn -- --worldtest`
(`SwissWorldTest`, `scripts/world/swiss_world_test.gd`, checks adapted to the new map);
screenshots with `-- --worldshots=<dir>` (needs a display). The workshop test drives into the
first workshop (Bergtal).
