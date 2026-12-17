## The far landscape beyond the loaded sectors (10 Dec 2026, the owner: "maximum distant
## environment visibility": trees to 5 km, grass and vegetation to 8 km, terrain and mountains to
## 10 km). The loaded sectors (MasterSectorRegion, 2.6-3.8 km around the truck) keep all their
## detail; this adds, per 2 × 2 km sector of the map:
## - the horizon terrain: the natural ground (MasterTerrainModel, the same heights as the sectors')
##   on an 80 m grid with skirts, in the alpine ground material (horizon_terrain.gdshader: the same
##   colours, plus a canopy over the forests beyond the trees and the meadows' grass shading out to
##   8 km, and the haze closing the view at 10 km). Drawn out to TERRAIN_RANGE; hidden where the
##   sector's own terrain is built.
## - the horizon trees: far pictures (VegLibrary.horizon_mat) from where the sectors' pictures end
##   (2.4 km × tree distance; the two cross-fade there) to 5 km × tree distance, placed from the
##   model's forest cover with the same rules and density as the sectors' far pictures (pine and
##   leafy zones, open meadows, tree line, clear of the roads and the water).
## Everything is computed on worker threads (a few at a time, so the sectors near the truck keep
## their place); the main thread only makes the meshes. Nothing here has collision.
class_name MasterHorizon
extends Node3D

const TERRAIN_RANGE := 10000.0 ## the land is drawn to here (nearest point of a sector)
const TERRAIN_FREE := 12000.0
const STEP := 80.0 ## grid of the horizon terrain (m)
const SKIRT := 45.0
const GRASS_FAR := 8000.0 ## the meadows' grass shading and the forest canopy are painted to here
const CUT := WorldTerrain.FAR_RANGE - 300.0 ## over a loaded sector the horizon is drawn from here
const SINK := 4.0 ## the horizon's ground lies this much under the sectors' (where both are drawn)
const TREE_CELL := 14.0 ## one draw of the tree placement per cell (m)
const TREE_FREE_EXTRA := 1500.0
const MAX_TASKS := 2
const PLAN_STEP := 10.0 ## m the truck moves before the sectors are planned again (see update)
const PLAN_MAX_AGE := 0.5 ## s: planned again at least this often

var region: MasterSectorRegion
var _plan_m := Vector2(INF, INF)
var _plan_version := -1
var _plan_age := 0.0
var _plan_busy := true
var _task_keys: Array[Vector2i] = []
var model: MasterTerrainModel
var terrain_mat: ShaderMaterial
var chunks := {} ## Vector2i sector -> {"grid": Dictionary, "task", "tree_task", "trees": PackedFloat32Array, "mesh_node", "tree_node", ...}
var _jpts := PackedVector2Array() ## the junctions' centres (local x, z), for the roadside rows
var _jpts_n := -1
var _quad: ArrayMesh ## the far picture's quad with the horizon's material (shared by every sector)
var stats := {"terrain_chunks": 0, "tree_chunks": 0, "trees": 0, "terrain_ms_max": 0.0, "trees_ms_max": 0.0}
var _mat_sync := 0.0
var _tree_end := -1.0
## (13 Dec 2026) the camera's far end in the weather's fog (TimeOfDay.set_weather): where the fog
## has hidden the land completely nothing more is drawn (INF: WorldDrive.CAMERA_FAR, 10.5 km)
static var fog_view_end := INF
## the horizon trees are drawn in 1 km quarters of a sector: a quarter is left out beyond the
## trees' reach (its centre is at most ~710 m from its corners)
const TREE_QUARTER_MARGIN := 750.0


func setup(p_region: MasterSectorRegion) -> void:
	region = p_region
	model = region.model
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = load("res://materials/world/horizon_terrain.gdshader")
	_sync_material()


## The tree distance setting (VegLibrary.band_mul.z): the horizon trees' end.
static func tree_end() -> float:
	# (13 Dec 2026) the weather's fog may end them sooner (VegLibrary.set_fog_reach)
	return minf(VegLibrary.HORIZON_TREE_END * VegLibrary.band_mul.z, VegLibrary.fog_horizon_trees)


static func tree_start() -> float:
	return float(VegLibrary.SPECIES["pine_a"]["bands"][2]) * VegLibrary.band_mul.z


static func tree_reach() -> float:
	return tree_end() + VegLibrary.fade_width(tree_end()) * 0.5


## Every frame with the truck's position: starts the sectors' work, makes the meshes of finished
## work, shows the horizon terrain only where the sector's own terrain is not built, frees far ones.
func update(local: Vector3) -> void:
	var m := MasterSectorDefinition.to_master(local)
	_mat_sync -= get_process_delta_time()
	if _mat_sync <= 0.0:
		_sync_material()
		_mat_sync = 0.5
	if not is_equal_approx(_tree_end, tree_end()):
		_tree_end = tree_end()
		for s in chunks:
			var tn: Node3D = chunks[s].get("tree_node")
			if tn:
				for q in tn.get_children():
					(q as MultiMeshInstance3D).visibility_range_end = tree_reach() + TREE_QUARTER_MARGIN
		_plan_busy = true # the trees' reach changed (the weather): plan now
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		var far := minf(WorldDrive.CAMERA_FAR, fog_view_end)
		if not is_equal_approx(cam.far, far):
			cam.far = far
	# (20 Dec 2026, round 20: this planning over the ~80 sectors within 10 km took 0.54 ms of every
	# frame on the PC, the largest part of the game's own CPU time while driving, for a result that
	# only changes when the truck has moved, a sector was put in place or freed, or work is under
	# way) it runs again after PLAN_STEP m (the horizon overlaps the sectors' own ground by 300 m:
	# CUT), whenever a sector changed, a worker task finished or a mesh is still to make, and at
	# least every 0.5 s.
	_plan_age += get_process_delta_time()
	var version := region.tiles_version if region else 0
	var task_done := false
	for s in _task_keys:
		var tc: Dictionary = chunks.get(s, {})
		if (tc.get("task", -1) >= 0 and WorkerThreadPool.is_task_completed(tc["task"])) \
				or (tc.get("tree_task", -1) >= 0 and WorkerThreadPool.is_task_completed(tc["tree_task"])):
			task_done = true
			break
	if not _plan_busy and not task_done and version == _plan_version and m.distance_to(_plan_m) < PLAN_STEP and _plan_age < PLAN_MAX_AGE:
		return
	_plan_m = m
	_plan_version = version
	_plan_age = 0.0
	var running := 0
	for s in chunks:
		var c: Dictionary = chunks[s]
		if c.get("task", -1) >= 0 or c.get("tree_task", -1) >= 0:
			running += 1
	# finished work: meshes (one terrain mesh and one tree mesh per frame at most)
	var made_terrain := false
	var made_trees := false
	for s in chunks.keys():
		var c: Dictionary = chunks[s]
		if c.get("task", -1) >= 0 and WorkerThreadPool.is_task_completed(c["task"]):
			_collect(c, "task")
			running -= 1
		if c.get("tree_task", -1) >= 0 and WorkerThreadPool.is_task_completed(c["tree_task"]):
			_collect(c, "tree_task")
			running -= 1
		if not made_terrain and c.has("md") and c.get("mesh_node") == null:
			_make_terrain(s, c)
			made_terrain = true
		if not made_trees and c.has("trees") and c.get("tree_node") == null and (c["trees"] as PackedFloat32Array).size() > 0:
			_make_trees(s, c)
			made_trees = true
	# wanted sectors, nearest first
	var wanted := []
	var z := MasterSectorDefinition.ZONE
	var r := TERRAIN_RANGE
	var s0 := MasterWorld.sector_of(clampf(m.x - r, 0.0, z.end.x - 1.0), clampf(m.y - r, 0.0, z.end.y - 1.0))
	var s1 := MasterWorld.sector_of(clampf(m.x + r, 0.0, z.end.x - 1.0), clampf(m.y + r, 0.0, z.end.y - 1.0))
	for sy in range(s0.y, s1.y + 1):
		for sx in range(s0.x, s1.x + 1):
			var s := Vector2i(sx, sy)
			var d := _near(s, m)
			if d < TERRAIN_RANGE:
				wanted.append([d, s])
	wanted.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var t_reach := tree_reach()
	for e in wanted:
		var s: Vector2i = e[1]
		var d: float = e[0]
		if not chunks.has(s):
			chunks[s] = {}
		var c: Dictionary = chunks[s]
		if running < MAX_TASKS and not c.has("grid") and c.get("task", -1) < 0:
			c["res"] = {}
			c["task"] = WorkerThreadPool.add_task(_compute_terrain.bind(s, c["res"]), false, "horizon terrain")
			running += 1
		# trees: for sectors reaching beyond where the sectors' own pictures end, within the reach
		var far_pt := _far(s, m)
		var needs_trees := d < t_reach and far_pt > tree_start() - 200.0
		if needs_trees and running < MAX_TASKS and c.has("grid") and c.get("task", -1) < 0 and not c.has("trees") and c.get("tree_task", -1) < 0:
			c["tree_res"] = {}
			c["tree_task"] = WorkerThreadPool.add_task(_compute_trees.bind(s, c["grid"], c["tree_res"], region.roads, _junction_points(), _area_polys()), false, "horizon trees")
			running += 1
	# shown where the sector's own terrain is not built; freed far away
	for s in chunks.keys():
		var c: Dictionary = chunks[s]
		var d := _near(s, m)
		var mn: Node3D = c.get("mesh_node")
		if mn:
			# a loaded sector draws its own ground to WorldTerrain.FAR_RANGE (its far chunks by their
			# centres): the horizon is drawn there from a little before (CUT), 4 m lower (SINK), and
			# not at all for a loaded sector that lies wholly nearer
			var t: Dictionary = region.tiles.get(s, {})
			var ready: bool = not t.is_empty() and t.get("ready", false)
			mn.visible = not ready or _far(s, m) > CUT
			var cut := CUT if ready else 0.0
			if float(c.get("cut", -1.0)) != cut:
				c["cut"] = cut
				(mn as GeometryInstance3D).set_instance_shader_parameter("hz_cut", cut)
		if c.get("tree_node") != null and d > t_reach + TREE_FREE_EXTRA:
			(c["tree_node"] as Node).queue_free()
			c.erase("tree_node")
			c.erase("trees")
		if d > TERRAIN_FREE and c.get("task", -1) < 0 and c.get("tree_task", -1) < 0:
			for k in ["mesh_node", "tree_node"]:
				if c.get(k) != null:
					(c[k] as Node).queue_free()
			chunks.erase(s)
	# meshes still to make (one of each a frame): plan again next frame; tasks under way: again as
	# soon as one has finished (the slots are full until then, nothing new could start)
	_plan_busy = false
	_task_keys.clear()
	for s in chunks:
		var c: Dictionary = chunks[s]
		if c.get("task", -1) >= 0 or c.get("tree_task", -1) >= 0:
			_task_keys.append(s)
		if (c.has("md") and c.get("mesh_node") == null) \
				or (c.has("trees") and c.get("tree_node") == null and (c["trees"] as PackedFloat32Array).size() > 0):
			_plan_busy = true


## Blocks until every wanted sector's terrain and trees are made (the tests).
func finish_all(local: Vector3) -> void:
	for i in 4000: # (70 x 60 km map: up to ~150 sectors within 10 km, each a terrain and a tree task)
		update(local)
		var busy := false
		for s in chunks:
			var c: Dictionary = chunks[s]
			if c.get("task", -1) >= 0 or c.get("tree_task", -1) >= 0:
				busy = true
				_collect(c, "task" if c.get("task", -1) >= 0 else "tree_task")
				break
			if (c.has("md") and c.get("mesh_node") == null) or (c.has("trees") and c.get("tree_node") == null and (c["trees"] as PackedFloat32Array).size() > 0):
				busy = true
		if not busy:
			update(local)
			var again := false
			for s in chunks:
				var c: Dictionary = chunks[s]
				if c.get("task", -1) >= 0 or c.get("tree_task", -1) >= 0:
					again = true
			if not again:
				return


## A finished task's results into its sector's entry (main thread).
func _collect(c: Dictionary, key: String) -> void:
	WorkerThreadPool.wait_for_task_completion(c[key])
	c[key] = -1
	var res: Dictionary = c[("res" if key == "task" else "tree_res")]
	c.merge(res, true)
	c.erase("res" if key == "task" else "tree_res")


func _exit_tree() -> void:
	for s in chunks:
		var c: Dictionary = chunks[s]
		for k in ["task", "tree_task"]:
			if c.get(k, -1) >= 0:
				WorkerThreadPool.wait_for_task_completion(c[k])
				c[k] = -1


func _near(s: Vector2i, m: Vector2) -> float:
	var rc := MasterWorld.sector_rect(s)
	var q := Vector2(clampf(m.x, rc.position.x, rc.end.x), clampf(m.y, rc.position.y, rc.end.y))
	return q.distance_to(m)


func _far(s: Vector2i, m: Vector2) -> float:
	var rc := MasterWorld.sector_rect(s)
	return maxf(maxf((rc.position - m).length(), (rc.end - m).length()), maxf((Vector2(rc.position.x, rc.end.y) - m).length(), (Vector2(rc.end.x, rc.position.y) - m).length()))


## The ground material's settings (textures, snow, wetness) and the scene's haze, copied over.
func _sync_material() -> void:
	var src: ShaderMaterial = region.mats.terrain
	for u in src.shader.get_shader_uniform_list():
		var n: String = u["name"]
		terrain_mat.set_shader_parameter(n, src.get_shader_parameter(n))
	var fog: Array = VegLibrary._fog
	if (fog[1] as Vector4).x >= 0.0:
		terrain_mat.set_shader_parameter("hz_fog_color", fog[0])
		terrain_mat.set_shader_parameter("hz_fog_depth", fog[1])
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	terrain_mat.set_shader_parameter("hz_end", minf(TERRAIN_RANGE, cam.far if cam else TERRAIN_RANGE))
	terrain_mat.set_shader_parameter("canopy_from", tree_end() - 1000.0)
	terrain_mat.set_shader_parameter("canopy_to", tree_end() + 200.0)
	terrain_mat.set_shader_parameter("grass_far", GRASS_FAR)


# ------------------------------------------------------------------ worker threads

## The sector's grid: natural height and cover at every 80 m vertex (master positions), and the
## mesh with its skirts (data only).
func _compute_terrain(s: Vector2i, c: Dictionary) -> void: # (c: this task's own result dictionary)
	var t0 := Time.get_ticks_usec()
	var rc := MasterWorld.sector_rect(s)
	var nx := int(ceil(rc.size.x / STEP)) + 1
	var nz := int(ceil(rc.size.y / STEP)) + 1
	var h := PackedFloat32Array()
	var forest := PackedFloat32Array()
	var field := PackedFloat32Array()
	var wet := PackedFloat32Array()
	var sdf := PackedFloat32Array()
	var urban := PackedFloat32Array()
	for arr in [h, forest, field, wet, sdf, urban]:
		arr.resize(nx * nz)
	for j in nz:
		for i in nx:
			var p := Vector2(minf(rc.position.x + i * STEP, rc.end.x), minf(rc.position.y + j * STEP, rc.end.y))
			var smp := model.sample(p.x, p.y)
			var k := j * nx + i
			# the lakes and rivers: their surface (the shader paints the map's water there)
			h[k] = float(smp["level"]) if float(smp["sdf"]) < 0.0 else float(smp["h"])
			forest[k] = float(smp["forest"])
			field[k] = float(smp["field"])
			wet[k] = float(smp["wet"])
			sdf[k] = float(smp["sdf"])
			urban[k] = float(smp["urban"])
	var grid := {"nx": nx, "nz": nz, "rect": rc, "h": h, "forest": forest, "field": field, "wet": wet, "sdf": sdf, "urban": urban}
	var md := MeshData.new()
	md.use_colors = true
	var o := MasterSectorDefinition.ORIGIN
	for j in nz:
		for i in nx:
			var k := j * nx + i
			var p := Vector2(minf(rc.position.x + i * STEP, rc.end.x), minf(rc.position.y + j * STEP, rc.end.y)) - o
			var il := maxi(i - 1, 0)
			var ir := mini(i + 1, nx - 1)
			var jl := maxi(j - 1, 0)
			var jr := mini(j + 1, nz - 1)
			var dx := (h[j * nx + ir] - h[j * nx + il]) / maxf((ir - il) * STEP, 1.0)
			var dz := (h[jr * nx + i] - h[jl * nx + i]) / maxf((jr - jl) * STEP, 1.0)
			md.add_vertex(Vector3(p.x, h[k] - SINK, p.y), Vector3(-dx, 1.0, -dz).normalized(), p, Color(0.0, forest[k], wet[k], 1.0 - field[k]))
	for j in nz - 1:
		for i in nx - 1:
			var v00 := j * nx + i
			var v10 := v00 + 1
			var v01 := v00 + nx
			var v11 := v01 + 1
			md.add_tri(v00, v10, v01)
			md.add_tri(v10, v11, v01)
	# skirts all round (cracks against the sectors' finer ground)
	var edges := []
	for i in nx - 1:
		edges.append([i, i + 1])
		edges.append([(nz - 1) * nx + i, (nz - 1) * nx + i + 1])
	for j in nz - 1:
		edges.append([j * nx, (j + 1) * nx])
		edges.append([j * nx + nx - 1, (j + 1) * nx + nx - 1])
	for e in edges:
		var va: int = e[0]
		var vb: int = e[1]
		var sa := md.add_vertex(md.verts[va] - Vector3(0, SKIRT, 0), md.normals[va], md.uvs[va] if md.uvs.size() > va else Vector2.ZERO, md.colors[va])
		var sb := md.add_vertex(md.verts[vb] - Vector3(0, SKIRT, 0), md.normals[vb], md.uvs[vb] if md.uvs.size() > vb else Vector2.ZERO, md.colors[vb])
		md.add_tri(va, vb, sb)
		md.add_tri(va, sb, sa)
		md.add_tri(va, sb, vb)
		md.add_tri(va, sa, sb)
	c["md"] = md
	c["grid"] = grid
	c["terrain_ms"] = (Time.get_ticks_usec() - t0) / 1000.0


## The horizon trees of a sector: one draw per 14 m cell with the same chances as the sectors'
## planting (MasterVegetation.plan) times the far pictures' share (density far × thinning), so a
## horizon forest is as dense as the loaded one's far pictures.
func _compute_trees(s: Vector2i, g: Dictionary, c: Dictionary, roads: Array = [], jpts := PackedVector2Array(), polys: Array = []) -> void: # (c: this task's own result dictionary)
	var t0 := Time.get_ticks_usec()
	var rc: Rect2 = g["rect"]
	var o := MasterSectorDefinition.ORIGIN
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(s) ^ 0x4f17
	var biome := FastNoiseLite.new()
	biome.seed = 1913
	biome.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	biome.frequency = 1.0 / 8000.0
	biome.fractal_octaves = 3
	var clump := FastNoiseLite.new()
	clump.seed = 77
	clump.noise_type = FastNoiseLite.TYPE_SIMPLEX
	clump.frequency = 1.0 / 260.0
	clump.fractal_octaves = 2
	# trees per 8 m vertex in the sectors -> per 14 m cell; the far pictures' share
	var per_cell := (TREE_CELL * TREE_CELL) / 64.0 * VegLibrary.density_far * VegLibrary.THIN_KEEP
	var buf := PackedFloat32Array()
	var b0 := float(VegLibrary.SPECIES["pine_a"]["bands"][2]) / 10000.0
	var b1 := VegLibrary.HORIZON_TREE_END / 10000.0
	var ncx := int(ceil(rc.size.x / TREE_CELL))
	var ncz := int(ceil(rc.size.y / TREE_CELL))
	for cz in ncz:
		for cx in ncx:
			var px := rc.position.x + (cx + 0.5) * TREE_CELL + rng.randf_range(-6.0, 6.0)
			var pz := rc.position.y + (cz + 0.5) * TREE_CELL + rng.randf_range(-6.0, 6.0)
			var r_draw := rng.randf()
			if not rc.has_point(Vector2(px, pz)):
				continue
			var gv := _grid_at(g, px, pz)
			var hgt: float = gv[0]
			if hgt > MasterVegetation.TREELINE + 40.0 or float(gv[4]) < 15.0 or float(gv[6]) < 0.72:
				continue
			if model.road_distance(px, pz) < 18.0:
				continue
			var f: float = gv[1]
			var fld: float = gv[2]
			var u: float = gv[5]
			var score := biome.get_noise_2d(px, pz) * 3.0 + clampf((hgt - 900.0) / 900.0, -0.3, 0.5)
			var reg := "pine" if score > 0.0 or hgt > 1500.0 else "leafy"
			var p_tree := 0.0
			var cl := clump.get_noise_2d(px, pz)
			if u >= 0.45:
				p_tree = 0.05 + maxf(cl, 0.0) * 0.25
				reg = "leafy"
			elif f >= 0.25:
				p_tree = clampf(0.5 + f * 0.45, 0.0, 0.93)
			elif float(gv[4]) < 45.0:
				p_tree = 0.5
			elif fld >= 0.5:
				p_tree = 0.008
			else:
				p_tree = 0.02 + (0.55 if cl > 0.42 else 0.0)
			if hgt > MasterVegetation.TREELINE - 250.0:
				p_tree *= 0.55
			var remote := model.road_distance(px, pz) > MasterVegetation.REMOTE_ROAD_DIST
			if remote:
				p_tree *= MasterVegetation.REMOTE_KEEP
			# extra pines in dense pine woods (35 % of the draws in the sectors); leafy crowns sparser
			var mean := p_tree * per_cell * (1.0 + (0.35 if reg == "pine" and f > 0.4 and not VegLibrary.PINES_ONLY else 0.0))
			var n := int(mean) + (1 if r_draw < mean - floorf(mean) else 0)
			for q in n:
				var id := MasterVegetation._tree_species(reg, rng)
				if VegLibrary.SPECIES[id]["kind"] == "leafy" and rng.randf() < 0.3:
					continue
				var imp: Array = VegLibrary.impostor_rect.get(id, [])
				if imp.is_empty():
					continue
				var tx := px + (rng.randf_range(-4.0, 4.0) if q > 0 else 0.0)
				var tz := pz + (rng.randf_range(-4.0, 4.0) if q > 0 else 0.0)
				var sp: Dictionary = VegLibrary.SPECIES[id]
				var hr: Array = sp["h"]
				var th := rng.randf_range(hr[0], hr[1]) * (MasterVegetation.REMOTE_GROW if remote else 1.0)
				var y := float(_grid_at(g, tx, tz)[0]) - 0.6
				var w := th * float(imp[1])
				var hh := th * float(imp[2])
				var rr: Color = imp[0]
				var tn: Color = VegLibrary.IMPOSTOR_TINT.get(sp["kind"], Color.WHITE) * VegLibrary.LEAF_TINT.get(sp["kind"], Color.WHITE)
				buf.append_array(PackedFloat32Array([w, b0, tn.b, tx - o.x, tn.r, hh, 0.0, y, tn.g, b1, w, tz - o.y, rr.r, rr.g, rr.b, rr.a]))
	# the rows of four across each roadside (MasterVegetation.roadside_rows): the same trees as the
	# sectors plant (seed, kind, size, place), so a row is seen from 5 km in and never changes
	var rr := RandomNumberGenerator.new()
	for e in MasterVegetation.roadside_rows(roads, Rect2(rc.position - o, rc.size), model, o, jpts, polys):
		var lp: Vector2 = e[0]
		rr.seed = e[1]
		var id := MasterVegetation._tree_species(e[2], rr)
		var imp: Array = VegLibrary.impostor_rect.get(id, [])
		if imp.is_empty():
			continue
		# (as MasterVegetation._put: the jitter, then the size)
		var tx := lp.x + rr.randf_range(-MasterVegetation.ROW_JITTER, MasterVegetation.ROW_JITTER)
		var tz := lp.y + rr.randf_range(-MasterVegetation.ROW_JITTER, MasterVegetation.ROW_JITTER)
		var sp: Dictionary = VegLibrary.SPECIES[id]
		var hr: Array = sp["h"]
		var th := rr.randf_range(hr[0], hr[1])
		var y := float(_grid_at(g, tx + o.x, tz + o.y)[0]) - 0.6
		var rr_c: Color = imp[0]
		var tn: Color = VegLibrary.IMPOSTOR_TINT.get(sp["kind"], Color.WHITE) * VegLibrary.LEAF_TINT.get(sp["kind"], Color.WHITE)
		buf.append_array(PackedFloat32Array([th * float(imp[1]), b0, tn.b, tx, tn.r, th * float(imp[2]), 1.0, y, tn.g, b1, th * float(imp[1]), tz, rr_c.r, rr_c.g, rr_c.b, rr_c.a]))
		c["row_trees"] = int(c.get("row_trees", 0)) + 1
	c["trees"] = buf
	# (13 Dec 2026) the rows sorted into the sector's four 1 km quarters here, off the main thread
	# (MasterHorizon._make_trees draws one node per quarter)
	var lo := rc.position - o
	var half := rc.size * 0.5
	var counts := PackedInt32Array([0, 0, 0, 0])
	var which := PackedByteArray()
	which.resize(buf.size() / 16)
	for k in which.size():
		var qx := 1 if buf[k * 16 + 3] >= lo.x + half.x else 0
		var qz := 1 if buf[k * 16 + 11] >= lo.y + half.y else 0
		which[k] = qz * 2 + qx
		counts[qz * 2 + qx] += 1
	var quarters := []
	for q in 4:
		var qb := PackedFloat32Array()
		qb.resize(counts[q] * 16)
		quarters.append(qb)
	for q in 4:
		var qb: PackedFloat32Array = quarters[q]
		var n := 0
		for k in which.size():
			if which[k] == q:
				for j in 16:
					qb[n * 16 + j] = buf[k * 16 + j]
				n += 1
		quarters[q] = qb
	c["tree_quarters"] = quarters
	c["trees_ms"] = (Time.get_ticks_usec() - t0) / 1000.0


## Height (as the mesh's triangles), forest, field, wet, water distance, urban and the slope's
## up component at a master position in the grid.
static func _grid_at(g: Dictionary, x: float, z: float) -> Array:
	var rc: Rect2 = g["rect"]
	var nx: int = g["nx"]
	var nz: int = g["nz"]
	var fx := clampf((x - rc.position.x) / STEP, 0.0, nx - 1.001)
	var fz := clampf((z - rc.position.y) / STEP, 0.0, nz - 1.001)
	var i := int(fx)
	var j := int(fz)
	var ax := fx - i
	var az := fz - j
	var k00 := j * nx + i
	var k10 := k00 + 1
	var k01 := k00 + nx
	var k11 := k01 + 1
	var hh: PackedFloat32Array = g["h"]
	var y: float
	if ax + az <= 1.0:
		y = hh[k00] + (hh[k10] - hh[k00]) * ax + (hh[k01] - hh[k00]) * az
	else:
		y = hh[k11] + (hh[k01] - hh[k11]) * (1.0 - ax) + (hh[k10] - hh[k11]) * (1.0 - az)
	var out := [y]
	for key in ["forest", "field", "wet", "sdf", "urban"]:
		var a: PackedFloat32Array = g[key]
		out.append(lerpf(lerpf(a[k00], a[k10], ax), lerpf(a[k01], a[k11], ax), az))
	var dx := (hh[k10] - hh[k00] + hh[k11] - hh[k01]) * 0.5 / STEP
	var dz := (hh[k01] - hh[k00] + hh[k11] - hh[k10]) * 0.5 / STEP
	out.append(Vector3(-dx, 1.0, -dz).normalized().y)
	return out


# ------------------------------------------------------------------ main thread

func _make_terrain(s: Vector2i, c: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	var mi := MeshInstance3D.new()
	mi.name = "Horizon_%d_%d" % [s.x, s.y]
	mi.mesh = (c["md"] as MeshData).to_mesh(terrain_mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	c["mesh_node"] = mi
	c.erase("md")
	stats["terrain_chunks"] += 1
	stats["terrain_ms_max"] = maxf(float(stats["terrain_ms_max"]), float(c.get("terrain_ms", 0.0)))
	stats["make_terrain_ms_max"] = maxf(float(stats.get("make_terrain_ms_max", 0.0)), (Time.get_ticks_usec() - t0) / 1000.0)


func _make_trees(s: Vector2i, c: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	var buf: PackedFloat32Array = c["trees"]
	if _quad == null:
		_quad = VegLibrary.impostor_quad.duplicate() as ArrayMesh
		_quad.surface_set_material(0, VegLibrary.horizon_mat)
	var rc := MasterWorld.sector_rect(s)
	var lo := rc.position - MasterSectorDefinition.ORIGIN
	var half := rc.size * 0.5
	# (13 Dec 2026) the sector's trees in four 1 km quarters (sorted on the worker thread): where
	# the fog ends the trees, Godot leaves out each quarter beyond them (one node per sector kept
	# 2 km squares to 1.5 km past their end)
	var rows: Array = c.get("tree_quarters", [buf, PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()])
	var node := Node3D.new()
	node.name = "HorizonTrees_%d_%d" % [s.x, s.y]
	var total := 0
	for q in 4:
		var qb: PackedFloat32Array = rows[q]
		if qb.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = _quad
		mm.instance_count = qb.size() / 16
		mm.buffer = qb
		var ql := lo + Vector2(q % 2, q / 2) * half
		mm.custom_aabb = AABB(Vector3(ql.x - 50.0, -500.0, ql.y - 50.0), Vector3(half.x + 100.0, 6000.0, half.y + 100.0))
		var mi := MultiMeshInstance3D.new()
		mi.name = "HorizonTrees_%d_%d_q%d" % [s.x, s.y, q]
		mi.multimesh = mm
		MasterVegetation._no_interpolation(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = tree_reach() + TREE_QUARTER_MARGIN
		node.add_child(mi)
		total += mm.instance_count
	add_child(node)
	c["tree_node"] = node
	c.erase("tree_quarters")
	# the rows live in the MultiMesh now: keep only the mark that this sector's trees are made
	c["trees"] = PackedFloat32Array()
	stats["tree_chunks"] += 1
	stats["trees"] += total
	stats["trees_ms_max"] = maxf(float(stats["trees_ms_max"]), float(c.get("trees_ms", 0.0)))
	stats["make_trees_ms_max"] = maxf(float(stats.get("make_trees_ms_max", 0.0)), (Time.get_ticks_usec() - t0) / 1000.0)


## The junctions' centres (local x, z), as the sectors' planting gets them (main thread).
## The paved areas ({"poly", "skirt"}, local x, z), for the roadside rows (as the sectors').
func _area_polys() -> Array:
	return region.areas


func _junction_points() -> PackedVector2Array:
	if _jpts_n != region.junctions.size():
		_jpts_n = region.junctions.size()
		_jpts = PackedVector2Array()
		for j in region.junctions:
			var o := (j["main"] as RoadPath).frame_at(j["s"]).origin
			_jpts.append(Vector2(o.x, o.z))
	return _jpts

