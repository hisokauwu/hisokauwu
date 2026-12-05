## Natural landscape of the master world (phase 4): height, water, forest, fields and land cover
## at any master position (x east, z south, metres), from the coarse grids that
## tools/master_map/build_master_terrain.py computes from the master map image
## (data/master_map/master_terrain_v2.json) and the 500 m land cover of MasterWorld, refined with
## noise to 8 m detail. Read-only after load: safe to call from worker threads.
##
## The image has no heights: heights are modelled. Water (sea, rivers, the reservoir), the coast
## and the land cover classes are the image's.
class_name MasterTerrainModel
extends RefCounted

const DATA_PATH := "res://data/master_map/master_terrain_v2.json"
const LC_SEA := 0
const LC_WATER := 1
const LC_SNOW := 2
const LC_URBAN := 3
const LC_QUARRY := 4
const LC_BEACH := 5
const LC_MOUNTAIN := 6
const LC_FOREST := 7
const LC_GRASS := 8
const LC_FIELDS := 9

var world: MasterWorld
var data: Dictionary
var reservoir: Dictionary
var dam: Dictionary
var tunnel_ridges: Array = []
## Levelled ground of the places (towns, the port, the airport): Array of {"a", "b" (Vector2, a
## capsule from a to b), "r" (radius), "h" (target height), "k" (0..1 how much), "no_pit" (bool)}.
var flats: Array = []
## The airport's runway drawn on the map (master metres): centre, length, width, heading (east).
var runway := {"centre": Vector2(81640.0, 62810.0), "length": 3200.0, "width": 45.0}
var _g := {} ## name -> {w, h, cell, scale, type, bytes}
var _n_hills := FastNoiseLite.new()
var _n_ridge := FastNoiseLite.new()
var _n_fine := FastNoiseLite.new()
var _n_patch := FastNoiseLite.new()


static func load_default(p_world: MasterWorld = null) -> MasterTerrainModel:
	var m := MasterTerrainModel.new()
	m.world = p_world if p_world != null else MasterWorld.load_default()
	var f := FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null or m.world == null:
		push_error("MasterTerrainModel: cannot open %s" % DATA_PATH)
		return null
	m.data = JSON.parse_string(f.get_as_text())
	for k in m.data["grids"]:
		var gd: Dictionary = m.data["grids"][k]
		var raw := Marshalls.base64_to_raw(gd["gzip_b64"]).decompress(int(gd["bytes"]), FileAccess.COMPRESSION_GZIP)
		m._g[k] = {"w": int(gd["w"]), "h": int(gd["h"]), "cell": float(gd["cell_m"]), "scale": float(gd["scale"]),
			"type": str(gd["type"]), "bytes": raw}
		gd.erase("gzip_b64")
	m.reservoir = m.data["reservoir"]
	m.dam = m.data["dam"]
	m.tunnel_ridges = m.data["tunnel_ridges"]
	m._setup_noise()
	m._setup_flats()
	return m


## Places get level ground: the port at the quay height next to the sea, the airport around its
## runway (drawn east-west south-west of the airport symbol), towns and cities partly levelled.
func _setup_flats() -> void:
	for p in world.places:
		var c := Vector2(float(p["x"]), float(p["z"]))
		var h0 := grid("land_h", c.x, c.y)
		match str(p["kind"]):
			"port":
				flats.append({"a": c, "b": c, "r": 1800.0, "h": 3.5, "k": 1.0, "no_pit": true})
			"airport":
				var rc: Vector2 = runway["centre"]
				var half := Vector2(float(runway["length"]) * 0.5 + 300.0, 0.0)
				var hr := grid("land_h", rc.x, rc.y)
				flats.append({"a": rc - half, "b": rc + half, "r": 650.0, "h": hr, "k": 1.0, "no_pit": true})
				flats.append({"a": c, "b": c, "r": 900.0, "h": hr, "k": 1.0, "no_pit": true})
				# the terminal area, cargo and the landside road between the runway and the place
				flats.append({"a": Vector2(81500.0, 62420.0), "b": Vector2(84300.0, 62250.0), "r": 600.0, "h": hr, "k": 1.0, "no_pit": true})
			"city":
				flats.append({"a": c, "b": c, "r": 2600.0, "h": h0, "k": 0.7, "no_pit": true})
			"town", "industrial", "rest_area":
				flats.append({"a": c, "b": c, "r": 1300.0, "h": h0, "k": 0.6, "no_pit": true})


## Strongest place levelling at (x, z): Vector3(weight 0..1, target height, no-pit 0/1).
func flat_at(x: float, z: float) -> Vector3:
	var best := Vector3.ZERO
	var q := Vector2(x, z)
	for f in flats:
		var a: Vector2 = f["a"]
		var ab: Vector2 = f["b"] - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var d := q.distance_to(a + ab * t)
		var r: float = f["r"]
		var wgt := (1.0 - smoothstep(r * 0.55, r, d)) * float(f["k"])
		if wgt > best.x:
			best = Vector3(wgt, float(f["h"]), 1.0 if f["no_pit"] else 0.0)
	return best


func _setup_noise() -> void:
	_n_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_hills.seed = 7101
	_n_hills.frequency = 1.0 / 1400.0
	_n_hills.fractal_type = FastNoiseLite.FRACTAL_FBM
	_n_hills.fractal_octaves = 4
	_n_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_ridge.seed = 7202
	_n_ridge.frequency = 1.0 / 2600.0
	_n_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_n_ridge.fractal_octaves = 5
	_n_fine.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_fine.seed = 7303
	_n_fine.frequency = 1.0 / 160.0
	_n_fine.fractal_octaves = 2
	_n_patch.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_patch.seed = 7404
	_n_patch.frequency = 1.0 / 420.0


## Raw grid value at cell (i, j), clamped.
func _cell(g: Dictionary, i: int, j: int) -> float:
	var w: int = g["w"]
	i = clampi(i, 0, w - 1)
	j = clampi(j, 0, int(g["h"]) - 1)
	var b: PackedByteArray = g["bytes"]
	var k := j * w + i
	match g["type"]:
		"int8":
			return b.decode_s8(k)
		"int16":
			return b.decode_s16(k * 2)
		_:
			return b[k]


## Bilinear sample of a grid (cell centres at (i + 0.5) * cell), in its units.
func grid(name: String, x: float, z: float) -> float:
	var g: Dictionary = _g[name]
	var c: float = g["cell"]
	var fx := x / c - 0.5
	var fz := z / c - 0.5
	var i := floori(fx)
	var j := floori(fz)
	var tx := fx - i
	var tz := fz - j
	var a := lerpf(_cell(g, i, j), _cell(g, i + 1, j), tx)
	var b := lerpf(_cell(g, i, j + 1), _cell(g, i + 1, j + 1), tx)
	return lerpf(a, b, tz) * float(g["scale"])


## Land cover class weights at (x, z): bilinear blend of the 500 m cells (no_data cells take
## their nearest neighbour's class through the classes around them). Returns a PackedFloat32Array
## of 11 weights (index = class).
func class_weights(x: float, z: float) -> PackedFloat32Array:
	var wts := PackedFloat32Array()
	wts.resize(11)
	var c := world.land_cover_cell
	var fx := x / c - 0.5
	var fz := z / c - 0.5
	var i := floori(fx)
	var j := floori(fz)
	var tx := fx - i
	var tz := fz - j
	var lw := [(1.0 - tx) * (1.0 - tz), tx * (1.0 - tz), (1.0 - tx) * tz, tx * tz]
	var cells := [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i, j + 1), Vector2i(i + 1, j + 1)]
	var known := 0.0
	for q in 4:
		var cl := world.land_cover_class_index((cells[q].x + 0.5) * c, (cells[q].y + 0.5) * c)
		if cl >= 0 and cl < 10:
			wts[cl] += lw[q]
			known += lw[q]
	if known < 1e-4:
		wts[LC_FOREST] = 1.0
	elif known < 0.999:
		for k in 10:
			wts[k] /= known
	return wts


## Everything at one point: {"h", "level", "sdf", "forest", "field", "wet", "rock"}.
## h = natural ground height; level = water surface of the nearest water; sdf = signed distance to
## the water edge (m, + on land).
func sample(x: float, z: float) -> Dictionary:
	var land := grid("land_h", x, z)
	var lvl := grid("water_level", x, z)
	var sd := grid("water_sdf", x, z)
	var cl := grid("cliff", x, z)
	var w := class_weights(x, z)
	var mount := w[LC_MOUNTAIN] + w[LC_SNOW]
	var north := 1.0 - smoothstep(30000.0, 45000.0, z)
	var amp := 2.0 + (60.0 + 90.0 * north) * w[LC_MOUNTAIN] + 330.0 * w[LC_SNOW] + 16.0 * w[LC_FOREST] + 6.0 * w[LC_GRASS] \
		+ 2.0 * w[LC_FIELDS] + 0.5 * w[LC_URBAN] + 10.0 * w[LC_QUARRY]
	var detail := amp * _n_hills.get_noise_2d(x, z)
	detail += (w[LC_MOUNTAIN] * (60.0 + 200.0 * north) + w[LC_SNOW] * 260.0) * (_n_ridge.get_noise_2d(x, z) * 0.5 + 0.2)
	detail += (1.0 + 2.5 * mount) * _n_fine.get_noise_2d(x, z)
	# the graph's roads run in valleys: the small relief fades out within ~1.4 km of a road
	var calm := smoothstep(20.0, 450.0, sd) * lerpf(0.25, 1.0, smoothstep(150.0, 1400.0, grid("road_dist", x, z)))
	var h := land + detail * calm
	# towns sit on gently levelled ground
	h = lerpf(h, land + detail * 0.15 * calm, w[LC_URBAN] * 0.8)
	# places: no pit where the image's port and airport colours read as quarry (levelled below)
	var fl := flat_at(x, z)
	if fl.x > 0.0 and fl.z > 0.5:
		w[LC_QUARRY] *= 1.0 - minf(fl.x * 1.6, 1.0)
	# quarries and the open-pit mine: a stepped pit
	if w[LC_QUARRY] > 0.05:
		var q := w[LC_QUARRY]
		var pit := h - 38.0 * smoothstep(0.1, 0.8, q)
		var steps := floorf(pit / 7.0) * 7.0 + 1.2 * smoothstep(0.0, 1.0, fposmod(pit, 7.0) / 7.0)
		h = lerpf(h, steps, smoothstep(0.15, 0.6, q))
	# water and its edge
	var sea_like := lvl < 1.0
	if sd < 0.0:
		var deep := clampf(-grid("sea_sdf", x, z) * 0.012, 0.0, 38.0) if sea_like else minf(-sd * 0.05, 5.0)
		h = lvl - (1.6 + deep) * smoothstep(0.0, 22.0, -sd)
	elif sea_like:
		# coast: a beach rising 2 % from the water, or a cliff where the land cover is hilly
		var beach := lvl + 0.02 * sd
		var cliff := lvl + 34.0 * smoothstep(6.0, 42.0, sd) + 0.02 * sd
		var coast := lerpf(beach, cliff, cl)
		h = lerpf(coast, maxf(h, coast * cl), smoothstep(120.0, 650.0, sd))
	else:
		# river banks and the reservoir shore
		h = lerpf(lvl, maxf(h, lvl + 0.5), smoothstep(0.0, 40.0, sd))
	# places: levelled ground on land (towns, the airport, the port's quay height next to the sea)
	if fl.x > 0.0 and sd > 0.0:
		h = lerpf(h, fl.y + detail * 0.05 * calm, fl.x * smoothstep(0.0, 30.0, sd))
	var patch := _n_patch.get_noise_2d(x, z)
	var forest := clampf(w[LC_FOREST] * (0.75 + 0.5 * patch) + w[LC_MOUNTAIN] * 0.35 + w[LC_GRASS] * 0.12 * (patch + 0.4), 0.0, 1.0)
	forest *= smoothstep(15.0, 60.0, sd) * (1.0 - w[LC_URBAN]) * (1.0 - w[LC_QUARRY]) * (1.0 - w[LC_FIELDS] * 0.9) * (1.0 - w[LC_BEACH])
	var field := clampf(w[LC_FIELDS] * 1.2, 0.0, 1.0) * smoothstep(10.0, 40.0, sd)
	var wet := 1.0 - smoothstep(0.0, 35.0, sd)
	return {"h": h, "level": lvl, "sdf": sd, "forest": forest, "field": field, "wet": wet,
		"urban": w[LC_URBAN], "quarry": w[LC_QUARRY], "beach": w[LC_BEACH], "snow": w[LC_SNOW], "cliff": cl}


func height(x: float, z: float) -> float:
	return sample(x, z)["h"]


func water_level(x: float, z: float) -> float:
	return grid("water_level", x, z)


func water_sdf(x: float, z: float) -> float:
	return grid("water_sdf", x, z)
