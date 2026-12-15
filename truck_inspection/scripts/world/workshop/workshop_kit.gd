## (phase E, 15 Dec 2026) Collects the workshop's geometry while it is built: MeshData per
## (visibility group, material), merged into one MeshInstance3D each when flushed (a few draw
## calls for the whole site), and box collision shapes per collision layer.
## Layer 1 is drivable ground (the wheel rays see it: floors, grates, the yard); layer 2 is what
## the truck's body and tyre sides bump into (walls, kerbs, equipment) and the wheel rays ignore.
## "Layer" 4 here is a frictionless body on collision layer 2 (the pit's guide kerbs).
class_name WorkshopKit
extends RefCounted

var _meshes := {} ## group -> {Material: MeshData}
var _bodies := {} ## layer -> StaticBody3D
var ranges := {} ## group -> visibility range end (m)
var shadows := {} ## group -> false: casts no shadow
var stats := {"boxes": 0, "shapes": 0, "triangles": 0}


func md(group: String, mat: Material) -> MeshData:
	if not _meshes.has(group):
		_meshes[group] = {}
	var g: Dictionary = _meshes[group]
	if not g.has(mat):
		var m := MeshData.new()
		m.use_colors = true
		g[mat] = m
	return g[mat]


func add(group: String, mat: Material, part: MeshData, xf := Transform3D.IDENTITY) -> void:
	md(group, mat).append(part, xf)


## A coloured box (centre and size in the frame xf).
func box(group: String, mat: Material, size: Vector3, centre: Vector3, col: Color, xf := Transform3D.IDENTITY, bottom := false) -> void:
	var b := PropMeshes.box(size, centre, col, true, bottom)
	# PropMeshes codes "may show windows" in the green channel of the top face: plain colours here
	for k in b.colors.size():
		b.colors[k] = col
	md(group, mat).append(b, xf)
	stats["boxes"] += 1


## An upward-facing flat quad (floors, markings) from its four corners in the frame xf.
func quad(group: String, mat: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, xf := Transform3D.IDENTITY) -> void:
	var m := md(group, mat)
	var n := (xf.basis * (b - a).cross(d - a)).normalized()
	if n.y < 0.0:
		n = -n
	var i := m.add_vertex(xf * a, n, Vector2.ZERO, col)
	m.add_vertex(xf * b, n, Vector2.ZERO, col)
	m.add_vertex(xf * c, n, Vector2.ZERO, col)
	m.add_vertex(xf * d, n, Vector2.ZERO, col)
	PropMeshes.tri_facing(m, i, i + 1, i + 2, n)
	PropMeshes.tri_facing(m, i, i + 2, i + 3, n)


## A wall quad seen from the side its normal n points to (UVs in metres: u along, v up).
func wall(group: String, mat: Material, a: Vector3, b: Vector3, h: float, n: Vector3, col: Color, xf := Transform3D.IDENTITY) -> void:
	var m := md(group, mat)
	var w := a.distance_to(b)
	var nw := (xf.basis * n).normalized()
	var i := m.add_vertex(xf * a, nw, Vector2(0, h), col)
	m.add_vertex(xf * b, nw, Vector2(w, h), col)
	m.add_vertex(xf * (b + Vector3(0, h, 0)), nw, Vector2(w, 0), col)
	m.add_vertex(xf * (a + Vector3(0, h, 0)), nw, Vector2(0, 0), col)
	PropMeshes.tri_facing(m, i, i + 1, i + 2, nw)
	PropMeshes.tri_facing(m, i, i + 2, i + 3, nw)


func body(layer: int) -> StaticBody3D:
	if not _bodies.has(layer):
		var b := StaticBody3D.new()
		b.name = "WorkshopCollision_L%d" % layer
		# layer 4 is a smooth layer-2 body (the pit's guide kerbs): same collision, no friction
		b.collision_layer = 2 if layer == 4 else layer
		b.collision_mask = 0
		if layer == 4:
			var pm := PhysicsMaterial.new()
			pm.friction = 0.0
			b.physics_material_override = pm
		_bodies[layer] = b
	return _bodies[layer]


func collider(layer: int, size: Vector3, centre: Vector3, xf := Transform3D.IDENTITY) -> void:
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	cs.shape = s
	cs.transform = xf * Transform3D(Basis(), centre)
	body(layer).add_child(cs)
	stats["shapes"] += 1


## A box that is drawn and collides (the same size and place).
func solid(group: String, mat: Material, layer: int, size: Vector3, centre: Vector3, col: Color, xf := Transform3D.IDENTITY) -> void:
	box(group, mat, size, centre, col, xf)
	collider(layer, size, centre, xf)


## Everything collected becomes nodes under parent. Returns the MeshInstance3D made per group.
func flush(parent: Node3D) -> Dictionary:
	var out := {}
	for group in _meshes:
		var node := Node3D.new()
		node.name = "Workshop_" + group
		parent.add_child(node)
		out[group] = []
		var g: Dictionary = _meshes[group]
		for mat in g:
			var m: MeshData = g[mat]
			if m.is_empty():
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = m.to_mesh(mat)
			mi.visibility_range_end = float(ranges.get(group, 0.0))
			if ranges.has(group):
				mi.visibility_range_end_margin = 20.0
			if shadows.get(group, true) == false:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(mi)
			out[group].append(mi)
			stats["triangles"] += m.indices.size() / 3
	for layer in _bodies:
		parent.add_child(_bodies[layer])
	_meshes.clear()
	_bodies.clear()
	return out
