## (phase E, 15 Dec 2026) The inspection pit prototype, tested on its own before the workshop is
## built: the test track is replaced by a level concrete floor with the pit in it, and the truck
## drives over it with the real vehicle physics (TruckVehicle, unchanged):
##   - straight in on the pit's line, 0.30 m and 0.60 m off it (steering held straight: the funnel
##     and the guide kerbs must bring it in), and 0.60 m off with a driver who steers back;
##   - in reverse;
##   - through at 10 km/h;
##   - stopped over the pit.
## Each tick: every wheel ray on the ground, no tyre over the open pit, the body level, no hard
## hits. Run: godot --headless --path . --fixed-fps 60 res://scenes/driving.tscn -- --pittest
## (add --shots=<absolute dir> with a display for pictures).
class_name PitTest
extends Node

const RUN_FROM := -30.0 ## the truck starts here (z) and drives along +Z through the pit
const FLOOR_HALF_W := 9.0
const FLOOR_HALF_L := 45.0

var main: Node3D
var truck: TruckVehicle
var fails := 0
var checks := 0
var shots := ""
var results := {}
var tyres := [] ## per wheel: [TruckWheel, x inner (truck frame, signed), x outer, z min, z max]


func run(p_main: Node3D) -> void:
	main = p_main
	truck = main.truck
	main.input.set_physics_process(false) # the test drives the truck's inputs directly
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.trim_prefix("--shots=")
			DirAccess.make_dir_recursive_absolute(shots)
	_build_floor()
	await _ticks(2)
	_measure_tyres()
	await _case("perfect alignment", 0.0, 6.0, false, false)
	await _case("0.30 m off the line, steering straight", 0.30, 6.0, false, false)
	await _case("0.60 m off the line, steering straight", 0.60, 6.0, false, false)
	await _case("0.60 m off the line, driver steers back", 0.60, 6.0, true, false)
	await _case("-0.60 m (other side), steering straight", -0.60, 6.0, false, false)
	await _case("reverse entry, 0.30 m off", 0.30, 4.0, false, true)
	await _case("through at 10 km/h", 0.0, 10.0, false, false)
	await _case("through at 10 km/h, 0.30 m off", 0.30, 10.0, false, false)
	await _stop_on_pit()
	print("PITTEST: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	main.sound._exit_tree()
	OS.delay_msec(300)
	await _ticks(2)
	get_tree().quit(0 if fails == 0 else 1)


func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		fails += 1
	print("PITTEST: %s %s  [%s]" % ["OK  " if ok else "FAIL", label, detail])


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## The test track goes; a concrete floor 18 × 90 m with the pit in its middle comes instead (a
## catch plane 6 m below, out of sight).
func _build_floor() -> void:
	var track := main.get_node_or_null("TestTrack")
	if track:
		track.free()
	var root := Node3D.new()
	root.name = "PitPrototype"
	main.add_child(root)
	var m := WorkshopMaterials.new()
	var kit := WorkshopKit.new()
	WorkshopPit.floor_with_pit(kit, m, Transform3D.IDENTITY, Rect2(-FLOOR_HALF_W, -FLOOR_HALF_L, FLOOR_HALF_W * 2.0, FLOOR_HALF_L * 2.0), 0.0, 0.0, "floor")
	WorkshopPit.build(kit, m, Transform3D.IDENTITY, "pit", "pit_detail")
	kit.collider(1, Vector3(400, 1, 400), Vector3(0, -6.5, 0))
	kit.flush(root)
	print("PITTEST: prototype built: %s" % kit.stats)


## Each tyre's extent across and along the truck (truck frame), from its meshes.
func _measure_tyres() -> void:
	var inv := truck.global_transform.affine_inverse()
	for w: TruckWheel in truck.wheels:
		var bb := TruckModel.mesh_aabb(w.node)
		var lo := Vector3(INF, INF, INF)
		var hi := -lo
		for k in 8:
			var p := inv * bb.get_endpoint(k)
			lo = lo.min(p)
			hi = hi.max(p)
		var inner := lo.x if w.is_left else hi.x
		var outer := hi.x if w.is_left else lo.x
		tyres.append([w, inner, outer, lo.z, hi.z])
		print("PITTEST: tyre %s: across %.3f .. %.3f m, along %.2f .. %.2f m" % [w.name, inner, outer, lo.z, hi.z])
	var rear_in := INF
	var front_in := INF
	var out_max := 0.0
	for t in tyres:
		var w: TruckWheel = t[0]
		if w.is_front:
			front_in = minf(front_in, absf(float(t[1])))
		else:
			rear_in = minf(rear_in, absf(float(t[1])))
		out_max = maxf(out_max, absf(float(t[2])))
	results["tyres"] = {"rear_inner": rear_in, "front_inner": front_in, "outer": out_max}
	check("prototype dimensions: pit %.2f m, kerbs ±%.2f m; tyres inner faces %.2f m (rear) / %.2f m (front), outer %.2f m: %.2f m to spare over the pit, %.2f m to the kerbs" % [
		WorkshopPit.HALF_W * 2.0, WorkshopPit.KERB_IN, rear_in, front_in, out_max, rear_in - WorkshopPit.HALF_W, WorkshopPit.KERB_IN - out_max],
		rear_in - WorkshopPit.HALF_W > 0.15 and WorkshopPit.KERB_IN - out_max > 0.03 and is_equal_approx(WorkshopPit.HALF_W * 2.0, 0.70) and is_equal_approx(WorkshopPit.KERB_IN, 1.30))


func _place(x: float, z: float) -> void:
	truck.place(Transform3D(Basis(), Vector3(x, 0.0, z)))
	var d := truck.drivetrain
	d.stop_engine()
	d.manual = false
	d.selector = "N"
	d.gear = 0
	d.shifting = false
	d.rpm = 0.0
	truck.handbrake = true


## One run over the pit. off: start this far off the pit's line (+ = to the truck's left);
## kmh: target speed; steer_back: a driver who steers onto the line; reverse: backwards, from the far end.
func _case(label: String, off: float, kmh: float, steer_back: bool, reverse: bool) -> void:
	var start := -RUN_FROM if reverse else RUN_FROM
	_place(off, start)
	await _ticks(30)
	truck.drivetrain.start_engine(true)
	truck.drivetrain.set_selector("R" if reverse else "D", 0.0)
	truck.handbrake = false
	var st := {"lost": 0, "lost_where": "", "over_pit": 0, "over_where": "", "min_clear": INF, "max_lat_in": 0.0,
		"tilt": 0.0, "max_comp": -1.0, "bump": 0, "vy": 0.0, "kerb_hits": 0, "stuck": false, "ticks": 0, "max_kmh": 0.0, "lat_exit": 0.0}
	var t := 0
	var hl := WorkshopPit.half_len()
	var shot_done := false
	var end_z := RUN_FROM if reverse else -RUN_FROM
	var dir := -1.0 if reverse else 1.0
	var last_z := truck.global_position.z
	var still := 0
	while t < 60 * 90:
		var v := absf(truck.speed_kmh())
		# speed: a light throttle up to the target, the brake above it
		truck.throttle_input = clampf((kmh - v) * 0.1, 0.0, 0.6) # (a driver presses on when the kerb rubs)
		truck.brake_input = clampf((v - kmh - 1.0) * 0.2, 0.0, 0.6)
		var b := truck.global_transform.basis
		var yaw := atan2(b.z.x, b.z.z) # + = nose to the left (+X)
		var x := truck.global_position.x
		if steer_back:
			# a driver lines the cab up with the pit before the funnel (aims at the line 12 m ahead)
			truck.steer_input = clampf(-(x * 0.9 + yaw * 6.0), -0.6, 0.6)
		else:
			truck.steer_input = 0.0
		await get_tree().physics_frame
		t += 1
		var pz := truck.global_position.z
		st["ticks"] = t
		st["max_kmh"] = maxf(st["max_kmh"], v)
		# every wheel ray on the ground (after the first second)
		if t > 60:
			for w in truck.wheels:
				if not w.contact:
					st["lost"] += 1
					st["lost_where"] = "%s at z %.1f" % [w.name, pz]
				st["max_comp"] = maxf(st["max_comp"], w.compression)
				if w.compression >= truck.config.travel_up - 0.001:
					st["bump"] += 1
		# no tyre over the open pit (its inner face, front and back of the tyre)
		var clear := _pit_clearance()
		if clear[1]:
			st["min_clear"] = minf(st["min_clear"], clear[0])
			if clear[0] < 0.0:
				st["over_pit"] += 1
				st["over_where"] = "z %.1f, %.2f m in" % [pz, -clear[0]]
		# off the line while between the kerbs
		if absf(pz) < hl:
			st["max_lat_in"] = maxf(st["max_lat_in"], absf(x))
		st["tilt"] = maxf(st["tilt"], rad_to_deg(acos(clampf(b.y.dot(Vector3.UP), -1.0, 1.0))))
		st["vy"] = maxf(st["vy"], absf(truck.linear_velocity.y))
		if not shot_done and shots != "" and absf(pz) < 1.0:
			shot_done = true
			await _shot(label)
		if (pz - end_z) * dir > 0.0:
			st["lat_exit"] = x
			break
		# stuck: no progress for 6 s with the throttle on
		if absf(pz - last_z) < 0.01:
			still += 1
			if still > 360:
				st["stuck"] = true
				break
		else:
			still = 0
		last_z = pz
	truck.throttle_input = 0.0
	truck.brake_input = 1.0
	truck.steer_input = 0.0
	await _ticks(90)
	truck.brake_input = 0.0
	results[label] = st
	var ok: bool = not st["stuck"] and st["lost"] == 0 and st["over_pit"] == 0 and st["tilt"] < 2.5 and st["bump"] == 0 and st["vy"] < 0.4
	check("%s: through the pit at up to %.1f km/h" % [label, st["max_kmh"]], ok,
		"wheel ray off the ground %d ticks %s; tyre over the pit %d ticks %s; nearest tyre %.2f m from the pit's edge; up to %.2f m off the line between the kerbs; body tilt up to %.2f°; vertical speed up to %.2f m/s; bump stop %d; %s" % [
			st["lost"], st["lost_where"], st["over_pit"], st["over_where"], st["min_clear"], st["max_lat_in"], st["tilt"], st["vy"], st["bump"], "STUCK" if st["stuck"] else "through in %.1f s" % (st["ticks"] / 60.0)])


## [smallest distance of a tyre's inner face from the open pit (m, < 0 = over it), whether any tyre
## was beside the pit at all].
func _pit_clearance() -> Array:
	var xf := truck.global_transform
	var best := INF
	var any := false
	var hl := WorkshopPit.half_len()
	for tdat in tyres:
		var w: TruckWheel = tdat[0]
		var inner: float = tdat[1]
		for zz: float in [float(tdat[3]), float(tdat[4]), (float(tdat[3]) + float(tdat[4])) * 0.5]:
			var p := xf * Vector3(inner, 0.2, zz)
			if absf(p.z) > hl: # only beside the trench (its full length, grates included)
				continue
			any = true
			best = minf(best, absf(p.x) - WorkshopPit.HALF_W)
	return [best, any]


## Drives in, stops with both axles over the pit: the truck settles level on all four wheels.
func _stop_on_pit() -> void:
	_place(0.0, RUN_FROM)
	await _ticks(30)
	truck.drivetrain.start_engine(true)
	truck.drivetrain.set_selector("D", 0.0)
	truck.handbrake = false
	var t := 0
	# the axles' middle over the pit's middle: the truck origin 1.82 - 0.95 = 0.87 m past it
	var stop_z := (truck.config.wheelbase * 0.5 - truck.config.front_axle_z)
	while truck.global_position.z < stop_z - 2.5 and t < 60 * 60:
		var v := absf(truck.speed_kmh())
		truck.throttle_input = clampf((5.0 - v) * 0.08, 0.0, 0.35)
		await get_tree().physics_frame
		t += 1
	truck.throttle_input = 0.0
	truck.brake_input = 0.8
	await _ticks(180)
	truck.handbrake = true
	truck.drivetrain.set_selector("N", 0.0)
	truck.brake_input = 0.0
	await _ticks(120)
	var comp := []
	var all_on := true
	for w in truck.wheels:
		comp.append("%s %.3f" % [w.name, w.compression])
		all_on = all_on and w.contact
	var b := truck.global_transform.basis
	var tilt := rad_to_deg(acos(clampf(b.y.dot(Vector3.UP), -1.0, 1.0)))
	var front := truck.global_transform * Vector3(0, 0, truck.config.front_axle_z)
	var rear := truck.global_transform * Vector3(0, 0, truck.config.front_axle_z - truck.config.wheelbase)
	var over := absf(front.z) < WorkshopPit.OPEN * 0.5 and absf(rear.z) < WorkshopPit.OPEN * 0.5
	if shots != "":
		await _shot("stopped over the pit")
	check("stopped over the pit: both axles over its open part, all four wheels on the floor, level, at rest", all_on and over and tilt < 0.6 and absf(truck.speed_kmh()) < 0.2,
		"front axle z %.2f, rear axle z %.2f; tilt %.2f°; %.2f km/h; compression %s" % [front.z, rear.z, tilt, truck.speed_kmh(), ", ".join(comp)])


var _cam: Camera3D
var _shot_n := 0
func _shot(label: String) -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_cam.fov = 60.0
		main.add_child(_cam)
	var p := truck.global_position
	var views := [[p + Vector3(7.0, 4.5, 7.0), p + Vector3(0, 0.5, 0)], [p + Vector3(3.2, 0.9, -1.3), p + Vector3(0.6, 0.2, -2.7)], [Vector3(0, 0.25, p.z - 9.0), Vector3(0, -1.0, p.z)]]
	var was: Camera3D = get_viewport().get_camera_3d()
	_cam.current = true
	for k in views.size():
		_cam.look_at_from_position(views[k][0], views[k][1])
		for i in 3:
			await get_tree().process_frame
		_shot_n += 1
		get_viewport().get_texture().get_image().save_jpg(shots.path_join("pit_%02d_%s_%d.jpg" % [_shot_n, label.replace(" ", "_").replace(",", "").replace(".", ""), k]), 0.85)
	if was:
		was.current = true
