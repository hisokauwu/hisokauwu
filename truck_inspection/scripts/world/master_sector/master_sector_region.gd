## The Swiss Alps world in 3D: the roads of the master graph (whole, as RoadPaths, with the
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

const ALPINE_SHADER := "res://materials/world/alpine_terrain.gdshader"
## The owner's Poly Haven dirt (14 Dec 2026; replaced the rocky dirt GroundDirtRocky020): colour
## with its height in the alpha, and its OpenGL normal map (tools/pack_dirt_textures.py: the EXR
## maps made 8-bit); its roughness is in the grass picture's alpha.
const DIRT_COL := "res://assets/textures/dirt_polyhaven/dirt_diff_height_2k.png"
const DIRT_NRM := "res://assets/textures/dirt_polyhaven/dirt_nor_gl_2k.png"
## The owner's ambientCG grass (10 Dec 2026; replaced the Poliigon GrassPatchyGround texture):
## Grass001 and Grass004 "wild meadow", colour and OpenGL normal map each, and their roughness and
## the meadow's ambient occlusion packed in one linear picture (tools/pack_grass_textures.py).
const GRASS_TEXTURES := {
	"grass_a_col": "res://assets/textures/grass001/Grass001_2K-JPG_Color.jpg",
	"grass_a_nrm": "res://assets/textures/grass001/Grass001_2K-JPG_NormalGL.jpg",
	"grass_b_col": "res://assets/textures/wild_meadow_grass/wild-meadow-grass_2k_color.jpg",
	"grass_b_nrm": "res://assets/textures/wild_meadow_grass/wild-meadow-grass_2k_normalgl.jpg",
	"grass_rao": "res://assets/textures/grass_rough_ao.png",
}
const BUILDING_SHADER := "res://materials/world/alpine_building.gdshader"
const BUILDING_RANGE := 2400.0 ## buildings are drawn up to here
const LOAD_RADIUS := 2600.0 ## sectors closer than this (to the truck) are built
const KEEP_RADIUS := 3800.0 ## and freed beyond this
const OVERVIEW_SPACING := 160.0
const FRAME_BUDGET_US := 6000 ## main-thread time per frame for building sectors
## (round 22) Sectors that fall behind are let go a few per frame, the farthest first, and their
## nodes are freed over the next frames (on the phone, a jump let go of 17-18 sectors in one frame:
## a freeze of about a second). spread_frees false: as before (the A/B of the phone test).
static var spread_frees := true
const FREE_PER_FRAME := 2 ## sectors let go per frame at most
const TRASH_BUDGET_US := 1500 ## main-thread time per frame for freeing let-go sectors' nodes
const TERRAIN_CHUNKS_PER_JOB := 2
const START_PER_FRAME := 2 ## sectors whose data is started per frame while driving (a jump
## started ~15 at once: 40-60 ms on the PC); the nearest first
var _trash: Array[Node] = [] ## the let-go sectors' nodes still to free (hidden)
var _starts_left := -1 ## new sectors stream() may still start this frame (-1: no limit)
const AHEAD_DIST := 1500.0 ## look-ahead point in the direction of travel
const AHEAD_EXTRA := 500.0 ## sectors are loaded this much further out ahead of the truck
const AHEAD_STEP := 25.0 ## the direction of travel is taken over this distance

var sdef: MasterSectorDefinition
var model: MasterTerrainModel
var areas: Array = [] ## flat areas conformed by every sector: {"poly", "h", "skirt"}
var no_build: Array = [] ## polygons kept clear of buildings and trees (none on this map; kept for the planners)
var pieces := {} ## Vector2i sector -> Array of RoadPiece
var piece_touch := {} ## piece id -> Array[Vector2i] sectors it reads
var tiles := {} ## Vector2i sector -> {"terrain", "node", "task", "computed", "ready", "ms"}
var zone_sectors: Array[Vector2i] = []
var stats_stream := {"built": 0, "freed": 0, "max_job_ms": 0.0, "last_ms": 0.0, "compute_ms": 0.0}
var stats := {"trees": 0}
var veg_chunks := [] ## every 1 km vegetation chunk built in this run: [local centre, trees, pines, its sector's trees and bushes by place] (tests, screenshots)
var _focus := Vector2.ZERO
var _ahead_from := Vector2(INF, INF)
var _ahead_dir := Vector2.ZERO
var _last_tile: MasterTileTerrain
var _jobs := [] ## main-thread jobs of the sector being built
var _jobs_for := Vector2i(-9999, -9999)
var _junction_node := Node3D.new()
var town_centres: Array = [] ## the map's places, for the zoning of the town plots
var building_mat: ShaderMaterial
var tiles_version := 0 ## +1 whenever a sector is put in place or freed (MasterHorizon plans again)
var veg_stream: MasterVegetation ## the user's trees and plants (streamed with the sectors)
var bridge_waters: Array = [] ## (11 Dec 2026) the bridges over water and their river patch (BridgeWater.crossings)
var _wave_scene: PackedScene
var horizon: MasterHorizon ## (10 Dec 2026) the far land and trees beyond the loaded sectors, to 10 km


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
		["roads", _step_bridge_water],
		["landmarks", _step_landmarks],
	]


## The bridges that cross a river or lake, and the patch of the owner's water model each gets.
func _step_bridge_water() -> void:
	bridge_waters = BridgeWater.crossings(self)
	_wave_scene = load(BridgeWater.WAVE_SCENE) as PackedScene


## The shared world materials, with the ground switched to the alpine shader: IMAGE 1's colours
## (data/swiss_map/terrain_color.png) as the large-scale albedo, so the 3D landscape keeps the
## reference's greens, forests, rock, snow and water.
func _step_materials() -> void:
	super._step_materials()
	mats.terrain.shader = load(ALPINE_SHADER)
	var cm := load(MasterWorld.TERRAIN_COLOR) as Texture2D
	mats.terrain.set_shader_parameter("color_map", cm)
	mats.terrain.set_shader_parameter("map_origin", MasterSectorDefinition.ORIGIN)
	mats.terrain.set_shader_parameter("map_size", MasterWorld.IMAGE_PX * MasterWorld.IMAGE_M_PER_PX)
	# the user's rocky dirt texture (8 Dec 2026) on bare ground
	mats.terrain.set_shader_parameter("dirt_tex", load(DIRT_COL))
	mats.terrain.set_shader_parameter("dirt_nrm", load(DIRT_NRM))
	# the owner's PBR grass (10 Dec 2026) on green ground
	for n: String in GRASS_TEXTURES:
		mats.terrain.set_shader_parameter(n, load(GRASS_TEXTURES[n]))
	building_mat = ShaderMaterial.new()
	building_mat.shader = load(BUILDING_SHADER)
	building_mat.set_shader_parameter("grain_tex", mats.grain)
	mats.night_materials.append(building_mat)


## The map pictures, for the minimap (IMAGE 1) and the full map (IMAGE 3 with its names and
## legend), and where they lie in the scene: pixel (0, 0) is world (0, 0), 32 m per pixel, the
## same frame as the roads and the terrain (no stretching, no rotation).
func map_texture(big: bool) -> Texture2D:
	# the minimap shows 1-2 km: there IMAGE 1's painted symbols are 32 m blocks, so it draws the
	# landscape colours of IMAGE 1 without them (terrain_color.png) and the roads as lines in
	# IMAGE 3's colours; the full map is IMAGE 3 itself
	return load(MasterWorld.BIG_MAP if big else MasterWorld.TERRAIN_COLOR) as Texture2D


func map_rect() -> Rect2:
	return Rect2(MasterWorld.IMAGE_OFFSET - MasterSectorDefinition.ORIGIN, MasterWorld.IMAGE_PX * MasterWorld.IMAGE_M_PER_PX)


## The sector's alpine buildings: one mesh (one material, one draw call) seen up to
## BUILDING_RANGE, and one static body with a box per building.
func _add_buildings(town: TownLayout, node: Node3D) -> void:
	if town.buildings == null or town.buildings.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.name = "AlpineBuildings"
	mi.mesh = town.buildings.to_mesh(building_mat)
	mi.visibility_range_end = BUILDING_RANGE
	mi.visibility_range_end_margin = 150.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	node.add_child(mi)
	var body := StaticBody3D.new()
	body.name = "BuildingBodies"
	var n := 0
	for k in town.building_counts:
		n += int(town.building_counts[k])
	body.set_meta("count", n)
	for b in town.boxes:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = b[1]
		cs.shape = sh
		cs.transform = b[0]
		body.add_child(cs)
	node.add_child(body)
	_add_counts("buildings", town.building_counts)


func _step_landmarks() -> void:
	veg_stream = MasterVegetation.new()
	veg_stream.name = "Vegetation"
	veg_stream.region = self # its roads: the trees ahead along the road (9 Dec 2026)
	add_child(veg_stream)
	horizon = MasterHorizon.new()
	horizon.name = "Horizon"
	horizon.setup(self)
	add_child(horizon)
	town_centres = MasterTownPlanner.centres(sdef.world.places, sdef.world.sites)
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
	var t_each := {}
	var t_prev := Time.get_ticks_usec()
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
				t_prev = Time.get_ticks_usec()
				_profile(r)
				t_each[r.id] = (Time.get_ticks_usec() - t_prev) / 1000.0
				done[r] = true
				left.erase(r)
				progress = true
		if not progress: # a loop of junctions: take them in order
			for r: RoadPath in left:
				t_prev = Time.get_ticks_usec()
				_profile(r)
				t_each[r.id] = (Time.get_ticks_usec() - t_prev) / 1000.0
			left.clear()
	if OS.get_environment("PROFILE_STEPS") != "":
		var ids := t_each.keys()
		ids.sort_custom(func(a1: String, b1: String) -> bool: return t_each[a1] > t_each[b1])
		print("WORLD: slowest road profiles: %s" % ", ".join(ids.slice(0, 8).map(func(i: String) -> String: return "%s %.0f ms (%.1f km)" % [i, t_each[i], road_by_id[i].length / 1000.0])))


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
	RoadBuilder.assign_depth_ranks(roads)
	for road in roads:
		var count := road.rows()
		var start := 0
		var cur := _sector_of_row(road, 0)
		var k := 0
		var i := 1
		while i < count:
			var sec := _sector_of_row(road, i)
			# (21 Dec 2026) a bridge stays whole, a tunnel is cut at the sector borders: the second
			# picture's tunnels run up to 14 km, and as one piece (owned by the sector at its middle)
			# a truck entering one drove on no road until it neared the middle
			var inside := road.row_flags[i] & RoadPath.BRIDGE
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
## (round 21) What stream() did in its last call, in ms: the phone test lists it for every slow frame
## (where a 200–500 ms frame on the phone came from). Sectors freed, worker results collected,
## main-thread build jobs (and which), the vegetation rings, the far landscape.
var frame_log := {}


func stream(local: Vector3) -> void:
	var tl0 := Time.get_ticks_usec()
	frame_log = {"free": 0.0, "freed": 0, "poll": 0.0, "jobs": 0.0, "what": [], "veg": 0.0, "horizon": 0.0}
	_focus = Vector2(local.x, local.z)
	var wanted := wanted_sectors(local)
	# ahead of the truck (direction of travel over the last AHEAD_STEP m) the sectors are loaded
	# further out, after the ones around it: the far trees and the land ahead are there before
	# they come into view
	if _focus.distance_to(_ahead_from) > AHEAD_STEP:
		_ahead_dir = (_focus - _ahead_from).normalized() if _ahead_from.x < INF else Vector2.ZERO
		_ahead_from = _focus
	if _ahead_dir != Vector2.ZERO:
		var ahead := local + Vector3(_ahead_dir.x, 0.0, _ahead_dir.y) * AHEAD_DIST
		for s in wanted_sectors(ahead, LOAD_RADIUS - AHEAD_DIST + AHEAD_EXTRA):
			if not wanted.has(s):
				wanted.append(s)
	# (9 Dec 2026) the sectors ahead first: nearest first, a sector ahead counting as up to 40 %
	# nearer than one behind at the same distance, so the land and trees the truck drives towards
	# are built before those it leaves
	if _ahead_dir != Vector2.ZERO or spread_frees:
		var mm := MasterSectorDefinition.to_master(local)
		var key := func(s: Vector2i) -> float:
			var v := MasterWorld.sector_rect(s).get_center() - mm
			return v.length() - 0.4 * maxf(v.dot(_ahead_dir), 0.0)
		wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return key.call(a) < key.call(b))
	var needed := {}
	# (round 22) a few new sectors per frame, the nearest first (the rest on the next frames)
	_starts_left = START_PER_FRAME if spread_frees else -1
	for s in wanted:
		_need(s, needed)
	_starts_left = -1
	var m := MasterSectorDefinition.to_master(local)
	var tf := Time.get_ticks_usec()
	var gone := []
	for s in tiles.keys():
		if not needed.has(s) and _distance(s, m) > KEEP_RADIUS:
			gone.append(s)
	if spread_frees and gone.size() > FREE_PER_FRAME:
		gone.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _distance(a, m) > _distance(b, m))
		gone.resize(FREE_PER_FRAME)
	for s: Vector2i in gone:
		if tiles.has(s) and _free_tile(s, true):
			frame_log["freed"] += 1
	_empty_trash()
	var tp := Time.get_ticks_usec()
	frame_log["free"] = (tp - tf) / 1000.0
	_poll()
	frame_log["poll"] = (Time.get_ticks_usec() - tp) / 1000.0
	frame_log["wanted"] = (tf - tl0) / 1000.0
	# the main-thread jobs of the nearest wanted sector whose data (and its roads' neighbours')
	# is ready, under a time budget per frame
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < FRAME_BUDGET_US:
		if _jobs.is_empty():
			_jobs_for = Vector2i(-9999, -9999)
			for s in wanted:
				if tiles.has(s) and not tiles[s]["ready"] and _can_build(s):
					_jobs_for = s
					_jobs = _tile_jobs(s)
					break
			if _jobs.is_empty():
				break
		(_jobs.pop_front() as Callable).call()
	var tv := Time.get_ticks_usec()
	frame_log["jobs"] = (tv - t0) / 1000.0
	if veg_stream:
		veg_stream.update(local)
	var th := Time.get_ticks_usec()
	frame_log["veg"] = (th - tv) / 1000.0
	if horizon:
		horizon.update(local)
	frame_log["horizon"] = (Time.get_ticks_usec() - th) / 1000.0
	frame_log["total"] = (Time.get_ticks_usec() - tl0) / 1000.0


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
	if veg_stream:
		veg_stream.update(local, true)


func _distance(s: Vector2i, m: Vector2) -> float:
	var r := MasterWorld.sector_rect(s)
	return Vector2(clampf(m.x, r.position.x, r.end.x) - m.x, clampf(m.y, r.position.y, r.end.y) - m.y).length()


## Starts the data of a sector and of the sectors its road pieces read (all noted in `needed`).
func _need(s: Vector2i, needed := {}) -> void:
	needed[s] = true
	if not tiles.has(s):
		if _starts_left == 0:
			return # started on a later frame (its neighbours with it)
		_start_tile(s)
		_starts_left -= 1
	for piece: RoadPiece in pieces.get(s, []):
		for t: Vector2i in piece_touch[piece.id]:
			if _in_zone(t):
				needed[t] = true
				if not tiles.has(t):
					_start_tile(t)
					_starts_left -= 1 if _starts_left > 0 else 0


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
			if not tiles.has(t) and _in_zone(t):
				return false # (round 22) its roads read a sector not started yet
	return true


## Sectors started while this is set use every worker thread (high priority): the loading screen
## and a teleport wait for them. While driving they stay low priority (Godot lets those use only
## about 30 % of the threads: one of four on the PC), so the game and the vegetation rings keep
## the rest. At low priority the start took ~11 s on the PC.
var urgent := false


func _start_tile(s: Vector2i) -> void:
	var t := MasterTileTerrain.new()
	t.setup_tile(s, MasterSectorDefinition.ORIGIN)
	var rs: Array = roads.duplicate()
	var paved := _areas_near(t, 60.0)
	var centres := town_centres
	var jpts := PackedVector2Array()
	for j in junctions:
		var o := (j["main"] as RoadPath).frame_at(j["s"]).origin
		jpts.append(Vector2(o.x, o.z))
	var bws: Array = bridge_waters
	var mdl := model
	var task := WorkerThreadPool.add_task(func() -> void:
		t.compute(model, rs, areas)
		t.collision_h = t.collision_heights()
		var b0 := Time.get_ticks_usec()
		t.town = MasterTownPlanner.plan(t, paved, centres, rs)
		AlpineBuildings.build_layout(t.town, hash(s) + 101)
		t.town_ms = (Time.get_ticks_usec() - b0) / 1000.0
		var v0 := Time.get_ticks_usec()
		t.veg = MasterVegetation.plan(t, paved, jpts, rs, areas)
		t.veg_ms = (Time.get_ticks_usec() - v0) / 1000.0
		# (thermal round 2) the water's data here too (read only: the model, the crossings)
		var w0 := Time.get_ticks_usec()
		t.water_md = t.water_mesh(bws)
		var rect := t.rect()
		for i in bws.size():
			if rect.has_point(bws[i]["centre"]):
				t.water_masks[i] = BridgeWater.mask_image(bws[i], mdl)
		t.water_ms = (Time.get_ticks_usec() - w0) / 1000.0, urgent, "master sector %s" % s)
	tiles[s] = {"terrain": t, "node": null, "task": task, "computed": false, "ready": false, "ms": 0.0}


## The closest tree of the sector to a junction (stats veg_junction_min, every sector built in
## this run; the junctions keep their sight lines).
func _junction_clearance(ter: MasterTileTerrain) -> void:
	var r := ter.rect().grow(60.0)
	for j in junctions:
		var o := (j["main"] as RoadPath).frame_at(j["s"]).origin
		var q := Vector2(o.x, o.z)
		if not r.has_point(q):
			continue
		stats["veg_junctions"] = int(stats.get("veg_junctions", 0)) + 1
		var best := float(stats.get("veg_junction_min", INF))
		for id in ter.veg.xf:
			var kind: String = VegLibrary.SPECIES[id]["kind"]
			if kind != "pine" and kind != "leafy":
				continue
			var buf: PackedFloat32Array = ter.veg.xf[id]
			for k in range(0, buf.size(), 12):
				best = minf(best, q.distance_to(Vector2(buf[k + 3], buf[k + 11])))
		stats["veg_junction_min"] = best


## Adds the numbers of d to the totals stats[key] (every sector built in this run).
func _add_counts(key: String, d: Dictionary) -> void:
	var tot: Dictionary = stats.get(key, {})
	for k in d:
		tot[k] = int(tot.get(k, 0)) + int(d[k])
	stats[key] = tot


## Builds a computed sector at once (stream_now and the tests).
func _finish_tile(s: Vector2i) -> void:
	_wait(s)
	for job in _tile_jobs(s):
		(job as Callable).call()


## The main-thread work of one sector, in small jobs (stream() runs them under a time budget per
## frame, so driving never waits for a whole sector): terrain meshes and collision, water, each
## road chunk, each piece's bridges / tunnels / guardrails, town streets, vegetation.
func _tile_jobs(s: Vector2i) -> Array:
	var t: Dictionary = tiles[s]
	var ter: MasterTileTerrain = t["terrain"]
	var node := Node3D.new()
	node.name = "Sector_%d_%d" % [s.x, s.y]
	t["node"] = node
	t["ms"] = 0.0
	t["parts"] = {}
	var jobs := []
	jobs.append(_timed.bind(s, "terrain collision", func() -> void:
		add_child(node)
		ter.build_collision(node)))
	# (round 22) 2 render chunks per job (were 5: 15-19 ms in one frame on the PC)
	for c0 in range(0, ter.mesh_count(), TERRAIN_CHUNKS_PER_JOB):
		jobs.append(_timed.bind(s, "terrain", ter.build_meshes.bind(node, mats.terrain, c0, c0 + TERRAIN_CHUNKS_PER_JOB)))
	jobs.append(_timed.bind(s, "water", func() -> void:
		var wm: MeshData = ter.water_md if ter.water_md != null else ter.water_mesh(bridge_waters)
		if not wm.is_empty():
			var wi := MeshInstance3D.new()
			wi.name = "Water"
			wi.mesh = wm.to_mesh(mats.water)
			wi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wi.visibility_range_end = 3800.0
			node.add_child(wi)))
	var rect := ter.rect()
	for bi in bridge_waters.size():
		var b: Dictionary = bridge_waters[bi]
		if rect.has_point(b["centre"]) and _wave_scene:
			var mask: Image = ter.water_masks.get(bi, null)
			jobs.append(_timed.bind(s, "water", func() -> void:
				var patch: Node3D = BridgeWater.make_patch(b, _wave_scene, model, mask)
				node.add_child(patch)
				BridgeWater.start(patch)))
	for piece: RoadPiece in pieces.get(s, []):
		var count := piece.rows()
		var start := 0
		var k := 0
		while start < count - 1:
			var stop := mini(start + RoadBuilder.ROWS_PER_CHUNK, count - 1)
			jobs.append(_timed.bind(s, "roads", road_builder._build_chunk.bind(piece, start, stop, node, k)))
			start = stop
			k += 1
		# (round 19) bridges and tunnels as separate jobs, a long viaduct in sections
		# (RoadBuilder.bridge_jobs): built at once they were the longest main-thread job of a
		# sector (up to 220 ms in one frame on the test machine)
		for bj in road_builder.bridge_jobs(piece, node, ter):
			jobs.append(_timed.bind(s, "bridges", bj))
		jobs.append(_timed.bind(s, "tunnels", road_builder.build_tunnels.bind(piece, node)))
		for fj in road_builder.furniture_jobs(piece, node):
			jobs.append(_timed.bind(s, "furniture", fj))
	var town: TownLayout = ter.town
	if town:
		jobs.append(_timed.bind(s, "town", func() -> void:
			town.build_streets(node, mats.lot)
			_add_buildings(town, node)
			stats["access_km"] = float(stats.get("access_km", 0.0)) + town.access_m / 1000.0
			stats["streets_km"] = float(stats.get("streets_km", 0.0)) + town.streets_m / 1000.0
			stats["access_joined"] = int(stats.get("access_joined", 0)) + town.access_count
			stats["access_missing"] = int(stats.get("access_missing", 0)) + town.access_missing))
	if ter.veg:
		for c0 in range(0, MasterVegetation.FAR_CHUNKS, 4):
			jobs.append(_timed.bind(s, "vegetation", veg_stream.build_far.bind(ter.veg, node, c0, c0 + 4)))
		jobs.append(_timed.bind(s, "vegetation", func() -> void:
			veg_stream.add_sector(s, ter.veg)
			stats["trees"] = int(stats.get("trees", 0)) + ter.veg.tree_count()
			_add_counts("veg_places", ter.veg.biomes)
			_add_counts("veg_species", ter.veg.counts)
			stats["veg_sectors"] = int(stats.get("veg_sectors", 0)) + 1
			_junction_clearance(ter)
			# 1 km chunks with at least 150 trees: pine forest (>= 90 % pines), leafy (<= 10 %), mixed
			var reg_kind: Dictionary = stats.get("veg_regions", {"pine": 0, "leafy": 0, "mixed": 0})
			for c in ter.veg.chunk_trees.size():
				var n := ter.veg.chunk_trees[c]
				if n >= 150:
					var share := float(ter.veg.chunk_pines[c]) / n
					var key := "pine" if share >= 0.9 else ("leafy" if share <= 0.1 else "mixed")
					reg_kind[key] = int(reg_kind[key]) + 1
				var cc := ter.veg.origin + (Vector2(c % VegSector.CHUNKS, c / VegSector.CHUNKS) + Vector2(0.5, 0.5)) * 1000.0
				veg_chunks.append([cc, n, ter.veg.chunk_pines[c], ter.veg.biomes])
			stats["veg_regions"] = reg_kind
			stats["veg_ms_sum"] = float(stats.get("veg_ms_sum", 0.0)) + ter.veg_ms
			stats["veg_ms_max"] = maxf(float(stats.get("veg_ms_max", 0.0)), ter.veg_ms)))
	jobs.append(func() -> void:
		t["ready"] = true
		tiles_version += 1
		stats_stream["built"] += 1
		stats_stream["last_ms"] = t["ms"]
		if float(t.get("max_job", 0.0)) > float(stats_stream.get("max_job_ms", 0.0)):
			stats_stream["max_job_ms"] = float(t.get("max_job", 0.0))
			stats_stream["max_job_what"] = str(t.get("max_job_what", ""))
		stats_stream["compute_ms"] = ter.compute_ms)
	return jobs


func _timed(s: Vector2i, what: String, job: Callable) -> void:
	var t0 := Time.get_ticks_usec()
	job.call()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var fl: Array = frame_log.get("what", [])
	if fl.size() < 8:
		fl.append("%s %.1f" % [what, ms])
	var t: Dictionary = tiles.get(s, {})
	if t.is_empty():
		return
	t["ms"] += ms
	t["parts"][what] = float(t["parts"].get(what, 0.0)) + ms
	if ms > 8.0:
		var big: Array = stats_stream.get("big_jobs", [])
		if big.size() < 200:
			big.append([what, snappedf(ms, 0.1)])
		stats_stream["big_jobs"] = big
	if ms > float(t.get("max_job", 0.0)):
		t["max_job"] = ms
		t["max_job_what"] = what


## Tree density or distance changed (graphics settings): the far pictures of every built sector
## again, and the rings around the truck cut out again.
func rebuild_far_trees() -> void:
	for s in tiles:
		var t: Dictionary = tiles[s]
		var ter: MasterTileTerrain = t.get("terrain")
		var nd: Node3D = t.get("node")
		if ter and ter.veg and nd and t.get("ready", false):
			veg_stream.rebuild_far(ter.veg, nd)
	if veg_stream:
		veg_stream.settings_changed()


## Frees a sector (never waits: one still computing is freed once its thread is done).
func _free_tile(s: Vector2i, far := false) -> bool:
	tiles_version += 1
	if s == _jobs_for and not _jobs.is_empty():
		return false # being built: freed on a later frame
	var t: Dictionary = tiles[s]
	if not t["computed"]:
		if not WorkerThreadPool.is_task_completed(t["task"]):
			return false
		_wait(s)
	if _last_tile == t["terrain"]:
		_last_tile = null
	if veg_stream:
		veg_stream.remove_sector(s, far)
	var ter: MasterTileTerrain = t["terrain"]
	if ter.veg:
		ter.veg.terrain = null # no reference cycle: the sector's data is freed with it
		ter.veg = null
	if t["node"]:
		var nd: Node = t["node"]
		if not nd.is_inside_tree():
			nd.free()
		elif spread_frees and far:
			_to_trash(nd)
		else:
			nd.queue_free()
	tiles.erase(s)
	stats_stream["freed"] += 1
	return true


## (round 22) A let-go sector's nodes: hidden now (it is beyond KEEP_RADIUS: nothing of it is seen
## anyway), then freed under TRASH_BUDGET_US a frame, a node without children at a time (the
## deepest last child), the sector's node last.
func _to_trash(nd: Node) -> void:
	if nd is Node3D:
		(nd as Node3D).visible = false
	_trash.append(nd)


func _empty_trash() -> void:
	var t0 := Time.get_ticks_usec()
	while not _trash.is_empty() and Time.get_ticks_usec() - t0 < TRASH_BUDGET_US:
		var root: Node = _trash[0]
		if not is_instance_valid(root):
			_trash.pop_front()
			continue
		var n := root
		while n.get_child_count() > 0:
			n = n.get_child(n.get_child_count() - 1)
		if n == root:
			_trash.pop_front()
		n.free()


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


# ------------------------------------------------------------------ areas

## Paved areas (junction fillets, town squares) near a sector, grown by `margin`, as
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
