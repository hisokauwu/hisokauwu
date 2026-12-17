## Scripted physics checks for the driving scene. Prints "DRIVETEST: OK|FAIL <check> [detail]"
## lines and a final PASS/FAIL, then quits with exit code 0 (pass) or 1 (fail).
class_name DriveTest
extends Node

var main: Node3D
var truck: TruckVehicle
var fails := 0
var checks := 0
var last_axle_slip := 0.0 ## largest slip of a single rear axle in the last grip_run (6x4: includes the tandem's scrub)


func run(p_main: Node3D) -> void:
	main = p_main
	truck = main.truck
	main.input.set_physics_process(false) # the tests drive the truck's inputs directly
	await _ticks(2)
	_apply_whatif()
	if "--powertest" in OS.get_cmdline_user_args(): # phase C: engines, gearboxes, limiter
		var pt := PowertrainTest.new(self)
		await pt.run()
		main.sound._exit_tree()
		OS.delay_msec(300)
		await _ticks(2)
		get_tree().quit(0 if pt.fails == 0 else 1)
		return
	if "--measure" in OS.get_cmdline_user_args():
		await measure_physics()
		main.sound._exit_tree()
		OS.delay_msec(300)
		await _ticks(2)
		get_tree().quit(0)
		return
	var only := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--dtonly="):
			only = a.trim_prefix("--dtonly=") # development: run just these checks
	if only != "":
		for m in only.split(","):
			await call(m)
	else:
		await _run_all()
	print("DRIVETEST: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	main.sound._exit_tree()
	OS.delay_msec(300) # let the (real-time) audio thread release the stopped playbacks
	await _ticks(2)
	get_tree().quit(0 if fails == 0 else 1)


func _run_all() -> void:
	await test_scania_model()
	await test_truck_pbr()
	await test_settle_flat()
	await test_drop()
	await test_coast_straight()
	await test_steer_standstill()
	await test_cab_live()
	await test_turn_radius()
	await test_lane_change()
	await test_grip()
	await test_steering_speeds()
	await test_steering_input_path()
	await test_visual_steering()
	await test_touch_wheel_lock()
	await test_wheels()
	await test_bumps()
	await test_hill_park()
	await test_creep_and_idle()
	await test_acceleration_and_limiter()
	await test_throttle_levels()
	await test_braking()
	await test_reverse()
	await test_reverse_while_moving()
	await test_hill_start()
	await test_manual()
	await test_engine_off()
	await test_audio()
	await test_control_layout()
	await test_steering_sensitivity()
	await test_steering_modes_and_pedals()
	await test_language()
	await test_handling()
	await test_steering_progressive()
	await test_cost()



## The truck's PBR values (9 Dec 2026, TruckPbr): glossy cab paint, real chrome, clear glass on
## the live model; the lamps HDR-bright (what the bloom picks up). Physics untouched (mass, wheels).
func test_truck_pbr() -> void:
	var got := {}
	for mi: MeshInstance3D in main.truck.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for k in mi.mesh.get_surface_count():
			var m := mi.get_active_material(k) as BaseMaterial3D
			if m != null and TruckPbr.FIX.has(m.resource_name):
				got[m.resource_name] = [snappedf(m.roughness, 0.01), snappedf(m.metallic, 0.01)]
	var ok := got.size() >= 4
	for n in got:
		ok = ok and is_equal_approx(got[n][0], float(TruckPbr.FIX[n]["roughness"]))
	if got.has("Chrome"):
		ok = ok and got["Chrome"][1] == 1.0
	var lamps := 0
	for mi: MeshInstance3D in main.lights.find_children("*", "MeshInstance3D", true, false):
		var lm := mi.mesh.surface_get_material(0) as StandardMaterial3D
		if lm != null and lm.has_meta("hdr_lamp") and lm.albedo_color.r > 1.5:
			lamps += 1
	check("truck materials: glossy cab paint, chrome metallic, clear glass and windows (runtime values only); lamps HDR-bright for the bloom",
		ok and lamps >= 6, "[roughness, metallic] %s; HDR lamps %d" % [got, lamps])

# ------------------------------------------------------------------ helpers

func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _seconds(s: float) -> void:
	await _ticks(int(ceil(s * Engine.physics_ticks_per_second)))


func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		fails += 1
	print("DRIVETEST: %s %s  [%s]" % ["OK  " if ok else "FAIL", label, detail])


func place(pos: Vector3, yaw := 0.0) -> void:
	truck.place(Transform3D(Basis(Vector3.UP, yaw), pos))
	var d := truck.drivetrain
	d.stop_engine()
	d.manual = false
	d.selector = "N"
	d.gear = 0
	d.shifting = false
	d.rpm = 0.0
	truck.handbrake = true


func drive_off() -> void:
	truck.drivetrain.start_engine(true)
	truck.drivetrain.set_selector("D", 0.0)
	truck.handbrake = false


func place_on_hill(z := 40.0) -> void:
	var grade := TestTrack.HILL_GRADE
	var y := (z - TestTrack.HILL_START_Z) * grade
	place(Vector3.ZERO)
	truck.place(Transform3D(Basis(Vector3.RIGHT, -atan(grade)), Vector3(TestTrack.HILL_X, y, z)))


func tilt_deg() -> Vector2:
	var b := truck.global_transform.basis
	return Vector2(rad_to_deg(asin(clampf(b.z.y, -1.0, 1.0))), rad_to_deg(asin(clampf(b.x.y, -1.0, 1.0))))


# ------------------------------------------------------------------ M1: suspension

func test_settle_flat() -> void:
	place(Vector3(0.0, 0.0, 0.0))
	await _seconds(4.0)
	var t := tilt_deg()
	var loads := PackedStringArray()
	for w in truck.wheels:
		loads.append("%s %.0f N (c %.3f)" % [w.name, w.load_n, w.compression])
	print("DRIVETEST: info wheel loads: ", ", ".join(loads))
	check("rests on flat ground", truck.linear_velocity.length() < 0.02 and truck.angular_velocity.length() < 0.01,
		"v %.4f m/s, w %.4f rad/s" % [truck.linear_velocity.length(), truck.angular_velocity.length()])
	check("ride height = model height", absf(truck.global_position.y) < 0.03, "y %.4f m" % truck.global_position.y)
	check("level at rest", absf(t.x) < 0.3 and absf(t.y) < 0.3, "pitch %.2f°, roll %.2f°" % [t.x, t.y])
	check("no drift at rest", Vector2(truck.global_position.x, truck.global_position.z).length() < 0.02,
		"xz %.4f m" % Vector2(truck.global_position.x, truck.global_position.z).length())


func test_drop() -> void:
	place(Vector3(0.0, 0.5, 0.0))
	var min_y := 10.0
	var max_after := -10.0
	for i in int(4.0 * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		min_y = minf(min_y, truck.global_position.y)
		if i > Engine.physics_ticks_per_second * 1.5:
			max_after = maxf(max_after, absf(truck.global_position.y))
	check("drop from 0.5 m settles", truck.linear_velocity.length() < 0.03 and max_after < 0.05,
		"lowest y %.3f, |y| after 1.5 s <= %.3f, v %.4f" % [min_y, max_after, truck.linear_velocity.length()])
	check("drop does not bottom the chassis", min_y > -config_travel(), "lowest y %.3f" % min_y)


func config_travel() -> float:
	return truck.config.travel_up + 0.05


# ------------------------------------------------------------------ M2: tyres, steering, wheels

func yaw_deg() -> float:
	var z := truck.global_transform.basis.z
	return rad_to_deg(atan2(z.x, z.z))


func test_coast_straight() -> void:
	place(Vector3(0.0, 0.0, 0.0))
	truck.place(truck.global_transform, 15.0)
	await _seconds(5.0)
	var v := truck.speed_kmh() / 3.6
	var decel := (15.0 - v) / 5.0
	var w: TruckWheel = truck.wheels[0]
	check("coasts straight", absf(yaw_deg()) < 0.5 and absf(truck.global_position.x) < 0.1,
		"yaw %.3f°, x %.3f m after %.1f m" % [yaw_deg(), truck.global_position.x, truck.global_position.z])
	check("coast-down from rolling resistance + drag is plausible", decel > 0.05 and decel < 0.4,
		"%.3f m/s² (15 -> %.2f m/s)" % [decel, v])
	check("wheels roll with the ground", absf(w.omega * w.radius - v) < 0.05 * v,
		"wheel %.2f m/s vs truck %.2f m/s" % [w.omega * w.radius, v])
	check("wheels visibly turn", absf(w.spin) > 0.0 and w.node.transform.basis != w.base.basis, "spin %.2f rad" % w.spin)


func test_steer_standstill() -> void:
	place(Vector3(0.0, 0.0, 0.0))
	truck.steer_input = 1.0
	await _seconds(2.0)
	var fl: TruckWheel = truck.wheels[0]
	var fr: TruckWheel = truck.wheels[1]
	var sw := truck.steering_wheel
	var sw_angle := 0.0
	if sw:
		var d: Basis = truck._steering_wheel_base.basis.inverse() * sw.transform.basis
		sw_angle = rad_to_deg(d.get_euler().z)
	check("full lock reaches max angle", absf(rad_to_deg(truck.steer_angle) - truck.config.max_steer_deg) < 0.5,
		"centre %.1f°" % rad_to_deg(truck.steer_angle))
	check("Ackermann: inner (left) wheel turns more", rad_to_deg(fl.steer) > rad_to_deg(fr.steer) + 2.0,
		"left %.1f°, right %.1f°" % [rad_to_deg(fl.steer), rad_to_deg(fr.steer)])
	var expect := wrapf(-rad_to_deg(truck.steer_angle) * truck.config.steering_ratio, -180.0, 180.0)
	# Scania model: its steering wheel is part of the single cab-interior mesh (no node of its own),
	# so there is nothing to turn; the check then confirms exactly that. Tractor unit: as before.
	if _no_cab_wheel():
		check("cabin steering wheel: the Scania model has no separate steering-wheel node (not animated)", truck.steering_wheel == null,
			"model %s" % truck.model.model)
	else:
		check("steering wheel turns with the road wheels (%.0f:1)" % truck.config.steering_ratio, sw != null and absf(wrapf(sw_angle - expect, -180.0, 180.0)) < 1.0,
			"steering wheel %.0f° (mod 360), expected %.0f° = -%.0f° x %.0f" % [sw_angle, expect, rad_to_deg(truck.steer_angle), truck.config.steering_ratio])
	check("steering at standstill does not move the truck", truck.global_position.length() < 0.05,
		"moved %.3f m" % truck.global_position.length())
	truck.steer_input = 0.0
	await _seconds(1.5)
	check("steering returns to centre", absf(truck.steer_angle) < 0.001, "%.3f°" % rad_to_deg(truck.steer_angle))


func test_turn_radius() -> void:
	place(Vector3(0.0, 0.0, 0.0))
	truck.place(truck.global_transform, 4.0)
	truck.steer_input = 0.5
	await _seconds(3.0)
	var v := truck.linear_velocity.length()
	var yaw_rate := truck.angular_velocity.y
	var r_meas := v / maxf(absf(yaw_rate), 0.0001)
	var r_geo := truck.wheelbase / tan(absf(truck.steer_angle))
	check("positive steer turns left", yaw_rate > 0.0 and truck.global_position.x > 0.5,
		"yaw rate %.3f rad/s, x %.2f m" % [yaw_rate, truck.global_position.x])
	check("low-speed turn radius matches steering geometry", absf(r_meas - r_geo) / r_geo < 0.15,
		"measured %.1f m, geometry %.1f m (rear axle), %.1f km/h" % [r_meas, r_geo, v * 3.6])
	truck.steer_input = 0.0


func test_lane_change() -> void:
	place(Vector3(0.0, 0.0, -50.0))
	truck.place(truck.global_transform, 22.0)
	var max_roll := 0.0
	var schedule := [[0.0, 0.0], [0.5, 1.0], [1.5, -1.0], [2.5, 0.0]]
	var t := 0.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	while t < 7.0:
		for s in schedule:
			if t >= s[0]:
				truck.steer_input = s[1]
		await get_tree().physics_frame
		t += dt
		max_roll = maxf(max_roll, absf(tilt_deg().y))
	var up_y := truck.global_transform.basis.y.y
	check("80 km/h lane change stays upright", up_y > 0.97 and max_roll < 8.0,
		"max roll %.2f°, final up.y %.3f" % [max_roll, up_y])
	check("settles after the lane change", absf(truck.angular_velocity.y) < 0.03,
		"yaw rate %.3f rad/s, speed %.1f km/h" % [truck.angular_velocity.y, truck.speed_kmh()])


## Body side-slip angle (deg): angle between the truck's heading and its direction of travel.
func side_slip_deg() -> float:
	var b := truck.global_transform.basis
	var v := truck.linear_velocity
	var vx := v.dot(b.z)
	if absf(vx) < 0.5:
		return 0.0
	return rad_to_deg(atan2(v.dot(b.x), absf(vx)))


## Run a scenario from a rolling start; returns [max |side slip| deg, max rear-tyre slip angle deg,
## final yaw rate, final speed km/h]. inputs: Array of [t, steer, throttle, brake].
func grip_run(speed_kmh: float, inputs: Array, duration: float, drive := false) -> Array:
	place(Vector3(-150.0, 0.0, -150.0))
	if drive:
		drive_off()
	truck.place(truck.global_transform, speed_kmh / 3.6)
	var t := 0.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	var max_beta := 0.0
	var max_rear := 0.0
	var max_axle := 0.0
	while t < duration:
		for s in inputs:
			if t >= s[0]:
				truck.steer_input = s[1]
				truck.throttle_input = s[2]
				truck.brake_input = s[3]
		await get_tree().physics_frame
		t += dt
		max_beta = maxf(max_beta, absf(side_slip_deg()))
		# rear slip: at the middle of a 6x4 tandem (the tandem's own scrub is geometry, see
		# TruckVehicle.rear_slip_deg); per axle as info
		max_rear = maxf(max_rear, truck.rear_slip_deg())
		for v: float in truck.rear_axle_slips_deg().values():
			max_axle = maxf(max_axle, absf(v))
	last_axle_slip = max_axle
	var res := [max_beta, max_rear, truck.angular_velocity.y, truck.speed_kmh()]
	truck.steer_input = 0.0
	truck.throttle_input = 0.0
	truck.brake_input = 0.0
	return res


## Tyre grip and stability: the truck follows the steering without the rear sliding out, also
## while braking or accelerating in a turn (combined grip + ABS + ASR).
func test_grip() -> void:
	var r: Array = await grip_run(40.0, [[0.0, 1.0, 0.0, 0.0]], 5.0)
	check("40 km/h full steer: rear tyres grip", r[1] < 4.0, "rear slip angle %.2f° (each rear axle up to %.2f° with the tandem's scrub), side slip %.2f°, %.1f km/h" % [r[1], last_axle_slip, r[0], r[3]])
	# Phase F correction round (approved by the owner: "do not artificially lock the steering angle at
	# high speeds"): the last 30 % of the touch wheel now goes past the old 0.66 g stability limit, up
	# to 8° more (steer_overlimit_deg), so full input reaches the tyres' grip peak instead of stopping
	# below it. These checks fed a constant full input (±1.0, a full-lock manoeuvre), which now uses
	# the tyres' whole grip: the limits below allow that grip (was: rear slip < 3°) but still no spin.
	# (Third correction round: the base range now reaches 0.8 g and the extra is +4° from 80 % of the
	#  input, see vehicle_config steer_overlimit_*; the limits below are unchanged.)
	r = await grip_run(80.0, [[0.0, 0.0, 0.0, 0.0], [0.5, 1.0, 0.0, 0.0], [1.5, -1.0, 0.0, 0.0], [2.5, 0.0, 0.0, 0.0]], 6.0)
	check("80 km/h full-lock lane change: no spin, rear slip < 6°, settles", r[0] < 4.0 and r[1] < 6.0 and absf(r[2]) < 0.03, "side slip %.2f°, rear slip angle %.2f°, yaw rate %.3f" % [r[0], r[1], r[2]])
	r = await grip_run(20.0, [[0.0, 1.0, 1.0, 0.0]], 5.0, true)
	check("full throttle at full lock: rear does not break away", r[1] < 7.0, "rear slip angle %.2f° (was 11° before the grip fix)" % r[1])
	r = await grip_run(50.0, [[0.0, 0.6, 0.0, 0.0], [1.5, 0.6, 0.0, 1.0]], 5.0)
	check("full braking in a 50 km/h turn: no spin", r[1] < 6.0 and absf(r[3]) < 1.0, "rear slip angle %.2f° (was 79°: the truck spun), stopped at %.1f km/h" % [r[1], r[3]])
	r = await grip_run(60.0, [[0.0, 1.0, 0.0, 0.0], [2.0, 0.0, 0.0, 0.0]], 5.0)
	check("60 km/h full-input turn, then straight: settles without drift (rear slip < 6°, was < 3° before the correction round)", r[1] < 6.0 and absf(r[2]) < 0.02, "rear slip angle %.2f°, final yaw rate %.3f" % [r[1], r[2]])


## Front road-wheel yaw shown by the visual model (rad), read back from the wheel node.
func visual_steer(w: TruckWheel) -> float:
	var axle := (w.node.transform.basis * w.base.basis.inverse()) * Vector3.RIGHT
	return atan2(-axle.z, axle.x)


## Steady cornering from a rolling start (coasting). Returns a Dictionary with the centre
## steering angle, the steady yaw rate, lateral acceleration (g), path radius, roll, slip angles
## and the largest visual-vs-physics steering mismatch of the front wheels during the run.
func steer_run(speed_kmh: float, steer: float, duration := 5.0) -> Dictionary:
	place(Vector3(-400.0, 0.0, -400.0))
	truck.place(truck.global_transform, speed_kmh / 3.6)
	truck.steer_input = steer
	var dt := 1.0 / Engine.physics_ticks_per_second
	var t := 0.0
	var max_roll := 0.0
	var max_rear := 0.0
	var max_beta := 0.0
	var max_vis_err := 0.0
	var max_gain_err := 0.0
	var max_gain := 1.0
	var min_load := INF
	while t < duration:
		await get_tree().physics_frame
		t += dt
		max_roll = maxf(max_roll, absf(tilt_deg().y))
		max_beta = maxf(max_beta, absf(side_slip_deg()))
		for w in truck.wheels:
			if w.is_front:
				# the 3D wheel shows visual_steer, which is the physics angle x the display gain
				max_vis_err = maxf(max_vis_err, absf(visual_steer(w) - w.visual_steer))
				if absf(w.steer) > 0.002:
					var gain := w.visual_steer / w.steer
					max_gain = maxf(max_gain, gain)
					max_gain_err = maxf(max_gain_err, absf(gain - truck.visual_steer_gain(absf(truck.speed_kmh()))))
			if t > 0.5:
				min_load = minf(min_load, w.load_n if w.contact else 0.0)
		max_rear = maxf(max_rear, truck.rear_slip_deg()) # 6x4: at the middle of the tandem
	var v := truck.linear_velocity.length()
	var r := truck.angular_velocity.y
	var res := {
		"v_kmh": v * 3.6,
		"steer_deg": rad_to_deg(truck.steer_angle),
		"fl_deg": rad_to_deg(truck.wheels[0].steer),
		"fr_deg": rad_to_deg(truck.wheels[1].steer),
		"yaw_rate": r,
		"lat_g": v * absf(r) / 9.8,
		"radius": v / maxf(absf(r), 0.0001),
		"roll": max_roll,
		"rear_slip": max_rear,
		"side_slip": max_beta,
		"vis_err_deg": rad_to_deg(max_vis_err),
		"up_y": truck.global_transform.basis.y.y,
		"min_load": min_load,
		"max_gain": max_gain,
		"gain_err": max_gain_err,
	}
	truck.steer_input = 0.0
	return res


func _fmt(r: Dictionary) -> String:
	return "%.0f km/h: steer %.2f° (FL %.2f° FR %.2f°), yaw %.3f rad/s, lat %.2f g, R %.0f m, roll %.1f°, rear slip %.2f°, side slip %.2f°, visual err %.3f°, visual gain ≤ %.2f (err %.3f), min wheel load %.0f N" % [
		r.v_kmh, r.steer_deg, r.fl_deg, r.fr_deg, r.yaw_rate, r.lat_g, r.radius, r.roll, r.rear_slip, r.side_slip, r.vis_err_deg, r.max_gain, r.gain_err, r.min_load]


## Steering at low, medium and high speed: the road wheels visibly turn, the truck answers with a
## useful lateral acceleration (a highway curve of ~350 m at 90 km/h needs ~0.18 g), stays stable,
## and the visual front wheels always show the angle the tyre physics uses.
func test_steering_speeds() -> void:
	var cases := [[20.0, 1.0], [20.0, 0.2], [50.0, 1.0], [50.0, 0.2], [70.0, 1.0], [90.0, 1.0], [90.0, 0.2], [90.0, 0.05], [90.0, 1.0 / 3.0]]
	# physical steering angle (°) and yaw rate (rad/s) of each case before the display-only
	# visual gain and the 270° touch wheel (commit bafeb03, same deterministic run): must not change.
	# F4 (approved physics change): the road wheels now turn more slowly at speed, so full lock at
	# 50 / 70 / 90 km/h is reached later in the coasting run and settles 0.02–0.04° lower; those three
	# references are the new values (were 10.05° / 0.536, 5.09° / 0.369, 3.24° / 0.283), same tolerance.
	# Scania phase (approved steering rework + the Scania's measured geometry: wheelbase 3.642 m, front
	# track 2.049 m, rear 1.794 m): new references from the same deterministic run, same tolerance.
	# Full input: +0.03–0.14° (longer wheelbase, same lateral-g limit). Part inputs are lower by design
	# (linear response at speed instead of the 2.5 curve, progressive centre at low speed).
	# F4 values were: 35.00 / 0.771, 7.00 / 0.174, 10.014 / 0.5345, 3.11 / 0.189, 5.068 / 0.3681,
	# 3.229 / 0.2823, 1.23 / 0.122, 0.34 / 0.034.
	# Phase F: softer anti-roll bars (more body roll, a little less load transfer across the axle)
	# change the full-input values by up to +0.13° / -0.018 rad/s. Before Phase F: 20 km/h 35.00 / 0.7600,
	# 50 km/h 10.156 / 0.5318, 70 km/h 5.128 / 0.3661, 90 km/h 3.263 / 0.2805 (part inputs unchanged).
	# Phase F correction round: full input goes past the old 0.66 g limit (up to +8°), so the three
	# full-input references at speed are new (before: 50 km/h 10.290 / 0.5318, 70 km/h 5.152 / 0.3640,
	# 90 km/h 3.270 / 0.2781); part inputs (below 70 % of the wheel) are unchanged.
	# Phase F third correction round (cornering): the suspension load now acts along the road's normal
	# (the rolled body no longer pushes the truck outward) and the wheel's base range reaches 0.8 g
	# (was 0.66 g; over-limit from 0.8 of the input, up to +4°, was from 0.7 up to +8°). New references
	# from the same deterministic run; before: 20_1.00 35.00 / 0.7419, 50_1.00 27.174 / 0.8469,
	# 50_0.20 1.206 / 0.0733, 70_1.00 15.808 / 0.5665, 90_1.00 12.469 / 0.4228, 90_0.20 0.599 / 0.0597,
	# 90_0.05 0.149 / 0.0169 (20_0.20 unchanged). Full input now turns harder with less wheel angle
	# (the front tyres stay at their grip peak instead of passing it).
	# Mercedes 6x4 (17 Dec 2026, approved: "física de 3 ejes"): front axle to the middle of the tandem
	# 3.977 m (was 3.642), 9000 kg, tandem with compliance (tandem_scrub 0.3) and load equalising.
	# New references from the same deterministic run; the Scania references above stay for the
	# Scania models (visual_model = "scania_interior": 4x2 geometry, exactly the physics before).
	var reference_6x4 := {"20_1.00": [35.00, 0.6991], "20_0.20": [3.640, 0.0837], "50_1.00": [25.084, 0.8245], "50_0.20": [1.651, 0.0921],
		"70_1.00": [13.408, 0.5641], "90_1.00": [9.771, 0.4297], "90_0.20": [0.875, 0.0807], "90_0.05": [0.218, 0.0185]}
	var reference := {"20_1.00": [35.00, 0.7772], "20_0.20": [3.640, 0.0895], "50_1.00": [23.759, 0.8416], "50_0.20": [1.533, 0.0932],
		"70_1.00": [12.924, 0.5744], "90_1.00": [9.491, 0.4363], "90_0.20": [0.827, 0.0825], "90_0.05": [0.206, 0.0187]}
	if truck.config.rear_axles > 1:
		reference = reference_6x4
	var res := {}
	for c in cases:
		var r: Dictionary = await steer_run(c[0], c[1])
		var key := "%d_%.2f" % [int(c[0]), c[1]]
		res[key] = r
		if reference.has(key):
			var ref: Array = reference[key]
			check("steer %.2f at %d km/h: physical angle and yaw identical to before (%s)" % [c[1], int(c[0]), key],
				absf(r.steer_deg - ref[0]) < 0.006 and absf(r.yaw_rate - ref[1]) < 0.0006,
				"steer %.3f° (was %.2f°), yaw %.4f rad/s (was %.3f)" % [r.steer_deg, ref[0], r.yaw_rate, ref[1]])
		print("DRIVETEST: info steer %.2f -> %s" % [c[1], _fmt(r)])
		check("steer %.2f at %d km/h: visual front wheels = physics steer angle" % [c[1], int(c[0])],
			r.vis_err_deg < 0.05 and r.gain_err < 0.03 and r.max_gain <= TruckVehicle.MAX_VISUAL_STEER_GAIN and r.fl_deg > 0.0 and r.fr_deg > 0.0, _fmt(r))
		check("steer %.2f at %d km/h: stable (upright, rear grips, no spin)" % [c[1], int(c[0])],
			# (body side slip is only a stability measure at speed: in a tight low-speed turn the
			#  centre of mass, ahead of the rear axle, moves sideways by geometry)
			#  (correction round: full input reaches the grip peak, ~0.8 g: lat < 0.85 g, rear slip < 6°;
			#  were 0.75 g and 4°; a turn tighter than 20 m is the low-speed geometric case as well)
			#  (third correction round: without the false outward push of the rolled body the grip peak
			#  is ~0.86 g; the limit is now the tyres' friction coefficient, 0.9 g; was 0.85 g)
			r.up_y > 0.97 and r.roll < 8.0 and r.rear_slip < 6.0 and (r.side_slip < 4.0 or c[0] < 30.0 or r.radius < 20.0) and r.yaw_rate > 0.0
			and r.lat_g < 0.9 and r.min_load > 1000.0, _fmt(r))
	var low: Dictionary = res["20_1.00"]
	check("20 km/h full steer: full lock reached, tight turn", low.steer_deg > truck.config.max_steer_deg - 2.0 and low.radius < 15.0, _fmt(low))
	var mid: Dictionary = res["50_1.00"]
	# (third correction round: up to the tyres' friction, < 0.9 g; was < 0.75 g)
	check("50 km/h full steer: wheels clearly turned (≥ 8°), strong turn", mid.steer_deg > 8.0 and mid.lat_g > 0.5 and mid.lat_g < 0.9, _fmt(mid))
	var m70: Dictionary = res["70_1.00"]
	check("70 km/h full steer: wheels turned (≥ 4°), at most the grip peak (< 0.9 g; was < 0.85)", m70.steer_deg > 4.0 and m70.lat_g < 0.9, _fmt(m70))
	var hi: Dictionary = res["90_1.00"]
	check("90 km/h full steer: wheels turned (≥ 2.9°), firm turn, up to the grip peak (0.55–0.9 g; was 0.72, then 0.85)", hi.steer_deg > 2.9 and hi.lat_g > 0.55 and hi.lat_g < 0.9, _fmt(hi))
	# Scania phase: progressive steering. Input 0.2 is 54° of the 270° touch wheel (these bands were
	# set for the old 450° wheel and the 2.5 response curve: ≥ 0.15 g and 0.2–0.5 g).
	var mid_part: Dictionary = res["50_0.20"]
	check("50 km/h, 54° of touch wheel (input 0.2): gentle but clear turn (0.06–0.15 g)", mid_part.lat_g > 0.06 and mid_part.lat_g < 0.15, _fmt(mid_part))
	var hi_part: Dictionary = res["90_0.20"]
	# (third correction round: input 0.2 now gives ~0.2 g, R ~280 m at 84 km/h; upper bound 0.2 → 0.25 g)
	check("90 km/h, 54° of touch wheel (input 0.2): follows a highway curve, not twitchy (0.08–0.25 g, R < 700 m)", hi_part.lat_g > 0.08 and hi_part.lat_g < 0.25 and hi_part.radius < 700.0, _fmt(hi_part))
	var hi_tiny: Dictionary = res["90_0.05"]
	check("90 km/h small correction (~22° of touch wheel): gentle (< 0.12 g)", hi_tiny.lat_g < 0.12 and hi_tiny.lat_g > 0.01, _fmt(hi_tiny))
	var hi_270: Dictionary = res["90_0.33"]
	check("90 km/h quarter turn of the 270° touch wheel (input 1/3): firm but not twitchy (< 0.5 g), stable", hi_270.lat_g > 0.2 and hi_270.lat_g < 0.5 and hi_270.rear_slip < 3.0, _fmt(hi_270))
	var low_part: Dictionary = res["20_0.20"]
	var e_low := truck.config.steer_expo_low
	var expect_low := ((1.0 - e_low) * 0.2 + e_low * 0.008) * truck.config.max_steer_deg
	check("low speed: progressive centre, input 0.2 gives %.2f° (linear would be %.1f°)" % [expect_low, 0.2 * truck.config.max_steer_deg],
		absf(low_part.steer_deg - expect_low) < 0.3, _fmt(low_part))
	check("steering still reduces with speed (stability)", mid.steer_deg < low.steer_deg and hi.steer_deg < mid.steer_deg,
		"full-lock angle 20/50/90 km/h: %.1f° / %.1f° / %.1f°" % [low.steer_deg, mid.steer_deg, hi.steer_deg])


## Steering command path at every speed: touch wheel (held) and ◀ ▶ / keyboard through
## VehicleInput to TruckVehicle.steer_input and on to the road wheels.
func test_steering_input_path() -> void:
	var ctl: DrivingControls = main.controls
	var wheel := ctl.wheel
	var ok := true
	var detail := ""
	main.input.set_physics_process(true)
	for kmh in [10.0, 50.0, 90.0]:
		place(Vector3(-400.0, 0.0, -400.0))
		truck.place(truck.global_transform, kmh / 3.6)
		# touch wheel held a quarter turn to the left (+90° anticlockwise = -90° on screen)
		wheel.visible = true
		wheel._touch = 77
		wheel.rotation_deg = -90.0
		wheel._update_value()
		await _seconds(1.0)
		var expect := 90.0 / wheel.max_turn_deg
		var touch_ok := absf(truck.steer_input - expect) < 0.001 and truck.steer_angle > 0.0 and truck.wheels[0].steer > 0.0
		detail += "%d km/h touch: input %.3f (exp %.3f) angle %.2f°; " % [int(kmh), truck.steer_input, expect, rad_to_deg(truck.steer_angle)]
		wheel._touch = -1
		wheel.rotation_deg = 0.0
		wheel._update_value()
		# keyboard / arrow path, full right
		Input.action_press("drive_right", 1.0)
		await _seconds(1.0)
		var kb_ok := truck.steer_input < -0.99 and truck.steer_angle < 0.0 and truck.wheels[1].steer < 0.0
		detail += "arrows: input %.2f angle %.2f°; " % [truck.steer_input, rad_to_deg(truck.steer_angle)]
		Input.action_release("drive_right")
		await _seconds(1.0)
		ok = ok and touch_ok and kb_ok
	main.input.set_physics_process(false)
	truck.steer_input = 0.0
	check("steering input reaches the physics at 10 / 50 / 90 km/h (touch wheel and arrows)", ok, detail)


## Phase F (15 Dec 2026): the 3D front wheels show the physics angle at every speed (the display
## exaggeration of the Scania phase, x2 from 70 km/h, is off: visual_steer_gain 1.0). The gain
## function stays (capped at 2.5) for a model that would set it again; the cabin steering wheel
## shows the physical angle × steering_ratio.
func test_visual_steering() -> void:
	var c := truck.config
	var all_one := true
	var kmh := 0.0
	while kmh <= 140.0:
		all_one = all_one and truck.visual_steer_gain(kmh) == 1.0
		kmh += 0.25
	check("visual gain is exactly 1 at every speed (3D wheels = physics angle)", all_one and c.visual_steer_gain == 1.0,
		"configured %.2f; gain(50) %.3f, gain(70) %.3f, gain(90) %.3f" % [c.visual_steer_gain, truck.visual_steer_gain(50.0), truck.visual_steer_gain(70.0), truck.visual_steer_gain(90.0)])
	var g0 := c.visual_steer_gain
	c.visual_steer_gain = 5.0
	var capped := truck.visual_steer_gain(120.0)
	c.visual_steer_gain = g0
	check("visual gain is capped at 2.5 even if configured higher", capped <= TruckVehicle.MAX_VISUAL_STEER_GAIN + 1e-6, "configured 5.0 -> %.3f" % capped)
	var detail := ""
	var all_ok := true
	for kmh2 in [30.0, 60.0, 85.0]:
		place(Vector3(-400.0, 0.0, -400.0))
		truck.place(truck.global_transform, kmh2 / 3.6)
		truck.steer_input = 0.5
		await _seconds(1.5)
		var v := absf(truck.speed_kmh())
		var fl: TruckWheel = truck.wheels[0]
		var shown := visual_steer(fl)
		var sw_angle := 0.0
		if truck.steering_wheel:
			var d: Basis = truck._steering_wheel_base.basis.inverse() * truck.steering_wheel.transform.basis
			sw_angle = rad_to_deg(d.get_euler().z)
		var sw_expect := wrapf(-rad_to_deg(truck.steer_angle) * c.steering_ratio, -180.0, 180.0)
		var sw_ok := _no_cab_wheel() or absf(wrapf(sw_angle - sw_expect, -180.0, 180.0)) < 0.5
		var ok := absf(rad_to_deg(shown - fl.steer)) < 0.01 and absf(fl.steer) > 0.001 and sw_ok
		all_ok = all_ok and ok
		detail += "%.0f km/h: physics FL %.2f°, shown %.2f°, cabin wheel %.1f° (expected %.1f°); " % [
			v, rad_to_deg(fl.steer), rad_to_deg(shown), sw_angle, sw_expect]
		truck.steer_input = 0.0
	check("3D front wheels show the physics angle at 30, 60 and 85 km/h; cabin steering wheel shows the physical angle%s" % (" (Scania: no cabin wheel node)" if _no_cab_wheel() else ""), all_ok, detail)


## The Scania model has no steering-wheel node of its own (see test_steer_standstill).
func _no_cab_wheel() -> bool:
	return truck.steering_wheel == null and truck.model != null and truck.model.model == "scania_s730"


## The touch steering wheel reaches full input at 270° of rotation and springs back smoothly.
func test_touch_wheel_lock() -> void:
	var wheel: UiSteeringWheel = main.controls.wheel
	var c := wheel.size * 0.5
	var r := maxf(wheel.size.x * 0.4, 60.0)
	var turn := func(deg: float) -> void:
		wheel._touch = 77
		wheel.rotation_deg = 0.0
		wheel._update_value()
		wheel._down(c + Vector2(r, 0.0))
		var steps := int(ceil(absf(deg) / 5.0))
		for i in range(1, steps + 1):
			var a := deg_to_rad(deg * i / steps)
			wheel._move(c + Vector2(cos(a), sin(a)) * r)
	turn.call(90.0)
	var v90 := wheel.value
	turn.call(270.0)
	var v270 := wheel.value
	turn.call(330.0)
	var v330 := wheel.value
	check("touch wheel: full lock at 270° (90° = 1/3, 270° = full, beyond stays full)",
		wheel.max_turn_deg == 270.0 and absf(v90 + 1.0 / 3.0) < 0.01 and absf(v270 + 1.0) < 0.001 and absf(v330 + 1.0) < 0.001,
		"90° -> %.3f, 270° -> %.3f, 330° -> %.3f (clockwise = right = negative)" % [v90, v270, v330])
	# release: springs back to centre smoothly (no jump, no overshoot) in about 0.6 s
	wheel._touch = -1
	var prev := absf(wheel.value)
	var smooth := true
	var max_step := 0.0
	var t := 0.0
	while t < 1.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var a := absf(wheel.value)
		smooth = smooth and a <= prev + 1e-6 and signf(wheel.value) <= 0.0
		max_step = maxf(max_step, prev - a)
		prev = a
	check("touch wheel springs back to centre smoothly after release", smooth and absf(wheel.value) < 0.001 and max_step < 0.1,
		"value %.4f after 1 s, largest step %.3f per frame" % [wheel.value, max_step])


## Front axle steers, rear axle drives, all four wheels turn with the road.
func test_wheels() -> void:
	place(Vector3(-150.0, 0.0, -150.0))
	drive_off()
	truck.throttle_input = 0.6
	truck.steer_input = 0.4
	var spin0 := {}
	for w in truck.wheels:
		spin0[w.name] = w.spin
	# drive torque over the whole 3 s (any front torque fails; the rear must pull at some point:
	# a single sample can fall inside a gear change, when the clutch passes no torque)
	var front_drive := 0.0
	var rear_drive := 0.0
	for i in int(3.0 * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		var rear_now := 0.0
		for w in truck.wheels:
			if w.is_front:
				front_drive = maxf(front_drive, absf(w.drive_torque))
			else:
				rear_now += w.drive_torque
		rear_drive = maxf(rear_drive, rear_now)
	var rolling := true
	var detail := ""
	for w in truck.wheels:
		var ground := w.long_speed
		rolling = rolling and absf(w.omega * w.radius - ground) < maxf(0.08 * absf(ground), 0.15) and absf(w.spin - spin0[w.name]) > 0.0
		detail += "%s %.2f/%.2f m/s  " % [w.name, w.omega * w.radius, ground]
	check("all four wheels roll with the road", rolling and truck.speed_kmh() > 5.0, detail)
	check("rear-wheel drive: only the rear axle gets engine torque", front_drive == 0.0 and rear_drive > 0.0,
		"front %.0f N·m, rear %.0f N·m" % [front_drive, rear_drive])
	var steer_ok := true
	for w in truck.wheels:
		# visual = Basis(UP, steer) * roll(X) * base: the roll axle shows the steer angle
		var axle := (w.node.transform.basis * w.base.basis.inverse()) * Vector3.RIGHT
		var yaw := atan2(-axle.z, axle.x)
		if w.is_front:
			steer_ok = steer_ok and w.steer > 0.02 and absf(yaw - w.steer) < 0.01
		else:
			steer_ok = steer_ok and w.steer == 0.0 and absf(yaw) < 0.01
	check("front wheels steer (model turns too), rear wheels stay straight", steer_ok,
		"FL %.1f°, FR %.1f°, rear 0°" % [rad_to_deg(truck.wheels[0].steer), rad_to_deg(truck.wheels[1].steer)])
	truck.throttle_input = 0.0
	truck.steer_input = 0.0


func test_bumps() -> void:
	place(Vector3(0.0, 0.0, 140.0))
	truck.place(truck.global_transform, 8.0)
	var max_comp := 0.0
	var airborne := 0
	for i in int(6.0 * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		for w in truck.wheels:
			max_comp = maxf(max_comp, w.compression)
			if not w.contact:
				airborne += 1
	check("drives over the speed bumps", truck.global_position.z > 176.0 and truck.global_transform.basis.y.y > 0.99,
		"z %.1f m, %.1f km/h" % [truck.global_position.z, truck.speed_kmh()])
	check("suspension works on the bumps", max_comp > 0.03 and max_comp <= truck.config.travel_up + 0.001,
		"max compression %.3f m, wheel-ticks off the ground %d" % [max_comp, airborne])


# ------------------------------------------------------------------ M3: engine, gearbox, brakes

func test_hill_park() -> void:
	place_on_hill()
	var p0 := truck.global_position
	await _seconds(6.0)
	check("parking brake holds on the 8 % hill (engine off)", truck.global_position.distance_to(p0) < 0.05,
		"moved %.3f m" % truck.global_position.distance_to(p0))
	truck.handbrake = false
	truck.brake_input = 0.6
	await _seconds(1.0)
	p0 = truck.global_position
	await _seconds(4.0)
	check("service brake holds on the 8 % hill", truck.global_position.distance_to(p0) < 0.05,
		"moved %.3f m" % truck.global_position.distance_to(p0))
	truck.brake_input = 0.0
	await _seconds(3.0)
	check("rolls back without brakes (neutral)", truck.speed_kmh() < -2.0, "%.1f km/h" % truck.speed_kmh())


func test_creep_and_idle() -> void:
	place(Vector3(0.0, 0.0, -40.0))
	drive_off()
	await _seconds(8.0)
	var d := truck.drivetrain
	check("creeps in D without throttle", truck.speed_kmh() > 1.0 and truck.speed_kmh() < 9.0,
		"%.1f km/h, gear %s, rpm %.0f" % [truck.speed_kmh(), d.gear_label(), d.rpm])
	truck.brake_input = 1.0
	await _seconds(3.0)
	check("stops with the brake, engine keeps idling", absf(truck.speed_kmh()) < 0.2 and d.is_running() and absf(d.rpm - truck.config.idle_rpm) < 80.0,
		"%.2f km/h, rpm %.0f, running %s" % [truck.speed_kmh(), d.rpm, d.is_running()])
	truck.brake_input = 0.0


func test_acceleration_and_limiter() -> void:
	place(Vector3(0.0, 0.0, -950.0)) # 1.9 km of ground ahead
	drive_off()
	var d := truck.drivetrain
	await _seconds(0.5)
	truck.throttle_input = 1.0
	var t := 0.0
	var t50 := -1.0
	var gears: Array[int] = []
	var max_rpm := 0.0
	var max_spin := 0.0
	var spin_time := 0.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	var t_end := 50.0
	var v_max := 0.0
	while t < t_end:
		await get_tree().physics_frame
		t += dt
		if not d.shifting and d.clutch_locked and (gears.is_empty() or gears[-1] != d.gear):
			gears.append(d.gear)
		max_rpm = maxf(max_rpm, d.rpm)
		var spin_now := 0.0
		for w in truck.wheels:
			# (17 Dec 2026) on flat ground only: this run crosses the speed bump at z 175 at about
			# 118 km/h, and for the one tick a tyre stands on the bump's curved face its ground
			# speed along that face reads up to 4 m/s lower (the 6x4's second rear axle hit it so):
			# a contact-geometry reading, not wheelspin
			if w.driven and w.hit_normal.y > 0.98:
				spin_now = maxf(spin_now, absf(w.omega * w.radius) - absf(w.long_speed))
		max_spin = maxf(max_spin, spin_now)
		if spin_now > 1.0:
			spin_time += dt
		if t50 < 0.0 and truck.speed_kmh() >= 50.0:
			t50 = t
		if t > 35.0:
			v_max = maxf(v_max, truck.speed_kmh())
	print("DRIVETEST: info gear sequence ", gears, ", final rpm %.0f, distance %.0f m" % [d.rpm, truck.global_position.z + 950.0])
	var mono := true
	for i in range(1, gears.size()):
		if gears[i] < gears[i - 1]:
			mono = false
	check("0-50 km/h time is plausible for an unladen tractor", t50 > 6.0 and t50 < 25.0, "%.1f s" % t50)
	check("automatic upshifts in order, no hunting", mono and gears.size() >= 6, "%s" % [gears])
	check("engine stays below the governor", max_rpm <= truck.config.max_rpm + 60.0, "max %.0f rpm" % max_rpm)
	check("ASR keeps wheelspin short", max_spin < 3.0 and spin_time < 0.5,
		"max wheel slip %.2f m/s, %.2f s above 1 m/s in 50 s at full throttle" % [max_spin, spin_time])
	# (8 Dec 2026) the limiter is a configurable ceiling (120 km/h): after 35 s of full throttle the
	# truck is still gaining speed, past the old 90 km/h stop, and never above the ceiling
	check("full throttle keeps gaining speed past 90 km/h (no stop at 80–90), never above the speed ceiling",
		v_max > 95.0 and v_max <= truck.config.speed_limit_kmh + 1.5, "max %.1f km/h after 35 s (ceiling %.0f)" % [v_max, truck.config.speed_limit_kmh])
	truck.throttle_input = 0.0


## (8 Dec 2026) More pedal, more pull: from rest in D at 25 %, 50 % and 100 % throttle for 25 s,
## the speed reached rises with the pedal, every run upshifts in order, the engine stays under the
## governor, and the gain in the last 5 s is smaller at the higher speeds (air drag).
func test_throttle_levels() -> void:
	var d := truck.drivetrain
	var v25 := []
	var ok_shift := true
	var max_rpm := 0.0
	var detail := []
	for thr: float in [0.25, 0.5, 1.0]:
		place(Vector3(0.0, 0.0, -950.0))
		drive_off()
		await _seconds(0.5)
		truck.throttle_input = thr
		var t := 0.0
		var dt := 1.0 / Engine.physics_ticks_per_second
		var gears: Array[int] = []
		var v10 := 0.0
		var v20 := 0.0
		while t < 25.0:
			await get_tree().physics_frame
			t += dt
			if not d.shifting and d.clutch_locked and (gears.is_empty() or gears[-1] != d.gear):
				gears.append(d.gear)
			max_rpm = maxf(max_rpm, d.rpm)
			if v10 == 0.0 and t >= 10.0:
				v10 = truck.speed_kmh()
			if v20 == 0.0 and t >= 20.0:
				v20 = truck.speed_kmh()
		var v := truck.speed_kmh()
		for i in range(1, gears.size()):
			if gears[i] < gears[i - 1]:
				ok_shift = false
		if gears.size() < 3:
			ok_shift = false
		v25.append(v)
		detail.append("%d %%: %.0f km/h at 10 s, %.0f at 20 s, %.0f at 25 s, gears %s" % [int(thr * 100.0), v10, v20, v, gears])
		truck.throttle_input = 0.0
	print("DRIVETEST: info throttle levels: ", "; ".join(detail))
	check("more throttle, more speed: 25 % < 50 % < 100 % after 25 s, each upshifting in order, under the governor",
		v25[0] + 5.0 < v25[1] and v25[1] + 5.0 < v25[2] and ok_shift and max_rpm <= truck.config.max_rpm + 60.0,
		"; ".join(detail))


func test_braking() -> void:
	place(Vector3(0.0, 0.0, -50.0))
	truck.place(truck.global_transform, 50.0 / 3.6)
	var z0 := truck.global_position.z
	truck.brake_input = 1.0
	var min_abs := 1.0
	var locked_ticks := 0
	var max_pitch := 0.0
	while truck.speed_kmh() > 0.05:
		await get_tree().physics_frame
		max_pitch = maxf(max_pitch, absf(tilt_deg().x))
		for w in truck.wheels:
			min_abs = minf(min_abs, w.abs_factor)
			if absf(w.omega) < 0.05 and truck.speed_kmh() > 10.0:
				locked_ticks += 1
	var dist := truck.global_position.z - z0
	check("full braking from 50 km/h: plausible distance", dist > 12.0 and dist < 30.0, "%.1f m" % dist)
	check("brakes straight", absf(yaw_deg()) < 2.0 and absf(truck.global_position.x) < 0.3,
		"yaw %.2f°, x %.2f m" % [yaw_deg(), truck.global_position.x])
	check("braking dives the cab a little, no bottoming", max_pitch > 0.3 and max_pitch < 4.0,
		"max pitch %.2f°, front load %.0f N per wheel at the end" % [max_pitch, truck.wheels[0].load_n])
	check("ABS prevents locked wheels", locked_ticks < 10, "locked wheel-ticks above 10 km/h: %d, min ABS factor %.2f" % [locked_ticks, min_abs])
	truck.brake_input = 0.0


func test_reverse() -> void:
	place(Vector3(0.0, 0.0, 0.0))
	drive_off()
	var d := truck.drivetrain
	await _seconds(1.0)
	truck.throttle_input = 0.6
	await _seconds(3.0)
	check("P is refused while rolling forward", not d.set_selector("P", truck.speed_kmh() / 3.6) and d.selector == "D",
		"selector %s at %.1f km/h" % [d.selector, truck.speed_kmh()])
	truck.throttle_input = 0.0
	truck.brake_input = 1.0
	await _seconds(3.0)
	check("R is accepted at standstill (engages at once, no transition)",
		d.set_selector("R", truck.speed_kmh() / 3.6) and d.direction_change == 0, "selector %s" % d.selector)
	truck.brake_input = 0.0
	truck.throttle_input = 1.0
	await _seconds(1.5)
	var rear_t := 0.0
	var front_t := 0.0
	for w in truck.wheels:
		if w.driven:
			rear_t += w.drive_torque
		else:
			front_t += absf(w.drive_torque)
	check("reverse: rear axle pulls backwards, front axle free (pulling away)", rear_t < 0.0 and front_t == 0.0,
		"rear %.0f N·m, front %.0f N·m" % [rear_t, front_t])
	await _seconds(6.5)
	check("reverses, limited to 12 km/h", truck.speed_kmh() < -6.0 and truck.speed_kmh() > -13.0,
		"%.1f km/h, gear %s" % [truck.speed_kmh(), d.gear_label()])
	# wheels in reverse: every wheel turns backwards at road speed, its model with it,
	# the rear axle pulls (negative engine torque)
	var spin0 := {}
	for w in truck.wheels:
		spin0[w.name] = w.spin
	await _ticks(10)
	var ok := true
	var detail := ""
	for w in truck.wheels:
		var ground := w.long_speed
		var moved := wrapf(w.spin - spin0[w.name], -PI, PI)
		ok = ok and ground < -1.0 and absf(w.omega * w.radius - ground) < maxf(0.08 * absf(ground), 0.15) and moved < 0.0
		detail += "%s %.2f/%.2f m/s spin %+.2f  " % [w.name, w.omega * w.radius, ground, moved]
	check("reverse: all four wheels turn backwards with the road", ok, detail)
	truck.throttle_input = 0.0


# ------------------------------------------------------------------ R while rolling forward

## Truck rolling straight ahead in D at speed_kmh on the open ground, engine running.
func roll_in_d(speed_kmh: float) -> void:
	place(Vector3(-400.0, 0.0, -400.0))
	var d := truck.drivetrain
	d.start_engine(true)
	truck.handbrake = false
	truck.place(truck.global_transform, speed_kmh / 3.6)
	d.set_selector("D", speed_kmh / 3.6)
	truck.throttle_input = 0.25
	await _seconds(1.5)


## Select `sel` while rolling, hold `thr` on the accelerator and no brake pedal, and record the
## transition until the truck moves the new way (or max_t). Accelerations are 0.1 s averages.
func direction_change_run(sel: String, thr: float, max_t: float) -> Dictionary:
	var d := truck.drivetrain
	var dt := 1.0 / Engine.physics_ticks_per_second
	var start_dir := signf(truck.speed_kmh())
	var r := {"accepted": d.set_selector(sel, truck.speed_kmh() / 3.6), "v0": truck.speed_kmh(),
		"gear_wrong": false, "torque_wrong": false, "lock": false, "spin_wrong": false,
		"max_decel": 0.0, "max_jerk": 0.0, "max_pitch_rate": 0.0, "max_yaw_rate": 0.0,
		"max_lat": 0.0, "stop_t": -1.0, "engage_t": -1.0, "moving_t": -1.0, "max_brake": 0.0,
		"stalled": false, "launch_accel": 0.0, "heading_deg": 0.0, "v_end": 0.0, "gear_end": ""}
	truck.throttle_input = thr
	truck.brake_input = 0.0
	var h0 := truck.global_transform.basis.z
	var win := int(round(0.1 / dt))
	var hist: Array[float] = []
	var accels: Array[float] = []
	var t := 0.0
	while t < max_t:
		await get_tree().physics_frame
		t += dt
		var v := truck.speed_kmh() / 3.6 # + = forward
		var along := v * start_dir # > 0 while still rolling the old way
		hist.append(v)
		if hist.size() > win:
			var a := (hist[-1] - hist[-1 - win]) / (win * dt) # m/s², + = forward
			accels.append(a)
			if along > 0.3:
				r.max_decel = maxf(r.max_decel, -a * start_dir)
			if accels.size() > win:
				var j := absf(accels[-1] - accels[-1 - win]) / (win * dt)
				if j > r.max_jerk:
					var dd := truck.drivetrain
					r["jerk_at"] = "t %.2f s, %.1f km/h, gear %d, clutch %s %.2f, shifting %s, brake %.2f, throttle %.2f, rpm %.0f" % [t, v * 3.6, dd.gear, dd.clutch_locked, dd.clutch_engage, dd.shifting, truck.brake_pressure, truck.throttle_input, dd.rpm]
				r.max_jerk = maxf(r.max_jerk, j)
		var b := truck.global_transform.basis
		r.max_pitch_rate = maxf(r.max_pitch_rate, rad_to_deg(absf(truck.angular_velocity.dot(b.x))))
		r.max_yaw_rate = maxf(r.max_yaw_rate, rad_to_deg(absf(truck.angular_velocity.dot(b.y))))
		r.max_lat = maxf(r.max_lat, absf(truck.linear_velocity.dot(b.x)))
		r.max_brake = maxf(r.max_brake, truck.brake_pressure)
		if along > 0.8:
			# still rolling the old way: no gear in that pulls against the wheels
			if d.gear != 0 and signf(float(d.gear)) != start_dir:
				r.gear_wrong = true
			for w in truck.wheels:
				if w.drive_torque * start_dir < -1.0 or w.clutch_cap > 0.0:
					r.torque_wrong = true
				if w.contact and absf(w.long_speed) > 1.5:
					if w.omega * w.radius / w.long_speed < 0.75:
						r.lock = true
					if signf(w.omega) != signf(w.long_speed):
						r.spin_wrong = true
		elif r.stop_t < 0.0:
			r.stop_t = t
		if r.engage_t < 0.0 and d.direction_change == 0 and d.gear != 0:
			r.engage_t = t
		if r.engage_t > 0.0 and t < r.engage_t + 1.5 and accels.size() > 0:
			r.launch_accel = maxf(r.launch_accel, absf(accels[-1]))
		if r.moving_t < 0.0 and along < -0.5: # 1.8 km/h the new way
			r.moving_t = t
		if d.engine_state == TruckDrivetrain.EngineState.OFF:
			r.stalled = true
		if r.moving_t > 0.0 and t > r.moving_t + 1.0:
			break
	r.heading_deg = rad_to_deg(h0.angle_to(truck.global_transform.basis.z))
	r.v_end = truck.speed_kmh()
	r.gear_end = d.gear_label()
	truck.throttle_input = 0.0
	return r


func _dc_detail(r: Dictionary) -> String:
	return ("from %.0f km/h: stop %.1f s, R/D in %.1f s, moving %.1f s, end %.1f km/h %s; decel max %.2f m/s², " +
		"jerk max %.1f m/s³ (%s), brake max %.2f, pitch rate %.1f °/s, yaw rate %.2f °/s, lateral %.2f m/s, heading %.2f°") % [
		r.v0, r.stop_t, r.engage_t, r.moving_t, r.v_end, r.gear_end, r.max_decel, r.max_jerk, r.get("jerk_at", "-"), r.max_brake,
		r.max_pitch_rate, r.max_yaw_rate, r.max_lat, r.heading_deg]


func test_reverse_while_moving() -> void:
	var d := truck.drivetrain
	# 1. 30 km/h forward, R selected, accelerator held, the driver never touches the brake
	await roll_in_d(30.0)
	var r := await direction_change_run("R", 0.5, 20.0)
	print("DRIVETEST: R at 30 km/h  ", _dc_detail(r))
	check("R is accepted while rolling forward (30 km/h)", r.accepted and d.selector == "R", "selector %s" % d.selector)
	check("R at 30 km/h: decelerates, stops and drives backwards without the driver stopping first",
		r.stop_t > 0.0 and r.engage_t >= r.stop_t - 0.5 and r.moving_t > 0.0 and r.v_end < -3.0 and d.gear == -1, _dc_detail(r))
	check("R at 30 km/h: reverse never engaged and no drive torque against the wheels while rolling forward",
		not r.gear_wrong and not r.torque_wrong, _dc_detail(r))
	check("R at 30 km/h: smooth – deceleration ≤ 5 m/s², jerk ≤ 25 m/s³, gentle launch backwards",
		r.max_decel <= 5.0 and r.max_jerk <= 25.0 and r.launch_accel <= 4.0, "launch %.2f m/s², %s" % [r.launch_accel, _dc_detail(r)])
	check("R at 30 km/h: wheels keep rolling (no lock, no wheel spinning backwards while rolling forward), engine runs",
		not r.lock and not r.spin_wrong and not r.stalled, _dc_detail(r))
	check("R at 30 km/h: stays straight and stable", r.heading_deg < 1.5 and r.max_yaw_rate < 2.0 and r.max_lat < 0.3
		and r.max_pitch_rate < 8.0, _dc_detail(r))
	check("R at 30 km/h: transition brake released once reverse is in", d.transition_brake < 0.01 and truck.brake_pressure < 0.05,
		"demand %.3f, pressure %.3f" % [d.transition_brake, truck.brake_pressure])

	# 2. 80 km/h forward, R selected with the foot off the accelerator: the same, from speed
	await roll_in_d(80.0)
	r = await direction_change_run("R", 0.0, 30.0)
	print("DRIVETEST: R at 80 km/h  ", _dc_detail(r))
	check("R at 80 km/h: neutral and gradual braking (ABS, no lock), stops and creeps backwards",
		r.accepted and r.stop_t > 0.0 and r.moving_t > 0.0 and d.gear == -1 and not r.gear_wrong and not r.torque_wrong
		and not r.lock and not r.spin_wrong and not r.stalled, _dc_detail(r))
	check("R at 80 km/h: smooth and stable (decel ≤ 5 m/s², jerk ≤ 25 m/s³, heading < 1.5°)",
		r.max_decel <= 5.0 and r.max_jerk <= 25.0 and r.heading_deg < 1.5 and r.max_yaw_rate < 2.0 and r.max_lat < 0.3,
		_dc_detail(r))

	# 3. the reverse way: rolling backwards in R, D selected with the accelerator held
	truck.throttle_input = 1.0
	await _seconds(4.0)
	r = await direction_change_run("D", 0.4, 20.0)
	print("DRIVETEST: D at %.0f km/h  " % r.v0, _dc_detail(r), "; largest jerk at ", r.get("jerk_at", ""))
	check("D while rolling backwards: brakes, stops and drives forward in the start gear",
		r.accepted and r.v0 < -5.0 and r.moving_t > 0.0 and r.v_end > 2.0 and d.gear >= 1 and not r.gear_wrong
		and not r.torque_wrong and not r.lock and not r.stalled and r.max_jerk <= 25.0, _dc_detail(r))

	# 4. changing the mind: N during the transition cancels it, the brake demand fades out
	await roll_in_d(40.0)
	truck.throttle_input = 0.0
	d.set_selector("R", truck.speed_kmh() / 3.6)
	await _seconds(1.0)
	var mid := d.transition_brake
	d.set_selector("N", truck.speed_kmh() / 3.6)
	await _seconds(1.0)
	check("N during the transition cancels it: brake demand fades out, gearbox in neutral, still rolling",
		mid > 0.2 and d.direction_change == 0 and d.transition_brake == 0.0 and d.gear == 0 and truck.speed_kmh() > 15.0,
		"demand %.2f -> %.2f, gear %s, %.1f km/h" % [mid, d.transition_brake, d.gear_label(), truck.speed_kmh()])
	# and D again while still rolling forward simply drives on
	d.set_selector("R", truck.speed_kmh() / 3.6)
	await _seconds(0.5)
	d.set_selector("D", truck.speed_kmh() / 3.6)
	truck.throttle_input = 0.3
	await _seconds(2.0)
	check("D during the transition (still rolling forward) cancels it and drives on",
		d.direction_change == 0 and d.gear >= 1 and d.transition_brake == 0.0 and truck.speed_kmh() > 10.0,
		"gear %s, %.1f km/h" % [d.gear_label(), truck.speed_kmh()])
	truck.throttle_input = 0.0


func test_hill_start() -> void:
	place_on_hill(30.0)
	drive_off()
	truck.handbrake = true
	await _seconds(1.0)
	var z0 := truck.global_position.z
	truck.throttle_input = 0.7
	await _seconds(0.4)
	truck.handbrake = false
	var min_z := z0
	for i in int(6.0 * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		min_z = minf(min_z, truck.global_position.z)
	check("hill start on 8 %: no roll-back, climbs", z0 - min_z < 0.3 and truck.global_position.z > z0 + 8.0,
		"roll-back %.2f m, climbed %.1f m, %.1f km/h" % [z0 - min_z, truck.global_position.z - z0, truck.speed_kmh()])
	truck.throttle_input = 0.0


func test_manual() -> void:
	place(Vector3(0.0, 0.0, -50.0))
	drive_off()
	var d := truck.drivetrain
	await _seconds(0.6)
	truck.throttle_input = 0.8
	await _seconds(2.5)
	while d.shifting:
		await get_tree().physics_frame
	var g0 := d.gear
	var up_ok := d.shift_up()
	await _seconds(1.0)
	check("+ shifts up and switches to manual", up_ok and d.manual and d.gear == g0 + 1, "gear %d -> %d" % [g0, d.gear])
	await _seconds(4.0)
	var g1 := d.gear
	check("manual mode holds the gear", g1 == g0 + 1, "gear %d, rpm %.0f" % [g1, d.rpm])
	d.shift_up()
	await _seconds(1.0)
	truck.throttle_input = 0.0
	truck.brake_input = 0.4
	await _seconds(1.5)
	truck.brake_input = 0.0
	var down_ok := d.shift_down(truck._driven_omega())
	await _seconds(1.0)
	check("- shifts down", down_ok and d.gear == g1, "gear %d, rpm %.0f" % [d.gear, d.rpm])
	truck.throttle_input = 0.0
	# over-rev protection: ask for one downshift after another at once; it must stop at the
	# lowest gear the engine can take at this speed
	while d.shifting:
		await get_tree().physics_frame
	var omega := truck._driven_omega()
	while d.shift_down(omega):
		pass
	var target: int = d._shift_target
	var rpm_target := absf(omega * d.ratio_for(target)) / TruckDrivetrain.RPM_TO_RAD
	var rpm_lower := absf(omega * d.ratio_for(target - 1)) / TruckDrivetrain.RPM_TO_RAD if target > 1 else 0.0
	check("downshift that would over-rev is refused", rpm_target <= truck.config.max_rpm * 1.02 and (target == 1 or rpm_lower > truck.config.max_rpm * 1.02),
		"%.1f km/h: stops at gear %d (%.0f rpm), gear %d would be %.0f rpm" % [truck.speed_kmh(), target, rpm_target, target - 1, rpm_lower])
	d.manual = false


func test_engine_off() -> void:
	place(Vector3(0.0, 0.0, 0.0))
	var d := truck.drivetrain
	d.set_selector("D", 0.0)
	truck.handbrake = false
	truck.throttle_input = 1.0
	await _seconds(3.0)
	check("no drive with the engine off", absf(truck.speed_kmh()) < 0.5, "%.2f km/h" % truck.speed_kmh())
	d.start_engine()
	await _seconds(0.2)
	var cranking := d.engine_state == TruckDrivetrain.EngineState.CRANKING
	truck.throttle_input = 0.0
	await _seconds(1.5)
	check("engine start: cranking, then idle", cranking and d.is_running() and d.rpm > 450.0,
		"rpm %.0f, state %d" % [d.rpm, d.engine_state])


# ------------------------------------------------------------------ M6: engine audio

func _playing(key: String) -> bool:
	return (main.sound.players[key] as AudioStreamPlayer).playing


func _player(key: String) -> AudioStreamPlayer:
	return main.sound.players[key]


func test_audio() -> void:
	var s: EngineAudio = main.sound
	place(Vector3(0.0, 0.0, -900.0))
	await _seconds(3.5)
	check("silent with the engine off", not _playing("engine_idle") and not _playing("engine_running"), s.describe())
	var d := truck.drivetrain
	d.start_engine()
	await _seconds(0.3)
	check("START plays the start recording", _playing("engine_start"), s.describe())
	await _seconds(3.5)
	var idle := _player("engine_idle")
	check("then the idle loop, pitched by rpm", idle.playing and idle.volume_db > -12.0 and absf(idle.pitch_scale - d.rpm / s.idle_ref_rpm) < 0.02,
		"%s, rpm %.0f" % [s.describe(), d.rpm])
	d.set_selector("D", 0.0)
	truck.handbrake = false
	await _seconds(0.2)
	check("releasing the parking brake plays the air brake", _playing("air_brake"), s.describe())
	truck.throttle_input = 1.0
	var max_pitch := 0.0
	var max_run_db := -80.0
	var max_rpm := 0.0
	for i in int(6.0 * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		max_rpm = maxf(max_rpm, d.rpm)
		max_pitch = maxf(max_pitch, _player("engine_running").pitch_scale)
		max_run_db = maxf(max_run_db, _player("engine_running").volume_db)
	var run := _player("engine_running")
	check("under load the running loop takes over and rises in pitch", run.volume_db > _player("engine_idle").volume_db and max_pitch > 1.4 and max_run_db > -6.0,
		"max pitch x%.2f, max %.1f dB, now %s, rpm %.0f" % [max_pitch, max_run_db, s.describe(), d.rpm])
	check("launch from standstill at full throttle stays below the governor (ASR)", max_rpm <= truck.config.max_rpm + 60.0, "max %.0f rpm" % max_rpm)
	# An upshift during the run can already have played the blow-off; it then waits 4 s (cooldown)
	# and a lift-off inside that time is silent by design. Keep full throttle until the cooldown is
	# over and the load has been high for > 1 s again, so the lift-off is tested every time (which
	# of the two happened depended on the gearshift timing: a sub-second change in acceleration
	# turned this check from OK to FAIL; the audio logic is unchanged).
	var extra := 0.0
	while (s._turbo_cooldown > 0.0 or s._high_load_time <= 1.0) and extra < 8.0:
		await get_tree().physics_frame
		extra += 1.0 / Engine.physics_ticks_per_second
	truck.throttle_input = 0.0
	await _seconds(0.3)
	check("lifting off after high load plays the turbo blow-off", _playing("turbo_blowoff"), "%s (full throttle held %.1f s longer for the cooldown)" % [s.describe(), extra])
	s.horn(true)
	await _seconds(0.2)
	check("HORN plays the horn", _playing("horn"), s.describe())
	s.horn(false)
	truck.brake_input = 1.0
	await _seconds(6.0)
	truck.brake_input = 0.0
	d.set_selector("R", truck.speed_kmh() / 3.6)
	await _seconds(0.5)
	check("reverse beeper sounds in R", _playing("reverse_alarm"), "selector %s, %s" % [d.selector, s.describe()])
	# (that the beeper restarts after each 4 s clip is checked in --viewtest: in this fast headless
	#  run the audio clock is real time, much slower than the simulated time)
	d.set_selector("N", 0.0)
	await _seconds(0.2)
	check("beeper stops when leaving R", not _playing("reverse_alarm"), s.describe())
	d.stop_engine()
	await _seconds(0.2)
	check("STOP plays the shutdown recording", _playing("engine_stop"), s.describe())
	await _seconds(3.0)
	check("engine loops are silent after shutdown", not _playing("engine_idle") and not _playing("engine_running"), s.describe())


# ------------------------------------------------------------------ control layout and language

## Same rules as the view test: on screen (inside the safe area), centre clear, no overlaps, ≥ 28 px.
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


func test_control_layout() -> void:
	var ctl: DrivingControls = main.controls
	var lay := UiLayout.new() # the default layout (a saved user layout is not used here)
	lay.defaults = ctl.layout.defaults
	lay.reset()
	var shapes := {"16:9 1280x720": Vector2(1280, 720), "16:10": Vector2(1280, 800), "4:3": Vector2(1280, 960),
		"19.5:9": Vector2(1560, 720), "GT30 Pro 2436x1080": Vector2(1624, 720), "21:9": Vector2(1680, 720),
		"tablet 960x720": Vector2(960, 720)}
	var all_ok := true
	var detail := ""
	for k in shapes:
		var vp: Vector2 = shapes[k]
		var rects := {}
		for id in ctl.element_ids():
			rects[id] = lay.rect_for(id, vp)
		var probs := _layout_problems(rects, vp)
		if not probs.is_empty():
			all_ok = false
			detail += "%s: %s  " % [k, ", ".join(probs)]
	check("control layout on 7 screen shapes: on screen, no overlaps, centre clear", all_ok, detail)
	lay.safe_left = 60.0
	lay.safe_right = 60.0
	var gt := Vector2(1624, 720)
	var rects2 := {}
	for id in ctl.element_ids():
		rects2[id] = lay.rect_for(id, gt)
	var probs2 := _layout_problems(rects2, gt, Rect2(60.0, 0.0, gt.x - 120.0, gt.y))
	check("control layout with a 60-unit camera cut-out each side (GT30 Pro shape)", probs2.is_empty(), ", ".join(probs2))
	lay.safe_left = 0.0
	lay.safe_right = 0.0
	# the new arrangement: accelerator up on the right edge, gear selector and + / − within thumb
	# reach between the accelerator and the brake, steering wheel and brake where they were
	var vp0 := Vector2(1280, 720)
	var gas := lay.rect_for("gas", vp0)
	var brake := lay.rect_for("brake", vp0)
	var sel := lay.rect_for("selector", vp0)
	var up := lay.rect_for("shift_up", vp0)
	var dn := lay.rect_for("shift_down", vp0)
	var eng := lay.rect_for("engine", vp0)
	check("accelerator in the upper position: above the brake, right edge, below the engine button",
		gas.position.y < brake.position.y - 100.0 and gas.end.y <= brake.end.y and gas.position.x > brake.end.x
		and gas.position.y > eng.end.y, "gas %s, brake %s" % [gas, brake])
	check("gear selector just above the brake, + / − beside it, all in the lower right",
		sel.end.y < brake.position.y and sel.end.y > brake.position.y - 40.0 and absf(sel.get_center().x - brake.get_center().x) < 30.0
		and up.end.x < sel.position.x and dn.end.x < sel.position.x and up.end.y < dn.position.y
		and up.position.y > vp0.y * 0.45 and sel.position.y > vp0.y * 0.4, "selector %s, + %s, − %s" % [sel, up, dn])
	# steering wheel, ◀ ▶ buttons, brake and accelerator: 20 % larger than the first layout (wheel
	# 172, buttons 30 × 44, brake 83 × 83, accelerator 85 × 128), each around the same centre
	var first := {"wheel": [Vector2(0, 1), Vector2(94, -248), Vector2(172, 172)],
		"brake": [Vector2(1, 1), Vector2(-241, -168), Vector2(83, 83)],
		"gas": [Vector2(1, 1), Vector2(-130, -298), Vector2(85, 128)],
		"steer_left": [Vector2(0, 1), Vector2(60, -182), Vector2(30, 44)],
		"steer_right": [Vector2(0, 1), Vector2(270, -182), Vector2(30, 44)]}
	var same := true
	var bigger := ""
	for id in first:
		var f: Array = first[id]
		var now: Array = lay.defaults[id]
		var size_ok := (now[2] as Vector2).is_equal_approx(f[2] * 1.2)
		var centre_ok := ((now[1] as Vector2) + (now[2] as Vector2) * 0.5).distance_to(f[1] + f[2] * 0.5) < (0.5 if id in ["wheel", "brake", "gas"] else 50.0)
		same = same and now[0] == f[0] and size_ok and centre_ok
		bigger += "%s %s; " % [id, now[2]]
	check("steering wheel, ◀ ▶, brake and accelerator 20 % larger, wheel and pedals around the same centres", same, bigger)
	check("moved controls stay editable in the layout editor (in the layout, movable and resizable)",
		ctl.element_ids().has("gas") and ctl.element_ids().has("selector") and ctl.element_ids().has("shift_up")
		and ctl.element_ids().has("shift_down") and not ctl.keeps_aspect("gas"), "")
	# multitouch: accelerator, brake, gear selector and steering wheel each follow their own finger
	# (touch index), so all four are held at once and each lets go only of its own finger
	ctl.apply_layout()
	await _ticks(2)
	var fingers := {1: ctl.gas, 2: ctl.brake, 3: ctl.selector, 4: ctl.wheel}
	for i in fingers:
		_touch_el(fingers[i], i, true)
	var held := []
	for i in fingers:
		held.append((fingers[i] as UiElement).is_held())
	_touch_el(ctl.gas, 2, false) # another finger lifting does not release the accelerator
	var gas_kept := ctl.gas.is_held()
	for i in fingers:
		_touch_el(fingers[i], i, false)
	var released := true
	for i in fingers:
		released = released and not (fingers[i] as UiElement).is_held()
	check("multitouch: accelerator, brake, gear selector and wheel held at once, each released by its own finger",
		not held.has(false) and gas_kept and released, "held %s, accelerator kept %s" % [held, gas_kept])
	ctl.cancel_all_input()
	var d := truck.drivetrain
	d.manual = false
	d.set_selector("N", 0.0)
	truck.throttle_input = 0.0
	truck.brake_input = 0.0
	await _ticks(2)


## Steering sensitivity (settings, 50–150 %): wheel turn per input, never the road-wheel angle;
## applied smoothly; extra sensitivity held back at highway speed.
func test_steering_sensitivity() -> void:
	var ctl: DrivingControls = main.controls
	var wheel := ctl.wheel
	var vin: VehicleInput = main.input
	var file0 := ctl.layout.file_path
	ctl.layout.file_path = "user://drivetest_controls_layout.cfg"
	ctl.apply_layout()
	var c := wheel.size * 0.5
	var r := maxf(wheel.size.x * 0.4, 60.0)
	var turn := func(deg: float) -> float:
		wheel._touch = 77
		wheel.rotation_deg = 0.0
		wheel._update_value()
		wheel._down(c + Vector2(r, 0.0))
		var steps := int(ceil(absf(deg) / 5.0))
		for i in range(1, steps + 1):
			var a := deg_to_rad(deg * i / steps)
			wheel._move(c + Vector2(cos(a), sin(a)) * r)
		return wheel.value
	# 1. the same finger turn gives sensitivity × the input; full lock at 270° / sensitivity; the
	#    drawn wheel always shows the rotation of the input
	var map_ok := true
	var detail := ""
	for sv in [0.5, 1.0, 1.5]:
		wheel.set_sensitivity(sv)
		var v90: float = turn.call(90.0)
		var v_lock: float = turn.call(270.0 / sv + 30.0)
		var sync := absf(wheel.value + wheel.rotation_deg / wheel.lock_deg()) < 1e-4
		map_ok = map_ok and absf(v90 + 90.0 * sv / 270.0) < 0.01 and absf(v_lock + 1.0) < 1e-3 and sync and is_equal_approx(wheel.lock_deg(), 270.0 / sv)
		detail += "%d %%: 90° -> %.3f, lock at %.0f°; " % [roundi(sv * 100), v90, wheel.lock_deg()]
	wheel._touch = -1
	wheel.rotation_deg = 0.0
	wheel.set_sensitivity(1.0)
	wheel._update_value()
	check("sensitivity: input per wheel turn × 0.5 / 1 / 1.5, full lock at 540° / 270° / 180°, drawn wheel in step", map_ok, detail)
	main.input.set_physics_process(true)
	var hold := func(rot: float) -> void:
		wheel._touch = 77
		wheel.rotation_deg = clampf(rot, -wheel.lock_deg(), wheel.lock_deg())
		wheel._update_value()
	var set_sens := func(sv: float) -> void:
		ctl.steer_sensitivity = sv
		vin.sensitivity = VehicleInput.steer_sensitivity_at(sv, absf(truck.speed_kmh()))
		wheel.set_sensitivity(vin.sensitivity)
	# 2. the physical maximum steering angle does not change (full lock at a standstill)
	var angles := []
	for sv in [0.5, 1.0, 1.5]:
		place(Vector3(-400.0, 0.0, -400.0))
		set_sens.call(sv)
		hold.call(-wheel.lock_deg())
		await _seconds(1.5)
		angles.append(rad_to_deg(truck.steer_angle))
	check("sensitivity never changes the maximum road-wheel angle (full lock at 50 / 100 / 150 %)",
		absf(angles[0] - angles[1]) < 0.05 and absf(angles[2] - angles[1]) < 0.05 and absf(angles[1] - truck.config.max_steer_deg) < 0.1,
		"%.2f° / %.2f° / %.2f° (max %.1f°)" % [angles[0], angles[1], angles[2], truck.config.max_steer_deg])
	# 3. low, medium and highway speed: the same 60° finger turn at 100 % and 150 %
	var rows := {}
	for kmh in [20.0, 60.0, 100.0]:
		for sv in [1.0, 1.5]:
			place(Vector3(-400.0, 0.0, -400.0))
			truck.place(truck.global_transform, kmh / 3.6)
			truck.handbrake = false
			set_sens.call(sv)
			hold.call(-60.0)
			var max_roll := 0.0
			var max_yaw := 0.0
			for i in 120:
				await get_tree().physics_frame
				max_roll = maxf(max_roll, absf(tilt_deg().y))
				max_yaw = maxf(max_yaw, absf(truck.angular_velocity.y))
			rows["%d_%d" % [kmh, roundi(sv * 100)]] = [truck.steer_input, max_roll, max_yaw, truck.speed_kmh()]
			wheel._touch = -1
			wheel.rotation_deg = 0.0
			wheel._update_value()
	var ratio := func(kmh: int) -> float:
		return float(rows["%d_150" % kmh][0]) / maxf(float(rows["%d_100" % kmh][0]), 1e-4)
	var low: float = ratio.call(20)
	var med: float = ratio.call(60)
	var hwy: float = ratio.call(100)
	var hw150: Array = rows["100_150"]
	var hw100: Array = rows["100_100"]
	var calm: bool = float(hw150[1]) < 6.0 and float(hw150[2]) < float(hw100[2]) * 1.3 + 0.01
	check("150 %: same turn steers 1.5× at 20 and 60 km/h; at highway speed the extra is held back (≤ 1.25×), truck calm",
		absf(low - 1.5) < 0.03 and absf(med - 1.5) < 0.06 and hwy > 1.0 and hwy <= 1.25 and calm,
		"input ratio 20 km/h %.2f, 60 km/h %.2f, 100 km/h %.2f; at 100 km/h roll %.1f°, yaw rate %.3f vs %.3f rad/s at 100 %%" % [low, med, hwy, hw150[1], hw150[2], hw100[2]])
	# 4. applied smoothly: changing the setting while driving eases the input in, no jump
	place(Vector3(-400.0, 0.0, -400.0))
	truck.place(truck.global_transform, 20.0 / 3.6)
	truck.handbrake = false
	set_sens.call(1.0)
	hold.call(-60.0)
	await _seconds(0.5)
	ctl.steer_sensitivity = 1.5
	var prev := truck.steer_input
	var max_step := 0.0
	var at_01 := 0.0
	for i in 60:
		await get_tree().physics_frame
		max_step = maxf(max_step, absf(truck.steer_input - prev))
		prev = truck.steer_input
		if i == 5:
			at_01 = vin.sensitivity
	check("new sensitivity is eased in while driving (no jump in the steering input)",
		max_step < 0.01 and at_01 < 1.15 and absf(vin.sensitivity - 1.5) < 0.01 and absf(truck.steer_input - 0.333) < 0.01,
		"largest step per tick %.4f, sensitivity after 0.1 s %.2f, after 1 s %.2f, input %.3f" % [max_step, at_01, vin.sensitivity, truck.steer_input])
	wheel._touch = -1
	wheel.rotation_deg = 0.0
	wheel._update_value()
	# 5. keyboard / ◀ ▶ ramp: progressive (a tap is small), faster at 150 %, back to centre
	var ramp := {}
	for sv in [1.0, 1.5]:
		place(Vector3(-400.0, 0.0, -400.0))
		set_sens.call(sv)
		await _seconds(0.5)
		Input.action_press("drive_left", 1.0)
		await _seconds(0.15)
		var tap := truck.steer_input
		await _seconds(0.35)
		var half := truck.steer_input
		await _seconds(0.5)
		var full := truck.steer_input
		Input.action_release("drive_left")
		await _seconds(0.4)
		ramp[sv] = [tap, half, full, truck.steer_input]
	var r1: Array = ramp[1.0]
	var r15: Array = ramp[1.5]
	check("arrows / keys progressive: small after a tap, full after 1 s, faster at 150 %, back to centre",
		r1[0] > 0.02 and r1[0] < 0.2 and r1[2] > 0.99 and absf(r1[3]) < 0.01 and r15[1] > r1[1] + 0.1 and absf(r15[3]) < 0.01,
		"100 %%: %.2f / %.2f / %.2f -> %.2f; 150 %%: %.2f / %.2f / %.2f -> %.2f" % [r1[0], r1[1], r1[2], r1[3], r15[0], r15[1], r15[2], r15[3]])
	# 6. saved with the control preferences
	ctl.set_steer_sensitivity(1.35)
	var lay := UiLayout.new()
	lay.file_path = ctl.layout.file_path
	lay.defaults = ctl.layout.defaults
	var prefs := lay.load_for(Vector2(1280, 720))
	check("sensitivity saved and loaded back (5 % steps)", is_equal_approx(float(prefs.get("steer_sensitivity", 0.0)), 1.35), str(prefs))
	set_sens.call(1.0)
	ctl.set_steer_sensitivity(1.0)
	main.input.set_physics_process(false)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ctl.layout.file_path))
	ctl.layout.file_path = file0
	place(Vector3(0.0, 0.0, 0.0))
	await _ticks(2)


## Steering modes A (wheel) / B (◀ ▶), progressive pedals, no stuck input.
func test_steering_modes_and_pedals() -> void:
	var ctl: DrivingControls = main.controls
	var file0 := ctl.layout.file_path
	ctl.layout.file_path = "user://drivetest_controls_layout.cfg"
	var left: UiElement = ctl.elements["steer_left"]
	var right: UiElement = ctl.elements["steer_right"]
	ctl.set_steer_mode("buttons")
	var b_vis := not ctl.wheel.visible and left.visible and right.visible
	_touch_el(left, 5, true)
	var b_steer := ctl.arrow_steer()
	ctl.set_steer_mode("wheel") # switching hides the arrows and lets go of them
	var released := not left.is_held()
	var a_vis := ctl.wheel.visible and not left.visible and not right.visible
	_touch_el(left, 5, true) # a hidden arrow cannot steer in mode A
	var a_steer := ctl.arrow_steer()
	_touch_el(left, 5, false)
	var lay := UiLayout.new()
	lay.file_path = ctl.layout.file_path
	lay.defaults = ctl.layout.defaults
	ctl.set_steer_mode("buttons")
	var saved_b: String = lay.load_for(Vector2(1280, 720)).get("steer_mode", "")
	ctl.set_steer_mode("wheel")
	var saved_a: String = lay.load_for(Vector2(1280, 720)).get("steer_mode", "")
	check("steering mode A shows only the wheel, B only ◀ ▶ (arrows steer only in B, let go when hidden), saved",
		b_vis and b_steer == 1.0 and released and a_vis and a_steer == 0.0 and saved_b == "buttons" and saved_a == "wheel",
		"B visible %s steer %.1f; released %s; A visible %s steer %.1f; saved %s / %s" % [b_vis, b_steer, released, a_vis, a_steer, saved_b, saved_a])
	# pedals: value from the finger's height, 0 at the bottom, 1 at the top, release 0
	var gas := ctl.gas
	var h := gas.size.y
	var vals := []
	for f in [0.98, 0.9, 0.75, 0.5, 0.25, 0.1, 0.02]:
		vals.append(gas._value_at(Vector2(gas.size.x * 0.5, h * f)))
	var mono := true
	for i in range(1, vals.size()):
		mono = mono and float(vals[i]) >= float(vals[i - 1])
	var e := InputEventScreenTouch.new()
	e.index = 3
	e.position = Vector2(gas.size.x * 0.5, h * 0.9)
	e.pressed = true
	gas._gui_input(e)
	var low := gas.value
	var d := InputEventScreenDrag.new()
	d.index = 3
	d.position = Vector2(gas.size.x * 0.5, h * 0.05)
	gas._gui_input(d)
	var top := gas.value
	d.position = Vector2(gas.size.x * 0.5, h * 0.6)
	gas._gui_input(d)
	var eased := gas.value
	var see_through := gas.modulate.a < 0.8
	e.pressed = false
	gas._gui_input(e)
	check("accelerator progressive: 0 at the bottom, rises with the finger, full at the top, slide down eases off, release 0",
		float(vals[0]) == 0.0 and mono and float(vals[vals.size() - 1]) == 1.0 and low < 0.1 and top == 1.0 and eased > 0.3 and eased < 0.5
		and gas.value == 0.0 and see_through and gas.modulate.a == 1.0,
		"heights 2..98 %%: %s; touch low %.2f, top %.2f, down %.2f" % [str(vals), low, top, eased])
	var brake := ctl.brake
	var bv := [brake._value_at(Vector2(10, brake.size.y * 0.98)), brake._value_at(Vector2(10, brake.size.y * 0.5)), brake._value_at(Vector2(10, brake.size.y * 0.05))]
	check("brake progressive the same way (bottom 0, middle about half, top full)", bv[0] == 0.0 and absf(bv[1] - 0.55) < 0.05 and bv[2] == 1.0, str(bv))
	# no stuck input: the app going to the background releases every held pedal
	_touch_el(gas, 1, true)
	_touch_el(brake, 2, true)
	var both := gas.is_held() and brake.is_held() and gas.value > 0.0 and brake.value > 0.0
	gas.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	brake.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check("app sent to the background releases held pedals (no stuck throttle or brake)",
		both and not gas.is_held() and not brake.is_held() and gas.value == 0.0 and brake.value == 0.0, "")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ctl.layout.file_path))
	ctl.layout.file_path = file0
	ctl.cancel_all_input()


func _touch_el(el: UiElement, index: int, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = el.size * 0.5 if el.size.x > 0.0 else Vector2(10, 10)
	e.pressed = pressed
	el._gui_input(e)


func test_language() -> void:
	var saved := FileAccess.file_exists(I18n.FILE)
	check("default language is Latin American Spanish", I18n.DEFAULT == "es_419" and (saved or I18n.current() == "es_419"),
		"current %s, saved file %s" % [I18n.current(), saved])
	I18n.set_language("es_419", false)
	# every control name, label, menu and message in the table is translated
	var ctl: DrivingControls = main.controls
	var missing := PackedStringArray()
	var keys := ["RESUME", "EDIT CONTROL LAYOUT", "FRAME CAP: %d FPS", "LANGUAGE: %s", "RESET TRUCK…", "BACK TO INSPECTION",
		"PAUSED", "MENU", "LANGUAGE", "BACK", "RESET TRUCK?", "RESET TRUCK", "CANCEL", "SAVE", "RESET\nCONTROL", "RESET\nALL",
		"ENGINE\nSTART\nSTOP", "HOLD", "ENG", "%s view   %d FPS (cap %d)", "TRIP %.1f km   %d:%02d:%02d",
		"Press ENGINE START/STOP, select D, then press the accelerator", "Stop the truck before selecting %s",
		"Reverse selected – slowing to a stop, then reversing", "Cruise control set: %d km/h", "Hill-hold on", "Chase", "Cabin", "Wheel",
		"EDIT LAYOUT – drag a control to move it · drag its corner square or pinch to resize"]
	for id in ctl.element_ids():
		keys.append(ctl.element_name(id))
	for k in keys:
		if I18n.t(k) == k:
			missing.append(k)
	check("Spanish: all control names, menus, HUD labels and messages translated", missing.is_empty(), ", ".join(missing))
	check("Spanish: formatted texts keep their placeholders", (I18n.t("Cruise control set: %d km/h") % 60) == "Control crucero fijado: 60 km/h"
		and (I18n.t("TRIP %.1f km   %d:%02d:%02d") % [1.25, 0, 5, 9]).begins_with("VIAJE 1.2"), "")
	# the language item in the pause menu
	main.open_menu("PAUSED")
	var item: UiButton = main.menu.item_button("language")
	check("pause menu has a language item, showing the current language", item != null and I18n.t("LANGUAGE: %s") % "X" == "IDIOMA: X"
		and item.text.begins_with("IDIOMA: ESPA"), item.text if item else "no item")
	main._on_menu("language")
	var b_en: UiButton = main.menu.item_button("lang_en")
	var b_es: UiButton = main.menu.item_button("lang_es_419")
	check("language menu lists Spanish (current, lit) and English", b_en != null and b_es != null and b_es.lit and not b_en.lit, "")
	var prev_cfg := ConfigFile.new()
	var had_cfg := prev_cfg.load(I18n.FILE) == OK
	main._on_menu("lang_en")
	var cfg := ConfigFile.new()
	var stored := str(cfg.get_value("general", "language", "")) if cfg.load(I18n.FILE) == OK else "(no file)"
	check("choosing English applies it everywhere and saves the preference",
		I18n.current() == "en" and TranslationServer.get_locale().begins_with("en") and I18n.t("RESUME") == "RESUME"
		and stored == "en" and main.message_label.text == "Language: English" and main.menu.item_button("resume") != null,
		"locale %s, stored %s, message '%s'" % [TranslationServer.get_locale(), stored, main.message_label.text])
	check("saved preference is read back", I18n.load_saved() == "en", I18n.load_saved())
	main._on_menu("language")
	main._on_menu("lang_es_419")
	check("back to Spanish: saved, menu and messages in Spanish", I18n.current() == "es_419" and I18n.load_saved() == "es_419"
		and I18n.t("RESUME") == "CONTINUAR" and main.message_label.text == "Idioma: Español (Latinoamérica)", main.message_label.text)
	main.input.do_action("seatbelt")
	var msg: String = main.message_label.text
	main.input.do_action("seatbelt")
	check("driving messages appear in the selected language", msg == "Cinturón abrochado" or msg == "Cinturón desabrochado", msg)
	main.close_menu()
	if not had_cfg:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(I18n.FILE)) # leave no file behind
	await _ticks(2)


# ------------------------------------------------------------------ M7: CPU cost of the simulation

func test_cost() -> void:
	place(Vector3(0.0, 0.0, -900.0))
	drive_off()
	truck.throttle_input = 0.8
	truck.steer_input = 0.2
	await _seconds(2.0)
	var total := 0
	var n := 0
	var worst := 0
	for i in 600:
		var t0 := Time.get_ticks_usec()
		truck._physics_process(1.0 / Engine.physics_ticks_per_second)
		var t := Time.get_ticks_usec() - t0
		total += t
		worst = maxi(worst, t)
		n += 1
		await get_tree().physics_frame
	var avg := float(total) / n
	print("DRIVETEST: info vehicle script cost on this CPU: avg %.0f µs, worst %d µs per physics tick (60 Hz -> %.2f ms per second of driving)" % [avg, worst, avg * 60.0 / 1000.0])
	check("vehicle simulation is cheap (< 1 ms per tick here)", avg < 1000.0, "avg %.0f µs" % avg)
	truck.throttle_input = 0.0
	truck.steer_input = 0.0



# ------------------------------------------------------------------ physics measurements (F2)
# `-- --drivetest --measure` runs only these. They MEASURE the current handling and print it; they
# change no physics value and pass or fail nothing (the 150 checks above are unchanged). Extra flat
# and 7 % downhill strips are added to the test area for them (test geometry only).

const M_STRIP_X := -960.0 ## 10 km flat strip along +z (top at y = 0)
const M_DOWN_X := 960.0 ## 4 km downhill strip, 7 %, along +z
const M_DOWN_GRADE := 0.07
const M_CIRCLE := Vector3(-500.0, 0.0, 300.0) ## centre of the R 250 m circle
const M_R := 250.0
var _mlines: Array[String] = []
var _mres := {} ## measured values by name, for the F4 checks


func _m(label: String, value: String) -> void:
	_mlines.append("%s: %s" % [label, value])
	print("MEASURE: %s: %s" % [label, value])


func _m_strip(pos: Vector3, size: Vector3, basis := Basis()) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	main.add_child(body)
	body.global_transform = Transform3D(basis, pos)


## Surface point of the downhill strip at z.
func _m_down_y(z: float) -> float:
	return (3000.0 - z) * M_DOWN_GRADE


func _m_running(xf: Transform3D, kmh: float) -> void:
	place(xf.origin)
	truck.drivetrain.start_engine(true)
	truck.place(xf, kmh / 3.6)
	truck.drivetrain.set_selector("D", kmh / 3.6)
	truck.handbrake = false


func _m_hold(target_kmh: float) -> void:
	var e := target_kmh - truck.speed_kmh()
	truck.throttle_input = clampf(e * 0.25, 0.0, 1.0)
	truck.brake_input = clampf(-e * 0.2, 0.0, 1.0)


func _m_vel() -> Vector2:
	var b := truck.global_transform.basis
	return Vector2(truck.linear_velocity.dot(b.x), truck.linear_velocity.dot(b.z)) # (lateral + left, forward)


func _m_beta_deg() -> float:
	var v := _m_vel()
	return rad_to_deg(atan2(v.x, maxf(absf(v.y), 0.5))) if v.length() > 1.0 else 0.0


## `--whatif=name=value,...`: try a proposal. The values are set on the loaded config in memory
## for this run only (nothing is saved). torque_scale=k multiplies the torque curve. Works with
## --measure and with the normal checks.
func _apply_whatif() -> void:
	var c := truck.config
	for a: String in OS.get_cmdline_user_args():
		if not a.begins_with("--whatif="):
			continue
		for kv: String in a.trim_prefix("--whatif=").split(",", false):
			var parts := kv.split("=")
			if parts[0] == "torque_curve": # values separated by ';'
				c.torque_nm = PackedFloat32Array(Array(parts[1].split(";")).map(func(x): return float(x)))
			elif parts[0] == "torque_scale":
				var tq := c.torque_nm.duplicate()
				for k in tq.size():
					tq[k] *= float(parts[1])
				c.torque_nm = tq
			elif parts[0] in c:
				c.set(parts[0], float(parts[1]))
			else:
				push_error("whatif: no config value %s" % parts[0])
				continue
			_m("what-if", "%s = %s" % [parts[0], parts[1]])


## Development: only the flat strip and the acceleration measurement (`--dtonly=measure_accel_only`).
func measure_accel_only() -> void:
	_m_strip(Vector3(M_STRIP_X, -1.0, 4000.0), Vector3(30.0, 2.0, 10000.0))
	await _ticks(2)
	await _m_accel()


var _m_ready := false


## The flat 10 km strip and the 7 % downhill strip (test geometry, added once).
func _m_setup() -> void:
	if _m_ready:
		return
	_m_ready = true
	_m_strip(Vector3(M_STRIP_X, -1.0, 4000.0), Vector3(30.0, 2.0, 10000.0))
	var th := atan(M_DOWN_GRADE)
	var bas := Basis(Vector3.RIGHT, th)
	_m_strip(Vector3(M_DOWN_X, _m_down_y(1000.0), 1000.0) - bas.y * 1.0, Vector3(30.0, 2.0, 4000.0 / cos(th) + 20.0), bas)
	await _ticks(2)


func measure_physics() -> void:
	var c := truck.config
	_m("truck", "mass %.0f kg, peak torque %.0f N·m, gears %d, final drive %.2f, wheel radius %.2f m, speed limit %.0f km/h" % [
		c.mass, Array(c.torque_nm).max(), c.gear_ratios.size(), c.final_drive, c.wheel_radius, c.speed_limit_kmh])
	var pk := 0.0
	for k in c.torque_rpm.size():
		pk = maxf(pk, c.torque_nm[k] * c.torque_rpm[k] * TAU / 60.0)
	_m("power", "peak %.0f kW, %.1f kW/t unladen" % [pk / 1000.0, pk / c.mass])
	var bf := (2.0 * c.brake_torque_front + 2.0 * c.brake_torque_rear) / c.wheel_radius
	_m("brake capacity", "%.0f kN = %.2f g at the unladen mass (grip %.2f)" % [bf / 1000.0, bf / (c.mass * 9.8), c.grip])
	var top_theory := c.max_rpm / 60.0 * TAU / (c.gear_ratios[c.gear_ratios.size() - 1] * c.final_drive) * c.wheel_radius * 3.6
	_m("top gear at the governor", "%.0f km/h (without the limiter)" % top_theory)
	await _m_setup()
	await _m_accel()
	await _m_top_speed()
	await _m_downhill()
	await _m_brake_straight()
	await _m_steer_step()
	await _m_steer_rates()
	await _m_brake_and_steer()
	await _m_brake_in_curve()
	await _m_rollover()
	await _m_banks()
	await _m_trip()
	print("MEASURE: ---- summary ----")
	for l in _mlines:
		print("MEASURE| ", l)


## Full throttle from rest on the flat (D, limiter on): times to 30 / 50 / 60 / 80 / 88 km/h.
func _m_accel() -> void:
	place(Vector3(M_STRIP_X, 0.0, -950.0))
	drive_off()
	await _seconds(0.5)
	truck.throttle_input = 1.0
	var marks := [30.0, 50.0, 60.0, 80.0, 88.0, 100.0]
	var times := {}
	var t := 0.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	var z0 := truck.global_position.z
	var d80 := -1.0
	while t < 120.0 and times.size() < marks.size():
		await get_tree().physics_frame
		t += dt
		for m: float in marks:
			if not times.has(m) and truck.speed_kmh() >= m:
				times[m] = t
				if m == 80.0:
					d80 = truck.global_position.z - z0
	var parts := PackedStringArray()
	for m: float in marks:
		parts.append("0–%.0f %s" % [m, ("%.1f s" % times[m]) if times.has(m) else "not reached"])
	_m("acceleration, flat, full throttle", ", ".join(parts) + ", %.0f m to 80 km/h" % d80)
	_mres["t80"] = times.get(80.0, INF)
	truck.throttle_input = 0.0


## Top speed on the flat with the limiter (as it is) and, for the measurement only, with the
## limiter raised (the config value is restored afterwards).
func _m_top_speed(limited_only := false) -> void:
	var c := truck.config
	var keep := c.speed_limit_kmh
	for lim: float in ([keep] if limited_only else [keep, 250.0]):
		c.speed_limit_kmh = lim
		_m_running(Transform3D(Basis(), Vector3(M_STRIP_X, 0.0, -950.0)), 80.0)
		truck.throttle_input = 1.0
		var vmax := 0.0
		var t := 0.0
		while t < 200.0 and truck.global_position.z < 8900.0:
			await get_tree().physics_frame
			t += 1.0 / Engine.physics_ticks_per_second
			vmax = maxf(vmax, truck.speed_kmh())
		_m("top speed, flat, limiter %s" % ("%.0f km/h" % lim if lim < 200.0 else "off"), "%.1f km/h (after %.0f s, %.1f km)" % [vmax, t, (truck.global_position.z + 950.0) / 1000.0])
		if lim < 200.0:
			_mres["top_limited"] = vmax
		truck.throttle_input = 0.0
	c.speed_limit_kmh = keep


## 7 % downhill, 3.5 km, starting at 60 km/h in D: (a) coasting (no pedals), (b) the driver
## holding 80 km/h with the service brake only. Speed every 500 m, peak brake use.
func _m_downhill() -> void:
	for mode: String in ["coast", "hold 80 with the brake"]:
		var z := -950.0
		var xf := Transform3D(Basis(Vector3.RIGHT, atan(M_DOWN_GRADE)), Vector3(M_DOWN_X, _m_down_y(z), z))
		_m_running(xf, 60.0)
		var marks := PackedStringArray()
		var next := 500.0
		var vmax := 0.0
		var brake_sum := 0.0
		var ret_max := 0.0
		var n := 0
		var t := 0.0
		while truck.global_position.z < 2550.0 and t < 400.0:
			await get_tree().physics_frame
			t += 1.0 / Engine.physics_ticks_per_second
			if mode != "coast":
				truck.throttle_input = 0.0
				truck.brake_input = clampf((truck.speed_kmh() - 80.0) * 0.15, 0.0, 1.0)
				brake_sum += truck.brake_input
				n += 1
			vmax = maxf(vmax, truck.speed_kmh())
			ret_max = maxf(ret_max, truck.drivetrain.retarder)
			if truck.global_position.z - z >= next:
				marks.append("%.0f m %.0f" % [next, truck.speed_kmh()])
				next += 500.0
		_m("downhill 7 %%, %s" % mode, "km/h at %s; max %.1f km/h; gear %s, %.0f rpm%s; retarder up to %.0f %%" % [", ".join(marks), vmax, truck.drivetrain.gear_label(), truck.drivetrain.rpm,
			(", mean brake %.0f %%" % (100.0 * brake_sum / maxf(n, 1))) if n > 0 else "", 100.0 * ret_max])
		if mode == "coast":
			_mres["down_max"] = vmax
			_mres["down_retarder"] = ret_max
			_mres["down_dist"] = truck.global_position.z - z
		truck.brake_input = 0.0


## Full braking in a straight line from 80 km/h: brake pressure build-up, distance, mean and peak
## deceleration, ABS activity, locked wheels, drift and yaw.
func _m_brake_straight() -> void:
	_m_running(Transform3D(Basis(), Vector3(M_STRIP_X, 0.0, -900.0)), 80.0)
	await _ticks(30)
	var z0 := truck.global_position.z
	var v0 := truck.linear_velocity.length()
	truck.throttle_input = 0.0
	truck.brake_input = 1.0
	var t := 0.0
	var t90 := -1.0
	var peak := 0.0
	var prev_v := v0
	var abs_ticks := 0
	var locked := 0
	var dt := 1.0 / Engine.physics_ticks_per_second
	var t_t := 0.0
	while truck.speed_kmh() > 0.5 and t < 30.0:
		await get_tree().physics_frame
		t += dt
		if t90 < 0.0 and truck.brake_pressure >= 0.9:
			t90 = t
		var v := truck.linear_velocity.length()
		var a := (prev_v - v) / dt
		prev_v = v
		if t > 0.05:
			peak = maxf(peak, a)
		if truck.abs_active():
			abs_ticks += 1
		for w in truck.wheels:
			if absf(w.omega) < 0.05 and truck.speed_kmh() > 10.0:
				locked += 1
		if t_t == 0.0 and truck.speed_kmh() < 40.0:
			t_t = t
	var dist := truck.global_position.z - z0
	_m("brake pressure 0 → 90 %", "%.2f s (brake_lag %.2f s)" % [t90, truck.config.brake_lag])
	_m("full braking 80 → 0 km/h, straight", "%.1f m, %.1f s, mean %.2f m/s² (%.2f g), peak %.2f m/s², ABS active %.1f s, locked wheel-ticks %d, drift %.2f m, yaw %.2f°" % [
		dist, t, v0 * v0 / (2.0 * dist), v0 * v0 / (2.0 * dist) / 9.8, peak, abs_ticks / 60.0, locked, truck.global_position.x - M_STRIP_X, rad_to_deg(truck.global_rotation.y)])
	_mres["brake"] = {"decel": v0 * v0 / (2.0 * dist), "dist": dist, "locked": locked, "drift": absf(truck.global_position.x - M_STRIP_X), "yaw": absf(rad_to_deg(truck.global_rotation.y)), "t90": t90}
	truck.brake_input = 0.0


## Steering step at 80 km/h, no brake: half and full input. Road-wheel angle rate, peak and steady
## lateral acceleration, yaw rate and body slip angle.
func _m_steer_step() -> void:
	for u: float in [0.5, 1.0]:
		_m_running(Transform3D(Basis(), Vector3(-200.0, 0.0, -900.0)), 80.0)
		await _ticks(20)
		var t := 0.0
		var dt := 1.0 / Engine.physics_ticks_per_second
		var rate := 0.0
		var prev := truck.steer_angle
		var lat_peak := 0.0
		var beta := 0.0
		var r_peak := 0.0
		var lat_end := 0.0
		while t < 4.0:
			_m_hold(80.0)
			truck.steer_input = u
			await get_tree().physics_frame
			t += dt
			rate = maxf(rate, absf(truck.steer_angle - prev) / dt)
			prev = truck.steer_angle
			var lat := absf(truck.angular_velocity.y) * truck.linear_velocity.length()
			lat_peak = maxf(lat_peak, lat)
			lat_end = lat
			beta = maxf(beta, absf(_m_beta_deg()))
			r_peak = maxf(r_peak, absf(rad_to_deg(truck.angular_velocity.y)))
		_m("steering step %.0f %% at 80 km/h" % (u * 100.0), "road wheels %.1f° (rate up to %.1f °/s), lateral %.2f g peak / %.2f g after 4 s, yaw rate peak %.1f °/s, body slip up to %.1f°" % [
			rad_to_deg(truck.steer_angle), rad_to_deg(rate), lat_peak / 9.8, lat_end / 9.8, r_peak, beta])
		truck.steer_input = 0.0
		truck.throttle_input = 0.0
		truck.brake_input = 0.0


## Full braking from 80 km/h with a steering input at the same moment (half and full): does the
## truck rotate more than its path (body slip), how fast does it yaw, how far does the heading turn.
## Body slip split by speed: a large slip angle near a stop with the wheel turned is the turning
## geometry (and the steering limit opening as the speed falls), not a slide; above 30 km/h it is.
func _m_slip_track(st: Dictionary) -> void:
	var b := absf(_m_beta_deg())
	var kmh := truck.speed_kmh()
	if b > float(st.get("peak", -1.0)):
		st["peak"] = b
		st["peak_kmh"] = kmh
	if kmh > 30.0:
		st["fast"] = maxf(float(st.get("fast", 0.0)), b)
		st["steer_fast"] = maxf(float(st.get("steer_fast", 0.0)), absf(rad_to_deg(truck.steer_angle)))
	st["steer"] = maxf(float(st.get("steer", 0.0)), absf(rad_to_deg(truck.steer_angle)))
	if not st.has("steer0"):
		st["steer0"] = absf(rad_to_deg(truck.steer_angle))


func _m_slip_text(st: Dictionary) -> String:
	return "; slip peak at %.0f km/h, above 30 km/h up to %.1f°; road wheels %.1f° → up to %.1f° as the speed fell" % [
		float(st.get("peak_kmh", 0.0)), float(st.get("fast", 0.0)), float(st.get("steer0", 0.0)), float(st.get("steer", 0.0))]


func _m_brake_and_steer() -> void:
	for u: float in [0.5, 1.0]:
		_m_running(Transform3D(Basis(), Vector3(-200.0, 0.0, -900.0)), 80.0)
		await _ticks(20)
		var y0 := truck.global_rotation.y
		var t := 0.0
		var dt := 1.0 / Engine.physics_ticks_per_second
		var beta := 0.0
		var r_peak := 0.0
		var lat_peak := 0.0
		var abs_t := 0.0
		var st := {}
		truck.throttle_input = 0.0
		truck.brake_input = 1.0
		while truck.speed_kmh() > 3.0 and t < 20.0:
			truck.steer_input = u
			await get_tree().physics_frame
			t += dt
			_m_slip_track(st)
			beta = maxf(beta, absf(_m_beta_deg()))
			r_peak = maxf(r_peak, absf(rad_to_deg(truck.angular_velocity.y)))
			lat_peak = maxf(lat_peak, absf(truck.angular_velocity.y) * truck.linear_velocity.length())
			if truck.abs_active():
				abs_t += dt
		st["heading"] = rad_to_deg(absf(wrapf(truck.global_rotation.y - y0, -PI, PI)))
		_mres["brake_steer_%d" % roundi(u * 100.0)] = st
		_m("full brake + steering %.0f %% at 80 km/h" % (u * 100.0), "stopped in %.1f s, heading turned %.0f°, yaw rate peak %.1f °/s, body slip up to %.1f°%s, lateral up to %.2f g, ABS %.1f s%s" % [
			t, rad_to_deg(absf(wrapf(truck.global_rotation.y - y0, -PI, PI))), r_peak, beta, " (SPIN)" if beta > 15.0 else "", lat_peak / 9.8, abs_t, _m_slip_text(st)])
		truck.steer_input = 0.0
		truck.brake_input = 0.0


## Steady on a R 250 m circle at 80 km/h (steering found by a curvature controller), then full
## braking with the steering wheel held: body slip, yaw rate against the steady value, how far the
## truck leaves the circle (+ = wide), spin.
func _m_brake_in_curve() -> void:
	var start := M_CIRCLE - Vector3(M_R, 0.0, 0.0) # heading +z, the centre to the left (+x): left turn
	_m_running(Transform3D(Basis(), start), 80.0)
	var dt := 1.0 / Engine.physics_ticks_per_second
	var t := 0.0
	var u := 0.0
	var steady_r := 0.0
	var steady_off := 0.0
	var d_i := 0.0
	var r_lo := INF
	var r_hi := -INF
	while t < 20.0:
		_m_hold(80.0)
		var p := Vector2(truck.global_position.x - M_CIRCLE.x, truck.global_position.z - M_CIRCLE.z)
		var off := p.length() - M_R
		var v := maxf(truck.linear_velocity.length(), 1.0)
		var k_act := truck.angular_velocity.y / v
		var k_des := 1.0 / M_R + clampf(off, -5.0, 5.0) * 0.0005 # steer in when wide
		# two loops: the road-wheel angle the path needs (geometric angle + an integral on the
		# curvature error) and the input that gives that angle (the input → angle map is steep
		# near the centre at speed, so the input is found on the angle, not on the yaw rate)
		d_i += (k_des - k_act) * truck.wheelbase * 2.0 * dt
		var d_des := atan(truck.wheelbase * k_des) + d_i
		u = clampf(u + (d_des - truck.steer_angle) * 20.0 * dt, -1.0, 1.0)
		truck.steer_input = u
		await get_tree().physics_frame
		t += dt
		if t > 10.0:
			steady_r = rad_to_deg(truck.angular_velocity.y)
			steady_off = off
			r_lo = minf(r_lo, steady_r)
			r_hi = maxf(r_hi, steady_r)
	var y0 := truck.global_rotation.y
	_m("steady R %.0f m at %.0f km/h" % [M_R, truck.speed_kmh()], "steering input %.2f, road wheels %.1f°, yaw rate %.2f °/s, lateral %.2f g, off the circle %.2f m, body slip %.1f°" % [
		u, rad_to_deg(truck.steer_angle), steady_r, deg_to_rad(steady_r) * truck.linear_velocity.length() / 9.8, steady_off, _m_beta_deg()]
		+ ", yaw rate over the last 10 s %.2f…%.2f °/s (steady: v/R = %.2f °/s)" % [r_lo, r_hi, rad_to_deg(truck.linear_velocity.length() / M_R)])
	truck.throttle_input = 0.0
	truck.brake_input = 1.0
	t = 0.0
	var beta := 0.0
	var r_ratio := 0.0
	var wide := -INF
	var inside := INF
	var st := {}
	while truck.speed_kmh() > 3.0 and t < 20.0:
		truck.steer_input = u # the driver holds the wheel
		await get_tree().physics_frame
		t += dt
		_m_slip_track(st)
		beta = maxf(beta, absf(_m_beta_deg()))
		var v := truck.linear_velocity.length()
		if v > 5.0:
			# yaw rate against what the same steering gives on the path at this speed (v / R)
			r_ratio = maxf(r_ratio, absf(truck.angular_velocity.y) / (v / M_R))
		var p := Vector2(truck.global_position.x - M_CIRCLE.x, truck.global_position.z - M_CIRCLE.z)
		wide = maxf(wide, p.length() - M_R)
		inside = minf(inside, p.length() - M_R)
	st["beta"] = beta
	st["r_ratio"] = r_ratio
	st["wide"] = wide
	st["inside"] = -inside
	st["heading"] = rad_to_deg(absf(wrapf(truck.global_rotation.y - y0, -PI, PI)))
	_mres["curve"] = st
	_m("full braking in the R %.0f m curve from 80 km/h, wheel held" % M_R, "stopped in %.1f s, heading turned %.0f°, body slip up to %.1f°%s, yaw rate up to %.2f × v/R, left the circle %.2f m wide / %.2f m inside%s" % [
		t, rad_to_deg(absf(wrapf(truck.global_rotation.y - y0, -PI, PI))), beta, " (SPIN)" if beta > 15.0 else "", r_ratio, wide, -inside, _m_slip_text(st)])
	truck.brake_input = 0.0
	truck.steer_input = 0.0


## Rollover: hard steering manoeuvres on the flat (accelerator held at the speed), the largest roll
## angle, the lowest wheel load and whether the truck tipped over (up vector < 0.3). Steps: full
## lock; fishhook (full lock one way for 1 s, then full the other way).
func _m_rollover() -> void:
	_mres["rollover"] = []
	for sc: Array in [[50.0, "step"], [70.0, "step"], [90.0, "step"], [60.0, "fishhook"], [80.0, "fishhook"], [90.0, "fishhook"]]:
		var kmh: float = sc[0]
		_m_running(Transform3D(Basis(), Vector3(-200.0, 0.0, -900.0)), kmh)
		await _ticks(20)
		var t := 0.0
		var dt := 1.0 / Engine.physics_ticks_per_second
		var roll := 0.0
		var min_load := INF
		var tipped := false
		while t < 6.0:
			var u := 1.0
			if sc[1] == "fishhook":
				u = 1.0 if t < 1.0 else -1.0
			truck.steer_input = u
			truck.throttle_input = 0.6 if truck.speed_kmh() < kmh else 0.0
			await get_tree().physics_frame
			t += dt
			var up := truck.global_transform.basis.y
			roll = maxf(roll, rad_to_deg(acos(clampf(up.y, -1.0, 1.0))))
			for w in truck.wheels:
				min_load = minf(min_load, w.load_n)
			if up.y < 0.3:
				tipped = true
				break
		_m("rollover, %s at %.0f km/h" % [sc[1], kmh], "max roll %.1f°, lowest wheel load %.0f N%s" % [roll, min_load, " — TIPPED OVER" if tipped else ""])
		(_mres["rollover"] as Array).append([kmh, sc[1], roll, tipped])
		truck.steer_input = 0.0
		truck.throttle_input = 0.0


const M_BANKS := [15.0, 20.0, 30.0, 40.0, 45.0, 50.0, 55.0, 60.0] ## side slopes (°), one 600 m strip each


## Surface frame of side-slope strip k: heading +z, the truck's left (+x) uphill.
func _m_bank_xf(k: int) -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, deg_to_rad(M_BANKS[k])), Vector3(3000.0 + 400.0 * k, 0.0, 0.0))


func _m_make_banks() -> void:
	for k in M_BANKS.size():
		var xf := _m_bank_xf(k)
		_m_strip(xf.origin - xf.basis.y * 1.0, Vector3(200.0, 2.0, 600.0), xf.basis)


## Rollover on side slopes (the steering limit keeps the truck upright on the flat, so this is
## where it can tip, as on a road edge or an embankment): (a) tilt table: parked across the slope,
## the steepest angle it stands on; (b) turning uphill across a slope with full lock, where the
## cornering force and the slope add up.
func _m_banks() -> void:
	_m_make_banks()
	await _ticks(2)
	var stands := -1.0
	var tips_at := -1.0
	for k in M_BANKS.size():
		var xf := _m_bank_xf(k)
		place(Vector3(0.0, 0.0, -900.0))
		truck.place(Transform3D(xf.basis, xf.origin + xf.basis.y * 0.05))
		truck.handbrake = true
		var tipped := false
		for i in int(4.0 * Engine.physics_ticks_per_second):
			await get_tree().physics_frame
			if truck.global_transform.basis.y.y < 0.3:
				tipped = true
				break
		if tipped and tips_at < 0.0:
			tips_at = M_BANKS[k]
		if not tipped and tips_at < 0.0:
			stands = M_BANKS[k]
	_m("tilt table (parked across a side slope)", "stands on %.0f°, tips over at %s" % [stands, ("%.0f°" % tips_at) if tips_at > 0.0 else "none up to %.0f°" % M_BANKS[M_BANKS.size() - 1]])
	_mres["tilt_stands"] = stands
	_mres["tilt_tips"] = tips_at
	_mres["bank_turn"] = []
	for sc: Array in [[0, 40.0], [0, 60.0], [1, 40.0], [1, 60.0]]:
		var xf := _m_bank_xf(sc[0])
		var kmh: float = sc[1]
		_m_running(Transform3D(xf.basis, xf.origin + xf.basis.z * -250.0 + xf.basis.y * 0.05), kmh)
		await _ticks(20)
		var t := 0.0
		var roll := 0.0
		var tipped := false
		while t < 5.0:
			truck.steer_input = 1.0 # uphill
			truck.throttle_input = 0.6 if truck.speed_kmh() < kmh else 0.0
			await get_tree().physics_frame
			t += 1.0 / Engine.physics_ticks_per_second
			var up := truck.global_transform.basis.y
			roll = maxf(roll, rad_to_deg(acos(clampf(up.dot(xf.basis.y), -1.0, 1.0))))
			if up.y < 0.3:
				tipped = true
				break
		_m("full lock uphill across a %.0f° side slope at %.0f km/h" % [M_BANKS[sc[0]], kmh], "max roll against the slope %.1f°%s, %.0f km/h at the end" % [roll, " — TIPPED OVER" if tipped else ", upright", truck.speed_kmh()])
		(_mres["bank_turn"] as Array).append([M_BANKS[sc[0]], kmh, roll, tipped])
		truck.steer_input = 0.0
		truck.throttle_input = 0.0


const M_KERB := Vector3(0.0, 0.0, 2500.0) ## kerb test area (flat floor + a kerb along z)


## Tripped rollover: the truck slides sideways (as after losing it in a corner) into a kerb along
## its side. Kerb 0.25 m and 0.5 m high, side speed 20 / 35 / 50 km/h.
func _m_trip() -> void:
	_m_strip(M_KERB + Vector3(0.0, -1.0, 0.0), Vector3(200.0, 2.0, 200.0))
	_mres["trip"] = []
	var heights := [0.25, 0.5]
	for k in heights.size():
		var hk: float = heights[k]
		var at := M_KERB + Vector3(-60.0 + 60.0 * k, 0.0, 0.0)
		_m_strip(at + Vector3(-4.0, hk * 0.5, 0.0), Vector3(0.6, hk, 40.0)) # kerb 4 m to the truck's right (-x)
	await _ticks(2)
	for k in heights.size():
		for side_kmh: float in [20.0, 35.0, 50.0]:
			var at := M_KERB + Vector3(-60.0 + 60.0 * k, 0.0, 0.0)
			place(at)
			truck.place(Transform3D(Basis(), at), 0.0)
			truck.handbrake = false
			truck.linear_velocity = Vector3(-side_kmh / 3.6, 0.0, 0.0)
			var roll := 0.0
			var tipped := false
			for i in int(5.0 * Engine.physics_ticks_per_second):
				await get_tree().physics_frame
				var up := truck.global_transform.basis.y
				roll = maxf(roll, rad_to_deg(acos(clampf(up.y, -1.0, 1.0))))
				if up.y < 0.3:
					tipped = true
			_m("sliding sideways into a %.2f m kerb at %.0f km/h" % [heights[k], side_kmh], "max roll %.0f°%s" % [roll, " — TIPPED OVER" if tipped else ", stays on its wheels"])
			(_mres["trip"] as Array).append([heights[k], side_kmh, roll, tipped])


## Road-wheel steering rate at 10 / 50 / 80 km/h: full input from straight ahead, coasting.
func _m_steer_rates() -> void:
	var parts := PackedStringArray()
	for kmh: float in [10.0, 50.0, 80.0]:
		_m_running(Transform3D(Basis(), Vector3(-200.0, 0.0, -900.0)), kmh)
		await _ticks(10)
		var prev := truck.steer_angle
		var rate := 0.0
		for i in 30:
			truck.steer_input = 1.0
			await get_tree().physics_frame
			rate = maxf(rate, absf(truck.steer_angle - prev) * Engine.physics_ticks_per_second)
			prev = truck.steer_angle
		truck.steer_input = 0.0
		_mres["steer_rate_%d" % roundi(kmh)] = rad_to_deg(rate)
		parts.append("%.0f km/h %.1f °/s" % [kmh, rad_to_deg(rate)])
	_m("road-wheel steering rate", ", ".join(parts))


# ------------------------------------------------------------------ handling (F4)

## Regression checks for the handling targets of phase F4 (tractor alone, 8.2 t), with the same
## measurements as `--measure`: acceleration, top speed, the retarder on a long 7 % downhill,
## straight emergency braking, braking in a R 250 m curve and with the wheel turned at 80 km/h,
## steering rate by speed, the steering angle while braking, and rollover (still possible).
func test_handling() -> void:
	await _m_setup()
	await _m_accel()
	var t80: float = _mres["t80"]
	check("0–80 km/h, tractor alone: 13–20 s (stronger engine, 8 Dec 2026)", t80 >= 13.0 and t80 <= 20.0, "%.1f s (was 20.4 s)" % t80)
	await _m_top_speed(true)
	var top: float = _mres["top_limited"]
	check("top speed on the flat: well above the old 90 km/h, at most the configurable ceiling + 1 km/h", top > 105.0 and top <= truck.config.speed_limit_kmh + 1.0, "%.1f km/h (ceiling %.0f)" % [top, truck.config.speed_limit_kmh])
	await _m_downhill()
	check("long 7 % downhill (3.5 km) without the pedals: the retarder holds ≤ 92 km/h",
		float(_mres["down_max"]) <= 92.0 and float(_mres["down_retarder"]) > 0.1 and float(_mres["down_dist"]) > 3400.0,
		"max %.1f km/h (was 121), retarder up to %.0f %%, %.0f m" % [_mres["down_max"], 100.0 * float(_mres["down_retarder"]), _mres["down_dist"]])
	await _m_brake_straight()
	var b: Dictionary = _mres["brake"]
	# Phase F: the retarder now comes in with the brake pedal (blending), so full braking from 80 km/h
	# averages a little more (6.6 m/s² instead of 6.4); still well below the tyre grip (no locking).
	check("emergency braking 80 → 0 km/h straight: 5.5–7.0 m/s², no locked wheel, straight",
		b.decel >= 5.5 and b.decel <= 7.0 and b.locked == 0 and b.drift < 0.3 and b.yaw < 1.0,
		"mean %.2f m/s² (was 6.93), %.1f m, locked wheel-ticks %d, drift %.2f m, yaw %.2f°" % [b.decel, b.dist, b.locked, b.drift, b.yaw])
	check("air-brake pressure: 90 % in 0.35–0.5 s", b.t90 >= 0.35 and b.t90 <= 0.5, "%.2f s" % b.t90)
	await _m_brake_in_curve()
	var cv: Dictionary = _mres["curve"]
	check("hard braking in a R 250 m curve from 80 km/h, wheel held: side slip < 3°, no spin",
		cv.beta < 3.0 and cv.r_ratio < 6.0 and cv.heading < 30.0,
		"side slip up to %.1f° (was 52°), yaw rate up to %.1f × v/R, heading turned %.0f° (was 68°)" % [cv.beta, cv.r_ratio, cv.heading])
	check("braking in the curve: the road-wheel angle does not open while the truck is still fast",
		float(cv.get("steer_fast", 0.0)) < float(cv.steer0) + 1.0 and cv.inside < 3.5 and cv.wide < 1.0,
		"%.1f° at the start, up to %.1f° above 30 km/h; %.1f m inside / %.1f m wide of the curve" % [cv.steer0, cv.get("steer_fast", 0.0), cv.inside, cv.wide])
	await _m_brake_and_steer()
	for u: int in [50, 100]:
		var bs: Dictionary = _mres["brake_steer_%d" % u]
		# (correction round: 100 % steering now turns past the old limit while braking too: < 7°, was
		#  < 5°; a spin was 37°)
		check("full braking with %d %% steering at 80 km/h: no spin (side slip above 30 km/h < 7°)" % u,
			float(bs.get("fast", 0.0)) < 7.0,
			"side slip above 30 km/h %.1f° (was 37°), heading turned %.0f° until the stop" % [bs.get("fast", 0.0), bs.heading])
	await _m_steer_rates()
	var r10: float = _mres["steer_rate_10"]
	var r50: float = _mres["steer_rate_50"]
	var r80: float = _mres["steer_rate_80"]
	# Scania phase: the parking-speed rate is 30 °/s (was 40, "too quick at low speed"), so the band
	# for 10 km/h is now 25–31 °/s (was ≥ 35); the 80 km/h band is unchanged.
	check("steering gets slower with speed: 10 km/h 25–31 °/s, 80 km/h ≤ 10.5 °/s, in order",
		r10 >= 25.0 and r10 <= 31.0 and r80 <= 10.5 and r80 >= 6.0 and r10 > r50 and r50 > r80, "10 km/h %.1f, 50 km/h %.1f, 80 km/h %.1f °/s (F2: 40 at every speed; F4: 40 / – / 10)" % [r10, r50, r80])
	await _m_rollover()
	var upright := true
	for ro: Array in _mresp("rollover"):
		upright = upright and not ro[3]
	check("hard steering on the flat (steps and fishhooks 50–90 km/h): stays on its wheels", upright, str(_mresp("rollover")))
	await _m_trip()
	var tips := false
	var low_ok := true
	for tr: Array in _mresp("trip"):
		if tr[1] >= 50.0 and tr[3]:
			tips = true
		if tr[1] <= 20.0 and tr[3]:
			low_ok = false
	check("rollover still possible: sliding sideways into a kerb at 50 km/h tips the truck over, not at 20 km/h", tips and low_ok, str(_mresp("trip")))


func _mresp(key: String) -> Array:
	return _mres.get(key, []) as Array



## Development trace (not in the checks): gear, rpm, clutch and retarder while cruising at a part
## throttle and while pulling away at full throttle.
func trace_gearbox() -> void:
	var d := truck.drivetrain
	for sc: Array in [[38.0, 0.25], [14.0, 0.25], [0.0, 1.0], [0.0, 0.5]]:
		if sc[0] > 0.0:
			_m_running(Transform3D(Basis(), Vector3(0.0, 0.0, -950.0)), sc[0])
		else:
			place(Vector3(0.0, 0.0, -950.0))
			drive_off()
			await _seconds(0.5)
		var line := PackedStringArray()
		for i in 40:
			truck.throttle_input = sc[1]
			await _seconds(0.25)
			line.append("%.1fs %.0fkm/h g%d %s %.0frpm%s%s" % [i * 0.25, truck.speed_kmh(), d.gear, "L" if d.clutch_locked else "s", d.rpm, " SH" if d.shifting else "", (" R%.2f" % d.retarder) if d.retarder > 0.0 else ""])
		print("TRACE %.0f km/h thr %.2f: %s" % [sc[0], sc[1], " | ".join(line)])
		truck.throttle_input = 0.0


# ---- Steering study (Scania phase): `--dtonly=measure_steering`. Measures only, changes nothing.

const M_TOUCH_DEG := 270.0 ## touch-wheel rotation for full input at 100 % sensitivity


## Steady state per speed and input: road-wheel angle, lateral acceleration and radius after 4 s at
## constant speed; plus the touch-wheel rotation each input is.
func _m_steer_map() -> void:
	for kmh: float in [10.0, 30.0, 50.0, 80.0, 90.0]:
		var row := []
		for u: float in [0.1, 0.25, 0.5, 0.75, 1.0]:
			_m_running(Transform3D(Basis(), Vector3(M_STRIP_X, 0.0, -900.0)), kmh)
			await _ticks(10)
			var t := 0.0
			var dt := 1.0 / Engine.physics_ticks_per_second
			while t < 4.0:
				_m_hold(kmh)
				truck.steer_input = u
				await get_tree().physics_frame
				t += dt
			var v := truck.linear_velocity.length()
			var r := absf(truck.angular_velocity.y)
			row.append("%.0f°touch→%.2f° %.2fg R%.0f" % [u * M_TOUCH_DEG, rad_to_deg(truck.steer_angle), v * r / 9.8, v / maxf(r, 1e-4)])
			_mres["map_%d_%.2f" % [int(kmh), u]] = [rad_to_deg(truck.steer_angle), v * r / 9.8, v / maxf(r, 1e-4)]
			truck.steer_input = 0.0
		_m("steering map %.0f km/h" % kmh, " | ".join(row))
	truck.throttle_input = 0.0
	truck.brake_input = 0.0


## Lane change by a sine of steering input (one full period of `period` s, amplitude A): the
## amplitude that moves the truck 3.5 m sideways (bisection), with its touch-wheel rotation, peak
## lateral acceleration, body slip and the heading left at the end.
func _m_lane_change(kmh: float, period := 3.0) -> void:
	var lo := 0.0
	var hi := 1.0
	var best := {}
	for it in 9:
		var a := (lo + hi) * 0.5 if it > 0 else 1.0
		var r: Dictionary = await _m_sine_run(kmh, a, period)
		if it == 0:
			if r.offset < 3.5:
				best = r
				best["amp"] = a
				break
			continue
		best = r
		best["amp"] = a
		if r.offset > 3.5:
			hi = a
		else:
			lo = a
	_m("lane change 3.5 m at %.0f km/h in %.1f s" % [kmh, period], "input %.2f (touch %.0f°), road wheels ≤ %.2f°, offset %.2f m, lateral ≤ %.2f g, body slip ≤ %.2f°, heading error at the end %.1f°" % [
		best.amp, best.amp * M_TOUCH_DEG, best.steer, best.offset, best.lat, best.beta, best.heading])
	_mres["lane_%d" % int(kmh)] = best


func _m_sine_run(kmh: float, amp: float, period: float) -> Dictionary:
	_m_running(Transform3D(Basis(), Vector3(M_STRIP_X, 0.0, -900.0)), kmh)
	await _ticks(10)
	var x0 := truck.global_position.x
	var t := 0.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	var res := {"steer": 0.0, "lat": 0.0, "beta": 0.0}
	while t < period + 1.0:
		_m_hold(kmh)
		truck.steer_input = amp * sin(TAU * t / period) if t < period else 0.0
		await get_tree().physics_frame
		t += dt
		var v := truck.linear_velocity.length()
		res.steer = maxf(res.steer, absf(rad_to_deg(truck.steer_angle)))
		res.lat = maxf(res.lat, v * absf(truck.angular_velocity.y) / 9.8)
		res.beta = maxf(res.beta, absf(_m_beta_deg()))
	res["offset"] = absf(truck.global_position.x - x0)
	var f := truck.global_transform.basis.z
	res["heading"] = rad_to_deg(atan2(f.x, f.z))
	truck.steer_input = 0.0
	return res


## Step of steering input at constant speed: time to 90 % of the final yaw rate, and the time the
## yaw rate needs to change sign when the input is reversed (a quick left-right correction).
func _m_steer_response(kmh: float, u: float) -> void:
	_m_running(Transform3D(Basis(), Vector3(M_STRIP_X, 0.0, -900.0)), kmh)
	await _ticks(10)
	var dt := 1.0 / Engine.physics_ticks_per_second
	var t := 0.0
	var yaw := []
	while t < 3.0:
		_m_hold(kmh)
		truck.steer_input = u
		await get_tree().physics_frame
		t += dt
		yaw.append(truck.angular_velocity.y)
	var final_r: float = yaw[yaw.size() - 1]
	var t90 := 0.0
	for k in yaw.size():
		if absf(yaw[k]) >= 0.9 * absf(final_r):
			t90 = (k + 1) * dt
			break
	t = 0.0
	var t_rev := -1.0
	while t < 3.0:
		_m_hold(kmh)
		truck.steer_input = -u
		await get_tree().physics_frame
		t += dt
		if t_rev < 0.0 and signf(truck.angular_velocity.y) == -signf(final_r):
			t_rev = t
	truck.steer_input = 0.0
	_m("steering step %.2f (touch %.0f°) at %.0f km/h" % [u, u * M_TOUCH_DEG, kmh], "yaw rate %.1f °/s (lat %.2f g), 90 %% after %.2f s; reversed: yaw rate changes sign after %.2f s" % [
		rad_to_deg(final_r), absf(final_r) * kmh / 3.6 / 9.8, t90, t_rev])
	_mres["resp_%d" % int(kmh)] = [t90, t_rev]


func measure_steering() -> void:
	await _m_setup()
	var c := truck.config
	_m("steering setup", "max %.0f°, max lateral %.2f g, high-speed curve %.1f, expo %.2f / %.2f, rate %.0f → %.0f °/s, wheelbase %.3f m, track %.3f m" % [
		c.max_steer_deg, c.max_lateral_g, c.high_speed_response, c.steer_expo_low, c.steer_expo_high, c.steer_rate_deg, c.steer_rate_high_deg, truck.wheelbase, truck.track])
	await _m_steer_map()
	for kmh: float in [50.0, 80.0, 90.0]:
		await _m_lane_change(kmh)
	for kmh: float in [10.0, 30.0, 50.0, 90.0]:
		await _m_steer_response(kmh, 0.3)
	print("MEASURE: ---- summary ----")
	for l in _mlines:
		print("MEASURE| ", l)


# ---- Scania S730 model and progressive steering (Scania phase) ----

## Cab V2, live parts (display only): the steering wheel follows the road wheels smoothly and
## centres, and the instrument cluster shows the truck's speed, gear and rpm.
func test_cab_live() -> void:
	var c := truck.config
	var turns := 2.0 * c.max_steer_deg * c.steering_ratio / 360.0
	check("cabin steering ratio is a heavy-truck one (17-24:1, 3.5-5 turns lock to lock)",
		c.steering_ratio >= 17.0 and c.steering_ratio <= 24.0 and turns >= 3.5 and turns <= 5.0,
		"%.0f:1, %.1f turns lock to lock (max road-wheel angle %.0f°)" % [c.steering_ratio, turns, c.max_steer_deg])
	if truck.steering_wheel == null:
		return
	place(Vector3(0.0, 0.0, 0.0))
	await _ticks(5)
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var max_lag := 0.0
	var max_step := 0.0
	var max_target_step := 0.0
	var prev := truck.steering_wheel_angle
	var prev_t := -truck.steer_angle * c.steering_ratio
	var node_ok := true
	truck.steer_input = 1.0
	for i in int(1.6 / dt):
		await get_tree().physics_frame
		var target := -truck.steer_angle * c.steering_ratio
		max_lag = maxf(max_lag, absf(rad_to_deg(target - truck.steering_wheel_angle)))
		max_step = maxf(max_step, absf(rad_to_deg(truck.steering_wheel_angle - prev)))
		max_target_step = maxf(max_target_step, absf(rad_to_deg(target - prev_t)))
		prev = truck.steering_wheel_angle
		prev_t = target
		var d: Basis = truck._steering_wheel_base.basis.inverse() * truck.steering_wheel.transform.basis
		node_ok = node_ok and absf(wrapf(rad_to_deg(d.get_euler().z) - rad_to_deg(truck.steering_wheel_angle), -180.0, 180.0)) < 0.5
	var held_err := absf(rad_to_deg(-truck.steer_angle * c.steering_ratio - truck.steering_wheel_angle))
	var rate := c.steer_rate_deg * c.steering_ratio # wheel °/s at parking speed
	check("cabin steering wheel follows the road wheels smoothly: trails by at most rate x smoothing time, exact when held, never jumps",
		max_lag < rate * c.steering_wheel_smooth_s * 1.3 + 2.0 and held_err < 0.5 and max_step <= max_target_step + 0.01 and node_ok,
		"max lag %.1f° of wheel (%.0f°/s x %.2f s = %.0f°), held error %.2f°, largest step per tick %.1f° (road-wheel angle x ratio: %.1f°)" % [
			max_lag, rate, c.steering_wheel_smooth_s, rate * c.steering_wheel_smooth_s, held_err, max_step, max_target_step])
	# release: the wheel comes back to the centre and settles there without swinging past it
	truck.steer_input = 0.0
	var overshoot := 0.0
	var t_back := -1.0
	for i in int(2.5 / dt):
		await get_tree().physics_frame
		overshoot = maxf(overshoot, rad_to_deg(truck.steering_wheel_angle)) # it was negative (left turn)
		if t_back < 0.0 and absf(truck.steer_angle) < 1e-4:
			t_back = i * dt
	var left := absf(rad_to_deg(truck.steering_wheel_angle))
	check("released, the cabin steering wheel returns to the centre with the road wheels and settles (no swing past the centre)",
		t_back >= 0.0 and left < 0.5 and overshoot < 1.0,
		"road wheels centred after %.2f s; steering wheel then %.2f° off centre; swing past centre %.2f°" % [t_back, left, overshoot])
	# instrument cluster: speed, gear and rpm of the truck
	var m := truck.model
	if m == null or m.cluster == null:
		return
	var cl := m.cluster
	var a0 := rad_to_deg(CabInstrumentCluster.needle_dir(0.0, 100.0).angle())
	var a1 := rad_to_deg(CabInstrumentCluster.needle_dir(100.0, 100.0).angle())
	var am := rad_to_deg(CabInstrumentCluster.needle_dir(50.0, 100.0).angle())
	check("cluster needles: 0 at the lower left tick (225°), full scale at the lower right (-45°), half scale straight up",
		absf(a0 - 135.0) < 0.1 and absf(a1 - 45.0) < 0.1 and absf(am + 90.0) < 0.1,
		"screen angles (y down) %.1f° / %.1f° / %.1f°" % [a0, am, a1])
	var detail := ""
	var ok := true
	for kmh in [0.0, 47.0, 82.0]:
		place(Vector3(-300.0, 0.0, -300.0))
		truck.place(truck.global_transform, kmh / 3.6)
		truck.drivetrain.start_engine(true)
		truck.drivetrain.set_selector("D" if kmh > 0.0 else "N", kmh / 3.6)
		truck.throttle_input = 0.3 if kmh > 0.0 else 0.0
		await _seconds(0.6)
		var v := roundi(absf(truck.speed_kmh()))
		var g := CabInstrumentCluster.gear_text(truck.drivetrain)
		var r := truck.drivetrain.rpm
		var good := absi(cl.speed_shown - v) <= 2 and cl.gear_shown == g and absf(cl.rpm_shown - r) < maxf(80.0, r * 0.1)
		ok = ok and good
		detail += "%.0f km/h: shows %d km/h (truck %d), gear %s (%s), %.0f rpm (%.0f); " % [kmh, cl.speed_shown, v, cl.gear_shown, g, cl.rpm_shown, r]
	truck.throttle_input = 0.0
	check("instrument cluster shows the truck's speed, gear and rpm (updated 20 times a second), engine running, in D",
		ok and cl.rpm_shown > 400.0 and cl.gear_shown.begins_with("A"), detail)
	truck.drivetrain.set_selector("N", 0.0)


## The truck model: the "Scania Truck+Interior" cab model (default) or the S730 (backup), loaded
## from scene.gltf (with scene.bin and textures/), every wheel on its physical wheel, tyres on the
## ground (no floating, no clipping), wheels spin at v / r and only the front ones steer, all
## materials and textures present, the previous models kept as backups.
func test_scania_model() -> void:
	var m := truck.model
	if m != null and m.model == MercedesModel.MODEL_NAME:
		await _mercedes_model_checks(m as MercedesModel)
	elif m != null and m.model == "scania_interior":
		await _interior_model_checks(m)
	else:
		_s730_model_checks(m)
	# wheels on the physical wheels. The models are fitted at the tyre radius and the front axle;
	# the interior model's own wheelbase is 7.5 cm longer and its tracks ~1.5 cm wider than the
	# physics (the S730's numbers): its rear wheels are moved 7.5 cm forward, the tyres keep their
	# modelled sideways place in the wheel arches (up to 3 cm off the physical track).
	# the Mercedes: the physics geometry was measured on it (17 Dec 2026), its wheels need < 1 cm
	var interior := m != null and m.model == "scania_interior"
	var max_dx := 0.03 if interior else 0.01
	var max_move := 0.08 if interior else 0.03
	var fit_ok := true
	var fit_txt := ""
	for w in truck.wheels:
		var f: Dictionary = m.fit[w.name]
		var c: Vector3 = f.centre
		var dx := absf(absf(c.x) - absf(w.center.x))
		var dr := absf(float(f.radius) - w.radius)
		fit_ok = fit_ok and w.node != null and dx < max_dx and dr < 0.01 and (f.error as Vector3).length() < max_move
		fit_txt += "%s: tyre centre x %.3f (physics %.3f), radius %.3f (physics %.2f), moved %.1f mm; " % [w.name, c.x, w.center.x, f.radius, w.radius, (f.error as Vector3).length() * 1000.0]
	check("each 3D wheel sits on its physical wheel (sideways < %.0f cm, radius < 1 cm, correction < %.0f cm)" % [max_dx * 100.0, max_move * 100.0], fit_ok, fit_txt)
	# tyres on the ground at rest and while braking hard (suspension compressed)
	place(Vector3(0.0, 0.0, 0.0))
	await _seconds(2.0)
	var gap := _tyre_gaps()
	check("at rest: every tyre touches the ground (bottom within ±2 cm: no floating, no clipping)", gap.x > -0.02 and gap.y < 0.02,
		"tyre bottoms %.1f … %.1f mm" % [gap.x * 1000.0, gap.y * 1000.0])
	_m_running(Transform3D(Basis(), Vector3(-400.0, 0.0, -600.0)), 60.0)
	await _ticks(10)
	truck.brake_input = 1.0
	var worst := Vector2(INF, -INF)
	for k in 90:
		await get_tree().physics_frame
		var g2 := _tyre_gaps()
		worst = Vector2(minf(worst.x, g2.x), maxf(worst.y, g2.y))
	truck.brake_input = 0.0
	check("hard braking from 60 km/h: tyres stay on the ground (±3 cm) while the suspension works", worst.x > -0.03 and worst.y < 0.03,
		"tyre bottoms %.1f … %.1f mm" % [worst.x * 1000.0, worst.y * 1000.0])
	# spin and steer of the 3D wheels
	_m_running(Transform3D(Basis(), Vector3(-400.0, 0.0, -600.0)), 30.0)
	await _ticks(30)
	var rl: TruckWheel = truck.wheels[2]
	var a0 := _wheel_roll(rl)
	var t := 0.0
	var turned := 0.0
	var dist := 0.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	while t < 1.0:
		_m_hold(30.0)
		await get_tree().physics_frame
		t += dt
		var a1 := _wheel_roll(rl)
		turned += wrapf(a1 - a0, -PI, PI)
		a0 = a1
		dist += truck.linear_velocity.length() * dt
	check("3D wheels roll with the road: rotation = distance / radius (±2 %)", absf(turned * truck.config.wheel_radius / dist - 1.0) < 0.02,
		"%.2f rad for %.2f m (expected %.2f rad)" % [turned, dist, dist / truck.config.wheel_radius])
	place(Vector3(0.0, 0.0, 0.0))
	truck.steer_input = 1.0
	await _seconds(2.0)
	var fl: TruckWheel = truck.wheels[0]
	var fr: TruckWheel = truck.wheels[1]
	var steer_ok := absf(visual_steer(fl) - fl.steer) < 0.002 and absf(visual_steer(fr) - fr.steer) < 0.002 \
		and absf(visual_steer(truck.wheels[2])) < 0.001 and absf(visual_steer(truck.wheels[3])) < 0.001
	check("front 3D wheels steer about their own centre (left %.1f°, right %.1f°), rear wheels do not" % [rad_to_deg(fl.steer), rad_to_deg(fr.steer)],
		steer_ok and (fl.node.transform.origin - fl.base.origin).length() < 0.05,
		"shown FL %.2f° FR %.2f° RL %.2f° RR %.2f°" % [rad_to_deg(visual_steer(fl)), rad_to_deg(visual_steer(fr)), rad_to_deg(visual_steer(truck.wheels[2])), rad_to_deg(visual_steer(truck.wheels[3]))])
	truck.steer_input = 0.0
	await _seconds(1.0)


## Lowest point of each 3D tyre relative to the ground under it (flat test ground at y = 0):
## (most negative, most positive) in metres.
func _tyre_gaps() -> Vector2:
	var lo := INF
	var hi := -INF
	for w in truck.wheels:
		# lowest point of the 3D tyre: its axle centre minus its modelled radius (the AABB of a
		# rolling wheel grows with the roll angle, up to r·(√2 − 1) = 21 cm, so it is not used)
		var bottom := w.node.global_position.y - float(truck.model.fit[w.name].radius)
		lo = minf(lo, bottom)
		hi = maxf(hi, bottom)
	return Vector2(lo, hi)


## Roll angle of a (rear) 3D wheel about its axle, read back from the node.
func _wheel_roll(w: TruckWheel) -> float:
	var d := w.base.basis.inverse() * w.node.transform.basis
	var up := d * Vector3.UP
	return atan2(up.z, up.y)


## Progressive steering at 10 / 30 / 50 / 80 / 90 km/h (steady state, constant speed), lane change
## at 80 and 90 km/h, response to a step and to a reversal, tight turn for parking.
func test_steering_progressive() -> void:
	await _m_setup()
	_mlines.clear()
	await _m_steer_map()
	var mono := true
	var prog := true
	var txt := ""
	for kmh in [10, 30, 50, 80, 90]:
		var prev := 0.0
		for u in [0.1, 0.25, 0.5, 0.75, 1.0]:
			var a: Array = _mres["map_%d_%.2f" % [kmh, u]]
			mono = mono and a[0] > prev
			prev = a[0]
		var full: float = _mres["map_%d_1.00" % kmh][0]
		var q: float = _mres["map_%d_0.25" % kmh][0] / full
		var h: float = _mres["map_%d_0.50" % kmh][0] / full
		prog = prog and q <= 0.27 and h <= 0.52
		txt += "%d km/h: ¼ input %.0f %%, ½ input %.0f %% of full (%.2f°); " % [kmh, q * 100.0, h * 100.0, full]
	check("steering angle grows with the input at every speed", mono, txt)
	check("progressive at every speed: ¼ of the touch wheel ≤ 27 %, ½ ≤ 52 % of the full angle (before: up to 49 % / 80 % at 90 km/h)", prog, txt)
	var park: Array = _mres["map_10_1.00"]
	var park_q: Array = _mres["map_10_0.25"]
	check("parking (10 km/h): full lock 35°, turn radius ≤ 6.5 m; a quarter turn of the touch wheel stays gentle (≤ 5°)",
		absf(park[0] - truck.config.max_steer_deg) < 0.1 and park[2] <= 6.5 and park_q[0] <= 5.0,
		"full %.1f° R %.1f m; quarter %.1f° R %.0f m" % [park[0], park[2], park_q[0], park_q[2]])
	var hw_ok := true
	var hw := ""
	for kmh in [80, 90]:
		var f: Array = _mres["map_%d_1.00" % kmh]
		var small: Array = _mres["map_%d_0.10" % kmh]
		# (correction round: full input reaches the grip peak, ≤ 0.85 g; was ≤ 0.7, the old stability limit)
		# (third correction round: grip peak ≤ 0.9 g, the tyres' friction; 27° of touch wheel gives
		#  ~0.10 g, R ~600 m, a gentle highway curve; was 0.04–0.05 g with limit 0.08 g)
		hw_ok = hw_ok and f[1] >= 0.55 and f[1] <= 0.9 and small[1] <= 0.12
		hw += "%d km/h: full %.2f g, 27° of touch %.2f g; " % [kmh, f[1], small[1]]
	check("80–90 km/h: full input turns firmly up to the grip peak (0.55–0.9 g), small corrections stay small (≤ 0.12 g)", hw_ok, hw)
	for kmh: float in [80.0, 90.0]:
		await _m_lane_change(kmh)
		var lc: Dictionary = _mres["lane_%d" % int(kmh)]
		check("lane change 3.5 m in 3 s at %.0f km/h: needs 0.25–0.5 of input (70–135° of touch), stable" % kmh,
			lc.amp >= 0.25 and lc.amp <= 0.5 and lc.beta < 1.0 and absf(lc.heading) < 1.0 and lc.lat < 0.35,
			"input %.2f (%.0f°), road wheels ≤ %.2f°, lateral ≤ %.2f g, body slip ≤ %.2f°, heading %.1f° (before: 0.17 / 45°)" % [lc.amp, lc.amp * M_TOUCH_DEG, lc.steer, lc.lat, lc.beta, lc.heading])
	var resp_ok := true
	var resp := ""
	for kmh: float in [10.0, 30.0, 50.0, 90.0]:
		await _m_steer_response(kmh, 0.3)
		var r: Array = _mres["resp_%d" % int(kmh)]
		resp_ok = resp_ok and r[0] > 0.0 and r[0] <= 0.45 and r[1] > 0.0 and r[1] <= 0.35
		resp += "%.0f km/h: 90 %% yaw after %.2f s, reversal %.2f s; " % [kmh, r[0], r[1]]
	check("steering answers without lag at every speed (90 % of the yaw rate ≤ 0.45 s, reversal ≤ 0.35 s)", resp_ok, resp)
	truck.throttle_input = 0.0
	truck.brake_input = 0.0


## The Mercedes 6x4 (visual_model = "mercedes_actros", default since 17 Dec 2026): the user's model
## outside, the Scania cab's dashboard, instruments, steering wheel and seats inside its cab.
func _mercedes_model_checks(m: MercedesModel) -> void:
	var tractor := truck.visual.get_node_or_null(TruckModel.TRACTOR_NODE) as Node3D
	check("Mercedes 6x4 model in use (3 axles, 6 wheel nodes), original tractor unit kept (hidden) as backup",
		m.root != null and m.root.visible and m.mb_root != null and m.wheel_nodes.size() == 6 and truck.wheels.size() == 6
		and tractor != null and not tractor.visible, "model %s, %d wheel nodes, %d physical wheels" % [m.model, m.wheel_nodes.size(), truck.wheels.size()])
	var missing := []
	for f in ["scene.gltf", "scene.bin", "textures/14-radiator.jpg", "textures/14-grid.png", "textures/14-logo.jpg",
			"textures/14-fog_light.jpg", "textures/14-lower.jpg", "textures/14-orange.jpg", "textures/14-plate.jpg"]:
		if not FileAccess.file_exists("res://assets/models/mercedes_actros/" + f):
			missing.append(f)
	check("Mercedes files in place: scene.gltf, scene.bin, the 7 textures of the original", missing.is_empty(), "missing %s" % [missing])
	# the game copy: 360 246 drawn triangles (the original 534 644 simplified to 2 mm by the build tool),
	# every surface has its material; the shadow comes from coarse shadow-only proxies
	var meshes: Array = m.mb_root.find_children("*", "MeshInstance3D", true, false)
	for n in m.wheel_nodes:
		meshes.append_array((m.wheel_nodes[n] as Node).find_children("*", "MeshInstance3D", true, false))
		if m.wheel_nodes[n] is MeshInstance3D:
			meshes.append(m.wheel_nodes[n])
	var tris := 0
	var no_mat := 0
	var names := {}
	var proxies := 0
	var proxy_tris := 0
	var shadow_bad := []
	for mi: MeshInstance3D in meshes:
		if MercedesModel._is_shadow_proxy(mi):
			proxies += 1
			proxy_tris += (mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				shadow_bad.append(mi.name)
			continue
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shadow_bad.append(mi.name)
		for k in mi.mesh.get_surface_count():
			tris += (mi.mesh.surface_get_arrays(k)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			var mat := mi.get_active_material(k)
			if mat == null:
				no_mat += 1
			else:
				names[mat.resource_name] = true
	check("Mercedes game copy: 360 246 drawn triangles (original 534 644 simplified to 2 mm), every surface has its material (22)",
		tris == 360246 and no_mat == 0 and names.size() == 22, "%d triangles, %d materials, %d surfaces without material" % [tris, names.size(), no_mat])
	check("Mercedes shadow: 8 shadow-only proxies (body, body behind the cab, 6 wheels; under 20 000 triangles), the detailed meshes cast none",
		proxies == 8 and proxy_tris < 20000 and shadow_bad.is_empty() and m.shadow_proxies.size() == 8,
		"%d proxies, %d triangles, wrong shadow mode on %s" % [proxies, proxy_tris, shadow_bad])
	# cab camera: what is behind the cab (body *_rear parts, the 4 rear wheels) is not drawn
	var rear_nodes := m.mb_root.find_children("*_rear", "Node3D", true, false)
	m.set_cab_view(true)
	var hid := m.behind_cab.all(func(n: Node3D) -> bool: return not n.visible)
	var front_shown := (m.mb_root.find_child("SHADOW_body", true, false) as Node3D).visible \
		and (m.wheel_nodes["WHEEL_LF"] as Node3D).visible and m.cab_root.visible
	m.set_cab_view(false)
	var shown := m.behind_cab.all(func(n: Node3D) -> bool: return n.visible)
	check("cab camera hides the parts behind the cab (%d nodes: body *_rear and the 4 rear wheels), other views show them" % m.behind_cab.size(),
		rear_nodes.size() >= 3 and m.behind_cab.size() == rear_nodes.size() + 4 and hid and front_shown and shown,
		"%d _rear nodes, %d hidden in cab view, hidden %s, front shown %s, back shown %s" % [rear_nodes.size(), m.behind_cab.size(), hid, front_shown, shown])
	# glass made transparent (opaque black in the original), tyres found by their material
	var glass := m.mb_root.find_child("Body_21_Glass_Thin_Clear_001", true, false) as MeshInstance3D
	var gm := glass.get_active_material(0) as BaseMaterial3D if glass else null
	check("windscreen and windows are transparent glass (opaque black in the original file)",
		gm != null and gm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and gm.albedo_color.a < 0.5,
		"alpha %.2f" % (gm.albedo_color.a if gm else -1.0))
	# the Mercedes' own dashboard, steering wheel and seats hidden; its cab shell shown
	var hidden_ok := true
	for n in MercedesModel.MB_HIDDEN:
		var h := m.mb_root.find_child(n, true, false) as Node3D
		hidden_ok = hidden_ok and h != null and not h.visible
	var shell := m.mb_root.find_child("MB_cabina", true, false) as MeshInstance3D
	check("Mercedes cab: its own dashboard, steering wheel and seats hidden (kept in the scene), its cab shell shown",
		hidden_ok and shell != null and shell.visible, "shell %s" % shell)
	# the Scania interior: only the kept parts, nothing of its exterior or wheels
	var extra := []
	for c in m.cab_root.find_children("*", "Node3D", true, false):
		var nm := str(c.name)
		if nm.begins_with("Exterior_") or nm.begins_with("WHEEL_") or nm.begins_with("INT_") and not (nm in MercedesModel.INTERIOR_KEEP):
			extra.append(nm)
	var kept_ok := true
	for p in ["salpicadero", "cuadro_instrumentos", "consola_central", "asiento_conductor", "asiento_acompanante"]:
		var mi := m.interior_part(p)
		var mat := mi.get_active_material(0) as BaseMaterial3D if mi else null
		kept_ok = kept_ok and mi != null and mi.visible and mat != null and mat.albedo_texture != null \
			and mat.albedo_texture.resource_path.ends_with("scania_interior_atlas_materials_2048.png")
	check("Scania cab parts in the Mercedes: dashboard, instrument binnacle, console, both seats (V2 interior atlas); no Scania exterior, wheels, doors or roof",
		kept_ok and extra.is_empty(), "extra %s" % [extra])
	# they fit inside the Mercedes cab shell (3 cm tolerance), above its floor
	var inv := truck.global_transform.affine_inverse()
	var cab := inv * TruckModel.mesh_aabb(shell)
	var inside := true
	var itxt := ""
	for p in ["salpicadero", "cuadro_instrumentos", "consola_central", "asiento_conductor", "asiento_acompanante"]:
		var bb := inv * TruckModel.mesh_aabb(m.interior_part(p))
		var ok := bb.position.x > cab.position.x - 0.03 and bb.end.x < cab.end.x + 0.03 and bb.end.y < cab.end.y \
			and bb.position.z > cab.position.z - 0.03 and bb.end.z < cab.end.z + 0.03
		inside = inside and ok
		itxt += "%s x %.2f…%.2f y …%.2f z %.2f…%.2f; " % [p, bb.position.x, bb.end.x, bb.end.y, bb.position.z, bb.end.z]
	check("the Scania cab parts fit inside the Mercedes cab (sides, roof, rear wall, windscreen; ±3 cm)", inside,
		"cab x %.2f…%.2f y %.2f…%.2f z %.2f…%.2f; %s" % [cab.position.x, cab.end.x, cab.position.y, cab.end.y, cab.position.z, cab.end.z, itxt])
	# size of the fitted model (truck frame), measured on the file at the fitted scale 0.9625
	var bb2 := TruckModel.mesh_aabb(m.mb_root)
	for n in m.wheel_nodes:
		bb2 = bb2.merge(TruckModel.mesh_aabb(m.wheel_nodes[n]))
	bb2 = inv * bb2
	check("model size at the fitted scale (%.4f): length 6.85 m, height 3.75 m, front 1.375 m ahead of the front axle" % m.scale,
		absf(bb2.size.z - 6.85) < 0.03 and absf(bb2.end.y - 3.75) < 0.03 and absf(bb2.end.z - (truck.config.front_axle_z + 1.375)) < 0.03,
		"length %.3f, height %.3f, width %.3f m (mirrors), front at z %.3f, rear at z %.3f" % [bb2.size.z, bb2.end.y, bb2.size.x, bb2.end.z, bb2.position.z])
	# lamps moved onto the Mercedes' own lamps (front and rear)
	var lt: TruckLights = main.lights
	var tail_z := INF
	for f: MeshInstance3D in lt._tail_faces:
		tail_z = minf(tail_z, (inv * f.global_position).z)
	check("tail lamps and indicators on the Mercedes' own rear lamps (behind the second rear axle)",
		absf(tail_z - bb2.position.z) < 0.05, "tail lamps at z %.3f, model rear %.3f" % [tail_z, bb2.position.z])
	# steering wheel, eye, cab light as for the Scania cab
	var sw := m.steering_wheel
	var seat := inv * TruckModel.mesh_aabb(m.interior_part("asiento_conductor"))
	var dash := inv * TruckModel.mesh_aabb(m.interior_part("salpicadero"))
	var swp := inv * sw.global_position if sw else Vector3.ZERO
	check("steering wheel node in front of the driver's seat, behind the dashboard, on the driver's side",
		sw != null and swp.z > seat.end.z - 0.1 and swp.z < dash.end.z and swp.x > seat.position.x and swp.x < seat.end.x,
		"wheel (%.2f, %.2f, %.2f); seat x %.2f…%.2f z …%.2f; dashboard z …%.2f" % [swp.x, swp.y, swp.z, seat.position.x, seat.end.x, seat.end.z, dash.end.z])
	var eye := m.cabin_eye
	check("driver's eye over the driver's seat, on the steering column, under the Mercedes roof",
		m.has_cabin_eye and eye.x > seat.position.x and eye.x < seat.end.x and eye.y < cab.end.y - 0.2 and absf(eye.x - swp.x) < 0.01
		and eye.z > seat.position.z and eye.z < swp.z,
		"eye (%.2f, %.2f, %.2f); cab roof y %.2f" % [eye.x, eye.y, eye.z, cab.end.y])
	check("cabin camera uses the model's driver's eye", main.camera.cabin_eye.is_equal_approx(eye) and is_equal_approx(main.camera.cabin_pitch, m.cabin_pitch),
		"camera eye %s pitch %.2f" % [main.camera.cabin_eye, main.camera.cabin_pitch])
	check("cab fill light inside the cab, lighting only the cab layer (Mercedes shell included), following the sun",
		m.cab_light != null and m.cab_light.light_cull_mask == CabFillLight.LAYER and not m.cab_light.shadow_enabled
		and m.cab_light.light_energy > 0.0 and (inv * m.cab_light.global_position).y < cab.end.y and (shell.layers & CabFillLight.LAYER) != 0,
		"energy %.2f" % (m.cab_light.light_energy if m.cab_light else -1.0))
	await _steering_wheel_geometry_checks(m, eye)
	await _panel_checks(m, eye)
	# the earlier models still load and fit (scratch nodes, then freed)
	for name in ["scania_interior", "scania_s730"]:
		var scratch := Node3D.new()
		truck.add_child(scratch)
		var backup := TruckModel.new()
		var ok := backup.build(scratch, truck.config, name)
		check("backup model %s still loads and fits its 4 wheels" % name, ok and backup.model == name and backup.wheel_nodes.size() == 4,
			"model %s, %d wheels" % [backup.model, backup.wheel_nodes.size()])
		scratch.queue_free()
		await _ticks(2)


## The S730 backup model (visual_model = "scania_s730"): the checks of its integration.
func _s730_model_checks(m: TruckModel) -> void:
	check("Scania S730 model in use, original tractor unit kept (hidden) as backup",
		m != null and m.model == "scania_s730" and m.root != null and m.root.visible
		and truck.visual.get_node_or_null(TruckModel.TRACTOR_NODE) != null and not (truck.visual.get_node(TruckModel.TRACTOR_NODE) as Node3D).visible,
		"model %s" % (m.model if m else "none"))
	var files_ok := true
	var missing := []
	for f in ["scene.gltf", "scene.bin", "textures/carpaint_metallicRoughness.png", "license.txt"]:
		if not FileAccess.file_exists("res://assets/models/scania_s730/" + f):
			files_ok = false
			missing.append(f)
	check("model files in place: scene.gltf, scene.bin, textures/, license.txt", files_ok, "missing %s" % [missing])
	# materials and texture
	var meshes: Array = m.root.find_children("*", "MeshInstance3D", true, false)
	for n in m.wheel_nodes:
		meshes.append_array((m.wheel_nodes[n] as Node).find_children("*", "MeshInstance3D", true, false))
	var names := {}
	var no_mat := 0
	var surfaces := 0
	var textured := 0
	for mi: MeshInstance3D in meshes:
		for k in mi.mesh.get_surface_count():
			surfaces += 1
			var mat := mi.get_active_material(k) as BaseMaterial3D
			if mat == null:
				no_mat += 1
				continue
			names[mat.resource_name] = true
			if mat.metallic_texture != null or mat.roughness_texture != null or mat.albedo_texture != null:
				textured += 1
	check("all %d meshes / %d surfaces have their material (16 in the GLTF), the carpaint texture is loaded" % [meshes.size(), surfaces],
		meshes.size() == 204 and no_mat == 0 and names.size() == 16 and names.has("carpaint") and textured > 0,
		"%d materials: %s; surfaces without material %d, textured %d" % [names.size(), ", ".join(names.keys()), no_mat, textured])
	# dimensions (truck frame): fitted at the 0.52 m tyre radius
	var bb := TruckModel.mesh_aabb(m.root)
	for n in m.wheel_nodes:
		bb = bb.merge(TruckModel.mesh_aabb(m.wheel_nodes[n]))
	bb = truck.global_transform.affine_inverse() * bb
	check("model size at the fitted scale (%.4f): length 6.15 m, height 4.08 m, front 1.60 m ahead of the front axle" % m.scale,
		absf(bb.size.z - 6.155) < 0.05 and absf(bb.end.y - 4.08) < 0.05 and absf(bb.end.z - (truck.config.front_axle_z + 1.602)) < 0.05,
		"length %.3f, height %.3f, width %.3f m (mirrors), front at z %.3f, rear at z %.3f" % [bb.size.z, bb.end.y, bb.size.x, bb.end.z, bb.position.z])


## The "Scania Truck+Interior" model (default): files, materials of the exterior and of the 11
## interior parts (original atlas texture and UVs), size, steering wheel, driver's eye, cab light;
## and the S730 backup still loads.
## Lowest part of the cluster artwork that must be seen past the steering-wheel hub: the dial rings
## end 13 % above its bottom edge (below: the "ENGINE • AIR • FUEL • WARNINGS" label line).
const CLUSTER_MIN_VISIBLE := 0.13


## Steering wheel node: origin on the rim centre, local +Z on the column (the rim lies in local XY).
func _steering_wheel_geometry_checks(m: TruckModel, eye: Vector3) -> void:
	var sw := m.steering_wheel
	var pts := PackedVector3Array()
	for n in sw.find_children("*", "MeshInstance3D", true, false) + [sw]:
		var mi := n as MeshInstance3D
		if mi == null:
			continue
		var to_sw := sw.global_transform.affine_inverse() * mi.global_transform
		for k in mi.mesh.get_surface_count():
			for v in mi.mesh.surface_get_arrays(k)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
				pts.append(to_sw * v)
	# outermost vertex per 15° sector = the rim; centre and plane from those
	var outer := []
	for k in 24:
		outer.append(Vector3.ZERO)
	for p in pts:
		var sec := int(floor((atan2(p.y, p.x) + PI) / TAU * 24.0)) % 24
		if Vector2(p.x, p.y).length() > Vector2(outer[sec].x, outer[sec].y).length():
			outer[sec] = p
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var rmin := INF
	var rmax := 0.0
	var zmin := INF
	var zmax := -INF
	for p: Vector3 in outer:
		lo = lo.min(Vector2(p.x, p.y))
		hi = hi.max(Vector2(p.x, p.y))
		rmin = minf(rmin, Vector2(p.x, p.y).length())
		rmax = maxf(rmax, Vector2(p.x, p.y).length())
		zmin = minf(zmin, p.z)
		zmax = maxf(zmax, p.z)
	var s: float = (m as MercedesModel).cab_scale if m is MercedesModel else m.scale
	var off := (lo + hi) * 0.5 * s
	# tilt of the rim plane: mean z of the right/left and top/bottom quarters of the rim
	var zq := [0.0, 0.0, 0.0, 0.0]
	var nq := [0, 0, 0, 0]
	for p in pts: # all vertices of the rim tube (outer 3.5 cm), front and back alike
		if Vector2(p.x, p.y).length() < rmin - 0.035 / s:
			continue
		var q := int(floor((atan2(p.y, p.x) + PI * 1.25) / (PI * 0.5))) % 4
		zq[q] += p.z
		nq[q] += 1
	for q in 4:
		zq[q] /= maxf(nq[q], 1)
	var r_avg := (rmin + rmax) * 0.5
	var tilt := rad_to_deg(maxf(absf(atan2(zq[0] - zq[2], 2.0 * r_avg)), absf(atan2(zq[1] - zq[3], 2.0 * r_avg))))
	check("cabin steering wheel pivot on the rim centre, rotation axis = column (rim is a circle about the pivot, in the plane normal to the axis)",
		off.length() < 0.005 and (rmax - rmin) * s < 0.006 and tilt < 1.5 and absf(zmin + zmax) * 0.5 * s < 0.03,
		"rim centre off the pivot by %.1f mm, rim radius %.3f…%.3f m, rim plane tilted %.2f° to the axis, rim depth %.0f…%.0f mm" % [
			off.length() * 1000.0, rmin * s, rmax * s, tilt, zmin * s * 1000.0, zmax * s * 1000.0])
	# the instrument cluster is seen between the hub and the rim (top opening of the wheel)
	var open_lo := INF
	var open_hi := INF
	var ys := []
	for p in pts:
		if absf(p.x) * s < 0.01 and p.y > 0.0:
			ys.append(p.y * s)
	ys.sort()
	var best := 0.0
	for i in ys.size() - 1:
		if ys[i + 1] - ys[i] > best:
			best = ys[i + 1] - ys[i]
			open_lo = ys[i]
			open_hi = ys[i + 1]
	var cl := m.panel("cuadro")
	var inv := truck.global_transform.affine_inverse()
	var sw_xf := inv * sw.global_transform
	var axis := sw_xf.basis.z.normalized()
	# points of the cluster panel on its vertical centre line, by UV (v = 1 bottom … 0 top)
	var arr := cl.mesh.surface_get_arrays(0)
	var pv := arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var puv := arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var to_truck := inv * cl.global_transform
	var at := func(h: float) -> Vector3: # h = height fraction from the bottom
		var best_lo := -1
		var best_hi := -1
		for i in pv.size():
			if absf(puv[i].x - 0.5) > 0.01:
				continue
			var hv := 1.0 - puv[i].y
			if hv <= h + 1e-4 and (best_lo < 0 or hv > 1.0 - puv[best_lo].y):
				best_lo = i
			if hv >= h - 1e-4 and (best_hi < 0 or hv < 1.0 - puv[best_hi].y):
				best_hi = i
		var h0 := 1.0 - puv[best_lo].y
		var h1 := 1.0 - puv[best_hi].y
		var f := 0.0 if h1 - h0 < 1e-6 else (h - h0) / (h1 - h0)
		return to_truck * pv[best_lo].lerp(pv[best_hi], f)
	var hits := []
	var all_in := true
	for h in [0.0, CLUSTER_MIN_VISIBLE, 0.5, 1.0]:
		var target: Vector3 = at.call(h)
		var d := target - eye
		var k := (sw_xf.origin - eye).dot(axis) / d.dot(axis)
		var q := eye + d * k - sw_xf.origin
		var r := (q - axis * q.dot(axis)).length()
		hits.append(r)
		if h >= CLUSTER_MIN_VISIBLE:
			all_in = all_in and r > open_lo + 0.003 and r < open_hi - 0.003
	check("from the driver's eye the instrument cluster (both dials and the centre display: %.0f %%–100 %% of its height) is seen through the top opening of the steering wheel" % (CLUSTER_MIN_VISIBLE * 100.0),
		all_in, "sight lines (bottom edge / %.0f %% / middle / top of the cluster) cross the wheel at %.3f / %.3f / %.3f / %.3f m from its centre; opening between hub and rim %.3f…%.3f m (below %.0f %%: the label line of the artwork, may be behind the hub)" % [
			CLUSTER_MIN_VISIBLE * 100.0, hits[0], hits[1], hits[2], hits[3], open_lo, open_hi, CLUSTER_MIN_VISIBLE * 100.0])
	await _ticks(1)


## The three V2 dashboard panels: visible, own 0..1 UVs, on the dashboard, facing the driver, apart.
func _panel_checks(m: TruckModel, eye: Vector3) -> void:
	var inv := truck.global_transform.affine_inverse()
	var dash := inv * TruckModel.mesh_aabb(m.interior_part("salpicadero")).merge(TruckModel.mesh_aabb(m.interior_part("cuadro_instrumentos")))
	var ok := true
	var txt := ""
	var boxes := []
	for pn in ["cuadro", "gps", "mandos"]:
		var mi := m.panel(pn)
		if mi == null:
			ok = false
			txt += "%s missing; " % pn
			continue
		var arr := mi.mesh.surface_get_arrays(0)
		var uv := arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array
		var ulo := Vector2(INF, INF)
		var uhi := Vector2(-INF, -INF)
		for u in uv:
			ulo = ulo.min(u)
			uhi = uhi.max(u)
		var bb := inv * TruckModel.mesh_aabb(mi)
		var nrm := (inv.basis * (mi.global_transform.basis * (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array)[0])).normalized()
		var faces := nrm.dot((eye - bb.get_center()).normalized())
		var mat := mi.get_active_material(0) as BaseMaterial3D
		var good := mi.visible and ulo.is_equal_approx(Vector2.ZERO) and uhi.is_equal_approx(Vector2.ONE) \
			and dash.grow(0.01).encloses(bb) and faces > 0.5 and mat != null and mat.albedo_texture != null
		ok = ok and good
		if not good:
			txt += "[%s bad: vis %s uv %s..%s in-dash %s] " % [pn, mi.visible, ulo, uhi, dash.grow(0.01).encloses(bb)]
		# the panel's vertices (truck frame) and its own "up the face" direction (from its UVs: v = 0 at the top)
		var pts := PackedVector3Array()
		for v in arr[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			pts.append(inv * (mi.global_transform * v))
		var up := Vector3.ZERO # bottom-left corner (uv 0,1) to top-left corner (uv 0,0)
		for i in uv.size():
			if uv[i].is_equal_approx(Vector2(0, 1)):
				up -= pts[i]
			elif uv[i].is_equal_approx(Vector2.ZERO):
				up += pts[i]
		up -= nrm * up.dot(nrm)
		boxes.append([pts, up.normalized()])
		txt += "%s %.0fx%.0f cm at (%.2f, %.2f, %.2f), faces driver %.2f, tex %s; " % [pn, bb.size.x * 100.0, bb.size.y * 100.0,
			bb.get_center().x, bb.get_center().y, bb.get_center().z, faces,
			mat.albedo_texture.resource_path.get_file() if mat and mat.albedo_texture and mat.albedo_texture.resource_path != "" else "(live viewport)"]
	# no overlap: each pair is separated along the truck's x, y or z axis or along a panel's "up" (the
	# panels lie on a slanted, bent face, so their 3D boxes can touch while the panels do not)
	var apart := boxes.size() == 3
	var gaps := []
	for pair in ([[0, 1], [0, 2], [1, 2]] if apart else []):
		var best := -INF
		for axis in [Vector3.RIGHT, Vector3.UP, Vector3.BACK, boxes[pair[0]][1], boxes[pair[1]][1]]:
			var r := []
			for k in pair:
				var lo := INF
				var hi := -INF
				for q in boxes[k][0] as PackedVector3Array:
					lo = minf(lo, q.dot(axis))
					hi = maxf(hi, q.dot(axis))
				r.append(Vector2(lo, hi))
			best = maxf(best, maxf(r[1].x - r[0].y, r[0].x - r[1].y))
		gaps.append(best)
		apart = apart and best > 0.005
	if gaps.size() == 3:
		txt += "gaps (> 0.5 cm) cluster-gps %.1f, cluster-controls %.1f, gps-controls %.1f cm" % [gaps[0] * 100.0, gaps[1] * 100.0, gaps[2] * 100.0]
	check("V2 dashboard panels (cluster, GPS screen, control panel): visible, own 0..1 UVs, on the dashboard, facing the driver, not overlapping",
		ok and apart, txt)
	var cl := m.panel("cuadro")
	var cmat := cl.get_active_material(0) as BaseMaterial3D if cl else null
	check("instrument cluster panel shows the live cluster viewport (artwork + needles, speed, gear)",
		m.cluster != null and cmat != null and cmat.albedo_texture == m.cluster.get_texture() and m.cluster.truck == truck,
		"cluster %s" % m.cluster)
	await _ticks(1)


func _interior_model_checks(m: TruckModel) -> void:
	var tractor := truck.visual.get_node_or_null(TruckModel.TRACTOR_NODE) as Node3D
	check("Scania Truck+Interior model in use, original tractor unit kept (hidden) as backup",
		m.root != null and m.root.visible and tractor != null and not tractor.visible, "model %s" % m.model)
	var missing := []
	for f in ["scene.gltf", "scene.bin", "license.txt", "textures/img0_0___Default.jpg", "textures/img1_3___Default.png",
			"textures/img2_4___Default.png", "textures/img3_6___Default.png", "textures/img4_7___Default.png",
			"textures/img5_9___Default.png", "textures/img6_New_Material01.png", "textures/img7_2___Default.png",
			"textures_v2/scania_interior_atlas_materials_2048.png", "textures_v2/scania_dashboard_controls_decal_2048x1024.png",
			"textures_v2/scania_instrument_cluster_texture_2048x1024.png", "textures_v2/scania_gps_screen_shell_1024x600.png"]:
		if not FileAccess.file_exists("res://assets/models/scania_interior/" + f):
			missing.append(f)
	check("model files in place: scene.gltf, scene.bin, license.txt, the 8 original textures, the 4 V2 textures", missing.is_empty(), "missing %s" % [missing])
	# the original atlas and the V2 images are the files as received (nothing overwritten)
	var md5 := {"textures/img6_New_Material01.png": "7c11e42a76b23112a95c2dc413804a5b",
		"textures_v2/scania_interior_atlas_materials_2048.png": "90ec24baa861680066a7f98305d614a9",
		"textures_v2/scania_dashboard_controls_decal_2048x1024.png": "d1b7748951e0009ab8f25de85cc38b03",
		"textures_v2/scania_instrument_cluster_texture_2048x1024.png": "8ac565bdf5563cae48619a4eaa9b6606",
		"textures_v2/scania_gps_screen_shell_1024x600.png": "f59a87877bbe8de2a29a6d1f574ecaba"}
	var changed := []
	for f in md5:
		if FileAccess.get_md5("res://assets/models/scania_interior/" + f) != md5[f]:
			changed.append(f)
	check("original atlas kept byte-identical; V2 images are the files as received", changed.is_empty(), "changed %s" % [changed])
	# every surface has its material; exterior keeps the original materials
	# the shadow-only copies TruckLods adds are not part of the model
	var meshes: Array = m.root.find_children("*", "MeshInstance3D", true, false).filter(
		func(x: Node) -> bool: return x.name != "ShadowProxy")
	for n in m.wheel_nodes:
		meshes.append(m.wheel_nodes[n])
	var names := {}
	var no_mat := 0
	var surfaces := 0
	var tris := 0
	var panel_tris := 0
	var ext_atlas := {}
	for mi: MeshInstance3D in meshes:
		for k in mi.mesh.get_surface_count():
			surfaces += 1
			var arr := mi.mesh.surface_get_arrays(k)
			var nt := (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			if mi.name.begins_with("PANEL_"):
				panel_tris += nt
			else:
				tris += nt
			var am := mi.get_active_material(k) as BaseMaterial3D
			if am and am.resource_name == "New_Material01" and am.albedo_texture:
				ext_atlas[am.albedo_texture.resource_path.get_file()] = true
			var mat := mi.get_active_material(k) as BaseMaterial3D
			if mat == null:
				no_mat += 1
			else:
				names[mat.resource_name] = true
	var want := ["New_Material01", "2___Default", "3___Default", "4___Default", "5___Default", "6___Default",
		"7___Default", "9___Default", "Chrome", "HL_Glass", "Material__01", "Material__02", "INT_volante", "INT_techo", "INT_suelo",
		"PANEL_cuadro", "PANEL_gps", "PANEL_mandos"]
	for p in TruckModel.INTERIOR_PARTS:
		want.append("INT_" + p)
	var lacking := want.filter(func(x): return not names.has(x))
	check("all %d meshes / %d surfaces have their material: 12 original + 14 interior + 3 panel materials" % [meshes.size(), surfaces],
		no_mat == 0 and lacking.is_empty() and names.size() == want.size(),
		"%d materials; missing %s; surfaces without material %d" % [names.size(), lacking, no_mat])
	check("all 204 840 triangles of the original model are there (+ 3 dashboard panels of 288)", tris == 204840 and panel_tris == 864,
		"%d triangles, panels %d" % [tris, panel_tris])
	check("exterior keeps the ORIGINAL atlas (the V2 atlas is only on the interior parts)",
		ext_atlas.keys() == ["img6_New_Material01.png"], "exterior New_Material01 textures %s" % [ext_atlas.keys()])
	# the 11 interior parts: own node, V2 atlas (original UVs), non-metallic, on the cab layer
	var atlas_ok := true
	var txt := ""
	for p in TruckModel.INTERIOR_PARTS:
		var mi := m.interior_part(p)
		var mat := mi.get_active_material(0) as BaseMaterial3D if mi else null
		var tex := mat.albedo_texture.resource_path if mat and mat.albedo_texture else ""
		var ok := mi != null and mi.visible and mat != null and tex.ends_with("scania_interior_atlas_materials_2048.png") \
			and mat.metallic == 0.0 and (mi.layers & CabFillLight.LAYER) != 0
		atlas_ok = atlas_ok and ok
		if not ok:
			txt += "%s: %s %s; " % [p, mi, tex]
	var techo := m.interior_part("techo")
	var suelo := m.interior_part("suelo")
	check("11 interior parts: own node, V2 interior atlas on the original UVs, non-metallic, lit by the cab light; headliner and floor present",
		atlas_ok and techo != null and suelo != null, txt if txt != "" else "ok")
	# size (truck frame), predicted from the model file at the fitted scale (0.0746 m/unit: tyre
	# 6.97 units -> 0.52 m): 82.4 units long, top 47.6 units above the front wheel centre (+0.52 m),
	# front 20.6 units ahead of the front axle
	var bb := TruckModel.mesh_aabb(m.root)
	for n in m.wheel_nodes:
		bb = bb.merge(TruckModel.mesh_aabb(m.wheel_nodes[n]))
	bb = truck.global_transform.affine_inverse() * bb
	check("model size at the fitted scale (%.4f): length 6.15 m, height 4.06 m, front 1.54 m ahead of the front axle" % m.scale,
		absf(bb.size.z - 6.15) < 0.03 and absf(bb.end.y - 4.06) < 0.03 and absf(bb.end.z - (truck.config.front_axle_z + 1.54)) < 0.03,
		"length %.3f, height %.3f, width %.3f m (mirrors), front at z %.3f, rear at z %.3f" % [bb.size.z, bb.end.y, bb.size.x, bb.end.z, bb.position.z])
	# steering wheel: in front of the driver's seat, behind the dashboard
	var inv := truck.global_transform.affine_inverse()
	var sw := m.steering_wheel
	var seat := inv * TruckModel.mesh_aabb(m.interior_part("asiento_conductor"))
	var dash := inv * TruckModel.mesh_aabb(m.interior_part("salpicadero"))
	var swp := inv * sw.global_position if sw else Vector3.ZERO
	check("steering wheel node in front of the driver's seat, behind the dashboard, on the driver's side",
		sw != null and swp.z > seat.end.z - 0.1 and swp.z < dash.end.z and swp.x > seat.position.x and swp.x < seat.end.x,
		"wheel (%.2f, %.2f, %.2f); seat x %.2f…%.2f z …%.2f; dashboard z …%.2f" % [swp.x, swp.y, swp.z, seat.position.x, seat.end.x, seat.end.z, dash.end.z])
	# driver's eye: over the seat, ~0.79 m above the cushion, under the headliner, ~0.2-0.25 m higher than before
	var eye := m.cabin_eye
	var roof := inv * TruckModel.mesh_aabb(techo)
	var cushion := inv * TruckModel.mesh_aabb(m.root.find_child("INT_asiento_conductor", true, false))
	check("driver's eye over the driver's seat, on the steering column, under the headliner, 0.15-0.35 m higher than the old cabin camera",
		m.has_cabin_eye and eye.x > seat.position.x and eye.x < seat.end.x and eye.y < roof.position.y - 0.2 and absf(eye.x - swp.x) < 0.01
		and eye.y - DrivingCamera.CABIN_EYE.y > 0.15 and eye.y - DrivingCamera.CABIN_EYE.y < 0.35 and eye.z > seat.position.z and eye.z < swp.z,
		"eye (%.2f, %.2f, %.2f), old (%.2f, %.2f, %.2f): +%.0f cm; headliner from y %.2f; seat top y %.2f" % [eye.x, eye.y, eye.z,
			DrivingCamera.CABIN_EYE.x, DrivingCamera.CABIN_EYE.y, DrivingCamera.CABIN_EYE.z, (eye.y - DrivingCamera.CABIN_EYE.y) * 100.0, roof.position.y, cushion.end.y])
	check("cabin camera uses the model's driver's eye", main.camera.cabin_eye.is_equal_approx(eye) and is_equal_approx(main.camera.cabin_pitch, m.cabin_pitch),
		"camera eye %s pitch %.2f" % [main.camera.cabin_eye, main.camera.cabin_pitch])
	check("cab fill light inside the cab, lighting only the cab layer, following the sun",
		m.cab_light != null and m.cab_light.light_cull_mask == CabFillLight.LAYER and not m.cab_light.shadow_enabled
		and m.cab_light.light_energy > 0.0 and (inv * m.cab_light.global_position).y < roof.position.y,
		"energy %.2f" % (m.cab_light.light_energy if m.cab_light else -1.0))
	await _steering_wheel_geometry_checks(m, eye)
	await _panel_checks(m, eye)
	# the "original" cab textures still work (scratch model)
	var cfg2 := truck.config.duplicate() as VehicleConfig
	cfg2.cabin_textures = "original"
	var scratch0 := Node3D.new()
	truck.add_child(scratch0)
	var orig := TruckModel.new()
	var ok0 := orig.build(scratch0, cfg2, "scania_interior")
	var sal := orig.interior_part("salpicadero")
	var sal_tex: String = (sal.get_active_material(0) as BaseMaterial3D).albedo_texture.resource_path.get_file() if sal else ""
	var pan_vis := false
	for pn in TruckModel.PANELS:
		var pm := orig.root.find_child(pn, true, false) as MeshInstance3D
		pan_vis = pan_vis or (pm != null and pm.visible)
	check("option cabin_textures = \"original\": original atlas on the interior, no panels, no live cluster (switch back without rebuilding)",
		ok0 and orig.cabin_textures == "original" and sal_tex == "img6_New_Material01.png" and not pan_vis and orig.cluster == null,
		"set %s, dashboard texture %s, panels visible %s" % [orig.cabin_textures, sal_tex, pan_vis])
	scratch0.queue_free()
	await _ticks(2)
	# backups: the S730 still loads and fits (built on a scratch node, then freed)
	var scratch := Node3D.new()
	truck.add_child(scratch)
	var backup := TruckModel.new()
	var ok := backup.build(scratch, truck.config, "scania_s730")
	check("backup model Scania S730 still loads and fits its 4 wheels", ok and backup.model == "scania_s730" and backup.wheel_nodes.size() == 4,
		"model %s, %d wheels" % [backup.model, backup.wheel_nodes.size()])
	scratch.queue_free()
	await _ticks(2)
