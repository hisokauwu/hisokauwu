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
	await test_cameras()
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
