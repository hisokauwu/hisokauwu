## On-screen driving controls for Android (also usable with a mouse):
##  left: steering wheel, horn, engine, parking brake; right: brake and accelerator pedals,
##  gear selector P/R/N/D, +/- and auto/manual; top right: camera and back to inspection.
## Every control is multi-touch (TouchButton / TouchPedal / TouchSteeringWheel), so steering,
## accelerating and shifting can happen at the same time with different fingers.
class_name TouchControls
extends Control

signal action(action_name: String)

const MARGIN := 24.0

var _left := MARGIN ## left/right margins grow on phones with a camera cut-out (safe area)
var _right := MARGIN

var wheel: TouchSteeringWheel
var throttle: TouchPedal
var brake: TouchPedal
var buttons := {} ## name -> TouchButton


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_safe_margins()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# left side
	wheel = TouchSteeringWheel.new()
	wheel.name = "SteeringWheel"
	_place(wheel, Control.PRESET_BOTTOM_LEFT, Vector2(_left, -MARGIN - 300.0), Vector2(300, 300))
	add_child(wheel)
	_button("engine", "ENGINE", Control.PRESET_TOP_LEFT, Vector2(_left, 96), Vector2(130, 62))
	_button("park", "PARK", Control.PRESET_TOP_LEFT, Vector2(_left, 168), Vector2(130, 62), true)
	_button("horn", "HORN", Control.PRESET_TOP_LEFT, Vector2(_left + 140.0, 168), Vector2(110, 62))
	# right side: pedals
	brake = TouchPedal.new()
	brake.name = "Brake"
	brake.label = "BRAKE"
	brake.color = Color(0.85, 0.2, 0.15, 0.85)
	brake.min_value = 0.35
	_place(brake, Control.PRESET_BOTTOM_RIGHT, Vector2(-_right - 280.0, -MARGIN - 220.0), Vector2(125, 220))
	add_child(brake)
	throttle = TouchPedal.new()
	throttle.name = "Throttle"
	throttle.label = "GAS"
	throttle.color = Color(0.2, 0.75, 0.3, 0.85)
	throttle.min_value = 0.3
	_place(throttle, Control.PRESET_BOTTOM_RIGHT, Vector2(-_right - 140.0, -MARGIN - 260.0), Vector2(140, 260))
	add_child(throttle)
	# right side: gearbox
	var y := 96.0
	for g in ["P", "R", "N", "D"]:
		_button("sel_" + g, g, Control.PRESET_TOP_RIGHT, Vector2(-_right - 78.0, y), Vector2(78, 62))
		y += 70.0
	_button("up", "+", Control.PRESET_TOP_RIGHT, Vector2(-_right - 178.0, 96), Vector2(90, 62))
	_button("down", "−", Control.PRESET_TOP_RIGHT, Vector2(-_right - 178.0, 166), Vector2(90, 62))
	_button("mode", "AUTO", Control.PRESET_TOP_RIGHT, Vector2(-_right - 178.0, 236), Vector2(90, 62))
	# top right
	_button("fps", "30 FPS", Control.PRESET_TOP_LEFT, Vector2(_left, 16), Vector2(110, 60))
	_button("camera", "CAMERA", Control.PRESET_TOP_RIGHT, Vector2(-_right - 300.0, 16), Vector2(130, 60))
	_button("exit", "INSPECT", Control.PRESET_TOP_RIGHT, Vector2(-_right - 150.0, 16), Vector2(150, 60))


## On a phone, keep the controls out of the camera cut-out / rounded corners (left and right
## edges in landscape). Desktop: plain margins.
func _safe_margins() -> void:
	if not OS.has_feature("mobile"):
		return
	var screen := DisplayServer.screen_get_size()
	var safe := DisplayServer.get_display_safe_area()
	var vp := get_viewport_rect().size
	if screen.x <= 0 or vp.x <= 0.0:
		return
	var k := vp.x / float(screen.x)
	_left = MARGIN + maxf(0.0, safe.position.x * k)
	_right = MARGIN + maxf(0.0, (screen.x - safe.end.x) * k)


func set_fps_label(fps: int) -> void:
	var b := buttons["fps"] as TouchButton
	b.text = "%d FPS" % fps
	b.queue_redraw()


func _place(c: Control, preset: int, pos: Vector2, sz: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = pos.x
	c.offset_top = pos.y
	c.offset_right = pos.x + sz.x
	c.offset_bottom = pos.y + sz.y


func _button(id: String, text: String, preset: int, pos: Vector2, sz: Vector2, toggle := false) -> TouchButton:
	var b := TouchButton.new()
	b.name = id
	b.text = text
	b.toggle_mode = toggle
	_place(b, preset, pos, sz)
	add_child(b)
	buttons[id] = b
	if id == "horn":
		b.pressed.connect(func() -> void: action.emit("horn_on"))
		b.released.connect(func() -> void: action.emit("horn_off"))
	else:
		b.pressed.connect(func() -> void: action.emit(id))
	return b


## Reflect the vehicle state on the buttons (selected gear, parking brake, mode).
func show_state(selector: String, park_on: bool, manual: bool, engine_on: bool) -> void:
	for g in ["P", "R", "N", "D"]:
		(buttons["sel_" + g] as TouchButton).set_lit(g == selector)
	(buttons["park"] as TouchButton).set_on(park_on)
	var m := buttons["mode"] as TouchButton
	var t := "MAN" if manual else "AUTO"
	if m.text != t:
		m.text = t
		m.queue_redraw()
	(buttons["engine"] as TouchButton).set_lit(engine_on)
