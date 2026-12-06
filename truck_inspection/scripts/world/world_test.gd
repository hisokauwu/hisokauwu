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
		print("WORLDTEST: info road %s %.0f m, height %.1f..%.1f m, bridges [%s], %s" % [r.id, r.length, hmin, hmax, ", ".join(parts), _max_grade_text(r)])
	var shots := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--worldshots="):
			shots = a.substr(13)
	if shots != "":
		await take_shots(shots)
	elif "--rollovertest" in OS.get_cmdline_user_args():
		await test_rollovers()
	elif _only() != "":
		# development: --wtonly=test_surface_sweep,test_curves runs just those checks
		for m in _only().split(","):
			await call(m)
	else:
		await checks_all()
	print("WORLDTEST: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	main.sound._exit_tree()
	OS.delay_msec(200)
	get_tree().quit(0 if fails == 0 else 1)


func _only() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wtonly="):
			return a.substr(9)
	return ""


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
	test_natural_cache()
	test_network()
	await test_spawn_settles()
	await test_surface_sweep()
	await test_lanes_clear()
	await test_tunnel_portals()
	test_vegetation_clear_of_roads()
	test_terrain_matches_collision()
	test_road_edges_continuous()
	await test_road_edge_transitions()
	await test_wheel_dust()
	await test_drops()
	await test_uphill_start(wd.region.road("highway"))
	await test_uphill_start(_steepest_secondary())
	await test_downhill_braking()
	await test_curves()
	test_road_classes()
	await test_median_barrier()
	await test_highway_lanes()
	await test_route_drive()
	await test_minimap()
	await test_route_progress()
	test_minimap_edge()
	await test_full_map()
	await test_rollovers()


# ------------------------------------------------------------------ minimap

func test_minimap() -> void:
	var mm := wd.minimap
	var c: DrivingControls = main.controls
	# placement on common phone / tablet shapes, including the Infinix GT30 Pro (2436×1080)
	var shapes := [Vector2(1280, 720), Vector2(1600, 720), Vector2(2436, 1080), Vector2(1920, 1080), Vector2(2400, 1080), Vector2(1024, 768), Vector2(1280, 800)]
	var bad := []
	var hud_w := mm.hud.info.size.x + mm.hud.speed_btn.size.x + 6.0
	for vp: Vector2 in shapes:
		var rects: Array[Rect2] = []
		for id in c.element_ids():
			if (c.elements[id] as Control).visible:
				rects.append(c.layout.rect_for(id, vp))
		rects.append(Rect2(vp.x * 0.5 - hud_w * 0.5, 4.0, hud_w, 30.0))
		var r := WorldMinimap.place(vp, rects)
		var inside := Rect2(Vector2.ZERO, vp).encloses(r)
		var hit := ""
		for b in rects:
			if r.intersects(b):
				hit = str(b)
		var want := roundf(WorldMinimap.BASE_SIZE * UiLayout.unit(vp))
		if not inside or hit != "" or absf(r.size.x - want) > 0.5 or r.position.y > vp.y * 0.2:
			bad.append("%s: %s inside %s overlaps %s" % [vp, r, inside, hit])
	check("minimap: top right, full size, clear of every control and the clock on 7 screen shapes", bad.is_empty(),
		", ".join(bad) if not bad.is_empty() else "e.g. 1280×720 → %s" % mm.get_global_rect())
	# the live minimap on this screen
	var vp_rect := mm.get_viewport_rect()
	var g := mm.get_global_rect()
	var hits := []
	for b in mm.blocked_rects():
		if g.intersects(b):
			hits.append(str(b))
	check("minimap: on screen, %.0f px, overlaps nothing" % g.size.x, vp_rect.encloses(g) and hits.is_empty() and mm.visible,
		"rect %s, overlaps %s" % [g, hits])
	# position and heading follow the truck (heading-up and north-up), route starts at the truck
	var keep := [mm.zoom, mm.heading_up]
	var worst_px := 0.0
	var worst_deg := 0.0
	var worst_route := 0.0
	var worst_txt := ""
	var r := wd.region
	var cases := []
	for rid: String in ["highway", "central", "mirador", "rotonda", "industrial"]:
		var rd := r.road(rid)
		for f: float in [0.15, 0.6]:
			for dir: int in [1, -1]:
				if rid == "rotonda" and dir < 0:
					continue
				cases.append([rd, rd.length * f, dir])
	for cs: Array in cases:
		var rd: RoadPath = cs[0]
		var lw: float = rd.profile.drive_lane(cs[2])
		place(rd.frame_at(cs[1], lw, cs[2]))
		await _ticks(10)
		for hu: bool in [true, false]:
			mm.heading_up = hu
			mm.update_now()
			var p := truck.global_position
			var px := mm.world_to_local(Vector2(p.x, p.z)).distance_to(mm.size * 0.5)
			var up := mm.truck_forward().rotated(mm.map_rotation)
			var deg := rad_to_deg(absf(up.angle_to(Vector2(0, -1)))) if hu else rad_to_deg(absf(mm.map_rotation))
			if px > worst_px:
				worst_px = px
				worst_txt = "%s s %.0f" % [rd.id, cs[1]]
			worst_deg = maxf(worst_deg, deg)
		mm.update_route()
		var pts: PackedVector2Array = mm.route.get("points", PackedVector2Array())
		var d0 := INF if pts.is_empty() else pts[0].distance_to(mm.centre_world)
		var d1 := INF if pts.is_empty() else pts[pts.size() - 1].distance_to(mm.destination_point())
		worst_route = maxf(worst_route, maxf(d0, d1))
	mm.zoom = keep[0]
	mm.heading_up = keep[1]
	mm.update_now()
	check("minimap: truck at the centre (< 0.5 px), heading up (< 1°) / north up, %d places both ways" % cases.size(),
		worst_px < 0.5 and worst_deg < 1.0, "worst %.2f px (%s), %.2f°" % [worst_px, worst_txt, worst_deg])
	check("minimap: red route from the truck to the destination from every test place", worst_route < 12.0,
		"worst gap %.1f m (start or end)" % worst_route)
	# every destination can be reached from the truck stop; the route's length is sensible
	place(r.spawn_xf)
	await _ticks(10)
	var lens := []
	var ok := true
	var keep_d := mm.dest_index
	for k in mm.destinations.size():
		mm.dest_index = k
		mm.update_route()
		var straight := mm.centre_world.distance_to(mm.destination_point())
		var l: float = mm.route.get("length", 0.0)
		ok = ok and bool(mm.route.get("ok", false)) and l >= straight - 150.0 and l < straight * 6.0 + 1500.0
		lens.append("%s %.1f km" % [mm.destination()["name"], l / 1000.0])
	mm.dest_index = keep_d
	mm.update_route()
	check("minimap: a route to every destination (%d)" % mm.destinations.size(), ok and not mm.destinations.is_empty(), ", ".join(lens))
	# the remaining distance shrinks as the truck drives along the route (to the destination
	# farthest from the start: earlier tests may have left a nearby one selected)
	place(r.spawn_xf)
	await _ticks(5)
	var far_k := 0
	var far_d := -1.0
	for k in mm.destinations.size():
		mm.dest_index = k
		var dd := Vector2(r.spawn_xf.origin.x, r.spawn_xf.origin.z).distance_to(mm.destination_point())
		if dd > far_d:
			far_d = dd
			far_k = k
	mm.dest_index = far_k
	mm.update_route()
	var before := mm.remaining_m
	var pts2: PackedVector2Array = mm.route.get("points", PackedVector2Array())
	var mid := pts2[mini(pts2.size() - 1, pts2.size() / 3)] if not pts2.is_empty() else Vector2.ZERO
	var here: Array = mm.planner.locate(Vector3(mid.x, truck.global_position.y, mid.y))
	var rd2: RoadPath = here[0]
	var fr := rd2.frame_at(here[1])
	truck.place(Transform3D(truck.global_transform.basis, fr.origin + Vector3(0, 0.05, 0)))
	await _ticks(5)
	mm.update_now()
	check("minimap: distance to go follows the truck", mm.remaining_m < before - 100.0,
		"%.2f km → %.2f km" % [before / 1000.0, mm.remaining_m / 1000.0])
	place(r.spawn_xf)
	await _ticks(5)


# ------------------------------------------------------------------ road edges

## Cross-sections of every road with the wheels' own rays (layer 1): from the paved edge over the
## verge onto the terrain. Returns per-section [road id, s, side, max upward step over 0.1 m, lat of it].
func edge_profiles(stride := 10) -> Array:
	var space := main.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = 1
	var out := []
	for rd in wd.region.roads:
		var p := rd.profile
		var w := p.paved_half_width()
		# rows within 12 m of a bridge or tunnel: abutments and portals, no verge to drive onto
		var near := PackedByteArray()
		near.resize(rd.rows())
		for k in rd.rows():
			# 12 m around bridges (abutments); 60 m around tunnels (the portal cuttings' rock faces)
			var reach := 30 if rd.row_flags[k] & RoadPath.TUNNEL else 6
			if rd.row_flags[k] & (RoadPath.BRIDGE | RoadPath.TUNNEL):
				for m in range(maxi(k - reach, 0), mini(k + reach + 1, rd.rows())):
					near[m] = 1
		# a branch's first / last 12 m at a junction: its cross-sections run along the other road
		var j0 := 0
		var j1 := rd.rows()
		for jn in wd.region.junctions:
			if jn["branch"] == rd:
				if jn["at_start"]:
					j0 = 7
				else:
					j1 = rd.rows() - 7
		for i in range(0, rd.rows() - 1, stride):
			var f := rd.row_flags[i] | rd.row_flags[i + 1]
			if near[i] or near[i + 1] or i < j0 or i + 1 >= j1:
				continue
			for side: int in [-1, 1]:
				# rows without a verge (junction mouths, lay-bys): only with WT_EDGE_ALL, to look at them
				if f & (RoadPath.NO_VERGE_L if side < 0 else RoadPath.NO_VERGE_R) and OS.get_environment("WT_EDGE_ALL") == "":
					continue
				var prev := NAN
				var worst := 0.0
				var at := 0.0
				var prof := PackedFloat32Array()
				var lat := w - 0.45 # off the exact edge lines, where two bodies meet
				while lat < w + p.verge_width + RoadBuilder.BATTER_MAX + 1.0:
					# between two rows (0.7 m on): a ray down a shared triangle edge can slip through
					var pt := rd.row_pos[i].lerp(rd.row_pos[i + 1], 0.35) + rd.row_right[i].lerp(rd.row_right[i + 1], 0.35) * (side * lat)
					q.from = pt + Vector3(0, 6, 0)
					q.to = pt - Vector3(0, 12, 0)
					var hit := space.intersect_ray(q)
					if hit.is_empty():
						break
					var y: float = hit.position.y
					prof.append(y)
					if not is_nan(prev):
						# step met driving back towards the road (outward samples: prev is nearer the road)
						var up := prev - y
						var down := y - prev
						if absf(up) > absf(worst):
							worst = up
							at = lat
						if absf(down) > absf(worst):
							worst = -down
							at = lat
					prev = y
					lat += 0.1
				out.append([rd.id, rd.row_s[i], side, worst, at - w, prof])
	return out


## height_at() (used to place everything on the ground and by the tests) and the render mesh cut
## each terrain cell along the same diagonal as the physics height field: they agree with the
## collision to within its height compression.
func test_terrain_matches_collision() -> void:
	var ter := wd.region.terrain
	var space := main.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var worst := 0.0
	var at := Vector2.ZERO
	var nn := 0
	for t in 4000:
		var x := rng.randf_range(-ter.size * 0.48, ter.size * 0.48)
		var z := rng.randf_range(-ter.size * 0.48, ter.size * 0.48)
		if ter.distance_to_road(x, z) < 60.0:
			continue
		q.from = Vector3(x, 2000, z)
		q.to = Vector3(x, -2000, z)
		var hit := space.intersect_ray(q)
		if hit.is_empty() or str(hit.collider.name) != "TerrainCollision":
			continue
		var e := absf(float(hit.position.y) - ter.height_at(x, z))
		if e > worst:
			worst = e
			at = Vector2(x, z)
		nn += 1
	check("terrain: height_at() matches the collision (%d points)" % nn, nn > 2000 and worst < 0.2,
		"largest difference %.3f m at (%.0f, %.0f)" % [worst, at.x, at.y])


## Static: the ground the wheel rays read is continuous across every verge, its batter and the
## skirts of junctions and lay-bys: no upward or downward step of more than 0.1 m within 0.1 m
## (steeper than 45°) from 0.5 m inside the paved edge to 1 m past the longest batter's foot.
## Not checked: bridges (and 12 m around them), tunnels (and their 60 m portal cuttings) and a branch's first or last 12 m at a
## junction (the fillet ends on a curved main road keep a step of up to 0.36 m: see the report).
func test_road_edges_continuous() -> void:
	var prof := edge_profiles(5)
	var worst: Array = [null, null, null, 0.0, 0.0]
	var over := 0
	for e: Array in prof:
		if absf(float(e[3])) > 0.1:
			over += 1
		if absf(float(e[3])) > absf(float(worst[3])):
			worst = e
	check("road edges: no ledge between the asphalt, the verge and the terrain (%d cross-sections)" % prof.size(),
		prof.size() > 2000 and over == 0,
		"%d steps over 0.1 m; largest %.3f m on %s s %.0f, %.1f m beyond the paved edge" % [over, worst[3], worst[0], worst[1], worst[4]])


## Sites for driving off and onto a road: verge on that side, no barrier, open ground beside it
## that stays within 2.5 m of the road height, on a gentle bend. [road, row, side sign] per site.
func _edge_sites(want: int) -> Array:
	var space := main.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = 3
	q.exclude = [truck.get_rid()] # the truck itself, parked by an earlier test, is no obstacle
	var out := []
	for rd in wd.region.roads:
		if out.size() >= want:
			break
		var w := rd.profile.paved_half_width()
		var i := 80
		while i < rd.rows() - 80 and out.size() < want:
			var ok := true
			for side: int in [1, -1]:
				ok = true
				var vflag := RoadPath.NO_VERGE_L if side < 0 else RoadPath.NO_VERGE_R
				for k in range(i - 52, i + 53):
					if rd.row_flags[k] & (vflag | RoadPath.BRIDGE | RoadPath.TUNNEL | RoadPath.FLAT) or absf(rd.row_curv[k]) > 1.0 / 250.0:
						ok = false
						break
				if not ok:
					continue
				for k in range(i - 50, i + 51, 2):
					for lat in range(0, 24, 2):
						var pt := rd.row_point(k, side * (w + lat))
						# open ground: up to 3 m below the road, no cutting (a bank rising beside it) and
						# even (no hump or hollow of more than 0.3 m over 4 m across or along)
						var ter := wd.region.terrain
						var dh := ter.height_at(pt.x, pt.z) - rd.row_pos[k].y
						var ax := rd.row_right[k] * 2.0
						var al := rd.row_tan[k] * 2.0
						var bend_x := ter.height_at(pt.x + ax.x, pt.z + ax.z) + ter.height_at(pt.x - ax.x, pt.z - ax.z) - 2.0 * ter.height_at(pt.x, pt.z)
						var bend_s := ter.height_at(pt.x + al.x, pt.z + al.z) + ter.height_at(pt.x - al.x, pt.z - al.z) - 2.0 * ter.height_at(pt.x, pt.z)
						if dh < -3.0 or (dh > 0.6 and lat < 12) or (lat > 12 and (absf(bend_x) > 0.3 or absf(bend_s) > 0.3)):
							ok = false
							break
					if not ok:
						break
					# no barrier, building or other obstacle between the lane and 40 m out
					for hgt: float in [0.4, 1.2]:
						q.from = rd.row_point(k, side * (w - 1.0)) + Vector3(0, hgt + 0.3, 0)
						q.to = rd.row_point(k, side * (w + 40.0)) + Vector3(0, hgt, 0)
						var hit := space.intersect_ray(q)
						if not hit.is_empty() and (hit.collider as Node).name.find("_col_") < 0 and str((hit.collider as Node).name) != "TerrainCollision" and str((hit.collider as Node).name) != "SkirtBatters_col":
							ok = false
							break
					if not ok:
						break
				if ok:
					out.append([rd, i, side])
					break
			i += 300 if ok else 10
	return out


## Drives straight (no steering) from `start` at `kmh` until `done` says so; the vertical motion of
## the cab while it crosses between the road and the ground beside it.
func _edge_run(start: Transform3D, kmh: float, done: Callable, max_t: float, rd: RoadPath = null, band := Vector2(-INF, INF)) -> Dictionary:
	place_running(start, kmh / 3.6)
	truck.handbrake = false
	if OS.get_environment("WT_EDGE_TRACE") != "":
		truck.contact_monitor = true
		truck.max_contacts_reported = 8
	var dt := 1.0 / Engine.physics_ticks_per_second
	var t := 0.0
	var prev_vy := truck.linear_velocity.y
	var res := {"peak_ay": 0.0, "airborne": 0, "flying": 0, "max_damper": 0.0, "time": 0.0, "done": false, "peak_at": 0.0, "air_at": []}
	_int = 0.0
	while t < max_t:
		hold_speed(kmh / 3.6, dt)
		truck.steer_input = 0.0
		await get_tree().physics_frame
		t += dt
		var vy := truck.linear_velocity.y
		var lat_now := absf(rd.nearest(truck.global_position).y) if rd else 0.0
		if t > 0.8 and lat_now > band.x and lat_now < band.y: # past the placement, in the transition band
			if absf(vy - prev_vy) / dt > res["peak_ay"]:
				res["peak_at"] = lat_now
			res["peak_ay"] = maxf(res["peak_ay"], absf(vy - prev_vy) / dt)
			for wh in truck.wheels:
				res["max_damper"] = maxf(res["max_damper"], absf(wh.compression_vel))
			if wheels_in_contact() == 0:
				res["flying"] += 1
			if wheels_in_contact() < truck.wheels.size():
				res["airborne"] += 1
				if res["air_at"].size() < 3:
					res["air_at"].append(snappedf(lat_now, 0.1))
		if OS.get_environment("WT_EDGE_TRACE") != "" and rd and t > 0.8 and absf(vy - prev_vy) / dt > 25.0:
			var wtxt := ""
			for wh in truck.wheels:
				wtxt += " [lat %.2f c %.3f cv %.2f %s y %.2f]" % [absf(rd.nearest(wh.hit_point).y) - rd.profile.paved_half_width() if wh.contact else NAN,
					wh.compression, wh.compression_vel, "on" if wh.contact else "OFF", wh.hit_point.y]
			var cc := ""
			if truck.contact_monitor:
				for b in truck.get_colliding_bodies():
					cc += str(b.name) + " "
			print("EDGETRACE t %.2f ay %.1f centre %.2f%s contacts: %s" % [t, (vy - prev_vy) / dt, lat_now - rd.profile.paved_half_width(), wtxt, cc])
		prev_vy = vy
		if done.call():
			res["done"] = true
			break
	res["time"] = t
	truck.throttle_input = 0.0
	return res


static func goal_lat(leaving: bool, w: float, far: float) -> float:
	return far if leaving else w - 2.5


## Normal of the ground the wheels read (layer 1) under p (up if there is none).
func _ground_normal(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 30, 0), p - Vector3(0, 60, 0), 1)
	var hit := main.get_world_3d().direct_space_state.intersect_ray(q)
	return (hit.normal as Vector3).normalized() if hit else Vector3.UP


## Height of the ground the wheels read (layer 1) under p.
func _ground_y(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 30, 0), p - Vector3(0, 60, 0), 1)
	var hit := main.get_world_3d().direct_space_state.intersect_ray(q)
	return float(hit.position.y) if hit else p.y


## Dynamic: leaving the road onto the open ground and coming back, at several speeds and angles.
## A ledge reads as a spike of vertical acceleration and as wheels leaving the ground.
func test_road_edge_transitions() -> void:
	var sites := _edge_sites(3)
	# (the Valle Grande has one 200 m stretch of open, even ground without barriers beside a road)
	check("road edge transitions: open sites found beside the roads", sites.size() >= 1, "%d sites" % sites.size())
	if sites.is_empty():
		return
	var lines := []
	var worst_ay := 0.0
	var worst_air := 0
	var worst_txt := ""
	var runs := 0
	var unfinished := 0
	var rolled := 0
	var slow_worst := 0.0
	var slow_flying := 0
	var k := 0
	for kmh: float in [20.0, 50.0, 80.0]:
		for ang: float in [10.0, 20.0, 30.0]:
			for leaving: bool in [true, false]:
				if not leaving and kmh > 50.0:
					continue
				var site: Array = sites[k % sites.size()]
				k += 1
				var rd: RoadPath = site[0]
				var i: int = site[1]
				var sgn: int = site[2]
				var w := rd.profile.paved_half_width()
				var far := w + rd.profile.verge_width + RoadBuilder.BATTER_MAX + 3.0
				var vlat := kmh / 3.6 * sin(deg_to_rad(ang))
				var base := rd.frame_at(rd.row_s[i] - (kmh / 3.6) * cos(deg_to_rad(ang)) * 2.0, 0.0)
				var left_is_side := (rd.row_point(i, sgn * 1.0) - rd.row_pos[i]).dot(base.basis.x) > 0.0
				var turn := deg_to_rad(ang) * (1.0 if left_is_side == leaving else -1.0)
				# coming back on: start 3 m beyond the measured band, settled before it enters it
				var lat0 := (w - 1.4 - vlat * 1.2) if leaving else far + 3.0
				# leaving: never over the median of a divided road (the yawed truck's tail clear of it)
				var min_lat := 1.5
				if rd.profile.median > 0.0:
					min_lat = rd.profile.median_edge() + TRUCK_HALF_WIDTH + 5.0 * sin(deg_to_rad(ang)) + 0.3
				lat0 = maxf(lat0, min_lat) if leaving else lat0
				# centre the run on the site: it covers (lateral distance) / tan(angle) along the road
				var along := absf(goal_lat(leaving, w, far) - lat0) / tan(deg_to_rad(ang))
				var p0 := rd.frame_at(rd.row_s[i] - along * 0.5, sgn * lat0).origin
				p0.y = _ground_y(p0) + 0.05
				var start := Transform3D(Basis(Vector3.UP, turn) * base.basis, p0)
				if not leaving:
					# placed on the open ground: seated on its slope, not level
					var gn := _ground_normal(p0)
					start.basis = Basis(Quaternion(start.basis.y.normalized(), gn)) * start.basis
				var goal := goal_lat(leaving, w, far)
				var done := func() -> bool:
					var lat := absf(rd.nearest(truck.global_position).y)
					return lat > goal if leaving else lat < goal
				var band := Vector2(w - 3.0, w + rd.profile.verge_width + RoadBuilder.BATTER_MAX + 2.0)
				var r: Dictionary = await _edge_run(start, kmh, done, 40.0, rd, band)
				var end_lat := rd.nearest(truck.global_position).y
				var start_lat := rd.nearest(start.origin).y
				if OS.get_environment("WT_EDGE") != "":
					print("EDGESIDE %s sgn %d start lat %.1f end lat %.1f" % ["off" if leaving else "on", sgn, start_lat, end_lat])
				runs += 1
				if not r["done"]:
					unfinished += 1
				if kmh <= 50.0:
					slow_worst = maxf(slow_worst, r["peak_ay"])
					slow_flying = maxi(slow_flying, r["flying"])
				if truck.global_transform.basis.y.y < 0.7:
					rolled += 1
				var txt := "%s %2.0f km/h %2.0f° (%s s %.0f): peak %.1f m/s² at %.1f m, a wheel off %d ticks %s, all off %d, damper %.2f m/s%s" % [
					"off" if leaving else "on ", kmh, ang, rd.id, rd.row_s[i], r["peak_ay"], r["peak_at"] - w, r["airborne"], (r["air_at"] as Array).map(func(v): return snappedf(v - w, 0.1)), r["flying"], r["max_damper"], "" if r["done"] else " (did not finish)"]
				lines.append(txt)
				if r["peak_ay"] > worst_ay:
					worst_ay = r["peak_ay"]
					worst_txt = txt
				worst_air = maxi(worst_air, r["flying"])
	if OS.get_environment("WT_EDGE") != "":
		for l in lines:
			print("EDGERUN ", l)
	check("road edge transitions: on and off the road at 20-50 km/h, 10-30°, without a jolt",
		slow_worst < EDGE_MAX_AY and slow_flying == 0,
		"peak %.1f m/s², all wheels off the ground %d ticks" % [slow_worst, slow_flying])
	# at 80 km/h the truck crosses the open ground beyond (its natural humps and ditches throw it
	# about, as they would a real truck): it must only get through, upright
	check("road edge transitions: off the road at 80 km/h, 10-30°, gets through upright (%d runs in all)" % runs,
		unfinished == 0 and rolled == 0, "worst of all: %s; %d did not finish, %d rolled" % [worst_txt, unfinished, rolled])


## m/s²: the largest vertical acceleration of the cab allowed while crossing the road edge at up to
## 50 km/h. Measured after the fix: 2..9 m/s²; with the old ledges the same runs reached 26..43 m/s²
## (see the report of 2026-12-04).
const EDGE_MAX_AY := 15.0


func edge_report() -> void:
	await _ticks(5)
	if OS.get_environment("WT_EDGE_AT") != "":
		var parts := OS.get_environment("WT_EDGE_AT").split(",")
		var rd := wd.region.road(parts[0])
		var i := rd.row_at(float(parts[1]))
		var side := int(parts[2])
		var w := rd.profile.paved_half_width()
		var space := main.get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.new()
		q.collision_mask = 1
		for k in 30:
			var lat := w + k * 0.5
			var pt := rd.row_pos[i].lerp(rd.row_pos[i + 1], 0.35) + rd.row_right[i].lerp(rd.row_right[i + 1], 0.35) * (side * lat)
			q.from = pt + Vector3(0, 6, 0)
			q.to = pt - Vector3(0, 12, 0)
			var hit := space.intersect_ray(q)
			print("EDGEAT lat +%.1f  hit %.2f (%s)  terrain %.2f" % [k * 0.5, float(hit.position.y) - rd.row_pos[i].y if hit else NAN,
				str(hit.collider.name) if hit else "-", wd.region.terrain.height_at(pt.x, pt.z) - rd.row_pos[i].y])
	var t0 := Time.get_ticks_msec()
	var prof := edge_profiles(int(OS.get_environment("WT_EDGE")))
	print("EDGE probe took %d ms" % (Time.get_ticks_msec() - t0))
	var buckets := [0, 0, 0, 0, 0]
	var worst := []
	for e: Array in prof:
		var st := absf(float(e[3]))
		buckets[0 if st < 0.03 else (1 if st < 0.06 else (2 if st < 0.1 else (3 if st < 0.2 else 4)))] += 1
		worst.append(e)
	worst.sort_custom(func(a, b): return absf(a[3]) > absf(b[3]))
	print("EDGE sections %d  step<3cm %d  3-6cm %d  6-10cm %d  10-20cm %d  >20cm %d" % ([prof.size()] + buckets))
	for e in worst.slice(0, int(OS.get_environment("WT_EDGE_N")) if OS.get_environment("WT_EDGE_N") != "" else 12):
		print("EDGE worst %s s %.0f side %d step %.3f at %.1f m beyond paved edge" % e.slice(0, 5))
	for e in worst.slice(0, 4):
		var pr: PackedFloat32Array = e[5]
		var txt := ""
		for k in range(0, pr.size(), 5):
			txt += " %.2f" % (pr[k] - pr[0])
		print("EDGE profile %s s %.0f (every 0.5 m from 0.5 m inside the edge):%s" % [e[0], e[1], txt])


# ------------------------------------------------------------------ wheel dust

## Drives straight from xf at kmh for secs (or full throttle from rest: kmh < 0); returns the
## dust over the last second: {"front", "rear" (mean intensity), "surf" (surfaces seen), "emitting"}.
func _dust_run(xf: Transform3D, kmh: float, secs: float) -> Dictionary:
	var dust: WheelDust = wd.dust
	place_running(xf, maxf(kmh, 0.0) / 3.6)
	truck.handbrake = false
	var dt := 1.0 / Engine.physics_ticks_per_second
	var t := 0.0
	var front := 0.0
	var rear := 0.0
	var nf := 0
	var nr := 0
	var surf := {}
	var emitting := 0
	_int = 0.0
	while t < secs:
		if kmh < 0.0:
			truck.throttle_input = 1.0
			truck.brake_input = 0.0
		else:
			hold_speed(kmh / 3.6, dt)
		truck.steer_input = 0.0
		await get_tree().physics_frame
		t += dt
		if t > secs - 1.0:
			for k in truck.wheels.size():
				var w: TruckWheel = truck.wheels[k]
				surf[dust.surface[k]] = true
				if w.is_front:
					front += dust.intensity[k]
					nf += 1
				else:
					rear += dust.intensity[k]
					nr += 1
				if dust.emitters[k].emitting:
					emitting += 1
	truck.throttle_input = 0.0
	return {"front": front / maxf(nf, 1), "rear": rear / maxf(nr, 1), "surf": surf.keys(), "emitting": emitting}


func test_wheel_dust() -> void:
	var dust: WheelDust = wd.dust
	check("dust: one emitter per wheel", dust != null and dust.emitters.size() == truck.wheels.size(), "")
	if dust == null:
		return
	var sites := _edge_sites(1)
	if sites.is_empty():
		check("dust: open ground found for the test", false)
		return
	var rd: RoadPath = sites[0][0]
	var i: int = sites[0][1]
	var sgn: int = sites[0][2]
	var w := rd.profile.paved_half_width()
	var lw := rd.profile.drive_lane()
	var s0 := rd.row_s[i] - 40.0
	var on_road := rd.frame_at(s0, sgn * lw)
	var off_lat := w + rd.profile.verge_width + RoadBuilder.BATTER_MAX + 4.0
	var off := rd.frame_at(s0, sgn * off_lat)
	off.origin.y = _ground_y(off.origin) + 0.05
	var gravel := rd.frame_at(s0, sgn * (w + 2.6))
	var asphalt: Dictionary = await _dust_run(on_road, 50.0, 3.0)
	var d20: Dictionary = await _dust_run(off, 20.0, 3.0)
	var d50: Dictionary = await _dust_run(off, 50.0, 3.0)
	var g50: Dictionary = await _dust_run(gravel, 50.0, 3.0)
	var spin: Dictionary = await _dust_run(off, -1.0, 2.0)
	var crawl: Dictionary = await _dust_run(off, 4.0, 3.0)
	var txt := func(d: Dictionary) -> String: return "front %.2f rear %.2f surf %s emitting %d" % [d["front"], d["rear"], d["surf"], d["emitting"]]
	check("dust: none on asphalt at 50 km/h", asphalt["rear"] < 0.01 and asphalt["front"] < 0.01 and asphalt["emitting"] == 0
		and WheelDust.Surface.ASPHALT in asphalt["surf"], txt.call(asphalt))
	check("dust: raised on dry dirt, more behind than in front", WheelDust.Surface.DIRT in d50["surf"] and d50["rear"] > 0.3
		and d50["rear"] > d50["front"] * 1.5 and d50["emitting"] > 0, txt.call(d50))
	check("dust: grows with speed (20 -> 50 km/h)", d20["rear"] > 0.05 and d50["rear"] > d20["rear"] * 1.3,
		"20 km/h: %s; 50 km/h: %s" % [txt.call(d20), txt.call(d50)])
	check("dust: gravel verge raises less than dirt at the same speed", WheelDust.Surface.GRAVEL in g50["surf"]
		and g50["rear"] > 0.05 and g50["rear"] < d50["rear"] * 0.8, "gravel: %s; dirt: %s" % [txt.call(g50), txt.call(d50)])
	check("dust: wheelspin / full throttle from rest raises more than crawling", spin["rear"] > crawl["rear"] + 0.1,
		"full throttle: %s; 4 km/h: %s" % [txt.call(spin), txt.call(crawl)])
	# back on the asphalt: the emitters stop and the dust settles within ~1 s
	var back: Dictionary = await _dust_run(on_road, 30.0, 2.0)
	check("dust: stops back on the asphalt", back["emitting"] == 0 and back["rear"] < 0.01, txt.call(back))


# ------------------------------------------------------------------ vegetation vs. bridges and roads

## Every tree, bush and rock instance (near and far LODs) against every bridge deck and every road
## surface: no crown may reach into a deck (underside 1.6 m below the road, parapets 0.86 m above)
## and no plant standing below a road may reach up through its surface.
func test_vegetation_clear_of_roads() -> void:
	var r := wd.region
	var grid := {} # Vector2i(16 m) -> Array of [world AABB, kind]
	var count := 0
	for c in r._vegetation_node.get_children():
		var mmi := c as MultiMeshInstance3D
		if mmi == null or str(mmi.name).begins_with("grass_"):
			continue
		var mm := mmi.multimesh
		var bb := mm.mesh.get_aabb()
		# the buffer, not get_instance_transform(): the headless rendering server keeps no instances
		var buf := mm.buffer
		for k in mm.instance_count:
			var o := k * 12
			var ixf := Transform3D(Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]),
				Vector3(buf[o + 2], buf[o + 6], buf[o + 10])), Vector3(buf[o + 3], buf[o + 7], buf[o + 11]))
			var wa: AABB = mmi.global_transform * ixf * bb
			var key := Vector2i(floori(wa.get_center().x / 16.0), floori(wa.get_center().z / 16.0))
			if key not in grid:
				grid[key] = []
			grid[key].append([wa, str(mmi.name)])
			count += 1
	var deck_hits := 0
	var road_hits := 0
	var first := ""
	var near_decks := 0
	for rd in r.roads:
		var w := rd.profile.paved_half_width()
		var i := 0
		while i < rd.rows() - 1:
			var j := mini(i + 2, rd.rows() - 1)
			var bridge := rd.row_flags[i] & RoadPath.BRIDGE and rd.row_flags[j] & RoadPath.BRIDGE
			var tunnel := rd.row_flags[i] & RoadPath.TUNNEL and rd.row_flags[j] & RoadPath.TUNNEL
			var pa := rd.row_pos[i]
			var pb := rd.row_pos[j]
			var a := Vector2(pa.x, pa.z)
			var ab := Vector2(pb.x, pb.z) - a
			var reach := w + 0.5
			var c0 := Vector2i(floori((minf(pa.x, pb.x) - 30.0) / 16.0), floori((minf(pa.z, pb.z) - 30.0) / 16.0))
			var c1 := Vector2i(floori((maxf(pa.x, pb.x) + 30.0) / 16.0), floori((maxf(pa.z, pb.z) + 30.0) / 16.0))
			for cz in range(c0.y, c1.y + 1):
				for cx in range(c0.x, c1.x + 1):
					for it: Array in grid.get(Vector2i(cx, cz), []):
						var wa: AABB = it[0]
						var ctr := Vector2(wa.get_center().x, wa.get_center().z)
						var rad := maxf(wa.size.x, wa.size.z) * 0.5
						var t := clampf((ctr - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
						if ctr.distance_to(a + ab * t) > reach + rad:
							continue
						var surf := lerpf(pa.y, pb.y, t)
						if bridge:
							near_decks += 1
							var under := surf - absf(rd.row_bank[i]) * (w + 0.5) - 1.6
							if wa.end.y > under and wa.position.y < surf + 0.86:
								deck_hits += 1
								if first == "":
									first = "%s under %s s %.0f: top %.2f, deck underside %.2f" % [it[1], rd.id, rd.row_s[i], wa.end.y, under]
						elif not tunnel and wa.position.y < surf - 0.5 and wa.end.y > surf:
							road_hits += 1
							if first == "":
								first = "%s through %s s %.0f: base %.2f top %.2f surface %.2f" % [it[1], rd.id, rd.row_s[i], wa.position.y, wa.end.y, surf]
			i = j
	# ...without clearing the landscape around them: every bridge keeps plants beside and below it
	var sparse := ""
	var bridges := 0
	var total := 0
	for rd in r.roads:
		for rng in RoadBuilder.bridge_ranges(rd):
			bridges += 1
			var seen := {}
			var below := 0
			# 20 m from the axis, or 14 m beyond the paved edge of a wider road (the 2+2 highway)
			var radius := maxf(20.0, rd.profile.paved_half_width() + 14.0)
			for q in range(rng.x, rng.y + 1, 2):
				var pq := rd.row_pos[q]
				var key0 := Vector2i(floori(pq.x / 16.0), floori(pq.z / 16.0))
				for dz in range(-2, 3):
					for dx in range(-2, 3):
						for it: Array in grid.get(key0 + Vector2i(dx, dz), []):
							var wa: AABB = it[0]
							if Vector2(wa.get_center().x - pq.x, wa.get_center().z - pq.z).length() < radius and wa not in seen:
								seen[wa] = true
								if wa.end.y < pq.y - 1.6:
									below += 1
			total += seen.size()
			# measured on the Valle Grande: 23..97 plants within 20 m of each bridge (445 in all;
			# 462 before decks were taken into account), 6..73 of them below the deck
			if seen.size() < 20 or below < 5:
				sparse += " %s s %.0f (%d within %.0f m, %d below)" % [rd.id, rd.row_s[rng.x], seen.size(), radius, below]
	check("vegetation: the landscape stays dense beside and under all %d bridges (%d plants within 20 m, or 14 m beyond a wider deck)" % [bridges, total],
		bridges >= 8 and total >= 400 and sparse == "", sparse)
	check("vegetation: no tree, bush or rock reaches into a bridge deck or up through a road (%d plants)" % count,
		deck_hits == 0 and road_hits == 0 and count > 1000,
		"deck hits %d, road hits %d, plant/deck proximity checks %d %s" % [deck_hits, road_hits, near_decks, first])


# ------------------------------------------------------------------ helpers

func _ray_down(space: PhysicsDirectSpaceState3D, p: Vector3, up := 6.0, down := 12.0) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, up, 0), p - Vector3(0, down, 0), 1)
	return space.intersect_ray(q)


func tilt_deg() -> Vector2:
	var b := truck.global_transform.basis
	return Vector2(rad_to_deg(asin(clampf(b.z.y, -1.0, 1.0))), rad_to_deg(asin(clampf(b.x.y, -1.0, 1.0))))


func wheels_in_contact() -> int:
	var n := 0
	for w in truck.wheels:
		if w.contact:
			n += 1
	return n


## Place on a frame with the engine running in D (or N with the parking brake), optionally rolling.
func place_running(xf: Transform3D, speed := 0.0, sel := "D") -> void:
	truck.place(Transform3D(xf.basis, xf.origin + Vector3(0, 0.03, 0)), speed)
	var d := truck.drivetrain
	d.manual = false
	d.start_engine(true)
	d.set_selector(sel, speed)
	truck.handbrake = speed == 0.0
	main.camera.reset_physics_interpolation()


func _horiz(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


# ------------------------------------------------------------------ spawn

func test_spawn_settles() -> void:
	place(wd.region.spawn_xf)
	await _seconds(4.0)
	var t := tilt_deg()
	var space := truck.get_world_3d().direct_space_state
	var hit := _ray_down(space, truck.global_position)
	var gap: float = truck.global_position.y - hit["position"].y if hit else INF
	check("truck spawns in the rest area and settles", wheels_in_contact() == truck.wheels.size()
		and truck.linear_velocity.length() < 0.03 and absf(t.x) < 1.0 and absf(t.y) < 1.0 and absf(gap) < 0.08,
		"wheels %d/%d, v %.3f m/s, pitch %.2f°, roll %.2f°, body above ground %.3f m" % [wheels_in_contact(), truck.wheels.size(),
		truck.linear_velocity.length(), t.x, t.y, gap])


# ------------------------------------------------------------------ collision surface

## Rays down on every road row (and between rows, and just either side of each row = every chunk
## seam), across the paved width: the collision surface must be where the road mesh says, with
## no holes and no terrain poking through.
func test_surface_sweep() -> void:
	await _ticks(1)
	var space := truck.get_world_3d().direct_space_state
	for r in wd.region.roads:
		var phw := r.profile.paved_half_width()
		var lats: Array[float] = [-phw + 0.15, -r.profile.drive_lane(), 0.0, r.profile.drive_lane(), phw - 0.15]
		var rays := 0
		var misses := 0
		var worst := 0.0
		var worst_at := ""
		for i in r.rows() - 1:
			for ds: float in [0.02, 0.5 * (r.row_s[i + 1] - r.row_s[i]), r.row_s[i + 1] - r.row_s[i] - 0.02]:
				var s := r.row_s[i] + ds
				for lat in lats:
					var p := r.frame_at(s, lat).origin
					var hit := _ray_down(space, p, 4.0, 6.0)
					rays += 1
					if not hit:
						misses += 1
						if worst_at == "":
							worst_at = "miss at s %.1f lat %.1f" % [s, lat]
						continue
					var e := absf(hit["position"].y - p.y)
					if e > worst:
						worst = e
						if misses == 0:
							worst_at = "s %.1f lat %.1f on %s" % [s, lat, hit["collider"].name]
					if e > 0.05:
						print("WORLDTEST: debug surface error %.3f m at %s s %.1f lat %.1f on %s" % [e, r.id, s, lat, hit["collider"].name])
		check("road '%s': collision under the whole paved surface, no gaps at seams" % r.id, misses == 0 and worst < 0.05,
			"%d rays, %d misses, max height error %.3f m (%s)" % [rays, misses, worst, worst_at])
	for lb in wd.region.lay_bys:
		var rays := 0
		var misses := 0
		var worst := 0.0
		var depth: float = lb["depth"]
		var length: float = float(lb["s1"]) - float(lb["s0"])
		var u := 0.5
		while u < depth - 0.5:
			var v := 0.5
			while v < length - 0.5:
				var p := wd.region.lay_by_point(lb, u, v)
				var hit := _ray_down(space, p, 2.0, 6.0)
				rays += 1
				if not hit:
					misses += 1
				else:
					worst = maxf(worst, absf(hit["position"].y - p.y))
				v += 2.0
			u += 2.0
		check("lay-by: flat collision surface everywhere", misses == 0 and worst < 0.05,
			"%d rays, %d misses, max height error %.3f m" % [rays, misses, worst])


# ------------------------------------------------------------------ drops

func test_drops() -> void:
	var hw := wd.region.road("highway")
	var lw := hw.profile.drive_lane()
	var spots := []
	for s: float in [500.0, 1000.0, 3000.0]: # road chunk seams (100 m chunks)
		spots.append(["chunk seam s %.0f" % s, hw.frame_at(s, lw)])
	for b in RoadBuilder.bridge_ranges(hw):
		var sm := 0.5 * (hw.row_s[b.x] + hw.row_s[b.y])
		spots.append(["bridge s %.0f" % sm, hw.frame_at(sm, lw)])
	for sp in spots:
		var xf: Transform3D = sp[1]
		place(Transform3D(xf.basis, xf.origin + Vector3(0, 0.5, 0)))
		var min_gap := INF
		var space := truck.get_world_3d().direct_space_state
		for i in int(3.0 * Engine.physics_ticks_per_second):
			await get_tree().physics_frame
			min_gap = minf(min_gap, truck.global_position.y - hw.surface_height(hw.nearest(truck.global_position).x, lw))
		var hit := _ray_down(space, truck.global_position)
		var gap: float = truck.global_position.y - hit["position"].y if hit else INF
		check("drop 0.5 m on %s: lands and rests on the road" % sp[0],
			wheels_in_contact() == truck.wheels.size() and truck.linear_velocity.length() < 0.05 and absf(gap) < 0.08 and min_gap > -0.25,
			"wheels %d, v %.3f m/s, rest gap %.3f m, lowest %.3f m" % [wheels_in_contact(), truck.linear_velocity.length(), gap, min_gap])


# ------------------------------------------------------------------ autopilot

var _path := PackedVector3Array()
var _path_v := PackedFloat32Array() ## target speed m/s at each point (already braked ahead of curves)
var _path_tag: Array[String] = []
var _idx := 0


func path_clear() -> void:
	_path = PackedVector3Array()
	_path_v = PackedFloat32Array()
	_path_tag = []
	_idx = 0


func path_add(p: Vector3, v: float, tag: String) -> void:
	if not _path.is_empty() and _horiz(p - _path[-1]).length() < 0.3:
		return
	_path.append(p)
	_path_v.append(v)
	_path_tag.append(tag)


func lane(r: RoadPath, s0: float, s1: float, lateral: float, v: float, tag: String) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var d := s1 - s0
	var n := maxi(int(absf(d) / 2.0), 1)
	for k in n + 1:
		pts.append(r.frame_at(s0 + d * float(k) / n, lateral).origin)
	return pts


## settle: the first metres keep the tag "turn" (the truck is still settling onto the lane).
func path_add_all(pts: PackedVector3Array, v: float, tag: String, from := 0, settle := 0.0) -> void:
	var run := 0.0
	for k in range(from, pts.size()):
		if k > from:
			run += _horiz(pts[k] - pts[k - 1]).length()
		path_add(pts[k], v, "turn" if run < settle else tag)


## Join the end of the current path to `pts` with a turn of radius ~d: both are trimmed d metres
## back from where their lines cross, and a cubic Bézier (a quarter-circle for 90°) links them.
func path_join(pts: PackedVector3Array, d: float, v: float, tag: String, lane_v: float, lane_tag: String) -> void:
	var n := _path.size()
	var da := _horiz(_path[n - 1] - _path[n - 4]).normalized()
	var db := _horiz(pts[3] - pts[0]).normalized()
	var a := Vector2(_path[n - 1].x, _path[n - 1].z)
	var b := Vector2(pts[0].x, pts[0].z)
	var da2 := Vector2(da.x, da.z)
	var db2 := Vector2(db.x, db.z)
	var den := da2.cross(db2)
	var q2 := a
	if absf(den) > 1e-4:
		q2 = a + da2 * ((b - a).cross(db2) / den)
	var q := Vector3(q2.x, 0.0, q2.y)
	while _path.size() > 2 and _horiz(_path[-1] - q).dot(da) > -d:
		_path.remove_at(_path.size() - 1)
		_path_v.remove_at(_path_v.size() - 1)
		_path_tag.pop_back()
	var k := 0
	while k < pts.size() - 1 and _horiz(pts[k] - q).dot(db) < d:
		k += 1
	# the truck starts turning in before the curve: the last metres of the approach count as the turn
	var back := 0.0
	var m := _path.size() - 1
	while m > 0 and back < 25.0:
		_path_tag[m] = "turn"
		back += _horiz(_path[m] - _path[m - 1]).length()
		m -= 1
	var p0 := _path[-1]
	var p3 := pts[k]
	var h := 0.5523 * d
	var p1 := p0 + da * h
	var p2 := p3 - db * h
	var steps := maxi(int(2.2 * d / 1.5), 4)
	for i in range(1, steps):
		var t := float(i) / steps
		var u := 1.0 - t
		var p := p0 * u * u * u + p1 * 3.0 * u * u * t + p2 * 3.0 * u * t * t + p3 * t * t * t
		path_add(p, v, tag)
	path_add_all(pts, lane_v, lane_tag, k, 40.0)


## Speed profile: no faster than lateral 1.4 m/s² in curves, 45 km/h down grades over 7 %,
## braking 1.2 m/s² before them (less on descents, where the brakes also hold the slope).
func path_finish(stop_at_end := true) -> void:
	var n := _path.size()
	for i in range(2, n - 2):
		var a := _horiz(_path[i - 2])
		var b := _horiz(_path[i])
		var c := _horiz(_path[i + 2])
		var ab := a.distance_to(b)
		var bc := b.distance_to(c)
		var ac := a.distance_to(c)
		var area2 := absf((b - a).cross(c - a).y)
		if area2 > 1e-6:
			var radius := ab * bc * ac / (2.0 * area2)
			_path_v[i] = minf(_path_v[i], sqrt(1.4 * radius))
			# hairpins (R < 80 m) and the 40 m after them are judged like turns: the long truck
			# uses its lane's width there and settles on the way out
			if radius < 80.0 and _path_tag[i] == "sec":
				var run2 := 0.0
				var q := i
				while q < n and run2 < 40.0 + ab and _path_tag[q] in ["sec", "turn"]:
					_path_tag[q] = "turn"
					if q + 1 < n:
						run2 += _horiz(_path[q + 1] - _path[q]).length()
					q += 1
		# like a truck driver: no more than 45 km/h down a steep mountain road (over 7 %)
		var run := _horiz(_path[i + 2] - _path[i - 2]).length()
		if run > 0.1 and (_path[i + 2].y - _path[i - 2].y) / run < -0.07:
			_path_v[i] = minf(_path_v[i], 12.5)
	if stop_at_end:
		_path_v[n - 1] = 0.0
	for i in range(n - 2, -1, -1):
		var ds := _horiz(_path[i + 1] - _path[i]).length()
		# downhill the brakes also hold the slope: plan the slowing-down earlier
		var grade := (_path[i + 1].y - _path[i].y) / maxf(ds, 0.01)
		var decel := clampf(1.2 + 9.8 * minf(grade, 0.0), 0.5, 1.2)
		_path_v[i] = minf(_path_v[i], sqrt(_path_v[i + 1] * _path_v[i + 1] + 2.0 * decel * ds))
	_idx = 0


func path_length() -> float:
	var l := 0.0
	for i in _path.size() - 1:
		l += _horiz(_path[i + 1] - _path[i]).length()
	return l


## Signed distance of the truck from the path (+ = right of it) and the nearest index.
func _rear_axle() -> Vector3:
	var c := Vector3.ZERO
	var k := 0
	for w in truck.wheels:
		if not w.is_front:
			c += w.center
			k += 1
	return truck.global_transform * (c / maxf(k, 1))


func _track_path() -> float:
	var p := _horiz(_rear_axle())
	var best := INF
	var best_i := _idx
	var lo := maxi(_idx - 5, 0)
	var hi := mini(_idx + 40, _path.size() - 2)
	for i in range(lo, hi + 1):
		var a := _horiz(_path[i])
		var ab := _horiz(_path[i + 1]) - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var dd := (a + ab * t).distance_squared_to(p)
		if dd < best:
			best = dd
			best_i = i
	_idx = best_i
	var a2 := _horiz(_path[_idx])
	var dir := (_horiz(_path[_idx + 1]) - a2).normalized()
	var side := dir.cross(Vector3.UP) # right of the path
	return (p - a2).dot(side)


## Road-wheel angle (rad, + = left) -> steer_input, inverting TruckVehicle._update_steering.
func _steer_input_for(delta: float) -> float:
	var c := truck.config
	var v := absf(truck.linear_velocity.dot(truck.global_transform.basis.z))
	var static_max := deg_to_rad(c.max_steer_deg)
	var max_rad := static_max
	if v > 1.0:
		max_rad = minf(static_max, atan(truck.wheelbase * c.max_lateral_g * 9.8 / (v * v)) + truck._understeer_angle(c.max_lateral_g))
	# while braking the truck holds the limit (F4: it opens only slowly): steer against the held one,
	# as a driver turns the wheel further (with the linear response at speed of the Scania phase the
	# driver otherwise asked for too little in the braked hairpins of route 6)
	if truck.brake_pressure > 0.1 and max_rad > truck._steer_limit:
		var open_rate := lerpf(c.steer_rate_deg, c.steer_open_rate_braking_deg, smoothstep(10.0, 30.0, v * 3.6))
		max_rad = minf(max_rad, truck._steer_limit + deg_to_rad(open_rate) / Engine.physics_ticks_per_second)
	var want := absf(delta) / max_rad
	if want >= 1.0:
		return signf(delta)
	var blend := clampf(1.0 - max_rad / static_max, 0.0, 1.0)
	# progressive input of the Scania phase (exponential centre, see VehicleConfig.steer_expo_low)
	var e := lerpf(c.steer_expo_low, c.steer_expo_high, smoothstep(c.steer_rate_low_kmh, c.steer_rate_high_kmh, v * 3.6))
	var lo := 0.0
	var hi := 1.0
	for it in 24:
		var m := 0.5 * (lo + hi)
		var sm := (1.0 - e) * m + e * m * m * m
		var f := lerpf(sm, 1.0 - pow(1.0 - sm, c.high_speed_response), blend)
		if f < want:
			lo = m
		else:
			hi = m
	return signf(delta) * 0.5 * (lo + hi)


## Pure pursuit on the path; returns the lateral deviation.
func steer_on_path() -> float:
	var dev := _track_path()
	var v := absf(truck.speed_kmh() / 3.6)
	var look := clampf(5.0 + 0.55 * v, 5.0, 22.0)
	var i := _idx
	var rear := _rear_axle()
	var acc := _horiz(rear).distance_to(_horiz(_path[i + 1]))
	i += 1
	while i < _path.size() - 1 and acc < look:
		acc += _horiz(_path[i + 1] - _path[i]).length()
		i += 1
	var target := _path[i]
	var local := truck.global_transform.basis.inverse() * (target - rear)
	var alpha := atan2(local.x, local.z)
	var ld := maxf(Vector2(local.x, local.z).length(), 1.0)
	var delta := atan(2.0 * truck.wheelbase * sin(alpha) / ld)
	truck.steer_input = _steer_input_for(delta)
	return dev


var _int := 0.0


## PI speed control with the throttle and the service brake.
func hold_speed(target: float, dt: float) -> void:
	var v := truck.speed_kmh() / 3.6
	var err := target - v
	if target < 0.05: # stop point: brake firmly (D creeps otherwise)
		truck.throttle_input = 0.0
		truck.brake_input = 0.6 if v < 1.0 else clampf(0.25 * v, 0.3, 1.0)
		_int = 0.0
		return
	if err < -0.6:
		truck.throttle_input = 0.0
		truck.brake_input = clampf(-0.12 * (err + 0.6), 0.0, 1.0)
		_int = minf(_int, 0.0)
	else:
		_int = clampf(_int + err * dt, -5.0, 40.0)
		truck.throttle_input = clampf(0.35 * err + 0.04 * _int, 0.0, 1.0)
		truck.brake_input = 0.0


## Drive the prepared path; returns statistics per tag.
func drive_path(max_time: float, fixed_speed := -1.0) -> Dictionary:
	var dt := 1.0 / Engine.physics_ticks_per_second
	var t := 0.0
	var res := {"time": 0.0, "done": false, "lost_contact_ticks": 0, "max_roll": 0.0, "max_dev": {}, "max_at": {}, "sum_dev2": {}, "n": {},
		"body_contacts": 0, "min_gap": INF, "stuck": false, "max_kmh": 0.0}
	var still := 0.0
	_int = 0.0
	var space := truck.get_world_3d().direct_space_state
	while t < max_time:
		await get_tree().physics_frame
		t += dt
		var dev := steer_on_path()
		var tag: String = _path_tag[_idx]
		var target: float = fixed_speed if fixed_speed >= 0.0 else _path_v[mini(_idx + 1, _path.size() - 1)]
		hold_speed(target, dt)
		if absf(dev) > res["max_dev"].get(tag, 0.0):
			res["max_dev"][tag] = absf(dev)
			res["max_at"][tag] = "(%.0f, %.0f)" % [truck.global_position.x, truck.global_position.z]
		res["sum_dev2"][tag] = res["sum_dev2"].get(tag, 0.0) + dev * dev
		if OS.has_environment("WT_TRACE") and tag != "hw" and int(t / dt) % 30 == 0:
			print("TRACE t %.1f idx %d tag %s dev %.2f kmh %.1f vt %.1f steer %.2f" % [t, _idx, tag, dev, truck.speed_kmh(), target * 3.6, truck.steer_input])
		res["n"][tag] = res["n"].get(tag, 0) + 1
		if wheels_in_contact() < truck.wheels.size():
			if res["lost_contact_ticks"] == 0:
				res["first_off"] = "first at (%.0f, %.0f) %.0f km/h" % [truck.global_position.x, truck.global_position.z, truck.speed_kmh()]
			res["lost_contact_ticks"] += 1
		res["max_roll"] = maxf(res["max_roll"], absf(tilt_deg().y))
		res["max_kmh"] = maxf(res["max_kmh"], truck.speed_kmh())
		if truck.contact_monitor:
			var bodies := truck.get_colliding_bodies()
			if not bodies.is_empty() and res["body_contacts"] == 0:
				res["first_contact"] = "first %s at (%.0f, %.0f)" % [bodies[0].name, truck.global_position.x, truck.global_position.z]
			res["body_contacts"] += bodies.size()
		if int(t / dt) % 10 == 0:
			var hit := _ray_down(space, truck.global_position, 3.0, 40.0)
			res["min_gap"] = minf(res["min_gap"], truck.global_position.y - hit["position"].y if hit else -99.0)
		if absf(truck.speed_kmh()) < 1.0 and target > 2.0:
			still += dt
			if still > 15.0:
				res["stuck"] = true
				break
		else:
			still = 0.0
		if _idx >= _path.size() - 3 and absf(truck.speed_kmh()) < 0.5:
			res["done"] = true
			break
		if fixed_speed >= 0.0 and _idx >= _path.size() - 3:
			res["done"] = true
			break
	res["time"] = t
	if res["done"] and fixed_speed < 0.0:
		truck.handbrake = true
	truck.throttle_input = 0.0
	truck.steer_input = 0.0
	return res


func _dev_text(res: Dictionary) -> String:
	var parts := PackedStringArray()
	for tag: String in res["max_dev"]:
		parts.append("%s max %.2f m at %s, rms %.2f m" % [tag, res["max_dev"][tag], res["max_at"][tag], sqrt(res["sum_dev2"][tag] / maxf(res["n"][tag], 1))])
	return ", ".join(parts)


func _drive_ok(res: Dictionary, lane_tol: float, turn_tol: float, lot_tol := 1.5) -> bool:
	for tag: String in res["max_dev"]:
		var tol := lane_tol
		if tag == "turn" or tag == "rb":
			tol = turn_tol
		elif tag == "lot":
			tol = lot_tol
		if res["max_dev"][tag] > tol:
			return false
	return true


func _enable_contacts() -> void:
	truck.contact_monitor = true
	truck.max_contacts_reported = 8


# ------------------------------------------------------------------ grades

func _steepest(r: RoadPath) -> int:
	var best := 0
	for i in r.rows():
		if absf(r.row_tan[i].y) > absf(r.row_tan[best].y):
			best = i
	return best


func test_uphill_start(hw: RoadPath) -> void:
	var i := _steepest(hw)
	var s := hw.row_s[i]
	var dir := 1 if hw.row_tan[i].y > 0.0 else -1
	var lw := hw.profile.drive_lane(dir)
	var grade := absf(hw.row_tan[i].y) * 100.0
	path_clear()
	path_add_all(lane(hw, s, s + dir * 400.0, lw, 25.0, "hw"), 25.0, "hw")
	path_finish(false)
	place_running(hw.frame_at(s, lw, dir))
	await _seconds(5.0)
	var p0 := truck.global_position
	await _seconds(3.0)
	check("%s: parking brake holds in D on the steepest grade (%.1f %%)" % [hw.id, grade],
		truck.global_position.distance_to(p0) < 0.05, "moved %.3f m in 3 s" % truck.global_position.distance_to(p0))
	var fwd := truck.global_transform.basis.z
	p0 = truck.global_position
	truck.handbrake = false
	var min_prog := 0.0
	var t := 0.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	var t20 := -1.0
	while t < 25.0:
		await get_tree().physics_frame
		t += dt
		steer_on_path()
		truck.throttle_input = 1.0
		min_prog = minf(min_prog, (truck.global_position - p0).dot(fwd))
		if t20 < 0.0 and truck.speed_kmh() >= 20.0:
			t20 = t
	truck.throttle_input = 0.0
	check("%s: hill start on %.1f %%: no rollback, reaches 20 km/h" % [hw.id, grade], min_prog > -0.3 and t20 > 0.0 and t20 < 20.0,
		"rollback %.2f m, 0-20 km/h %.1f s, %.0f km/h after 25 s (gear %s)" % [-min_prog, t20, truck.speed_kmh(), truck.drivetrain.gear_label()])


func test_downhill_braking() -> void:
	var hw := wd.region.road("highway")
	var i := _steepest(hw)
	var s := hw.row_s[i]
	var dir := -1 if hw.row_tan[i].y > 0.0 else 1 # downhill
	var lw := hw.profile.drive_lane(dir)
	var grade := absf(hw.row_tan[i].y) * 100.0
	var s0 := s - dir * 60.0
	path_clear()
	path_add_all(lane(hw, s0, s0 + dir * 400.0, lw, 25.0, "hw"), 25.0, "hw")
	path_finish(false)
	place_running(hw.frame_at(s0, lw, dir), 60.0 / 3.6)
	var dt := 1.0 / Engine.physics_ticks_per_second
	for k in 20:
		await get_tree().physics_frame
		steer_on_path()
	var v0 := truck.speed_kmh()
	var p0 := truck.global_position
	var max_dev := 0.0
	var t := 0.0
	truck.brake_input = 1.0
	while truck.speed_kmh() > 0.1 and t < 15.0:
		await get_tree().physics_frame
		t += dt
		max_dev = maxf(max_dev, absf(steer_on_path()))
	var dist := truck.global_position.distance_to(p0)
	check("full braking downhill from %.0f km/h on %.1f %%" % [v0, grade], dist > 15.0 and dist < 55.0 and max_dev < 0.5,
		"stopped in %.1f m, %.1f s, max lane deviation %.2f m" % [dist, t, max_dev])
	truck.handbrake = true
	truck.drivetrain.set_selector("N", 0.0)
	await _seconds(1.0)
	truck.brake_input = 0.0
	await _seconds(1.0)
	p0 = truck.global_position
	await _seconds(5.0)
	check("parking brake holds downhill on %.1f %%" % grade, truck.global_position.distance_to(p0) < 0.05,
		"moved %.3f m in 5 s" % truck.global_position.distance_to(p0))


# ------------------------------------------------------------------ curves

func test_curves() -> void:
	var hw := wd.region.road("highway")
	var k := 0
	for j in hw.corner_radius.size():
		if hw.corner_radius[j] < hw.corner_radius[k]:
			k = j
	var lw := hw.profile.drive_lane()
	var c0 := hw.corner_s[k] - hw.corner_len[k] * 0.5
	var c1 := hw.corner_s[k] + hw.corner_len[k] * 0.5
	for kmh: float in [40.0, 60.0, 80.0]:
		path_clear()
		path_add_all(lane(hw, c0 - 250.0, c1 + 80.0, lw, 30.0, "hw"), 30.0, "hw")
		path_finish(false)
		place_running(hw.frame_at(c0 - 250.0, lw), kmh / 3.6)
		var res: Dictionary = await drive_path(120.0, kmh / 3.6)
		var lat_g := (kmh / 3.6) * (kmh / 3.6) / hw.corner_radius[k] / 9.8
		check("curve R %.0f m at %.0f km/h (%.2f g): stays in lane, all wheels down" % [hw.corner_radius[k], kmh, lat_g],
			res["done"] and _drive_ok(res, 0.45, 0.45) and res["lost_contact_ticks"] == 0 and res["max_roll"] < 6.0,
			"%s, roll max %.1f°, wheel-off ticks %d, top %.0f km/h" % [_dev_text(res), res["max_roll"], res["lost_contact_ticks"], res["max_kmh"]])


# ------------------------------------------------------------------ road classes and lanes

const TRUCK_HALF_WIDTH := 1.3 ## half the widest part of the truck (mirrors), for clearances

## Cross-sections of the road classes: lane widths 3.2–4.35 m, the highway 2+2 with a median
## barrier, each class wider than the next, and every road's markings match its profile.
func test_road_classes() -> void:
	var reg := wd.region
	var widths := {}
	var ok := true
	var parts := PackedStringArray()
	for r in reg.roads:
		var p := r.profile
		widths[p.name] = p.paved_half_width() * 2.0
		parts.append("%s %s %d×%.2f m, median %.1f, shoulder %.2f, paved %.1f m" % [r.id, p.name, p.lanes_per_side, p.lane_width, p.median, p.shoulder, p.paved_half_width() * 2.0])
		if p.lane_width < 3.2 or p.lane_width > 4.35:
			ok = false
		var m := reg.mats.road(p)
		if not is_equal_approx(m.get_shader_parameter("half_width"), p.paved_half_width()) \
				or not is_equal_approx(m.get_shader_parameter("median_half"), p.median_edge()) \
				or int(m.get_shader_parameter("lanes")) != p.lanes_per_side:
			ok = false
			parts.append("material of %s does not match its profile" % r.id)
	check("road classes: lanes 3.2–4.35 m, markings match each profile", ok, "; ".join(parts))
	var hw := reg.road("highway").profile
	check("highway: 2 lanes each way, median barrier, shoulders >= 2.5 m, lanes 3.5–3.75 m",
		hw.lanes_per_side == 2 and hw.median > 0.0 and hw.median_barrier and hw.shoulder >= 2.5 and hw.lane_width >= 3.5 and hw.lane_width <= 3.75,
		"%d lanes, median %.1f m, shoulder %.1f m, lane %.2f m" % [hw.lanes_per_side, hw.median, hw.shoulder, hw.lane_width])
	# paved widths fixed by the road stage of 5 Dec 2026; edge lines (centre at paved edge minus
	# the shoulder) 0.4 m in from the edge on secondary and rural roads
	var expect := {"highway": [21.8, 3.0], "main": [12.3, 2.5], "secondary": [9.5, 0.4], "rural": [8.0, 0.4]}
	var bad := ""
	for r in reg.roads:
		var e: Array = expect.get(r.profile.name, [])
		if e.is_empty() or absf(r.profile.paved_half_width() * 2.0 - e[0]) > 0.01 or absf(r.profile.shoulder - e[1]) > 0.001:
			bad += "%s (%s): paved %.2f m, shoulder %.2f m; " % [r.id, r.profile.name, r.profile.paved_half_width() * 2.0, r.profile.shoulder]
	check("road classes: paved widths unchanged, edge lines 0.4 m from the edge on secondary and rural roads", bad == "", bad)
	var order := ["highway", "main", "secondary", "rural"]
	var widening := true
	for k in range(1, order.size()):
		if widths.has(order[k - 1]) and widths.has(order[k]) and widths[order[k - 1]] <= widths[order[k]]:
			widening = false
	check("road classes: highway > main road > secondary > rural (paved width)", widening, str(widths))
	var clear := hw.lane_offset(0) - TRUCK_HALF_WIDTH - absf(RoadBuilder.MEDIAN_PROFILE[0].x)
	check("highway: a truck centred in the inner lane clears the median barrier by >= 0.4 m", clear >= 0.4,
		"inner lane centre %.2f m from the axis, truck half width %.2f m, barrier foot %.2f m: %.2f m clear" % [hw.lane_offset(0), TRUCK_HALF_WIDTH, absf(RoadBuilder.MEDIAN_PROFILE[0].x), clear])


## The median barrier: rays across the median between the two inner lanes, every 10 m, 0.5 m
## above the road, hit the barrier (within 0.35 m of the axis) wherever the road has one, and
## nothing at the junction gaps, which are wide enough for a truck turning across.
func test_median_barrier() -> void:
	await _ticks(1)
	var space := truck.get_world_3d().direct_space_state
	for r in wd.region.roads:
		if not r.profile.median_barrier:
			continue
		var p := r.profile
		var rays := 0
		var missed := 0
		var off_axis := 0
		var gap_hits := 0
		var first := ""
		var s := 1.0
		while s < r.length - 1.0:
			var i := r.row_at(s)
			var gap := (r.row_flags[i] & RoadPath.NO_MEDIAN) != 0
			# skip the rows next to a barrier end (the boxes span 4 rows)
			var near_end := false
			for d in range(-6, 7):
				var j := clampi(i + d, 0, r.rows() - 1)
				if ((r.row_flags[j] & RoadPath.NO_MEDIAN) != 0) != gap:
					near_end = true
			if not near_end:
				var a := r.frame_at(s, p.lane_offset(0, -1))
				var b := r.frame_at(s, p.lane_offset(0, 1))
				var q := PhysicsRayQueryParameters3D.create(a.origin + a.basis.y * 0.5, b.origin + b.basis.y * 0.5, 2)
				var hit := space.intersect_ray(q)
				rays += 1
				if gap and hit:
					gap_hits += 1
					if first == "":
						first = "gap at s %.0f blocked by %s" % [s, hit["collider"].name]
				elif not gap and not hit:
					missed += 1
					if first == "":
						first = "no barrier at s %.0f" % s
				elif hit:
					var lat: float = (hit["position"] - r.frame_at(s).origin).dot(r.frame_at(s).basis.x)
					if absf(lat) > 0.35:
						off_axis += 1
						if first == "":
							first = "hit %s %.2f m off the axis at s %.0f" % [hit["collider"].name, lat, s]
			s += 10.0
		check("road '%s': median barrier continuous, on the axis, open at the junctions" % r.id,
			missed == 0 and off_axis == 0 and gap_hits == 0,
			"%d rays, %d missing, %d off the axis, %d gaps blocked %s; %.0f m of barrier, %d U-turn crossovers, road %.0f m" % [rays, missed, off_axis, gap_hits, first, wd.region.road_builder.stats["median_m"], wd.region.crossovers.filter(func(c: Dictionary) -> bool: return c["road"] == r).size(), r.length])
		# every junction on this road has a gap at least the branch width plus both corner radii
		var short := ""
		for jn in wd.region.junctions:
			if jn["main"] != r:
				continue
			var need: float = (jn["branch"] as RoadPath).profile.paved_half_width() * 2.0 + float(jn["radius"]) * 2.0
			var s0: float = jn["s"]
			var lo := 0.0
			while lo < 200.0 and r.row_flags[r.row_at(fposmod(s0 - lo, r.length))] & RoadPath.NO_MEDIAN:
				lo += 2.0
			var hi := 0.0
			while hi < 200.0 and r.row_flags[r.row_at(fposmod(s0 + hi, r.length))] & RoadPath.NO_MEDIAN:
				hi += 2.0
			if lo + hi < need:
				short += "s %.0f: %.0f m < %.0f m; " % [s0, lo + hi, need]
		check("road '%s': median gap at every junction wide enough to turn across" % r.id, short == "", short)


## The truck in the inner lane of the highway: through the tightest corner at 80 km/h and over the
## longest bridge at 70 km/h, then a lane change to the outer lane and back on a straight at
## 80 km/h. It stays on its line with all wheels down and never touches the barrier.
func test_highway_lanes() -> void:
	var hw := wd.region.road("highway")
	var p := hw.profile
	var inner := p.lane_offset(0, 1)
	var outer := p.lane_offset(p.lanes_per_side - 1, 1)
	var k := 0
	for j in hw.corner_radius.size():
		if hw.corner_radius[j] < hw.corner_radius[k]:
			k = j
	var c0 := hw.corner_s[k] - hw.corner_len[k] * 0.5
	var c1 := hw.corner_s[k] + hw.corner_len[k] * 0.5
	var br := RoadBuilder.bridge_ranges(hw)
	var longest := br[0]
	for b in br:
		if b.y - b.x > longest.y - longest.x:
			longest = b
	var cases := [["tightest curve R %.0f m" % hw.corner_radius[k], c0 - 200.0, c1 + 80.0, 80.0],
		["longest bridge (%.0f m)" % (hw.row_s[longest.y] - hw.row_s[longest.x]), hw.row_s[longest.x] - 150.0, hw.row_s[longest.y] + 80.0, 70.0]]
	for cs: Array in cases:
		path_clear()
		path_add_all(lane(hw, cs[1], cs[2], inner, cs[3] / 3.6, "hw"), cs[3] / 3.6, "hw")
		path_finish(false)
		place_running(hw.frame_at(cs[1], inner), cs[3] / 3.6)
		_enable_contacts()
		var res: Dictionary = await drive_path(120.0, cs[3] / 3.6)
		truck.contact_monitor = false
		check("highway inner lane, %s at %.0f km/h: in lane, wheels down, no barrier contact" % [cs[0], cs[3]],
			res["done"] and _drive_ok(res, 0.45, 0.45) and res["lost_contact_ticks"] == 0 and res["body_contacts"] == 0,
			"%s, wheel-off ticks %d, body contacts %d %s, top %.0f km/h" % [_dev_text(res), res["lost_contact_ticks"], res["body_contacts"], res.get("first_contact", ""), res["max_kmh"]])
	# lane change on the straightest 600 m of the highway (no junction, bridge or tunnel)
	var best_s := -1.0
	var best_c := INF
	var s := 100.0
	while s < hw.length - 700.0:
		var c := 0.0
		var bad := false
		for q in range(0, 600, 10):
			var i := hw.row_at(s + q)
			c = maxf(c, absf(hw.row_curv[i]))
			if hw.row_flags[i] & (RoadPath.FLAT | RoadPath.BRIDGE | RoadPath.TUNNEL | RoadPath.NO_MEDIAN):
				bad = true
		if not bad and c < best_c:
			best_c = c
			best_s = s
		s += 50.0
	check("highway: a straight 600 m without junctions found for the lane change", best_s >= 0.0, "s %.0f, curvature %.5f" % [best_s, best_c])
	if best_s < 0.0:
		return
	var v := 80.0 / 3.6
	path_clear()
	path_add_all(lane(hw, best_s, best_s + 150.0, outer, v, "hw"), v, "hw")
	path_add_all(_lane_shift(hw, best_s + 152.0, best_s + 272.0, outer, inner), v, "turn")
	path_add_all(lane(hw, best_s + 274.0, best_s + 350.0, inner, v, "hw"), v, "hw")
	path_add_all(_lane_shift(hw, best_s + 352.0, best_s + 472.0, inner, outer), v, "turn")
	path_add_all(lane(hw, best_s + 474.0, best_s + 600.0, outer, v, "hw"), v, "hw")
	path_finish(false)
	place_running(hw.frame_at(best_s, outer), v)
	_enable_contacts()
	var res: Dictionary = await drive_path(90.0, v)
	truck.contact_monitor = false
	check("highway: lane change outer > inner > outer at 80 km/h, stays on its line, no contact",
		res["done"] and _drive_ok(res, 0.45, 0.6) and res["lost_contact_ticks"] == 0 and res["body_contacts"] == 0 and res["max_roll"] < 6.0,
		"%s, roll max %.1f°, wheel-off ticks %d, body contacts %d" % [_dev_text(res), res["max_roll"], res["lost_contact_ticks"], res["body_contacts"]])


## Points along r from s0 to s1 moving smoothly from lateral lat0 to lat1 (a lane change).
func _lane_shift(r: RoadPath, s0: float, s1: float, lat0: float, lat1: float) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var n := maxi(int(absf(s1 - s0) / 2.0), 1)
	for k in n + 1:
		var t := float(k) / n
		pts.append(r.frame_at(lerpf(s0, s1, t), lerpf(lat0, lat1, smoothstep(0.0, 1.0, t))).origin)
	return pts


# ------------------------------------------------------------------ route progress (minimap)

## The red route shortens as the truck drives it: the truck is moved along two routes (from the
## truck stop to the industrial park, and up the mirador hairpins, where the route passes close to
## itself) 3 m beside the route line, 4 m at a time. The drawn route starts at the truck, never
## grows, drops by about the distance driven (no jumps), matches the distance to go and still ends
## at the destination. Off the route nothing is erased and the route is recomputed; the full map
## draws the same remaining route.
func test_route_progress() -> void:
	var mm := wd.minimap
	var r := wd.region
	var keep_dest := mm.dest_index
	var hair: Dictionary = {}
	for jn in r.junctions:
		if (jn["branch"] as RoadPath).id == "mirador":
			hair = jn
	var hw := r.road("highway")
	var acc := r.road("acceso")
	var cases := [["truck stop > industrial park", 0, acc.frame_at(40.0, acc.profile.drive_lane())]]
	if not hair.is_empty():
		var sj: float = hair["s"]
		cases.append(["highway > viewpoint (hairpins)", 2, hw.frame_at(fposmod(sj - 150.0, hw.length), hw.profile.drive_lane())])
		cases.append(["highway > viewpoint, other direction", 2, hw.frame_at(fposmod(sj + 150.0, hw.length), hw.profile.drive_lane(-1), -1)])
	for cs: Array in cases:
		place(cs[2])
		await _ticks(2)
		mm.dest_index = cs[1]
		mm.update_route()
		mm.update_now()
		print("WORLDTEST: info route %s: %d points, %.0f m, first point %.1f m from the truck" % [cs[0], (mm.route.get("points", PackedVector2Array()) as PackedVector2Array).size(), float(mm.route.get("length", 0.0)),
			mm.remaining_points()[0].distance_to(Vector2(truck.global_position.x, truck.global_position.z)) if mm.remaining_points().size() > 0 else INF])
		var res := await _follow_route(mm)
		check("minimap route %s: shortens as the truck drives (%.1f km, %d steps)" % [cs[0], res["length"] / 1000.0, res["steps"]],
			res["steps"] > 50 and res["grew"] < 0.3 and res["max_drop"] < 4.0 + 3.0 and res["min_drop"] > -0.3 and res["end_drawn"] < res["length"] * 0.1 and res["corner_excess"] <= 0.0,
			"drawn %.0f → %.0f m; per 4 m step: largest drop %.2f m at %s, smallest %.2f m; grew %.2f m; %d sharp corners (%d steps), worst vs the corner bound %+.2f m" % [res["length"], res["end_drawn"], res["max_drop"], res.get("drop_at", ""), res["min_drop"], res["grew"], res["corners"], res["corner_steps"], res["corner_excess"]])
		check("minimap route %s: starts at the truck, ends at the destination, equals the distance to go" % cs[0],
			res["max_start_gap"] < 3.6 and res["max_end_gap"] < 1.0 and res["max_km_err"] < 1.0,
			"start ≤ %.2f m from the truck (at %s), end ≤ %.2f m from the route's end, |drawn − to go| ≤ %.2f m" % [res["max_start_gap"], res.get("gap_at", ""), res["max_end_gap"], res["max_km_err"]])
	# off the route: nothing is erased; the route check recomputes it from the truck
	mm.dest_index = 0
	place(acc.frame_at(40.0, acc.profile.drive_lane()))
	await _ticks(2)
	mm.update_route()
	mm.update_now()
	var drawn0 := _poly_len(mm.remaining_points())
	var fr := acc.frame_at(300.0)
	place(Transform3D(fr.basis, fr.origin + fr.basis.x * 150.0 + Vector3(0, 0.3, 0)))
	await _ticks(2)
	mm.update_now()
	var kept := absf(_poly_len(mm.remaining_points()) - drawn0) < 0.5 and mm.route_off > WorldMinimap.OFF_ROUTE
	mm._check_route()
	var p0 := truck.global_position
	var here: Array = mm.planner.locate(p0)
	var ho := (here[0] as RoadPath).frame_at(float(here[1])).origin
	var rp := mm.remaining_points()
	var restart := rp.size() >= 2 and rp[0].distance_to(Vector2(ho.x, ho.z)) < 30.0 and mm.route_along < 0.5
	check("minimap route: off the route nothing is erased, then it is recomputed from the truck", kept and restart,
		"off by %.0f m, drawn kept %s, recomputed start %.1f m from the truck's road" % [mm.route_off, kept, rp[0].distance_to(Vector2(ho.x, ho.z)) if rp.size() > 0 else INF])
	# the full map draws the same remaining route as the minimap
	place(acc.frame_at(40.0, acc.profile.drive_lane()))
	await _ticks(2)
	mm.update_route()
	var fwd := truck.global_transform.basis.z
	var fr2 := acc.frame_at(140.0, acc.profile.drive_lane())
	place(Transform3D(truck.global_transform.basis, fr2.origin + Vector3(0, 0.05, 0)))
	await _ticks(2)
	mm.update_now()
	var fm := wd.full_map
	var same: bool = fm._route is WorldMinimap._RouteLayer and fm._route.get("map") == mm
	var mini_len := _poly_len(mm.remaining_points())
	fm.open()
	await _frames(5)
	var full_len := _poly_len((fm._route.get("map") as WorldMinimap).remaining_points())
	var to_go := mm.remaining_m
	fm.close()
	await _frames(5)
	check("full map: same route layer as the minimap; the remaining route and distance match",
		same and absf(full_len - to_go) < 1.0 and full_len <= mini_len + 30.0,
		"minimap %.0f m, full map %.0f m, to go %.0f m (forward %s)" % [mini_len, full_len, to_go, fwd])
	mm.dest_index = keep_dest
	place(r.spawn_xf)
	await _ticks(5)
	mm.update_route()


## Moves the truck along mm's route, 3 m to the right of the line, 4 m per step, until 80 m before
## the end; after each step the minimap updates and the drawn route is measured.
func _follow_route(mm: WorldMinimap) -> Dictionary:
	var pts: PackedVector2Array = mm.route.get("points", PackedVector2Array())
	var res := {"steps": 0, "length": _poly_len(mm.remaining_points()), "grew": 0.0, "max_drop": 0.0, "min_drop": INF,
		"max_start_gap": 0.0, "max_end_gap": 0.0, "max_km_err": 0.0, "end_drawn": 0.0}
	if pts.size() < 2:
		return res
	var total: float = mm.route_cum[mm.route_cum.size() - 1]
	# sharp corners of the route line (junction turns): there the truck, 3 m inside the corner, is
	# equally near both legs, so the route may skip up to 2 · 3 · tan(θ/2) at once and the start
	# may sit up to 3 / cos(θ/2) from it; these steps get that geometric bound instead of 4 + 3 m
	var corners: Array = []
	for k in range(1, pts.size() - 1):
		var th := absf((pts[k] - pts[k - 1]).angle_to(pts[k + 1] - pts[k]))
		if th > deg_to_rad(45.0):
			corners.append([mm.route_cum[k], th])
	res["corners"] = corners.size()
	res["corner_steps"] = 0
	res["corner_excess"] = -INF
	var prev := _poly_len(mm.remaining_points())
	var y := truck.global_position.y
	var along := 4.0
	var i := 0
	while along < total - 80.0:
		while i < pts.size() - 2 and mm.route_cum[i + 1] < along:
			i += 1
		var seg := pts[i + 1] - pts[i]
		var dir := seg.normalized() if seg.length() > 1e-4 else Vector2(0, 1)
		var t := clampf((along - mm.route_cum[i]) / maxf(seg.length(), 1e-4), 0.0, 1.0)
		var c := pts[i] + seg * t
		var p2 := c + Vector2(-dir.y, dir.x) * 3.0
		var here: Array = mm.planner.locate(Vector3(c.x, y, c.y))
		y = (here[0] as RoadPath).frame_at(float(here[1])).origin.y
		truck.place(Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.y)), Vector3(p2.x, y + 0.05, p2.y)))
		mm.update_now()
		var rp := mm.remaining_points()
		var now := _poly_len(rp)
		var drop := prev - now
		var gap := rp[0].distance_to(p2)
		var corner_th := -1.0
		for cn: Array in corners:
			if absf(float(cn[0]) - along) < 8.0:
				corner_th = maxf(corner_th, float(cn[1]))
		if corner_th > 0.0:
			res["corner_steps"] += 1
			var allow_drop := 4.0 + 6.0 * tan(corner_th * 0.5) + 0.3
			var allow_gap := 3.0 / cos(corner_th * 0.5) + 0.3
			res["corner_excess"] = maxf(res["corner_excess"], maxf(drop - allow_drop, gap - allow_gap))
			drop = minf(drop, 4.0) # judged by the corner bound above, not by the straight-road one
			gap = minf(gap, 3.0)
		if drop > res["max_drop"]:
			res["drop_at"] = "s %.0f (%.0f, %.0f)" % [along, p2.x, p2.y]
		res["max_drop"] = maxf(res["max_drop"], drop)
		res["min_drop"] = minf(res["min_drop"], drop)
		if drop < 0.0:
			res["grew"] = maxf(res["grew"], -drop)
		if gap > res["max_start_gap"]:
			res["gap_at"] = "s %.0f (%.0f, %.0f)" % [along, p2.x, p2.y]
		res["max_start_gap"] = maxf(res["max_start_gap"], gap)
		res["max_end_gap"] = maxf(res["max_end_gap"], rp[rp.size() - 1].distance_to(pts[pts.size() - 1]))
		res["max_km_err"] = maxf(res["max_km_err"], absf(now - mm.remaining_m))
		prev = now
		res["steps"] += 1
		along += 4.0
		if res["steps"] % 40 == 0:
			await _ticks(1)
	res["end_drawn"] = prev
	return res


static func _poly_len(p: PackedVector2Array) -> float:
	var l := 0.0
	for k in range(1, p.size()):
		l += p[k].distance_to(p[k - 1])
	return l


# ------------------------------------------------------------------ full route

## The region's test routes (RegionDefinition.test_routes): legs along lanes, joined by turns at
## the junctions. A route may start with the lot manoeuvre: out of the parking place, a U-turn
## over the bays and onto the road.
func test_route_drive() -> void:
	var routes: Array = wd.region.def.test_routes(wd.region)
	check("region provides test routes", routes.size() > 0, "%d routes" % routes.size())
	var k := 0
	for legs: Array in routes:
		k += 1
		if OS.has_environment("WT_ROUTE") and str(k) not in OS.get_environment("WT_ROUTE").split(","):
			continue
		var start := build_route(legs)
		var names := PackedStringArray()
		for leg: Array in legs:
			names.append(str(leg[0]))
		var label := "route %d (%s, %.1f km)" % [k, " > ".join(names), path_length() / 1000.0]
		print("WORLDTEST: info %s, %d points" % [label, _path.size()])
		place_running(start)
		await _seconds(1.0)
		truck.handbrake = false
		_enable_contacts()
		var t0 := Time.get_ticks_msec()
		var res: Dictionary = await drive_path(path_length() / 6.0 + 180.0)
		truck.contact_monitor = false
		print("WORLDTEST: info %s driven in %.0f s game time (%.1f s real), top %.0f km/h" % [label, res["time"], (Time.get_ticks_msec() - t0) / 1000.0, res["max_kmh"]])
		check("%s: autopilot completes it" % label, res["done"] and not res["stuck"],
			"done %s, stuck %s, stopped at point %d/%d after %.0f s" % [res["done"], res["stuck"], _idx, _path.size(), res["time"]])
		check("%s: in lane on the roads (<= 0.45 m), on line in turns and roundabouts (<= 1.2 m) and the lot (<= 1.5 m)" % label,
			_drive_ok(res, 0.45, 1.2, 1.5), _dev_text(res))
		check("%s: all wheels down, no body contact, never below the surface, roll < 6°" % label,
			res["lost_contact_ticks"] == 0 and res["body_contacts"] == 0 and res["min_gap"] > -0.3 and res["max_roll"] < 6.0,
			"wheel-off ticks %d %s, body contact ticks %d %s, lowest body-to-ground %.2f m, max roll %.1f°" % [res["lost_contact_ticks"], res.get("first_off", ""), res["body_contacts"], res.get("first_contact", ""), res["min_gap"], res["max_roll"]])


## Builds the autopilot path for a list of legs; returns the start transform.
func build_route(legs: Array) -> Transform3D:
	var reg := wd.region
	path_clear()
	var start := Transform3D()
	var after_lot := false
	var prev: RoadPath = null
	for leg: Array in legs:
		if str(leg[0]) == "lot":
			_lot_uturn(reg.lay_bys[int(leg[1])])
			start = reg.spawn_xf
			after_lot = true
			continue
		var rd := reg.road(str(leg[0]))
		var s0: float = leg[1]
		var s1: float = leg[2]
		if s0 < 0.0:
			s0 = rd.nearest(_path[-1]).x - 2.0 * signf(s1 - rd.nearest(_path[-1]).x)
		var dir := 1 if s1 > s0 else -1
		var lat := rd.profile.drive_lane(dir)
		var tag := "hw" if rd.profile.design_speed > 80.0 else "sec"
		if not rd.auto_signs:
			tag = "rb"
		var v := (80.0 if tag == "hw" else 55.0) / 3.6
		var pts := lane(rd, s0, s1, lat, v, tag)
		if _path.is_empty():
			path_add_all(pts, v, tag)
			start = rd.frame_at(s0, lat, dir)
		elif after_lot:
			path_add_all(pts, v, tag, 0, 30.0)
		else:
			var small := not rd.auto_signs or (prev != null and not prev.auto_signs)
			path_join(pts, 12.0 if small else 20.0, 5.0, "turn", v, tag)
		after_lot = false
		prev = rd
	path_finish(true)
	return start


## Out of the parking place (spawn), a U-turn over the bays, back to the entrance and across into
## the far lane (the lot is on the road's right, the truck leaves towards -s).
func _lot_uturn(lb: Dictionary) -> void:
	var reg := wd.region
	var rd: RoadPath = lb["road"]
	var lws := rd.profile.drive_lane()
	var phw := rd.profile.paved_half_width()
	var vl := 12.0 / 3.6
	var u_lane := -phw - lws
	var lot_pts := PackedVector3Array()
	for k in 9:
		lot_pts.append(reg.lay_by_point(lb, 62.0, 30.0 + k * 2.0))
	for k in range(1, 25):
		var a := PI * k / 24.0
		lot_pts.append(reg.lay_by_point(lb, 78.0 - 16.0 * cos(a), 48.0 + 16.0 * sin(a)))
	var v := 46.0
	while v > 22.0:
		lot_pts.append(reg.lay_by_point(lb, 94.0, v))
		v -= 2.0
	for k in range(0, 13):
		var a := PI * 0.5 * k / 12.0
		lot_pts.append(reg.lay_by_point(lb, 78.0 + 16.0 * cos(a), 22.0 - 16.0 * sin(a)))
	var u := 76.0
	var r2 := 14.0
	var cu := u_lane + r2
	while u > cu:
		lot_pts.append(reg.lay_by_point(lb, u, 6.0))
		u -= 2.0
	for k in range(0, 13):
		var a := PI * 0.5 * k / 12.0
		lot_pts.append(reg.lay_by_point(lb, cu - r2 * sin(a), 6.0 - r2 + r2 * cos(a)))
	path_add_all(lot_pts, vl, "lot")


# ------------------------------------------------------------------ network

## Every road is reachable from the highway through junctions; the test routes drive (almost) all of it.
func test_network() -> void:
	var reg := wd.region
	var adj := {}
	for r in reg.roads:
		adj[r.id] = []
	for j in reg.junctions:
		var a: RoadPath = j["main"]
		var b: RoadPath = j["branch"]
		adj[a.id].append(b.id)
		adj[b.id].append(a.id)
	var seen := {"highway": true}
	var todo: Array = ["highway"]
	while not todo.is_empty():
		var c: String = todo.pop_back()
		for nb: String in adj[c]:
			if nb not in seen:
				seen[nb] = true
				todo.append(nb)
	var missing := PackedStringArray()
	for r in reg.roads:
		if r.id not in seen:
			missing.append(r.id)
	check("road network: every road connected to the highway (%d roads, %d junctions)" % [reg.roads.size(), reg.junctions.size()],
		missing.is_empty(), "unreachable: %s" % ", ".join(missing))
	# coverage of the test routes
	var cover := {}
	for legs: Array in reg.def.test_routes(reg):
		for leg: Array in legs:
			if str(leg[0]) == "lot":
				continue
			var rd := reg.road(str(leg[0]))
			var s0: float = leg[1]
			var s1: float = leg[2]
			if s0 < 0.0:
				s0 = float(reg.lay_bys[0]["s0"]) if rd == reg.lay_bys[0]["road"] else 0.0
			cover[rd.id] = cover.get(rd.id, 0.0) + absf(s1 - s0)
	var parts := PackedStringArray()
	var ok := true
	for r in reg.roads:
		var f := minf(cover.get(r.id, 0.0) / r.length, 9.99)
		parts.append("%s %.0f%%" % [r.id, f * 100.0])
		if f < (0.45 if not r.auto_signs else 0.9):
			ok = false
	check("road network: the test routes drive every road (roundabouts: half a lap)", ok, ", ".join(parts))


## Lateral offsets of the centres of every lane of a road, both directions.
func _all_lanes(r: RoadPath) -> Array[float]:
	var out: Array[float] = []
	for dir: int in [1, -1]:
		for k in r.profile.lanes_per_side:
			out.append(r.profile.lane_offset(k, dir))
	return out


## Nothing stands in any lane: rays along every lane at 1.2 m and 3.6 m above the road hit no
## collider (terrain, buildings, signs, guardrails, tunnel walls).
func test_lanes_clear() -> void:
	await _ticks(1)
	var space := truck.get_world_3d().direct_space_state
	for r in wd.region.roads:
		var hits := 0
		var first := ""
		var rays := 0
		for lat in _all_lanes(r):
			var s := 2.0
			while s < r.length - 6.0:
				for h: float in [1.2, 3.6]:
					var a := r.frame_at(s, lat)
					var b := r.frame_at(s + 4.0, lat)
					var q := PhysicsRayQueryParameters3D.create(a.origin + a.basis.y * h, b.origin + b.basis.y * h, 3)
					q.exclude = [truck.get_rid()]
					var hit := space.intersect_ray(q)
					rays += 1
					if hit:
						hits += 1
						if first == "":
							first = "s %.0f lat %.1f h %.1f: %s" % [s, lat, h, hit["collider"].name]
				s += 4.0
		check("road '%s': nothing in the lanes up to 3.6 m" % r.id, hits == 0, "%d rays, %d hits %s" % [rays, hits, first])


## Tunnel mouths are open: rays along both lanes from 40 m outside to 40 m inside each portal at
## 1, 2.5 and 4.5 m above the road hit nothing; inside, the ground under the truck is the road.
func test_tunnel_portals() -> void:
	await _ticks(1)
	var space := truck.get_world_3d().direct_space_state
	var count := 0
	var blocked := 0
	var first := ""
	for r in wd.region.roads:
		for rng in RoadBuilder.tunnel_ranges(r):
			count += 1
			for end in 2:
				var sp := r.row_s[rng.x] if end == 0 else r.row_s[rng.y]
				var inward := 1.0 if end == 0 else -1.0
				for lat: float in _all_lanes(r):
					for h: float in [1.0, 2.5, 4.5]:
						var s := sp - inward * 40.0
						while (s - sp) * inward < 40.0:
							var a := r.frame_at(s, lat)
							var b := r.frame_at(s + inward * 4.0, lat)
							var q := PhysicsRayQueryParameters3D.create(a.origin + Vector3.UP * h, b.origin + Vector3.UP * h, 3)
							q.exclude = [truck.get_rid()]
							var hit := space.intersect_ray(q)
							if hit:
								blocked += 1
								if first == "":
									first = "%s s %.0f lat %.1f h %.1f: %s" % [r.id, s, lat, h, hit["collider"].name]
							s += inward * 4.0
	check("tunnels: %d tunnels, both portals open along every lane (1 / 2.5 / 4.5 m)" % count, blocked == 0, "%d blocked rays %s" % [blocked, first])


## The baked natural layers (data/regions/<id>_natural.res) match the region's functions.
func test_natural_cache() -> void:
	var t := wd.region.terrain
	var def := wd.region.def
	if not t.from_cache:
		check("terrain: baked natural layers in use", false, "not found or not matching the grid: run tools/bake_region.gd")
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var worst := 0.0
	var worst_f := 0.0
	for k in 3000:
		var i := rng.randi_range(0, t.n - 1)
		var jj := rng.randi_range(0, t.n - 1)
		var p := t.vertex_pos(i, jj)
		var idx := jj * t.n + i
		worst = maxf(worst, absf(t.natural[idx] - def.natural_height(p.x, p.y)))
		worst_f = maxf(worst_f, absf(t.forest[idx] - def.forest_density(p.x, p.y)))
		worst_f = maxf(worst_f, absf(t.wet[idx] - def.wetness(p.x, p.y)))
		worst_f = maxf(worst_f, absf(t.field[idx] - def.field(p.x, p.y)))
	check("terrain: baked natural layers match the region (3000 vertices)", worst < 0.01 and worst_f < 0.001,
		"max height difference %.4f m, max layer difference %.4f" % [worst, worst_f])


func _steepest_secondary() -> RoadPath:
	var best: RoadPath = null
	var g := -1.0
	for r in wd.region.roads:
		if r.id == "highway" or not is_nan(r.level):
			continue
		var i := _steepest(r)
		if absf(r.row_tan[i].y) > g:
			g = absf(r.row_tan[i].y)
			best = r
	return best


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


# ------------------------------------------------------------------ minimap edge, full map

## Feathered edge: an alpha mask (opaque inside, fading over the outer FEATHER of the radius), no
## blur of the map, no frame; the minimap keeps its circle, size and place.
func test_minimap_edge() -> void:
	var mm := wd.minimap
	# the texture is radial from the centre to the rim: its gradient offset is the share of the radius
	var tex := WorldMinimap._CircleMask.feather_texture()
	var a := func(rr: float) -> float:
		return tex.gradient.sample(rr).a
	var inner: float = a.call(0.0)
	var at80: float = a.call(0.8)
	var at94: float = a.call(0.94)
	var at99: float = a.call(0.995)
	var mono := true
	var prev := 2.0
	for i in 41:
		var v: float = a.call(i / 40.0)
		mono = mono and v <= prev + 0.02
		prev = v
	var mask := mm._mask
	var no_blur := mask.material == null and mm._content.material == null and mask.clip_children == CanvasItem.CLIP_CHILDREN_ONLY
	var u := UiLayout.unit(mm.get_viewport_rect().size)
	var same := absf(mm.size.x - roundf(WorldMinimap.BASE_SIZE * u)) < 0.5 and is_equal_approx(mm.size.x, mm.size.y)
	var badge_in := Rect2(Vector2.ZERO, mm.size).grow(-1.0).has_point(mm.map_badge_pos() + Vector2(1, 1) * WorldMinimap.MAP_BADGE_R * u) \
		and mm.map_badge_pos().distance_to(mm.size * 0.5) < mm.size.x * 0.5
	check("minimap edge: feathered alpha mask (opaque inside, fades to 0 at the rim), no blur, same circle and size; map badge inside",
		inner > 0.99 and at80 > 0.99 and at94 > 0.2 and at94 < 0.9 and at99 < 0.1 and mono and no_blur and same and badge_in,
		"alpha centre %.2f, 0.80 r %.2f, 0.94 r %.2f, 0.995 r %.2f; size %.0f px" % [inner, at80, at94, at99, mm.size.x])


func _touch_ev(idx: int, pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = pos
	e.pressed = pressed
	return e


func _drag_ev(idx: int, pos: Vector2) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = pos
	return e


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func test_full_map() -> void:
	var mm := wd.minimap
	var fm := wd.full_map
	var r := wd.region
	# open from the minimap's badge while driving at 50 km/h: the game pauses and the truck is held
	place_running(r.spawn_xf, 50.0 / 3.6)
	await _seconds(0.5)
	var p0 := truck.global_position
	var v0 := truck.linear_velocity
	mm._gui_input(_touch_ev(0, mm.map_badge_pos(), true))
	mm._gui_input(_touch_ev(0, mm.map_badge_pos(), false))
	await _frames(20)
	var held := truck.global_position.distance_to(p0) < 0.01 and get_tree().paused and fm.is_open and fm.visible
	check("full map: the badge opens it; the game pauses and the truck is held (moved %.3f m)" % truck.global_position.distance_to(p0), held, "")
	# drawn from the region's data: the minimap's map layers (terrain texture, every road), not a picture
	var real := fm._content is WorldMinimap._MapContent and (fm._content as WorldMinimap._MapContent).map == mm and fm._route is WorldMinimap._RouteLayer
	var kinds := {}
	var far := []
	for pl: Dictionary in mm.places():
		kinds[pl["kind"]] = true
		var p2: Vector2 = pl["pos"]
		var here: Array = mm.planner.locate(Vector3(p2.x, r.ground(p2.x, p2.y), p2.y))
		var o := (here[0] as RoadPath).frame_at(float(here[1])).origin
		if Vector2(o.x, o.z).distance_to(p2) > 250.0:
			far.append("%s %.0f m" % [pl["name"], Vector2(o.x, o.z).distance_to(p2)])
	var all_kinds := kinds.has("fuel") and kinds.has("rest") and kinds.has("town") and kinds.has("industrial") and kinds.has("viewpoint")
	check("full map: real map layers; places from the region (fuel, rest areas, town, industrial, viewpoint), each by its road",
		real and all_kinds and far.is_empty(), "kinds %s; far from a road: %s" % [kinds.keys(), far])
	# the truck at the centre, north up; route from the truck to the destination
	fm.centre_on_truck()
	var tp := fm.world_to_screen(Vector2(p0.x, p0.z))
	var mid := fm._clip.size * 0.5
	var pts: PackedVector2Array = mm.route.get("points", PackedVector2Array())
	var here: Array = mm.planner.locate(p0)
	var ho := (here[0] as RoadPath).frame_at(float(here[1])).origin
	var start_gap := pts[0].distance_to(Vector2(ho.x, ho.z)) if pts.size() > 0 else INF
	var end_gap := pts[pts.size() - 1].distance_to(mm.destination_point()) if pts.size() > 0 else INF
	var route_ok := pts.size() >= 2 and start_gap < 30.0 and end_gap < 30.0
	var north := fm.world_to_screen(Vector2(p0.x, p0.z - 100.0)) - tp
	check("full map: truck centred, north up; route from the truck's road to the destination",
		tp.distance_to(mid) < 0.5 and absf(north.x) < 0.01 and north.y < 0.0 and route_ok,
		"truck at %s (centre %s), north %s, route %d points, start %.1f m, end %.1f m" % [tp, mid, north, pts.size(), start_gap, end_gap])
	# zoom (+ / − buttons and pinch) keeps the point under the fingers; pan by dragging
	var z0 := fm.zoom
	var at := mid + Vector2(120, -40)
	var w_at := fm.screen_to_world(at)
	fm.zoom_by(1.6, at)
	var zoom_ok := absf(fm.zoom / z0 - 1.6) < 0.01 and fm.world_to_screen(w_at).distance_to(at) < 0.5
	fm._zout.pressed.emit()
	var zout_ok := absf(fm.zoom / z0 - 1.0) < 0.01
	var off := fm._clip.position
	var a := mid + Vector2(-60, 0)
	var b := mid + Vector2(60, 0)
	var zp := fm.zoom
	fm._gui_input(_touch_ev(0, a + off, true))
	fm._gui_input(_touch_ev(1, b + off, true))
	for i in 5:
		fm._gui_input(_drag_ev(1, b + Vector2(24.0 * (i + 1), 0) + off))
	fm._gui_input(_touch_ev(1, b + Vector2(120, 0) + off, false))
	fm._gui_input(_touch_ev(0, a + off, false))
	var pinch_ok := absf(fm.zoom / zp - 2.0) < 0.02
	var w_c := fm.screen_to_world(mid)
	fm._gui_input(_touch_ev(0, mid + off, true))
	for i in 5:
		fm._gui_input(_drag_ev(0, mid + Vector2(20.0 * (i + 1), 10.0 * (i + 1)) + off))
	fm._gui_input(_touch_ev(0, mid + Vector2(100, 50) + off, false))
	var pan_ok := fm.world_to_screen(w_c).distance_to(mid + Vector2(100, 50)) < 0.5
	check("full map: zoom (buttons, pinch ×2) around the fingers; one-finger drag pans",
		zoom_ok and zout_ok and pinch_ok and pan_ok, "zoom ×%.2f, out ×%.2f, pinch ×%.2f, pan %s" % [1.6, fm.zoom / z0, fm.zoom / zp, pan_ok])
	# tap a place that is a destination: the route goes there
	var target := -1
	var tpos := Vector2.ZERO
	for pl: Dictionary in mm.places():
		if int(pl["destination"]) >= 0 and int(pl["destination"]) != mm.dest_index:
			target = int(pl["destination"])
			tpos = pl["pos"]
			break
	var routed := false
	if target >= 0:
		fm.centre = tpos
		fm._apply(false)
		var sp := fm.world_to_screen(tpos)
		fm._gui_input(_touch_ev(0, sp + off, true))
		fm._gui_input(_touch_ev(0, sp + off, false))
		var rp: PackedVector2Array = mm.route.get("points", PackedVector2Array())
		routed = mm.dest_index == target and rp.size() >= 2 and rp[rp.size() - 1].distance_to(mm.destination_point()) < 30.0
	check("full map: tapping a place routes there", routed, "destination %d (%s)" % [mm.dest_index, mm.destination().get("name", "")])
	await shot_if(fm)
	# close: the ✕ button resumes the game; the back button closes it without leaving a menu open
	fm._close.pressed.emit()
	await _frames(3)
	var closed := not fm.is_open and not fm.visible and not get_tree().paused
	await _seconds(0.3)
	var moving := truck.global_position.distance_to(p0) > 1.0
	mm._gui_input(_touch_ev(0, mm.map_badge_pos(), true))
	mm._gui_input(_touch_ev(0, mm.map_badge_pos(), false))
	await _frames(2)
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(4)
	var menu_open: bool = main.get("menu").visible
	check("full map: ✕ closes and the truck drives on; Android back closes it with no menu left open",
		closed and moving and not fm.is_open and not get_tree().paused and not menu_open, "moving %s, menu %s" % [moving, menu_open])
	if get_tree().paused:
		main.call("close_menu")
	place(r.spawn_xf)
	await _seconds(0.5)


## Full-map screenshots (only when --worldshots is running; the check run has no images).
var fullmap_shot_dir := ""


func shot_if(fm: WorldFullMap) -> void:
	if fullmap_shot_dir == "":
		return
	await shot(fullmap_shot_dir, "fm02_full_map_zoomed.jpg")
	fm.zoom = fm._fit_zoom() * 1.05
	fm.centre = fm.bounds().get_center()
	fm._apply(true)
	await shot(fullmap_shot_dir, "fm01_full_map_region.jpg")


## The minimap at the truck stop and on the highway: the whole screen, and the minimap alone
## (cropped, 2× enlarged) at each zoom level and in north-up mode.
func minimap_shots(dir: String) -> void:
	var mm := wd.minimap
	var r := wd.region
	var hw := r.road("highway")
	var keep := [mm.zoom, mm.heading_up]
	var spots := [["m01", r.spawn_xf], ["m02", hw.frame_at(hw.length * 0.22, hw.profile.drive_lane())]]
	for sp: Array in spots:
		place(sp[1])
		await _seconds(2.0)
		mm.update_route()
		for z in WorldMinimap.ZOOMS.size():
			mm.zoom = z
			mm.heading_up = true
			mm._content.redraw_all()
			mm.update_now()
			if z == 1:
				await shot(dir, "%s_minimap_zoom%d.jpg" % [sp[0], z])
			await _crop_minimap(dir, "%s_minimap_crop_zoom%d.png" % [sp[0], z])
		mm.heading_up = false
		mm.update_now()
		await _crop_minimap(dir, "%s_minimap_crop_north_up.png" % sp[0])
	mm.zoom = keep[0]
	mm.heading_up = keep[1]
	mm._content.redraw_all()
	mm.update_now()


func _crop_minimap(dir: String, file: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var mm := wd.minimap
	var img := get_viewport().get_texture().get_image()
	var rc := Rect2i(mm.get_global_rect().grow(4.0))
	rc = rc.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var crop := img.get_region(rc)
	crop.resize(crop.get_width() * 2, crop.get_height() * 2, Image.INTERPOLATE_LANCZOS)
	crop.save_png(dir.path_join(file))
	print("WORLDTEST: shot %s (minimap %s)" % [file, mm.get_global_rect()])


## Primitives per frame with each world layer hidden in turn (and the sun's shadows off).
func breakdown() -> void:
	var r := wd.region
	var layers := {"terrain": r._terrain_node, "roads": r._roads_node, "structures": r._structures_node, "vegetation": r._vegetation_node}
	var base := await _prims()
	var parts := PackedStringArray(["all %d" % base])
	for k: String in layers:
		var nd: Node3D = layers[k]
		nd.visible = false
		parts.append("%s %d" % [k, base - await _prims()])
		nd.visible = true
	var sun: DirectionalLight3D = main.get_node("Sun")
	sun.shadow_enabled = false
	parts.append("sun shadows %d" % [base - await _prims()])
	sun.shadow_enabled = true
	# vegetation by group: node names start with the kind (far_*, grass_*, conifer_a_* ...)
	var groups := {}
	for c in r._vegetation_node.get_children():
		var nm := str(c.name)
		var g := "far" if nm.begins_with("far_") else ("grass" if nm.begins_with("grass_") else nm.substr(0, nm.rfind("_", nm.rfind("_") - 1)))
		if g not in groups:
			groups[g] = []
		groups[g].append(c)
	for g: String in groups:
		for c: Node3D in groups[g]:
			c.visible = false
		parts.append("veg.%s %d" % [g, base - await _prims()])
		for c: Node3D in groups[g]:
			c.visible = true
	# tree shadows only
	for c in r._vegetation_node.get_children():
		(c as GeometryInstance3D).set_meta("cs", (c as GeometryInstance3D).cast_shadow)
		(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parts.append("tree shadows %d" % [base - await _prims()])
	for c in r._vegetation_node.get_children():
		(c as GeometryInstance3D).cast_shadow = (c as GeometryInstance3D).get_meta("cs")
	print("WORLDTEST: primitives breakdown ", ", ".join(parts))


func _prims() -> int:
	for i in 3:
		await RenderingServer.frame_post_draw
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)


## Spawn, the region's spots (RegionDefinition.shot_spots: [file, road, s, lateral, dir]), a cabin
## view, night and sunset, and top-down overviews.
func take_shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	if "--breakdownonly" in OS.get_cmdline_user_args():
		# development: the render cost breakdown at the region's first shot spot only
		var sp: Array = wd.region.def.call("shot_spots", wd.region)[0]
		place(wd.region.road(str(sp[1])).frame_at(float(sp[2]), float(sp[3]), int(sp[4])))
		await _seconds(2.5)
		await breakdown()
		return
	if "--dustshots" in OS.get_cmdline_user_args():
		await dust_shots(dir)
		return
	if "--bridgeshots" in OS.get_cmdline_user_args():
		await bridge_shots(dir)
		return
	await minimap_shots(dir)
	# full map: opened from the badge, zoomed in, then the whole region
	fullmap_shot_dir = dir
	await test_full_map()
	fullmap_shot_dir = ""
	if "--minimaponly" in OS.get_cmdline_user_args():
		return
	var r := wd.region
	var spots := [["w01_spawn_truck_stop.jpg", r.spawn_xf]]
	if r.def.has_method("shot_spots"):
		for sp: Array in r.def.call("shot_spots", r):
			var rd := r.road(str(sp[1]))
			spots.append([sp[0], rd.frame_at(float(sp[2]), float(sp[3]), int(sp[4]))])
	var first_road := true
	for sp in spots:
		var xf: Transform3D = sp[1]
		place(Transform3D(xf.basis, xf.origin + Vector3(0, 0.05, 0)))
		await _seconds(2.5)
		await shot(dir, sp[0])
		if first_road and sp[0] != "w01_spawn_truck_stop.jpg":
			first_road = false
			await breakdown()
	# cabin view on the highway
	var hw := r.road("highway")
	var lw := hw.profile.drive_lane()
	place(hw.frame_at(hw.length * 0.3, lw))
	main.camera.set_mode(DrivingCamera.Mode.CABIN)
	await _seconds(2.0)
	await shot(dir, "w20_cabin_view.jpg")
	main.camera.set_mode(DrivingCamera.Mode.CHASE)
	# night at the truck stop, sunset on the highway
	wd.tod.hour = 21.5
	wd.tod.apply()
	place(r.spawn_xf)
	await _seconds(2.0)
	await shot(dir, "w21_night_truck_stop.jpg")
	wd.tod.hour = 17.5 # low sun, before dusk
	wd.tod.apply()
	place(hw.frame_at(hw.length * 0.36, lw)) # open country, west of the tunnels
	await _seconds(2.0)
	await shot(dir, "w22_sunset.jpg")
	wd.tod.hour = 10.0
	wd.tod.apply()
	# overviews: straight down over the whole region, and an oblique view from the south
	var cam := Camera3D.new()
	cam.far = 12000.0
	main.add_child(cam)
	wd.tod.env.fog_enabled = false # the overview is kilometres away: fog would hide everything
	var half := r.terrain.size * 0.5
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = r.terrain.size * 0.62
	cam.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 3000, 0))
	cam.current = true
	await _ticks(10)
	await shot(dir, "w30_top_down.jpg")
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 55.0
	cam.global_transform = Transform3D(Basis(), Vector3(0, half * 0.9, half * 1.25)).looking_at(Vector3(0, 0, -half * 0.1), Vector3.UP)
	await _ticks(10)
	await shot(dir, "w31_overview.jpg")
	wd.tod.env.fog_enabled = true
	cam.queue_free()
	main.camera.current = true


## Dust behind the truck: on dry dirt at 50 km/h, full throttle from rest, and on the gravel verge.
func dust_shots(dir: String) -> void:
	var sites := _edge_sites(1)
	if sites.is_empty():
		return
	var rd: RoadPath = sites[0][0]
	var i: int = sites[0][1]
	var sgn: int = sites[0][2]
	var w := rd.profile.paved_half_width()
	var s0 := rd.row_s[i] - 40.0
	var off := rd.frame_at(s0, sgn * (w + rd.profile.verge_width + RoadBuilder.BATTER_MAX + 4.0))
	off.origin.y = _ground_y(off.origin) + 0.05
	var gravel := rd.frame_at(s0, sgn * (w + 2.6))
	main.camera.set_mode(DrivingCamera.Mode.CHASE)
	for c: Array in [["d01_dust_dirt_50kmh.jpg", off, 50.0, 3.0], ["d02_dust_full_throttle.jpg", off, -1.0, 2.5],
			["d03_dust_gravel_verge_50kmh.jpg", gravel, 50.0, 3.0]]:
		var xf: Transform3D = c[1]
		var kmh: float = c[2]
		place_running(xf, maxf(kmh, 0.0) / 3.6)
		truck.handbrake = false
		main.camera.reset_physics_interpolation()
		var t := 0.0
		var dt := 1.0 / Engine.physics_ticks_per_second
		_int = 0.0
		while t < float(c[3]):
			if kmh < 0.0:
				truck.throttle_input = 1.0
			else:
				hold_speed(kmh / 3.6, dt)
			truck.steer_input = 0.0
			await get_tree().physics_frame
			t += dt
		await shot(dir, str(c[0]))
		if kmh > 40.0:
			# the same from the side (the dashboard covers the ground right behind the truck)
			var cam := Camera3D.new()
			main.add_child(cam)
			var side := truck.global_transform.basis.x
			var eye := truck.global_position + side * 13.0 - truck.global_transform.basis.z * 6.0
			eye.y = _ground_y(eye) + 2.2
			cam.global_transform = Transform3D(Basis(), eye).looking_at(truck.global_position - truck.global_transform.basis.z * 4.0, Vector3.UP)
			cam.current = true
			for q in 6:
				hold_speed(kmh / 3.6, dt)
				await get_tree().physics_frame
			await shot(dir, str(c[0]).replace(".jpg", "_side.jpg"))
			cam.queue_free()
			main.camera.current = true
		truck.throttle_input = 0.0


## Side views of every bridge from the valley floor: the trees beside and below each deck.
func bridge_shots(dir: String) -> void:
	var r := wd.region
	var cam := Camera3D.new()
	cam.far = 1500.0
	cam.fov = 60.0
	main.add_child(cam)
	var n := 0
	for rd in r.roads:
		for rng in RoadBuilder.bridge_ranges(rd):
			n += 1
			var mid := (rng.x + rng.y) / 2
			var p := rd.row_pos[mid]
			var side := Vector3(-rd.row_tan[mid].z, 0, rd.row_tan[mid].x).normalized()
			var span := rd.row_s[rng.y] - rd.row_s[rng.x]
			var eye := p + side * clampf(span * 0.45, 30.0, 70.0)
			eye.y = maxf(r.terrain.height_at(eye.x, eye.z) + 2.0, p.y - 14.0)
			place(rd.frame_at(rd.row_s[rng.x] - 120.0 if rd.row_s[rng.x] > 150.0 else rd.row_s[rng.y] + 120.0))
			cam.global_transform = Transform3D(Basis(), eye).looking_at(p - Vector3(0, 3.0, 0), Vector3.UP)
			cam.current = true
			await _seconds(1.0)
			await shot(dir, "b%02d_%s_%d.jpg" % [n, rd.id, roundi(rd.row_s[rng.x])])
	# road edges on embankments where the verge used to end in a ledge (up to 1.4 m): the verge,
	# its batter and the ground, seen along the road from beside it
	for e: Array in [["highway", 950.0, 1], ["highway", 90.0, -1], ["highway", 3240.0, -1]]:
		var rd := r.road(str(e[0]))
		var i := rd.row_at(float(e[1]))
		var sd: int = e[2]
		var w := rd.profile.paved_half_width()
		var foot := rd.row_point(i, sd * (w + 9.0))
		var eye := rd.row_point(mini(i + 14, rd.rows() - 1), sd * (w + 16.0))
		eye.y = maxf(r.terrain.height_at(eye.x, eye.z), rd.row_pos[i].y - 1.0) + 1.6
		place(rd.frame_at(maxf(float(e[1]) - 150.0, 10.0)))
		cam.global_transform = Transform3D(Basis(), eye).looking_at(foot, Vector3.UP)
		cam.current = true
		await _seconds(1.0)
		await shot(dir, "e_%s_%d.jpg" % [rd.id, roundi(float(e[1]))])
	cam.queue_free()
	main.camera.current = true


func _max_grade_text(r: RoadPath) -> String:
	var i := _steepest(r)
	return "%s max grade %.1f %% at s %.0f" % [r.id, absf(r.row_tan[i].y) * 100.0, r.row_s[i]]


# ------------------------------------------------------------------ rollover

## Mechanical energy (J): kinetic (linear + rotational) + potential of the centre of mass.
var _last_e := 0.0


func energy() -> float:
	var v := truck.linear_velocity
	var w := truck.angular_velocity
	var wl := truck.global_transform.basis.inverse() * w # body frame: inertia is diagonal there
	var i := truck.inertia
	var rot := 0.5 * (i.x * wl.x * wl.x + i.y * wl.y * wl.y + i.z * wl.z * wl.z)
	var com := truck.global_transform * truck.center_of_mass
	return 0.5 * truck.mass * v.length_squared() + rot + truck.mass * 9.8 * com.y


## Let the truck fall / tumble from `xf` with the given velocities and watch it for `secs`.
func rollover_run(xf: Transform3D, lin: Vector3, ang: Vector3, secs := 10.0, brake := 1.0, brake_delay := 0.0) -> Dictionary:
	truck.place(xf)
	truck.linear_velocity = lin
	truck.angular_velocity = ang
	truck.handbrake = false
	truck.drivetrain.set_selector("N", 0.0)
	truck.brake_input = brake # a driver stamps on the brake (wheels still on the ground stop rolling)
	var dt := 1.0 / Engine.physics_ticks_per_second
	var e0 := energy()
	var res := {"bounces": 0, "energy_gain": 0.0, "max_w_after": 0.0, "settle_t": -1.0, "final_up_y": 0.0,
		"max_wheel_load_tipped": 0.0, "min_gap": INF, "moved": 0.0, "hit_barrier": false}
	var p0 := truck.global_position
	var contact_seen := false
	var rising := false
	var air := 0.0
	var takeoff := 0.0
	truck.contact_monitor = true
	truck.max_contacts_reported = 8
	var e_min := e0
	var t := 0.0
	var still := 0.0
	var space := truck.get_world_3d().direct_space_state
	while t < secs:
		await get_tree().physics_frame
		t += dt
		var e := energy()
		var any_wheel := false
		for w in truck.wheels:
			any_wheel = any_wheel or w.contact
		# energy may only go down while the body alone touches the ground (with wheels down,
		# the springs store and return energy that this sum does not count)
		if any_wheel:
			e_min = e
		else:
			e_min = minf(e_min, e)
			res["energy_gain"] = maxf(res["energy_gain"], (e - e_min) / truck.mass)
		var com_y := (truck.global_transform * truck.center_of_mass).y
		var vy := truck.linear_velocity.y
		if truck.get_contact_count() > 0 or any_wheel:
			contact_seen = true
			air = 0.0
		elif contact_seen:
			# airborne after having touched the ground: a bounce if the centre of mass rises
			# more than 0.25 m above where it left the ground (a tripped truck may lift a little)
			if air == 0.0:
				takeoff = com_y
			air += dt
			if com_y > takeoff + 0.25 and not rising:
				res["bounces"] += 1
				rising = true
		if rising and (vy < 0.0 or truck.get_contact_count() > 0):
			rising = false
		if not res["hit_barrier"]:
			for b in truck.get_colliding_bodies():
				if b is CollisionObject3D and (b as CollisionObject3D).collision_layer & 2:
					res["hit_barrier"] = true
		if brake_delay > 0.0 and t >= brake_delay:
			truck.brake_input = 1.0
		if OS.has_environment("RO_TRACE") and int(t / dt) % 6 == 0:
			print("ROTRACE t %.1f up.y %.2f com.y %.2f v %.2f w %.2f wheels %d" % [t, truck.global_transform.basis.y.y, com_y, truck.linear_velocity.length(), truck.angular_velocity.length(), int(any_wheel)])
		if contact_seen:
			res["max_w_after"] = maxf(res["max_w_after"], truck.angular_velocity.length())
		var up_y := truck.global_transform.basis.y.y
		if up_y < 0.5:
			for w in truck.wheels:
				res["max_wheel_load_tipped"] = maxf(res["max_wheel_load_tipped"], w.load_n)
		if truck.linear_velocity.length() < 0.15 and truck.angular_velocity.length() < 0.08:
			still += dt
			if still > 1.0 and res["settle_t"] < 0.0:
				res["settle_t"] = t - 1.0
		else:
			still = 0.0
			res["settle_t"] = -1.0
	truck.brake_input = 0.0
	truck.contact_monitor = false
	var hit := _ray_down(space, truck.global_transform * truck.center_of_mass, 1.0, 20.0)
	res["min_gap"] = (truck.global_transform * truck.center_of_mass).y - hit["position"].y if hit else -99.0
	res["final_up_y"] = truck.global_transform.basis.y.y
	res["moved"] = truck.global_position.distance_to(p0)
	return res


func _roll_text(r: Dictionary) -> String:
	return "settled at %.1f s, bounces %d, energy gain %.2f J/kg, max spin after impact %.2f rad/s, final up.y %.2f, CoM above ground %.2f m, moved %.1f m, wheel load while tipped %.0f N" % [
		r["settle_t"], r["bounces"], r["energy_gain"], r["max_w_after"], r["final_up_y"], r["min_gap"], r["moved"], r["max_wheel_load_tipped"]]


func _rolled(base: Transform3D, roll: float, lift: float) -> Transform3D:
	var b := base.basis * Basis(Vector3(0, 0, 1), roll)
	return Transform3D(b, base.origin + Vector3(0, lift, 0))


## Highway row index with a continuous guardrail on side +1 (found with rays on layer 2), or -1.
func _guardrail_row(hw: RoadPath) -> int:
	var space := truck.get_world_3d().direct_space_state
	var phw := hw.profile.paved_half_width()
	var run := 0
	for i in range(20, hw.rows() - 20):
		if absf(hw.row_curv[i]) > 1.0 / 800.0 or hw.row_flags[i] & RoadPath.BRIDGE:
			run = 0
			continue
		var a := hw.row_point(i, phw - 0.5) + Vector3(0, 0.6, 0)
		var b := hw.row_point(i, phw + 2.5) + Vector3(0, 0.6, 0)
		var q := PhysicsRayQueryParameters3D.create(a, b, 2)
		q.exclude = [truck.get_rid()]
		if space.intersect_ray(q):
			run += 1
			if run == 30:
				return i - 15
		else:
			run = 0
	return -1


## Highway row on a 1.2–2.4 m embankment (side +1) without a guardrail, or -1.
func _embankment_row(hw: RoadPath) -> int:
	var space := truck.get_world_3d().direct_space_state
	var phw := hw.profile.paved_half_width()
	var ter := wd.region.terrain
	for i in range(20, hw.rows() - 20):
		if absf(hw.row_curv[i]) > 1.0 / 800.0 or hw.row_flags[i] & (RoadPath.BRIDGE | RoadPath.FLAT):
			continue
		var out := hw.row_point(i, phw + 9.0)
		var drop := hw.row_pos[i].y - ter.height_at(out.x, out.z)
		if drop < 1.2 or drop > 2.4:
			continue
		var a := hw.row_point(i, phw - 0.5) + Vector3(0, 0.6, 0)
		var b := hw.row_point(i, phw + 3.0) + Vector3(0, 0.6, 0)
		var q := PhysicsRayQueryParameters3D.create(a, b, 2)
		q.exclude = [truck.get_rid()]
		if not space.intersect_ray(q):
			return i
	return -1


## A hillside point (about 20° slope, away from roads): transform facing along the contour.
func _hillside_xf() -> Transform3D:
	var ter := wd.region.terrain
	var half := ter.size * 0.5 - 300.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for k in 20000:
		var x := rng.randf_range(-half, half)
		var z := rng.randf_range(-half, half)
		var n := ter.normal_at(x, z)
		if n.y < 0.925 or n.y > 0.955 or ter.distance_to_road(x, z) < 40.0:
			continue
		var n2 := ter.normal_at(x + 6.0, z + 6.0)
		if absf(n2.y - n.y) > 0.03:
			continue
		var downhill := Vector3(n.x, 0.0, n.z).normalized()
		var along := downhill.cross(Vector3.UP).normalized() # heading along the contour
		var left := Vector3.UP.cross(along).normalized()
		return Transform3D(Basis(left, Vector3.UP, along), Vector3(x, ter.height_at(x, z), z))
	return Transform3D()


func test_rollovers() -> void:
	var reg := wd.region
	var lb: Dictionary = reg.lay_bys[0]
	var hw := reg.road("highway")
	var lw := hw.profile.drive_lane()
	var phw := hw.profile.paved_half_width()
	var flat := Transform3D(reg.spawn_xf.basis, reg.lay_by_point(lb, 82.0, 70.0))
	# [name, start transform, linear v, angular v, expect: "side" (stays overturned), "up" (back on its wheels), "any"]
	var cases := [
		["flat ground: dropped on its side", _rolled(flat, deg_to_rad(95.0), 1.6), Vector3.ZERO, Vector3.ZERO, "side"],
		["flat ground: dropped on its roof", _rolled(flat, deg_to_rad(180.0), 4.2), Vector3.ZERO, Vector3.ZERO, "side"],
		["flat ground: tips over while sliding sideways at 40 km/h", _rolled(flat, deg_to_rad(40.0), 0.3), flat.basis.x * -11.0, flat.basis.z * 2.5, "side"],
		["flat ground: leaned 20° and let go, falls back onto its wheels", _rolled(flat, deg_to_rad(20.0), 0.2), Vector3.ZERO, Vector3.ZERO, "up"],
	]
	var hx := hw.frame_at(hw.row_s[_steepest(hw)] - 400.0, lw)
	cases.append(["highway: rollover at 80 km/h", _rolled(hx, deg_to_rad(35.0), 0.4), hx.basis.z * 20.0 - hx.basis.x * 6.0, hx.basis.z * 3.0, "any"])
	var hs := _hillside_xf()
	if hs != Transform3D():
		cases.append(["20° hillside: tips over across the slope", _rolled(hs, deg_to_rad(-45.0), 0.5), Vector3.ZERO, hs.basis.z * -1.5, "any"])
	else:
		check("rollover: a 20° hillside was found for the test", false)
	var ei := _embankment_row(hw)
	if ei >= 0:
		var ex := hw.frame_at(hw.row_s[ei], phw - 1.0)
		cases.append(["road shoulder: runs off the edge of a %.1f m embankment" % (hw.row_pos[ei].y - reg.terrain.height_at(hw.row_point(ei, phw + 9.0).x, hw.row_point(ei, phw + 9.0).z)),
			_rolled(ex, deg_to_rad(-15.0), 0.1), ex.basis.z * 8.0 - ex.basis.x * 5.0, Vector3.ZERO, "any"])
	else:
		check("rollover: an embankment without guardrail was found for the test", false)
	var results := {}
	for c in cases:
		var r: Dictionary = await rollover_run(c[1], c[2], c[3], 12.0)
		results[c[0]] = r
		var expect: String = c[4]
		var pose_ok := true
		if expect == "side":
			pose_ok = r["final_up_y"] < 0.5
		elif expect == "up":
			pose_ok = r["final_up_y"] > 0.95
		check("rollover, %s: settles without bouncing or endless spinning" % c[0],
			pose_ok and r["settle_t"] > 0.0 and r["settle_t"] < 10.0 and r["bounces"] == 0 and r["energy_gain"] < 0.5
			and r["max_w_after"] < 6.0 and r["min_gap"] > 0.3, _roll_text(r))
	await test_recovery(flat)
	# guardrail: hits it at 60 km/h at 20°, leaning out: must stay on the road side of the rail
	var gi := _guardrail_row(hw)
	if gi < 0:
		check("rollover: a guardrail was found for the test", false)
		return
	var gx := hw.frame_at(hw.row_s[gi] - 35.0, lw)
	var heading := Basis(Vector3.UP, deg_to_rad(-20.0)) * gx.basis
	var start := Transform3D(heading, gx.origin)
	var r: Dictionary = await rollover_run(_rolled(start, deg_to_rad(-10.0), 0.05), heading.z * 16.7, Vector3.ZERO, 14.0, 0.0, 3.0)
	var lat := hw.nearest(truck.global_position).y
	check("rollover, guardrail impact at 60 km/h, 20°: rail holds, truck settles",
		r["hit_barrier"] and lat < phw + 1.6 and r["settle_t"] > 0.0 and r["bounces"] == 0 and r["max_w_after"] < 6.0 and r["min_gap"] > 0.3,
		"hit the rail %s, lateral position %.2f m (rail at about %.1f m), %s" % [r["hit_barrier"], lat, phw + 0.9, _roll_text(r)])


## Overturned truck: the recover button appears, asks first (game paused), Cancel leaves the truck
## where it is, Recover puts it upright in the nearest lane.
func test_recovery(flat: Transform3D) -> void:
	var rec := wd.recovery
	await rollover_run(_rolled(flat, deg_to_rad(95.0), 1.6), Vector3.ZERO, Vector3.ZERO, 3.0)
	await _ticks(2)
	check("recovery: button shown once the truck lies overturned and still", rec.button.visible and rec.is_overturned(),
		"visible %s, overturned %s, up.y %.2f" % [rec.button.visible, rec.is_overturned(), truck.global_transform.basis.y.y])
	var menu: UiMenu = main.get("menu")
	rec.button.pressed.emit()
	await get_tree().process_frame
	check("recovery: asks for confirmation and pauses the game", menu.visible and get_tree().paused
		and menu.item_button("recover_yes") != null and menu.item_button("resume") != null,
		"menu %s, paused %s" % [menu.visible, get_tree().paused])
	var before := truck.global_transform
	menu.chosen.emit("resume")
	await get_tree().process_frame
	check("recovery: Cancel closes the dialog and leaves the truck as it was", not menu.visible and not get_tree().paused
		and truck.global_transform.origin.distance_to(before.origin) < 0.05, "menu %s, paused %s" % [menu.visible, get_tree().paused])
	rec.button.pressed.emit()
	await get_tree().process_frame
	menu.chosen.emit("recover_yes")
	await _seconds(3.0)
	var lat := INF
	for rd in wd.region.roads:
		lat = minf(lat, absf(rd.nearest(truck.global_position).y))
	check("recovery: truck upright on its wheels in a lane, at rest, button hidden",
		not menu.visible and not get_tree().paused and truck.global_transform.basis.y.y > 0.98 and wheels_in_contact() == 4
		and truck.linear_velocity.length() < 0.05 and lat < 3.0 and not rec.button.visible,
		"up.y %.3f, wheels %d, v %.3f m/s, %.2f m from the road centre line" % [truck.global_transform.basis.y.y, wheels_in_contact(), truck.linear_velocity.length(), lat])
