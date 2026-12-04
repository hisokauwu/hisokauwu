## Attached to the node that holds the instanced tractor-unit.glb.
## Catalogues every mesh surface by material, switches Original / Enhanced materials,
## highlights a material for inspection, and drives the wheel / steering-wheel preview.
## (No driving physics: this is an inspection scene only.)
class_name TruckInspector
extends Node3D

signal materials_changed

enum MaterialMode { ORIGINAL, ENHANCED }

const STEERING_RATIO := 18.0 # steering-wheel degrees per road-wheel degree (preview only)
const WHEEL_RADIUS := 0.52 # from the GLB: wheel node height 0.52 m, tread radius 0.52 m

@export var steer_max_deg := 35.0

var material_mode: MaterialMode = MaterialMode.ENHANCED
var highlighted := ""
var steer_deg := 0.0
var spin_speed_kmh := 0.0

## material name -> { "surfaces": [[MeshInstance3D, idx], ...], "tris": int, "has_uv": bool, "original": Material }
var catalog := {}
var meshes: Array[MeshInstance3D] = []

var _lib := MaterialLibrary.new()
var _highlight_pass: ShaderMaterial
var _spin := 0.0
var _front: Array[Node3D] = []
var _rear: Array[Node3D] = []
var _steering_wheel: Node3D
var _base := {} # Node3D -> Transform3D (as imported)
var _aabb_cache := {}


func _ready() -> void:
	_highlight_pass = ShaderMaterial.new()
	_highlight_pass.shader = load("res://materials/enhanced/highlight_pass.gdshader")
	_collect(self)
	for n in ["Wheel_1_Left", "Wheel_1_Right"]:
		var w := find_child(n, true, false) as Node3D
		if w:
			_front.append(w)
	for n in ["Wheel_2_Left", "Wheel_2_Right"]:
		var w := find_child(n, true, false) as Node3D
		if w:
			_rear.append(w)
	_steering_wheel = find_child("Steering_Wheel", true, false) as Node3D
	for n in _front + _rear + ([_steering_wheel] if _steering_wheel else []):
		_base[n] = n.transform
	if _front.size() != 2 or _rear.size() != 2 or _steering_wheel == null:
		push_warning("TruckInspector: expected 4 wheel nodes and a Steering_Wheel node")
	apply_materials()


func _collect(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		meshes.append(mi)
		var mesh := mi.mesh
		for i in mesh.get_surface_count():
			var mat := mesh.surface_get_material(i)
			var mat_name := mat.resource_name if mat and mat.resource_name != "" else "surface_%d" % i
			if not catalog.has(mat_name):
				catalog[mat_name] = {"surfaces": [], "tris": 0, "has_uv": true, "original": mat}
			var e: Dictionary = catalog[mat_name]
			e["surfaces"].append([mi, i])
			var idx_len: int = mesh.surface_get_array_index_len(i)
			e["tris"] += (idx_len if idx_len > 0 else mesh.surface_get_array_len(i)) / 3
			var has_uv: bool = (mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_TEX_UV) != 0
			e["has_uv"] = e["has_uv"] and has_uv
	for c in node.get_children():
		_collect(c)


func material_names() -> Array:
	var names := catalog.keys()
	names.sort()
	return names


func total_triangles() -> int:
	var t := 0
	for k in catalog:
		t += catalog[k]["tris"]
	return t


func surface_count() -> int:
	var n := 0
	for k in catalog:
		n += catalog[k]["surfaces"].size()
	return n


func set_material_mode(mode: MaterialMode) -> void:
	material_mode = mode
	apply_materials()


func set_highlight(mat_name: String) -> void:
	highlighted = mat_name
	apply_materials()


func apply_materials() -> void:
	for mat_name in catalog:
		var e: Dictionary = catalog[mat_name]
		var original: Material = e["original"]
		var mat: Material = original
		if material_mode == MaterialMode.ENHANCED:
			mat = _lib.enhanced_for(mat_name, original)
		if mat_name == highlighted and mat:
			mat = mat.duplicate()
			mat.next_pass = _highlight_pass
		for s in e["surfaces"]:
			(s[0] as MeshInstance3D).set_surface_override_material(s[1], mat)
	materials_changed.emit()


func describe(mat_name: String) -> String:
	if not catalog.has(mat_name):
		return ""
	var e: Dictionary = catalog[mat_name]
	var owners := {}
	for s in e["surfaces"]:
		owners[(s[0] as Node).name] = true
	var active: Material = e["original"]
	if material_mode == MaterialMode.ENHANCED:
		active = _lib.enhanced_for(mat_name, e["original"])
	var lines := PackedStringArray()
	lines.append("[b]%s[/b]  (%s)" % [mat_name, _lib.category_of(mat_name)])
	lines.append("Nodes: %s" % ", ".join(PackedStringArray(owners.keys())))
	lines.append("Surfaces: %d   Triangles: %d" % [e["surfaces"].size(), e["tris"]])
	lines.append("UV0: %s" % ("yes" if e["has_uv"] else "NO (textures need triplanar)"))
	lines.append("Source: %s" % _lib.source_note(mat_name))
	if active is BaseMaterial3D:
		var b := active as BaseMaterial3D
		var tr: String = ["opaque", "alpha blend", "alpha scissor", "alpha hash", "depth prepass"][b.transparency]
		if b is ORMMaterial3D and (b as ORMMaterial3D).orm_texture:
			lines.append("Metallic / roughness / AO from ORM texture (metallic x%.2f)  Alpha %.2f  (%s)" % [b.metallic, b.albedo_color.a, tr])
		else:
			lines.append("Metallic %.2f  Roughness %.2f  Alpha %.2f  (%s)" % [b.metallic, b.roughness, b.albedo_color.a, tr])
		var texs := PackedStringArray()
		if b.albedo_texture:
			texs.append("albedo " + _tex_desc(b.albedo_texture))
		if b.normal_enabled and b.normal_texture:
			texs.append("normal " + _tex_desc(b.normal_texture))
		if b is ORMMaterial3D and (b as ORMMaterial3D).orm_texture:
			texs.append("ORM " + _tex_desc((b as ORMMaterial3D).orm_texture))
		if b.emission_enabled:
			texs.append("emission")
		lines.append("Textures: %s" % (", ".join(texs) if texs.size() else "none (flat colour)"))
		if b.uv1_triplanar:
			lines.append("Projection: local triplanar, scale %.2f" % b.uv1_scale.x)
		if b.clearcoat_enabled:
			lines.append("Clearcoat %.2f / roughness %.2f" % [b.clearcoat, b.clearcoat_roughness])
	return "\n".join(lines)


func _tex_desc(t: Texture2D) -> String:
	var n := t.resource_path.get_file()
	if n == "" or n.contains("::"):
		n = t.resource_name if t.resource_name != "" else "embedded"
	return "%s %dx%d" % [n, t.get_width(), t.get_height()]


## World-space bounds of all surfaces using the material (for camera focus).
func material_aabb(mat_name: String) -> AABB:
	if _aabb_cache.has(mat_name):
		return _aabb_cache[mat_name]
	var box := AABB()
	var first := true
	for s in catalog.get(mat_name, {"surfaces": []})["surfaces"]:
		var mi := s[0] as MeshInstance3D
		var arrays := mi.mesh.surface_get_arrays(s[1])
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var xf := mi.global_transform
		for v in verts:
			var p := xf * v
			if first:
				box = AABB(p, Vector3.ZERO)
				first = false
			else:
				box = box.expand(p)
	_aabb_cache[mat_name] = box
	return box


func node_global_position(node_name: String) -> Vector3:
	var n := find_child(node_name, true, false) as Node3D
	return n.global_position if n else global_position


func set_steer(deg: float) -> void:
	steer_deg = clampf(deg, -steer_max_deg, steer_max_deg)
	_update_wheels()


func set_spin_speed(kmh: float) -> void:
	spin_speed_kmh = kmh


func _process(delta: float) -> void:
	if absf(spin_speed_kmh) > 0.001:
		_spin = wrapf(_spin + (spin_speed_kmh / 3.6) / WHEEL_RADIUS * delta, -PI, PI)
		_update_wheels()


func _update_wheels() -> void:
	# Truck faces +Z, +Y up. +X is the truck's left (left-hand-drive cab: steering wheel at x = +0.66).
	# Positive steer = turn left = rotation about +Y. Positive spin = rolling forward = rotation about +X.
	var steer := deg_to_rad(steer_deg)
	var roll := Basis(Vector3.RIGHT, _spin)
	for w in _front:
		var t: Transform3D = _base[w]
		w.transform = Transform3D(Basis(Vector3.UP, steer) * roll * t.basis, t.origin)
	for w in _rear:
		var t: Transform3D = _base[w]
		w.transform = Transform3D(roll * t.basis, t.origin)
	if _steering_wheel:
		var t: Transform3D = _base[_steering_wheel]
		# Rotate about the column axis (the wheel's local Z). Negative = counter-clockwise seen by the driver.
		_steering_wheel.transform = Transform3D(t.basis * Basis(Vector3.BACK, -steer * STEERING_RATIO), t.origin)
