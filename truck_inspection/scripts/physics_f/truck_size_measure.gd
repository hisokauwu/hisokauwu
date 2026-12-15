## (Phase F correction round) Measures the truck as it is in the game: the fitted model's size,
## the physical dimensions (wheels, axles), the collision boxes, and how much of the screen the
## truck fills in the exterior (chase) view. Changes nothing; prints SIZE: lines.
## Run: godot --headless --path truck_inspection --fixed-fps 60 res://scenes/world_drive.tscn -- --sizemeasure
class_name TruckSizeMeasure
extends SwissWorldTest


func run(p: WorldDrive) -> void:
	wd = p
	md = p
	reg = md.mregion
	sdef = reg.sdef
	main = wd.driving
	truck = main.get("truck")
	main.input.set_physics_process(false)
	await _ticks(2)
	var cfg := truck.config
	var visual: Node3D = truck.get_node("Visual")
	# the model's box in the truck's own frame (x = left, y = up, z = forward)
	var inv := truck.global_transform.affine_inverse()
	var box := AABB()
	var first := true
	for mi in _meshes(visual):
		var a: AABB = inv * mi.global_transform * mi.get_aabb()
		box = a if first else box.merge(a)
		first = false
	var model_scale: float = truck.model.scale if truck.model else -1.0
	print("SIZE: model scale %.4f (model units -> metres; fitted so the model's front tyre radius = wheel_radius %.3f m)" % [
		model_scale, cfg.wheel_radius])
	# the widest and the lowest parts (mirrors, shadow planes ...)
	var parts := {}
	for mi in _meshes(visual):
		var a: AABB = inv * mi.global_transform * mi.get_aabb()
		parts[mi.name] = a
	var names := parts.keys()
	names.sort_custom(func(x, y): return parts[x].size.x > parts[y].size.x)
	for i in mini(6, names.size()):
		var a: AABB = parts[names[i]]
		print("SIZE: widest part %s: %.2f x %.2f x %.2f m (y %.2f..%.2f)" % [names[i], a.size.x, a.size.y, a.size.z, a.position.y, a.end.y])
	names.sort_custom(func(x, y): return parts[x].position.y < parts[y].position.y)
	for i in mini(3, names.size()):
		var a: AABB = parts[names[i]]
		print("SIZE: lowest part %s: y %.2f..%.2f" % [names[i], a.position.y, a.end.y])
	print("SIZE: model box: length %.2f m (z %.2f .. %.2f), width %.2f m, height %.2f m (y %.2f .. %.2f)" % [
		box.size.z, box.position.z, box.end.z, box.size.x, box.size.y, box.position.y, box.end.y])
	print("SIZE: physics: wheel radius %.3f m, wheelbase %.3f m, front track %.3f m, rear track %.3f m, front axle z %.2f m, centre of mass %s, mass %.0f kg" % [
		cfg.wheel_radius, cfg.wheelbase, cfg.front_track, cfg.rear_track, cfg.front_axle_z, cfg.center_of_mass, cfg.mass])
	for c in truck.get_children():
		if c is CollisionShape3D and c.shape is BoxShape3D:
			var b: BoxShape3D = c.shape
			print("SIZE: collision %s: box %.2f x %.2f x %.2f m at %s" % [c.name, b.size.x, b.size.y, b.size.z, c.position])
	# the chase view on a straight piece of road
	var cam: DrivingCamera = main.get("camera")
	cam.set_mode(DrivingCamera.Mode.CHASE)
	var rd: RoadPath = null
	for r in reg.roads:
		if not r.closed and r.length > 800.0 and r.profile.name == "highway":
			rd = r
			break
	var xf := rd.frame_at(400.0, rd.profile.drive_lane(1), 1)
	reg.stream_now(xf.origin)
	place_running(Transform3D(xf.basis, xf.origin + Vector3(0, 0.3, 0)), 0.0)
	truck.handbrake = true
	for i in 180:
		await get_tree().physics_frame
	var vp := cam.get_viewport().get_visible_rect().size
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for mi in _meshes(visual):
		var a: AABB = mi.get_aabb()
		for k in 8:
			var sp := cam.unproject_position(mi.global_transform * a.get_endpoint(k))
			lo = lo.min(sp)
			hi = hi.max(sp)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sizeshot="):
			await RenderingServer.frame_post_draw
			var img := cam.get_viewport().get_texture().get_image()
			if img:
				img.save_png(a.trim_prefix("--sizeshot="))
	var fw := (hi.x - lo.x) / vp.x
	var fh := (hi.y - lo.y) / vp.y
	var dist := cam.global_position.distance_to(truck.global_position)
	print("SIZE: camera: chase distance %.1f m, chase height %.1f m, fov %.0f° (vertical), %.1f m from the truck origin; viewport %dx%d" % [
		cam.chase_distance, cam.chase_height, cam.fov, dist, vp.x, vp.y])
	# a 20:9 phone in landscape keeps the same vertical view (aspect expand) and sees more at the
	# sides, so the truck's share of the width is 16/9 ÷ 20/9 = 0.8 of the 16:9 share
	print("SIZE: on screen (chase view, standing): %.0f %% of the height, %.0f %% of the width at 16:9 (about %.0f %% on a 20:9 phone); box y %.0f..%.0f px" % [
		fh * 100.0, fw * 100.0, fw * 80.0, lo.y, hi.y])
	print("SIZE: SUMMARY %s" % JSON.stringify({"len": box.size.z, "wid": box.size.x, "hgt": box.size.y,
		"screen_h": fh, "screen_w": fw, "model_scale": model_scale, "chase_distance": cam.chase_distance, "fov": cam.fov}))
	md.streaming = false
	reg.finish_tasks()
	main.sound._exit_tree()
	OS.delay_msec(200)
	get_tree().quit(0)


func _meshes(n: Node) -> Array:
	var out := []
	for c in n.get_children():
		if c is MeshInstance3D and c.visible:
			out.append(c)
		out.append_array(_meshes(c))
	return out
