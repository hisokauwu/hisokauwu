## Master world of Truck Drive (map V2.0): the fixed frame of the 120 × 110 km world.
##
## Phase 1–3 data, traced from the master map image by tools/master_map/trace_master_map.py into
## data/master_map/master_map_v2.json. Nothing here is drawn yet: this is the coordinate system,
## the places, the land cover and the road graph that the later phases (terrain sectors, roads,
## streaming, traffic, economy) build on. The coordinates never change between phases.
##
## Frame: X east (0 = west edge … 120 000 m), Z south (0 = north edge … 110 000 m), Y up.
## 1 unit = 1 m. Master coordinates are stored as float64 (GDScript float) or Vector2 (float32 is
## precise to < 1 cm up to 120 km, enough for data; the streaming phase will keep the physics near
## the origin by shifting it).
class_name MasterWorld
extends RefCounted

const DATA_PATH := "res://data/master_map/master_map_v2.json"
const WIDTH_M := 120000.0 ## X
const LENGTH_M := 110000.0 ## Z
const AREA_KM2 := 13200.0
const SECTOR_M := 2000.0 ## streaming sector size
const SECTORS_X := 60
const SECTORS_Z := 55
const IMAGE_PX := Vector2(1536.0, 1024.0) ## the master map image the world is traced from
## Fit of the image into the world (V2.1, isotropic: the image is not stretched). 1 px = 78.125 m
## in X and in Z; the image is 120 km wide (the whole world) and 80 km tall, centred north-south:
## it covers Z 15 000 .. 95 000 m. North and south of it (15 km each) the world continues the
## image's edge rows (land cover only; no roads or places there).
const IMAGE_M_PER_PX := 78.125
const IMAGE_OFFSET := Vector2(0.0, 15000.0)

var data: Dictionary
var places: Array = [] ## Dictionaries: id, name, region, kind, cargo, x, z, node, …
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


## Area of a sector in master metres (60 × 55 sectors of 2 × 2 km tile the world exactly).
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


## Land cover class name at (x, z): sea, lake_river, snow, urban, quarry, beach, mountain, forest,
## grassland, fields, no_data (no_data: under the legend, title or photo of the image).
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
