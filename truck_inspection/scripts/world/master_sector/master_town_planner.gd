## Where the buildings of one master sector go and what they are (runs on a worker thread, right
## after the sector's terrain): the urban land cover decides WHERE, the distance to the places of
## the map decides WHAT. The user's building models (BuildingModels) are the main source in the
## city and in the town centres; the types those packs do not have (houses, warehouses, farms)
## are made by BuildingKit:
##   city core (Ciudad Central, < 650 m)   towers (models, scale 0.8–1.2) and the brick block
##   city inner (< 1 600 m)                 brick block, brick building, mid-rise towers (models),
##                                           some apartment blocks with shops
##   city outer (< 3 000 m)                 brick building and low towers (models), houses, shops
##   city edge / urban sprawl               industrial estate: warehouses, big stores, houses
##   town centre (Villa Verde …)            brick building and brick block (models), shops
##   town                                    houses, some brick buildings (models), shops
##   port / airport surroundings             logistics: warehouses, offices
##   farmland (fields, grass)                scattered farmsteads
## Every copy of a model gets its own turn to the street, a small scale change and one of a few
## realistic tints. Every building faces the nearest road, keeps off roads, paved areas, water,
## steep ground and the other buildings, gets an asphalt access road to the nearest road, and
## marks its ground so no tree grows on it.
class_name MasterTownPlanner
extends RefCounted

const CELL := 8 ## grid vertices between urban sites (64 m)
const FARM_CELL := 32 ## grid vertices between farm candidates (256 m)
const ROAD_CELL := 64.0 ## grid of road samples for the access roads
const ACCESS_MAX := 260.0 ## no access road longer than this (m)

var t: MasterTileTerrain
var set: BuildingSet
var paved: Array
var places: Array
var rng := RandomNumberGenerator.new()
var placed := [] ## [centre Vector2, radius]
var road_grid := {} ## Vector2i -> [[Vector2 centre, half paved width]] (roads, then the access roads)
var requests := [] ## access roads to lay: [p, yaw, footprint, width, index in placed]


## Places that shape the zones: [{"pos": master Vector2, "kind"}].
static func centres(p_places: Array) -> Array:
	var out := []
	for p in p_places:
		out.append({"pos": Vector2(float(p["x"]), float(p["z"])), "kind": str(p["kind"]), "name": str(p["name"])})
	return out


static func plan(p_t: MasterTileTerrain, p_paved: Array, p_places: Array, roads: Array = []) -> BuildingSet:
	var pl := MasterTownPlanner.new()
	pl.t = p_t
	pl.paved = p_paved
	pl.places = p_places
	pl.set = BuildingSet.new()
	pl.rng.seed = hash(p_t.sector) + 17
	pl._sample_roads(roads)
	pl._run()
	return pl.set


func _run() -> void:
	t.blocked.resize(t.n * t.n)
	t.blocked.fill(0)
	for j in range(4, t.n - 4, CELL):
		for i in range(4, t.n - 4, CELL):
			var k := j * t.n + i
			var gm := Vector2(t.origin.x + i * t.spacing, t.origin.y + j * t.spacing) + t.master_origin
			# the map's city and town names are printed over their centres, so the image shows
			# no urban cover there: the centres are urban by definition
			var u := maxf(t.urban[k], _centre_urban(gm))
			if u < 0.45 or rng.randf() > u:
				continue
			var x := t.origin.x + (i + rng.randf_range(-2.0, 2.0)) * t.spacing
			var z := t.origin.y + (j + rng.randf_range(-2.0, 2.0)) * t.spacing
			var zone := _zone(Vector2(x, z) + t.master_origin)
			_site(Vector2(x, z), zone)
			# denser blocks in the city: more buildings around the site
			var extra := int({"core": 3, "inner": 2, "outer": 1, "town_centre": 1}.get(zone, 0))
			for q in extra:
				_site(Vector2(x, z) + Vector2(rng.randf_range(-26.0, 26.0), rng.randf_range(-26.0, 26.0)), zone)
	# farmsteads on open farmland
	for j in range(FARM_CELL / 2, t.n - 8, FARM_CELL):
		for i in range(FARM_CELL / 2, t.n - 8, FARM_CELL):
			var k := j * t.n + i
			if t.urban[k] > 0.2 or t.forest[k] > 0.45 or (t.field[k] < 0.35 and rng.randf() < 0.7) or rng.randf() > 0.14:
				continue
			var p := Vector2(t.origin.x + (i + rng.randf_range(-6.0, 6.0)) * t.spacing, t.origin.y + (j + rng.randf_range(-6.0, 6.0)) * t.spacing)
			if t.distance_to_road(p.x, p.y) < 30.0: # (road_dist is only known up to ~60 m from a road)
				continue
			_place(p, Vector2(55.0, 40.0), 26.0, func(xf: Transform3D) -> void: BuildingKit.farm(set, xf, rng), false, 4.0)
	_lay_access()


func _centre_urban(m: Vector2) -> float:
	var u := 0.0
	for c in places:
		var d := m.distance_to(c["pos"] as Vector2)
		match str(c["kind"]):
			"city":
				u = maxf(u, 0.95 if d < 900.0 else (0.7 if d < 1600.0 else 0.0))
			"town":
				u = maxf(u, 0.75 if d < 450.0 else 0.0)
	return u


func _zone(m: Vector2) -> String:
	var best := "sprawl"
	for c in places:
		var d := m.distance_to(c["pos"] as Vector2)
		match str(c["kind"]):
			"city":
				if d < 650.0:
					return "core"
				if d < 1600.0:
					best = "inner"
				elif d < 3000.0 and best not in ["inner"]:
					best = "outer"
				elif d < 4500.0 and best == "sprawl":
					best = "edge"
			"town":
				if d < 500.0:
					return "town_centre"
				if d < 1600.0 and best in ["sprawl", "edge"]:
					best = "town"
			"port":
				if d < 2600.0 and best in ["sprawl", "edge", "outer"]:
					best = "logistics"
			"airport":
				if d < 2400.0 and best in ["sprawl", "edge"]:
					best = "logistics"
	return best


## Picks one of the zone's types from [[type, weight], ...].
func _pick(table: Array) -> String:
	var r := rng.randf()
	for e in table:
		r -= float(e[1])
		if r <= 0.0:
			return str(e[0])
	return str(table[-1][0])


## One urban site: picks a building for the zone, orients it to the road, checks the ground.
func _site(p: Vector2, zone: String) -> void:
	var kind := "houses"
	match zone:
		"core":
			kind = _pick([["tower", 0.62], ["brick_block", 0.14], ["office", 0.12], ["apartments_shops", 0.12]])
		"inner":
			kind = _pick([["brick_block", 0.22], ["brick_mid", 0.26], ["tower_mid", 0.24], ["apartments_shops", 0.14], ["shops", 0.08], ["office", 0.06]])
		"outer":
			kind = _pick([["brick_mid", 0.3], ["tower_low", 0.12], ["brick_block", 0.06], ["houses", 0.3], ["apartments_low", 0.1], ["shops", 0.07], ["warehouse", 0.05]])
		"edge", "sprawl":
			kind = _pick([["warehouse", 0.45], ["big_store", 0.15], ["houses", 0.3], ["brick_mid", 0.1]])
		"town_centre":
			kind = _pick([["brick_mid", 0.45], ["brick_block", 0.15], ["shops", 0.2], ["apartments_low", 0.1], ["houses", 0.1]])
		"town":
			kind = _pick([["houses", 0.72], ["brick_mid", 0.14], ["shops", 0.09], ["warehouse", 0.05]])
		"logistics":
			kind = _pick([["warehouse", 0.75], ["office_low", 0.13], ["big_store", 0.12]])
	var near_road := t.distance_to_road(p.x, p.y) < 60.0
	var pave := zone in ["core", "inner", "town_centre"] or (zone == "outer" and kind != "houses")
	match kind:
		"houses":
			# a short row of houses along the street
			var yaw := _face_road(p)
			var along := Vector2(cos(yaw), -sin(yaw))
			var n := rng.randi_range(2, 3)
			for q in n:
				var hp := p + along * (q - (n - 1) * 0.5) * 17.0
				_place(hp, Vector2(12.0, 10.0), 6.0, func(xf: Transform3D) -> void: BuildingKit.house(set, xf, rng), false, 3.5)
		"tower", "tower_mid", "tower_low":
			var ids := BuildingModels.ids("tower") if kind == "tower" else BuildingModels.towers_up_to(70.0 if kind == "tower_mid" else 36.0)
			if ids.is_empty():
				return
			var id := ids[rng.randi() % ids.size()]
			var sc := rng.randf_range(0.8, 1.2) if kind == "tower" else rng.randf_range(0.75, 1.05)
			_model(p, id, sc, 10.0, pave, 6.0, "tower")
		"brick_mid", "brick_block":
			_model(p, kind, rng.randf_range(0.95, 1.05), 3.0, pave, 6.0, kind)
		"office", "office_low":
			var w := rng.randf_range(24.0, 40.0)
			var d := rng.randf_range(20.0, 30.0)
			var h := rng.randf_range(30.0, 90.0) if kind == "office" else rng.randf_range(10.0, 18.0)
			_place(p, Vector2(w, d), 8.0, func(xf: Transform3D) -> void: BuildingKit.office(set, xf, rng, w, d, h), pave, 6.0)
		"apartments", "apartments_shops", "apartments_low":
			var w := rng.randf_range(24.0, 42.0)
			var d := rng.randf_range(12.0, 16.0)
			var floors := rng.randi_range(5, 9) if kind != "apartments_low" else rng.randi_range(2, 4)
			var shops := kind == "apartments_shops" or (kind == "apartments_low" and near_road and rng.randf() < 0.4)
			_place(p, Vector2(w, d), 5.0, func(xf: Transform3D) -> void: BuildingKit.apartments(set, xf, rng, w, d, floors, shops), pave, 5.0)
		"shops":
			var w := rng.randf_range(16.0, 30.0)
			var d := rng.randf_range(12.0, 18.0)
			var floors := rng.randi_range(1, 3)
			_place(p, Vector2(w, d), 6.0, func(xf: Transform3D) -> void: BuildingKit.shops(set, xf, rng, w, d, floors), pave, 5.0)
		"big_store":
			var w := rng.randf_range(36.0, 55.0)
			var d := rng.randf_range(28.0, 40.0)
			_place(p, Vector2(w, d), 18.0, func(xf: Transform3D) -> void: BuildingKit.shops(set, xf, rng, w, d, 1), false, 7.0)
		"warehouse":
			var w := rng.randf_range(36.0, 70.0)
			var d := rng.randf_range(24.0, 40.0)
			_place(p, Vector2(w + 14.0, d), 14.0, func(xf: Transform3D) -> void: BuildingKit.warehouse(set, xf, rng, w, d), false, 8.0)


## A copy of one of the user's models: scale sc, the building's own tint, collision / far box.
func _model(p: Vector2, id: String, sc: float, setback: float, pave: bool, access_w: float, kind: String) -> void:
	if not BuildingModels.entries.has(id):
		return
	var sz := BuildingModels.size_of(id) * sc
	var col := Color(0.5, 0.58, 0.66) if kind == "tower" else Color(0.58, 0.34, 0.27)
	var tint := BuildingModels.tint(id, rng)
	_place(p, Vector2(sz.x, sz.z), setback, func(xf: Transform3D) -> void:
		set.add_model(id, Transform3D(xf.basis.scaled_local(Vector3.ONE * sc), xf.origin), tint)
		set.add_hull(xf, sz, col * tint, kind, Vector3.ZERO, kind != "tower")
		set.count(kind), pave, access_w)


## Puts a building of footprint fp (w, d) at p facing the road, setback metres from the road
## edge; calls make(xf) when the ground is fit and the place is free, then lays the pavement
## (urban) and the access road (access_w m wide, 0 = none).
func _place(p: Vector2, fp: Vector2, setback: float, make: Callable, pave := false, access_w := 0.0) -> void:
	var yaw := _face_road(p)
	var front := Vector2(sin(yaw), cos(yaw))
	# keep the front `setback` metres from the road edge (push the site back from the road)
	var rd := t.distance_to_road(p.x, p.y)
	var need := fp.y * 0.5 + setback
	if rd < need:
		p -= front * (need - rd + 2.0)
	var radius := fp.length() * 0.5
	if not t.rect().grow(-radius - 4.0).has_point(p):
		return # stays inside its sector (the neighbour plans its own side)
	if not _free(p, radius, setback * 0.5):
		return
	var xf := _ground_xf(p, yaw, fp)
	if xf == Transform3D():
		return
	# every corner and edge midpoint off the road and dry
	var basis := Basis(Vector3.UP, yaw)
	for c in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
		var q3 := basis * Vector3(c.x * fp.x * 0.5, 0, c.z * fp.y * 0.5)
		var q := p + Vector2(q3.x, q3.z)
		if t.distance_to_road(q.x, q.y) < 3.0 or _sdf_at(q) < 12.0:
			return
	make.call(xf)
	if pave:
		# pavement round the building, out to the street in front (concrete slabs)
		var dep := fp.y + 4.0 + setback * 0.8
		BuildingKit.block(set.facade, xf, Vector3(0, rng.randf_range(0.1, 0.18), setback * 0.4), fp.x + 5.0, dep, 0.0,
			BuildingKit.S_CONCRETE, Color(0.6, 0.6, 0.58), 0, BuildingKit.S_CONCRETE, Color(0.64, 0.63, 0.6), 0.8)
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

## Road centre samples near the sector (every row of each road but the highways, bridges and
## tunnels: no driveway joins those), in a 64 m grid.
func _sample_roads(roads: Array) -> void:
	var box := t.rect().grow(ACCESS_MAX + 80.0)
	for r: RoadPath in roads:
		if r.profile.median_barrier:
			continue
		var hw := r.profile.paved_half_width()
		for i in range(0, r.row_pos.size(), 2):
			if (r.row_flags[i] & (RoadPath.BRIDGE | RoadPath.TUNNEL)) != 0:
				continue
			var q := Vector2(r.row_pos[i].x, r.row_pos[i].z)
			if not box.has_point(q):
				continue
			var key := Vector2i(floori(q.x / ROAD_CELL), floori(q.y / ROAD_CELL))
			if not road_grid.has(key):
				road_grid[key] = []
			road_grid[key].append([q, hw])


## [centre Vector2, half paved width] of the nearest usable road sample within max_d, or [].
func _nearest_road(p: Vector2, max_d: float) -> Array:
	var best := []
	var bd := max_d
	var c := Vector2i(floori(p.x / ROAD_CELL), floori(p.y / ROAD_CELL))
	var reach := ceili(max_d / ROAD_CELL)
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			for e in road_grid.get(c + Vector2i(dx, dz), []):
				var d := (e[0] as Vector2).distance_to(p) - float(e[1])
				if d < bd:
					bd = d
					best = e
	return best


## The access roads as a network: the buildings nearest to a road are joined first, each new
## access road becomes something the next ones can join (a building far from the roads of the
## map joins its neighbour's access road); two passes.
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


## An asphalt access road from the building's side that faces the nearest road to that road's
## edge, draped on the terrain (a few centimetres above it), when it is short, dry and crosses no
## other building. The trees stay off it.
func _access(p: Vector2, yaw: float, fp: Vector2, w: float, own: int) -> bool:
	var nr := _nearest_road(p, ACCESS_MAX + fp.length() * 0.5)
	if nr.is_empty():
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
		return ln < 2.0 # already touching
	var dir := (b - a) / ln
	# no other building in the way, dry ground
	for q in placed.size():
		if q == own:
			continue
		var c2: Vector2 = placed[q][0]
		var cp := Geometry2D.get_closest_point_to_segment(c2, a, b)
		if cp.distance_to(c2) < float(placed[q][1]) * 0.75 + w * 0.5:
			return false
	var n := maxi(int(ceilf(ln / 4.0)), 1)
	for q in n + 1:
		if _sdf_at(a + dir * ln * q / n) < 4.0:
			return false
	var side := Vector2(-dir.y, dir.x) * w * 0.5
	var md := set.streets
	var base := md.vertex_count()
	var lift := 0.14 + float(set.access_count % 4) * 0.012 # where two meet, one is on top (no flicker)
	for q in n + 1:
		var m := a + dir * ln * q / n
		for s in [-1.0, 1.0]:
			var v: Vector2 = m + side * s
			md.add_vertex(Vector3(v.x, t.height_at(v.x, v.y) + lift, v.y), Vector3.UP, Vector2(s * w * 0.5, ln * q / n), Color.WHITE)
		if q > 0:
			var i := base + (q - 1) * 2
			md.add_tri(i, i + 1, i + 3)
			md.add_tri(i, i + 3, i + 2)
	_block_strip(a, b, w * 0.5 + 2.0)
	set.access_m += ln
	set.access_count += 1
	# the next buildings can join this access road
	var sk := 0.0
	while sk <= ln:
		var q2 := a + dir * sk
		var key := Vector2i(floori(q2.x / ROAD_CELL), floori(q2.y / ROAD_CELL))
		if not road_grid.has(key):
			road_grid[key] = []
		road_grid[key].append([q2, w * 0.5])
		sk += 6.0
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
	if hi - lo > clampf(fp.length() * 0.12, 2.5, 7.0):
		return Transform3D()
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


## Marks the grid vertices under a footprint (+3 m) so the trees stay out.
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
			if absf(l.x) < fp.x * 0.5 + 3.0 and absf(l.z) < fp.y * 0.5 + 3.0:
				t.blocked[j * t.n + i] = 1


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
