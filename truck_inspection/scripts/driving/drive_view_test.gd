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
var ctl: DrivingControls


func run(p_main: Node3D) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	main = p_main
	truck = main.truck
	cam = main.camera
	I18n.set_language("en", false) # the message checks below are written in English (not saved)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.substr(8)
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	await _frames(10)
	main.input.set_physics_process(false) # M4 part drives the truck's inputs directly
	await test_cameras()
	await test_cab_views()
	await test_cab_v2_views()
	main.input.set_physics_process(true)
	ctl = main.controls
	ctl.layout.file_path = "user://viewtest_controls_layout.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ctl.layout.file_path))
	ctl.layout.reset()
	ctl.apply_layout()
	main.screenshot_dir = shots if shots != "" else "user://viewtest_shots"
	await test_layout()
	await test_every_control()
	await test_controls_settings()
	await test_driving_multitouch()
	await test_hill_hold()
	await test_layout_editor()
	await test_screen_sizes()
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
	var eye_ref: Vector3 = truck.model.cabin_eye if truck.model and truck.model.has_cabin_eye else DrivingCamera.CABIN_EYE
	check("cabin camera is inside the cab at the driver's seat", local_eye.distance_to(eye_ref) < 0.08,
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
	# vertical look direction: dragging a finger UP looks UP in every view (it was inverted in
	# the chase view: the camera swung overhead and the view tilted down)
	var vert := ""
	var vert_ok := true
	for m in [DrivingCamera.Mode.CHASE, DrivingCamera.Mode.CABIN, DrivingCamera.Mode.WHEEL]:
		cam.set_mode(m)
		await _frames(3)
		var dir0 := -cam.global_transform.basis.z
		var q := Vector2(640, 420)
		_touch(0, q, true)
		for i in 8:
			_drag(0, q - Vector2(0.0, 15.0 * (i + 1)), Vector2(0.0, -15.0))
			await get_tree().process_frame
		var dir1 := -cam.global_transform.basis.z
		_touch(0, q - Vector2(0.0, 120.0), false)
		vert_ok = vert_ok and dir1.y > dir0.y + 0.05
		vert += "%s %.2f -> %.2f  " % [cam.mode_name(), dir0.y, dir1.y]
		cam.look_pitch = 0.0
		cam.look_yaw = 0.0
	check("drag up looks up (chase, cabin, wheel)", vert_ok, vert + "(view direction height)")
	cam.set_mode(DrivingCamera.Mode.CHASE)
	cam.cycle_mode()
	check("camera button cycles Chase -> Cabin -> Wheel -> Chase", cam.mode == DrivingCamera.Mode.CABIN, cam.mode_name())
	cam.cycle_mode()
	cam.cycle_mode()
	check("cycle wraps around", cam.mode == DrivingCamera.Mode.CHASE, cam.mode_name())


func _truck_yaw() -> float:
	var z := truck.global_transform.basis.z
	return atan2(z.x, z.z)


# ------------------------------------------------------------------ helpers for the interface

func _center(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _el(id: String) -> UiElement:
	return ctl.elements[id]


func _tap(index: int, pos: Vector2) -> void:
	_touch(index, pos, true)
	await _frames(2)
	_touch(index, pos, false)
	await _frames(2)


func _tap_el(id: String, index := 0) -> void:
	await _tap(index, _center(_el(id)))


func _tap_menu(item: String) -> bool:
	var b: UiButton = main.menu.item_button(item)
	if b == null:
		return false
	await _tap(0, _center(b))
	return true


func _key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)


func _park_reset() -> void:
	var d := truck.drivetrain
	get_tree().paused = false
	truck.place(Transform3D(Basis(), Vector3(0.0, 0.0, -30.0)))
	d.stop_engine()
	d.manual = false
	d.selector = "N"
	d.gear = 0
	d.shifting = false
	d.rpm = 0.0
	truck.handbrake = true
	main.assists.reset()
	main.lights.all_off()
	main.lights.set_headlights(false)


## Checks a set of rectangles: inside the screen, no overlaps, centre area clear, big enough.
func _layout_problems(rects: Dictionary, vp: Vector2, safe := Rect2()) -> PackedStringArray:
	var out := PackedStringArray()
	var area := Rect2(Vector2.ZERO, vp) if safe.size == Vector2.ZERO else safe
	var centre := Rect2(vp.x * 0.28, vp.y * 0.17, vp.x * 0.44, vp.y * 0.5)
	var ids: Array = rects.keys()
	var u := UiLayout.unit(vp)
	for i in ids.size():
		var r: Rect2 = rects[ids[i]]
		if not area.grow(0.5).encloses(r):
			out.append("%s off screen" % ids[i])
		if r.intersects(centre):
			out.append("%s in the centre" % ids[i])
		if minf(r.size.x, r.size.y) < 28.0 * u:
			out.append("%s too small" % ids[i])
		for j in range(i + 1, ids.size()):
			if r.intersects(rects[ids[j]]):
				out.append("%s/%s overlap" % [ids[i], ids[j]])
	return out


func _rects() -> Dictionary:
	var d := {}
	for id in ctl.element_ids():
		if _el(id).visible:
			d[id] = _el(id).get_global_rect()
	return d


# ------------------------------------------------------------------ layout of the interface

func test_layout() -> void:
	await _park_reset()
	cam.set_mode(DrivingCamera.Mode.CHASE)
	await _frames(5)
	await shot("ui_chase_parked")
	var vp := get_viewport().get_visible_rect().size
	var probs := _layout_problems(_rects(), vp)
	check("all %d controls on screen, no overlaps, centre clear, ≥ 28 px" % ctl.element_ids().size(), probs.is_empty(), ", ".join(probs) if probs.size() else "%.0fx%.0f" % [vp.x, vp.y])
	var credit: Control = main.get_node("UI/Credit")
	check("CC BY credit visible and not covered", credit.visible and get_viewport().get_visible_rect().encloses(credit.get_global_rect()) and not credit.get_global_rect().intersects(_el("dashboard").get_global_rect()),
		str(credit.get_global_rect()))
	await _model_cost()
	var ui_on := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	ctl.visible = false
	await _frames(3)
	var ui_off := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	ctl.visible = true
	await _frames(3)
	print("VIEWTEST: interface draw calls ≈ %d (scene %d without it)" % [ui_on - ui_off, ui_off])


# ------------------------------------------------------------------ every control

func test_every_control() -> void:
	var d := truck.drivetrain
	await _park_reset()
	await _frames(3)
	# engine
	await _tap_el("engine")
	await _seconds(2.0)
	await _frames(4)
	check("ENGINE START/STOP starts the engine (green LED)", d.is_running() and (_el("engine") as UiButton).led == UiTheme.LAMP_GREEN, "state %d" % d.engine_state)
	# selector cells
	var sel := ctl.selector
	await _tap(0, sel.get_global_rect().position + sel.cell_center("D"))
	await _seconds(0.6)
	check("selector D selects drive", d.selector == "D" and d.gear >= 1, "selector %s gear %d" % [d.selector, d.gear])
	await _tap(0, sel.get_global_rect().position + sel.cell_center("N"))
	check("selector N selects neutral", d.selector == "N", d.selector)
	await _tap(0, sel.get_global_rect().position + sel.cell_center("R"))
	check("selector R selects reverse at standstill", d.selector == "R", d.selector)
	await _tap(0, sel.get_global_rect().position + sel.cell_center("P"))
	check("selector P selects park", d.selector == "P", d.selector)
	await _tap(0, sel.get_global_rect().position + sel.cell_center("D"))
	await _tap(0, sel.get_global_rect().position + sel.cell_center("mode"))
	var man := d.manual
	await _tap(0, sel.get_global_rect().position + sel.cell_center("mode"))
	check("selector top cell toggles manual / automatic", man and not d.manual, "manual %s -> %s" % [man, d.manual])
	# + / −
	await _seconds(0.5)
	var g0 := d.gear
	await _tap_el("shift_up")
	await _seconds(0.8)
	var g1 := d.gear
	await _tap_el("shift_down")
	await _seconds(0.8)
	check("+ shifts up, − shifts down (manual)", g1 == g0 + 1 and d.gear == g0 and d.manual, "gear %d -> %d -> %d" % [g0, g1, d.gear])
	d.manual = false
	# parking brake
	var hb := truck.handbrake
	await _tap_el("park")
	check("parking brake button toggles the parking brake", truck.handbrake != hb, "%s -> %s" % [hb, truck.handbrake])
	if not truck.handbrake:
		await _tap_el("park")
	# headlights
	await _tap_el("lights")
	await _frames(4)
	var sp: SpotLight3D = main.lights.spots[0]
	check("headlights: spot lights on, no shadows, button and dashboard lamp lit",
		main.lights.headlights and sp.visible and main.lights.spots[1].visible and not sp.shadow_enabled and not main.lights.spots[1].shadow_enabled and (_el("lights") as UiButton).lit and ctl.dashboard.lamps["headlight"].a > 0.0,
		"energy %.1f range %.0f m angle %.0f°" % [sp.light_energy, sp.spot_range, sp.spot_angle])
	await _night_shots()
	await _tap_el("lights")
	check("headlights switch off", not main.lights.headlights and not sp.visible, "")
	# turn signals and hazard: blink on the truck and on the dashboard
	await _tap_el("ind_left")
	var seen := await _sample_blink(1.6)
	check("left turn signal blinks (dashboard + truck), right stays dark", seen.x >= 2 and seen.y == 0 and seen.z >= 2, "dash toggles %d, right lit %d, truck lamp toggles %d" % [seen.x, seen.y, seen.z])
	await _tap_el("ind_right")
	var seen_r := await _sample_blink(1.6, true)
	check("right turn signal cancels the left one and blinks", not main.lights.left and seen_r.x >= 2 and seen_r.y == 0, "toggles %d, left lit %d" % [seen_r.x, seen_r.y])
	await _tap_el("ind_right")
	check("tapping again turns the signal off", not main.lights.right and not ctl.dashboard.turn_right, "")
	await _tap_el("hazard")
	var both := 0
	var mismatch := 0
	for i in 45:
		await get_tree().process_frame
		if ctl.dashboard.turn_left and ctl.dashboard.turn_right:
			both += 1
		if ctl.dashboard.turn_left != ctl.dashboard.turn_right:
			mismatch += 1
	await shot("ui_hazard_dashboard")
	await _tap_el("hazard")
	check("hazard: both dashboard arrows blink together", both > 5 and mismatch == 0 and not main.lights.hazard, "both lit %d frames, mismatched %d" % [both, mismatch])
	# seatbelt
	await _frames(4)
	var belt_lamp_before: Color = ctl.dashboard.lamps["seatbelt"]
	await _tap_el("seatbelt")
	await _frames(4)
	check("seatbelt fastens; warning lamp goes out", main.input.seatbelt and belt_lamp_before.a > 0.0 and ctl.dashboard.lamps["seatbelt"].a == 0.0, "")
	# wipers: pending, nothing pretends to work
	await _tap_el("wipers")
	check("wipers button is marked pending and says so", (_el("wipers") as UiButton).pending and main.message_label.text.contains("pending") and not main.sound.describe().contains("Wiper"), main.message_label.text)
	# horn (hold)
	_touch(0, _center(_el("horn")), true)
	await _frames(4)
	var horn_on: bool = main.sound.players["horn"].playing
	_touch(0, _center(_el("horn")), false)
	await _frames(2)
	check("horn button sounds the horn while held", horn_on, main.sound.describe())
	# camera
	var m0 := cam.mode
	await _tap_el("camera")
	check("camera button changes the view", cam.mode != m0, cam.mode_name())
	cam.set_mode(DrivingCamera.Mode.CHASE)
	# (11 Dec 2026) the camera changes from the right side only: its button (the only control
	# with the camera action) is on the right half, and a drag on empty screen on the left half
	# does not swing the camera (one on the right half does)
	var vw := get_viewport().get_visible_rect().size.x
	var cr: Rect2 = ctl.element_rect("camera")
	var yl := cam.look_yaw
	var pl := Vector2(vw * 0.3, 420.0)
	_touch(5, pl, true)
	for i in 6:
		_drag(5, pl + Vector2(25.0 * (i + 1), 0.0), Vector2(25.0, 0.0))
		await get_tree().process_frame
	_touch(5, pl + Vector2(150.0, 0.0), false)
	var left_drag := absf(cam.look_yaw - yl)
	cam.set_mode(DrivingCamera.Mode.CHASE)
	var yr := cam.look_yaw
	var pr := Vector2(vw * 0.62, 420.0)
	_touch(5, pr, true)
	for i in 6:
		_drag(5, pr + Vector2(25.0 * (i + 1), 0.0), Vector2(25.0, 0.0))
		await get_tree().process_frame
	_touch(5, pr + Vector2(150.0, 0.0), false)
	var right_drag := absf(cam.look_yaw - yr)
	cam.set_mode(DrivingCamera.Mode.CHASE)
	check("camera changes from the right side only: its button on the right, a drag on the left half leaves the camera, on the right it swings it",
		cr.get_center().x > vw * 0.5 and left_drag < 0.01 and right_drag > 0.1,
		"button at x %.0f of %.0f; drag left %.2f, right %.2f rad" % [cr.get_center().x, vw, left_drag, right_drag])
	# screenshot
	main.last_screenshot = ""
	await _tap_el("photo")
	await _frames(6)
	check("screenshot button saves a PNG (UI hidden in the shot, shown again)", main.last_screenshot != "" and FileAccess.file_exists(main.last_screenshot) and ctl.visible,
		main.last_screenshot)
	# steering mode + ◀ ▶
	await _tap_el("steer_mode")
	await _frames(2)
	var hidden := not ctl.wheel.visible
	_touch(0, _center(_el("steer_left")), true)
	await _seconds(1.0)
	var arrow_steer := truck.steer_input
	_touch(0, _center(_el("steer_left")), false)
	await _seconds(1.0)
	check("steering-mode button hides the wheel; ◀ steers left", hidden and ctl.steer_mode == "buttons" and arrow_steer > 0.9 and absf(truck.steer_input) < 0.01,
		"steer %.2f then %.2f" % [arrow_steer, truck.steer_input])
	await _tap_el("steer_mode")
	await _frames(2)
	# mode A shows only the wheel (the ◀ ▶ buttons belong to mode B); the keyboard still turns the
	# drawn wheel the same way the buttons did
	var arrows_hidden := not _el("steer_left").visible and not _el("steer_right").visible
	_key(KEY_D, true)
	await _seconds(0.5)
	var right_steer := truck.steer_input
	var wheel_turned := ctl.wheel.rotation_deg
	_key(KEY_D, false)
	await _seconds(1.0)
	check("wheel back (◀ ▶ hidden in wheel mode); right key steers right and turns the drawn wheel", ctl.wheel.visible and arrows_hidden and right_steer < -0.5 and wheel_turned > 100.0,
		"steer %.2f, wheel %.0f°" % [right_steer, wheel_turned])
	# side tab
	await _tap_el("side_tab")
	var closed := not _el("horn").visible and not _el("hazard").visible
	await _tap_el("side_tab")
	check("side tab hides and shows the left panel", closed and _el("horn").visible and _el("hazard").visible, "")
	# dashboard pages
	var dash := ctl.dashboard
	var p0 := dash.page
	await _tap(0, dash.get_global_rect().position + dash.page_arrow_center(true))
	var p1 := dash.page
	await shot("ui_dashboard_page_info")
	await _tap(0, dash.get_global_rect().position + dash.page_arrow_center(false))
	check("dashboard ◀ ▶ change the info page", p1 == (p0 + 1) % 3 and dash.page == p0, "%d -> %d -> %d" % [p0, p1, dash.page])
	# hill-hold toggle
	var hh: bool = main.assists.hill_hold_enabled
	await _tap_el("hill")
	var hh1: bool = main.assists.hill_hold_enabled
	await _tap_el("hill")
	check("hill-hold button toggles hill-hold", hh1 != hh and main.assists.hill_hold_enabled == hh, "%s -> %s" % [hh, hh1])
	# menu button
	await _tap_el("menu")
	var opened: bool = main.menu.visible and get_tree().paused
	# (9 Dec 2026) the frame cap cycles 30 -> 45 -> 60 -> 30 (the graphics settings' FPS limit)
	var s0 := GraphicsSettings.get_value("fps")
	var caps := []
	for i in 3:
		await _tap_menu("fps")
		caps.append(Engine.max_fps)
	var order := ["30", "45", "60"]
	var want := []
	for i in 3:
		want.append(int(order[(order.find(s0) + 1 + i) % 3]))
	await _tap_menu("resume")
	check("menu button opens the menu (paused); frame cap 30 -> 45 -> 60 -> 30; resume", opened and caps == want and GraphicsSettings.get_value("fps") == s0
		and not main.menu.visible and not get_tree().paused, "caps %s (expected %s), setting %s" % [caps, want, GraphicsSettings.get_value("fps")])
	# reset truck, with confirmation
	truck.place(Transform3D(Basis(Vector3.UP, 1.0), Vector3(20.0, 0.0, 50.0)))
	await _frames(3)
	await _tap_el("truck")
	var asked: bool = main.menu.visible and get_tree().paused and main.menu.item_button("reset_yes") != null
	await shot("ui_reset_confirm")
	await _tap_menu("resume")
	await _frames(3)
	var kept := truck.global_position.distance_to(Vector3(20.0, 0.0, 50.0)) < 0.3
	await _tap_el("truck")
	await _tap_menu("reset_yes")
	await _frames(5)
	check("reset asks for confirmation; Cancel keeps the truck; Reset puts it back at the start",
		asked and kept and truck.global_position.distance_to(main._spawn.origin) < 0.3 and truck.handbrake and not get_tree().paused,
		"at %s" % truck.global_position)
	# (9 Dec 2026) menu -> GRAPHICS… -> IMAGE FILTERS…: the three looks and each filter
	await _tap_el("menu")
	await _tap_menu("graphics")
	# (10 Dec 2026) shadows fixed LOW and tree density fixed MEDIUM: no buttons for them any more
	await _frames(3)
	await shot("ui_graphics_menu")
	var gone_ok: bool = main.menu.item_button("gfx_shadows") == null and main.menu.item_button("gfx_tree_density") == null \
		and main.menu.item_button("gfx_tree_distance") != null and main.menu.item_button("gfx_preset_balanced") != null
	check("menu GRAPHICS…: no SHADOWS and no TREE DENSITY selector (fixed LOW / MEDIUM); TREE DISTANCE and presets still there",
		gone_ok, "shadows %s density %s" % [GraphicsSettings.get_value("shadows"), GraphicsSettings.get_value("tree_density")])
	var has_f := await _tap_menu("image_filters")
	var items_ok: bool = has_f and main.menu.item_button("gfx_look_cinematic") != null and main.menu.item_button("gfx_bloom") != null \
		and main.menu.item_button("gfx_vignette") != null and main.menu.item_button("gfx_lut") != null and main.menu.item_button("gfx_aniso") != null
	var look0 := GraphicsSettings.current_look()
	var look_ok := false
	if items_ok:
		await _tap_menu("gfx_look_cinematic")
		await _frames(3)
		await shot("ui_image_filters")
		look_ok = GraphicsSettings.current_look() == "cinematic" and GraphicsSettings.get_value("vignette") != "off"
		await _tap_menu("gfx_look_" + (look0 if look0 != "" else "realistic"))
	await _tap_menu("graphics") # BACK to the graphics menu
	await _tap_menu("back") # BACK to the main menu
	await _tap_menu("resume")
	await _frames(3)
	check("menu GRAPHICS… -> IMAGE FILTERS…: looks ORIGINAL / REALISTIC / CINEMATIC and bloom, vignette, LUT, anisotropic; CINEMATIC applies at once",
		items_ok and look_ok and not get_tree().paused, "items %s, look after CINEMATIC ok %s, back to %s" % [items_ok, look_ok, GraphicsSettings.current_look()])


# ------------------------------------------------------------------ controls settings, modes, pedals

func _slider_pos(sl: UiSlider, v: float) -> Vector2:
	return sl.get_global_rect().position + Vector2(sl.knob_x(v), sl.track_rect().get_center().y)


func test_controls_settings() -> void:
	await _park_reset()
	var vp := get_viewport().get_visible_rect().size
	# menu -> CONTROLS…: mode buttons and the sensitivity slider
	await _tap_el("menu")
	await _tap_menu("controls")
	var sl: UiSlider = main.menu.item_slider("steer_sens")
	var has_items: bool = main.menu.item_button("steer_wheel") != null and main.menu.item_button("steer_buttons") != null and sl != null
	check("menu CONTROLS…: steering mode A / B buttons and a sensitivity slider", has_items and get_tree().paused, "")
	if not has_items:
		await _tap_menu("back")
		await _tap_menu("resume")
		return
	var s0 := ctl.steer_sensitivity
	await shot("ui_controls_menu")
	# drag the knob from 100 % to the right end, then down to the left end, then to 100 %
	_touch(0, _slider_pos(sl, 1.0), true)
	await _frames(2)
	for i in 6:
		_drag(0, _slider_pos(sl, 1.0 + 0.1 * (i + 1)), Vector2(10, 0))
		await _frames(1)
	var hi := ctl.steer_sensitivity
	var lit_hi := sl.caption()
	for i in 12:
		_drag(0, _slider_pos(sl, 1.6 - 0.1 * (i + 1)), Vector2(-10, 0))
		await _frames(1)
	var lo := ctl.steer_sensitivity
	_touch(0, _slider_pos(sl, 0.5), false)
	await _frames(2)
	await _tap(0, _slider_pos(sl, 1.25))
	var mid := ctl.steer_sensitivity
	var cfg := ConfigFile.new()
	cfg.load(ctl.layout.file_path)
	var saved := float(cfg.get_value("prefs", "steer_sensitivity", -1.0))
	check("sensitivity slider: 50–150 %, snaps to 5 %, saved", s0 == 1.0 and is_equal_approx(hi, 1.5) and is_equal_approx(lo, 0.5) and is_equal_approx(mid, 1.25)
		and is_equal_approx(saved, 1.25) and lit_hi.ends_with("150 %"),
		"%.2f -> %.2f -> %.2f -> %.2f, saved %.2f, caption '%s'" % [s0, hi, lo, mid, saved, lit_hi])
	await shot("ui_controls_menu_slider")
	await _tap(0, _slider_pos(sl, 1.0))
	# mode B from the menu: only the ◀ ▶ arrows, no wheel
	await _tap_menu("steer_buttons")
	var lit_b: bool = main.menu.item_button("steer_buttons").lit and not main.menu.item_button("steer_wheel").lit
	await _tap_menu("back")
	await _tap_menu("resume")
	await _frames(3)
	var b_ok := ctl.steer_mode == "buttons" and not ctl.wheel.visible and _el("steer_left").visible and _el("steer_right").visible
	var probs := _layout_problems(_rects(), vp)
	await shot("ui_mode_b_arrows")
	check("mode B (menu): only ◀ ▶ shown, lit in the menu; controls clear of each other", lit_b and b_ok and probs.is_empty(), ", ".join(probs))
	# arrows are progressive: a short press is a small correction, a long one turns fully, release
	# returns to centre; held together with both pedals (three fingers)
	_touch(0, _center(_el("steer_right")), true)
	await _seconds(0.15)
	var tap_steer := truck.steer_input
	await _seconds(1.0)
	var long_steer := truck.steer_input
	var gr := ctl.gas.get_global_rect()
	var br := ctl.brake.get_global_rect()
	_touch(1, Vector2(gr.get_center().x, gr.position.y + gr.size.y * 0.5), true)
	_touch(2, Vector2(br.get_center().x, br.position.y + br.size.y * 0.5), true)
	await _frames(3)
	var three: bool = _el("steer_right").is_held() and ctl.gas.is_held() and ctl.brake.is_held() and ctl.gas.value > 0.3 and ctl.brake.value > 0.3
	_touch(1, Vector2(gr.get_center().x, gr.position.y + gr.size.y * 0.5), false)
	_touch(2, Vector2(br.get_center().x, br.position.y + br.size.y * 0.5), false)
	_touch(0, _center(_el("steer_right")), false)
	await _seconds(0.6)
	check("◀ ▶ progressive (short press small, long press full right, back to centre); held with both pedals",
		tap_steer < -0.02 and tap_steer > -0.3 and long_steer < -0.99 and absf(truck.steer_input) < 0.01 and three,
		"0.15 s %.2f, 1.15 s %.2f, released %.3f, three fingers %s" % [tap_steer, long_steer, truck.steer_input, three])
	# back to mode A from the menu
	await _tap_el("menu")
	await _tap_menu("controls")
	await _tap_menu("steer_wheel")
	await _tap_menu("back")
	await _tap_menu("resume")
	await _frames(3)
	var a_ok := ctl.steer_mode == "wheel" and ctl.wheel.visible and not _el("steer_left").visible and not _el("steer_right").visible
	probs = _layout_problems(_rects(), vp)
	await shot("ui_mode_a_wheel")
	check("mode A (menu): only the wheel shown; controls clear of each other", a_ok and probs.is_empty(), ", ".join(probs))
	# sliding accelerator: low at the bottom, full at the top, less when sliding down, 0 on release
	_touch(1, Vector2(gr.get_center().x, gr.end.y - gr.size.y * 0.1), true)
	await _frames(2)
	var v_low := ctl.gas.value
	var vals := []
	for i in 8:
		var y := gr.end.y - gr.size.y * (0.1 + 0.1 * (i + 1))
		_drag(1, Vector2(gr.get_center().x, y), Vector2(0, -gr.size.y * 0.1))
		await _frames(1)
		vals.append(ctl.gas.value)
	var v_top := ctl.gas.value
	_drag(1, Vector2(gr.get_center().x, gr.position.y + gr.size.y * 0.5), Vector2(0, gr.size.y * 0.4))
	await _frames(12)
	var v_mid := ctl.gas.value
	var alpha_held := ctl.gas.modulate.a
	var fill := ctl.gas.shown
	await shot("ui_pedal_pressed")
	_touch(1, Vector2(gr.get_center().x, gr.position.y + gr.size.y * 0.5), false)
	await _frames(2)
	var rising := true
	for i in range(1, vals.size()):
		rising = rising and float(vals[i]) >= float(vals[i - 1])
	check("accelerator slides: bottom low, rises with the finger, top full, sliding down eases off, release 0",
		v_low < 0.1 and rising and v_top > 0.99 and absf(v_mid - 0.5) < 0.08 and ctl.gas.value == 0.0 and truck.throttle_input < 0.01,
		"bottom %.2f, top %.2f, middle %.2f, released %.2f" % [v_low, v_top, v_mid, ctl.gas.value])
	check("pressed pedal is partly transparent with a fill that follows the value", alpha_held < 0.8 and absf(fill - v_mid) < 0.05 and ctl.gas.modulate.a == 1.0,
		"alpha %.2f held / %.2f released, fill %.2f" % [alpha_held, ctl.gas.modulate.a, fill])
	await _park_reset()


## Counts dashboard lamp toggles (x), frames with the opposite lamp lit (y), truck lamp toggles (z).
func _sample_blink(seconds: float, right := false) -> Vector3i:
	var toggles := 0
	var other := 0
	var face_toggles := 0
	var last: bool = ctl.dashboard.turn_right if right else ctl.dashboard.turn_left
	var faces: Array = main.lights._right_faces if right else main.lights._left_faces
	var last_face: bool = (faces[0] as MeshInstance3D).visible
	for i in int(seconds * 30.0):
		await get_tree().process_frame
		var now: bool = ctl.dashboard.turn_right if right else ctl.dashboard.turn_left
		if now != last:
			toggles += 1
			last = now
		if (ctl.dashboard.turn_left if right else ctl.dashboard.turn_right):
			other += 1
		var f: bool = (faces[0] as MeshInstance3D).visible
		if f != last_face:
			face_toggles += 1
			last_face = f
	return Vector3i(toggles, other, face_toggles)


## Dark sky for a moment (test only) so the headlight beams can be seen in a screenshot.
func _night_shots() -> void:
	var sun: DirectionalLight3D = main.get_node("Sun")
	var env: Environment = (main.get_node("WorldEnvironment") as WorldEnvironment).environment
	var e0 := sun.light_energy
	var a0 := env.ambient_light_energy
	var b0 := env.background_energy_multiplier
	sun.light_energy = 0.0
	env.ambient_light_energy = 0.05
	env.background_energy_multiplier = 0.05
	main.lights.toggle_left()
	cam.set_mode(DrivingCamera.Mode.CHASE)
	await _frames(4)
	await shot("ui_headlights_night_chase")
	cam.set_mode(DrivingCamera.Mode.CABIN)
	await _frames(4)
	await shot("ui_headlights_night_cabin")
	cam.set_mode(DrivingCamera.Mode.CHASE)
	main.lights.toggle_left()
	sun.light_energy = e0
	env.ambient_light_energy = a0
	env.background_energy_multiplier = b0


# ------------------------------------------------------------------ driving with several fingers

func test_driving_multitouch() -> void:
	var d := truck.drivetrain
	await _park_reset()
	d.start_engine(true)
	d.set_selector("D", 0.0)
	await _seconds(0.5)
	# steer (finger 0) + accelerate (finger 1) + shift up (finger 2) at once
	var wheel := ctl.wheel
	var wc := _center(wheel)
	var rad := wheel.size.x * 0.36
	_touch(0, wc + Vector2(0.0, -rad), true)
	var prev := wc + Vector2(0.0, -rad)
	for i in range(1, 11):
		var a := -PI / 2.0 + (PI / 2.0) * i / 10.0
		var pos := wc + Vector2(cos(a), sin(a)) * rad
		_drag(0, pos, pos - prev)
		prev = pos
		await get_tree().process_frame
	var gr := ctl.gas.get_global_rect()
	var gas_pos := Vector2(gr.get_center().x, gr.position.y + gr.size.y * 0.1)
	_touch(1, gas_pos, true)
	await _seconds(1.0)
	# a quarter turn of the 270° touch wheel = 1/3 input
	check("wheel turned clockwise steers right", truck.steer_input < -0.25 and truck.steer_input > -0.42, "steer %.2f" % truck.steer_input)
	check("second finger on the accelerator: full throttle, parking brake released", truck.throttle_input > 0.9 and not truck.handbrake, "throttle %.2f" % truck.throttle_input)
	await _seconds(2.0)
	var g0 := d.gear if not d.shifting else d._shift_target
	await _tap_el("shift_up", 2)
	await _seconds(0.2)
	check("third finger on + shifts up while steering and accelerating", d.manual and (d._shift_target == g0 + 1 or d.gear == g0 + 1),
		"gear %d -> %d, steer %.2f, throttle %.2f" % [g0, d._shift_target, truck.steer_input, truck.throttle_input])
	await shot("ui_multitouch_driving")
	check("truck moves and turns right", truck.speed_kmh() > 5.0 and truck.angular_velocity.y < -0.01, "%.1f km/h" % truck.speed_kmh())
	# fourth finger on the brake while the others stay down, fifth on empty screen moves the camera
	var br := ctl.brake.get_global_rect()
	_touch(3, br.get_center(), true)
	var p := Vector2(get_viewport().get_visible_rect().size.x * 0.5, 330.0)
	_touch(4, p, true)
	for i in 5:
		_drag(4, p + Vector2(30.0 * (i + 1), 0.0), Vector2(30.0, 0.0))
		await get_tree().process_frame
	await _seconds(0.3)
	check("five fingers: wheel, accelerator, brake and camera drag all active", truck.brake_input > 0.3 and truck.throttle_input > 0.9 and truck.steer_input < -0.1 and absf(cam.look_yaw) > 0.2,
		"brake %.2f throttle %.2f steer %.2f look %.2f" % [truck.brake_input, truck.throttle_input, truck.steer_input, cam.look_yaw])
	_touch(4, p + Vector2(150.0, 0.0), false)
	_touch(3, br.get_center(), false)
	_touch(0, prev, false)
	await _seconds(1.0)
	check("wheel returns to centre after release", absf(truck.steer_input) < 0.01, "steer %.3f" % truck.steer_input)
	d.manual = false
	# turn signal cancels itself after the turn
	main.lights.toggle_left()
	truck.steer_input = 0.0
	main.input.set_physics_process(false)
	truck.steer_input = 0.7
	truck.throttle_input = 0.3
	await _seconds(1.5)
	truck.steer_input = 0.0
	await _seconds(1.0)
	main.input.set_physics_process(true)
	check("left signal cancels itself after turning left and back", not main.lights.left, "")
	# back on the straight road at the current speed (after the turn the truck runs at an angle and,
	# with the slower F4 acceleration, would reach the side of the test-track hill block during the
	# cruise and pause checks)
	truck.place(Transform3D(Basis(), Vector3(-2.0, 0.0, -40.0)), truck.speed_kmh() / 3.6)
	# cruise control
	while truck.speed_kmh() < 38.0:
		await get_tree().process_frame
	await _tap_el("cruise", 2)
	var set_kmh: float = main.assists.cruise_kmh
	_touch(1, gas_pos, false)
	var lo := 999.0
	var hi := 0.0
	for i in int(8.0 * 30):
		await get_tree().process_frame
		if i > 90:
			lo = minf(lo, truck.speed_kmh())
			hi = maxf(hi, truck.speed_kmh())
	check("cruise control holds the set speed without the accelerator (±2 km/h after 3 s)", main.assists.cruise_on and lo > set_kmh - 2.0 and hi < set_kmh + 2.0,
		"set %.0f, held %.1f..%.1f km/h; at %s, gear %s, %.0f rpm, throttle %.2f, brake %.2f, retarder %.2f" % [set_kmh, lo, hi, truck.global_position, truck.drivetrain.gear_label(), truck.drivetrain.rpm, truck.throttle_input, truck.brake_pressure, truck.drivetrain.retarder])
	await shot("ui_cruise_dashboard")
	# pause stops the physics
	var v0 := truck.speed_kmh()
	await _tap_el("pause")
	var pos0 := truck.global_position
	await _frames(30)
	var paused_move := truck.global_position.distance_to(pos0)
	var still := paused_move < 0.001
	await shot("ui_pause_menu")
	await _tap_menu("resume")
	var diag := {"brake": 0.0, "brake_in": 0.0, "throttle": 1.0, "retarder": 0.0, "shift": false, "gears": []}
	for i in int(0.5 * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		diag.brake = maxf(diag.brake, truck.brake_pressure)
		diag.brake_in = maxf(diag.brake_in, truck.brake_input)
		diag.throttle = minf(diag.throttle, truck.throttle_input)
		diag.retarder = maxf(diag.retarder, truck.drivetrain.retarder)
		diag.shift = diag.shift or truck.drivetrain.shifting
		if (diag.gears as Array).is_empty() or diag.gears[-1] != truck.drivetrain.gear:
			(diag.gears as Array).append(truck.drivetrain.gear)
	check("pause freezes the truck; resume continues at speed", still and absf(truck.speed_kmh() - v0) < 3.0 and not get_tree().paused,
		"moved %.4f m in 30 paused frames; %.1f -> %.1f km/h; after resume: brake pressure ≤ %.2f (pedal %.2f), throttle ≥ %.2f, retarder ≤ %.2f, shifting %s, gears %s, cruise %s" % [
			paused_move, v0, truck.speed_kmh(), diag.brake, diag.brake_in, diag.throttle, diag.retarder, diag.shift, diag.gears, main.assists.cruise_on])
	# braking cancels cruise
	_touch(3, br.get_center(), true)
	await _seconds(0.3)
	var cruise_after: bool = main.assists.cruise_on
	await _seconds(4.0)
	_touch(3, br.get_center(), false)
	check("brake pedal switches cruise control off", not cruise_after, "")


# ------------------------------------------------------------------ hill-hold

func test_hill_hold() -> void:
	var d := truck.drivetrain
	await _park_reset()
	var grade := TestTrack.HILL_GRADE
	var z := 30.0
	truck.place(Transform3D(Basis(Vector3.RIGHT, -atan(grade)), Vector3(TestTrack.HILL_X, (z - TestTrack.HILL_START_Z) * grade, z)))
	d.start_engine(true)
	d.set_selector("D", 0.0)
	main.assists.hill_hold_enabled = true
	var br := ctl.brake.get_global_rect()
	_touch(0, br.get_center(), true)
	truck.handbrake = false
	await _seconds(1.5)
	var z0 := truck.global_position.z
	_touch(0, br.get_center(), false)
	await _seconds(0.5)
	var holding: bool = main.assists.hill_hold_active
	await _seconds(1.0)
	var moved := truck.global_position.z - z0
	check("hill-hold keeps the truck still after the brake is released (8 %)", holding and absf(moved) < 0.1, "moved %.3f m, active %s" % [moved, holding])
	var gr := ctl.gas.get_global_rect()
	_touch(1, gr.get_center(), true)
	var min_z := truck.global_position.z
	for i in 150:
		await get_tree().physics_frame
		min_z = minf(min_z, truck.global_position.z)
	_touch(1, gr.get_center(), false)
	check("accelerator releases hill-hold; climbs without rolling back", truck.global_position.z > z0 + 2.0 and z0 - min_z < 0.3,
		"climbed %.1f m, roll-back %.2f m; gear %s, %.0f rpm, %.1f km/h" % [truck.global_position.z - z0, z0 - min_z, truck.drivetrain.gear_label(), truck.drivetrain.rpm, truck.speed_kmh()])


# ------------------------------------------------------------------ layout editor

func test_layout_editor() -> void:
	await _park_reset()
	await _frames(3)
	await _tap_el("menu")
	await _tap_menu("layout")
	await _frames(2)
	check("menu opens the layout editor (game stays paused)", ctl.editing and get_tree().paused and ctl.editor != null, "")
	var ed: UiLayoutEditor = ctl.editor
	# move the horn
	var r0 := _el("horn").get_global_rect()
	var p := r0.get_center()
	_touch(0, p, true)
	await _frames(1)
	for i in 6:
		_drag(0, p + Vector2(20.0, 10.0) * (i + 1), Vector2(20.0, 10.0))
		await _frames(1)
	_touch(0, p + Vector2(120.0, 60.0), false)
	await _frames(2)
	var r1 := _el("horn").get_global_rect()
	check("drag moves a control", ed.selected == "horn" and r1.position.distance_to(r0.position + Vector2(120.0, 60.0)) < 2.0, "%s -> %s" % [r0.position, r1.position])
	# resize with the corner handle
	var h := ed._handle_rect("horn").get_center()
	_touch(0, h, true)
	await _frames(1)
	_drag(0, h + Vector2(30.0, 20.0), Vector2(30.0, 20.0))
	await _frames(1)
	_touch(0, h + Vector2(30.0, 20.0), false)
	await _frames(2)
	var r2 := _el("horn").get_global_rect()
	check("corner handle resizes a control", r2.size.distance_to(r1.size + Vector2(30.0, 20.0)) < 2.0, "%s -> %s" % [r1.size, r2.size])
	# pinch the accelerator
	var g0 := _el("gas").get_global_rect()
	var c := g0.get_center()
	_touch(0, c, true)
	await _frames(1)
	_touch(1, c + Vector2(0.0, -60.0), true)
	await _frames(1)
	_drag(1, c + Vector2(0.0, -90.0), Vector2(0.0, -30.0))
	await _frames(2)
	_touch(1, c + Vector2(0.0, -90.0), false)
	_touch(0, c, false)
	await _frames(2)
	var g1 := _el("gas").get_global_rect()
	check("pinch resizes a control (two fingers)", ed.selected == "gas" and absf(g1.size.y / g0.size.y - 1.5) < 0.05, "height %.0f -> %.0f" % [g0.size.y, g1.size.y])
	await shot("ui_layout_editor")
	# every control can be moved and resized individually
	var failed := PackedStringArray()
	var before := ctl.layout.snapshot()
	for id in ctl.element_ids():
		var a := _el(id).get_global_rect()
		var q := a.get_center()
		_touch(0, q, true)
		await _frames(1)
		_drag(0, q + Vector2(6.0, 5.0), Vector2(6.0, 5.0))
		await _frames(1)
		_touch(0, q + Vector2(6.0, 5.0), false)
		await _frames(1)
		var b := _el(id).get_global_rect()
		await _tap(0, _center(ed.toolbar["bigger"]))
		var b2 := _el(id).get_global_rect()
		if ed.selected != id or b.position.distance_to(a.position + Vector2(6.0, 5.0)) > 1.5 or b2.size.x < b.size.x * 1.05:
			failed.append("%s (sel %s, moved %s, size %s->%s)" % [id, ed.selected, b.position - a.position, b.size, b2.size])
		ctl.layout.restore(before) # next control starts from the same layout
		ctl.apply_layout()
	check("every one of the %d controls can be moved and resized" % ctl.element_ids().size(), failed.is_empty(), ", ".join(failed))
	# undo the bulk test, keep horn + gas changes, then save
	var vp := get_viewport().get_visible_rect().size
	ctl.layout.reset()
	ctl.layout.set_rect("horn", r2, vp)
	ctl.layout.set_rect("gas", g1, vp)
	ctl.apply_layout()
	await _tap(0, _center(ed.toolbar["save"]))
	await _frames(3)
	var saved_ok := FileAccess.file_exists(ctl.layout.file_path)
	check("Save closes the editor, resumes the game and writes the layout file", saved_ok and not ctl.editing and not get_tree().paused, ProjectSettings.globalize_path(ctl.layout.file_path))
	# reload in a fresh layout object
	var l2 := UiLayout.new()
	l2.file_path = ctl.layout.file_path
	for id in ctl.layout.defaults:
		var e: Array = ctl.layout.defaults[id]
		l2.add(id, e[0], e[1], e[2])
	l2.load_for(vp)
	check("saved layout loads back (moved horn, pinched accelerator)", l2.rect_for("horn", vp).position.distance_to(r2.position) < 1.0 and l2.rect_for("gas", vp).size.distance_to(g1.size) < 1.0,
		"%s / %s" % [l2.rect_for("horn", vp), l2.rect_for("gas", vp)])
	var off := PackedStringArray()
	for id in ctl.element_ids():
		if not Rect2(Vector2.ZERO, vp).grow(0.5).encloses(_el(id).get_global_rect()):
			off.append(id)
	check("after the edits every control is still fully on screen", off.is_empty(), ", ".join(off))
	# cancel discards
	await _tap_el("menu")
	await _tap_menu("layout")
	ed = ctl.editor
	var hp := _el("horn").get_global_rect()
	_touch(0, hp.get_center(), true)
	await _frames(1)
	_drag(0, hp.get_center() + Vector2(80.0, 0.0), Vector2(80.0, 0.0))
	await _frames(1)
	_touch(0, hp.get_center() + Vector2(80.0, 0.0), false)
	await _frames(1)
	await _tap(0, _center(ed.toolbar["cancel"]))
	await _frames(2)
	check("Cancel discards changes", _el("horn").get_global_rect().position.distance_to(hp.position) < 1.0 and not ctl.editing and not get_tree().paused, "")
	# reset all + save -> defaults again
	await _tap_el("menu")
	await _tap_menu("layout")
	ed = ctl.editor
	await _tap(0, _center(ed.toolbar["reset_all"]))
	await _tap(0, _center(ed.toolbar["save"]))
	await _frames(2)
	var at_default := true
	for id in ctl.layout.defaults:
		if not ctl.layout.rect_for(id, vp).is_equal_approx(_el(id).get_global_rect()):
			at_default = false
	var cfg := ConfigFile.new()
	cfg.load(ctl.layout.file_path)
	check("Reset all + Save restores the default layout", at_default and cfg.get_section_keys(UiLayout.shape_key(vp)).size() == 1, str(cfg.get_section_keys(UiLayout.shape_key(vp))))


# ------------------------------------------------------------------ screen sizes and aspect ratios

func test_screen_sizes() -> void:
	var shapes := {"16:9 1280x720": Vector2(1280, 720), "16:10": Vector2(1280, 800), "4:3": Vector2(1280, 960),
		"19.5:9": Vector2(1560, 720), "GT30 Pro 2436x1080": Vector2(1624, 720), "21:9": Vector2(1680, 720)}
	for k in shapes:
		var vp: Vector2 = shapes[k]
		var rects := {}
		for id in ctl.element_ids():
			rects[id] = ctl.layout.rect_for(id, vp)
		var probs := _layout_problems(rects, vp)
		check("layout %s: on screen, no overlaps, centre clear" % k, probs.is_empty(), ", ".join(probs))
	# camera cut-out: safe-area margins (GT30 Pro shape with a generous 60-unit cut-out each side,
	# and the current 16:9 window with 30 units)
	ctl.layout.safe_left = 60.0
	ctl.layout.safe_right = 60.0
	var gt := Vector2(1624, 720)
	var rects2 := {}
	for id in ctl.element_ids():
		rects2[id] = ctl.layout.rect_for(id, gt)
	var probs2 := _layout_problems(rects2, gt, Rect2(60.0, 0.0, gt.x - 120.0, gt.y))
	ctl.layout.safe_left = 30.0
	ctl.layout.safe_right = 30.0
	ctl.apply_layout()
	var vp0 := get_viewport().get_visible_rect().size
	probs2.append_array(_layout_problems(_rects(), vp0, Rect2(30.0, 0.0, vp0.x - 60.0, vp0.y)))
	check("safe area (camera cut-out) keeps every control clear of the screen edges", probs2.is_empty(), ", ".join(probs2))
	ctl.layout.safe_left = 0.0
	ctl.layout.safe_right = 0.0
	ctl.apply_layout()
	# real window resizes (the stretch mode keeps the shorter side at 720 units)
	var win := get_window()
	var size0 := win.size
	for k in [["phone_20x9", Vector2i(1218, 540)], ["tablet_4x3", Vector2i(960, 720)]]:
		win.size = k[1]
		await _frames(8)
		var vp := get_viewport().get_visible_rect().size
		var probs := _layout_problems(_rects(), vp)
		check("window %s (%dx%d units): controls on screen, no overlaps, centre clear" % [k[0], vp.x, vp.y], probs.is_empty(), ", ".join(probs))
		await shot("ui_screen_" + k[0])
	win.size = size0
	await _frames(8)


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
	var tree := get_tree()
	var fps_before: int = main._prev_max_fps
	await _tap_el("menu")
	var pos: Vector2 = _center(main.menu.item_button("inspect"))
	reparent(tree.root) # survive the scene change
	_touch(0, pos, true)
	await tree.process_frame
	await tree.process_frame
	_touch(0, pos, false)
	for i in 30:
		await tree.process_frame
	var scene := tree.current_scene.scene_file_path if tree.current_scene else "none"
	check("menu BACK TO INSPECTION returns to the inspection scene (unpaused)", scene == "res://scenes/inspection.tscn" and not tree.paused, scene)
	check("physics interpolation is off again in the inspection scene", not tree.physics_interpolation, str(tree.physics_interpolation))
	check("inspection scene gets back its frame-rate and back-button settings", tree.quit_on_go_back and Engine.max_fps == fps_before,
		"quit_on_go_back %s, max_fps %d (was %d before driving)" % [tree.quit_on_go_back, Engine.max_fps, fps_before])


## Rendering cost of the truck model in the chase view: the Scania S730 (2.09 M triangles in the
## file, drawn with Godot's automatic mesh LODs) against the original tractor unit (backup, 0.11 M),
## by switching which one is visible for a few frames. Desktop renderer: the numbers are triangles
## and draw calls, not phone frame times.
func _model_cost() -> void:
	var m: TruckModel = truck.model
	var tractor := truck.visual.get_node_or_null(TruckModel.TRACTOR_NODE) as Node3D
	if m == null or m.model == "tractor_unit" or tractor == null:
		return
	await _frames(3)
	var prim_s := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var dc_s := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	m.root.visible = false
	for n in m.wheel_nodes:
		(m.wheel_nodes[n] as Node3D).visible = false
	tractor.visible = true
	await _frames(3)
	var prim_t := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var dc_t := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	tractor.visible = false
	m.root.visible = true
	for n in m.wheel_nodes:
		(m.wheel_nodes[n] as Node3D).visible = true
	await _frames(3)
	print("VIEWTEST: model cost (chase view, whole frame incl. shadows): %s %d triangles / %d draw calls, tractor unit %d / %d" % [m.model, prim_s, dc_s, prim_t, dc_t])
	check("%s drawn with mesh LODs: chase-view frame < 1.0 M triangles (S730 file 2.09 M, interior model 0.20 M)" % m.model, prim_s > 0 and prim_s < 1000000,
		"Scania %d triangles / %d draw calls; tractor unit %d / %d" % [prim_s, dc_s, prim_t, dc_t])


# ------------------------------------------------------------------ cab model (phase 2)

## A camera of its own for the documentation shots, `eye` and `at` in the truck frame (metres).
func _doc_cam(eye: Vector3, at: Vector3, fov: float) -> Camera3D:
	var c := Camera3D.new()
	c.fov = fov
	c.near = 0.02
	main.add_child(c)
	var xf := truck.global_transform
	c.global_transform = Transform3D(Basis.looking_at(xf * at - xf * eye, xf.basis.y), xf * eye)
	c.make_current()
	return c


## Mean brightness (0..1) of a rectangle of the screen (fractions of width / height).
func _luma(r: Rect2) -> float:
	var img := get_viewport().get_texture().get_image()
	var sz := img.get_size()
	var sum := 0.0
	var n := 0
	for y in range(int(r.position.y * sz.y), int(r.end.y * sz.y), 4):
		for x in range(int(r.position.x * sz.x), int(r.end.x * sz.x), 4):
			sum += img.get_pixel(x, y).get_luminance()
			n += 1
	return sum / maxf(n, 1.0)


## The truck has the "Scania Truck+Interior" cab interior: the Scania itself, or the Mercedes 6x4
## (MercedesModel) with the Scania interior inside its cab.
func _has_scania_cab(m: TruckModel) -> bool:
	return m.model == "scania_interior" or (m is MercedesModel and m.model == MercedesModel.MODEL_NAME)


## The "Scania Truck+Interior" cab: exterior, cockpit, dashboard, steering wheel (straight and turned),
## driver's seat, mirrors and the interior materials, with the UI hidden (and the cockpit once with it).
func test_cab_views() -> void:
	var m: TruckModel = truck.model
	if m == null or not _has_scania_cab(m):
		return
	var inv := truck.global_transform.affine_inverse()
	truck.handbrake = true
	truck.steer_input = 0.0
	await _seconds(1.5)
	main.ui_layer.visible = false
	var dash := inv * TruckModel.mesh_aabb(m.interior_part("salpicadero"))
	var seat := inv * TruckModel.mesh_aabb(m.interior_part("asiento_conductor"))
	var swp := inv * m.steering_wheel.global_position
	var eye := m.cabin_eye
	var shots_list := [
		["p2_exterior_front", Vector3(-5.5, 2.6, 8.5), Vector3(0.0, 1.7, 0.6), 50.0],
		["p2_exterior_side", Vector3(9.5, 2.0, -0.6), Vector3(0.0, 1.8, -0.6), 50.0],
		["p2_exterior_rear", Vector3(6.0, 3.2, -8.0), Vector3(0.0, 1.6, -0.8), 50.0],
		["p2_dashboard", Vector3(0.05, eye.y - 0.1, eye.z + 0.15), dash.get_center() + Vector3(0.0, 0.05, 0.0), 75.0],
		["p2_steering_wheel", eye + Vector3(-0.05, 0.0, 0.05), swp, 45.0],
		["p2_driver_seat", Vector3(-0.55, 2.55, 1.75), seat.get_center() + Vector3(0.0, 0.15, 0.0), 70.0],
		["p2_interior_materials", Vector3(-0.2, 2.6, 0.45), Vector3(0.1, 2.0, 2.0), 85.0],
	]
	for sdef in shots_list:
		var c := _doc_cam(sdef[1], sdef[2], sdef[3])
		await shot(sdef[0])
		c.queue_free()
	cam.make_current()
	# cockpit: the game's cabin camera
	cam.set_mode(DrivingCamera.Mode.CABIN)
	cam.look_yaw = 0.0
	cam.look_pitch = 0.0
	cam._idle = 0.0
	await _frames(4)
	await shot("p2_cockpit")
	var lum := _luma(Rect2(0.3, 0.72, 0.6, 0.25))
	var sky := _luma(Rect2(0.45, 0.25, 0.1, 0.1))
	print("VIEWTEST: cockpit brightness: dashboard area %.3f, windscreen %.3f" % [lum, sky])
	check("cockpit: the dashboard area is lit (not black) and darker than the view out of the windscreen", lum > 0.12 and lum < sky,
		"dashboard area %.3f, windscreen %.3f" % [lum, sky])
	m.cab_light.visible = false
	await _frames(3)
	var lum_off := _luma(Rect2(0.3, 0.72, 0.6, 0.25))
	m.cab_light.visible = true
	check("cab fill light brightens the interior (without it %.3f)" % lum_off, lum > lum_off + 0.02, "with %.3f, without %.3f" % [lum, lum_off])
	for yaw_shot in [["p2_mirror_driver", 0.95], ["p2_mirror_passenger", -1.25]]:
		cam.look_yaw = yaw_shot[1]
		cam._idle = 0.0
		await _frames(2)
		await shot(yaw_shot[0])
	cam.look_yaw = 0.0
	# steering wheel turned left by ~90° (road wheels ~5°): the rim turns anticlockwise for the driver
	var sw := m.steering_wheel
	var s := (m as MercedesModel).cab_scale if m is MercedesModel and m.model == MercedesModel.MODEL_NAME else m.scale
	var top0 := inv * (sw.global_transform * Vector3(0.0, 0.3 / s, 0.0))
	truck.steer_input = 0.28
	await _seconds(2.0)
	var top1 := truck.global_transform.affine_inverse() * (sw.global_transform * Vector3(0.0, 0.3 / s, 0.0))
	check("steering left turns the steering wheel anticlockwise (top of the rim moves to the driver's left, +X)", top1.x > top0.x + 0.1,
		"road wheels %.1f°, steering wheel %.0f°; top of rim x %.2f -> %.2f m" % [rad_to_deg(truck.steer_angle), rad_to_deg(truck.steer_angle) * truck.config.steering_ratio, top0.x, top1.x])
	var c2 := _doc_cam(eye + Vector3(-0.05, 0.0, 0.05), swp, 45.0)
	await shot("p2_steering_wheel_left")
	c2.queue_free()
	cam.make_current()
	truck.steer_input = 0.0
	await _seconds(2.0)
	main.ui_layer.visible = true
	await _frames(3)
	await shot("p2_cockpit_ui")
	cam.set_mode(DrivingCamera.Mode.CHASE)
	await _frames(3)


# ------------------------------------------------------------------ cab textures V2

## Orange needle pixels in the live cluster viewport (the needles are drawn in 255/96/40).
func _needle_pixels(img: Image) -> int:
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			if c.r > 0.85 and c.g > 0.25 and c.g < 0.55 and c.b < 0.3:
				n += 1
	return n


## Cab with the Scania Cabin Textures V2: cockpit while driving (live cluster), close-ups of the
## cluster, GPS screen and control panel, the steering wheel turned, and the interior with the
## original and the V2 atlas from the same camera.
func test_cab_v2_views() -> void:
	var m: TruckModel = truck.model
	if m == null or not _has_scania_cab(m) or m.cabin_textures != "v2":
		return
	main.ui_layer.visible = false
	# driving at ~50 km/h in D, engine running
	truck.handbrake = false
	truck.place(truck.global_transform, 50.0 / 3.6)
	truck.drivetrain.start_engine(true)
	truck.drivetrain.set_selector("D", 50.0 / 3.6)
	truck.throttle_input = 0.35
	cam.set_mode(DrivingCamera.Mode.CABIN)
	cam.look_yaw = 0.0
	cam.look_pitch = 0.0
	cam._idle = 0.0
	await _seconds(1.0)
	await shot("v2_cockpit_driving")
	var cl := m.cluster
	var img := cl.get_texture().get_image()
	var needles := _needle_pixels(img) if img else 0
	print("VIEWTEST: cluster at %d km/h, gear %s, %.0f rpm" % [cl.speed_shown, cl.gear_shown, cl.rpm_shown])
	check("live cluster viewport draws (artwork + both needles) while driving", img != null and img.get_width() == 768 and needles > 150,
		"%s, %d orange needle pixels; shows %d km/h, gear %s, %.0f rpm (truck %.0f km/h)" % [img.get_size() if img else Vector2i.ZERO, needles,
			cl.speed_shown, cl.gear_shown, cl.rpm_shown, truck.speed_kmh()])
	if img:
		img.save_png(shots.path_join("v2_cluster_viewport.png")) if shots != "" else null
	# the cluster, the GPS screen and the control panel are inside the cabin camera's view
	var cam3d := get_viewport().get_camera_3d()
	var vp := get_viewport().get_visible_rect().size
	var inview := ""
	var all_in := true
	for pn in ["cuadro", "gps", "mandos"]:
		var c3 := TruckModel.mesh_aabb(m.panel(pn)).get_center()
		var sp := cam3d.unproject_position(c3)
		var ok := not cam3d.is_position_behind(c3) and Rect2(Vector2.ZERO, vp).has_point(sp)
		all_in = all_in and ok
		inview += "%s at (%.0f %%, %.0f %%); " % [pn, sp.x / vp.x * 100.0, sp.y / vp.y * 100.0]
	check("cabin camera (driver's eye) sees the cluster, the GPS screen and the control panel", all_in, inview)
	truck.throttle_input = 0.0
	truck.brake_input = 1.0
	await _seconds(3.0)
	truck.brake_input = 0.0
	truck.handbrake = true
	var inv := truck.global_transform.affine_inverse()
	var eye := m.cabin_eye
	for sdef in [["v2_cluster", "cuadro", 26.0], ["v2_gps_screen", "gps", 26.0], ["v2_control_panel", "mandos", 26.0]]:
		var target := inv * TruckModel.mesh_aabb(m.panel(sdef[1])).get_center()
		# from the driver's eye, moved half-way to the panel (and past the steering wheel rim for the cluster)
		var from := eye.lerp(target, 0.45)
		var c := _doc_cam(from, target, sdef[2])
		await shot(sdef[0])
		c.queue_free()
	var dash := inv * TruckModel.mesh_aabb(m.interior_part("salpicadero"))
	var c_dash := _doc_cam(eye + Vector3(-0.25, -0.05, 0.05), dash.get_center() + Vector3(0.0, 0.08, 0.0), 70.0)
	await shot("v2_dashboard")
	c_dash.queue_free()
	# same camera, original atlas vs V2 atlas
	var c_int := _doc_cam(Vector3(-0.2, 2.6, 0.45), Vector3(0.1, 2.0, 2.0), 85.0)
	m.set_cabin_textures("original", truck)
	await _frames(3)
	await shot("v2_interior_compare_original")
	var lum_o := _luma(Rect2(0.0, 0.5, 1.0, 0.5))
	m.set_cabin_textures("v2", truck)
	await _frames(3)
	await shot("v2_interior_compare_v2")
	var lum_v := _luma(Rect2(0.0, 0.5, 1.0, 0.5))
	check("switching cab textures at run time: V2 interior is a little darker than the original (restrained dark tint), panels back",
		lum_v < lum_o and lum_v > lum_o * 0.6 and m.panel("cuadro").visible,
		"lower half brightness: original %.3f, V2 %.3f" % [lum_o, lum_v])
	c_int.queue_free()
	cam.make_current()
	# steering wheel turned (left, ~1/4 turn) seen from the driver
	truck.steer_input = 0.28
	await _seconds(2.0)
	await shot("v2_cockpit_steering_left")
	truck.steer_input = 0.0
	await _seconds(2.0)
	await shot("v2_cockpit")
	main.ui_layer.visible = true
	await _frames(3)
	await shot("v2_cockpit_ui")
	cam.set_mode(DrivingCamera.Mode.CHASE)
	await _frames(3)
