## Multi-touch button for the driving controls. Godot's Button only reacts to the first finger
## (through mouse emulation), so a second finger could not shift gear while the first holds the
## accelerator. This control handles every touch index itself, plus a real mouse for desktop.
class_name TouchButton
extends Control

signal pressed
signal released
signal toggled(on: bool)

@export var text := ""
@export var toggle_mode := false
@export var font_size := 22
@export var base_color := Color(0.12, 0.13, 0.15, 0.72)
@export var active_color := Color(0.95, 0.55, 0.12, 0.9)
@export var lit := false ## highlighted state set from outside (e.g. the selected gear)

var is_down := false
var is_on := false
var _touch_index := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE


func set_lit(on: bool) -> void:
	if lit != on:
		lit = on
		queue_redraw()


func set_on(on: bool) -> void:
	if is_on != on:
		is_on = on
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and _touch_index == -1:
			_touch_index = t.index
			_press()
		elif not t.pressed and t.index == _touch_index:
			_touch_index = -1
			_release()
		accept_event()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed and not is_down:
				_press()
			elif not b.pressed and is_down and _touch_index == -1:
				_release()
			accept_event()
	elif event is InputEventMouseButton or event is InputEventMouseMotion:
		accept_event() # emulated from a touch already handled above


func _press() -> void:
	is_down = true
	if toggle_mode:
		is_on = not is_on
		toggled.emit(is_on)
	pressed.emit()
	queue_redraw()


func _release() -> void:
	is_down = false
	released.emit()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and is_down and _touch_index == -1:
		_release()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var col := base_color
	if is_down or is_on or lit:
		col = active_color
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(minf(size.x, size.y) * 0.2))
	sb.border_color = Color(1, 1, 1, 0.25)
	sb.set_border_width_all(2)
	draw_style_box(sb, r)
	var font := ThemeDB.fallback_font
	var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	draw_string(font, Vector2((size.x - ts.x) * 0.5, (size.y + ts.y * 0.6) * 0.5), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 1, 1, 0.95))
