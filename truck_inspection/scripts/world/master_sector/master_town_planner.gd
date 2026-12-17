## The town layout of one master sector (runs on a worker thread, right after the sector's
## terrain): the town streets (a 128 m grid in the urban zones, joined to the map's roads) and the
## plots between them, each with an asphalt access road to the nearest road or street. There are
## alpine buildings of the plot's kind (AlpineBuildings: chalets, stone houses, apartments, hotels,
## shops, restaurants, workshops, barns, farms, warehouses, industry, fuel stations, a truck stop). The urban land cover decides WHERE, the distance to the places of the map decides the
## size of the plots (narrow in the centres, large in the industrial estates, farmyards on the
## farmland). Plot ground is marked 2 in MasterTileTerrain.blocked, streets and access roads 1.
class_name MasterTownPlanner
extends RefCounted

const CELL := 8 ## grid vertices between urban sites (64 m)
const FARM_CELL := 32 ## grid vertices between farm candidates (256 m)
const ROAD_CELL := 64.0 ## grid of road samples for the access roads
const ACCESS_MAX := 260.0 ## no access road longer than this (m)
const STREET := 128.0 ## town streets on a master-aligned grid (continuous across sectors)
const STREET_W := 7.0
const STREET_STEP := 4.0

var t: MasterTileTerrain
var set: TownLayout
var paved: Array
var places: Array
var rng := RandomNumberGenerator.new()
var placed := [] ## [centre Vector2, radius] of the plots
var bridge_grid := {} ## Vector2i -> [[Vector2 centre, half paved width]] (bridge decks)
var road_grid := {} ## Vector2i -> [[Vector2 centre, half paved width]] (roads, then the access roads)
var street_grid := {} ## Vector2i -> [[Vector2, half width]]: the town streets (plots keep off)
var _last_hi := 0.0 ## highest ground under the last footprint tested
var requests := [] ## access roads to lay: [p, yaw, footprint, width, index in placed]


## Places that shape the zones: [{"pos": master Vector2, "kind"}].
static func centres(p_places: Array, p_sites: Array = []) -> Array:
	var out := []
	# the picture's fuel stations (Swiss Alpine Map): one fuel station at each symbol
	for st in p_sites:
		if str(st["kind"]) == "fuel":
			out.append({"pos": Vector2(float(st["x"]), float(st["z"])), "kind": "fuel_site", "name": str(st["id"])})
	for p in p_places:
		# the Swiss map's kinds: cities and villages are the urban centres, the industrial estate
		# makes a logistics zone, the passes and the service area are not towns
		var k := str(p["kind"])
		k = {"village": "town", "industrial": "logistics"}.get(k, k)
		if k in ["city", "town", "logistics", "service"]:
			out.append({"pos": Vector2(float(p["x"]), float(p["z"])), "kind": k, "name": str(p["name"])})
	return out


static func plan(p_t: MasterTileTerrain, p_paved: Array, p_places: Array, roads: Array = []) -> TownLayout:
	var pl := MasterTownPlanner.new()
	pl.t = p_t
	pl.paved = p_paved
	pl.places = p_places
	pl.set = TownLayout.new()
	pl.rng.seed = hash(p_t.sector) + 17
	pl._sample_roads(roads)
	pl._run()
	return pl.set


func _run() -> void:
	t.blocked.resize(t.n * t.n)
	t.blocked.fill(0)
	_streets()
	_service_sites()
	for j in range(4, t.n - 4, CELL):
		for i in range(4, t.n - 4, CELL):
			var k := j * t.n + i
			var gm := Vector2(t.origin.x + i * t.spacing, t.origin.y + j * t.spacing) + t.master_origin
			# the map's city and town names are printed over their centres, so the image shows
			# no urban cover there: the centres are urban by definition
			# settlements only around the places of IMAGE 3, as large as IMAGE 1 draws them: the
			# image's grey and red marks elsewhere are yards, roads and symbols, not towns
			var cu := _centre_urban(gm)
			var u := maxf(cu, t.urban[k] * 0.9) if cu > 0.0 else 0.0
			if u < 0.45 or rng.randf() > u:
				continue
			var x := t.origin.x + (i + rng.randf_range(-2.0, 2.0)) * t.spacing
			var z := t.origin.y + (j + rng.randf_range(-2.0, 2.0)) * t.spacing
			var zone := _zone(Vector2(x, z) + t.master_origin)
			_site(Vector2(x, z), zone)
			# denser blocks in the city: more plots around the site
			var extra := int({"core": 3, "inner": 2, "outer": 1, "town_centre": 1}.get(zone, 0))
			for q in extra:
				_site(Vector2(x, z) + Vector2(rng.randf_range(-26.0, 26.0), rng.randf_range(-26.0, 26.0)), zone)
	# farmyards on open farmland
	for j in range(FARM_CELL / 2, t.n - 8, FARM_CELL):
		for i in range(FARM_CELL / 2, t.n - 8, FARM_CELL):
			var k := j * t.n + i
			# a few farmsteads on the open meadows (IMAGE 1's scattered red roofs), not everywhere
			if t.urban[k] > 0.2 or t.forest[k] > 0.3 or t.field[k] < 0.5 or rng.randf() > 0.05:
				continue
			var p := Vector2(t.origin.x + (i + rng.randf_range(-6.0, 6.0)) * t.spacing, t.origin.y + (j + rng.randf_range(-6.0, 6.0)) * t.spacing)
			if t.distance_to_road(p.x, p.y) < 30.0: # (road_dist is only known up to ~60 m from a road)
				continue
			_place(p, AlpineBuildings.footprint("farm", rng), 20.0, 4.0, "farm")
	_lay_access()


func _centre_urban(m: Vector2) -> float:
	var u := 0.0
	for c in places:
		var d := m.distance_to(c["pos"] as Vector2)
		match str(c["kind"]):
			"city":
				u = maxf(u, 0.95 if d < 420.0 else (0.6 if d < 800.0 else 0.0))
			"town":
				u = maxf(u, 0.8 if d < 160.0 else (0.5 if d < 260.0 else 0.0))
			"logistics":
				u = maxf(u, 0.85 if d < 380.0 else 0.0)
	return u


func _zone(m: Vector2) -> String:
	var best := "sprawl"
	for c in places:
		var d := m.distance_to(c["pos"] as Vector2)
		match str(c["kind"]):
			# alpine towns are small: a compact core, a ring of houses, chalets beyond
			"city":
				if d < 380.0:
					return "core"
				if d < 800.0:
					best = "inner"
				elif d < 1300.0 and best not in ["inner"]:
					best = "outer"
				elif d < 2000.0 and best == "sprawl":
					best = "edge"
			"town":
				if d < 260.0:
					return "town_centre"
				if d < 800.0 and best in ["sprawl", "edge"]:
					best = "town"
			"logistics":
				if d < 1200.0 and best in ["sprawl", "edge", "outer"]:
					best = "logistics"
	return best


func _near_city(m: Vector2) -> bool:
	for c in places:
		if str(c["kind"]) in ["city", "logistics"] and m.distance_to(c["pos"] as Vector2) < 650.0:
			return true
	return false


## Picks one of the zone's types from [[type, weight], ...].
func _pick(table: Array) -> String:
	var r := rng.randf()
	for e in table:
		r -= float(e[1])
		if r <= 0.0:
			return str(e[0])
	return str(table[-1][0])


## One urban site: the zone picks the building (and its real size: a truck is 16.5 m long and
## 4 m tall, a chalet 12 m wide and 10-12 m to the ridge), turned to the road. The kind of each
## plot is the building AlpineBuildings puts on it.
func _site(p: Vector2, zone: String) -> void:
	var kind := "chalet"
	match zone:
		"core":
			kind = _pick([["hotel", 0.2], ["apartments", 0.24], ["shop", 0.22], ["restaurant", 0.14], ["chalet_big", 0.2]])
		"inner":
			kind = _pick([["chalet", 0.34], ["apartments", 0.2], ["shop", 0.14], ["restaurant", 0.08], ["hotel", 0.08], ["chalet_big", 0.08], ["workshop", 0.08]])
		"outer":
			kind = _pick([["chalet", 0.5], ["house", 0.24], ["apartments", 0.1], ["workshop", 0.08], ["barn", 0.08]])
		"town_centre":
			kind = _pick([["chalet", 0.26], ["house", 0.2], ["shop", 0.18], ["restaurant", 0.14], ["hotel", 0.1], ["chalet_big", 0.12]])
		"town":
			kind = _pick([["chalet", 0.52], ["house", 0.3], ["barn", 0.12], ["workshop", 0.06]])
		"edge", "sprawl":
			kind = _pick([["chalet", 0.34], ["barn", 0.3], ["workshop", 0.2], ["warehouse", 0.16]])
		"logistics":
			kind = _pick([["warehouse", 0.42], ["industrial", 0.3], ["workshop", 0.28]])
	var fp: Vector2 = AlpineBuildings.footprint(kind, rng)
	match kind:
		"chalet", "house":
			# two or three houses along the street
			var yaw := _face_road(p)
			var along := Vector2(cos(yaw), -sin(yaw))
			var n := rng.randi_range(2, 3)
			for q in n:
				var f2: Vector2 = AlpineBuildings.footprint(kind, rng)
				_place(p + along * (q - (n - 1) * 0.5) * (f2.x + 9.0), f2, 6.0, 3.5, kind)
		"warehouse", "industrial":
			_place(p, fp, 14.0, 8.0, kind)
		"workshop", "barn":
			_place(p, fp, 10.0, 6.0, kind)
		_:
			_place(p, fp, 5.0, 5.0, kind)


## The fuel stations: at each fuel symbol of the map (beside its road), or (maps without symbols)
## at the edge of each city on its busiest road; a truck stop at a service area: placed first,
## before the houses take the space.
func _service_sites() -> void:
	var symbols := places.any(func(c: Dictionary) -> bool: return str(c["kind"]) == "fuel_site")
	for c in places:
		var k := str(c["kind"])
		if k not in ["city", "service", "logistics", "fuel_site"] or (k == "city" and symbols):
			continue
		var m: Vector2 = c["pos"]
		for attempt in 10:
			var ang := attempt * 0.63 + float(hash(c["name"]) % 100) * 0.06
			var reach: float = float({"city": 700.0, "service": 60.0, "logistics": 500.0, "fuel_site": 0.0}[k]) + attempt * (12.0 if k == "fuel_site" else 40.0)
			var q: Vector2 = m + Vector2(cos(ang), sin(ang)) * reach - t.master_origin
			if not t.rect().grow(-60.0).has_point(q):
				continue
			var d := t.distance_to_road(q.x, q.y)
			if d > 50.0:
				var nr := _nearest_road(q, 300.0)
				if nr.is_empty():
					continue
				q = (nr[0] as Vector2) + (q - (nr[0] as Vector2)).normalized() * 40.0
			var kind := "truck_stop" if k == "service" else "fuel"
			var before := placed.size()
			_place(q, AlpineBuildings.footprint(kind, rng), 3.0, 8.0, kind)
			if placed.size() > before:
				break


## A plot of footprint fp (w, d) at p facing the road, setback metres from the road edge, when the
## ground is fit and the place is free; its access road (access_w m wide) is laid later.
func _place(p: Vector2, fp: Vector2, setback: float, access_w: float, kind: String) -> void:
	var yaw := _face_road(p)
	var front := Vector2(sin(yaw), cos(yaw))
	# keep the front `setback` metres from the road edge (push the site back from the road)
	var rd := t.distance_to_road(p.x, p.y)
	var need := fp.y * 0.5 + setback
	if rd < need:
		p -= front * (need - rd + 2.0)
	# and `setback` metres from the nearest town street
	var ns := _nearest_in(street_grid, p, need + STREET_W)
	if not ns.is_empty():
		var away: Vector2 = p - (ns[0] as Vector2)
		var ds := away.length() - float(ns[1])
		if ds < need and away.length() > 0.1:
			p += away.normalized() * (need - ds + 1.0)
	var radius := fp.length() * 0.5
	if not t.rect().grow(-radius - 4.0).has_point(p):
		return # stays inside its sector (the neighbour plans its own side)
	if not _free(p, radius, setback * 0.5) or not _street_clear(p, yaw, fp, 2.0):
		return
	var xf := _ground_xf(p, yaw, fp)
	if xf == Transform3D():
		return
	var top := _last_hi
	# every corner and edge midpoint off the road and dry
	var basis := Basis(Vector3.UP, yaw)
	for c in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
		var q3 := basis * Vector3(c.x * fp.x * 0.5, 0, c.z * fp.y * 0.5)
		var q := p + Vector2(q3.x, q3.z)
		if t.distance_to_road(q.x, q.y) < 3.0 or _sdf_at(q) < 12.0:
			return
		if not _nearest_in(bridge_grid, q, 8.0).is_empty() or not _nearest_in(road_grid, q, 3.0).is_empty():
			return # under a bridge, or on a road the terrain grid does not know here
	set.add_lot(p, fp, yaw, kind, xf.origin.y, top)
	placed.append([p, radius])
	_block(p, yaw, fp)
	if access_w > 0.0:
		requests.append([p, yaw, fp, access_w, placed.size() - 1])


## Yaw that turns the front (+Z) towards the nearest road: the slope of the road distance near a
## road, else the direction of the nearest road sample, else one of the four directions.
func _face_road(p: Vector2) -> float:
	var e := 12.0
	var gx := t.distance_to_road(p.x + e, p.y) - t.distance_to_road(p.x - e, p.y)
	var gz := t.distance_to_road(p.x, p.y + e) - t.distance_to_road(p.x, p.y - e)
	var g := Vector2(gx, gz)
	if t.distance_to_road(p.x, p.y) < 50.0 and g.length() > 0.5:
		var f := -g.normalized()
		return atan2(f.x, f.y)
	var nr := _nearest_road(p, 220.0)
	if not nr.is_empty():
		var f2 := ((nr[0] as Vector2) - p).normalized()
		return atan2(f2.x, f2.y) + rng.randf_range(-0.05, 0.05)
	return rng.randi_range(0, 3) * PI * 0.5 + rng.randf_range(-0.1, 0.1)


# ------------------------------------------------------------------ access roads

## Road centre samples near the sector (every 2nd row of each road but on bridges and in tunnels:
## no access road joins those), in a 64 m grid. A divided road is joined at its outer edge (in and
## out to the right, the median barrier stays closed).
func _sample_roads(roads: Array) -> void:
	var box := t.rect().grow(ACCESS_MAX + 80.0)
	for r: RoadPath in roads:
		var hw := r.profile.paved_half_width()
		for i in range(0, r.row_pos.size(), 2):
			var q := Vector2(r.row_pos[i].x, r.row_pos[i].z)
			if not box.has_point(q):
				continue
			if (r.row_flags[i] & RoadPath.BRIDGE) != 0:
				# no access road joins a bridge, and no house stands under one (the terrain has no
				# road distance there: the bridge does not conform the ground)
				var bkey := Vector2i(floori(q.x / ROAD_CELL), floori(q.y / ROAD_CELL))
				if not bridge_grid.has(bkey):
					bridge_grid[bkey] = []
				bridge_grid[bkey].append([q, hw])
				continue
			if (r.row_flags[i] & RoadPath.TUNNEL) != 0:
				continue
			var key := Vector2i(floori(q.x / ROAD_CELL), floori(q.y / ROAD_CELL))
			if not road_grid.has(key):
				road_grid[key] = []
			road_grid[key].append([q, hw])


## [centre Vector2, half paved width] of the nearest usable road sample within max_d, or [].
func _nearest_road(p: Vector2, max_d: float) -> Array:
	return _nearest_in(road_grid, p, max_d)


func _nearest_in(grid: Dictionary, p: Vector2, max_d: float) -> Array:
	var best := []
	var bd := max_d
	var c := Vector2i(floori(p.x / ROAD_CELL), floori(p.y / ROAD_CELL))
	var reach := ceili(max_d / ROAD_CELL)
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			for e in grid.get(c + Vector2i(dx, dz), []):
				var d := (e[0] as Vector2).distance_to(p) - float(e[1])
				if d < bd:
					bd = d
					best = e
	return best


## The access roads as a network: the plots nearest to a road are joined first, each new
## access road becomes something the next ones can join (a plot far from the roads of the
## map joins its neighbour's access road); two passes.
func _why(reason: String) -> void:
	set.access_fail[reason] = int(set.access_fail.get(reason, 0)) + 1


func _lay_access() -> void:
	var todo := []
	for r in requests:
		var nr := _nearest_road(r[0], 2000.0)
		todo.append([r, (nr[0] as Vector2).distance_to(r[0]) if not nr.is_empty() else INF])
	todo.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) < float(b[1]))
	for pass_n in 2:
		var left := []
		for e in todo:
			var r: Array = e[0]
			if not _access(r[0], r[1], r[2], r[3], r[4]):
				left.append(e)
		todo = left
	set.access_missing = todo.size()


## An asphalt access road from the plot's side that faces the nearest road to that road's
## edge, draped on the terrain (a few centimetres above it), when it is short, dry and crosses no
## other plot. The trees stay off it.
func _access(p: Vector2, yaw: float, fp: Vector2, w: float, own: int) -> bool:
	var nr := _nearest_road(p, ACCESS_MAX + fp.length() * 0.5)
	if nr.is_empty():
		_why("no road within reach")
		return false
	var c: Vector2 = nr[0]
	var hw: float = nr[1]
	var d := c - p
	if d.length() < 1.0:
		return false
	# where the line to the road leaves the footprint
	var right := Vector2(cos(yaw), -sin(yaw))
	var front := Vector2(sin(yaw), cos(yaw))
	var dl := Vector2(d.dot(right), d.dot(front))
	var k := minf(fp.x * 0.5 / maxf(absf(dl.x), 1e-3), fp.y * 0.5 / maxf(absf(dl.y), 1e-3))
	var a := p + d * k
	var b := c - d.normalized() * (hw - 0.3) # just onto the paved edge
	var ln := a.distance_to(b)
	if ln < 2.0 or ln > ACCESS_MAX or (b - a).dot(d) <= 0.0:
		if ln >= 2.0:
			_why("too long" if ln > ACCESS_MAX else "road behind the wall")
		return ln < 2.0 # already touching
	var dir := (b - a) / ln
	# no other plot in the way, dry ground
	for q in placed.size():
		if q == own:
			continue
		var c2: Vector2 = placed[q][0]
		var cp := Geometry2D.get_closest_point_to_segment(c2, a, b)
		if cp.distance_to(c2) < float(placed[q][1]) * 0.75 + w * 0.5:
			_why("another plot in the way")
			return false
	var n := maxi(int(ceilf(ln / 4.0)), 1)
	for q in n + 1:
		if _sdf_at(a + dir * ln * q / n) < 4.0:
			_why("water")
			return false
	_strip(a, b, w, 0.12 + float(set.access_count % 3) * 0.008) # where two meet, one is on top (no flicker)
	set.access_m += ln
	set.access_count += 1
	_add_samples(road_grid, a, b, w * 0.5, 6.0) # the next plots can join this access road
	return true


## An asphalt strip from a to b, w metres wide, draped on the terrain `lift` metres above it.
func _strip(a: Vector2, b: Vector2, w: float, lift: float) -> void:
	var ln := a.distance_to(b)
	var dir := (b - a) / ln
	var n := maxi(int(ceilf(ln / 4.0)), 1)
	var side := Vector2(-dir.y, dir.x) * w * 0.5
	var md := set.streets
	var base := md.vertex_count()
	for q in n + 1:
		var m := a + dir * ln * q / n
		for sg in [-1.0, 1.0]:
			var v: Vector2 = m + side * sg
			md.add_vertex(Vector3(v.x, t.height_at(v.x, v.y) + lift, v.y), Vector3.UP, Vector2(sg * w * 0.5, ln * q / n), Color.WHITE)
		if q > 0:
			var i := base + (q - 1) * 2
			md.add_tri(i, i + 3, i + 1) # clockwise seen from above (front face)
			md.add_tri(i, i + 2, i + 3)
	_block_strip(a, b, w * 0.5 + 2.0)


func _add_samples(grid: Dictionary, a: Vector2, b: Vector2, hw: float, step: float) -> void:
	var ln := a.distance_to(b)
	var sk := 0.0
	while true:
		var q := a.lerp(b, minf(sk / maxf(ln, 0.001), 1.0))
		var key := Vector2i(floori(q.x / ROAD_CELL), floori(q.y / ROAD_CELL))
		if not grid.has(key):
			grid[key] = []
		grid[key].append([q, hw])
		if sk >= ln:
			break
		sk = minf(sk + step, ln)


# ------------------------------------------------------------------ town streets

## Streets of the towns and the city: lines of a 128 m grid aligned to the master map (so they go
## on across sector borders), laid where the ground is urban and dry, off the paved areas and the
## airfield; a street stops at the edge of a road of the map (it joins it there). Plots are
## placed between them, facing them, and their access roads join them.
func _streets() -> void:
	var r := t.rect()
	var mo := t.master_origin
	for axis in 2:
		var lo := (r.position.x if axis == 0 else r.position.y) + (mo.x if axis == 0 else mo.y)
		var hi := (r.end.x if axis == 0 else r.end.y) + (mo.x if axis == 0 else mo.y)
		var g := ceili(lo / STREET)
		while g * STREET <= hi:
			var line := g * STREET - (mo.x if axis == 0 else mo.y) # local coordinate of the line
			var run_start := Vector2.INF
			var last := Vector2.INF
			var w0 := (r.position.y if axis == 0 else r.position.x)
			var w1 := (r.end.y if axis == 0 else r.end.x)
			var w := w0
			while w <= w1 + 0.01:
				var q := Vector2(line, w) if axis == 0 else Vector2(w, line)
				var ok := _street_ok(q)
				if ok:
					if run_start == Vector2.INF:
						run_start = q
					last = q
				if (not ok or w + STREET_STEP > w1 + 0.01) and run_start != Vector2.INF:
					if run_start.distance_to(last) >= 24.0:
						_strip(run_start, last, STREET_W, 0.15 + axis * 0.01)
						_add_samples(road_grid, run_start, last, STREET_W * 0.5, 6.0)
						_add_samples(street_grid, run_start, last, STREET_W * 0.5, 4.0)
						set.streets_m += run_start.distance_to(last)
					run_start = Vector2.INF
				w += STREET_STEP
			g += 1


func _street_ok(q: Vector2) -> bool:
	var i := clampi(int(round((q.x - t.origin.x) / t.spacing)), 0, t.n - 1)
	var j := clampi(int(round((q.y - t.origin.y) / t.spacing)), 0, t.n - 1)
	var m := q + t.master_origin
	if not _near_city(m): # a street grid in the cities only (the villages line their roads)
		return false
	if t.distance_to_road(q.x, q.y) < 1.5 or _sdf_at(q) < 10.0:
		return false
	return not in_areas(paved, q, 6.0)


## No town street within `margin` m of the footprint.
func _street_clear(p: Vector2, yaw: float, fp: Vector2, margin: float) -> bool:
	var reach := fp.length() * 0.5 + STREET_W + margin
	var c := Vector2i(floori(p.x / ROAD_CELL), floori(p.y / ROAD_CELL))
	var cells := ceili(reach / ROAD_CELL)
	var right := Vector2(cos(yaw), -sin(yaw))
	var front := Vector2(sin(yaw), cos(yaw))
	for dz in range(-cells, cells + 1):
		for dx in range(-cells, cells + 1):
			for e in street_grid.get(c + Vector2i(dx, dz), []):
				var d: Vector2 = (e[0] as Vector2) - p
				var hw: float = e[1]
				if absf(d.dot(right)) < fp.x * 0.5 + hw + margin and absf(d.dot(front)) < fp.y * 0.5 + hw + margin:
					return false
	return true


func _block_strip(a: Vector2, b: Vector2, r: float) -> void:
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(r, r)
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(r, r)
	for j in range(clampi(int((lo.y - t.origin.y) / t.spacing), 0, t.n - 1), clampi(int((hi.y - t.origin.y) / t.spacing) + 1, 0, t.n - 1) + 1):
		for i in range(clampi(int((lo.x - t.origin.x) / t.spacing), 0, t.n - 1), clampi(int((hi.x - t.origin.x) / t.spacing) + 1, 0, t.n - 1) + 1):
			var q := Vector2(t.origin.x + i * t.spacing, t.origin.y + j * t.spacing)
			if Geometry2D.get_closest_point_to_segment(q, a, b).distance_to(q) < r:
				t.blocked[j * t.n + i] = 1


# ------------------------------------------------------------------ ground, space

## Base transform on the lowest corner of the footprint; identity when the ground is too steep.
func _ground_xf(p: Vector2, yaw: float, fp: Vector2) -> Transform3D:
	var basis := Basis(Vector3.UP, yaw)
	var lo := INF
	var hi := -INF
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2.ZERO]:
		var q3 := basis * Vector3(c.x * fp.x * 0.5, 0, c.y * fp.y * 0.5)
		var h := t.height_at(p.x + q3.x, p.y + q3.z)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	if hi - lo > clampf(fp.length() * 0.1, 2.0, 4.5):
		return Transform3D()
	_last_hi = hi
	return Transform3D(basis, Vector3(p.x, lo, p.y))


func _sdf_at(p: Vector2) -> float:
	var i := clampi(int(round((p.x - t.origin.x) / t.spacing)), 0, t.n - 1)
	var j := clampi(int(round((p.y - t.origin.y) / t.spacing)), 0, t.n - 1)
	return t.sdf[j * t.n + i]


func _free(p: Vector2, radius: float, gap: float) -> bool:
	for e in placed:
		if p.distance_to(e[0] as Vector2) < radius + float(e[1]) + gap:
			return false
	return not in_areas(paved, p, radius + 30.0)


## Marks the grid vertices of a plot (+3 m) with 2: no trees there (bushes and grass only).
func _block(p: Vector2, yaw: float, fp: Vector2) -> void:
	var r := fp.length() * 0.5 + 3.0
	var i0 := clampi(int((p.x - r - t.origin.x) / t.spacing), 0, t.n - 1)
	var i1 := clampi(int((p.x + r - t.origin.x) / t.spacing) + 1, 0, t.n - 1)
	var j0 := clampi(int((p.y - r - t.origin.y) / t.spacing), 0, t.n - 1)
	var j1 := clampi(int((p.y + r - t.origin.y) / t.spacing) + 1, 0, t.n - 1)
	var inv := Basis(Vector3.UP, -yaw)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var q := Vector3(t.origin.x + i * t.spacing - p.x, 0, t.origin.y + j * t.spacing - p.y)
			var l := inv * q
			if absf(l.x) < fp.x * 0.5 + 3.0 and absf(l.z) < fp.y * 0.5 + 3.0 and t.blocked[j * t.n + i] == 0:
				t.blocked[j * t.n + i] = 2


## The region's paved areas test, static (worker threads): p inside a polygon or within margin.
static func in_areas(near: Array, p: Vector2, margin: float) -> bool:
	for e in near:
		if (e[0] as Rect2).grow(margin).has_point(p):
			var poly: PackedVector2Array = e[1]
			if Geometry2D.is_point_in_polygon(p, poly):
				return true
			if margin > 0.0:
				for k in poly.size():
					if Geometry2D.get_closest_point_to_segment(p, poly[k], poly[(k + 1) % poly.size()]).distance_to(p) < margin:
						return true
	return false
