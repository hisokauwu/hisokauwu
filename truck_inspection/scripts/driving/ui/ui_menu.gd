## Pause menu and confirmation dialog. While it is open the game is paused (vehicle physics, audio
## and driving input stop) and the controls behind it are blocked.
class_name UiMenu
extends Control

signal chosen(item: String)

var _panel_rect := Rect2()
var _title := ""
var _body := ""
var _buttons: Array[UiButton] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	resized.connect(_layout)


## items: Array of [id, label]
func open(title: String, items: Array, body := "") -> void:
	_title = title
	_body = body
	for b in _buttons:
		b.queue_free()
	_buttons.clear()
	for it in items:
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
			return b
	return null


func _layout() -> void:
	var u := UiLayout.unit(size)
	var bw := 300.0 * u
	var bh := 48.0 * u
	var gap := 10.0 * u
	var top := (64.0 + (34.0 if _body != "" else 0.0)) * u
	var h := top + _buttons.size() * (bh + gap) + 14.0 * u
	_panel_rect = Rect2((size - Vector2(bw + 48.0 * u, h)) * 0.5, Vector2(bw + 48.0 * u, h))
	var y := _panel_rect.position.y + top
	for b in _buttons:
		b.position = Vector2(_panel_rect.position.x + 24.0 * u, y)
		b.size = Vector2(bw, bh)
		b.text_size = int(18 * u)
		y += bh + gap
	queue_redraw()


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
