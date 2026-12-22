## The world of Truck Drive: the Swiss Alpine Map (one world, since 17 Dec 2026; the earlier
## Swiss Alps map of three reference images and the test maps before it were removed).
##
## Built from the owner's picture "Swiss Alpine Map - Truck Simulator"
## (source_originals/alpine_map/mapa_alpino_v2.png, the owner's second picture of 21 Dec 2026) by tools/alpine_map/build_alpine_map.py into
## data/alpine_map/alpine_map.json: the towns, the picture's symbols (fuel stations, garages,
## construction zones), the road graph, the dams and the land cover. The 3D world, the big map and
## the minimap all use this one frame, so a place, a road or the truck is at the same spot on all.
##
## Frame: X east (0 = west edge … 70 000 m), Z south (0 = north edge … 60 000 m), Y up. 1 unit =
## 1 m: the picture's own size (70 km x 60 km). The picture is a slanted bird's-eye painting of
## 1672 x 941 px; the builder stretches it to a top view of 1750 x 1500 px, 40 m per pixel, with no
## offset: top-view pixel (px, py) is at (40·px, 40·py).
class_name MasterWorld
extends RefCounted

const DATA_PATH := "res://data/alpine_map/alpine_map.json"
const WIDTH_M := 70000.0 ## X
const LENGTH_M := 60000.0 ## Z
const AREA_KM2 := 4200.0
const SECTOR_M := 2000.0 ## streaming sector size
const SECTORS_X := 35
const SECTORS_Z := 30
const IMAGE_PX := Vector2(1750.0, 1500.0) ## the picture as a top view
const IMAGE_M_PER_PX := 40.0
const IMAGE_OFFSET := Vector2(0.0, 0.0)
const BIG_MAP := "res://data/alpine_map/map_big.png" ## the picture (names, symbols, legend): the big map
const TERRAIN_COLOR := "res://data/alpine_map/terrain_color.png" ## the land's colour, roads and symbols painted out

var data: Dictionary
var places: Array = [] ## Dictionaries: id, name, region, kind, cargo, x, z, node, …
var labels: Array = [] ## map-only names: lakes, the dams, road numbers {name, kind, x, z}
var sites: Array = [] ## the picture's symbols: fuel stations, garages, construction zones {id, kind, x, z, road_point, road_dir, …}
var dams: Array = [] ## the dams (the road runs over their crest)
var graph: MasterRoadGraph
var land_cover_size := Vector2i.ZERO
var land_cover_cell := 500.0
var land_cover_names: PackedStringArray
var _land_cover := PackedByteArray()


## Loads the master map data. Returns null (and prints why) if the file is missing or broken.
static func load_default() -> MasterWorld:
	return load_from(DATA_PATH)


static func load_from(path: String) -> MasterWorld:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("MasterWorld: cannot open %s" % path)
		return null
	var parsed = JSON.parse_string(f.get_as_text())
	if not parsed is Dictionary:
		push_error("MasterWorld: %s is not valid JSON" % path)
		return null
	var w := MasterWorld.new()
	w.data = parsed
	w.places = parsed.get("places", [])
	w.labels = parsed.get("labels", [])
	w.sites = parsed.get("sites", [])
	w.dams = parsed.get("dams", [])
	w.graph = MasterRoadGraph.from_data(parsed)
	w._read_land_cover(parsed.get("land_cover", {}))
	return w


func _read_land_cover(lc: Dictionary) -> void:
	if lc.is_empty():
		return
	land_cover_cell = float(lc["cell_m"])
	land_cover_size = Vector2i(int(lc["size"][0]), int(lc["size"][1]))
	land_cover_names = PackedStringArray(lc["classes"])
	_land_cover.resize(land_cover_size.x * land_cover_size.y)
	var k := 0
	for row in lc["rows_rle"]:
		var s: String = row
		var num := 0
		for ch in s:
			var c := ch.unicode_at(0)
			if c >= 48 and c <= 57:
				num = num * 10 + (c - 48)
			else:
				for i in num:
					_land_cover[k] = c - 97
					k += 1
				num = 0
	assert(k == _land_cover.size())


# ---------------------------------------------------------------- frame and sectors

## True if (x, z) is inside the world.
static func contains(x: float, z: float) -> bool:
	return x >= 0.0 and x <= WIDTH_M and z >= 0.0 and z <= LENGTH_M


## Master position of a pixel of the master map image.
static func image_to_world(px: Vector2) -> Vector2:
	return IMAGE_OFFSET + px * IMAGE_M_PER_PX


static func world_to_image(p: Vector2) -> Vector2:
	return (p - IMAGE_OFFSET) / IMAGE_M_PER_PX


## The part of the world the image covers (master metres).
static func image_rect() -> Rect2:
	return Rect2(IMAGE_OFFSET, IMAGE_PX * IMAGE_M_PER_PX)


## Sector (column, row) holding (x, z); the east and south edges belong to the last sector.
static func sector_of(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(int(floor(x / SECTOR_M)), 0, SECTORS_X - 1), clampi(int(floor(z / SECTOR_M)), 0, SECTORS_Z - 1))


## Area of a sector in world metres (22 × 20 sectors of 2 × 2 km; the last row and column are cut).
static func sector_rect(s: Vector2i) -> Rect2:
	var x0 := s.x * SECTOR_M
	var z0 := s.y * SECTOR_M
	return Rect2(x0, z0, minf(SECTOR_M, WIDTH_M - x0), minf(SECTOR_M, LENGTH_M - z0))


static func sector_id(s: Vector2i) -> int:
	return s.y * SECTORS_X + s.x


## Sectors to have loaded around (x, z) within radius (m), nearest first (streaming rings).
static func sectors_around(x: float, z: float, radius: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var a := sector_of(x - radius, z - radius)
	var b := sector_of(x + radius, z + radius)
	for sz in range(a.y, b.y + 1):
		for sx in range(a.x, b.x + 1):
			var r := sector_rect(Vector2i(sx, sz))
			var nx := clampf(x, r.position.x, r.end.x)
			var nz := clampf(z, r.position.y, r.end.y)
			if Vector2(nx - x, nz - z).length() <= radius:
				out.append(Vector2i(sx, sz))
	out.sort_custom(func(p: Vector2i, q: Vector2i) -> bool:
		return sector_rect(p).get_center().distance_squared_to(Vector2(x, z)) < sector_rect(q).get_center().distance_squared_to(Vector2(x, z)))
	return out


# ---------------------------------------------------------------- places and land cover

func place(id: String) -> Dictionary:
	for p in places:
		if p["id"] == id:
			return p
	return {}


func place_position(id: String) -> Vector2:
	var p := place(id)
	return Vector2(float(p["x"]), float(p["z"])) if not p.is_empty() else Vector2(NAN, NAN)


## Land cover class name at (x, z): lake_river, snow, urban, rock, mountain (dark alpine scrub),
## forest, grassland (sea, beach, fields and no_data stay in the list, unused).
func land_cover_at(x: float, z: float) -> String:
	if _land_cover.is_empty() or not contains(x, z):
		return ""
	var cx := clampi(int(x / land_cover_cell), 0, land_cover_size.x - 1)
	var cz := clampi(int(z / land_cover_cell), 0, land_cover_size.y - 1)
	return land_cover_names[_land_cover[cz * land_cover_size.x + cx]]


## Land cover class index at (x, z) (index into land_cover_names), -1 outside the world.
func land_cover_class_index(x: float, z: float) -> int:
	if _land_cover.is_empty() or not contains(x, z):
		return -1
	var cx := clampi(int(x / land_cover_cell), 0, land_cover_size.x - 1)
	var cz := clampi(int(z / land_cover_cell), 0, land_cover_size.y - 1)
	return _land_cover[cz * land_cover_size.x + cx]


## Share (0..1) of the cells of a class within radius of (x, z).
func land_cover_share(x: float, z: float, radius: float, cls: String) -> float:
	var n := 0
	var hit := 0
	var step := land_cover_cell
	var r := -radius
	while r <= radius:
		var q := -radius
		while q <= radius:
			if Vector2(r, q).length() <= radius and contains(x + r, z + q):
				n += 1
				if land_cover_at(x + r, z + q) == cls:
					hit += 1
			q += step
		r += step
	return float(hit) / float(maxi(n, 1))


## Distance (m, to the nearest cell centre) from (x, z) to land cover of class cls, or INF beyond max_m.
func distance_to_class(x: float, z: float, cls: String, max_m: float) -> float:
	var best := INF
	var k := land_cover_names.find(cls)
	if k < 0:
		return best
	var c := land_cover_cell
	var r := int(ceil(max_m / c))
	var cx := int(x / c)
	var cz := int(z / c)
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var ix := cx + dx
			var iz := cz + dz
			if ix < 0 or iz < 0 or ix >= land_cover_size.x or iz >= land_cover_size.y:
				continue
			if _land_cover[iz * land_cover_size.x + ix] == k:
				var d := Vector2((ix + 0.5) * c - x, (iz + 0.5) * c - z).length()
				if d < best and d <= max_m:
					best = d
	return best
