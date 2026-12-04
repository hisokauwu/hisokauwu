## World checks and screenshots.
##   --worldtest            headless checks; prints "WORLDTEST: OK|FAIL <check> [detail]" and PASS/FAIL
##   --worldshots=<dir>     (needs a display) screenshots from the driving camera + render statistics
class_name WorldTest
extends Node

var wd: WorldDrive
var main: Node3D
var truck: TruckVehicle
var fails := 0
var checks := 0


func run(p: WorldDrive) -> void:
	wd = p
	main = wd.driving
	truck = main.get("truck")
	main.input.set_physics_process(false) # the test drives the truck's inputs directly
	await _ticks(2)
	print("WORLDTEST: info build ms %.0f, steps %s" % [wd.build_ms, wd.region.step_ms])
	print("WORLDTEST: info roads ", wd.region.road_builder.stats, " veg ", wd.region.vegetation.stats, " struct ", wd.region.structures.stats)
	for r in wd.region.roads:
		var br := RoadBuilder.bridge_ranges(r)
		var parts := PackedStringArray()
		for b in br:
			parts.append("%.0f-%.0f" % [r.row_s[b.x], r.row_s[b.y]])
		var hmin := INF
		var hmax := -INF
		for i in r.rows():
			hmin = minf(hmin, r.row_pos[i].y)
			hmax = maxf(hmax, r.row_pos[i].y)
		print("WORLDTEST: info road %s %.0f m, height %.1f..%.1f m, bridges [%s]" % [r.id, r.length, hmin, hmax, ", ".join(parts)])
	var shots := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--worldshots="):
			shots = a.substr(13)
	if shots != "":
		await take_shots(shots)
	else:
		await checks_all()
	print("WORLDTEST: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	main.sound._exit_tree()
	OS.delay_msec(200)
	get_tree().quit(0 if fails == 0 else 1)


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _seconds(s: float) -> void:
	await _ticks(int(ceil(s * Engine.physics_ticks_per_second)))


func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		fails += 1
	print("WORLDTEST: %s %s  [%s]" % ["OK  " if ok else "FAIL", label, detail])


func checks_all() -> void:
	pass


# ------------------------------------------------------------------ screenshots

func place(xf: Transform3D) -> void:
	truck.place(xf)
	truck.handbrake = true
	truck.drivetrain.set_selector("N", 0.0)
	main.camera.reset_physics_interpolation()


func shot(dir: String, file: String) -> void:
	main.controls.visible = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_jpg(dir.path_join(file), 0.88)
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var objs := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	print("WORLDTEST: shot %s  draws %d  objects %d  primitives %d" % [file, draws, objs, prims])


func take_shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var r := wd.region
	var hw := r.road("highway")
	var sec := r.road("secondary")
	var lw := hw.profile.lane_width * 0.5
	var spots := [
		["w01_spawn_rest_area.jpg", wd.region.spawn_xf],
		["w02_junction1.jpg", sec.frame_at(60.0, -1.6, -1)],
		["w03_highway_east.jpg", hw.frame_at(r.def.get("s_j1") + 400.0, lw)],
		["w04_hamlet.jpg", sec.frame_at(r.def.get("hamlet_s") - 150.0, 1.6)],
	]
	var br := RoadBuilder.bridge_ranges(hw)
	for k in br.size():
		spots.append(["w05_bridge_%d.jpg" % k, hw.frame_at(hw.row_s[br[k].x] - 60.0, lw)])
	var top_i := 0
	for i in hw.rows():
		if hw.row_pos[i].y > hw.row_pos[top_i].y:
			top_i = i
	spots.append(["w06_climb.jpg", hw.frame_at(hw.row_s[top_i] - 500.0, lw)])
	spots.append(["w07_pass.jpg", hw.frame_at(hw.row_s[top_i] + 20.0, lw)])
	spots.append(["w08_descent.jpg", hw.frame_at(hw.row_s[top_i] + 300.0, lw)])
	spots.append(["w09_junction2.jpg", hw.frame_at(r.def.get("s_j2") - 150.0, lw)])
	for sp in spots:
		var xf: Transform3D = sp[1]
		place(Transform3D(xf.basis, xf.origin + Vector3(0, 0.05, 0)))
		await _seconds(2.5)
		await shot(dir, sp[0])
	# night at the rest area
	wd.tod.hour = 21.5
	wd.tod.apply()
	place(wd.region.spawn_xf)
	await _seconds(2.0)
	await shot(dir, "w10_night_rest_area.jpg")
	wd.tod.hour = 18.2
	wd.tod.apply()
	place(hw.frame_at(r.def.get("s_j1") + 400.0, lw))
	await _seconds(2.0)
	await shot(dir, "w11_sunset.jpg")
	wd.tod.hour = 10.0
	wd.tod.apply()
	# overview from above
	var cam := Camera3D.new()
	cam.far = 9000.0
	main.add_child(cam)
	cam.global_transform = Transform3D(Basis(), Vector3(0, 2600, 2600)).looking_at(Vector3(0, 0, -200), Vector3.UP)
	cam.current = true
	await _ticks(10)
	await shot(dir, "w12_overview.jpg")
	cam.queue_free()
	main.camera.current = true
