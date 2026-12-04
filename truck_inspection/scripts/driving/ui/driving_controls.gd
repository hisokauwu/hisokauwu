## On-screen driving interface (Android first, mouse works too): neutral black / grey / silver /
## white controls around a clear centre.
##   top left: pause, camera, screenshot; left panel (collapsible): horn, headlights, turn signals,
##   hazard; bottom left: steering wheel, ◀ ▶ steering buttons, steering-mode switch;
##   top right: reset truck, wipers (pending), seatbelt, menu; right: cruise control, hill-hold,
##   parking brake, engine start/stop; lower right, within reach of the right thumb: gear selector
##   (auto/manual, P R N D) with + / − beside it, the accelerator (upper position, right edge) and
##   the brake below the selector; bottom centre: instrument cluster.
## Each control is its own multi-touch element (UiElement), so any combination can be held at once.
## Positions/sizes come from UiLayout (responsive, editable with the layout editor, saved).
## Vehicle-related actions are emitted as `action(name)` and handled by VehicleInput / driving_main.
class_name DrivingControls
extends Control

signal action(name: String)

const LEFT_PANEL := ["horn", "lights", "ind_left", "ind_right", "hazard"]
const KEEP_ASPECT := ["wheel", "dashboard", "engine", "steer_mode", "selector"]
const REFRESH := 0.1

var layout := UiLayout.new()
var elements := {} ## id -> UiElement
var wheel: UiSteeringWheel
var gas: UiPedal
var brake: UiPedal
var selector: UiGearSelector
var dashboard: UiDashboard
var editor: UiLayoutEditor
var editing := false
var steer_mode := "wheel" ## "wheel" or "buttons" (◀ ▶ only)
var left_panel_open := true

## state sources (set by driving_main)
var truck: TruckVehicle
var lights: TruckLights
var assists: DriverAssists
var camera: DrivingCamera
var vinput: VehicleInput

var trip_m := 0.0
var trip_s := 0.0
var _accum := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	var prefs := layout.load_for(_vp())
	steer_mode = prefs.get("steer_mode", "wheel")
	left_panel_open = prefs.get("left_panel_open", true)
	_safe_margins()
	resized.connect(apply_layout)
	apply_layout()


func _vp() -> Vector2:
	var s := size if size.x > 0.0 else get_viewport_rect().size
	return s


## On a phone, keep the controls out of the camera cut-out / rounded corners.
func _safe_margins() -> void:
	if not OS.has_feature("mobile"):
		return
	var screen := DisplayServer.screen_get_size()
	var safe := DisplayServer.get_display_safe_area()
	var vp := get_viewport_rect().size
	if screen.x <= 0 or vp.x <= 0.0:
		return
	var k := vp.x / float(screen.x)
	layout.safe_left = maxf(0.0, safe.position.x * k)
	layout.safe_right = maxf(0.0, (screen.x - safe.end.x) * k)


# ------------------------------------------------------------------ building

func _build() -> void:
	var TL := Vector2(0, 0)
	var TR := Vector2(1, 0)
	var BL := Vector2(0, 1)
	var BR := Vector2(1, 1)
	var BC := Vector2(0.5, 1)
	var L := Vector2(0, 0)
	# top left
	_button("pause", "Pause", "pause", TL, Vector2(32, 30), Vector2(58, 50))
	_button("camera", "Camera view", "video", TL, Vector2(102, 30), Vector2(58, 50))
	_button("photo", "Screenshot", "photo", TL, Vector2(172, 30), Vector2(58, 50))
	# left panel
	var tab := _button("side_tab", "Panel tab", "chevron_left", L, Vector2(0, 244), Vector2(31, 81), "")
	tab.pressed.connect(_toggle_left_panel)
	var horn := _button("horn", "Horn", "horn", TL, Vector2(46, 139), Vector2(56, 44), "")
	horn.pressed.connect(func() -> void: action.emit("horn_on"))
	horn.released.connect(func() -> void: action.emit("horn_off"))
	_button("lights", "Headlights", "headlight", TL, Vector2(46, 202), Vector2(56, 44))
	_button("ind_left", "Left turn signal", "arrow_left", TL, Vector2(46, 267), Vector2(53, 44))
	_button("ind_right", "Right turn signal", "arrow_right", TL, Vector2(108, 267), Vector2(53, 44))
	_button("hazard", "Hazard lights", "hazard", TL, Vector2(46, 326), Vector2(56, 44))
	# top right
	_button("truck", "Reset truck", "truck", TR, Vector2(-310, 30), Vector2(70, 50), "truck_reset")
	var wip := _button("wipers", "Wipers (pending)", "wiper", TR, Vector2(-227, 30), Vector2(57, 50))
	wip.pending = true
	_button("seatbelt", "Seatbelt", "seatbelt", TR, Vector2(-156, 30), Vector2(57, 50))
	_button("menu", "Menu", "menu", TR, Vector2(-85, 30), Vector2(57, 50))
	# right: gearbox and functions
	selector = UiGearSelector.new()
	# lower right, just above the brake and left of the accelerator: P R N D within thumb reach
	_add("selector", "Gear selector", selector, BR, Vector2(-240, -385), Vector2(68, 194))
	selector.cell_pressed.connect(func(c: String) -> void: action.emit("mode" if c == "mode" else "sel_" + c))
	_button("shift_up", "Shift up (+)", "plus", BR, Vector2(-302, -360), Vector2(50, 46), "up")
	_button("shift_down", "Shift down (−)", "minus", BR, Vector2(-302, -302), Vector2(50, 46), "down")
	_button("cruise", "Cruise control", "cruise", TR, Vector2(-158, 151), Vector2(58, 48))
	_button("hill", "Hill-hold", "hill", TR, Vector2(-88, 151), Vector2(58, 48))
	_button("park", "Parking brake", "park", TR, Vector2(-130, 222), Vector2(72, 48))
	var eng := _button("engine", "Engine start/stop", "", TR, Vector2(-131, 288), Vector2(74, 74))
	eng.shape = UiButton.Shape.CIRCLE
	eng.text = "ENGINE\nSTART\nSTOP"
	# steering
	wheel = UiSteeringWheel.new()
	_add("wheel", "Steering wheel", wheel, BL, Vector2(94, -248), Vector2(172, 172))
	_button("steer_left", "Steer left", "tri_left", BL, Vector2(60, -182), Vector2(30, 44), "")
	_button("steer_right", "Steer right", "tri_right", BL, Vector2(270, -182), Vector2(30, 44), "")
	var sm := _button("steer_mode", "Steering mode", "steer_mode", BL, Vector2(268, -245), Vector2(53, 50), "")
	sm.shape = UiButton.Shape.CIRCLE
	sm.pressed.connect(_toggle_steer_mode)
	# pedals
	brake = UiPedal.new()
	brake.min_value = 0.35
	brake.ridges = 5
	_add("brake", "Brake pedal", brake, BR, Vector2(-241, -168), Vector2(83, 83))
	gas = UiPedal.new()
	gas.min_value = 0.3
	gas.ridges = 7
	# upper position: right edge, above the brake's level, below the engine button
	_add("gas", "Accelerator pedal", gas, BR, Vector2(-130, -298), Vector2(85, 128))
	# instruments
	dashboard = UiDashboard.new()
	# 25 % narrower and 20 % lower than the first version (510 × 122), same bottom edge
	_add("dashboard", "Instrument cluster", dashboard, BC, Vector2(-191, -166), Vector2(383, 98))


func _add(id: String, nice: String, e: UiElement, anchor: Vector2, offset: Vector2, sz: Vector2) -> UiElement:
	e.id = id
	e.name = id
	e.display_name = nice
	layout.add(id, anchor, offset, sz)
	elements[id] = e
	add_child(e)
	return e


## act: action emitted on press ("" = none, default = the id).
func _button(id: String, nice: String, icon: String, anchor: Vector2, offset: Vector2, sz: Vector2, act := "-") -> UiButton:
	var b := UiButton.new()
	b.icon = icon
	_add(id, nice, b, anchor, offset, sz)
	var a := id if act == "-" else act
	if a != "":
		b.pressed.connect(func() -> void: action.emit(a))
	return b


# ------------------------------------------------------------------ layout

func element_ids() -> Array:
	return elements.keys()


func element_rect(id: String) -> Rect2:
	var e: UiElement = elements[id]
	return Rect2(e.position, e.size)


func element_name(id: String) -> String:
	return (elements[id] as UiElement).display_name


func keeps_aspect(id: String) -> bool:
	return id in KEEP_ASPECT


func apply_layout() -> void:
	var vp := _vp()
	if vp.x <= 0.0:
		return
	for id in elements:
		var e: UiElement = elements[id]
		var r := layout.rect_for(id, vp)
		e.position = r.position
		e.size = r.size
	_apply_visibility()


func _apply_visibility() -> void:
	for id in LEFT_PANEL:
		(elements[id] as UiElement).visible = left_panel_open or editing
	wheel.visible = steer_mode == "wheel" or editing
	(elements["side_tab"] as UiButton).set_icon("chevron_left" if left_panel_open else "chevron_right")
	(elements["steer_mode"] as UiButton).set_lit(steer_mode == "buttons")


func _toggle_left_panel() -> void:
	left_panel_open = not left_panel_open
	_apply_visibility()
	_save_prefs()


func _toggle_steer_mode() -> void:
	steer_mode = "buttons" if steer_mode == "wheel" else "wheel"
	wheel.cancel_input()
	_apply_visibility()
	_save_prefs()
	action.emit("steer_mode")


func prefs() -> Dictionary:
	return {"steer_mode": steer_mode, "left_panel_open": left_panel_open}


func _save_prefs() -> void:
	layout.save(_vp(), prefs())


## ◀ ▶ buttons held: -1..1, + = left.
func arrow_steer() -> float:
	var v := 0.0
	if (elements["steer_left"] as UiElement).is_held():
		v += 1.0
	if (elements["steer_right"] as UiElement).is_held():
		v -= 1.0
	return v


func cancel_all_input() -> void:
	for id in elements:
		(elements[id] as UiElement).cancel_input()


# ------------------------------------------------------------------ layout editor

func start_editing() -> void:
	if editing:
		return
	cancel_all_input()
	editing = true
	_apply_visibility()
	editor = UiLayoutEditor.new()
	editor.name = "LayoutEditor"
	add_child(editor)
	editor.open(self, layout)
	editor.finished.connect(_end_editing)


func _end_editing(saved: bool) -> void:
	if saved:
		layout.save(_vp(), prefs())
	editing = false
	editor.queue_free()
	editor = null
	_apply_visibility()
	action.emit("layout_saved" if saved else "layout_cancelled")


# ------------------------------------------------------------------ state display

func _process(delta: float) -> void:
	if truck == null:
		return
	var d := truck.drivetrain
	if not get_tree().paused:
		var v := absf(truck.speed_kmh()) / 3.6
		trip_m += v * delta
		trip_s += delta
	# dashboard (it redraws itself at 15 Hz)
	dashboard.rpm = d.rpm
	dashboard.rpm_red = truck.config.max_rpm
	dashboard.kmh = truck.speed_kmh()
	dashboard.gear_text = gear_text()
	dashboard.turn_left = lights.left_lamp()
	dashboard.turn_right = lights.right_lamp()
	_accum += delta
	if _accum < REFRESH:
		return
	_accum = 0.0
	var off := Color(0, 0, 0, 0)
	var running := d.is_running()
	dashboard.lamps = {
		"headlight": UiTheme.LAMP_GREEN if lights.headlights else off,
		"park": UiTheme.LAMP_RED if (truck.handbrake or d.selector == "P") else off,
		"seatbelt": UiTheme.LAMP_RED if (not vinput.seatbelt and running) else off,
		"cruise": UiTheme.LAMP_GREEN if assists.cruise_on else off,
		"ABS": UiTheme.LAMP_AMBER if truck.abs_active() else off,
		"ASR": UiTheme.LAMP_AMBER if truck.asr_active else off,
		"HOLD": UiTheme.LAMP_GREEN if assists.hill_hold_active else off,
		"ENG": UiTheme.LAMP_AMBER if not running else off,
		"LIM": UiTheme.LAMP_AMBER if d.limiter_active else off,
	}
	dashboard.info_text = I18n.t("%s view   %d FPS (cap %d)") % [I18n.t(camera.mode_name()), Engine.get_frames_per_second(), Engine.max_fps]
	var t := int(trip_s)
	dashboard.trip_text = I18n.t("TRIP %.1f km   %d:%02d:%02d") % [trip_m / 1000.0, t / 3600, (t / 60) % 60, t % 60]
	# buttons
	selector.set_state(d.selector, d.manual)
	(elements["lights"] as UiButton).set_lit(lights.headlights)
	(elements["ind_left"] as UiButton).set_lit(lights.left)
	(elements["ind_right"] as UiButton).set_lit(lights.right)
	(elements["hazard"] as UiButton).set_lit(lights.hazard)
	(elements["seatbelt"] as UiButton).set_lit(vinput.seatbelt)
	(elements["cruise"] as UiButton).set_lit(assists.cruise_on)
	(elements["hill"] as UiButton).set_lit(assists.hill_hold_enabled)
	(elements["park"] as UiButton).set_lit(truck.handbrake)
	var eng := elements["engine"] as UiButton
	match d.engine_state:
		TruckDrivetrain.EngineState.RUNNING:
			eng.set_led(UiTheme.LAMP_GREEN)
		TruckDrivetrain.EngineState.CRANKING:
			eng.set_led(UiTheme.LAMP_AMBER)
		_:
			eng.set_led(Color(0.25, 0.26, 0.27))


func gear_text() -> String:
	var d := truck.drivetrain
	if d.selector == "D" and (d.gear > 0 or d.shifting):
		var g := d._shift_target if d.shifting else d.gear
		return ("M" if d.manual else "A") + str(g)
	return d.selector if d.selector != "D" else "N"
