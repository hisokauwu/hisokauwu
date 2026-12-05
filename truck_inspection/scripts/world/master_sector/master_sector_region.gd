## The master-world test zone in 3D: the roads of the master graph (whole, as RoadPaths, with the
## current world's profiles, bridges, tunnels, junctions) and the terrain, built and freed per
## 2 × 2 km master sector around the truck (streaming). Reuses WorldRegion's road API, vertical
## profiles, automatic bridges and tunnels, and every builder of the current world.
##
## Static part (loading screen): materials, overview terrain (minimap), layout from the graph,
## vertical profiles, junction fillets, the cut of every road into per-sector pieces.
## Streaming part: each sector's terrain is computed on a worker thread (natural height from the
## master model, conformed to the roads), then its meshes, collision, road pieces, water, trees,
## buildings and landmarks are made on the main thread (one sector per frame at most).
class_name MasterSectorRegion
extends WorldRegion

const LOAD_RADIUS := 2600.0 ## sectors closer than this (to the truck) are built
const KEEP_RADIUS := 3800.0 ## and freed beyond this
const OVERVIEW_SPACING := 160.0
const FRAME_BUDGET_US := 6000 ## main-thread time per frame for building sectors

var sdef: MasterSectorDefinition
var model: MasterTerrainModel
var areas: Array = [] ## flat areas conformed by every sector: {"poly", "h", "skirt"}
var no_build: Array = [] ## polygons kept clear of buildings and trees (the airfield around the runway)
var pieces := {} ## Vector2i sector -> Array of RoadPiece
var piece_touch := {} ## piece id -> Array[Vector2i] sectors it reads
var tiles := {} ## Vector2i sector -> {"terrain", "node", "task", "computed", "ready", "ms"}
var zone_sectors: Array[Vector2i] = []
var stats_stream := {"built": 0, "freed": 0, "max_job_ms": 0.0, "last_ms": 0.0, "compute_ms": 0.0}
var stats := {"trees": 0, "buildings": 0}
var _focus := Vector2.ZERO
var _last_tile: MasterTileTerrain
var _jobs := [] ## main-thread jobs of the sector being built
var _jobs_for := Vector2i(-9999, -9999)
var _junction_node := Node3D.new()
var _tree_meshes := {}
var _box_mesh: ArrayMesh


func setup_master(p_def: MasterSectorDefinition) -> void:
	sdef = p_def
	model = p_def.model
	setup(p_def)
	_junction_node.name = "Junctions"
	add_child(_junction_node)
	var z := MasterSectorDefinition.ZONE
	for sz in range(int(z.position.y / MasterWorld.SECTOR_M), int(z.end.y / MasterWorld.SECTOR_M)):
		for sx in range(int(z.position.x / MasterWorld.SECTOR_M), int(z.end.x / MasterWorld.SECTOR_M)):
			zone_sectors.append(Vector2i(sx, sz))


## Static build steps (the loading screen awaits a frame between them).
func static_steps() -> Array:
	return [
		["materials", _step_materials],
		["terrain", _step_overview],
		["roads", _step_layout],
		["roads", _step_profiles],
		["roads", _step_junctions],
		["roads", _step_pieces],
		["buildings", _step_landmarks],
	]


func _step_landmarks() -> void:
	MasterLandmarks.build_static(self)
	structures.flush()
	spawn_xf = def.spawn(self)


func _step_overview() -> void:
	var t := WorldTerrain.new()
	var z := MasterSectorDefinition.ZONE
	t.setup(maxf(z.size.x, z.size.y), OVERVIEW_SPACING)
	t.origin = z.position - MasterSectorDefinition.ORIGIN
	for j in t.n:
		for i in t.n:
			var p := t.vertex_pos(i, j) + MasterSectorDefinition.ORIGIN
			var s := model.sample(p.x, p.y)
			var k := j * t.n + i
			t.natural[k] = s["h"]
			t.forest[k] = s["forest"]
			t.wet[k] = s["wet"]
			t.field[k] = s["field"]
	t.heights = t.natural.duplicate()
	terrain = t
	mats.terrain.set_shader_parameter("snow_height", def.snow_height)
	road_builder._ground_at = func(x: float, zz: float) -> float: return natural_ground(x, zz)
	road_builder._terrain_at = func(x: float, zz: float) -> float: return ground(x, zz)


## Vertical profiles, each main road before the roads that join it (a branch takes its main road's
## height at the junction).
func _step_profiles() -> void:
	var done := {}
	var left: Array = roads.duplicate()
	while not left.is_empty():
		var progress := false
		for r: RoadPath in left.duplicate():
			var ready := true
			for j in junctions:
				if j["branch"] == r and j["main"] != r and not done.has(j["main"]):
					ready = false
			if ready:
				_profile(r)
				done[r] = true
				left.erase(r)
				progress = true
		if not progress: # a loop of junctions: take them in order
			for r: RoadPath in left:
				_profile(r)
			left.clear()


func _step_junctions() -> void:
	for j in junctions:
		var main: RoadPath = j["main"]
		var polys := road_builder.build_fillets(main, j["s"], j["branch"], j["at_start"], j["radius"], _junction_node)
		var h := main.height_at(j["s"])
		for poly in polys:
			areas.append({"poly": poly, "h": h, "skirt": 4.0})


## Every road cut into pieces, one per sector it runs through (cuts moved out of bridges and
## tunnels); each piece belongs to the sector of its middle row.
func _step_pieces() -> void:
	for road in roads:
		var count := road.rows()
		var start := 0
		var cur := _sector_of_row(road, 0)
		var k := 0
		var i := 1
		while i < count:
			var sec := _sector_of_row(road, i)
			var inside := road.row_flags[i] & (RoadPath.BRIDGE | RoadPath.TUNNEL)
			if (sec != cur and not inside and i - start >= 10) or i == count - 1:
				var piece := RoadPiece.cut(road, start, i, k)
				var owner := _sector_of_row(road, (start + i) / 2)
				piece_touch[piece.id] = _touched_sectors(piece)
				if not pieces.has(owner):
					pieces[owner] = []
				pieces[owner].append(piece)
				road_by_id[piece.id] = piece
				k += 1
				start = i
				cur = sec
			i += 1


## Sectors whose terrain a piece reads while it is built (its rows and its verge batters, up to
## 45 m to each side): their data must be computed first, so the batters meet the shaped ground.
func _touched_sectors(piece: RoadPath) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var reach := piece.profile.paved_half_width() + piece.profile.verge_width + RoadBuilder.BATTER_MAX + 30.0
	for i in range(0, piece.rows(), 4):
		for lat in [-reach, 0.0, reach]:
			var m := MasterSectorDefinition.to_master(piece.row_point(i, lat))
			var sec := MasterWorld.sector_of(m.x, m.y)
			if sec not in out:
				out.append(sec)
	return out


func _sector_of_row(road: RoadPath, i: int) -> Vector2i:
	var p := road.row_pos[i]
	var m := MasterSectorDefinition.to_master(p)
	return MasterWorld.sector_of(m.x, m.y)


# ------------------------------------------------------------------ streaming

## Sectors of the zone that should be loaded around a local position, nearest first.
func wanted_sectors(local: Vector3, radius := LOAD_RADIUS) -> Array[Vector2i]:
	var m := MasterSectorDefinition.to_master(local)
	var out: Array[Vector2i] = []
	for s in MasterWorld.sectors_around(m.x, m.y, radius):
		if MasterSectorDefinition.ZONE.encloses(MasterWorld.sector_rect(s)):
			out.append(s)
	return out


## Called every frame with the truck's position: starts the missing sectors (threads; also the
## neighbours their roads read), builds at most one sector whose data is ready, frees far sectors.
func stream(local: Vector3) -> void:
	_focus = Vector2(local.x, local.z)
	var wanted := wanted_sectors(local)
	var needed := {}
	for s in wanted:
		_need(s, needed)
	var m := MasterSectorDefinition.to_master(local)
	for s in tiles.keys():
		if not needed.has(s) and _distance(s, m) > KEEP_RADIUS:
			_free_tile(s)
	_poll()
	# the main-thread jobs of the nearest wanted sector whose data (and its roads' neighbours')
	# is ready, under a time budget per frame
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < FRAME_BUDGET_US:
		if _jobs.is_empty():
			_jobs_for = Vector2i(-9999, -9999)
			for s in wanted:
				if not tiles[s]["ready"] and _can_build(s):
					_jobs_for = s
					_jobs = _tile_jobs(s)
					break
			if _jobs.is_empty():
				break
		(_jobs.pop_front() as Callable).call()


## Builds every wanted sector now (blocking): the start, and the tests.
func stream_now(local: Vector3, radius := LOAD_RADIUS) -> void:
	var wanted := wanted_sectors(local, radius)
	for s in wanted:
		_need(s)
	for s in tiles.keys():
		_wait(s)
	for s in wanted:
		if not tiles[s]["ready"]:
			_finish_tile(s)


func _distance(s: Vector2i, m: Vector2) -> float:
	var r := MasterWorld.sector_rect(s)
	return Vector2(clampf(m.x, r.position.x, r.end.x) - m.x, clampf(m.y, r.position.y, r.end.y) - m.y).length()


## Starts the data of a sector and of the sectors its road pieces read (all noted in `needed`).
func _need(s: Vector2i, needed := {}) -> void:
	needed[s] = true
	if not tiles.has(s):
		_start_tile(s)
	for piece: RoadPiece in pieces.get(s, []):
		for t: Vector2i in piece_touch[piece.id]:
			if _in_zone(t):
				needed[t] = true
				if not tiles.has(t):
					_start_tile(t)


func _in_zone(s: Vector2i) -> bool:
	return MasterSectorDefinition.ZONE.encloses(MasterWorld.sector_rect(s))


func _poll() -> void:
	for s in tiles:
		var t: Dictionary = tiles[s]
		if not t["computed"] and WorkerThreadPool.is_task_completed(t["task"]):
			_wait(s)


## Waits for every sector still computing on a worker thread. Called before the region is freed
## (quit, scene change): a worker task still running on freed data aborts the engine on exit.
func finish_tasks() -> int:
	var n := 0
	for s in tiles:
		if not tiles[s]["computed"]:
			_wait(s)
			n += 1
	return n


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		finish_tasks()


func _wait(s: Vector2i) -> void:
	var t: Dictionary = tiles[s]
	if not t["computed"]:
		WorkerThreadPool.wait_for_task_completion(t["task"])
		t["computed"] = true


func _can_build(s: Vector2i) -> bool:
	if not tiles[s]["computed"]:
		return false
	for piece: RoadPiece in pieces.get(s, []):
		for t: Vector2i in piece_touch[piece.id]:
			if tiles.has(t) and not tiles[t]["computed"]:
				return false
	return true


func _start_tile(s: Vector2i) -> void:
	var t := MasterTileTerrain.new()
	t.setup_tile(s, MasterSectorDefinition.ORIGIN)
	var rs: Array = roads.duplicate()
	var task := WorkerThreadPool.add_task(t.compute.bind(model, rs, areas), false, "master sector %s" % s)
	tiles[s] = {"terrain": t, "node": null, "task": task, "computed": false, "ready": false, "ms": 0.0}


## Builds a computed sector at once (stream_now and the tests).
func _finish_tile(s: Vector2i) -> void:
	_wait(s)
	for job in _tile_jobs(s):
		(job as Callable).call()


## The main-thread work of one sector, in small jobs (stream() runs them under a time budget per
## frame, so driving never waits for a whole sector): terrain meshes and collision, water, each
## road chunk, each piece's bridges / tunnels / guardrails, trees, buildings.
func _tile_jobs(s: Vector2i) -> Array:
	var t: Dictionary = tiles[s]
	var ter: MasterTileTerrain = t["terrain"]
	var node := Node3D.new()
	node.name = "Sector_%d_%d" % [s.x, s.y]
	t["node"] = node
	t["ms"] = 0.0
	t["parts"] = {}
	var jobs := []
	jobs.append(_timed.bind(s, "terrain", func() -> void:
		add_child(node)
		ter.build_collision(node)))
	for c0 in range(0, ter.mesh_count(), 5):
		jobs.append(_timed.bind(s, "terrain", ter.build_meshes.bind(node, mats.terrain, c0, c0 + 5)))
	jobs.append(_timed.bind(s, "water", func() -> void:
		var wm := ter.water_mesh()
		if not wm.is_empty():
			var wi := MeshInstance3D.new()
			wi.name = "Water"
			wi.mesh = wm.to_mesh(mats.water)
			wi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wi.visibility_range_end = 3800.0
			node.add_child(wi)))
	for piece: RoadPiece in pieces.get(s, []):
		var count := piece.rows()
		var start := 0
		var k := 0
		while start < count - 1:
			var stop := mini(start + RoadBuilder.ROWS_PER_CHUNK, count - 1)
			jobs.append(_timed.bind(s, "roads", road_builder._build_chunk.bind(piece, start, stop, node, k)))
			start = stop
			k += 1
		jobs.append(_timed.bind(s, "bridges_tunnels", func() -> void:
			road_builder.build_bridges(piece, node, ter)
			road_builder.build_tunnels(piece, node)))
		jobs.append(_timed.bind(s, "furniture", road_builder.build_furniture.bind(piece, node)))
	jobs.append(_timed.bind(s, "trees", _trees.bind(ter, node)))
	jobs.append(_timed.bind(s, "buildings", _buildings.bind(ter, node)))
	jobs.append(func() -> void:
		t["ready"] = true
		stats_stream["built"] += 1
		stats_stream["last_ms"] = t["ms"]
		stats_stream["max_job_ms"] = maxf(float(stats_stream.get("max_job_ms", 0.0)), float(t.get("max_job", 0.0)))
		stats_stream["compute_ms"] = ter.compute_ms)
	return jobs


func _timed(s: Vector2i, what: String, job: Callable) -> void:
	var t0 := Time.get_ticks_usec()
	job.call()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var t: Dictionary = tiles.get(s, {})
	if t.is_empty():
		return
	t["ms"] += ms
	t["parts"][what] = float(t["parts"].get(what, 0.0)) + ms
	t["max_job"] = maxf(float(t.get("max_job", 0.0)), ms)


## Frees a sector (never waits: one still computing is freed once its thread is done).
func _free_tile(s: Vector2i) -> void:
	if s == _jobs_for and not _jobs.is_empty():
		return # being built: freed on a later frame
	var t: Dictionary = tiles[s]
	if not t["computed"]:
		if not WorkerThreadPool.is_task_completed(t["task"]):
			return
		_wait(s)
	if _last_tile == t["terrain"]:
		_last_tile = null
	if t["node"]:
		var nd: Node = t["node"]
		if nd.is_inside_tree():
			nd.queue_free()
		else:
			nd.free()
	tiles.erase(s)
	stats_stream["freed"] += 1


## The shaped terrain data at a local position (its sector computed), else null.
func loaded_terrain_at(x: float, z: float) -> MasterTileTerrain:
	if _last_tile and _last_tile.rect().has_point(Vector2(x, z)):
		return _last_tile
	var m := Vector2(x, z) + MasterSectorDefinition.ORIGIN
	var s := MasterWorld.sector_of(m.x, m.y)
	var t: Dictionary = tiles.get(s, {})
	if t.is_empty() or not t["computed"]:
		return null
	_last_tile = t["terrain"]
	return _last_tile


## Natural ground (before the roads shape it): the sector's natural layer, else the model.
func natural_ground(x: float, z: float) -> float:
	var t := loaded_terrain_at(x, z)
	if t:
		return t.height_at(x, z, true)
	return def.natural_height(x, z)


## Final ground height: the loaded sector's shaped terrain, else the natural model.
func ground(x: float, z: float) -> float:
	var t := loaded_terrain_at(x, z)
	if t:
		return t.height_at(x, z)
	return def.natural_height(x, z)


## Water crossings of a road (from the model's water): the profile keeps the road 10.5 m over the
## water there; the automatic bridges then span it.
func _river_crossings(r: RoadPath) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var s := 0.0
	var start := -1.0
	var lvl := 0.0
	while s <= r.length:
		var ev := r.eval_xz(s)
		var p: Vector2 = ev[0] + MasterSectorDefinition.ORIGIN
		var wet := model.water_sdf(p.x, p.y) < 6.0
		if wet and start < 0.0:
			start = s
			lvl = model.water_level(p.x, p.y)
		elif not wet and start >= 0.0:
			out.append(Vector3((start + s) * 0.5, (s - start) * 0.5 + 22.0, lvl))
			start = -1.0
		s += 6.0
	if start >= 0.0:
		out.append(Vector3((start + r.length) * 0.5, (r.length - start) * 0.5 + 22.0, lvl))
	return out


# ------------------------------------------------------------------ trees and buildings

func _ensure_props() -> void:
	if not _tree_meshes.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	_tree_meshes = {
		"conifer": PropMeshes.conifer(rng).to_mesh(mats.foliage),
		"broad": PropMeshes.broadleaf(rng).to_mesh(mats.foliage),
		"conifer_far": PropMeshes.conifer(rng, 1).to_mesh(mats.foliage),
		"broad_far": PropMeshes.broadleaf(rng, 1).to_mesh(mats.foliage),
	}
	var bm := StandardMaterial3D.new()
	bm.vertex_color_use_as_albedo = true
	bm.roughness = 0.85
	var box := PropMeshes.box(Vector3.ONE, Vector3(0, 0.5, 0))
	for k in box.colors.size():
		box.colors[k] = Color.WHITE # the roof's code colour would tint it: the instance colour is the colour
	_box_mesh = box.to_mesh(bm)


## Paved areas (junction fillets, runway, apron, port yard) near a sector, grown by `margin`, as
## [bounding rect, polygon] pairs; and the runway's own strip.
func _areas_near(t: MasterTileTerrain, margin: float) -> Array:
	var out := []
	var r := t.rect().grow(margin + 50.0)
	for a in areas + no_build.map(func(q: PackedVector2Array) -> Dictionary: return {"poly": q}):
		var poly: PackedVector2Array = a["poly"]
		var bb := Rect2(poly[0], Vector2.ZERO)
		for v in poly:
			bb = bb.expand(v)
		if bb.grow(margin).intersects(r):
			out.append([bb.grow(margin), poly])
	return out


func _in_areas(near: Array, p: Vector2, margin: float) -> bool:
	for e in near:
		if (e[0] as Rect2).has_point(p):
			var poly: PackedVector2Array = e[1]
			if Geometry2D.is_point_in_polygon(p, poly):
				return true
			if margin > 0.0:
				for k in poly.size():
					if Geometry2D.get_closest_point_to_segment(p, poly[k], poly[(k + 1) % poly.size()]).distance_to(p) < margin:
						return true
	return false


## Forests: trees where the model's forest density says, never on roads, water or steep rock.
func _trees(t: MasterTileTerrain, node: Node3D) -> void:
	_ensure_props()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(t.sector)
	var near := {"conifer": [], "broad": []}
	var paved := _areas_near(t, 12.0)
	var step := 3 # vertices (24 m)
	for j in range(1, t.n - 1, step):
		for i in range(1, t.n - 1, step):
			var k := j * t.n + i
			var f := t.forest[k]
			if f < 0.15 or rng.randf() > f * 0.9:
				continue
			if t.road_dist[k] < 6.0 or t.hole[k] or t.sdf[k] < 15.0 or t.heights[k] > def.treeline:
				continue
			if t._normal(i, j).y < 0.8:
				continue
			for _q in 2:
				var x := t.origin.x + (i + rng.randf_range(-1.4, 1.4)) * t.spacing
				var z := t.origin.y + (j + rng.randf_range(-1.4, 1.4)) * t.spacing
				if t.distance_to_road(x, z) < 6.0 or _in_areas(paved, Vector2(x, z), 12.0):
					continue
				var y := t.height_at(x, z) - 0.15
				var sc := rng.randf_range(0.75, 1.3)
				var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * rng.randf_range(0.9, 1.15), sc)), Vector3(x, y, z))
				var kind := "conifer" if t.heights[k] > 160.0 or rng.randf() < 0.45 else "broad"
				near[kind].append(xf)
	for kind in near:
		var arr: Array = near[kind]
		if arr.is_empty():
			continue
		for lod in [0, 1]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = _tree_meshes[kind if lod == 0 else kind + "_far"]
			mm.instance_count = arr.size()
			for q in arr.size():
				mm.set_instance_transform(q, arr[q])
			var mi := MultiMeshInstance3D.new()
			mi.name = "Trees_%s_%d" % [kind, lod]
			mi.multimesh = mm
			if lod == 0:
				mi.visibility_range_end = 420.0
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			else:
				mi.visibility_range_begin = 420.0
				mi.visibility_range_end = 2400.0
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(mi)
		stats["trees"] = int(stats.get("trees", 0)) + arr.size()


## Towns and industrial areas: blocks of buildings where the land cover is urban (taller near the
## centre of Ciudad Central), kept off the roads.
func _buildings(t: MasterTileTerrain, node: Node3D) -> void:
	_ensure_props()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(t.sector) + 17
	var xfs := []
	var cols := []
	var cc := MasterSectorDefinition.to_local(Vector2(89062.5, 53281.2))
	var step := 8 # 64 m
	var paved := _areas_near(t, 60.0)
	for j in range(4, t.n - 4, step):
		for i in range(4, t.n - 4, step):
			var k := j * t.n + i
			var u := t.urban[k]
			if u < 0.45 or rng.randf() > u:
				continue
			var x := t.origin.x + (i + rng.randf_range(-2.0, 2.0)) * t.spacing
			var z := t.origin.y + (j + rng.randf_range(-2.0, 2.0)) * t.spacing
			var w := rng.randf_range(14.0, 30.0)
			var d := rng.randf_range(12.0, 26.0)
			if t.distance_to_road(x, z) < maxf(w, d) * 0.75 + 6.0 or t.sdf[k] < 30.0 or _in_areas(paved, Vector2(x, z), maxf(w, d) * 0.75 + 40.0):
				continue
			var y0 := minf(minf(t.height_at(x - w * 0.5, z - d * 0.5), t.height_at(x + w * 0.5, z + d * 0.5)), minf(t.height_at(x + w * 0.5, z - d * 0.5), t.height_at(x - w * 0.5, z + d * 0.5)))
			var dc := Vector2(x, z).distance_to(cc)
			var tall := 1.0 - smoothstep(300.0, 2200.0, dc)
			var h := rng.randf_range(7.0, 16.0) + tall * rng.randf_range(20.0, 95.0)
			var b := Basis(Vector3.UP, rng.randf_range(-0.2, 0.2) + (PI * 0.5 if rng.randf() < 0.5 else 0.0)).scaled(Vector3(w, h + 2.0, d))
			xfs.append(Transform3D(b, Vector3(x, y0 - 2.0, z)))
			var g := rng.randf_range(0.55, 0.85)
			cols.append(Color(g, g * rng.randf_range(0.95, 1.0), g * rng.randf_range(0.92, 1.02)) if tall < 0.4 else Color(0.45 + rng.randf() * 0.2, 0.55 + rng.randf() * 0.15, 0.65 + rng.randf() * 0.15))
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _box_mesh
	mm.instance_count = xfs.size()
	for q in xfs.size():
		mm.set_instance_transform(q, xfs[q])
		mm.set_instance_color(q, cols[q])
	var mi := MultiMeshInstance3D.new()
	mi.name = "Buildings"
	mi.multimesh = mm
	mi.visibility_range_end = 3600.0
	node.add_child(mi)
	stats["buildings"] = int(stats.get("buildings", 0)) + xfs.size()
