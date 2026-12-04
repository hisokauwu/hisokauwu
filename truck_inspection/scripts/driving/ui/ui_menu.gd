## Pause menu and confirmation dialog. While it is open the game is paused (vehicle physics, audio
## and driving input stop) and the controls behind it are blocked.
class_name UiMenu
extends Control

signal chosen(item: String)
signal slider_changed(item: String, value: float)

var _panel_rect := Rect2()
var _title := ""
var _body := ""
var _buttons: Array[UiElement] = [] ## buttons and sliders, top to bottom


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	resized.connect(_layout)


## items: Array of [id, label] (a button) or [id, label, {"slider": true, "min", "max", "step",
## "value"}] (a slider; its label may hold "%d" for the value in percent).
func open(title: String, items: Array, body := "") -> void:
	_title = title
	_body = body
	for b in _buttons:
		b.queue_free()
	_buttons.clear()
	for it in items:
		if it.size() > 2 and it[2] is Dictionary and it[2].get("slider", false):
			var o: Dictionary = it[2]
			var sl := UiSlider.new()
			sl.id = it[0]
			sl.label = it[1]
			sl.min_value = o.get("min", 0.0)
			sl.max_value = o.get("max", 1.0)
			sl.step = o.get("step", 0.05)
			sl.value = o.get("value", sl.min_value)
			sl.value_changed.connect(func(v: float) -> void: slider_changed.emit(sl.id, v))
			add_child(sl)
			_buttons.append(sl)
			continue
		var b := UiButton.new()
		b.id = it[0]
		b.text = it[1]
		b.pressed.connect(func() -> void: chosen.emit(b.id))
		add_child(b)
		_buttons.append(b)
	show()
	_layout()


## Language changed (I18n): texts are drawn by hand, so draw again.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func item_button(item: String) -> UiButton:
	for b in _buttons:
		if b.id == item and not b.is_queued_for_deletion():
			return b as UiButton
	return null


func item_slider(item: String) -> UiSlider:
	for b in _buttons:
		if b.id == item and not b.is_queued_for_deletion():
			return b as UiSlider
	return null


func _layout() -> void:
	var u := UiLayout.unit(size)
	var bw := 300.0 * u
	var bh := 48.0 * u
	var gap := 10.0 * u
	var top := (64.0 + (34.0 if _body != "" else 0.0)) * u
	var h := top + 14.0 * u
	for b in _buttons:
		h += _row_h(b, bh) + gap
	_panel_rect = Rect2((size - Vector2(bw + 48.0 * u, h)) * 0.5, Vector2(bw + 48.0 * u, h))
	var y := _panel_rect.position.y + top
	for b in _buttons:
		b.position = Vector2(_panel_rect.position.x + 24.0 * u, y)
		b.size = Vector2(bw, _row_h(b, bh))
		b.set("text_size", int(18 * u))
		y += _row_h(b, bh) + gap
	queue_redraw()


## Sliders are taller: caption above, track below.
static func _row_h(b: UiElement, bh: float) -> float:
	return bh * 1.5 if b is UiSlider else bh


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_pressed() and not event.is_echo() and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		chosen.emit("resume")
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	accept_event() # block everything behind the menu


var _g := UiGeom.new()


func _draw() -> void:
	var g := _g
	g.clear()
	var u := UiLayout.unit(size)
	g.rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55), 0.0)
	UiTheme.panel(g, _panel_rect)
	g.text_centered(_title, Vector2(_panel_rect.get_center().x, _panel_rect.position.y + 34.0 * u), int(22 * u), UiTheme.WHITE)
	if _body != "":
		g.text_centered(_body, Vector2(_panel_rect.get_center().x, _panel_rect.position.y + 70.0 * u), int(15 * u), UiTheme.SILVER)
	g.submit(self)
