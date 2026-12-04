## Driving cameras: CHASE (exterior, follows behind), CABIN (driver's eye), WHEEL (low view by
## the front-left wheel). Drag (one finger / left mouse) to look around; the view eases back
## after release. Pinch / mouse wheel zooms the chase camera. Touches already used by the
## on-screen controls never reach this node (they are consumed by the GUI).
## Runs in _process on the truck's interpolated transform (smooth at any frame rate).
class_name DrivingCamera
extends Camera3D

enum Mode { CHASE, CABIN, WHEEL }
const MODE_NAMES := ["Chase", "Cabin", "Wheel"]

## Driver's eye in truck coordinates (measured from the GLB in the inspection phase:
## behind the steering wheel at x = +0.66, clear of the seat backrest).
const CABIN_EYE := Vector3(0.62, 2.45, 1.1)
const CABIN_PITCH := -0.34
const WHEEL_EYE := Vector3(2.25, 0.8, 3.4)
const WHEEL_LOOK := Vector3(0.9, 0.55, 0.3)

@export var truck: TruckVehicle
@export var cabin_eye := CABIN_EYE
@export var cabin_pitch := CABIN_PITCH ## rad, negative = looking down
@export var cabin_fov := 80.0
@export var chase_distance := 11.0
@export var chase_height := 3.6
@export var drag_sensitivity := 0.005
@export var return_delay := 1.5 ## s after release before the view eases back
@export var return_speed := 2.0

var mode := Mode.CHASE
var look_yaw := 0.0 ## user offset, rad (+ = look left)
var look_pitch := 0.0 ## user offset, rad (+ = look up)

var _chase_yaw := 0.0
var _distance := 11.0
var _touches := {}
var _pinch_start := 0.0
var _pinch_dist_start := 0.0
var _mouse_drag := false
var _idle := 10.0
var _prev_vel := Vector3.ZERO
var _sway := Vector3.ZERO
var _initialised := false


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_distance = chase_distance
	_apply_mode_settings()


func set_mode(m: Mode) -> void:
	mode = m
	look_yaw = 0.0
	look_pitch = 0.0
	_apply_mode_settings()


func cycle_mode() -> void:
	set_mode(((mode + 1) % Mode.size()) as Mode)


func mode_name() -> String:
	return MODE_NAMES[mode]


func _apply_mode_settings() -> void:
	match mode:
		Mode.CHASE:
			fov = 60.0
			near = 0.1
		Mode.CABIN:
			fov = cabin_fov
			near = 0.03
		Mode.WHEEL:
			fov = 62.0
			near = 0.05


# ------------------------------------------------------------------ input

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position
		else:
			_touches.erase(t.index)
		if _touches.size() == 2:
			var p: Array = _touches.values()
			_pinch_start = (p[0] as Vector2).distance_to(p[1])
			_pinch_dist_start = _distance
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if not _touches.has(d.index):
			return
		_touches[d.index] = d.position
		if _touches.size() == 1:
			_look(d.relative)
		elif _touches.size() == 2 and _pinch_start > 1.0:
			var p: Array = _touches.values()
			var now := (p[0] as Vector2).distance_to(p[1])
			_distance = clampf(_pinch_dist_start * _pinch_start / maxf(now, 1.0), 6.0, 22.0)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_LEFT:
			_mouse_drag = b.pressed
		elif b.pressed and b.button_index == MOUSE_BUTTON_WHEEL_UP:
			_distance = clampf(_distance * 0.9, 6.0, 22.0)
		elif b.pressed and b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_distance = clampf(_distance * 1.1, 6.0, 22.0)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		if _mouse_drag:
			_look((event as InputEventMouseMotion).relative)


func _look(rel: Vector2) -> void:
	_idle = 0.0
	look_yaw -= rel.x * drag_sensitivity
	look_pitch -= rel.y * drag_sensitivity
	match mode:
		Mode.CABIN:
			look_yaw = clampf(look_yaw, -1.9, 1.9)
			look_pitch = clampf(look_pitch, -0.7, 0.6)
		Mode.CHASE:
			look_yaw = wrapf(look_yaw, -PI, PI)
			look_pitch = clampf(look_pitch, -0.9, 0.35)
		Mode.WHEEL:
			look_yaw = clampf(look_yaw, -1.0, 1.0)
			look_pitch = clampf(look_pitch, -0.5, 0.5)


func is_looking() -> bool:
	return _idle < return_delay


# ------------------------------------------------------------------ update

func _process(delta: float) -> void:
	if truck == null:
		return
	var xf := truck.get_global_transform_interpolated()
	_idle += delta
	if _idle > return_delay and not (_touches.size() > 0 or _mouse_drag):
		var k := 1.0 - exp(-return_speed * delta)
		look_yaw = lerpf(look_yaw, 0.0, k)
		look_pitch = lerpf(look_pitch, 0.0, k)
	match mode:
		Mode.CHASE:
			_update_chase(xf, delta)
		Mode.CABIN:
			_update_cabin(xf, delta)
		Mode.WHEEL:
			var eye := xf * WHEEL_EYE
			var look := xf * WHEEL_LOOK
			global_transform = Transform3D(Basis.looking_at(look - eye, xf.basis.y), eye)
			rotate_object_local(Vector3.UP, look_yaw)
			rotate_object_local(Vector3.RIGHT, look_pitch)


func _update_chase(xf: Transform3D, delta: float) -> void:
	var fwd := xf.basis.z
	var heading := atan2(fwd.x, fwd.z)
	if not _initialised:
		_chase_yaw = heading
		_initialised = true
	# lag behind the truck's heading a little (feels like a camera on a boom)
	_chase_yaw += wrapf(heading - _chase_yaw, -PI, PI) * (1.0 - exp(-3.5 * delta))
	var yaw := _chase_yaw + look_yaw
	# look_pitch + = look up (same as the cabin and wheel views): the camera drops lower behind
	# the truck, so dragging up raises the view instead of swinging the camera overhead.
	var pitch := atan2(chase_height, _distance) - look_pitch
	var pivot := xf.origin + Vector3.UP * 2.0 + Vector3(sin(_chase_yaw), 0.0, cos(_chase_yaw)) * 1.0
	var eye := pivot + Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)) * _distance
	eye.y = maxf(eye.y, xf.origin.y + 0.4) # never below the road near the truck
	global_transform = Transform3D(Basis.looking_at(pivot - eye, Vector3.UP), eye)


func _update_cabin(xf: Transform3D, delta: float) -> void:
	# Small head sway from the truck's acceleration (a few cm, smoothed).
	var vel := truck.linear_velocity
	var acc := (vel - _prev_vel) / maxf(delta, 0.001)
	_prev_vel = vel
	var local_acc := xf.basis.inverse() * acc
	var target := Vector3(-local_acc.x, 0.0, -local_acc.z) * 0.004
	target = target.limit_length(0.05)
	_sway = _sway.lerp(target, 1.0 - exp(-4.0 * delta))
	var eye := xf * (cabin_eye + _sway)
	var b := xf.basis * Basis(Vector3.UP, look_yaw) * Basis(Vector3.RIGHT, -(cabin_pitch + look_pitch))
	# Godot cameras look down -Z; the truck faces +Z, so turn the view round.
	b = b * Basis(Vector3.UP, PI)
	global_transform = Transform3D(b, eye)
