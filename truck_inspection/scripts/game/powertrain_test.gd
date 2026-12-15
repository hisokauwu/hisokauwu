## Phase C checks: every engine and gearbox of the catalogue in the real truck physics (the
## driving scene's test track), the speed limiter, engine braking and the retarder.
##   godot --headless --path . --fixed-fps 60 res://scenes/driving.tscn -- --drivetest --powertest
## Prints "POWERTEST: OK|FAIL <check> [detail]", "POWERTEST: info ..." and a final PASS/FAIL.
## Uses the helpers of DriveTest (place, drive_off, the flat 10 km strip and the 7 % strip).
class_name PowertrainTest
extends RefCounted

var dt: DriveTest
var truck: TruckVehicle
var fails := 0
var checks := 0
var lines: Array[String] = [] ## the measurements, for the report

const STOCK_ENGINE := "eng_l6_450"
const STOCK_GEARBOX := "gb_12_direct"
const TEST_GEARBOX := "gb_16_overdrive" ## takes every engine (3800 N·m): the engine comparison


func _init(p_dt: DriveTest) -> void:
	dt = p_dt
	truck = dt.truck


func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		fails += 1
	print("POWERTEST: %s %s  [%s]" % ["OK  " if ok else "FAIL", label, detail])


func info(s: String) -> void:
	lines.append(s)
	print("POWERTEST: info " + s)


func run() -> void:
	var shots := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--limitermenu="):
			shots = a.trim_prefix("--limitermenu=")
	if shots != "": # only the menu page, drawn (xvfb), with pictures
		await test_limiter_menu(shots)
		print("POWERTEST: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])
		return
	dt._m_setup()
	await dt._ticks(2)
	await test_limiter_menu("")
	test_data()
	test_stock_default()
	await test_engines_acceleration()
	await test_engines_hill()
	await test_gearboxes()
	await test_manual()
	await test_reverse_neutral()
	await test_limiter()
	await test_engine_braking_retarder()
	await test_top_speed_vs_theory()
	print("POWERTEST: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])


# ------------------------------------------------------------------ setup helpers

func engines() -> Array[String]:
	var out: Array[String] = []
	for it in TruckCatalog.items():
		if it.slot == "engine":
			out.append(it.id)
	return out


func gearboxes() -> Array[String]:
	var out: Array[String] = []
	for it in TruckCatalog.items():
		if it.slot == "gearbox":
			out.append(it.id)
	return out


func configure(engine: String, gearbox: String, retarder := "", lim_on := true, lim := 120.0) -> String:
	var s := TruckSetup.new()
	s.slots["engine"] = [engine, ""]
	s.slots["gearbox"] = [gearbox, ""]
	s.slots["retarder"] = [retarder, ""]
	var why := Powertrain.apply(truck.config, s, lim_on, lim)
	truck.drivetrain.on_config_changed()
	return why


## From rest on the flat strip, full throttle in D: {mark km/h: seconds}, gears used, max rpm.
func accel_run(marks: Array, t_max: float) -> Dictionary:
	dt.place(Vector3(DriveTest.M_STRIP_X, 0.0, -950.0))
	dt.drive_off()
	await dt._seconds(0.5)
	truck.throttle_input = 1.0
	var d := truck.drivetrain
	var times := {}
	var gears: Array[int] = []
	var max_rpm := 0.0
	var t := 0.0
	var step := 1.0 / Engine.physics_ticks_per_second
	while t < t_max and times.size() < marks.size():
		await dt.get_tree().physics_frame
		t += step
		max_rpm = maxf(max_rpm, d.rpm)
		if not d.shifting and d.clutch_locked and (gears.is_empty() or gears[-1] != d.gear):
			gears.append(d.gear)
		for m: float in marks:
			if not times.has(m) and truck.speed_kmh() >= m:
				times[m] = t
	truck.throttle_input = 0.0
	return {"times": times, "gears": gears, "max_rpm": max_rpm}


## Steady state: speed after `secs` of full throttle from `start_kmh` in D on `xf`.
func hold_run(xf: Transform3D, start_kmh: float, secs: float, throttle := 1.0) -> float:
	dt._m_running(xf, start_kmh)
	truck.throttle_input = throttle
	await dt._seconds(secs)
	truck.throttle_input = 0.0
	return truck.speed_kmh()


func _t(times: Dictionary, m: float) -> String:
	return ("%.1f s" % times[m]) if times.has(m) else "not reached"


# ------------------------------------------------------------------ 1. data

func test_data() -> void:
	for id in engines():
		var e := Powertrain.engine(id)
		var pk := Powertrain.peak_power(e)
		var hp := pk.x * 1000.0 / Powertrain.HP_TO_W
		var nm: PackedFloat32Array = e["nm"]
		var top := 0.0
		for v in nm:
			top = maxf(top, v)
		var gov_t := Powertrain.torque_at(e, float(e["max_rpm"]))
		check("engine %s: peak power = catalogue hp (±1 %%), peak torque = catalogue N·m, torque 0 past the governor" % id,
			absf(hp - float(e["hp"])) <= float(e["hp"]) * 0.01 and is_equal_approx(top, float(e["torque_nm"])) and Powertrain.torque_at(e, 2300.0) == 0.0,
			"%.1f hp at %.0f rpm (catalogue %d), %.0f N·m from %.0f to %.0f rpm, %.0f N·m at the %.0f rpm cut-off, engine braking %.1f + %.4f/rpm N·m" %
			[hp, pk.y, e["hp"], top, e["plateau"][0], e["plateau"][1], gov_t, e["max_rpm"], e["friction"], e["friction_per_rpm"]])
		info("engine %s (%s): rpm %s; N·m %s" % [id, e["name"], Array(e["rpm"]), Array(e["nm"])])
	for id in gearboxes():
		var g := Powertrain.gearbox(id)
		var it := TruckCatalog.get_item(id)
		check("gearbox %s: %d gears with the catalogue ratios, reverse %.1f, %s" % [id, (g["ratios"] as PackedFloat32Array).size(), g["reverse"], g["kind"]],
			(g["ratios"] as PackedFloat32Array).size() == (it.specs["ratios"] as Array).size() and float(g["reverse"]) > 0.0, "%s%s" % [Array(g["ratios"]), " (estimated)" if g["estimated"] else ""])
	# compatibility: refused before anything is changed
	var keep := truck.config.torque_nm.duplicate()
	var why := configure("eng_v8_770", "gb_12_direct")
	check("an engine stronger than the gearbox allows is refused, the truck keeps its engine",
		why == "engine_torque_exceeds_gearbox" and truck.config.torque_nm == keep, why)
	why = configure(STOCK_ENGINE, "gb_12_direct", "retarder")
	check("an extra retarder on the gearbox with a built-in one is refused", why == "retarder_already_built_in", why)


## The stand-alone driving scene's defaults are the stock engine and gearbox exactly.
func test_stock_default() -> void:
	var c := VehicleConfig.new()
	var e := Powertrain.engine(STOCK_ENGINE)
	var g := Powertrain.gearbox(STOCK_GEARBOX)
	check("VehicleConfig defaults = the stock L6 450 and 12-speed direct (curve, governor, ratios, reverse, retarder)",
		c.torque_rpm == e["rpm"] and c.torque_nm == e["nm"] and c.max_rpm == e["max_rpm"] and c.gear_ratios == g["ratios"]
		and c.reverse_ratio == g["reverse"] and c.engine_friction == e["friction"] and c.retarder_torque == 2500.0 and c.speed_limit_kmh == 120.0,
		"")


# ------------------------------------------------------------------ 2. engines

func test_engines_acceleration() -> void:
	var res := []
	for id in engines():
		configure(id, TEST_GEARBOX, "", false)
		var r: Dictionary = await accel_run([30.0, 60.0, 80.0, 100.0], 60.0)
		var times: Dictionary = r["times"]
		res.append([id, float(Powertrain.engine(id)["hp"]), times.get(60.0, INF), times.get(100.0, INF)])
		info("acceleration %s + %s: 0-30 %s, 0-60 %s, 0-80 %s, 0-100 %s, gears %s, max %.0f rpm" %
			[id, TEST_GEARBOX, _t(times, 30.0), _t(times, 60.0), _t(times, 80.0), _t(times, 100.0), r["gears"], r["max_rpm"]])
		check("engine %s: reaches 100 km/h, stays at or below its governor" % id,
			times.has(100.0) and r["max_rpm"] <= truck.config.max_rpm + 60.0, "0-100 %s, max %.0f rpm" % [_t(times, 100.0), r["max_rpm"]])
	# more power, quicker: 0-100 km/h falls as the power rises (engines of equal power within 3 %)
	res.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
	var ok := true
	var bad := ""
	for i in range(1, res.size()):
		if res[i][1] > res[i - 1][1] and res[i][3] > res[i - 1][3] * 1.0:
			ok = false
			bad += " %s (%.1f s) not quicker than %s (%.1f s);" % [res[i][0], res[i][3], res[i - 1][0], res[i - 1][3]]
		if res[i][1] == res[i - 1][1] and absf(res[i][3] - res[i - 1][3]) > res[i][3] * 0.03:
			ok = false
			bad += " %s and %s differ;" % [res[i][0], res[i - 1][0]]
	var weakest: Array = res[0]
	var strongest: Array = res[-1]
	check("every stronger engine accelerates quicker (same gearbox); the strongest clearly beats the weakest",
		ok and strongest[3] < weakest[3] * 0.8, "0-100: %s %.1f s … %s %.1f s%s" % [weakest[0], weakest[3], strongest[0], strongest[3], bad])


## Ability to keep speed under load: 7 % uphill, from 80 km/h, 40 s at full throttle.
func test_engines_hill() -> void:
	var th := atan(DriveTest.M_DOWN_GRADE)
	var out := []
	for id in ["eng_l6_420", "eng_l6_450", "eng_l6_580", "eng_v8_770"]:
		configure(id, TEST_GEARBOX, "", false)
		var z := 2900.0 # climb towards -z (up the 7 % strip)
		var xf := Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -th), Vector3(DriveTest.M_DOWN_X, dt._m_down_y(z), z))
		var v := await hold_run(xf, 80.0, 40.0)
		out.append([id, v])
		info("7 %% uphill, 40 s full throttle from 80 km/h, %s + %s: %.1f km/h (gear %d, %.0f rpm)" % [id, TEST_GEARBOX, v, truck.drivetrain.gear, truck.drivetrain.rpm])
	var ok := true
	for i in range(1, out.size()):
		ok = ok and out[i][1] > out[i - 1][1] + 1.0
	check("uphill 7 %: a stronger engine holds a higher speed", ok, "%s" % [out])


# ------------------------------------------------------------------ 3. gearboxes

func test_gearboxes() -> void:
	var accel := {}
	for id in gearboxes():
		configure(STOCK_ENGINE, id, "", false)
		var n := truck.drivetrain.gear_count()
		var r: Dictionary = await accel_run([30.0, 60.0, 80.0, 100.0], 70.0)
		var times: Dictionary = r["times"]
		var gears: Array = r["gears"]
		accel[id] = times.get(80.0, INF)
		var mono := true
		for i in range(1, gears.size()):
			mono = mono and gears[i] > gears[i - 1]
		info("gearbox %s (%d gears) + %s: 0-30 %s, 0-60 %s, 0-80 %s, 0-100 %s, gears %s, max %.0f rpm" %
			[id, n, STOCK_ENGINE, _t(times, 30.0), _t(times, 60.0), _t(times, 80.0), _t(times, 100.0), gears, r["max_rpm"]])
		check("gearbox %s: automatic upshifts in order through its own gears, below the governor, 80 km/h reached" % id,
			mono and gears.size() >= mini(n - 2, 6) and gears.max() <= n and r["max_rpm"] <= truck.config.max_rpm + 60.0 and times.has(80.0),
			"gears %s of %d, 0-80 %s" % [gears, n, _t(times, 80.0)])
		# the rpm follows this gearbox's ratio in every gear the engine went through
		var d := truck.drivetrain
		var w := truck.speed_kmh() / 3.6 / truck.config.wheel_radius
		var expect := w * d.total_ratio() / TruckDrivetrain.RPM_TO_RAD
		check("gearbox %s: engine speed = wheel speed × gear × axle ratio (clutch locked)" % id,
			d.clutch_locked and absf(d.rpm - expect) < 40.0, "gear %d, %.0f rpm, expected %.0f" % [d.gear, d.rpm, expect])
	var vals := accel.values()
	check("the gearboxes give different acceleration (0-80 km/h, same engine)",
		vals.max() - vals.min() > 1.0, "%s" % [accel])
	# torque converter: the automatic pulls away harder at the same engine speed
	configure(STOCK_ENGINE, "gb_6_auto")
	var d := truck.drivetrain
	var keep_rpm := d.rpm
	d.rpm = 1200.0
	var m0 := d.torque_converter_mult(0.0)
	var mh := d.torque_converter_mult(600.0)
	var m1 := d.torque_converter_mult(1200.0 * 0.9)
	configure(STOCK_ENGINE, STOCK_GEARBOX)
	var m2 := d.torque_converter_mult(0.0)
	d.rpm = keep_rpm
	check("6-speed automatic: torque converter ×1.9 at stall, less as the turbine speeds up, ×1 coupled; none on the other gearboxes",
		is_equal_approx(m0, 1.9) and mh < m0 and mh > 1.0 and is_equal_approx(m1, 1.0) and is_equal_approx(m2, 1.0),
		"stall ×%.2f, half ×%.2f, coupled ×%.2f, 12-speed ×%.2f" % [m0, mh, m1, m2])


# ------------------------------------------------------------------ 4. manual

func test_manual() -> void:
	for id in gearboxes():
		configure(STOCK_ENGINE, id, "", false)
		var n := truck.drivetrain.gear_count()
		dt._m_running(Transform3D(Basis(), Vector3(DriveTest.M_STRIP_X, 0.0, -950.0)), 40.0)
		var d := truck.drivetrain
		await dt._seconds(2.0)
		var g0 := d.gear
		truck.throttle_input = 0.3
		# + takes the automatic into manual: gear up, and it stays there
		var up_ok := d.shift_up()
		await dt._seconds(2.5)
		var g1 := d.gear
		var manual_now := d.manual
		var rpm1 := d.rpm
		await dt._seconds(3.0)
		var held := d.gear == g1 # no automatic change while manual
		var down_ok := d.shift_down(_wheel_omega())
		await dt._seconds(2.5)
		var g2 := d.gear
		var rpm2 := d.rpm
		truck.throttle_input = 0.0
		check("gearbox %s, manual: + and − change one gear, no automatic shift while manual, rpm follows" % id,
			up_ok and down_ok and manual_now and held and g1 == g0 + 1 and g2 == g1 - 1 and rpm2 > rpm1,
			"gear %d → %d → %d, %.0f → %.0f rpm" % [g0, g1, g2, rpm1, rpm2])
		# top gear: no + past it; an over-revving − is refused
		d.gear = n
		d.shifting = false
		var past := d.shift_up()
		dt._m_running(Transform3D(Basis(), Vector3(DriveTest.M_STRIP_X, 0.0, -950.0)), 100.0)
		await dt._seconds(1.0)
		d.manual = true
		while d.gear > 2 and absf(_wheel_omega() * d.ratio_for(d.gear - 1)) / TruckDrivetrain.RPM_TO_RAD <= truck.config.max_rpm * 1.02:
			d.gear -= 1
		var refused := not d.shift_down(_wheel_omega()) or d.gear <= 1
		check("gearbox %s, manual: no gear above the top one; a downshift that would over-rev is refused" % id,
			not past and refused, "in gear %d at %.0f km/h" % [d.gear, truck.speed_kmh()])
		d.manual = false


func _wheel_omega() -> float:
	var s := 0.0
	var k := 0
	for w in truck.wheels:
		if w.driven:
			s += w.omega
			k += 1
	return s / maxf(k, 1)


# ------------------------------------------------------------------ 5. reverse and neutral

func test_reverse_neutral() -> void:
	for id in gearboxes():
		configure(STOCK_ENGINE, id, "", false)
		dt.place(Vector3(DriveTest.M_STRIP_X, 0.0, 2000.0))
		var d := truck.drivetrain
		d.start_engine(true)
		truck.handbrake = false
		# neutral: full throttle moves nothing
		d.set_selector("N", 0.0)
		truck.throttle_input = 1.0
		await dt._seconds(3.0)
		var n_speed := truck.speed_kmh()
		var n_rpm := d.rpm
		truck.throttle_input = 0.0
		await dt._seconds(2.0)
		# reverse: moves backwards, held at the reverse limit
		d.set_selector("R", 0.0)
		await dt._seconds(1.0)
		truck.throttle_input = 1.0
		var vmin := 0.0
		for i in 12 * Engine.physics_ticks_per_second:
			await dt.get_tree().physics_frame
			vmin = minf(vmin, _forward_kmh())
		truck.throttle_input = 0.0
		check("gearbox %s: N with full throttle stays still (engine revs freely); R drives backwards, held at the reverse limit" % id,
			absf(n_speed) < 0.5 and n_rpm > 1500.0 and d.gear == -1 and vmin < -8.0 and vmin > -(truck.config.reverse_limit_kmh + 1.5),
			"N: %.1f km/h at %.0f rpm; R: %.1f km/h (ratio %.1f)" % [n_speed, n_rpm, vmin, truck.config.reverse_ratio])
		truck.brake_input = 1.0
		await dt._seconds(3.0)
		truck.brake_input = 0.0


func _forward_kmh() -> float:
	return truck.linear_velocity.dot(truck.global_transform.basis.z) * 3.6


# ------------------------------------------------------------------ 6. limiter

func test_limiter() -> void:
	var flat := Transform3D(Basis(), Vector3(DriveTest.M_STRIP_X, 0.0, -950.0))
	# default 120, configured 80, off: with the strongest engine and the 16-speed overdrive
	configure("eng_v8_770", TEST_GEARBOX, "", true, 120.0)
	var v120 := await hold_run(flat, 110.0, 25.0)
	configure("eng_v8_770", TEST_GEARBOX, "", true, 80.0)
	var v80 := await hold_run(flat, 70.0, 25.0)
	configure("eng_v8_770", TEST_GEARBOX, "", false, 80.0)
	var voff := await hold_run(flat, 110.0, 25.0)
	info("limiter (V8 770 + 16-speed, full throttle 25 s): 120 → %.1f km/h, 80 → %.1f km/h, off → %.1f km/h and climbing" % [v120, v80, voff])
	check("limiter on at 120 (default): the truck stays at 120", v120 > 115.0 and v120 <= 121.0, "%.1f km/h" % v120)
	check("limiter set to 80: the truck stays at 80", v80 > 76.0 and v80 <= 81.0, "%.1f km/h" % v80)
	check("limiter off: no 120 km/h cap (the strong engine passes 125 km/h)", voff > 125.0 and is_inf(truck.config.speed_limit_kmh), "%.1f km/h, limit %s" % [voff, truck.config.speed_limit_kmh])
	# manual: the limiter works the same in a gear held by the driver
	configure("eng_v8_770", TEST_GEARBOX, "", true, 80.0)
	dt._m_running(flat, 70.0)
	var d := truck.drivetrain
	await dt._seconds(1.0)
	d.manual = true
	truck.throttle_input = 1.0
	var vmax := 0.0
	for i in 25 * Engine.physics_ticks_per_second:
		await dt.get_tree().physics_frame
		vmax = maxf(vmax, truck.speed_kmh())
	truck.throttle_input = 0.0
	check("limiter at 80 also with the manual gearbox (gear held by the driver)", d.manual and vmax <= 81.0 and vmax > 76.0, "max %.1f km/h in gear %d" % [vmax, d.gear])
	d.manual = false
	# the stock truck: limiter 120 is the default of a new game
	var gs := GameState.new("user://powertest_unused.cfg")
	check("a new game starts with the limiter on at 120 km/h", gs.limiter_on and gs.limiter_kmh == 120.0, "")
	gs.free()


# ------------------------------------------------------------------ 7. engine braking and retarder

func test_engine_braking_retarder() -> void:
	var flat := Transform3D(Basis(), Vector3(DriveTest.M_STRIP_X, 0.0, -950.0))
	# engine braking: coast from 80 km/h for 10 s in D (no retarder) - a bigger engine drags more
	var lost := {}
	for id in ["eng_l6_420", "eng_v8_770"]:
		configure(id, "gb_16_overdrive", "", false)
		dt._m_running(flat, 80.0)
		await dt._seconds(1.0)
		var v0 := truck.speed_kmh()
		await dt._seconds(10.0)
		lost[id] = v0 - truck.speed_kmh()
	# N: rolling only
	configure(STOCK_ENGINE, "gb_16_overdrive", "", false)
	dt._m_running(flat, 80.0)
	await dt._seconds(1.0)
	truck.drivetrain.set_selector("N", truck.speed_kmh() / 3.6)
	await dt._seconds(1.0)
	var v0n := truck.speed_kmh()
	await dt._seconds(10.0)
	var lost_n := v0n - truck.speed_kmh()
	truck.drivetrain.set_selector("D", truck.speed_kmh() / 3.6)
	info("coasting 10 s from 80 km/h, flat: in gear L6 420 −%.1f km/h, V8 770 −%.1f km/h; in N −%.1f km/h" % [lost["eng_l6_420"], lost["eng_v8_770"], lost_n])
	check("engine braking: in gear the truck slows more than in N, the V8 brakes more than the small L6",
		lost["eng_l6_420"] > lost_n + 1.0 and lost["eng_v8_770"] > lost["eng_l6_420"] + 0.3,
		"L6 420 −%.1f, V8 770 −%.1f, N −%.1f km/h" % [lost["eng_l6_420"], lost["eng_v8_770"], lost_n])
	# retarder: 7 % downhill from 85 km/h, 40 s, pedals released
	var th := atan(DriveTest.M_DOWN_GRADE)
	var res := {}
	for combo: Array in [[STOCK_GEARBOX, ""], ["gb_12_overdrive", ""], ["gb_12_overdrive", "retarder"]]:
		configure(STOCK_ENGINE, combo[0], combo[1], false)
		var z := -900.0
		var xf := Transform3D(Basis(Vector3.RIGHT, th), Vector3(DriveTest.M_DOWN_X, dt._m_down_y(z), z))
		var v := await hold_run(xf, 85.0, 40.0, 0.0)
		res["%s%s" % [combo[0], " + retarder" if combo[1] != "" else ""]] = [v, truck.drivetrain.retarder, truck.config.retarder_torque]
	info("7 %% downhill 40 s, pedals released, from 85 km/h: %s" % [res])
	var with_b: Array = res["gb_12_direct"]
	var without: Array = res["gb_12_overdrive"]
	var bought: Array = res["gb_12_overdrive + retarder"]
	check("retarder: built into the 12-speed direct and the bought one hold about 90 km/h downhill; without one the truck runs faster",
		with_b[0] < 94.0 and bought[0] < 94.0 and without[0] > with_b[0] + 5.0 and without[2] == 0.0,
		"direct %.1f km/h, overdrive %.1f km/h, overdrive + retarder %.1f km/h" % [with_b[0], without[0], bought[0]])


# ------------------------------------------------------------------ 8. top speed vs calculation

## Calculated top speed on the flat: the highest speed where some gear (at or below the governor)
## gives a wheel force at least the air drag + rolling resistance (the truck's own formulas).
func theory_top(c: VehicleConfig) -> float:
	var e := {"rpm": c.torque_rpm, "nm": c.torque_nm}
	var best := 0.0
	var v := 1.0
	while v < 80.0:
		var resist := 0.5 * 1.2 * c.drag_area * v * v + c.rolling_resistance * c.mass * 9.81
		var ok := false
		for g in c.gear_ratios:
			var rpm := v / c.wheel_radius * g * c.final_drive / TruckDrivetrain.RPM_TO_RAD
			if rpm > c.max_rpm or rpm < c.idle_rpm:
				continue
			var f := Powertrain.torque_at(e, rpm) * g * c.final_drive * c.driveline_efficiency / c.wheel_radius
			if f >= resist:
				ok = true
		if ok:
			best = v
		v += 0.05
	return best * 3.6


func test_top_speed_vs_theory() -> void:
	var flat := Transform3D(Basis(), Vector3(DriveTest.M_STRIP_X, 0.0, -950.0))
	for combo: Array in [[STOCK_ENGINE, STOCK_GEARBOX], ["eng_l6_420", "gb_6_auto"], ["eng_l6_580", "gb_12_direct"], ["eng_v8_770", TEST_GEARBOX], ["eng_v8_625", "gb_12_overdrive"]]:
		configure(combo[0], combo[1], "", false)
		var vt := theory_top(truck.config)
		dt._m_running(flat, vt - 12.0)
		truck.throttle_input = 1.0
		var vmax := 0.0
		var t := 0.0
		var last := -1.0
		while t < 150.0 and truck.global_position.z < 8800.0:
			await dt._seconds(5.0)
			t += 5.0
			var v := truck.speed_kmh()
			vmax = maxf(vmax, v)
			if last >= 0.0 and absf(v - last) < 0.1 and t > 30.0:
				break
			last = v
		truck.throttle_input = 0.0
		info("top speed, limiter off, %s + %s: %.1f km/h measured, %.1f km/h calculated (gear %d, %.0f rpm)" % [combo[0], combo[1], vmax, vt, truck.drivetrain.gear, truck.drivetrain.rpm])
		check("top speed %s + %s within 3 %% of the calculation (limiter off, no other cap)" % [combo[0], combo[1]],
			absf(vmax - vt) <= vt * 0.03, "%.1f / %.1f km/h" % [vmax, vt])
		if combo[1] == STOCK_GEARBOX and combo[0] == STOCK_ENGINE:
			check("stock truck: at most 144 km/h with the limiter off (the governor in 12th)", vmax <= 144.5, "%.1f km/h" % vmax)


# ------------------------------------------------------------------ 9. the limiter's menu page

## The pause menu page (LimiterMenu) with a GameState on a test file: ON / OFF / −5 / +5 change
## the truck at once and are saved. `shots`: folder for pictures of the page ("" = none).
func test_limiter_menu(shots: String) -> void:
	var path := "user://powertest_menu/savegame.cfg"
	_remove_dir("user://powertest_menu")
	var gs := GameState.new(path)
	dt.main.add_child(gs)
	gs.start()
	gs.attach_truck(truck)
	var menu: UiMenu = dt.main.get("menu")
	dt.main.call("set_paused", true)
	# wired as the world wires it (WorldDrive._on_menu): the menu's choices go to LimiterMenu
	var hook := func(item: String) -> void: LimiterMenu.handle(item, menu, gs)
	menu.chosen.connect(hook)
	menu.chosen.emit(LimiterMenu.ITEM)
	await dt.get_tree().process_frame
	check("limiter page: opens with ON lit, its 5 buttons and the limit shown",
		menu.visible and menu.item_button("lim_on").lit and not menu.item_button("lim_off").lit and menu.item_button("lim_down") != null
		and menu.item_button("lim_up") != null and menu.item_button("back") != null and "120" in LimiterMenu.body(gs), LimiterMenu.body(gs))
	await _shot(shots, "limitador_120")
	var w0 := gs.save.writes
	for i in 4:
		menu.chosen.emit("lim_down")
	check("limiter page: 4 × −5 → 100 km/h in the truck, saved each time", gs.limiter_kmh == 100.0 and truck.config.speed_limit_kmh == 100.0 and gs.save.writes == w0 + 4,
		"%s, %d saves" % [LimiterMenu.body(gs), gs.save.writes - w0])
	menu.chosen.emit("lim_off")
	await dt.get_tree().process_frame
	check("limiter page: OFF → no limit in the truck, OFF lit", is_inf(truck.config.speed_limit_kmh) and menu.item_button("lim_off").lit and not gs.limiter_on, LimiterMenu.body(gs))
	await _shot(shots, "limitador_apagado")
	menu.chosen.emit("lim_up") # +5 turns it on again from the kept value
	check("limiter page: +5 while off → on at 105", gs.limiter_on and truck.config.speed_limit_kmh == 105.0, LimiterMenu.body(gs))
	for i in 30:
		menu.chosen.emit("lim_up")
	check("limiter page: never above 180", gs.limiter_kmh == 180.0)
	menu.chosen.emit("lim_on")
	menu.chosen.disconnect(hook)
	gs.set_limiter(true, 120.0)
	menu.hide()
	dt.main.call("set_paused", false)
	dt.main.remove_child(gs)
	gs.free()
	_remove_dir("user://powertest_menu")
	Powertrain.set_limiter(truck.config, true, 120.0)


func _shot(dir: String, name: String) -> void:
	if dir == "":
		return
	await RenderingServer.frame_post_draw
	var img := dt.get_viewport().get_texture().get_image()
	if img != null:
		DirAccess.make_dir_recursive_absolute(dir)
		img.save_jpg(dir.path_join(name + ".jpg"), 0.88)
		info("picture " + dir.path_join(name + ".jpg"))


func _remove_dir(d: String) -> void:
	var abs := ProjectSettings.globalize_path(d)
	if DirAccess.dir_exists_absolute(abs):
		for f in DirAccess.get_files_at(abs):
			DirAccess.remove_absolute(abs.path_join(f))
		DirAccess.remove_absolute(abs)
