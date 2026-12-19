## A built region: replaces the driving scene's test track (the truck, cameras, controls and
## physics stay exactly as they are). Builds in steps so a loading screen can show progress:
## natural terrain → road layout → road profiles (+ automatic bridges) → terrain shaped to the
## roads → terrain meshes → roads, bridges, guardrails → buildings and signs → vegetation → water.
##
## Also the API that RegionDefinition subclasses use to describe their roads (add_road,
## add_junction, add_lay_by, add_pad, roadside, …).
class_name WorldRegion
extends Node3D

var def: RegionDefinition
var style: CountryStyle
var mats: WorldMaterials
var terrain := WorldTerrain.new()
var roads: Array[RoadPath] = []
var road_by_id := {}
var junctions: Array[Dictionary] = []
var lay_bys: Array[Dictionary] = []
var pads: Array[Dictionary] = []
var flat_sections := {} ## road id -> Array[Vector2(s0, s1)]
var crossovers: Array[Dictionary] = [] ## {"road", "s"}: designated U-turn openings in the median barrier
var tunnels: Array[Dictionary] = [] ## {"road", "s0", "s1"} as requested; the built span is trimmed to real rock cover
const TUNNEL_COVER := 9.0 ## a portal sits where at least this much ground lies above the road
const RIVER_CLEARANCE := 10.5 ## road surface above the water where a road crosses a river
const OVERPASS_CLEARANCE := 8.0 ## road surface above the natural ground where it passes over another road
var structures: StructureBuilder
var road_builder: RoadBuilder
var vegetation := VegetationBuilder.new()
var spawn_xf := Transform3D()
var step_ms := {} ## build step -> milliseconds
var built := false

var _terrain_node := Node3D.new()
var _roads_node := Node3D.new()
var _structures_node := Node3D.new()
var _vegetation_node := Node3D.new()
var _water_node := Node3D.new()


func setup(p_def: RegionDefinition) -> void:
	def = p_def
	style = CountryStyle.preset(def.country)
	name = "World"
	for pair in [[_terrain_node, "Terrain"], [_roads_node, "Roads"], [_structures_node, "Structures"],
			[_vegetation_node, "Vegetation"], [_water_node, "Water"]]:
		var nd: Node3D = pair[0]
		nd.name = pair[1]
		add_child(nd)


## [label, Callable] in order. WorldDrive awaits a frame between steps (loading screen).
func build_steps() -> Array:
	return [
		["materials", _step_materials],
		["terrain", _step_natural],
		["roads", _step_layout],
		["roads", _step_profiles],
		["terrain", _step_conform],
		["terrain", _step_terrain_mesh],
		["roads", _step_roads],
		["buildings", _step_structures],
		["vegetation", _step_vegetation],
		["water", _step_water],
	]


func build_all() -> void:
	for st in build_steps():
		run_step(st)


func run_step(st: Array) -> void:
	var t0 := Time.get_ticks_usec()
	var c: Callable = st[1]
	c.call()
	var key := "%s/%s" % [st[0], c.get_method()]
	step_ms[key] = (Time.get_ticks_usec() - t0) / 1000.0


# ------------------------------------------------------------------ steps

func _step_materials() -> void:
	mats = WorldMaterials.new()
	mats.terrain.set_shader_parameter("snow_height", def.snow_height)
	road_builder = RoadBuilder.new(mats)
	structures = StructureBuilder.new(mats, style, _structures_node)


func _step_natural() -> void:
	terrain.setup(def.size, def.grid)
	terrain.fill_natural(def)


func _step_layout() -> void:
	def.layout(self)


func _step_profiles() -> void:
	for road in roads:
		_profile(road)


func _step_conform() -> void:
	for road in roads:
		terrain.conform_road(road)
	for j in junctions:
		var main: RoadPath = j["main"]
		var polys := road_builder.build_fillets(main, j["s"], j["branch"], j["at_start"], j["radius"], _roads_node)
		var h := main.height_at(j["s"])
		for poly in polys:
			terrain.conform_area(poly, h, 4.0)
	for lb in lay_bys:
		_build_lay_by(lb)
		terrain.conform_area(lb["poly"], lb["h"], 3.0)
	for pad in pads:
		terrain.conform_area(pad["poly"], pad["h"], 1.5, -0.15)
	terrain.finish_conform()
	for road in roads:
		terrain.cut_portals(road)


func _step_terrain_mesh() -> void:
	terrain.build(_terrain_node, mats.terrain)


func _step_roads() -> void:
	road_builder._ground_at = func(x: float, z: float) -> float: return terrain.height_at(x, z, true)
	road_builder._terrain_at = func(x: float, z: float) -> float: return terrain.height_at(x, z)
	RoadBuilder.assign_depth_ranks(roads)
	for road in roads:
		road_builder.build_road(road, _roads_node)
		road_builder.build_bridges(road, _roads_node, terrain)
		road_builder.build_tunnels(road, _roads_node)
		road_builder.build_furniture(road, _roads_node)
	road_builder.build_batters(_roads_node)


func _step_structures() -> void:
	def.decorate(self)
	_auto_signs()
	structures.flush()
	spawn_xf = def.spawn(self)


func _step_vegetation() -> void:
	vegetation.build(self, _vegetation_node)


func _step_water() -> void:
	for river in def.rivers():
		var pts: PackedVector3Array = river["points"]
		var width: float = river["width"]
		var start := 0
		while start < pts.size() - 1:
			var stop := mini(start + 40, pts.size() - 1)
			var md := MeshData.new()
			for k in range(start, stop + 1):
				var a := pts[maxi(k - 1, 0)]
				var b := pts[mini(k + 1, pts.size() - 1)]
				var d := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
				var rt := d.cross(Vector3.UP)
				md.add_vertex(pts[k] - rt * width * 0.5, Vector3.UP)
				md.add_vertex(pts[k] + rt * width * 0.5, Vector3.UP)
			for k in range(stop - start):
				var i := k * 2
				PropMeshes.tri_facing(md, i, i + 1, i + 3, Vector3.UP)
				PropMeshes.tri_facing(md, i, i + 3, i + 2, Vector3.UP)
			var mi := MeshInstance3D.new()
			mi.mesh = md.to_mesh(mats.water)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 2600.0
			_water_node.add_child(mi)
			start = stop
	for lake in def.lakes():
		var md := MeshData.new()
		var c: Vector2 = lake["centre"]
		var rad: Vector2 = lake["radii"]
		var lvl: float = lake["level"]
		md.add_vertex(Vector3(c.x, lvl, c.y), Vector3.UP)
		var sides := 48
		for k in sides:
			var a := TAU * k / sides
			md.add_vertex(Vector3(c.x + cos(a) * rad.x * 1.08, lvl, c.y + sin(a) * rad.y * 1.08), Vector3.UP)
		for k in sides:
			PropMeshes.tri_facing(md, 0, 1 + k, 1 + (k + 1) % sides, Vector3.UP)
		var mi := MeshInstance3D.new()
		mi.name = "Lake"
		mi.mesh = md.to_mesh(mats.water)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 3500.0
		_water_node.add_child(mi)
	for wf in def.waterfalls():
		_waterfall(wf)
	built = true


## A falling sheet of water (curved lip, vertical drop) with a foam pool at its foot.
func _waterfall(wf: Dictionary) -> void:
	var top: Vector3 = wf["top"]
	var bottom: Vector3 = wf["bottom"]
	var width: float = wf["width"]
	var fwd := Vector3(bottom.x - top.x, 0.0, bottom.z - top.z)
	if fwd.length() < 0.1:
		fwd = Vector3(0, 0, 1)
	fwd = fwd.normalized()
	var rt := fwd.cross(Vector3.UP)
	var md := MeshData.new()
	var drop := top.y - bottom.y
	var rows := 10
	var cols := 8
	for j in rows + 1:
		var t := float(j) / rows
		# lip: water curls over the edge, then falls almost vertically
		var out := 2.5 * sqrt(t) + 2.0 * t
		var p := top + fwd * out - Vector3(0, drop * t * t * 0.15 + drop * t * 0.85, 0)
		for i in cols + 1:
			var u := float(i) / cols - 0.5
			md.add_vertex(p + rt * u * width * (1.0 + t * 0.15), (fwd + Vector3(0, 0.4, 0)).normalized(), Vector2(u, t))
	for j in rows:
		for i in cols:
			var a := j * (cols + 1) + i
			PropMeshes.tri_facing(md, a, a + 1, a + cols + 2, fwd)
			PropMeshes.tri_facing(md, a, a + cols + 2, a + cols + 1, fwd)
	var mi := MeshInstance3D.new()
	mi.name = "Waterfall"
	mi.mesh = md.to_mesh(mats.waterfall)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 3000.0
	_water_node.add_child(mi)
	var foam := PropMeshes.disc(width * 0.75, 20, Color.WHITE, Vector3.ZERO, false)
	var fm := MeshInstance3D.new()
	fm.name = "WaterfallFoam"
	fm.mesh = foam.to_mesh(mats.foam)
	fm.position = bottom + fwd * 6.0 + Vector3(0, 0.08, 0)
	fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fm.visibility_range_end = 1500.0
	_water_node.add_child(fm)


# ------------------------------------------------------------------ API for region definitions

func add_road(road_id: String, display: String, profile: RoadProfile, pts: PackedVector2Array, radii: PackedFloat32Array, is_closed: bool) -> RoadPath:
	var r := RoadPath.new()
	r.id = road_id
	r.display_name = display
	r.profile = profile
	r.set_alignment(pts, radii, is_closed)
	var keys: Array[Vector2] = [Vector2(0.0, 0.0)]
	r.set_profile(keys)
	r.build_rows()
	roads.append(r)
	road_by_id[road_id] = r
	return r


func road(road_id: String) -> RoadPath:
	return road_by_id.get(road_id)


func s_near(r: RoadPath, p: Vector2) -> float:
	return r.nearest(Vector3(p.x, 0.0, p.y)).x


## Point (x, z) on the paved edge of r at s, side +1 = right.
func edge_point(r: RoadPath, s: float, side: int) -> Vector2:
	var fr := r.frame_at(s, side * r.profile.paved_half_width())
	return Vector2(fr.origin.x, fr.origin.z)


## Horizontal unit vector (x, z) pointing away from r at s on `side`.
func away_from(r: RoadPath, s: float, side: int) -> Vector2:
	var fr := r.frame_at(s)
	var left := Vector2(fr.basis.x.x, fr.basis.x.z).normalized()
	return -left * side


## T-junction: `branch` starts (at_start) or ends at main's paved edge at s on `side`.
const MEDIAN_GAP_EXTRA := 12.0 ## the median barrier opens this much beyond a junction mouth


func add_junction(main: RoadPath, s: float, side: int, branch: RoadPath, at_start: bool, radius := 16.0) -> void:
	var mouth := branch.profile.paved_half_width() + radius + 1.0
	main.add_span("flat", s - 70.0, s + 70.0)
	main.add_span("no_verge", s - mouth, s + mouth, side)
	# the edge line stops where the corner fillet's curve begins (branch half width + radius), and
	# the fillet carries it round the corner: no gap, no overlap
	main.add_span("no_edge", s - mouth + 1.0, s + mouth - 1.0, side)
	main.add_span("no_guard", s - mouth - 40.0, s + mouth + 40.0, side)
	if main.profile.median_barrier:
		main.add_span("median_gap", s - mouth - MEDIAN_GAP_EXTRA, s + mouth + MEDIAN_GAP_EXTRA)
	var b0 := 0.0 if at_start else branch.length - 60.0
	branch.add_span("flat", b0, b0 + 60.0)
	branch.add_span("no_guard", b0 - 20.0, b0 + 80.0)
	junctions.append({"main": main, "s": s, "side": side, "branch": branch, "at_start": at_start, "radius": radius})


## Designated U-turn openings in the median barrier of divided roads: the barrier already opens at
## every junction; between them, where the barrier would run on for more than CROSSOVER_EVERY m,
## one opening (CROSSOVER_LENGTH m of paved median) at the safest place of the stretch: straight
## (radius over CROSSOVER_MIN_RADIUS within ±150 m), level (grade under 4 %), away from bridges,
## tunnels and junctions (sight distance both ways). Never at random: none where no place is safe.
const CROSSOVER_EVERY := 6000.0
const CROSSOVER_SEARCH := 2500.0 ## the opening is looked for this far around the stretch's middle
const CROSSOVER_LENGTH := 40.0
const CROSSOVER_MIN_RADIUS := 1500.0
const CROSSOVER_CLEAR := 300.0 ## from a bridge, a tunnel or the road's ends


func _add_crossovers(r: RoadPath) -> void:
	if not r.profile.median_barrier or r.length < CROSSOVER_EVERY:
		return
	# the openings there are already (junctions), in order
	var open: Array[float] = [0.0]
	for sp in r.spans:
		if sp["kind"] == "median_gap":
			open.append((float(sp["from"]) + float(sp["to"])) * 0.5)
	open.append(r.length)
	open.sort()
	for k in open.size() - 1:
		var a: float = open[k]
		var b: float = open[k + 1]
		var n := int(floor((b - a) / CROSSOVER_EVERY))
		for q in n:
			# one opening near each of n evenly spaced targets in the stretch
			var target := a + (b - a) * (q + 1) / (n + 1)
			var best := -1.0
			var best_score := INF
			var s := maxf(target - CROSSOVER_SEARCH * 0.5, a + 1500.0)
			while s <= minf(target + CROSSOVER_SEARCH * 0.5, b - 1500.0):
				if _crossover_ok(r, s):
					var score := absf(s - target)
					if score < best_score:
						best_score = score
						best = s
				s += 50.0
			if best >= 0.0:
				r.add_span("median_gap", best - CROSSOVER_LENGTH * 0.5, best + CROSSOVER_LENGTH * 0.5)
				crossovers.append({"road": r, "s": best})


func _crossover_ok(r: RoadPath, s: float) -> bool:
	if s < CROSSOVER_CLEAR or s > r.length - CROSSOVER_CLEAR:
		return false
	var t := -150.0
	while t <= 150.0:
		var ev := r.eval_xz(clampf(s + t, 0.0, r.length))
		if absf(float(ev[2])) > 1.0 / CROSSOVER_MIN_RADIUS:
			return false
		if absf(r.grade_at(clampf(s + t, 0.0, r.length))) > 0.04:
			return false
		t += 25.0
	for sp in r.spans:
		var kind: String = sp["kind"]
		if kind in ["bridge", "tunnel"] and float(sp["to"]) > s - CROSSOVER_CLEAR and float(sp["from"]) < s + CROSSOVER_CLEAR:
			return false
	return true


## The road keeps one height from s0 to s1 (lay-bys, junction approaches).
func add_flat_section(r: RoadPath, s0: float, s1: float) -> void:
	if r.id not in flat_sections:
		flat_sections[r.id] = []
	flat_sections[r.id].append(Vector2(s0, s1))
	r.add_span("flat", s0, s1)


## A tunnel from about s0 to s1: the road keeps a straight grade between the two ends (no keys
## from the natural ground in between). The portals are moved inwards to where at least
## TUNNEL_COVER of ground lies above the road; with too little cover it stays an open cut.
func add_tunnel(r: RoadPath, s0: float, s1: float) -> void:
	tunnels.append({"road": r, "s0": s0, "s1": s1})


## Paved area beside r from s0 to s1 on side, depth m deep. bays = (x0, y0, x1, y1) in the
## area's metres (x across from the road edge, y along from s0). Returns its record; use
## lay_by_point() to place things on it.
func add_lay_by(r: RoadPath, s0: float, s1: float, side: int, depth: float, bays := Vector4(), bay_width := 4.5) -> Dictionary:
	add_flat_section(r, s0 - 30.0, s1 + 30.0)
	r.add_span("no_verge", s0, s1, side)
	r.add_span("no_guard", s0 - 30.0, s1 + 30.0, side)
	var lb := {"road": r, "s0": s0, "s1": s1, "side": side, "depth": depth, "bays": bays, "bay_width": bay_width}
	lay_bys.append(lb)
	return lb


func _build_lay_by(lb: Dictionary) -> void:
	var r: RoadPath = lb["road"]
	var side: int = lb["side"]
	var s0: float = lb["s0"]
	var s1: float = lb["s1"]
	var fr := r.frame_at(s0, side * r.profile.paved_half_width())
	var along := Vector3(fr.basis.z.x, 0.0, fr.basis.z.z).normalized()
	var across := Vector3(-fr.basis.x.x, 0.0, -fr.basis.x.z).normalized() * side
	var frame := Transform3D(Basis(across, Vector3.UP, along), fr.origin)
	var h := fr.origin.y
	var bays: Vector4 = lb["bays"]
	var mat: Material = mats.lot_with_bays(bays, lb["bay_width"]) if bays.z > bays.x else mats.lot
	var poly := road_builder.build_area(frame, Vector2(lb["depth"], s1 - s0), h, mat, _roads_node, "LayBy_%s_%d" % [r.id, int(s0)])
	road_builder.build_lay_by_apron(r, s0, s1, side, frame, h, mats.lot, _roads_node, "LayByApron_%s_%d" % [r.id, int(s0)])
	lb["frame"] = frame
	lb["h"] = h
	lb["poly"] = poly


## World point on a lay-by: u metres across from the road edge, v metres along from its start.
func lay_by_point(lb: Dictionary, u: float, v: float) -> Vector3:
	var fr: Transform3D = lb["frame"]
	var p := fr.origin + fr.basis.x * u + fr.basis.z * v
	return Vector3(p.x, lb["h"], p.z)


## Flat building pad (rectangle size.x × size.y rotated by yaw) at the natural height of its
## centre. Returns the pad's centre at ground level.
func add_pad(centre: Vector2, size: Vector2, yaw: float) -> Vector3:
	var h := def.natural_height(centre.x, centre.y)
	var b := Basis(Vector3.UP, yaw)
	var poly := PackedVector2Array()
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var v := b * Vector3(c.x * size.x * 0.5, 0.0, c.y * size.y * 0.5)
		poly.append(centre + Vector2(v.x, v.z))
	pads.append({"poly": poly, "h": h})
	return Vector3(centre.x, h, centre.y)


## Final ground height (after shaping).
func ground(x: float, z: float) -> float:
	return terrain.height_at(x, z)


## Roadside spot for a sign serving traffic in direction dir (+1 = +s), offset m beyond the paved
## edge on that traffic's right. Returns {"pos", "face", "ok"}; ok = false on bridges / without verge.
func roadside(r: RoadPath, s: float, dir: int, offset := 2.0) -> Dictionary:
	var p := r.profile
	var w := p.paved_half_width()
	var fr := r.frame_at(s, dir * w)
	var ri := r.row_at(s)
	var vflag := RoadPath.NO_VERGE_R if dir > 0 else RoadPath.NO_VERGE_L
	var ok := not (r.row_flags[ri] & (vflag | RoadPath.BRIDGE | RoadPath.TUNNEL)) and (r.closed or (s > 5.0 and s < r.length - 5.0))
	var rt := Vector3(-fr.basis.x.x, 0.0, -fr.basis.x.z).normalized() * dir
	var drop := 0.06 * offset if offset <= 1.0 else 0.06 + (offset - 1.0) / (p.verge_width - 1.0) * (p.verge_drop - 0.06)
	var pos := fr.origin + rt * offset - Vector3(0.0, drop, 0.0)
	if offset > p.verge_width:
		pos.y = ground(pos.x, pos.z)
	var t := Vector3(fr.basis.z.x, 0.0, fr.basis.z.z).normalized()
	return {"pos": pos, "face": -t * dir, "ok": ok, "along": t * dir}


# ------------------------------------------------------------------ profiles and bridges

## The ground keys of a road's profile: the mean natural height in a window every 50 m (100 m on
## a highway). Cached on the road (the profile of a junction's main road fixes these heights at the
## junction, so a branch profiled first can use them).
func _auto_keys(r: RoadPath) -> Array[Vector2]:
	if r.has_meta("auto_keys"):
		return r.get_meta("auto_keys")
	var highway := r.profile.design_speed > 80.0
	var spacing := 100.0 if highway else 50.0
	var window := 300.0 if highway else 110.0
	var n := maxi(int(r.length / spacing), 2)
	var auto: Array[Vector2] = []
	for k in range(n + (0 if r.closed else 1)):
		var s := r.length * k / n
		var sum := 0.0
		var cnt := 0
		var q := -window
		while q <= window:
			var ss := s + q
			if r.closed or (ss >= 0.0 and ss <= r.length):
				var ev := r.eval_xz(ss)
				var xz: Vector2 = ev[0]
				sum += def.natural_height(xz.x, xz.y)
				cnt += 1
			q += 25.0
		auto.append(Vector2(s, sum / maxi(cnt, 1)))
	r.set_meta("auto_keys", auto)
	return auto


## The height of a main road at a junction: its profile's if it is built, else the key its profile
## will fix there (junctions can form loops: a branch is then profiled before its main road).
func _main_height(main: RoadPath, s: float) -> float:
	if main.has_meta("profiled"):
		return main.height_at(s)
	if not is_nan(main.level):
		return main.level
	return _interp(_auto_keys(main), s)


func _profile(r: RoadPath) -> void:
	r.set_meta("profiled", true)
	if not is_nan(r.level):
		var lk: Array[Vector2] = [Vector2(0.0, r.level), Vector2(r.length, r.level)]
		r.set_profile(lk)
		r.add_span("flat", 0.0, r.length)
		r.build_rows()
		r.row_ground.resize(r.rows())
		for i in r.rows():
			r.row_ground[i] = def.natural_height(r.row_pos[i].x, r.row_pos[i].z)
		return
	var highway := r.profile.design_speed > 80.0
	# key-to-key limit; the smooth (monotone cubic) profile between keys can be locally steeper
	var g_max := 0.065 if highway else 0.085
	var auto := _auto_keys(r)
	var fixed: Array[Vector2] = []
	var clear: Array[Vector2] = []
	for j in junctions:
		if j["branch"] == r:
			var main: RoadPath = j["main"]
			var h := _main_height(main, j["s"]) if main != r else _interp(auto, float(j["s"]))
			if main.has_meta("profiled") and main != r:
				# (a road that ends on its own middle, a lasso: its own profile is not made yet,
				# its height there is its own ground key above)
				# the main road's surface at the edge the branch meets (its cross fall), not its crown
				h = main.surface_height(j["s"], int(j["side"]) * main.profile.paved_half_width())
			var e := 0.0 if j["at_start"] else r.length
			var land := 40.0 if j["at_start"] else r.length - 40.0
			fixed.append(Vector2(e, h))
			fixed.append(Vector2(land, h))
			clear.append(Vector2(minf(e, land) - 70.0, maxf(e, land) + 70.0))
	for fs in flat_sections.get(r.id, []):
		var sec: Vector2 = fs
		var h := _key_height(fixed, sec.x, _interp(auto, sec.x))
		var s := sec.x
		while s < sec.y:
			fixed.append(Vector2(s, h))
			s += 40.0
		fixed.append(Vector2(sec.y, h))
		clear.append(Vector2(sec.x - 70.0, sec.y + 70.0))
	for j in junctions:
		if j["main"] == r:
			var s: float = j["s"]
			var h0 := _interp(auto, s)
			for d: float in [-55.0, 0.0, 55.0]:
				fixed.append(Vector2(s + d, h0))
			clear.append(Vector2(s - 130.0, s + 130.0))
	# tunnels: a straight grade from portal to portal, end heights from the ground outside
	var soft: Array[Vector2] = []
	for t in tunnels:
		if t["road"] != r:
			continue
		var t0: float = t["s0"]
		var t1: float = t["s1"]
		var h0 := _ground_mean(r, t0 - 60.0, t0)
		var h1 := _ground_mean(r, t1, t1 + 60.0)
		soft.append(Vector2(t0, h0)) # grade-limited like the ground keys: the portals sink if they must
		soft.append(Vector2(t1, h1))
		clear.append(Vector2(t0 - 60.0, t1 + 60.0))
	# rivers: the road crosses high enough for a bridge
	for c in _river_crossings(r):
		var sc: float = c.x
		var half: float = c.y
		var h := maxf(_interp(auto, sc), c.z + RIVER_CLEARANCE)
		for d: float in [-half, 0.0, half]:
			fixed.append(Vector2(sc + d, h))
		clear.append(Vector2(sc - half - 60.0, sc + half + 60.0))
	# (Swiss Alpine Map) flyovers: where the map says this road passes over another one, it rises
	# on a bridge over it (the other road stays at the ground)
	if def.has_method("overpass_crossings"):
		for c: Vector3 in def.call("overpass_crossings", r):
			var h := maxf(_interp(auto, c.x), c.z + OVERPASS_CLEARANCE)
			for d: float in [-c.y, 0.0, c.y]:
				fixed.append(Vector2(c.x + d, h))
			clear.append(Vector2(c.x - c.y - 120.0, c.x + c.y + 120.0))
	var keys: Array[Vector2] = []
	var is_fixed: Array[bool] = []
	for a in auto:
		var blocked := false
		for c in clear:
			if _in_range(r, a.x, c):
				blocked = true
		if not blocked:
			keys.append(a)
			is_fixed.append(false)
	for f in fixed:
		keys.append(f)
		is_fixed.append(true)
	for f in soft:
		keys.append(f)
		is_fixed.append(false)
	# sort keys with their flags
	var order: Array = range(keys.size())
	order.sort_custom(func(a: int, b: int) -> bool: return keys[a].x < keys[b].x)
	var sk: Array[Vector2] = []
	var sf: Array[bool] = []
	for o in order:
		sk.append(keys[o])
		sf.append(is_fixed[o])
	# a loop's profile ends where it starts
	if r.closed and not sk.is_empty() and sk[sk.size() - 1].x < r.length - 1.0:
		sk.append(Vector2(r.length, sk[0].y))
		sf.append(true)
	# grade limit (fixed keys stay)
	for _pass in 3:
		for i in range(1, sk.size()):
			if not sf[i]:
				var ds := sk[i].x - sk[i - 1].x
				sk[i].y = clampf(sk[i].y, sk[i - 1].y - g_max * ds, sk[i - 1].y + g_max * ds)
		for i in range(sk.size() - 2, -1, -1):
			if not sf[i]:
				var ds := sk[i + 1].x - sk[i].x
				sk[i].y = clampf(sk[i].y, sk[i + 1].y - g_max * ds, sk[i + 1].y + g_max * ds)
	if OS.has_environment("PROFILE_DEBUG") and r.id == OS.get_environment("PROFILE_DEBUG"):
		for q in sk.size():
			print("KEY %s s %.0f h %.1f fixed %s" % [r.id, sk[q].x, sk[q].y, sf[q]])
	r.set_profile(sk)
	_auto_bridges(r)
	_trim_tunnels(r)
	_add_crossovers(r)
	r.build_rows()
	r.row_ground.resize(r.rows())
	for i in r.rows():
		r.row_ground[i] = def.natural_height(r.row_pos[i].x, r.row_pos[i].z)


func _ground_mean(r: RoadPath, s0: float, s1: float) -> float:
	var sum := 0.0
	var cnt := 0
	var s := s0
	while s <= s1:
		var ss := s if r.closed else clampf(s, 0.0, r.length)
		var ev := r.eval_xz(fposmod(ss, r.length) if r.closed else ss)
		var xz: Vector2 = ev[0]
		sum += def.natural_height(xz.x, xz.y)
		cnt += 1
		s += 20.0
	return sum / maxi(cnt, 1)


var _river_segs := [] ## [a: Vector3, b: Vector3, width] for every river segment
var _river_grid := {} ## Vector2i(100 m cell) -> Array of segment indices near it


func _river_index() -> void:
	if not _river_segs.is_empty():
		return
	for river in def.rivers():
		var pts: PackedVector3Array = river["points"]
		for k in pts.size() - 1:
			var idx := _river_segs.size()
			_river_segs.append([pts[k], pts[k + 1], float(river["width"])])
			var lo := Vector2(minf(pts[k].x, pts[k + 1].x), minf(pts[k].z, pts[k + 1].z)) - Vector2(60, 60)
			var hi := Vector2(maxf(pts[k].x, pts[k + 1].x), maxf(pts[k].z, pts[k + 1].z)) + Vector2(60, 60)
			for cz in range(int(floor(lo.y / 100.0)), int(floor(hi.y / 100.0)) + 1):
				for cx in range(int(floor(lo.x / 100.0)), int(floor(hi.x / 100.0)) + 1):
					var key := Vector2i(cx, cz)
					if key not in _river_grid:
						_river_grid[key] = []
					_river_grid[key].append(idx)


## Where r crosses a river: Vector3(s, half length to keep high, water level).
func _river_crossings(r: RoadPath) -> Array[Vector3]:
	_river_index()
	var out: Array[Vector3] = []
	var best_s := -1.0
	var best_d := INF
	var best_lvl := 0.0
	var best_w := 0.0
	var s := 0.0
	while s <= r.length:
		var ev := r.eval_xz(s)
		var q: Vector2 = ev[0]
		var key := Vector2i(int(floor(q.x / 100.0)), int(floor(q.y / 100.0)))
		var d := INF
		var lvl := 0.0
		var wdt := 0.0
		for idx: int in _river_grid.get(key, []):
			var seg: Array = _river_segs[idx]
			var a3: Vector3 = seg[0]
			var b3: Vector3 = seg[1]
			var a := Vector2(a3.x, a3.z)
			var ab := Vector2(b3.x, b3.z) - a
			var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
			var dd := q.distance_to(a + ab * t)
			if dd < d:
				d = dd
				lvl = lerpf(a3.y, b3.y, t)
				wdt = seg[2]
		if d < wdt * 0.5 + 8.0:
			if d < best_d:
				best_d = d
				best_s = s
				best_lvl = lvl
				best_w = wdt
		elif best_s >= 0.0:
			out.append(Vector3(best_s, best_w * 0.5 + 22.0, best_lvl))
			best_s = -1.0
			best_d = INF
		s += 4.0
	if best_s >= 0.0:
		out.append(Vector3(best_s, best_w * 0.5 + 22.0, best_lvl))
	return out


## Tunnel spans: from each requested end inwards to the first point with TUNNEL_COVER of ground above.
func _trim_tunnels(r: RoadPath) -> void:
	for t in tunnels:
		if t["road"] != r:
			continue
		var t0: float = t["s0"]
		var t1: float = t["s1"]
		var a := -1.0
		var b := -1.0
		var s := t0
		while s <= t1:
			if _cover(r, s) >= TUNNEL_COVER:
				a = s
				break
			s += 2.0
		s = t1
		while s >= t0:
			if _cover(r, s) >= TUNNEL_COVER:
				b = s
				break
			s -= 2.0
		if a >= 0.0 and b - a >= 30.0:
			r.add_span("tunnel", a, b)
			t["a"] = a
			t["b"] = b
			print("WORLD: tunnel on %s s %.0f-%.0f (%.0f m)" % [r.id, a, b, b - a])
		else:
			print("WORLD: tunnel on %s s %.0f-%.0f has too little cover, left as a cut" % [r.id, t0, t1])


func _cover(r: RoadPath, s: float) -> float:
	var ev := r.eval_xz(s)
	var xz: Vector2 = ev[0]
	return def.natural_height(xz.x, xz.y) - r.height_at(s)


func _in_range(r: RoadPath, s: float, c: Vector2) -> bool:
	if r.closed:
		var l := r.length
		return fposmod(s - c.x, l) <= c.y - c.x
	return s >= c.x and s <= c.y


static func _interp(keys: Array[Vector2], s: float) -> float:
	if keys.is_empty():
		return 0.0
	if s <= keys[0].x:
		return keys[0].y
	for i in range(1, keys.size()):
		if s <= keys[i].x:
			var t := (s - keys[i - 1].x) / maxf(keys[i].x - keys[i - 1].x, 1e-3)
			return lerpf(keys[i - 1].y, keys[i].y, t)
	return keys[keys.size() - 1].y


static func _key_height(keys: Array[Vector2], s: float, fallback: float) -> float:
	for k in keys:
		if absf(k.x - s) < 1.0:
			return k.y
	return fallback


## Where the road runs more than 7.5 m above the natural ground, it becomes a bridge.
func _auto_bridges(r: RoadPath) -> void:
	if not r.auto_bridges:
		return
	var avoid: Array[Vector2] = []
	for j in junctions:
		if j["main"] == r:
			avoid.append(Vector2(j["s"] - 150.0, j["s"] + 150.0))
		if j["branch"] == r:
			avoid.append(Vector2(-150.0, 150.0) if j["at_start"] else Vector2(r.length - 150.0, r.length + 150.0))
	for fs in flat_sections.get(r.id, []):
		var sec: Vector2 = fs
		avoid.append(Vector2(sec.x - 40.0, sec.y + 40.0))
	var spans: Array[Vector2] = []
	var s := 0.0
	var start := -1.0
	while s <= r.length:
		var ev := r.eval_xz(s)
		var xz: Vector2 = ev[0]
		var high := r.height_at(s) - def.natural_height(xz.x, xz.y) > 7.5
		for a in avoid:
			if _in_range(r, s, a):
				high = false
		if high and start < 0.0:
			start = s
		elif not high and start >= 0.0:
			spans.append(Vector2(start, s))
			start = -1.0
		s += 4.0
	if start >= 0.0:
		spans.append(Vector2(start, r.length))
	var merged: Array[Vector2] = []
	for sp in spans:
		if not merged.is_empty() and sp.x - merged[merged.size() - 1].y < 40.0:
			merged[merged.size() - 1].y = sp.y
		else:
			merged.append(sp)
	for sp in merged:
		if sp.y - sp.x < 16.0:
			continue
		r.add_span("bridge", maxf(sp.x - 14.0, 0.0), minf(sp.y + 14.0, r.length))


# ------------------------------------------------------------------ automatic signs

func _auto_signs() -> void:
	for r in roads:
		if not r.auto_signs:
			continue
		var p := r.profile
		var highway := p.design_speed > 80.0
		var warn_r := 420.0 if highway else 160.0
		var chevron_r := 360.0 if highway else 130.0
		var lead := 150.0 if highway else 80.0
		for k in r.corner_s.size():
			var rad := r.corner_radius[k]
			if rad <= 0.0 or rad > warn_r:
				continue
			var mid := r.corner_s[k]
			var half := r.corner_len[k] * 0.5
			var turn_right := r.corner_turn[k] > 0.0
			var adv := int(clampf(floor(sqrt(0.26 * 9.81 * rad) * 3.6 / 10.0) * 10.0, 30.0, p.speed_limit - 10.0))
			for dir: int in [1, -1]:
				var s := mid - half - lead if dir > 0 else mid + half + lead
				_sign_at(r, s, dir, func(rs: Dictionary) -> void:
					structures.curve_warning(rs["pos"], rs["face"], turn_right == (dir > 0), adv))
			if rad <= chevron_r:
				var outside := -1 if turn_right else 1
				var count := maxi(int(r.corner_len[k] / 30.0), 2)
				for c in count + 1:
					var s := mid - half + r.corner_len[k] * float(c) / count
					var rs := roadside(r, s, outside, 2.3)
					if not rs["ok"]:
						continue
					# outside = right of -s traffic when outside < 0 ... face both directions
					var t: Vector3 = rs["along"] * outside
					structures.chevron(rs["pos"], -t, turn_right)
					structures.chevron(rs["pos"] + Vector3(0, 0, 0) - t * 0.05, t, not turn_right)
		if highway:
			var km := 1000.0
			while km < r.length - 100.0:
				var rs := roadside(r, km, 1, 2.6)
				if rs["ok"]:
					structures.km_marker(rs["pos"], rs["face"], int(km / 1000.0))
				km += 1000.0


## Places a sign through `make` at the first usable roadside spot at or after s (moving away
## from obstacles in the traffic direction, up to 100 m).
func _sign_at(r: RoadPath, s: float, dir: int, make: Callable, offset := 2.2) -> void:
	for k in 8:
		var ss := s - dir * k * 12.0
		if not r.closed and (ss < 5.0 or ss > r.length - 5.0):
			continue
		var rs := roadside(r, ss, dir, offset)
		if rs["ok"]:
			make.call(rs)
			return
