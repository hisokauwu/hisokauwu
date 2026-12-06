## Checks and screenshots of the master-map test sector (Ciudad Central – Aeropuerto – Puerto
## Comercial). Reuses WorldTest's truck helpers (place, path following, drive_path, shots).
##   --mastertest           headless checks; prints "MASTERTEST: OK|FAIL <check> [detail]" and PASS/FAIL
##   --mastershots=<dir>    (needs a display) screenshots + render statistics
class_name MasterSectorTest
extends WorldTest

var md: MasterSectorDrive
var reg: MasterSectorRegion
var sdef: MasterSectorDefinition


func run(p: WorldDrive) -> void:
	wd = p
	md = p as MasterSectorDrive
	reg = md.mregion
	sdef = reg.sdef
	main = wd.driving
	truck = main.get("truck")
	main.input.set_physics_process(false)
	await _ticks(2)
	print("MASTERTEST: info static build %.0f ms %s, start sectors %.0f ms" % [md.build_ms, reg.step_ms, md.start_ms])
	var shots := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mastershots="):
			shots = a.substr(14)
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
	elif shots != "":
		await master_shots(shots)
	elif only != "":
		for m in only.split(","):
			await call(m)
	else:
		await checks_master()
	print("MASTERTEST: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	md.streaming = false
	print("MASTERTEST: info sectors still computing at the end (waited for): %d" % reg.finish_tasks())
	main.sound._exit_tree()
	OS.delay_msec(200)
	get_tree().quit(0 if fails == 0 else 1)


func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		fails += 1
	print("MASTERTEST: %s %s  [%s]" % ["OK  " if ok else "FAIL", label, detail])


func info(text: String) -> void:
	print("MASTERTEST: info " + text)


func checks_master() -> void:
	test_master_coordinates()
	test_roads_follow_graph()
	test_graph_coverage()
	test_junctions()
	test_zone_edges()
	test_pieces_continuous()
	test_tunnel_and_bridges()
	test_landmarks()
	test_terrain_model()
	await test_spawn_settles()
	test_sector_edges()
	await test_surface_loaded()
	await test_drive_highway()
	await test_drive_to("Aeropuerto", "S9")
	test_airport()
	await test_drive_airport_road()
	await test_drive_to("Puerto Comercial", "S17")
	test_sector_edges()
	await test_surface_loaded()
	test_no_buildings()
	test_median_barrier()
	test_vegetation()
	await test_vegetation_lod()
	test_performance()


# ------------------------------------------------------------------ data

func test_master_coordinates() -> void:
	var w := sdef.world
	var ok := is_equal_approx(MasterWorld.WIDTH_M, 120000.0) and is_equal_approx(MasterWorld.LENGTH_M, 110000.0) and w.places.size() == 15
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
	var want := ["Ciudad Central", "Aeropuerto", "Puerto Comercial"]
	var has_all := true
	for n in want:
		has_all = has_all and sdef.places_in_zone.any(func(p: Dictionary) -> bool: return str(p["name"]) == n)
	check("master coordinates: world 120 x 110 km, 15 places, the zone lies inside it; CC, Aeropuerto, Puerto Comercial in the zone",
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


## No building is left on the master map: no building node or collision in any loaded sector,
## the building scripts and the three building packs are gone, the airport has none. The town
## streets and the access roads to the plots stay.
func test_no_buildings() -> void:
	var found := PackedStringArray()
	for nd in reg.find_children("*", "Node", true, false):
		var nm := str(nd.name).to_lower()
		if nm.contains("building") or nm.contains("facade") or nm.contains("house") or nm.contains("tower_") or nm.contains("hangar") or nm.contains("terminal_b"):
			found.append(str(nd.name))
	var gone := PackedStringArray()
	for f in ["res://scripts/world/master_sector/building_set.gd", "res://scripts/world/master_sector/building_models.gd", "res://scripts/world/master_sector/building_kit.gd", "res://materials/world/facade.gdshader"]:
		if FileAccess.file_exists(f):
			gone.append(f)
	if DirAccess.dir_exists_absolute("res://assets/models/buildings"):
		gone.append("assets/models/buildings/")
	var ap: Dictionary = MasterLandmarks.report.get("airport", {})
	var ab: Dictionary = ap.get("buildings", {})
	check("no buildings: no building node or collision in the loaded sectors, the building scripts and model packs are removed, the airport has none",
		found.is_empty() and gone.is_empty() and ab.is_empty(), "nodes %s; files still there %s; airport %s" % [", ".join(found.slice(0, 6)), ", ".join(gone), ab])
	check("town streets (128 m grid in the urban areas, joined to the map's roads) and the access roads to the plots stay",
		float(reg.stats.get("streets_km", 0.0)) > 5.0 and float(reg.stats.get("access_km", 0.0)) > 5.0,
		"every sector built in this run: streets %.1f km, access %.1f km (%d plots joined, %d not)" % [float(reg.stats.get("streets_km", 0.0)), float(reg.stats.get("access_km", 0.0)), int(reg.stats.get("access_joined", 0)), int(reg.stats.get("access_missing", 0))])


## The vegetation: only the user's three packs; pine, leafy and mixed forests, riverside, park,
## roadside and open-land vegetation; nothing on a road, a paved area, water or a junction's
## sight lines; trunks collide near the truck; the rings and the far pictures stay light.
func test_vegetation() -> void:
	# 1. the models
	var bad := PackedStringArray()
	var packs := ["pinos.glb", "realistic_trees_collection.glb", "plantas.glb"]
	for id in VegLibrary.SPECIES:
		var src := str(VegLibrary.info.get(id, {}).get("source", ""))
		var lods: Array = VegLibrary.meshes.get(id, [null, null])
		if lods[0] == null or not packs.any(func(pk: String) -> bool: return src.begins_with(pk)):
			bad.append("%s (%s)" % [id, src])
	var srcs := {}
	for id in VegLibrary.SPECIES:
		var pk := str(VegLibrary.info.get(id, {}).get("source", "")).get_slice(":", 0)
		srcs[pk] = int(srcs.get(pk, 0)) + 1
	check("vegetation: the user's models only (pinos.glb, realistic_trees_collection.glb, plantas.glb), every species loaded with its lighter copy and far picture",
		bad.is_empty() and VegLibrary.SPECIES.size() == 16 and srcs.size() == 3 and VegLibrary.impostor_rect.size() == 10,
		"%d species by pack %s; far pictures %d; problems %s" % [VegLibrary.SPECIES.size(), srcs, VegLibrary.impostor_rect.size(), ", ".join(bad)])
	# 2. variety over every sector built in this run
	var places: Dictionary = reg.stats.get("veg_places", {})
	var species: Dictionary = reg.stats.get("veg_species", {})
	var regions: Dictionary = reg.stats.get("veg_regions", {})
	var missing := PackedStringArray()
	for k in ["pine", "leafy", "mixed", "riparian", "park", "roadside", "open"]:
		if int(places.get(k, 0)) == 0:
			missing.append(k)
	for id in VegLibrary.TREES_AND_BUSHES:
		if int(species.get(id, 0)) == 0:
			missing.append(id)
	info("vegetation in every sector built in this run (%d sectors): trees %d; by place %s; by species %s; 1 km regions %s" % [int(reg.stats.get("veg_sectors", 0)), int(reg.stats.get("trees", 0)), places, species, regions])
	check("vegetation: pine forests, leafy forests, mixed forests, riverside, parks, roadside hedges and open land, every tree and bush species used",
		missing.is_empty(), "missing: %s" % ", ".join(missing))
	check("vegetation: whole 1 km regions of pines only (>= 90 %), of leafy trees only (<= 10 % pines) and mixed ones",
		int(regions.get("pine", 0)) >= 3 and int(regions.get("leafy", 0)) >= 3 and int(regions.get("mixed", 0)) >= 3, "%s" % regions)
	# 3. where it grows (every instance of the loaded sectors)
	var on_road := 0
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
				var d := ter.distance_to_road(p.x, p.y)
				if d < clear - 0.05:
					on_road += 1
				if d < worst:
					worst = d
					worst_at = p
				var k := MasterVegetation._vertex(ter, p)
				if k >= 0 and (ter.sdf[k] < 2.0 or ter.hole[k]):
					on_water += 1
				if reg._in_areas(paved, p, 0.0):
					on_paved += 1
				if kind in ["pine", "leafy"]:
					for q in jnear:
						junction_min = minf(junction_min, p.distance_to(q))
	check("vegetation: no tree within 7 m of a road, no bush within 4 m, nothing on water or a paved area (loaded sectors)",
		total > 1000 and on_road == 0 and on_water == 0 and on_paved == 0,
		"%d instances: %d too close to a road (closest %.1f m at %s), %d on water, %d on a paved area" % [total, on_road, worst, MasterSectorDefinition.to_master(_v3(worst_at)), on_water, on_paved])
	var jrun := float(reg.stats.get("veg_junction_min", INF))
	check("vegetation: the junctions keep their sight lines (no tree within 45 m of a junction's centre, every sector built in this run)",
		int(reg.stats.get("veg_junctions", 0)) >= 2 and jrun >= 45.0 and junction_min >= 45.0,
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
		if c is MultiMeshInstance3D and (c as MultiMeshInstance3D).multimesh.instance_count > 0:
			mm_nodes += 1
	var vsec := maxi(int(reg.stats.get("veg_sectors", 0)), 1)
	info("vegetation cost: plan %.0f ms per sector (worker thread, max %.0f), ring rebuild max %.1f ms (%d rebuilds; on the worker thread max %.1f ms, put in place max %.1f ms), near models %d, middle %d, grass %d in %d cells, trunks %d; %d species meshes drawn, %d far-picture nodes with %d trees" % [
		float(reg.stats.get("veg_ms_sum", 0.0)) / vsec, float(reg.stats.get("veg_ms_max", 0.0)), float(vs.stats["rebuild_ms_max"]), int(vs.stats["rebuilds"]), float(vs.stats["gather_ms_max"]), float(vs.stats["apply_ms_max"]), int(vs.stats["near"]), int(vs.stats["middle"]), int(vs.stats["grass"]), int(vs.stats["grass_cells"]), int(vs.stats["trunks"]), mm_nodes, far_nodes, far_inst])
	check("vegetation: streamed with the sectors in few nodes (per species and level one per quadrant around the truck, far pictures per 1 km chunk), ring rebuild under 12 ms on the main thread",
		mm_nodes <= 30 * MasterVegetation.QUADS and far_nodes <= reg.tiles.size() * MasterVegetation.FAR_CHUNKS and float(vs.stats["rebuild_ms_max"]) < 12.0,
		"%d species meshes, %d far nodes for %d sectors, rebuild max %.1f ms" % [mm_nodes, far_nodes, reg.tiles.size(), float(vs.stats["rebuild_ms_max"])])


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
		if id in ["pine_a", "leafy_0_large", "bush_1_bush006", "grass_a"]:
			var parts := PackedStringArray()
			for e in lv:
				parts.append("%.0f–%.0f m (fade %.0f/%.0f)" % [e[0].x, e[0].y, e[1].x, e[1].y])
			bands_txt.append("%s: %s" % [id, ", ".join(parts)])
	info("vegetation levels: " + "; ".join(bands_txt))
	check("vegetation levels: at every distance the levels of each species make exactly one tree (cross-fade, no gap, no double); the rings cover the fade zones",
		worst < 0.001 and reach_bad.is_empty(), "worst sum error %.4f; rings short: %s" % [worst, ", ".join(reach_bad)])
	# 2. a sector corner
	var tp := Vector2(truck.global_position.x, truck.global_position.z)
	var corner := Vector2.INF
	for s in vs.sectors:
		var v: VegSector = vs.sectors[s]
		for c in [v.origin, v.origin + Vector2(VegSector.CELL_M * VegSector.CELLS, 0), v.origin + Vector2(0, VegSector.CELL_M * VegSector.CELLS), v.origin + Vector2.ONE * VegSector.CELL_M * VegSector.CELLS]:
			var n := 0
			for s2 in vs.sectors:
				if vs._rect_distance(vs.sectors[s2], c) < 1.0:
					n += 1
			if n == 4 and (corner == Vector2.INF or c.distance_to(tp) < corner.distance_to(tp)):
				corner = c
	var miss := 0
	var dup := 0
	var total := 0
	if corner != Vector2.INF:
		var res := vs._gather_all(corner, vs.sectors.values())
		for id in ["pine_a", "leafy_0_large", "bush_1_bush006"]:
			var lv: Array = VegLibrary.levels(id)
			for k in 2:
				var b: Vector2 = lv[k][0]
				var f: Vector2 = lv[k][1]
				var lo := 0.0 if k == 0 else b.x - f.x * 0.5
				var hi := b.y + f.y * 0.5
				var got := {}
				for buf: PackedFloat32Array in res[id][k]:
					for o in range(0, buf.size(), 12):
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
			d += v / 60.0
			p = tp + dir * d
			vs.update(Vector3(p.x, truck.global_position.y, p.y))
			await get_tree().process_frame
			lag_s = maxf(lag_s, p.distance_to(vs.ring_p))
		lag = maxf(lag, lag_s)
		parts.append("%.0f km/h: %d rebuilds, rings at most %.1f m behind" % [kmh, int(vs.stats["rebuilds"]) - r0, lag_s])
	md.streaming = was_streaming
	vs.update(truck.global_position, true)
	info("vegetation while driving: " + "; ".join(parts) + "; worker thread max %.1f ms, main thread max %.2f ms per rebuild" % [float(vs.stats["gather_ms_max"]), float(vs.stats["apply_ms_max"])])
	check("vegetation while driving (36/90/144 km/h): rings cut out on the worker thread, never more than %.0f m behind the truck, under 4 ms on the main thread" % (MasterVegetation.SLACK + 4.0),
		lag <= MasterVegetation.SLACK + 4.0 and float(vs.stats["apply_ms_max"]) < 4.0, ", ".join(parts))


## The airport: every part is there, the landside road starts where S9 ends and reaches the
## terminal's kerb.
func test_airport() -> void:
	var ap: Dictionary = MasterLandmarks.report.get("airport", {})
	info("airport: %s" % ap)
	check("airport: no buildings (removed); runway, taxiway, aprons and stands stay",
		(ap.get("buildings", {}) as Dictionary).is_empty() and ap.has("runway_h") and int(ap.get("stands", 0)) >= 11, "%d stands" % int(ap.get("stands", 0)))
	check("airport: stands with parked aircraft (contact, remote, cargo), car parks with cars",
		int(ap.get("aircraft", 0)) >= 11 and int(ap.get("parked_cars", 0)) > 300, "%d aircraft on %d stands, %d cars" % [int(ap.get("aircraft", 0)), int(ap.get("stands", 0)), int(ap.get("parked_cars", 0))])
	var rd := sdef.airport_road
	var place := Vector2.ZERO
	for p in sdef.places_in_zone:
		if str(p["kind"]) == "airport":
			place = MasterSectorDefinition.to_local(Vector2(float(p["x"]), float(p["z"])))
	var ok := rd != null
	var d0 := INF
	var d1 := INF
	if ok:
		var a := rd.frame_at(0.0).origin
		var e := rd.frame_at(rd.length).origin
		var kerb: Vector3 = ap.get("kerb", Vector3.ZERO)
		d0 = Vector2(a.x, a.z).distance_to(place)
		d1 = Vector2(e.x, e.z).distance_to(Vector2(kerb.x, kerb.z))
	check("airport: the landside road starts at the end of S9 (Aeropuerto place) and runs past the cargo terminal to the terminal kerb",
		ok and d0 < 30.0 and d1 < 400.0, "%.1f km, starts %.0f m from the place, ends %.0f m from the kerb's centre" % [rd.length / 1000.0 if ok else 0.0, d0, d1])


## Drives the landside road from the end of S9 to the terminal.
func test_drive_airport_road() -> void:
	var rd := sdef.airport_road
	if rd == null:
		check("drive: airport landside road", false, "no road")
		return
	var lat := rd.profile.lane_offset(0, 1)
	await _drive_run("%s to the terminal" % rd.id, rd, 20.0, rd.length - 20.0, lat, 50.0 / 3.6, "apt", 400.0, 1)
	var end := truck.global_position
	var kerb: Vector3 = MasterLandmarks.report["airport"].get("kerb", Vector3.ZERO)
	check("drive: the truck reaches the terminal on the landside road", Vector2(end.x, end.z).distance_to(Vector2(kerb.x, kerb.z)) < 400.0,
		"stops %.0f m from the kerb" % Vector2(end.x, end.z).distance_to(Vector2(kerb.x, kerb.z)))


## Every 3D road follows a road of the master graph (no invented roads): its centreline is never
## far from the graph's polyline of the same road.
func test_roads_follow_graph() -> void:
	var lines := _graph_lines()
	var worst := 0.0
	var worst_at := ""
	var total := 0.0
	var parts := PackedStringArray()
	for r in reg.roads:
		if r == sdef.airport_road:
			continue # the airport's landside road is not a road of the graph
		var seg_ids := _segments_of(r)
		var mine := lines.filter(func(l: Dictionary) -> bool: return str(l["id"]) in seg_ids)
		var mx := 0.0
		var sum := 0.0
		var n := 0
		var s := 0.0
		while s <= r.length:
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
	check("roads follow the master graph: every 3D road lies on its graph road (max offset < 40 m, curves are fitted with radii)",
		worst < 40.0, "max %.1f m at %s; %d roads, %.1f km" % [worst, worst_at, reg.roads.size(), total / 1000.0])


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
		if r == sdef.airport_road:
			continue # the airport's landside road is not a road of the graph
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
		var lat := Vector2(end.x - mo.x, end.z - mo.z).length()
		var gap := absf(lat - main_r.profile.paved_half_width())
		var dh := absf(end.y - main_r.height_at(ns.x))
		worst_gap = maxf(worst_gap, gap)
		worst_h = maxf(worst_h, dh)
		parts.append("%s -> %s (edge gap %.2f m, dh %.2f m)" % [br.id, main_r.id, gap, dh])
	info("junctions: " + "; ".join(parts))
	for nr in sdef.node_report:
		info("graph node %s: %s" % [nr["node"], nr.get("kind", "")])
	var t_count := 0
	for nr in sdef.node_report:
		t_count += str(nr.get("kind", "")).count("T ")
	check("junctions: %d (one per T of the graph's nodes: %d), each branch ends on the main road's paved edge, at its height" % [reg.junctions.size(), t_count],
		reg.junctions.size() == t_count and t_count >= 8 and worst_gap < 1.0 and worst_h < 0.35, "worst edge gap %.2f m, worst height step %.2f m" % [worst_gap, worst_h])


## Median barrier over the whole network: only the highways (A) have one; national, secondary and
## rural roads none. Every opening in it is a junction's (the branch's mouth) or a designated
## U-turn crossover (straight, flat, away from bridges and tunnels); never another hole. The
## barrier slopes down at every opening instead of ending in a flat wall.
func test_median_barrier() -> void:
	var walls := PackedStringArray()
	var random := PackedStringArray()
	var bad_site := PackedStringArray()
	var parts := PackedStringArray()
	var km := 0.0
	var n_junction := 0
	var n_cross := 0
	var longest := 0.0
	for r: RoadPath in reg.roads:
		var ranges := RoadBuilder.median_ranges(r)
		if not r.profile.median_barrier:
			if not ranges.is_empty():
				walls.append(r.id)
			continue
		var m := 0.0
		for rng in ranges:
			m += r.row_s[rng.y] - r.row_s[rng.x]
		km += m / 1000.0
		# the openings: runs of NO_MEDIAN rows
		var opens: Array[Vector2] = []
		var i := 0
		while i < r.rows():
			if r.row_flags[i] & RoadPath.NO_MEDIAN:
				var j := i
				while j + 1 < r.rows() and r.row_flags[j + 1] & RoadPath.NO_MEDIAN:
					j += 1
				opens.append(Vector2(r.row_s[i], r.row_s[j]))
				i = j + 1
			else:
				i += 1
		var nj := 0
		var nc := 0
		var last := 0.0
		for o in opens:
			var mid := (o.x + o.y) * 0.5
			longest = maxf(longest, o.x - last)
			last = o.y
			var kind := ""
			for jn in reg.junctions:
				if jn["main"] == r and absf(float(jn["s"]) - mid) < 80.0:
					kind = "junction"
			for c in reg.crossovers:
				if c["road"] == r and absf(float(c["s"]) - mid) < 5.0:
					kind = "crossover" if kind == "" else kind
					if not reg._crossover_ok(r, float(c["s"])) or o.y - o.x > WorldRegion.CROSSOVER_LENGTH + 5.0:
						bad_site.append("%s @%.0f" % [r.id, mid])
			if kind == "junction":
				nj += 1
			elif kind == "crossover":
				nc += 1
			else:
				random.append("%s %.0f-%.0f m" % [r.id, o.x, o.y])
		longest = maxf(longest, r.length - last)
		n_junction += nj
		n_cross += nc
		parts.append("%s %.1f km: barrier %.1f km, %d junction openings, %d U-turn crossovers" % [r.id, r.length / 1000.0, m / 1000.0, nj, nc])
	info("median barrier: " + "; ".join(parts))
	check("median barrier: only on the highways (none on N, S, R roads)", walls.is_empty(), ", ".join(walls))
	check("median barrier: every opening is a junction or a designated U-turn crossover (no random holes)",
		random.is_empty() and n_junction > 0, "%d junction openings, %d crossovers; other: %s" % [n_junction, n_cross, ", ".join(random)])
	var low := RoadBuilder._median_scale(0.0, 0.0, 100.0) * RoadBuilder.MEDIAN_HEIGHT
	var mid_h := RoadBuilder._median_scale(50.0, 0.0, 100.0) * RoadBuilder.MEDIAN_HEIGHT
	check("median barrier: U-turn crossovers on straight, flat stretches away from bridges/tunnels; sloped ends (%.2f m at the opening, %.2f m after %.0f m)" % [low, mid_h, RoadBuilder.MEDIAN_TAPER],
		n_cross > 0 and bad_site.is_empty() and low < 0.2 and is_equal_approx(mid_h, RoadBuilder.MEDIAN_HEIGHT),
		"%d crossovers, %.1f km of barrier, longest closed stretch %.1f km; bad sites: %s" % [n_cross, km, longest / 1000.0, ", ".join(bad_site)])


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
	check("zone edges: every graph road that leaves the zone has a 3D road end (barrier) where it continues into the neighbouring sector",
		matched == crossings.size() and crossings.size() > 0, "%d graph crossings of the zone edge, %d matched, %d barriers (one inside the A4 tunnel: %s)" % [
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
	check("tunnel: the A4 tunnel of the graph is built (portals, lining, lights)", tun.size() >= 1 and "M_A4" in ", ".join(tun), ", ".join(tun))
	check("bridges: every point where a 3D road crosses water of the terrain model is on a bridge (the rest are viaducts over valleys)",
		br.size() >= 1 and wet_unbridged.is_empty(), "%d bridges (%d over water, the rest over dry valleys); road rows over water %d, not bridged %d %s" % [
		br.size(), over_water, wet_rows, wet_unbridged.size(), ", ".join(wet_unbridged.slice(0, 6))])


func test_landmarks() -> void:
	var rep := MasterLandmarks.report
	var ap: Dictionary = rep.get("airport", {})
	var po: Dictionary = rep.get("port", {})
	var dm: Dictionary = rep.get("dam", {})
	info("landmarks: %s" % rep)
	check("landmarks: airport runway 3 200 x 45 m, port yard with containers and cranes, dam of Represa del Norte",
		not ap.is_empty() and is_equal_approx(float(ap["runway_m"]), 3200.0) and not po.is_empty() and int(po["containers"]) > 50 and not dm.is_empty(),
		"runway at %.1f m, %d containers, dam %.0f m long, %.0f m high" % [float(ap.get("runway_h", 0.0)), int(po.get("containers", 0)), float(dm.get("length_m", 0.0)), float(dm.get("height_m", 0.0))])


## The terrain model over the whole master world (1 km grid) and over the zone: heights and the
## share of each terrain type, from the same function the 3D sectors use.
func test_terrain_model() -> void:
	var m := reg.model
	var names := ["sea", "water", "snow", "urban", "quarry", "beach", "mountain", "forest", "grass", "fields"]
	var count_all := {}
	var count_zone := {}
	var hmax := -INF
	var hmin := INF
	var zmax := -INF
	var zmin := INF
	var n_all := 0
	var n_zone := 0
	var snow_peaks := 0
	var cliffs := 0
	var res := 0.0
	var z := 500.0
	while z < MasterWorld.LENGTH_M:
		var x := 500.0
		while x < MasterWorld.WIDTH_M:
			var s := m.sample(x, z)
			var w := m.class_weights(x, z)
			var best := 0
			for k in w.size():
				if w[k] > w[best]:
					best = k
			var nm: String = names[best] if best < names.size() else str(best)
			count_all[nm] = int(count_all.get(nm, 0)) + 1
			n_all += 1
			var h: float = s["h"]
			hmax = maxf(hmax, h)
			hmin = minf(hmin, h)
			if h > sdef.snow_height:
				snow_peaks += 1
			if float(s["cliff"]) > 0.5:
				cliffs += 1
			if MasterSectorDefinition.ZONE.has_point(Vector2(x, z)):
				count_zone[nm] = int(count_zone.get(nm, 0)) + 1
				n_zone += 1
				zmax = maxf(zmax, h)
				zmin = minf(zmin, h)
			x += 1000.0
		z += 1000.0
	res = float(m.reservoir.get("level_m", 0.0))
	info("terrain model, whole map (1 km samples): heights %.0f..%.0f m, above the snow line (%.0f m) %d km², coastal cliffs %d km², classes %s" % [
		hmin, hmax, sdef.snow_height, snow_peaks, cliffs, count_all])
	info("terrain model, test zone: heights %.0f..%.0f m, classes %s" % [zmin, zmax, count_zone])
	var rc: Array = m.reservoir.get("centre", [0, 0])
	var lvl := m.water_level(float(rc[0]), float(rc[1]))
	var sea := m.height(115000.0, 70000.0)
	check("terrain model: snow peaks in the north range, sea below 0 m, reservoir at its level, all classes present",
		snow_peaks > 0 and hmin < -5.0 and absf(lvl - res) < 1.0 and count_all.size() >= 9,
		"max %.0f m, min %.0f m, reservoir %.1f m (data %.1f m), sea sample %.1f m" % [hmax, hmin, lvl, res, sea])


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
					if d > 0.12:
						bad += 1
						if bad <= 8:
							info("surface miss %s row %d (s %.0f) lat %.1f flags %d: %s" % [pc.id, i, pc.row_s[i] + pc.s_offset, lat, pc.row_flags[i], "no hit" if not hit else "hit %s at %.2f m" % [hit["collider"].name, d]])
						if d > worst:
							worst = d
							at = "%s row %d lat %.1f" % [pc.id, i, lat]
	check("road surface: the collision lies on the road surface of every built piece (no holes, no terrain through it)",
		rays > 1000 and bad == 0, "%d rays, %d off by > 0.12 m, worst %.2f m at %s" % [rays, bad, worst, at])


func _not_ready_before() -> int:
	return md.not_ready_frames


## Highway from Ciudad Central, crossing several sectors at up to 80 km/h while they stream.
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
	await _drive_run("highway %s from Ciudad Central" % hw.id, hw, s0, s1, lat, 80.0 / 3.6, OS.get_environment("MT_TAG") if OS.has_environment("MT_TAG") else "hw", 1100.0)


## Along the road to a place (from its junction to its end at the place).
func test_drive_to(place_name: String, graph_road: String) -> void:
	var rd: RoadPath = null
	for x in reg.roads:
		for sid in _segments_of(x):
			if sid.begins_with(graph_road + "-"):
				rd = x
	if rd == null:
		check("drive to %s" % place_name, false, "no road %s" % graph_road)
		return
	var p: Dictionary = {}
	for q in sdef.places_in_zone:
		if str(q["name"]) == place_name:
			p = q
	var target := MasterSectorDefinition.to_local(Vector2(float(p["x"]), float(p["z"])))
	var ns := rd.nearest(_v3(target)).x
	var from_start := ns > rd.length * 0.5
	# the last 3.5 km before the place (the start of the road is driven on the highway run)
	var s0 := maxf(25.0, rd.length - 3500.0) if from_start else minf(rd.length - 25.0, 3500.0)
	var s1 := rd.length - 15.0 if from_start else 15.0
	var lat := rd.profile.lane_offset(rd.profile.lanes_per_side - 1, 1 if from_start else -1)
	await _drive_run("%s to %s" % [rd.id, place_name], rd, s0, s1, lat, 70.0 / 3.6, "sec", 1100.0, 1 if from_start else -1)
	var end := truck.global_position
	check("arrives at %s: the road of the graph ends at the place" % place_name,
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
	await shot(dir, "m01_spawn_ciudad_central.jpg")
	main.camera.set_mode(DrivingCamera.Mode.CABIN)
	await _seconds(1.5)
	await shot(dir, "m02_cabin_highway.jpg")
	main.camera.set_mode(DrivingCamera.Mode.CHASE)
	var ap: Vector2 = reg.model.runway["centre"]
	var cc := Vector2(89062.5, 53281.2)
	var port := Vector2(106250.0, 66953.1)
	var dam := Vector2(float(reg.model.dam["x"]), float(reg.model.dam["z"]))
	await _view(dir, "m03_ciudad_central.jpg", cc + Vector2(-1500, 1800), 260.0, cc, 20.0)
	await _view(dir, "m04_aeropuerto.jpg", ap + Vector2(500, 700), 110.0, ap + Vector2(900, -150), 0.0)
	await _view(dir, "m05_puerto_comercial.jpg", port + Vector2(-300, -700), 90.0, port + Vector2(300, 0), 0.0)
	await _view(dir, "m06_presa.jpg", dam + Vector2(0, 1400), 140.0, dam + Vector2(0, -400), 30.0)
	# a junction and the A4 tunnel, from the air and from the road
	if not reg.junctions.is_empty():
		var j: Dictionary = reg.junctions[0]
		var jm := MasterSectorDefinition.to_master((j["main"] as RoadPath).frame_at(j["s"]).origin)
		await _view(dir, "m07_cruce.jpg", jm + Vector2(-260, 260), 120.0, jm, 0.0)
	var a4 := reg.road("M_A4")
	if a4:
		var tr := RoadBuilder.tunnel_ranges(a4)
		if not tr.is_empty():
			var s := a4.row_s[tr[0].x] - 220.0
			var lw := a4.profile.lane_offset(a4.profile.lanes_per_side - 1, 1)
			reg.stream_now(a4.frame_at(s).origin)
			place(a4.frame_at(s, lw))
			await _seconds(2.0)
			await shot(dir, "m08_tunel_A4.jpg")
	# bridges
	for rd in reg.roads:
		var br := RoadBuilder.bridge_ranges(rd)
		if not br.is_empty():
			var mid := rd.frame_at((rd.row_s[br[0].x] + rd.row_s[br[0].y]) * 0.5).origin
			var mm := MasterSectorDefinition.to_master(mid)
			await _view(dir, "m09_puente.jpg", mm + Vector2(160, 220), 45.0, mm, 0.0)
			break
	# overview of the loaded sectors around Ciudad Central, top down
	var c := MasterSectorDefinition.to_local(cc)
	md.streaming = false
	reg.stream_now(_v3(c), 3000.0)
	_open_ranges()
	var cam := Camera3D.new()
	cam.far = 12000.0
	main.add_child(cam)
	wd.tod.env.fog_enabled = false
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 6000.0
	cam.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(c.x, 3000, c.y))
	cam.current = true
	await _ticks(10)
	await shot(dir, "m10_vista_cenital_ciudad_central.jpg")
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 55.0
	cam.global_transform = Transform3D(Basis(), Vector3(c.x - 1500, 1400, c.y + 3800)).looking_at(Vector3(c.x + 800, 100, c.y - 600), Vector3.UP)
	await _ticks(10)
	await shot(dir, "m11_vista_oblicua.jpg")
	wd.tod.env.fog_enabled = true
	_restore_ranges()
	md.streaming = true
	cam.queue_free()
	main.camera.current = true
	# the airport and the port from straight above
	for spot in [["m13_aeropuerto_cenital.jpg", ap, 4200.0], ["m14_puerto_cenital.jpg", port + Vector2(300, 0), 1000.0]]:
		var lc := MasterSectorDefinition.to_local(spot[1])
		md.streaming = false
		reg.stream_now(_v3(lc), 2600.0)
		_open_ranges()
		var c2 := Camera3D.new()
		c2.far = 12000.0
		main.add_child(c2)
		wd.tod.env.fog_enabled = false
		c2.projection = Camera3D.PROJECTION_ORTHOGONAL
		c2.size = spot[2]
		c2.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(lc.x, 2500, lc.y))
		c2.current = true
		await _ticks(10)
		await shot(dir, spot[0])
		wd.tod.env.fog_enabled = true
		_restore_ranges()
		c2.queue_free()
		md.streaming = true
	main.camera.current = true
	# minimap and full map
	place(reg.spawn_xf)
	await _seconds(1.0)
	wd.full_map.open()
	await _frames(10)
	await shot(dir, "m12_mapa_completo.jpg")
	wd.full_map.close()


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
	# the airport without buildings and the whole forested landscape far away
	var h := float(MasterLandmarks.report["airport"]["runway_h"])
	await _cam_shot(dir, "v10_aeropuerto_sin_edificios.jpg", Vector2(84300, 61500), h + 420.0, Vector2(82700, 62500), h)
	if pine != Vector2.INF:
		await _veg_cam(dir, "v11_paisaje_lejano.jpg", pine + Vector2(-2200, 2600), 650.0, pine, 0.0, 60.0)
	md.streaming = true
	var mem := OS.get_static_memory_usage() / 1048576.0
	info("vegetation shots: memory %.0f MB, rebuild max %.1f ms, near %d, middle %d, grass %d" % [mem, float(reg.veg_stream.stats["rebuild_ms_max"]), int(reg.veg_stream.stats["near"]), int(reg.veg_stream.stats["middle"]), int(reg.veg_stream.stats["grass"])])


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
					for id in ids:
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
