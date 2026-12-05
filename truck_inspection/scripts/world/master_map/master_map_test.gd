## Automated checks of the master world data (map V2.0, phases 1–3).
##   godot --headless --path . -s res://scripts/world/master_map/master_map_test.gd
## Prints one line per check (MASTERMAP: OK / FAIL) and exits 1 if any check fails.
extends SceneTree

var checks := 0
var fails := 0
var w: MasterWorld


func check(name: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		fails += 1
	print("MASTERMAP: %s %s%s" % ["OK  " if ok else "FAIL", name, ("  [" + detail + "]") if detail != "" else ""])


func _init() -> void:
	var mem0 := Performance.get_monitor(Performance.MEMORY_STATIC)
	var t0 := Time.get_ticks_usec()
	w = MasterWorld.load_default()
	var load_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var mem_mb := (Performance.get_monitor(Performance.MEMORY_STATIC) - mem0) / 1048576.0
	check("master map data loads (data/master_map/master_map_v2.json)", w != null and w.graph != null)
	if w == null:
		_finish()
		return
	_test_frame()
	_test_sectors()
	_test_places()
	_test_land_cover()
	_test_graph()
	_test_bridges_tunnels()
	_test_gps()
	check("memory and load time of the master data (Android budget: < 32 MB, < 2 s)", mem_mb < 32.0 and load_ms < 2000.0,
		"%.1f MB, %.0f ms" % [mem_mb, load_ms])
	_finish()


func _finish() -> void:
	print("MASTERMAP: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	quit(0 if fails == 0 else 1)


# ------------------------------------------------------------------ 1. frame
func _test_frame() -> void:
	var wd: Dictionary = w.data["world"]
	check("world is 120 000 m (X) x 110 000 m (Z), 1 unit = 1 m",
		is_equal_approx(float(wd["width_m"]), 120000.0) and is_equal_approx(float(wd["length_m"]), 110000.0)
		and MasterWorld.WIDTH_M == 120000.0 and MasterWorld.LENGTH_M == 110000.0,
		"%s x %s m" % [wd["width_m"], wd["length_m"]])
	var area := MasterWorld.WIDTH_M * MasterWorld.LENGTH_M / 1e6
	check("world area 13 200 km2", is_equal_approx(area, 13200.0) and is_equal_approx(float(wd["area_km2"]), 13200.0), "%.1f km2" % area)
	# the image is fitted without stretching: same metres per pixel in X and Z, full width, centred
	var c0 := MasterWorld.image_to_world(Vector2.ZERO)
	var c := MasterWorld.image_to_world(MasterWorld.IMAGE_PX)
	var ext := c - c0
	var fit: Dictionary = w.data["world"]["image_fit"]
	check("master map image fitted without stretching: 78.125 m/px in X and Z, 120 km wide, 80 km tall, centred (Z 15-95 km)",
		is_equal_approx(ext.x / MasterWorld.IMAGE_PX.x, ext.y / MasterWorld.IMAGE_PX.y) and is_equal_approx(ext.x, 120000.0)
		and c0.is_equal_approx(Vector2(0, 15000)) and c.is_equal_approx(Vector2(120000, 95000))
		and MasterWorld.world_to_image(c).is_equal_approx(MasterWorld.IMAGE_PX) and fit["mode"] == "isotropic"
		and is_equal_approx(float(fit["m_per_px"]), MasterWorld.IMAGE_M_PER_PX),
		"image corners -> %s .. %s (%.3f x %.3f m/px)" % [c0, c, ext.x / MasterWorld.IMAGE_PX.x, ext.y / MasterWorld.IMAGE_PX.y])


# ------------------------------------------------------------------ 2. sectors
func _test_sectors() -> void:
	var total := 0.0
	var gaps := 0
	for sz in MasterWorld.SECTORS_Z:
		for sx in MasterWorld.SECTORS_X:
			var r := MasterWorld.sector_rect(Vector2i(sx, sz))
			total += r.get_area()
			if sx > 0 and not is_equal_approx(MasterWorld.sector_rect(Vector2i(sx - 1, sz)).end.x, r.position.x):
				gaps += 1
			if sz > 0 and not is_equal_approx(MasterWorld.sector_rect(Vector2i(sx, sz - 1)).end.y, r.position.y):
				gaps += 1
	check("60 x 55 sectors of 2 x 2 km tile the world exactly (no gap, no overlap)",
		MasterWorld.SECTORS_X * MasterWorld.SECTORS_Z == 3300 and is_equal_approx(total / 1e6, 13200.0) and gaps == 0,
		"%d sectors, %.1f km2, %d gaps" % [MasterWorld.SECTORS_X * MasterWorld.SECTORS_Z, total / 1e6, gaps])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var bad := 0
	for i in 2000:
		var x := rng.randf_range(0.0, 120000.0)
		var z := rng.randf_range(0.0, 110000.0)
		if not MasterWorld.sector_rect(MasterWorld.sector_of(x, z)).grow(0.001).has_point(Vector2(x, z)):
			bad += 1
	var edges_ok := MasterWorld.sector_of(0, 0) == Vector2i(0, 0) and MasterWorld.sector_of(120000, 110000) == Vector2i(59, 54) \
		and MasterWorld.sector_of(2000, 0) == Vector2i(1, 0) and MasterWorld.sector_of(1999.99, 0) == Vector2i(0, 0)
	check("every point belongs to the sector that contains it; boundaries go to the next sector", bad == 0 and edges_ok,
		"%d of 2000 random points wrong" % bad)
	var ring := MasterWorld.sectors_around(61000.0, 55000.0, 3000.0)
	var ring_ok := ring.size() > 0 and ring[0] == MasterWorld.sector_of(61000.0, 55000.0) and ring.size() <= 16
	var corner := MasterWorld.sectors_around(500.0, 500.0, 3000.0)
	check("streaming ring: sectors within 3 km of the truck, nearest first, clipped at the world edge",
		ring_ok and corner.size() <= 4 and corner[0] == Vector2i(0, 0), "%d sectors mid-world, %d at the corner" % [ring.size(), corner.size()])


# ------------------------------------------------------------------ 3. places
const REGIONS := {
	"norte": ["puerto_montana", "pueblo_alto", "mirador_valle"],
	"noreste": ["mina_el_cobre", "villa_verde", "represa_norte"],
	"centro": ["ciudad_norte", "ciudad_central", "zona_industrial"],
	"sur": ["cantera_sur", "pueblo_rio", "parador_valle"],
	"costa_este": ["aeropuerto", "puerto_comercial", "ciudad_costera"],
}


func _p(id: String) -> Vector2:
	return w.place_position(id)


func _test_places() -> void:
	var missing := []
	var off := []
	for region in REGIONS:
		for id in REGIONS[region]:
			var p := w.place(id)
			if p.is_empty() or p["region"] != region:
				missing.append(id)
				continue
			var px: Array = p["image_px"]
			if not MasterWorld.image_to_world(Vector2(px[0], px[1])).is_equal_approx(Vector2(p["x"], p["z"])):
				off.append(id)
	check("all 15 places of the map, in their regions, at their map positions (image pixel -> master metres)",
		w.places.size() == 15 and missing.is_empty() and off.is_empty(), "missing %s, off %s" % [missing, off])
	var txt := ""
	for p in w.places:
		txt += "%s (%.1f, %.1f km); " % [p["name"], p["x"] / 1000.0, p["z"] / 1000.0]
	print("  places: " + txt)
	# relative positions read from the image
	var rel := {
		"Puerto de Montaña is the northernmost place": _p("puerto_montana").y < _min_z_except("puerto_montana"),
		"Puerto Comercial is the easternmost place": _p("puerto_comercial").x > _max_x_except("puerto_comercial"),
		"Parador del Valle is the southernmost place": _p("parador_valle").y > _max_z_except("parador_valle"),
		"Pueblo Alto is the westernmost place": _p("pueblo_alto").x < _min_x_except("pueblo_alto"),
		"Ciudad Norte north-west of Ciudad Central": _p("ciudad_norte").x < _p("ciudad_central").x and _p("ciudad_norte").y < _p("ciudad_central").y,
		"Zona Industrial between Ciudad Norte and Ciudad Central": _p("zona_industrial").x > _p("ciudad_norte").x and _p("zona_industrial").x < _p("ciudad_central").x,
		"Mina El Cobre north of Represa del Norte": _p("mina_el_cobre").y < _p("represa_norte").y,
		"Villa Verde west of Represa del Norte": _p("villa_verde").x < _p("represa_norte").x,
		"Aeropuerto south-west of Ciudad Central, north-west of Ciudad Costera": _p("aeropuerto").x < _p("ciudad_central").x and _p("aeropuerto").y > _p("ciudad_central").y and _p("aeropuerto").x < _p("ciudad_costera").x and _p("aeropuerto").y < _p("ciudad_costera").y,
		"Puerto Comercial north-east of Ciudad Costera": _p("puerto_comercial").x > _p("ciudad_costera").x and _p("puerto_comercial").y < _p("ciudad_costera").y,
		"Cantera Sur west of Pueblo del Río": _p("cantera_sur").x < _p("pueblo_rio").x,
		"Pueblo del Río north-west of Parador del Valle": _p("pueblo_rio").x < _p("parador_valle").x and _p("pueblo_rio").y < _p("parador_valle").y,
		"northern places in the north third, southern places in the south third": _all_z("norte", 15000.0, 15000.0 + 80000.0 / 3.0) and _all_z("sur", 15000.0 + 80000.0 * 0.45, 95000.0),
		"north-east and east-coast places in the east half": _all_x("noreste", 60000.0, 120000.0) and _all_x("costa_este", 60000.0, 120000.0),
	}
	var bad := []
	for k in rel:
		if not rel[k]:
			bad.append(k)
	check("relative positions as on the map (%d checks)" % rel.size(), bad.is_empty(), "wrong: %s" % [bad])
	# every place is on, or close to, the road network
	var far := []
	var worst := 0.0
	for p in w.places:
		worst = maxf(worst, float(p["node_distance_m"]))
		if float(p["node_distance_m"]) > 4000.0 or w.graph.adj[int(p["node"])].is_empty():
			far.append(p["id"])
	check("every place has a road access point (node of the network) within 4 km of its map symbol", far.is_empty(),
		"farthest %.1f km; too far %s" % [worst / 1000.0, far])


func _min_z_except(id: String) -> float:
	var m := INF
	for p in w.places:
		if p["id"] != id:
			m = minf(m, float(p["z"]))
	return m


func _max_z_except(id: String) -> float:
	var m := -INF
	for p in w.places:
		if p["id"] != id:
			m = maxf(m, float(p["z"]))
	return m


func _min_x_except(id: String) -> float:
	var m := INF
	for p in w.places:
		if p["id"] != id:
			m = minf(m, float(p["x"]))
	return m


func _max_x_except(id: String) -> float:
	var m := -INF
	for p in w.places:
		if p["id"] != id:
			m = maxf(m, float(p["x"]))
	return m


func _all_z(region: String, lo: float, hi: float) -> bool:
	for id in REGIONS[region]:
		if _p(id).y < lo or _p(id).y > hi:
			return false
	return true


func _all_x(region: String, lo: float, hi: float) -> bool:
	for id in REGIONS[region]:
		if _p(id).x < lo or _p(id).x > hi:
			return false
	return true


# ------------------------------------------------------------------ 4. geography (land cover)
func _test_land_cover() -> void:
	var n := w.land_cover_size
	check("land cover: 240 x 220 cells of 500 m over the whole world, 11 classes",
		n == Vector2i(240, 220) and w.land_cover_names.size() == 11, "%s cells" % n)
	# what lies at / next to each place (nearest cell of the class, in km)
	var near := [
		["Puerto Comercial on the sea", "puerto_comercial", "sea", 3000.0],
		["Ciudad Costera on the coast (the drawn city reaches the bay)", "ciudad_costera", "sea", 10000.0],
		["Ciudad Costera has beaches", "ciudad_costera", "beach", 8000.0],
		["Represa del Norte at the reservoir", "represa_norte", "lake_river", 3000.0],
		["Puerto de Montaña among snow peaks", "puerto_montana", "snow", 5000.0],
		["Ciudad Central is a city", "ciudad_central", "urban", 1000.0],
		["Zona Industrial is built up", "zona_industrial", "urban", 1500.0],
		["Cantera Sur is a quarry", "cantera_sur", "quarry", 2000.0],
		["Mina El Cobre is an open-pit mine", "mina_el_cobre", "quarry", 4000.0],
		["Pueblo del Río among fields", "pueblo_rio", "fields", 5000.0],
	]
	var bad := []
	var txt := ""
	for e in near:
		var p := _p(e[1])
		var d := w.distance_to_class(p.x, p.y, e[2], 15000.0)
		txt += "%s %.1f km; " % [e[0].get_slice(" (", 0), d / 1000.0]
		if d > e[3]:
			bad.append("%s (%s farther than %.0f km)" % [e[0], e[2], e[3] / 1000.0])
	check("geography at the places as on the map (nearest land cover of the right kind)", bad.is_empty(),
		txt + ("wrong: %s" % [bad] if not bad.is_empty() else ""))
	var shares := {
		"Ciudad Central": w.land_cover_share(_p("ciudad_central").x, _p("ciudad_central").y, 4000.0, "urban"),
		"Cantera Sur": w.land_cover_share(_p("cantera_sur").x, _p("cantera_sur").y, 4000.0, "quarry"),
	}
	print("  share within 4 km: Ciudad Central urban %.0f %%, Cantera Sur quarry %.0f %%" % [shares["Ciudad Central"] * 100.0, shares["Cantera Sur"] * 100.0])
	# coastline east and south-west, snow only in the north
	var sea_e := 0
	var snow_s := 0
	var snow_n := 0
	for cz in n.y:
		for cx in n.x:
			var x := (cx + 0.5) * 500.0
			var z := (cz + 0.5) * 500.0
			var c := w.land_cover_at(x, z)
			if c == "sea" and x > 90000.0:
				sea_e += 1
			if c == "snow":
				if z < 30000.0:
					snow_n += 1
				else:
					snow_s += 1
	check("sea along the east coast; snow mostly in the northern range (z < 30 km)", sea_e > 1500 and snow_n > 2 * snow_s,
		"east sea %d cells (%.0f km2); snow north %d / elsewhere %d cells" % [sea_e, sea_e * 0.25, snow_n, snow_s])


# ------------------------------------------------------------------ 5. road graph
func _test_graph() -> void:
	var g := w.graph
	var ids := {}
	var bad := []
	for i in g.seg_id.size():
		var problems := []
		if ids.has(g.seg_id[i]):
			problems.append("duplicate id")
		ids[g.seg_id[i]] = true
		if not g.seg_cat[i] in MasterRoadGraph.CATEGORIES:
			problems.append("category")
		var pts := g.seg_points[i]
		if pts[0] != g.node_pos[g.seg_a[i]] or pts[pts.size() - 1] != g.node_pos[g.seg_b[i]]:
			problems.append("ends not on its nodes")
		if absf(MasterRoadGraph.polyline_length(pts) - g.seg_len[i]) > maxf(1.0, g.seg_len[i] * 0.002):
			problems.append("length")
		if g.seg_speed[i] <= 0.0 or g.seg_truck_speed[i] <= 0.0 or g.seg_truck_speed[i] > g.seg_speed[i]:
			problems.append("speed")
		if g.seg_lanes[i] != (2 if g.seg_cat[i] == "highway" else 1):
			problems.append("lanes")
		if g.seg_dir[i] != "both" or g.seg_a[i] == g.seg_b[i]:
			problems.append("direction")
		for p in pts:
			if not MasterWorld.contains(p.x, p.y):
				problems.append("outside the world")
				break
		if not problems.is_empty():
			bad.append("%s %s" % [g.seg_id[i], problems])
	check("every road segment: unique id, start/end nodes, category, length = its polyline, speed limits, lanes (2+2 highway, 1+1 others), direction, inside the world",
		bad.is_empty() and g.seg_id.size() > 50, "%d segments, %d nodes; bad %s" % [g.seg_id.size(), g.node_pos.size(), bad])
	var comps := g.components()
	check("one connected road network (every road reachable from every other)", comps.size() == 1,
		"%d components, sizes %s" % [comps.size(), comps.map(func(c): return c.size())])
	var km := g.km_by_category()
	var tgt: Dictionary = w.data["target_km"]
	var txt := ""
	for c in MasterRoadGraph.CATEGORIES:
		txt += "%s %.1f km (map legend %d km, %+.0f %%); " % [c, km[c], tgt[c], 100.0 * (km[c] / float(tgt[c]) - 1.0)]
	txt += "total %.1f km (legend 1226 km)" % km["total"]
	print("  traced road lengths: " + txt)
	# the road graph is the approved V2.0 one: same nodes, segments, ids and connections (only the
	# image fit changed, so the coordinates and lengths changed; lengths are reported, not forced)
	var same := true
	var why := ""
	var old = JSON.parse_string(FileAccess.get_file_as_string("res://source_originals/master_map_v2/backup_v2.0_stretched/master_map_v2.json"))
	if not old is Dictionary:
		same = false
		why = "V2.0 backup missing"
	else:
		same = old["segments"].size() == g.seg_id.size() and old["nodes"].size() == g.node_pos.size()
		for i in mini(old["segments"].size(), g.seg_id.size()):
			var o: Dictionary = old["segments"][i]
			if o["id"] != g.seg_id[i] or int(o["a"]) != g.seg_a[i] or int(o["b"]) != g.seg_b[i] or o["category"] != g.seg_cat[i]:
				same = false
				why += "%s " % o["id"]
		for p in w.places:
			var op: Dictionary = {}
			for q in old["places"]:
				if q["id"] == p["id"]:
					op = q
			if op.is_empty() or int(op["node"]) != int(p["node"]) or op["image_px"] != p["image_px"] or not is_equal_approx(float(op["x"]), float(p["x"])):
				same = false
				why += "%s " % p["id"]
	check("road graph identical to the approved V2.0 (69 nodes, 82 segments, ids, ends, categories); places on the same map pixels and the same X",
		same, "%s; lengths now: %s" % [why if why != "" else "identical", txt])
	var data_km: Dictionary = w.data["traced_km"]
	var agree := true
	for c in MasterRoadGraph.CATEGORIES:
		agree = agree and absf(float(data_km[c]) - km[c]) < 0.05
	check("road kilometres computed in Godot = kilometres of the tracing tool", agree, "%s" % [data_km])
	var deg1 := 0
	for i in g.node_pos.size():
		if g.adj[i].size() == 1:
			deg1 += 1
	print("  road ends (dead ends: map edge, mine, viewpoint, tunnel portal, ...): %d" % deg1)


# ------------------------------------------------------------------ 6. bridges and tunnels
func _test_bridges_tunnels() -> void:
	var g := w.graph
	var nb := 0
	var bad := []
	var wet := 0
	for i in g.seg_id.size():
		for b in g.seg_bridges[i]:
			nb += 1
			if b[0] < 0.0 or b[1] > g.seg_len[i] + 0.1 or b[1] <= b[0]:
				bad.append(g.seg_id[i])
			var mid := _point_along(g.seg_points[i], (b[0] + b[1]) * 0.5)
			var dw := minf(w.distance_to_class(mid.x, mid.y, "lake_river", 1500.0), w.distance_to_class(mid.x, mid.y, "sea", 1500.0))
			if dw <= 1500.0:
				wet += 1
	check("bridges: on their road, inside it (connected at both ends), next to water of the land cover (500 m cells)", nb >= 6 and bad.is_empty() and wet == nb,
		"%d bridges, %d with river, lake or sea within 1.5 km; bad %s" % [nb, wet, bad])
	var nt := 0
	var tb := []
	for i in g.seg_id.size():
		for t in g.seg_tunnels[i]:
			nt += 1
			if t["from_m"] < 0.0 or t["to_m"] > g.seg_len[i] + 0.1 or t["to_m"] <= t["from_m"]:
				tb.append(g.seg_id[i])
	check("tunnels drawn on the map (2 portals) are on their highway, inside it", nt == 2 and tb.is_empty(), "%d tunnels; bad %s" % [nt, tb])


func _point_along(pts: PackedVector2Array, d: float) -> Vector2:
	var acc := 0.0
	for i in range(1, pts.size()):
		var l := pts[i - 1].distance_to(pts[i])
		if acc + l >= d:
			return pts[i - 1].lerp(pts[i], (d - acc) / maxf(l, 1e-6))
		acc += l
	return pts[pts.size() - 1]


# ------------------------------------------------------------------ 7. GPS
func _test_gps() -> void:
	var g := w.graph
	var n := 0
	var fails_ := []
	var shorter := []
	var broken := []
	var t0 := Time.get_ticks_usec()
	var longest := {}
	for a in w.places:
		for b in w.places:
			if a == b:
				continue
			n += 1
			var r := g.route(int(a["node"]), int(b["node"]), "time")
			if not r.found:
				fails_.append("%s->%s" % [a["id"], b["id"]])
				continue
			var straight := g.node_pos[int(a["node"])].distance_to(g.node_pos[int(b["node"])])
			if r.length_m + 1.0 < straight:
				shorter.append("%s->%s" % [a["id"], b["id"]])
			var nodes: PackedInt32Array = r.nodes
			var segs: PackedInt32Array = r.segments
			for k in segs.size():
				var s := segs[k]
				if not ((g.seg_a[s] == nodes[k] and g.seg_b[s] == nodes[k + 1]) or (g.seg_b[s] == nodes[k] and g.seg_a[s] == nodes[k + 1])):
					broken.append("%s->%s" % [a["id"], b["id"]])
					break
			if longest.is_empty() or r.length_m > longest["len"]:
				longest = {"len": r.length_m, "t": r.time_s, "a": a["name"], "b": b["name"]}
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	check("GPS: a route between every pair of the 15 places (210 routes), continuous, never shorter than the straight line",
		n == 210 and fails_.is_empty() and shorter.is_empty() and broken.is_empty(),
		"%d routes in %.0f ms (%.2f ms each); longest %s -> %s %.1f km, %.0f min; no route %s; too short %s; broken %s" % [
			n, ms, ms / n, longest.get("a", ""), longest.get("b", ""), longest.get("len", 0.0) / 1000.0, longest.get("t", 0.0) / 60.0, fails_, shorter, broken])
	# A* gives the same cost as a plain Dijkstra search (heuristic admissible)
	var diff := 0
	for a in w.places:
		for b in w.places:
			if a == b:
				continue
			for mode in ["time", "distance"]:
				var r1 := g.route(int(a["node"]), int(b["node"]), mode, true)
				var r2 := g.route(int(a["node"]), int(b["node"]), mode, false)
				var c1: float = r1.time_s if mode == "time" else r1.length_m
				var c2: float = r2.time_s if mode == "time" else r2.length_m
				if absf(c1 - c2) > 0.01:
					diff += 1
	check("GPS: A* finds the optimal route (same as Dijkstra) by time and by distance", diff == 0, "%d of 420 differ" % diff)
	# the shortest route is never longer than the fastest one, and the fastest never slower
	var r_t := g.route(int(w.place("pueblo_alto")["node"]), int(w.place("ciudad_costera")["node"]), "time")
	var r_d := g.route(int(w.place("pueblo_alto")["node"]), int(w.place("ciudad_costera")["node"]), "distance")
	var line := g.route_polyline(r_t)
	check("GPS: fastest vs shortest (Pueblo Alto -> Ciudad Costera), route drawn as one continuous line",
		r_d.length_m <= r_t.length_m + 0.1 and r_t.time_s <= r_d.time_s + 0.1 and line.size() > 10
		and absf(MasterRoadGraph.polyline_length(line) - r_t.length_m) < 1.0,
		"fastest %.1f km %.0f min via %s; shortest %.1f km %.0f min" % [r_t.length_m / 1000.0, r_t.time_s / 60.0,
			_roads_of(r_t), r_d.length_m / 1000.0, r_d.time_s / 60.0])


func _roads_of(r: Dictionary) -> String:
	var out := PackedStringArray()
	for s in r.segments:
		var rd: String = w.graph.seg_road[s]
		if out.is_empty() or out[out.size() - 1] != rd:
			out.append(rd)
	return " ".join(out)
