## (Phase F, 15 Dec 2026) Vehicle-dynamics measurements and checks of the truck physics.
## Runs in the driving scene on its own flat floor (the test track is replaced: a 3 × 3 km level
## slab, a speed hump and a downhill strip), drives the truck's inputs directly and prints one
## "PHYSF: <key>: <values>" line per measurement plus a JSON summary for the before/after table.
## Checks ("PHYSF: OK|FAIL") are the Phase F targets; they are printed but `--physfmeasure` (the
## baseline run) never fails.
## Run: godot --headless --path . --fixed-fps 60 res://scenes/driving.tscn -- --physftest
class_name PhysicsFTest
extends Node

const FLOOR := 3000.0
const HUMP_Z := 600.0 ## the speed hump across the floor at x = HUMP_X
const HUMP_X := 600.0
const HUMP_H := 0.06 ## 6 cm high, 1 m ramps, 0.4 m flat top
const DOWN_X := -900.0 ## 7 % downhill strip, 2 km, along +z
const DOWN_GRADE := 0.07

var main: Node3D
var truck: TruckVehicle
var fails := 0
var checks := 0
var measure_only := false
var res := {} ## key -> value (numbers) for the JSON summary
var g := 9.8


func run(p_main: Node3D) -> void:
	main = p_main
	truck = main.truck
	measure_only = "--physfmeasure" in OS.get_cmdline_user_args()
	# --physfset=name=value,... : truck config overrides (A/B: the state before a change)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--physfset="):
			for kv in a.trim_prefix("--physfset=").split(","):
				var p2 := kv.split("=")
				truck.config.set(p2[0], (p2[1] == "true") if p2[1] in ["true", "false"] else float(p2[1]))
				print("PHYSF: config %s = %s" % [p2[0], truck.config.get(p2[0])])
	main.input.set_physics_process(false)
	main.input.assists.reset()
	g = truck._gravity.length()
	_build_floor()
	await _ticks(2)
	_setup_info()
	if "--physfonly=corner" in OS.get_cmdline_user_args():
		await measure_corner_chain()
		get_tree().quit(0)
		return
	if "--physfonly=brakesteer" in OS.get_cmdline_user_args():
		await test_brake_and_full_steer()
		get_tree().quit(0)
		return
	await test_steering_speeds()
	await test_steering_response()
	await test_lane_change(80.0)
	await test_lane_change(90.0)
	await test_cornering()
	for v in [50.0, 80.0, 90.0]:
		await test_braking(v)
	await test_brake_progressive()
	await test_emergency()
	await test_brake_and_full_steer()
	await test_abs_off()
	await test_engine_braking()
	await test_retarder()
	await test_smooth_road()
	await test_drop()
	await test_hump(30.0)
	await test_hump(60.0)
	await test_squat()
	await test_grip_limits()
	print("PHYSF: SUMMARY " + JSON.stringify(res))
	print("PHYSF: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	main.sound._exit_tree()
	OS.delay_msec(300)
	await _ticks(2)
	get_tree().quit(0 if (fails == 0 or measure_only) else 1)


func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		fails += 1
	print("PHYSF: %s %s  [%s]" % ["OK  " if ok else "FAIL", label, detail])


func m(key: String, text: String) -> void:
	print("PHYSF: %s: %s" % [key, text])


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


# ------------------------------------------------------------------ scene

func _box(pos: Vector3, size: Vector3, basis := Basis()) -> void:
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


func _build_floor() -> void:
	var track := main.get_node_or_null("TestTrack")
	if track:
		track.free()
	_box(Vector3(0, -1, 0), Vector3(FLOOR, 2, FLOOR))
	# speed hump: a convex prism across the floor (profile in z, 8 m wide in x)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for x in [-4.0, 4.0]:
		pts.append(Vector3(x, 0.0, -1.2))
		pts.append(Vector3(x, HUMP_H, -0.2))
		pts.append(Vector3(x, HUMP_H, 0.2))
		pts.append(Vector3(x, 0.0, 1.2))
	shape.points = pts
	cs.shape = shape
	body.add_child(cs)
	main.add_child(body)
	body.global_position = Vector3(HUMP_X, 0.0, HUMP_Z)
	# downhill strip: tilted slab, its surface at y = (top_z - z) · grade, starting at z = -1000
	var length := 2000.0
	var ang := atan(DOWN_GRADE)
	var b := Basis(Vector3.RIGHT, ang)
	# the slab's top face passes through (DOWN_X, _down_y(0), 0); its centre is 1 m below along its up axis
	_box(Vector3(DOWN_X, _down_y(0.0), 0.0) - b.y, Vector3(30, 2, length / cos(ang)), b)


func _down_y(z: float) -> float:
	return (1000.0 - z) * DOWN_GRADE


func _setup_info() -> void:
	var c := truck.config
	var front := 0.0
	var rear := 0.0
	for w in truck.wheels:
		if w.is_front:
			front += w.preload_n
		else:
			rear += w.preload_n
	var fw := truck.wheels[0]
	var rw := truck.wheels[2]
	m("setup", "mass %.0f kg, CoM %s, inertia %s; axle loads front %.0f kg / rear %.0f kg (%.0f %% front)" % [
		truck.mass, str(c.center_of_mass), str(c.inertia), front / g, rear / g, 100.0 * front / (front + rear)])
	m("suspension", "front %.2f Hz / rear %.2f Hz, damping ratio %.2f, springs %.0f / %.0f N/m per wheel, dampers %.0f / %.0f N·s/m, anti-roll %.0f / %.0f N/m, travel +%.2f / -%.2f m" % [
		c.front_frequency, c.rear_frequency, c.damping_ratio, fw.spring_rate, rw.spring_rate, fw.damper_rate, rw.damper_rate,
		c.anti_roll_front, c.anti_roll_rear, c.travel_up, c.travel_down])
	m("tyres", "grip %.2f, rear factor %.2f, lateral B %.1f C %.2f, lateral reserve %.2f" % [c.grip, c.rear_grip_factor, c.lateral_b, c.lateral_c, c.lateral_reserve])
	m("brakes", "front %.0f / rear %.0f N·m per wheel, lag %.2f s, ABS %s" % [c.brake_torque_front, c.brake_torque_rear, c.brake_lag, c.abs_enabled])
	m("steering", "max %.0f°, max lateral %.2f g, rate %.0f → %.0f °/s, visual gain %.2f" % [c.max_steer_deg, c.max_lateral_g, c.steer_rate_deg, c.steer_rate_high_deg, c.visual_steer_gain])
	res["mass"] = truck.mass
	res["front_share"] = front / (front + rear)


# ------------------------------------------------------------------ driving helpers

## Puts the truck at (x, z) heading +z, rolling at kmh in D with the engine running.
func _start(x: float, z: float, kmh: float, y := 0.0, basis := Basis()) -> void:
	var d := truck.drivetrain
	truck.place(Transform3D(basis, Vector3(x, y, z)), kmh / 3.6)
	# from neutral every time (set_selector ignores "D" while D is already selected, and the gear
	# of the last run, e.g. 1st after a stop, would stay engaged at the new speed)
	d.stop_engine()
	d.manual = false
	d.selector = "N"
	d.gear = 0
	d.shifting = false
	d.rpm = 0.0
	d.start_engine(true)
	d.set_selector("D", kmh / 3.6)
	truck.handbrake = kmh <= 0.0
	truck.steer_input = 0.0
	truck.throttle_input = 0.0
	truck.brake_input = 0.0


## The gear engages (half a shift time in neutral) while the speed is held.
func _settle(kmh: float) -> void:
	for i in 45:
		if kmh > 0.0:
			_hold(kmh)
		await _ticks(1)
	truck.throttle_input = 0.0
	truck.brake_input = 0.0


func _hold(target: float) -> void:
	var e := target - truck.speed_kmh()
	truck.throttle_input = clampf(0.15 + e * 0.3, 0.0, 1.0)
	truck.brake_input = clampf(-e * 0.2, 0.0, 1.0) if e < -3.0 else 0.0


## Per-tick state: [kmh, lat_acc (m/s², + = left), long_acc, yaw rate (°/s, + = left), roll (°,
## + = body leans right), pitch (°, + = nose up), body slip (°), heave speed (m/s)].
var _pv := Vector3.ZERO
func _sample(dt: float) -> Dictionary:
	var b := truck.global_transform.basis
	var v := truck.linear_velocity
	var acc := (v - _pv) / dt
	_pv = v
	var lv := Vector2(v.dot(b.x), v.dot(b.z))
	return {
		"kmh": truck.speed_kmh(),
		"lat": acc.dot(b.x), "long": acc.dot(b.z), "vert": acc.y,
		"yaw": rad_to_deg(truck.angular_velocity.dot(b.y)),
		"roll": rad_to_deg(atan2(b.x.y, b.y.y)),
		"pitch": rad_to_deg(atan2(b.z.y, b.y.y)),
		"beta": rad_to_deg(atan2(lv.x, maxf(absf(lv.y), 0.5))) if lv.length() > 1.0 else 0.0,
		"heave": v.y,
	}


func _reset_pv() -> void:
	_pv = truck.linear_velocity


## Change of heading in the horizontal plane (°, + = left); pitch (nose dive) is not a turn.
static func _heading_change(from: Vector3, to: Vector3) -> float:
	return rad_to_deg(wrapf(atan2(to.x, to.z) - atan2(from.x, from.z), -PI, PI))


func _front_left() -> TruckWheel:
	for w in truck.wheels:
		if w.is_front and w.is_left:
			return w
	return truck.wheels[0]


# ------------------------------------------------------------------ steering

## Full and half steering input held at 30, 50, 70, 80, 90 km/h (speed held by the throttle):
## road-wheel angles (physics), the angle the 3D wheel shows, lateral g, roll, radius.
func test_steering_speeds() -> void:
	var dt := 1.0 / 60.0
	var table := []
	var worst_sync := 0.0
	for kmh in [30.0, 50.0, 70.0, 80.0, 90.0]:
		for u in [0.5, 1.0]:
			_start(0.0, -1300.0, kmh)
			await _settle(kmh)
			_reset_pv()
			var lat := 0.0
			var roll := 0.0
			var yaw := 0.0
			var beta := 0.0
			var n := 0
			var sync := 0.0
			for i in 360:
				truck.steer_input = u
				_hold(kmh)
				await _ticks(1)
				var s := _sample(dt)
				for w in truck.wheels:
					if w.is_front:
						sync = maxf(sync, absf(rad_to_deg(w.visual_steer - w.steer)))
				if i >= 300:
					lat += s["lat"]
					roll += s["roll"]
					yaw += s["yaw"]
					beta += s["beta"]
					n += 1
			lat /= n
			roll /= n
			yaw /= n
			beta /= n
			var fl := _front_left()
			var v := truck.linear_velocity.length()
			var radius := v / maxf(deg_to_rad(absf(yaw)), 0.0001)
			worst_sync = maxf(worst_sync, sync)
			var row := "%d km/h, input %.0f %%: road wheels %.2f° (inner %.2f°), 3D wheel shows %.2f°, lateral %.2f g, yaw %.1f °/s, R %.0f m, roll %.2f°, body slip %.2f°, speed %.0f" % [
				kmh, u * 100.0, rad_to_deg(truck.steer_angle), rad_to_deg(fl.steer), rad_to_deg(fl.visual_steer),
				lat / g, yaw, radius, roll, beta, truck.speed_kmh()]
			m("steer", row)
			table.append(row)
			var key := "steer_%d_%d" % [kmh, int(u * 100)]
			res[key + "_deg"] = snappedf(rad_to_deg(truck.steer_angle), 0.01)
			res[key + "_shown_deg"] = snappedf(rad_to_deg(fl.visual_steer), 0.01)
			res[key + "_g"] = snappedf(lat / g, 0.01)
			res[key + "_roll"] = snappedf(roll, 0.01)
			res[key + "_slip"] = snappedf(beta, 0.01)
	res["steer_sync_worst_deg"] = snappedf(worst_sync, 0.01)
	check("the 3D front wheels show the physics steering angle at every speed (no display exaggeration)",
		worst_sync < 0.05, "largest difference %.2f°" % worst_sync)
	var a30: float = res["steer_30_100_deg"]
	var a90: float = res["steer_90_100_deg"]
	check("steering angle falls progressively with speed (full input: 30 km/h > 50 > 70 > 80 > 90)",
		a30 > res["steer_50_100_deg"] and res["steer_50_100_deg"] > res["steer_70_100_deg"] \
		and res["steer_70_100_deg"] > res["steer_80_100_deg"] and res["steer_80_100_deg"] > a90 and a90 > 1.0,
		"%.1f° / %.1f° / %.1f° / %.1f° / %.1f°" % [a30, res["steer_50_100_deg"], res["steer_70_100_deg"], res["steer_80_100_deg"], a90])
	# (correction round: full input reaches the tyres' grip peak, about 0.8 g, instead of stopping at the
	#  old 0.66 g limit: band 0.45–0.85 g, was 0.45–0.75; the body slip is now checked as well)
	#  Mercedes 6x4: 0.85 g (two driven rear axles share the rear load); the upper end is now the
	#  tyres' friction coefficient (config.grip, 0.9), as in the drive test since the 3rd round)
	check("full steering at 90 km/h turns the truck hard, up to the grip peak (0.45 g – grip %.2f), no spin (body slip < 3°)" % truck.config.grip,
		res["steer_90_100_g"] > 0.45 and res["steer_90_100_g"] < truck.config.grip and absf(float(res.get("steer_90_100_slip", 0.0))) < 3.0,
		"%.2f g, body slip %.2f°" % [res["steer_90_100_g"], float(res.get("steer_90_100_slip", 0.0))])


## Step of 30 % input at 80 km/h: time to 90 % of the steady yaw rate, overshoot.
func test_steering_response() -> void:
	var dt := 1.0 / 60.0
	_start(0.0, -1300.0, 80.0)
	await _settle(80.0)
	_reset_pv()
	var yaws := []
	for i in 300:
		truck.steer_input = 0.3
		_hold(80.0)
		await _ticks(1)
		yaws.append(_sample(dt)["yaw"])
	var steady := 0.0
	for i in range(240, 300):
		steady += yaws[i]
	steady /= 60.0
	var t90 := -1.0
	var peak := 0.0
	for i in yaws.size():
		peak = maxf(peak, yaws[i])
		if t90 < 0.0 and yaws[i] >= 0.9 * steady:
			t90 = i * dt
	var over := (peak / maxf(steady, 0.001) - 1.0) * 100.0
	m("steer response", "30 %% step at 80 km/h: yaw rate %.2f °/s, 90 %% after %.2f s, overshoot %.0f %%" % [steady, t90, over])
	res["resp_t90"] = snappedf(t90, 0.01)
	res["resp_overshoot_pct"] = snappedf(over, 0.1)
	check("steering response at 80 km/h: 90 % of the yaw rate within 0.6 s, overshoot under 15 % (no sudden or oscillating turn)",
		t90 > 0.0 and t90 < 0.6 and over < 15.0, "%.2f s, %.0f %%" % [t90, over])


## Open-loop lane change: one sine period of steering input (4 s), then straight for 4 s.
func test_lane_change(kmh: float) -> void:
	var dt := 1.0 / 60.0
	_start(0.0, -1300.0, kmh)
	await _settle(kmh)
	_reset_pv()
	var x0 := truck.global_position.x
	var max_beta := 0.0
	var max_roll := 0.0
	var max_lat := 0.0
	var late_yaw := 0.0
	var amp := 0.22
	var period := 4.0
	for i in 480:
		var t := i * dt
		truck.steer_input = amp * sin(TAU * t / period) if t < period else 0.0
		_hold(kmh)
		await _ticks(1)
		var s := _sample(dt)
		max_beta = maxf(max_beta, absf(s["beta"]))
		max_roll = maxf(max_roll, absf(s["roll"]))
		max_lat = maxf(max_lat, absf(s["lat"]))
		if t > period + 2.0:
			late_yaw = maxf(late_yaw, absf(s["yaw"]))
	var off := truck.global_position.x - x0
	var head := rad_to_deg(atan2(truck.global_transform.basis.z.x, truck.global_transform.basis.z.z))
	m("lane change", "%d km/h, input ±%.0f %% over %.0f s: moved %.2f m sideways, heading %.2f° after, lateral up to %.2f g, roll up to %.2f°, body slip up to %.2f°, yaw rate 2–4 s later up to %.2f °/s" % [
		kmh, amp * 100.0, period, off, head, max_lat / g, max_roll, max_beta, late_yaw])
	var k := "lane_%d" % kmh
	res[k + "_offset"] = snappedf(off, 0.01)
	res[k + "_roll"] = snappedf(max_roll, 0.01)
	res[k + "_beta"] = snappedf(max_beta, 0.01)
	res[k + "_late_yaw"] = snappedf(late_yaw, 0.01)
	check("lane change at %d km/h: stable (body slip < 1.5°, settles: yaw rate < 0.5 °/s 2 s after)" % kmh,
		max_beta < 1.5 and late_yaw < 0.5, "slip %.2f°, yaw %.2f °/s, %.2f m" % [max_beta, late_yaw, off])


## Steady cornering: 70 km/h, input ramped to 45 % in 2 s and held 8 s.
func test_cornering() -> void:
	var dt := 1.0 / 60.0
	_start(0.0, -1300.0, 70.0)
	await _settle(70.0)
	_reset_pv()
	var yaws := []
	var rolls := []
	var lats := []
	var max_beta := 0.0
	for i in 600:
		truck.steer_input = minf(i * dt / 2.0, 1.0) * 0.45
		_hold(70.0)
		await _ticks(1)
		var s := _sample(dt)
		max_beta = maxf(max_beta, absf(s["beta"]))
		if i >= 360:
			yaws.append(s["yaw"])
			rolls.append(s["roll"])
			lats.append(s["lat"])
	var ymin: float = yaws.min()
	var ymax: float = yaws.max()
	var lat := 0.0
	for x in lats:
		lat += x
	lat /= lats.size()
	var roll := 0.0
	for x in rolls:
		roll += x
	roll /= rolls.size()
	var grad := roll / maxf(absf(lat / g), 0.01)
	m("cornering", "70 km/h, 45 %% input: lateral %.2f g, yaw rate %.2f…%.2f °/s over the last 4 s, roll %.2f° (%.1f °/g), body slip up to %.2f°" % [
		lat / g, ymin, ymax, roll, grad, max_beta])
	res["corner_g"] = snappedf(lat / g, 0.01)
	res["corner_roll"] = snappedf(roll, 0.01)
	res["roll_gradient_deg_per_g"] = snappedf(grad, 0.1)
	res["corner_yaw_spread"] = snappedf(ymax - ymin, 0.01)
	check("steady curve at 70 km/h: the truck holds the curve (yaw rate spread < 0.3 °/s), leans outward",
		ymax - ymin < 0.3 and roll > 0.0, "spread %.2f °/s, roll %.2f°" % [ymax - ymin, roll])


# ------------------------------------------------------------------ brakes

func _brake_run(kmh: float, pedal: float, steer := 0.0, steer_after := 0.0) -> Dictionary:
	var dt := 1.0 / 60.0
	_start(0.0, -1300.0, kmh)
	await _settle(kmh)
	_reset_pv()
	var p0 := truck.global_position
	var h0 := truck.global_transform.basis.z
	var t := 0.0
	var abs_t := 0.0
	var locked := 0
	var peak := 0.0
	var dive := 0.0
	var max_beta := 0.0
	var max_slip := 0.0
	var max_ret := 0.0
	while truck.speed_kmh() > 0.5 and t < 20.0:
		truck.throttle_input = 0.0
		truck.brake_input = pedal
		truck.steer_input = steer if t >= steer_after else 0.0
		await _ticks(1)
		t += dt
		var s := _sample(dt)
		peak = maxf(peak, -s["long"])
		dive = minf(dive, s["pitch"])
		max_beta = maxf(max_beta, absf(s["beta"]) if s["kmh"] > 15.0 else 0.0)
		max_ret = maxf(max_ret, truck.drivetrain.retarder)
		if truck.abs_active():
			abs_t += dt
		for w in truck.wheels:
			if w.contact and absf(w.long_speed) > 1.0:
				max_slip = maxf(max_slip, absf(w.slip_ratio))
				if absf(w.omega) < 0.5:
					locked += 1
	var d := truck.global_position - p0
	var along := d.dot(h0)
	var drift := absf(d.dot(h0.cross(Vector3.UP)))
	var yaw := _heading_change(h0, truck.global_transform.basis.z)
	# rebound after the stop: pitch swing over the next 1.5 s
	var pmin := 999.0
	var pmax := -999.0
	for i in 90:
		truck.brake_input = pedal
		await _ticks(1)
		var s := _sample(dt)
		pmin = minf(pmin, s["pitch"])
		pmax = maxf(pmax, s["pitch"])
	truck.brake_input = 0.0
	return {"dist": along, "time": t, "mean": (kmh / 3.6) / maxf(t, 0.01), "peak": peak, "abs": abs_t, "locked": locked,
		"drift": drift, "yaw": yaw, "dive": dive, "beta": max_beta, "slip": max_slip, "rebound": pmax - pmin, "retarder": max_ret}


func test_braking(kmh: float) -> void:
	var r: Dictionary = await _brake_run(kmh, 1.0)
	m("braking", "full brake %d → 0 km/h: %.1f m, %.2f s, mean %.2f m/s² (%.2f g), peak %.2f m/s², ABS active %.2f s, wheel slip up to %.0f %%, locked wheel-ticks %d, drift %.2f m, yaw %.2f°, nose dive %.2f°, pitch swing after the stop %.2f°, retarder up to %.0f %%" % [
		kmh, r["dist"], r["time"], r["mean"], r["mean"] / g, r["peak"], r["abs"], r["slip"] * 100.0, r["locked"], r["drift"], r["yaw"], r["dive"], r["rebound"], r["retarder"] * 100.0])
	var k := "brake_%d" % kmh
	res[k + "_m"] = snappedf(r["dist"], 0.1)
	res[k + "_g"] = snappedf(r["mean"] / g, 0.01)
	res[k + "_dive"] = snappedf(r["dive"], 0.01)
	res[k + "_locked"] = r["locked"]
	res[k + "_slip_pct"] = snappedf(r["slip"] * 100.0, 0.1)
	# EU (UN R13) type-0 for N3 vehicles: at most 0.15 v + v²/130 (m, v in km/h); a heavy
	# tractor with good tyres stops at about 0.6–0.75 g
	var limit: float = 0.15 * kmh + kmh * kmh / 130.0
	check("full brake from %d km/h: straight (drift < 0.3 m, yaw < 1°), 0.55–0.80 g mean, within the UN R13 limit (%.0f m), no wheel locked" % [kmh, limit],
		r["drift"] < 0.3 and absf(r["yaw"]) < 1.0 and r["mean"] / g > 0.55 and r["mean"] / g < 0.8 and r["dist"] < limit and r["locked"] == 0,
		"%.1f m, %.2f g, drift %.2f m, yaw %.2f°, locked %d" % [r["dist"], r["mean"] / g, r["drift"], r["yaw"], r["locked"]])
	check("the nose dips while braking from %d km/h (0.4–3°) and settles after the stop (swing < 1.5°)" % kmh,
		r["dive"] < -0.4 and r["dive"] > -3.0 and r["rebound"] < 1.5, "dive %.2f°, swing %.2f°" % [r["dive"], r["rebound"]])


## Brake pedal at 15 %, 30 % and 60 % from 80 km/h: mean deceleration over the first 2 s.
func test_brake_progressive() -> void:
	var dt := 1.0 / 60.0
	var parts := []
	var decs := []
	for pedal in [0.15, 0.3, 0.6]:
		_start(0.0, -1300.0, 80.0)
		await _settle(80.0)
		var v0 := truck.speed_kmh()
		for i in 120:
			truck.throttle_input = 0.0
			truck.brake_input = pedal
			await _ticks(1)
		var dec := (v0 - truck.speed_kmh()) / 3.6 / 2.0
		decs.append(dec)
		parts.append("%.0f %% → %.2f m/s² (retarder %.0f %%)" % [pedal * 100.0, dec, truck.drivetrain.retarder * 100.0])
		res["brake_pedal_%d" % int(pedal * 100)] = snappedf(dec, 0.01)
	truck.brake_input = 0.0
	m("brake pedal", "from 80 km/h, mean over 2 s: " + ", ".join(parts))
	check("progressive brake pedal: more pedal, more braking (15 % < 30 % < 60 %)",
		decs[0] < decs[1] and decs[1] < decs[2], ", ".join(parts))


## Emergency: full brake at 90 km/h with a 25 % swerve after 0.5 s.
func test_emergency() -> void:
	var r: Dictionary = await _brake_run(90.0, 1.0, 0.25, 0.5)
	m("emergency", "full brake at 90 km/h + 25 %% steering after 0.5 s: stopped in %.1f m (along the start line), %.2f s, heading turned %.1f°, body slip above 15 km/h up to %.2f°, ABS %.2f s, locked wheel-ticks %d" % [
		r["dist"], r["time"], r["yaw"], r["beta"], r["abs"], r["locked"]])
	res["emergency_beta"] = snappedf(r["beta"], 0.01)
	res["emergency_yaw"] = snappedf(r["yaw"], 0.1)
	check("emergency braking with a swerve at 90 km/h: steerable (heading turns > 3°) and no spin (body slip < 5°)",
		absf(r["yaw"]) > 3.0 and r["beta"] < 5.0, "yaw %.1f°, slip %.2f°" % [r["yaw"], r["beta"]])


## (Phase F, 2nd correction round) Braking into a tight bend: 90 km/h, brake pedal 50 %, steering
## input 0.5 or 1.0 from the start. Road-wheel angle as the truck slows, compared with what the
## same input gives at that speed without braking; heading turned and body slip.
func test_brake_and_full_steer() -> void:
	var dt := 1.0 / 60.0
	for u in [0.5, 1.0]:
		_start(0.0, -1300.0, 90.0)
		await _settle(90.0)
		_reset_pv()
		var h0 := truck.global_transform.basis.z
		var marks := {70: -1.0, 50: -1.0, 30: -1.0}
		var beta := 0.0
		var rear := 0.0
		var t := 0.0
		while truck.speed_kmh() > 5.0 and t < 20.0:
			truck.throttle_input = 0.0
			truck.brake_input = 0.5
			truck.steer_input = u
			await _ticks(1)
			t += dt
			var sm := _sample(dt)
			if sm["kmh"] > 15.0:
				beta = maxf(beta, absf(sm["beta"]))
				rear = maxf(rear, truck.rear_slip_deg()) # 6x4: at the middle of the tandem
			if "--physftrace" in OS.get_cmdline_user_args() and int(t * 60.0) % 6 == 0:
				var wl := []
				for w in truck.wheels:
					wl.append("%s%s load %.0f fx %.0f fy %.0f sa %.1f b %.0f" % ["F" if w.is_front else "R", "L" if w.is_left else "R", w.load_n, w.force_long, w.force_lat, rad_to_deg(atan2(w.lat_speed, absf(w.long_speed))), w.brake_torque])
				print("PHYSF: trace u %.1f t %.2f %.0f km/h steer %.1f° yaw %.1f °/s beta %.1f | %s" % [u, t, sm["kmh"], rad_to_deg(truck.steer_angle), sm["yaw"], sm["beta"], " | ".join(wl)])
			for k in marks:
				if marks[k] < 0.0 and truck.speed_kmh() <= k:
					marks[k] = rad_to_deg(absf(truck.steer_angle))
		var parts := []
		var ok := true
		for k in marks:
			var free := rad_to_deg(absf(truck.steer_target(u, k, truck.steer_normal_max(k / 3.6), truck.steer_normal_max(k / 3.6))))
			parts.append("%d km/h %.1f° (not braking %.1f°)" % [k, marks[k], free])
			res["brakesteer_%d_%d" % [roundi(u * 100.0), k]] = snappedf(marks[k], 0.01)
			if u >= 1.0 and marks[k] < free * 0.8:
				ok = false
		var yaw := _heading_change(h0, truck.global_transform.basis.z)
		truck.brake_input = 0.0
		truck.steer_input = 0.0
		m("brake + steer", "90 km/h, brake 50 %%, steering input %.1f: road wheels %s; heading turned %.0f° (a tight turn as the truck slows, not a spin), body slip above 15 km/h up to %.2f° (at the centre of mass: grows with a tight turn by itself), rear tyres' slip angle up to %.2f°" % [u, ", ".join(parts), yaw, beta, rear])
		res["brakesteer_%d_beta" % roundi(u * 100.0)] = snappedf(beta, 0.01)
		res["brakesteer_%d_rear" % roundi(u * 100.0)] = snappedf(rear, 0.01)
		if u >= 1.0:
			check("full steering while braking from 90 km/h: the wheels reach (≥ 80 %%) the angle full input gives at that speed without braking, and the rear axle holds (rear tyres' slip angle < 5°: no spin)",
				ok and rear < 5.0, ", ".join(parts) + ", rear slip angle %.2f°" % rear)


## The same emergency stop with ABS switched off: the wheels lock, the sliding tyres lose part of
## their grip (grip_slide_factor) and the truck loses directional control (it slews round), which
## ABS prevents. The stopping distance is not compared: the ABS stop is limited by the brake torque
## (about 0.7 g), so a locked slide can end a few metres shorter; what ABS buys is control.
func test_abs_off() -> void:
	var c := truck.config
	# (2nd correction round) ABS and the load-sensing valve are one system (EBS): both off
	c.abs_enabled = false
	var keep_ebs := c.ebs_load_sensing
	c.ebs_load_sensing = false
	var r: Dictionary = await _brake_run(90.0, 1.0, 0.25, 0.5)
	c.abs_enabled = true
	c.ebs_load_sensing = keep_ebs
	m("no ABS", "full brake at 90 km/h + 25 %% steering after 0.5 s, ABS off: %.1f m, %.2f s, heading turned %.1f°, wheel slip up to %.0f %%, locked wheel-ticks %d" % [
		r["dist"], r["time"], r["yaw"], r["slip"] * 100.0, r["locked"]])
	res["noabs_m"] = snappedf(r["dist"], 0.1)
	res["noabs_yaw"] = snappedf(r["yaw"], 0.1)
	check("without ABS the wheels lock and the truck slews out of control (heading > 30°); with ABS it stays controllable (body slip < 5°)",
		r["locked"] > 0 and absf(r["yaw"]) > 30.0 and res["emergency_beta"] < 5.0,
		"ABS %.1f m / heading %.1f° / slip %.2f°, locked %.1f m / heading %.1f°" % [res["brake_90_m"], res["emergency_yaw"], res["emergency_beta"], r["dist"], r["yaw"]])


## Engine braking: 80 km/h, pedals released, no retarder: speed after 6 s.
func test_engine_braking() -> void:
	var c := truck.config
	var keep := c.retarder_torque
	var out := []
	for with_engine in [true, false]:
		c.retarder_torque = 0.0
		_start(0.0, -1300.0, 80.0)
		await _settle(80.0)
		if not with_engine:
			truck.drivetrain.set_selector("N", truck.linear_velocity.length())
		var v0 := truck.speed_kmh()
		var rpm := 0.0
		for i in 360:
			truck.throttle_input = 0.0
			truck.brake_input = 0.0
			await _ticks(1)
			rpm = maxf(rpm, truck.drivetrain.rpm)
		var dec := (v0 - truck.speed_kmh()) / 3.6 / 6.0
		out.append(dec)
		m("engine braking", "%s, 80 km/h, pedals released 6 s: %.1f km/h, mean %.3f m/s², gear %s, engine up to %.0f rpm" % [
			"in gear (D)" if with_engine else "neutral (rolling and air only)", truck.speed_kmh(), dec, truck.drivetrain.gear_label(), rpm])
	c.retarder_torque = keep
	res["engine_brake_dec"] = snappedf(out[0], 0.001)
	res["coast_neutral_dec"] = snappedf(out[1], 0.001)
	check("engine braking slows the truck more than rolling in neutral", out[0] > out[1] + 0.05, "%.3f vs %.3f m/s²" % [out[0], out[1]])


## Retarder: 7 % downhill from 95 km/h with the pedals released (it holds its set speed), and on
## the flat with a light brake (blending).
func test_retarder() -> void:
	var c := truck.config
	var dt := 1.0 / 60.0
	for with_ret in [true, false]:
		var keep := c.retarder_torque
		if not with_ret:
			c.retarder_torque = 0.0
		var z := -950.0
		_start(DOWN_X, z, 85.0, _down_y(z) + 0.02, Basis(Vector3.RIGHT, atan(DOWN_GRADE)))
		await _settle(0.0)
		var vmax := 0.0
		var ret := 0.0
		for i in 1800:
			truck.throttle_input = 0.0
			truck.brake_input = 0.0
			await _ticks(1)
			vmax = maxf(vmax, truck.speed_kmh())
			ret = maxf(ret, truck.drivetrain.retarder)
			if truck.global_position.z > 950.0:
				break
		m("retarder", "7 %% downhill from 85 km/h, pedals released, %s: up to %.1f km/h, retarder up to %.0f %%" % [
			"retarder %.0f N·m" % keep if with_ret else "no retarder", vmax, ret * 100.0])
		res["downhill_max_%s" % ("ret" if with_ret else "noret")] = snappedf(vmax, 0.1)
		c.retarder_torque = keep
	check("downhill, pedals released: the retarder holds the speed near its setting (≤ %.0f km/h); without it the truck runs away faster" % (c.retarder_set_kmh + 3.0),
		res["downhill_max_ret"] <= c.retarder_set_kmh + 3.0 and res["downhill_max_noret"] > res["downhill_max_ret"] + 3.0,
		"%.1f vs %.1f km/h" % [res["downhill_max_ret"], res["downhill_max_noret"]])
	# light brake on the flat: the retarder works with the service brake
	_start(0.0, -1300.0, 80.0)
	await _settle(80.0)
	var ret2 := 0.0
	for i in 120:
		truck.throttle_input = 0.0
		truck.brake_input = 0.2
		await _ticks(1)
		ret2 = maxf(ret2, truck.drivetrain.retarder)
	truck.brake_input = 0.0
	m("retarder + brake", "80 km/h on the flat, 20 %% brake pedal 2 s: retarder up to %.0f %%" % (ret2 * 100.0))
	res["retarder_with_brake"] = snappedf(ret2, 0.01)
	check("the retarder works together with the brake pedal (comes in with a light brake)", ret2 > 0.3, "%.0f %%" % (ret2 * 100.0))


# ------------------------------------------------------------------ suspension

## 80 km/h on the perfectly flat slab: the body must not vibrate.
func test_smooth_road() -> void:
	var dt := 1.0 / 60.0
	_start(0.0, -1300.0, 80.0)
	await _ticks(120)
	_reset_pv()
	var sq := 0.0
	var pr := 0.0
	var n := 0
	var p_prev: float = _sample(dt)["pitch"]
	for i in 300:
		_hold(80.0)
		await _ticks(1)
		var s := _sample(dt)
		sq += s["vert"] * s["vert"]
		pr = maxf(pr, absf(s["pitch"] - p_prev) / dt)
		p_prev = s["pitch"]
		n += 1
	var rms := sqrt(sq / n)
	m("smooth road", "80 km/h on a flat slab for 5 s: vertical acceleration RMS %.4f m/s², pitch rate up to %.3f °/s" % [rms, pr])
	res["smooth_vert_rms"] = snappedf(rms, 0.0001)
	check("no artificial vibration on a perfectly smooth road (vertical RMS < 0.05 m/s²)", rms < 0.05, "%.4f m/s²" % rms)


## Dropped from 0.25 m above ride height at rest: compression, rebound, settling.
func test_drop() -> void:
	var dt := 1.0 / 60.0
	_start(0.0, 0.0, 0.0)
	truck.handbrake = true
	await _ticks(120)
	var y0 := truck.global_position.y
	truck.place(Transform3D(Basis(), Vector3(0, y0 + 0.25, 0)))
	truck.handbrake = true
	var cmax := 0.0
	var ymin := 99.0
	var ymax_after := -99.0
	var bottomed := false
	var settle := -1.0
	var hist := []
	for i in 300:
		await _ticks(1)
		for w in truck.wheels:
			cmax = maxf(cmax, w.compression)
		var y := truck.global_position.y
		hist.append(y)
		if y < ymin:
			ymin = y
		elif ymin < y0:
			ymax_after = maxf(ymax_after, y)
	for i in range(hist.size() - 1, -1, -1):
		if absf(hist[i] - y0) > 0.003:
			settle = (i + 1) * dt
			break
	m("drop", "dropped 0.25 m at rest: wheel compression up to %.3f m (bump stop at %.2f), body %.3f m below ride height at the lowest, rebound %.3f m above, settled (±3 mm) after %.2f s" % [
		cmax, truck.config.travel_up, y0 - ymin, ymax_after - y0, settle])
	res["drop_compression"] = snappedf(cmax, 0.001)
	res["drop_rebound"] = snappedf(ymax_after - y0, 0.001)
	res["drop_settle_s"] = snappedf(settle, 0.01)
	check("suspension compresses and rebounds without bouncing on (settled within 2.5 s, rebound < 4 cm)",
		settle > 0.0 and settle < 2.5 and ymax_after - y0 < 0.04, "%.2f s, %.3f m" % [settle, ymax_after - y0])


## Over a 6 cm hump at a given speed: compression, body motion, settling after the rear axle.
func test_hump(kmh: float) -> void:
	var dt := 1.0 / 60.0
	_start(HUMP_X, HUMP_Z - 120.0, kmh)
	await _settle(kmh)
	_reset_pv()
	var cmax := 0.0
	var cmin := 0.0
	var vert := 0.0
	var pitch_amp := 0.0
	var passed_t := -1.0
	var last_move := 0.0
	var t := 0.0
	var rear_z := truck.config.front_axle_z - truck.config.wheelbase
	var ref_pitch := 0.0
	while t < 25.0:
		_hold(kmh)
		await _ticks(1)
		t += dt
		var s := _sample(dt)
		var z := truck.global_position.z
		if z < HUMP_Z - 20.0:
			ref_pitch = s["pitch"]
		if z > HUMP_Z - 10.0:
			for w in truck.wheels:
				cmax = maxf(cmax, w.compression)
				cmin = minf(cmin, w.compression)
			vert = maxf(vert, absf(s["vert"]))
			pitch_amp = maxf(pitch_amp, absf(s["pitch"] - ref_pitch))
		if passed_t < 0.0 and z + rear_z > HUMP_Z + 1.3:
			passed_t = t
		if passed_t >= 0.0 and (absf(s["heave"]) > 0.01 or absf(s["pitch"] - ref_pitch) > 0.05):
			last_move = t
		if passed_t >= 0.0 and t > passed_t + 4.0:
			break
	var settle := maxf(last_move - passed_t, 0.0)
	m("hump", "%d km/h over a 6 cm hump: wheel travel +%.3f / %.3f m, body vertical acceleration up to %.2f m/s², pitch up to %.2f°, still moving %.2f s after the rear axle left it" % [
		kmh, cmax, cmin, vert, pitch_amp, settle])
	var k := "hump_%d" % kmh
	res[k + "_travel"] = snappedf(cmax, 0.001)
	res[k + "_vert"] = snappedf(vert, 0.01)
	res[k + "_settle_s"] = snappedf(settle, 0.01)
	check("over a 6 cm hump at %d km/h the body moves and calms down within 1.5 s, without hitting the bump stops" % kmh,
		settle < 1.5 and cmax < truck.config.travel_up - 0.001 and cmax > 0.01, "settle %.2f s, travel %.3f m" % [settle, cmax])


## Full throttle from rest: the rear squats (nose up) while the truck pulls away.
func test_squat() -> void:
	var dt := 1.0 / 60.0
	_start(0.0, -1300.0, 0.0)
	truck.handbrake = false
	await _ticks(30)
	_reset_pv()
	var nose_up := 0.0
	for i in 240:
		truck.throttle_input = 1.0
		truck.brake_input = 0.0
		await _ticks(1)
		nose_up = maxf(nose_up, _sample(dt)["pitch"])
	truck.throttle_input = 0.0
	m("squat", "full throttle from rest, first 4 s: nose up to %.2f° (%.0f km/h after 4 s)" % [nose_up, truck.speed_kmh()])
	res["squat_deg"] = snappedf(nose_up, 0.01)
	check("pulling away hard the nose lifts a little (0.15–1.5°)", nose_up > 0.15 and nose_up < 1.5, "%.2f°" % nose_up)


# ------------------------------------------------------------------ grip

## Grip limits: too much steering at 60 km/h (the front tyres go past their peak: the truck runs
## wide, progressively, but does not spin); full throttle in 1st (traction control).
func test_grip_limits() -> void:
	var dt := 1.0 / 60.0
	# low-speed limit: 40 km/h, full lock (above the 0.66 g the speed limit allows at speed)
	_start(0.0, -1300.0, 40.0)
	await _settle(40.0)
	_reset_pv()
	var max_beta := 0.0 # rear-axle slip angle: the rear tyres sliding out (a spin), not the
	# geometric body slip of a tight low-speed turn
	var lat := 0.0
	var n := 0
	for i in 360:
		truck.steer_input = 1.0
		_hold(40.0)
		await _ticks(1)
		var s := _sample(dt)
		max_beta = maxf(max_beta, truck.rear_slip_deg(1.0)) # 6x4: at the middle of the tandem
		if i >= 300:
			lat += s["lat"]
			n += 1
	lat /= n
	m("grip limit", "40 km/h, full lock: lateral %.2f g (tyre grip %.2f), rear tyres' slip angle up to %.2f°" % [lat / g, truck.config.grip, max_beta])
	res["limit_40_g"] = snappedf(lat / g, 0.01)
	res["limit_40_beta"] = snappedf(max_beta, 0.01)
	check("the tyres cannot turn the truck harder than their grip allows (lateral ≤ grip), no spin (rear slip angle < 8°)",
		lat / g <= truck.config.grip * 1.02 and max_beta < 8.0, "%.2f g, rear slip angle %.2f°" % [lat / g, max_beta])
	# traction: full throttle from rest on a low-grip surface (grip × 0.35, wet ice-like)
	var c := truck.config
	var keep := c.grip
	c.grip = keep * 0.35
	_start(0.0, -1300.0, 0.0)
	truck.handbrake = false
	await _ticks(30)
	var asr := 0
	var spin := 0.0
	for i in 300:
		truck.throttle_input = 1.0
		await _ticks(1)
		if truck.asr_active:
			asr += 1
		for w in truck.wheels:
			if w.driven:
				spin = maxf(spin, w.omega * w.radius - w.long_speed)
	c.grip = keep
	truck.throttle_input = 0.0
	m("traction", "full throttle from rest on low grip (μ %.2f): traction control active %.1f s, wheel spin up to %.1f m/s, %.0f km/h after 5 s" % [
		keep * 0.35, asr * dt, spin, truck.speed_kmh()])
	res["asr_s"] = snappedf(asr * dt, 0.01)
	res["asr_spin"] = snappedf(spin, 0.01)
	check("traction control limits wheel spin on a slippery surface (spin < 3 m/s, the truck moves)",
		spin < 3.0 and truck.speed_kmh() > 3.0, "spin %.1f m/s, %.0f km/h" % [spin, truck.speed_kmh()])


# ------------------------------------------------------------------ Phase F 3rd correction: cornering chain

## Per-axle state averaged over a window: slip angles (°), side-force use of the axle's grip.
func _axle_state() -> Dictionary:
	var c := truck.config
	var out := {"fa": 0.0, "ra": 0.0, "fu": 0.0, "ru": 0.0, "fn": 0.0, "rn": 0.0, "minload": INF}
	var nf := 0
	var nr := 0
	var ff := 0.0
	var fr := 0.0
	for w in truck.wheels:
		if not w.contact:
			out["minload"] = 0.0
			continue
		out["minload"] = minf(out["minload"], w.load_n)
		var a := rad_to_deg(atan2(absf(w.lat_speed), maxf(absf(w.long_speed), 0.1)))
		var mu := c.grip * (1.0 if w.is_front else c.rear_grip_factor)
		if w.is_front:
			out["fa"] += a
			nf += 1
			ff += absf(w.force_lat)
			out["fn"] += mu * w.load_n
		else:
			out["ra"] += a
			nr += 1
			fr += absf(w.force_lat)
			out["rn"] += mu * w.load_n
	out["fa"] /= maxf(nf, 1)
	out["ra"] /= maxf(nr, 1)
	var n_front := 0.0
	var nt := 0.0
	var fy_body := 0.0
	var fx_body := 0.0
	var bx := truck.global_transform.basis.x
	var bz := truck.global_transform.basis.z
	for w in truck.wheels:
		if not w.contact:
			continue
		nt += w.load_n
		if w.is_front:
			n_front += w.load_n
		var head := truck.global_transform.basis * Basis(Vector3.UP, w.steer).z
		var latv := Vector3.UP.cross(head).normalized()
		var f := head * w.force_long + latv * w.force_lat
		fy_body += f.dot(bx)
		fx_body += f.dot(bz)
	out["fshare"] = n_front / maxf(nt, 1.0)
	out["ntot_g"] = nt / (truck.mass * g)
	out["fy_g"] = fy_body / (truck.mass * g)
	out["fx_g"] = fx_body / (truck.mass * g)
	out["fu"] = ff / maxf(out["fn"], 1.0)
	out["ru"] = fr / maxf(out["rn"], 1.0)
	return out


## Steady steering input held at each speed: what the input gives at the wheels and what the tyres
## make of it (lateral g, radius, understeer, slip angles, how much of each axle's grip is used).
## `--physfonly=corner` (measurement only, no checks).
func measure_corner_chain() -> void:
	var dt := 1.0 / 60.0
	var L := truck.wheelbase
	var speeds := [30.0, 50.0, 70.0, 80.0, 90.0, 120.0]
	var inputs := [0.25, 0.5, 0.7, 0.85, 1.0]
	var ramps := [70.0, 90.0]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cornerspeeds="):
			speeds = Array(a.trim_prefix("--cornerspeeds=").split(",")).map(func(x): return float(x))
		if a.begins_with("--cornerinputs="):
			inputs = Array(a.trim_prefix("--cornerinputs=").split(",")).map(func(x): return float(x))
		if a.begins_with("--cornerramps="):
			ramps = Array(a.trim_prefix("--cornerramps=").split(",", false)).map(func(x): return float(x))
	for kmh in speeds:
		for u in inputs:
			_start(0.0, -1300.0, kmh)
			await _settle(kmh)
			_reset_pv()
			var acc := {"lat": 0.0, "yaw": 0.0, "beta": 0.0, "fa": 0.0, "ra": 0.0, "fu": 0.0, "ru": 0.0, "kmh": 0.0, "sync": 0.0, "fshare": 0.0, "ntot_g": 0.0, "fy_g": 0.0, "fx_g": 0.0}
			var minload := INF
			var n := 0
			for i in 420:
				truck.steer_input = u
				_hold(kmh)
				await _ticks(1)
				var s := _sample(dt)
				if i >= 300:
					var ax := _axle_state()
					acc["lat"] += s["lat"]
					acc["yaw"] += s["yaw"]
					acc["beta"] += s["beta"]
					acc["kmh"] += s["kmh"]
					for k in ["fa", "ra", "fu", "ru", "fshare", "ntot_g", "fy_g", "fx_g"]:
						acc[k] += ax[k]
					minload = minf(minload, ax["minload"])
					for w in truck.wheels:
						if w.is_front:
							acc["sync"] = maxf(acc["sync"], absf(rad_to_deg(w.visual_steer - w.steer)))
					n += 1
			for k in ["lat", "yaw", "beta", "fa", "ra", "fu", "ru", "kmh", "fshare", "ntot_g", "fy_g", "fx_g"]:
				acc[k] /= n
			var v := float(acc["kmh"]) / 3.6
			var radius := v / maxf(deg_to_rad(absf(acc["yaw"])), 0.0001)
			var delta := rad_to_deg(truck.steer_angle)
			var geo := rad_to_deg(atan(L / radius))
			print("CORNER: %3d km/h in %.2f | wheels %5.2f° (geo %5.2f°, understeer %5.2f°) | lat %.2f g, R %6.0f m, yaw %5.2f °/s, speed %3.0f | slip front %5.2f° rear %5.2f°, body %5.2f° | grip used front %3.0f %% rear %3.0f %% | min wheel load %5.0f N | 3D sync %.2f° | front load %2.0f %%, loads %.2f mg, tyre side force %.2f g, tyre long force %.2f g" % [
				kmh, u, delta, geo, delta - geo, acc["lat"] / g, radius, acc["yaw"], acc["kmh"], acc["fa"], acc["ra"], acc["beta"],
				100.0 * acc["fu"], 100.0 * acc["ru"], minload, acc["sync"], 100.0 * acc["fshare"], acc["ntot_g"], acc["fy_g"], acc["fx_g"]])
	# ramp: input 0 -> 1 over 8 s at 70 and 90 km/h: where the lateral acceleration stops growing
	for kmh in ramps:
		_start(0.0, -1300.0, kmh)
		await _settle(kmh)
		_reset_pv()
		for i in 600:
			var u := minf(i * dt / 8.0, 1.0)
			truck.steer_input = u
			_hold(kmh)
			await _ticks(1)
			var s := _sample(dt)
			if i % 30 == 29:
				var ax := _axle_state()
				print("CORNER: ramp %d km/h t %.1f s in %.2f | wheels %5.2f° | lat %.2f g yaw %5.2f °/s speed %3.0f | slip front %5.2f° rear %5.2f° | used front %3.0f %% rear %3.0f %%" % [
					kmh, i * dt, u, rad_to_deg(truck.steer_angle), s["lat"] / g, s["yaw"], s["kmh"], ax["fa"], ax["ra"], 100.0 * ax["fu"], 100.0 * ax["ru"]])
	print("CORNER: done")
