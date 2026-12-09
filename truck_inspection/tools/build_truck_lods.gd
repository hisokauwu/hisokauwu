## Levels of detail for the truck's heaviest meshes (9 Dec 2026, Android frame rate: the four
## wheels alone are 146 000 triangles, drawn for the picture and again for the shadow, a few
## dozen pixels across in the chase view). The model is not changed: this writes, per mesh of
## more than MIN_TRIS triangles, the index lists of simplified versions of the same vertices
## (Godot's meshoptimizer, as the importer's "generate LODs") to data/truck_lods.res.
## TruckLods.apply() gives the meshes those lists at runtime: up close the original triangles,
## further away (and in the shadow map) Godot picks a simpler list by its size on screen.
##   godot --headless --path . --script res://tools/build_truck_lods.gd
extends SceneTree

const OUT := "res://data/truck_lods.res" ## a resource (the Android export takes resources only)
const MIN_TRIS := 4000


func _init() -> void:
	var scene := load("res://scenes/driving.tscn") as PackedScene
	var main := scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var truck := main.get_node("Truck") as Node3D
	var out := {}
	var total0 := 0
	for n in truck.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not (mi.mesh is ArrayMesh):
			continue
		var am := mi.mesh as ArrayMesh
		var tris := 0
		for s in am.get_surface_count():
			tris += _tris(am.surface_get_arrays(s))
		if tris < MIN_TRIS:
			continue
		var im := ImporterMesh.new()
		for s in am.get_surface_count():
			im.add_surface(am.surface_get_primitive_type(s), am.surface_get_arrays(s), [], {}, null, "", am.surface_get_format(s))
		im.generate_lods(25.0, 60.0, [])
		var surfaces := []
		var ok := true
		for s in im.get_surface_count():
			var a0 := am.surface_get_arrays(s)
			var a1 := im.get_surface_arrays(s)
			if (a1[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() != (a0[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
				ok = false # the simplifier added vertices: not the same vertex buffer, skipped
				break
			var lods := {}
			for l in im.get_surface_lod_count(s):
				lods[im.get_surface_lod_size(s, l)] = im.get_surface_lod_indices(s, l)
			surfaces.append({"vertices": (a0[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), "lods": lods})
		var path := str(truck.get_path_to(mi))
		if not ok:
			print("TRUCK LODS: %s skipped (vertex count changed)" % path)
			continue
		var smallest := tris
		var levels := 0
		for sf: Dictionary in surfaces:
			levels = maxi(levels, (sf["lods"] as Dictionary).size())
		var last := 0
		for sf: Dictionary in surfaces:
			var lk: Array = (sf["lods"] as Dictionary).keys()
			if lk.is_empty():
				last += 0
				continue
			lk.sort()
			last += (sf["lods"][lk[lk.size() - 1]] as PackedInt32Array).size() / 3
		out[path] = surfaces
		total0 += tris
		print("TRUCK LODS: %s %d triangles, %d levels, simplest %d" % [path, tris, levels, last])
	var r := Resource.new()
	r.set_meta("lods", out)
	ResourceSaver.save(r, OUT, ResourceSaver.FLAG_COMPRESS)
	print("TRUCK LODS: %d meshes (%d triangles) -> %s" % [out.size(), total0, OUT])
	quit()


static func _tris(a: Array) -> int:
	if a[Mesh.ARRAY_INDEX] != null:
		return (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
