## The vegetation of the master map, made only of the user's models (VegLibrary), streamed with
## the sectors.
##
## WHERE (plan(), worker thread, per sector) follows the existing map: the terrain model's forest
## cover, water, fields, towns, height and slope. A slow noise over the whole map splits the
## forests into regions of almost only pines, almost only leafy trees and mixed woods; high
## ground and mountain slopes lean to pines, the banks of rivers and lakes to leafy trees. Open
## green land gets copses, scattered trees and bushes; rural roads get hedgerows of bushes (never
## within 4 m of the road, no trees within 7 m, nothing but grass near junctions); the urban areas
## (no buildings any more) are open parkland; the town plots get bushes and grass, no trees.
## Nothing grows on roads, bridges, tunnels, paved areas, the airfield, water or cliffs.
##
## HOW it is drawn (Android): every species and level of detail is one MultiMesh per quadrant
## around the truck (the renderer leaves out the quadrants behind the camera). Around the truck
## the model itself (lod0), then the lighter copy (lod1), then a picture of the model (far chunks
## of 1 km, one draw call each for every species); at each band end the two levels cross-fade
## (dither, VegLibrary.fade_width), so a tree never pops and is never missing. The near and middle
## rings are cut out of the sectors' cell-sorted buffers on a worker thread when the truck has
## moved 9 m and put in place on the main thread. Grass clumps are made only in 16 m cells within
## 55 m of the truck. The trunks within 45 m of the truck get collision cylinders (layer 2, like
## the buildings had: the truck body hits them, the wheel rays do not).
class_name MasterVegetation
extends Node3D

const FAR_CHUNKS := VegSector.CHUNKS * VegSector.CHUNKS
const SLACK := 20.0 ## the rings are cut out again when the truck has moved this far
const QUADS := 4 ## ring nodes per species and level: one per quadrant around the truck
const GRASS_CELL := 16.0
const GRASS_R := 78.0 ## (was 55: the owner wants the grass to show further, 8 Dec 2026)
const COLLIDE_R := 45.0
const MAX_TRUNKS := 160
const NEW_TRUNKS := 32 ## at most this many trunk shapes moved per ring rebuild (nearest first)
## the Swiss tree line (the terrain model's: forests up to about 1 950 m). It was still 880 m,
## from an older map: nothing grew on most of the Alps.
const TREELINE := MasterTerrainModel.TREELINE
const TREE_CLEAR := 7.0 ## no tree trunk within this of the road's flat zone (m)
const BUSH_CLEAR := 4.0
## Woods this far from every road can only be seen from afar (as pictures: the models are drawn
## within 260 m of the truck): no models are kept for them, the trees stand 40 % further apart
## (their pictures a little bigger, so the forest stays closed) and there are no bushes or small
## plants. The phone has fewer instances to keep and draw (8 Dec 2026: "los árboles que están a
## mucha distancia y difícil acceso no lo hagas detallado").
const REMOTE_ROAD_DIST := 350.0
const REMOTE_KEEP := 0.6
const REMOTE_GROW := 1.2
const BRIDGE_CLEAR := 9.0 ## nothing grows within this of a bridge deck's edge (m)
const GRASS_CLEAR := 1.2
const JUNCTION_CLEAR := 35.0 ## only grass this close to a junction or a paved area
## (11 Dec 2026, the owner: "four trees horizontally on the left, four on the right", loaded from
## the far distance towards the truck) Along every road, every ROW_STEP m, a row of ROW_TREES trees
## runs straight out from each side of the road, across the roadside (ROW_GAP m apart, the first
## ROW_MARGIN m beyond the road's verge): seen from the cab, the trees side by side on the left
## and on the right. The same rows (roadside_rows) are planted by the sectors (models and far
## pictures) and by the horizon (its pictures to 5 km), so a row is seen from the horizon in.
## (11 Dec 2026, the owner: "increase the number of trees in each horizontal row, expand the rows
## farther into the landscape") eight trees a row (was four): from 8.5 to 64.5 m beyond the verge.
## (12 Dec 2026) Trees further than this from the road's flat zone (and its verge) are drawn as
## their forest variant (VegLibrary.FOREST_OF: lighter copy and far picture sooner); the nearer
## ones, the first trees on both sides of every road, keep the full models.
const ROADSIDE_FULL := 26.0
const ROW_STEP := 60.0
const ROW_TREES := 8
const ROW_GAP := 8.0
const ROW_MARGIN := TREE_CLEAR + 1.5 ## the first tree this far beyond the verge (road_dist counts from the verge + 0.5 m)
const JUNCTION_SIGHT := 50.0 ## only grass this close to a junction's centre

var sectors := {} ## Vector2i -> VegSector
const CAP_STEP := 256 ## MultiMesh capacity steps (instances)
var _trunk_at := PackedVector3Array() ## the trunk each collision shape stands on
var stats := {"rebuilds": 0, "rebuild_ms_max": 0.0, "gather_ms_max": 0.0, "apply_ms_max": 0.0, "grass_cells": 0, "near": 0, "middle": 0, "shadow": 0, "grass": 0, "trunks": 0}
var _mmi := {} ## species id -> [lod0 quadrant MultiMeshInstance3Ds (QUADS) or null, lod1 or null, shadow level or null]
var _grass_mmi := {} ## species id -> MultiMeshInstance3D
var _grass_cells := {} ## Vector2i -> {species id: PackedFloat32Array}
var _grass_dirty := false
var _last := Vector2(INF, INF)
var _body := StaticBody3D.new()
var _trunks := [] ## CollisionShape3D pool
var _task := -1 ## WorkerThreadPool task cutting the rings out (-1: none)
var _task_out := {} ## its result
var _applied := {} ## per species, level and quadrant: the instances its MultiMesh holds (written on the main thread between worker tasks)
var ring_p := Vector2(INF, INF) ## centre of the rings now in the MultiMeshes

## Forward-biased streaming (9 Dec 2026, the owner: "trees must load progressively BEFORE the
## truck reaches their location", along the road, on both sides, around the coming curves).
## AHEAD_POINTS points on the road ahead of the truck, AHEAD_STEP m apart along the road itself
## (its curves, not a straight line), in the direction of travel (the truck's velocity; standing,
## the way it faces). Each point has a cost of AHEAD_COST × its distance along the road; a plant's
## distance for its level of detail is the smallest of its distance to the truck and its distance
## to a point plus that point's cost (VegSector.metric, veg_dist in the shaders). So along the road
## ahead the models, the lighter copies and the pictures reach about 1 / AHEAD_COST times as far
## as around the truck (pines: models to ~150 m ahead instead of 90 m, lighter copies to ~320 m
## instead of 200 m), on both roadsides; behind the truck nothing changes. The rings are cut out
## with the same distance, so they hold the trees ahead before the truck gets there.
## The points move smoothly (AHEAD_SMOOTH): a change of road (a junction) or of direction slides
## them over about a second, so no tree switches level at once (no pop); within a road they move
## with the truck and never jump.
static var forward_bias := true ## (the tests compare with the plain distance: false)
const AHEAD_POINTS := 6
const AHEAD_STEP := 50.0
const AHEAD_COST := 0.6
const AHEAD_SMOOTH := 2.5 ## 1/s
## at most this fast (m/s) relative to the truck: a change of road or a U-turn slides the points
## (and their costs) over seconds, never in a frame; a tree's distance then changes by at most
## ~1 m per frame at 30 FPS, so it crosses even the narrowest cross-fade (6 m) over several frames
const AHEAD_SLIDE := 30.0
const ROAD_KEEP := 25.0 ## the truck stays on its road while this close to its centre line (m)
const ROAD_FIND := 40.0 ## a road is taken when the truck is this close to it
var region: WorldRegion ## its roads
var heading := Vector2.ZERO ## the way the truck faces (x, z), set by WorldDrive every frame
var ahead := PackedVector4Array() ## the points now (x, z, cost, on)
var _ahead_cut := PackedVector4Array() ## the points the rings now in the MultiMeshes were cut with
var _road: RoadPath = null
var _road_dir := 1.0
var _road_check := 0.0
var _road_rects := {} ## RoadPath -> Rect2 (x, z) of its centre line
var _prev_p := Vector2(INF, INF)
var _prev_t := 0
var _prev_frame := -1


func _init() -> void:
	VegLibrary.load_all()
	for id in VegLibrary.SPECIES:
		var lods: Array = VegLibrary.meshes.get(id, [null, null])
		var kind: String = VegLibrary.SPECIES[id]["kind"]
		var pair := [null, null] if lods.size() < 3 else [null, null, null]
		for lod in lods.size():
			if lods[lod] == null:
				continue
			# grass: one node (55 m); the rings: one per quadrant around the truck
			var quads := []
			for q in (1 if kind == "grass" else QUADS):
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = lods[lod]
				var mi := MultiMeshInstance3D.new()
				mi.name = "%s_lod%d" % [id, lod] if kind == "grass" else ("%s_lod%d_q%d" % [id, lod, q] if lod < 2 else "%s_lod1shadow_q%d" % [id, q])
				mi.multimesh = mm
				_no_interpolation(mi)
				mi.visible = false # until it has instances
				# trees and bushes cast the sun's shadow (8 Dec 2026, the player's ask: dynamic shadows
				# on everything). The sun's shadow now reaches 90 m in two splits and fades out over its
				# last quarter (WorldDrive._world_shadows), so no shadow pops in as the truck comes
				# near; the crowns do not receive it (their own light, foliage.gdshaderinc), so their
				# leaf cards do not shimmer. The wind moves the shadows with the plants. The grass
				# clumps (thousands of small cards near the road) do not cast: the shadow pass over
				# them would cost more than it shows, on a phone that already runs warm.
				# Since 8 Dec 2026 (forest frame rate) the levels the camera sees cast nothing: the
				# third level (VegLibrary.shadow_reach) casts for them, drawn only into the shadow map
				# (the lighter copy, for the plants near enough for their shadow to show).
				if lod == 2:
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				else:
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mi)
				quads.append(mi)
			pair[lod] = quads
		if kind == "grass":
			_grass_mmi[id] = pair[0][0] if pair[0] != null else null
		else:
			_mmi[id] = pair
	_body.name = "TrunkCollision"
	_body.collision_layer = 2
	_body.collision_mask = 0
	add_child(_body)
	for q in MAX_TRUNKS:
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.height = 6.0
		sh.radius = 0.3
		cs.shape = sh
		cs.disabled = true
		_body.add_child(cs)
		_trunks.append(cs)


# ------------------------------------------------------------------ streaming (main thread)

func add_sector(s: Vector2i, v: VegSector) -> void:
	sectors[s] = v
	_last = Vector2(INF, INF) # cut the rings again (this sector may be in them)


func remove_sector(s: Vector2i) -> void:
	if not sectors.has(s):
		return
	(sectors[s] as VegSector).terrain = null # breaks the terrain <-> vegetation cycle so both are freed
	sectors.erase(s)
	for c in _grass_cells.keys():
		if _sector_of(Vector2(c) * GRASS_CELL) == s:
			_grass_cells.erase(c)
			_grass_dirty = true
	_last = Vector2(INF, INF)


## Far pictures of a sector's trees, chunks [c0, c1) (1 km each): built with the sector, freed with it.
func build_far(v: VegSector, node: Node3D, c0: int, c1: int) -> void:
	if VegLibrary.impostor_quad == null:
		return
	for c in range(c0, mini(c1, FAR_CHUNKS)):
		if c >= v.far_count.size() or v.far_count[c] == 0:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = VegLibrary.impostor_quad
		# tree density (graphics settings): the first trees of the chunk by rank (VegSector.finish_far)
		var n := v.far_count[c]
		var fi := VegSector.frac_index(VegLibrary.density_far)
		if fi >= 0 and fi < v.far_keep.size():
			n = v.far_keep[fi][c]
		if n == 0:
			continue
		mm.instance_count = n
		mm.buffer = v.far[c] if n == v.far_count[c] else (v.far[c] as PackedFloat32Array).slice(0, n * 16)
		var mi := MultiMeshInstance3D.new()
		mi.name = "FarTrees_%d" % c
		mi.multimesh = mm
		_no_interpolation(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# the whole chunk (1 km) is left out beyond the pictures' reach (graphics: tree distance)
		mi.visibility_range_end = VegLibrary.far_reach() + 750.0
		node.add_child(mi)
		_build_shadows(v, node, c, n)


## (10 Dec 2026) Simulated shadows on the ground (tree_shadow.gdshader) of a chunk's trees: the
## trees with a far picture (the first n rows) out to 2 km; the rest (left out of the pictures at
## medium density, drawn as models near the truck) out to SIM_SHADOW_NEAR. The rows are the far
## pictures' own. Built and freed with the chunk's pictures.
func _build_shadows(v: VegSector, node: Node3D, c: int, n: int) -> void:
	if VegLibrary.shadow_quad == null:
		return
	var all: PackedFloat32Array = v.far[c]
	var total := v.far_count[c]
	var cx := v.origin.x + (c % VegSector.CHUNKS) * 1000.0
	var cz := v.origin.y + (c / VegSector.CHUNKS) * 1000.0
	# the shader moves each quad up to ~90 m from its tree: the chunk's box, widened
	var box := AABB(Vector3(cx - 120.0, -500.0, cz - 120.0), Vector3(1240.0, 6000.0, 1240.0))
	for part in 2:
		var rows := all.slice(0, n * 16) if part == 0 else all.slice(n * 16, total * 16)
		var count := rows.size() / 16
		if count == 0:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = VegLibrary.shadow_quad
		mm.instance_count = count
		mm.buffer = rows
		mm.custom_aabb = box
		var mi := MultiMeshInstance3D.new()
		mi.name = "TreeShadows_%d_%d" % [c, part]
		mi.multimesh = mm
		mi.material_override = VegLibrary.shadow_far_mat if part == 0 else VegLibrary.shadow_near_mat
		_no_interpolation(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = (VegLibrary.SIM_SHADOW_END if part == 0 else VegLibrary.SIM_SHADOW_NEAR) + 750.0
		node.add_child(mi)


## The far pictures again, after a change of tree density or distance (graphics settings).
func rebuild_far(v: VegSector, node: Node3D) -> void:
	for ch in node.get_children():
		if str(ch.name).begins_with("FarTrees_") or str(ch.name).begins_with("TreeShadows_"):
			node.remove_child(ch)
			ch.queue_free()
	build_far(v, node, 0, FAR_CHUNKS)


## Tree density or distance changed (graphics settings): the rings are cut out again at once.
func settings_changed() -> void:
	_last = Vector2(INF, INF)
	_applied.clear()


## The cause of the flicker of the trees and plants (the user's phone video, 8 Dec 2026): while
## driving the game smooths every node between physics ticks (physics interpolation), and a
## MultiMeshInstance3D follows its node, so Godot drew every instance between its transform of
## the last tick and of this one. When the rings or the grass cells are cut out again, instance i
## becomes another plant: for one frame it was drawn half-way between the two (clumps on the
## asphalt, trees jumping). The vegetation never moves: no smoothing.
static func _no_interpolation(mi: MultiMeshInstance3D) -> void:
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## Every frame with the truck's position: the shaders' focus; the near and middle rings when the
## truck has moved SLACK m (cut out on a worker thread, put in the MultiMeshes on a later frame;
## the rings reach SLACK m beyond their bands, so the shaders' bands stay covered meanwhile; with
## force at once, on this thread); the grass cells near the truck (a few per frame).
func update(local: Vector3, force := false) -> void:
	VegLibrary.set_focus(local)
	var p := Vector2(local.x, local.z)
	_update_ahead(p, force)
	if _task >= 0 and (force or WorkerThreadPool.is_task_completed(_task)):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		if not force:
			_apply(_task_out)
		_task_out = {}
	if force:
		_last = p
		_ahead_cut = ahead.duplicate()
		_apply(_gather_all(p, sectors.values(), _ahead_cut), true)
	elif _task < 0 and (p.distance_to(_last) > SLACK * 0.75 or _ahead_moved() > SLACK * 0.75):
		_last = p
		_ahead_cut = ahead.duplicate()
		# high priority: at low priority the cut waited behind the sectors being computed (seconds
		# on the phone) while the truck drove on, and the plants near it went missing or popped in
		_task = WorkerThreadPool.add_task(_gather_task.bind(p, sectors.values(), _ahead_cut), true, "vegetation rings")
	_update_grass(p, 64 if force else 3)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _gather_task(p: Vector2, secs: Array, pts: PackedVector4Array) -> void:
	_task_out = _gather_all(p, secs, pts)


## How far the farthest point ahead has moved since the rings were cut (m; a point switched on or
## off counts as far).
func _ahead_moved() -> float:
	if _ahead_cut.size() != ahead.size():
		return INF
	var m := 0.0
	for i in ahead.size():
		var a := ahead[i]
		var b := _ahead_cut[i]
		if (a.w > 0.5) != (b.w > 0.5):
			return INF
		if a.w > 0.5:
			m = maxf(m, Vector2(a.x - b.x, a.y - b.y).length() + absf(a.z - b.z))
	return m


## The points on the road ahead (see AHEAD_POINTS), every frame; with snap at once (a jump).
func _update_ahead(p: Vector2, snap: bool) -> void:
	var now := Time.get_ticks_msec()
	# game time, not the wall clock: a slow frame (loading, a hitch) does not let the points jump
	var frame := Engine.get_process_frames()
	var dt := clampf((frame - _prev_frame) * get_process_delta_time(), 0.0, 0.5) if _prev_frame >= 0 else 0.0
	_prev_frame = frame
	# the direction of travel: the velocity when moving, else the way the truck faces
	var dir := heading
	if _prev_p.x < INF and dt > 0.0:
		var v := (p - _prev_p) / dt
		if v.length() > 1.5:
			dir = v.normalized()
	if p.distance_to(_prev_p) > 60.0:
		snap = true # a teleport or a reset
	_prev_p = p
	_prev_t = now
	var target := _ahead_target(p, dir, now)
	if target.is_empty():
		if not ahead.is_empty():
			ahead = PackedVector4Array()
			VegLibrary.set_ahead(ahead)
		return
	if snap or ahead.size() != target.size() or _ahead_p.x == INF:
		ahead = target
	else:
		# each point's offset from the truck slides towards its new offset (carried along with the
		# truck meanwhile): no plant switches level at once when the road or direction changes
		var k := 1.0 - exp(-dt * AHEAD_SMOOTH)
		var out := PackedVector4Array()
		out.resize(target.size())
		for i in target.size():
			var a := ahead[i]
			var t := target[i]
			var cur := Vector2(a.x - _ahead_p.x, a.y - _ahead_p.y)
			var step := (Vector2(t.x - p.x, t.y - p.y) - cur) * k
			if step.length() > AHEAD_SLIDE * dt:
				step = step.normalized() * AHEAD_SLIDE * dt
			var off := cur + step
			out[i] = Vector4(p.x + off.x, p.y + off.y, move_toward(a.z, t.z, AHEAD_SLIDE * AHEAD_COST * dt), t.w)
		ahead = out
	_ahead_p = p
	VegLibrary.set_ahead(ahead)


var _ahead_p := Vector2(INF, INF)


## Where the points should be now: along the truck's road in the direction of travel (straight on
## past its end), or straight ahead off the roads. Empty without a direction.
func _ahead_target(p: Vector2, dir: Vector2, now: int) -> PackedVector4Array:
	var out := PackedVector4Array()
	if dir == Vector2.ZERO or not forward_bias:
		return out
	var on := _road_under(p, now)
	var s0 := 0.0
	if on != null:
		s0 = on.nearest(Vector3(p.x, 0.0, p.y)).x
		var tan: Vector2 = on.eval_xz(s0)[1]
		# the way along the road (it changes only when clearly reversed)
		var dd := tan.dot(dir)
		if dd * _road_dir < -0.2:
			_road_dir = signf(dd)
	for k in range(1, AHEAD_POINTS + 1):
		var along := k * AHEAD_STEP
		var q: Vector2
		if on == null:
			q = p + dir * along
		else:
			var s := s0 + _road_dir * along
			if on.closed or (s >= 0.0 and s <= on.length):
				q = on.eval_xz(s)[0]
			else:
				var se := clampf(s, 0.0, on.length)
				var e: Array = on.eval_xz(se)
				q = (e[0] as Vector2) + (e[1] as Vector2) * _road_dir * absf(s - se)
		out.append(Vector4(q.x, q.y, along * AHEAD_COST, 1.0))
	return out


## The road the truck is on (the one it was on while within ROAD_KEEP of it; else the nearest
## within ROAD_FIND), checked every 0.25 s; null off the roads.
func _road_under(p: Vector2, now: int) -> RoadPath:
	if now - _road_check < 250 and (_road != null or now - _road_check < 1000):
		return _road
	_road_check = now
	var p3 := Vector3(p.x, 0.0, p.y)
	if _road != null and absf(_road.nearest(p3).y) < ROAD_KEEP:
		return _road
	_road = null
	if region == null:
		return null
	var best := ROAD_FIND
	for r: RoadPath in region.roads:
		if r.rows() < 2:
			continue
		if not _road_rects.has(r):
			var rc := Rect2(Vector2(r.row_pos[0].x, r.row_pos[0].z), Vector2.ZERO)
			for q in r.row_pos:
				rc = rc.expand(Vector2(q.x, q.z))
			_road_rects[r] = rc
		if not (_road_rects[r] as Rect2).grow(ROAD_FIND).has_point(p):
			continue
		var lat := absf(r.nearest(p3).y)
		if lat < best:
			best = lat
			_road = r
	return _road


## The rings of every species and level around p, per quadrant: {"p", "ms", id: [[lod0 bufs] or
## null, [lod1 bufs] or null]}. Each level reaches from its band start minus half the fade zone
## to its band end plus half the fade zone (VegLibrary.reach), SLACK m more on both sides.
## Reads only the sectors' data: runs on a worker thread.
func _gather_all(p: Vector2, secs: Array, pts := PackedVector4Array()) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var res := {"p": p}
	# (12 Dec 2026) each sector's distance once, not once per species, level and quadrant: with
	# the forest variants there are more species, and these calls were most of the cost
	var metric := PackedFloat32Array()
	metric.resize(secs.size())
	for i in secs.size():
		metric[i] = _rect_metric(secs[i], p, pts)
	for id in _mmi:
		var bands: Array = VegLibrary.bands(id)
		var frac := VegLibrary.density_near if VegLibrary.SPECIES[id]["kind"] in ["pine", "leafy"] else 1.0
		var pair := []
		pair.resize(_mmi[id].size())
		for lod in _mmi[id].size():
			if _mmi[id][lod] == null:
				continue
			var b0 := 0.0 if lod != 1 else float(bands[0])
			var r_in := 0.0 if lod != 1 else b0 - VegLibrary.fade_width(b0) * 0.5
			# (level 2: the shadow level, from the truck out to the shadow's reach)
			var r_out := VegLibrary.reach(float(bands[lod]) if lod < 2 else VegLibrary.shadow_reach)
			var bufs := []
			for q in QUADS:
				var buf := PackedFloat32Array()
				for i in secs.size():
					var v: VegSector = secs[i]
					if metric[i] > r_out + SLACK or not v.xf.has(id):
						continue
					v.gather(id, p, maxf(r_in - SLACK, 0.0), r_out + SLACK, buf, q, frac, pts if lod < 2 else PackedVector4Array())
				# padded to a capacity in steps of CAP_STEP instances (zeros: not drawn, the
				# visible count stops before them): the MultiMesh keeps its size from one ring
				# to the next instead of being reallocated
				var n := buf.size() / 12
				if n > 0:
					buf.resize(ceili(float(n) / CAP_STEP) * CAP_STEP * 12)
				# the same instances as the MultiMesh holds already (the truck moved, this quadrant's
				# ring did not change): nothing to send to the GPU on the main thread
				var key := "%s|%d|%d" % [id, lod, q]
				bufs.append([buf, n, _applied.has(key) and _applied[key] == buf])
			pair[lod] = bufs
		res[id] = pair
	# the trunks for collision: candidates found here, off the main thread
	var cand := []
	for id in _mmi:
		var k: float = VegLibrary.SPECIES[id]["trunk"]
		if k <= 0.0 or res[id][0] == null:
			continue
		for e: Array in res[id][0]:
			var buf: PackedFloat32Array = e[0]
			for o in range(0, int(e[1]) * 12, 12):
				var q := Vector2(buf[o + 3], buf[o + 11])
				var d := q.distance_to(p)
				if d < COLLIDE_R:
					var h := Vector3(buf[o + 1], buf[o + 5], buf[o + 9]).length()
					cand.append([d, Vector3(q.x, buf[o + 7], q.y), maxf(k * h, 0.12)])
	cand.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	res["trunks"] = cand
	res["ms"] = (Time.get_ticks_usec() - t0) / 1000.0
	return res


## Puts the rings into the quadrant MultiMeshes (main thread); trunks near the truck.
func _apply(res: Dictionary, timed_with_gather := false) -> void:
	if res.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var p: Vector2 = res["p"]
	ring_p = p
	var near := 0
	var mid := 0
	var shadow := 0
	for id in _mmi:
		if not res.has(id):
			continue
		for lod in _mmi[id].size():
			var quads = _mmi[id][lod]
			var bufs = res[id][lod]
			if quads == null or bufs == null:
				continue
			for q in QUADS:
				var mi: MultiMeshInstance3D = quads[q]
				var buf: PackedFloat32Array = bufs[q][0]
				var n: int = bufs[q][1]
				_applied["%s|%d|%d" % [id, lod, q]] = buf
				if n == 0:
					mi.visible = false # empty quadrants are not submitted at all
					continue
				if bufs[q][2]:
					if lod == 0:
						near += n
					elif lod == 1:
						mid += n
					else:
						shadow += n
					continue
				var mm := mi.multimesh
				if mm.instance_count != buf.size() / 12:
					mm.instance_count = buf.size() / 12
				mm.buffer = buf
				mm.visible_instance_count = n
				mi.visible = true
				if lod == 0:
					near += n
				elif lod == 1:
					mid += n
				else:
					shadow += n
	_place_trunks(res.get("trunks", []), MAX_TRUNKS if timed_with_gather else NEW_TRUNKS)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	stats["rebuilds"] += 1
	stats["near"] = near
	stats["middle"] = mid
	stats["shadow"] = shadow
	stats["gather_ms_max"] = maxf(float(stats["gather_ms_max"]), float(res.get("ms", 0.0)))
	if not timed_with_gather:
		# a rebuild while driving (a forced one, after a jump, places every trunk at once: it is
		# counted in rebuild_ms_max with its cutting)
		stats["apply_ms_max"] = maxf(float(stats["apply_ms_max"]), ms)
	# main-thread time of a rebuild (with force the cutting ran on the main thread too)
	stats["rebuild_ms_max"] = maxf(float(stats["rebuild_ms_max"]), ms + (float(res.get("ms", 0.0)) if timed_with_gather else 0.0))


## The smallest forward-biased distance (VegSector.metric) of any point of the sector.
func _rect_metric(v: VegSector, p: Vector2, pts: PackedVector4Array) -> float:
	var d := _rect_distance(v, p)
	for a in pts:
		if a.w > 0.5:
			d = minf(d, _rect_distance(v, Vector2(a.x, a.y)) + a.z)
	return d


func _rect_distance(v: VegSector, p: Vector2) -> float:
	var r := Rect2(v.origin, Vector2.ONE * VegSector.CELL_M * VegSector.CELLS)
	return Vector2(clampf(p.x, r.position.x, r.end.x) - p.x, clampf(p.y, r.position.y, r.end.y) - p.y).length()


## Collision cylinders on the nearest trunks (candidates within COLLIDE_R, nearest first, from
## _gather_all; at most MAX_TRUNKS).
func _place_trunks(cand: Array, max_new: int) -> void:
	# a shape that already stands on a wanted trunk stays (moving or resizing a shape makes the
	# physics server rebuild it): only the trunks new to the list take the freed shapes
	var n := mini(cand.size(), MAX_TRUNKS)
	var want := {}
	for q in n:
		want[cand[q][1]] = cand[q][2]
	if _trunk_at.size() != MAX_TRUNKS:
		_trunk_at.resize(MAX_TRUNKS)
		_trunk_at.fill(Vector3(INF, INF, INF))
	var free: Array[int] = []
	for q in MAX_TRUNKS:
		var cs: CollisionShape3D = _trunks[q]
		if not cs.disabled and want.has(_trunk_at[q]):
			want.erase(_trunk_at[q])
		else:
			free.append(q)
	# a moved shape costs the physics server a rebuild: at most max_new per rebuild (nearest first:
	# the list is sorted by distance), the farther new ones on the next rebuilds (every ~9 m the
	# truck drives; they enter the list 45 m away)
	var placed := 0
	for at: Vector3 in want:
		if placed >= max_new:
			break
		placed += 1
		var q: int = free.pop_back()
		var cs: CollisionShape3D = _trunks[q]
		var shape := cs.shape as CylinderShape3D
		if not is_equal_approx(shape.radius, want[at]):
			shape.radius = want[at]
		cs.position = at + Vector3(0, 3.0, 0)
		cs.disabled = false
		_trunk_at[q] = at
	for q in free:
		var cs: CollisionShape3D = _trunks[q]
		if not cs.disabled:
			cs.disabled = true
			_trunk_at[q] = Vector3(INF, INF, INF)
	stats["trunks"] = n


func _sector_of(p: Vector2) -> Vector2i:
	for s in sectors:
		var v: VegSector = sectors[s]
		if Rect2(v.origin, Vector2.ONE * VegSector.CELL_M * VegSector.CELLS).has_point(p):
			return s
	return Vector2i(-99999, -99999)


func _update_grass(p: Vector2, budget: int) -> void:
	var c0 := Vector2i(floori((p.x - GRASS_R) / GRASS_CELL), floori((p.y - GRASS_R) / GRASS_CELL))
	var c1 := Vector2i(floori((p.x + GRASS_R) / GRASS_CELL), floori((p.y + GRASS_R) / GRASS_CELL))
	var reach := GRASS_R + GRASS_CELL
	for c in _grass_cells.keys():
		if (Vector2(c) * GRASS_CELL + Vector2.ONE * GRASS_CELL * 0.5).distance_to(p) > reach + GRASS_CELL:
			_grass_cells.erase(c)
			_grass_dirty = true
	var made := 0
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			var c := Vector2i(cx, cz)
			if _grass_cells.has(c) or made >= budget:
				continue
			var centre := Vector2(c) * GRASS_CELL + Vector2.ONE * GRASS_CELL * 0.5
			if centre.distance_to(p) > reach:
				continue
			var s := _sector_of(centre)
			if not sectors.has(s):
				continue
			_grass_cells[c] = _grass_cell(sectors[s], c)
			made += 1
			_grass_dirty = true
	if _grass_dirty:
		_grass_dirty = false
		var total := 0
		for id in _grass_mmi:
			var buf := PackedFloat32Array()
			for c in _grass_cells:
				var cell: Dictionary = _grass_cells[c]
				if cell.has(id):
					buf.append_array(cell[id])
			var mi: MultiMeshInstance3D = _grass_mmi[id]
			if mi == null:
				continue
			mi.multimesh.instance_count = buf.size() / 12
			if buf.size() > 0:
				mi.multimesh.buffer = buf
			mi.visible = buf.size() > 0
			total += buf.size() / 12
		stats["grass"] = total
		stats["grass_cells"] = _grass_cells.size()


## Grass clumps of one 16 m cell: dense on open green land and in parks, thinner under the trees
## and on fields, none on roads, streets, paved areas, water or cliffs. Two of the four clump
## types per cell (patches).
func _grass_cell(v: VegSector, c: Vector2i) -> Dictionary:
	var t := v.terrain
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(c) ^ 0x5eed
	var ids := VegLibrary.GRASS.duplicate()
	var a: String = ids[rng.randi() % ids.size()]
	var b: String = ids[rng.randi() % ids.size()]
	var rows := {}
	var base := Vector2(c) * GRASS_CELL
	var mid := base + Vector2.ONE * GRASS_CELL * 0.5
	var k := _vertex(t, mid)
	if k < 0:
		return rows
	# clumps per m² on open green land (the grama clumps: pictures on crossed cards, 6–42
	# triangles; the lawn patches 1.2–2.4 m across)
	var density := 0.22
	if t.forest[k] > 0.3:
		density = 0.08
	elif t.field[k] > 0.5:
		density = 0.06
	elif t.urban[k] > 0.45:
		density = 0.16
	var n := int(GRASS_CELL * GRASS_CELL * density)
	for q in n:
		var x := base.x + rng.randf() * GRASS_CELL
		var z := base.y + rng.randf() * GRASS_CELL
		var kq := _vertex(t, Vector2(x, z))
		if kq < 0 or t.hole[kq] or t.sdf[kq] < 2.0 or t.heights[kq] > TREELINE + 60.0:
			continue
		if (not t.blocked.is_empty() and t.blocked[kq] == 1) or v.mask[kq] == 1:
			continue
		var id := a if rng.randf() < 0.6 else b
		var hr: Array = VegLibrary.SPECIES[id]["h"]
		var h := rng.randf_range(hr[0], hr[1])
		# the whole clump off the asphalt (the lawn cuts are wide)
		var half := float(VegLibrary.info.get(id, {}).get("width", 1.0)) * h * 0.5
		if t.road_distance_at(x, z) < GRASS_CLEAR + half:
			continue
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(h, h, h)), Vector3(x, t.height_at(x, z) - 0.03, z))
		if not rows.has(id):
			rows[id] = PackedFloat32Array()
		_append_row(rows[id], xf)
	return rows


static func _vertex(t: MasterTileTerrain, p: Vector2) -> int:
	var i := int(round((p.x - t.origin.x) / t.spacing))
	var j := int(round((p.y - t.origin.y) / t.spacing))
	if i < 0 or j < 0 or i >= t.n or j >= t.n:
		return -1
	return j * t.n + i


static func _append_row(buf: PackedFloat32Array, t: Transform3D) -> void:
	buf.append_array(PackedFloat32Array([t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x,
		t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y,
		t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z]))


# ------------------------------------------------------------------ planning (worker thread)

## The trees and bushes of one sector (data only). paved: MasterSectorRegion._areas_near pairs
## (paved areas, junction fillets, the airfield's no-build area); junction_pts: the junctions'
## centres (no tree or bush within JUNCTION_SIGHT m: the drivers see the crossing traffic).
static func plan(t: MasterTileTerrain, paved: Array, junction_pts: PackedVector2Array = PackedVector2Array(), roads: Array = [], area_list: Array = []) -> VegSector:
	var v := VegSector.new()
	v.sector = t.sector
	v.origin = t.origin
	v.terrain = t
	v.far.resize(FAR_CHUNKS)
	v.far_count.resize(FAR_CHUNKS)
	var far_rows := []
	for c in FAR_CHUNKS:
		far_rows.append(PackedFloat32Array())
	_mask(t, paved, v)
	_sight(t, junction_pts, v)
	_bridges(t, roads, v)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(t.sector) ^ 0x7ee5
	var biome := FastNoiseLite.new()
	biome.seed = 1913
	biome.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	biome.frequency = 1.0 / 8000.0 # zones 3-6 km across: pine woods and leafy woods take turns along the roads
	biome.fractal_octaves = 3
	var clump := FastNoiseLite.new()
	clump.seed = 77
	clump.noise_type = FastNoiseLite.TYPE_SIMPLEX
	clump.frequency = 1.0 / 260.0
	clump.fractal_octaves = 2
	var hedge := FastNoiseLite.new()
	hedge.seed = 4041
	hedge.frequency = 1.0 / 60.0
	var rows := {}
	for id in VegLibrary.TREES_AND_BUSHES:
		rows[id] = []
	for id in VegLibrary.FOREST_OF.values():
		rows[id] = []
	var mo := t.master_origin
	# every terrain vertex (8 m) once: the last row and column belong to the next sector
	for j in range(0, t.n - 1):
		for i in range(0, t.n - 1):
			var k := j * t.n + i
			if t.hole[k] or v.mask[k] == 1:
				continue
			var hgt := t.heights[k]
			if hgt > TREELINE + 40.0:
				continue
			var sdf := t.sdf[k]
			if sdf < 3.0:
				continue
			var blk := 0 if t.blocked.is_empty() else int(t.blocked[k])
			if blk == 1:
				continue
			var rd := t.road_dist[k]
			if rd < BUSH_CLEAR - 1.0:
				continue
			if t.quarry[k] > 0.3 or (t.level[k] < 1.0 and sdf < 150.0):
				continue # quarries, beaches and sea cliffs stay bare
			var up := t._normal(i, j).y
			if up < 0.72:
				continue
			var x := t.origin.x + i * t.spacing
			var z := t.origin.y + j * t.spacing
			var mx := x + mo.x
			var mz := z + mo.y
			var f := t.forest[k]
			var u := t.urban[k]
			var fld := t.field[k]
			var riparian := sdf < 45.0 and t.level[k] >= 1.0 and hgt < t.level[k] + 25.0 # rivers and lakes, not the sea
			var no_trees := blk == 2 or v.mask[k] == 2 or rd < TREE_CLEAR
			var remote := t.terrain_model != null and t.terrain_model.road_distance(mx, mz) > REMOTE_ROAD_DIST
			# the region: pines / leafy / mixed
			# Swiss heights: big zones of pine woods and of leafy woods, chosen by a slow noise and
			# a little by height; only spruce and pine above 1 500 m up to the tree line
			var score := biome.get_noise_2d(mx, mz) * 3.0 + clampf((hgt - 900.0) / 900.0, -0.3, 0.5)
			# zones of pines and zones of leafy trees, not the two mixed (the owner, 8 Dec 2026: "los
			# pinos no los coloques donde están los árboles, divídelos por zonas")
			var region := "pine" if score > 0.0 or hgt > 1500.0 else "leafy"
			# how likely a tree stands at this vertex, and what kind of place it is
			var p_tree := 0.0
			var p_bush := 0.03
			var place := "open"
			var cl := clump.get_noise_2d(mx, mz)
			if u >= 0.45:
				place = "park"
				p_tree = 0.05 + maxf(cl, 0.0) * 0.25
				p_bush = 0.1
				region = "leafy"
			elif f >= 0.25:
				place = region
				p_tree = clampf(0.5 + f * 0.45, 0.0, 0.93)
				p_bush = 0.05
			elif riparian:
				place = "riparian"
				p_tree = 0.5
				p_bush = 0.16 # the river banks keep their zone's trees (spruce by alpine streams)
			elif fld >= 0.5:
				place = "open"
				p_tree = 0.008
				p_bush = 0.01
			else:
				place = "open"
				p_tree = 0.02 + (0.55 if cl > 0.42 else 0.0)
				p_bush = 0.035 + (0.08 if cl > 0.3 else 0.0)
			if hgt > TREELINE - 250.0:
				p_tree *= 0.55 # thin pines towards the tree line
			if up < 0.85:
				p_tree *= 0.8
			# hedgerows of bushes along the rural roads (with gaps)
			if rd < 17.0 and u < 0.45 and place != "pine" and place != "leafy" and place != "mixed":
				if hedge.get_noise_2d(mx, mz) > -0.15:
					place = "roadside"
					p_bush = 0.55
					p_tree = 0.1 if rd >= TREE_CLEAR + 2.0 else 0.0 # a few trees in the hedges
			if v.mask[k] == 2:
				p_bush = 0.0
			if remote:
				p_tree *= REMOTE_KEEP
				p_bush = 0.0
			if not no_trees and rng.randf() < p_tree:
				var extra := 1 if region == "pine" and f > 0.4 and rng.randf() < 0.35 else 0
				for _q in 1 + extra:
					var id := _tree_species(region, rng)
					if VegLibrary.SPECIES[id]["kind"] == "leafy" and place != "park" and rng.randf() < 0.3:
						continue # broad crowns: leafy woods a little sparser than the pines (and lighter to draw)
					_put(t, v, rows, far_rows, id, x, z, rng, TREE_CLEAR, 3.6, place, remote)
			elif rng.randf() < p_bush and rd >= BUSH_CLEAR:
				var r := rng.randf()
				var bid := "yellow_plant" if r < 0.6 else "small_plant" # (the old pack's bush is gone)
				_put(t, v, rows, far_rows, bid, x, z, rng, BUSH_CLEAR, 3.0, place)
			# small plants under the trees and in the parks
			if not remote and (place in ["pine", "leafy", "mixed", "park", "riparian"]) and rng.randf() < 0.06 and rd >= BUSH_CLEAR and v.mask[k] == 0:
				_put(t, v, rows, far_rows, "small_plant", x, z, rng, BUSH_CLEAR, 3.6, place)
	# the rows of four across each roadside (roadside_rows decides, from the map's model, the
	# roads and the junctions, as the horizon does: the same trees at every distance); here only
	# what the sector alone knows (paved areas, bridge decks, tunnel portals)
	var rr := RandomNumberGenerator.new()
	for e in roadside_rows(roads, t.rect(), t.terrain_model, mo, junction_pts, area_list):
		var p: Vector2 = e[0]
		var kq := _vertex(t, p)
		if kq < 0 or t.hole[kq] or v.mask[kq] == 1 or (not t.blocked.is_empty() and t.blocked[kq] == 1):
			continue
		rr.seed = e[1]
		_put(t, v, rows, far_rows, _tree_species(e[2], rr), p.x, p.y, rr, -INF, ROW_JITTER, "roadside_row", false, true)
	v.finish(rows)
	_regions(v)
	for c in FAR_CHUNKS:
		v.far[c] = far_rows[c]
		v.far_count[c] = (far_rows[c] as PackedFloat32Array).size() / 16
	v.finish_far()
	return v


const ROW_JITTER := 0.6 ## a row's trees stand this close to their exact places (m)


## The trees of the roadside rows that stand in `area` (the roads' local x, z): [place, seed, kind
## of zone]. The seed gives each tree its species, size and small jitter, the same for every
## caller. One rule for the sectors and the horizon, from what both know (the map's model, the
## roads, the junctions), so a tree seen far away is still there near: not on bridges or in
## tunnels; not nearer to any road's verge than ROW_MARGIN; not by the junctions (their sight
## lines, as the sectors keep them); not in the towns, the water, the quarries, on steep ground or
## above the tree line.
static func roadside_rows(roads: Array, area: Rect2, model: MasterTerrainModel, mo: Vector2, junction_pts := PackedVector2Array(), polys: Array = []) -> Array: # polys: the paved areas ({"poly", "skirt"})
	var out := []
	var reach := ROW_MARGIN + (ROW_TREES - 1) * ROW_GAP + ROW_JITTER + 30.0
	var big := area.grow(reach)
	# the paved areas (yards, car parks, accesses: MasterSectorRegion.areas, {"poly", "skirt"}): a
	# row's tree keeps TREE_CLEAR from them as from a road. The terrain's road distance counts them
	# from beyond their skirt (WorldTerrain.conform_area: d - skirt - 0.5).
	var near_polys := []
	for a: Dictionary in polys:
		var poly: PackedVector2Array = a["poly"]
		if poly.size() < 3:
			continue
		var clear := TREE_CLEAR + 0.5 + float(a.get("skirt", 3.0)) + ROW_JITTER * 1.5
		var bb := Rect2(poly[0], Vector2.ZERO)
		for q in poly:
			bb = bb.expand(q)
		if bb.grow(clear).intersects(area):
			near_polys.append([bb.grow(clear), poly, clear])
	var near_roads: Array[RoadPath] = []
	for road: RoadPath in roads:
		if road.rows() >= 2 and road.bounds.grow(reach + 60.0).intersects(big):
			near_roads.append(road)
	var jp := PackedVector2Array()
	for q in junction_pts:
		if big.grow(JUNCTION_SIGHT + 10.0).has_point(q):
			jp.append(q)
	var biome := FastNoiseLite.new()
	biome.seed = 1913
	biome.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	biome.frequency = 1.0 / 8000.0
	biome.fractal_octaves = 3
	for road: RoadPath in near_roads:
		var nr := road.rows()
		var off0 := road.profile.footprint_half_width() + ROW_MARGIN
		var rid := hash(road.id)
		for k in int(road.length / ROW_STEP):
			var i := clampi(road.row_s.bsearch((k + 0.5) * ROW_STEP), 0, nr - 1)
			var c := Vector2(road.row_pos[i].x, road.row_pos[i].z)
			if not big.has_point(c):
				continue
			# not on or by a bridge or a tunnel of the road (the sectors keep BRIDGE_CLEAR round a deck)
			var near_deck := false
			var w := int((BRIDGE_CLEAR + 12.0) / RoadPath.STEP)
			for i2 in range(maxi(i - w, 0), mini(i + w, nr - 1) + 1):
				if road.row_flags[i2] & (RoadPath.BRIDGE | RoadPath.TUNNEL):
					near_deck = true
					break
			if near_deck:
				continue
			var rgt := Vector2(road.row_right[i].x, road.row_right[i].z).normalized()
			for side: int in [-1, 1]:
				for q in ROW_TREES:
					var p := c + rgt * float(side) * (off0 + q * ROW_GAP)
					if not area.has_point(p):
						continue
					var ok := true
					for jq in jp:
						if p.distance_to(jq) < JUNCTION_SIGHT + 8.0:
							ok = false
							break
					if not ok:
						continue
					var p3 := Vector3(p.x, 0.0, p.y)
					for r2: RoadPath in near_roads:
						if r2.bounds.grow(r2.profile.footprint_half_width() + ROW_MARGIN + 2.0).has_point(p) and absf(r2.nearest(p3).y) - r2.profile.footprint_half_width() < ROW_MARGIN - 1.0:
							ok = false
							break
					if not ok or model == null:
						continue
					for e in near_polys:
						if (e[0] as Rect2).has_point(p):
							var poly: PackedVector2Array = e[1]
							if Geometry2D.is_point_in_polygon(p, poly):
								ok = false
							else:
								for pk in poly.size():
									if Geometry2D.get_closest_point_to_segment(p, poly[pk], poly[(pk + 1) % poly.size()]).distance_to(p) < float(e[2]):
										ok = false
										break
						if not ok:
							break
					if not ok:
						continue
					var m := p + mo
					var smp := model.sample(m.x, m.y)
					var hgt := float(smp["h"])
					if float(smp["sdf"]) < 6.0 or float(smp["quarry"]) > 0.3 or float(smp["urban"]) >= 0.3 or hgt > TREELINE + 40.0:
						continue
					if float(smp["level"]) < 1.0 and float(smp["sdf"]) < 150.0:
						continue
					var hx := float(model.sample(m.x + 6.0, m.y)["h"])
					var hz := float(model.sample(m.x, m.y + 6.0)["h"])
					if Vector3(hgt - hx, 6.0, hgt - hz).normalized().y < 0.72:
						continue
					out.append([p, hash(str(rid) + ":" + str(k) + ":" + str(side) + ":" + str(q)), row_region(biome, m, hgt, 0.0)])
	return out


## A row tree's kind: the zones of pines and leafy trees (as plan), leafy in the towns.
static func row_region(biome: FastNoiseLite, m: Vector2, hgt: float, urban: float) -> String:
	if urban >= 0.45:
		return "leafy"
	var score := biome.get_noise_2d(m.x, m.y) * 3.0 + clampf((hgt - 900.0) / 900.0, -0.3, 0.5)
	return "pine" if score > 0.0 or hgt > 1500.0 else "leafy"


## Trees per 1 km chunk and how many of them are pines (so the tests and the report can tell
## the pine forests, the leafy forests and the mixed ones apart).
static func _regions(v: VegSector) -> void:
	v.chunk_trees.resize(FAR_CHUNKS)
	v.chunk_trees.fill(0)
	v.chunk_pines.resize(FAR_CHUNKS)
	v.chunk_pines.fill(0)
	for id in v.xf:
		var kind: String = VegLibrary.SPECIES[id]["kind"]
		if kind != "pine" and kind != "leafy":
			continue
		var buf: PackedFloat32Array = v.xf[id]
		for o in range(0, buf.size(), 12):
			var ch := Vector2i(clampi(int((buf[o + 3] - v.origin.x) / 1000.0), 0, VegSector.CHUNKS - 1), clampi(int((buf[o + 11] - v.origin.y) / 1000.0), 0, VegSector.CHUNKS - 1))
			var c := ch.y * VegSector.CHUNKS + ch.x
			v.chunk_trees[c] += 1
			if kind == "pine":
				v.chunk_pines[c] += 1


static func _tree_species(region: String, rng: RandomNumberGenerator) -> String:
	var pine := rng.randf() < ({"pine": 0.96, "leafy": 0.04, "mixed": 0.5}[region] as float)
	if pine:
		return VegLibrary.PINES[rng.randi() % VegLibrary.PINES.size()]
	# the elm's variants: the two large ones a little rarer than the younger, narrower one
	var r := rng.randf()
	if r < 0.42:
		return VegLibrary.LEAFY[rng.randi() % 2]
	return VegLibrary.LEAFY[2]


## One instance near (x, z) (jitter up to `jit` m: no grid), when its exact spot is still clear of
## the road and dry; its far picture for trees.
static func _put(t: MasterTileTerrain, v: VegSector, rows: Dictionary, far_rows: Array, id: String, x: float, z: float, rng: RandomNumberGenerator, clear: float, jit: float, place: String, far_only := false, row := false) -> void:
	var px := x + rng.randf_range(-jit, jit)
	var pz := z + rng.randf_range(-jit, jit)
	if t.distance_to_road(px, pz) < clear:
		return
	var kq := _vertex(t, Vector2(px, pz))
	if kq < 0 or (not t.blocked.is_empty() and t.blocked[kq] == 1):
		return
	# (a roadside row's tree: already checked by roadside_rows, but for the paved areas)
	if (v.mask[kq] == 1) if row else (t.sdf[kq] < 3.0 or v.mask[kq] != 0):
		return
	# the forests behind the roadside: the light variant (the same tree, place and size)
	if VegLibrary.FOREST_OF.has(id) and t.distance_to_road(px, pz) > ROADSIDE_FULL:
		id = VegLibrary.FOREST_OF[id]
	var sp: Dictionary = VegLibrary.SPECIES[id]
	var hr: Array = sp["h"]
	var h := rng.randf_range(hr[0], hr[1])
	var y := t.height_at(px, pz) - 0.12
	var yaw := rng.randf() * TAU
	var lean := Basis(Vector3(1, 0, 0), rng.randf_range(-0.03, 0.03))
	var xf := Transform3D(Basis(Vector3.UP, yaw) * lean * Basis().scaled(Vector3(h * rng.randf_range(0.92, 1.08), h, h * rng.randf_range(0.92, 1.08))), Vector3(px, y, pz))
	if far_only:
		h *= REMOTE_GROW
	else:
		var cell := v.cell_of(Vector2(px, pz))
		rows[id].append([cell.y * VegSector.CELLS + cell.x, xf])
	v.biomes[place] = int(v.biomes.get(place, 0)) + 1
	var imp: Array = VegLibrary.impostor_rect.get(id, [])
	if imp.is_empty() or float(sp["bands"][2]) <= 0.0:
		return
	var ch := Vector2i(clampi(int((px - v.origin.x) / 1000.0), 0, VegSector.CHUNKS - 1), clampi(int((pz - v.origin.y) / 1000.0), 0, VegSector.CHUNKS - 1))
	var buf: PackedFloat32Array = far_rows[ch.y * VegSector.CHUNKS + ch.x]
	var w := h * float(imp[1])
	var hh := h * float(imp[2])
	var r: Color = imp[0]
	var b0 := float(sp["bands"][1]) / 10000.0 # drawn from where the lighter model ends (veg_impostor.gdshader)
	var b1 := float(sp["bands"][2]) / 10000.0
	var tn: Color = VegLibrary.IMPOSTOR_TINT.get(sp["kind"], Color.WHITE) * VegLibrary.LEAF_TINT.get(sp["kind"], Color.WHITE) # free basis entries: the picture's tint
	buf.append_array(PackedFloat32Array([w, b0, tn.b, px, tn.r, hh, 1.0 if row else 0.0, y, tn.g, b1, w, pz, r.r, r.g, r.b, r.a]))


## Nothing under or beside a bridge (mask 1): the terrain's road distance leaves the bridges out
## (the ground is not shaped under them), so a valley's trees grew up through the decks. Clear
## to BRIDGE_CLEAR beyond the deck's edge: a crown is up to about 6 m across its trunk.
static func _bridges(t: MasterTileTerrain, roads: Array, v: VegSector) -> void:
	var area := t.rect().grow(40.0)
	for road: RoadPath in roads:
		var hw := road.profile.paved_half_width() + BRIDGE_CLEAR
		for i in road.rows():
			if not (road.row_flags[i] & RoadPath.BRIDGE):
				continue
			var c := Vector2(road.row_pos[i].x, road.row_pos[i].z)
			if not area.has_point(c):
				continue
			var i0 := clampi(int((c.x - hw - t.origin.x) / t.spacing), 0, t.n - 1)
			var i1 := clampi(int((c.x + hw - t.origin.x) / t.spacing) + 1, 0, t.n - 1)
			var j0 := clampi(int((c.y - hw - t.origin.y) / t.spacing), 0, t.n - 1)
			var j1 := clampi(int((c.y + hw - t.origin.y) / t.spacing) + 1, 0, t.n - 1)
			for j in range(j0, j1 + 1):
				for ii in range(i0, i1 + 1):
					var q := Vector2(t.origin.x + ii * t.spacing, t.origin.y + j * t.spacing)
					if q.distance_to(c) < hw + 6.0: # (rows ~8 m apart: the circles overlap)
						v.mask[j * t.n + ii] = 1


## Grass only within JUNCTION_SIGHT of a junction's centre (mask 2 where not already 1).
static func _sight(t: MasterTileTerrain, pts: PackedVector2Array, v: VegSector) -> void:
	for q in pts:
		if not t.rect().grow(JUNCTION_SIGHT + t.spacing).has_point(q):
			continue
		var i0 := clampi(int((q.x - JUNCTION_SIGHT - t.origin.x) / t.spacing) - 1, 0, t.n - 1)
		var i1 := clampi(int((q.x + JUNCTION_SIGHT - t.origin.x) / t.spacing) + 1, 0, t.n - 1)
		var j0 := clampi(int((q.y - JUNCTION_SIGHT - t.origin.y) / t.spacing) - 1, 0, t.n - 1)
		var j1 := clampi(int((q.y + JUNCTION_SIGHT - t.origin.y) / t.spacing) + 1, 0, t.n - 1)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var k := j * t.n + i
				# + one grid step: an instance may be jittered up to 3.6 m from its vertex
				if v.mask[k] == 0 and Vector2(t.origin.x + i * t.spacing, t.origin.y + j * t.spacing).distance_to(q) < JUNCTION_SIGHT + t.spacing:
					v.mask[k] = 2


## Vertices where nothing grows (1: paved areas, junction fillets, the airfield) or only grass
## (2: within JUNCTION_CLEAR m of them, the sight lines of the junctions).
static func _mask(t: MasterTileTerrain, paved: Array, v: VegSector) -> void:
	v.mask.resize(t.n * t.n)
	v.mask.fill(0)
	for e in paved:
		var bb: Rect2 = (e[0] as Rect2).grow(JUNCTION_CLEAR)
		var poly: PackedVector2Array = e[1]
		var i0 := clampi(int((bb.position.x - t.origin.x) / t.spacing), 0, t.n - 1)
		var i1 := clampi(int((bb.end.x - t.origin.x) / t.spacing) + 1, 0, t.n - 1)
		var j0 := clampi(int((bb.position.y - t.origin.y) / t.spacing), 0, t.n - 1)
		var j1 := clampi(int((bb.end.y - t.origin.y) / t.spacing) + 1, 0, t.n - 1)
		if i1 <= i0 or j1 <= j0:
			continue
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var k := j * t.n + i
				if v.mask[k] == 1:
					continue
				var q := Vector2(t.origin.x + i * t.spacing, t.origin.y + j * t.spacing)
				if Geometry2D.is_point_in_polygon(q, poly):
					v.mask[k] = 1
					continue
				if v.mask[k] == 2:
					continue
				var dmin := INF
				for a in poly.size():
					dmin = minf(dmin, Geometry2D.get_closest_point_to_segment(q, poly[a], poly[(a + 1) % poly.size()]).distance_to(q))
					if dmin < 6.0:
						break
				if dmin < 6.0:
					v.mask[k] = 1
				elif dmin < JUNCTION_CLEAR:
					v.mask[k] = 2
