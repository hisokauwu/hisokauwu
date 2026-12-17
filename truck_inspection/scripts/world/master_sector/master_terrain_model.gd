## Natural landscape of the Swiss Alps world: height, water, forest, meadows and land cover at any
## world position (x east, z south, metres), from the 32 m grids that
## tools/alpine_map/build_alpine_map.py makes from the owner's picture
## (data/alpine_map/alpine_terrain.json) and the land cover of MasterWorld, refined with noise to 8 m
## detail (ridges on the rock and snow, gentle relief on the meadows, calm next to the roads).
## Read-only after load: safe to call from worker threads.
##
## The images have no heights: heights are modelled (valley floors from the roads of IMAGE 2 at
## truck grades, mountains rising from IMAGE 2's grey valley areas, higher where IMAGE 1 shows
## snow and rock). Water, forests, rock and snow are where IMAGE 1 has them.
class_name MasterTerrainModel
extends RefCounted

const DATA_PATH := "res://data/alpine_map/alpine_terrain.json"
const LC_SEA := 0
const LC_WATER := 1
const LC_SNOW := 2
const LC_URBAN := 3
const LC_ROCK := 4
const LC_QUARRY := 4 ## (old name of the class index 4)
const LC_BEACH := 5
const LC_MOUNTAIN := 6
const LC_FOREST := 7
const LC_GRASS := 8
const LC_FIELDS := 9
const TREELINE := 1950.0 ## trees thin out above this height (m)

var world: MasterWorld
var data: Dictionary
var reservoir: Dictionary
var dam: Dictionary ## the first of dams (kept for older callers)
var dams: Array = [] ## the picture's dams: {name, x, z, dir, length_m, crest_m, foot_m, road_segment, parapets}
var tunnel_ridges: Array = []
## Levelled ground of the places (towns, the port, the airport): Array of {"a", "b" (Vector2, a
## capsule from a to b), "r" (radius), "h" (target height), "k" (0..1 how much), "no_pit" (bool)}.
var flats: Array = []
var _g := {} ## name -> {w, h, cell, scale, type, bytes}
## the grids sampled for every height, decoded once into floats (fast bilinear sampling: the
## road profiles of the 500 km network ask for several hundred thousand heights at load)
var _gw := 0
var _gh := 0
var _gc := 32.0
var _land := PackedFloat32Array()
var _lvl := PackedFloat32Array()
var _sdf := PackedFloat32Array()
var _high := PackedFloat32Array()
var _rd := PackedFloat32Array()
var _flat_cells := {} ## Vector2i (2 km cell) -> indices of the flats that reach into it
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
	m._decode_fast()
	m.reservoir = m.data["reservoir"]
	m.dam = m.data["dam"]
	m.dams = m.data.get("dams", [m.dam] if not m.dam.is_empty() else [])
	m.tunnel_ridges = m.data["tunnel_ridges"]
	m._setup_noise()
	m._setup_flats()
	return m


func _decode_fast() -> void:
	var g: Dictionary = _g["land_h"]
	_gw = g["w"]
	_gh = g["h"]
	_gc = g["cell"]
	_land = _floats("land_h")
	_lvl = _floats("water_level")
	_sdf = _floats("water_sdf")
	_high = _floats("high")
	_rd = _floats("road_dist")


func _floats(name: String) -> PackedFloat32Array:
	var g: Dictionary = _g[name]
	var n: int = int(g["w"]) * int(g["h"])
	var out := PackedFloat32Array()
	out.resize(n)
	var b: PackedByteArray = g["bytes"]
	var sc: float = g["scale"]
	match str(g["type"]):
		"int8":
			for k in n:
				out[k] = b.decode_s8(k) * sc
		"int16":
			for k in n:
				out[k] = b.decode_s16(k * 2) * sc
		_:
			for k in n:
				out[k] = b[k] * sc
	return out


## Bilinear sample of a decoded grid (cell centres at (i + 0.5) * cell).
func _fg(a: PackedFloat32Array, x: float, z: float) -> float:
	var fx := x / _gc - 0.5
	var fz := z / _gc - 0.5
	var i := floori(fx)
	var j := floori(fz)
	var tx := fx - i
	var tz := fz - j
	var i0 := clampi(i, 0, _gw - 1)
	var i1 := clampi(i + 1, 0, _gw - 1)
	var j0 := clampi(j, 0, _gh - 1) * _gw
	var j1 := clampi(j + 1, 0, _gh - 1) * _gw
	return lerpf(lerpf(a[j0 + i0], a[j0 + i1], tx), lerpf(a[j1 + i0], a[j1 + i1], tx), tz)


## Distance to the nearest road of the map (m, from the baked 32 m grid; master coordinates).
func road_distance(x: float, z: float) -> float:
	return _fg(_rd, x, z)


## Places get level ground: cities and the industrial area broadly, villages a little.
func _setup_flats() -> void:
	for p in world.places:
		var c := Vector2(float(p["x"]), float(p["z"]))
		var h0 := grid("land_h", c.x, c.y)
		# level at the height of the road through the place (its nearest road point)
		var rp: Array = p.get("road_point", [])
		if rp.size() == 2:
			h0 = grid("land_h", float(rp[0]), float(rp[1]))
		match str(p["kind"]):
			"city":
				flats.append({"a": c, "b": c, "r": 900.0, "h": h0, "k": 0.75, "no_pit": true})
			"industrial":
				flats.append({"a": c, "b": c, "r": 700.0, "h": h0, "k": 0.85, "no_pit": true})
			"village", "service":
				flats.append({"a": c, "b": c, "r": 380.0, "h": h0, "k": 0.6, "no_pit": true})
			"construction": # the earth-transport pit: one level floor at its gate road's height
				flats.append({"a": c, "b": c, "r": float(p.get("radius_m", 600.0)) * 1.25, "h": h0, "k": 0.97, "no_pit": true})
	# the picture's fuel stations and garages: level ground at the height of the road beside them
	for st in world.sites:
		var k := str(st["kind"])
		if k not in ["fuel", "garage"]:
			continue
		var c := Vector2(float(st["x"]), float(st["z"]))
		var rp: Array = st["road_point"]
		var h0 := grid("land_h", float(rp[0]), float(rp[1]))
		flats.append({"a": Vector2(float(rp[0]), float(rp[1])), "b": c, "r": 120.0 if k == "garage" else 75.0, "h": h0, "k": 0.97, "no_pit": true})
	for fi in flats.size():
		var f: Dictionary = flats[fi]
		var lo: Vector2 = (f["a"] as Vector2).min(f["b"]) - Vector2.ONE * float(f["r"])
		var hi: Vector2 = (f["a"] as Vector2).max(f["b"]) + Vector2.ONE * float(f["r"])
		for cz in range(floori(lo.y / 2000.0), floori(hi.y / 2000.0) + 1):
			for cx in range(floori(lo.x / 2000.0), floori(hi.x / 2000.0) + 1):
				var key := Vector2i(cx, cz)
				if not _flat_cells.has(key):
					_flat_cells[key] = []
				(_flat_cells[key] as Array).append(fi)


## Strongest place levelling at (x, z): Vector3(weight 0..1, target height, no-pit 0/1).
func flat_at(x: float, z: float) -> Vector3:
	var best := Vector3.ZERO
	var q := Vector2(x, z)
	var cell: Array = _flat_cells.get(Vector2i(floori(x / 2000.0), floori(z / 2000.0)), [])
	for fi in cell:
		var f: Dictionary = flats[fi]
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
	_n_hills.frequency = 1.0 / 700.0
	_n_hills.fractal_type = FastNoiseLite.FRACTAL_FBM
	_n_hills.fractal_octaves = 4
	_n_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_ridge.seed = 7202
	_n_ridge.frequency = 1.0 / 1100.0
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
	var sx := world.land_cover_size.x
	var sz := world.land_cover_size.y
	var lc := world._land_cover
	var fx := x / c - 0.5
	var fz := z / c - 0.5
	var i := floori(fx)
	var j := floori(fz)
	var tx := fx - i
	var tz := fz - j
	var known := 0.0
	for q in 4:
		var ci := i + (q & 1)
		var cj := j + (q >> 1)
		if ci < 0 or cj < 0 or ci >= sx or cj >= sz:
			continue
		var cl: int = lc[cj * sx + ci]
		if cl < 10:
			var lw := (tx if (q & 1) else 1.0 - tx) * (tz if (q >> 1) else 1.0 - tz)
			wts[cl] += lw
			known += lw
	if known < 1e-4:
		wts[LC_FOREST] = 1.0
	elif known < 0.999:
		for k in 10:
			wts[k] /= known
	return wts


## Everything at one point: {"h", "level", "sdf", "forest", "field", "wet", "urban", "quarry"
## (= rock share), "snow", "beach" (0), "cliff" (rock share)}. h = natural ground height; level =
## water surface of the nearest water; sdf = signed distance to the water edge (m, + on land).
func sample(x: float, z: float) -> Dictionary:
	var w := class_weights(x, z)
	var hv := _height_core(x, z, w)
	var h := hv.x
	var sd := hv.y
	var lvl := hv.z
	var stone := w[LC_ROCK] + w[LC_SNOW]
	var patch := _n_patch.get_noise_2d(x, z)
	# forests where IMAGE 1 has them, thinning towards the tree line; scattered trees on the meadows
	var forest := clampf(w[LC_FOREST] * (0.85 + 0.4 * patch) + w[LC_MOUNTAIN] * 0.3 + w[LC_GRASS] * 0.10 * (patch + 0.3), 0.0, 1.0)
	forest *= 1.0 - smoothstep(TREELINE - 150.0, TREELINE + 250.0, h)
	forest *= smoothstep(15.0, 60.0, sd) * (1.0 - w[LC_URBAN]) * (1.0 - w[LC_BEACH]) * (1.0 - stone * 0.9)
	# alpine pasture: the open meadows below the tree line (farmyards and hay barns go there)
	var field := clampf(w[LC_GRASS] * 0.75, 0.0, 1.0) * smoothstep(10.0, 40.0, sd) * (1.0 - smoothstep(1500.0, 1800.0, h))
	var wet := 1.0 - smoothstep(0.0, 35.0, sd)
	return {"h": h, "level": lvl, "sdf": sd, "forest": forest, "field": field, "wet": wet,
		"urban": w[LC_URBAN], "quarry": w[LC_ROCK], "beach": 0.0, "snow": w[LC_SNOW], "cliff": w[LC_ROCK]}


## Natural ground height, water edge distance and water level at (x, z) for class weights w.
func _height_core(x: float, z: float, w: PackedFloat32Array) -> Vector3:
	var land := _fg(_land, x, z)
	var lvl := _fg(_lvl, x, z)
	var sd := _fg(_sdf, x, z)
	var high := _fg(_high, x, z)
	var rd := _fg(_rd, x, z)
	var stone := w[LC_ROCK] + w[LC_SNOW]
	# away from the roads the mountains get their ridges, gullies and crags; the valley floors and
	# the ground next to the roads stay calm
	var away := smoothstep(120.0, 900.0, rd)
	var calm := smoothstep(20.0, 450.0, sd) * lerpf(0.12, 1.0, smoothstep(60.0, 650.0, rd))
	var ridge := _n_ridge.get_noise_2d(x, z) * 0.5 + 0.25
	var detail := (8.0 + 26.0 * w[LC_FOREST] + 14.0 * w[LC_GRASS] + 60.0 * stone + 40.0 * w[LC_MOUNTAIN]) * _n_hills.get_noise_2d(x, z)
	detail += (40.0 + 260.0 * high) * ridge * away * smoothstep(250.0, 1200.0, rd)
	detail += (1.2 + 4.0 * stone) * _n_fine.get_noise_2d(x, z)
	var h := land + detail * calm
	# towns sit on gently levelled ground
	h = lerpf(h, land + detail * 0.12 * calm, w[LC_URBAN] * 0.85)
	var fl := flat_at(x, z)
	# water and its edge
	if sd < 0.0:
		h = lvl - (1.4 + minf(-sd * 0.06, 9.0)) * smoothstep(0.0, 22.0, -sd)
	else:
		h = lerpf(lvl + 0.3, maxf(h, lvl + 0.5), smoothstep(0.0, 40.0, sd))
	if fl.x > 0.0 and sd > 0.0:
		h = lerpf(h, fl.y + detail * 0.05 * calm, fl.x * smoothstep(0.0, 30.0, sd))
	return Vector3(h, sd, lvl)


func height(x: float, z: float) -> float:
	return _height_core(x, z, class_weights(x, z)).x


func water_level(x: float, z: float) -> float:
	return grid("water_level", x, z)


func water_sdf(x: float, z: float) -> float:
	return grid("water_sdf", x, z)
