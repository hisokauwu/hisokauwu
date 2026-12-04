## Layout editor overlay. While it is open the game is paused and the controls do nothing; instead:
##  * touch / drag any control to move it,
##  * drag the square handle at its corner, or pinch with two fingers anywhere, to resize it,
##  * mouse wheel resizes too (desktop); toolbar: − / + (size), Reset control, Reset all, Cancel, Save.
## Every control (each button, the wheel, both pedals, the selector, the dashboard …) can be edited.
class_name UiLayoutEditor
extends Control

signal finished(saved: bool)

const HANDLE := 26.0

var controls: Node ## DrivingControls
var layout: UiLayout
var selected := ""
var toolbar := {}

var _snap := {}
var _mode := "" ## "", "move", "resize", "pinch"
var _touches := {} ## index -> position
var _start_rect := Rect2()
var _start_pos := Vector2.ZERO
var _start_dist := 1.0
var _primary := -1


func open(p_controls: Node, p_layout: UiLayout) -> void:
	controls = p_controls
	layout = p_layout
	_snap = layout.snapshot()
	selected = ""
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	var items := [["smaller", "−"], ["bigger", "+"], ["reset_one", "RESET\nCONTROL"], ["reset_all", "RESET\nALL"], ["cancel", "CANCEL"], ["save", "SAVE"]]
	for it in items:
		var b := UiButton.new()
		b.id = it[0]
		b.text = it[1]
		b.text_size = 15 if it[1].length() > 2 else 26
		b.pressed.connect(_on_tool.bind(it[0]))
		add_child(b)
		toolbar[it[0]] = b
	resized.connect(_place_toolbar)
	_place_toolbar()


## Language changed (I18n): texts are drawn by hand, so draw again.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _place_toolbar() -> void:
	var u := UiLayout.unit(size)
	var w := 96.0 * u
	var h := 50.0 * u
	var gap := 8.0 * u
	var total := toolbar.size() * w + (toolbar.size() - 1) * gap
	var x := (size.x - total) * 0.5
	for k in toolbar:
		var b: UiButton = toolbar[k]
		b.position = Vector2(x, size.y * 0.24)
		b.size = Vector2(w, h)
		b.text_size = int((15.0 if b.text.length() > 2 else 26.0) * u)
		x += w + gap
	queue_redraw()


func _on_tool(what: String) -> void:
	match what:
		"smaller", "bigger":
			_scale_selected(0.9 if what == "smaller" else 1.1)
		"reset_one":
			if selected != "":
				layout.reset(selected)
				controls.apply_layout()
		"reset_all":
			layout.reset()
			controls.apply_layout()
		"cancel":
			layout.restore(_snap)
			controls.apply_layout()
			finished.emit(false)
		"save":
			finished.emit(true)
	queue_redraw()


func _scale_selected(k: float) -> void:
	if selected == "":
		return
	var r: Rect2 = controls.element_rect(selected)
	var c := r.get_center()
	var s := r.size * k
	_apply(selected, Rect2(c - s * 0.5, s))


func _apply(id: String, r: Rect2) -> void:
	var u := UiLayout.unit(size)
	var min_s := UiLayout.MIN_SIZE * u
	if controls.keeps_aspect(id):
		var a: Vector2 = controls.element_rect(id).size
		var k := maxf(r.size.x / a.x, r.size.y / a.y)
		k = maxf(k, min_s / minf(a.x, a.y))
		var c := r.get_center()
		r = Rect2(c - a * k * 0.5, a * k)
	r.size = r.size.max(Vector2(min_s, min_s)).min(size)
	r.position = r.position.clamp(Vector2.ZERO, size - r.size)
	layout.set_rect(id, r, size)
	controls.apply_layout()
	queue_redraw()


func _element_at(pos: Vector2) -> String:
	if selected != "" and controls.element_rect(selected).grow(8.0).has_point(pos):
		return selected
	var best := ""
	var best_area := INF
	for id in controls.element_ids():
		var r: Rect2 = controls.element_rect(id)
		if r.grow(6.0).has_point(pos) and r.get_area() < best_area:
			best = id
			best_area = r.get_area()
	return best


func _handle_rect(id: String) -> Rect2:
	var r: Rect2 = controls.element_rect(id)
	var h := HANDLE * UiLayout.unit(size)
	return Rect2(r.end - Vector2(h, h) * 0.5, Vector2(h, h))


func _press(index: int, pos: Vector2) -> void:
	_touches[index] = pos
	if _touches.size() == 1:
		_primary = index
		if selected != "" and _handle_rect(selected).grow(6.0).has_point(pos):
			_mode = "resize"
		else:
			selected = _element_at(pos)
			_mode = "move" if selected != "" else ""
		if selected != "":
			_start_rect = controls.element_rect(selected)
		_start_pos = pos
	elif _touches.size() == 2 and selected != "":
		_mode = "pinch"
		var p: Array = _touches.values()
		_start_dist = maxf((p[0] as Vector2).distance_to(p[1]), 1.0)
		_start_rect = controls.element_rect(selected)
	queue_redraw()


func _drag(index: int, pos: Vector2) -> void:
	if not _touches.has(index):
		return
	_touches[index] = pos
	if selected == "":
		return
	match _mode:
		"move":
			if index == _primary:
				_apply(selected, Rect2(_start_rect.position + pos - _start_pos, _start_rect.size))
		"resize":
			if index == _primary:
				_apply(selected, Rect2(_start_rect.position, _start_rect.size + pos - _start_pos))
		"pinch":
			if _touches.size() >= 2:
				var p: Array = _touches.values()
				var k := (p[0] as Vector2).distance_to(p[1]) / _start_dist
				var c := _start_rect.get_center()
				_apply(selected, Rect2(c - _start_rect.size * k * 0.5, _start_rect.size * k))


func _release(index: int) -> void:
	_touches.erase(index)
	if _touches.is_empty():
		_mode = ""
		_primary = -1
	elif _mode == "pinch":
		_mode = "" # one finger left: stop until all are lifted
	queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		_on_tool("cancel")
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_press(t.index, t.position)
		else:
			_release(t.index)
		accept_event()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_drag(d.index, d.position)
		accept_event()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				_press(100, b.position)
			else:
				_release(100)
		elif b.pressed and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if selected == "":
				selected = _element_at(b.position)
			_scale_selected(1.06 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.06)
		accept_event()
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		if _touches.has(100):
			_drag(100, (event as InputEventMouseMotion).position)
		accept_event()
	elif event is InputEventMouseButton or event is InputEventMouseMotion:
		accept_event()


var _g := UiGeom.new()


static func _outline_pts(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


func _draw() -> void:
	var g := _g
	g.clear()
	g.rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.25), 0.0)
	var u := UiLayout.unit(size)
	for id in controls.element_ids():
		var r: Rect2 = controls.element_rect(id)
		if id == selected:
			g.polyline(_outline_pts(r), 3.0, UiTheme.WHITE, true)
		else:
			g.polyline(_outline_pts(r), 1.5, Color(1, 1, 1, 0.45), true)
	if selected != "":
		var hr := _handle_rect(selected)
		g.rect(hr, UiTheme.WHITE)
		g.rect(hr.grow(-3.0), UiTheme.RIM_DARK)
		var r: Rect2 = controls.element_rect(selected)
		var label: String = controls.element_name(selected)
		g.text_centered(label, Vector2(r.get_center().x, r.position.y - 12.0 * u if r.position.y > 30.0 * u else r.end.y + 14.0 * u), int(15 * u), UiTheme.WHITE)
	var hint := "EDIT LAYOUT – drag a control to move it · drag its corner square or pinch to resize"
	g.text_centered(hint, Vector2(size.x * 0.5, size.y * 0.24 - 18.0 * u), int(15 * u), UiTheme.WHITE)
	g.submit(self)
