## Orbit / zoom camera for mouse and touch (Android).
##  * 1 finger or left mouse drag: orbit
##  * 2 finger pinch or mouse wheel: zoom
##  * 2 finger drag or right/middle mouse drag: pan the target
## Views are set with set_view(); the camera eases toward them.
## Based on the scripts/orbit_camera.gd delivered in S770_01_PROYECTO_MODELO.zip (rewritten).
class_name OrbitCamera
extends Node3D

@export var target := Vector3(0.0, 1.65, -0.45)
@export var yaw := 0.65
@export var pitch := 0.22
@export var distance := 10.0
@export var min_distance := 3.0
@export var max_distance := 22.0
@export var min_pitch := -0.05
@export var max_pitch := 1.45
@export var drag_sensitivity := 0.006
@export var smoothing := 10.0

var _goal_target := target
var _goal_yaw := yaw
var _goal_pitch := pitch
var _goal_distance := distance
var _touches := {}
var _pinch_start := 0.0
var _pinch_dist_start := 0.0
var _mouse_rotate := false
var _mouse_pan := false

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	_goal_target = target
	_goal_yaw = yaw
	_goal_pitch = pitch
	_goal_distance = distance
	_apply()


func set_view(p_target: Vector3, p_yaw: float, p_pitch: float, p_distance: float,
		p_min := 3.0, p_max := 22.0, p_min_pitch := -0.05, p_max_pitch := 1.45, instant := false) -> void:
	min_distance = p_min
	max_distance = p_max
	min_pitch = p_min_pitch
	max_pitch = p_max_pitch
	_goal_target = p_target
	# take the short way round
	_goal_yaw = yaw + wrapf(p_yaw - yaw, -PI, PI)
	_goal_pitch = clampf(p_pitch, min_pitch, max_pitch)
	_goal_distance = clampf(p_distance, min_distance, max_distance)
	if instant:
		target = _goal_target
		yaw = _goal_yaw
		pitch = _goal_pitch
		distance = _goal_distance
		_apply()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position
		else:
			_touches.erase(t.index)
		if _touches.size() == 2:
			var p: Array = _touches.values()
			_pinch_dist_start = (p[0] as Vector2).distance_to(p[1])
			_pinch_start = _goal_distance
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if _touches.size() <= 1:
			_rotate(d.relative)
		elif _touches.size() == 2:
			_touches[d.index] = d.position
			var p: Array = _touches.values()
			var dist := (p[0] as Vector2).distance_to(p[1])
			if _pinch_dist_start > 1.0 and dist > 1.0:
				_goal_distance = clampf(_pinch_start * _pinch_dist_start / dist, min_distance, max_distance)
			_pan(d.relative * 0.5)
		if _touches.has(d.index):
			_touches[d.index] = d.position
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var b := event as InputEventMouseButton
		match b.button_index:
			MOUSE_BUTTON_LEFT:
				_mouse_rotate = b.pressed
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				_mouse_pan = b.pressed
			MOUSE_BUTTON_WHEEL_UP:
				if b.pressed:
					zoom(0.9)
			MOUSE_BUTTON_WHEEL_DOWN:
				if b.pressed:
					zoom(1.0 / 0.9)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		var m := event as InputEventMouseMotion
		if _mouse_rotate:
			_rotate(m.relative)
		elif _mouse_pan:
			_pan(m.relative)


func zoom(factor: float) -> void:
	_goal_distance = clampf(_goal_distance * factor, min_distance, max_distance)


func _rotate(rel: Vector2) -> void:
	_goal_yaw -= rel.x * drag_sensitivity
	_goal_pitch = clampf(_goal_pitch + rel.y * drag_sensitivity, min_pitch, max_pitch)


func _pan(rel: Vector2) -> void:
	var basis := camera.global_transform.basis
	var scale := maxf(_goal_distance, 0.5) * 0.0015
	_goal_target += (-basis.x * rel.x + basis.y * rel.y) * scale


func _process(delta: float) -> void:
	var k := 1.0 - exp(-smoothing * delta)
	target = target.lerp(_goal_target, k)
	yaw = lerpf(yaw, _goal_yaw, k)
	pitch = lerpf(pitch, _goal_pitch, k)
	distance = lerpf(distance, _goal_distance, k)
	_apply()


func _apply() -> void:
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
	camera.global_position = global_transform * (target + offset)
	camera.look_at(global_transform * target, Vector3.UP)
