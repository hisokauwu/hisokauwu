## On-screen steering wheel. Put a finger on it and turn it like a real wheel (the angle follows
## the finger around the centre). Up to ±`max_turn_deg` of wheel rotation maps to full steering;
## on release it springs back to centre. Clockwise (turn right) gives a negative value, matching
## the vehicle convention (+ = left).
class_name TouchSteeringWheel
extends Control

@export var max_turn_deg := 450.0
@export var return_speed_deg := 720.0

var rotation_deg := 0.0 ## + = clockwise on screen
var value := 0.0 ## -1..1, + = left
var _touch_index := -1
var _mouse := false
var _last_angle := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE


func is_held() -> bool:
	return _touch_index != -1 or _mouse


func _angle(pos: Vector2) -> float:
	return rad_to_deg((pos - size * 0.5).angle())


func _grab(pos: Vector2) -> void:
	_last_angle = _angle(pos)


func _turn(pos: Vector2) -> void:
	if (pos - size * 0.5).length() < size.x * 0.08:
		return # too close to the centre: the angle is unstable
	var a := _angle(pos)
	rotation_deg = clampf(rotation_deg + wrapf(a - _last_angle, -180.0, 180.0), -max_turn_deg, max_turn_deg)
	_last_angle = a
	_update_value()


func _update_value() -> void:
	value = -rotation_deg / max_turn_deg
	queue_redraw()


func _process(delta: float) -> void:
	if not is_held() and rotation_deg != 0.0:
		rotation_deg = move_toward(rotation_deg, 0.0, return_speed_deg * delta)
		_update_value()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and _touch_index == -1:
			_touch_index = t.index
			_grab(t.position)
		elif not t.pressed and t.index == _touch_index:
			_touch_index = -1
		accept_event()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _touch_index:
			_turn(d.position)
		accept_event()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_LEFT:
			_mouse = b.pressed
			if b.pressed:
				_grab(b.position)
			accept_event()
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		if _mouse:
			_turn((event as InputEventMouseMotion).position)
		accept_event()
	elif event is InputEventMouseButton or event is InputEventMouseMotion:
		accept_event()


func _has_point(point: Vector2) -> bool:
	return (point - size * 0.5).length() <= size.x * 0.5


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	draw_circle(c, r, Color(0.08, 0.09, 0.1, 0.35))
	draw_arc(c, r * 0.86, 0.0, TAU, 64, Color(0.1, 0.1, 0.11, 0.9), r * 0.18, true)
	draw_arc(c, r * 0.86, 0.0, TAU, 64, Color(1, 1, 1, 0.25), 2.0, true)
	var rot := deg_to_rad(rotation_deg)
	for a in [0.0, PI, PI * 0.5]:
		var dir := Vector2.RIGHT.rotated(a + rot)
		draw_line(c + dir * r * 0.18, c + dir * r * 0.78, Color(0.15, 0.15, 0.16, 0.9), r * 0.11)
	draw_circle(c, r * 0.2, Color(0.15, 0.15, 0.16, 0.95))
	# top-centre marker shows the wheel position
	var top := Vector2.UP.rotated(rot)
	draw_circle(c + top * r * 0.86, r * 0.07, Color(0.95, 0.55, 0.12, 0.95))
