## Rendering / input checks for the driving scene (needs a display; run with xvfb on a server):
##   godot --path . --fixed-fps 30 res://scenes/driving.tscn -- --viewtest --shots=<absolute dir>
## Prints "VIEWTEST: OK|FAIL ..." lines, saves screenshots, quits with 0 (pass) or 1 (fail).
class_name DriveViewTest
extends Node

var main: Node3D
var truck: TruckVehicle
var cam: DrivingCamera
var shots := ""
var fails := 0
var checks := 0


func run(p_main: Node3D) -> void:
	main = p_main
	truck = main.truck
	cam = main.camera
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.substr(8)
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	await _frames(10)
	main.input.set_physics_process(false) # M4 part drives the truck's inputs directly
	await test_cameras()
	main.input.set_physics_process(true)
	await test_controls()
	await test_audio_realtime()
	await test_exit()
	print("VIEWTEST: renderer=%s adapter=%s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name()])
	print("VIEWTEST: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	get_tree().quit(0 if fails == 0 else 1)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _seconds(s: float) -> void:
	await _frames(int(ceil(s * Engine.max_fps if Engine.max_fps > 0 else s * 30.0)))


func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		fails += 1
	print("VIEWTEST: %s %s  [%s]" % ["OK  " if ok else "FAIL", label, detail])


func shot(shot_name: String) -> void:
	await _frames(3)
	var info := "draw_calls=%d primitives=%d" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]
	print("VIEWTEST: shot %-24s %s" % [shot_name, info])
	if shots != "":
		get_viewport().get_texture().get_image().save_jpg(shots.path_join(shot_name + ".jpg"), 0.85)


func _touch(index: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	Input.parse_input_event(e)


func _drag(index: int, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	e.relative = rel
	Input.parse_input_event(e)


# ------------------------------------------------------------------ M4: cameras

func test_cameras() -> void:
	var d := truck.drivetrain
	truck.place(Transform3D(Basis(), Vector3(0.0, 0.0, -30.0)))
	d.start_engine(true)
	d.set_selector("D", 0.0)
	truck.handbrake = false
	truck.throttle_input = 0.6
	await _seconds(4.0)
	cam.set_mode(DrivingCamera.Mode.CHASE)
	await _frames(2)
	await shot("m4_chase_driving")
	# chase camera stays behind the truck after a 90° turn
	truck.throttle_input = 0.3
	truck.steer_input = 1.0
	var yaw0 := _truck_yaw()
	while absf(wrapf(_truck_yaw() - yaw0, -PI, PI)) < PI / 2.0:
		await get_tree().process_frame
	truck.steer_input = 0.0
	await _seconds(2.0)
	var to_truck := (truck.global_position - cam.global_position)
	to_truck.y = 0.0
	var fwd := truck.global_transform.basis.z
	fwd.y = 0.0
	check("chase camera follows behind after a 90° turn", to_truck.normalized().dot(fwd.normalized()) > 0.85,
		"dot %.2f, distance %.1f m" % [to_truck.normalized().dot(fwd.normalized()), to_truck.length()])
	await shot("m4_chase_after_turn")
	# touch drag in an empty part of the screen looks around, then eases back
	var p := Vector2(640, 300)
	_touch(0, p, true)
	for i in 10:
		_drag(0, p + Vector2(20.0 * (i + 1), 0.0), Vector2(20.0, 0.0))
		await get_tree().process_frame
	var yaw_after := cam.look_yaw
	_touch(0, p + Vector2(200.0, 0.0), false)
	await _frames(2)
	check("touch drag looks around (chase)", absf(yaw_after) > 0.5, "look_yaw %.2f rad" % yaw_after)
	await _seconds(4.0)
	check("view eases back after release", absf(cam.look_yaw) < 0.1, "look_yaw %.3f rad" % cam.look_yaw)
	# cabin
	truck.throttle_input = 0.0
	truck.brake_input = 0.6
	await _seconds(3.0)
	truck.brake_input = 0.0
	truck.handbrake = true
	cam.set_mode(DrivingCamera.Mode.CABIN)
	await _frames(4)
	var local_eye := truck.global_transform.affine_inverse() * cam.global_position
	check("cabin camera is inside the cab at the driver's seat", local_eye.distance_to(DrivingCamera.CABIN_EYE) < 0.08,
		"eye (%.2f, %.2f, %.2f)" % [local_eye.x, local_eye.y, local_eye.z])
	var look := truck.global_transform.basis.inverse() * (-cam.global_transform.basis.z)
	check("cabin camera looks forward and slightly down", look.z > 0.9 and look.y < 0.0 and look.y > -0.4,
		"local view dir (%.2f, %.2f, %.2f)" % [look.x, look.y, look.z])
	await shot("m4_cabin")
	cam.look_yaw = 1.2
	cam._idle = 0.0
	await _frames(2)
	await shot("m4_cabin_look_left")
	cam.look_yaw = 0.0
	truck.steer_input = 1.0
	await _seconds(1.5)
	await shot("m4_cabin_steering")
	cam.set_mode(DrivingCamera.Mode.WHEEL)
	await _frames(3)
	await shot("m4_wheel_steered")
	truck.steer_input = 0.0
	cam.set_mode(DrivingCamera.Mode.CHASE)
	cam.cycle_mode()
	check("camera button cycles Chase -> Cabin -> Wheel -> Chase", cam.mode == DrivingCamera.Mode.CABIN, cam.mode_name())
	cam.cycle_mode()
	cam.cycle_mode()
	check("cycle wraps around", cam.mode == DrivingCamera.Mode.CHASE, cam.mode_name())


func _truck_yaw() -> float:
	var z := truck.global_transform.basis.z
	return atan2(z.x, z.z)


# ------------------------------------------------------------------ M5: touch controls, keyboard, HUD

func _center(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _tap(index: int, pos: Vector2) -> void:
	_touch(index, pos, true)
	await _frames(2)
	_touch(index, pos, false)
	await _frames(2)


func _key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)


func test_controls() -> void:
	var touch: TouchControls = main.touch
	var d := truck.drivetrain
	truck.place(Transform3D(Basis(), Vector3(0.0, 0.0, -30.0)))
	d.stop_engine()
	d.manual = false
	d.selector = "N"
	d.gear = 0
	d.shifting = false
	d.rpm = 0.0
	truck.handbrake = true
	cam.set_mode(DrivingCamera.Mode.CHASE)
	await _frames(5)
	await shot("m5_controls_parked")
	var screen := get_viewport().get_visible_rect()
	var off := PackedStringArray()
	for c in touch.get_children():
		if not screen.encloses((c as Control).get_global_rect()):
			off.append(c.name)
	if not screen.encloses(main.hud.get_global_rect()):
		off.append("Hud")
	check("all controls and the HUD are fully on screen", off.is_empty(), "off screen: %s" % ", ".join(off) if off.size() else "%d controls" % touch.get_child_count())
	var overlaps := PackedStringArray()
	var kids := touch.get_children()
	for i in kids.size():
		for j in range(i + 1, kids.size()):
			if (kids[i] as Control).get_global_rect().intersects((kids[j] as Control).get_global_rect()):
				overlaps.append("%s/%s" % [kids[i].name, kids[j].name])
	check("controls do not overlap", overlaps.is_empty(), ", ".join(overlaps) if overlaps.size() else "ok")
	# buttons by touch
	await _tap(0, _center(touch.buttons["engine"]))
	await _seconds(2.0)
	check("ENGINE button starts the engine", d.is_running(), "state %d, rpm %.0f" % [d.engine_state, d.rpm])
	await _tap(0, _center(touch.buttons["sel_D"]))
	await _seconds(1.0)
	check("D button selects drive", d.selector == "D" and d.gear >= 1, "selector %s, gear %d" % [d.selector, d.gear])
	# multi-touch: steer (finger 0) + accelerate (finger 1) + shift up (finger 2), all at once
	var wc := _center(touch.wheel)
	var rad := touch.wheel.size.x * 0.36
	_touch(0, wc + Vector2(0.0, -rad), true)
	var prev := wc + Vector2(0.0, -rad)
	for i in range(1, 11):
		var a := -PI / 2.0 + (PI / 2.0) * i / 10.0 # top -> right: clockwise on screen
		var pos := wc + Vector2(cos(a), sin(a)) * rad
		_drag(0, pos, pos - prev)
		prev = pos
		await get_tree().process_frame
	var thr_rect := touch.throttle.get_global_rect()
	_touch(1, Vector2(thr_rect.get_center().x, thr_rect.position.y + thr_rect.size.y * 0.1), true)
	await _seconds(1.0)
	check("on-screen wheel turned clockwise steers right", truck.steer_input < -0.15 and truck.steer_input > -0.3,
		"steer_input %.2f (wheel %.0f°)" % [truck.steer_input, touch.wheel.rotation_deg])
	check("second finger on GAS accelerates while steering", truck.throttle_input > 0.9, "throttle %.2f" % truck.throttle_input)
	check("GAS in D releases the parking brake (drive-away assist)", not truck.handbrake, "handbrake %s" % truck.handbrake)
	await _seconds(2.0)
	var g0 := d.gear if not d.shifting else d._shift_target
	await _tap(2, _center(touch.buttons["up"]))
	await _seconds(0.2)
	check("third finger on + shifts up while steering and accelerating", d.manual and (d._shift_target == g0 + 1 or d.gear == g0 + 1),
		"gear %d -> target %d, manual %s, steer %.2f, throttle %.2f" % [g0, d._shift_target, d.manual, truck.steer_input, truck.throttle_input])
	await shot("m5_multitouch_driving")
	check("truck is moving and turning right", truck.speed_kmh() > 5.0 and truck.angular_velocity.y < -0.01,
		"%.1f km/h, yaw rate %.3f" % [truck.speed_kmh(), truck.angular_velocity.y])
	_touch(0, prev, false)
	_touch(1, Vector2(thr_rect.get_center().x, thr_rect.position.y + thr_rect.size.y * 0.1), false)
	await _seconds(1.0)
	check("released wheel returns to centre, GAS released", absf(truck.steer_input) < 0.01 and truck.throttle_input == 0.0,
		"steer %.3f, throttle %.2f" % [truck.steer_input, truck.throttle_input])
	await _tap(0, _center(touch.buttons["mode"]))
	check("AUTO/MAN button toggles back to automatic", not d.manual, "manual %s" % d.manual)
	# brake pedal
	var br := touch.brake.get_global_rect()
	_touch(3, br.get_center(), true)
	await _seconds(0.5)
	var b_val := truck.brake_input
	await _seconds(3.0)
	_touch(3, br.get_center(), false)
	check("BRAKE pedal brakes", b_val > 0.5 and truck.speed_kmh() < 3.0, "brake %.2f, %.1f km/h" % [b_val, truck.speed_kmh()])
	# a touch on empty screen moves the camera but not the truck controls
	var p := Vector2(640, 330)
	_touch(4, p, true)
	for i in 5:
		_drag(4, p + Vector2(30.0 * (i + 1), 0.0), Vector2(30.0, 0.0))
		await get_tree().process_frame
	var looked := absf(cam.look_yaw) > 0.3
	_touch(4, p + Vector2(150.0, 0.0), false)
	check("empty-screen drag turns the camera only", looked and truck.steer_input == 0.0 and truck.throttle_input == 0.0,
		"look_yaw %.2f, steer %.2f" % [cam.look_yaw, truck.steer_input])
	# camera button
	var m0 := cam.mode
	await _tap(0, _center(touch.buttons["camera"]))
	check("CAMERA button changes the view", cam.mode != m0, cam.mode_name())
	await shot("m5_controls_cabin")
	cam.set_mode(DrivingCamera.Mode.CHASE)
	# PARK toggle and keyboard
	await _tap(0, _center(touch.buttons["park"]))
	check("PARK button applies the parking brake", truck.handbrake, "handbrake %s" % truck.handbrake)
	_key(KEY_W, true)
	await _seconds(1.0)
	var kb_thr := truck.throttle_input
	_key(KEY_W, false)
	_key(KEY_A, true)
	await _seconds(1.0)
	var kb_steer := truck.steer_input
	_key(KEY_A, false)
	check("keyboard W accelerates, A steers left", kb_thr > 0.99 and kb_steer > 0.9, "throttle %.2f, steer %.2f" % [kb_thr, kb_steer])
	await _seconds(1.0)
	await shot("m5_hud_after_keyboard")
	var cap0 := Engine.max_fps
	await _tap(0, _center(touch.buttons["fps"]))
	var cap1 := Engine.max_fps
	await _tap(0, _center(touch.buttons["fps"]))
	check("FPS button switches the cap 30 <-> 60", cap1 == (60 if cap0 == 30 else 30) and Engine.max_fps == (60 if cap1 == 30 else 30),
		"%d -> %d -> %d" % [cap0, cap1, Engine.max_fps])
	Engine.max_fps = cap0
	check("Android back is handled by the driving scene (does not quit the app)", not get_tree().quit_on_go_back, str(get_tree().quit_on_go_back))


## Audio clock is real time; this test waits on the wall clock.
func test_audio_realtime() -> void:
	var d := truck.drivetrain
	var sound: EngineAudio = main.sound
	truck.place(Transform3D(Basis(), Vector3(0.0, 0.0, -30.0)))
	truck.handbrake = true
	if not d.is_running():
		d.start_engine(true)
	d.set_selector("R", 0.0)
	var beeper: AudioStreamPlayer = sound.players["reverse_alarm"]
	var t0 := Time.get_ticks_msec()
	var restarted := false
	var last_pos := 0.0
	while Time.get_ticks_msec() - t0 < 6000:
		await get_tree().process_frame
		var pos := beeper.get_playback_position()
		if pos + 0.5 < last_pos: # back to the start of the clip (via a stopped frame or directly)
			restarted = true
		if beeper.playing or pos > 0.0:
			last_pos = pos if beeper.playing else last_pos
	check("reverse beeper repeats while in R (real time)", restarted and beeper.playing, "playing %s, position %.2f s" % [beeper.playing, beeper.get_playback_position()])
	d.set_selector("N", 0.0)
	await _frames(3)
	check("engine sound plays in the scene", (sound.players["engine_idle"] as AudioStreamPlayer).playing, sound.describe())
	sound._exit_tree()


func test_exit() -> void:
	var touch: TouchControls = main.touch
	var pos := _center(touch.buttons["exit"])
	var tree := get_tree()
	var fps_before: int = main._prev_max_fps
	reparent(tree.root) # survive the scene change
	_touch(0, pos, true)
	await tree.process_frame
	await tree.process_frame
	_touch(0, pos, false)
	for i in 30:
		await tree.process_frame
	var scene := tree.current_scene.scene_file_path if tree.current_scene else "none"
	check("INSPECT button returns to the inspection scene", scene == "res://scenes/inspection.tscn", scene)
	check("physics interpolation is off again in the inspection scene", not tree.physics_interpolation, str(tree.physics_interpolation))
	check("inspection scene gets back its frame-rate and back-button settings", tree.quit_on_go_back and Engine.max_fps == fps_before,
		"quit_on_go_back %s, max_fps %d (was %d before driving)" % [tree.quit_on_go_back, Engine.max_fps, fps_before])
