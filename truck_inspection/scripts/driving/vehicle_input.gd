## Turns the on-screen controls and the keyboard into vehicle inputs and actions.
## Keyboard (desktop testing): W/↑ accelerate, S/↓ brake, A/D or ←/→ steer, Space parking brake,
## E engine, P/R/N/D selector (also F for D), X/PgUp shift up, Z/PgDn shift down, T auto/manual,
## H horn, C camera, Esc back to inspection.
class_name VehicleInput
extends Node

signal horn(on: bool)
signal message(text: String)
signal exit_requested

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
	"drive_exit": [KEY_ESCAPE],
}

var truck: TruckVehicle
var camera: DrivingCamera
var touch: TouchControls

var _kb_steer := 0.0


func setup(p_truck: TruckVehicle, p_camera: DrivingCamera, p_touch: TouchControls) -> void:
	process_physics_priority = -10 # before the truck reads its inputs
	truck = p_truck
	camera = p_camera
	touch = p_touch
	touch.action.connect(do_action)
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
	var map := {
		"drive_park": "park", "drive_engine": "engine", "drive_sel_p": "sel_P", "drive_sel_r": "sel_R",
		"drive_sel_n": "sel_N", "drive_sel_d": "sel_D", "drive_up": "up", "drive_down": "down",
		"drive_mode": "mode", "drive_camera": "camera", "drive_exit": "exit",
	}
	for a in map:
		if event.is_action_pressed(a):
			do_action(map[a])
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("drive_horn"):
		do_action("horn_on")
	elif event.is_action_released("drive_horn"):
		do_action("horn_off")


func do_action(a: String) -> void:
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
				message.emit("Stop the truck before selecting %s" % s)
		"up":
			if not d.shift_up():
				message.emit("Select D to shift")
		"down":
			if not d.shift_down(truck._driven_omega()):
				message.emit("Downshift refused (engine speed)" if d.selector == "D" else "Select D to shift")
		"mode":
			d.manual = not d.manual
		"camera":
			camera.cycle_mode()
		"fps":
			# frame-rate cap: 30 (default, steady and cool on the phone) or 60
			Engine.max_fps = 60 if Engine.max_fps == 30 else 30
			touch.set_fps_label(Engine.max_fps)
			message.emit("Frame-rate cap: %d FPS" % Engine.max_fps)
		"horn_on":
			horn.emit(true)
		"horn_off":
			horn.emit(false)
		"exit":
			exit_requested.emit()


func _physics_process(delta: float) -> void:
	if truck == null:
		return
	# keyboard steering ramps like a real wheel; touch wheel is absolute
	var kb := Input.get_action_strength("drive_left") - Input.get_action_strength("drive_right")
	if absf(kb) > 0.01:
		_kb_steer = move_toward(_kb_steer, kb, 2.0 * delta)
	else:
		_kb_steer = move_toward(_kb_steer, 0.0, 3.0 * delta)
	var steer := touch.wheel.value if touch.wheel.is_held() or absf(touch.wheel.value) > 0.001 else 0.0
	if absf(_kb_steer) > absf(steer):
		steer = _kb_steer
	truck.steer_input = steer
	var thr := maxf(touch.throttle.value, Input.get_action_strength("drive_throttle"))
	var brk := maxf(touch.brake.value, Input.get_action_strength("drive_brake"))
	truck.throttle_input = thr
	truck.brake_input = brk
	# drive-away assist: pressing the accelerator in D or R releases the parking brake
	var d := truck.drivetrain
	if truck.handbrake and thr > 0.15 and d.is_running() and (d.selector == "D" or d.selector == "R") and d.gear != 0 and not d.shifting:
		truck.handbrake = false
		message.emit("Parking brake released")
	if thr > 0.1 and not d.is_running() and d.engine_state == TruckDrivetrain.EngineState.OFF:
		message.emit("Engine is off – press ENGINE")
	touch.show_state(d.selector, truck.handbrake, d.manual, d.engine_state != TruckDrivetrain.EngineState.OFF)
