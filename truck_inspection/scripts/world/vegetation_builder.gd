## Trees, bushes, rocks and grass scattered over the terrain with MultiMeshes.
##
## Seven tree species (two conifers, spruce, pine, two broadleaves, birch) mixed by large-scale
## species patches and by altitude, with varied sizes (young trees too), plus bushes and rocks.
## Levels of detail by distance (visibility ranges, no fading = no transparency cost):
##  * detailed trees, bushes and rocks: 256 m cells, drawn while the cell centre is closer than NEAR_END
##  * simple trees (a few triangles): 512 m chunks, drawn from FAR_BEGIN to FAR_END. Near cells and
##    far chunks overlap a little; the simple tree is smaller than the detailed one, so it hides inside.
##  * grass clumps: 128 m cells near roads only, drawn closer than GRASS_END.
## Placement is deterministic (seeded per cell) and avoids roads,
## flat areas, buildings, water, steep slopes and the tree line.
class_name VegetationBuilder
extends RefCounted

const CELL := 256.0
const CHUNK := 512.0
const NEAR_END := 400.0 ## detailed trees (most of the triangles); the simple ones take over from FAR_BEGIN
const FAR_BEGIN := 320.0
const FAR_END := 1500.0 ## the simple trees are most of the vegetation triangles: fog hides the rest
const GRASS_CELL := 128.0
const GRASS_END := 150.0
const ROCK_ROAD_RANGE := 600.0 ## rocks on steep ground mostly where they can be seen from a road
const NEAR_KINDS := ["conifer_a", "conifer_b", "spruce", "pine", "broad_a", "broad_b", "birch", "bush", "rock"]
const FAR_KINDS := ["conifer", "spruce", "broad"]

var stats := {"trees": 0, "bushes": 0, "rocks": 0, "grass": 0, "multimeshes": 0}
var _species := FastNoiseLite.new()
var _results := []
var _region: WorldRegion
var _excl: Array[Vector3] = []
var _has_water := false


func build(region: WorldRegion, parent: Node3D) -> void:
	var mats := region.mats
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var kinds := {
		"conifer_a": PropMeshes.conifer(rng).to_mesh(mats.foliage),
		"conifer_b": PropMeshes.conifer(rng).to_mesh(mats.foliage),
		"spruce": PropMeshes.spruce(rng).to_mesh(mats.foliage),
		"pine": PropMeshes.pine(rng).to_mesh(mats.foliage),
		"broad_a": PropMeshes.broadleaf(rng).to_mesh(mats.foliage),
		"broad_b": PropMeshes.broadleaf(rng).to_mesh(mats.foliage),
		"birch": PropMeshes.birch(rng).to_mesh(mats.foliage),
		"bush": PropMeshes.bush(rng).to_mesh(mats.foliage),
		"rock": PropMeshes.rock(rng).to_mesh(mats.painted),
	}
	var far_kinds := {
		"conifer": PropMeshes.conifer(rng, 1).to_mesh(mats.foliage),
		"spruce": PropMeshes.spruce(rng, 1).to_mesh(mats.foliage),
		"broad": PropMeshes.broadleaf(rng, 1).to_mesh(mats.foliage),
	}
	var grass_mesh := PropMeshes.grass_clump(rng).to_mesh(mats.grass)
	_species.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_species.frequency = 0.0025
	_species.seed = 777
	_region = region
	_excl = region.structures.exclusion
	_has_water = region.def.rivers().size() > 0 or region.def.lakes().size() > 0
	var cells := int(region.terrain.size / CELL)
	_results = []
	_results.resize(cells * cells)
	for idx in cells * cells:
		_cell_task(idx, cells)
	var per_chunk := int(CHUNK / CELL)
	var far := {} # Vector2i chunk -> {kind: [xf]}
	for idx in _results.size():
		var res: Dictionary = _results[idx]
		var ci := idx % cells
		var cj := idx / cells
		for k: String in NEAR_KINDS:
			var arr: Array = res["near"][k]
			if arr.is_empty():
				continue
			var mmi := _multimesh(kinds[k], arr, "%s_%d_%d" % [k, ci, cj])
			mmi.visibility_range_end = NEAR_END
			var tree := not (k == "bush" or k == "rock")
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if tree else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mmi)
		var key := Vector2i(ci / per_chunk, cj / per_chunk)
		if key not in far:
			far[key] = {"conifer": [], "spruce": [], "broad": []}
		for k: String in FAR_KINDS:
			far[key][k].append_array(res["far"][k])
		stats["trees"] += res["trees"]
		stats["bushes"] += res["bushes"]
		stats["rocks"] += res["rocks"]
	_results = []
	for key in far:
		var d: Dictionary = far[key]
		for k: String in FAR_KINDS:
			var arr: Array = d[k]
			if arr.is_empty():
				continue
			var mmi := _multimesh(far_kinds[k], arr, "far_%s_%d_%d" % [k, key.x, key.y])
			mmi.visibility_range_begin = FAR_BEGIN
			mmi.visibility_range_end = FAR_END
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mmi)
	_grass(region, parent, grass_mesh, _excl)
	_region = null


## One 256 m cell (reads the terrain and the region, writes only its own result).
func _cell_task(idx: int, cells: int) -> void:
	var region := _region
	var def := region.def
	var terrain := region.terrain
	var half := terrain.size * 0.5
	var ci := idx % cells
	var cj := idx / cells
	var x0 := -half + ci * CELL
	var z0 := -half + cj * CELL
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(ci, cj)) + 17
	var local_excl := _local_exclusions(_excl, x0, z0, CELL)
	var near := {}
	for k: String in NEAR_KINDS:
		near[k] = []
	var far := {"conifer": [], "spruce": [], "broad": []}
	var res := {"near": near, "far": far, "trees": 0, "bushes": 0, "rocks": 0}
	# trees
	var sp := 9.0
	var steps := int(CELL / sp)
	for b in steps:
		for a in steps:
			var x := x0 + (a + rng.randf_range(0.1, 0.9)) * sp
			var z := z0 + (b + rng.randf_range(0.1, 0.9)) * sp
			var roll := rng.randf()
			var e := terrain.distance_to_road(x, z)
			if e < 7.0:
				continue
			var dens := terrain.forest_at(x, z)
			var p := dens + (0.03 if e < 45.0 else 0.0)
			if roll > p:
				continue
			var h := terrain.height_at(x, z)
			if h > def.treeline + rng.randf_range(-30.0, 10.0) or terrain.wet_at(x, z) > 0.35:
				continue
			if terrain.normal_at(x, z).y < 0.8 or _excluded(local_excl, x, z):
				continue
			var s := rng.randf_range(0.75, 1.4)
			if rng.randf() < 0.15:
				s = rng.randf_range(0.4, 0.7) # young tree
			var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.88, 1.15), s)), Vector3(x, h - 0.3, z))
			var patch := _species.get_noise_2d(x, z)
			var conifer_p := clampf((h - 10.0) / 140.0, 0.25, 0.9) + dens * 0.15
			if rng.randf() < conifer_p:
				var pick := rng.randf() + patch * 0.6
				var kind := "spruce" if pick > 0.85 else ("pine" if pick < 0.2 else ("conifer_a" if rng.randf() < 0.5 else "conifer_b"))
				near[kind].append(xf)
				if kind == "spruce":
					far["spruce"].append(xf.scaled_local(Vector3(0.92, 0.92, 0.92)))
				else:
					far["conifer"].append(xf.scaled_local(Vector3(0.92, 0.92, 0.92)))
			else:
				var kind := "birch" if rng.randf() - patch * 0.5 > 0.78 else ("broad_a" if rng.randf() < 0.5 else "broad_b")
				near[kind].append(xf)
				far["broad"].append(xf.scaled_local(Vector3(0.85, 0.85, 0.85)))
			res["trees"] += 1
	# bushes and rocks
	sp = 13.0
	steps = int(CELL / sp)
	for b in steps:
		for a in steps:
			var x := x0 + (a + rng.randf_range(0.1, 0.9)) * sp
			var z := z0 + (b + rng.randf_range(0.1, 0.9)) * sp
			var e := terrain.distance_to_road(x, z)
			if e < 2.5 or _excluded(local_excl, x, z) or terrain.wet_at(x, z) > 0.6:
				continue
			var n := terrain.normal_at(x, z)
			var h := terrain.height_at(x, z)
			var roll := rng.randf()
			var bush_p := terrain.forest_at(x, z) * 0.35 + (0.22 if e < 30.0 else 0.04)
			if roll < bush_p and n.y > 0.75 and h < def.treeline + 40.0:
				var s := rng.randf_range(0.6, 1.6)
				near["bush"].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.7, 1.2), s)), Vector3(x, h - 0.15, z)))
				res["bushes"] += 1
			else:
				var rock_p := clampf((1.0 - n.y) * 2.0, 0.0, 0.5) + 0.02
				if e > ROCK_ROAD_RANGE:
					rock_p *= 0.15
				if rng.randf() < rock_p:
					var s := rng.randf_range(0.4, 2.6) * (1.6 if n.y < 0.8 else 1.0)
					var basis := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3))
					near["rock"].append(Transform3D(basis.scaled(Vector3(s, s * rng.randf_range(0.6, 1.1), s)), Vector3(x, h - 0.2 * s, z)))
					res["rocks"] += 1
	# rocky river banks
	if _has_water:
		sp = 7.0
		steps = int(CELL / sp)
		for b in steps:
			for a in steps:
				var x := x0 + (a + rng.randf_range(0.1, 0.9)) * sp
				var z := z0 + (b + rng.randf_range(0.1, 0.9)) * sp
				var wv := terrain.wet_at(x, z)
				if wv < 0.15 or wv > 0.75 or rng.randf() > 0.35:
					continue
				if terrain.distance_to_road(x, z) < 4.0 or _excluded(local_excl, x, z):
					continue
				var s := rng.randf_range(0.5, 1.9)
				var basis := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3))
				near["rock"].append(Transform3D(basis.scaled(Vector3(s, s * rng.randf_range(0.5, 0.9), s)), Vector3(x, terrain.height_at(x, z) - 0.25 * s, z)))
				res["rocks"] += 1
	_results[idx] = res


func _grass(region: WorldRegion, parent: Node3D, mesh: Mesh, excl: Array[Vector3]) -> void:
	var terrain := region.terrain
	var def := region.def
	var rng := RandomNumberGenerator.new()
	var half := terrain.size * 0.5
	var cells := int(terrain.size / GRASS_CELL)
	for cj in cells:
		for ci in cells:
			var x0 := -half + ci * GRASS_CELL
			var z0 := -half + cj * GRASS_CELL
			# only cells near a road or area (where the camera goes)
			var near_road := false
			for t in [Vector2(0.5, 0.5), Vector2(0.1, 0.1), Vector2(0.9, 0.1), Vector2(0.1, 0.9), Vector2(0.9, 0.9)]:
				if terrain.distance_to_road(x0 + t.x * GRASS_CELL, z0 + t.y * GRASS_CELL) < 70.0:
					near_road = true
			if not near_road:
				continue
			rng.seed = hash(Vector2i(ci, cj)) + 991
			var local_excl := _local_exclusions(excl, x0, z0, GRASS_CELL)
			var arr := []
			var sp := 2.6
			var steps := int(GRASS_CELL / sp)
			for b in steps:
				for a in steps:
					var x := x0 + (a + rng.randf()) * sp
					var z := z0 + (b + rng.randf()) * sp
					var e := terrain.distance_to_road(x, z)
					if e < 1.0 or e > 80.0:
						continue
					if rng.randf() > 0.55 - terrain.forest_at(x, z) * 0.3:
						continue
					if terrain.wet_at(x, z) > 0.5 or _excluded(local_excl, x, z):
						continue
					var n := terrain.normal_at(x, z)
					if n.y < 0.78:
						continue
					var s := rng.randf_range(0.5, 1.15)
					arr.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, terrain.height_at(x, z) - 0.03, z)))
			if arr.is_empty():
				continue
			stats["grass"] += arr.size()
			var mmi := _multimesh(mesh, arr, "grass_%d_%d" % [ci, cj])
			mmi.visibility_range_end = GRASS_END
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mmi)


func _multimesh(mesh: Mesh, xfs: Array, node_name: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	var buf := PackedFloat32Array()
	buf.resize(xfs.size() * 12)
	var o := 0
	for v in xfs:
		var xf: Transform3D = v
		var b := xf.basis
		buf[o] = b.x.x; buf[o + 1] = b.y.x; buf[o + 2] = b.z.x; buf[o + 3] = xf.origin.x
		buf[o + 4] = b.x.y; buf[o + 5] = b.y.y; buf[o + 6] = b.z.y; buf[o + 7] = xf.origin.y
		buf[o + 8] = b.x.z; buf[o + 9] = b.y.z; buf[o + 10] = b.z.z; buf[o + 11] = xf.origin.z
		o += 12
	mm.buffer = buf
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	stats["multimeshes"] += 1
	return mmi


static func _local_exclusions(excl: Array[Vector3], x0: float, z0: float, size: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for e in excl:
		if e.x + e.z > x0 and e.x - e.z < x0 + size and e.y + e.z > z0 and e.y - e.z < z0 + size:
			out.append(e)
	return out


static func _excluded(excl: Array[Vector3], x: float, z: float) -> bool:
	for e in excl:
		if Vector2(x - e.x, z - e.y).length_squared() < e.z * e.z:
			return true
	return false
