## Phase F, second correction round: how the truck stops on the real roads of the map.
##   godot --headless --path truck_inspection --fixed-fps 60 res://scenes/world_drive.tscn -- --braketest --save-path=<abs dir>/savegame.cfg
## Prints "BRAKE: ..." lines and "BRAKE: PASS|FAIL (n checks, m failed)".
##   --brakemeasure: the same runs, never fails the exit code (before/after comparisons)
##   --brakeset=name=value,... : truck config overrides (A/B)
## Sites: straight roads (with their own grade and crossfall) and a gentle curve, picked from the
## map's road geometry. At each site the truck arrives at 30/50/80/90 km/h and brakes to a stop
## while a driver model keeps it in its lane, with three pedal styles:
##   normal       the pedal held at 35 %
##   progressive  the pedal pressed from 0 to 70 % over 2 s, then held
##   emergency    the pedal pressed fully at once
## The pedal goes through the same driver assists as the touch pedal (hill hold).
## Per stop: distance, time, mean and peak deceleration, tyre slip, locked wheels, ABS time,
## retarder use, deviation from the lane, body slip and rear slip angle, the "skid" signal that
## drives the tyre smoke, and what the truck does after the stop (brake held, then released).
class_name BrakeMeasure
extends SwissWorldTest

const SPEEDS := [30.0, 50.0, 80.0, 90.0]
const MODES := ["normal", "progressive", "emergency"]
var speeds: Array = SPEEDS.duplicate()
var modes: Array = MODES.duplicate()
var measure_only := false
var rows := []


func run(p: WorldDrive) -> void:
	wd = p
	md = p
	reg = md.mregion
	sdef = reg.sdef
	main = wd.driving
	truck = main.get("truck")
	main.input.set_physics_process(false)
	main.input.assists.reset()
	measure_only = "--brakemeasure" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--brakeset="):
			for kv in a.trim_prefix("--brakeset=").split(","):
				var p2 := kv.split("=")
				truck.config.set(p2[0], (p2[1] == "true") if p2[1] in ["true", "false"] else float(p2[1]))
				print("BRAKE: config %s = %s" % [p2[0], truck.config.get(p2[0])])
		if a.begins_with("--brakespeeds="):
			speeds = []
			for x in a.trim_prefix("--brakespeeds=").split(","):
				speeds.append(float(x))
		if a.begins_with("--brakemodes="):
			modes = Array(a.trim_prefix("--brakemodes=").split(","))
	await _ticks(2)
	var c := truck.config
	print("BRAKE: setup: mass %.0f kg, brakes front %.0f / rear %.0f N·m per wheel, lag %.2f s, ABS %s, retarder %.0f N·m (blend %.2f)" % [
		truck.mass, c.brake_torque_front, c.brake_torque_rear, c.brake_lag, c.abs_enabled, c.retarder_torque, c.retarder_brake_blend])
	var sites := _pick_sites()
	for site: Dictionary in sites:
		var rd: RoadPath = site["road"]
		print("BRAKE: site %s: %s (%s), braking point s %.0f m, grade %+.1f %%, crossfall %+.1f %%, radius %s" % [
			site["name"], rd.id, rd.profile.name, site["s"], site["grade"], site["cross"],
			"straight" if site["r"] > 5000.0 else "%.0f m" % site["r"]])
		for kmh: float in speeds:
			if site["name"] == "curve" and kmh * kmh / 12.96 / float(site["r"]) / 9.81 > 0.3:
				continue # only speeds a driver would take into this curve (≤ 0.3 g)
			for mode: String in modes:
				var r := await _stop(site, kmh, mode)
				rows.append(r)
				_report(r)
		if site["name"] == "curve":
			# the player's case: arriving fast and braking hard into the curve, steering into it
			# while still braking (braking starts 60 m before the bend)
			for kmh: float in [80.0, 90.0]:
				for mode: String in ["progressive", "emergency"]:
					var r := await _stop(site, kmh, mode, -60.0)
					r["site"] = "curve entry"
					rows.append(r)
					_report(r)
	print("BRAKE: SUMMARY %s" % JSON.stringify(rows))
	print("BRAKE: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	md.streaming = false
	reg.finish_tasks()
	main.sound._exit_tree()
	OS.delay_msec(200)
	get_tree().quit(0 if (fails == 0 or measure_only) else 1)


func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		fails += 1
	print("BRAKE: %s %s  [%s]" % ["OK  " if ok else "FAIL", label, detail])


## Road geometry at s: [radius over 40 m, grade %, crossfall % (at the drive lane)].
func _geo(rd: RoadPath, s: float) -> Array:
	var a := rd.frame_at(s - 20.0)
	var b := rd.frame_at(s + 20.0)
	var da := absf(wrapf(atan2(b.basis.z.x, b.basis.z.z) - atan2(a.basis.z.x, a.basis.z.z), -PI, PI))
	var r := 40.0 / da if da > 1e-4 else 1e6
	var f := rd.frame_at(s, rd.profile.drive_lane(1), 1)
	var grade := (b.origin.y - a.origin.y) / 40.0 * 100.0
	var cross := f.basis.x.y / maxf(Vector2(f.basis.x.x, f.basis.x.z).length(), 0.01) * 100.0
	return [r, grade, cross]


## Straight sites (no bend under 1500 m from 250 m before to 120 m after the braking point):
## the flattest, the steepest downhill and the largest crossfall; and a gentle curve
## (radius 180–450 m for at least 100 m after the braking point).
func _pick_sites() -> Array:
	var straight := []
	var curves := []
	for rd in reg.roads:
		if rd.closed or rd.length < 700.0 or rd.profile == null:
			continue
		var s := 300.0
		while s < rd.length - 200.0:
			var ok := true
			var k := s - 250.0
			while k <= s + 120.0:
				if float(_geo(rd, k)[0]) < 1500.0:
					ok = false
					break
				k += 10.0
			var g := _geo(rd, s)
			if ok:
				straight.append({"road": rd, "s": s, "r": 1e6, "grade": g[1], "cross": g[2]})
			else:
				# curve: run-up straight-ish (≥ 800 m) then 100 m of 180–450 m radius from s
				var run_ok := true
				k = s - 200.0
				while k < s - 30.0:
					if float(_geo(rd, k)[0]) < 800.0:
						run_ok = false
						break
					k += 10.0
				var arc_ok := run_ok
				var rmin := 1e6
				k = s
				while arc_ok and k <= s + 100.0:
					var rr: float = _geo(rd, k)[0]
					rmin = minf(rmin, rr)
					if rr < 180.0 or rr > 450.0:
						arc_ok = false
					k += 10.0
				if arc_ok:
					curves.append({"road": rd, "s": s, "r": rmin, "grade": g[1], "cross": g[2]})
			s += 40.0
	print("BRAKE: %d straight braking points, %d curve braking points on the map" % [straight.size(), curves.size()])
	var out := []
	if not straight.is_empty():
		var flat: Dictionary = straight[0]
		var down: Dictionary = straight[0]
		var crs: Dictionary = straight[0]
		for st: Dictionary in straight:
			if absf(st["grade"]) + absf(st["cross"]) < absf(flat["grade"]) + absf(flat["cross"]):
				flat = st
			if st["grade"] < down["grade"]:
				down = st
			if absf(st["cross"]) > absf(crs["cross"]):
				crs = st
		flat["name"] = "flat"
		down["name"] = "downhill"
		crs["name"] = "crossfall"
		out.append(flat)
		if down != flat:
			out.append(down)
		if crs != flat and crs != down:
			out.append(crs)
	if not curves.is_empty():
		var best: Dictionary = curves[0]
		for cv: Dictionary in curves:
			if absf(cv["grade"]) < absf(best["grade"]) and cv["r"] < 400.0:
				best = cv
		best["name"] = "curve"
		out.append(best)
	return out


func _pedal(mode: String, t: float) -> float:
	match mode:
		"normal":
			return 0.35
		"progressive":
			return clampf(t / 2.0, 0.0, 1.0) * 0.7
		_:
			return 1.0


func _stop(site: Dictionary, kmh: float, mode: String, offset := 0.0) -> Dictionary:
	var rd: RoadPath = site["road"]
	var v := kmh / 3.6
	var s_brake: float = float(site["s"]) + offset
	var lat := rd.profile.drive_lane(1)
	var run_up := 300.0 + v * 4.0 # the gearbox shifts up from the placement before the speed settles
	var s0 := s_brake - run_up
	var s1 := minf(s_brake + 220.0, rd.length - 5.0)
	var start := rd.frame_at(s0, lat, 1)
	reg.stream_now(start.origin)
	main.input.assists.reset()
	place_running(Transform3D(start.basis, start.origin + Vector3(0, 0.3, 0)), v)
	truck.handbrake = false
	await _ticks(2)
	path_clear()
	path_add_all(lane(rd, s0, s1, lat, v, "c"), v, "c")
	_idx = 0
	_int = 0.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	var assists: DriverAssists = main.input.assists
	# run-up at a constant speed
	var t := 0.0
	while t < 60.0:
		await get_tree().physics_frame
		t += dt
		steer_on_path()
		hold_speed(v, dt)
		if rd.nearest(truck.global_position).x >= s_brake:
			break
	var r := {"site": site["name"], "kmh": kmh, "mode": mode, "v0": truck.speed_kmh(), "dist": 0.0, "time": 0.0, "mean": 0.0, "peak": 0.0,
		"slip": 0.0, "locked": 0, "abs": 0.0, "ret": 0.0, "dev": 0.0, "beta": 0.0, "rear_slip": 0.0, "smoke": 0.0, "smoke_s": 0.0,
		"stop_jerk": 0.0, "slip_kmh": 0.0, "stop_slip": 0.0, "slip_wheel": "", "hold_move": 0.0, "release_move": 0.0, "pitch_swing": 0.0, "front_share": 0.0}
	var p0 := truck.global_position
	var v0 := truck.linear_velocity.length()
	var pv := truck.linear_velocity
	var acc_f := 0.0
	var prev_acc := 0.0
	var fsum := 0.0
	var tsum := 0.0
	t = 0.0
	var dev0 := absf(steer_on_path())
	while t < 30.0:
		var pedal := _pedal(mode, t)
		truck.throttle_input = 0.0
		truck.brake_input = assists.apply(truck, dt, 0.0, pedal).y
		await get_tree().physics_frame
		t += dt
		var dev := absf(steer_on_path())
		var b := truck.global_transform.basis
		var vel := truck.linear_velocity
		var acc := -(vel - pv).dot(b.z) / dt
		pv = vel
		acc_f = lerpf(acc_f, acc, 1.0 - exp(-dt / 0.1))
		r["peak"] = maxf(r["peak"], acc_f)
		r["dev"] = maxf(r["dev"], dev - dev0)
		var lv := Vector2(vel.dot(b.x), vel.dot(b.z))
		if lv.y > 15.0 / 3.6:
			r["beta"] = maxf(r["beta"], rad_to_deg(absf(atan2(lv.x, absf(lv.y)))))
		r["ret"] = maxf(r["ret"], truck.drivetrain.retarder)
		if truck.abs_active():
			r["abs"] += dt
		var smoke := 0.0
		for w in truck.wheels:
			if w.contact and absf(w.long_speed) > 1.0:
				# (the last moment of the stop, under 10 km/h, is the brake catching the wheel
				# as it stops: reported apart as the stop bite)
				if truck.speed_kmh() < 10.0:
					r["stop_slip"] = maxf(r["stop_slip"], -w.slip_ratio)
				elif -w.slip_ratio > r["slip"]:
					r["slip"] = -w.slip_ratio
					r["slip_kmh"] = truck.speed_kmh()
					r["slip_wheel"] = "front" if w.is_front else "rear"
				if absf(w.omega) < 0.5:
					r["locked"] += 1
				if not w.is_front and absf(w.long_speed) > 2.0:
					r["rear_slip"] = maxf(r["rear_slip"], rad_to_deg(atan2(absf(w.lat_speed), absf(w.long_speed))))
			if w.contact:
				smoke = maxf(smoke, clampf(absf(w.slip_ratio) * 2.5 + w.skid + absf(w.lat_speed) * 0.15, 0.0, 1.0))
				if w.is_front:
					fsum += maxf(-w.force_long, 0.0)
				tsum += maxf(-w.force_long, 0.0)
		r["smoke"] = maxf(r["smoke"], smoke)
		if smoke > 0.5:
			r["smoke_s"] += dt
		if truck.speed_kmh() < 8.0:
			r["stop_jerk"] = maxf(r["stop_jerk"], absf(acc - prev_acc) / dt)
		prev_acc = acc
		if truck.linear_velocity.length() < 0.15:
			break
	var d := truck.global_position - p0
	r["dist"] = Vector2(d.x, d.z).length()
	r["time"] = t
	r["mean"] = v0 / maxf(t, 0.01)
	r["front_share"] = fsum / maxf(tsum, 1.0)
	# after the stop: the pedal held 1.5 s (the truck must not creep or slide), then released 2 s
	# (hill hold, then the automatic gearbox's creep in D on the flat)
	var ps := truck.global_position
	var pmin := 99.0
	var pmax := -99.0
	for i in 90:
		truck.brake_input = assists.apply(truck, dt, 0.0, _pedal(mode, 99.0)).y
		await get_tree().physics_frame
		var pitch := rad_to_deg(atan2(truck.global_transform.basis.z.y, truck.global_transform.basis.y.y))
		pmin = minf(pmin, pitch)
		pmax = maxf(pmax, pitch)
	r["hold_move"] = truck.global_position.distance_to(ps)
	r["pitch_swing"] = pmax - pmin
	ps = truck.global_position
	for i in 60:
		truck.brake_input = assists.apply(truck, dt, 0.0, 0.0).y
		await get_tree().physics_frame
	r["release_move"] = truck.global_position.distance_to(ps)
	truck.brake_input = 0.0
	truck.steer_input = 0.0
	for key in r:
		if r[key] is float:
			r[key] = snappedf(r[key], 0.01)
	return r


func _report(r: Dictionary) -> void:
	var g := 9.81
	var line := "%s %s from %.0f km/h: %.1f m, %.2f s, mean %.2f m/s² (%.2f g), peak %.2f m/s², tyre slip up to %.0f %% (%s, at %.0f km/h), slip at the stop bite (< 10 km/h) %.0f %%, locked wheel-ticks %d, ABS %.2f s, retarder up to %.0f %%, front share of braking %.0f %%, off the lane +%.2f m, body slip %.2f°, rear slip angle %.2f°, skid signal up to %.2f (%.2f s over 0.5), stop jerk %.0f m/s³, after the stop: pedal held %.3f m, pitch swing %.2f°, released 1 s %.3f m" % [
		r["site"], r["mode"], r["v0"], r["dist"], r["time"], r["mean"], r["mean"] / g, r["peak"], r["slip"] * 100.0, r["slip_wheel"], r["slip_kmh"], r["stop_slip"] * 100.0, r["locked"],
		r["abs"], r["ret"] * 100.0, r["front_share"] * 100.0, r["dev"], r["beta"], r["rear_slip"], r["smoke"], r["smoke_s"],
		r["stop_jerk"], r["hold_move"], r["pitch_swing"], r["release_move"]]
	print("BRAKE: run " + line)
	var kmh: float = r["kmh"]
	# controlled, straight stop in the lane in every style, no wheel locked
	var dev_max := 1.0 if r["site"] == "curve entry" else 0.5
	check("%s %s %.0f km/h: stays in its lane (< %.1f m), no wheel locks, no slide (body slip < 2°, rear slip < 3°)" % [r["site"], r["mode"], kmh, dev_max],
		r["dev"] < dev_max and r["locked"] == 0 and r["beta"] < 2.0 and r["rear_slip"] < 3.0, line)
	# a normal or progressive stop keeps the tyres well below the peak of their curve (~10 % slip),
	# so they keep their side grip; an emergency stop may reach the peak but not slide past it
	var slip_max := 0.15 if r["mode"] == "emergency" else 0.06
	check("%s %s %.0f km/h: tyre slip above 10 km/h ≤ %.0f %% (the tyres keep rolling and keep their side grip)" % [r["site"], r["mode"], kmh, slip_max * 100.0],
		r["slip"] <= slip_max, line)
	check("%s %s %.0f km/h: stands still after the stop (pedal held: < 5 cm)" % [r["site"], r["mode"], kmh],
		r["hold_move"] < 0.05, line)
	if r["mode"] == "emergency":
		var limit: float = 0.15 * kmh + kmh * kmh / 130.0
		check("%s emergency %.0f km/h: within the UN R13 stopping distance (%.0f m), 0.5–0.8 g" % [r["site"], kmh, limit],
			r["dist"] < limit and r["mean"] / g > 0.5 and r["mean"] / g < 0.8, line)
	elif r["mode"] == "normal":
		check("%s normal %.0f km/h: a moderate stop (1.5–4 m/s² mean)" % [r["site"], kmh],
			r["mean"] > 1.5 and r["mean"] < 4.0, line)
	if r["v0"] < kmh - 4.0:
		print("BRAKE: note: the run-up reached only %.0f of %.0f km/h" % [r["v0"], kmh])
