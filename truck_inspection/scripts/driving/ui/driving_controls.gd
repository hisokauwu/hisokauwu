## On-screen driving interface (Android first, mouse works too): neutral black / grey / silver /
## white controls around a clear centre.
##   top left: pause, screenshot; left panel (collapsible): horn, headlights, turn signals,
##   hazard; bottom left: steering (mode A: the wheel, or mode B: the ◀ ▶ buttons – only the chosen
##   one is shown), steering-mode switch;
##   top right: reset truck, wipers (pending), seatbelt, menu; right: camera view (11 Dec 2026:
##   moved from the top left, the camera changes from the right side only), cruise control, hill-hold,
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
const SENS_MIN := 0.5
const SENS_MAX := 1.5
const SENS_STEP := 0.05
const STEER_SCALE := 1.2 ## steering wheel and ◀ ▶ buttons: 20 % larger than the first layout
const PEDAL_SCALE := 1.2 ## accelerator and brake: 20 % larger than the first layout

var layout := UiLayout.new()
var elements := {} ## id -> UiElement
var wheel: UiSteeringWheel
var gas: UiPedal
var brake: UiPedal
var selector: UiGearSelector
var dashboard: UiDashboard
var editor: UiLayoutEditor
var editing := false
var steer_mode := "wheel" ## "wheel" (mode A) or "buttons" (mode B: ◀ ▶ only)
var steer_sensitivity := 1.0 ## 0.5..1.5 (settings): steering responsiveness, not the steering angle
var left_panel_open := true
var _shield: Control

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
	if steer_mode != "buttons":
		steer_mode = "wheel"
	left_panel_open = prefs.get("left_panel_open", true)
	steer_sensitivity = clampf(snappedf(float(prefs.get("steer_sensitivity", 1.0)), SENS_STEP), SENS_MIN, SENS_MAX)
	for t in ["--drivetest", "--viewtest", "--worldtest"]:
		if t in OS.get_cmdline_user_args():
			steer_sensitivity = 1.0 # the tests start from the default; they set other values themselves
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
	# (11 Dec 2026) the left half of the screen keeps its touches: a finger slipping off the wheel
	# or the left panel no longer swings the camera (only the right half drags the view round)
	var shield := LeftTouchShield.new()
	shield.name = "LeftTouchShield"
	add_child(shield)
	_shield = shield
	_button("pause", "Pause", "pause", TL, Vector2(32, 30), Vector2(58, 50))
	_button("photo", "Screenshot", "photo", TL, Vector2(102, 30), Vector2(58, 50))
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
	_button("camera", "Camera view", "video", TR, Vector2(-228, 151), Vector2(58, 48))
	_button("cruise", "Cruise control", "cruise", TR, Vector2(-158, 151), Vector2(58, 48))
	_button("hill", "Hill-hold", "hill", TR, Vector2(-88, 151), Vector2(58, 48))
	_button("park", "Parking brake", "park", TR, Vector2(-130, 222), Vector2(72, 48))
	var eng := _button("engine", "Engine start/stop", "", TR, Vector2(-131, 288), Vector2(74, 74))
	eng.shape = UiButton.Shape.CIRCLE
	eng.text = "ENGINE\nSTART\nSTOP"
	# steering: 20 % larger than the first layout (172 wheel, 30 × 44 buttons), same centres; the
	# ◀ ▶ buttons sit just outside the wheel so the two modes never overlap (either can be shown)
	wheel = UiSteeringWheel.new()
	_add_scaled("wheel", "Steering wheel", wheel, BL, Vector2(180, -162), Vector2(172, 172) * STEER_SCALE)
	var arrow := Vector2(30, 44) * STEER_SCALE
	var wr := 86.0 * STEER_SCALE
	_button_c("steer_left", "Steer left", "tri_left", BL, Vector2(180 - wr - 4 - arrow.x * 0.5, -160), arrow)
	_button_c("steer_right", "Steer right", "tri_right", BL, Vector2(180 + wr + 4 + arrow.x * 0.5, -160), arrow)
	# mode switch: above the wheel's right shoulder, clear of the larger wheel and the screen centre
	var sm := _button("steer_mode", "Steering mode", "steer_mode", BL, Vector2(228, -322), Vector2(53, 50), "")
	sm.shape = UiButton.Shape.CIRCLE
	sm.pressed.connect(_toggle_steer_mode)
	# pedals: progressive (0 at the bottom, full at the top), 20 % larger than the first layout
	# (brake 83 × 83, accelerator 85 × 128) around the same centres
	brake = UiPedal.new()
	brake.ridges = 5
	brake.fill_color = Color(0.95, 0.3, 0.25)
	_add_scaled("brake", "Brake pedal", brake, BR, Vector2(-199.5, -126.5), Vector2(83, 83) * PEDAL_SCALE)
	gas = UiPedal.new()
	gas.ridges = 7
	gas.fill_color = Color(0.35, 0.85, 0.45)
	# upper position: right edge, above the brake's level, below the engine button
	_add_scaled("gas", "Accelerator pedal", gas, BR, Vector2(-87.5, -234), Vector2(85, 128) * PEDAL_SCALE)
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


## As _add, placed by its centre (offset of the centre from the anchor).
func _add_scaled(id: String, nice: String, e: UiElement, anchor: Vector2, centre: Vector2, sz: Vector2) -> UiElement:
	return _add(id, nice, e, anchor, centre - sz * 0.5, sz)


## A button placed by its centre, no action of its own (held state is read instead).
func _button_c(id: String, nice: String, icon: String, anchor: Vector2, centre: Vector2, sz: Vector2) -> UiButton:
	return _button(id, nice, icon, anchor, centre - sz * 0.5, sz, "")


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
	# the camera button stays on the right half (a layout saved with it on the left is put back)
	if layout.rect_for("camera", vp).get_center().x < vp.x * 0.5:
		layout.reset("camera")
	for id in elements:
		var e: UiElement = elements[id]
		var r := layout.rect_for(id, vp)
		e.position = r.position
		e.size = r.size
	_shield.position = Vector2.ZERO
	_shield.size = Vector2(vp.x * 0.5, vp.y)
	_apply_visibility()


func _apply_visibility() -> void:
	_shield.visible = not editing
	for id in LEFT_PANEL:
		(elements[id] as UiElement).visible = left_panel_open or editing
	wheel.visible = steer_mode == "wheel" or editing
	for id in ["steer_left", "steer_right"]:
		(elements[id] as UiElement).visible = steer_mode == "buttons" or editing
	(elements["side_tab"] as UiButton).set_icon("chevron_left" if left_panel_open else "chevron_right")
	(elements["steer_mode"] as UiButton).set_lit(steer_mode == "buttons")


func _toggle_left_panel() -> void:
	left_panel_open = not left_panel_open
	_apply_visibility()
	_save_prefs()


func _toggle_steer_mode() -> void:
	set_steer_mode("buttons" if steer_mode == "wheel" else "wheel")
	action.emit("steer_mode")


## Mode A "wheel" or mode B "buttons" (◀ ▶). Only the chosen one is shown; saved.
func set_steer_mode(mode: String) -> void:
	steer_mode = "buttons" if mode == "buttons" else "wheel"
	wheel.cancel_input()
	(elements["steer_left"] as UiElement).cancel_input()
	(elements["steer_right"] as UiElement).cancel_input()
	_apply_visibility()
	_save_prefs()


## Steering sensitivity 0.5..1.5 (50–150 %), saved. VehicleInput applies it smoothly.
func set_steer_sensitivity(v: float) -> void:
	steer_sensitivity = clampf(snappedf(v, SENS_STEP), SENS_MIN, SENS_MAX)
	_save_prefs()


func prefs() -> Dictionary:
	return {"steer_mode": steer_mode, "left_panel_open": left_panel_open, "steer_sensitivity": steer_sensitivity}


func _save_prefs() -> void:
	layout.save(_vp(), prefs())


## ◀ ▶ buttons held: -1..1, + = left (mode B only; hidden buttons cannot be held).
func arrow_steer() -> float:
	var v := 0.0
	if steer_mode != "buttons":
		return v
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
	editing = false
	apply_layout()
	if saved:
		layout.save(_vp(), prefs())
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


## The left half of the screen, behind the controls: it takes the touches that fall on no control
## there, so they never reach the camera (DrivingCamera drags the view with unhandled touches).
class LeftTouchShield:
	extends Control

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouseButton or event is InputEventMouseMotion:
			accept_event()
