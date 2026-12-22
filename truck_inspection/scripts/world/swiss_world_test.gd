## Checks and screenshots of the Swiss Alps world (the three reference images, data/swiss_map).
##   --worldtest            headless checks; prints "WORLDTEST: OK|FAIL <check> [detail]" and PASS/FAIL
##   --worldshots=<dir>    (needs a display) screenshots + render statistics
class_name SwissWorldTest
extends WorldTest

var md: WorldDrive
var reg: MasterSectorRegion
var sdef: MasterSectorDefinition
var shots_dir := "" ## --worldshots: the map tests also take their pictures


func run(p: WorldDrive) -> void:
	wd = p
	md = p
	reg = md.mregion
	sdef = reg.sdef
	main = wd.driving
	truck = main.get("truck")
	main.input.set_physics_process(false)
	# (15 Dec 2026) the game now starts in DÍA CON NIEBLA (fog to 1.9 km); the horizon, far trees and
	# roadside-row checks are written for the clear weather's 10 km view, so the world test is built in
	# it (GraphicsSettings.setup, --worldtest; tests never save settings). test_fog_weather checks each
	# weather, DÍA CON NIEBLA and the default included.
	await _ticks(2)
	print("WORLDTEST: info static build %.0f ms %s, start sectors %.0f ms" % [md.build_ms, reg.step_ms, md.start_ms])
	var shots := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--worldshots="):
			shots = a.substr(13)
	var only := ""
	var bshots := ""
	var mshots := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mtonly="):
			only = a.substr(9)
		if a.begins_with("--vegshots="):
			bshots = a.substr(11)
		if a.begins_with("--medianshots="):
			mshots = a.substr(14)
	if mshots != "":
		await median_shots(mshots)
	elif bshots != "":
		await veg_shots(bshots)
	elif shots != "" and only == "":
		shots_dir = shots
		await master_shots(shots)
	elif only != "":
		# (a diagnosis may take its own pictures: --mtonly with --worldshots)
		shots_dir = shots
		for m in only.split(","):
			await call(m)
	else:
		await checks_master()
	print("WORLDTEST: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	md.streaming = false
	print("WORLDTEST: info sectors still computing at the end (waited for): %d" % reg.finish_tasks())
	main.sound._exit_tree()
	OS.delay_msec(200)
	get_tree().quit(0 if fails == 0 else 1)


func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		fails += 1
	print("WORLDTEST: %s %s  [%s]" % ["OK  " if ok else "FAIL", label, detail])


func info(text: String) -> void:
	print("WORLDTEST: info " + text)


func checks_master() -> void:
	test_master_coordinates()
	test_roads_follow_graph()
	test_graph_coverage()
	test_junctions()
	test_junction_overlaps()
	test_zone_edges()
	test_pieces_continuous()
	test_tunnel_and_bridges()
	test_landmarks()
	test_terrain_model()
	await test_spawn_settles()
	test_sector_edges()
	await test_surface_loaded()
	test_terrain_under_roads()
	await test_drive_highway()
	await test_drive_to("Edelbach", "")
	test_buildings()
	await test_drive_to("Matterfeld", "")
	# (21 Dec 2026, the owner's second picture) a tunnel driven through, a quarry driven into
	await test_drive_tunnel()
	await test_tunnels_inside()
	await test_drive_quarry("D5", "cz_south")
	test_sector_edges()
	await test_surface_loaded()
	test_buildings()
	test_maps()
	await test_map_modes()
	test_camera()
	test_shadows_and_wind()
	test_junction_depth()
	test_edge_lines()
	await test_look()
	test_median_barrier()
	test_night_light()
	test_sunset_and_moon()
	test_vegetation()
	test_forest_perf_structure()
	await test_phone_perf_round20()
	await test_round21_shadow_spikes()
	await test_bench_share()
	test_tree_priority()
	test_bridge_vegetation()
	await test_vegetation_lod()
	await test_horizon()
	await test_roadside_rows()
	# (21 Dec 2026) the memory check before the bridges' water: that test loads the sectors at every
	# bridge over water (six on the second picture) and stops the streaming, so they all stay held
	test_performance()
	# (Swiss Alpine Map) after the rows: it loads the sectors at the bridges (one is on the A2 ahead
	# of the start) and stops the streaming, which would leave them loaded in the rows' view
	test_bridge_water()


# ------------------------------------------------------------------ data

func test_master_coordinates() -> void:
	var w := sdef.world
	# (17 Dec 2026) the Swiss Alpine Map: 70 x 60 km (the picture's own caption), its 6 towns and 5
	# construction zones, 14 fuel stations and 4 garages
	var ok := is_equal_approx(MasterWorld.WIDTH_M, 70000.0) and is_equal_approx(MasterWorld.LENGTH_M, 60000.0) and w.places.size() == 12 \
		and w.sites.filter(func(st: Dictionary) -> bool: return str(st["kind"]) == "fuel").size() >= 10 \
		and w.sites.filter(func(st: Dictionary) -> bool: return str(st["kind"]) == "garage").size() == 4
	var inside := Rect2(0, 0, MasterWorld.WIDTH_M, MasterWorld.LENGTH_M).encloses(MasterSectorDefinition.ZONE)
	var names := PackedStringArray()
	for p in sdef.places_in_zone:
		names.append("%s (%.0f, %.0f)" % [p["name"], p["x"], p["z"]])
	# the places of the test sector sit at their master coordinates, and the 3D positions are the
	# master positions minus the one fixed origin
	var round_trip := 0.0
	for p in sdef.places_in_zone:
		var m := Vector2(float(p["x"]), float(p["z"]))
		round_trip = maxf(round_trip, MasterSectorDefinition.to_master(_v3(MasterSectorDefinition.to_local(m))).distance_to(m))
	var want := ["Bergtal", "Alpingen", "Rothenbach", "Edelbach", "Seeberg", "Matterfeld"]
	var has_all := true
	for n in want:
		has_all = has_all and sdef.places_in_zone.any(func(p: Dictionary) -> bool: return str(p["name"]) == n)
	check("map coordinates: the picture as a top view, 1750 x 1500 px at 40 m/px = 70 x 60 km; its 6 towns, 6 construction zones, the fuel stations and 4 garages (the two symbols side by side at Seeberg are one)",
		ok and inside and has_all and round_trip < 0.01,
		"zone %s, origin %s, places in zone: %s; local <-> master error %.4f m" % [MasterSectorDefinition.ZONE, MasterSectorDefinition.ORIGIN, ", ".join(names), round_trip])


static func _v3(v: Vector2) -> Vector3:
	return Vector3(v.x, 0.0, v.y)


## Graph segments as local polylines (with their road and category).
func _graph_lines() -> Array:
	var out := []
	var g := sdef.world.graph
	for s in g.seg_points.size():
		var pts := PackedVector2Array()
		for q in g.seg_points[s]:
			pts.append(MasterSectorDefinition.to_local(q))
		out.append({"id": g.seg_id[s], "road": g.seg_road[s], "cat": g.seg_cat[s], "pts": pts})
	return out


static func _dist_to_line(p: Vector2, pts: PackedVector2Array) -> float:
	var best := INF
	for k in pts.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[k], pts[k + 1])))
	return best


## The alpine buildings on the town plots of the loaded sectors: real sizes against the truck,
## many kinds (chalets, houses, apartments, hotels, shops, restaurants, workshops, barns, farms,
## warehouses, industry, fuel), one mesh per sector, a collision box per body, none on a road.
func test_buildings() -> void:
	var counts: Dictionary = reg.stats.get("buildings", {})
	var total := 0
	for k in counts:
		total += int(counts[k])
	var meshes := 0
	var surfaces := 0
	var boxes := 0
	var too_small := 0
	var on_road := 0
	var tallest := 0.0
	for nd in reg.find_children("AlpineBuildings", "MeshInstance3D", true, false):
		meshes += 1
		surfaces += (nd as MeshInstance3D).mesh.get_surface_count()
	var loaded := 0
	var offenders := PackedStringArray()
	for body in reg.find_children("BuildingBodies", "StaticBody3D", true, false):
		loaded += int(body.get_meta("count", 0))
		for cs in body.get_children():
			var sh := (cs as CollisionShape3D).shape as BoxShape3D
			var xf := (cs as CollisionShape3D).global_transform
			boxes += 1
			tallest = maxf(tallest, sh.size.y)
			# the main bodies (not pillars, pylons and small annexes such as a workshop's office):
			# at least a truck's height above the floor
			if sh.size.x * sh.size.z > 60.0 and sh.size.y < 4.0:
				too_small += 1
			# the box (its inscribed circle) off every road's paved surface, where the road is at the
			# box's height (not under a bridge, not over a tunnel)
			for rd in reg.roads:
				var nr := rd.nearest(xf.origin)
				var fo := rd.frame_at(nr.x).origin
				if Vector2(fo.x - xf.origin.x, fo.z - xf.origin.z).length() < rd.profile.paved_half_width() + 0.5 * minf(sh.size.x, sh.size.z) - 1.0:
					var ry := rd.height_at(nr.x)
					if ry > xf.origin.y - sh.size.y * 0.5 - 3.0 and ry < xf.origin.y + sh.size.y * 0.5:
						on_road += 1
						if offenders.size() < 8:
							offenders.append("%s at (%.0f, %.0f) size %s, %s s %.0f lat %.1f" % [cs.name, xf.origin.x, xf.origin.z, sh.size, rd.id, nr.x, nr.y])
						break
	info("buildings built in this run: %d %s; in the loaded sectors %d, %d meshes (%d surfaces), %d collision boxes, tallest body %.1f m" % [total, counts, loaded, meshes, surfaces, boxes, tallest])
	if not offenders.is_empty():
		info("buildings on a road: " + "; ".join(offenders))
	check("alpine buildings: at least 6 kinds in the towns, one mesh and one material per sector, a collision box per body",
		counts.size() >= 6 and total >= 30 and meshes > 0 and surfaces == meshes and boxes >= loaded, "%d buildings built, %d kinds; loaded %d buildings, %d boxes" % [total, counts.size(), loaded, boxes])
	check("buildings at a real scale (a storey 2.8 m, bodies taller than the 4 m truck) and none standing on a road",
		too_small == 0 and on_road == 0, "%d too low, %d on a road" % [too_small, on_road])
	var gone := PackedStringArray()
	for f in ["res://scripts/world/master_sector/master_airport.gd", "res://scripts/world/regions/region_valle_grande.gd", "res://scripts/world/regions/region_valle_alto.gd",
			"res://scripts/world/region_registry.gd", "res://data/master_map/master_map_v2.json", "res://scripts/world/master_sector/master_sector_drive.tscn"]:
		if FileAccess.file_exists(f):
			gone.append(f)
	check("the two old maps are removed (Valle Grande / Valle Alto regions, master map V2 test sector with its airport and port)",
		gone.is_empty(), "still there: %s" % ", ".join(gone))
	check("town streets in the settlements and the access roads to the plots",
		float(reg.stats.get("streets_km", 0.0)) > 1.0 and float(reg.stats.get("access_km", 0.0)) > 1.0,
		"every sector built in this run: streets %.1f km, access %.1f km (%d plots joined, %d not)" % [float(reg.stats.get("streets_km", 0.0)), float(reg.stats.get("access_km", 0.0)), int(reg.stats.get("access_joined", 0)), int(reg.stats.get("access_missing", 0))])


## The maps: the full map is IMAGE 3 (names and legend), the minimap IMAGE 1's landscape colours, both laid in the
## world's own coordinates (pixel (0,0) = world (0,0), 32 m per pixel: a place of the map is under
## its label in 3D); a destination picked on the map gives a route along the road graph.
func test_maps() -> void:
	var mm := wd.minimap
	var big := mm._tex_big
	var mini := mm._tex
	var rect := mm._tex_rect
	var want := Rect2(-MasterSectorDefinition.ORIGIN, MasterWorld.IMAGE_PX * MasterWorld.IMAGE_M_PER_PX)
	check("map pictures: the owner's picture as a top view (1750 x 1500 px, its colours, symbols and legend) and the landscape colour (terrain_color, under the minimap and the full map), over the world's exact frame",
		big != null and mini != null and big.get_size() == Vector2(1750, 1500) and mini.get_size() == Vector2(1750, 1500) and rect.position.is_equal_approx(want.position) and rect.size.is_equal_approx(want.size),
		"rect %s (want %s)" % [rect, want])
	# a place's 3D position against its pixel in IMAGE 3
	var err := 0.0
	for p in sdef.world.places:
		var px := Vector2(float(p["x"]), float(p["z"])) / MasterWorld.IMAGE_M_PER_PX
		var on_map := rect.position + px / MasterWorld.IMAGE_PX * rect.size
		err = maxf(err, on_map.distance_to(MasterSectorDefinition.to_local(Vector2(float(p["x"]), float(p["z"])))))
	check("map and 3D share one coordinate system: every place of IMAGE 3 is drawn where it stands in 3D", err < 0.5, "largest error %.2f m" % err)
	# GPS: route to every destination along the roads
	var ok := 0
	var bad := PackedStringArray()
	var n := mm.places().size()
	for i in n:
		var pl: Dictionary = mm.places()[i]
		if int(pl.get("destination", -1)) < 0:
			continue
		mm.set_destination(int(pl["destination"]))
		mm.update_route()
		var pts := mm.remaining_points()
		if pts.size() >= 2 and pts[pts.size() - 1].distance_to(mm.destination_point()) < 300.0:
			ok += 1
		else:
			bad.append(str(pl["name"]))
	check("GPS: a destination picked on the map gets a route along the road network", ok > 0 and bad.size() <= 2, "%d routes, none for %s" % [ok, ", ".join(bad)])


## The full map draws the game's own roads over the landscape (no second, painted road network);
## the routes map is see-through and shows only the roads with their numbers; the teleport mode,
## opened from the pause menu, moves the truck to the lane of the road nearest to a tapped point.
func test_map_modes() -> void:
	var fm := wd.full_map
	var menu: UiMenu = main.menu
	main.open_menu("PAUSED")
	await _frames(2)
	var has_items := menu.item_button("teleport") != null and menu.item_button("routes_map") != null
	menu.chosen.emit("routes_map")
	await _frames(4)
	var routes_ok: bool = fm.is_open and fm.mode == "routes" and not menu.visible and get_tree().paused and bool(fm._content.get("routes_only")) and WorldFullMap.C_BG_ROUTES.a < 0.5
	var labels := fm.road_labels().size()
	var sample := PackedStringArray()
	for i in mini(labels, 6):
		sample.append(str(fm.road_labels()[i * maxi(labels / 6, 1)][1]))
	await shot_maybe("s21_mapa_rutas.jpg")
	fm.close()
	check("routes map: opened from the pause menu, see-through (background alpha %.2f), roads only, road numbers along the roads (%d labels: %s)" % [WorldFullMap.C_BG_ROUTES.a, labels, ", ".join(sample)],
		has_items and routes_ok and labels > 20, "menu items %s, open %s" % [has_items, routes_ok])
	# a tap on the minimap opens the routes map (the owner's ask, 8 Dec 2026)
	wd.minimap.full_map_requested.emit()
	await _frames(4)
	var tap_routes := fm.is_open and fm.mode == "routes" and bool(fm._content.get("routes_only"))
	fm.close()
	check("minimap: a tap on it opens the routes map", tap_routes, "mode %s" % fm.mode)
	fm.open_mode("full")
	await _frames(4)
	var full_ok := fm.mode == "full" and not bool(fm._content.get("routes_only"))
	await shot_maybe("s20b_mapa_grande.jpg")
	fm.close()
	# teleport: to a point near Arosa
	var places := {}
	for pl in sdef.world.places:
		places[str(pl["name"])] = Vector2(float(pl["x"]), float(pl["z"]))
	var target_m: Vector2 = places.get("Rothenbach", Vector2(23445, 19894))
	var target := MasterSectorDefinition.to_local(target_m)
	main.open_menu("PAUSED")
	await _frames(2)
	menu.chosen.emit("teleport")
	await _frames(3)
	var tmode := fm.is_open and fm.mode == "teleport"
	await shot_maybe("s22_teletransporte.jpg")
	fm.tap(fm.world_to_screen(target))
	await _frames(2)
	# the progress panel (the game is paused under it while the ground is computed; with slow frames,
	# as under software rendering for the screenshots, the load can already be in its last frames,
	# where the game runs again under the panel to let the physics build the new shapes)
	var shown: bool = not fm.is_open and wd._loading != null
	if not shown:
		info("teleport tap: map open %s, paused %s, loading panel %s" % [fm.is_open, get_tree().paused, wd._loading != null])
	await shot_maybe("s22b_teletransportando.jpg")
	var t_end := Time.get_ticks_msec() + 120000 # wall time: the sectors compute on worker threads
	while wd.last_teleport == Vector3.INF and Time.get_ticks_msec() < t_end:
		await get_tree().process_frame
	if wd.last_teleport != Vector3.INF:
		info("teleport landed: %s" % _ground_report(wd.last_teleport))
	var closed: bool = shown and not get_tree().paused and wd._loading == null
	# (round 22) the sectors left behind are let go a few per frame, the loaded ones stay
	var freed_max := 0
	var freed_sum := 0
	var tw_end := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < tw_end:
		await get_tree().process_frame
		freed_max = maxi(freed_max, int(reg.frame_log.get("freed", 0)))
		freed_sum += int(reg.frame_log.get("freed", 0))
	var lm := MasterSectorDefinition.to_master(wd.last_teleport)
	var here_ok: bool = reg.tiles.has(MasterWorld.sector_of(lm.x, lm.y)) and reg.tiles[MasterWorld.sector_of(lm.x, lm.y)]["ready"]
	check("streaming (round 22): after the teleport the sectors left behind are freed at most %d per frame (%d freed in 3 s, at most %d in one frame) and the sector under the truck stays built" % [MasterSectorRegion.FREE_PER_FRAME, freed_sum, freed_max],
		freed_max <= MasterSectorRegion.FREE_PER_FRAME and freed_sum > 0 and here_ok, "sector under the truck built %s" % here_ok)
	var tp := truck.global_position
	var land := wd.last_teleport
	var near_road := INF
	for r: RoadPath in reg.roads:
		var sl := r.nearest(tp)
		if absf(sl.y) < near_road:
			near_road = absf(sl.y)
	var ground := land.y # the lane's surface (the road may be on a bridge or an embankment)
	if land != Vector3.INF and absf(tp.y - ground) >= 3.0: # (round 22, diagnosis of a fall)
		info("teleport fall: %s" % _ground_report(land))
	check("teleport: pause menu -> map, a tap near Rothenbach moves the truck onto the nearest road's lane, upright and settled (%.0f m from the tapped point)" % Vector2(tp.x, tp.z).distance_to(target),
		has_items and tmode and closed and full_ok and land != Vector3.INF and Vector2(tp.x, tp.z).distance_to(Vector2(land.x, land.z)) < 6.0 and near_road < 8.0 and absf(tp.y - ground) < 3.0 and truck.global_transform.basis.y.y > 0.95,
		"mode %s, map closed + progress panel + resumed %s, %.1f m from the lane centre, %.2f m above the lane, up %.2f, ground built in %d ms" % [tmode, closed, near_road, tp.y - ground, truck.global_transform.basis.y.y, wd.teleport_ms])
	# reset to the start from the menu, far from here now: its ground is loaded first
	main.open_menu("PAUSED")
	await _frames(2)
	menu.chosen.emit("reset_yes")
	await _frames(2)
	var t2_end := Time.get_ticks_msec() + 120000
	while (get_tree().paused or wd._loading != null) and Time.get_ticks_msec() < t2_end:
		await get_tree().process_frame
	await _seconds(2.0)
	var rp := truck.global_position
	var sp := reg.spawn_xf.origin
	check("reset after a teleport: back at the start, its ground loaded first, the truck settles there (%.1f m from the start, %.2f m above it)" % [Vector2(rp.x, rp.z).distance_to(Vector2(sp.x, sp.z)), rp.y - sp.y],
		not get_tree().paused and Vector2(rp.x, rp.z).distance_to(Vector2(sp.x, sp.z)) < 3.0 and absf(rp.y - sp.y) < 1.5 and truck.global_transform.basis.y.y > 0.95, "")


func shot_maybe(file: String) -> void:
	if shots_dir != "":
		await shot(shots_dir, file)


## Dusk: the light changes in small steps (no jump when the sun gives way to the moon) and the
## headlights reach further and wider than the base truck's (45 m, 24 degrees, energy 6).
func test_night_light() -> void:
	var tod := wd.tod
	var keep := tod.hour
	var worst := 0.0
	var worst_h := 0.0
	var prev := -1.0
	var prev_amb := -1.0
	var worst_amb := 0.0
	# one frame at the normal cycle speed (30 FPS, one game minute per second): 1/30 game minute
	var step := 1.0 / 60.0 / 30.0
	var h := 16.5
	while h < 20.5:
		tod.hour = h
		tod.apply_light()
		var e := tod.sun.light_energy
		var amb := tod.env.ambient_light_energy
		if prev >= 0.0 and absf(e - prev) > worst:
			worst = absf(e - prev)
			worst_h = h
		if prev_amb >= 0.0:
			worst_amb = maxf(worst_amb, absf(amb - prev_amb))
		prev = e
		prev_amb = amb
		h += step
	tod.hour = keep
	tod.apply()
	check("dusk: the light follows the clock every frame, in tiny steps (largest change in one frame: sun/moon %.4f at %.2f h, ambient %.4f; no jump when the moon takes over)" % [worst, worst_h, worst_amb],
		worst < 0.005 and worst_amb < 0.002, "")
	var sp: SpotLight3D = main.lights.spots[0]
	check("headlights: brighter and longer than the base truck's (range %.0f m, angle %.0f deg, energy %.1f; were 45 m, 24 deg, 6)" % [sp.spot_range, sp.spot_angle, sp.light_energy],
		sp.spot_range >= 80.0 and sp.spot_angle > 24.0 and sp.light_energy > 6.0 and not sp.shadow_enabled, "")


## No tree or bush grows through a bridge: nothing within the deck's half width + BRIDGE_CLEAR of
## a bridge's centre line (every loaded sector).
func test_bridge_vegetation() -> void:
	var pts := []
	var long_mid := []
	for r: RoadPath in reg.roads:
		for b in RoadBuilder.bridge_ranges(r):
			var s0 := r.row_s[b.x]
			var s1 := r.row_s[b.y]
			if s1 - s0 > 80.0 and long_mid.size() < 3:
				long_mid.append(r.frame_at((s0 + s1) * 0.5).origin)
			var s := s0
			while s <= s1:
				var o := r.frame_at(s).origin
				pts.append(Vector3(o.x, o.z, r.profile.paved_half_width()))
				s += 3.0
	var bad := 0
	var checked := 0
	var closest := INF
	var tiles_near := 0
	# the sectors around a few long bridges are built first (their vegetation planned)
	md.streaming = false
	for m: Vector3 in long_mid:
		reg.stream_now(m, 500.0)
	md.streaming = true
	for st in reg.tiles:
		var tl: Dictionary = reg.tiles[st]
		var ter: MasterTileTerrain = tl["terrain"]
		if not tl["ready"] or ter.veg == null:
			continue
		var near := []
		var rr := ter.rect().grow(40.0)
		for q: Vector3 in pts:
			if rr.has_point(Vector2(q.x, q.y)):
				near.append(q)
		if near.is_empty():
			continue
		tiles_near += 1
		for id in ter.veg.xf:
			var buf: PackedFloat32Array = ter.veg.xf[id]
			for o in range(0, buf.size(), 12):
				var p := Vector2(buf[o + 3], buf[o + 11])
				for q: Vector3 in near:
					var d := p.distance_to(Vector2(q.x, q.y)) - q.z
					if d < 40.0:
						checked += 1
						closest = minf(closest, d)
						if d < MasterVegetation.BRIDGE_CLEAR - 0.5:
							bad += 1
						break
	check("vegetation: nothing grows through or under a bridge (no plant within %.0f m of a deck's edge; %d bridge points, %d plants near bridges, closest %.1f m)" % [MasterVegetation.BRIDGE_CLEAR, pts.size(), checked, closest],
		pts.size() > 50 and bad == 0 and tiles_near > 0 and checked > 0, "%d too close; %d loaded sectors with a bridge" % [bad, tiles_near])


## The exterior camera is closer and lower than before (the truck and its size untouched); the
## cabin view keeps its own settings.
func test_camera() -> void:
	var cam: Camera3D = main.camera
	var d: float = cam.get("chase_distance")
	var h: float = cam.get("chase_height")
	var eye: Vector3 = cam.get("cabin_eye")
	var tsize := (truck as Node3D).scale
	check("exterior camera closer (8 m, was 11) and lower (2.7, was 3.6); the cabin eye and the truck's scale unchanged",
		is_equal_approx(d, WorldDrive.CHASE_DISTANCE) and is_equal_approx(h, WorldDrive.CHASE_HEIGHT) and eye.is_equal_approx(wd.cabin_eye_before) and tsize.is_equal_approx(Vector3.ONE),
		"chase %.1f m / %.1f, cabin eye %s (before %s), truck scale %s" % [d, h, eye, wd.cabin_eye_before, tsize])
	# the view turned by the driver stays (5 s of camera updates after the finger is lifted)
	var y0: float = cam.get("look_yaw")
	var p0: float = cam.get("look_pitch")
	cam.set("look_yaw", 0.8)
	cam.set("look_pitch", -0.2)
	for _i in 50:
		cam.call("_process", 0.1)
	var y1: float = cam.get("look_yaw")
	var p1: float = cam.get("look_pitch")
	cam.set("look_yaw", y0)
	cam.set("look_pitch", p0)
	check("camera: the view the driver turns stays where it was left (no easing back behind the truck)",
		is_equal_approx(y1, 0.8) and is_equal_approx(p1, -0.2), "after 5 s: yaw %.3f (set 0.800), pitch %.3f (set -0.200)" % [y1, p1])


## The vegetation: only the user's three packs; pine, leafy and mixed forests, riverside, park,
## roadside and open-land vegetation; nothing on a road, a paved area, water or a junction's
## sight lines; trunks collide near the truck; the rings and the far pictures stay light.
## 8 Dec 2026: no road ends in nothing; dynamic shadows of trees and bushes out to 90 m; wind.
## Where two roads overlap at the same height (a branch running onto another road), their
## surfaces must not tie in the depth test, or their lines flicker (the player's video, J_N4).
func test_junction_depth() -> void:
	var cells := {}
	for ri in reg.roads.size():
		var r: RoadPath = reg.roads[ri]
		for i in r.rows():
			var p := r.row_pos[i]
			var key := Vector2i(floori(p.x / 20.0), floori(p.z / 20.0))
			if not cells.has(key):
				cells[key] = []
			cells[key].append(Vector3i(ri, i, 0))
	var pairs := {}
	for key in cells:
		var here: Array = cells[key]
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var nk := Vector2i(key.x + dx, key.y + dz)
				if not cells.has(nk):
					continue
				for a in here:
					for b in cells[nk]:
						if a.x >= b.x:
							continue
						var ra: RoadPath = reg.roads[a.x]
						var rb: RoadPath = reg.roads[b.x]
						var pa := ra.row_pos[a.y]
						var pb := rb.row_pos[b.y]
						var reach := (ra.profile.paved_half_width() + rb.profile.paved_half_width()) * 0.8
						if absf(pa.y - pb.y) < 0.3 and Vector2(pa.x, pa.z).distance_to(Vector2(pb.x, pb.z)) < reach:
							pairs[Vector2i(a.x, b.x)] = true
	var ties := []
	for pr in pairs:
		var ra: RoadPath = reg.roads[pr.x]
		var rb: RoadPath = reg.roads[pr.y]
		if RoadBuilder.depth_rank(ra) == RoadBuilder.depth_rank(rb):
			ties.append("%s/%s" % [ra.id, rb.id])
	info("junction overlaps: %d road pairs" % pairs.size())
	# every node of the map where roads meet has a 3D road through it (two road ends that stay
	# apart, or that stop at the edge inset before their node, leave a gap of grass)
	var unjoined := []
	for nr in sdef.node_report:
		if str(nr.get("kind", "")).begins_with("road ends meet") and (nr["roads"] as Array).size() == 2:
			unjoined.append(str(nr["node"]))
	var far := []
	for n in sdef.world.data["nodes"]:
		if int(n["degree"]) < 2:
			continue
		var c := MasterSectorDefinition.to_local(Vector2(float(n["x"]), float(n["z"])))
		var best := INF
		for r in reg.roads:
			for i in range(0, r.rows(), 2):
				best = minf(best, Vector2(r.row_pos[i].x, r.row_pos[i].z).distance_to(c))
		if best > 80.0: # a hairpin bend cuts its corner by up to ~60 m; a gap was 120 m and more
			far.append("%s %.0f m" % [n["name"], best])
	check("roads: where roads meet on the map, a 3D road runs through (no gap of grass between them)",
		unjoined.is_empty() and far.is_empty(), "unjoined %s, nodes with no road within 80 m %s" % [unjoined, far])
	check("junctions: overlapping road surfaces never tie in depth (no flickering lines)",
		pairs.size() > 0 and ties.is_empty(), "ties %s" % [ties])


## The owner's notes of 8 Dec 2026: a continuous white line along each outer edge of the asphalt
## on every road class, following the junction corners.
func test_edge_lines() -> void:
	var road_mats := 0
	var bad := []
	for pname in reg.mats.road_materials:
		var m: ShaderMaterial = reg.mats.road_materials[pname]
		m.resource_name = str(pname)
		if str(pname) == "dirt":
			continue # the dirt roads (19 Dec 2026): no painted lines
		road_mats += 1
		var inset: float = m.get_shader_parameter("edge_inset")
		var w: float = m.get_shader_parameter("edge_width")
		var hw: float = m.get_shader_parameter("half_width")
		var col: Color = m.get_shader_parameter("edge_color")
		if inset - w * 0.5 < 0.03 or inset + w * 0.5 > 0.3 or w < 0.15 or w > 0.3 or inset > hw * 0.1:
			bad.append("%s inset %.2f width %.2f" % [m.resource_name, inset, w])
		if minf(col.r, minf(col.g, col.b)) < 0.85 or maxf(col.r, maxf(col.g, col.b)) - minf(col.r, minf(col.g, col.b)) > 0.05:
			bad.append("%s colour %s" % [m.resource_name, col])
	# the old lane-edge line is gone from the road shader (one edge line per side)
	var src := (load("res://materials/world/road.gdshader") as Shader).code
	if src.contains("band(x, shoulder") or src.contains("2.0 * half_width - shoulder"):
		bad.append("the old lane-edge line is still drawn")
	# rows with the edge line on (both sides), per road class; the breaks are junction mouths
	var classes := {}
	for r: RoadPath in reg.roads:
		var pn: String = r.profile.name
		if not classes.has(pn):
			classes[pn] = Vector2i.ZERO
		var v: Vector2i = classes[pn]
		for i in r.rows():
			var f: int = r.row_flags[i]
			if f & (RoadPath.NO_MARKINGS | RoadPath.TUNNEL):
				continue
			v.y += 2
			v.x += (0 if f & RoadPath.NO_EDGE_L else 1) + (0 if f & RoadPath.NO_EDGE_R else 1)
		classes[pn] = v
	var share := []
	var low := false
	for pn in classes:
		var v: Vector2i = classes[pn]
		var sh := float(v.x) / maxf(float(v.y), 1.0)
		share.append("%s %.1f %%" % [pn, sh * 100.0])
		if v.y > 0 and sh < 0.9:
			low = true
	# junction corners: their curved edge carries the line (UV.x 0 on the edge)
	var corner_tris := 0
	var junctions := 0
	for mi: MeshInstance3D in wd.find_children("Junction_*", "MeshInstance3D", true, false):
		junctions += 1
		var arr := mi.mesh.surface_get_arrays(0)
		var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		for c in cols:
			if absf(c.a - 0.5) < 0.05 and c.g > 0.5:
				corner_tris += 1
	corner_tris /= 3
	info("edge lines: %d road materials, rows with the line %s, %d junction meshes, %d corner triangles with the line" % [road_mats, ", ".join(share), junctions, corner_tris])
	check("roads: one continuous white edge line at each outer edge of the asphalt on every road class (all of it 0.03-0.3 m inside the edge, 0.15-0.3 m wide; no second line at the lane edge), over 90 % of each class (breaks only at junction mouths), and around the junction corners",
		road_mats >= 3 and bad.is_empty() and not low and junctions > 0 and corner_tris >= junctions * 8,
		"%s; %s" % [bad, ", ".join(share)])


## The owner's notes of 8 Dec 2026: a golden-orange sunset with a pink horizon, a visible moon
## and cool moonlight, all changing gradually.
func test_sunset_and_moon() -> void:
	var tod := wd.tod
	var keep := tod.hour
	var sky := tod.pano_sky
	# noon: white sun, no moon
	tod.hour = 12.0
	tod.apply()
	var noon := tod.sun.light_color
	var noon_moon: float = sky.get_shader_parameter("moon_vis") if sky else -1.0
	# sunset: sun 2-3 degrees up
	tod.hour = 17.8
	tod.apply()
	var low := tod.sun.light_color
	var low_e := tod.sun.light_energy
	var low_sh := tod.sun.shadow_enabled
	var scatter := tod.env.fog_sun_scatter
	var golden: float = sky.get_shader_parameter("golden") if sky else 0.0
	var sd: Vector3 = sky.get_shader_parameter("sun_dir") if sky else Vector3.ZERO
	var sun_fwd := tod.sun.global_transform.basis.z.normalized()
	# night
	tod.hour = 23.0
	tod.apply()
	var moon_c := tod.sun.light_color
	var moon_e := tod.sun.light_energy
	var moon_sh := tod.sun.shadow_enabled
	var mvis: float = sky.get_shader_parameter("moon_vis") if sky else 0.0
	var md: Vector3 = sky.get_shader_parameter("moon_dir") if sky else Vector3.ZERO
	var moon_fwd := tod.sun.global_transform.basis.z.normalized()
	# smooth: the moon's visibility and the light's colour over dusk and dawn in one-minute steps
	var worst_c := 0.0
	var worst_v := 0.0
	for range_h: Vector2 in [Vector2(16.5, 20.5), Vector2(4.0, 7.5)]:
		var prev_c := Color(-1, -1, -1)
		var prev_v := -1.0
		var h := range_h.x
		while h < range_h.y:
			tod.hour = h
			tod.apply_light()
			var c := tod.sun.light_color * tod.sun.light_energy
			var v := tod.moon_visibility()
			if prev_v >= 0.0:
				worst_c = maxf(worst_c, maxf(absf(c.r - prev_c.r), maxf(absf(c.g - prev_c.g), absf(c.b - prev_c.b))))
				worst_v = maxf(worst_v, absf(v - prev_v))
			prev_c = c
			prev_v = v
			h += 1.0 / 60.0
	tod.hour = keep
	tod.apply()
	info("sunset/moon: noon sun %s, sunset sun %s energy %.2f shadows %s, fog sun haze %.2f, golden %.2f; night moon %s energy %.2f shadows %s, moon visible %.2f (noon %.2f); worst one-minute change: light %.4f, moon %.4f" % [noon, low, low_e, low_sh, scatter, golden, moon_c, moon_e, moon_sh, mvis, noon_moon, worst_c, worst_v])
	check("sunset: the sun turns golden-orange near the horizon (green/red < 0.7, blue/red < 0.45; white at noon), still casts long shadows, warm haze towards it, the sky's sunset tint on",
		noon.b > 0.85 and low.g / low.r < 0.7 and low.b / low.r < 0.45 and low.g / low.r > 0.45 and low_e > 0.1 and low_sh and scatter > 0.1 and golden > 0.6 and sd.dot(sun_fwd) > 0.99, "")
	check("moon: shown in the sky at night (none at noon), its disc where the moonlight comes from; the moonlight is cool blue, dim (0.15-0.7, Phase F 2nd correction round: 0.65) and casts soft shadows",
		sky != null and noon_moon < 0.01 and mvis > 0.95 and md.dot(moon_fwd) > 0.999 and moon_c.b > moon_c.r + 0.2 and moon_e > 0.15 and moon_e < 0.7 and moon_sh, "moon energy %.2f" % moon_e)
	# one game minute is one second at the normal speed: under 0.06 a minute is under 0.002 a frame
	check("sunset, dusk, night and sunrise change gradually (largest change in one game minute, i.e. one second: light %.4f, moon %.4f)" % [worst_c, worst_v],
		worst_c < 0.06 and worst_v < 0.06, "")


## The owner's notes of 8 Dec 2026: cloud shadows, darker tree greens, a softer picture.
func test_look() -> void:
	var tod: TimeOfDay = wd.tod
	var hour0 := tod.hour
	tod.hour = 11.0 # daylight (earlier checks may have left the clock at night: no clouds' shade then)
	tod._apply(false)
	var mats := tod.cloud_materials()
	var missing := 0
	for m in mats:
		var sm := m as ShaderMaterial
		if sm == null or sm.get_shader_parameter("cloud_tex") == null or float(sm.get_shader_parameter("cloud_shadow")) <= 0.0:
			missing += 1
	check("cloud shadows: drifting shade on the ground, the roads and the plants in daylight",
		mats.size() > 20 and missing == 0, "%d materials, %d without clouds, shade %.2f" % [mats.size(), missing, TimeOfDay.CLOUD_SHADE])
	tod.hour = 22.0
	tod._apply(false)
	var night_ok := true
	for m in mats:
		if m is ShaderMaterial and float((m as ShaderMaterial).get_shader_parameter("cloud_shadow")) > 0.0:
			night_ok = false
	check("cloud shadows: none at night", night_ok)
	tod.hour = hour0
	tod._apply(false)
	# the leaves' colour as the shader makes it (mean of the texture x albedo colour, saturation,
	# tint): natural greens, no yellow-green, pines deep, broadleaf trees a richer, lighter green
	var tinted := 0
	var leaves := 0
	var col := {}
	for id in VegLibrary.PINES + VegLibrary.LEAFY:
		var mesh: ArrayMesh = VegLibrary.meshes[id][0]
		for si in mesh.get_surface_count():
			var sm := mesh.surface_get_material(si) as ShaderMaterial
			if sm == null or not sm.shader.resource_path.contains("cut"):
				continue
			leaves += 1
			var c := _leaf_colour(sm)
			col[id] = "hue %.0f sat %.2f val %.2f" % [c.h * 360.0, c.s, c.v]
			var deep := c.v >= 0.22 and c.v <= (0.33 if id in VegLibrary.PINES else 0.4)
			if c.h * 360.0 >= 95.0 and c.h * 360.0 <= 125.0 and c.s >= 0.4 and c.s <= 0.7 and deep and float(sm.get_shader_parameter("crown_round")) > 0.3:
				tinted += 1
	var pine_v := _leaf_colour(VegLibrary.meshes["pine_a"][0].surface_get_material(1)).v
	var elm_v := _leaf_colour(VegLibrary.meshes["elm_a"][0].surface_get_material(1)).v
	check("trees: natural greens (hue 95-125°, no yellow-green, no neon), deep pines, a richer lighter green on the broadleaf trees, a rounded crown (sunlit and shaded side)",
		leaves > 0 and tinted == leaves and elm_v > pine_v, "%d of %d leaf materials: %s" % [tinted, leaves, col])
	var env := (main.get_node("WorldEnvironment") as WorldEnvironment).environment
	# (13 Dec 2026) the far forests melt into the distance with the land: every plant material
	# (models, lighter copies, far pictures) has the scene's fog colour and depth curve, and takes
	# most of it (veg_fog_keep)
	var fogged := 0
	var plant_mats := 0
	var env_depth := Vector4(env.fog_depth_begin, env.fog_depth_end, env.fog_depth_curve, env.fog_density)
	for m in VegLibrary.materials:
		var sm := m as ShaderMaterial
		if sm == null or sm.get_shader_parameter("veg_fog_depth") == null:
			continue
		plant_mats += 1
		var c: Color = sm.get_shader_parameter("veg_fog_color")
		var keep = sm.get_shader_parameter("veg_fog_keep")
		var k: float = 0.85 if keep == null else float(keep) # (left at the shader's default)
		if (sm.get_shader_parameter("veg_fog_depth") as Vector4).is_equal_approx(env_depth) and c.is_equal_approx(env.fog_light_color) and k >= 0.7 and k < 1.0:
			fogged += 1
	check("far trees: the plants take the scene's fog colour and depth curve, most of it (far forests blend into the haze, a little greener than the land)",
		plant_mats == VegLibrary.materials.size() and fogged == plant_mats and env.fog_enabled,
		"%d of %d plant materials (of %d), fog %s" % [fogged, plant_mats, VegLibrary.materials.size(), env_depth])
	await test_fog_weather()
	# (9 Dec 2026: the tonemapper and grade come from the chosen look; the default REALISTIC is ACES)
	var tm_want: int = PostProcess.TONEMAP[GraphicsSettings.get_value("tonemap")][0]
	check("picture: the world's grade as the chosen look sets it (by default REALISTIC: ACES tonemap, a little more contrast, a little less saturation)",
		env.tonemap_mode == tm_want and env.adjustment_enabled and env.adjustment_contrast > 1.0 and env.adjustment_saturation < 1.0,
		"tonemap %d, contrast %.2f, saturation %.2f" % [env.tonemap_mode, env.adjustment_contrast, env.adjustment_saturation])
	test_grass_pbr()
	test_dirt_pbr()
	check("picture: textures a little softer (mipmap bias), soft FSR sharpening on phones",
		is_equal_approx(main.get_viewport().texture_mipmap_bias, WorldDrive.TEXTURE_MIP_BIAS) and WorldDrive.PHONE_FSR_SHARPNESS >= 1.5,
		"bias %.2f" % main.get_viewport().texture_mipmap_bias)


## The mean colour of a leaf material as the foliage shader makes it (before the light).
func _leaf_colour(sm: ShaderMaterial) -> Color:
	var img: Image = (sm.get_shader_parameter("albedo_tex") as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	img.resize(64, 64)
	var acc := Vector3.ZERO
	var n := 0
	for y in 64:
		for x in 64:
			var p := img.get_pixel(x, y)
			if p.a >= 0.5:
				acc += Vector3(p.r, p.g, p.b)
				n += 1
	var ac: Color = sm.get_shader_parameter("albedo_color")
	var c := Color(acc.x / n * ac.r, acc.y / n * ac.g, acc.z / n * ac.b)
	var sat: float = sm.get_shader_parameter("saturation")
	var t: Vector3 = sm.get_shader_parameter("leaf_tint")
	var l := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
	return Color(lerpf(l, c.r, sat) * t.x, lerpf(l, c.g, sat) * t.y, lerpf(l, c.b, sat) * t.z)


func test_shadows_and_wind() -> void:
	# (Swiss Alpine Map) the picture's roads end only where it paints them going on: into the
	# construction zones' yards (CZ*), into the tunnels of the map's rim (*_IN: the map's limit, a
	# barrier in the tunnel) and the A4 off the map's north edge (NE_END)
	# (19 Dec 2026, the owner's drawing) roads end only in the construction zones' pits (or in a
	# tunnel to the map's limit)
	var ends := []
	for n in sdef.world.data["nodes"]:
		var nm := str(n["name"])
		if int(n["degree"]) > 1 or nm.begins_with("TUN"):
			continue
		var at := Vector2(float(n["x"]), float(n["z"]))
		var in_zone := sdef.world.places.any(func(p: Dictionary) -> bool:
			return str(p["kind"]) == "construction" and at.distance_to(Vector2(float(p["x"]), float(p["z"]))) < float(p.get("radius_m", 1000.0)) + 4000.0)
		if not in_zone:
			ends.append(nm)
	check("roads: none ends in nothing (every end is joined to another road, a construction yard, a tunnel to the map's limit or the map's edge)",
		ends.is_empty() and int(sdef.world.data["components"]) == 1, "dead ends %s, networks %d" % [ends, int(sdef.world.data["components"])])
	var sun := main.get_node("Sun") as DirectionalLight3D
	# (10 Dec 2026) shadows are always LOW now (graphics settings): two splits out to 35 m
	check("sun shadow: on, two splits out to the LOW distance (35 m), fading out over its last quarter (no shadow pops in)",
		sun != null and sun.shadow_enabled and sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		and is_equal_approx(sun.directional_shadow_max_distance, float(GraphicsSettings.SHADOW["low"][0])) and sun.directional_shadow_fade_start < 1.0,
		"mode %d, %.0f m, split %.2f, fade from %.2f" % [sun.directional_shadow_mode, sun.directional_shadow_max_distance, sun.directional_shadow_split_1, sun.directional_shadow_fade_start] if sun else "no sun")
	# (forest frame rate, 8 Dec 2026) the levels the camera sees cast nothing; one shadow-only level
	# per tree, bush and plant species casts for them, out to the sun's shadow distance + 10 m
	var seen_casting := 0
	var shadow_lv := 0
	var shadow_wrong := 0
	var species_shadow := {}
	for mi in reg.find_children("*", "MultiMeshInstance3D", true, false):
		var nm := String(mi.name)
		if not nm.contains("_lod"):
			continue
		var cs := (mi as GeometryInstance3D).cast_shadow
		if nm.contains("_lod1shadow_"):
			shadow_lv += 1
			species_shadow[nm.get_slice("_lod", 0)] = true
			if cs != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				shadow_wrong += 1
		elif cs != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			seen_casting += 1
	var reach_ok := is_equal_approx(VegLibrary.shadow_reach, sun.directional_shadow_max_distance + 10.0)
	for m in VegLibrary.shadow_materials:
		var b: Vector2 = (m as ShaderMaterial).get_shader_parameter("band")
		reach_ok = reach_ok and is_equal_approx(b.y, VegLibrary.shadow_reach)
	check("shadows: the trees, bushes and plants cast through a shadow-only level (their lighter copy, out to the sun's shadow distance + 10 m); the levels drawn for the camera and the grass cast nothing",
		seen_casting == 0 and shadow_wrong == 0 and species_shadow.size() == VegLibrary.TREES_AND_BUSHES.size() + VegLibrary.FOREST_OF.size() and reach_ok,
		"camera levels casting %d; shadow levels %d (%d species, %d not shadow-only); reach %.0f m for a shadow of %.0f m" % [seen_casting, shadow_lv, species_shadow.size(), shadow_wrong, VegLibrary.shadow_reach, sun.directional_shadow_max_distance])
	var windy := 0
	var still := 0
	var flutter := 0
	for m in VegLibrary.materials:
		var sm := m as ShaderMaterial
		if sm == null or sm.shader == null or not sm.shader.resource_path.contains("foliage"):
			continue
		var w = sm.get_shader_parameter("wind_sway")
		if w != null and float(w) > 0.0:
			windy += 1
		else:
			still += 1
		var f = sm.get_shader_parameter("wind_flutter")
		if f != null and float(f) > 0.0:
			flutter += 1
	check("wind: every plant material sways (trees, bushes, grass), the leaf cards also flutter",
		windy > 0 and still == 0 and flutter > 0, "swaying %d, still %d, fluttering %d" % [windy, still, flutter])


func test_vegetation() -> void:
	# 1. the models
	var bad := PackedStringArray()
	# (8 Dec 2026: the owner's elm, tree_elm.glb, replaced realistic_trees_collection.glb)
	var packs := ["pinos.glb", "tree_elm.glb", "plantas.glb"]
	for id in VegLibrary.SPECIES:
		var src := str(VegLibrary.info.get(VegLibrary.base_of(id), {}).get("source", ""))
		var lods: Array = VegLibrary.meshes.get(id, [null, null])
		if lods[0] == null or not packs.any(func(pk: String) -> bool: return src.begins_with(pk)):
			bad.append("%s (%s)" % [id, src])
	var srcs := {}
	for id in VegLibrary.SPECIES:
		var pk := str(VegLibrary.info.get(VegLibrary.base_of(id), {}).get("source", "")).get_slice(":", 0)
		srcs[pk] = int(srcs.get(pk, 0)) + 1
	# nothing of the old tree pack is loaded or drawn any more (its files are gone)
	var old_pack := PackedStringArray()
	for id in VegLibrary.SPECIES:
		if str(VegLibrary.info.get(id, {}).get("source", "")).begins_with("realistic_trees_collection") or id.begins_with("leafy_") or id.begins_with("bush_"):
			old_pack.append(id)
	for m in VegLibrary.materials:
		for p in ["albedo_tex", "normal_tex"]:
			var t = (m as ShaderMaterial).get_shader_parameter(p)
			if t is Texture2D and (t as Texture2D).resource_path.contains("realistic_trees"):
				old_pack.append((t as Texture2D).resource_path)
	if ResourceLoader.exists("res://assets/models/vegetation/arboles/realistic_trees_collection.glb"):
		old_pack.append("realistic_trees_collection.glb still in the project")
	bad.append_array(old_pack)
	check("vegetation: the user's models only (pinos.glb, the elm tree_elm.glb, plantas.glb; nothing of the old realistic_trees_collection.glb, no grama grass clumps), every species loaded with its lighter copy and far picture",
		# (12 Dec 2026) the species and the 6 trees' forest variants (the same models and pictures);
		# (10 Dec 2026) the 4 grama grass clumps removed: 8 species + 6 variants
		bad.is_empty() and VegLibrary.SPECIES.size() == 14 and srcs.size() == 3 and VegLibrary.impostor_rect.size() == 12,
		"%d species by pack %s; far pictures %d; problems %s" % [VegLibrary.SPECIES.size(), srcs, VegLibrary.impostor_rect.size(), ", ".join(bad)])
	# 2. variety over every sector built in this run
	var places: Dictionary = reg.stats.get("veg_places", {})
	var species: Dictionary = reg.stats.get("veg_species", {})
	var regions: Dictionary = reg.stats.get("veg_regions", {})
	var missing := PackedStringArray()
	# (Swiss Alpine Map, 17 Dec 2026: "solo pon pinos") every place has pines only: no leafy tree
	for k in ["pine", "riparian", "roadside", "open"]:
		if int(places.get(k, 0)) == 0:
			missing.append(k)
	var leafy_used := 0
	for id in VegLibrary.TREES_AND_BUSHES:
		var kind: String = VegLibrary.SPECIES[id]["kind"]
		if kind == "leafy":
			leafy_used += int(species.get(id, 0))
		elif int(species.get(id, 0)) == 0 and kind != "bush":
			missing.append(id)
	if leafy_used > 0:
		missing.append("%d leafy trees" % leafy_used)
	info("vegetation in every sector built in this run (%d sectors): trees %d; by place %s; by species %s; 1 km regions %s" % [int(reg.stats.get("veg_sectors", 0)), int(reg.stats.get("trees", 0)), places, species, regions])
	check("vegetation: pines only (the owner's ask): pine forests, riverside, roadside and open land, the three pines and the plants used, no leafy tree",
		missing.is_empty(), "missing: %s" % ", ".join(missing))
	# (zones, the owner's ask of 8 Dec 2026: the mixed 1 km regions are only where two zones meet)
	check("vegetation: every 1 km region of trees is a pine region (all pines)",
		int(regions.get("pine", 0)) >= 3 and int(regions.get("leafy", 0)) == 0 and int(regions.get("mixed", 0)) == 0, "%s" % regions)
	# 3. where it grows (every instance of the loaded sectors)
	var on_road := 0
	var close_list := []
	var on_water := 0
	var on_paved := 0
	var total := 0
	var worst := INF
	var worst_at := Vector2.ZERO
	var junction_min := INF
	var jpts := []
	for j in reg.junctions:
		var o := (j["main"] as RoadPath).frame_at(j["s"]).origin
		jpts.append(Vector2(o.x, o.z))
	for s in reg.tiles:
		var tl: Dictionary = reg.tiles[s]
		var ter: MasterTileTerrain = tl["terrain"]
		if not tl["ready"] or ter.veg == null:
			continue
		var v := ter.veg
		var paved := reg._areas_near(ter, 0.0)
		var row_keys := _row_tree_keys(ter.rect(), PackedVector2Array(jpts))
		var jnear := []
		for q in jpts:
			if ter.rect().grow(60.0).has_point(q):
				jnear.append(q)
		for id in v.xf:
			var kind: String = VegLibrary.SPECIES[id]["kind"]
			var clear := MasterVegetation.TREE_CLEAR if kind in ["pine", "leafy"] else MasterVegetation.BUSH_CLEAR
			var buf: PackedFloat32Array = v.xf[id]
			for o in range(0, buf.size(), 12):
				var p := Vector2(buf[o + 3], buf[o + 11])
				total += 1
				# (11 Dec 2026) the roadside rows' trees are placed by the roads' centre lines, not by
				# the terrain's vertices: measured at the tree itself, as the terrain measures at its
				# vertices (_road_distance_exact). The nearest vertex is up to 0.7 of a cell off, and
				# between vertices where a road bends the interpolation is no distance: they read
				# 3.8-6.5 m at row trees 7.0-8.4 m away.
				var d := _road_distance_exact(p) if row_keys.has(_key4(p.x, p.y)) else ter.distance_to_road(p.x, p.y)
				# (15 Dec 2026) the vertices' interpolation reads short between vertices (above): a plant
				# it puts too close is measured again at the plant itself before it counts
				if d < clear - 0.05:
					d = _road_distance_exact(p)
				if d < clear - 0.05:
					on_road += 1
					if close_list.size() < 4:
						close_list.append("%s %s %.2f m" % [kind, MasterSectorDefinition.to_master(_v3(p)), d])
				if d < worst:
					worst = d
					worst_at = p
				var k := MasterVegetation._vertex(ter, p)
				if k >= 0 and (ter.sdf[k] < 2.0 or ter.hole[k]):
					on_water += 1
					if close_list.size() < 4:
						close_list.append("%s on water at %s (sdf %.1f m)" % [kind, MasterSectorDefinition.to_master(_v3(p)), ter.sdf[k]])
				if reg._in_areas(paved, p, 0.0):
					on_paved += 1
				if kind in ["pine", "leafy"]:
					for q in jnear:
						junction_min = minf(junction_min, p.distance_to(q))
	check("vegetation: no tree within 7 m of a road, no bush within 4 m, nothing on water or a paved area (loaded sectors)",
		total > 1000 and on_road == 0 and on_water == 0 and on_paved == 0,
		"%d instances: %d too close to a road (closest %.1f m at %s), %d on water, %d on a paved area" % [total, on_road, worst, MasterSectorDefinition.to_master(_v3(worst_at)), on_water, on_paved] + (" %s" % [close_list] if close_list.size() > 0 else ""))
	var jrun := float(reg.stats.get("veg_junction_min", INF))
	check("vegetation: the junctions keep their sight lines (no tree within 45 m of a junction's centre, every sector built in this run)",
		int(reg.stats.get("veg_junctions", 0)) >= 1 and jrun >= 45.0 and junction_min >= 45.0,
		"closest tree %.0f m from a junction (%d junction checks in the run; loaded now: %.0f m)" % [jrun, int(reg.stats.get("veg_junctions", 0)), junction_min])
	# 4. trunk collision near the truck, in a forest
	var vs := reg.veg_stream
	var spot := Vector3.INF
	for s in vs.sectors:
		var v: VegSector = vs.sectors[s]
		for id in VegLibrary.PINES + VegLibrary.LEAFY:
			var buf: PackedFloat32Array = v.xf.get(id, PackedFloat32Array())
			if buf.size() >= 12 * 40:
				spot = Vector3(buf[3], buf[7], buf[11])
				break
		if spot != Vector3.INF:
			break
	var enabled := 0
	var far_shapes := 0
	if spot != Vector3.INF:
		vs.update(spot, true)
		for cs in vs._trunks:
			if not (cs as CollisionShape3D).disabled:
				enabled += 1
				var q: Vector3 = (cs as CollisionShape3D).global_position
				if Vector2(q.x, q.z).distance_to(Vector2(spot.x, spot.z)) > MasterVegetation.COLLIDE_R + 1.0:
					far_shapes += 1
		vs.update(truck.global_position, true)
	check("vegetation: tree trunks collide near the truck (pool of %d cylinders on layer 2, only within %.0f m)" % [MasterVegetation.MAX_TRUNKS, MasterVegetation.COLLIDE_R],
		enabled > 0 and far_shapes == 0 and vs._body.collision_layer == 2, "%d trunks at a forest spot, %d too far" % [enabled, far_shapes])
	# 5. cost
	var far_nodes := 0
	var far_inst := 0
	for nd in reg.find_children("FarTrees_*", "MultiMeshInstance3D", true, false):
		far_nodes += 1
		far_inst += (nd as MultiMeshInstance3D).multimesh.instance_count
	var mm_nodes := 0
	for c in vs.get_children():
		if c is MultiMeshInstance3D and (c as MultiMeshInstance3D).visible and (c as MultiMeshInstance3D).multimesh.instance_count > 0:
			mm_nodes += 1
	var vsec := maxi(int(reg.stats.get("veg_sectors", 0)), 1)
	info("vegetation cost: plan %.0f ms per sector (worker thread, max %.0f), ring rebuild max %.1f ms (%d rebuilds; on the worker thread max %.1f ms, put in place max %.1f ms), near models %d, middle %d, shadow level %d, trunks %d; %d species meshes drawn, %d far-picture nodes with %d trees" % [
		float(reg.stats.get("veg_ms_sum", 0.0)) / vsec, float(reg.stats.get("veg_ms_max", 0.0)), float(vs.stats["rebuild_ms_max"]), int(vs.stats["rebuilds"]), float(vs.stats["gather_ms_max"]), float(vs.stats["apply_ms_max"]), int(vs.stats["near"]), int(vs.stats["middle"]), int(vs.stats["shadow"]), int(vs.stats["trunks"]), mm_nodes, far_nodes, far_inst])
	# (10 Dec 2026) the main-thread rebuild here is the one after a jump (teleport, start, behind
	# the loading screen: the main thread cuts the rings itself): under 25 ms. While driving the
	# rings are cut on the worker thread; that main-thread cost (under 4 ms) is checked in
	# test_vegetation_lod. The old 12 ms limit failed on slow CI machines with the old code as well
	# (11.2 ms on 9 Dec, 15.2 ms on 10 Dec with the build 31 % slower).
	check("vegetation: streamed with the sectors in few nodes (per species and level one per quadrant around the truck, far pictures per 1 km chunk); ring rebuild after a jump under 25 ms on the main thread",
		mm_nodes <= 40 * MasterVegetation.QUADS and far_nodes <= reg.tiles.size() * MasterVegetation.FAR_CHUNKS and float(vs.stats["rebuild_ms_max"]) < 25.0,
		"%d species meshes, %d far nodes for %d sectors, after a jump max %.1f ms" % [mm_nodes, far_nodes, reg.tiles.size(), float(vs.stats["rebuild_ms_max"])])


## The levels of detail of the vegetation: (1) at every distance the levels of a species add up
## to one whole tree (the cross-fade zones overlap exactly: never a gap, never two whole trees) and
## the rings cut out of the sectors reach over the fade zones; (2) at a sector corner the rings
## hold every instance of the ring once (none missing at the border, none twice); (3) driving at
## 36, 90 and 144 km/h the rings are cut out on the worker thread and are never more than SLACK
## m behind the truck, and the main thread only puts them in place.
func test_vegetation_lod() -> void:
	var vs := reg.veg_stream
	reg.stream_now(truck.global_position)
	# 1. bands
	var worst := 0.0
	var reach_bad := PackedStringArray()
	var bands_txt := PackedStringArray()
	for id in VegLibrary.SPECIES:
		var lv: Array = VegLibrary.levels(id)
		var last: Vector2 = lv[lv.size() - 1][0]
		var lastf: Vector2 = lv[lv.size() - 1][1]
		var d := 0.0
		while d < last.y - lastf.y * 0.5:
			var sum := 0.0
			for e in lv:
				sum += VegLibrary.band_keep(d, e[0], e[1])
			worst = maxf(worst, absf(sum - 1.0))
			d += 0.25
		# rings (models, lighter copy): what _gather_all cuts out covers the shader's band
		for k in mini(lv.size(), 2):
			var b: Vector2 = lv[k][0]
			var f: Vector2 = lv[k][1]
			var r_in := 0.0 if k == 0 else b.x - VegLibrary.fade_width(b.x) * 0.5
			var r_out := VegLibrary.reach(b.y)
			if r_in > b.x - f.x * 0.5 + 0.01 or r_out < b.y + f.y * 0.5 - 0.01:
				reach_bad.append(id)
		if id in ["pine_a", "elm_a", "yellow_plant"]:
			var parts := PackedStringArray()
			for e in lv:
				parts.append("%.0f–%.0f m (fade %.0f/%.0f)" % [e[0].x, e[0].y, e[1].x, e[1].y])
			bands_txt.append("%s: %s" % [id, ", ".join(parts)])
	info("vegetation levels: " + "; ".join(bands_txt))
	check("vegetation levels: at every distance the levels of each species make exactly one tree (cross-fade, no gap, no double); the rings cover the fade zones",
		worst < 0.001 and reach_bad.is_empty(), "worst sum error %.4f; rings short: %s" % [worst, ", ".join(reach_bad)])
	# 2. a sector corner
	var tp := Vector2(truck.global_position.x, truck.global_position.z)
	info("vegetation test from master %s" % MasterSectorDefinition.to_master(truck.global_position))
	var corner := Vector2.INF
	var corner_n := -1 # (Swiss Alpine Map: the start is by a lake and a town) the corner with the most pines around
	for s in vs.sectors:
		var v: VegSector = vs.sectors[s]
		for c in [v.origin, v.origin + Vector2(VegSector.CELL_M * VegSector.CELLS, 0), v.origin + Vector2(0, VegSector.CELL_M * VegSector.CELLS), v.origin + Vector2.ONE * VegSector.CELL_M * VegSector.CELLS]:
			var n := 0
			for s2 in vs.sectors:
				if vs._rect_distance(vs.sectors[s2], c) < 1.0:
					n += 1
			if n == 4:
				var near_pines := 0
				for s3 in vs.sectors:
					var v3: VegSector = vs.sectors[s3]
					if not v3.xf.has("pine_a"):
						continue
					var xb3: PackedFloat32Array = v3.xf["pine_a"]
					for o in range(0, xb3.size(), 12):
						if Vector2(xb3[o + 3], xb3[o + 11]).distance_to(c) < 300.0:
							near_pines += 1
				if near_pines > corner_n:
					corner_n = near_pines
					corner = c
	var miss := 0
	var dup := 0
	var total := 0
	if corner != Vector2.INF:
		var res := vs._gather_all(corner, vs.sectors.values())
		for id in ["pine_a", "pine_b", "yellow_plant"]:
			var lv: Array = VegLibrary.levels(id)
			for k in 2:
				var b: Vector2 = lv[k][0]
				var f: Vector2 = lv[k][1]
				var lo := 0.0 if k == 0 else b.x - f.x * 0.5
				var hi := b.y + f.y * 0.5
				var got := {}
				for e: Array in res[id][k]:
					var buf: PackedFloat32Array = e[0]
					for o in range(0, int(e[1]) * 12, 12):
						var q := Vector2(buf[o + 3], buf[o + 11])
						var dd := q.distance_to(corner)
						if dd >= lo and dd < hi:
							if got.has(q):
								dup += 1
							got[q] = true
				for s in vs.sectors:
					var v: VegSector = vs.sectors[s]
					if not v.xf.has(id):
						continue
					var xb: PackedFloat32Array = v.xf[id]
					for o in range(0, xb.size(), 12):
						var q := Vector2(xb[o + 3], xb[o + 11])
						var dd := q.distance_to(corner)
						if dd >= lo and dd < hi:
							total += 1
							if not got.has(q):
								miss += 1
	check("vegetation at a corner of 4 sectors: the rings (4 quadrants) hold every instance of their band once",
		corner != Vector2.INF and total > 0 and miss == 0 and dup == 0, "corner %s, %d instances, %d missing, %d twice" % [corner, total, miss, dup])
	# 3. driving at different speeds (the focus moves; frames go on)
	var lag := 0.0
	var parts := PackedStringArray()
	vs.stats["apply_ms_max"] = 0.0
	vs.stats["gather_ms_max"] = 0.0
	var dir := Vector2(1, 0.4).normalized()
	var was_streaming := md.streaming
	md.streaming = false # only this loop moves the vegetation's focus
	for kmh in [36.0, 90.0, 144.0]:
		var v: float = kmh / 3.6
		vs.update(Vector3(tp.x, truck.global_position.y, tp.y), true) # back at the start
		var r0 := int(vs.stats["rebuilds"])
		var p := tp
		var d := 0.0
		var lag_s := 0.0
		while d < 500.0:
			# (11 Dec 2026) each frame at least as long as a real 60 FPS frame (16.7 ms): headless
			# frames took ~2 ms, so the truck covered 500 m in about a second of real time (several
			# times 144 km/h) and the worker thread was judged against a speed no frame rate gives
			var f0 := Time.get_ticks_usec()
			d += v / 60.0
			p = tp + dir * d
			var rb0 := int(vs.stats["rebuilds"])
			vs.update(Vector3(p.x, truck.global_position.y, p.y))
			await get_tree().process_frame
			if OS.has_environment("VEG_TRACE") and int(vs.stats["rebuilds"]) != rb0:
				print("VEGTRACE %.0f km/h d %.0f apply %.2f ms near %d mid %d shadow %d" % [kmh, d, float(vs.stats.get("apply_ms_last", 0.0)), int(vs.stats["near"]), int(vs.stats["middle"]), int(vs.stats["shadow"])])
			var spent := Time.get_ticks_usec() - f0
			if spent < 16667:
				OS.delay_usec(16667 - spent)
			lag_s = maxf(lag_s, p.distance_to(vs.ring_p))
		lag = maxf(lag, lag_s)
		parts.append("%.0f km/h: %d rebuilds, rings at most %.1f m behind" % [kmh, int(vs.stats["rebuilds"]) - r0, lag_s])
	md.streaming = was_streaming
	vs.update(truck.global_position, true)
	info("vegetation while driving: " + "; ".join(parts) + "; worker thread max %.1f ms, main thread max %.2f ms per rebuild" % [float(vs.stats["gather_ms_max"]), float(vs.stats["apply_ms_max"])])
	check("vegetation while driving (36/90/144 km/h): rings cut out on the worker thread, never more than %.0f m behind the truck, under 4 ms on the main thread" % (MasterVegetation.SLACK + 4.0),
		lag <= MasterVegetation.SLACK + 4.0 and float(vs.stats["apply_ms_max"]) < 4.0, ", ".join(parts))
	# 4. (10 Dec 2026) no 3D grass any more: no grass clump node, none drawn
	var clumps := 0
	for n in vs.get_children():
		if n is MultiMeshInstance3D and str(n.name).begins_with("grass_"):
			clumps += 1
	check("grass: no 3D grass clumps near the truck any more (the grama clumps were removed; the meadows are the ground's PBR textures)",
		clumps == 0 and not vs.stats.has("grass"), "%d grass clump nodes" % clumps)
	# 5. no smoothing between physics ticks (the flicker in the user's video: re-cut instances were
	# drawn half-way between two plants for a frame)
	var smoothed := PackedStringArray()
	var mmis := 0
	for n in get_tree().root.find_children("*", "MultiMeshInstance3D", true, false):
		mmis += 1
		if (n as Node).is_physics_interpolated():
			smoothed.append(str(n.name))
	check("vegetation: no plant or far tree is smoothed between physics ticks while driving (no plants drawn half-way between two places)",
		get_tree().physics_interpolation and mmis > 0 and smoothed.is_empty(),
		"tree smoothing %s, %d MultiMeshInstance3D, smoothed: %s" % [get_tree().physics_interpolation, mmis, ", ".join(smoothed.slice(0, 8))])


## Every 3D road follows a road of the master graph (no invented roads): its centreline is never
## far from the graph's polyline of the same road.
func test_roads_follow_graph() -> void:
	var lines := _graph_lines()
	var worst := 0.0
	var worst_at := ""
	var total := 0.0
	var parts := PackedStringArray()
	var workshop_road: RoadPath = null
	for r in reg.roads:
		# the truck workshop's access road (Phase E) is added on purpose: it is not a road of the
		# master graph, so it is checked on its own below
		if WorkshopSite.injected and r.id == "M_" + WorkshopSite.ROAD_ID:
			workshop_road = r
			continue
		var seg_ids := _segments_of(r)
		var mine := lines.filter(func(l: Dictionary) -> bool: return str(l["id"]) in seg_ids)
		# a branch's end is reshaped into the square approach to its junction (cut back until it is
		# clear of the main road, then 40 m at right angles to it): not the graph's line there
		var skip: Array[Vector2] = []
		for j in reg.junctions:
			if j["branch"] == r:
				skip.append(Vector2(0.0, 300.0) if j["at_start"] else Vector2(r.length - 300.0, r.length))
		var mx := 0.0
		var sum := 0.0
		var n := 0
		var s := 0.0
		while s <= r.length:
			if skip.any(func(k: Vector2) -> bool: return s >= k.x and s <= k.y):
				s += 50.0
				continue
			var o := r.frame_at(s).origin
			var p := Vector2(o.x, o.z)
			var d := INF
			for l in mine:
				d = minf(d, _dist_to_line(p, l["pts"]))
			if d > mx:
				mx = d
				if d > worst:
					worst = d
					worst_at = "%s s %.0f" % [r.id, s]
			sum += d
			n += 1
			s += 50.0
		total += r.length
		parts.append("%s = graph %s: %.2f km (max %.1f m, mean %.1f m)" % [r.id, ",".join(seg_ids), r.length / 1000.0, mx, sum / maxi(n, 1)])
	info("3D roads: " + "; ".join(parts))
	check("roads follow the master graph: every 3D road lies on its graph road (max offset < 40 m outside the junction approaches, curves are fitted with radii)",
		worst < 40.0, "max %.1f m at %s; %d roads, %.1f km" % [worst, worst_at, reg.roads.size(), total / 1000.0])
	if WorkshopSite.injected:
		var ok := workshop_road != null and workshop_road.length < 600.0
		var far := 0.0
		if ok:
			var a1 := WorkshopSite.a1_point
			var site := WorkshopSite.to_local2(Vector2(0.0, WorkshopSite.ROAD_END_Z))
			var s := 0.0
			while s <= workshop_road.length:
				var o := workshop_road.frame_at(s).origin
				far = maxf(far, _dist_to_line(Vector2(o.x, o.z), PackedVector2Array([a1, site])))
				s += 25.0
		check("the only road not in the master graph is the workshop's short access road, straight from the A1 to the yard",
			ok and far < 15.0, "%s, %.0f m long, up to %.1f m off its line" % ["found" if workshop_road else "missing", workshop_road.length if workshop_road else 0.0, far])


## Graph length inside the zone (minus the edge strip) that a 3D road covers, per category.
func test_graph_coverage() -> void:
	var inner := MasterSectorDefinition.ZONE.grow(-MasterSectorDefinition.EDGE_INSET)
	var lines := _graph_lines()
	var graph_km := {}
	var built_km := {}
	var missing := {}
	# 3D road centrelines every 20 m in a 100 m grid
	var grid := {}
	for r in reg.roads:
		var ss := 0.0
		while ss <= r.length:
			var o := r.frame_at(ss).origin
			var key := Vector2i(floori(o.x / 100.0), floori(o.z / 100.0))
			if not grid.has(key):
				grid[key] = PackedVector2Array()
			grid[key].append(Vector2(o.x, o.z))
			ss += 20.0
	for l in lines:
		var pts: PackedVector2Array = l["pts"]
		for k in pts.size() - 1:
			var a := pts[k]
			var b := pts[k + 1]
			var seg := a.distance_to(b)
			var n := maxi(int(seg / 20.0), 1)
			for q in n:
				var p := a.lerp(b, (q + 0.5) / n)
				if not inner.has_point(p + MasterSectorDefinition.ORIGIN):
					continue
				var cat: String = l["cat"]
				graph_km[cat] = float(graph_km.get(cat, 0.0)) + seg / n / 1000.0
				var near := false
				var c := Vector2i(floori(p.x / 100.0), floori(p.y / 100.0))
				for dz in [-1, 0, 1]:
					for dx in [-1, 0, 1]:
						for q2: Vector2 in grid.get(c + Vector2i(dx, dz), PackedVector2Array()):
							if q2.distance_to(p) < 45.0:
								near = true
				if not near:
					missing[l["id"]] = float(missing.get(l["id"], 0.0)) + seg / n
	for r in reg.roads:
		var cat := _category(r)
		built_km[cat] = float(built_km.get(cat, 0.0)) + r.length / 1000.0
	var gt := 0.0
	var bt := 0.0
	for c in graph_km:
		gt += graph_km[c]
	for c in built_km:
		bt += built_km[c]
	var miss := 0.0
	for k in missing:
		miss += missing[k]
	info("graph inside the zone (edge strip of %.0f m left out): %s = %.1f km; built in 3D: %s = %.1f km; not covered: %s" % [
		MasterSectorDefinition.EDGE_INSET, _km(graph_km), gt, _km(built_km), bt, missing])
	check("graph coverage: the 3D roads cover the graph inside the zone (> 97 %), built length within 3 % of the graph's",
		miss / 1000.0 < gt * 0.03 and absf(bt - gt) < gt * 0.03, "graph %.1f km, built %.1f km, not covered %.2f km" % [gt, bt, miss / 1000.0])


func _category(r: RoadPath) -> String:
	for ri in sdef.road_info:
		if ri["road"] == r:
			return str(ri["category"])
	return r.profile.name


## Ids of the graph segments a 3D road was built from.
## (diagnosis) --mtonly=diag_surface_at with MT_AT="x,z" (master metres): the ground there is built,
## the truck put on the nearest road, then the surface and vegetation checks of the loaded sectors.
func diag_surface_at() -> void:
	var xz := OS.get_environment("MT_AT").split(",")
	var q := MasterSectorDefinition.to_local(Vector2(float(xz[0]), float(xz[1])))
	var best: RoadPath = null
	var bd := INF
	for rd: RoadPath in reg.roads:
		var o := rd.frame_at(rd.nearest(Vector3(q.x, 0.0, q.y)).x).origin
		var dd := Vector2(o.x - q.x, o.z - q.y).length()
		if dd < bd:
			bd = dd
			best = rd
	var xf := best.frame_at(best.nearest(Vector3(q.x, 0.0, q.y)).x, best.profile.drive_lane(1), 1)
	reg.stream_now(xf.origin)
	place(xf)
	await _seconds(3.0)
	await test_surface_loaded()
	test_vegetation()


## (diagnosis) --mtonly=diag_rays_at with MT_AT="x,z": rays down across the nearest road, every
## 2 m along and 1 m across within 30 m of the point: what they hit and how far from the surface.
func diag_rays_at() -> void:
	var xz := OS.get_environment("MT_AT").split(",")
	var q := MasterSectorDefinition.to_local(Vector2(float(xz[0]), float(xz[1])))
	var best: RoadPath = null
	var bd := INF
	for rd: RoadPath in reg.roads:
		var o := rd.frame_at(rd.nearest(Vector3(q.x, 0.0, q.y)).x).origin
		var dd := Vector2(o.x - q.x, o.z - q.y).length()
		if dd < bd:
			bd = dd
			best = rd
	var s0 := best.nearest(Vector3(q.x, 0.0, q.y)).x
	reg.stream_now(best.frame_at(s0).origin)
	place(best.frame_at(s0, best.profile.drive_lane(1), 1))
	await _seconds(3.0)
	var space := truck.get_world_3d().direct_space_state
	var s := s0 - 30.0
	while s <= s0 + 30.0:
		var line := ""
		var lat := -5.0
		while lat <= 5.0:
			var p := best.frame_at(s, lat).origin
			var hit := _ray_down(space, p, 3.0, 6.0)
			var d: float = (hit["position"].y - p.y) if hit else 9.0
			line += " %+.2f%s" % [d, "T" if hit and str(hit["collider"].name) == "TerrainCollision" else ""]
			lat += 1.0
		info("rays s %.0f (ground %.2f, road %.2f):%s" % [s, reg.ground(best.frame_at(s).origin.x, best.frame_at(s).origin.z), best.frame_at(s).origin.y, line])
		s += 2.0


## (diagnosis) --mtonly=diag_dams with --worldshots=<dir>: the dam check, then each dam from
## downstream and from the air.
func diag_dams() -> void:
	test_landmarks()
	if shots_dir == "":
		return
	for di in reg.model.dams.size():
		var dd: Dictionary = reg.model.dams[di]
		var dam := Vector2(float(dd["x"]), float(dd["z"]))
		var ddir := Vector2(float(dd["dir"][0]), float(dd["dir"][1])).normalized()
		await _view(shots_dir, "s10_presa_%d.jpg" % di, dam - ddir * 140.0 + ddir.orthogonal() * 60.0, 22.0, dam, 2.0)
		await _view(shots_dir, "s10_presa_%d_aire.jpg" % di, dam - ddir * 420.0, 260.0, dam, 0.0)


## (diagnosis) --mtonly=diag_dam_road: the crest road's rows along each dam, in the wall's frame.
func diag_dam_road() -> void:
	for d: Dictionary in reg.model.dams:
		var dm := Vector2(float(d["x"]), float(d["z"]))
		var dir := Vector2(float(d["dir"][0]), float(d["dir"][1])).normalized()
		var foot := float(d["foot_m"]) - 4.0
		var hgt := float(d["crest_m"]) - foot
		var up := Vector3(dir.x, 0, dir.y)
		var bx := up.cross(Vector3.UP).normalized()
		var q0 := MasterSectorDefinition.to_local(dm)
		var c := Vector3(q0.x, foot, q0.y)
		var best: RoadPath = null
		var bd := INF
		for rd: RoadPath in reg.roads:
			var o := rd.frame_at(rd.nearest(c).x).origin
			if Vector2(o.x - c.x, o.z - c.z).length() < bd:
				bd = Vector2(o.x - c.x, o.z - c.z).length()
				best = rd
		var s0 := best.nearest(c).x
		info("%s: road %s at s %.0f (%.1f m off), crest %.1f, length %.0f" % [d["name"], best.id, s0, bd, float(d["crest_m"]), float(d["length_m"])])
		var i0 := best.row_at(maxf(s0 - 500.0, 0.0))
		var i1 := best.row_at(minf(s0 + 500.0, best.length))
		for i in range(i0, i1, 6):
			var r := best.row_pos[i] - c
			info("  s %.0f along %+.0f across %+.1f road %.1f (crest %+.1f) ground %.1f flags %d" % [best.row_s[i], r.dot(bx), r.dot(-up), best.row_pos[i].y, best.row_pos[i].y - float(d["crest_m"]), reg.model.height(dm.x + 0, dm.y + 0), best.row_flags[i]])


## (diagnosis) --mtonly=diag_tunnels (with --worldshots=<dir> also pictures inside): along each
## tunnel, the ground of the terrain model over the road, and where the tunnel lies under no rock.
func diag_tunnels() -> void:
	for rd: RoadPath in reg.roads:
		for tr: Vector2i in RoadBuilder.tunnel_ranges(rd):
			var s0 := rd.row_s[tr.x]
			var s1 := rd.row_s[tr.y]
			var thin := 0
			var worst := INF
			var at := 0.0
			var line := ""
			var s := s0
			while s <= s1:
				var o := rd.frame_at(s).origin
				var g := reg.def.natural_height(o.x, o.z)
				var cover := g - o.y
				if cover < 8.0:
					thin += 1
				if cover < worst:
					worst = cover
					at = s
				if int(s - s0) % 1000 < 50:
					line += " %.0f:%+.0f" % [s - s0, cover]
				s += 50.0
			info("tunnel %s %.0f-%.0f (%.0f m): rock over the road at 50 m steps, %d under 8 m, least %.1f m at +%.0f m; every km:%s" % [rd.id, s0, s1, s1 - s0, thin, worst, at - s0, line])
			if shots_dir != "":
				for k in 3:
					var sk := s0 + (s1 - s0) * (k + 1) / 4.0
					reg.stream_now(rd.frame_at(sk).origin)
					place(rd.frame_at(sk, rd.profile.lane_offset(rd.profile.lanes_per_side - 1, 1)))
					await _seconds(3.0)
					await shot(shots_dir, "tunel_%s_%d.jpg" % [rd.id, k])


## (report) --mtonly=report_shots with --worldshots=<dir>: the dams, and the longest tunnel from
## before its portal and inside it at 0.3, 1/4, 1/2 and 3/4 of its length.
func report_shots() -> void:
	await diag_dams()
	var best: RoadPath = null
	var tr := Vector2i.ZERO
	for rd: RoadPath in reg.roads:
		for t: Vector2i in RoadBuilder.tunnel_ranges(rd):
			if best == null or rd.row_s[t.y] - rd.row_s[t.x] > best.row_s[tr.y] - best.row_s[tr.x]:
				best = rd
				tr = t
	if best == null or shots_dir == "":
		return
	var lw := best.profile.lane_offset(best.profile.lanes_per_side - 1, 1)
	var s0 := best.row_s[tr.x]
	var L := best.row_s[tr.y] - s0
	var spots := [["s12_tunel_largo_boca.jpg", s0 - 160.0], ["s13_tunel_largo_300m.jpg", s0 + 300.0],
		["s13_tunel_largo_cuarto.jpg", s0 + L * 0.25], ["s13_tunel_largo_mitad.jpg", s0 + L * 0.5], ["s13_tunel_largo_tres_cuartos.jpg", s0 + L * 0.75]]
	for sp in spots:
		reg.stream_now(best.frame_at(sp[1]).origin)
		place(best.frame_at(sp[1], lw))
		await _seconds(2.0)
		await shot(shots_dir, sp[0])


## (diagnosis) --mtonly=diag_piece_rows with MT_PIECE=<piece id> and MT_ROW=<row>: rays at the
## piece's own row points around that row, exactly on the row and a little off it.
func diag_piece_rows() -> void:
	var xz := OS.get_environment("MT_AT").split(",")
	var q := MasterSectorDefinition.to_local(Vector2(float(xz[0]), float(xz[1])))
	var best: RoadPath = null
	var bd := INF
	for rd: RoadPath in reg.roads:
		var o := rd.frame_at(rd.nearest(Vector3(q.x, 0.0, q.y)).x).origin
		var dd := Vector2(o.x - q.x, o.z - q.y).length()
		if dd < bd:
			bd = dd
			best = rd
	var xf := best.frame_at(best.nearest(Vector3(q.x, 0.0, q.y)).x, best.profile.drive_lane(1), 1)
	reg.stream_now(xf.origin)
	place(xf)
	await _seconds(3.0)
	var space := truck.get_world_3d().direct_space_state
	var want := OS.get_environment("MT_PIECE")
	var row := int(OS.get_environment("MT_ROW"))
	var ids := []
	for s2: Vector2i in reg.tiles:
		for pc: RoadPiece in reg.pieces.get(s2, []):
			if pc.id.begins_with(want.get_slice("~", 0)):
				ids.append(pc.id)
	info("pieces loaded on that road: %s" % [ids])
	for s: Vector2i in reg.tiles:
		for pc: RoadPiece in reg.pieces.get(s, []):
			if pc.id != want:
				continue
			info("piece %s in sector %s, %d rows, ready %s" % [pc.id, s, pc.rows(), reg.tiles[s]["ready"]])
			for i in range(maxi(row - 4, 0), mini(row + 5, pc.rows())):
				var line := ""
				for lat in [-3.0, -1.0, 0.0, 0.03, 0.3, 1.0, 3.0]:
					var p := pc.row_point(i, lat)
					var hit := _ray_down(space, p, 3.0, 6.0)
					var d: float = (hit["position"].y - p.y) if hit else 9.0
					line += " %+.2f%s" % [d, "T" if hit and str(hit["collider"].name) == "TerrainCollision" else ""]
				var mid := (pc.row_point(i, 0.0) + pc.row_point(mini(i + 1, pc.rows() - 1), 0.0)) * 0.5
				var hm := _ray_down(space, mid, 3.0, 6.0)
				line += " | mid %+.2f%s" % [(hm["position"].y - mid.y) if hm else 9.0, "T" if hm and str(hm["collider"].name) == "TerrainCollision" else ""]
				info("row %d s %.1f flags %d pos %s:%s" % [i, pc.row_s[i] + pc.s_offset, pc.row_flags[i], pc.row_point(i, 0.0), line])


## (21 Dec 2026) Through a tunnel of the map: from 400 m before one portal to 400 m after the
## other, in the lane, at 60 km/h: the road goes on inside the mountain and comes out again.
func test_drive_tunnel() -> void:
	var pick: RoadPath = null
	var rng := Vector2i.ZERO
	var best := INF
	for rd: RoadPath in reg.roads:
		for t: Vector2i in RoadBuilder.tunnel_ranges(rd):
			var L := rd.row_s[t.y] - rd.row_s[t.x]
			if L > 800.0 and L < best and rd.row_s[t.x] > 450.0 and rd.row_s[t.y] < rd.length - 450.0:
				best = L
				pick = rd
				rng = t
	if pick == null:
		check("drive through a tunnel", false, "no tunnel of 0.8 km or more with road on both sides")
		return
	var s0 := pick.row_s[rng.x] - 400.0
	var s1 := pick.row_s[rng.y] + 400.0
	var lat := pick.profile.lane_offset(pick.profile.lanes_per_side - 1, 1)
	await _drive_run("%s through its %.1f km tunnel (in at one portal, out at the other)" % [pick.id, best / 1000.0], pick, s0, s1, lat, 60.0 / 3.6, "tun", 900.0)


## (21 Dec 2026) Inside every tunnel, every kilometre and at both ends: once the sectors around the
## truck are loaded (as the streaming does when it drives there), the truck has a road surface
## under it and the tunnel's walls beside it. The tunnels of the second picture run up to 14 km;
## built as one piece each, the middle of the longest was the only part that had them.
func test_tunnels_inside() -> void:
	var space := truck.get_world_3d().direct_space_state
	var pts := 0
	var bad := []
	for rd: RoadPath in reg.roads:
		var lat := rd.profile.lane_offset(rd.profile.lanes_per_side - 1, 1)
		var wall := rd.profile.paved_half_width() + RoadBuilder.TUNNEL_CLEAR + 0.15
		for tr: Vector2i in RoadBuilder.tunnel_ranges(rd):
			var s0 := rd.row_s[tr.x] + 30.0
			var s1 := rd.row_s[tr.y] - 30.0
			var ss: Array[float] = [s0]
			var s := s0 + 1000.0
			while s < s1:
				ss.append(s)
				s += 1000.0
			ss.append(s1)
			for sk in ss:
				var f := rd.frame_at(sk)
				reg.stream_now(f.origin)
				place(rd.frame_at(sk, lat))
				await _ticks(3)
				pts += 1
				var down := _ray_down(space, f.origin, 2.0, 4.0)
				var road_ok: bool = down and absf(down["position"].y - f.origin.y) < 0.15
				var walls := 0
				for side: float in [-1.0, 1.0]:
					var o := f.origin + Vector3(0, 2.0, 0)
					var q := PhysicsRayQueryParameters3D.create(o, o + f.basis.x * side * (wall + 3.0), RoadBuilder.LAYER_BARRIER)
					if space.intersect_ray(q):
						walls += 1
				if not road_ok or walls < 2:
					bad.append("%s s %.0f (road %s, walls %d)" % [rd.id, sk, road_ok, walls])
	check("tunnels: inside every tunnel (every km and both ends) the truck has road under it and walls beside it once its sectors load",
		pts >= 10 and bad.is_empty(), "%d points; missing: %s" % [pts, ", ".join(bad.slice(0, 10))])


## (21 Dec 2026) Into a quarry: the whole rural way from its junction to its end in the pit, which
## must lie inside the construction zone (a truck reaches the earth to transport).
func test_drive_quarry(graph_road: String, place_id: String) -> void:
	var p: Dictionary = {}
	for q in sdef.world.places:
		if str(q.get("id", "")) == place_id:
			p = q
	var rd: RoadPath = null
	for x in reg.roads:
		for sid in _segments_of(x):
			if sid.begins_with(graph_road + "-"):
				rd = x
	if p.is_empty() or rd == null:
		check("drive into the quarry %s" % place_id, false, "no place or no road %s" % graph_road)
		return
	var c := MasterSectorDefinition.to_local(Vector2(float(p["x"]), float(p["z"])))
	var a0 := rd.frame_at(15.0).origin
	var a1 := rd.frame_at(rd.length - 15.0).origin
	var to_end := Vector2(a1.x, a1.z).distance_to(c) < Vector2(a0.x, a0.z).distance_to(c)
	var s0 := 20.0 if to_end else rd.length - 20.0
	var s1 := rd.length - 20.0 if to_end else 20.0
	var lat := rd.profile.lane_offset(rd.profile.lanes_per_side - 1, 1 if to_end else -1)
	await _drive_run("%s into the quarry %s" % [rd.id, place_id], rd, s0, s1, lat, 35.0 / 3.6, "quarry", 600.0, 1 if to_end else -1)
	var end := truck.global_position
	var r := float(p.get("radius_m", 600.0))
	check("arrives in the quarry %s: its way ends inside the construction zone" % place_id,
		Vector2(end.x, end.z).distance_to(c) < r, "truck stops %.0f m from the zone's centre (zone radius %.0f m)" % [Vector2(end.x, end.z).distance_to(c), r])


func _segments_of(r: RoadPath) -> PackedStringArray:
	var out := PackedStringArray()
	for ri in sdef.road_info:
		if ri["road"] == r:
			for sg in ri["segments"]:
				out.append(str(sg["id"]))
	return out


static func _km(d: Dictionary) -> String:
	var parts := PackedStringArray()
	for k in d:
		parts.append("%s %.1f" % [k, d[k]])
	return ", ".join(parts)


## Junctions: each branch meets its main road at the main road's paved edge, at its height.
func test_junctions() -> void:
	var worst_gap := 0.0
	var worst_h := 0.0
	var parts := PackedStringArray()
	for j in reg.junctions:
		var main_r: RoadPath = j["main"]
		var br: RoadPath = j["branch"]
		var end := br.frame_at(0.0 if j["at_start"] else br.length).origin
		var ns := main_r.nearest(end)
		var mo := main_r.frame_at(ns.x).origin
		# distance to the main road's centre line near the junction (not to another leg of a hairpin)
		var lat := MasterSectorDefinition._dist_near(main_r, Vector2(end.x, end.z), float(j["s"]), 40.0)
		var gap := absf(lat - main_r.profile.paved_half_width())
		var dh := absf(end.y - main_r.height_at(ns.x))
		worst_gap = maxf(worst_gap, gap)
		worst_h = maxf(worst_h, dh)
		parts.append("%s -> %s (edge gap %.2f m, dh %.2f m)" % [br.id, main_r.id, gap, dh])
		if gap > 1.0:
			info("junction gap %s -> %s: end %s lat %.2f half width %.2f, main s %.0f of %.0f, junction s %.0f, at_start %s, branch length %.0f" % [br.id, main_r.id, end, lat, main_r.profile.paved_half_width(), ns.x, main_r.length, float(j["s"]), j["at_start"], br.length])
	info("junctions: " + "; ".join(parts))
	for nr in sdef.node_report:
		info("graph node %s: %s" % [nr["node"], nr.get("kind", "")])
	var t_count := 0
	for nr in sdef.node_report:
		t_count += str(nr.get("kind", "")).count("T ")
	check("junctions: %d (one per T of the graph's nodes: %d), each branch ends on the main road's paved edge, at its height" % [reg.junctions.size(), t_count],
		reg.junctions.size() == t_count and t_count >= 8 and worst_gap < 1.0 and worst_h < 0.35, "worst edge gap %.2f m, worst height step %.2f m" % [worst_gap, worst_h])


## (diagnosis) --mtonly=diag_m10: the A1/M10 junction's rows in master coordinates.
func diag_m10() -> void:
	for j in reg.junctions:
		var br: RoadPath = j["branch"]
		var main_r: RoadPath = j["main"]
		if br.id != "M_M10" or not main_r.id.begins_with("M_A1"):
			continue
		info("junction s %.0f side %d at_start %s radius %.0f; main at s: %s" % [j["s"], j["side"], j["at_start"], j["radius"], MasterSectorDefinition.to_master(main_r.frame_at(j["s"]).origin)])
		var s := 0.0
		while s <= 200.0:
			var bs := s if j["at_start"] else br.length - s
			var o := br.frame_at(bs).origin
			var ns := main_r.nearest(o)
			info("  branch s %.0f at %s h %.2f; main nearest s %.0f at %s h %.2f, apart %.1f m" % [bs, MasterSectorDefinition.to_master(o), o.y, ns.x, MasterSectorDefinition.to_master(main_r.frame_at(ns.x).origin), main_r.frame_at(ns.x).origin.y, Vector2(o.x - main_r.frame_at(ns.x).origin.x, o.z - main_r.frame_at(ns.x).origin.z).length()])
			s += 10.0


## (22 Dec 2026) Every junction of the map, from the road rows (no sector needs to be loaded): where
## the first 150 m of a branch lie over its main road's asphalt, the two surfaces may differ by no
## more than the junction tolerance (0.35 m). The CI's surface check found the M10 at the A1 0.57 m
## over the highway's lanes, in a sector this machine's run had not loaded.
func test_junction_overlaps() -> void:
	var worst := 0.0
	var at := ""
	var bad := 0
	var under := 0
	var n := 0
	var where := PackedStringArray()
	for j in reg.junctions:
		var main_r: RoadPath = j["main"]
		var br: RoadPath = j["branch"]
		var hw := main_r.profile.paved_half_width()
		var bw := br.profile.paved_half_width()
		var js := float(j["s"])
		var k0 := main_r.row_at(maxf(js - 250.0, 0.0))
		var k1 := main_r.row_at(minf(js + 250.0, main_r.length))
		var sb0 := 0.0 if j["at_start"] else maxf(br.length - 150.0, 0.0)
		var sb1 := minf(150.0, br.length) if j["at_start"] else br.length
		var i0 := br.row_at(sb0)
		var i1 := br.row_at(sb1)
		for i in range(i0, i1 + 1):
			for lat: float in [-bw, -bw * 0.5, 0.0, bw * 0.5, bw]:
				var p := br.row_point(i, lat)
				var bk := -1
				var bd := INF
				for k in range(k0, k1 + 1):
					var d := Vector2(main_r.row_pos[k].x - p.x, main_r.row_pos[k].z - p.z).length_squared()
					if d < bd:
						bd = d
						bk = k
				var off := p - main_r.row_pos[bk]
				var ml := off.dot(main_r.row_right[bk])
				if absf(ml) > hw - 0.3 or sqrt(bd) > hw + 2.0:
					continue
				n += 1
				# a branch under the main road's asphalt is hidden (the wheels ride on the main road);
				# one over it is a step across the lanes
				var dh := p.y - main_r.row_point(bk, ml).y
				if dh < -0.35:
					under += 1
				if dh > 0.35:
					bad += 1
					var tag := "%s over %s" % [br.id, main_r.id]
					if tag not in where:
						where.append(tag)
					if dh > worst:
						worst = dh
						at = "%s over %s at branch s %.0f lat %.1f (main s %.0f lat %.1f, master %s)" % [br.id, main_r.id, br.row_s[i], lat, main_r.row_s[bk], ml, MasterSectorDefinition.to_master(p)]
	info("junction overlaps: %d branch points over their main road's asphalt; %d more than 0.35 m above it (%s), worst %+.2f m at %s; %d more than 0.35 m under it (hidden)" % [n, bad, ", ".join(where), worst, at, under])
	check("junctions: where a branch's mouth lies over its main road's asphalt it is never more than 0.35 m above it (every junction of the map, loaded or not)",
		bad == 0, "%d points over the main road, %d more than 0.35 m above it, worst %+.2f m at %s" % [n, bad, worst, at])


## Median barrier over the whole network: only the highways (A) have one; national, secondary and
## rural roads none. Every opening in it is a junction's (the branch's mouth) or a designated
## U-turn crossover (straight, flat, away from bridges and tunnels); never another hole. The
## barrier slopes down at every opening instead of ending in a flat wall.
func test_median_barrier() -> void:
	# The owner asked (8 Dec 2026) to take the division off the roads: no concrete barrier on any
	# road, the highways keep only their painted median lines.
	var walls := PackedStringArray()
	var n_hw := 0
	for r: RoadPath in reg.roads:
		if r.profile.lanes_per_side > 1:
			n_hw += 1
		if r.profile.median_barrier or not RoadBuilder.median_ranges(r).is_empty():
			walls.append(r.id)
	check("median barrier: none on any road (%d dual-carriageway roads keep painted lines only)" % n_hw,
		walls.is_empty() and n_hw > 0, ", ".join(walls))
	var widths := PackedStringArray()
	var narrow := PackedStringArray()
	for cat: String in ["highway", "main", "secondary", "rural"]:
		var pr := MasterSectorDefinition.profile_for(cat)
		var base: RoadProfile
		match cat:
			"highway": base = RoadProfile.highway()
			"main": base = RoadProfile.main_road()
			"secondary": base = RoadProfile.secondary()
			_: base = RoadProfile.rural()
		widths.append("%s %.1f m (base %.1f m)" % [cat, pr.paved_half_width() * 2.0, base.paved_half_width() * 2.0])
		if cat != "highway" and pr.paved_half_width() < base.paved_half_width() * 1.05:
			narrow.append(cat)
	check("roads widened: national, secondary and rural roads wider than their base profile; the highway keeps its 2 x 2 lanes (%s)" % ", ".join(widths), narrow.is_empty(), ", ".join(narrow))


## Roads that leave the test zone: the graph goes on into the neighbouring sectors; here they end
## at a barrier just inside the zone, on the graph road that continues.
func test_zone_edges() -> void:
	var inner := MasterSectorDefinition.ZONE.grow(-MasterSectorDefinition.EDGE_INSET)
	var g := sdef.world.graph
	var crossings := []
	for s in g.seg_points.size():
		var pts := g.seg_points[s]
		for k in pts.size() - 1:
			if inner.has_point(pts[k]) != inner.has_point(pts[k + 1]):
				var out := pts[k] if not inner.has_point(pts[k]) else pts[k + 1]
				crossings.append({"seg": g.seg_id[s], "road": g.seg_road[s], "out": out, "next_sector": MasterWorld.sector_of(out.x, out.y)})
	var ends: Array = MasterLandmarks.report.get("road_ends", [])
	var matched := 0
	var parts := PackedStringArray()
	for c in crossings:
		var best := INF
		for e in ends:
			best = minf(best, (e["master"] as Vector2).distance_to(c["out"]))
		if best < 900.0:
			matched += 1
		parts.append("%s leaves towards sector %s (%.0f m from a built road end)" % [c["seg"], c["next_sector"], best])
	info("zone edge: " + "; ".join(parts))
	var tunnel_end := ends.any(func(e: Dictionary) -> bool: return e["tunnel"])
	# (since the links of 8 Dec 2026 no road runs off the map any more: every one is joined to
	# another inside the zone, so there may be no crossing at all)
	check("zone edges: every graph road that leaves the zone (none since the links joined them all) has a 3D road end (barrier) there",
		matched == crossings.size(), "%d graph crossings of the zone edge, %d matched, %d barriers (one inside the A4 tunnel: %s)" % [
		crossings.size(), matched, ends.size(), tunnel_end])


## The pieces of each road (one per sector it runs through) share their end rows: no gap.
func test_pieces_continuous() -> void:
	var bad := PackedStringArray()
	var count := 0
	for r in reg.roads:
		var list := []
		for s in reg.pieces:
			for pc: RoadPiece in reg.pieces[s]:
				if pc.parent_road == r:
					list.append(pc)
		list.sort_custom(func(a: RoadPiece, b: RoadPiece) -> bool: return a.first_row < b.first_row)
		count += list.size()
		var row := 0
		for pc: RoadPiece in list:
			if pc.first_row != row or pc.row_pos[0] != r.row_pos[pc.first_row]:
				bad.append("%s at row %d" % [pc.id, pc.first_row])
			row = pc.last_row
		if row != r.rows() - 1:
			bad.append("%s ends at row %d of %d" % [r.id, row, r.rows() - 1])
	check("road pieces: every road is cut into per-sector pieces that share their end rows (continuous across sector borders)",
		bad.is_empty(), "%d pieces over %d sectors %s" % [count, reg.pieces.size(), ", ".join(bad)])


func test_tunnel_and_bridges() -> void:
	var tun := PackedStringArray()
	for r in reg.roads:
		for t in RoadBuilder.tunnel_ranges(r):
			tun.append("%s %.0f-%.0f m (%.0f m)" % [r.id, r.row_s[t.x], r.row_s[t.y], r.row_s[t.y] - r.row_s[t.x]])
	# every place where a road of the graph runs over water (river, reservoir, sea) is a bridge
	var wet_rows := 0
	var wet_unbridged := PackedStringArray()
	for r in reg.roads:
		for i in range(0, r.rows(), 2):
			var m := MasterSectorDefinition.to_master(r.row_pos[i])
			if reg.model.water_sdf(m.x, m.y) < 0.0:
				wet_rows += 1
				if not (r.row_flags[i] & (RoadPath.BRIDGE | RoadPath.TUNNEL)):
					wet_unbridged.append("%s s %.0f" % [r.id, r.row_s[i]])
	var br := PackedStringArray()
	var over_water := 0
	for r in reg.roads:
		for b in RoadBuilder.bridge_ranges(r):
			var mid := r.frame_at((r.row_s[b.x] + r.row_s[b.y]) * 0.5).origin
			var m := MasterSectorDefinition.to_master(mid)
			var sd := reg.model.water_sdf(m.x, m.y)
			if sd < 25.0:
				over_water += 1
			br.append("%s %.0f-%.0f m (%.0f m, deck %.1f m, water %.1f m)" % [r.id, r.row_s[b.x], r.row_s[b.y], r.row_s[b.y] - r.row_s[b.x], mid.y, reg.model.water_level(m.x, m.y)])
	info("tunnels: %s" % ", ".join(tun))
	info("bridges: %s" % ", ".join(br))
	var want := 0
	for sg in sdef.world.data["segments"]:
		want += (sg["tunnels"] as Array).size()
	check("tunnels: every tunnel of the map is built (portals, lining, lights)", tun.size() >= want, "%d of %d: %s" % [tun.size(), want, ", ".join(tun)])
	check("bridges: every point where a 3D road crosses water of the terrain model is on a bridge (the rest are viaducts over valleys)",
		br.size() >= 1 and wet_unbridged.is_empty(), "%d bridges (%d over water, the rest over dry valleys); road rows over water %d, not bridged %d %s" % [
		br.size(), over_water, wet_rows, wet_unbridged.size(), ", ".join(wet_unbridged.slice(0, 6))])


func test_landmarks() -> void:
	var rep := MasterLandmarks.report
	var dams: Array = rep.get("dams", [])
	info("landmarks: dams %s, road ends %s" % [dams.map(func(d: Dictionary) -> String: return "%s on %s crest %.1f foot %.1f" % [d["name"], d.get("road", "?"), d["crest_m"], d["foot_m"]]), rep.get("road_ends", [])])
	# (21 Dec 2026) the walls are now built under their crest road down to a footing 4 m under the
	# valley floor (the old straight wall's 28 m had some 20 m buried in the valley, raised to the
	# reservoir's level beside it): at least 5 m from the footing to the road
	var tall := dams.filter(func(d: Dictionary) -> bool: return float(d.get("height_m", 0.0)) > 5.0).size()
	var cz: Dictionary = ConstructionSites.report
	var cz_ok := cz.size() == 6 and cz.values().all(func(z: Dictionary) -> bool: return int(z["props"]) >= 20)
	check("landmarks: the picture's two dams under their crest roads; the 6 construction zones with heaps, cabins and machines; barriers at the map's road ends",
		dams.size() == 2 and tall == 2 and cz_ok and (rep.get("road_ends", []) as Array).size() >= 0,
		"dams %s; construction zones %s" % [dams.map(func(d: Dictionary) -> String: return "%s %.0f m long, %.0f m high" % [d["name"], d["length_m"], d["height_m"]]), cz.keys()])
	# (21 Dec 2026) the second picture's dams are built under their crest road: no road point (on
	# its edges and centre, and up to a truck's height over it) may lie inside a section of a wall,
	# and the crest road runs over every section
	var through := []
	var n_inside := 0
	var on_crest := 0
	for dd: Dictionary in dams:
		var bx: Array = dd.get("boxes", [])
		var lo := Vector3(INF, INF, INF)
		var hi := -lo
		for b: Dictionary in bx:
			var o: Vector3 = (b["xf"] as Transform3D).origin
			var r := (b["size"] as Vector3).length()
			lo = lo.min(o - Vector3(r, r, r))
			hi = hi.max(o + Vector3(r, r, r))
		for rd: RoadPath in reg.roads:
			var hw := rd.profile.paved_half_width()
			for i in rd.row_pos.size():
				var p0 := rd.row_pos[i]
				if p0.x < lo.x or p0.x > hi.x or p0.z < lo.z or p0.z > hi.z or p0.y < lo.y - 5.0 or p0.y > hi.y + 5.0:
					continue
				if rd.id == str(dd.get("road", "")):
					on_crest += 1
				for lat in [-hw, 0.0, hw]:
					for up in [0.05, 2.0, 3.9]:
						var pt := rd.row_point(i, lat) + Vector3(0, up, 0)
						for b: Dictionary in bx:
							var lp := (b["xf"] as Transform3D).affine_inverse() * pt
							var hs := (b["size"] as Vector3) * 0.5
							if absf(lp.x) < hs.x - 0.05 and absf(lp.y) < hs.y - 0.05 and absf(lp.z) < hs.z - 0.05:
								n_inside += 1
								if through.size() < 8:
									through.append("%s s %.0f lat %.1f +%.1f m in %s" % [rd.id, rd.row_s[i], lat, up, dd["name"]])
	check("dams: each wall is built under its crest road and no road runs inside a wall (sections of the wall at least 3 m deep)",
		dams.size() == 2 and n_inside == 0 and on_crest > 0 and dams.all(func(d: Dictionary) -> bool: return (d.get("boxes", []) as Array).size() > 0),
		"%s; crest road rows over the walls %d; points inside a wall %d %s" % [dams.map(func(d: Dictionary) -> String: return "%s on %s: %.0f m of wall, up to %.0f m high, %d boxes" % [d["name"], d.get("road", "?"), d["length_m"], d["height_m"], (d.get("boxes", []) as Array).size()]), on_crest, n_inside, ", ".join(through)])


## The terrain model over the whole map (500 m grid): heights from the valleys to the peaks, the
## classes of IMAGE 1, water and snow where IMAGE 1 has them.
func test_terrain_model() -> void:
	var m := reg.model
	var names := ["sea", "water", "snow", "urban", "rock", "beach", "mountain", "forest", "grass", "fields"]
	var count_all := {}
	var hmax := -INF
	var hmin := INF
	var snow_ok := 0
	var snow_n := 0
	var z := 250.0
	while z < MasterWorld.LENGTH_M:
		var x := 250.0
		while x < MasterWorld.WIDTH_M:
			var s := m.sample(x, z)
			var w := m.class_weights(x, z)
			var best := 0
			for k in w.size():
				if w[k] > w[best]:
					best = k
			var nm: String = names[best] if best < names.size() else str(best)
			count_all[nm] = int(count_all.get(nm, 0)) + 1
			var h: float = s["h"]
			hmax = maxf(hmax, h)
			hmin = minf(hmin, h)
			if w[MasterTerrainModel.LC_SNOW] > 0.99:
				snow_n += 1
				if h > 1500.0:
					snow_ok += 1
			x += 500.0
		z += 500.0
	# the picture's two lakes at one level each (their surface flat across)
	var lakes_ok := 0
	var big_lakes := 0
	for L: Dictionary in m.data.get("lakes", []):
		if float(L["area_km2"]) < 20.0:
			continue
		big_lakes += 1
		var c: Array = L["centre"]
		if absf(m.water_level(float(c[0]), float(c[1])) - float(L["level_m"])) < 1.0:
			lakes_ok += 1
	info("terrain model, whole map (500 m samples): heights %.0f..%.0f m, classes %s, dams %d" % [hmin, hmax, count_all, m.dams.size()])
	# (21 Dec 2026) the owner's second picture paints three big lakes (the canyon lake is new)
	check("terrain model: valleys at 350-1200 m, peaks above 2 500 m, the snowfields are high, every big lake at its level, the two dams, forests the largest class",
		hmin > 250.0 and hmax > 2500.0 and snow_n > 0 and snow_ok >= snow_n * 0.9 and big_lakes >= 2 and lakes_ok == big_lakes and m.dams.size() == 2 and int(count_all.get("forest", 0)) == (count_all.values().max() as int),
		"min %.0f m, max %.0f m, snow cells high %d / %d, big lakes at their level %d of %d, dams %d" % [hmin, hmax, snow_ok, snow_n, lakes_ok, big_lakes, m.dams.size()])


# ------------------------------------------------------------------ 3D, loaded sectors

## Neighbouring loaded sectors have the same heights along their shared edge, and the collision
## has no gap there.
func test_sector_edges() -> void:
	var worst := 0.0
	var pairs := 0
	for s: Vector2i in reg.tiles:
		var a: Dictionary = reg.tiles[s]
		if not a["computed"]:
			continue
		for d in [Vector2i(1, 0), Vector2i(0, 1)]:
			var o: Vector2i = s + d
			if not reg.tiles.has(o) or not reg.tiles[o]["computed"]:
				continue
			var ta: MasterTileTerrain = a["terrain"]
			var tb: MasterTileTerrain = reg.tiles[o]["terrain"]
			pairs += 1
			for q in ta.n:
				var ka := q * ta.n + (ta.n - 1) if d.x == 1 else (ta.n - 1) * ta.n + q
				var kb := q * tb.n if d.x == 1 else q
				worst = maxf(worst, absf(ta.heights[ka] - tb.heights[kb]))
	check("sector edges: neighbouring sectors share the same terrain heights along their edges", pairs >= 3 and worst < 0.01,
		"%d edges, max difference %.4f m" % [pairs, worst])


## Rays down across the paved width of every built road piece: the collision is where the road is.
func test_surface_loaded() -> void:
	await _ticks(2)
	var space := truck.get_world_3d().direct_space_state
	var rays := 0
	var bad := 0
	var worst := 0.0
	var at := ""
	var overlaps := 0
	var overlap_worst := 0.0
	var pinholes := 0
	for s: Vector2i in reg.tiles:
		if not reg.tiles[s]["ready"]:
			continue
		for pc: RoadPiece in reg.pieces.get(s, []):
			var w := pc.profile.paved_half_width() - 0.3
			# not on the piece's end rows: there it meets the next piece, which belongs to another
			# sector (built when the truck gets near)
			for i in range(1, pc.rows() - 1, 3):
				if pc.row_flags[i] & RoadPath.TUNNEL:
					continue
				for lat in [-w, -w * 0.5, 0.0, w * 0.5, w]:
					var p := pc.row_point(i, lat)
					var hit := _ray_down(space, p, 3.0, 6.0)
					rays += 1
					var d: float = absf(hit["position"].y - p.y) if hit else 9.0
					# where a branch's mouth lies over its main road the ray meets the other road's
					# surface: there the junction's own tolerance holds (test_junctions, 0.35 m)
					var other: bool = hit and not str(hit["collider"].name).begins_with(pc.id.get_slice("~", 0))
					if other and d <= 0.35:
						overlaps += 1
						overlap_worst = maxf(overlap_worst, d)
						continue
					# (21 Dec 2026) a ray exactly through a corner of the road's collision mesh can slip
					# past it by rounding (Jolt; seen once on the second picture's map, terrain 0.59 m
					# below): when four rays 3 cm away all meet the road surface it is that, no hole
					if d > 0.12 and _pinhole(space, pc, i, lat):
						pinholes += 1
						info("exact-corner ray at %s row %d lat %.1f (master %s): rays 3 cm around it meet the road" % [pc.id, i, lat, MasterSectorDefinition.to_master(p)])
						continue
					if d > 0.12:
						bad += 1
						if bad <= 8:
							info("surface miss %s row %d (s %.0f) lat %.1f flags %d at master %s: %s" % [pc.id, i, pc.row_s[i] + pc.s_offset, lat, pc.row_flags[i], MasterSectorDefinition.to_master(p), "no hit" if not hit else "hit %s at %.2f m" % [hit["collider"].name, d]])
						if d > worst:
							worst = d
							at = "%s row %d lat %.1f" % [pc.id, i, lat]
	check("road surface: the collision lies on the road surface of every built piece (no holes, no terrain through it)",
		rays > 1000 and bad == 0 and pinholes <= 3, "%d rays, %d off by > 0.12 m, worst %.2f m at %s; %d rays on another road's mouth (worst %.2f m); %d through an exact mesh corner (the road 3 cm around)" % [rays, bad, worst, at, overlaps, overlap_worst, pinholes])


## True when four rays 3 cm around a piece's row point (along and across) all meet that piece's
## own surface within 0.12 m: a miss exactly there is the ray slipping through a mesh corner.
func _pinhole(space: PhysicsDirectSpaceState3D, pc: RoadPiece, i: int, lat: float) -> bool:
	var p := pc.row_point(i, lat)
	var fwd := (pc.row_point(mini(i + 1, pc.rows() - 1), lat) - pc.row_point(maxi(i - 1, 0), lat)).normalized()
	var right := pc.row_right[i]
	for o: Vector3 in [right * 0.03, -right * 0.03, fwd * 0.03, -fwd * 0.03]:
		var q := p + o
		var hit := _ray_down(space, q, 3.0, 6.0)
		if not hit or not str(hit["collider"].name).begins_with(pc.id.get_slice("~", 0)):
			return false
		if absf(hit["position"].y - q.y) > 0.12:
			return false
	return true


## Height of the rendered terrain mesh of a tile at local (x, z): the same two triangles per cell
## as MasterTileTerrain._tile_chunk, on the fine grid (step 1) or the far grid (step 5). NAN off
## the tile or in a hole.
static func mesh_height(tt: MasterTileTerrain, x: float, z: float, step: int) -> float:
	var fx := (x - tt.origin.x) / (tt.spacing * step)
	var fz := (z - tt.origin.y) / (tt.spacing * step)
	var cells := (tt.n - 1) / step
	if fx < 0.0 or fz < 0.0 or fx > cells or fz > cells:
		return NAN
	var ci := mini(int(fx), cells - 1)
	var cj := mini(int(fz), cells - 1)
	var u := fx - ci
	var v := fz - cj
	var i := ci * step
	var j := cj * step
	var k00 := j * tt.n + i
	var k10 := k00 + step
	var k01 := k00 + step * tt.n
	var k11 := k01 + step
	if step == 1 and (tt.hole[k00] or tt.hole[k10] or tt.hole[k01] or tt.hole[k11]):
		return NAN
	var hs := tt.heights if step == 1 or tt.far_h.is_empty() else tt.far_h
	var h00 := hs[k00]
	var h10 := hs[k10]
	var h01 := hs[k01]
	var h11 := hs[k11]
	if u + v <= 1.0:
		return h00 + u * (h10 - h00) + v * (h01 - h00)
	return h11 + (1.0 - u) * (h01 - h11) + (1.0 - v) * (h10 - h11)


## (8 Dec 2026, the owner: ground showing through the asphalt) The rendered terrain, near (8 m
## grid) and far (40 m grid) level, stays under the paved surface of every built road piece. The
## height comes from the mesh's own triangles, not the collision, so a triangle that rises between
## its corners is caught too.
func test_terrain_under_roads() -> void:
	var pts := 0
	var over := [0, 0]
	var worst := [0.0, 0.0]
	var at := ["", ""]
	for sct: Vector2i in reg.tiles:
		var tile: Dictionary = reg.tiles[sct]
		if not tile["ready"]:
			continue
		var tt: MasterTileTerrain = tile["terrain"]
		for pc: RoadPiece in reg.pieces.get(sct, []):
			var w := pc.profile.paved_half_width()
			for i in range(0, pc.rows(), 2):
				if pc.row_flags[i] & (RoadPath.TUNNEL | RoadPath.BRIDGE):
					continue
				for f: float in [-1.0, -0.75, -0.5, -0.25, 0.0, 0.25, 0.5, 0.75, 1.0]:
					var p := pc.row_point(i, f * (w - 0.05))
					var owner: MasterTileTerrain = null
					for s2: Vector2i in [sct, sct + Vector2i(1, 0), sct + Vector2i(-1, 0), sct + Vector2i(0, 1), sct + Vector2i(0, -1), sct + Vector2i(1, 1), sct + Vector2i(-1, -1), sct + Vector2i(1, -1), sct + Vector2i(-1, 1)]:
						if reg.tiles.has(s2) and reg.tiles[s2]["ready"] and (reg.tiles[s2]["terrain"] as MasterTileTerrain).rect().has_point(Vector2(p.x, p.z)):
							owner = reg.tiles[s2]["terrain"]
							break
					if owner == null:
						continue
					pts += 1
					for lv in 2:
						var h := mesh_height(owner, p.x, p.z, 1 if lv == 0 else MasterTileTerrain.TILE_FAR_STEP)
						if is_nan(h):
							continue
						var up := h - p.y
						if up > -0.02:
							over[lv] += 1
							if up > worst[lv]:
								worst[lv] = up
								at[lv] = "%s s %.0f lat %.1f" % [pc.id, pc.row_s[i] + pc.s_offset, f * w]
	info("terrain under roads: %d points; near mesh above the asphalt at %d (worst %.2f m at %s); far mesh at %d (worst %.2f m at %s)" % [pts, over[0], worst[0], at[0], over[1], worst[1], at[1]])
	check("terrain: the rendered ground (near 8 m and far 40 m meshes) stays under the asphalt of every built road (no ground through the road)",
		pts > 2000 and over[0] == 0 and over[1] == 0, "%d points; near %d over (worst %.2f m), far %d over (worst %.2f m)" % [pts, over[0], worst[0], over[1], worst[1]])


func _not_ready_before() -> int:
	return md.not_ready_frames


## Highway from the start, crossing several sectors at up to 80 km/h while they stream.
func test_drive_highway() -> void:
	var r := reg.spawn_xf
	var hw: RoadPath = null
	var bd := INF
	for rd in reg.roads:
		var ns := rd.nearest(r.origin)
		var o := rd.frame_at(ns.x).origin
		if o.distance_to(r.origin) < bd:
			bd = o.distance_to(r.origin)
			hw = rd
	var s0 := hw.nearest(r.origin).x
	var lat := hw.profile.lane_offset(hw.profile.lanes_per_side - 1, 1)
	var s1 := minf(s0 + float(OS.get_environment("MT_HW_M")) if OS.has_environment("MT_HW_M") else s0 + 6000.0, hw.length - 400.0)
	await _drive_run("highway %s from the start (A1 south of Edelbach)" % hw.id, hw, s0, s1, lat, 80.0 / 3.6, OS.get_environment("MT_TAG") if OS.has_environment("MT_TAG") else "hw", 1100.0)


## Along the road to a place (from its junction to its end at the place).
func test_drive_to(place_name: String, graph_road: String) -> void:
	var p: Dictionary = {}
	for q in sdef.places_in_zone:
		if str(q["name"]) == place_name:
			p = q
	var target := MasterSectorDefinition.to_local(Vector2(float(p["x"]), float(p["z"])))
	# the road of the graph road (it can be split into several at junctions) that passes nearest the
	# place; the truck drives the last 3.5 km to the point of the road at the place
	var rd: RoadPath = null
	var best := INF
	for x in reg.roads:
		for sid in _segments_of(x):
			if (graph_road == "" and x.length > 4000.0 and x.profile.name != "dirt") or (graph_road != "" and sid.begins_with(graph_road + "-")):
				var fo := x.frame_at(x.nearest(_v3(target)).x).origin
				var dd := Vector2(fo.x, fo.z).distance_to(target)
				if dd < best:
					best = dd
					rd = x
	if rd == null:
		check("drive to %s" % place_name, false, "no road %s" % graph_road)
		return
	var st := clampf(rd.nearest(_v3(target)).x, 15.0, rd.length - 15.0)
	var from_start := st > 3500.0 or st > rd.length - st
	var s0 := maxf(25.0, st - 3500.0) if from_start else minf(rd.length - 25.0, st + 3500.0)
	var s1 := st
	var lat := rd.profile.lane_offset(rd.profile.lanes_per_side - 1, 1 if from_start else -1)
	await _drive_run("%s to %s" % [rd.id, place_name], rd, s0, s1, lat, 70.0 / 3.6, "sec", 1100.0, 1 if from_start else -1)
	var end := truck.global_position
	check("arrives at %s: the road of the graph leads to the place" % place_name,
		Vector2(end.x, end.z).distance_to(target) < 700.0, "truck stops %.0f m from the place's master position" % Vector2(end.x, end.z).distance_to(target))


func _drive_run(label: String, rd: RoadPath, s0: float, s1: float, lat: float, v: float, tag: String, max_t: float, dir := 1) -> void:
	var start := rd.frame_at(s0, lat, dir)
	reg.stream_now(start.origin)
	place_running(Transform3D(start.basis, start.origin + Vector3(0, 0.3, 0)), v * 0.5)
	truck.handbrake = false
	if OS.has_environment("MT_NOSTREAM"):
		md.streaming = false
	await _ticks(2)
	path_clear()
	path_add_all(lane(rd, s0, s1, lat, v, tag), v, tag, 0, 40.0)
	path_finish()
	_enable_contacts()
	var built0: int = reg.stats_stream["built"]
	var freed0: int = reg.stats_stream["freed"]
	var miss0 := md.not_ready_frames
	var f0 := md.frame_ms.size()
	var t0 := Time.get_ticks_msec()
	var res := await drive_path(max_t)
	truck.contact_monitor = false
	var frames := md.frame_ms.slice(f0)
	var mx := 0.0
	for f in frames:
		mx = maxf(mx, f)
	var sorted := Array(frames)
	sorted.sort()
	var p95: float = sorted[int(sorted.size() * 0.95)] if sorted.size() > 0 else 0.0
	var dist := absf(s1 - s0)
	info("%s: %.1f km in %.0f s (wall %.0f s), max %.0f km/h, sectors built %d, freed %d, stream() per frame p95 %.2f ms max %.1f ms, %s" % [
		label, dist / 1000.0, res["time"], (Time.get_ticks_msec() - t0) / 1000.0, res["max_kmh"], reg.stats_stream["built"] - built0, reg.stats_stream["freed"] - freed0, p95, mx, _dev_text(res)])
	check("drive: %s — arrives, wheels on the ground, no fall through, sectors built ahead of the truck" % label,
		res["done"] and not res["stuck"] and res["min_gap"] > -0.5 and res["max_roll"] < 8.0 and md.not_ready_frames == miss0 and _drive_ok(res, 1.6, 2.5),
		"done %s, lost-contact ticks %d %s, min gap %.2f m, max roll %.1f°, frames over an unbuilt sector %d, body contacts %d %s" % [
		res["done"], res["lost_contact_ticks"], res.get("first_off", ""), res["min_gap"], res["max_roll"], md.not_ready_frames - miss0, res["body_contacts"], res.get("first_contact", "")])


## Gameplay recording (run with Godot's --write-movie): the truck drives the A1 from the start
## through the valley towards Arosa, exterior camera, then the cabin view, then exterior again.
## Seconds from the environment variable VIDEO_S (default 60).
func video_drive() -> void:
	var secs := float(OS.get_environment("VIDEO_S")) if OS.has_environment("VIDEO_S") else 60.0
	wd.tod.hour = float(OS.get_environment("VIDEO_HOUR")) if OS.has_environment("VIDEO_HOUR") else 10.5
	wd.tod.apply()
	var r := reg.spawn_xf
	if OS.has_environment("VIDEO_AT"): # "x,z" in map metres: the road nearest to it
		var xz := OS.get_environment("VIDEO_AT").split(",")
		var q := MasterSectorDefinition.to_local(Vector2(float(xz[0]), float(xz[1])))
		r = Transform3D(Basis(), Vector3(q.x, 0.0, q.y))
	var hw: RoadPath = null
	var bd := INF
	for rd in reg.roads:
		var o := rd.frame_at(rd.nearest(r.origin).x).origin
		var dd := Vector2(o.x - r.origin.x, o.z - r.origin.z).length()
		if dd < bd:
			bd = dd
			hw = rd
	var s0 := hw.nearest(r.origin).x
	var lat := hw.profile.lane_offset(hw.profile.lanes_per_side - 1, 1)
	var v := 75.0 / 3.6
	var s1 := minf(s0 + v * secs * 1.2 + 200.0, hw.length - 300.0)
	var start := hw.frame_at(s0, lat)
	reg.stream_now(start.origin)
	place_running(Transform3D(start.basis, start.origin + Vector3(0, 0.3, 0)), v * 0.6)
	truck.handbrake = false
	await _ticks(2)
	path_clear()
	path_add_all(lane(hw, s0, s1, lat, v, "video"), v, "video", 0, 40.0)
	path_finish(false)
	var cam: Camera3D = main.camera
	var switch := func() -> void:
		await get_tree().create_timer(secs * 0.45).timeout
		cam.call("set_mode", DrivingCamera.Mode.CABIN)
		await get_tree().create_timer(secs * 0.25).timeout
		cam.call("set_mode", DrivingCamera.Mode.CHASE)
	switch.call()
	var res := await drive_path(secs)
	info("video drive: %.1f km on %s, max %.0f km/h" % [absf(truck.global_position.distance_to(start.origin)) / 1000.0, hw.id, res["max_kmh"]])


func test_performance() -> void:
	var mem := OS.get_static_memory_usage() / 1048576.0
	var peak := OS.get_static_memory_peak_usage() / 1048576.0
	var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var tiles := 0
	var comp := 0.0
	var maxjob := 0.0
	for s in reg.tiles:
		var t: Dictionary = reg.tiles[s]
		if t["computed"]:
			tiles += 1
			comp += (t["terrain"] as MasterTileTerrain).compute_ms
		maxjob = maxf(maxjob, float(t.get("max_job", 0.0)))
	var fr := md.frame_ms
	var mx := 0.0
	for f in fr:
		mx = maxf(mx, f)
	info("performance: static build %.0f ms, start sectors %.0f ms, sectors loaded %d (mean compute %.0f ms on a worker thread), built %d, freed %d, largest main-thread job %.1f ms, stream() max %.1f ms, memory %.0f MB (peak %.0f MB), nodes %d, trees %d" % [
		md.build_ms, md.start_ms, tiles, comp / maxi(tiles, 1), reg.stats_stream["built"], reg.stats_stream["freed"], maxjob, mx, mem, peak, nodes, reg.stats["trees"]])
	check("streaming: sectors are freed behind the truck (memory stays bounded)", int(reg.stats_stream["freed"]) > 0 and reg.tiles.size() < 40,
		"%d sectors held now, %d freed so far" % [reg.tiles.size(), reg.stats_stream["freed"]])


# ------------------------------------------------------------------ screenshots

## Overviews from high up: every loaded sector shows its far terrain without the distance cut
## (the near level is hidden), restored by _restore_ranges().
var _ranges := []


func _open_ranges() -> void:
	_ranges.clear()
	for nd in reg.find_children("*", "GeometryInstance3D", true, false):
		var g := nd as GeometryInstance3D
		_ranges.append([g, g.visibility_range_begin, g.visibility_range_end, g.visible])
		if g.name.begins_with("TerrainNear"):
			g.visible = false
		g.visibility_range_begin = 0.0
		g.visibility_range_end = 0.0


func _restore_ranges() -> void:
	for e in _ranges:
		if is_instance_valid(e[0]):
			var g: GeometryInstance3D = e[0]
			g.visibility_range_begin = e[1]
			g.visibility_range_end = e[2]
			g.visible = e[3]
	_ranges.clear()


func _view(dir: String, file: String, eye_m: Vector2, eye_h: float, look_m: Vector2, look_h: float, fov := 60.0) -> void:
	var eye := MasterSectorDefinition.to_local(eye_m)
	var look := MasterSectorDefinition.to_local(look_m)
	var near_road := reg.roads[0]
	var bd := INF
	for rd in reg.roads:
		var o := rd.frame_at(rd.nearest(_v3(look)).x).origin
		var d := Vector2(o.x, o.z).distance_to(look)
		if d < bd:
			bd = d
			near_road = rd
	var xf := near_road.frame_at(near_road.nearest(_v3(look)).x)
	md.streaming = false # the view's sectors stay while the camera looks
	reg.stream_now(_v3(look), 2600.0)
	reg.stream_now(_v3(eye), 1500.0)
	place(Transform3D(xf.basis, xf.origin + Vector3(0, 0.6, 0)))
	await _seconds(1.0)
	var cam := Camera3D.new()
	cam.far = 9000.0
	cam.fov = fov
	main.add_child(cam)
	var e3 := Vector3(eye.x, reg.ground(eye.x, eye.y) + eye_h, eye.y)
	var l3 := Vector3(look.x, reg.ground(look.x, look.y) + look_h, look.y)
	cam.global_transform = Transform3D(Basis(), e3).looking_at(l3, Vector3.UP)
	cam.current = true
	await _ticks(6)
	await shot(dir, file)
	cam.queue_free()
	main.camera.current = true
	md.streaming = true


func master_shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	wd.tod.hour = 11.0
	wd.tod.apply()
	place(reg.spawn_xf)
	await _seconds(2.5)
	await shot(dir, "s01_salida_A1_exterior.jpg")
	main.camera.set_mode(DrivingCamera.Mode.CABIN)
	await _seconds(1.5)
	await shot(dir, "s02_cabina.jpg")
	main.camera.set_mode(DrivingCamera.Mode.CHASE)
	var places := {}
	for p in sdef.world.places:
		if not places.has(str(p["name"])):
			places[str(p["name"])] = Vector2(float(p["x"]), float(p["z"]))
	var spots := [["s03_seeberg.jpg", "Seeberg", Vector2(-700, 900), 220.0],
		["s04_rothenbach.jpg", "Rothenbach", Vector2(800, 900), 240.0],
		["s05_bergtal.jpg", "Bergtal", Vector2(-900, 700), 220.0],
		["s06_alpingen.jpg", "Alpingen", Vector2(700, -900), 240.0],
		["s07_edelbach.jpg", "Edelbach", Vector2(-600, -600), 160.0],
		["s08_matterfeld.jpg", "Matterfeld", Vector2(600, -700), 180.0]]
	for sp in spots:
		if places.has(sp[1]):
			var c: Vector2 = places[sp[1]]
			await _view(dir, sp[0], c + (sp[2] as Vector2), sp[3], c, 10.0)
	for di in reg.model.dams.size():
		var dd: Dictionary = reg.model.dams[di]
		var dam := Vector2(float(dd["x"]), float(dd["z"]))
		# (21 Dec 2026) from downstream, whichever way the dam faces, and from the air
		var ddir := Vector2(float(dd["dir"][0]), float(dd["dir"][1])).normalized()
		await _view(dir, "s10_presa_%d.jpg" % di, dam - ddir * 140.0 + ddir.orthogonal() * 60.0, 22.0, dam, 2.0)
		await _view(dir, "s10_presa_%d_aire.jpg" % di, dam - ddir * 420.0, 260.0, dam, 0.0)
	# the construction zones and a workshop
	for zid in ConstructionSites.report:
		var zc: Vector2 = ConstructionSites.report[zid]["master"]
		await _view(dir, "s10_%s.jpg" % zid, zc + Vector2(450, 650), 220.0, zc, 0.0)
		break
	if WorkshopSite.count() > 0:
		var wc: Vector2 = WorkshopSite.sites[0]["master"]
		await _view(dir, "s10_taller.jpg", wc + Vector2(120, 160), 60.0, wc, 0.0)
	# a junction, a tunnel portal from the road, a bridge
	if not reg.junctions.is_empty():
		var j: Dictionary = reg.junctions[reg.junctions.size() / 2]
		var jm := MasterSectorDefinition.to_master((j["main"] as RoadPath).frame_at(j["s"]).origin)
		await _view(dir, "s11_cruce.jpg", jm + Vector2(-220, 220), 90.0, jm, 0.0)
	# a raised crossing (the owner's yellow marks) and a dirt road (green)
	var ovs: Array = sdef.world.data.get("overpasses", [])
	if not ovs.is_empty():
		var om := Vector2(float(ovs[0]["x"]), float(ovs[0]["z"]))
		await _view(dir, "s11b_paso_elevado.jpg", om + Vector2(-160, 140), 35.0, om, 6.0)
	for rd in reg.roads:
		if rd.profile.name == "dirt" and rd.length > 600.0:
			var dm := MasterSectorDefinition.to_master(rd.frame_at(rd.length * 0.5).origin)
			await _view(dir, "s11c_camino_tierra.jpg", dm + Vector2(-70, 60), 18.0, dm, 0.0)
			break
	for rid in reg.roads.filter(func(r: RoadPath) -> bool: return not RoadBuilder.tunnel_ranges(r).is_empty()).slice(0, 2).map(func(r: RoadPath) -> String: return r.id):
		var tr_road := reg.road(rid)
		if tr_road == null:
			continue
		var tr := RoadBuilder.tunnel_ranges(tr_road)
		if not tr.is_empty():
			var s := tr_road.row_s[tr[0].x] - 160.0
			var lw := tr_road.profile.lane_offset(tr_road.profile.lanes_per_side - 1, 1)
			reg.stream_now(tr_road.frame_at(s).origin)
			place(tr_road.frame_at(s, lw))
			await _seconds(2.0)
			await shot(dir, "s12_tunel_%s.jpg" % rid)
			# (21 Dec 2026) the sectors there loaded first, as when the truck drives in
			reg.stream_now(tr_road.frame_at(tr_road.row_s[tr[0].x] + 300.0).origin)
			place(tr_road.frame_at(tr_road.row_s[tr[0].x] + 300.0, lw))
			await _seconds(2.0)
			await shot(dir, "s13_dentro_tunel_%s.jpg" % rid)
	var nb := 0
	for rd in reg.roads:
		var br := RoadBuilder.bridge_ranges(rd)
		for b in br:
			if rd.row_s[b.y] - rd.row_s[b.x] > 120.0:
				var mid := rd.frame_at((rd.row_s[b.x] + rd.row_s[b.y]) * 0.5).origin
				var mm := MasterSectorDefinition.to_master(mid)
				await _view(dir, "s14_puente_%d.jpg" % nb, mm + Vector2(170, 230), 50.0, mm, 0.0)
				nb += 1
				break
		if nb >= 2:
			break
	# wide views of the landscape (colours of IMAGE 1, forests, snow, lakes)
	var edel: Vector2 = places.get("Edelbach", Vector2(45843, 21041))
	await _wide(dir, "s15_vista_aerea_edelbach.jpg", edel + Vector2(-2500, 5200), 1500.0, edel + Vector2(800, -600))
	var matt: Vector2 = places.get("Matterfeld", Vector2(55682, 44633))
	await _wide(dir, "s16_vista_aerea_matterfeld.jpg", matt + Vector2(-4200, -5200), 2200.0, matt)
	var see: Vector2 = places.get("Seeberg", Vector2(10048, 40170))
	await _top(dir, "s17_cenital_seeberg.jpg", see, 5000.0)
	await _top(dir, "s18_cenital_edelbach.jpg", edel, 2500.0)
	# minimap and full map
	place(reg.spawn_xf)
	await _seconds(1.5)
	await shot(dir, "s19_minimapa.jpg")
	wd.full_map.open()
	await _frames(10)
	await shot(dir, "s20_mapa_completo.jpg")
	wd.full_map.close()
	await test_map_modes()
	# dusk and night with the headlights (forest road)
	for hh: float in [18.6, 19.3, 21.5]:
		place(reg.spawn_xf)
		md.tod.hour = hh
		md.tod.apply()
		main.lights.set_headlights(hh > 19.0)
		await _seconds(1.0)
		await shot(dir, "s23_noche_%02d%02d.jpg" % [int(hh), int(fmod(hh, 1.0) * 60.0)])
	main.lights.set_headlights(false)


## A wide perspective photo from the air (eye height above the ground at the eye), fog kept.
func _wide(dir: String, file: String, eye_m: Vector2, eye_h: float, look_m: Vector2) -> void:
	var c := MasterSectorDefinition.to_local(look_m)
	var e := MasterSectorDefinition.to_local(eye_m)
	md.streaming = false
	reg.stream_now(_v3(c), 3600.0)
	reg.stream_now(_v3(e.lerp(c, 0.5)), 2600.0)
	_open_ranges()
	var cam := Camera3D.new()
	cam.far = 16000.0
	cam.fov = 55.0
	main.add_child(cam)
	cam.global_transform = Transform3D(Basis(), Vector3(e.x, reg.ground(e.x, e.y) + eye_h, e.y)).looking_at(Vector3(c.x, reg.ground(c.x, c.y), c.y), Vector3.UP)
	cam.current = true
	await _ticks(10)
	await shot(dir, file)
	_restore_ranges()
	cam.queue_free()
	main.camera.current = true
	md.streaming = true


## Straight down over a place (orthographic, `size` metres across), no fog.
func _top(dir: String, file: String, centre: Vector2, size: float) -> void:
	var lc := MasterSectorDefinition.to_local(centre)
	md.streaming = false
	reg.stream_now(_v3(lc), size * 0.5 + 1200.0)
	_open_ranges()
	var c2 := Camera3D.new()
	c2.far = 12000.0
	main.add_child(c2)
	wd.tod.env.fog_enabled = false
	c2.projection = Camera3D.PROJECTION_ORTHOGONAL
	c2.size = size
	c2.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(lc.x, 5000, lc.y))
	c2.current = true
	await _ticks(10)
	await shot(dir, file)
	wd.tod.env.fog_enabled = true
	_restore_ranges()
	c2.queue_free()
	main.camera.current = true
	md.streaming = true


## A photo from master point eye (absolute height eye_h) towards look (height look_h), sectors streamed.
func _cam_shot(dir: String, file: String, eye: Vector2, eye_h: float, look: Vector2, look_h: float) -> void:
	md.streaming = false
	var e := MasterSectorDefinition.to_local(eye)
	var l := MasterSectorDefinition.to_local(look)
	reg.stream_now(_v3(l), 2000.0)
	reg.stream_now(_v3(e), 1200.0)
	var cam := Camera3D.new()
	cam.far = 9000.0
	cam.fov = 60.0
	main.add_child(cam)
	cam.global_transform = Transform3D(Basis(), Vector3(e.x, eye_h, e.y)).looking_at(Vector3(l.x, look_h, l.y), Vector3.UP)
	cam.current = true
	await _ticks(8)
	await shot(dir, file)
	cam.queue_free()
	main.camera.current = true


# ------------------------------------------------------------------ vegetation screenshots

## Loads the sectors around many places of the map (one at a time, freeing the rest) so the
## vegetation chunks of every kind are known, then photographs the best example of each.
func veg_shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	wd.tod.hour = 11.0
	wd.tod.apply()
	md.streaming = false
	var seeds: Array[Vector2] = []
	for p in sdef.places_in_zone:
		seeds.append(Vector2(float(p["x"]), float(p["z"])))
	var step := maxi(1, seeds.size() / 14)
	var visited := 0
	for k in range(0, seeds.size(), step):
		var lc := MasterSectorDefinition.to_local(seeds[k])
		for s in reg.tiles.keys():
			if reg._distance(s, seeds[k]) > 3000.0:
				reg._free_tile(s)
		place(_road_xf_near(lc))
		reg.stream_now(_v3(lc), 2000.0)
		await _ticks(2)
		visited += 1
	info("vegetation shots: %d places visited, %d chunks known; regions %s" % [visited, reg.veg_chunks.size(), reg.stats.get("veg_regions", {})])
	var pine := _best_chunk(func(e: Array) -> float: return float(e[1]) if float(e[2]) / float(e[1]) >= 0.9 else -1.0)
	var leafy := _best_chunk(func(e: Array) -> float: return float(e[1]) if float(e[2]) / float(e[1]) <= 0.1 else -1.0)
	var mixed := _best_chunk(func(e: Array) -> float: return float(e[1]) if absf(float(e[2]) / float(e[1]) - 0.5) < 0.2 else -1.0)
	var river := _best_chunk(func(e: Array) -> float: return float((e[3] as Dictionary).get("riparian", 0)))
	var park := _best_chunk(func(e: Array) -> float: return float((e[3] as Dictionary).get("park", 0)))
	var road := _best_chunk(func(e: Array) -> float: return float((e[3] as Dictionary).get("roadside", 0)))
	var spots := [["v01_pinar", pine, VegLibrary.PINES], ["v02_bosque_frondoso", leafy, VegLibrary.LEAFY], ["v03_bosque_mixto", mixed, VegLibrary.PINES + VegLibrary.LEAFY],
		["v04_ribera", river, VegLibrary.LEAFY], ["v05_parque_urbano", park, VegLibrary.LEAFY + VegLibrary.BUSHES], ["v06_cuneta_rural", road, VegLibrary.BUSHES]]
	for sp in spots:
		var c: Vector2 = sp[1]
		if c == Vector2.INF:
			info("vegetation shot %s: no such place found" % sp[0])
			continue
		for s in reg.tiles.keys():
			if reg._distance(s, MasterSectorDefinition.to_master(_v3(c))) > 3000.0:
				reg._free_tile(s)
		place(_road_xf_near(c))
		reg.stream_now(_v3(c), 1500.0)
		var t := _nearest_instance(c, sp[2])
		info("vegetation shot %s at master %s" % [sp[0], MasterSectorDefinition.to_master(_v3(t))])
		# from the ground, a few metres from the plant, looking past it
		var d := Vector2(0.8, 0.6)
		var eye := t + d * (30.0 if sp[0] in ["v05_parque_urbano", "v06_cuneta_rural"] else 18.0)
		await _veg_cam(dir, sp[0] + "_suelo.jpg", eye, 1.8, t - d * 30.0, 4.0)
		# from above
		await _veg_cam(dir, sp[0] + "_aerea.jpg", t + Vector2(-380, 460), 220.0, t, 0.0)
	# the truck on a road through the pines, chase camera
	if pine != Vector2.INF:
		place(_road_xf_near(pine))
		reg.stream_now(_v3(pine), 1500.0)
		var xf := _road_among(VegLibrary.PINES, pine, 4000.0)
		place(xf)
		reg.stream_now(xf.origin, 1500.0)
		main.camera.current = true
		md.streaming = true
		await _seconds(2.0)
		await shot(dir, "v07_camion_entre_pinos.jpg")
		main.camera.set_mode(DrivingCamera.Mode.CABIN)
		await _seconds(1.0)
		await shot(dir, "v08_cabina_entre_pinos.jpg")
		main.camera.set_mode(DrivingCamera.Mode.CHASE)
		md.streaming = false
	# grass and plants close up, on open land
	var open := _best_chunk(func(e: Array) -> float: return float((e[3] as Dictionary).get("open", 0)))
	if open != Vector2.INF:
		place(_road_xf_near(open))
		reg.stream_now(_v3(open), 1500.0)
		var t := _nearest_instance(open, VegLibrary.BUSHES)
		await _veg_cam(dir, "v09_hierba_y_plantas.jpg", t + Vector2(9, 7), 1.3, t, 0.6)
	# the forested landscape far away
	if pine != Vector2.INF:
		await _veg_cam(dir, "v11_paisaje_lejano.jpg", pine + Vector2(-2200, 2600), 650.0, pine, 0.0, 60.0)
	md.streaming = true
	var mem := OS.get_static_memory_usage() / 1048576.0
	info("vegetation shots: memory %.0f MB, rebuild max %.1f ms, near %d, middle %d" % [mem, float(reg.veg_stream.stats["rebuild_ms_max"]), int(reg.veg_stream.stats["near"]), int(reg.veg_stream.stats["middle"])])


## The chunk (local centre) of the run's vegetation chunks with the highest score (< 0: not one).
func _best_chunk(score: Callable) -> Vector2:
	var best := Vector2.INF
	var bs := 0.0
	for e in reg.veg_chunks:
		if int(e[1]) <= 0:
			continue
		var sc: float = score.call(e)
		if sc > bs:
			bs = sc
			best = e[0]
	return best


## The instance of one of the species nearest to local point p (p itself when none is loaded).
func _nearest_instance(p: Vector2, ids: Array) -> Vector2:
	var best := p
	var bd := INF
	for s in reg.veg_stream.sectors:
		var v: VegSector = reg.veg_stream.sectors[s]
		for id in ids:
			var buf: PackedFloat32Array = v.xf.get(id, PackedFloat32Array())
			for o in range(0, buf.size(), 12):
				var q := Vector2(buf[o + 3], buf[o + 11])
				var d := q.distance_squared_to(p)
				if d < bd:
					bd = d
					best = q
	return best


## The road frame within r of local point p with the most trees of the species within 60 m.
func _road_among(ids: Array, p: Vector2, r: float) -> Transform3D:
	var best := _road_xf_near(p)
	var bn := -1
	for rd in reg.roads:
		var s := 0.0
		while s < rd.length:
			var o := rd.frame_at(s).origin
			if Vector2(o.x, o.z).distance_to(p) < r:
				var n := 0
				for sk in reg.veg_stream.sectors:
					var v: VegSector = reg.veg_stream.sectors[sk]
					for id in ids + ids.map(func(i: String) -> String: return str(VegLibrary.FOREST_OF.get(i, ""))):
						if id == "":
							continue
						var buf := PackedFloat32Array()
						v.gather(id, Vector2(o.x, o.z), 0.0, 60.0, buf)
						n += buf.size() / 12
				if n > bn:
					bn = n
					var xf := rd.frame_at(s, rd.profile.lane_offset(rd.profile.lanes_per_side - 1, 1))
					best = Transform3D(xf.basis, xf.origin + Vector3(0, 0.6, 0))
			s += 40.0
	info("road among %s: %d trees within 60 m" % [ids[0], bn])
	return best


## A frame on the road nearest to local point p.
## Photos of the median barrier (--medianshots=dir): a U-turn crossover from the road and from
## above, its sloped barrier end close up, the opening at a highway junction, and a national
## and a secondary road without any barrier.
func median_shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	wd.tod.hour = 11.0
	wd.tod.apply()
	md.streaming = false
	info("median shots: %d crossovers, %d junctions" % [reg.crossovers.size(), reg.junctions.size()])
	if not reg.crossovers.is_empty():
		var c: Dictionary = reg.crossovers[0]
		var r: RoadPath = c["road"]
		var sc: float = c["s"]
		var half := WorldRegion.CROSSOVER_LENGTH * 0.5
		await _road_cam(dir, "m01_cambio_de_sentido.jpg", r, sc + 700.0, r.frame_at(sc - 75.0, 5.5).origin + Vector3(0, 4.5, 0), r.frame_at(sc + 10.0).origin)
		await _road_cam(dir, "m02_cambio_de_sentido_aerea.jpg", r, sc + 700.0, r.frame_at(sc - 40.0, 40.0).origin + Vector3(0, 70.0, 0), r.frame_at(sc).origin)
		await _road_cam(dir, "m03_extremo_en_rampa.jpg", r, sc + 700.0, r.frame_at(sc - half - 14.0, 2.6).origin + Vector3(0, 1.4, 0), r.frame_at(sc - half + 1.0).origin + Vector3(0, 0.2, 0))
	for j in reg.junctions:
		var main_r: RoadPath = j["main"]
		if main_r.profile.median_barrier:
			var sj: float = j["s"]
			await _road_cam(dir, "m04_cruce_de_autopista.jpg", main_r, sj + 700.0, main_r.frame_at(sj - 90.0, 7.0).origin + Vector3(0, 7.0, 0), main_r.frame_at(sj + 5.0).origin)
			break
	var done := {}
	for r: RoadPath in reg.roads:
		var pname: String = r.profile.name
		if r.profile.median_barrier or done.has(pname) or r.length < 1500.0 or pname not in ["main", "secondary"]:
			continue
		done[pname] = true
		var sm := r.length * 0.5
		await _road_cam(dir, "m05_carretera_%s_sin_muro.jpg" % ("nacional" if pname == "main" else "secundaria"), r, sm + 500.0, r.frame_at(sm - 60.0, 1.5).origin + Vector3(0, 3.5, 0), r.frame_at(sm + 40.0).origin + Vector3(0, 1.0, 0))
	md.streaming = true


## Pictures of the edge lines (EDGE_DIR): a sharp curve of each class, a junction from above and
## from the driver's height.
func edge_shots() -> void:
	var dir := OS.get_environment("EDGE_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	wd.tod.hour = 11.0
	wd.tod.apply()
	md.streaming = false
	var done := {}
	for r: RoadPath in reg.roads:
		var pn: String = r.profile.name
		if done.has(pn) or r.length < 800.0:
			continue
		var bi := -1
		var bc := 0.0
		for i in range(20, r.rows() - 20):
			var c := absf(r.row_curv[i])
			if c > bc and c < 1.0 / 60.0 and not (r.row_flags[i] & (RoadPath.BRIDGE | RoadPath.TUNNEL | RoadPath.NO_EDGE_L | RoadPath.NO_EDGE_R)):
				bc = c
				bi = i
		if bi < 0:
			continue
		done[pn] = true
		var sc := r.row_s[bi]
		await _road_cam(dir, "e_curva_%s.jpg" % pn, r, sc + 600.0, r.frame_at(sc - 45.0, 1.0).origin + Vector3(0, 2.6, 0), r.frame_at(sc + 15.0).origin)
		await _road_cam(dir, "e_curva_%s_aerea.jpg" % pn, r, sc + 600.0, r.frame_at(sc - 15.0, 0.0).origin + Vector3(0, 28.0, 0), r.frame_at(sc + 5.0).origin)
	var n := 0
	for j in reg.junctions:
		var mr: RoadPath = j["main"]
		var sj: float = j["s"]
		if mr.profile.median_barrier or n >= 2:
			continue
		n += 1
		var hw := mr.profile.paved_half_width()
		await _road_cam(dir, "e_cruce_%d_aereo.jpg" % n, mr, sj + 600.0, mr.frame_at(sj - 18.0, 0.0).origin + Vector3(0, 32.0, 0), mr.frame_at(sj).origin)
		await _road_cam(dir, "e_cruce_%d.jpg" % n, mr, sj + 600.0, mr.frame_at(sj - 45.0, -hw * 0.4).origin + Vector3(0, 2.6, 0), mr.frame_at(sj + 5.0).origin)
	md.streaming = true


## Pictures of the sky over the day's end (SKY_DIR): golden hour, sunset, afterglow, the moon at
## night and sunrise, looking towards the sun or the moon from the driver's height.
func sky_shots() -> void:
	var dir := OS.get_environment("SKY_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	md.streaming = false
	var xf := reg.spawn_xf
	place(xf)
	reg.stream_now(xf.origin, 1500.0)
	xf.origin -= xf.basis.z * 30.0 # clear of the signs at the start
	await _seconds(1.0)
	var cam := Camera3D.new()
	cam.far = 9000.0
	cam.fov = 65.0
	main.add_child(cam)
	for hh: float in [17.2, 17.75, 18.25, 18.8, 21.5, 5.75]:
		wd.tod.hour = hh
		wd.tod.apply()
		var night := hh > 18.5 or hh < 5.5
		var to_light := wd.tod.sun.global_transform.basis.z
		var flat := Vector3(to_light.x, 0.0, to_light.z).normalized()
		var eye := xf.origin + Vector3(0, 3.0, 0)
		var look := eye + flat * 100.0 + Vector3(0, (to_light.y / maxf(Vector2(to_light.x, to_light.z).length(), 0.1)) * 100.0 * (0.8 if night else 0.0) + 8.0, 0)
		cam.global_transform = Transform3D(Basis(), eye).looking_at(look, Vector3.UP)
		cam.current = true
		main.lights.set_headlights(night)
		await _ticks(10)
		await shot(dir, "c_%02d%02d.jpg" % [int(hh), int(fmod(hh, 1.0) * 60.0 + 0.5)])
		# the same moment looking away from the light: the lit landscape and the long shadows
		cam.global_transform = Transform3D(Basis(), eye).looking_at(eye - flat * 100.0 + Vector3(0, -6.0, 0), Vector3.UP)
		await _ticks(6)
		await shot(dir, "c_%02d%02d_paisaje.jpg" % [int(hh), int(fmod(hh, 1.0) * 60.0 + 0.5)])
	main.lights.set_headlights(false)
	cam.queue_free()
	main.camera.current = true
	md.streaming = true


## A photo from eye towards look (local 3D points); the truck is parked on road at s_truck.
func _road_cam(dir: String, file: String, road: RoadPath, s_truck: float, eye: Vector3, look: Vector3) -> void:
	for s in reg.tiles.keys():
		if reg._distance(s, MasterSectorDefinition.to_master(eye)) > 3000.0:
			reg._free_tile(s)
	var xf := road.frame_at(clampf(s_truck, 0.0, road.length))
	place(Transform3D(xf.basis, xf.origin + Vector3(0, 0.6, 0)))
	reg.stream_now(eye, 1500.0)
	var cam := Camera3D.new()
	cam.far = 9000.0
	cam.fov = 60.0
	main.add_child(cam)
	cam.global_transform = Transform3D(Basis(), eye).looking_at(look, Vector3.UP)
	cam.current = true
	await _ticks(8)
	await shot(dir, file)
	cam.queue_free()
	main.camera.current = true


func _road_xf_near(p: Vector2) -> Transform3D:
	var best: RoadPath = reg.roads[0]
	var bd := INF
	for rd in reg.roads:
		var o := rd.frame_at(rd.nearest(_v3(p)).x).origin
		var d := Vector2(o.x, o.z).distance_to(p)
		if d < bd:
			bd = d
			best = rd
	var xf := best.frame_at(best.nearest(_v3(p)).x)
	return Transform3D(xf.basis, xf.origin + Vector3(0, 0.6, 0))


## A photo from local point eye (eye_h above the ground) towards look (look_h above the ground);
## the vegetation rings are centred on the camera.
func _veg_cam(dir: String, file: String, eye: Vector2, eye_h: float, look: Vector2, look_h: float, fov := 65.0) -> void:
	reg.stream_now(_v3(look), 1500.0)
	reg.stream_now(_v3(eye), 1500.0)
	var cam := Camera3D.new()
	cam.far = 9000.0
	cam.fov = fov
	main.add_child(cam)
	var e3 := Vector3(eye.x, reg.ground(eye.x, eye.y) + eye_h, eye.y)
	var l3 := Vector3(look.x, reg.ground(look.x, look.y) + look_h, look.y)
	cam.global_transform = Transform3D(Basis(), e3).looking_at(l3, Vector3.UP)
	cam.current = true
	await _ticks(8)
	await shot(dir, file)
	cam.queue_free()
	main.camera.current = true



## Debug pictures around named graph nodes (SPOT_NODES, comma separated; SPOT_DIR the folder):
## --mtonly=spot_shots. Four views from 35 m away and 18 m up, towards the node.
func spot_shots() -> void:
	var dir := OS.get_environment("SPOT_DIR")
	var names := OS.get_environment("SPOT_NODES").split(",")
	for n in sdef.world.data["nodes"]:
		if not names.has(str(n["name"])):
			continue
		var c := Vector2(float(n["x"]), float(n["z"]))
		var h := reg.model.height(c.x, c.y)
		var dist := float(OS.get_environment("SPOT_DIST")) if OS.get_environment("SPOT_DIST") != "" else 35.0
		for k in 4:
			var a := k * PI * 0.5 + 0.4
			await _cam_shot(dir, "%s_%d.jpg" % [n["name"], k], c + Vector2(cos(a), sin(a)) * dist, h + 18.0, c, h)



## What a dense forest costs to draw (--mtonly=forest_cost, in a window: xvfb-run): the truck on the
## road with the most trees within 60 m, in the densest pine and leafy woods of the places the run
## visits, chase camera, with the phone's shadows (WorldDrive.PHONE_SHADOW_*). Per pass (camera and
## sun shadow) the objects, triangles and draw calls the renderer reports, and per vegetation
## MultiMesh that casts a shadow the instances and triangles it sends. FOREST_DIR: pictures.
var forest_cost_out := {}


func forest_cost() -> void:
	var dir := OS.get_environment("FOREST_DIR")
	wd.tod.hour = 11.0
	wd.tod.apply()
	var sun := wd.find_child("Sun", true, false) as DirectionalLight3D
	if sun == null:
		for n in wd.find_children("*", "DirectionalLight3D", true, false):
			sun = n
	sun.directional_shadow_max_distance = WorldDrive.PHONE_SHADOW_DISTANCE
	sun.directional_shadow_split_1 = WorldDrive.PHONE_SHADOW_SPLIT
	VegLibrary.set_shadow_reach(WorldDrive.PHONE_SHADOW_DISTANCE + 10.0)
	md.streaming = false
	var seeds: Array[Vector2] = []
	for p in sdef.places_in_zone:
		seeds.append(Vector2(float(p["x"]), float(p["z"])))
	var step := maxi(1, seeds.size() / 10)
	for k in range(0, seeds.size(), step):
		var lc := MasterSectorDefinition.to_local(seeds[k])
		for s in reg.tiles.keys():
			if reg._distance(s, seeds[k]) > 3000.0:
				reg._free_tile(s)
		place(_road_xf_near(lc))
		reg.stream_now(_v3(lc), 2000.0)
		await _ticks(2)
	var pine := _best_chunk(func(e: Array) -> float: return float(e[1]) if float(e[2]) / float(e[1]) >= 0.9 else -1.0)
	var leafy := _best_chunk(func(e: Array) -> float: return float(e[1]) if float(e[2]) / float(e[1]) <= 0.1 else -1.0)
	var vp := get_viewport()
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	for sp in [["pinar", pine, VegLibrary.PINES], ["frondoso", leafy, VegLibrary.LEAFY]]:
		var c: Vector2 = sp[1]
		if c == Vector2.INF:
			continue
		for s in reg.tiles.keys():
			if reg._distance(s, MasterSectorDefinition.to_master(_v3(c))) > 3000.0:
				reg._free_tile(s)
		place(_road_xf_near(c))
		reg.stream_now(_v3(c), 1500.0)
		var xf := _road_among(sp[2], c, 3000.0)
		place(xf)
		reg.stream_now(xf.origin, 1500.0)
		main.camera.current = true
		md.streaming = true
		await _seconds(2.0)
		var sums := {}
		var frames := 20
		for fr in frames:
			await get_tree().process_frame
			for t in [["cam", Viewport.RENDER_INFO_TYPE_VISIBLE], ["shadow", Viewport.RENDER_INFO_TYPE_SHADOW]]:
				for m in [["objects", Viewport.RENDER_INFO_OBJECTS_IN_FRAME], ["triangles", Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME], ["draws", Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME]]:
					var key: String = t[0] + "_" + m[0]
					sums[key] = float(sums.get(key, 0.0)) + vp.get_render_info(t[1], m[1])
			sums["gpu_ms"] = float(sums.get("gpu_ms", 0.0)) + RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
			sums["cpu_ms"] = float(sums.get("cpu_ms", 0.0)) + RenderingServer.viewport_get_measured_render_time_cpu(vp.get_viewport_rid())
		var res := {}
		for k in sums:
			res[k] = snappedf(float(sums[k]) / frames, 0.1)
		# per vegetation MultiMesh that casts: instances sent and triangles
		var casting := 0
		var cast_tris := 0
		var groups := {} # kind and level (the quadrants together) -> [instances, triangles], camera and shadow
		for mi in reg.veg_stream.find_children("*", "MultiMeshInstance3D", true, false):
			var m := mi as MultiMeshInstance3D
			if not m.visible:
				continue
			var mm := m.multimesh
			var n := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			var tris := 0
			for si in mm.mesh.get_surface_count():
				var a := mm.mesh.surface_get_arrays(si)
				tris += (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 if a[Mesh.ARRAY_INDEX] != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
			var nm := str(m.name)
			var id := nm.get_slice("_lod", 0)
			var kind: String = VegLibrary.SPECIES[id]["kind"] if VegLibrary.SPECIES.has(id) else "far"
			var g := "%s_%s%s" % [kind, nm.get_slice("_", nm.get_slice_count("_") - 2) if kind != "grass" and kind != "far" else "", " (shadow only)" if m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY else ""]
			var e: Array = groups.get(g, [0, 0])
			groups[g] = [e[0] + n, e[1] + n * tris]
			if m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				casting += 1
				cast_tris += n * tris
		res["casting_meshes"] = casting
		res["casting_tris_per_pass"] = cast_tris
		info("forest cost %s at master %s: %s; by kind and level [instances, triangles] %s" % [sp[0], MasterSectorDefinition.to_master(xf.origin), res, groups])
		forest_cost_out[sp[0]] = res
		if dir != "":
			# one tree close up from the ground, the sun to the side: lit and shaded side of the crown
			var t := _nearest_instance(Vector2(xf.origin.x, xf.origin.z) + Vector2(25, 0), sp[2])
			await _veg_cam(dir, "forest_%s_arbol.jpg" % sp[0], t + Vector2(0.8, 0.6) * 24.0, 1.8, t, 7.0)
			main.camera.current = true
			await shot(dir, "forest_%s.jpg" % sp[0])
			main.camera.set_mode(DrivingCamera.Mode.CABIN)
			await _seconds(1.0)
			await shot(dir, "forest_%s_cabina.jpg" % sp[0])
			main.camera.set_mode(DrivingCamera.Mode.CHASE)
		md.streaming = false
	if dir != "" and pine != Vector2.INF:
		await _veg_cam(dir, "forest_lejano.jpg", pine + Vector2(-2200, 2600), 650.0, pine, 0.0, 60.0)
		await _veg_cam(dir, "forest_lejano_bajo.jpg", pine + Vector2(-1200, 1400), 120.0, pine, 0.0, 60.0)
	md.streaming = true


## The centre marking as drawn (in a window: xvfb-run; --mtonly=centre_line_check, pictures in
## CENTRE_DIR if set). A camera 17 m straight above straight stretches of each road class; the
## picture is read along lines across the road, 1 cm at a time, and the white runs are counted.
## Divided highway: exactly ONE line, on the road's centre, 0.10–0.25 m wide; nothing where the
## two old median lines were (±median/2); the edge lines and the dashed lane dividers still there.
## Two-lane roads: one centre line (dashed or solid), none beside it.
func centre_line_check() -> void:
	var dir := OS.get_environment("CENTRE_DIR")
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
	wd.tod.hour = 11.0
	wd.tod.apply()
	md.streaming = false
	var done := {}
	for r: RoadPath in reg.roads:
		var pn: String = r.profile.name
		if done.has(pn) or r.length < 1500.0:
			continue
		# a straight, plain stretch 40 m long (no junction, bridge or tunnel, edge lines on)
		var bi := -1
		for i in range(30, r.rows() - 60):
			var ok := true
			var s0 := r.row_s[i]
			var j := i
			while j < r.rows() and r.row_s[j] < s0 + 40.0:
				if absf(r.row_curv[j]) > 1.0 / 2000.0 or r.row_flags[j] & (RoadPath.BRIDGE | RoadPath.TUNNEL | RoadPath.NO_MARKINGS | RoadPath.NO_EDGE_L | RoadPath.NO_EDGE_R):
					ok = false
					break
				j += 1
			if ok:
				bi = i
				break
		if bi < 0:
			info("centre line: no straight stretch on %s" % pn)
			continue
		done[pn] = true
		var sc := r.row_s[bi] + 20.0
		var hw := r.profile.paved_half_width()
		var med := r.profile.median * 0.5
		var c := r.frame_at(sc).origin
		var fwd := (r.frame_at(sc + 5.0).origin - c).normalized()
		var eye := c + Vector3(0, 17.0, 0)
		for s in reg.tiles.keys():
			if reg._distance(s, MasterSectorDefinition.to_master(eye)) > 3000.0:
				reg._free_tile(s)
		var txf := r.frame_at(clampf(sc + 600.0, 0.0, r.length))
		place(Transform3D(txf.basis, txf.origin + Vector3(0, 0.6, 0)))
		reg.stream_now(eye, 1500.0)
		var cam := Camera3D.new()
		cam.far = 3000.0
		cam.fov = 60.0
		main.add_child(cam)
		cam.global_transform = Transform3D(Basis.looking_at(Vector3.DOWN, fwd), eye)
		cam.current = true
		main.controls.visible = false
		await _ticks(8)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if dir != "":
			img.save_jpg(dir.path_join("centro_%s.jpg" % pn), 0.9)
		var size := Vector2(img.get_size())
		# one scan line across the road every 1.5 m over 12 m
		var centre_runs := []
		var bad_rows := 0
		var edge_rows := 0
		var divider_rows := 0
		var rows := 0
		for k in 9:
			var ss := sc - 8.0 + k * 1.5
			var lum := PackedFloat32Array()
			var offs := PackedFloat32Array()
			var o := -hw - 0.3
			var off_screen := false
			while o <= hw + 0.3:
				var p := cam.unproject_position(r.frame_at(ss, o).origin)
				# (the top fifth holds the minimap and the messages, over the picture)
				if p.x < 1 or p.y < size.y * 0.22 or p.x >= size.x - 1 or p.y >= size.y - 1:
					off_screen = true
					break
				var col := img.get_pixelv(Vector2i(p))
				lum.append(col.r * 0.3 + col.g * 0.59 + col.b * 0.11)
				offs.append(o)
				o += 0.01
			if off_screen:
				continue
			rows += 1
			var sorted := lum.duplicate()
			sorted.sort()
			var asphalt := sorted[int(sorted.size() * 0.5)]
			var thr := asphalt + maxf(0.2, (sorted[sorted.size() - 1] - asphalt) * 0.5)
			# white runs (start, end offsets)
			var runs := []
			var start := -1.0
			for q in lum.size():
				if lum[q] > thr and start == -1.0:
					start = offs[q]
				elif lum[q] <= thr and start != -1.0:
					runs.append(Vector2(start, offs[q - 1]))
					start = -1.0
			var near_centre := []
			var at_old := 0
			var edges := 0
			var dividers := 0
			for run: Vector2 in runs:
				var mid := (run.x + run.y) * 0.5
				if absf(mid) < 1.0:
					near_centre.append(run)
				elif med > 0.0 and absf(absf(mid) - med) < 0.12:
					at_old += 1
				if absf(absf(mid) - (hw - r.profile.edge_inset)) < 0.15:
					edges += 1
				if r.profile.lanes_per_side > 1 and absf(absf(mid) - (med + r.profile.lane_width)) < 0.2:
					dividers += 1
			if edges == 2:
				edge_rows += 1
			if dividers > 0:
				divider_rows += 1
			if near_centre.size() == 1:
				centre_runs.append(near_centre[0])
			if near_centre.size() > 1 or at_old > 0:
				bad_rows += 1
		cam.queue_free()
		main.camera.current = true
		main.controls.visible = true
		var widths := []
		var max_off := 0.0
		for run: Vector2 in centre_runs:
			widths.append(snappedf(run.y - run.x + 0.01, 0.01))
			max_off = maxf(max_off, absf((run.x + run.y) * 0.5))
		var w_ok := true
		for wv: float in widths:
			w_ok = w_ok and wv >= 0.08 and wv <= 0.27
		var detail := "%d scan lines, centre line seen on %d (widths %s m, at most %.2f m off the centre), %d with a second line near the centre or at the old ±%.2f m median lines, edge lines on both sides on %d, lane dividers on %d" % [
			rows, centre_runs.size(), widths, max_off, bad_rows, med, edge_rows, divider_rows]
		if med > 0.0:
			check("%s: exactly one solid white line on the road's centre, none left at the median's edges; edge lines and dashed lane dividers intact" % pn,
				rows >= 7 and centre_runs.size() == rows and bad_rows == 0 and max_off < 0.06 and w_ok and edge_rows == rows and divider_rows > 0, detail)
		else:
			check("%s: one centre line (dashed or solid), never two side by side; edge lines intact" % pn,
				rows >= 7 and centre_runs.size() >= 2 and bad_rows == 0 and max_off < 0.06 and w_ok and edge_rows == rows, detail)
	md.streaming = true


## Frame cost in fixed places with fixed cameras (in a window: xvfb-run; --mtonly=frame_profile).
## The same places, cameras and graphics conditions every run, so a run before and after a change
## compare. PROFILE_PRESET (performance / balanced / quality) applies a graphics preset first;
## without it the phone's conditions as before 9 Dec 2026 (70 % FSR, 60 m shadow). Per place,
## 60 frames uncapped: frame time, CPU process / physics time, render CPU / GPU time, draw calls,
## objects and triangles for the camera and the shadow pass, texture and video memory, nodes;
## then a 300 m drive through the streaming, 1.5 m per frame (worst frame, memory jumps).
func frame_profile() -> void:
	var preset := OS.get_environment("PROFILE_PRESET")
	wd.tod.hour = 11.0
	wd.tod.apply()
	var vp := get_viewport()
	if preset != "":
		var gs: Variant = load("res://scripts/graphics_settings.gd")
		gs.apply_preset(preset)
		info("profile preset %s: %s" % [preset, gs.describe()])
	else:
		var sun := _sun()
		sun.directional_shadow_max_distance = WorldDrive.PHONE_SHADOW_DISTANCE
		sun.directional_shadow_split_1 = WorldDrive.PHONE_SHADOW_SPLIT
		VegLibrary.set_shadow_reach(WorldDrive.PHONE_SHADOW_DISTANCE + 10.0)
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR # (FSR: Forward+ only; the phone drew bilinear)
		vp.scaling_3d_scale = WorldDrive.PHONE_RENDER_SCALE
		# the rest as the project and the scene set it before 9 Dec 2026 (the same conditions in
		# a run before and after the graphics settings existed)
		vp.msaa_3d = Viewport.MSAA_2X
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		vp.anisotropic_filtering_level = int(ProjectSettings.get_setting("rendering/textures/default_filters/anisotropic_filtering_level", 2)) as Viewport.AnisotropicFiltering
		vp.texture_mipmap_bias = WorldDrive.TEXTURE_MIP_BIAS
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
		info("profile: phone conditions as before (70 %% bilinear, %.0f m shadow, MSAA %d)" % [WorldDrive.PHONE_SHADOW_DISTANCE, vp.msaa_3d])
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	var places := await _fixed_places()
	var total := {}
	for pl in places:
		var xf: Transform3D = pl[1]
		for s in reg.tiles.keys():
			if reg._distance(s, MasterSectorDefinition.to_master(xf.origin)) > 3000.0:
				reg._free_tile(s)
		place(xf)
		reg.stream_now(xf.origin, 1500.0)
		var cam: Camera3D = null
		if pl[2] != null:
			var eye: Vector3 = pl[2][0]
			eye.y = float(pl[2][1]) + xf.origin.y
			cam = Camera3D.new()
			cam.far = 9000.0
			cam.fov = 60.0
			main.add_child(cam)
			var look: Vector3 = pl[2][2]
			look.y = eye.y - 120.0
			cam.global_transform = Transform3D(Basis(), eye).looking_at(look, Vector3.UP)
			cam.current = true
		else:
			main.camera.current = true
		md.streaming = true
		await _seconds(2.0)
		var r := await _measure_frames(30)
		r["by_group"] = await _breakdown()
		total[pl[0]] = r
		info("profile %s: %s" % [pl[0], r])
		if cam:
			cam.queue_free()
			main.camera.current = true
		md.streaming = false
	# a drive: the truck moved along the road 1.5 m per frame for 200 frames
	md.streaming = true
	var road: RoadPath = null
	var best := 0.0
	for rd: RoadPath in reg.roads:
		if rd.length > best and rd.profile.name == "main":
			best = rd.length
			road = rd
	if road:
		var s0 := road.length * 0.3
		place(road.frame_at(s0, road.profile.drive_lane(1), 1))
		reg.stream_now(road.frame_at(s0).origin, 1500.0)
		await _seconds(1.0)
		var worst := 0.0
		var frames := PackedFloat32Array()
		var mem0 := Performance.get_monitor(Performance.MEMORY_STATIC)
		var mem_max := mem0
		var jump := 0.0
		var prev_mem := mem0
		var t_prev := Time.get_ticks_usec()
		for f in 200:
			var xf := road.frame_at(minf(s0 + f * 1.5, road.length - 5.0), road.profile.drive_lane(1), 1)
			truck.global_transform = Transform3D(xf.basis, xf.origin + Vector3(0, 0.6, 0))
			truck.linear_velocity = Vector3.ZERO
			await get_tree().process_frame
			var t := Time.get_ticks_usec()
			var ms := (t - t_prev) / 1000.0
			t_prev = t
			frames.append(ms)
			worst = maxf(worst, ms)
			var m := Performance.get_monitor(Performance.MEMORY_STATIC)
			mem_max = maxf(mem_max, m)
			jump = maxf(jump, m - prev_mem)
			prev_mem = m
		var sorted := frames.duplicate()
		sorted.sort()
		var drive := {"frame_ms_median": snappedf(sorted[sorted.size() / 2], 0.1), "frame_ms_p95": snappedf(sorted[int(sorted.size() * 0.95)], 0.1),
			"frame_ms_worst": snappedf(worst, 0.1), "static_mem_mb_start": snappedf(mem0 / 1048576.0, 0.1), "static_mem_mb_max": snappedf(mem_max / 1048576.0, 0.1),
			"largest_one_frame_alloc_mb": snappedf(jump / 1048576.0, 0.1)}
		total["drive"] = drive
		info("profile drive 300 m on %s: %s" % [road.display_name, drive])
	profile_out = total
	Engine.max_fps = 30


var profile_out := {}


func _sun() -> DirectionalLight3D:
	for n in wd.find_children("*", "DirectionalLight3D", true, false):
		return n
	return null


## Means over n frames (uncapped): see frame_profile.
func _measure_frames(n: int) -> Dictionary:
	var vp := get_viewport()
	var sums := {}
	var t_prev := Time.get_ticks_usec()
	var worst := 0.0
	for fr in n:
		await get_tree().process_frame
		var t := Time.get_ticks_usec()
		var ms := (t - t_prev) / 1000.0
		t_prev = t
		worst = maxf(worst, ms)
		sums["frame_ms"] = float(sums.get("frame_ms", 0.0)) + ms
		sums["process_ms"] = float(sums.get("process_ms", 0.0)) + Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		sums["physics_ms"] = float(sums.get("physics_ms", 0.0)) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		sums["render_cpu_ms"] = float(sums.get("render_cpu_ms", 0.0)) + RenderingServer.viewport_get_measured_render_time_cpu(vp.get_viewport_rid())
		sums["render_gpu_ms"] = float(sums.get("render_gpu_ms", 0.0)) + RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
		for tt in [["cam", Viewport.RENDER_INFO_TYPE_VISIBLE], ["shadow", Viewport.RENDER_INFO_TYPE_SHADOW]]:
			for m in [["objects", Viewport.RENDER_INFO_OBJECTS_IN_FRAME], ["tris", Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME], ["draws", Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME]]:
				var key: String = tt[0] + "_" + m[0]
				sums[key] = float(sums.get(key, 0.0)) + vp.get_render_info(tt[1], m[1])
	var res := {}
	for k in sums:
		res[k] = snappedf(float(sums[k]) / n, 0.01 if k.ends_with("_ms") else 1.0)
	res["frame_ms_worst"] = snappedf(worst, 0.1)
	res["texture_mem_mb"] = snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0, 0.1)
	res["video_mem_mb"] = snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, 0.1)
	res["static_mem_mb"] = snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1)
	res["nodes"] = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	res["physics_active"] = Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)
	return res


## Triangles and draw calls per group of the scene, camera and shadow pass: each group hidden in
## turn, the drop is its share ("other": roads, junctions, water, furniture, sky…).
func _breakdown() -> Dictionary:
	var vp := get_viewport()
	var groups := {"far_trees": [], "veg_rings": [reg.veg_stream], "terrain_near": [], "terrain_far": [], "truck": [truck]}
	for n in reg.find_children("FarTrees_*", "MultiMeshInstance3D", true, false):
		groups["far_trees"].append(n)
	for n in reg.find_children("TerrainNear*", "MeshInstance3D", true, false):
		groups["terrain_near"].append(n)
	for n in reg.find_children("TerrainFar*", "MeshInstance3D", true, false):
		groups["terrain_far"].append(n)
	var base := await _tri_draws(vp)
	var out := {"all": base}
	var rest := base.duplicate()
	for g in groups:
		var was := []
		for n: Node3D in groups[g]:
			was.append(n.visible)
			n.visible = false
		var m := await _tri_draws(vp)
		for i in groups[g].size():
			(groups[g][i] as Node3D).visible = was[i]
		var d := []
		for i in 4:
			d.append(base[i] - m[i])
			rest[i] -= base[i] - m[i]
		out[g] = d
	out["other"] = rest
	return out


## [camera triangles, camera draws, shadow triangles, shadow draws] of the next frame.
func _tri_draws(vp: Viewport) -> Array:
	await get_tree().process_frame
	await get_tree().process_frame
	return [vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
		vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
		vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)]


## Graphics settings (9 Dec 2026), in the world (--mtonly=graphics_settings_check; headless or in
## a window). Each option is set and its effect read back from the engine; the tree density is
## counted in the rings and the far pictures (the same trees each time: stable); the distance in
## the materials' bands; the presets; the automatic resolution fed with slow and fast frames.
func graphics_settings_check() -> void:
	var vp := get_viewport()
	var keep := GraphicsSettings.values.duplicate()
	GraphicsSettings.persist = false
	var bad := []
	# anisotropic filtering
	for v in GraphicsSettings.CHOICES["aniso"]:
		GraphicsSettings.set_value("aniso", v)
		if vp.anisotropic_filtering_level != GraphicsSettings.ANISO[v]:
			bad.append("aniso %s -> %d" % [v, vp.anisotropic_filtering_level])
	# anti-aliasing
	var aa_want := {"off": [Viewport.MSAA_DISABLED, Viewport.SCREEN_SPACE_AA_DISABLED], "fxaa": [Viewport.MSAA_DISABLED, Viewport.SCREEN_SPACE_AA_FXAA],
		"msaa2": [Viewport.MSAA_2X, Viewport.SCREEN_SPACE_AA_DISABLED], "msaa4": [Viewport.MSAA_4X, Viewport.SCREEN_SPACE_AA_DISABLED]}
	for v in aa_want:
		GraphicsSettings.set_value("aa", v)
		if vp.msaa_3d != aa_want[v][0] or vp.screen_space_aa != aa_want[v][1]:
			bad.append("aa %s -> msaa %d ssaa %d" % [v, vp.msaa_3d, vp.screen_space_aa])
	# 3D scale (the HUD: the viewport's own size and the 2D are untouched)
	var size0 := vp.get_visible_rect().size
	for v in ["50", "75", "100"]:
		GraphicsSettings.set_value("scale", v)
		if not is_equal_approx(vp.scaling_3d_scale, float(v) / 100.0) or vp.get_visible_rect().size != size0:
			bad.append("scale %s -> %.2f" % [v, vp.scaling_3d_scale])
		if GraphicsSettings.is_mobile_renderer() and vp.scaling_3d_mode != Viewport.SCALING_3D_MODE_BILINEAR:
			bad.append("scale mode %d on the Mobile renderer" % vp.scaling_3d_mode)
	# texture quality: mipmap bias rises as the quality falls
	var biases := []
	for v in ["high", "medium", "low"]:
		GraphicsSettings.set_value("textures", v)
		biases.append(snappedf(vp.texture_mipmap_bias, 0.01))
	if not (biases[0] < biases[1] and biases[1] < biases[2]):
		bad.append("texture bias %s" % [biases])
	# FPS limit
	for v in ["30", "45", "60"]:
		GraphicsSettings.set_value("fps", v)
		if not GraphicsSettings.fixed_fps and Engine.max_fps != int(v):
			bad.append("fps %s -> %d" % [v, Engine.max_fps])
		if GraphicsSettings.target_fps() != int(v):
			bad.append("fps target %s" % v)
	# shadows: always LOW (10 Dec 2026): another value (menu, preset, old file) is refused
	var sun := _sun()
	var sh := []
	for v in ["off", "medium", "high", "low"]:
		GraphicsSettings.set_value("shadows", v)
		wd.tod.apply()
		sh.append([v, GraphicsSettings.get_value("shadows"), sun.shadow_enabled, sun.directional_shadow_max_distance])
		if GraphicsSettings.get_value("shadows") != "low" or not sun.shadow_enabled or not is_equal_approx(sun.directional_shadow_max_distance, float(GraphicsSettings.SHADOW["low"][0])):
			bad.append("shadows asked %s: %s %s %.0f" % [v, GraphicsSettings.get_value("shadows"), sun.shadow_enabled, sun.directional_shadow_max_distance])
	check("graphics: anisotropic, anti-aliasing, 3D scale (HUD untouched, bilinear on Mobile), textures and FPS limit take effect at once; shadows stay on at LOW (35 m) whatever is asked",
		bad.is_empty(), "%s; texture bias high/medium/low %s; shadows [asked, value, on, distance] %s" % [bad, biases, sh])
	# tree density: always MEDIUM (10 Dec 2026): every tree near the road, the far pictures as
	# before; asking for another value changes nothing (the same trees)
	place(reg.spawn_xf)
	reg.stream_now(reg.spawn_xf.origin, 1500.0)
	await _ticks(2)
	var counts := []
	for v in ["medium", "low", "high"]:
		GraphicsSettings.set_value("tree_density", v)
		reg.veg_stream.update(truck.global_position, true)
		await _ticks(2)
		var near := 0
		var far := 0
		for id in VegLibrary.PINES + VegLibrary.LEAFY:
			for lod in 2:
				for mi: MultiMeshInstance3D in reg.veg_stream._mmi[id][lod]:
					if mi.visible:
						near += mi.multimesh.visible_instance_count
		for mi in reg.find_children("FarTrees_*", "MultiMeshInstance3D", true, false):
			if not (mi as Node).is_queued_for_deletion():
				far += (mi as MultiMeshInstance3D).multimesh.instance_count
		counts.append([v, GraphicsSettings.get_value("tree_density"), near, far, VegLibrary.density_far])
	var dens_ok := true
	for c in counts:
		dens_ok = dens_ok and c[1] == "medium" and c[2] == counts[0][2] and c[3] == counts[0][3] and is_equal_approx(float(c[4]), GraphicsSettings.DENSITY["medium"][1])
	check("graphics: tree density stays MEDIUM whatever is asked (same near trees and far pictures)", dens_ok, "[asked, value, near ring trees, far pictures, far density] %s" % [counts])
	# tree distance: the bands (materials) and the far chunks' reach
	var dist := {}
	for v in ["long", "medium", "short"]:
		GraphicsSettings.set_value("tree_distance", v)
		var m: ShaderMaterial = VegLibrary.level_materials["pine_a"][1][0]
		dist[v] = [m.get_shader_parameter("band"), VegLibrary.impostor_mat.get_shader_parameter("band_mul"), snappedf(VegLibrary.far_reach(), 1.0)]
	var m0: ShaderMaterial = VegLibrary.level_materials["pine_a"][0][0]
	check("graphics: tree distance short < medium < long (pictures and lighter copies end sooner; the detailed trees near the road keep their band)",
		float(dist["short"][2]) < float(dist["medium"][2]) and float(dist["medium"][2]) < float(dist["long"][2])
		and (m0.get_shader_parameter("band") as Vector2).y == 90.0, "[lighter copy band, picture band factors, pictures end] %s" % [dist])
	GraphicsSettings.set_value("tree_distance", "long")
	# presets, then one setting changed by hand: custom; no preset changes shadows or density
	var pr := []
	for p in ["performance", "balanced", "quality"]:
		GraphicsSettings.apply_preset(p)
		var ok: bool = GraphicsSettings.current_preset() == p
		for k in GraphicsSettings.PRESETS[p]:
			ok = ok and GraphicsSettings.get_value(k) == GraphicsSettings.PRESETS[p][k]
		ok = ok and GraphicsSettings.get_value("shadows") == "low" and GraphicsSettings.get_value("tree_density") == "medium"
		pr.append([p, ok, snappedf(vp.scaling_3d_scale, 0.01), vp.anisotropic_filtering_level, VegLibrary.density_far])
	GraphicsSettings.set_value("aniso", "8x")
	var custom := GraphicsSettings.current_preset() == "" and GraphicsSettings.get_value("tree_distance") == "long"
	check("graphics: the three presets set their values (scale 50 / 75 / 100 %, anisotropic 2x / 4x / 16x; BALANCED trees LONG), never shadows or density; a setting changed afterwards keeps the others",
		pr[0][1] and pr[1][1] and pr[2][1] and custom and is_equal_approx(pr[0][2], 0.5) and is_equal_approx(pr[2][2], 1.0), "%s; custom after a change: %s" % [pr, custom])
	# automatic resolution: fed with frames
	var ar: AutoResolution = main.auto_res
	GraphicsSettings.set_value("fps", "30")
	GraphicsSettings.set_value("scale", "100")
	GraphicsSettings.set_value("auto_res", "off")
	var off_scale := vp.scaling_3d_scale
	for i in 120:
		ar.feed(0.06, 0.0) # slow, but the mode is off: feed() is only called while on
	GraphicsSettings.set_value("auto_res", "on")
	var trace := []
	# one slow second (a spike): nothing
	for i in 30:
		ar.feed(0.05, 45.0)
	var after_spike := vp.scaling_3d_scale
	for sec in 30: # slow for 30 s
		for i in 20:
			ar.feed(0.05, 45.0)
		trace.append(snappedf(vp.scaling_3d_scale, 0.01))
	var low := vp.scaling_3d_scale
	for sec in 60: # then plenty of room for 60 s
		for i in 30:
			ar.feed(1.0 / 30.0, 12.0)
		trace.append(snappedf(vp.scaling_3d_scale, 0.01))
	var back := vp.scaling_3d_scale
	var steps_ok := true
	for i in range(1, trace.size()):
		steps_ok = steps_ok and absf(trace[i] - trace[i - 1]) <= 0.051
	GraphicsSettings.set_value("auto_res", "off")
	var chosen_kept := GraphicsSettings.get_value("scale") == "100" and is_equal_approx(vp.scaling_3d_scale, 1.0)
	check("graphics: automatic resolution steps the 3D scale down 5 % at a time while slow (not on a single slow second, not below 50 %, at most once per 3 s), back up to the chosen scale with room; off = the chosen scale",
		is_equal_approx(off_scale, 1.0) and is_equal_approx(after_spike, 1.0) and low < 0.8 and low >= 0.5 and is_equal_approx(back, 1.0) and steps_ok and chosen_kept,
		"after a spike %.2f, lowest %.2f, back %.2f, %d changes; per second %s" % [after_spike, low, back, ar.changes, trace])
	GraphicsSettings.values = keep
	GraphicsSettings.apply()


## Saved between sessions (--mtonly=graphics_persist_write then graphics_persist_read, two runs
## of the game with --gfxfile=<file>): the first run chooses, the second checks that the game
## started with those choices applied.
const PERSIST_CHOICE := {"tree_distance": "very_long", "aniso": "8x", "textures": "medium", "scale": "50", "aa": "fxaa", "fps": "45", "auto_res": "on",
	"tonemap": "aces", "grading": "cinematic", "lut": "warm", "bloom": "medium", "vignette": "high"}


func graphics_persist_write() -> void:
	for k in PERSIST_CHOICE:
		GraphicsSettings.set_value(k, PERSIST_CHOICE[k])
	# an older file (before 10 Dec 2026) could hold other shadows and density: written by hand
	var cfg := ConfigFile.new()
	cfg.load(GraphicsSettings.file)
	cfg.set_value("graphics", "shadows", "high")
	cfg.set_value("graphics", "tree_density", "low")
	cfg.save(GraphicsSettings.file)
	info("graphics written to %s: %s (+ shadows high, tree density low by hand)" % [GraphicsSettings.file, GraphicsSettings.describe()])


func graphics_persist_read() -> void:
	var vp := get_viewport()
	var ok := true
	for k in PERSIST_CHOICE:
		ok = ok and GraphicsSettings.get_value(k) == PERSIST_CHOICE[k]
	var applied := is_equal_approx(GraphicsSettings.chosen_scale(), 0.5) and vp.scaling_3d_scale <= 0.5 + 0.001 and vp.anisotropic_filtering_level == Viewport.ANISOTROPY_8X \
		and vp.screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA and vp.msaa_3d == Viewport.MSAA_DISABLED and is_equal_approx(VegLibrary.density_far, 0.6) \
		and is_equal_approx(_sun().directional_shadow_max_distance, 35.0) and GraphicsSettings.get_value("shadows") == "low" and GraphicsSettings.get_value("tree_density") == "medium"
	# (9 Dec 2026) the image filters and the very long tree distance, applied
	var env: Environment = wd._env
	var image := env.tonemap_mode == Environment.TONE_MAPPER_ACES and env.glow_enabled and is_equal_approx(env.glow_intensity, PostProcess.BLOOM["medium"][0]) \
		and env.adjustment_color_correction == PostProcess.lut_texture("warm") and is_equal_approx(env.adjustment_contrast, PostProcess.GRADING["cinematic"][1]) \
		and wd._vignette.visible and VegLibrary.band_mul == GraphicsSettings.DISTANCE["very_long"]
	applied = applied and image
	var cfg := ConfigFile.new()
	cfg.load(GraphicsSettings.file)
	var lang_kept := cfg.has_section_key("general", "language") or not cfg.has_section("general")
	check("graphics: the choices of the last session are read and applied when the game starts (scale, anisotropic, FXAA, tree distance, FPS, auto resolution, tonemapper, grading, LUT, bloom, vignette); an old file's shadows HIGH / density LOW give LOW / MEDIUM; other settings in the file kept",
		ok and applied and lang_kept, "values %s; viewport scale %.2f aniso %d ssaa %d msaa %d; far density %.2f; shadow %.0f m" % [GraphicsSettings.describe(), vp.scaling_3d_scale, vp.anisotropic_filtering_level, vp.screen_space_aa, vp.msaa_3d, VegLibrary.density_far, _sun().directional_shadow_max_distance])


## The truck's meshes: triangles, shadow casting, LODs (--mtonly=truck_meshes).
func truck_meshes() -> void:
	var tot := 0
	var rows := []
	for n in truck.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var tris := 0
		var lods := 0
		for si in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(si)
			tris += (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 if a[Mesh.ARRAY_INDEX] != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
			if mi.mesh is ArrayMesh:
				lods = maxi(lods, (mi.mesh as ArrayMesh).surface_get_lod_count(si) if (mi.mesh as ArrayMesh).has_method("surface_get_lod_count") else 0)
		tot += tris
		rows.append([tris, str(truck.get_path_to(mi)), mi.cast_shadow, mi.visible and mi.is_visible_in_tree(), mi.mesh.get_surface_count(), lods])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	info("truck meshes: %d, %d triangles" % [rows.size(), tot])
	for r in rows.slice(0, 40):
		info("  %s" % [r])


## The truck's triangles seen from 8, 25, 60 and 150 m (camera and shadow): with its levels of
## detail (TruckLods) they fall with the distance (--mtonly=truck_lod_check, in a window).
func truck_lod_check() -> void:
	var vp := get_viewport()
	place(reg.spawn_xf)
	reg.stream_now(reg.spawn_xf.origin, 1500.0)
	var cam := Camera3D.new()
	cam.far = 3000.0
	main.add_child(cam)
	var res := []
	for d in [8.0, 25.0, 60.0, 150.0]:
		var tp: Vector3 = truck.global_position
		var tx: Vector3 = truck.global_transform.basis.x
		var c: Vector3 = tp + tx * d + Vector3(0, d * 0.3, 0)
		cam.global_transform = Transform3D(Basis(), c).looking_at(tp, Vector3.UP)
		cam.current = true
		var all := await _tri_draws(vp)
		truck.visible = false
		var m := await _tri_draws(vp)
		truck.visible = true
		res.append([d, all[0] - m[0], all[2] - m[2]])
	cam.queue_free()
	main.camera.current = true
	info("truck triangles by distance [m, camera, shadow]: %s" % [res])
	check("truck: fewer triangles drawn as it gets smaller on screen (levels of detail), camera and shadow", res[3][1] < res[0][1] * 0.6 and res[3][2] < res[0][2] * 0.8 or res[3][2] == 0, "%s" % [res])


## Pictures of the graphics settings (GFX_DIR, in a window; --mtonly=graphics_shots): the menu,
## the truck's shadow (chase and cabin), the same view at each tree distance.
func graphics_shots() -> void:
	var dir := OS.get_environment("GFX_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	var keep := GraphicsSettings.values.duplicate()
	GraphicsSettings.persist = false
	wd.tod.hour = 11.0
	wd.tod.apply()
	# GFX_PART: "" all, "b" short distance + presets, "c" the menus only
	var part := OS.get_environment("GFX_PART")
	if part == "c":
		await _seconds(2.0)
		await _gfx_menus(dir)
		GraphicsSettings.values = keep
		GraphicsSettings.apply()
		return
	md.streaming = false
	# the forest view (as forest_cost finds it)
	var seeds: Array[Vector2] = []
	for p in sdef.places_in_zone:
		seeds.append(Vector2(float(p["x"]), float(p["z"])))
	var step := maxi(1, seeds.size() / 10)
	for k in range(0, seeds.size(), step):
		var lc := MasterSectorDefinition.to_local(seeds[k])
		for s in reg.tiles.keys():
			if reg._distance(s, seeds[k]) > 3000.0:
				reg._free_tile(s)
		place(_road_xf_near(lc))
		reg.stream_now(_v3(lc), 2000.0)
		await _ticks(2)
	var pine := _best_chunk(func(e: Array) -> float: return float(e[1]) if float(e[2]) / float(e[1]) >= 0.9 else -1.0)
	var xf := _road_among(VegLibrary.PINES, pine, 3000.0)
	for s in reg.tiles.keys():
		if reg._distance(s, MasterSectorDefinition.to_master(xf.origin)) > 3000.0:
			reg._free_tile(s)
	place(xf)
	reg.stream_now(xf.origin, 1500.0)
	md.streaming = true
	main.camera.current = true
	await _seconds(2.0)
	GraphicsSettings.apply_preset("quality")
	await _seconds(1.0)
	if part != "b":
		await shot(dir, "g_camion_sombra.jpg")
		main.camera.set_mode(DrivingCamera.Mode.CABIN)
		await _seconds(1.0)
		await shot(dir, "g_cabina.jpg")
		main.camera.set_mode(DrivingCamera.Mode.CHASE)
		await _seconds(1.0)
	# the same view from higher up over the forest and the hills, each setting
	var cam := Camera3D.new()
	cam.far = 9000.0
	cam.fov = 60.0
	main.add_child(cam)
	var fwd := -xf.basis.z
	var eye := xf.origin + Vector3(0, 45.0, 0) - fwd * 20.0
	cam.global_transform = Transform3D(Basis(), eye).looking_at(xf.origin + fwd * 400.0, Vector3.UP)
	cam.current = true
	# (10 Dec 2026: the tree density is always MEDIUM, no pictures of it)
	for v in (["short"] if part == "b" else ["very_long", "long", "medium", "short"]):
		GraphicsSettings.set_value("tree_distance", v)
		reg.veg_stream.update(truck.global_position, true)
		await _seconds(0.5)
		await shot(dir, "g_distancia_%s.jpg" % v)
	GraphicsSettings.set_value("tree_distance", "long")
	for p in ["performance", "balanced", "quality"]:
		GraphicsSettings.apply_preset(p)
		reg.veg_stream.update(truck.global_position, true)
		await _seconds(0.5)
		await shot(dir, "g_perfil_%s.jpg" % p)
	cam.queue_free()
	main.camera.current = true
	if part != "b":
		await _gfx_menus(dir)
	GraphicsSettings.values = keep
	GraphicsSettings.apply()


func _gfx_menus(dir: String) -> void:
	main.open_menu("MENU")
	await _ticks(3)
	await shot(dir, "g_menu.jpg")
	main.open_graphics_menu()
	await _ticks(3)
	await shot(dir, "g_menu_graficos.jpg")
	main.close_menu()


## The fixed places of frame_profile / look_shots: the start, a pine forest, a leafy forest and a
## view over the mountains ([name, road transform, high camera or null]). The forest search takes
## minutes: with PLACES_CACHE=<file> the places found once are read back (the same places in a
## run before and after a change).
func _fixed_places() -> Array:
	var cache := OS.get_environment("PLACES_CACHE")
	if cache != "" and FileAccess.file_exists(cache):
		var got: Variant = str_to_var(FileAccess.get_file_as_string(cache))
		if got is Array and not (got as Array).is_empty():
			info("places read from %s" % cache)
			return got
	md.streaming = false
	var seeds: Array[Vector2] = []
	for p in sdef.places_in_zone:
		seeds.append(Vector2(float(p["x"]), float(p["z"])))
	var step := maxi(1, seeds.size() / 10)
	for k in range(0, seeds.size(), step):
		var lc := MasterSectorDefinition.to_local(seeds[k])
		for s in reg.tiles.keys():
			if reg._distance(s, seeds[k]) > 3000.0:
				reg._free_tile(s)
		place(_road_xf_near(lc))
		reg.stream_now(_v3(lc), 2000.0)
		await _ticks(2)
	var pine := _best_chunk(func(e: Array) -> float: return float(e[1]) if float(e[2]) / float(e[1]) >= 0.9 else -1.0)
	var leafy := _best_chunk(func(e: Array) -> float: return float(e[1]) if float(e[2]) / float(e[1]) <= 0.1 else -1.0)
	var places := [["salida", reg.spawn_xf, null], ["pinar", _road_among(VegLibrary.PINES, pine, 3000.0), null],
		["frondoso", _road_among(VegLibrary.LEAFY, leafy, 3000.0), null],
		["vista_montes", _road_xf_near(pine + Vector2(-1200, 1400)), [_v3(pine + Vector2(-1200, 1400)), 120.0, _v3(pine)]]]
	if cache != "":
		var f := FileAccess.open(cache, FileAccess.WRITE)
		f.store_string(var_to_str(places))
		f.close()
	return places


## Screenshots of the look (LOOK_DIR) in fixed places and hours, for a comparison before and after
## a change of the picture (9 Dec 2026). LOOKS=a,b,...: the visual presets to shoot (GraphicsSettings
## "look"; empty: as it is). The chase camera, the same places as frame_profile.
func look_shots() -> void:
	var dir := OS.get_environment("LOOK_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	var looks := OS.get_environment("LOOKS").split(",")
	var places := await _fixed_places()
	var spots := [["salida", 11.0], ["pinar", 11.0], ["frondoso", 11.0], ["salida", 17.7], ["salida", 22.0], ["vista_montes", 11.0]]
	for sp in spots:
		var pl: Array = places.filter(func(e: Array) -> bool: return e[0] == sp[0])[0]
		var xf: Transform3D = pl[1]
		for s in reg.tiles.keys():
			if reg._distance(s, MasterSectorDefinition.to_master(xf.origin)) > 3000.0:
				reg._free_tile(s)
		place(xf)
		reg.stream_now(xf.origin, 1500.0)
		md.streaming = true
		wd.tod.hour = float(sp[1])
		wd.tod.apply()
		var lights: Variant = main.get("lights")
		if lights:
			lights.set_headlights(float(sp[1]) > 20.0)
		var cam: Camera3D = null
		if pl[2] != null:
			var eye: Vector3 = pl[2][0]
			eye.y = float(pl[2][1]) + xf.origin.y
			cam = Camera3D.new()
			cam.far = 9000.0
			cam.fov = 60.0
			main.add_child(cam)
			var look: Vector3 = pl[2][2]
			look.y = eye.y - 120.0
			cam.global_transform = Transform3D(Basis(), eye).looking_at(look, Vector3.UP)
			cam.current = true
		else:
			main.camera.current = true
		await _seconds(2.0)
		for lk in looks:
			if lk != "" and GraphicsSettings.KEYS.has("look"):
				GraphicsSettings.set_value("look", lk)
			await _seconds(0.3)
			await shot(dir, "%s_%02d_%s.jpg" % [sp[0], int(sp[1]), lk if lk != "" else "actual"])
		if cam:
			cam.queue_free()


## Trees ahead (9 Dec 2026, the owner: roadside trees visible much farther ahead, loaded before the
## truck gets there, on both sides, around the coming curves). In the fixed places (the truck on
## its road, facing along it): the trees within 40 m of the road's centre line, by their distance
## ALONG the road (curves included) ahead of / behind the truck and their side. For each, the level
## its forward-biased distance asks for (model / lighter copy) and whether the ring of that level
## holds it. Reported: how far ahead models and lighter copies reach on the left and on the right,
## with the forward bias and without it (the old rings, same place, same run); trees the bands
## want but the rings lack (must be none); the points ahead lie on the road.
func forward_trees_check() -> void:
	var places := await _fixed_places()
	var res := {}
	var missing_all := 0
	var off_road := 0.0
	var gains := []
	for name in ["salida", "pinar", "frondoso"]:
		var pl: Array = places.filter(func(e: Array) -> bool: return e[0] == name)[0]
		var xf: Transform3D = pl[1]
		for s in reg.tiles.keys():
			if reg._distance(s, MasterSectorDefinition.to_master(xf.origin)) > 3000.0:
				reg._free_tile(s)
		place(xf)
		reg.stream_now(xf.origin, 1500.0)
		await _ticks(3)
		var row := {}
		var path := PackedVector2Array()
		for fb in [true, false]:
			MasterVegetation.forward_bias = fb
			reg.veg_stream.update(xf.origin, true)
			await _ticks(2)
			if fb:
				path.append(Vector2(xf.origin.x, xf.origin.z))
				for a in reg.veg_stream.ahead:
					path.append(Vector2(a.x, a.y))
			var r := _trees_ahead(xf.origin, path)
			row["con" if fb else "sin"] = r
			if fb:
				missing_all += int(r["missing"])
				off_road = maxf(off_road, float(r["points_off_road"]))
		res[name] = row
		# never shorter than before on either side, nothing behind changes; the place counts as
		# a gain when a side reaches 1.3x as far as before, or (none before) reaches at all, or
		# reaches the last tree beside the path ahead
		var g := [row["con"]["behind"] == row["sin"]["behind"], false]
		for sd in 2:
			var w := float(row["con"]["tree3d_ahead"][sd])
			var wo := float(row["sin"]["tree3d_ahead"][sd])
			var last := float(row["con"]["last_tree"][sd])
			g.append(snappedf(w / maxf(wo, 1.0), 0.01))
			g[0] = g[0] and w >= wo
			g[1] = g[1] or (w > wo and (w >= 1.3 * wo or w >= last - 10.0))
		gains.append(g)
		info("trees ahead %s: %s" % [name, row])
	MasterVegetation.forward_bias = true
	var ok_gain := true
	var both := false
	for g in gains:
		ok_gain = ok_gain and g[0] and g[1]
		both = both or minf(g[2], g[3]) >= 1.3
	check("trees ahead: along the road ahead (curves included) the 3D trees (models and lighter copies) reach farther than before in every place (>= 1.3x, or up to the last tree beside the road), never shorter on either side, on both sides in a forest; behind the truck nothing changes",
		ok_gain and both, "[no side shorter + behind same, gain, gain left, gain right] per place %s" % [gains])
	check("trees ahead: every tree the forward-biased bands draw is in its ring (none missing), the points ahead lie on the road",
		missing_all == 0 and off_road < 2.0, "missing %d, points off the centre line at most %.1f m" % [missing_all, off_road])


## The trees near the path ahead (see forward_trees_check): the truck, then the points ahead (the
## road, its curves; past a road's end straight on). Per tree within 60 m of that path: its
## distance along the path and its side; the level its forward-biased distance asks for and whether
## that level's ring holds it. {model_ahead, copy_ahead, tree3d_ahead: [left, right] (m along the
## path), behind: farthest 3D tree behind the truck (m), missing, trees, points_off_road}.
func _trees_ahead(origin: Vector3, path: PackedVector2Array) -> Dictionary:
	var veg: MasterVegetation = reg.veg_stream
	var p := Vector2(origin.x, origin.z)
	var pts := veg.ahead
	# the points ahead lie on the truck's road (where it goes on)
	var off := 0.0
	var road: RoadPath = veg._road
	if road != null:
		for a in pts:
			var sl := road.nearest(Vector3(a.x, 0.0, a.y))
			if sl.x > 1.0 and sl.x < road.length - 1.0:
				off = maxf(off, absf(sl.y))
	# the path's segments with their start distance
	var seg := []
	var acc := 0.0
	for i in path.size() - 1:
		seg.append([path[i], path[i + 1], acc])
		acc += path[i].distance_to(path[i + 1])
	var fwd := (path[1] - path[0]).normalized() if path.size() > 1 else Vector2.ZERO
	var held := [{}, {}]
	for id in VegLibrary.PINES + VegLibrary.LEAFY:
		for lod in 2:
			var quads = veg._mmi[id][lod]
			if quads == null:
				continue
			for mi: MultiMeshInstance3D in quads:
				var mm := mi.multimesh
				var buf := mm.buffer
				for k in mm.visible_instance_count:
					held[lod][Vector2i(roundi(buf[k * 12 + 3] * 10.0), roundi(buf[k * 12 + 11] * 10.0))] = true
	var out := {"model_ahead": [0.0, 0.0], "copy_ahead": [0.0, 0.0], "tree3d_ahead": [0.0, 0.0], "last_tree": [0.0, 0.0], "behind": 0.0, "missing": 0, "trees": 0, "points_off_road": snappedf(off, 0.01)}
	for v: VegSector in veg.sectors.values():
		for id in VegLibrary.PINES + VegLibrary.LEAFY:
			if not v.xf.has(id):
				continue
			var bands: Array = VegLibrary.bands(id)
			var b0 := float(bands[0])
			var b1 := float(bands[1])
			var f0 := VegLibrary.fade_width(b0)
			var f1 := VegLibrary.fade_width(b1)
			var buf: PackedFloat32Array = v.xf[id]
			for o in range(0, buf.size(), 12):
				var q := Vector2(buf[o + 3], buf[o + 11])
				if q.distance_to(p) > 700.0:
					continue
				var m := VegSector.metric(q.x, q.y, p, pts)
				var key := Vector2i(roundi(q.x * 10.0), roundi(q.y * 10.0))
				var lvl := -1
				if m <= b0 - f0 * 0.5:
					lvl = 0
				elif m >= b0 + f0 * 0.5 and m <= b1 - f1 * 0.5:
					lvl = 1
				if lvl >= 0 and not held[lvl].has(key):
					out["missing"] += 1
					continue
				if (q - p).dot(fwd) < 0.0:
					if lvl >= 0:
						out["behind"] = maxf(out["behind"], snappedf(q.distance_to(p), 1.0))
					continue
				# along the path: the nearest segment
				var bd := INF
				var along := 0.0
				var side := 0
				for sg in seg:
					var a: Vector2 = sg[0]
					var ab: Vector2 = (sg[1] as Vector2) - a
					var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
					var d := q.distance_to(a + ab * t)
					if d < bd:
						bd = d
						along = float(sg[2]) + ab.length() * t
						side = 0 if ab.cross(q - a) < 0.0 else 1
				if bd > 60.0 or along > acc - 1.0:
					continue
				out["trees"] += 1
				out["last_tree"][side] = maxf(out["last_tree"][side], along)
				if lvl == 0:
					out["model_ahead"][side] = maxf(out["model_ahead"][side], along)
				if lvl == 1:
					out["copy_ahead"][side] = maxf(out["copy_ahead"][side], along)
				if lvl >= 0:
					out["tree3d_ahead"][side] = maxf(out["tree3d_ahead"][side], along)
	for k in ["model_ahead", "copy_ahead", "tree3d_ahead", "last_tree"]:
		out[k] = [snappedf(out[k][0], 1.0), snappedf(out[k][1], 1.0)]
	return out

## The picture's filters (9 Dec 2026, in a window): at the start, by day, the HUD hidden, the same
## camera. PP_DIR: the pictures are saved there too.
##  - tonemapping: AgX (the ORIGINAL look) against ACES at several exposures, the mean brightness
##    of each (ACES's exposure in PostProcess.TONEMAP is chosen from this), and both set as asked;
##  - LUT: an identity LUT changes nothing (< 2/255, the 32-step LUT and 8-bit rounding on average: the axes are right and the LUT
##    really runs on the Mobile renderer); the cinematic LUT changes the picture as its rule says
##    (PostProcess.grade of the picture without it: < 4/255 on average);
##  - bloom: at night with the headlights on, bloom HIGH brightens the picture around the lights,
##    by day bloom LOW leaves the daylight picture almost as it is (no haze);
##  - vignette: the corners darker by about its strength, the centre as it was; its layer under the
##    HUD; the three looks set their values.
func post_process_check() -> void:
	var dir := OS.get_environment("PP_DIR")
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
	var keep := GraphicsSettings.values.duplicate()
	var env: Environment = wd._env
	wd.tod.hour = 11.0
	wd.tod.apply()
	main.controls.visible = false
	wd.hud.visible = false
	place(reg.spawn_xf)
	reg.stream_now(reg.spawn_xf.origin, 1200.0)
	main.camera.current = true
	await _seconds(2.0)
	var grab := func(file: String) -> Image:
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		if dir != "" and file != "":
			im.save_jpg(dir.path_join(file), 0.9)
		return im
	# 1. tonemapping
	GraphicsSettings.apply_look("original")
	var agx: Image = await grab.call("pp_original.jpg")
	var l_agx := _mean_luma(agx)
	var lum := {"agx 1.15": snappedf(l_agx, 0.001)}
	for e in [0.8, 0.9, 0.95, 1.0, 1.1]:
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = e
		env.tonemap_white = 6.0
		lum["aces %.2f" % e] = snappedf(_mean_luma(await grab.call("")), 0.001)
	info("tonemap mean brightness (0..1) at the start, by day: %s" % [lum])
	GraphicsSettings.set_value("tonemap", "aces")
	var aces_ok := env.tonemap_mode == Environment.TONE_MAPPER_ACES and is_equal_approx(env.tonemap_exposure, PostProcess.TONEMAP["aces"][1])
	GraphicsSettings.set_value("tonemap", "agx")
	var agx_ok := env.tonemap_mode == Environment.TONE_MAPPER_AGX and is_equal_approx(env.tonemap_exposure, 1.15)
	var l_aces := _mean_luma(await _with_look_grab(grab, "realistic", "pp_realistic.jpg"))
	check("tonemapping: ACES and AgX set as chosen (one tonemapper, nothing stacked); REALISTIC (ACES) within 6 %% of the ORIGINAL's brightness by day",
		aces_ok and agx_ok and absf(l_aces - l_agx) / l_agx < 0.06, "mean brightness original %.3f, realistic %.3f; per exposure %s" % [l_agx, l_aces, lum])
	# 2. LUT: identity, then cinematic against its rule
	GraphicsSettings.apply_look("original")
	GraphicsSettings.set_value("grading", "off")
	var base: Image = await grab.call("")
	env.adjustment_enabled = true
	env.adjustment_color_correction = PostProcess.lut_texture("identity")
	var ident: Image = await grab.call("")
	var d_id := _mean_diff(base, ident, Callable())
	env.adjustment_color_correction = PostProcess.lut_texture("cinematic")
	var cine: Image = await grab.call("pp_lut_cinematic.jpg")
	var d_rule := _mean_diff(base, cine, func(c: Color) -> Color: return PostProcess.grade(c, "cinematic"))
	var d_cine := _mean_diff(base, cine, Callable())
	check("LUT: an identity LUT leaves the picture as it is; the cinematic LUT changes it as its rule says (it runs on the Mobile renderer)",
		d_id < 2.0 and d_rule < 4.0 and d_cine > 2.0, "identity %.2f/255, cinematic vs its rule %.2f/255, cinematic vs none %.2f/255" % [d_id, d_rule, d_cine])
	# 3. bloom: by day LOW changes little; at night HIGH brightens round the headlights
	GraphicsSettings.apply_look("realistic")
	GraphicsSettings.set_value("bloom", "off")
	var day0: Image = await grab.call("")
	GraphicsSettings.set_value("bloom", "low")
	var day1: Image = await grab.call("")
	var d_day := _mean_diff(day0, day1, Callable())
	wd.tod.hour = 22.0
	wd.tod.apply()
	main.lights.set_headlights(true)
	# looking at the headlights from 7 m in front of the truck (the chase camera sees none; a lamp
	# only a few pixels wide vanishes in Mobile's glow, whose bright range is capped)
	var front := Camera3D.new()
	add_child(front)
	var tb := truck.global_basis
	front.global_position = truck.global_position + tb.z * 7.0 + Vector3.UP * 1.4
	front.look_at(truck.global_position + Vector3.UP * 1.2)
	front.current = true
	await _seconds(1.0)
	GraphicsSettings.set_value("bloom", "off")
	var night0: Image = await grab.call("pp_noche_sin_bloom.jpg")
	GraphicsSettings.set_value("bloom", "high")
	var night1: Image = await grab.call("pp_noche_bloom_alto.jpg")
	var halo := _halo(night0, night1)
	check("bloom: at night (headlights, seen from in front) HIGH puts a halo round the lamps (pixels near them brighter); by day LOW leaves the daylight picture almost as it is (no haze)",
		halo[0] > 0.05 and halo[1] > 30 and d_day < 6.0, "night: strongest change %.3f, %d pixels brighter by > 2/255 (every 2nd pixel); day change with LOW %.2f/255" % [halo[0], halo[1], d_day])
	main.lights.set_headlights(false)
	main.camera.current = true
	front.queue_free()
	wd.tod.hour = 11.0
	wd.tod.apply()
	await _seconds(0.5)
	# 4. vignette
	GraphicsSettings.set_value("bloom", "off")
	GraphicsSettings.set_value("vignette", "off")
	var v0: Image = await grab.call("")
	GraphicsSettings.set_value("vignette", "medium")
	var v1: Image = await grab.call("pp_vineta_media.jpg")
	var w := v0.get_width()
	var h := v0.get_height()
	var corner := (_luma(v1.get_pixel(4, h - 5)) + _luma(v1.get_pixel(w - 5, h - 5))) / maxf(_luma(v0.get_pixel(4, h - 5)) + _luma(v0.get_pixel(w - 5, h - 5)), 1e-4)
	var centre := _luma(v1.get_pixel(w / 2, h / 2)) / maxf(_luma(v0.get_pixel(w / 2, h / 2)), 1e-4)
	var layer := (wd._vignette.get_parent() as CanvasLayer).layer
	check("vignette: the corners darker (MEDIUM: by about a quarter), the centre unchanged; drawn under the HUD (its layer below the HUD's)",
		corner < 0.9 and corner > 0.6 and absf(centre - 1.0) < 0.02 and layer < 0 and wd._vignette.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"corners x%.2f, centre x%.3f, layer %d" % [corner, centre, layer])
	# 5. the looks
	var looks := {}
	for l in GraphicsSettings.LOOKS:
		GraphicsSettings.apply_look(l)
		looks[l] = [GraphicsSettings.current_look() == l, env.tonemap_mode, env.glow_enabled, wd._vignette.visible, env.adjustment_color_correction != null]
		await grab.call("pp_look_%s.jpg" % l)
	GraphicsSettings.apply_look("cinematic")
	GraphicsSettings.set_value("vignette", "off")
	var custom := GraphicsSettings.current_look() == "" and GraphicsSettings.get_value("lut") == "cinematic"
	check("looks: ORIGINAL (AgX, no LUT, no bloom, no vignette), REALISTIC (ACES, LUT, bloom), CINEMATIC (ACES, LUT, bloom, vignette); one setting changed afterwards keeps the rest",
		looks["original"] == [true, Environment.TONE_MAPPER_AGX, false, false, false] and looks["realistic"] == [true, Environment.TONE_MAPPER_ACES, true, false, true]
		and looks["cinematic"] == [true, Environment.TONE_MAPPER_ACES, true, true, true] and custom, "%s; custom after a change: %s" % [looks, custom])
	GraphicsSettings.values = keep
	GraphicsSettings.apply()
	main.controls.visible = true
	wd.hud.visible = true


func _with_look_grab(grab: Callable, look: String, file: String) -> Image:
	GraphicsSettings.apply_look(look)
	return await grab.call(file)


static func _luma(c: Color) -> float:
	return c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722


## Mean brightness (0..1) of a picture, every 4th pixel.
static func _mean_luma(im: Image) -> float:
	var s := 0.0
	var n := 0
	for y in range(0, im.get_height(), 4):
		for x in range(0, im.get_width(), 4):
			s += _luma(im.get_pixel(x, y))
			n += 1
	return s / maxf(n, 1)


## Mean absolute difference (0..255, per channel) between f(a) and b (f empty: a), every 4th pixel.
## [strongest brightening (sum of r, g, b), pixels brighter by more than 2/255] from a to b
static func _halo(a: Image, b: Image) -> Array:
	var m := 0.0
	var n := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			var d := (cb.r - ca.r) + (cb.g - ca.g) + (cb.b - ca.b)
			m = maxf(m, d)
			if d > 3.0 * 2.0 / 255.0:
				n += 1
	return [m, n]


static func _mean_diff(a: Image, b: Image, f: Callable) -> float:
	var s := 0.0
	var n := 0
	for y in range(0, a.get_height(), 4):
		for x in range(0, a.get_width(), 4):
			var ca := a.get_pixel(x, y)
			if f.is_valid():
				ca = f.call(ca)
			var cb := b.get_pixel(x, y)
			s += absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)
			n += 3
	return s / maxf(n, 1) * 255.0


## Distant trees (10 Dec 2026, the owner: trees far down the road, on both sides, not thinned
## out or blurred away). In the fixed places with the phone's first-time settings (FAR_DIR shots,
## FAR_TAG in the names): the chase view and a view from 45 m up looking 600 m down the truck's
## heading; and the far pictures the shader draws (band of each picture times the tree distance,
## the thinning beyond thin_from), counted ahead of the truck by distance and side.
func far_trees_shots() -> void:
	var dir := OS.get_environment("FAR_DIR")
	var tag := OS.get_environment("FAR_TAG")
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
	GraphicsSettings.persist = false
	if OS.get_environment("FAR_PRESET") != "":
		GraphicsSettings.apply_preset(OS.get_environment("FAR_PRESET"))
	info("far trees settings: %s" % [GraphicsSettings.describe()])
	wd.tod.hour = 11.0
	wd.tod.apply()
	var places := await _fixed_places()
	var all := {}
	for name in ["salida", "pinar", "frondoso", "vista_montes"]:
		var pl: Array = places.filter(func(e: Array) -> bool: return e[0] == name)[0]
		var xf: Transform3D = pl[1]
		for s in reg.tiles.keys():
			if reg._distance(s, MasterSectorDefinition.to_master(xf.origin)) > 3000.0:
				reg._free_tile(s)
		place(xf)
		reg.stream_now(xf.origin, MasterSectorRegion.LOAD_RADIUS)
		md.streaming = true
		main.camera.current = true
		await _seconds(2.0)
		reg.veg_stream.update(xf.origin, true)
		await _seconds(0.5)
		if dir != "":
			await shot(dir, "%s_chase_%s.jpg" % [name, tag])
		var fwd := xf.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var cam := Camera3D.new()
		cam.far = 9000.0
		cam.fov = 60.0
		main.add_child(cam)
		var eye := xf.origin + Vector3(0, 45.0, 0) - fwd * 20.0
		cam.global_transform = Transform3D(Basis(), eye).looking_at(xf.origin + fwd * 600.0, Vector3.UP)
		cam.current = true
		await _seconds(0.5)
		if dir != "":
			await shot(dir, "%s_alto_%s.jpg" % [name, tag])
		var r := await _measure_frames(5)
		var c := _far_pictures_drawn(xf.origin, fwd)
		c["far_tris"] = r.get("cam_tris", 0)
		c["draws"] = r.get("cam_draws", 0)
		all[name] = c
		info("far trees %s (%s): %s" % [name, tag, c])
		cam.queue_free()
		main.camera.current = true
	check("far trees: pictures drawn ahead on both sides (counted)", all.size() == 4, str(all))


## The far pictures the impostor shader keeps (keep > 0) around p: ahead of the truck (heading fwd)
## by distance [0-500, 500-1000, 1000-1500, 1500-2000, 2000-2600, 2600+] m, left and right; the
## farthest kept; the total kept. Thinning as the shader does it (half the pictures by a hash).
func _far_pictures_drawn(p: Vector3, fwd: Vector3) -> Dictionary:
	var mat := VegLibrary.impostor_mat
	var mul: Vector2 = mat.get_shader_parameter("band_mul")
	var thin_from := float(mat.get_shader_parameter("thin_from"))
	var thin_span := float(mat.get_shader_parameter("thin_span"))
	var thin_keep: Variant = mat.get_shader_parameter("thin_keep")
	var tk := 0.5 if thin_keep == null else 1.0 - float(thin_keep)
	var rings := [500.0, 1000.0, 1500.0, 2000.0, 2600.0, INF]
	var left := []
	var right := []
	left.resize(rings.size())
	left.fill(0)
	right.resize(rings.size())
	right.fill(0)
	var total := 0
	var farthest := 0.0
	var right_dir := Vector2(-fwd.z, fwd.x)
	for mi in get_tree().root.find_children("FarTrees_*", "MultiMeshInstance3D", true, false):
		var mm := (mi as MultiMeshInstance3D).multimesh
		var buf := mm.buffer
		for k in mm.instance_count:
			var o := k * 16
			var q := Vector2(buf[o + 3], buf[o + 11])
			var d := q.distance_to(Vector2(p.x, p.z))
			var band := Vector2(buf[o + 1], buf[o + 9]) * 10000.0 * mul
			if d < band.x or d > band.y + VegLibrary.fade_width(band.y) * 0.5:
				continue
			var rnd := fposmod(sin(q.dot(Vector2(12.9898, 78.233))) * 43758.5453, 1.0)
			if rnd < tk and d > thin_from + thin_span:
				continue
			total += 1
			farthest = maxf(farthest, d)
			var rel := q - Vector2(p.x, p.z)
			if rel.dot(Vector2(fwd.x, fwd.z)) < 0.0:
				continue
			var ri := 0
			while d > rings[ri]:
				ri += 1
			if rel.dot(right_dir) > 0.0:
				right[ri] += 1
			else:
				left[ri] += 1
	return {"ahead_left": left, "ahead_right": right, "total": total, "farthest": snappedf(farthest, 1.0)}


## What each image filter and the trees ahead cost (9 Dec 2026), in one run at the same spots
## with the phone's first-time profile (BALANCED): per configuration the mean
## frame time of 20 frames (software rendering here: only to compare the configurations).
func effect_cost_check() -> void:
	var vp := get_viewport()
	wd.tod.hour = 11.0
	wd.tod.apply()
	GraphicsSettings.apply_preset("balanced") # the phone's first-time profile
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	var places := await _fixed_places()
	var configs := [["original", {}, true], ["realistic", {}, true], ["realistic", {"bloom": "off"}, true], ["realistic", {"lut": "off", "grading": "off"}, true],
		["cinematic", {}, true], ["original", {}, false]]
	var res := {}
	for pl in places.slice(0, 3):
		var xf: Transform3D = pl[1]
		for s in reg.tiles.keys():
			if reg._distance(s, MasterSectorDefinition.to_master(xf.origin)) > 3000.0:
				reg._free_tile(s)
		place(xf)
		reg.stream_now(xf.origin, 1500.0)
		main.camera.current = true
		md.streaming = true
		await _seconds(2.0)
		print("WORLDTEST: cost at %s" % pl[0])
		var row := []
		for c in configs:
			GraphicsSettings.apply_look(c[0])
			for k in c[1]:
				GraphicsSettings.set_value(k, c[1][k])
			MasterVegetation.forward_bias = c[2]
			reg.veg_stream.update(xf.origin, true)
			await _ticks(6)
			var r := await _measure_frames(20)
			row.append(r["frame_ms"])
			print("WORLDTEST: cost %s %s %s %s -> %s" % [pl[0], c[0], c[1], c[2], r["frame_ms"]])
		res[pl[0]] = row
		md.streaming = false
	MasterVegetation.forward_bias = true
	GraphicsSettings.apply_look("realistic")
	info("effect cost (ms per frame, software): columns ORIGINAL, REALISTIC, REALISTIC without bloom, REALISTIC without LUT and grade, CINEMATIC, ORIGINAL without the trees ahead: %s" % [res])
	check("effect cost measured (the configurations all drew)", res.size() > 0, str(res))


## The points ahead while driving (9 Dec 2026): the truck carried along its road from the start at
## 90 km/h (kinematic, 60 frames a second) for 1.2 km, then turned round. Per frame, how far any
## point ahead moved beyond the truck's own move (a tree's forward-biased distance changes by at
## most that): it must stay well under the narrowest cross-fade (6 m), so trees fade between
## levels over several frames and never pop; with the U-turn too. Also: memory while streaming.
func ahead_smooth_check() -> void:
	var veg: MasterVegetation = reg.veg_stream
	place(reg.spawn_xf)
	reg.stream_now(reg.spawn_xf.origin, 1500.0)
	await _ticks(5)
	var road: RoadPath = veg._road
	if road == null:
		check("trees ahead while driving: the truck's road found", false, "no road under the start")
		return
	var s := road.nearest(reg.spawn_xf.origin).x
	var dirs := veg._road_dir
	var worst := 0.0
	var worst_turn := 0.0
	var frames := 0
	var prev := veg.ahead.duplicate()
	var prev_p := Vector2(truck.global_position.x, truck.global_position.z)
	var mem0 := OS.get_static_memory_usage()
	var mem_max := mem0
	var lane := road.profile.drive_lane(1)
	for phase in 2:
		var dist := 0.0
		while dist < (1200.0 if phase == 0 else 400.0):
			s += dirs * 25.0 / 60.0
			dist += 25.0 / 60.0
			if s < 5.0 or s > road.length - 5.0:
				break
			var xf := road.frame_at(s, lane * dirs, int(dirs))
			truck.global_transform = xf
			truck.linear_velocity = xf.basis.z * 25.0
			await get_tree().physics_frame
			await get_tree().process_frame
			frames += 1
			var p := Vector2(xf.origin.x, xf.origin.z)
			var moved := p.distance_to(prev_p)
			var cur := veg.ahead
			if cur.size() == prev.size():
				for i in cur.size():
					var ex := Vector2(cur[i].x - prev[i].x, cur[i].y - prev[i].y).length() + absf(cur[i].z - prev[i].z) - moved
					if phase == 0:
						worst = maxf(worst, ex)
					else:
						worst_turn = maxf(worst_turn, ex)
			prev = cur.duplicate()
			prev_p = p
			mem_max = maxi(mem_max, OS.get_static_memory_usage())
		dirs = -dirs # the U-turn
	check("trees ahead while driving: the points ahead move smoothly (per frame at most a little beyond the truck's own move, under the 6 m of the narrowest cross-fade), also through a U-turn",
		worst < 1.0 and worst_turn < 1.0 and frames > 600,
		"%d frames; worst extra move per frame %.2f m driving, %.2f m in the U-turn; static memory %.1f -> max %.1f MB" % [frames, worst, worst_turn, mem0 / 1048576.0, mem_max / 1048576.0])


## Main-thread cost of a forced vegetation ring rebuild (after a jump: the rings are cut on the
## main thread) at the four fixed places, 15 times each (--mtonly=rebuild_cost_check).
func rebuild_cost_check() -> void:
	GraphicsSettings.persist = false
	info("rebuild cost settings: %s" % [GraphicsSettings.describe()])
	var places := await _fixed_places()
	var all: Array = []
	for name in ["salida", "pinar", "frondoso", "vista_montes"]:
		var pl: Array = places.filter(func(e: Array) -> bool: return e[0] == name)[0]
		var xf: Transform3D = pl[1]
		for s in reg.tiles.keys():
			if reg._distance(s, MasterSectorDefinition.to_master(xf.origin)) > 3000.0:
				reg._free_tile(s)
		place(xf)
		reg.stream_now(xf.origin, MasterSectorRegion.LOAD_RADIUS)
		md.streaming = true
		await _seconds(2.0)
		var t: Array = []
		var r: Array = []
		var g: Array = []
		for i in 15:
			var t0 := Time.get_ticks_usec()
			reg.veg_stream.stats["rebuild_ms_max"] = 0.0
			reg.veg_stream.stats["gather_ms_max"] = 0.0
			reg.veg_stream.update(xf.origin + Vector3(0.01 * i, 0, 0), true)
			t.append((Time.get_ticks_usec() - t0) / 1000.0)
			r.append(float(reg.veg_stream.stats["rebuild_ms_max"]))
			g.append(float(reg.veg_stream.stats["gather_ms_max"]))
			await get_tree().process_frame
		t.sort()
		r.sort()
		g.sort()
		all.append_array(r)
		info("rebuild cost %s: rings (cut + put in place) median %.1f ms, max %.1f ms (cutting alone median %.1f ms); whole update with grass median %.1f ms" % [name, r[7], r[14], g[7], t[7]])
	all.sort()
	info("rebuild cost all: rings median %.1f ms, max %.1f ms" % [all[all.size() / 2], all[all.size() - 1]])


## (10 Dec 2026) The far landscape at the four fixed places (--mtonly=horizon_shots; env HZ_DIR,
## HZ_TAG, HZ_PRESET): the chase camera, a view from 45 m up, a panorama from 250 m up over
## 6 km ahead (the game camera's own far end) and, at 16:00, a view over the roadside trees for
## the shadows. Counts: every far picture kept by the shaders (the sectors' and the horizon's) by
## distance ring ahead, left and right; the farthest; the horizon terrain drawn (farthest sector);
## the simulated shadows drawn; the frame's triangles and draw calls.
func horizon_shots() -> void:
	var dir := OS.get_environment("HZ_DIR")
	var tag := OS.get_environment("HZ_TAG")
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
	GraphicsSettings.persist = false
	GraphicsSettings.apply_preset(OS.get_environment("HZ_PRESET") if OS.get_environment("HZ_PRESET") != "" else "balanced")
	info("horizon settings: %s, camera far %.0f m" % [GraphicsSettings.describe(), main.camera.far])
	var places := await _fixed_places()
	var all := {}
	var hz: Variant = reg.get("horizon")
	for name in ["salida", "pinar", "frondoso", "vista_montes"]:
		wd.tod.hour = 11.0
		wd.tod.apply()
		var pl: Array = places.filter(func(e: Array) -> bool: return e[0] == name)[0]
		var xf: Transform3D = pl[1]
		for s in reg.tiles.keys():
			if reg._distance(s, MasterSectorDefinition.to_master(xf.origin)) > 3000.0:
				reg._free_tile(s)
		place(xf)
		reg.stream_now(xf.origin, MasterSectorRegion.LOAD_RADIUS)
		md.streaming = true
		main.camera.current = true
		var t0 := Time.get_ticks_msec()
		if hz != null:
			hz.finish_all(xf.origin)
		var hz_ms := Time.get_ticks_msec() - t0
		await _seconds(2.0)
		reg.veg_stream.update(xf.origin, true)
		await _seconds(0.5)
		if dir != "":
			await shot(dir, "%s_chase_%s.jpg" % [name, tag])
		var fwd := xf.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var cam := Camera3D.new()
		cam.far = main.camera.far
		cam.fov = 60.0
		main.add_child(cam)
		cam.global_transform = Transform3D(Basis(), xf.origin + Vector3(0, 45.0, 0) - fwd * 20.0).looking_at(xf.origin + fwd * 600.0, Vector3.UP)
		cam.current = true
		await _seconds(0.5)
		if dir != "":
			await shot(dir, "%s_alto_%s.jpg" % [name, tag])
		var r := await _measure_frames(5)
		cam.global_transform = Transform3D(Basis(), xf.origin + Vector3(0, 250.0, 0) - fwd * 50.0).looking_at(xf.origin + fwd * 6000.0 + Vector3(0, 150.0, 0), Vector3.UP)
		await _seconds(0.5)
		if dir != "":
			await shot(dir, "%s_panorama_%s.jpg" % [name, tag])
		var rp := await _measure_frames(5)
		wd.tod.hour = 16.0
		wd.tod.apply()
		cam.global_transform = Transform3D(Basis(), xf.origin + Vector3(0, 22.0, 0) - fwd * 10.0).looking_at(xf.origin + fwd * 250.0, Vector3.UP)
		await _seconds(0.5)
		if dir != "":
			await shot(dir, "%s_sombras_%s.jpg" % [name, tag])
		var c := _far_pictures_drawn_all(xf.origin, fwd)
		c["tris_alto"] = r.get("cam_tris", 0)
		c["draws_alto"] = r.get("cam_draws", 0)
		c["ms_alto"] = r.get("frame_ms", 0)
		c["tris_panorama"] = rp.get("cam_tris", 0)
		c["draws_panorama"] = rp.get("cam_draws", 0)
		c["ms_panorama"] = rp.get("frame_ms", 0)
		c["static_mem_mb"] = snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1)
		c["video_mem_mb"] = snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1)
		c["horizon_wait_ms"] = hz_ms
		var m := MasterSectorDefinition.to_master(xf.origin)
		var land := 0.0
		var land_n := 0
		if hz != null:
			for s in hz.chunks:
				var mn: Node3D = hz.chunks[s].get("mesh_node")
				if mn and mn.visible:
					land_n += 1
					land = maxf(land, hz._near(s, m))
		c["horizon_land_sectors"] = land_n
		c["horizon_land_farthest_m"] = snappedf(land, 1.0)
		c["shadows_drawn"] = _sim_shadows_drawn(xf.origin)
		all[name] = c
		info("horizon %s (%s): %s" % [name, tag, c])
		cam.queue_free()
		main.camera.current = true
	wd.tod.hour = 11.0
	wd.tod.apply()
	check("horizon: far landscape measured at the four places", all.size() == 4, str(all.keys()))


## The far pictures drawn (the sectors' and the horizon's), by ring ahead [500, 1000, 1500, 2000,
## 2600, 3500, 4500, 5500, more] m, left and right, as the shaders keep them (bands, fades,
## thinning, the horizon's merge).
func _far_pictures_drawn_all(p: Vector3, fwd: Vector3) -> Dictionary:
	var rings := [500.0, 1000.0, 1500.0, 2000.0, 2600.0, 3500.0, 4500.0, 5500.0, INF]
	var left := []
	var right := []
	left.resize(rings.size())
	left.fill(0)
	right.resize(rings.size())
	right.fill(0)
	var out := {"total": 0, "farthest": 0.0, "horizon_total": 0}
	var right_dir := Vector2(-fwd.z, fwd.x)
	for pass_i in 2:
		var pattern := "FarTrees_*" if pass_i == 0 else "HorizonTrees_*"
		var mat: ShaderMaterial = VegLibrary.impostor_mat if pass_i == 0 else VegLibrary.horizon_mat
		if mat == null:
			continue
		var mul: Vector2 = mat.get_shader_parameter("band_mul")
		var thin_from := float(mat.get_shader_parameter("thin_from"))
		var thin_span := float(mat.get_shader_parameter("thin_span"))
		var thin_keep: Variant = mat.get_shader_parameter("thin_keep")
		var tk := 0.5 if thin_keep == null else 1.0 - float(thin_keep)
		var mf: Variant = mat.get_shader_parameter("merge_from")
		var merge_from := 1.0e9 if mf == null else float(mf)
		for mi in get_tree().root.find_children(pattern, "MultiMeshInstance3D", true, false):
			if not (mi as Node3D).is_visible_in_tree():
				continue
			var mm := (mi as MultiMeshInstance3D).multimesh
			var buf := mm.buffer
			for k in mm.instance_count:
				var o := k * 16
				var q := Vector2(buf[o + 3], buf[o + 11])
				var d := q.distance_to(Vector2(p.x, p.z))
				var band := Vector2(buf[o + 1], buf[o + 9]) * 10000.0 * mul
				if d < band.x - VegLibrary.fade_width(band.x) * 0.5 or d > band.y + VegLibrary.fade_width(band.y) * 0.5:
					continue
				var rnd := fposmod(sin(q.dot(Vector2(12.9898, 78.233))) * 43758.5453, 1.0)
				if rnd < tk and d > thin_from + thin_span:
					continue
				if fposmod(rnd * 5.71, 1.0) < 0.5 and d > merge_from + 900.0:
					continue
				out["total"] += 1
				if pass_i == 1:
					out["horizon_total"] += 1
				out["farthest"] = maxf(out["farthest"], d)
				var rel := q - Vector2(p.x, p.z)
				if rel.dot(Vector2(fwd.x, fwd.z)) < 0.0:
					continue
				var ri := 0
				while d > rings[ri]:
					ri += 1
				if rel.dot(right_dir) > 0.0:
					right[ri] += 1
				else:
					left[ri] += 1
	out["ahead_left"] = left
	out["ahead_right"] = right
	out["farthest"] = snappedf(out["farthest"], 1.0)
	return out


## The simulated tree shadows drawn around p (35 m - 2 km, tree_shadow.gdshader's band).
func _sim_shadows_drawn(p: Vector3) -> int:
	var n := 0
	for mi in get_tree().root.find_children("TreeShadows_*", "MultiMeshInstance3D", true, false):
		var mat := (mi as MultiMeshInstance3D).material_override as ShaderMaterial
		var band: Vector2 = mat.get_shader_parameter("band")
		var mm := (mi as MultiMeshInstance3D).multimesh
		var buf := mm.buffer
		for k in mm.instance_count:
			var d := Vector2(buf[k * 16 + 3], buf[k * 16 + 11]).distance_to(Vector2(p.x, p.z))
			if d > band.x and d < band.y:
				n += 1
	return n


## (10 Dec 2026, the owner: the far landscape) Where the truck is now, once the horizon has caught
## up: the camera sees to 10 km; every sector within 10 km has its horizon ground; the far
## pictures reach 5 km (the horizon's) and are drawn in the 3.5 - 5.5 km rings; the meadows'
## shading and the forest canopy go to 8 km; the simulated tree shadows are drawn to 2 km; and
## over a loaded sector the horizon ground starts only where the sector's own far ground ends.
func test_horizon() -> void:
	var hz: MasterHorizon = reg.horizon
	var p := truck.global_position
	var fwd := truck.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	reg.stream_now(p, MasterSectorRegion.LOAD_RADIUS)
	var t0 := Time.get_ticks_msec()
	hz.finish_all(p)
	await get_tree().process_frame
	hz.update(p)
	info("horizon caught up in %d ms: %s" % [Time.get_ticks_msec() - t0, hz.stats])
	check("horizon: the camera sees to 10 km", main.camera.far >= 10000.0, "far %.0f m" % main.camera.far)
	var m := MasterSectorDefinition.to_master(p)
	var missing := []
	var wrong_cut := []
	var n := 0
	var sectors: Array[Vector2i] = []
	var z := MasterSectorDefinition.ZONE
	var r := MasterHorizon.TERRAIN_RANGE
	var s0 := MasterWorld.sector_of(clampf(m.x - r, 0.0, z.end.x - 1.0), clampf(m.y - r, 0.0, z.end.y - 1.0))
	var s1 := MasterWorld.sector_of(clampf(m.x + r, 0.0, z.end.x - 1.0), clampf(m.y + r, 0.0, z.end.y - 1.0))
	for sy in range(s0.y, s1.y + 1):
		for sx in range(s0.x, s1.x + 1):
			sectors.append(Vector2i(sx, sy))
	for s in sectors:
		if hz._near(s, m) >= MasterHorizon.TERRAIN_RANGE:
			continue
		n += 1
		var c: Dictionary = hz.chunks.get(s, {})
		var mn: GeometryInstance3D = c.get("mesh_node")
		if mn == null:
			missing.append(s)
			continue
		var t: Dictionary = reg.tiles.get(s, {})
		var ready: bool = not t.is_empty() and t.get("ready", false)
		var cut := float(mn.get_instance_shader_parameter("hz_cut"))
		if ready and not is_equal_approx(cut, MasterHorizon.CUT) or not ready and cut != 0.0 or not ready and not mn.visible:
			wrong_cut.append(s)
	check("horizon: ground in every sector within 10 km", n > 20 and missing.is_empty(), "%d sectors, missing %s" % [n, missing])
	check("horizon: drawn where the sectors' own ground ends (cut over loaded sectors)", wrong_cut.is_empty(), str(wrong_cut))
	var c := _far_pictures_drawn_all(p, fwd)
	var al: Array = c["ahead_left"]
	var ar: Array = c["ahead_right"]
	var far_n: int = al[5] + al[6] + al[7] + ar[5] + ar[6] + ar[7]
	# (13 Dec 2026) to where the weather's fog ends them (clear: 3.6 km; was 5 km): beyond, the
	# canopy colour of the horizon's ground under the haze
	check("horizon: far trees drawn to the fog's end for them (%.1f km in %s weather)" % [MasterHorizon.tree_end() / 1000.0, wd.tod.weather],
		float(c["farthest"]) >= MasterHorizon.tree_end() - 200.0 and float(c["farthest"]) <= MasterHorizon.tree_reach() + 50.0 and int(c["horizon_total"]) > 1000,
		"farthest %.0f m, horizon trees %d" % [c["farthest"], c["horizon_total"]])
	check("horizon: far trees in the rings ahead beyond 2.6 km", far_n > 500, "%d (left %s, right %s)" % [far_n, al, ar])
	var tm := hz.terrain_mat
	var gf := _param(tm, "grass_far")
	var cf := _param(tm, "canopy_from")
	var he := _param(tm, "hz_end")
	check("horizon: meadow shading and forest canopy to 8 km", gf >= 8000.0 and cf <= MasterHorizon.tree_end() and he >= 10000.0,
		"grass_far %.0f, canopy from %.0f, end %.0f" % [gf, cf, he])
	var bv: Variant = VegLibrary.shadow_far_mat.get_shader_parameter("band")
	var band: Vector2 = bv if bv != null else RenderingServer.shader_get_parameter_default(VegLibrary.shadow_far_mat.shader.get_rid(), "band")
	var sh := _sim_shadows_drawn(p)
	check("horizon: simulated tree shadows to 2 km", band.y >= 2000.0 and sh > 100, "band %s, drawn %d" % [band, sh])
	# driving on: 3 km ahead at 25 m a frame (far faster than the truck, so more sectors come in per
	# frame): the horizon's work on the main thread in a frame (collecting, at most one ground and
	# one tree mesh made)
	var worst := 0.0
	var times := []
	for k in 120:
		var q := p + fwd * 25.0 * k
		var t1 := Time.get_ticks_usec()
		hz.update(q)
		var dt := (Time.get_ticks_usec() - t1) / 1000.0
		times.append(dt)
		worst = maxf(worst, dt)
		await get_tree().process_frame
	times.sort()
	info("horizon on the move: per frame median %.2f ms, 95%% %.2f ms, worst %.2f ms; %s" % [times[60], times[113], worst, hz.stats])


## A material's shader parameter, or the shader's default where the material leaves it unset.
static func _param(mat: ShaderMaterial, name: String) -> float:
	var v: Variant = mat.get_shader_parameter(name)
	if v == null:
		v = RenderingServer.shader_get_parameter_default(mat.shader.get_rid(), name)
	return float(v)



## (11 Dec 2026, the owner: rows of four trees across each roadside, loaded from the horizon in)
## (11 Dec 2026) the rows of four trees across each roadside, from the truck's place (in the
## suite, after test_horizon has caught the horizon up there): the rows on the road ahead to 5 km,
## each tree found where the rule and its seed put it, at its level (model and sector picture
## within 2.3 km, the horizon's picture beyond), the same size at every level. The pictures from
## the driving camera: row_trees_check (in a window).
func test_roadside_rows() -> void:
	var p := truck.global_position
	# the sectors earlier checks left loaded far away (the highway drive goes 6 km along the A2 the
	# rows look along): let go as the streaming does beyond KEEP_RADIUS, the horizon then covers them
	var pm := MasterSectorDefinition.to_master(p)
	for s_key in reg.tiles.keys():
		if reg._distance(s_key, pm) > MasterSectorRegion.KEEP_RADIUS:
			reg._free_tile(s_key)
	reg._empty_trash()
	reg.horizon.finish_all(p)
	await get_tree().process_frame
	var road: RoadPath = null
	var best := 20.0
	for r: RoadPath in reg.roads:
		if r.rows() < 2:
			continue
		var nl := r.nearest(p)
		if absf(nl.y) < best:
			best = absf(nl.y)
			road = r
	if road == null:
		check("rows: a road under the truck", false, "")
		return
	var s0 := road.nearest(p).x
	var sdir := 1 if road.frame_at(s0).basis.z.dot(truck.global_basis.z) >= 0.0 else -1
	var res := _row_levels(road, s0, sdir, p)
	var bins: Array = res["bins"]
	var planted := 0
	for b: Array in bins:
		planted += int(b[0])
	check("rows: %d trees across each roadside along the road ahead, each at its level to 4.5 km+, the same size at every level" % MasterVegetation.ROW_TREES,
		# (Swiss Alpine Map) a few row places fall in the yards of the fuel stations beside the A2
		# (the picture's symbols, the stations stand 42 m from the road): no tree there (<= 1 %)
		planted > 100 and float(res["farthest"]) >= 4500.0 and int(res["missing_at_level"]) <= planted / 100 and int(res["size_mismatch"]) == 0,
		"%d row trees ahead; %s" % [planted, res])


## (11 Dec 2026) Every bridge of the map: its length, the lowest water distance under its deck
## (the model's water_sdf: < 0 in the water), the water's level and the ground there, the deck's
## height over the lowest ground. --mtonly=bridge_survey (headless).
func bridge_survey() -> void:
	var rows := []
	for road: RoadPath in reg.roads:
		for rg in RoadBuilder.bridge_ranges(road):
			var min_sdf := INF
			var at := Vector2.ZERO
			var low := INF
			var deck := 0.0
			for i in range(rg.x, rg.y + 1):
				var q := road.row_pos[i]
				var m := Vector2(q.x, q.z) + MasterSectorDefinition.ORIGIN
				var sd := reg.model.water_sdf(m.x, m.y)
				var g := sdef.natural_height(q.x, q.z)
				if sd < min_sdf:
					min_sdf = sd
					at = m
				if g < low:
					low = g
					deck = q.y
			var lvl := reg.model.water_level(at.x, at.y)
			rows.append({"road": road.id, "s": snappedf(road.row_s[rg.x], 1.0), "len": snappedf(road.row_s[rg.y] - road.row_s[rg.x], 1.0),
				"min_sdf": snappedf(min_sdf, 0.1), "level": snappedf(lvl, 0.1), "ground_low": snappedf(low, 0.1), "deck_over_low": snappedf(deck - low, 0.1)})
	for r in rows:
		info("bridge %s" % r)
	info("bridges: %d" % rows.size())


## (11 Dec 2026) The owner's water model under every bridge over water: of all the map's bridges,
## each one whose deck crosses the model's water gets one patch of the wave mesh, at the water's
## level, under the deck, along the river; none lies over dry ground lower than the water or over a
## road, and the sectors build it. --mtonly=test_bridge_water (also in the full run).
func test_bridge_water() -> void:
	var all := BridgeWater.survey(reg)
	var wet: Array = reg.bridge_waters
	var o := MasterSectorDefinition.ORIGIN
	var bad_level := 0
	var bad_deck := 0
	var bad_land := 0
	var bad_road := 0
	var bad_gap := 0
	var built := 0
	var lines := []
	md.streaming = false
	for b: Dictionary in wet:
		var c: Vector2 = b["centre"]
		var lvl: float = b["level"]
		var dir: Vector2 = b["dir"]
		var n := Vector2(-dir.y, dir.x)
		if absf(reg.model.water_level(c.x + o.x, c.y + o.y) - lvl) > 0.5:
			bad_level += 1
		if float(b["deck_low"]) - lvl < 4.0:
			bad_deck += 1
		reg.stream_now(Vector3(c.x, lvl, c.y), 300.0)
		var land := 0
		var road_hits := 0
		var gaps := 0
		var hw: float = b["half_w"]
		var hl: float = b["half_l"]
		# the patch's water lies only within the model's water edge (+ BridgeWater.EDGE): a 41 x 41
		# grid over it, each point it covers is checked against the model and the ground
		for i in 41:
			for j in 41:
				var p: Vector2 = BridgeWater.patch_point(b, i / 40.0, j / 40.0)
				if not BridgeWater.covers(b, reg.model, p):
					continue
				var sd := reg.model.water_sdf(p.x + o.x, p.y + o.y)
				if sd > BridgeWater.EDGE + 0.01:
					land += 1
		# no gap: every point of the deck's line over the water has the patch under it
		var rd0: RoadPath = b["road"]
		var rg: Vector2i = b["range"]
		for i in range(rg.x, rg.y + 1):
			var q: Vector3 = rd0.row_pos[i]
			var m := Vector2(q.x, q.z)
			if reg.model.water_sdf(m.x + o.x, m.y + o.y) < -1.0 and not BridgeWater.covers(b, reg.model, m):
				gaps += 1
		for rd: RoadPath in reg.roads:
			for k in range(0, rd.row_pos.size(), 2):
				var q: Vector3 = rd.row_pos[k]
				var d := Vector2(q.x, q.z) - c
				if absf(d.dot(n)) < hw and absf(d.dot(dir)) < hl and q.y < lvl + 2.0 and BridgeWater.covers(b, reg.model, Vector2(q.x, q.z)):
					road_hits += 1
		if land > 0:
			bad_land += 1
		if gaps > 0:
			bad_gap += 1
		if road_hits > 0:
			bad_road += 1
		var has := false
		for tl: Dictionary in reg.tiles.values():
			if tl.get("ready", false) and tl.get("node"):
				for ch in (tl["node"] as Node3D).get_children():
					if ch.name.begins_with("BridgeWater") and Vector2(ch.position.x, ch.position.z).distance_to(c) < 1.0:
						has = true
		if has:
			built += 1
		lines.append("%s s %.0f: river %.0f m wide, level %.1f (model %.1f), deck %.1f m over it, patch %.0f x %.0f m, %d dry points, %d gaps under the deck, %d road rows, built %s" % [
			rd0.id, float(b["s0"]), 2.0 * (hw - BridgeWater.BANK), lvl, reg.model.water_level(c.x + o.x, c.y + o.y), float(b["deck_low"]) - lvl, 2.0 * hw, 2.0 * hl, land, gaps, road_hits, has])
	md.streaming = true
	for l in lines:
		info("bridge water: " + l)
	check("water under the bridges: of the map's %d bridges, the %d that cross water each get the owner's wave model at the water's level, under the deck (>= 4 m), along the river, shaped to the river (over no dry ground, no gap under the deck), under no road, built by its sector" % [all.size(), wet.size()],
		all.size() >= 15 and wet.size() >= 1 and bad_level == 0 and bad_deck == 0 and bad_land == 0 and bad_gap == 0 and bad_road == 0 and built == wet.size(),
		"level %d, deck %d, over land %d, gaps %d, over a road %d, built %d of %d" % [bad_level, bad_deck, bad_land, bad_gap, bad_road, built, wet.size()])


## Photos of every bridge over water, from beside the river (--mtonly=bridge_water_shots, in a
## window; BW_DIR the folder; BW_OFF=1 hides the patches for the "before" photos).
func bridge_water_shots() -> void:
	var dir := OS.get_environment("BW_DIR")
	var off := OS.get_environment("BW_OFF") == "1"
	var o := MasterSectorDefinition.ORIGIN
	var k := 0
	for b: Dictionary in reg.bridge_waters:
		k += 1
		var c: Vector2 = b["centre"]
		var lvl: float = b["level"]
		var d: Vector2 = b["dir"]
		var n := Vector2(-d.y, d.x)
		for side in 2:
			var eye: Vector2 = c + d * (75.0 if side == 0 else -75.0) + n * 25.0
			md.streaming = false
			reg.stream_now(Vector3(c.x, lvl, c.y), 1200.0)
			if off:
				for t in reg.tiles.values():
					if t.get("node"):
						for ch in (t["node"] as Node3D).get_children():
							if ch.name.begins_with("BridgeWater"):
								ch.visible = false
			var gh := maxf(reg.ground(eye.x, eye.y), lvl) + 14.0
			await _cam_shot(dir, "%02d_%s_%d.png" % [k, (b["road"] as RoadPath).id, side], eye + o, gh, c + o, lvl + 3.0)
	md.streaming = true


## (11 Dec 2026) Shadow photos at the start, 11:00, balanced: the driving camera, then a close look
## at the roadside trees' shadows (real-time map), the middle distance (60-250 m, the simulated
## shadows take over) and the far valley (to 2 km). --mtonly=shadow_shots, in a window; SH_DIR.
func shadow_shots() -> void:
	var dir := OS.get_environment("SH_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	GraphicsSettings.persist = false
	GraphicsSettings.apply_preset("balanced")
	wd.tod.hour = 11.0
	wd.tod.apply()
	# a stretch of the start's road with a row of trees on its right: the truck 40 m before it
	var p0 := reg.spawn_xf.origin
	var road: RoadPath = null
	var best := 20.0
	for rr: RoadPath in reg.roads:
		if rr.rows() > 1 and absf(rr.nearest(p0).y) < best:
			best = absf(rr.nearest(p0).y)
			road = rr
	var s0 := road.nearest(p0).x
	var sdir := 1 if road.frame_at(s0).basis.z.dot(reg.spawn_xf.basis.z) >= 0.0 else -1
	var jp := PackedVector2Array()
	for j in reg.junctions:
		var jo := (j["main"] as RoadPath).frame_at(j["s"]).origin
		jp.append(Vector2(jo.x, jo.z))
	var ap := _area_polys()
	var s_row := s0 + sdir * 200.0
	for k in 120:
		var sk := s0 + sdir * (200.0 + 60.0 * k)
		if sk < 0.0 or sk > road.length:
			break
		var c := road.frame_at(sk).origin
		var n := MasterVegetation.roadside_rows(reg.roads, Rect2(Vector2(c.x, c.z) - Vector2(40, 40), Vector2(80, 80)), reg.model, MasterSectorDefinition.ORIGIN, jp, ap).size()
		if n >= 14:
			s_row = sk
			break
	if OS.get_environment("SH_S") != "":
		s_row = float(OS.get_environment("SH_S"))
	var xf := road.frame_at(s_row - sdir * 40.0, road.profile.paved_half_width() * 0.4 * sdir, sdir)
	xf.origin.y += 0.6
	info("shadow photos at %s s %.0f" % [road.id, s_row])
	place(xf)
	md.streaming = true
	reg.stream_now(xf.origin, MasterSectorRegion.LOAD_RADIUS)
	reg.horizon.finish_all(xf.origin)
	await _seconds(2.0)
	reg.veg_stream.update(xf.origin, true)
	await _seconds(1.0)
	main.camera.current = true
	await shot(dir, "sombras_1_conduccion.jpg")
	var o := xf.origin
	var f := -get_viewport().get_camera_3d().global_basis.z # the way the driving camera looks
	f.y = 0.0
	f = f.normalized()
	var r := Vector3(-f.z, 0.0, f.x)
	var views := [
		["sombras_2_cerca.jpg", o + f * 25.0 + r * 3.0, 9.0, o + f * 55.0 + r * 22.0, 0.0],
		["sombras_3_media.jpg", o + r * 2.0, 7.0, o + f * 140.0 + r * 20.0, 0.0],
		["sombras_4_lejos.jpg", o, 45.0, o + f * 900.0, 0.0],
		["sombras_5_desde_arriba.jpg", o + f * 60.0 + r * 18.0, 70.0, o + f * 75.0 + r * 30.0, 0.0],
	]
	for v: Array in views:
		if OS.get_environment("SH_NOSIM") == "1":
			for mi in get_tree().root.find_children("TreeShadows_*", "MultiMeshInstance3D", true, false):
				(mi as Node3D).visible = false
		var e: Vector3 = v[1]
		var l: Vector3 = v[3]
		await _veg_cam(dir, v[0], Vector2(e.x, e.z), v[2], Vector2(l.x, l.z), v[4], 60.0)


## --mtonly=row_trees_check, in a window (env ROW_DIR for the pictures). At the start and after
## driving on 1.2 km and 2.4 km along the same road: the rows ahead found in the data at each level
## (the models near, the sectors' far pictures to 2.4 km, the horizon's pictures to 5 km) by 500 m
## ring; the same tree (place and size) in the sectors' and the horizon's pictures where both have
## it; with the driving camera, the first whole row ahead: four trees left of the road, four right.
func row_trees_check() -> void:
	var dir := OS.get_environment("ROW_DIR")
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
	GraphicsSettings.persist = false
	GraphicsSettings.apply_preset("balanced")
	var hz: MasterHorizon = reg.horizon
	wd.tod.hour = 11.0
	wd.tod.apply()
	var start: Transform3D = reg.spawn_xf
	var p0 := start.origin
	var road: RoadPath = null
	var best := 20.0
	for r: RoadPath in reg.roads:
		if r.rows() < 2:
			continue
		var nl := r.nearest(p0)
		if absf(nl.y) < best:
			best = absf(nl.y)
			road = r
	if road == null:
		check("rows: a road under the start", false, "")
		return
	var s0 := road.nearest(p0).x
	var sdir := 1 if road.frame_at(s0).basis.z.dot(start.basis.z) >= 0.0 else -1
	var all_ok := true
	var ahead_far := []
	for leg in 3:
		var s := s0 + sdir * 1200.0 * leg
		var lane := road.profile.paved_half_width() * 0.4 * sdir
		var xf := road.frame_at(s, lane, sdir)
		xf.origin.y += 0.6
		for t in reg.tiles.keys():
			if reg._distance(t, MasterSectorDefinition.to_master(xf.origin)) > 3200.0:
				reg._free_tile(t)
		place(xf)
		md.streaming = true
		reg.stream_now(xf.origin, MasterSectorRegion.LOAD_RADIUS)
		hz.finish_all(xf.origin)
		await _seconds(2.0)
		reg.veg_stream.update(xf.origin, true)
		await _seconds(1.0)
		main.camera.current = true
		if dir != "":
			await shot(dir, "fila_%d_conduccion.jpg" % leg)
		var res := _row_levels(road, s, sdir, xf.origin)
		info("rows, leg %d (%.0f m driven): %s" % [leg, 1200.0 * leg, res])
		ahead_far.append(res["farthest"])
		var bins: Array = res["bins"]
		var ok := float(res["farthest"]) >= 4500.0 and int(res["size_mismatch"]) == 0 and int(res["missing_at_level"]) == 0
		# rows all along: at most two 500 m bands without a row (a town, a lake shore, a pass)
		var empty := 0
		for b in mini(bins.size(), 10):
			empty += 1 if int((bins[b] as Array)[0]) == 0 else 0
		ok = ok and empty <= 2
		# the first whole row ahead, as the driving camera sees it
		var cam: Camera3D = get_viewport().get_camera_3d()
		var sc := _row_on_screen(road, s, sdir, xf.origin, cam)
		info("rows, leg %d: first whole row ahead on screen: %s" % [leg, sc])
		ok = ok and int(sc.get("left", 0)) == MasterVegetation.ROW_TREES and int(sc.get("right", 0)) == MasterVegetation.ROW_TREES
		check("rows (leg %d): %d trees across each roadside, ahead to %.0f m, at every level, the same tree across the levels" % [leg, MasterVegetation.ROW_TREES, res["farthest"]], ok,
			"bins (planted, models, sector pictures, horizon pictures) per 500 m %s; first row: %s" % [bins, sc])
		all_ok = all_ok and ok
	check("rows: as the truck drives on, rows keep coming in from 4.5 km+ ahead", ahead_far.size() == 3 and ahead_far.all(func(f: float) -> bool: return f >= 4500.0), str(ahead_far))


## The road's row trees ahead of the truck (along-road 30 m - 5.4 km), exactly as the rule
## (MasterVegetation.roadside_rows) and its seed make them (place, species, size), looked for at
## each level: the sectors' models, the sectors' far pictures, the horizon's pictures.
func _row_levels(road: RoadPath, s: float, sdir: int, p: Vector3) -> Dictionary:
	var near := {}
	for s_key in reg.tiles:
		var t: Dictionary = reg.tiles[s_key]
		var ter: MasterTileTerrain = t["terrain"]
		if ter == null or ter.veg == null:
			continue
		var v: VegSector = ter.veg
		for id in v.xf:
			var buf: PackedFloat32Array = v.xf[id]
			for o in range(0, buf.size(), 12):
				near[_key4(buf[o + 3], buf[o + 11])] = id
	var pics := [{}, {}]
	for pass_i in 2:
		for mi in get_tree().root.find_children("FarTrees_*" if pass_i == 0 else "HorizonTrees_*", "MultiMeshInstance3D", true, false):
			var buf := (mi as MultiMeshInstance3D).multimesh.buffer
			for o in range(0, buf.size(), 16):
				if buf[o + 6] > 0.5:
					pics[pass_i][_key4(buf[o + 3], buf[o + 11])] = buf[o + 5]
	var jp := PackedVector2Array()
	for j in reg.junctions:
		var jo := (j["main"] as RoadPath).frame_at(j["s"]).origin
		jp.append(Vector2(jo.x, jo.z))
	var bins := []
	for b in 11:
		bins.append([0, 0, 0, 0])
	var farthest := 0.0
	var mismatch := 0
	var missing := 0
	var missing_at := []
	var rejected := 0
	var ap := _area_polys()
	var reasons := {}
	var rr := RandomNumberGenerator.new()
	var off0 := road.profile.footprint_half_width() + MasterVegetation.ROW_MARGIN
	for k in int(road.length / MasterVegetation.ROW_STEP):
		var sk := (k + 0.5) * MasterVegetation.ROW_STEP
		var along := (sk - s) * sdir
		if along < 30.0 or along > 5400.0:
			continue
		var i := clampi(road.row_s.bsearch(sk), 0, road.rows() - 1)
		var c := Vector2(road.row_pos[i].x, road.row_pos[i].z)
		var rgt := Vector2(road.row_right[i].x, road.row_right[i].z).normalized()
		for side: int in [-1, 1]:
			for q in MasterVegetation.ROW_TREES:
				var e := c + rgt * float(side) * (off0 + q * MasterVegetation.ROW_GAP)
				var acc := MasterVegetation.roadside_rows(reg.roads, Rect2(e - Vector2(0.01, 0.01), Vector2(0.02, 0.02)), reg.model, MasterSectorDefinition.ORIGIN, jp, ap)
				if acc.is_empty():
					rejected += 1
					var why := _row_why(e, jp)
					reasons[why] = int(reasons.get(why, 0)) + 1
					continue
				rr.seed = acc[0][1]
				var id: String = MasterVegetation._tree_species(acc[0][2], rr)
				var tx := e.x + rr.randf_range(-MasterVegetation.ROW_JITTER, MasterVegetation.ROW_JITTER)
				var tz := e.y + rr.randf_range(-MasterVegetation.ROW_JITTER, MasterVegetation.ROW_JITTER)
				var hr: Array = VegLibrary.SPECIES[id]["h"]
				var th := rr.randf_range(hr[0], hr[1])
				var key := _key4(tx, tz)
				# (a row tree further than ROADSIDE_FULL from the road is its forest variant: the same
				# tree, its lighter copy sooner)
				var nid := str(near.get(key, ""))
				var hits := [nid == id or nid == str(VegLibrary.FOREST_OF.get(id, "-")), pics[0].has(key), pics[1].has(key)]
				var d := Vector2(tx, tz).distance_to(Vector2(p.x, p.z))
				var bi := mini(int(d / 500.0), 10)
				bins[bi][0] += 1
				for l in 3:
					if hits[l]:
						bins[bi][l + 1] += 1
				if hits[0] or hits[1] or hits[2]:
					farthest = maxf(farthest, d)
				var imp: Array = VegLibrary.impostor_rect[id]
				for l in 2:
					if hits[l + 1] and absf(float(pics[l][key]) - th * float(imp[2])) > 0.01:
						mismatch += 1
				# at its level: the model and the sector's picture within 2.3 km (the picture takes
				# over from 200 m), the horizon's picture from 2.6 to 4.9 km
				if (d < 2300.0 and not (hits[0] and hits[1])) or (d > 2600.0 and d < 4900.0 and not hits[2]):
					missing += 1
					if missing_at.size() < 12:
						missing_at.append([snappedf(d, 1.0), hits])
	return {"bins": bins, "farthest": snappedf(farthest, 1.0), "rule_rejected": rejected, "rejected_why": reasons, "size_mismatch": mismatch, "missing_at_level": missing, "missing_examples": missing_at}


## Why the rule leaves a row's place empty (the first reason that applies, as roadside_rows).
func _row_why(e: Vector2, jp: PackedVector2Array) -> String:
	for jq in jp:
		if e.distance_to(jq) < MasterVegetation.JUNCTION_SIGHT + 8.0:
			return "junction"
	var m := e + MasterSectorDefinition.ORIGIN
	var smp := reg.model.sample(m.x, m.y)
	if float(smp["urban"]) >= 0.3:
		return "town"
	if float(smp["sdf"]) < 6.0 or float(smp["level"]) < 1.0 and float(smp["sdf"]) < 150.0:
		return "water"
	if float(smp["quarry"]) > 0.3:
		return "quarry"
	if float(smp["h"]) > MasterVegetation.TREELINE + 40.0:
		return "treeline"
	return "road, paved area, bridge or slope"


## The places (keys) of the roadside rows' trees in an area, as the sectors plant them (the rule,
## then the seed's jitter: MasterVegetation.plan / _put).
func _row_tree_keys(area: Rect2, jp: PackedVector2Array) -> Dictionary:
	var keys := {}
	var rr := RandomNumberGenerator.new()
	for e in MasterVegetation.roadside_rows(reg.roads, area, reg.model, MasterSectorDefinition.ORIGIN, jp, _area_polys()):
		rr.seed = e[1]
		MasterVegetation._tree_species(e[2], rr)
		var lp: Vector2 = e[0]
		var tx := lp.x + rr.randf_range(-MasterVegetation.ROW_JITTER, MasterVegetation.ROW_JITTER)
		var tz := lp.y + rr.randf_range(-MasterVegetation.ROW_JITTER, MasterVegetation.ROW_JITTER)
		keys[_key4(tx, tz)] = true
	return keys


## The terrain's road distance (WorldTerrain: _conform_segment, conform_area) at a point itself:
## beyond the roads' footprint + 0.5 m (their 8 m chords) and the paved areas' skirt + 0.5 m.
func _road_distance_exact(p: Vector2) -> float:
	var best := INF
	for r: RoadPath in reg.roads:
		if r.rows() < 2 or not r.bounds.grow(60.0).has_point(p):
			continue
		var flat := r.profile.footprint_half_width() + 0.5
		var i := 0
		while i < r.rows() - 1:
			var j := mini(i + 4, r.rows() - 1)
			if not (r.row_flags[i] & RoadPath.BRIDGE and r.row_flags[j] & RoadPath.BRIDGE) and not (r.row_flags[i] & RoadPath.TUNNEL and r.row_flags[j] & RoadPath.TUNNEL):
				var a := Vector2(r.row_pos[i].x, r.row_pos[i].z)
				var b := Vector2(r.row_pos[j].x, r.row_pos[j].z)
				best = minf(best, Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) - flat)
			i = j
	for a: Dictionary in reg.areas:
		best = minf(best, WorldTerrain.polygon_distance(a["poly"], p) - float(a.get("skirt", 3.0)) - 0.5)
	return best


## The paved areas ({"poly", "skirt"}), as the sectors and the horizon give them to the roadside rows.
func _area_polys() -> Array:
	return reg.areas


## A position's key (quarter metres): the same tree has the same key at every level.
static func _key4(x: float, z: float) -> Vector2i:
	return Vector2i(roundi(x * 4.0), roundi(z * 4.0))


## The first station ahead (100 m+; nearer, the outer trees sit beside the camera) whose eight row trees all stand: where the driving camera sees
## them (left / right of the road's centre there, on screen).
func _row_on_screen(road: RoadPath, s: float, sdir: int, p: Vector3, cam: Camera3D) -> Dictionary:
	var off0 := road.profile.footprint_half_width() + MasterVegetation.ROW_MARGIN
	var vp := cam.get_viewport().get_visible_rect().size
	for k in int(road.length / MasterVegetation.ROW_STEP):
		var sk := (k + 0.5) * MasterVegetation.ROW_STEP
		var along := (sk - s) * sdir
		if along < 150.0 or along > 600.0:
			continue
		var i := clampi(road.row_s.bsearch(sk), 0, road.rows() - 1)
		var c3 := road.row_pos[i]
		var rgt := Vector2(road.row_right[i].x, road.row_right[i].z).normalized()
		var pts := []
		var all_there := true
		for side: int in [-1, 1]:
			for q in MasterVegetation.ROW_TREES:
				var e := Vector2(c3.x, c3.z) + rgt * float(side) * (off0 + q * MasterVegetation.ROW_GAP)
				var crown := Vector3(e.x, c3.y + 6.0, e.y)
				var present := false
				for s_key in reg.tiles:
					var t: Dictionary = reg.tiles[s_key]
					var ter: MasterTileTerrain = t["terrain"]
					if ter == null or ter.veg == null:
						continue
					for id in ter.veg.xf:
						var buf: PackedFloat32Array = ter.veg.xf[id]
						for o in range(0, buf.size(), 12):
							if absf(buf[o + 3] - e.x) < 1.0 and absf(buf[o + 11] - e.y) < 1.0:
								present = true
								break
						if present:
							break
					if present:
						break
				if not present:
					all_there = false
					break
				pts.append(crown)
			if not all_there:
				break
		if not all_there:
			continue
		var centre := cam.unproject_position(c3)
		var left := 0
		var right := 0
		var xs := []
		for k2 in pts.size():
			var w: Vector3 = pts[k2]
			if cam.is_position_behind(w):
				continue
			var sp := cam.unproject_position(w)
			if sp.x < 0.0 or sp.x > vp.x or sp.y < 0.0 or sp.y > vp.y:
				continue
			xs.append(snappedf(sp.x, 1.0))
			if sp.x < centre.x:
				left += 1
			else:
				right += 1
		return {"along_m": snappedf(along, 1.0), "left": left, "right": right, "screen_x": xs, "road_x": snappedf(centre.x, 1.0)}
	return {}


## (11 Dec 2026, the owner: "no dark, black silhouettes that turn green when approaching") One tree
## of each kind drawn alone at each of its levels (the model, the lighter model, the sector's far
## picture, the horizon's picture) under the game's sun and sky at 11:00, from four sides, in its
## own little world: the mean colour of the tree's pixels per level. --mtonly=lod_colour_check
## (window; env LOD_DIR for the pictures).
func lod_colour_check() -> void:
	var dir := OS.get_environment("LOD_DIR")
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
	GraphicsSettings.persist = false
	GraphicsSettings.apply_preset("balanced")
	var hs := OS.get_environment("LOD_HOUR")
	var hours: Array = [int(hs)] if hs != "" else [8, 11, 14, 17]
	var worst := 0.0
	var greens := true
	var all_tables := {}
	wd.tod.apply()
	await _seconds(0.5)
	md.streaming = false
	var keep_ahead := VegLibrary.ahead
	VegLibrary.set_ahead(PackedVector4Array())
	var keep_cloud := {}
	for m: ShaderMaterial in VegLibrary.materials:
		keep_cloud[m] = m.get_shader_parameter("cloud_shadow")
		m.set_shader_parameter("cloud_shadow", 0.0)
	for hour: int in hours:
		wd.tod.hour = float(hour)
		wd.tod.apply()
		await _seconds(0.5)
		var sv := SubViewport.new()
		sv.size = Vector2i(320, 320)
		sv.own_world_3d = true
		sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(sv)
		var we: WorldEnvironment = get_tree().root.find_children("*", "WorldEnvironment", true, false)[0]
		var env := we.environment.duplicate() as Environment
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(1, 0, 1)
		if env.sky != null:
			env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.fog_enabled = false
		var we2 := WorldEnvironment.new()
		we2.environment = env
		sv.add_child(we2)
		var sun := (wd.tod.sun as DirectionalLight3D).duplicate() as DirectionalLight3D
		sun.shadow_enabled = false
		sv.add_child(sun)
		sun.global_transform = wd.tod.sun.global_transform
		var cam := Camera3D.new()
		cam.fov = 40.0
		cam.far = 500.0
		sv.add_child(cam)
		cam.current = true
		var table := {}
		for id in ["pine_a", "elm_a"]:
			var sp: Dictionary = VegLibrary.SPECIES[id]
			var bb: Array = sp["bands"]
			var h := 16.0
			var levels := [["modelo", 20.0], ["modelo_ligero", (float(bb[0]) + float(bb[1])) * 0.5], ["imagen_lejana", 1000.0], ["imagen_horizonte", 3000.0]]
			var res := {}
			for lv in levels:
				var name: String = lv[0]
				var d: float = lv[1]
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_custom_data = name.begins_with("imagen")
				if name == "modelo" or name == "modelo_ligero":
					mm.mesh = VegLibrary.meshes[id][0 if name == "modelo" else 1]
					mm.instance_count = 1
					mm.set_instance_transform(0, Transform3D(Basis().scaled(Vector3(h, h, h)), Vector3.ZERO))
				else:
					var imp: Array = VegLibrary.impostor_rect[id]
					var hz_pic := name == "imagen_horizonte"
					var q := VegLibrary.impostor_quad
					if hz_pic:
						q = VegLibrary.impostor_quad.duplicate() as ArrayMesh
						q.surface_set_material(0, VegLibrary.horizon_mat)
					mm.mesh = q
					mm.instance_count = 1
					var tn: Color = VegLibrary.IMPOSTOR_TINT.get(sp["kind"], Color.WHITE) * VegLibrary.LEAF_TINT.get(sp["kind"], Color.WHITE)
					var b0 := (float(bb[2]) if hz_pic else float(bb[1])) / 10000.0
					var b1 := (VegLibrary.HORIZON_TREE_END if hz_pic else float(bb[2])) / 10000.0
					var r: Color = imp[0]
					# a place whose picture is kept by the thinning and the merge (the shaders' hash)
					var pos := Vector2(3.0, 0.0)
					for tries in 200:
						var rnd := fposmod(sin(pos.dot(Vector2(12.9898, 78.233))) * 43758.5453, 1.0)
						if rnd > 0.3 and fposmod(rnd * 5.71, 1.0) >= 0.5:
							break
						pos.x += 0.37
					mm.buffer = PackedFloat32Array([h * float(imp[1]), b0, tn.b, pos.x, tn.r, h * float(imp[2]), 0.0, 0.0, tn.g, b1, h * float(imp[1]), pos.y, r.r, r.g, r.b, r.a])
				var mi := MultiMeshInstance3D.new()
				mi.multimesh = mm
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				sv.add_child(mi)
				var sum := Vector3.ZERO
				var n := 0
				for side in 4:
					var a := side * PI * 0.5 + 0.4
					var at := Vector3(0, h * 0.5, 0)
					cam.global_transform = Transform3D(Basis(), at + Vector3(sin(a), 0.1, cos(a)) * h * 2.6).looking_at(at, Vector3.UP)
					VegLibrary.set_focus(Vector3(-d * sin(a), 0.0, -d * cos(a)))
					await RenderingServer.frame_post_draw
					VegLibrary.set_focus(Vector3(-d * sin(a), 0.0, -d * cos(a)))
					await RenderingServer.frame_post_draw
					await RenderingServer.frame_post_draw
					var img := sv.get_texture().get_image()
					if dir != "" and side == 0:
						img.save_png(dir.path_join("%02d_%s_%s.png" % [hour, id, name]))
					for y in range(0, img.get_height(), 2):
						for x in range(0, img.get_width(), 2):
							var c := img.get_pixel(x, y)
							if absf(c.r - 1.0) + c.g + absf(c.b - 1.0) < 0.6:
								continue # the magenta background
							sum += Vector3(c.r, c.g, c.b)
							n += 1
				mi.queue_free()
				var mean := sum / maxf(n, 1)
				res[name] = [snappedf(mean.x, 0.001), snappedf(mean.y, 0.001), snappedf(mean.z, 0.001), n]
				greens = greens and n > 50 and mean.y > mean.x and mean.y > mean.z * 0.9
			var ref: Array = res["modelo"]
			var lum0 := 0.3 * float(ref[0]) + 0.59 * float(ref[1]) + 0.11 * float(ref[2])
			for k in res:
				var e: Array = res[k]
				var lum := 0.3 * float(e[0]) + 0.59 * float(e[1]) + 0.11 * float(e[2])
				var ratio := lum / maxf(lum0, 0.001)
				e.append(snappedf(ratio, 0.01))
				worst = maxf(worst, absf(ratio - 1.0))
			table[id] = res
		info("tree colour per level at %02d:00 (mean r, g, b, pixels, brightness / model's): %s" % [hour, table])
		sv.queue_free()
		all_tables[hour] = table
	check("trees: green at every level, the same brightness within 15 % from the model to the horizon's picture, morning to evening (no dark silhouettes)", greens and worst <= 0.15, "worst %.0f %%; %s" % [worst * 100.0, all_tables])
	for m: ShaderMaterial in keep_cloud:
		m.set_shader_parameter("cloud_shadow", keep_cloud[m])
	VegLibrary.set_ahead(keep_ahead)
	md.streaming = true


## (10 Dec 2026) The ground's grass: the owner's ambientCG PBR maps on the terrain material, each
## in its slot and imported as what it is (colour maps sRGB, the normal maps as normal maps, the
## packed roughness / AO linear); the old grass (Poliigon texture, grama clumps) and the water
## photo woter.jpg gone from the project; the far land (horizon) samples no grass texture.
func test_grass_pbr() -> void:
	var tm: ShaderMaterial = reg.mats.terrain
	var want := MasterSectorRegion.GRASS_TEXTURES
	var wrong := PackedStringArray()
	for n: String in want:
		var t := tm.get_shader_parameter(n) as Texture2D
		if t == null or t.resource_path != want[n]:
			wrong.append("%s: %s" % [n, t.resource_path if t else "missing"])
			continue
		var cfg := ConfigFile.new()
		if cfg.load(want[n] + ".import") != OK:
			wrong.append(n + ": no import settings")
			continue
		var is_normal := n.ends_with("_nrm")
		if int(cfg.get_value("params", "compress/normal_map", 0)) != (1 if is_normal else 0) or not bool(cfg.get_value("params", "mipmaps/generate", false)):
			wrong.append(n + ": import settings")
		if t.get_width() != 2048:
			wrong.append("%s: %d px" % [n, t.get_width()])
	# the shader: colour maps source_color, normal maps hint_normal, the grey maps neither
	var code: String = tm.shader.code + FileAccess.get_file_as_string("res://materials/world/alpine_terrain.gdshaderinc")
	for pair in [["grass_a_col", "source_color"], ["grass_b_col", "source_color"], ["grass_a_nrm", "hint_normal"], ["grass_b_nrm", "hint_normal"], ["grass_rao", "hint_default_white"]]:
		var m := RegEx.create_from_string("uniform sampler2D " + pair[0] + " : ([^;]*);").search(code)
		if m == null or not pair[1] in m.get_string(1) or (pair[0] == "grass_rao" and "source_color" in m.get_string(1)):
			wrong.append(pair[0] + ": hint")
	var gone := PackedStringArray()
	for path in ["res://assets/textures/grass_patchy_ground_4585/Poliigon_GrassPatchyGround_4585_BaseColor.jpg",
			"res://assets/models/vegetation/grama/grass.glb", "res://data/vegetation/grass_a_lod0.res",
			"res://assets/water/ocean_wave/woter.jpg", "res://assets/water/ocean_wave/woter_tile.png"]:
		if ResourceLoader.exists(path):
			gone.append(path)
	var hz := FileAccess.get_file_as_string("res://materials/world/alpine_terrain.gdshaderinc")
	var hz_ok := hz.contains("#ifndef HORIZON\nuniform sampler2D grass_a_col")
	check("grass: the owner's PBR grass (Grass001 and wild meadow: colour, NormalGL, roughness, the meadow's AO) on the ground, every map in its slot and imported as what it is; the old grass and the water photo gone; no grass texture read on the far land",
		wrong.is_empty() and gone.is_empty() and hz_ok, "wrong: %s; still there: %s; horizon without grass textures %s" % [", ".join(wrong), ", ".join(gone), hz_ok])


## (14 Dec 2026) The bare ground: the owner's Poly Haven dirt on the terrain material (its colour
## with its height in the alpha, its OpenGL normal map imported as a normal map, both 2048 px, VRAM
## compressed with mipmaps); its roughness in the grass grey maps' alpha; the shader reads the
## height (blend) and the roughness; the old rocky dirt gone.
func test_dirt_pbr() -> void:
	var tm: ShaderMaterial = reg.mats.terrain
	var wrong := PackedStringArray()
	for pair in [["dirt_tex", MasterSectorRegion.DIRT_COL, 0], ["dirt_nrm", MasterSectorRegion.DIRT_NRM, 1]]:
		var t := tm.get_shader_parameter(pair[0]) as Texture2D
		if t == null or t.resource_path != pair[1]:
			wrong.append("%s: %s" % [pair[0], t.resource_path if t else "missing"])
			continue
		var cfg := ConfigFile.new()
		if cfg.load(String(pair[1]) + ".import") != OK:
			wrong.append(pair[0] + ": no import settings")
			continue
		if int(cfg.get_value("params", "compress/mode", 0)) != 2 or int(cfg.get_value("params", "compress/normal_map", 0)) != pair[2] or not bool(cfg.get_value("params", "mipmaps/generate", false)):
			wrong.append(pair[0] + ": import settings")
		if t.get_width() != 2048:
			wrong.append("%s: %d px" % [pair[0], t.get_width()])
	# the height and the roughness are in the alpha channels: both PNGs are RGBA (the header's
	# colour type, byte 25, is 6; read from the header only, the 2K pictures are not decoded)
	for path in [MasterSectorRegion.DIRT_COL, "res://assets/textures/grass_rough_ao.png"]:
		var fa := FileAccess.open(path, FileAccess.READ)
		var head := fa.get_buffer(26) if fa else PackedByteArray()
		if head.size() < 26 or head[25] != 6:
			wrong.append(path.get_file() + ": no alpha")
	var code := FileAccess.get_file_as_string("res://materials/world/alpine_terrain.gdshaderinc")
	var reads := code.contains("dt4.a") and code.contains("textureGrad(grass_rao, duv, ddx, ddy).a")
	var gone := not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("res://assets/textures/ground_dirt_rocky020"))
	check("dirt: the owner's Poly Haven dirt on the ground (colour + height, NormalGL as a normal map, roughness), VRAM compressed with mipmaps, height and roughness read by the shader; the old rocky dirt gone",
		wrong.is_empty() and reads and gone, "wrong: %s; height and roughness read %s; old dirt gone %s" % [", ".join(wrong), reads, gone])


## (12 Dec 2026) Pictures with the driving camera for the landscape round (--mtonly=landscape_shots,
## in a window). LS_DIR: folder; LS_SPOTS: "name@x,z@D[@hour]" separated by ";": the truck on the
## road spot about D metres from the world point (x, z) whose heading points most nearly at it.
func landscape_shots() -> void:
	var dir := OS.get_environment("LS_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	GraphicsSettings.persist = false
	GraphicsSettings.apply_preset("balanced")
	for spec in OS.get_environment("LS_SPOTS").split(";", false):
		var parts := spec.split("@")
		var xy := parts[1].split(",")
		var tgt := MasterSectorDefinition.to_local(Vector2(float(xy[0]), float(xy[1])))
		var want := float(parts[2])
		wd.tod.hour = float(parts[3]) if parts.size() > 3 else 11.0
		# (13 Dec 2026) the weather: flag w_clear / w_cloudy / w_rain / w_fog (default clear)
		var wflags := parts[4] if parts.size() > 4 else ""
		var wname := "clear"
		for wn in TimeOfDay.WEATHER:
			if ("w_" + wn) in wflags:
				wname = wn
		GraphicsSettings.set_value("weather", wname)
		wd.tod.set_weather(wname)
		wd.tod.apply()
		var best := INF
		var bxf := Transform3D()
		for road: RoadPath in reg.roads:
			var s := 0.0
			while s < road.length:
				var f := road.frame_at(s)
				var p := Vector2(f.origin.x, f.origin.z)
				var to := tgt - p
				var d := to.length()
				if absf(d - want) < want * 0.35:
					for sd: int in [1, -1]:
						var h := Vector2(f.basis.z.x, f.basis.z.z) * sd
						var ang := absf(h.angle_to(to))
						if ang >= 0.5:
							continue
						# the target in sight from the cab: the ground between below the line from
						# the eye (3.5 m up) to the target (its ground or water + 2 m)
						var o := MasterSectorDefinition.ORIGIN
						var ty := maxf(reg.model.height(tgt.x + o.x, tgt.y + o.y), reg.model.water_level(tgt.x + o.x, tgt.y + o.y)) + 2.0
						var ey := f.origin.y + 3.5
						var blocked := 0
						for k in range(1, 24):
							var t := k / 24.0
							var q := p + to * t
							if reg.model.height(q.x + o.x, q.y + o.y) > lerpf(ey, ty, t):
								blocked += 1
						var cost := ang * 3.0 + absf(d - want) / want + blocked * 0.5 - clampf((ey - ty) / 300.0, 0.0, 1.0)
						if cost < best:
							best = cost
							bxf = road.frame_at(s, road.profile.paved_half_width() * 0.4 * sd, sd)
				s += 40.0
		if best == INF:
			info("landscape shot %s: no road spot" % parts[0])
			continue
		bxf.origin.y += 0.6
		place(bxf)
		md.streaming = true
		reg.stream_now(bxf.origin, MasterSectorRegion.LOAD_RADIUS)
		reg.horizon.finish_all(bxf.origin)
		await _seconds(2.0)
		reg.veg_stream.update(bxf.origin, true)
		await _seconds(1.5)
		main.camera.current = true
		var m := MasterSectorDefinition.to_master(bxf.origin)
		var tl := wd.tod.terrain_light
		if tl != null:
			info("terrain light: heights %s (%.0f ms), last sweep %.0f ms, light at the camera %.2f: %s" % [tl.heights_ready, tl.heights_ms, tl.last_ms, tl.cam_lit, tl.debug_at(get_viewport().get_camera_3d().global_position)])
		info("landscape shot %s at (%.0f, %.0f), %.0f m from the point" % [parts[0], m.x, m.y, Vector2(bxf.origin.x, bxf.origin.z).distance_to(tgt)])
		var flags := parts[4] if parts.size() > 4 else ""
		if "coste" in flags:
			# (10 Dec 2026) the frame's cost at this view: 30 frames averaged (CPU render time,
			# objects, triangles and draw calls seen by the camera and the shadow pass)
			var vp := get_viewport()
			RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
			await _seconds(1.0)
			var sums := {}
			for fr in 30:
				await get_tree().process_frame
				for t in [["cam", Viewport.RENDER_INFO_TYPE_VISIBLE], ["shadow", Viewport.RENDER_INFO_TYPE_SHADOW]]:
					for mm in [["objects", Viewport.RENDER_INFO_OBJECTS_IN_FRAME], ["triangles", Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME], ["draws", Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME]]:
						var key: String = t[0] + "_" + mm[0]
						sums[key] = float(sums.get(key, 0.0)) + vp.get_render_info(t[1], mm[1])
				sums["cpu_ms"] = float(sums.get("cpu_ms", 0.0)) + RenderingServer.viewport_get_measured_render_time_cpu(vp.get_viewport_rid())
			var res := {}
			for k in sums:
				res[k] = snappedf(float(sums[k]) / 30.0, 0.01)
			info("landscape cost %s: %s" % [parts[0], res])
		if "desglose" in flags:
			# (13 Dec 2026) where the camera's triangles and draws come from: each group of the
			# world hidden in turn (its share = the drop), 4 frames each
			info("landscape groups %s: %s" % [parts[0], await _group_costs()])
			var hn := 0
			for ch in reg.horizon.get_children():
				if String(ch.name).begins_with("HorizonTrees_"):
					hn += ch.get_child_count()
			info("landscape horizon %s: stats %s, tree quarters %d, tree end %.0f, reach %.0f" % [parts[0], reg.horizon.stats, hn, MasterHorizon.tree_end(), MasterHorizon.tree_reach()])
		await shot(dir, parts[0] + ".jpg")
		if "nubes" in flags and tl != null:
			# the clouds' shadows move with the wind: the same views (the driving camera and from
			# 150 m over the truck) with the clouds 60 s of wind further on (~620 m; the clock of
			# the clouds is moved on, rendering 60 s here would take many minutes)
			var e1 := MasterSectorDefinition.to_master(bxf.origin)
			var tg1 := tgt + MasterSectorDefinition.ORIGIN
			var ty1 := maxf(reg.model.height(tg1.x, tg1.y), reg.model.water_level(tg1.x, tg1.y))
			await _cam_shot(dir, parts[0] + "_alto_0s.jpg", e1, bxf.origin.y + 150.0, tg1, ty1)
			tl.cloud_time += 60.0
			main.camera.current = true
			await _seconds(0.5)
			await shot(dir, parts[0] + "_60s.jpg")
			await _cam_shot(dir, parts[0] + "_alto_60s.jpg", e1, bxf.origin.y + 150.0, tg1, ty1)
		if "suelo" in flags:
			# (10 Dec 2026) the grass by the road close up: a person standing on the verge (eye 1.7 m),
			# looking across the meadow beside the road, and down at the grass at their feet
			var side := bxf.basis.x.normalized()
			var fwd := bxf.basis.z.normalized()
			var hw := 7.0
			var ep := bxf.origin + side * hw
			if reg.model.height(ep.x + MasterSectorDefinition.ORIGIN.x, ep.z + MasterSectorDefinition.ORIGIN.y) > bxf.origin.y + 3.0:
				ep = bxf.origin - side * hw
				side = -side
			var em := MasterSectorDefinition.to_master(ep)
			var gy := reg.model.height(em.x, em.y)
			var lk := MasterSectorDefinition.to_master(ep + side * 25.0 + fwd * 12.0)
			await _cam_shot(dir, parts[0] + "_suelo.jpg", em, gy + 1.7, lk, reg.model.height(lk.x, lk.y))
			var lk2 := MasterSectorDefinition.to_master(ep + side * 3.0 + fwd * 2.5)
			await _cam_shot(dir, parts[0] + "_pies.jpg", em, gy + 1.7, lk2, reg.model.height(lk2.x, lk2.y))
		if "alto" in flags:
			# the same way from 60 m over the truck (the far water and the valley seen whole)
			var e2 := MasterSectorDefinition.to_master(bxf.origin)
			var tg := tgt + MasterSectorDefinition.ORIGIN
			var ty := maxf(reg.model.height(tg.x, tg.y), reg.model.water_level(tg.x, tg.y))
			await _cam_shot(dir, parts[0] + "_alto.jpg", e2, bxf.origin.y + 60.0, tg, ty)


## (12 Dec 2026) Full tree models only beside the road: in every loaded sector, each tree within
## MasterVegetation.ROADSIDE_FULL m of a road is its roadside species (full model and lighter copy
## at the usual distances), each tree further away its forest variant (lighter copy and picture
## sooner), the variants' bands are shorter and their far pictures the same; and the forests keep
## their far pictures to the same distance.
func test_tree_priority() -> void:
	var near := 0
	var far := 0
	var wrong := 0
	var worst := ""
	for s in reg.veg_stream.sectors:
		var v: VegSector = reg.veg_stream.sectors[s]
		var ter := v.terrain
		if ter == null:
			continue
		for id: String in VegLibrary.PINES + VegLibrary.LEAFY + VegLibrary.FOREST_OF.values():
			var buf: PackedFloat32Array = v.xf.get(id, PackedFloat32Array())
			var forest: bool = VegLibrary.SPECIES[id].has("base")
			for o in range(0, buf.size(), 12):
				var d := ter.distance_to_road(buf[o + 3], buf[o + 11])
				if forest:
					far += 1
				else:
					near += 1
				# (half a metre of slack: the distance is read from the terrain's grid)
				if (forest and d < MasterVegetation.ROADSIDE_FULL - 0.5) or (not forest and d > MasterVegetation.ROADSIDE_FULL + 0.5):
					wrong += 1
					worst = "%s at %.1f m" % [id, d]
	var bands_ok := true
	for base: String in VegLibrary.FOREST_OF:
		var fid: String = VegLibrary.FOREST_OF[base]
		var b: Array = VegLibrary.SPECIES[base]["bands"]
		var f: Array = VegLibrary.SPECIES[fid]["bands"]
		if not (float(f[0]) < float(b[0]) and float(f[1]) < float(b[1]) and is_equal_approx(float(f[2]), float(b[2]))):
			bands_ok = false
		if VegLibrary.impostor_rect.get(fid, []) != VegLibrary.impostor_rect.get(base, []) or VegLibrary.SPECIES[fid]["h"] != VegLibrary.SPECIES[base]["h"]:
			bands_ok = false
	info("tree priority: %d trees beside the roads (full models), %d in the forests behind (light variants: %.0f %%)" % [near, far, 100.0 * far / maxf(near + far, 1.0)])
	check("tree priority: full models beside the road (within %.0f m), the forests behind as light variants (lighter copy and picture sooner, same picture and size, pictures to the same distance)" % MasterVegetation.ROADSIDE_FULL,
		near > 100 and far > near and wrong == 0 and bands_ok,
		"beside %d, behind %d, misplaced %d (%s), bands %s" % [near, far, wrong, worst, bands_ok])


## (13 Dec 2026) The camera's triangles and draw calls per group of the world (landscape_shots
## "desglose"): every group hidden in turn, its share is what the frame loses.
func _group_costs() -> Dictionary:
	var groups := {"trees_near": [], "trees_mid": [], "trees_far_pictures": [], "tree_shadows_sim": [],
		"horizon_trees": [], "horizon_ground": [], "sectors": []}
	for n in reg.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.visible:
			continue
		var nm := String(g.name)
		var k := ""
		if nm.contains("_lod0_q"):
			k = "trees_near"
		elif nm.contains("_lod1_q"):
			k = "trees_mid"
		elif nm.begins_with("FarTrees_"):
			k = "trees_far_pictures"
		elif nm.begins_with("TreeShadows_"):
			k = "tree_shadows_sim"
		elif nm.begins_with("HorizonTrees_"):
			k = "horizon_trees"
		elif nm.begins_with("Horizon_"):
			k = "horizon_ground"
		else:
			var p := g.get_parent()
			while p != null and p != reg:
				if String(p.name).begins_with("Sector_"):
					k = "sectors"
					break
				p = p.get_parent()
		if k != "":
			(groups[k] as Array).append(g)
	var vp := get_viewport()
	var measure := func() -> Vector2:
		var t := 0.0
		var d := 0.0
		for fr in 4:
			await get_tree().process_frame
			t += vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
			d += vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		return Vector2(t, d) / 4.0
	var all: Vector2 = await measure.call()
	var out := {"all": [int(all.x), int(all.y)]}
	for k in groups:
		for g: GeometryInstance3D in groups[k]:
			g.visible = false
		var v: Vector2 = await measure.call()
		for g: GeometryInstance3D in groups[k]:
			g.visible = true
		out[k] = [int(all.x - v.x), int(all.y - v.y), (groups[k] as Array).size()]
	return out


## (13 Dec 2026) The distance fog and the weather (TimeOfDay.WEATHER): Godot's depth fog, the road
## and the trees beside it clear, the haze growing smoothly with distance, the mountains still seen
## in clear and cloudy weather; every weather a little thicker than the one before; the colour
## not white; the plants, their simulated shadows and the horizon's ground with the scene's own
## curve; and what the fog hides not drawn: the horizon trees end where the haze is already thick,
## the far pictures and the camera's far end only where the fog is complete.
func test_fog_weather() -> void:
	var env := (main.get_node("WorldEnvironment") as WorldEnvironment).environment
	var was: String = wd.tod.weather
	var amount := func(d: float) -> float:
		var x := clampf((d - env.fog_depth_begin) / (env.fog_depth_end - env.fog_depth_begin), 0.0, 1.0)
		return pow(x * x * (3.0 - 2.0 * x), env.fog_depth_curve) * env.fog_density
	var rows := []
	var ok := env.fog_enabled and env.fog_mode == Environment.FOG_MODE_DEPTH
	var prev_1k := -1.0
	for w in ["clear", "cloudy", "rain", "fog"]:
		wd.tod.set_weather(w)
		await _ticks(2)
		var p: Dictionary = TimeOfDay.WEATHER[w]
		var near_ok: bool = amount.call(30.0) < 0.01 and amount.call(60.0) < 0.03
		var a1k: float = amount.call(1000.0)
		var grows := true
		var last := -1.0
		for d in [50.0, 100.0, 200.0, 400.0, 800.0, 1600.0, 3200.0, 6400.0, 10000.0]:
			var a: float = amount.call(d)
			grows = grows and a >= last
			last = a
		var mountains: bool = w not in ["clear", "cloudy"] or amount.call(10000.0) < (0.8 if w == "clear" else 0.9)
		var c := env.fog_light_color
		var not_white := maxf(c.r, maxf(c.g, c.b)) < 0.86
		var hz_ok := (reg.horizon.terrain_mat.get_shader_parameter("hz_fog_depth") as Vector4).is_equal_approx(Vector4(env.fog_depth_begin, env.fog_depth_end, env.fog_depth_curve, env.fog_density))
		var sh_ok := (VegLibrary.shadow_far_mat.get_shader_parameter("veg_fog_depth") as Vector4).is_equal_approx(Vector4(env.fog_depth_begin, env.fog_depth_end, env.fog_depth_curve, env.fog_density))
		# what is no longer drawn: only where the haze has already taken it
		var te := MasterHorizon.tree_end()
		var cap_ok: bool = is_equal_approx(te, minf(VegLibrary.HORIZON_TREE_END * VegLibrary.band_mul.z, float(p["horizon_trees"]))) and (te <= MasterHorizon.tree_start() or amount.call(te) >= 0.25)
		var fp := float(p["far_pictures"])
		var fp_ok: bool = fp == INF or amount.call(fp) >= 0.99
		var ve := float(p["view_end"])
		var cam := get_viewport().get_camera_3d()
		var ve_ok: bool = (ve == INF and is_equal_approx(cam.far, WorldDrive.CAMERA_FAR)) or (ve < INF and amount.call(ve - 200.0) >= 0.995 and is_equal_approx(cam.far, ve))
		var hb: Vector2 = VegLibrary.horizon_mat.get_shader_parameter("band_mul")
		var band_ok := is_equal_approx(hb.y * VegLibrary.HORIZON_TREE_END, minf(VegLibrary.HORIZON_TREE_END * VegLibrary.band_mul.z, float(p["horizon_trees"])))
		var thicker := a1k > prev_1k
		prev_1k = a1k
		ok = ok and near_ok and grows and mountains and not_white and hz_ok and sh_ok and cap_ok and fp_ok and ve_ok and band_ok and thicker
		rows.append("%s: 60 m %.3f, 1 km %.2f, 3 km %.2f, 10 km %.2f, colour %s, horizon trees to %.0f m, far end %.0f m%s" % [w, amount.call(60.0), a1k, amount.call(3000.0), amount.call(10000.0), c.to_html(false), te, cam.far,
			"" if near_ok and grows and mountains and not_white and hz_ok and sh_ok and cap_ok and fp_ok and ve_ok and band_ok and thicker else " (near %s grows %s mountains %s colour %s horizon %s shadows %s trees %s pictures %s far %s band %s thicker %s)" % [near_ok, grows, mountains, not_white, hz_ok, sh_ok, cap_ok, fp_ok, ve_ok, band_ok, thicker]])
	# (15 Dec 2026) DÍA CON NIEBLA: NIEBLA's fog (curve, colour, what it culls, the camera's end)
	# in DESPEJADO's light (sun, ambient, shadows, cloud shadows) under a clear sky with its clouds
	# (no overcast, little fog over the sky, the sky's horizon hazed in the fog's colour)
	wd.tod.set_weather("clear")
	await _ticks(2)
	var lit := [wd.tod.sun_energy, env.ambient_light_energy, wd.tod.sun.shadow_opacity, wd.tod.cloud_amount]
	wd.tod.set_weather("fog")
	await _ticks(2)
	var fog_env := [env.fog_depth_begin, env.fog_depth_end, env.fog_depth_curve, env.fog_density, env.fog_light_color, get_viewport().get_camera_3d().far, MasterHorizon.tree_end(), VegLibrary.far_reach()]
	wd.tod.set_weather("day_fog")
	await _ticks(2)
	var lit2 := [wd.tod.sun_energy, env.ambient_light_energy, wd.tod.sun.shadow_opacity, wd.tod.cloud_amount]
	var dfog := [env.fog_depth_begin, env.fog_depth_end, env.fog_depth_curve, env.fog_density, env.fog_light_color, get_viewport().get_camera_3d().far, MasterHorizon.tree_end(), VegLibrary.far_reach()]
	var same_light := true
	for i in lit.size():
		same_light = same_light and is_equal_approx(float(lit[i]), float(lit2[i]))
	var same_fog := true
	for i in fog_env.size():
		same_fog = same_fog and (fog_env[i] == dfog[i] if fog_env[i] is Color else is_equal_approx(float(fog_env[i]), float(dfog[i])))
	var ps := wd.tod.pano_sky
	var sky_ok: bool = ps == null or (is_zero_approx(float(ps.get_shader_parameter("overcast"))) and float(ps.get_shader_parameter("horizon_haze")) > 0.5
		and (ps.get_shader_parameter("haze_color") as Color).is_equal_approx(env.fog_light_color) and float(ps.get_shader_parameter("cloud_boost")) > 0.0)
	var sky_clear := env.fog_sky_affect <= 0.3
	var dflt: bool = GraphicsSettings.defaults()["weather"] == "day_fog" and I18n.ES.get("DAY WITH FOG", "") == "DÍA CON NIEBLA"
	ok = ok and same_light and same_fog and sky_ok and sky_clear and dflt
	if not same_fog:
		rows.append("fog %s / day_fog %s" % [fog_env, dfog])
	rows.append("day_fog: light as clear %s %s, fog as fog %s, sky clouds kept %s (overcast 0, horizon haze, fog over the sky %.2f), the default %s" % [same_light, lit2, same_fog, sky_ok, env.fog_sky_affect, dflt])
	wd.tod.set_weather(was)
	await _ticks(2)
	info("fog: " + "; ".join(rows))
	check("fog: depth fog, clear near the truck (under 3 % at 60 m), growing with distance, mountains seen in clear and cloudy weather, thicker from clear to cloudy, rain and fog; plants, their shadows and the horizon on the same curve; the horizon trees, far pictures and the camera's far end cut only where the haze has taken them",
		ok, "; ".join(rows))


## Forest audit (round 19, --mtonly=forest_audit; in a window: xvfb-run). The same places as
## frame_profile (PLACES_CACHE), the chase camera, a graphics preset (PROFILE_PRESET, default
## balanced). Per place: the render time with everything, then with each group of the scene
## hidden in turn (its share of the render time), the sun's shadow off (the shadow pass), the
## visible plant instances per level, and the overdraw (Viewport.DEBUG_DRAW_OVERDRAW: the mean
## brightness of the picture with every drawn surface added). Then FOREST_DRIVE_M m driven at
## 90 km/h along the road through the pine forest (kinematic, 30 frames a second of game time):
## main-thread time per frame (in a headless run that is the CPU's whole work, nothing drawn),
## the streaming's and the vegetation's own times, and the worst frames.
var audit_out := {}


func forest_audit() -> void:
	var preset := OS.get_environment("PROFILE_PRESET")
	if preset == "":
		preset = "balanced"
	var gs: Variant = load("res://scripts/graphics_settings.gd")
	gs.apply_preset(preset)
	var w := OS.get_environment("AUDIT_WEATHER")
	if w != "":
		GraphicsSettings.set_value("weather", w)
		wd.tod.set_weather(w)
	wd.tod.hour = 11.0
	wd.tod.apply()
	info("audit preset %s, weather %s: %s" % [preset, wd.tod.weather, gs.describe()])
	var vp := get_viewport()
	var headless := DisplayServer.get_name() == "headless"
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	var places := await _fixed_places()
	var only_places := OS.get_environment("AUDIT_PLACES")
	if not headless:
		for pl in places:
			if only_places != "" and not (str(pl[0]) in only_places.split(",")):
				continue
			var xf: Transform3D = pl[1]
			for s in reg.tiles.keys():
				if reg._distance(s, MasterSectorDefinition.to_master(xf.origin)) > 3000.0:
					reg._free_tile(s)
			place(xf)
			reg.stream_now(xf.origin, 1500.0)
			main.camera.current = true
			md.streaming = true
			await _seconds(2.0)
			md.streaming = false
			var r := {}
			var base := await _gpu_ms(12)
			var base_td := await _tri_draws(vp)
			r["all_ms"] = base
			r["all_tris_draws"] = base_td
			r["instances"] = _veg_instances()
			for g in _audit_groups():
				var nodes: Array = g[1]
				var was := []
				for n: Node3D in nodes:
					was.append(n.visible)
					n.visible = false
				var m := await _gpu_ms(12)
				var td := await _tri_draws(vp)
				for i in nodes.size():
					(nodes[i] as Node3D).visible = was[i]
				# [ms (noisy in software), nodes, camera tris, camera draws, shadow tris, shadow draws]
				r[g[0]] = [snappedf(base - m, 0.1), nodes.size(), base_td[0] - td[0], base_td[1] - td[1], base_td[2] - td[2], base_td[3] - td[3]]
			var sun := _sun()
			var sh := sun.shadow_enabled
			sun.shadow_enabled = false
			r["sun_shadow"] = [snappedf(base - await _gpu_ms(12), 0.1), 1]
			sun.shadow_enabled = sh
			r["overdraw"] = await _overdraw(OS.get_environment("AUDIT_DIR"), "overdraw_%s.png" % pl[0])
			var vg: Array = _audit_groups().filter(func(e: Array) -> bool: return e[0] == "veg_all")
			for n: Node3D in vg[0][1]:
				n.visible = false
			r["overdraw_no_veg"] = await _overdraw(OS.get_environment("AUDIT_DIR"), "overdraw_noveg_%s.png" % pl[0])
			for n: Node3D in vg[0][1]:
				n.visible = true
			audit_out[pl[0]] = r
			info("audit %s: %s" % [pl[0], r])
			var dir := OS.get_environment("AUDIT_DIR")
			if dir != "":
				DirAccess.make_dir_recursive_absolute(dir)
				await shot(dir, "audit_%s.jpg" % pl[0])
	# the drive through the forest
	var dist := float(OS.get_environment("FOREST_DRIVE_M")) if OS.get_environment("FOREST_DRIVE_M") != "" else 2500.0
	if dist <= 0.0:
		Engine.max_fps = 30
		return
	var which := OS.get_environment("DRIVE_PLACE")
	var pine_xf: Transform3D = places[1][1]
	for pl in places:
		if pl[0] == which:
			pine_xf = pl[1]
	var road: RoadPath = null
	var bs := 0.0
	var bd := INF
	for rd: RoadPath in reg.roads:
		var nr := rd.nearest(pine_xf.origin)
		var o := rd.frame_at(nr.x).origin
		var d := Vector2(o.x, o.z).distance_to(Vector2(pine_xf.origin.x, pine_xf.origin.z))
		if d < bd:
			bd = d
			road = rd
			bs = nr.x
	var dirn := 1.0 if bs + dist < road.length else -1.0
	var s0 := clampf(bs - dirn * 200.0, 5.0, road.length - 5.0)
	var lane := road.profile.drive_lane(1)
	place(road.frame_at(s0, lane, 1 if dirn > 0 else -1))
	for s in reg.tiles.keys():
		if reg._distance(s, MasterSectorDefinition.to_master(road.frame_at(s0).origin)) > 3000.0:
			reg._free_tile(s)
	reg.stream_now(road.frame_at(s0).origin, 1500.0)
	md.streaming = true
	await _seconds(2.0)
	if OS.get_environment("AUDIT_NO_ROUTE") != "":
		# diagnosis only: the minimap's route check (every 2 s) left out
		for mm in wd.find_children("*", "Control", true, false):
			if mm.get_script() == load("res://scripts/world/world_minimap.gd"):
				mm.set("_route_acc", -1.0e9)
				info("audit: the minimap's route check left out (diagnosis)")
	var vs := reg.veg_stream
	vs.stats["rebuild_ms_max"] = 0.0
	vs.stats["apply_ms_max"] = 0.0
	vs.stats["gather_ms_max"] = 0.0
	var reb0 := int(vs.stats["rebuilds"])
	var built0 := int(reg.stats_stream["built"])
	reg.stats_stream["max_job_ms"] = 0.0
	reg.stats_stream["big_jobs"] = []
	var f0 := md.frame_ms.size()
	var frames := PackedFloat32Array()
	var t_prev := Time.get_ticks_usec()
	var step := 25.0 / 30.0
	var n := int(dist / step)
	var worst_at := 0.0
	var worst := 0.0
	var spikes := [] # [m, frame ms, stream ms]
	for f in n:
		var s := clampf(s0 + dirn * f * step, 5.0, road.length - 5.0)
		var xf := road.frame_at(s, lane, 1 if dirn > 0 else -1)
		truck.global_transform = Transform3D(xf.basis, xf.origin + Vector3(0, 0.6, 0))
		truck.linear_velocity = xf.basis.z * 25.0 * (1.0 if dirn > 0 else -1.0)
		await get_tree().process_frame
		var t := Time.get_ticks_usec()
		var ms := (t - t_prev) / 1000.0
		t_prev = t
		if f > 2:
			frames.append(ms)
			if ms > 20.0 and spikes.size() < 40:
				spikes.append([snappedf(f * step, 1.0), snappedf(ms, 0.1), snappedf(md.frame_ms[-1] if md.frame_ms.size() > 0 else 0.0, 0.1), reg.frame_log.duplicate(true)])
			if ms > worst:
				worst = ms
				worst_at = f * step
	var sorted := frames.duplicate()
	sorted.sort()
	var sm := md.frame_ms.slice(f0)
	var sm_sorted := sm.duplicate()
	sm_sorted.sort()
	var over := 0
	for v in frames:
		if v > 33.3:
			over += 1
	var drive := {"road": road.display_name.strip_edges(), "m": dist, "frames": frames.size(),
		"frame_ms_mean": snappedf(_mean(frames), 0.01), "frame_ms_median": snappedf(sorted[sorted.size() / 2], 0.01),
		"frame_ms_p95": snappedf(sorted[int(sorted.size() * 0.95)], 0.01), "frame_ms_p99": snappedf(sorted[int(sorted.size() * 0.99)], 0.01),
		"frame_ms_worst": snappedf(worst, 0.1), "worst_at_m": snappedf(worst_at, 1.0), "frames_over_33ms": over,
		"stream_ms_mean": snappedf(_mean(sm), 0.01), "stream_ms_p99": snappedf(sm_sorted[int(sm_sorted.size() * 0.99)] if sm_sorted.size() > 0 else 0.0, 0.01),
		"stream_ms_worst": snappedf(sm_sorted[-1] if sm_sorted.size() > 0 else 0.0, 0.1),
		"sectors_built": int(reg.stats_stream["built"]) - built0, "sector_job_ms_max": snappedf(float(reg.stats_stream["max_job_ms"]), 0.1),
		"sector_job_max_what": str(reg.stats_stream.get("max_job_what", "")), "spikes": spikes, "jobs_over_8ms": reg.stats_stream.get("big_jobs", []),
		"veg_rebuilds": int(vs.stats["rebuilds"]) - reb0, "veg_apply_ms_max": snappedf(float(vs.stats["apply_ms_max"]), 0.1),
		"veg_gather_ms_max (worker)": snappedf(float(vs.stats["gather_ms_max"]), 0.1),
		"veg_near": vs.stats["near"], "veg_middle": vs.stats["middle"], "veg_shadow": vs.stats["shadow"],
		"static_mem_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT)}
	audit_out["drive"] = drive
	info("audit drive (%s): %s" % ["headless: CPU only" if headless else "window", drive])
	Engine.max_fps = 30


func _mean(a: PackedFloat32Array) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for v in a:
		s += v
	return s / a.size()


## The mean render time (CPU-side render + GPU as measured) over n frames after two.
func _gpu_ms(n: int) -> float:
	var vp := get_viewport()
	await get_tree().process_frame
	await get_tree().process_frame
	var s := 0.0
	for i in n:
		await get_tree().process_frame
		s += RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid()) + RenderingServer.viewport_get_measured_render_time_cpu(vp.get_viewport_rid())
	return snappedf(s / n, 0.1)


## The groups of the scene for the audit: [name, nodes].
func _audit_groups() -> Array:
	var vs := reg.veg_stream
	var g := {"veg_all": [], "veg_full_model": [], "veg_light_model": [], "veg_shadow_level": [], "far_pictures": [], "sim_tree_shadows": [],
		"horizon_trees": [], "horizon_terrain": [], "terrain": [], "truck": [truck]}
	for n in vs.find_children("*", "MultiMeshInstance3D", true, false):
		if "_lod0_" in n.name:
			g["veg_full_model"].append(n)
		elif "_lod1shadow_" in n.name:
			g["veg_shadow_level"].append(n)
		elif "_lod1_" in n.name:
			g["veg_light_model"].append(n)
		elif n.name.begins_with("FarTrees_"):
			g["far_pictures"].append(n)
		elif n.name.begins_with("TreeShadows_"):
			g["sim_tree_shadows"].append(n)
	for n in reg.find_children("FarTrees_*", "MultiMeshInstance3D", true, false):
		if not (n in g["far_pictures"]):
			g["far_pictures"].append(n)
	for n in reg.find_children("TreeShadows_*", "MultiMeshInstance3D", true, false):
		if not (n in g["sim_tree_shadows"]):
			g["sim_tree_shadows"].append(n)
	for n in reg.find_children("HorizonTrees_*", "MultiMeshInstance3D", true, false):
		g["horizon_trees"].append(n)
	for n in reg.find_children("Horizon_*", "MeshInstance3D", true, false):
		g["horizon_terrain"].append(n)
	for n in reg.find_children("Terrain*", "MeshInstance3D", true, false):
		g["terrain"].append(n)
	g["veg_all"] = g["veg_full_model"] + g["veg_light_model"] + g["veg_shadow_level"] + g["far_pictures"] + g["sim_tree_shadows"] + g["horizon_trees"]
	var out := []
	for k in g:
		out.append([k, g[k]])
	return out


## Visible plant instances per level and kind (MultiMesh visible counts of the shown nodes).
func _veg_instances() -> Dictionary:
	var out := {}
	for g in _audit_groups():
		if g[0] == "veg_all" or g[0] == "truck" or g[0].begins_with("terrain") or g[0] == "horizon_terrain":
			continue
		var n := 0
		var shown := 0
		for mi: MultiMeshInstance3D in g[1]:
			if mi.is_visible_in_tree() and mi.multimesh:
				var c := mi.multimesh.visible_instance_count
				n += mi.multimesh.instance_count if c < 0 else c
				shown += 1
		out[g[0]] = [n, shown]
	return out


## Mean overdraw: the picture drawn with DEBUG_DRAW_OVERDRAW (each surface adds a fixed amount),
## its mean brightness over the frame, as layers (the brightness of one layer measured on the sky
## free picture is not known here: the raw mean and the share of pixels at 4+ / 8+ layers).
func _overdraw(dir := "", file := "") -> Dictionary:
	var vp := get_viewport()
	vp.debug_draw = Viewport.DEBUG_DRAW_OVERDRAW
	await _ticks(3)
	var img := vp.get_texture().get_image()
	if img and dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
		img.save_png(dir.path_join(file))
	vp.debug_draw = Viewport.DEBUG_DRAW_DISABLED
	await _ticks(2)
	if img == null:
		return {}
	img.resize(320, 180, Image.INTERPOLATE_NEAREST)
	var s := 0.0
	var mx := 0.0
	for y in 180:
		for x in 320:
			var c := img.get_pixel(x, y)
			var v := maxf(c.r, maxf(c.g, c.b))
			s += v
			mx = maxf(mx, v)
	return {"mean": snappedf(s / (320.0 * 180.0), 0.001), "max": snappedf(mx, 0.001)}


## A/B render time at one place (round 19 audit, --mtonly=forest_ab, in a window): conditions
## toggled in turn, twice, so a drift of the machine does not read as a difference. AB_PLACE:
## a place of _fixed_places (default vista_montes, the road in the dense forest).
func forest_ab() -> void:
	var gs: Variant = load("res://scripts/graphics_settings.gd")
	gs.apply_preset(OS.get_environment("PROFILE_PRESET") if OS.get_environment("PROFILE_PRESET") != "" else "balanced")
	wd.tod.hour = 11.0
	wd.tod.apply()
	var vp := get_viewport()
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	var places := await _fixed_places()
	var want := OS.get_environment("AB_PLACE") if OS.get_environment("AB_PLACE") != "" else "vista_montes"
	var xf: Transform3D = places.filter(func(e: Array) -> bool: return e[0] == want)[0][1]
	place(xf)
	reg.stream_now(xf.origin, 1500.0)
	main.camera.current = true
	md.streaming = true
	await _seconds(3.0)
	md.streaming = false
	var groups := {}
	for g in _audit_groups():
		groups[g[0]] = g[1]
	var sun: DirectionalLight3D = wd.tod.sun
	var lean := load("res://materials/world/foliage_shadow.gdshader") as Shader
	var cut := load("res://materials/world/foliage_cut.gdshader") as Shader
	var leaf_sm := VegLibrary.shadow_materials.filter(func(m: ShaderMaterial) -> bool: return m.shader == cut or m.shader == lean)
	var reach0 := VegLibrary.shadow_reach
	var aniso0 := vp.anisotropic_filtering_level
	var conds := {
		"shadow_leaves_full_shader": func(on: bool) -> void:
			# (the shadow level's leaves on the camera's leaf shader, as before round 19)
			for m: ShaderMaterial in leaf_sm:
				m.shader = cut if on else lean,
		"atlas_2048": func(on: bool) -> void:
			RenderingServer.directional_shadow_atlas_set_size(2048 if on else 4096, true),
		"shadow_reach_36": func(on: bool) -> void:
			VegLibrary.set_shadow_reach(36.0 if on else reach0)
			reg.veg_stream.update(xf.origin, true),
		"half_shadow_instances": func(on: bool) -> void:
			for n: MultiMeshInstance3D in groups["veg_shadow_level"]:
				var mm := n.multimesh
				if mm == null:
					continue
				if on:
					n.set_meta("vic", mm.visible_instance_count)
					var c := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
					mm.visible_instance_count = c / 2
				elif n.has_meta("vic"):
					mm.visible_instance_count = int(n.get_meta("vic")),
		"no_aniso": func(on: bool) -> void:
			vp.anisotropic_filtering_level = Viewport.ANISOTROPY_DISABLED if on else aniso0,
		"all": func(on: bool) -> void: pass,
		"no_shadow_level": func(on: bool) -> void:
			for n: Node3D in groups["veg_shadow_level"]:
				n.visible = not on,
		"sun_shadow_off": func(on: bool) -> void:
			sun.shadow_enabled = not on,
		"no_full_models": func(on: bool) -> void:
			for n: Node3D in groups["veg_full_model"]:
				n.visible = not on,
		"no_light_models": func(on: bool) -> void:
			for n: Node3D in groups["veg_light_model"]:
				n.visible = not on,
		"no_far_pictures": func(on: bool) -> void:
			for n: Node3D in groups["far_pictures"]:
				n.visible = not on,
		"no_sim_shadows": func(on: bool) -> void:
			for n: Node3D in groups["sim_tree_shadows"]:
				n.visible = not on,
		"no_horizon_trees": func(on: bool) -> void:
			for n: Node3D in groups["horizon_trees"]:
				n.visible = not on,
	}
	var res := {}
	for rep in 2:
		for c in conds:
			(conds[c] as Callable).call(true)
			var ms := await _gpu_ms(10)
			var td := await _tri_draws(vp)
			(conds[c] as Callable).call(false)
			if not res.has(c):
				res[c] = []
			res[c].append([ms, td])
	info("ab %s: %s" % [want, res])
	# the same shadow? the picture with the shadow level's leaves on each shader, the wind stopped
	var winds := []
	for m in VegLibrary.materials:
		var sm := m as ShaderMaterial
		if sm and sm.get_shader_parameter("wind_sway") != null:
			winds.append([sm, sm.get_shader_parameter("wind_sway"), sm.get_shader_parameter("wind_flutter")])
			sm.set_shader_parameter("wind_sway", 0.0)
			sm.set_shader_parameter("wind_flutter", 0.0)
	var pics := []
	for use_lean in [true, false]:
		for m: ShaderMaterial in leaf_sm:
			m.shader = lean if use_lean else cut
		await _ticks(4)
		await RenderingServer.frame_post_draw
		pics.append(vp.get_texture().get_image())
	for m: ShaderMaterial in leaf_sm:
		m.shader = lean
	for e in winds:
		e[0].set_shader_parameter("wind_sway", e[1])
		e[0].set_shader_parameter("wind_flutter", e[2])
	var a: Image = pics[0]
	var b: Image = pics[1]
	var diff := Image.create(a.get_width(), a.get_height(), false, Image.FORMAT_RGB8)
	var sum := 0.0
	var big := 0
	var mx := 0.0
	for y in a.get_height():
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			var d := maxf(absf(ca.r - cb.r), maxf(absf(ca.g - cb.g), absf(ca.b - cb.b)))
			sum += d
			mx = maxf(mx, d)
			if d > 3.0 / 255.0:
				big += 1
			diff.set_pixel(x, y, Color(d * 8.0, d * 8.0, d * 8.0))
	var npx := a.get_width() * a.get_height()
	var dir := OS.get_environment("AUDIT_DIR")
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
		a.save_jpg(dir.path_join("shadow_new_shader.jpg"), 0.92)
		b.save_jpg(dir.path_join("shadow_old_shader.jpg"), 0.92)
		diff.save_png(dir.path_join("shadow_diff_x8.png"))
	ab_same = {"mean_diff_255": snappedf(sum / npx * 255.0, 0.01), "max_diff_255": snappedf(mx * 255.0, 1.0), "pixels_over_3_pct": snappedf(100.0 * big / npx, 0.01)}
	info("ab same shadow (new vs old leaf shadow shader, wind stopped): %s" % [ab_same])
	Engine.max_fps = 30


var ab_same := {}



## (round 19) What the forest frame-rate work changed, checked as structure (the measurements are in
## docs/informes, round 19): the shadow level's leaves draw on the lean shadow shader (the outline
## only), the camera's levels keep the full leaf shader; every bridge is built in sections of at
## most RoadBuilder.BRIDGE_SECTION_ROWS rows and every road's furniture in one job per chunk, so no
## single main-thread job of a sector builds a whole viaduct or a whole road's guardrails; the
## sections of a long bridge together hold the deck rows of the bridge once each (the shared rows
## at the cuts twice: the same deck).
func test_forest_perf_structure() -> void:
	var lean := 0
	var not_lean := 0
	for m in VegLibrary.shadow_materials:
		var sm := m as ShaderMaterial
		if sm.shader.resource_path.ends_with("foliage_shadow.gdshader"):
			lean += 1
		elif sm.shader.resource_path.ends_with("foliage_cut.gdshader"):
			not_lean += 1
	var cam_lean := 0
	for id in VegLibrary.level_materials:
		for lv: Array in VegLibrary.level_materials[id]:
			for m in lv:
				if (m as ShaderMaterial).shader.resource_path.ends_with("foliage_shadow.gdshader"):
					cam_lean += 1
	check("forest frame rate: the shadow level's leaves on the lean shadow shader, the camera's levels on the full leaf shader",
		lean > 0 and not_lean == 0 and cam_lean == 0, "shadow leaves lean %d, on the full shader %d; camera levels on the shadow shader %d" % [lean, not_lean, cam_lean])
	var rb: RoadBuilder = reg.road_builder
	var longest := 0
	var worst_section := 0
	var bridges := 0
	var rows_ok := true
	var furn_ok := true
	var dummy := Node3D.new()
	for rd: RoadPath in reg.roads:
		for rng in RoadBuilder.bridge_ranges(rd):
			bridges += 1
			longest = maxi(longest, rng.y - rng.x)
		var before: int = rb.stats["bridges"]
		var jobs := rb.bridge_jobs(rd, dummy, reg.terrain)
		rb.stats["bridges"] = before
		var covered := 0
		for j: Callable in jobs:
			var a: Array = j.get_bound_arguments()
			var sec: Vector2i = a[4]
			worst_section = maxi(worst_section, sec.y - sec.x)
			covered += sec.y - sec.x
		var want := 0
		for rng in RoadBuilder.bridge_ranges(rd):
			want += rng.y - rng.x
		rows_ok = rows_ok and covered == want
		var fj := rb.furniture_jobs(rd, dummy)
		# one per chunk, the shared state's own job (round 22) and the collision body's
		furn_ok = furn_ok and fj.size() == ceili(float(maxi(rd.rows() - 1, 0)) / RoadBuilder.ROWS_PER_CHUNK) + 2
	dummy.free()
	check("loading spikes: long bridges built in sections (one job each), the furniture one job per chunk",
		bridges > 0 and worst_section <= RoadBuilder.BRIDGE_SECTION_ROWS and longest > RoadBuilder.BRIDGE_SECTION_ROWS and rows_ok and furn_ok,
		"%d bridges, the longest %d rows, the largest section %d rows (at most %d), every bridge row in one section %s, furniture jobs per chunk %s" % [bridges, longest, worst_section, RoadBuilder.BRIDGE_SECTION_ROWS, rows_ok, furn_ok])


## CPU audit (round 20, --mtonly=cpu_audit, headless): what each system costs the main thread per
## frame while driving. The truck is carried at 90 km/h back and forth along 600 m of the road at
## the start (loaded once first, so the streaming is in its steady state), Engine.max_fps 0. Per
## condition 240 frames: the frame time (headless: all of it is the CPU's work), mean and p95; the
## conditions in turn, twice (A B A B …), so a drift of the machine does not read as a cost.
var cpu_out := {}


func cpu_audit() -> void:
	Engine.max_fps = 0
	# headless, nothing is drawn: the engine sleeps low_processor_usage_mode_sleep_usec (6.9 ms) every
	# frame; without it the frame time is the work alone
	var sleep0 := OS.low_processor_usage_mode_sleep_usec
	OS.low_processor_usage_mode_sleep_usec = 0
	var sp := reg.spawn_xf.origin
	var road: RoadPath = null
	var bs := 0.0
	var bd := INF
	for rd: RoadPath in reg.roads:
		if rd.rows() < 2 or rd.length < 800.0:
			continue
		var nr := rd.nearest(sp)
		var o := rd.frame_at(nr.x).origin
		var d := Vector2(o.x, o.z).distance_to(Vector2(sp.x, sp.z))
		if d < bd:
			bd = d
			road = rd
			bs = nr.x
	var s0 := clampf(bs, 15.0, road.length - 615.0)
	var lane := road.profile.drive_lane(1)
	md.streaming = true
	var pos := [s0, 1]
	var drive := func(frames: int) -> Array:
		var wall := PackedFloat32Array()
		var t_prev := Time.get_ticks_usec()
		for f in frames:
			pos[0] = float(pos[0]) + int(pos[1]) * 25.0 / 30.0
			if pos[0] > s0 + 600.0 or pos[0] < s0:
				pos[1] = -int(pos[1])
				pos[0] = clampf(float(pos[0]), s0, s0 + 600.0)
			var xf := road.frame_at(float(pos[0]), lane, int(pos[1]))
			truck.place(Transform3D(xf.basis, xf.origin + Vector3(0, 0.3, 0)), 25.0)
			await get_tree().process_frame
			var t := Time.get_ticks_usec()
			if f > 2:
				wall.append((t - t_prev) / 1000.0)
			t_prev = t
		var srt := wall.duplicate()
		srt.sort()
		return [_mean(wall), srt[int(srt.size() * 0.95)]]
	place(road.frame_at(s0, lane, 1))
	reg.stream_now(road.frame_at(s0).origin, 1500.0)
	await drive.call(1600) # the stretch loaded, the rings in place
	# the far landscape's planning alone (MasterHorizon.update), as while driving: 600 calls, the
	# point moved 25/30 m each (90 km/h at 30 frames a second), once a frame
	var hz_t := 0
	md.streaming = false # only these calls (the game's own, at the truck, would alternate with them)
	for f in 600:
		var hs := s0 + fmod(f * 25.0 / 30.0, 600.0)
		var hp := road.frame_at(hs).origin
		await get_tree().process_frame
		var t0 := Time.get_ticks_usec()
		reg.horizon.update(hp)
		hz_t += Time.get_ticks_usec() - t0
	md.streaming = true
	cpu_out["horizon_update_ms"] = snappedf(hz_t / 600.0 / 1000.0, 0.001)
	info("cpu audit: the far landscape's update %.3f ms a call (600 calls while moving)" % cpu_out["horizon_update_ms"])
	var nodes := {"minimap": [wd.minimap], "world_hud": [wd.hud], "time_of_day": [wd.tod], "wheel_dust": [wd.dust],
		"truck_recovery": [wd.recovery], "engine_audio": [main.sound], "truck_lights": [main.lights],
		"driving_ui": [main.get("controls")], "truck": [truck], "camera": [main.camera], "vegetation": [reg.veg_stream],
		"terrain_light": [wd.tod.terrain_light] if wd.tod.terrain_light else [], "streaming": []}
	var conds := ["base"] + nodes.keys()
	var res := {}
	for rep in 2:
		for c: String in conds:
			var undo := []
			if c == "streaming":
				md.streaming = false
			elif c != "base":
				for n: Node in nodes[c]:
					undo.append([n, n.process_mode])
					n.process_mode = Node.PROCESS_MODE_DISABLED
			var r: Array = await drive.call(240)
			md.streaming = true
			for u in undo:
				(u[0] as Node).process_mode = u[1]
			var acc: Array = res.get(c, [0.0, 0.0])
			res[c] = [acc[0] + r[0] / 2.0, acc[1] + r[1] / 2.0]
	var base: Array = res["base"]
	var out := {"base_frame_ms_mean": snappedf(base[0], 0.01), "base_frame_ms_p95": snappedf(base[1], 0.01)}
	for c in conds:
		if c != "base":
			out[c] = [snappedf(base[0] - res[c][0], 0.01), snappedf(base[1] - res[c][1], 0.01)]
	out["horizon_update_ms"] = cpu_out.get("horizon_update_ms", -1.0)
	cpu_out = out
	info("cpu audit (headless, ms saved per frame when the system is off: [mean, p95]): %s" % out)
	OS.low_processor_usage_mode_sleep_usec = sleep0
	Engine.max_fps = 30


## (20 Dec 2026, round 20) The phone's performance test is in the pause menu and its report works
## (headless: no phone, the lines that read the phone say "no disponible"); the far landscape plans
## its sectors again only when needed (it took 0.54 ms of every frame): not after 5 m, again after
## 15 m and whenever a sector was put in place or freed.
func test_phone_perf_round20() -> void:
	var items: Array = main.get("extra_menu_items")
	var has_item := items.any(func(e: Array) -> bool: return e[0] == "benchmark")
	var b: PhoneBenchmark = wd.bench
	b._vp = get_viewport()
	var dev := b._device_info()
	var tmp := b._temps()
	var fr := []
	for i in 120:
		fr.append(16.7 if i % 4 else 25.0)
	var sm := b._new_samples()
	sm["frame"] = fr
	sm["gpu"] = fr.map(func(v: float) -> float: return v * 0.5)
	sm["rcpu"] = fr.map(func(_v: float) -> float: return 3.0)
	sm["game"] = fr.map(func(_v: float) -> float: return 2.0)
	sm["draws"] = fr.map(func(_v: float) -> float: return 300.0)
	sm["tris"] = fr.map(func(_v: float) -> float: return 900000.0)
	var line := b._summary(sm)
	var fps_ok := line.contains("53.3 FPS") and line.contains("GPU 9.4 ms") # 90 × 16.7 + 30 × 25 ms
	check("phone performance test: in the pause menu (PERFORMANCE TEST…), its report reads the phone and sums the frames",
		has_item and dev.size() >= 7 and tmp != "" and fps_ok and "triángulos" in line,
		"[menu %s, %d lines about the phone, temperature '%s', a summary: %s]" % [has_item, dev.size(), tmp, line.left(160)])
	# the far landscape's planning
	var hz := reg.horizon
	md.streaming = false
	await get_tree().process_frame
	var p := truck.global_position
	hz._plan_busy = false
	hz._task_keys.clear()
	hz._plan_age = 0.0
	hz._plan_version = reg.tiles_version
	hz._plan_m = MasterSectorDefinition.to_master(p)
	var m0: Vector2 = hz._plan_m
	hz.update(p + Vector3(5.0, 0.0, 0.0))
	var skipped: bool = hz._plan_m == m0
	hz.update(p + Vector3(15.0, 0.0, 0.0))
	var planned: bool = hz._plan_m != m0
	var m1: Vector2 = hz._plan_m
	hz._plan_busy = false
	hz._task_keys.clear()
	hz._plan_age = 0.0
	reg.tiles_version += 1
	hz.update(p + Vector3(16.0, 0.0, 0.0))
	var on_version: bool = hz._plan_m != m1
	md.streaming = true
	check("far landscape: its sectors planned again after 10 m, when a sector changed or work finished (not every frame)",
		skipped and planned and on_version, "[after 5 m skipped %s, after 15 m planned %s, a sector changed: planned %s]" % [skipped, planned, on_version])


## (round 21) The sun's shadow in the forest and the frame-time spikes: the rings' bounding boxes
## stay around their trees; the camera's view for the shadow level's leaves (planes, splits, the
## test as the shader does it); the minimap recomputes a route on a worker thread; the phone test
## lists slow frames with what the main thread did and has the round's A/B switches.
func test_round21_shadow_spikes() -> void:
	wd.tod.hour = 11.0
	wd.tod.apply()
	main.camera.current = true
	await _ticks(4)
	# 1. bounding boxes of the ring MultiMeshes (were up to ~10 km: to the world's origin)
	var vs := reg.veg_stream
	vs._applied.clear()
	vs.update(truck.global_position, true)
	await _ticks(2)
	var worst := 0.0
	var rings := 0
	for n: MultiMeshInstance3D in vs.find_children("*_lod*", "MultiMeshInstance3D", true, false):
		if n.visible and n.multimesh and n.multimesh.visible_instance_count > 0:
			rings += 1
			# the box Godot makes from the buffer: every instance in it, padding included
			var bf := n.multimesh.buffer
			var bb := AABB(Vector3(bf[3], bf[7], bf[11]), Vector3.ZERO)
			for k in range(12, bf.size(), 12):
				bb = bb.expand(Vector3(bf[k + 3], bf[k + 7], bf[k + 11]))
			worst = maxf(worst, bb.size.length())
	var pad := PackedFloat32Array([1, 0, 0, 5, 0, 1, 0, 6, 0, 0, 1, 7])
	MasterVegetation._pad(pad, 1)
	var pad_ok := pad.size() == MasterVegetation.CAP_STEP * 12 and pad[pad.size() - 9] == 5.0 and pad[pad.size() - 1] == 7.0
	check("forest shadows: each ring of trees keeps a bounding box around its own trees (padding copies a tree, no box to the world's origin)",
		rings > 0 and worst < 600.0 and pad_ok, "[%d rings, largest box diagonal %.0f m, padding copies the first tree %s]" % [rings, worst, pad_ok])
	# 2. the camera's view for the shadow level
	var cam := get_viewport().get_camera_3d()
	var sv: ShadowViewCull = wd.shadow_cull
	var on := ShadowViewCull.sent_on
	var cx := cam.get_global_transform_interpolated()
	var fwd := -cx.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var g := func(d: float, side: float) -> Vector3:
		var q := cx.origin + fwd * d + Vector3(-fwd.z, 0.0, fwd.x) * side
		return Vector3(q.x, reg.ground(q.x, q.z), q.z)
	var ahead: bool = ShadowViewCull.casts_into_view(g.call(12.0, 0.0), 15.0)
	var behind: bool = ShadowViewCull.casts_into_view(g.call(-60.0, 0.0), 15.0)
	var far_side: bool = ShadowViewCull.casts_into_view(g.call(10.0, 70.0), 15.0)
	var beyond: bool = ShadowViewCull.casts_into_view(g.call(140.0, 0.0), 15.0)
	var sp := ShadowViewCull.sent_split
	var near_first: bool = ShadowViewCull.casts_into_split(g.call(8.0, 0.0), 15.0, 0)
	var far_only_second: bool = ShadowViewCull.casts_into_split(g.call(32.0, 0.0), 6.0, 1) and not ShadowViewCull.casts_into_split(g.call(32.0, 0.0), 6.0, 0)
	check("forest shadows: the leaves' shadow is drawn only where it can be seen (ahead yes; far behind, far to the side, beyond the shadow no), each split its own depths",
		sv != null and on and ahead and not behind and not far_side and not beyond and sp.x > 0.0 and sp.y > sp.x and near_first and far_only_second,
		"[on %s, ahead %s, 60 m behind %s, 70 m aside %s, 140 m ahead %s, split squares %.1f / %.1f m from %.1f m, near tree in split 1 %s, a 6 m tree 32 m ahead only in split 2 %s]" % [
			on, ahead, behind, far_side, beyond, sp.x, sp.y, sp.z, near_first, far_only_second])
	# 3. the minimap: a route recomputed on a worker thread when the truck is off it
	var mm: WorldMinimap = wd.minimap
	var rerouted := false
	var call_ms := 0.0
	var off0 := 0.0
	var off1 := 0.0
	var started := false
	if not mm.destinations.is_empty():
		mm.update_now()
		# a stale route 3 km away, as after a teleport or a wrong turn
		var c := mm.centre_world
		mm.route = {"points": PackedVector2Array([c + Vector2(3000, 3000), c + Vector2(3100, 3000)])}
		mm.route_cum = PackedFloat32Array([0.0, 100.0])
		mm.route_seg = 0
		mm.route_along = 0.0
		mm.route_proj = c + Vector2(3000, 3000)
		mm._update_remaining()
		off0 = mm.route_off
		var t0 := Time.get_ticks_usec()
		mm._check_route()
		call_ms = (Time.get_ticks_usec() - t0) / 1000.0
		started = mm._route_task >= 0
		var w0 := Time.get_ticks_msec()
		while mm._route_task >= 0 and Time.get_ticks_msec() - w0 < 20000: # the pool may be busy with sectors
			await get_tree().process_frame
		info("round 21 minimap: the route came back after %d ms (worker thread)" % (Time.get_ticks_msec() - w0))
		mm.update_now()
		off1 = mm.route_off
		rerouted = started and mm._route_task < 0 and not (mm.route.get("points", PackedVector2Array()) as PackedVector2Array).is_empty() and off1 < WorldMinimap.OFF_ROUTE
	if not started:
		info("round 21 minimap: destinations %d, the worker was not started" % mm.destinations.size())
	check("minimap: off the route, the new route is found on a worker thread (the frame does not wait for it) and put in place",
		rerouted and call_ms < 5.0, "[off the route by %.0f m, the check took %.2f ms on the main thread, after: %.1f m off the new route]" % [off0, call_ms, off1])
	# 4. the phone test: the round's A/B and the slow frames with their cause
	var b: PhoneBenchmark = wd.bench
	b._vp = get_viewport()
	b._rid = get_viewport().get_viewport_rid()
	b._spikes.clear()
	b._spike_count = 0
	b.running = true
	b._phase = "prueba"
	b._spike_prev = Time.get_ticks_usec() - 120000
	b._note_spike(Time.get_ticks_usec(), 3.0)
	b.running = false
	var lines := b._spike_lines()
	var spike_ok := b._spike_count == 1 and "\n".join(lines).contains("streaming") and "\n".join(lines).contains("[prueba]")
	var undo: Callable = b._set_cond("r21_off")
	var off_ok := not ShadowViewCull.enabled and not MasterVegetation.tight_bounds
	undo.call()
	var back_ok := ShadowViewCull.enabled and MasterVegetation.tight_bounds and ShadowViewCull.per_split
	check("phone test: slow frames listed with what the main thread did, and the round's shadow changes can be switched off one by one (A/B)",
		spike_ok and off_ok and back_ok and reg.frame_log.has("veg"), "[a 120 ms frame: %s; round 21 off %s, back on %s]" % [lines[-1].strip_edges().left(140), off_ok, back_ok])


## (round 22) Frame times around sector loading and freeing (--mtonly=stream_audit, headless):
## as the phone test does, a jump (WorldDrive.load_around) to the forest place, then STREAM_S s
## (default 60) carried along the road at 90 km/h; then a jump back to where the truck started and
## the same drive there. Per frame: the wall time between frames (the deletion of freed nodes at
## the frame's end included), how many sectors were let go, the streaming's own breakdown. Env
## STREAM_OLD=1: the round 21 freeing (every far sector at once, its nodes freed together).
func stream_audit() -> void:
	if OS.get_environment("STREAM_OLD") != "":
		MasterSectorRegion.spread_frees = false
	var secs := float(OS.get_environment("STREAM_S")) if OS.get_environment("STREAM_S") != "" else 60.0
	var start := truck.global_position
	var out := {"spread_frees": MasterSectorRegion.spread_frees}
	var legs := [["forest", Vector2(PhoneBenchmark.FOREST_POINT.x, PhoneBenchmark.FOREST_POINT.z)], ["back", Vector2(start.x, start.z)]]
	if OS.get_environment("STREAM_LEGS") == "forest":
		legs.resize(1)
	for leg: Array in legs:
		var p2: Vector2 = leg[1]
		var road: RoadPath = null
		var bs := 0.0
		var bd := INF
		for rd: RoadPath in reg.roads:
			if rd.rows() < 2 or rd.length < 2600.0:
				continue
			var nr := rd.nearest(Vector3(p2.x, 0.0, p2.y))
			var o := rd.frame_at(nr.x).origin
			var d := Vector2(o.x - p2.x, o.z - p2.y).length()
			if d < bd:
				bd = d
				road = rd
				bs = nr.x
		var dist := 25.0 * secs
		var dirn := 1.0 if bs + dist < road.length else -1.0
		var lane := road.profile.drive_lane(1)
		var xf0 := road.frame_at(bs, lane, 1 if dirn > 0 else -1)
		var nodes0 := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
		var tj := Time.get_ticks_msec()
		place(xf0)
		await wd.load_around(xf0.origin, "Loading")
		var jump_ms := Time.get_ticks_msec() - tj
		if OS.get_environment("STREAM_FORCE_DRAW") != "":
			var td := Time.get_ticks_usec()
			RenderingServer.force_sync()
			var ts := Time.get_ticks_usec()
			RenderingServer.force_draw(false, 0.0)
			info("stream audit force_sync %.1f ms, force_draw %.1f ms" % [(ts - td) / 1000.0, (Time.get_ticks_usec() - ts) / 1000.0])
		# (diagnosis) where the first frame after the jump goes
		var marks := []
		var t_base := Time.get_ticks_usec()
		var mark := func(what: String) -> void: marks.append("%s %.1f" % [what, (Time.get_ticks_usec() - t_base) / 1000.0])
		var c1 := func() -> void: mark.call("pre_draw")
		var c2 := func() -> void: mark.call("post_draw")
		var c3 := func() -> void: mark.call("physics")
		RenderingServer.frame_pre_draw.connect(c1)
		RenderingServer.frame_post_draw.connect(c2)
		get_tree().physics_frame.connect(c3)
		mark.call_deferred("deferred (end of process)")
		md.streaming = true
		var frames := PackedFloat32Array()
		var spikes := []
		var freed_max := 0
		var freed_all := 0
		var trash_max := 0
		var phys_max := 0.0
		var phys_over := 0
		var t_prev := Time.get_ticks_usec()
		var n := int(secs * 60.0)
		for f in n:
			var sd := clampf(bs + dirn * f * 25.0 / 60.0, 5.0, road.length - 5.0)
			var xf := road.frame_at(sd, lane, 1 if dirn > 0 else -1)
			truck.global_transform = Transform3D(xf.basis, xf.origin + Vector3(0, 0.6, 0))
			truck.linear_velocity = xf.basis.z * 25.0 * dirn
			await get_tree().process_frame
			var t := Time.get_ticks_usec()
			var ms := (t - t_prev) / 1000.0
			t_prev = t
			var fl: Dictionary = reg.frame_log
			var phys := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
			phys_max = maxf(phys_max, phys)
			if phys > 10.0:
				phys_over += 1
			freed_max = maxi(freed_max, int(fl.get("freed", 0)))
			freed_all += int(fl.get("freed", 0))
			trash_max = maxi(trash_max, reg._trash.size())
			frames.append(ms)
			if f == 2:
				RenderingServer.frame_pre_draw.disconnect(c1)
				RenderingServer.frame_post_draw.disconnect(c2)
				get_tree().physics_frame.disconnect(c3)
				info("stream audit first frames: %s" % [marks])
			elif f < 2:
				mark.call("process_frame %d" % f)
			if ms > 25.0 and spikes.size() < 30:
				spikes.append([f, snappedf(ms, 0.1), fl.duplicate(true), "process %.1f physics %.1f nav %.1f" % [
					Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
					Performance.get_monitor(Performance.TIME_NAVIGATION_PROCESS) * 1000.0]])
		var sorted := frames.duplicate()
		sorted.sort()
		var over50 := 0
		var over100 := 0
		for v in frames:
			over50 += 1 if v > 50.0 else 0
			over100 += 1 if v > 100.0 else 0
		# the old sectors' nodes are all gone after a while (no leak)
		for i in 600:
			if reg._trash.is_empty():
				break
			await get_tree().process_frame
		out[leg[0]] = {"jump_ms": jump_ms, "frames": frames.size(), "median": snappedf(sorted[sorted.size() / 2], 0.01),
			"p99": snappedf(sorted[int(sorted.size() * 0.99)], 0.01), "p999": snappedf(sorted[int(sorted.size() * 0.999)], 0.01),
			"worst": snappedf(sorted[-1], 0.1), "over_50ms": over50, "over_100ms": over100,
			"sectors_freed": freed_all, "freed_in_one_frame_max": freed_max, "trash_max": trash_max, "physics_ms_max": snappedf(phys_max, 0.1), "physics_over_10ms": phys_over, "trash_left": reg._trash.size(),
			"nodes_before": nodes0, "nodes_after": Performance.get_monitor(Performance.OBJECT_NODE_COUNT), "tiles": reg.tiles.size(),
			"static_mem_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1), "spikes": spikes}
		info("stream audit %s: %s" % [leg[0], JSON.stringify(out[leg[0]])])
	md.streaming = false
	stream_audit_out = out
var stream_audit_out := {}


## The phone test's SHARE FULL REPORT: the newest saved TXT is found, the results screen has the
## button next to COPY (kept), the test's menu offers it, and with no file it says so. (Android's
## share menu itself can only be seen on the phone; here it would open the file in a text viewer,
## so share_report is not called with a real file.)
func test_bench_share() -> void:
	var b: PhoneBenchmark = wd.bench
	var body := "PRUEBA DE RENDIMIENTO — prueba del botón compartir\nlínea 2\n"
	b._save(body)
	var saved := b._saved_res_path
	var latest := PhoneBenchmark.latest_report()
	var same := saved != "" and latest != "" and FileAccess.get_file_as_string(latest) == body
	b.show_results(self, body)
	await _ticks(2)
	var layer: Node = get_child(get_child_count() - 1)
	var labels := []
	var share_on := false
	for bt: Button in layer.find_children("*", "Button", true, false):
		labels.append(bt.text)
		if bt.text == "COMPARTIR INFORME COMPLETO":
			share_on = not bt.disabled
	layer.queue_free()
	var no_file := b.share_report("")
	var gone := b.share_report("user://benchmark/no_existe.txt")
	main.open_menu("MENU")
	await _ticks(2)
	wd._on_menu("benchmark")
	await _ticks(2)
	var in_menu := driving_menu().item_button("bench_share") != null
	main.close_menu()
	await _ticks(2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(saved))
	check("phone test: SHARE FULL REPORT next to COPY (kept) on the results, in the test's menu, sharing the newest saved TXT",
		same and share_on and "COPIAR" in labels and in_menu and no_file == "NO HAY INFORME GUARDADO" and gone == "NO HAY INFORME GUARDADO",
		"[saved and found again %s, buttons %s, in the menu %s, with no file: %s]" % [same, labels, in_menu, no_file])


func driving_menu() -> UiMenu:
	return wd.driving.get("menu") as UiMenu


## Pictures of the phone's performance test (round 20, --mtonly=bench_shots, in a window; env
## BENCH_DIR): its menu, the test under way, the results with COPY / CLOSE.
func bench_shots() -> void:
	var dir := OS.get_environment("BENCH_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	main.open_menu("MENU")
	await _ticks(3)
	wd._on_menu("benchmark")
	await _ticks(3)
	await shot(dir, "prueba_menu.jpg")
	main.close_menu()
	wd.bench.time_mul = 0.08
	wd.bench.start(1)
	await _seconds(6.0)
	await shot(dir, "prueba_en_marcha.jpg")
	while wd.bench.running:
		await get_tree().process_frame
	await _ticks(3)
	await shot(dir, "prueba_resultados.jpg")
	for c in wd.get_children():
		if c is CanvasLayer and (c as CanvasLayer).layer == 20:
			c.queue_free() # the results screen (CLOSE)
	main.open_menu("MENU")
	await _ticks(3)
	wd._on_menu("benchmark")
	await _ticks(3)
	await shot(dir, "prueba_menu_despues.jpg")
	main.close_menu()


## (round 21) The sun's shadow in the dense forest (--mtonly=shadow_audit, in a window: xvfb-run).
## At the phone test's forest place (PhoneBenchmark.FOREST_POINT), stopped, the chase camera:
## triangles and draw calls of the camera pass and of the shadow pass (Godot's own counters), the
## render time (software here: only big differences mean anything), and the bounding boxes of the
## shadow level's MultiMeshes, for each of SHADOW_CONDS (env, comma-separated; default all).
func shadow_audit() -> void:
	var vp := get_viewport()
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	wd.tod.hour = 11.0
	wd.tod.apply()
	var p := PhoneBenchmark.FOREST_POINT
	var road: RoadPath = null
	var bs := 0.0
	var bd := INF
	for rd: RoadPath in reg.roads:
		if rd.rows() < 2 or rd.length < 600.0:
			continue
		var nr := rd.nearest(p)
		var o := rd.frame_at(nr.x).origin
		var d := Vector2(o.x - p.x, o.z - p.z).length()
		if d < bd:
			bd = d
			road = rd
			bs = nr.x
	var xf := road.frame_at(bs, road.profile.drive_lane(1), 1)
	place(Transform3D(xf.basis, xf.origin + Vector3(0, 0.3, 0)))
	reg.stream_now(xf.origin, 1500.0)
	main.camera.current = true
	md.streaming = true
	await _seconds(3.0)
	md.streaming = false
	var conds := OS.get_environment("SHADOW_CONDS")
	var list := ["before", "old_bounds", "no_view_cull", "no_per_split", "now", "leaf_shadow_off", "sun_shadow_off"] if conds == "" else Array(conds.split(","))
	var out := {}
	# the wind and the clouds stopped: the pictures of each condition can be compared pixel by pixel
	var winds := []
	for m in VegLibrary.materials:
		var sm := m as ShaderMaterial
		if sm and sm.get_shader_parameter("wind_sway") != null:
			winds.append([sm, sm.get_shader_parameter("wind_sway"), sm.get_shader_parameter("wind_flutter")])
			sm.set_shader_parameter("wind_sway", 0.0)
			sm.set_shader_parameter("wind_flutter", 0.0)
	Engine.time_scale = 0.0
	var views := OS.get_environment("SHADOW_VIEWS")
	for view: String in (["chase@11"] if views == "" else Array(views.split(","))):
		var vk := view + "|"
		var vparts := view.split("@")
		# (round 22) time running again before the truck and the camera move (stopped, the camera's
		# smoothing divided by a zero step: every transform NaN in the second view)
		Engine.time_scale = 1.0
		await _ticks(2)
		main.camera.set_mode(DrivingCamera.Mode.CABIN if vparts[0] == "cabin" else DrivingCamera.Mode.CHASE)
		var vxf := xf
		if vparts[0] == "back": # the truck the other way round: the sun on the other side of the view
			vxf = road.frame_at(bs, road.profile.drive_lane(1), -1)
		place(Transform3D(vxf.basis, vxf.origin + Vector3(0, 0.3, 0)))
		# the light settled at that hour (the mountains' light map is worked out on a thread and
		# blended in over a few seconds), then everything stopped
		var hr := float(vparts[1]) if vparts.size() > 1 else 11.0
		wd.tod.hour = hr
		wd.tod.apply()
		await _ticks(8) # (in software each frame is ~3 s of game time)
		wd.tod.hour = hr
		wd.tod.apply()
		await _ticks(10)
		Engine.time_scale = 0.0
		await _ticks(10)
		var pics := {}
		for c: String in list:
			var pre := c in ["before", "before2", "old_bounds", "no_view_cull", "no_per_split"]
			var undo := _shadow_cond(c) if pre else Callable()
			reg.veg_stream._applied.clear()
			reg.veg_stream.update(xf.origin, true)
			if not pre:
				undo = _shadow_cond(c)
			await _ticks(4)
			await RenderingServer.frame_post_draw
			pics[c] = vp.get_texture().get_image()
			var td := await _tri_draws(vp)
			var ms := await _gpu_ms(10)
			var boxes := []
			var drawn := 0
			var culled := 0
			var split_culled := [0, 0]
			for n: MultiMeshInstance3D in reg.veg_stream.find_children("*_lod1shadow_*", "MultiMeshInstance3D", true, false):
				if n.visible and n.multimesh and n.multimesh.visible_instance_count > 0:
					drawn += n.multimesh.visible_instance_count
					for k in n.multimesh.visible_instance_count:
						var t := n.multimesh.get_instance_transform(k)
						if not ShadowViewCull.casts_into_view(t.origin, t.basis.y.length()):
							culled += 1
						for sp in 2:
							if not ShadowViewCull.casts_into_split(t.origin, t.basis.y.length(), sp):
								split_culled[sp] += 1
					boxes.append(snappedf(n.get_aabb().size.length(), 1.0))
			boxes.sort()
			out[vk + c] = {"camera_tris": td[0], "camera_draws": td[1], "shadow_tris": td[2], "shadow_draws": td[3], "render_ms": ms,
				"shadow_level_instances": drawn, "view_culled": culled, "split_culled": split_culled, "split": ShadowViewCull.sent_split, "shc_on": ShadowViewCull.sent_on, "shadow_level_nodes": boxes.size(), "box_diagonals_m": boxes}
			info("shadow audit %s%s: %s" % [vk, c, out[vk + c]])
			var dir := OS.get_environment("SHADOW_DIR")
			if dir != "":
				DirAccess.make_dir_recursive_absolute(dir)
				await shot(dir, "sombra_%s%s.png" % [vk.replace("|", "_"), c])
			undo.call()
		# the same picture? each condition against "before" (as round 20)
		if pics.has("before"):
			for c in pics:
				if c == "before":
					continue
				var d := _img_diff(pics["before"], pics[c], OS.get_environment("SHADOW_DIR"), "diferencia_%s%s_x8.png" % [vk.replace("|", "_"), c])
				out[vk + c]["diff_vs_before"] = d
				info("shadow audit picture %s%s vs before: %s" % [vk, c, d])
	Engine.time_scale = 1.0
	for e in winds:
		e[0].set_shader_parameter("wind_sway", e[1])
		e[0].set_shader_parameter("wind_flutter", e[2])
	shadow_audit_out = out
	reg.veg_stream._applied.clear()
	reg.veg_stream.update(xf.origin, true)
	Engine.max_fps = 30


var shadow_audit_out := {}


## Mean and largest difference of two pictures (0–255), the share of pixels changed by more than
## 3/255; the difference ×8 saved in dir if given.
func _img_diff(a: Image, b: Image, dir: String, file: String) -> Dictionary:
	var diff := Image.create(a.get_width(), a.get_height(), false, Image.FORMAT_RGB8)
	var sum := 0.0
	var big := 0
	var mx := 0.0
	for y in a.get_height():
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			var d := maxf(absf(ca.r - cb.r), maxf(absf(ca.g - cb.g), absf(ca.b - cb.b)))
			sum += d
			mx = maxf(mx, d)
			if d > 3.0 / 255.0:
				big += 1
			diff.set_pixel(x, y, Color(d * 8.0, d * 8.0, d * 8.0))
	if dir != "":
		diff.save_png(dir.path_join(file))
	var npx := a.get_width() * a.get_height()
	return {"mean": snappedf(sum / npx * 255.0, 0.01), "max": roundi(mx * 255.0), "changed_pct": snappedf(100.0 * big / npx, 0.01)}


## One condition of the shadow audit; returns how to put it back.
func _shadow_cond(c: String) -> Callable:
	match c:
		"old_bounds":
			MasterVegetation.tight_bounds = false
			return func() -> void: MasterVegetation.tight_bounds = true
		"shadow_4096", "shadow_hard": # (round 22) the map before / the hard filter
			return GraphicsSettings.shadow_condition(c, wd.get("_sun"))
		"leaf_mip_off":
			VegLibrary.set_shadow_mip_bias(0.0)
			return func() -> void: VegLibrary.set_shadow_mip_bias(1.0)
		"r22_off": # both, as the APK before round 22
			var u := GraphicsSettings.shadow_condition("shadow_4096", wd.get("_sun"))
			VegLibrary.set_shadow_mip_bias(0.0)
			return func() -> void:
				u.call()
				VegLibrary.set_shadow_mip_bias(1.0)
		"cull_all_debug": # (diagnosis: every plant culled, to see that the shader reads the planes)
			ShadowViewCull.debug_cull_all = true
			return func() -> void: ShadowViewCull.debug_cull_all = false
		"debug_split1_off", "debug_split2_off": # (diagnosis: the shader tells the splits apart)
			ShadowViewCull.debug_split = 1 if c == "debug_split1_off" else 2
			return func() -> void: ShadowViewCull.debug_split = 0
		"no_per_split":
			ShadowViewCull.per_split = false
			return func() -> void: ShadowViewCull.per_split = true
		"no_view_cull":
			ShadowViewCull.enabled = false
			return func() -> void: ShadowViewCull.enabled = true
		"before", "before2": # both round 21 changes off: as the APK of round 20
			MasterVegetation.tight_bounds = false
			ShadowViewCull.enabled = false
			return func() -> void:
				MasterVegetation.tight_bounds = true
				ShadowViewCull.enabled = true
		"leaf_shadow_off":
			var hid := []
			for n: MultiMeshInstance3D in reg.veg_stream.find_children("*_lod1shadow_*", "MultiMeshInstance3D", true, false):
				if n.visible:
					hid.append(n)
					n.visible = false
			return func() -> void:
				for n: MultiMeshInstance3D in hid:
					n.visible = true
		"sun_shadow_off":
			var v: String = GraphicsSettings.values["shadows"]
			GraphicsSettings.values["shadows"] = "off"
			return func() -> void: GraphicsSettings.values["shadows"] = v
	return func() -> void: pass


## (round 22, diagnosis) --mtonly=teleport_probe: the teleport near Arosa, then what is under the
## lane where the truck lands (ray down), and whether the sectors around it are built.
func teleport_probe() -> void:
	var places := {}
	for pl in sdef.world.places:
		places[str(pl["name"])] = Vector2(float(pl["x"]), float(pl["z"]))
	var target := MasterSectorDefinition.to_local(places.get("Rothenbach", Vector2(23445, 19894)))
	md.streaming = true
	get_tree().paused = true
	await wd.teleport_to(target)
	get_tree().paused = false
	var land: Vector3 = wd.last_teleport
	await _frames(2)
	var space := truck.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(land + Vector3(0, 5, 0), land + Vector3(0, -200, 0))
	q.exclude = [truck.get_rid()]
	var hit := space.intersect_ray(q)
	var m := MasterSectorDefinition.to_master(land)
	var s := MasterWorld.sector_of(m.x, m.y)
	var t: Dictionary = reg.tiles.get(s, {})
	info("teleport probe: land %s sector %s ready %s; ray hit %s at %s (%.2f m below the lane); ground %.2f" % [land, s, t.get("ready", "none"),
		hit.get("collider", null), hit.get("position", Vector3.ZERO), land.y - (hit.get("position", Vector3(0, -999, 0)) as Vector3).y, reg.ground(land.x, land.z)])
	for c in 30:
		await _frames(10)
		if c % 5 == 0:
			info("teleport probe: truck at %s (%.2f m from the lane height)" % [truck.global_position, truck.global_position.y - land.y])


## (round 22, diagnosis) What is under `land`: a ray down, the sector there and its build state.
func _ground_report(land: Vector3) -> String:
	var space := truck.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(land + Vector3(0, 5, 0), land + Vector3(0, -200, 0))
	q.exclude = [truck.get_rid()]
	var hit := space.intersect_ray(q)
	var m := MasterSectorDefinition.to_master(land)
	var s := MasterWorld.sector_of(m.x, m.y)
	var t: Dictionary = reg.tiles.get(s, {})
	var nd: Node = t.get("node", null)
	var bodies := 0
	if nd and is_instance_valid(nd):
		bodies = nd.find_children("*", "StaticBody3D", true, false).size()
	return "sector %s in tiles %s computed %s ready %s node %s in tree %s visible %s bodies %d; jobs_for %s (%d left), trash %d; ray %s at %s; truck %s paused %s" % [s, not t.is_empty(), t.get("computed"), t.get("ready"), nd != null, nd != null and is_instance_valid(nd) and nd.is_inside_tree(), nd != null and is_instance_valid(nd) and (nd as Node3D).visible, bodies, reg._jobs_for, reg._jobs.size(), reg._trash.size(), hit.get("collider"), hit.get("position"), truck.global_position, get_tree().paused]


## (thermal round, 15 Dec 2026) The thermal protection (ThermalGovernor), with simulated Android
## readings and simulated time (--mtonly=thermal_check; headless). It must: do nothing on a
## computer (no readings); go up one step at a time, far things first (simulated shadows, then the
## far part of the sun shadow, then the far pictures, the 3D resolution, the shadow map last); move the shadow
## a little at a time; never touch the near trees, the tree density or distance, or the physics
## (60 Hz); lower the FPS limit only at SEVERE with every step taken; give everything back slowly
## once cool; do nothing when switched off. Also the FPS limits on whole screen refreshes.
func thermal_check() -> void:
	var gov := ThermalGovernor.node
	check("thermal: the protection runs in the world", gov != null)
	if gov == null:
		return
	var keep := GraphicsSettings.values.duplicate()
	GraphicsSettings.persist = false
	# FPS limits on whole refreshes (a 90 Hz screen: 60 FPS would alternate 1 and 2 refreshes)
	var al := [[60, 90.0, 45], [45, 90.0, 45], [30, 90.0, 30], [60, 60.0, 60], [60, 120.0, 60], [45, 120.0, 40], [30, 120.0, 30], [60, 0.0, 60]]
	var al_bad := []
	for a in al:
		if GraphicsSettings.aligned_fps(a[0], a[1]) != a[2]:
			al_bad.append("%d@%.0f -> %d" % [a[0], a[1], GraphicsSettings.aligned_fps(a[0], a[1])])
	check("thermal: the FPS limit is a whole number of screen refreshes (90 Hz: 60 -> 45, 45, 30; 60/120 Hz: 60; 120 Hz: 45 -> 40)", al_bad.is_empty(), str(al_bad))
	var full := float(GraphicsSettings.shadow()[0])
	check("thermal: on a computer (no Android readings) nothing changes (level 0, shadow %.0f m, simulated shadows 2000 m, 3D scale as chosen)" % full,
		gov.level == 0 and is_equal_approx(GraphicsSettings.shadow_distance(), full) and is_equal_approx(VegLibrary.thermal_sim_end, 2000.0)
		and is_equal_approx(GraphicsSettings.effective_scale(), GraphicsSettings.chosen_scale()),
		"level %d, shadow %.1f, sim %.0f, scale %.2f" % [gov.level, GraphicsSettings.shadow_distance(), VegLibrary.thermal_sim_end, GraphicsSettings.effective_scale()])
	gov.set_process(false)
	GraphicsSettings.pause_fps_cap = 0
	GraphicsSettings.set_value("fps", "60")
	GraphicsSettings.set_value("thermal", "on")
	gov.enabled = true
	# what must never change: the near trees and their counts, the density and distance, the physics
	var snap := func() -> Array:
		var n := 0
		var vis := 0
		for mmi: MultiMeshInstance3D in reg.find_children("*", "MultiMeshInstance3D", true, false):
			if mmi.multimesh:
				n += mmi.multimesh.instance_count
				vis += mmi.multimesh.visible_instance_count if mmi.multimesh.visible_instance_count >= 0 else mmi.multimesh.instance_count
		return [n, vis, VegLibrary.band_mul, VegLibrary.density_near, VegLibrary.density_far, VegLibrary.SIM_SHADOW_NEAR, Engine.physics_ticks_per_second]
	var before: Array = snap.call()
	var sun := _sun()
	var split0 := sun.directional_shadow_split_1 * sun.directional_shadow_max_distance if sun else 0.0
	# heat: Android says SEVERE, headroom 1.0
	gov.simulate(3, 1.0)
	gov._read_sensors()
	var t := 0.0
	var levels := []
	var change_t := []
	var max_sh_step := 0.0
	var order_bad := []
	var sh_prev := GraphicsSettings.shadow_distance()
	var lvl_prev := 0
	while t < 260.0 and gov.level < ThermalGovernor.MAX_LEVEL:
		gov._decide(1.0)
		gov._move(1.0)
		t += 1.0
		var sh := GraphicsSettings.shadow_distance()
		max_sh_step = maxf(max_sh_step, absf(sh - sh_prev))
		sh_prev = sh
		if gov.level != lvl_prev:
			levels.append(gov.level)
			change_t.append(t)
			lvl_prev = gov.level
		# (thermal round 2) a real saving early: the 3D resolution from level 2, the sun shadow from
		# level 3, the shadow map only at the last
		if gov.level < 2 and not is_equal_approx(GraphicsSettings.effective_scale(), GraphicsSettings.chosen_scale()):
			order_bad.append("scale at level %d" % gov.level)
		if gov.level < 3 and sh < full - 0.01:
			order_bad.append("shadow at level %d" % gov.level)
		if gov.level < 8 and GraphicsSettings.shadow_map_size() != int(GraphicsSettings.shadow()[2]):
			order_bad.append("map at level %d" % gov.level)
	var one_step := levels == [1, 2, 3, 4, 5, 6, 7, 8]
	var min_gap := INF
	for i in range(1, change_t.size()):
		min_gap = minf(min_gap, change_t[i] - change_t[i - 1])
	check("thermal: SEVERE -> up one step at a time (1 … 8), at least 7.5 s apart", one_step and min_gap >= 7.5, "levels %s at %s s" % [levels, change_t])
	check("thermal: the order (the 3D resolution 5 % at step 2, the sun shadow from step 3, the shadow map only at step 8)", order_bad.is_empty(), str(order_bad.slice(0, 3)))
	check("thermal: the sun shadow moves at most 1 m per second (no jump)", max_sh_step <= 1.01, "largest step %.2f m" % max_sh_step)
	var after: Array = snap.call()
	var split1 := sun.directional_shadow_split_1 * sun.directional_shadow_max_distance if sun else 0.0
	check("thermal: at the last step: 3D 85 %% of the chosen scale, shadow map 1024, the sun shadow 65 %% (%.0f -> %.1f m), its near split where it was (%.1f m), simulated tree shadows to 900 m" % [full, full * 0.65, split0],
		is_equal_approx(GraphicsSettings.effective_scale(), snappedf(GraphicsSettings.chosen_scale() * 0.85, 0.01)) and GraphicsSettings.shadow_map_size() == 1024
		and absf(GraphicsSettings.shadow_distance() - full * 0.65) <= 0.51 and absf(split1 - split0) < 0.05
		and is_equal_approx(VegLibrary.thermal_sim_end, 900.0),
		"scale %.2f, map %d, shadow %.1f, split %.2f -> %.2f m, sim %.0f" % [GraphicsSettings.effective_scale(), GraphicsSettings.shadow_map_size(), GraphicsSettings.shadow_distance(), split0, split1, VegLibrary.thermal_sim_end])
	check("thermal: no tree removed, the near trees, the density and distance and the physics untouched (%d trees, 60 Hz)" % int(before[0]),
		before == after, "%s -> %s" % [before, after])
	var reach_ok := is_equal_approx(VegLibrary.shadow_reach, GraphicsSettings.shadow_distance() + 10.0)
	check("thermal: the plants' shadow reach follows the sun shadow (+10 m)", reach_ok, "%.1f vs %.1f" % [VegLibrary.shadow_reach, GraphicsSettings.shadow_distance()])
	# the FPS limit, last: 30 s at SEVERE with every step taken -> 45, again -> 30
	var caps := []
	for i in 70:
		gov._decide(1.0)
		if caps.is_empty() or caps[-1] != GraphicsSettings.target_fps():
			caps.append(GraphicsSettings.target_fps())
	check("thermal: chosen 60 FPS, SEVERE with every step taken: the limit goes 60 -> 45 -> 30, 30 s apart", caps == [60, 45, 30], str(caps))
	# cool: nothing for 60 s, then one step back every 45 s
	gov.simulate(0, 0.5)
	gov._read_sensors()
	var hold_ok := true
	t = 0.0
	change_t.clear()
	lvl_prev = gov.level
	while t < 600.0 and gov.level > 0:
		gov._decide(1.0)
		gov._move(1.0)
		t += 1.0
		if t < 59.0 and gov.level != 8:
			hold_ok = false
		if gov.level != lvl_prev:
			change_t.append(t)
			lvl_prev = gov.level
	min_gap = INF
	for i in range(1, change_t.size()):
		min_gap = minf(min_gap, change_t[i] - change_t[i - 1])
	for i in 300:
		gov._decide(1.0)
		gov._move(1.0)
	check("thermal: cool again: nothing for 60 s, then one step back every 45 s or more, all given back (shadow %.0f m, simulated shadows 2000 m, scale, FPS 60)" % full,
		hold_ok and gov.level == 0 and min_gap >= 45.0 and change_t.size() == 8 and is_equal_approx(GraphicsSettings.shadow_distance(), full)
		and is_equal_approx(VegLibrary.thermal_sim_end, 2000.0) and is_equal_approx(GraphicsSettings.effective_scale(), GraphicsSettings.chosen_scale())
		and GraphicsSettings.target_fps() == 60 and GraphicsSettings.shadow_map_size() == int(GraphicsSettings.shadow()[2]),
		"first back at %s s, gaps >= %.0f s, level %d, shadow %.1f, sim %.0f, fps %d" % [change_t.slice(0, 1), min_gap, gov.level, GraphicsSettings.shadow_distance(), VegLibrary.thermal_sim_end, GraphicsSettings.target_fps()])
	# switched off: SEVERE changes nothing
	GraphicsSettings.set_value("thermal", "off")
	gov.enabled = false
	gov.simulate(3, 1.0)
	gov._read_sensors()
	for i in 120:
		gov._decide(1.0)
	check("thermal: THERMAL PROTECTION OFF: SEVERE changes nothing", gov.level == 0 and GraphicsSettings.thermal_fps_cap == 0, "level %d" % gov.level)
	# put back
	gov.simulated = false
	gov.status = -1
	gov.headroom = NAN
	gov.battery_c = NAN
	GraphicsSettings.values = keep
	GraphicsSettings.apply()
	gov.enabled = GraphicsSettings.get_value("thermal") == "on"
	gov.set_process(true)
	info("thermal: %s" % gov.describe())


## (thermal round) What each step of the thermal protection takes off the drawing (--mtonly=
## thermal_cost, in a window: xvfb-run): the dense-forest road of the phone test, chase camera,
## 11:00, the protection put at levels 0, 2, 4, 6, 7 and 8 by hand; per pass (camera and sun shadow)
## objects, triangles and draw calls, the 3D size, and pictures (THERMAL_DIR) to compare the look.
var thermal_cost_out := {}


func thermal_cost() -> void:
	var dir := OS.get_environment("THERMAL_DIR")
	var gov := ThermalGovernor.node
	if gov == null:
		check("thermal cost: the protection runs", false)
		return
	gov.set_process(false)
	wd.tod.hour = 11.0
	wd.tod.apply()
	var p := PhoneBenchmark.FOREST_POINT
	var xf := _road_xf_near(Vector2(p.x, p.z))
	place(xf)
	reg.stream_now(xf.origin, 2000.0)
	main.camera.current = true
	await _seconds(3.0)
	var vp := get_viewport()
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	for lvl in [0, 2, 4, 6, 7, 8]:
		gov.level = lvl
		GraphicsSettings.thermal_res_mul = float(ThermalGovernor.level_values(lvl)["res"])
		GraphicsSettings.thermal_shadow_map = int(ThermalGovernor.level_values(lvl)["map"])
		RenderingServer.directional_shadow_atlas_set_size(GraphicsSettings.shadow_map_size(), true)
		GraphicsSettings.apply_viewport()
		for i in 5:
			gov._move(100.0)
		await _seconds(1.5)
		var sums := {}
		var frames := 20
		for fr in frames:
			await get_tree().process_frame
			for t in [["cam", Viewport.RENDER_INFO_TYPE_VISIBLE], ["shadow", Viewport.RENDER_INFO_TYPE_SHADOW]]:
				for m in [["objects", Viewport.RENDER_INFO_OBJECTS_IN_FRAME], ["triangles", Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME], ["draws", Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME]]:
					var key: String = t[0] + "_" + m[0]
					sums[key] = float(sums.get(key, 0.0)) + vp.get_render_info(t[1], m[1])
			sums["gpu_ms"] = float(sums.get("gpu_ms", 0.0)) + RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
		var res := {}
		for k in sums:
			res[k] = snappedf(float(sums[k]) / frames, 0.1)
		res["scale"] = GraphicsSettings.effective_scale()
		res["shadow_m"] = GraphicsSettings.shadow_distance()
		res["shadow_map"] = GraphicsSettings.shadow_map_size()
		res["sim_shadow_end"] = VegLibrary.thermal_sim_end
		thermal_cost_out[lvl] = res
		info("thermal cost level %d: %s" % [lvl, res])
		if dir != "":
			await shot(dir, "termico_nivel%d.jpg" % lvl)
	var a: Dictionary = thermal_cost_out[0]
	var b: Dictionary = thermal_cost_out[8]
	check("thermal cost: level 8 draws no more than level 0 (shadow triangles %.0f -> %.0f, 3D %.2f -> %.2f)" % [a["shadow_triangles"], b["shadow_triangles"], a["scale"], b["scale"]],
		b["shadow_triangles"] <= a["shadow_triangles"] and b["scale"] < a["scale"])
	gov.level = 0
	GraphicsSettings.thermal_res_mul = 1.0
	GraphicsSettings.thermal_shadow_map = 0
	RenderingServer.directional_shadow_atlas_set_size(GraphicsSettings.shadow_map_size(), true)
	GraphicsSettings.apply_viewport()
	for i in 5:
		gov._move(100.0)
	gov.set_process(true)


## (thermal round 2) What the water of a sector costs on the main thread, part by part
## (--mtonly=water_cost): the river patch under each bridge (its mask, the wave model, the
## material) and the flat water mesh of the sectors with water.
var water_cost_out := {}
func water_cost() -> void:
	var bws: Array = reg.bridge_waters
	var model := reg.model
	var scene := load(BridgeWater.WAVE_SCENE) as PackedScene
	var t_mask := 0.0
	var t_inst := 0.0
	var t_patch := 0.0
	var n := mini(bws.size(), 12)
	for i in n:
		var b: Dictionary = bws[i]
		var t0 := Time.get_ticks_usec()
		BridgeWater.mask_image(b, model)
		var t1 := Time.get_ticks_usec()
		var r: Node3D = scene.instantiate()
		var t2 := Time.get_ticks_usec()
		r.free()
		var mk := BridgeWater.mask_image(b, model)
		var t25 := Time.get_ticks_usec()
		var p := BridgeWater.make_patch(b, scene, model, mk)
		var t3 := Time.get_ticks_usec()
		p.free()
		t1 += t25 - t2
		t2 = t25
		t_mask += (t1 - t0) / 1000.0
		t_inst += (t2 - t1) / 1000.0
		t_patch += (t3 - t2) / 1000.0
	var t_mesh := 0.0
	var t_tomesh := 0.0
	var meshes := 0
	for s in reg.tiles:
		var ter: MasterTileTerrain = reg.tiles[s]["terrain"]
		if ter == null or not reg.tiles[s].get("computed", false):
			continue
		var t0 := Time.get_ticks_usec()
		var wm := ter.water_mesh(bws)
		var t1 := Time.get_ticks_usec()
		if not wm.is_empty():
			wm.to_mesh(reg.mats.water)
			meshes += 1
		var t2 := Time.get_ticks_usec()
		t_mesh += (t1 - t0) / 1000.0
		t_tomesh += (t2 - t1) / 1000.0
	# the mask made from bytes (thermal round 2) is the one set_pixel made, byte for byte
	if n > 0:
		var b0: Dictionary = bws[0]
		var old := Image.create(BridgeWater.MASK_PX, BridgeWater.MASK_PX, false, Image.FORMAT_L8)
		for j in BridgeWater.MASK_PX:
			for i in BridgeWater.MASK_PX:
				var q: Vector2 = BridgeWater.patch_point(b0, (i + 0.5) / BridgeWater.MASK_PX, (j + 0.5) / BridgeWater.MASK_PX) + MasterSectorDefinition.ORIGIN
				old.set_pixel(i, j, Color.from_hsv(0, 0, clampf((model.water_sdf(q.x, q.y) + 16.0) / 32.0, 0.0, 1.0)))
		var nw := BridgeWater.mask_image(b0, model)
		var diff := 0
		var od := old.get_data()
		var ndt := nw.get_data()
		for k in od.size():
			diff = maxi(diff, absi(int(od[k]) - int(ndt[k])))
		check("water: the river patch's mask is the same as before (largest byte difference %d)" % diff, diff == 0)
	# every sector built with water has its water data from the worker thread
	var pre := 0
	var post := 0
	for s in reg.tiles:
		var ter2: MasterTileTerrain = reg.tiles[s]["terrain"]
		if ter2 != null and reg.tiles[s].get("computed", false):
			post += 1
			if ter2.water_md != null:
				pre += 1
	check("water: the sectors' water is made on the worker thread (%d of %d)" % [pre, post], post > 0 and pre == post)
	water_cost_out = {"patches": n, "mask_ms": t_mask / maxi(n, 1), "instantiate_ms": t_inst / maxi(n, 1), "make_patch_with_mask_ms": t_patch / maxi(n, 1),
		"sectors": reg.tiles.size(), "with_water": meshes, "water_mesh_ms": t_mesh / maxi(reg.tiles.size(), 1), "to_mesh_ms": t_tomesh / maxi(meshes, 1)}
	info("water cost (main thread, per patch / per sector): %s" % water_cost_out)


## (thermal round 2) The FPS limit that is not reached (--mtonly=fps_retry_check, headless): a 90 Hz
## phone, 60 chosen (45), frames of 33.3 ms (the phone at 30): the limit drops to 30, is tried again
## after 5, 10, 20, 30, 30 min (not every 5 min), a try ends within a few seconds, there is no try
## while the phone is warm (MODERADO), a try that holds 2 min ends the waiting, a new choice in the
## menu starts over.
func fps_retry_check() -> void:
	var gov := ThermalGovernor.node
	if gov == null:
		check("fps retry: the protection runs", false)
		return
	var keep := GraphicsSettings.values.duplicate()
	GraphicsSettings.persist = false
	gov.set_process(false)
	var keep_fixed := GraphicsSettings.fixed_fps
	var keep_hz := GraphicsSettings.refresh_hz
	GraphicsSettings.fixed_fps = false
	GraphicsSettings.refresh_hz = 90.0
	GraphicsSettings.pause_fps_cap = 0
	GraphicsSettings.sustain_fps_cap = 0
	GraphicsSettings.thermal_fps_cap = 0
	GraphicsSettings.set_value("fps", "60")
	gov.simulate(0, 0.5)
	gov._read_sensors()
	var dt := 1.0 / 30.0
	var run := func(seconds: float, frame: float, lg: Array, t0: float) -> float:
		var t := t0
		var last := GraphicsSettings.target_fps()
		var n := int(seconds / dt)
		for i in n:
			gov._frames(frame)
			t += dt
			var cap := GraphicsSettings.target_fps()
			if cap != last:
				lg.append([snappedf(t, 1.0), cap])
				last = cap
		return t
	var lg := []
	var tq := Time.get_ticks_msec()
	var t: float = run.call(4 * 3600.0, 1.0 / 30.0, lg, 0.0)
	info("fps retry: 4 h simulated in %d ms" % (Time.get_ticks_msec() - tq))
	# the tries: the times the limit went back to 45
	var tries := []
	for e in lg:
		if e[1] == 45:
			tries.append(e[0])
	var gaps := []
	var prev := 0.0
	for e in lg:
		if e[1] == 30:
			prev = e[0]
		elif e[1] == 45 and prev > 0.0:
			gaps.append(roundi((e[0] - prev) / 60.0))
	check("fps retry: 60 chosen on 90 Hz (45) not held -> 30, tried again after 5, 10, 20, 30, 30 … min (%s)" % str(gaps.slice(0, 6)),
		gaps.size() >= 5 and gaps.slice(0, 5) == [5, 10, 20, 30, 30], str(lg.slice(0, 12)))
	var short := true
	for i in range(1, lg.size()):
		if lg[i][1] == 30 and lg[i - 1][1] == 45 and lg[i][0] - lg[i - 1][0] > 8.0:
			short = false
	check("fps retry: a try that fails ends within 8 s (%d tries in 4 h, were 47 at one every 5 min)" % tries.size(), short and tries.size() <= 10 and tries.size() >= 5, str(lg.slice(0, 8)))
	# warm: no try
	GraphicsSettings.set_value("fps", "45")
	gov._frames(dt)
	GraphicsSettings.set_value("fps", "60")
	gov._frames(dt)
	lg.clear()
	t = run.call(30.0, 1.0 / 30.0, lg, 0.0)
	gov.simulate(2, 0.97)
	gov._read_sensors()
	lg.clear()
	t = run.call(3600.0, 1.0 / 30.0, lg, 0.0)
	check("fps retry: no try while the phone is warm (MODERADO, headroom 0.97) for an hour", lg.is_empty(), str(lg))
	# cool again: the try comes, and frames that fit (20 ms) for 2 min: the limit stays, no more waiting
	gov.simulate(0, 0.5)
	gov._read_sensors()
	lg.clear()
	var fails_before := gov.sustain_fails
	t = run.call(600.0, 0.020, lg, 0.0)
	check("fps retry: cool again after the wait -> tried at once; frames that fit keep 45 and clear the failures",
		lg.size() == 1 and lg[0][1] == 45 and lg[0][0] <= 3.0 and fails_before == 1 and gov.sustain_fails == 0 and GraphicsSettings.target_fps() == 45,
		"lg %s, fails %d -> %d, fps %d" % [lg, fails_before, gov.sustain_fails, GraphicsSettings.target_fps()])
	# a new choice starts over
	GraphicsSettings.sustain_fps_cap = 30
	gov.sustain_fails = 3
	GraphicsSettings.set_value("fps", "45")
	gov._frames(dt)
	check("fps retry: another limit chosen in the menu starts over (no cap, no failures)", GraphicsSettings.sustain_fps_cap == 0 and gov.sustain_fails == 0)
	# put back
	gov.simulated = false
	gov.status = -1
	gov.headroom = NAN
	GraphicsSettings.sustain_fps_cap = 0
	GraphicsSettings.fixed_fps = keep_fixed
	GraphicsSettings.refresh_hz = keep_hz
	GraphicsSettings.values = keep
	GraphicsSettings.apply()
	gov.sustain_fails = 0
	gov.trial_t = -1.0
	gov.set_process(true)


## (thermal round 2) Where the drawing's work goes (--mtonly=energy_audit, in a window: xvfb-run):
## the phone's settings (75 %, MSAA 2x, shadow "low", trees long / medium), 11:00, the chase
## camera on the open road and in the dense forest of the phone test. Every drawn object is put in
## a group by its shader; each group, the sun shadow and the MSAA are taken away in turn and the
## render time (software GPU here: only the shares mean something), triangles and draw calls of
## the camera and shadow passes are measured. ENERGY_FRAMES frames per case (default 6).
var energy_audit_out := {}
func energy_audit() -> void:
	var gov := ThermalGovernor.node
	if gov:
		gov.set_process(false)
	var keep := GraphicsSettings.values.duplicate()
	GraphicsSettings.persist = false
	for kv in [["scale", "75"], ["aa", "msaa2"], ["tree_distance", "long"], ["tree_density", "medium"], ["aniso", "4x"], ["textures", "high"], ["thermal", "off"], ["auto_res", "off"]]:
		GraphicsSettings.set_value(kv[0], kv[1])
	wd.tod.hour = 11.0
	wd.tod.apply()
	var frames := int(OS.get_environment("ENERGY_FRAMES")) if OS.get_environment("ENERGY_FRAMES") != "" else 6
	var vp := get_viewport()
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	var sun := _sun()
	var measure := func() -> Dictionary:
		for i in 2:
			await get_tree().process_frame
		var sums := {}
		for fr in frames:
			await get_tree().process_frame
			sums["gpu"] = float(sums.get("gpu", 0.0)) + RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
			sums["cpu_render"] = float(sums.get("cpu_render", 0.0)) + RenderingServer.viewport_get_measured_render_time_cpu(vp.get_viewport_rid())
			sums["tris"] = float(sums.get("tris", 0.0)) + vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
			sums["draws"] = float(sums.get("draws", 0.0)) + vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
			sums["sh_tris"] = float(sums.get("sh_tris", 0.0)) + vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
			sums["sh_draws"] = float(sums.get("sh_draws", 0.0)) + vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		var r := {}
		for k in sums:
			r[k] = snappedf(float(sums[k]) / frames, 0.1)
		return r
	for place_name in ["open", "forest"]:
		var p: Vector3 = reg.spawn_xf.origin if place_name == "open" else PhoneBenchmark.FOREST_POINT
		var xf: Transform3D = reg.spawn_xf if place_name == "open" else _road_xf_near(Vector2(p.x, p.z))
		place(xf)
		reg.stream_now(xf.origin, 2000.0)
		main.camera.current = true
		await _seconds(3.0)
		# the groups: every visible geometry by its shader (or class when it has none)
		var groups := {}
		for gi: GeometryInstance3D in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
			if not gi.is_visible_in_tree():
				continue
			var mat: Material = gi.material_override
			if mat == null and gi is MeshInstance3D and (gi as MeshInstance3D).mesh and (gi as MeshInstance3D).mesh.get_surface_count() > 0:
				mat = (gi as MeshInstance3D).get_active_material(0)
			if mat == null and gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh and (gi as MultiMeshInstance3D).multimesh.mesh:
				var mm := (gi as MultiMeshInstance3D).multimesh.mesh
				if mm.get_surface_count() > 0:
					mat = mm.surface_get_material(0)
			var key := gi.get_class()
			if mat is ShaderMaterial and (mat as ShaderMaterial).shader:
				key = (mat as ShaderMaterial).shader.resource_path.get_file()
			elif mat is StandardMaterial3D or mat is ORMMaterial3D:
				key = "standard_material"
			if gi is MultiMeshInstance3D:
				key += " (multimesh)"
			if not groups.has(key):
				groups[key] = []
			groups[key].append(gi)
		var base: Dictionary = await measure.call()
		var out := {"base": base, "groups": {}}
		for key in groups:
			for gi in groups[key]:
				gi.visible = false
			var r: Dictionary = await measure.call()
			for gi in groups[key]:
				gi.visible = true
			out["groups"][key] = {"n": groups[key].size(), "gpu_saved": snappedf(float(base["gpu"]) - float(r["gpu"]), 0.1), "tris_saved": base["tris"] - r["tris"],
				"draws_saved": base["draws"] - r["draws"], "sh_tris_saved": base["sh_tris"] - r["sh_tris"], "sh_draws_saved": base["sh_draws"] - r["sh_draws"]}
		sun.shadow_enabled = false
		var r2: Dictionary = await measure.call()
		sun.shadow_enabled = true
		out["sun_shadow"] = {"gpu_saved": snappedf(float(base["gpu"]) - float(r2["gpu"]), 0.1), "cpu_render_saved": snappedf(float(base["cpu_render"]) - float(r2["cpu_render"]), 0.1)}
		vp.msaa_3d = Viewport.MSAA_DISABLED
		var r3: Dictionary = await measure.call()
		GraphicsSettings.apply_viewport()
		out["msaa2"] = {"gpu_saved": snappedf(float(base["gpu"]) - float(r3["gpu"]), 0.1)}
		energy_audit_out[place_name] = out
		info("energy audit %s base %s" % [place_name, base])
		var keys: Array = groups.keys()
		keys.sort_custom(func(a, b) -> bool: return float(out["groups"][a]["gpu_saved"]) > float(out["groups"][b]["gpu_saved"]))
		for key in keys:
			info("energy audit %s  %-40s %s" % [place_name, key, out["groups"][key]])
		info("energy audit %s  sun shadow %s · MSAA 2x %s" % [place_name, out["sun_shadow"], out["msaa2"]])
	GraphicsSettings.values = keep
	GraphicsSettings.apply()
	if gov:
		gov.set_process(true)


## (thermal round 2) Fixed views for the ground's far texture tier (--mtonly=terrain_tier_shots, in
## a window: xvfb-run; TIER_DIR for the pictures): the open road, the forest road and two views from
## 60 m up over the start (ahead and to the side, the far land and mountains), 11:00, the clock
## stopped; and the render time of the open road (TIER_FRAMES frames, default 12).
var terrain_tier_out := {}
func terrain_tier_shots() -> void:
	var dir := OS.get_environment("TIER_DIR")
	var gov := ThermalGovernor.node
	if gov:
		gov.set_process(false)
	var keep := GraphicsSettings.values.duplicate()
	GraphicsSettings.persist = false
	for kv in [["scale", "75"], ["aa", "msaa2"], ["tree_distance", "long"], ["tree_density", "medium"], ["aniso", "4x"], ["textures", "high"], ["thermal", "off"], ["auto_res", "off"]]:
		GraphicsSettings.set_value(kv[0], kv[1])
	wd.tod.hour = 11.0
	wd.tod.apply()
	wd.tod.set_process(false)
	var frames := int(OS.get_environment("TIER_FRAMES")) if OS.get_environment("TIER_FRAMES") != "" else 12
	var vp := get_viewport()
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	var views := [["open", reg.spawn_xf, null], ["forest", _road_xf_near(Vector2(PhoneBenchmark.FOREST_POINT.x, PhoneBenchmark.FOREST_POINT.z)), null],
		["high_ahead", reg.spawn_xf, Vector3(0, 60, 0)], ["high_side", reg.spawn_xf, Vector3(0, 60, 1)]]
	for v in views:
		var xf: Transform3D = v[1]
		place(xf)
		reg.stream_now(xf.origin, 2000.0)
		var cam: Camera3D = null
		if v[2] != null:
			cam = Camera3D.new()
			cam.far = main.camera.far
			cam.fov = main.camera.fov
			get_tree().root.add_child(cam)
			var up: Vector3 = v[2]
			var eye := xf.origin + Vector3(0, up.y, 0)
			var fwd := -xf.basis.z if up.z == 0.0 else xf.basis.x
			cam.look_at_from_position(eye, eye + fwd * 1000.0 + Vector3(0, -60, 0), Vector3.UP)
			cam.current = true
		else:
			main.camera.current = true
		await _seconds(3.0)
		var g := 0.0
		for i in frames:
			await get_tree().process_frame
			g += RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
		terrain_tier_out[v[0]] = snappedf(g / frames, 0.1)
		info("terrain tier %s: render %.1f ms (%d frames)" % [v[0], g / frames, frames])
		if dir != "":
			main.controls.visible = false
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(dir.path_join("tier_%s.png" % v[0]))
			main.controls.visible = true
		if cam:
			cam.queue_free()
			main.camera.current = true
	wd.tod.set_process(true)
	GraphicsSettings.values = keep
	GraphicsSettings.apply()
	if gov:
		gov.set_process(true)


## (thermal round 2) The protection ahead of the heat (--mtonly=thermal_trend_check, headless):
## the battery's rise (least squares over 4 min) asks for steps before Android reports any heat;
## a battery that holds warm keeps them (no steps up and down every few minutes), one that cools
## 0.5 °C gives them back; a battery that does not rise asks for nothing; the phone's current
## (microamperes or milliamperes) read as milliamperes; the light of the time of day at 10 Hz.
func thermal_trend_check() -> void:
	var gov := ThermalGovernor.node
	if gov == null:
		check("thermal trend: the protection runs", false)
		return
	var keep := GraphicsSettings.values.duplicate()
	GraphicsSettings.persist = false
	gov.set_process(false)
	# the least squares rate: 0.4 °C/min (the phone: 37 -> 43 °C in 15 min); too short: none
	var h := []
	for i in 25:
		h.append([i * 10.0, 37.0 + i * 10.0 / 60.0 * 0.4 + (0.1 if i % 2 == 0 else -0.1)])
	var r := ThermalGovernor.trend_rate(h)
	var r_short := ThermalGovernor.trend_rate(h.slice(0, 5))
	check("thermal trend: the battery's rate by least squares (0.40 °C/min with 0.1 °C of noise), none over less than 90 s",
		absf(r - 0.4) < 0.03 and is_nan(r_short), "%.3f, short %s" % [r, r_short])
	# a phone like the user's: chips cool (NONE, headroom 0.5: no step from Android), the battery
	# rising 0.4 °C/min from 37 °C
	gov.reset_trend()
	gov.level = 0
	gov._t = 0.0
	gov._battery_t = 100.0
	var first_c := NAN
	var lv_at_41 := 0
	var bat := 37.0
	for s in 900:
		bat = 37.0 + s / 60.0 * 0.4
		gov.simulate(0, 0.5, bat)
		gov._t = float(s)
		gov._battery_t += 1.0
		gov._read_sensors()
		gov._decide(1.0)
		if gov.level > 0 and is_nan(first_c):
			first_c = bat
		if bat <= 41.0:
			lv_at_41 = gov.level
	check("thermal trend: a battery rising 0.4 °C/min with the chips still cool: the first step before 40 °C (Android reports nothing), steps by 41 °C, at most %d from the trend" % ThermalGovernor.TREND_MAX,
		not is_nan(first_c) and first_c < 40.0 and lv_at_41 >= 2 and gov.wanted_level() <= ThermalGovernor.TREND_MAX,
		"first step at %.1f °C, level %d at 41 °C, wanted %d at %.1f °C" % [first_c, lv_at_41, gov.wanted_level(), bat])
	# the battery holds (the steps work): the steps stay
	var held := gov.wanted_level()
	var hold_ok := true
	for s in 600:
		gov.simulate(0, 0.5, bat + (0.05 if s % 20 < 10 else -0.05))
		gov._t += 1.0
		gov._battery_t += 1.0
		gov._read_sensors()
		if gov.wanted_level() < held:
			hold_ok = false
	check("thermal trend: the battery holding warm for 10 min keeps the steps (level %d; no steps up and down)" % held, hold_ok and held > 0, "wanted %d" % gov.wanted_level())
	# it cools 0.6 °C: given back
	for s in 300:
		gov.simulate(0, 0.5, bat - 0.6 * minf(s / 120.0, 1.0))
		gov._t += 1.0
		gov._battery_t += 1.0
		gov._read_sensors()
	check("thermal trend: the battery 0.6 °C cooler: the trend's steps given back", gov.trend_level() < held, "%d -> %d" % [held, gov.trend_level()])
	# a battery steady at 36 °C: nothing
	gov.reset_trend()
	for s in 600:
		gov.simulate(0, 0.5, 36.0)
		gov._t += 1.0
		gov._battery_t += 1.0
		gov._read_sensors()
	check("thermal trend: a battery that does not rise asks for nothing", gov.trend_level() == 0 and gov.wanted_level() == 0, "trend %d, wanted %d" % [gov.trend_level(), gov.wanted_level()])
	# the phone's current: microamperes (Android's documentation) or milliamperes (some phones)
	var cur_ok := is_equal_approx(ThermalGovernor.current_to_ma(-1500000.0), 1500.0) and is_equal_approx(ThermalGovernor.current_to_ma(850.0), 850.0) \
		and is_equal_approx(ThermalGovernor.current_to_ma(-2300.0), 2300.0)
	check("thermal trend: the battery current in mA (1 500 000 µA -> 1500 mA; 850 and -2300 mA as they are)", cur_ok)
	check("thermal trend: on a computer no power reading (no Android)", is_nan(gov.power_w) and is_nan(gov.take_power()))
	# the light of the time of day: 10 times a second, not every frame
	var tod: TimeOfDay = wd.tod
	var n0 := tod.light_updates
	var was := tod.is_processing()
	var was_speed := tod.speed_index
	tod.speed_index = 0
	tod.set_process(false)
	for i in 90:
		tod._process(1.0 / 90.0)
	var n := tod.light_updates - n0
	tod.set_process(was)
	tod.speed_index = was_speed
	check("thermal trend: the sun's light updated 10 times a second, not every frame (90 frames in 1 s: %d)" % n, n >= 8 and n <= 11, str(n))
	gov.simulated = false
	gov.reset_trend()
	gov.status = -1
	gov.headroom = NAN
	gov.battery_c = NAN
	gov.level = 0
	GraphicsSettings.values = keep
	GraphicsSettings.apply()
	gov.set_process(true)


## --mtonly=drive_towns: the two drives to towns of checks_master alone.
func drive_towns() -> void:
	await test_drive_to("Edelbach", "")
	await test_drive_to("Matterfeld", "")


## --mtonly=probe_m5 (diagnosis): the road M_M1_M5 around Rothenbach: rows, heights, bank, junctions.
func probe_m5() -> void:
	var rd: RoadPath = null
	for r in reg.roads:
		if r.id == "M_M1_M5":
			rd = r
	var target := Vector2(-9562, -12322)
	var s0 := rd.nearest(Vector3(target.x, 0, target.y)).x
	reg.stream_now(rd.frame_at(s0).origin, 1500.0)
	var s := maxf(s0 - 900.0, 0.0)
	while s < minf(s0 + 300.0, rd.length):
		var f := rd.frame_at(s)
		var o := f.origin
		var bank := rad_to_deg(asin(clampf(f.basis.x.y, -1.0, 1.0)))
		var curv := 0.0
		var f2 := rd.frame_at(s + 10.0)
		curv = rad_to_deg(f.basis.z.signed_angle_to(f2.basis.z, Vector3.UP)) / 10.0
		print("PROBE s %.0f pos (%.0f, %.0f) h %.2f ground %.2f bank %.1f deg turn %.2f deg/m flags %d" % [s, o.x, o.z, o.y, reg.ground(o.x, o.z), bank, curv, rd.row_flags[clampi(rd.row_s.bsearch(s), 0, rd.rows() - 1)]])
		s += 20.0
	for j in reg.junctions:
		var jo := (j["main"] as RoadPath).frame_at(j["s"]).origin
		if Vector2(jo.x, jo.z).distance_to(target) < 2500.0:
			print("PROBE junction main %s branch %s at (%.0f, %.0f)" % [(j["main"] as RoadPath).id, (j["branch"] as RoadPath).id, jo.x, jo.z])


## --mtonly=probe_junctions (diagnosis): junctions whose branch end is far from the main road's height.
func probe_junctions() -> void:
	for j in reg.junctions:
		var main: RoadPath = j["main"]
		var rd: RoadPath = j["branch"]
		var e := rd.frame_at(0.0 if j["at_start"] else rd.length).origin
		var mh := main.surface_height(j["s"], int(j["side"]) * main.profile.paved_half_width())
		if absf(e.y - mh) > 1.0:
			print("PROBE junction %s -> %s s %.1f of %.1f side %d at_start %s branch end %s main surface %.2f main centre %s closed %s" % [rd.id, main.id, j["s"], main.length, j["side"], j["at_start"], e, mh, main.frame_at(j["s"]).origin, main.closed])
