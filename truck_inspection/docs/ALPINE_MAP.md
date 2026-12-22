# Swiss Alpine Map (the game's world since 17 Dec 2026)

The game's only world is built from the owner's picture "Swiss Alpine Map – Truck Simulator".
Since 21 Dec 2026 it is their second, cleaner version of it (`source_originals/alpine_map/mapa_alpino_v2.png`,
1672 × 941 px, not exported; the first picture and the owner's marked copies of it stay beside it).
The owner's words (21 Dec 2026): reproduce the picture faithfully — six small Swiss towns, snowy
mountains and large forests, turquoise lakes and rivers, highways and secondary roads, tight bends
and zigzag mountain roads, well-defined rural ways, fuel stations and workshops, quarries for earth
transport, bridges and tunnels; no road that leads nowhere, every road connected, bridges and tunnels
with a way in and out, accesses for trucks to every town, workshop, fuel station and quarry, no
floating or cut roads.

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
  places (the 6 towns: Bergtal, Alpingen, Rothenbach, Edelbach, Seeberg, Matterfeld; the 6
  construction zones), sites (the picture's symbols: 14 fuel stations, 4 garages (the two side by
  side at Seeberg are one), 6 construction zones; for each the nearest road point and direction),
  labels, lakes, land cover (40 m cells).
- `data/alpine_map/alpine_terrain.json`: 40 m grids (land height, water level, signed distance to
  water, distance to the nearest road, rock/snow share), the two dams, the tunnel ridges.
- `terrain_color.png` (the land's colour, roads, labels and symbols painted out) and `map_big.png`
  (the picture as a top view: the in-game full map with its symbols and legend).
- `docs/alpine_map/trazado_carreteras.jpg` (the traced roads over the picture), `alturas.jpg`,
  `cobertura.png` (land cover).

Roads (since 21 Dec 2026): traced by hand on the second picture (`tools/alpine_map/picture_v2.py`,
original picture px): about 70 junctions and 38 roads (8 highways A1–A8, 12 main roads, 12 secondary
roads, 6 rural ways into the quarries), about 700 km. Between two junctions the hand-placed points
only say which painted road to follow: a path search over the picture keeps every stretch on the
picture's grey asphalt (found by colour: grey, unsaturated, in thin bands), and each junction snaps
onto the centre of the asphalt next to it. Then the network is cleaned: junctions placed off the real
meeting point move to where the roads part (`relocate_tips`), a lesser road running inside another
one meets it in a T-junction where it leaves it (`detach_parallel`), a road crossing the main road
just before its own junction meets it at the crossing (`cross_cut`), and folds (a line coming back
on itself near a node) are taken out (`defold`). No raised crossings are needed now.
Tunnels: the picture paints six portals; five tunnels run right through their mountains, with the
road going on at both portals: Westtunnel (14.1 km, under the western peak, from the north-west
quarry to the western highway), Bergtunnel (9.4 km, under the northern peak), Nordtunnel (2.0 km),
Osttunnel (4.7 km, the A7 into the north-east valley) and Kurventunnel (4.1 km, the A5 through the
eastern spur). Bridges: where a road crosses water (the builder's terrain model) or a valley; the
arched bridge of the picture (Staumauer Mitte) and the big dam (Staumauer Ost) carry their road on
the crest. Quarries: each of the six has a rural way that ends inside its pit. Water: the picture's
blue inside hand-set zones (lakes, the central river along its course, the canyon lake).
`tools/alpine_map/check_network.py data/alpine_map/alpine_map.json` checks the rules above on the
data (one network, a road ends only inside a quarry, every quarry reached, every tunnel with road on
both sides, every town on a road, every fuel station and garage by its road).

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
  at every garage symbol (4; the two symbols side by side at Seeberg are one), 175 m from its road,
  square to it, on dry ground clear of other roads, with an access road. `WorkshopBay` offers the
  OPEN WORKSHOP button in whichever hall the truck stands. On the maps and in the GPS as
  "Taller de camiones · <town>".
- Construction zones (`ConstructionSites`): a level dirt pit with spoil heaps, gravel, site cabins,
  boxy excavators and dump trucks, and a board at the gate. Scenery only: there is no earth-moving
  job in the game.
- Tunnels: their road, lining, lights and walls are built per sector like the open road (a long
  tunnel is cut at the sector borders; the portal blocks only at the real portals), so each part
  is there when the truck nears it.
- Dams (`MasterLandmarks`): a concrete wall under each crest road, built at a real dam's size
  (420 and 520 m of the data; the picture draws them 5-6 km wide). The wall follows the road
  section by section (12 m), its top 0.6 m under the deck, down to the valley floor, so the road
  always runs on its crest; no section where the valley is under 3 m deep. The world test checks
  that no road point lies inside a section. The valley below is at the reservoir's level (the
  builder gives a river near a lake its lake's level), so only a few metres of wall stand clear.
- The truck starts on the A1 south of Edelbach, by its fuel station, on a straight, level stretch. The save keeps the truck's place under
  the scene id "alpine_map_v2": a place saved on an older map (or on the first version of this one)
  is not used (the truck starts at the map start), money and owned items are kept.

## Tests

`godot --headless --path . --fixed-fps 60 res://scenes/world_drive.tscn -- --worldtest`
(`SwissWorldTest`, `scripts/world/swiss_world_test.gd`, checks adapted to the new map);
screenshots with `-- --worldshots=<dir>` (needs a display). The workshop test drives into the
first workshop (Seeberg). The world test also drives through a tunnel and into a quarry.
