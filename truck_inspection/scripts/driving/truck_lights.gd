## Headlights, turn signals and hazard lights on the truck.
##  * Headlights: two spot lights WITHOUT shadows (cheap on mobile) that light the road ahead; the
##    model's round headlamp lenses glow and small red tail lamps light up.
##  * Turn signals / hazard: amber lamp faces at the four corners blink at ~85 per minute; the
##    dashboard reads `left_lamp()` / `right_lamp()`. A turn signal cancels itself after the wheel
##    has been turned that way and back to centre, like a real stalk.
## The model has no separate lamp meshes, so the glowing parts are small added shapes placed on
## its lamp positions (no new assets).
class_name TruckLights
extends Node3D

signal changed

const BLINK_PERIOD := 0.7
const FRONT_Z := 2.395 ## just in front of the bumper (model front at z 2.38)
const REAR_Z := -3.455 ## just behind the rear cross-member (model rear at z -3.44)

var truck: TruckVehicle
var headlights := false
var left := false
var right := false
var hazard := false
var blink_on := false

var spots: Array[SpotLight3D] = []
var _head_faces: Array[MeshInstance3D] = []
var _tail_faces: Array[MeshInstance3D] = []
var _left_faces: Array[MeshInstance3D] = []
var _right_faces: Array[MeshInstance3D] = []
var _t := 0.0
var _peak := 0.0


func setup(p_truck: TruckVehicle) -> void:
	truck = p_truck
	var white := _mat(Color(1.0, 0.97, 0.9))
	var amber := _mat(Color(1.0, 0.55, 0.05))
	var red := _mat(Color(0.9, 0.05, 0.03))
	for x in [0.88, -0.88]:
		var s := SpotLight3D.new()
		s.position = Vector3(x, 0.72, FRONT_Z + 0.02)
		s.basis = Basis.looking_at(Vector3(0.0, -0.06, 1.0)) # forward (+Z), slightly down
		s.spot_range = 45.0
		s.spot_angle = 24.0
		s.spot_angle_attenuation = 0.6
		s.spot_attenuation = 0.7
		s.light_energy = 6.0
		s.light_color = Color(1.0, 0.96, 0.88)
		s.shadow_enabled = false
		s.light_specular = 0.3
		s.visible = false
		add_child(s)
		spots.append(s)
		# glow on the model's own round headlamp lenses (main + outer lamp each side)
		_head_faces.append(_lens(Vector3(x, 0.72, 2.36), 0.055, white))
		_head_faces.append(_lens(Vector3(x * 1.284, 0.72, 2.36), 0.045, white))
		_tail_faces.append(_face(Vector3(x * 0.76, 0.75, REAR_Z), Vector2(0.12, 0.08), red, true))
	_left_faces.append(_face(Vector3(1.12, 0.9, FRONT_Z), Vector2(0.1, 0.07), amber, false))
	_right_faces.append(_face(Vector3(-1.12, 0.9, FRONT_Z), Vector2(0.1, 0.07), amber, false))
	_left_faces.append(_face(Vector3(0.88, 0.75, REAR_Z), Vector2(0.1, 0.07), amber, true))
	_right_faces.append(_face(Vector3(-0.88, 0.75, REAR_Z), Vector2(0.1, 0.07), amber, true))
	_refresh()


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m


func _face(pos: Vector3, sz: Vector2, m: Material, rear: bool) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = sz
	q.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.position = pos
	if rear:
		mi.rotation.y = PI
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


## Small flattened sphere: a glowing lamp lens.
func _lens(pos: Vector3, r: float, m: Material) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 12
	sm.rings = 6
	sm.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	mi.position = pos
	mi.scale = Vector3(1.0, 1.0, 0.45)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


func set_headlights(on: bool) -> void:
	headlights = on
	_refresh()


func toggle_left() -> void:
	left = not left
	right = false
	_peak = 0.0
	_restart_blink()


func toggle_right() -> void:
	right = not right
	left = false
	_peak = 0.0
	_restart_blink()


func toggle_hazard() -> void:
	hazard = not hazard
	_restart_blink()


func all_off() -> void:
	left = false
	right = false
	hazard = false
	_restart_blink()


func left_lamp() -> bool:
	return blink_on and (left or hazard)


func right_lamp() -> bool:
	return blink_on and (right or hazard)


func _restart_blink() -> void:
	_t = 0.0
	blink_on = left or right or hazard
	_refresh()


func _process(delta: float) -> void:
	if not (left or right or hazard):
		return
	_t += delta
	if _t >= BLINK_PERIOD * 0.5:
		_t -= BLINK_PERIOD * 0.5
		blink_on = not blink_on
		_refresh()


func _physics_process(_delta: float) -> void:
	if truck == null or hazard or not (left or right):
		return
	var s := truck.steer_input # driver's wheel position, + = left
	if left:
		_peak = maxf(_peak, s)
		if _peak > 0.35 and s < 0.08:
			left = false
			_restart_blink()
	elif right:
		_peak = maxf(_peak, -s)
		if _peak > 0.35 and s > -0.08:
			right = false
			_restart_blink()


func _refresh() -> void:
	for s in spots:
		s.visible = headlights
	for f in _head_faces + _tail_faces:
		f.visible = headlights
	for f in _left_faces:
		f.visible = left_lamp()
	for f in _right_faces:
		f.visible = right_lamp()
	changed.emit()
