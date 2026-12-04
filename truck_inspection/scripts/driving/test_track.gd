## Builds the driving test area in code from primitive shapes (no external assets):
## a large ground plane, a straight test road with speed bumps, a cone slalom, a skid-pad ring
## and a hill (8 % up, plateau, 8 % down) for hill starts and the parking brake.
## Kept cheap for mobile: few draw calls, cones in one MultiMesh, nothing but the truck casts shadows.
class_name TestTrack
extends Node3D

const GROUND_SIZE := 2000.0
const ROAD_WIDTH := 12.0
const ROAD_START_Z := -60.0
const ROAD_LENGTH := 1000.0
const HILL_X := 40.0 ## hill centre line (x), runs along +Z
const HILL_GRADE := 0.08
const HILL_RAMP := 40.0
const HILL_TOP := 30.0
const HILL_WIDTH := 10.0
const HILL_START_Z := 20.0

var _concrete := StandardMaterial3D.new()
var _paint := StandardMaterial3D.new()


func _ready() -> void:
	_concrete.albedo_color = Color(0.5, 0.49, 0.47)
	_concrete.roughness = 0.85
	_paint.albedo_color = Color(0.9, 0.55, 0.1)
	_paint.roughness = 0.6
	_ground()
	_road()
	_hill()
	_bumps()
	_cones()
	_skidpad()


func _static_box(size: Vector3, xf: Transform3D, mat: Material, layer := 1) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.transform = xf
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)
	add_child(body)


func _ground() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(GROUND_SIZE, 2.0, GROUND_SIZE)
	cs.shape = shape
	cs.position = Vector3(0.0, -1.0, 0.0)
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(GROUND_SIZE, GROUND_SIZE)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://materials/driving/ground.gdshader")
	mesh.material = mat
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)
	add_child(body)


func _road() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Road"
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(ROAD_WIDTH, ROAD_LENGTH)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://materials/driving/road.gdshader")
	mat.set_shader_parameter("width_m", ROAD_WIDTH)
	mat.set_shader_parameter("length_m", ROAD_LENGTH)
	mesh.material = mat
	mi.mesh = mesh
	mi.position = Vector3(0.0, 0.015, ROAD_START_Z + ROAD_LENGTH * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Hill: two 8 % ramps and a flat top, solid boxes (collision layer 1 so the wheels see them).
func _hill() -> void:
	var angle := atan(HILL_GRADE)
	var rise := HILL_RAMP * HILL_GRADE
	var thick := 1.0
	var slope_len := HILL_RAMP / cos(angle)
	# up-ramp: top surface from (z0, 0) to (z0 + ramp, rise)
	var z0 := HILL_START_Z
	var up_center := Vector3(HILL_X, rise * 0.5, z0 + HILL_RAMP * 0.5)
	var up_basis := Basis(Vector3.RIGHT, -angle)
	_static_box(Vector3(HILL_WIDTH, thick, slope_len),
		Transform3D(up_basis, up_center - up_basis.y * thick * 0.5), _concrete)
	# plateau
	var top_center := Vector3(HILL_X, rise - thick * 0.5, z0 + HILL_RAMP + HILL_TOP * 0.5)
	_static_box(Vector3(HILL_WIDTH, thick, HILL_TOP), Transform3D(Basis(), top_center), _concrete)
	# support block under the plateau (visual mass, also collides)
	_static_box(Vector3(HILL_WIDTH, rise - thick, HILL_TOP),
		Transform3D(Basis(), Vector3(HILL_X, (rise - thick) * 0.5, top_center.z)), _concrete)
	# down-ramp
	var z1 := z0 + HILL_RAMP + HILL_TOP
	var dn_center := Vector3(HILL_X, rise * 0.5, z1 + HILL_RAMP * 0.5)
	var dn_basis := Basis(Vector3.RIGHT, angle)
	_static_box(Vector3(HILL_WIDTH, thick, slope_len),
		Transform3D(dn_basis, dn_center - dn_basis.y * thick * 0.5), _concrete)


## Two speed bumps across the road (half-cylinders, radius 0.5 m, 8 cm high).
func _bumps() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.75, 0.15)
	mat.roughness = 0.7
	for z in [160.0, 175.0]:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var r := 0.5
		var h := 0.08
		body.position = Vector3(0.0, h - r, z)
		body.rotation = Vector3(0.0, 0.0, PI / 2.0)
		var cs := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = r
		shape.height = ROAD_WIDTH
		cs.shape = shape
		body.add_child(cs)
		var mi := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = r
		mesh.bottom_radius = r
		mesh.height = ROAD_WIDTH
		mesh.radial_segments = 24
		mesh.rings = 1
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mi)
		add_child(body)


## Slalom cones (visual only, one draw call): along x = -30, every 25 m.
func _cones() -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.04
	mesh.bottom_radius = 0.2
	mesh.height = 0.75
	mesh.radial_segments = 10
	mesh.rings = 1
	mesh.material = _paint
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	var points: Array[Vector3] = []
	for i in 10:
		points.append(Vector3(-30.0, 0.375, 10.0 + i * 25.0))
	# gate marking the skid pad entry
	points.append(Vector3(-55.0, 0.375, -20.0))
	points.append(Vector3(-65.0, 0.375, -20.0))
	mm.instance_count = points.size()
	for i in points.size():
		mm.set_instance_transform(i, Transform3D(Basis(), points[i]))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Cones"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


## Skid pad: a painted 25 m radius ring (visual only).
func _skidpad() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "SkidPad"
	var mesh := TorusMesh.new()
	mesh.inner_radius = 24.85
	mesh.outer_radius = 25.15
	mesh.rings = 96
	mesh.ring_segments = 3
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.9, 0.9, 0.88)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	mi.scale = Vector3(1.0, 0.02, 1.0)
	mi.position = Vector3(-60.0, 0.01, -50.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
