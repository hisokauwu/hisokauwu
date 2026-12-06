## The buildings of one area (a streamed sector, or the airport), as data only, so it can be made
## on a worker thread: facade geometry (one material for every building), small details with
## vertex colours (balconies, doors, awnings, signs, roof units), collision boxes, a far
## level of detail (one box per building) and instances of the supplied 3D models.
## build() turns it into nodes (main thread).
class_name BuildingSet
extends RefCounted

const NEAR_RANGE := 1500.0 ## detailed buildings up to here
const FAR_RANGE := 3600.0 ## the far boxes from NEAR_RANGE - 100 m to here
const DETAIL_RANGE := 700.0 ## balconies, doors, roof units, signs

var facade := MeshData.new()
var detail := MeshData.new()
var hulls := [] ## [Transform3D of a unit box scaled to the building, Color, far box: bool]
var models := {} ## model id -> [[Transform3D, Color tint]]
var streets := MeshData.new() ## access roads from the buildings to the roads (asphalt)
var counts := {} ## building type -> number
var access_m := 0.0 ## length of the access roads (m)
var streets_m := 0.0 ## town streets (m)
var access_count := 0 ## buildings joined to a road by an access road
var access_fail := {} ## why an access road was not laid -> count (last pass)
var access_missing := 0 ## buildings left without one (no road within reach, blocked, water)
var footprints := [] ## [centre Vector2, half size Vector2, yaw, type] (tests)


func _init() -> void:
	facade.use_colors = true
	detail.use_colors = true


func count(kind: String) -> void:
	counts[kind] = int(counts.get(kind, 0)) + 1


func total() -> int:
	var n := 0
	for k in counts:
		n += int(counts[k])
	return n


## A building's volume: collision box, far box and footprint. size = (w, h, d), xf at its base.
func add_hull(xf: Transform3D, size: Vector3, col: Color, kind: String, centre := Vector3.ZERO, far := true) -> void:
	var c := xf * (centre + Vector3(0, size.y * 0.5, 0))
	hulls.append([Transform3D(xf.basis.scaled_local(size), c), col, far])
	footprints.append([Vector2(c.x, c.z), Vector2(size.x, size.z) * 0.5, xf.basis.get_euler().y, kind])


func add_model(id: String, xf: Transform3D, tint := Color.WHITE) -> void:
	if not models.has(id):
		models[id] = []
	models[id].append([xf, tint])


## Nodes under parent: facade and detail meshes, model multimeshes, far boxes, one static body
## with a box per building (layer 2: the truck body hits it, the wheel rays do not). The parts are
## separate so the streaming can spread them over frames.
func build(parent: Node3D, facade_mat: Material, detail_mat: Material, far_mesh: Mesh, collide := true) -> void:
	build_facade(parent, facade_mat)
	build_detail(parent, detail_mat)
	build_models(parent)
	build_far(parent, far_mesh)
	if collide:
		build_collision(parent, 0, hulls.size())


func build_facade(parent: Node3D, facade_mat: Material) -> void:
	if facade.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.name = "Facades"
	mi.mesh = facade.to_mesh(facade_mat)
	mi.visibility_range_end = NEAR_RANGE
	mi.visibility_range_end_margin = 100.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(mi)


func build_detail(parent: Node3D, detail_mat: Material) -> void:
	if detail.is_empty():
		return
	var di := MeshInstance3D.new()
	di.name = "Details"
	di.mesh = detail.to_mesh(detail_mat)
	di.visibility_range_end = DETAIL_RANGE
	di.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(di)


func build_streets(parent: Node3D, mat: Material) -> void:
	if streets.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.name = "AccessRoads"
	mi.mesh = streets.to_mesh(mat)
	mi.visibility_range_end = NEAR_RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func build_models(parent: Node3D) -> void:
	for id in models:
		BuildingModels.add_instances(parent, str(id), models[id])


func build_far(parent: Node3D, far_mesh: Mesh) -> void:
	var fars := hulls.filter(func(h: Array) -> bool: return h[2])
	if fars.is_empty() or far_mesh == null:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = far_mesh
	mm.instance_count = fars.size()
	for q in fars.size():
		mm.set_instance_transform(q, fars[q][0])
		mm.set_instance_color(q, fars[q][1])
	var fi := MultiMeshInstance3D.new()
	fi.name = "FarBuildings"
	fi.multimesh = mm
	fi.visibility_range_begin = NEAR_RANGE - 100.0
	fi.visibility_range_end = FAR_RANGE
	fi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(fi)


## Collision boxes of hulls[from, to) in one static body.
func build_collision(parent: Node3D, from: int, to: int) -> void:
	if from >= mini(to, hulls.size()):
		return
	var body := StaticBody3D.new()
	body.name = "BuildingCollision_%d" % from
	body.collision_layer = 2
	body.collision_mask = 0
	for q in range(from, mini(to, hulls.size())):
		var xf: Transform3D = hulls[q][0]
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(xf.basis.x.length(), xf.basis.y.length(), xf.basis.z.length())
		cs.shape = shape
		cs.transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
		body.add_child(cs)
	parent.add_child(body)
