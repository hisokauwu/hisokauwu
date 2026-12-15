## Turns the on-screen controls and the keyboard into vehicle inputs and actions.
## Keyboard (desktop testing): W/↑ accelerate, S/↓ brake, A/D or ←/→ steer, Space parking brake,
## E engine, P/R/N/D selector (also F for D), X/PgUp shift up, Z/PgDn shift down, T auto/manual,
## H horn, C camera, L headlights, [ / ] turn signals, K hazard, B seatbelt, O cruise control,
## J hill-hold, F12 screenshot, Esc pause menu.
class_name VehicleInput
extends Node

signal horn(on: bool)
signal message(text: String)
signal ui_action(name: String) ## pause, menu, photo, truck_reset, layout_* – handled by driving_main

const KEYS := {
	"drive_throttle": [KEY_W, KEY_UP],
	"drive_brake": [KEY_S, KEY_DOWN],
	"drive_left": [KEY_A, KEY_LEFT],
	"drive_right": [KEY_D, KEY_RIGHT],
	"drive_park": [KEY_SPACE],
	"drive_engine": [KEY_E],
	"drive_sel_p": [KEY_P],
	"drive_sel_r": [KEY_R],
	"drive_sel_n": [KEY_N],
	"drive_sel_d": [KEY_F],
	"drive_up": [KEY_X, KEY_PAGEUP],
	"drive_down": [KEY_Z, KEY_PAGEDOWN],
	"drive_mode": [KEY_T],
	"drive_horn": [KEY_H],
	"drive_camera": [KEY_C],
	"drive_lights": [KEY_L],
	"drive_ind_left": [KEY_BRACKETLEFT],
	"drive_ind_right": [KEY_BRACKETRIGHT],
	"drive_hazard": [KEY_K],
	"drive_seatbelt": [KEY_B],
	"drive_cruise": [KEY_O],
	"drive_hill": [KEY_J],
	"drive_photo": [KEY_F12],
	"drive_pause": [KEY_ESCAPE],
}
const KEY_ACTIONS := {
	"drive_park": "park", "drive_engine": "engine", "drive_sel_p": "sel_P", "drive_sel_r": "sel_R",
	"drive_sel_n": "sel_N", "drive_sel_d": "sel_D", "drive_up": "up", "drive_down": "down",
	"drive_mode": "mode", "drive_camera": "camera", "drive_lights": "lights",
	"drive_ind_left": "ind_left", "drive_ind_right": "ind_right", "drive_hazard": "hazard",
	"drive_seatbelt": "seatbelt", "drive_cruise": "cruise", "drive_hill": "hill",
	"drive_photo": "photo", "drive_pause": "pause",
}
const UI_ACTIONS := ["pause", "menu", "photo", "truck_reset", "layout_saved", "layout_cancelled"]

var truck: TruckVehicle
var camera: DrivingCamera
var controls: DrivingControls
var lights: TruckLights
var assists: DriverAssists
var seatbelt := false

var _kb_steer := 0.0
var _kb_hold := 0.0 ## s the keys / ◀ ▶ have been held in one direction (progressive ramp)
var sensitivity := 1.0 ## steering sensitivity in use (eases towards the setting, see steer_sensitivity_at)

## Keyboard / ◀ ▶ ramp: input per second at 100 %, starting at KB_START of it and reaching the full
## rate after KB_BUILD s of holding, so a tap is a small correction and a long press turns fully.
const KB_RATE := 2.0
const KB_RETURN := 3.0
const KB_START := 0.4
const KB_BUILD := 0.5
## Above 100 % the extra sensitivity fades out between these speeds (km/h), so the truck stays
## calm on the highway; below 100 % always applies.
const SENS_FADE_FROM := 60.0
const SENS_FADE_TO := 100.0
const SENS_HIGHWAY_KEEP := 0.3 ## share of the extra sensitivity kept at highway speed
const SENS_EASE := 1.0 ## sensitivity units per second (applied smoothly)


func setup(p_truck: TruckVehicle, p_camera: DrivingCamera, p_controls: DrivingControls, p_lights: TruckLights, p_assists: DriverAssists) -> void:
	process_physics_priority = -10 # before the truck reads its inputs
	truck = p_truck
	camera = p_camera
	controls = p_controls
	lights = p_lights
	assists = p_assists
	controls.action.connect(do_action)
	_register_keys()


## Input actions are added at run time (kept out of project.godot; only the driving scene uses them).
func _register_keys() -> void:
	for a in KEYS:
		if InputMap.has_action(a):
			continue
		InputMap.add_action(a)
		for k in KEYS[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or event.is_echo():
		return
	for a in KEY_ACTIONS:
		if event.is_action_pressed(a):
			do_action(KEY_ACTIONS[a])
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("drive_horn"):
		do_action("horn_on")
	elif event.is_action_released("drive_horn"):
		do_action("horn_off")


func do_action(a: String) -> void:
	if a in UI_ACTIONS:
		ui_action.emit(a)
		return
	var d := truck.drivetrain
	var speed := truck.linear_velocity.dot(truck.global_transform.basis.z)
	match a:
		"engine":
			if d.engine_state == TruckDrivetrain.EngineState.OFF:
				d.start_engine()
			else:
				d.stop_engine()
		"park":
			truck.handbrake = not truck.handbrake
		"sel_P", "sel_R", "sel_N", "sel_D":
			var s := a.substr(4)
			if not d.set_selector(s, speed):
				message.emit(I18n.t("Stop the truck before selecting %s") % s)
			elif d.direction_change < 0:
				message.emit("Reverse selected – slowing to a stop, then reversing")
			elif d.direction_change > 0:
				message.emit("Drive selected – slowing to a stop, then driving forward")
		"up":
			if not d.shift_up():
				message.emit("Select D to shift")
		"down":
			if not d.shift_down(truck._driven_omega()):
				message.emit("Downshift refused (engine speed)" if d.selector == "D" else "Select D to shift")
		"mode":
			d.manual = not d.manual
			message.emit("Manual gear shifting (+ / −)" if d.manual else "Automatic gearbox")
		"camera":
			camera.cycle_mode()
			message.emit(I18n.t("%s view") % I18n.t(camera.mode_name()))
		"fps":
			# frame-rate cap: 30 (default, steady and cool on the phone), 45 or 60; the graphics
			# settings' FPS limit (saved)
			GraphicsSettings.cycle("fps")
			Engine.max_fps = GraphicsSettings.target_fps()
			message.emit(I18n.t("Frame-rate cap: %d FPS") % Engine.max_fps)
		"horn_on":
			horn.emit(true)
		"horn_off":
			horn.emit(false)
		"lights":
			# (Phase F correction) on the open map the button cycles off → low beam → high beam → off
			# (HeadlightBeams registers itself on the lights); elsewhere it switches on and off
			var beams: Object = lights.get_meta("beams") if lights.has_meta("beams") else null
			if beams != null and lights.headlights and not beams.get("high"):
				beams.call("set_high", true)
				message.emit("High beams")
			else:
				if beams != null:
					beams.call("set_high", false)
				lights.set_headlights(not lights.headlights)
				if beams != null:
					message.emit("Low beams" if lights.headlights else "Headlights off")
		"ind_left":
			lights.toggle_left()
		"ind_right":
			lights.toggle_right()
		"hazard":
			lights.toggle_hazard()
		"seatbelt":
			seatbelt = not seatbelt
			message.emit("Seatbelt fastened" if seatbelt else "Seatbelt unfastened")
		"wipers":
			message.emit("Wipers: pending – the model has no separate wiper parts to animate")
		"cruise":
			assists.toggle_cruise(truck)
		"hill":
			assists.toggle_hill_hold()
		"steer_mode":
			message.emit("Steering: wheel" if controls.steer_mode == "wheel" else "Steering: ◀ ▶ buttons")
	_flush_assist_message()


## Sensitivity used at `kmh`: the setting, except that above 100 % the extra fades to
## SENS_HIGHWAY_KEEP of itself between SENS_FADE_FROM and SENS_FADE_TO km/h.
static func steer_sensitivity_at(setting: float, kmh: float) -> float:
	if setting <= 1.0:
		return setting
	var f := clampf((kmh - SENS_FADE_FROM) / (SENS_FADE_TO - SENS_FADE_FROM), 0.0, 1.0)
	return 1.0 + (setting - 1.0) * lerpf(1.0, SENS_HIGHWAY_KEEP, f)


func _flush_assist_message() -> void:
	if assists.message != "":
		message.emit(assists.message)
		assists.message = ""


func _physics_process(delta: float) -> void:
	if truck == null:
		return
	# steering sensitivity (settings), eased in and held back at highway speed
	var target_sens := steer_sensitivity_at(controls.steer_sensitivity, absf(truck.speed_kmh()))
	sensitivity = move_toward(sensitivity, target_sens, SENS_EASE * delta)
	var wheel := controls.wheel
	wheel.set_sensitivity(sensitivity)
	# keyboard and ◀ ▶ buttons ramp progressively like a real wheel; the touch wheel is absolute
	var kb := Input.get_action_strength("drive_left") - Input.get_action_strength("drive_right")
	kb = clampf(kb + controls.arrow_steer(), -1.0, 1.0)
	if absf(kb) > 0.01:
		if signf(kb) != signf(_kb_steer) and absf(_kb_steer) > 0.05:
			_kb_hold = 0.0 # reversing direction: start the ramp again
		_kb_hold += delta
		var build := clampf(KB_START + (1.0 - KB_START) * _kb_hold / KB_BUILD, KB_START, 1.0)
		_kb_steer = move_toward(_kb_steer, kb, KB_RATE * sensitivity * build * delta)
	else:
		_kb_hold = 0.0
		_kb_steer = move_toward(_kb_steer, 0.0, KB_RETURN * delta)
	var steer := 0.0
	if wheel.visible and wheel.is_held():
		steer = wheel.value
	elif absf(_kb_steer) > 0.001:
		steer = _kb_steer
		wheel.show_value(_kb_steer)
	else:
		wheel.show_value(0.0)
		steer = wheel.value if wheel.visible else 0.0 # wheel springing back
	truck.steer_input = steer
	var thr := maxf(controls.gas.value, Input.get_action_strength("drive_throttle"))
	var brk := maxf(controls.brake.value, Input.get_action_strength("drive_brake"))
	var tb := assists.apply(truck, delta, thr, brk)
	truck.throttle_input = tb.x
	truck.brake_input = tb.y
	# drive-away assist: pressing the accelerator in D or R releases the parking brake
	var d := truck.drivetrain
	if truck.handbrake and thr > 0.15 and d.is_running() and (d.selector == "D" or d.selector == "R") and d.gear != 0 and not d.shifting:
		truck.handbrake = false
		message.emit("Parking brake released")
	if thr > 0.1 and not d.is_running() and d.engine_state == TruckDrivetrain.EngineState.OFF:
		message.emit("Engine is off – press ENGINE START/STOP")
	_flush_assist_message()
