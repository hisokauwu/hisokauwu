## Phase F correction round: can the truck follow the real curves of the map at a given speed?
##   godot --headless --path truck_inspection --fixed-fps 60 res://scenes/world_drive.tscn -- --curvetest --save-path=<abs dir>/savegame.cfg
## Prints "CURVE: ..." lines and "CURVE: PASS|FAIL (n checks, m failed)".
##   --curvemeasure: the same runs, never fails the exit code (before/after comparisons)
## 1. Every corner radius of every road of the map, by road class (with its speed limit).
## 2. Real corners of the map (picked by radius) driven at a constant 30/50/70/80/90/120 km/h by a
##    driver model (pure pursuit) that may use the full steering input: deviation from the lane
##    centre, steering input used, how long it was at full input, physics and visible wheel angle,
##    lateral acceleration. Where v²/R is within the truck's grip the truck must follow the curve
##    without running out of steering; where it is not, it must run wide by understeer (the
##    physical angle beyond what the curve needs), not because the steering stopped turning.
class_name RoadCurveTest
extends SwissWorldTest

const SPEEDS := [30.0, 50.0, 70.0, 80.0, 90.0, 120.0]
var radii := [60.0, 100.0, 150.0, 250.0, 400.0]
var speeds: Array = SPEEDS.duplicate()
var trace := false
## a curve counts as "within the grip" up to this lateral acceleration: the unladen tractor's
## tyres (grip 0.9) hold about 0.75 g in a steady turn; a driver plans with much less
const SAFE_G := 0.45
var measure_only := false
var rows := []
var all_bends := {} ## road class -> [tightest radius of each bend], measured from the road heading


func run(p: WorldDrive) -> void:
	wd = p
	md = p
	reg = md.mregion
	sdef = reg.sdef
	main = wd.driving
	truck = main.get("truck")
	main.input.set_physics_process(false)
	measure_only = "--curvemeasure" in OS.get_cmdline_user_args()
	# --curveset=name=value,... : truck config overrides (e.g. steer_overlimit_deg=0 = before the fix)
	# --curveradii=60,150 : only these target radii
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--curveset="):
			for kv in a.trim_prefix("--curveset=").split(","):
				var p2 := kv.split("=")
				truck.config.set(p2[0], (p2[1] == "true") if p2[1] in ["true", "false"] else float(p2[1]))
				print("CURVE: config %s = %s" % [p2[0], truck.config.get(p2[0])])
		if a == "--curvetrace":
			trace = true
		if a.begins_with("--curvespeeds="):
			speeds = []
			for x in a.trim_prefix("--curvespeeds=").split(","):
				speeds.append(float(x))
		if a.begins_with("--curveradii="):
			radii = []
			for x in a.trim_prefix("--curveradii=").split(","):
				radii.append(float(x))
	await _ticks(2)
	var corners := _pick_corners()
	curve_census()
	await curve_runs(corners)
	print("CURVE: SUMMARY %s" % JSON.stringify(rows))
	print("CURVE: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	md.streaming = false
	reg.finish_tasks()
	main.sound._exit_tree()
	OS.delay_msec(200)
	get_tree().quit(0 if (fails == 0 or measure_only) else 1)


func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		fails += 1
	print("CURVE: %s %s  [%s]" % ["OK  " if ok else "FAIL", label, detail])


## Bend radii of the whole map by road class (each bend counted once, at its tightest point
## over a 20 m window; open roads of 700 m or more; bends of 10 m or longer).
func curve_census() -> void:
	var by := {}
	for rd in reg.roads:
		by[rd.profile.name] = {"r": all_bends.get(rd.profile.name, []), "limit": rd.profile.speed_limit}
	for cls in by:
		var r: Array = by[cls]["r"]
		r.sort()
		if r.is_empty():
			continue
		var lim: float = by[cls]["limit"]
		var v := lim / 3.6
		var over := 0
		for x: float in r:
			if v * v / x / 9.81 > SAFE_G:
				over += 1
		print("CURVE: census %s (limit %d km/h): %d curves, radius min %.0f m, 10 %% %.0f m, median %.0f m; at the limit %.0f km/h the tightest needs %.2f g; %d curves need more than %.2f g at the limit" % [
			cls, lim, r.size(), r[0], r[int(r.size() * 0.1)], r[r.size() / 2], lim, v * v / r[0] / 9.81, over, SAFE_G])


## The map corner nearest each target radius (long enough to settle in: arc ≥ 25 m), on a road
## with room before it (300 m) and after it (150 m).
func _pick_corners() -> Array:
	# (the road's own corner list splits one bend into several vertex corners whose radii are
	# not the bend's real radius, so the curvature is measured here from the road's heading)
	var cand := []
	const STEP := 5.0
	for rd in reg.roads:
		if rd.closed or rd.length < 700.0:
			continue
		if rd.profile == null:
			continue
		var n := int(rd.length / STEP)
		var ang := PackedFloat32Array()
		ang.resize(n + 1)
		var prev := 0.0
		for i in n + 1:
			var f := rd.frame_at(i * STEP)
			var a := atan2(f.basis.z.x, f.basis.z.z)
			if i > 0:
				a = prev + wrapf(a - prev, -PI, PI)
			ang[i] = a
			prev = a
		# radius over a 20 m window (signed: + = turning one way)
		var rad := PackedFloat32Array()
		rad.resize(n + 1)
		for i in n + 1:
			var a0 := ang[maxi(i - 2, 0)]
			var a1 := ang[mini(i + 2, n)]
			var da := absf(a1 - a0)
			rad[i] = 20.0 / da if da > 1e-4 else 1e6
		for i in range(4, n - 4):
			var r := rad[i]
			if r > 600.0:
				continue
			var is_min := true
			for k in range(maxi(i - 6, 0), mini(i + 7, n + 1)):
				if rad[k] < r:
					is_min = false
			if not is_min:
				continue
			# the arc: where the radius stays within 1.3 x the tightest
			var a := i
			while a > 0 and rad[a - 1] < r * 1.3:
				a -= 1
			var b := i
			while b < n and rad[b + 1] < r * 1.3:
				b += 1
			var s_a := a * STEP
			var s_b := b * STEP
			if s_b - s_a >= 10.0:
				if not all_bends.has(rd.profile.name):
					all_bends[rd.profile.name] = []
				all_bends[rd.profile.name].append(r)
			if s_b - s_a < 20.0 or s_a < 320.0 or s_b > rd.length - 170.0:
				continue
			# a clean run-up: every bend in the 300 m before it (and just after it) at least 20 %
			# wider, so this bend is the hardest point of the run and is what gets measured (the
			# roads of the map wind a lot: half of all points have a radius under 600 m)
			var clean := true
			for k in range(int((s_a - 300.0) / STEP), mini(int((s_b + 60.0) / STEP), n) + 1):
				if (k < a or k > b) and rad[k] < r * 1.2:
					clean = false
					break
			if not clean:
				continue
			var turn := signf(ang[mini(i + 2, n)] - ang[maxi(i - 2, 0)])
			cand.append({"road": rd, "r": r, "len": s_b - s_a, "s": (s_a + s_b) * 0.5, "turn": turn})
	print("CURVE: %d measured bends with a clean run-up" % cand.size())
	var out := []
	for target: float in radii:
		var best := {}
		var bd := INF
		for c: Dictionary in cand:
			var d := absf(log(float(c["r"]) / target))
			if d < bd:
				bd = d
				best = c
		if not best.is_empty():
			out.append(best)
	return out


func curve_runs(corners: Array) -> void:
	for c: Dictionary in corners:
		var rd: RoadPath = c["road"]
		print("CURVE: corner R %.0f m (arc %.0f m) on %s (%s, limit %d km/h), turning %s" % [
			c["r"], c["len"], rd.id, rd.profile.name, rd.profile.speed_limit, "left" if float(c["turn"]) > 0.0 else "right"])
		for kmh: float in speeds:
			var res := await _run_corner(rd, c, kmh)
			rows.append(res)
			var need_g: float = res["need_g"]
			var line := "R %.0f m at %.0f km/h (needs %.2f g): kept %.0f km/h, max off the lane centre %.2f m (in the arc %.2f m), steering input up to %.2f, at full input %.1f s, road wheels up to %.2f° (curve needs %.2f° + tyre slip), shown %.2f°, lateral up to %.2f g, rear slip %.1f°, %s" % [
				res["r"], kmh, need_g, res["kmh"], res["dev"], res["dev_arc"], res["u_max"], res["sat_s"], res["steer_deg"], res["geo_deg"], res["vis_deg"], res["lat_g"], res["rear_slip"], res["result"]]
			print("CURVE: run " + line)
			if need_g <= SAFE_G:
				check("R %.0f m at %.0f km/h (%.2f g, within the grip): follows the curve (off the lane centre < 1.0 m) without running out of steering (full input < 0.5 s)" % [res["r"], kmh, need_g],
					res["dev"] < 1.0 and res["sat_s"] < 0.5, line)
			else:
				# too fast for the curve: allowed to run wide, but the steering must still turn the
				# wheels past the angle the curve needs (understeer), and the truck must not spin
				check("R %.0f m at %.0f km/h (%.2f g, beyond a safe speed): the wheels still turn further than the curve needs (no steering lock), no spin" % [res["r"], kmh, need_g],
					res["steer_deg"] > res["geo_deg"] and res["rear_slip"] < 10.0, line)
		# like a player: arrive at 90 km/h and brake (up to 3 m/s²) to a safe speed for the curve
		# (0.3 g) while steering into it; the steering must open up as the truck slows
		var res2 := await _run_corner(rd, c, 90.0, true)
		rows.append(res2)
		var line2 := "R %.0f m, braking from 90 km/h into the curve (to %.0f km/h): max off the lane centre %.2f m (in the arc %.2f m), steering input up to %.2f, at full input %.1f s, road wheels up to %.2f° (curve needs %.2f°), lateral up to %.2f g, %s" % [
			res2["r"], res2["kmh"], res2["dev"], res2["dev_arc"], res2["u_max"], res2["sat_s"], res2["steer_deg"], res2["geo_deg"], res2["lat_g"], res2["result"]]
		print("CURVE: run " + line2)
		check("R %.0f m: braking from 90 km/h to a safe speed and steering in, the truck follows the curve (off the lane centre < 1.0 m, full input < 0.5 s)" % res2["r"],
			res2["dev"] < 1.0 and res2["sat_s"] < 0.5, line2)


func _run_corner(rd: RoadPath, c: Dictionary, kmh: float, brake_in := false) -> Dictionary:
	var v := kmh / 3.6
	var v_safe := sqrt(0.3 * 9.81 * float(c["r"]))
	var sc: float = c["s"]
	var ln: float = c["len"]
	var s0 := sc - ln * 0.5 - 300.0
	var s1 := sc + ln * 0.5 + 150.0
	var lat := rd.profile.drive_lane(1)
	var start := rd.frame_at(s0, lat, 1)
	reg.stream_now(start.origin)
	place_running(Transform3D(start.basis, start.origin + Vector3(0, 0.3, 0)), v)
	truck.handbrake = false
	await _ticks(2)
	path_clear()
	path_add_all(lane(rd, s0, s1, lat, v, "c"), v, "c")
	_idx = 0
	_int = 0.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	var res := {"r": c["r"], "road": rd.id, "kmh_target": kmh, "need_g": v * v / float(c["r"]) / 9.81, "dev": 0.0, "dev_arc": 0.0,
		"u_max": 0.0, "sat_s": 0.0, "steer_deg": 0.0, "vis_deg": 0.0, "lat_g": 0.0, "rear_slip": 0.0, "kmh": 0.0,
		"geo_deg": rad_to_deg(atan(truck.wheelbase / float(c["r"])))}
	var t := 0.0
	var arc0 := sc - ln * 0.5
	var arc1 := sc + ln * 0.5
	var min_kmh := INF
	var overturned := false
	var lat_f := 0.0
	var max_t := (s1 - s0) / maxf(v, 3.0) + 25.0
	while t < max_t:
		await get_tree().physics_frame
		t += dt
		var dev := absf(steer_on_path())
		var s := rd.nearest(truck.global_position).x
		var vt := v
		if brake_in:
			vt = minf(v, sqrt(v_safe * v_safe + 2.0 * 2.5 * maxf(arc0 - 20.0 - s, 0.0)))
		hold_speed(vt, dt)
		if trace and int(t / dt) % 15 == 0:
			var crv := 0.0
			for k in rd.corner_s.size():
				if rd.corner_radius[k] > 0.0 and absf(s - rd.corner_s[k]) < rd.corner_len[k] * 0.5:
					crv = rd.corner_radius[k]
			print("CURVE: trace t %.2f s %.0f (arc %.0f..%.0f) %.0f km/h dev %.2f u %.2f wheels %.2f° yaw %.2f g roll %.1f° in a corner R %.0f" % [
				t, s, arc0, arc1, truck.speed_kmh(), dev, truck.steer_input, rad_to_deg(truck.steer_angle),
				truck.angular_velocity.y * truck.linear_velocity.length() / 9.81, rad_to_deg(truck.global_transform.basis.get_euler().z), crv])
		var past_settle := s > s0 + 150.0
		if past_settle:
			res["dev"] = maxf(res["dev"], dev)
			if s > arc0 and s < arc1:
				res["dev_arc"] = maxf(res["dev_arc"], dev)
				min_kmh = minf(min_kmh, truck.speed_kmh())
			# a truck that went off the road and rolled onto its side can slide back near the lane:
			# its wheels then move sideways, which is not a skid on the road
			if absf(truck.global_transform.basis.get_euler().z) > deg_to_rad(30.0) or absf(truck.global_transform.basis.get_euler().x) > deg_to_rad(30.0):
				if not overturned:
					res["overturned_at_s"] = snappedf(s, 1.0)
				overturned = true
			var u := absf(truck.steer_input)
			res["u_max"] = maxf(res["u_max"], u)
			if u > 0.999:
				res["sat_s"] += dt
			res["steer_deg"] = maxf(res["steer_deg"], rad_to_deg(absf(truck.steer_angle)))
			for w in truck.wheels:
				if w.is_front:
					res["vis_deg"] = maxf(res["vis_deg"], rad_to_deg(absf(w.visual_steer)))
				elif absf(w.long_speed) > 2.0 and dev < 3.5 and not overturned: # skid while still on the road (not after a crash)
					res["rear_slip"] = maxf(res["rear_slip"], rad_to_deg(atan2(absf(w.lat_speed), absf(w.long_speed))))
			var fwd := truck.linear_velocity.length()
			# yaw rate x speed, smoothed over ~0.25 s (single frames spike when a wheel hits a kerb)
			lat_f = lerpf(lat_f, absf(truck.angular_velocity.y) * fwd / 9.81, 1.0 - exp(-dt / 0.25))
			res["lat_g"] = maxf(res["lat_g"], lat_f)
		if _idx >= _path.size() - 3 or s >= s1 - 2.0:
			break
		if dev > 25.0:
			break
	truck.throttle_input = 0.0
	truck.brake_input = 0.0
	truck.steer_input = 0.0
	res["kmh"] = min_kmh if min_kmh < INF else truck.speed_kmh()
	var half := rd.profile.lane_width * 0.5
	if res["dev"] < 1.0:
		res["result"] = "followed the lane"
	elif res["dev"] < half + rd.profile.lane_width:
		res["result"] = "ran wide into the next lane"
	else:
		res["result"] = "LEFT THE ROAD"
	if overturned:
		res["result"] += " (overturned off the road)"
	for key in ["dev", "dev_arc", "u_max", "sat_s", "steer_deg", "vis_deg", "lat_g", "rear_slip", "kmh", "need_g", "geo_deg"]:
		res[key] = snappedf(res[key], 0.01)
	res.erase("road")
	return res
