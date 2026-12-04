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
