## Scripted physics checks for the driving scene. Prints "DRIVETEST: OK|FAIL <check> [detail]"
## lines and a final PASS/FAIL, then quits with exit code 0 (pass) or 1 (fail).
class_name DriveTest
extends Node

var main: Node3D
var truck: TruckVehicle
var fails := 0
var checks := 0


func run(p_main: Node3D) -> void:
	main = p_main
	truck = main.truck
	await _ticks(2)
	await test_settle_flat()
	await test_drop()
	await test_coast_straight()
	await test_steer_standstill()
	await test_turn_radius()
	await test_lane_change()
	await test_bumps()
	print("DRIVETEST: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	get_tree().quit(0 if fails == 0 else 1)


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
	check("steering wheel turns with the road wheels (18:1)", sw != null and absf(wrapf(sw_angle - expect, -180.0, 180.0)) < 1.0,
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
