## Levels of detail for the truck's heaviest meshes (9 Dec 2026, Android frame rate), from
## data/truck_lods.res (tools/build_truck_lods.gd). Each mesh keeps its vertices, triangles and
## materials; it only gets simpler index lists that Godot uses when the mesh is small on screen,
## and in the sun's shadow map. Up close (the cabin, the wheels from the chase camera at a few
## metres) the original triangles are drawn. A mesh whose vertex count differs from the data
## (the model changed) is left as it is.
class_name TruckLods
extends RefCounted

const DATA := "res://data/truck_lods.res"

static var _cache := {} ## original mesh -> mesh with LODs (meshes shared between nodes)


## Returns [meshes given LODs, triangles of those meshes].
static func apply(truck: Node3D) -> Array:
	if not ResourceLoader.exists(DATA):
		return [0, 0]
	var res := load(DATA) as Resource
	if res == null or not res.has_meta("lods"):
		return [0, 0]
	var data: Dictionary = res.get_meta("lods")
	var done := 0
	var tris := 0
	for path in data:
		var mi := truck.get_node_or_null(NodePath(path)) as MeshInstance3D
		if mi == null or not (mi.mesh is ArrayMesh):
			continue
		var am := mi.mesh as ArrayMesh
		if _cache.has(am):
			mi.mesh = _cache[am]
			_shadow_proxy(mi, am, data[path])
			done += 1
			continue
		var surfaces: Array = data[path]
		if surfaces.size() != am.get_surface_count():
			continue
		var out := ArrayMesh.new()
		var ok := true
		for s in am.get_surface_count():
			var arrays := am.surface_get_arrays(s)
			if (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() != int(surfaces[s]["vertices"]):
				ok = false
				break
			out.add_surface_from_arrays(am.surface_get_primitive_type(s), arrays, [], surfaces[s]["lods"])
			out.surface_set_material(s, am.surface_get_material(s))
			out.surface_set_name(s, am.surface_get_name(s))
			if arrays[Mesh.ARRAY_INDEX] != null:
				tris += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		if not ok:
			continue
		out.custom_aabb = am.custom_aabb
		_cache[am] = out
		mi.mesh = out
		_shadow_proxy(mi, am, surfaces)
		done += 1
	return [done, tris]


## The sun's shadow of a heavy mesh from its simplest index list: a child drawn only into the
## shadow map (it turns with its mesh: the wheels), the mesh itself casts no more. The shadow map's
## texels are centimetres wide, so the outline is the same; the shadow pass (both splits) draws a
## fraction of the triangles. Only where the mesh cast a shadow before.
static var proxy_tris := Vector2i.ZERO ## (tests) [triangles that cast before, after]


static func _shadow_proxy(mi: MeshInstance3D, am: ArrayMesh, surfaces: Array) -> void:
	if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		return
	var sm := ArrayMesh.new()
	var before := 0
	var after := 0
	for s in am.get_surface_count():
		var arrays := am.surface_get_arrays(s)
		var full := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
		before += full.size() / 3
		var lods: Dictionary = surfaces[s]["lods"]
		var simplest := full
		if not lods.is_empty():
			var keys := lods.keys()
			keys.sort()
			simplest = lods[keys[keys.size() - 1]]
		arrays[Mesh.ARRAY_INDEX] = simplest
		# the shadow needs positions only (and UVs for alpha-cut materials)
		arrays[Mesh.ARRAY_TANGENT] = null
		arrays[Mesh.ARRAY_COLOR] = null
		arrays[Mesh.ARRAY_TEX_UV2] = null
		sm.add_surface_from_arrays(am.surface_get_primitive_type(s), arrays)
		sm.surface_set_material(s, am.surface_get_material(s))
		after += simplest.size() / 3
	var p := MeshInstance3D.new()
	p.name = "ShadowProxy"
	p.mesh = sm
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	p.layers = mi.layers
	for s in mi.get_surface_override_material_count():
		if mi.get_surface_override_material(s):
			p.set_surface_override_material(s, mi.get_surface_override_material(s))
	mi.add_child(p)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	proxy_tris += Vector2i(before, after)
