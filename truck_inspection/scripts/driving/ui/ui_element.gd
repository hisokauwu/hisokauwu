## Base of every on-screen driving control. Handles each touch index itself (Godot's Button only
## follows the first finger through mouse emulation), so any number of controls can be held at
## once; a real mouse works too on desktop. Subclasses implement _down / _move / _up / _draw.
## `id` is the key in the layout (UiLayout) – every element can be moved and resized there.
class_name UiElement
extends Control

signal pressed
signal released

var id := ""
var display_name := "" ## shown in the layout editor
var release_on_exit := false ## buttons: a mouse leaving the control releases it

var _touch := -1
var _mouse := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	resized.connect(queue_redraw)


func is_held() -> bool:
	return _touch != -1 or _mouse


## Drop any finger / mouse that is holding this control (pause menu, layout editor).
func cancel_input() -> void:
	if is_held():
		_touch = -1
		_mouse = false
		_up(Vector2(-1.0, -1.0))


func _down(_pos: Vector2) -> void:
	pass


func _move(_pos: Vector2) -> void:
	pass


func _up(_pos: Vector2) -> void:
	pass


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and _touch == -1 and not _mouse:
			_touch = t.index
			_down(t.position)
		elif not t.pressed and t.index == _touch:
			_touch = -1
			_up(t.position)
		accept_event()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _touch:
			_move(d.position)
		accept_event()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed and not is_held():
				_mouse = true
				_down(b.position)
			elif not b.pressed and _mouse:
				_mouse = false
				_up(b.position)
			accept_event()
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		if _mouse:
			_move((event as InputEventMouseMotion).position)
		accept_event()
	elif event is InputEventMouseButton or event is InputEventMouseMotion:
		accept_event() # emulated from a touch that was handled above


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw() # language changed (I18n): texts are drawn by hand
	# no stuck input: a control that is hidden (steering mode switched) or an app sent to the
	# background (Android notification, home button – its touch release never arrives) lets go
	if (what == NOTIFICATION_VISIBILITY_CHANGED and not visible) or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel_input()
	if what == NOTIFICATION_MOUSE_EXIT and release_on_exit and _mouse:
		_mouse = false
		_up(Vector2(-1.0, -1.0))
