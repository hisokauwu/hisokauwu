## (Phase F correction round) Night pictures and measures: low and high beam, in the exterior
## (chase) and cabin views, on a straight highway at 23:00 in clear weather. For each picture it
## measures the brightness of the road ahead (lane centre and centre line, at 10..160 m), the
## average brightness of the frame and the share of burnt-out (almost white) pixels.
## --nightlegacy shows the night as it was before the correction round (ambient, moon, the old
## headlights, no glow on the markings, no cabin light) for the before/after comparison.
## Run (needs a display): xvfb-run -a godot --path truck_inspection --rendering-method mobile
##   --resolution 1280x720 res://scenes/world_drive.tscn -- --nightshots=<dir> [--nightlegacy]
class_name NightShots
extends SwissWorldTest

const DISTS := [10.0, 20.0, 30.0, 50.0, 80.0, 120.0, 160.0]
var dir := ""
var legacy := false
var round1 := false ## --nightround1: the night of the first correction round (before of the second)


func run(p: WorldDrive) -> void:
	wd = p
	md = p
	reg = md.mregion
	sdef = reg.sdef
	main = wd.driving
	truck = main.get("truck")
	main.input.set_physics_process(false)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--nightshots="):
			dir = a.trim_prefix("--nightshots=")
	legacy = "--nightlegacy" in OS.get_cmdline_user_args()
	round1 = "--nightround1" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(dir)
	await _ticks(2)
	# the straightest 200 m of highway
	var best_rd: RoadPath = null
	var best_s := 0.0
	var best_turn := INF
	for rd in reg.roads:
		if rd.closed or rd.profile.name != "highway" or rd.length < 800.0:
			continue
		var s := 300.0
		while s < rd.length - 400.0:
			var turn := 0.0
			var prev := rd.frame_at(s).basis.z
			for k in range(1, 11):
				var f := rd.frame_at(s + k * 20.0).basis.z
				turn += prev.angle_to(f)
				prev = f
			if turn < best_turn:
				best_turn = turn
				best_rd = rd
				best_s = s
			s += 100.0
	var rd := best_rd
	var lat := rd.profile.drive_lane(1)
	print("NIGHT: road %s at %.0f m, turning %.1f° over the next 200 m%s" % [rd.id, best_s, rad_to_deg(best_turn), " (legacy night)" if legacy else ""])
	var tod: TimeOfDay = wd.get("tod")
	TimeOfDay.legacy_night = legacy
	TimeOfDay.night_round1 = round1
	tod.speed_index = 2 # paused
	tod.hour = 23.0
	tod.apply()
	var lights = main.get("lights")
	lights.set_headlights(true)
	var beams: HeadlightBeams = wd.get("beams")
	if legacy:
		beams.set_process(false)
		beams.cabin_light.visible = false
		for m: ShaderMaterial in beams.road_materials.values():
			m.set_shader_parameter("retro", 0.0)
		wd.call("_brighter_headlights")
		for s: SpotLight3D in lights.spots:
			s.basis = Basis.looking_at(Vector3(0.0, -0.06, 1.0))
	var xf := rd.frame_at(best_s, lat, 1)
	reg.stream_now(xf.origin)
	place_running(Transform3D(xf.basis, xf.origin + Vector3(0, 0.3, 0)), 0.0)
	truck.handbrake = true
	for i in 240:
		await get_tree().process_frame
	var cam: DrivingCamera = main.get("camera")
	var summary := {}
	for beam in (["low"] if legacy else ["low", "high"]):
		if not legacy:
			beams.set_high(beam == "high")
		for i in 60:
			await get_tree().process_frame
		for view in ["chase", "cabin"]:
			cam.set_mode(DrivingCamera.Mode.CHASE if view == "chase" else DrivingCamera.Mode.CABIN)
			for i in 40:
				await get_tree().process_frame
			var img := get_viewport().get_texture().get_image()
			var tag := "%s_%s_%s" % ["before" if legacy else ("round1" if round1 else "after"), beam, view]
			img.save_png(dir.path_join(tag + ".png"))
			var m := _measure(img, cam, rd, best_s, lat)
			summary[tag] = m
			print("NIGHT: %s: frame mean %.3f, burnt-out pixels %.2f %%; lane centre %s; centre line %s" % [
				tag, m["mean"], m["white"] * 100.0, _fmt(m["lane"]), _fmt(m["line"])])
			print("NIGHT: %s: surroundings: verge / grass near (8-25 m to the side, 20-60 m ahead) %.3f, land far (40-90 m to the side, 100-300 m ahead) %.3f, upper band (mountains and sky) %.3f, truck body %s" % [
				tag, m["verge"], m["far"], m["upper"], "-" if m["truck"] < 0.0 else "%.3f" % m["truck"]])
	print("NIGHT: SUMMARY %s" % JSON.stringify(summary))
	TimeOfDay.legacy_night = false
	md.streaming = false
	reg.finish_tasks()
	main.sound._exit_tree()
	OS.delay_msec(200)
	get_tree().quit(0)


func _fmt(a: Array) -> String:
	var parts := PackedStringArray()
	for k in DISTS.size():
		parts.append("%dm %s" % [DISTS[k], "-" if a[k] < 0.0 else "%.3f" % a[k]])
	return ", ".join(parts)


## Luminance (Rec. 709, of the sRGB picture values) of a 5x5 patch at each distance ahead.
func _measure(img: Image, cam: Camera3D, rd: RoadPath, s0: float, lat: float) -> Dictionary:
	var w := img.get_width()
	var h := img.get_height()
	var total := 0.0
	var white := 0
	var n := 0
	for y in range(0, h, 4):
		for x in range(0, w, 4):
			var c := img.get_pixel(x, y)
			var l := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			total += l
			if l > 0.97:
				white += 1
			n += 1
	var lane := []
	var line := []
	# the truck's origin is about 1 m behind the cab front; distances from there
	for d: float in DISTS:
		lane.append(_patch(img, cam, rd.frame_at(s0 + d, lat, 1).origin + Vector3.UP * 0.02))
		line.append(_patch(img, cam, rd.frame_at(s0 + d, 0.0, 1).origin + Vector3.UP * 0.02))
	# the surroundings: ground points beside the road (a ray down onto the terrain / plants)
	var space := truck.get_world_3d().direct_space_state
	var verge := []
	var far := []
	for side in [-1.0, 1.0]:
		for d in [20.0, 40.0, 60.0]:
			for off in [8.0, 15.0, 25.0]:
				verge.append(_ground_patch(img, cam, space, rd, s0 + d, side * (rd.profile.paved_half_width() + off)))
		for d in [100.0, 200.0, 300.0]:
			for off in [40.0, 60.0, 90.0]:
				far.append(_ground_patch(img, cam, space, rd, s0 + d, side * (rd.profile.paved_half_width() + off)))
	# upper band: between the HUD's top buttons and the horizon, left of the minimap
	var up := 0.0
	var un := 0
	for y in range(int(h * 0.12), int(h * 0.3), 3):
		for x in range(int(w * 0.25), int(w * 0.62), 3):
			var c := img.get_pixel(x, y)
			up += c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			un += 1
	# the truck body (exterior view only): the cab's side/back panel
	var tp := -1.0
	if (cam as DrivingCamera).mode == DrivingCamera.Mode.CHASE:
		tp = _patch(img, cam, truck.global_transform * Vector3(0.0, 2.6, 0.2))
	return {"mean": total / n, "white": float(white) / n, "lane": lane, "line": line,
		"verge": _avg(verge), "far": _avg(far), "upper": up / maxf(un, 1), "truck": tp}


func _avg(a: Array) -> float:
	var t := 0.0
	var n := 0
	for x: float in a:
		if x >= 0.0:
			t += x
			n += 1
	return t / n if n > 0 else -1.0


func _ground_patch(img: Image, cam: Camera3D, space: PhysicsDirectSpaceState3D, rd: RoadPath, s: float, lat: float) -> float:
	var p := rd.frame_at(s, lat, 1).origin
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 300.0, p + Vector3.DOWN * 300.0)
	var hit := space.intersect_ray(q)
	if hit:
		p = hit["position"]
	return _patch(img, cam, p + Vector3.UP * 0.3)


func _patch(img: Image, cam: Camera3D, p: Vector3) -> float:
	if cam.is_position_behind(p):
		return -1.0
	var sp := cam.unproject_position(p)
	var vp := cam.get_viewport().get_visible_rect().size
	var sx := sp.x * img.get_width() / vp.x
	var sy := sp.y * img.get_height() / vp.y
	if sx < 3 or sy < 3 or sx > img.get_width() - 4 or sy > img.get_height() - 4:
		return -1.0
	var t := 0.0
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var c := img.get_pixel(int(sx) + dx, int(sy) + dy)
			t += c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
	return t / 25.0
