## Multi-touch pedal. Pressing anywhere on it gives at least `min_value`; the higher the finger
## on the pedal, the more it pushes (top 20 % = full). Sliding the finger changes the value.
class_name TouchPedal
extends Control

@export var label := ""
@export var color := Color(0.2, 0.75, 0.3, 0.85)
@export var min_value := 0.3

var value := 0.0
var _touch_index := -1
var _mouse := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE


func _value_at(pos: Vector2) -> float:
	var t := 1.0 - clampf(pos.y / maxf(size.y, 1.0), 0.0, 1.0)
	return clampf(lerpf(min_value, 1.0, t / 0.8), min_value, 1.0)


func _set_value(v: float) -> void:
	if not is_equal_approx(v, value):
		value = v
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and _touch_index == -1:
			_touch_index = t.index
			_set_value(_value_at(t.position))
		elif not t.pressed and t.index == _touch_index:
			_touch_index = -1
			_set_value(0.0)
		accept_event()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _touch_index:
			_set_value(_value_at(d.position))
		accept_event()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_LEFT:
			_mouse = b.pressed
			_set_value(_value_at(b.position) if b.pressed else 0.0)
			accept_event()
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		if _mouse:
			_set_value(_value_at((event as InputEventMouseMotion).position))
		accept_event()
	elif event is InputEventMouseButton or event is InputEventMouseMotion:
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _mouse:
		_mouse = false
		_set_value(0.0)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.11, 0.13, 0.65)
	sb.set_corner_radius_all(14)
	sb.border_color = Color(1, 1, 1, 0.3)
	sb.set_border_width_all(2)
	draw_style_box(sb, r)
	if value > 0.0:
		var h := size.y * value
		var fill := StyleBoxFlat.new()
		fill.bg_color = color
		fill.set_corner_radius_all(14)
		draw_style_box(fill, Rect2(0.0, size.y - h, size.x, h))
	# tread lines
	for i in 5:
		var y := size.y * (0.2 + i * 0.15)
		draw_line(Vector2(size.x * 0.2, y), Vector2(size.x * 0.8, y), Color(1, 1, 1, 0.18), 3.0)
	var font := ThemeDB.fallback_font
	var ts := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, 20)
	draw_string(font, Vector2((size.x - ts.x) * 0.5, 30.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, 0.95))
