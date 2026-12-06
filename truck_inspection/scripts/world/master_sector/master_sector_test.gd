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
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mtonly="):
			only = a.substr(9)
		if a.begins_with("--buildingshots="):
			bshots = a.substr(16)
	if bshots != "":
		await building_shots(bshots)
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
	test_buildings()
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


## Buildings of the loaded sectors: the user's models are the main source in the city and the
## town centres, every type is present, nothing stands on a road, a paved area or water, no tree
## grows inside a building, every building has collision, access roads lead to the roads.
func test_buildings() -> void:
	var counts := {}
	var on_road := PackedStringArray()
	var in_area := PackedStringArray()
	var no_block := 0
	var bodies := 0
	var hulls := 0
	var access := 0.0
	var joined := 0
	var streets := 0.0
	var unjoined := 0
	var why := {}
	var model_kinds := ["tower", "brick_mid", "brick_block"]
	for sk in reg.tiles:
		var tl: Dictionary = reg.tiles[sk]
		var ter: MasterTileTerrain = tl["terrain"]
		if not tl["ready"] or ter.buildings == null:
			continue
		var bs := ter.buildings
		access += bs.access_m
		streets += bs.streets_m
		joined += bs.access_count
		unjoined += bs.access_missing
		for k in bs.access_fail:
			why[k] = int(why.get(k, 0)) + int(bs.access_fail[k])
		hulls += bs.hulls.size()
		for k in bs.counts:
			counts[k] = int(counts.get(k, 0)) + int(bs.counts[k])
		if tl["node"]:
			for b in (tl["node"] as Node).get_children():
				if str(b.name).begins_with("BuildingCollision_"):
					bodies += b.get_child_count()
		var paved := reg._areas_near(ter, 0.0)
		for f in bs.footprints:
			var c: Vector2 = f[0]
			var half: Vector2 = f[1]
			var bas := Basis(Vector3.UP, float(f[2]))
			if str(f[3]).begins_with("control_tower") or str(f[3]) in ["terminal", "hangar"]:
				continue
			for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2.ZERO]:
				var o := bas * Vector3(q.x * half.x * 0.9, 0, q.y * half.y * 0.9)
				var pq := c + Vector2(o.x, o.z)
				if ter.rect().has_point(pq) and ter.distance_to_road(pq.x, pq.y) < 1.0:
					on_road.append("%s at %s" % [f[3], MasterSectorDefinition.to_master(_v3(pq))])
			if reg._in_areas(paved, c, 0.0):
				in_area.append(str(f[3]))
			var i := clampi(int(round((c.x - ter.origin.x) / ter.spacing)), 0, ter.n - 1)
			var j := clampi(int(round((c.y - ter.origin.y) / ter.spacing)), 0, ter.n - 1)
			if ter.blocked[j * ter.n + i] == 0:
				no_block += 1
	var models := 0
	var urban_kit := 0
	for k in counts:
		if k in model_kinds:
			models += int(counts[k])
		elif k in ["apartments", "shops", "office"]:
			urban_kit += int(counts[k])
	info("town streets %.1f km" % (streets / 1000.0))
	info("buildings in the loaded sectors: %s; access roads %.1f km joining %d buildings (%d without: no road within reach, water or a building in the way); collision boxes %d of %d; access failures %s" % [counts, access / 1000.0, joined, unjoined, bodies, hulls, why])
	check("buildings: the user's models are loaded (20 towers of \"Low-poly City Buildings\", \"Realistic building\", \"City_building\")",
		BuildingModels.ids("tower").size() == 20 and BuildingModels.entries.has("brick_mid") and BuildingModels.entries.has("brick_block"), "%d models" % BuildingModels.entries.size())
	check("buildings: the user's models are most of the city buildings, every type is built (towers, brick, apartments, shops, offices, houses, warehouses, farms)",
		_models_most(reg.stats_buildings) and _all_types(reg.stats_buildings),
		"every sector built in this run: %s (loaded now: %d model copies, %d made city blocks)" % [reg.stats_buildings, models, urban_kit])
	check("buildings: none stands on a road, a paved area or a no-build area (airfield)", on_road.is_empty() and in_area.is_empty(),
		"on a road: %s; in an area: %s" % [", ".join(on_road.slice(0, 5)), ", ".join(in_area.slice(0, 5))])
	check("buildings: no tree inside a building (ground marked), every building has a collision box",
		no_block == 0 and bodies == hulls and hulls > 0, "%d unmarked, %d boxes for %d buildings" % [no_block, bodies, hulls])
	check("buildings: town streets (128 m grid in the urban areas, joined to the map's roads) and access roads from the buildings to a street or road, at least 80 % of the buildings joined",
		float(reg.stats.get("streets_km", 0.0)) > 5.0 and float(reg.stats.get("access_km", 0.0)) > 5.0 and _joined_share() >= 0.8,
		"every sector built in this run: streets %.1f km, access %.1f km, %d joined, %d not (%.0f %%); loaded now: %d joined, %d not" % [float(reg.stats.get("streets_km", 0.0)), float(reg.stats.get("access_km", 0.0)), int(reg.stats.get("access_joined", 0)), int(reg.stats.get("access_missing", 0)), _joined_share() * 100.0, joined, unjoined])


func _joined_share() -> float:
	var j := int(reg.stats.get("access_joined", 0))
	var n := j + int(reg.stats.get("access_missing", 0))
	return float(j) / float(maxi(n, 1))


func _models_most(c: Dictionary) -> bool:
	var m := int(c.get("tower", 0)) + int(c.get("brick_mid", 0)) + int(c.get("brick_block", 0))
	var kit := int(c.get("apartments", 0)) + int(c.get("shops", 0)) + int(c.get("office", 0))
	return m > kit


func _all_types(c: Dictionary) -> bool:
	for k in ["tower", "brick_mid", "brick_block", "apartments", "shops", "office", "house", "warehouse", "barn"]:
		if int(c.get(k, 0)) == 0:
			return false
	return true


## The airport: every part is there, the landside road starts where S9 ends and reaches the
## terminal's kerb.
func test_airport() -> void:
	var ap: Dictionary = MasterLandmarks.report.get("airport", {})
	var b: Dictionary = ap.get("buildings", {})
	var want := {"terminal": 1, "control_tower": 1, "hangar": 3, "cargo_terminal": 1, "fire_station": 1, "fuel_tank": 4, "jet_bridge": 6, "warehouse": 1, "office": 1}
	var missing := PackedStringArray()
	for k in want:
		if int(b.get(k, 0)) < int(want[k]):
			missing.append("%s %d/%d" % [k, int(b.get(k, 0)), int(want[k])])
	info("airport: %s" % ap)
	check("airport: terminal, control tower, 3 hangars, fire station, cargo terminal with truck docks, warehouse, fuel farm, 6 jet bridges",
		missing.is_empty() and int(ap.get("cargo_docks", 0)) >= 20, ", ".join(missing))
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


# ------------------------------------------------------------------ building screenshots

## The nearest built building of a kind to master point m (between min_d and max_d metres):
## [centre local Vector2, half size Vector2, yaw, kind] or [].
func _find_building(kind: String, m: Vector2, min_d := 0.0, max_d := 6000.0) -> Array:
	var lc := MasterSectorDefinition.to_local(m)
	var best := []
	var bd := INF
	for s in reg.tiles:
		var ter: MasterTileTerrain = reg.tiles[s]["terrain"]
		if ter.buildings == null or not reg.tiles[s]["ready"]:
			continue
		for f in ter.buildings.footprints:
			if str(f[3]) != kind:
				continue
			var d := (f[0] as Vector2).distance_to(lc)
			if d >= min_d and d <= max_d and d < bd:
				bd = d
				best = f
	return best


## A photo of the nearest building of a kind, from in front of it (front = +Z of its yaw).
func _building_view(dir: String, file: String, kind: String, m: Vector2, min_d: float, max_d: float, dist: float, eye_h: float, side := 0.35) -> void:
	md.streaming = false
	reg.stream_now(_v3(MasterSectorDefinition.to_local(m)), 2200.0)
	var f := _find_building(kind, m, min_d, max_d)
	if f.is_empty():
		info("building shot %s: no %s found" % [file, kind])
		return
	var c: Vector2 = f[0]
	var half: Vector2 = f[1]
	var yaw: float = f[2]
	var front := Vector2(sin(yaw), cos(yaw))
	var right := Vector2(cos(yaw), -sin(yaw))
	var e := c + front * (half.y + dist) + right * dist * side
	reg.stream_now(_v3(e), 1500.0)
	var ground_c := reg.ground(c.x, c.y)
	var e3 := Vector3(e.x, reg.ground(e.x, e.y) + eye_h, e.y)
	var l3 := Vector3(c.x, ground_c + clampf(eye_h * 0.6, 4.0, 60.0), c.y)
	var cam := Camera3D.new()
	cam.far = 9000.0
	cam.fov = 62.0
	main.add_child(cam)
	cam.global_transform = Transform3D(Basis(), e3).looking_at(l3, Vector3.UP)
	cam.current = true
	await _ticks(8)
	await shot(dir, file)
	cam.queue_free()
	main.camera.current = true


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


func building_shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	wd.tod.hour = 11.0
	wd.tod.apply()
	var cc := Vector2(89062.5, 53281.2)
	var vv := Vector2(83437.5, 38125.0)
	var port := Vector2(106250.0, 66953.1)
	place(reg.spawn_xf)
	await _seconds(1.0)
	await _building_view(dir, "b01_torres_centro.jpg", "tower", cc, 0.0, 700.0, 160.0, 25.0)
	await _view(dir, "b02_skyline_ciudad_central.jpg", cc + Vector2(-900, 1300), 180.0, cc, 40.0)
	await _building_view(dir, "b03_oficinas.jpg", "office", cc, 0.0, 1600.0, 70.0, 10.0)
	await _building_view(dir, "b04_pisos_calle.jpg", "apartments", cc, 650.0, 1600.0, 38.0, 1.8)
	await _building_view(dir, "b05_comercios.jpg", "shops", cc, 300.0, 3000.0, 30.0, 1.8)
	await _building_view(dir, "b06_ladrillo_modelo.jpg", "brick_mid", cc, 0.0, 3000.0, 28.0, 2.0)
	await _building_view(dir, "b07_manzana_ladrillo.jpg", "brick_block", cc, 0.0, 3000.0, 45.0, 2.0)
	await _building_view(dir, "b08_casas.jpg", "house", cc, 1600.0, 3000.0, 30.0, 3.0)
	await _building_view(dir, "b09_naves_industriales.jpg", "warehouse", cc, 2500.0, 6000.0, 70.0, 8.0)
	await _building_view(dir, "b10_puerto_logistica.jpg", "warehouse", port, 0.0, 3000.0, 80.0, 10.0)
	await _building_view(dir, "b11_villa_verde.jpg", "house", vv, 0.0, 1500.0, 45.0, 12.0)
	await _building_view(dir, "b12_granja.jpg", "barn", cc, 0.0, 9000.0, 45.0, 6.0)
	await _building_view(dir, "b15_acceso_torre.jpg", "tower", cc, 0.0, 1600.0, 90.0, 30.0, 0.0)
	await _building_view(dir, "b16_villa_verde_centro.jpg", "brick_mid", vv, 0.0, 800.0, 40.0, 3.0)
	var gc := MasterSectorDefinition.to_local(cc + Vector2(-300, 400))
	var g0 := reg.ground(gc.x, gc.y)
	await _cam_shot(dir, "b17_accesos_ciudad.jpg", cc + Vector2(-700, 900), g0 + 140.0, cc + Vector2(-300, 400), g0)
	# the airport
	var h := float(MasterLandmarks.report["airport"]["runway_h"])
	await _cam_shot(dir, "a01_aeropuerto_aereo.jpg", Vector2(84300, 61500), h + 420.0, Vector2(82700, 62500), h)
	await _cam_shot(dir, "a02_terminal_acera.jpg", Vector2(83160, 62236), h + 3.0, Vector2(82850, 62290), h + 8.0)
	await _cam_shot(dir, "a03_plataforma_aviones.jpg", Vector2(83230, 62600), h + 14.0, Vector2(82850, 62410), h + 6.0)
	await _cam_shot(dir, "a04_torre_control.jpg", Vector2(83420, 62520), h + 6.0, Vector2(83330, 62345), h + 35.0)
	await _cam_shot(dir, "a05_hangares.jpg", Vector2(82080, 62700), h + 10.0, Vector2(81925, 62470), h + 10.0)
	await _cam_shot(dir, "a06_terminal_carga.jpg", Vector2(84000, 62200), h + 12.0, Vector2(83720, 62300), h + 5.0)
	await _cam_shot(dir, "a07_pista_marcas.jpg", Vector2(80300, 62835), h + 40.0, Vector2(80600, 62810), h)
	await _cam_shot(dir, "a08_acceso_desde_s9.jpg", Vector2(84700, 61650), h + 6.0, Vector2(84650, 62100), h)
	wd.tod.hour = 22.0
	wd.tod.apply()
	await _cam_shot(dir, "a09_aeropuerto_noche.jpg", Vector2(80700, 62420), h + 60.0, Vector2(82300, 62700), h)
	# Ciudad Central from above
	var c := MasterSectorDefinition.to_local(cc)
	md.streaming = false
	reg.stream_now(_v3(c), 2500.0)
	_open_ranges()
	var cam := Camera3D.new()
	cam.far = 12000.0
	main.add_child(cam)
	wd.tod.env.fog_enabled = false
	cam.fov = 55.0
	cam.global_transform = Transform3D(Basis(), Vector3(c.x - 900, 700, c.y + 1500)).looking_at(Vector3(c.x, 60, c.y), Vector3.UP)
	cam.current = true
	await _ticks(10)
	await shot(dir, "b14_ciudad_central_aerea.jpg")
	wd.tod.env.fog_enabled = true
	_restore_ranges()
	cam.queue_free()
	main.camera.current = true
	# night in the inner ring
	wd.tod.hour = 22.0
	wd.tod.apply()
	await _building_view(dir, "b13_noche_pisos.jpg", "apartments", cc, 650.0, 1600.0, 60.0, 8.0)
	wd.tod.hour = 11.0
	wd.tod.apply()
	var counts := {}
	for s in reg.tiles:
		var ter: MasterTileTerrain = reg.tiles[s]["terrain"]
		if ter.buildings:
			for k in ter.buildings.counts:
				counts[k] = int(counts.get(k, 0)) + int(ter.buildings.counts[k])
	info("buildings in the loaded sectors: %s, access roads %.1f km" % [counts, float(reg.stats.get("access_km", 0.0))])
