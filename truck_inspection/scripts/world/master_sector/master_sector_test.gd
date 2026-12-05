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
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mtonly="):
			only = a.substr(9)
	if shots != "":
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
	await test_drive_to("Puerto Comercial", "S17")
	test_sector_edges()
	await test_surface_loaded()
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


## Every 3D road follows a road of the master graph (no invented roads): its centreline is never
## far from the graph's polyline of the same road.
func test_roads_follow_graph() -> void:
	var lines := _graph_lines()
	var worst := 0.0
	var worst_at := ""
	var total := 0.0
	var parts := PackedStringArray()
	for r in reg.roads:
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
	info("performance: static build %.0f ms, start sectors %.0f ms, sectors loaded %d (mean compute %.0f ms on a worker thread), built %d, freed %d, largest main-thread job %.1f ms, stream() max %.1f ms, memory %.0f MB (peak %.0f MB), nodes %d, trees %d, buildings %d" % [
		md.build_ms, md.start_ms, tiles, comp / maxi(tiles, 1), reg.stats_stream["built"], reg.stats_stream["freed"], maxjob, mx, mem, peak, nodes, reg.stats["trees"], reg.stats["buildings"]])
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
