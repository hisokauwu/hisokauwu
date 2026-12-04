## Trees, bushes, rocks and grass scattered over the terrain with MultiMeshes.
##
## Levels of detail by distance (visibility ranges, no fading = no transparency cost):
##  * detailed trees, bushes and rocks: 256 m cells, drawn while the cell centre is closer than NEAR_END
##  * simple trees (a few triangles): 512 m chunks, drawn from FAR_BEGIN to FAR_END. Near cells and
##    far chunks overlap a little; the simple tree is smaller than the detailed one, so it hides inside.
##  * grass clumps: 128 m cells near roads only, drawn closer than GRASS_END.
## Placement is deterministic (seeded per cell) and avoids roads, flat areas, buildings, water,
## steep slopes and the tree line.
class_name VegetationBuilder
extends RefCounted

const CELL := 256.0
const CHUNK := 512.0
const NEAR_END := 560.0
const FAR_BEGIN := 380.0
const FAR_END := 2000.0
const GRASS_CELL := 128.0
const GRASS_END := 150.0

var stats := {"trees": 0, "bushes": 0, "rocks": 0, "grass": 0, "multimeshes": 0}


func build(region: WorldRegion, parent: Node3D) -> void:
	var def := region.def
	var terrain := region.terrain
	var mats := region.mats
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var kinds := {
		"conifer_a": PropMeshes.conifer(rng).to_mesh(mats.foliage),
		"conifer_b": PropMeshes.conifer(rng).to_mesh(mats.foliage),
		"broad_a": PropMeshes.broadleaf(rng).to_mesh(mats.foliage),
		"broad_b": PropMeshes.broadleaf(rng).to_mesh(mats.foliage),
		"bush": PropMeshes.bush(rng).to_mesh(mats.foliage),
		"rock": PropMeshes.rock(rng).to_mesh(mats.painted),
	}
	var far_kinds := {
		"conifer": PropMeshes.conifer(rng, 1).to_mesh(mats.foliage),
		"broad": PropMeshes.broadleaf(rng, 1).to_mesh(mats.foliage),
	}
	var grass_mesh := PropMeshes.grass_clump(rng).to_mesh(mats.grass)
	var excl: Array[Vector3] = region.structures.exclusion
	var half := terrain.size * 0.5
	var cells := int(terrain.size / CELL)
	var per_chunk := int(CHUNK / CELL)
	var far := {} # Vector2i chunk -> {"conifer": [xf], "broad": [xf]}
	for cj in cells:
		for ci in cells:
			var lists := {}
			for k in kinds:
				lists[k] = []
			var x0 := -half + ci * CELL
			var z0 := -half + cj * CELL
			rng.seed = hash(Vector2i(ci, cj)) + 17
			var local_excl := _local_exclusions(excl, x0, z0, CELL)
			var chunk_key := Vector2i(ci / per_chunk, cj / per_chunk)
			if chunk_key not in far:
				far[chunk_key] = {"conifer": [], "broad": []}
			var far_lists: Dictionary = far[chunk_key]
			# trees
			var sp := 10.0
			var steps := int(CELL / sp)
			for b in steps:
				for a in steps:
					var x := x0 + (a + rng.randf_range(0.1, 0.9)) * sp
					var z := z0 + (b + rng.randf_range(0.1, 0.9)) * sp
					var roll := rng.randf()
					var e := terrain.distance_to_road(x, z)
					if e < 7.0:
						continue
					var dens := def.forest_density(x, z)
					var p := dens + (0.035 if e < 45.0 else 0.0)
					if roll > p:
						continue
					var h := terrain.height_at(x, z)
					if h > def.treeline + rng.randf_range(-30.0, 10.0) or def.wetness(x, z) > 0.35:
						continue
					if terrain.normal_at(x, z).y < 0.8 or _excluded(local_excl, x, z):
						continue
					var s := rng.randf_range(0.8, 1.35)
					var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.12), s)), Vector3(x, h - 0.3, z))
					var conifer := rng.randf() < clampf((h - 10.0) / 140.0, 0.25, 0.9)
					if conifer:
						lists["conifer_a" if rng.randf() < 0.5 else "conifer_b"].append(xf)
						far_lists["conifer"].append(xf.scaled_local(Vector3(0.92, 0.92, 0.92)))
					else:
						lists["broad_a" if rng.randf() < 0.5 else "broad_b"].append(xf)
						far_lists["broad"].append(xf.scaled_local(Vector3(0.85, 0.85, 0.85)))
					stats["trees"] += 1
			# bushes and rocks
			sp = 13.0
			steps = int(CELL / sp)
			for b in steps:
				for a in steps:
					var x := x0 + (a + rng.randf_range(0.1, 0.9)) * sp
					var z := z0 + (b + rng.randf_range(0.1, 0.9)) * sp
					var e := terrain.distance_to_road(x, z)
					if e < 2.5 or _excluded(local_excl, x, z) or def.wetness(x, z) > 0.6:
						continue
					var n := terrain.normal_at(x, z)
					var h := terrain.height_at(x, z)
					var roll := rng.randf()
					var bush_p := def.forest_density(x, z) * 0.35 + (0.22 if e < 30.0 else 0.04)
					if roll < bush_p and n.y > 0.75 and h < def.treeline + 40.0:
						var s := rng.randf_range(0.6, 1.6)
						lists["bush"].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.7, 1.2), s)), Vector3(x, h - 0.15, z)))
						stats["bushes"] += 1
					elif rng.randf() < clampf((1.0 - n.y) * 3.0, 0.0, 0.8) + 0.04:
						var s := rng.randf_range(0.4, 2.6) * (1.6 if n.y < 0.8 else 1.0)
						var basis := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3))
						lists["rock"].append(Transform3D(basis.scaled(Vector3(s, s * rng.randf_range(0.6, 1.1), s)), Vector3(x, h - 0.2 * s, z)))
						stats["rocks"] += 1
			for k in lists:
				var arr: Array = lists[k]
				if arr.is_empty():
					continue
				var mmi := _multimesh(kinds[k], arr, "%s_%d_%d" % [k, ci, cj])
				mmi.visibility_range_end = NEAR_END
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if k.begins_with("conifer") or k.begins_with("broad") \
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				parent.add_child(mmi)
	for key in far:
		var d: Dictionary = far[key]
		for k in d:
			var arr: Array = d[k]
			if arr.is_empty():
				continue
			var mmi := _multimesh(far_kinds[k], arr, "far_%s_%d_%d" % [k, key.x, key.y])
			mmi.visibility_range_begin = FAR_BEGIN
			mmi.visibility_range_end = FAR_END
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mmi)
	_grass(region, parent, grass_mesh, excl)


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
			for t: Vector2 in [Vector2(0.5, 0.5), Vector2(0.1, 0.1), Vector2(0.9, 0.1), Vector2(0.1, 0.9), Vector2(0.9, 0.9)]:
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
					if rng.randf() > 0.55 - def.forest_density(x, z) * 0.3:
						continue
					if def.wetness(x, z) > 0.5 or _excluded(local_excl, x, z):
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
