## The building models supplied by the user (assets/models/buildings/, CC BY 4.0, credits in
## docs/CREDITS.md and next to each file), loaded once and cut into separate buildings, each
## baked to metres with its footprint centred on the origin and its ground floor at y = 0:
##   tower_00…  the towers of "Low-poly City Buildings" (smooth998), ×80 → 25–215 m tall
##   brick_mid  "Realistic building" (Katydid), SketchUp inches → metres, 16 × 17 m, 4 floors
##   brick_block "City_building" (BlenderMaster), an L-shaped corner block of two brick houses
## load_all() runs on the main thread before streaming starts; the planners on worker threads only
## read the sizes. add_instances() draws all the instances of one model in a sector with one
## MultiMesh (a draw call per material).
class_name BuildingModels
extends RefCounted

const DIR := "res://assets/models/buildings/"
const LOWPOLY := DIR + "low_poly_city/low-poly_city_buildings.glb"
const REALISTIC := DIR + "realistic_building/realistic_building.glb"
const BLOCK := DIR + "city_building/city_building.glb"

const TOWER_SCALE := 80.0
const INCH := 0.0254
const SLAB_TOP_IN := 1765.0 ## "Realistic building": top of its ground slab (the posts under it are cut)

static var entries := {} ## id -> {"mesh": ArrayMesh, "size": Vector3 (w, h, d), "range": float, "kind": String}
static var loaded := false


static func load_all() -> void:
	if loaded:
		return
	loaded = true
	_load_towers()
	_load_single(REALISTIC, "brick_mid", INCH, SLAB_TOP_IN * INCH, ["edge_color"], 1500.0, "brick")
	_load_single(BLOCK, "brick_block", 1.0, 0.0, [], 800.0, "brick", ["Object_33"], PI) # its street front faced -Z


## Tints per model kind (multiplied with the textures): white = as made.
const TINTS := {
	"tower": [Color(1, 1, 1), Color(0.9, 0.94, 1.0), Color(1.0, 0.96, 0.9), Color(0.86, 0.88, 0.9), Color(0.95, 0.98, 0.95)],
	"brick": [Color(1, 1, 1), Color(0.93, 0.85, 0.8), Color(0.88, 0.88, 0.88), Color(1.0, 0.94, 0.84), Color(0.82, 0.76, 0.72)],
}


static func tint(id: String, rng: RandomNumberGenerator) -> Color:
	var arr: Array = TINTS.get(str(entries[id]["kind"]), [Color.WHITE])
	return arr[rng.randi() % arr.size()]


## Towers no taller than h_max (m) at scale 1.
static func towers_up_to(h_max: float) -> PackedStringArray:
	var out := PackedStringArray()
	for id in ids("tower"):
		if (entries[id]["size"] as Vector3).y <= h_max:
			out.append(id)
	return out


static func ids(kind: String) -> PackedStringArray:
	var out := PackedStringArray()
	for id in entries:
		if entries[id]["kind"] == kind:
			out.append(id)
	out.sort()
	return out


static func size_of(id: String) -> Vector3:
	return entries[id]["size"]


static func triangles(id: String) -> int:
	var m: ArrayMesh = entries[id]["mesh"]
	var n := 0
	for s in m.get_surface_count():
		n += m.surface_get_array_index_len(s) / 3
	return n


## xfs: [Transform3D, Color tint] per instance (the tint multiplies the model's own textures:
## a few realistic shades per model, so the copies do not all look the same).
static func add_instances(parent: Node3D, id: String, xfs: Array) -> void:
	if not entries.has(id) or xfs.is_empty():
		return
	var e: Dictionary = entries[id]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = e["mesh"]
	mm.instance_count = xfs.size()
	for q in xfs.size():
		mm.set_instance_transform(q, xfs[q][0])
		mm.set_instance_color(q, xfs[q][1])
	var mi := MultiMeshInstance3D.new()
	mi.name = "Model_" + id
	mi.multimesh = mm
	mi.visibility_range_end = float(e["range"])
	parent.add_child(mi)


# ------------------------------------------------------------------ loading

static func _xf_to(n: Node, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	while n != null and n != root:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


## Surfaces of a mesh transformed by xf into out (materials kept, invisible ones dropped).
static func _append(out: ArrayMesh, mesh: Mesh, xf: Transform3D, skip_mats: Array) -> void:
	var nb := xf.basis.inverse().transposed()
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s)
		if mat and skip_mats.any(func(k: String) -> bool: return k in mat.resource_name):
			continue
		if mat is BaseMaterial3D and (mat as BaseMaterial3D).albedo_color.a < 0.05 and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue # fully transparent (SketchUp edge / helper faces)
		var src := mesh.surface_get_arrays(s)
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_INDEX]:
			a[slot] = src[slot]
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for i in v.size():
			v[i] = xf * v[i]
		a[Mesh.ARRAY_VERTEX] = v
		if a[Mesh.ARRAY_NORMAL] != null:
			var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			for i in nn.size():
				nn[i] = (nb * nn[i]).normalized()
			a[Mesh.ARRAY_NORMAL] = nn
		if a[Mesh.ARRAY_TANGENT] != null:
			var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
			for i in range(0, t.size(), 4):
				var tv := (xf.basis * Vector3(t[i], t[i + 1], t[i + 2])).normalized()
				t[i] = tv.x
				t[i + 1] = tv.y
				t[i + 2] = tv.z
			a[Mesh.ARRAY_TANGENT] = t
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		if mat is BaseMaterial3D:
			var m2 := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
			if m2.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
				m2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR # no sorting, no overdraw
			m2.vertex_color_use_as_albedo = true # = the instance tint (the model's vertex colours are dropped)
			mat = m2
		out.surface_set_material(out.get_surface_count() - 1, mat)


static func _mesh_aabb(mi: MeshInstance3D, xf: Transform3D) -> AABB:
	return xf * mi.mesh.get_aabb()


## Every tower of the low-poly city as its own model (the ground plate and roof bits left out).
static func _load_towers() -> void:
	var ps := load(LOWPOLY) as PackedScene
	if ps == null:
		push_warning("BuildingModels: %s missing" % LOWPOLY)
		return
	var root := ps.instantiate()
	var k := 0
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var xf := _xf_to(mi, root)
		var bb := _mesh_aabb(mi, xf)
		if bb.size.y < 0.15 or bb.size.x > 3.0: # the ground plate, flat roof pieces
			continue
		var c := bb.get_center()
		var bake := Transform3D(Basis().scaled(Vector3.ONE * TOWER_SCALE), Vector3(-c.x, 0.0, -c.z) * TOWER_SCALE) * xf
		var out := ArrayMesh.new()
		_append(out, mi.mesh, bake, [])
		var top := (bb.position.y + bb.size.y) * TOWER_SCALE
		entries["tower_%02d" % k] = {"mesh": out, "size": Vector3(bb.size.x * TOWER_SCALE, top, bb.size.z * TOWER_SCALE), "range": 3600.0, "kind": "tower"}
		k += 1
	root.free()


## One model made of every mesh of a file (scaled, centred, ground at y = 0).
static func _load_single(path: String, id: String, scale: float, ground: float, skip_mats: Array, rng: float, kind: String, skip_nodes := [], yaw := 0.0) -> void:
	var ps := load(path) as PackedScene
	if ps == null:
		push_warning("BuildingModels: %s missing" % path)
		return
	var root := ps.instantiate()
	var parts := []
	var bb := AABB()
	var first := true
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if str(mi.name) in skip_nodes:
			continue
		var xf := _xf_to(mi, root)
		parts.append([mi, xf])
		var b := _mesh_aabb(mi, xf)
		bb = b if first else bb.merge(b)
		first = false
	var c := bb.get_center()
	var out := ArrayMesh.new()
	for p in parts:
		var bake := Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO) * Transform3D(Basis().scaled(Vector3.ONE * scale), Vector3(-c.x * scale, -ground, -c.z * scale)) * (p[1] as Transform3D)
		_append(out, (p[0] as MeshInstance3D).mesh, bake, skip_mats)
	var top := (bb.position.y + bb.size.y) * scale - ground
	var sz := Vector3(bb.size.x * scale, top, bb.size.z * scale)
	if absf(sin(yaw)) > 0.7:
		sz = Vector3(sz.z, sz.y, sz.x)
	entries[id] = {"mesh": out, "size": sz, "range": rng, "kind": kind}
	root.free()
