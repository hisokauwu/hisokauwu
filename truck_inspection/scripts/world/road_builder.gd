## Builds the visible and physical road network from RoadPath rows: asphalt and verges in chunks
## (with collision), bridges (deck, parapets, piers), guardrails, delineator posts, junction
## corner fillets and paved areas (lay-bys, parking).
##
## Collision layers: drivable surfaces on layer 1 (read by the truck's wheel rays); barriers
## (guardrails, parapets) on layer 2, which the truck body collides with but the wheel rays ignore.
class_name RoadBuilder
extends RefCounted

const ROWS_PER_CHUNK := 50 ## 100 m of road per mesh / collision chunk
const ROAD_RANGE := 2600.0
const FURNITURE_RANGE := 700.0
const LAYER_GROUND := 1
const LAYER_BARRIER := 2

var mats: WorldMaterials
var stats := {"road_tris": 0, "road_chunks": 0, "bridges": 0, "guardrail_m": 0.0, "fillets": 0,
	"median_m": 0.0, "median_tris": 0}
var guard_metal: StandardMaterial3D


func _init(p_mats: WorldMaterials) -> void:
	mats = p_mats
	guard_metal = mats.metal.duplicate() as StandardMaterial3D
	guard_metal.cull_mode = BaseMaterial3D.CULL_DISABLED


static func _horizontal(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()


# ------------------------------------------------------------------ road surface and verges

func build_road(road: RoadPath, parent: Node3D) -> void:
	var count := road.rows()
	var start := 0
	var k := 0
	while start < count - 1:
		var stop := mini(start + ROWS_PER_CHUNK, count - 1)
		_build_chunk(road, start, stop, parent, k)
		start = stop
		k += 1


## Depth priority of a road's surface where it overlaps another (see road.gdshader): the bigger
## road wins (its lines stay whole through the junction); roads of the same kind that overlap get
## different ranks from assign_depth_ranks. 1..16; 0 is for the unmarked junction fillets.
static func depth_rank(road: RoadPath) -> float:
	var off := road.depth_offset if road.depth_offset >= 0 else posmod(road.id.hash(), 4)
	return 1.0 + _depth_prio(road) * 4 + off


static func _depth_prio(road: RoadPath) -> int:
	return {"highway": 3, "main": 2, "secondary": 1}.get(road.profile.name, 0) as int


## Gives every road a depth_offset (0..3) so that no two roads of the same kind whose surfaces
## overlap at the same height (a branch running onto another road) share a depth rank: greedy
## colouring of the overlap graph, bigger roads first.
static func assign_depth_ranks(roads: Array) -> void:
	var cells := {}
	for ri in roads.size():
		var r: RoadPath = roads[ri]
		for i in range(0, r.rows(), 2):
			var p := r.row_pos[i]
			var key := Vector2i(floori(p.x / 20.0), floori(p.z / 20.0))
			if not cells.has(key):
				cells[key] = []
			cells[key].append(Vector2i(ri, i))
	var near := {}
	for key in cells:
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var nk := Vector2i(key.x + dx, key.y + dz)
				if not cells.has(nk):
					continue
				for a in cells[key]:
					for b in cells[nk]:
						if a.x == b.x:
							continue
						var ra: RoadPath = roads[a.x]
						var rb: RoadPath = roads[b.x]
						var pa := ra.row_pos[a.y]
						var pb := rb.row_pos[b.y]
						var reach := ra.profile.paved_half_width() + rb.profile.paved_half_width() + 4.0
						if absf(pa.y - pb.y) < 1.0 and Vector2(pa.x, pa.z).distance_to(Vector2(pb.x, pb.z)) < reach:
							if not near.has(a.x):
								near[a.x] = {}
							near[a.x][b.x] = true
	var order := range(roads.size())
	order.sort_custom(func(i: int, j: int) -> bool:
		var pi := _depth_prio(roads[i])
		var pj := _depth_prio(roads[j])
		return pi > pj if pi != pj else str(roads[i].id) < str(roads[j].id))
	for r in roads:
		r.depth_offset = -1
	for i in order:
		var used := {}
		for j in near.get(i, {}):
			var o: RoadPath = roads[j]
			if o.depth_offset >= 0 and _depth_prio(o) == _depth_prio(roads[i]):
				used[o.depth_offset] = true
		var off := 0
		while used.has(off) and off < 3:
			off += 1
		roads[i].depth_offset = off


func _build_chunk(road: RoadPath, r0: int, r1: int, parent: Node3D, index: int) -> void:
	var p := road.profile
	var w := p.paved_half_width()
	var vw := p.verge_width
	var paved := MeshData.new()
	paved.use_colors = true
	var verge := MeshData.new()
	verge.use_colors = true
	var lat := [-w, 0.0, w]
	_run_cache.clear()
	for i in range(r0, r1 + 1):
		var f := road.row_flags[i]
		var c := Color(1.0 if f & RoadPath.SOLID_CENTER else 0.0, 0.0 if f & RoadPath.NO_EDGE_L else 1.0,
			0.0 if f & RoadPath.NO_EDGE_R else 1.0, 0.0 if f & RoadPath.NO_MARKINGS else 1.0)
		for x in lat:
			var lx: float = x
			paved.add_vertex(road.row_point(i, lx), road.row_up[i], Vector2(lx + w, road.row_s[i]), c)
	for i in range(r1 - r0):
		var a := i * 3
		var b := a + 3
		for col in 2:
			paved.add_quad(a + col + 1, a + col, b + col, b + col + 1)
	# verges: [batter, outer, 1 m, edge] on the left, [edge, 1 m, outer, batter] on the right.
	# The batter runs from the verge's outer border down (or up) onto the terrain itself, so the
	# ground the wheels read is continuous: the terrain grid (8 m) cannot follow the verge border,
	# which used to leave a ledge of 0.15 m to 1.5 m there and threw the truck up when it drove
	# between the road and the open ground.
	for side: int in [-1, 1]:
		var no_flag := RoadPath.NO_VERGE_L if side < 0 else RoadPath.NO_VERGE_R
		var base := verge.verts.size()
		for i in range(r0, r1 + 1):
			var edge := road.row_point(i, side * w)
			var rh := _horizontal(road.row_right[i]) * side
			var outer := edge + rh * vw - Vector3(0, p.verge_drop, 0)
			var pts := [edge, edge + rh * 1.0 - Vector3(0, 0.06, 0), outer, _verge_batter_foot(road, i, side, outer, rh)]
			# a thin strip of gravel at the asphalt, then the terrain's own ground: the verge used to
			# be dirt over half its width and darkened (COLOR.b) all over, a band of another colour
			# along every road (the owner's picture, 8 Dec 2026: "ese borde verde ... se ve feo")
			var dirt := [0.9, 0.2, 0.0, 0.0]
			if side < 0:
				pts.reverse()
				dirt.reverse()
			var tan := road.row_tan[i]
			for q in 4:
				# verge normal across the gravel; the batter's across its own slope
				var a3: Vector3 = pts[q] if q < 3 else pts[2]
				var b3: Vector3 = pts[q + 1] if q < 3 else pts[3]
				if side < 0:
					a3 = pts[maxi(q - 1, 0)] if q > 0 else pts[0]
					b3 = pts[q] if q > 0 else pts[1]
				var nrm := ((b3 - a3).normalized()).cross(tan).normalized()
				if nrm.y < 0.0:
					nrm = -nrm
				verge.add_vertex(pts[q], nrm, Vector2.ZERO, Color(dirt[q], 0.0, 0.0, 0.0))
		# Also under junction mouths and lay-bys (no_verge): there the branch, the fillets or the
		# paved area lie at road height above this falling verge and hide it, and beyond their ends
		# it closes the 0.6 m drop the bare paved edge used to leave. Not on bridges or in tunnels.
		for i in range(r1 - r0):
			if (road.row_flags[r0 + i] | road.row_flags[r0 + i + 1]) & (RoadPath.BRIDGE | RoadPath.TUNNEL):
				continue
			var a := base + i * 4
			var b := a + 4
			for col in 3:
				verge.add_quad(a + col + 1, a + col, b + col, b + col + 1)
	var mesh := ArrayMesh.new()
	paved.commit(mesh, mats.road(p))
	verge.commit(mesh, mats.verge)
	var mi := MeshInstance3D.new()
	mi.name = "%s_%03d" % [road.id, index]
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_instance_shader_parameter("depth_rank", depth_rank(road))
	mi.visibility_range_end = ROAD_RANGE
	parent.add_child(mi)
	var faces := paved.collision_faces()
	faces.append_array(verge.collision_faces())
	_static_trimesh(parent, faces, "%s_col_%03d" % [road.id, index])
	stats["road_tris"] += (paved.indices.size() + verge.indices.size()) / 3
	stats["road_chunks"] += 1


var _run_cache := {} ## row * 2 + side -> batter run, for the chunk being built
var _batter_edges := [] ## outer borders of junction and area skirts: Array of [point, outward dir]


## Batters from the outer borders of the junction fillets' and paved areas' skirts onto the
## terrain. Those skirts are built while the terrain is still being shaped, so their batters wait
## for the finished terrain (call after the terrain is built and _terrain_at is set).
func build_batters(parent: Node3D) -> void:
	var md := MeshData.new()
	md.use_colors = true
	for border: Array in _batter_edges:
		var base := md.verts.size()
		for e: Array in border:
			var top: Vector3 = e[0]
			md.add_vertex(top, Vector3.UP, Vector2.ZERO, Color(0.4, 0, 0, 1))
			md.add_vertex(_batter_foot(top, e[1]), Vector3.UP, Vector2.ZERO, Color(0.0, 0, 0, 1))
		for k in border.size() - 1:
			var i := base + k * 2
			PropMeshes.tri_facing(md, i, i + 2, i + 3, Vector3.UP)
			PropMeshes.tri_facing(md, i, i + 3, i + 1, Vector3.UP)
	_batter_edges.clear()
	if md.indices.is_empty():
		return
	var mesh := ArrayMesh.new()
	md.commit(mesh, mats.verge)
	var mi := MeshInstance3D.new()
	mi.name = "SkirtBatters"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = ROAD_RANGE
	parent.add_child(mi)
	_static_trimesh(parent, md.collision_faces(), "SkirtBatters_col")


const BATTER := 3.0 ## m: shortest horizontal run of the verge batter
const BATTER_MAX := 10.0 ## m: longest run, used where the ground lies far below (or above) the verge
const BATTER_SLOPE := 0.2 ## steepest batter (1:5) when the run allows it
const BATTER_RUNS := [3.0, 4.5, 6.0, 8.0, 10.0]
## The batter's foot ends this far below the terrain, never above it: more than the error of the
## physics height field (Jolt stores heights compressed: up to 0.16 m off on this terrain).
const BATTER_SINK := 0.2


## Shortest run (BATTER..BATTER_MAX) from `outer` along rh at which the batter's slope is at most
## BATTER_SLOPE; BATTER_MAX if none. 0 where the ground at BATTER m already lies above the verge
## (a cutting): the verge then ends inside the bank and needs no batter.
func _batter_run(outer: Vector3, rh: Vector3) -> float:
	var f0 := outer + rh * BATTER
	if float(_terrain_at.call(f0.x, f0.z)) >= outer.y:
		return 0.0
	for run: float in BATTER_RUNS:
		var f := outer + rh * run
		if absf(float(_terrain_at.call(f.x, f.z)) - outer.y) <= BATTER_SLOPE * run:
			return run
	return BATTER_MAX


## Foot of a verge's batter at row i on `side`: the longest run of rows i-2..i+2 that still ends
## below this row's verge, so the foot line runs parallel to the road instead of zig-zagging (and
## is the same in both chunks sharing a row). In a cutting: a short dive under the bank.
func _verge_batter_foot(road: RoadPath, i: int, side: int, outer: Vector3, rh: Vector3) -> Vector3:
	if not _terrain_at.is_valid():
		return outer + rh * BATTER - Vector3(0, 0.6, 0)
	var own := _row_run(road, i, side, outer, rh)
	if own == 0.0:
		return outer + rh * 1.0 - Vector3(0, 0.6, 0)
	var p := road.profile
	var w := p.paved_half_width()
	var run := own
	for j in range(maxi(i - 2, 0), mini(i + 3, road.rows())):
		if j == i:
			continue
		var o := road.row_point(j, side * w) + _horizontal(road.row_right[j]) * side * p.verge_width - Vector3(0, p.verge_drop, 0)
		var rj := _row_run(road, j, side, o, _horizontal(road.row_right[j]) * side)
		if rj > run:
			var f := outer + rh * rj
			if float(_terrain_at.call(f.x, f.z)) < outer.y:
				run = rj
	return _foot_at(outer, rh, run)


## _batter_run of row j on `side`, remembered for the chunk being built (each row's run is read by
## its four neighbours too; the result is the same, only computed once).
func _row_run(road: RoadPath, j: int, side: int, outer: Vector3, rh: Vector3) -> float:
	var key := j * 2 + (1 if side > 0 else 0)
	if _run_cache.has(key):
		return _run_cache[key]
	var r := _batter_run(outer, rh)
	_run_cache[key] = r
	return r


func _foot_at(outer: Vector3, rh: Vector3, run: float) -> Vector3:
	var f := outer + rh * run
	f.y = float(_terrain_at.call(f.x, f.z)) - BATTER_SINK
	return f


## Foot of a skirt's batter (junction fillets, paved areas): see _batter_run.
func _batter_foot(outer: Vector3, rh: Vector3) -> Vector3:
	if not _terrain_at.is_valid():
		return outer + rh * BATTER - Vector3(0, 0.6, 0)
	var run := _batter_run(outer, rh)
	if run == 0.0:
		return outer + rh * 1.0 - Vector3(0, 0.6, 0)
	return _foot_at(outer, rh, run)


func _static_trimesh(parent: Node3D, faces: PackedVector3Array, node_name: String) -> void:
	if faces.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = LAYER_GROUND
	body.collision_mask = 0
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = false
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)


# ------------------------------------------------------------------ bridges

## Contiguous bridge row ranges [first, last].
static func bridge_ranges(road: RoadPath) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var count := road.rows()
	var i := 0
	while i < count:
		if road.row_flags[i] & RoadPath.BRIDGE:
			var j := i
			while j + 1 < count and road.row_flags[j + 1] & RoadPath.BRIDGE:
				j += 1
			out.append(Vector2i(maxi(i - 1, 0), mini(j + 1, count - 1)))
			i = j + 1
		else:
			i += 1
	return out


func build_bridges(road: RoadPath, parent: Node3D, terrain: WorldTerrain) -> void:
	for job in bridge_jobs(road, parent, terrain):
		job.call()


## (round 19) Rows of a bridge built in one job: a long viaduct is built in sections of this many
## rows (a multiple of 4: the parapet's collision boxes keep their places), one job each, so the
## sectors' builder spreads it over frames. Measured: the viaducts of the Swiss map are up to 3 211
## rows (6.4 km); built at once they took 100-220 ms in one frame on the test machine (a stutter
## while driving into a sector). The sections are the same geometry, cut at shared rows, and each
## has its own box, so the renderer also leaves out the sections that are out of view.
const BRIDGE_SECTION_ROWS := 80 ## (round 22: was 160; a 320 m section took 18-27 ms in one frame on the PC)


## The bridges of a road as jobs (Callables), each long bridge in sections of BRIDGE_SECTION_ROWS.
func bridge_jobs(road: RoadPath, parent: Node3D, terrain: WorldTerrain) -> Array[Callable]:
	var out: Array[Callable] = []
	for rng in bridge_ranges(road):
		var id: int = stats["bridges"]
		stats["bridges"] += 1
		var r := rng.x
		var k := 0
		while r < rng.y:
			var r1 := mini(r + BRIDGE_SECTION_ROWS, rng.y)
			out.append(_build_bridge_section.bind(road, parent, terrain, rng, Vector2i(r, r1), id, k))
			r = r1
			k += 1
	return out


## One section (rows sec.x..sec.y) of the bridge over rows rng: deck, parapets, the piers whose
## place along the whole bridge falls in it, and the parapets' collision boxes.
func _build_bridge_section(road: RoadPath, parent: Node3D, terrain: WorldTerrain, rng: Vector2i, sec: Vector2i, id: int, k: int) -> void:
	var w := road.profile.paved_half_width()
	# (outward offset from the paved edge, height) – New Jersey parapet, deck edge and underside
	var profile := [Vector2(0.0, 0.0), Vector2(0.06, 0.3), Vector2(0.22, 0.86), Vector2(0.5, 0.86),
		Vector2(0.5, -1.6), Vector2(-w, -1.6)]
	var md := MeshData.new()
	for side: int in [-1, 1]:
		_extrude(md, road, sec.x, sec.y, profile, side, w)
	# piers every ~32 m over the whole bridge (not too close to the ends)
	var first_s := road.row_s[rng.x]
	var last_s := road.row_s[rng.y]
	var span := last_s - first_s
	var piers := maxi(int(span / 32.0) - 1, 0)
	var s_lo := road.row_s[sec.x]
	var s_hi := road.row_s[sec.y]
	for p in piers:
		var s := first_s + span * float(p + 1) / (piers + 1)
		if s < s_lo or (s >= s_hi and sec.y != rng.y) or s > s_hi:
			continue
		var fr := road.frame_at(s)
		var deck_bottom := fr.origin.y - 1.6
		var cap := PropMeshes.box(Vector3(2 * w + 0.6, 1.0, 1.6), Vector3(0, -0.5, 0))
		var xf := Transform3D(Basis(Vector3.UP, atan2(fr.basis.z.x, fr.basis.z.z)), Vector3(fr.origin.x, deck_bottom, fr.origin.z))
		md.append(cap, xf)
		for lx: float in [-w * 0.55, w * 0.55]:
			var top := fr.origin + fr.basis.x * lx
			var ground := terrain.height_at(top.x, top.z, true) - 2.0
			var hgt := deck_bottom - 1.0 - ground
			if hgt > 0.5:
				md.append(PropMeshes.cylinder(0.85, hgt, 10, Color.WHITE, Vector3(top.x, ground, top.z), false))
	var suffix := "%d" % id if k == 0 else "%d_%d" % [id, k]
	var mi := MeshInstance3D.new()
	mi.name = "%s_bridge_%s" % [road.id, suffix]
	mi.mesh = md.to_mesh(mats.concrete)
	mi.visibility_range_end = ROAD_RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	# parapet collision: boxes every 4 rows on both sides
	var body := StaticBody3D.new()
	body.name = "%s_bridge_barrier_%s" % [road.id, suffix]
	body.collision_layer = LAYER_BARRIER
	body.collision_mask = 0
	for side: int in [-1, 1]:
		_barrier_boxes(body, road, sec.x, sec.y, side * (w + 0.25), 0.5, 0.9)
	parent.add_child(body)


# ------------------------------------------------------------------ tunnels

## Contiguous tunnel row ranges [first, last] (the rows flagged TUNNEL; portals at both ends).
static func tunnel_ranges(road: RoadPath) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var count := road.rows()
	var i := 0
	while i < count:
		if road.row_flags[i] & RoadPath.TUNNEL:
			var j := i
			while j + 1 < count and road.row_flags[j + 1] & RoadPath.TUNNEL:
				j += 1
			out.append(Vector2i(i, j))
			i = j + 1
		else:
			i += 1
	return out


const TUNNEL_PORTAL_OUT := 9.0 ## the portal block starts this far outside the portal row
const TUNNEL_PORTAL_IN := 22.0 ## and reaches this far into the mountain
const TUNNEL_CLEAR := 1.0 ## wall distance beyond the paved edge
const TUNNEL_HEIGHT := 7.0 ## crown above the road

var stats_tunnels := {"tunnels": 0, "tunnel_m": 0.0}


## Tube (walls, arched roof), lights, wall collision and a concrete portal block at each end.
func build_tunnels(road: RoadPath, parent: Node3D) -> void:
	var w := road.profile.paved_half_width()
	var x := w + TUNNEL_CLEAR
	# cross-section (lateral, height) from the right foot over the crown to the left foot
	var sect: Array[Vector2] = [Vector2(x, -0.3), Vector2(x, 4.4)]
	for k in range(1, 8):
		var a := PI * 0.5 * k / 8.0
		sect.append(Vector2(x * cos(a), 4.4 + (TUNNEL_HEIGHT - 4.4) * sin(a)))
	sect.append(Vector2(0.0, TUNNEL_HEIGHT))
	for k in range(sect.size() - 2, -1, -1):
		sect.append(Vector2(-sect[k].x, sect[k].y))
	var rows_out := int(ceil(TUNNEL_PORTAL_OUT / RoadPath.STEP))
	for rng in tunnel_ranges(road):
		var r0 := maxi(rng.x - rows_out, 0)
		var r1 := mini(rng.y + rows_out, road.rows() - 1)
		var md := MeshData.new()
		for k in sect.size() - 1:
			var pa: Vector2 = sect[k]
			var pb: Vector2 = sect[k + 1]
			var base := md.verts.size()
			for i in range(r0, r1 + 1):
				var c := road.row_pos[i]
				var rt := road.row_right[i]
				var up := Vector3.UP
				var mid := (pa + pb) * 0.5
				var nrm := -(rt * mid.x + up * (mid.y - 3.0)).normalized() # towards the inside
				md.add_vertex(c + rt * pa.x + up * pa.y, nrm)
				md.add_vertex(c + rt * pb.x + up * pb.y, nrm)
			for i in range(r1 - r0):
				var a := base + i * 2
				var b := a + 2
				var nrm := md.normals[a]
				PropMeshes.tri_facing(md, a, a + 1, b + 1, nrm)
				PropMeshes.tri_facing(md, a, b + 1, b, nrm)
		# portal blocks (not where a sector's piece of a long tunnel ends inside the mountain)
		for end in 2:
			var ri := rng.x if end == 0 else rng.y
			if _cut_inside_tunnel(road, ri, end):
				continue
			var o := road.row_pos[ri]
			var t := _horizontal(road.row_tan[ri]) * (1.0 if end == 0 else -1.0)
			var rt := t.cross(Vector3.UP).normalized() * -1.0
			var depth := TUNNEL_PORTAL_OUT + TUNNEL_PORTAL_IN
			var cz := (TUNNEL_PORTAL_IN - TUNNEL_PORTAL_OUT) * 0.5
			var top := TUNNEL_HEIGHT + 6.0
			var outer := x + 11.0
			var b := Basis(rt, Vector3.UP, t)
			var xf := Transform3D(b, o)
			var side_w := outer - x - 0.2
			for sgn: float in [-1.0, 1.0]:
				md.append(PropMeshes.box(Vector3(side_w, top + 3.0, depth), Vector3(sgn * (x + 0.2 + side_w * 0.5), (top + 3.0) * 0.5 - 3.0, cz)), xf)
			md.append(PropMeshes.box(Vector3(2.0 * (x + 0.2), top - TUNNEL_HEIGHT, depth), Vector3(0, TUNNEL_HEIGHT + (top - TUNNEL_HEIGHT) * 0.5, cz)), xf)
			# dark band over the mouth
			md.append(PropMeshes.box(Vector3(2.0 * outer, 0.6, 0.3), Vector3(0, top - 1.2, -TUNNEL_PORTAL_OUT - 0.1)), xf)
		var mi := MeshInstance3D.new()
		mi.name = "%s_tunnel_%d" % [road.id, stats_tunnels["tunnels"]]
		mi.mesh = md.to_mesh(mats.tunnel_wall)
		mi.visibility_range_end = ROAD_RANGE
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		parent.add_child(mi)
		# lights: a strip every 12 m on both sides of the crown, in 400 m blocks (21 Dec 2026: a
		# block is shown within 900 m of its centre; one block for a 2.5 km piece of the second
		# picture's long tunnels left the lamps off over most of it)
		var lamp := PropMeshes.box(Vector3(0.35, 0.12, 1.6), Vector3.ZERO)
		var s := road.row_s[rng.x] + 6.0
		var s_end := road.row_s[rng.y] - 4.0
		var block := 0
		while s < s_end:
			var lights := MeshData.new()
			var b_end := minf(s + 400.0, s_end)
			while s < b_end:
				var fr := road.frame_at(s)
				for lx: float in [-x * 0.55, x * 0.55]:
					var p := fr.origin + fr.basis.x * lx + Vector3(0, TUNNEL_HEIGHT - 0.55, 0)
					lights.append(lamp, Transform3D(Basis(Vector3.UP, atan2(fr.basis.z.x, fr.basis.z.z)), p))
				s += 12.0
			if lights.verts.size() > 0:
				var lm := MeshInstance3D.new()
				lm.name = "%s_tunnel_lights_%d_%d" % [road.id, stats_tunnels["tunnels"], block]
				lm.mesh = lights.to_mesh(mats.tunnel_light)
				lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				lm.visibility_range_end = 900.0
				parent.add_child(lm)
				block += 1
		# walls and portal sides: barrier layer (the body hits them, the wheel rays do not)
		var body := StaticBody3D.new()
		body.name = "%s_tunnel_walls_%d" % [road.id, stats_tunnels["tunnels"]]
		body.collision_layer = LAYER_BARRIER
		body.collision_mask = 0
		for side: int in [-1, 1]:
			_barrier_boxes(body, road, r0, r1, side * (x + 0.15), 0.3, 4.4)
		parent.add_child(body)
		stats_tunnels["tunnels"] += 1
		stats_tunnels["tunnel_m"] += road.row_s[rng.y] - road.row_s[rng.x]


## True when row ri, the first (end 0) or last (end 1) row of a piece's tunnel range, is where the
## piece was cut inside the tunnel (the parent road's next row out is tunnel too): no portal there.
static func _cut_inside_tunnel(road: RoadPath, ri: int, end: int) -> bool:
	var pc := road as RoadPiece
	if pc == null or pc.parent_road == null:
		return false
	var pr := pc.parent_road
	var g := pc.first_row + ri + (-1 if end == 0 else 1)
	return g >= 0 and g < pr.rows() and (pr.row_flags[g] & RoadPath.TUNNEL) != 0


## Extrudes a cross-section profile (outward offset u from the paved edge, height v) along rows
## r0..r1 on one side; faces are oriented away from the deck (normal from the profile).
func _extrude(md: MeshData, road: RoadPath, r0: int, r1: int, profile: Array, side: int, w: float) -> void:
	for k in profile.size() - 1:
		var pa: Vector2 = profile[k]
		var pb: Vector2 = profile[k + 1]
		var d := pb - pa
		var n2 := Vector2(-d.y, d.x).normalized() # left of travel in (u, v) = outward
		var base := md.verts.size()
		for i in range(r0, r1 + 1):
			var rt := road.row_right[i] * side
			var up := road.row_up[i]
			var c := road.row_pos[i]
			var nrm := (rt * n2.x + up * n2.y).normalized()
			md.add_vertex(c + rt * (w + pa.x) + up * pa.y, nrm)
			md.add_vertex(c + rt * (w + pb.x) + up * pb.y, nrm)
		for i in range(r1 - r0):
			var a := base + i * 2
			var b := a + 2
			var nrm := md.normals[a]
			PropMeshes.tri_facing(md, a, a + 1, b + 1, nrm)
			PropMeshes.tri_facing(md, a, b + 1, b, nrm)


func _barrier_boxes(body: StaticBody3D, road: RoadPath, r0: int, r1: int, lateral: float, thickness: float, height: float) -> void:
	var i := r0
	while i < r1:
		var j := mini(i + 4, r1)
		var a := road.row_point(i, lateral)
		var b := road.row_point(j, lateral)
		var mid := (a + b) * 0.5
		var fw := (b - a)
		var length := fw.length()
		if length > 0.1:
			var z := fw / length
			var x := Vector3.UP.cross(z).normalized()
			var y := z.cross(x)
			var cs := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(thickness, height, length + 0.3)
			cs.shape = shape
			cs.transform = Transform3D(Basis(x, y, z), mid + y * height * 0.5)
			body.add_child(cs)
		i = j


# ------------------------------------------------------------------ guardrails and delineators

## Per-row guardrail need on one side: high fill or the outside of a tight curve.
func guardrail_rows(road: RoadPath, side: int) -> PackedByteArray:
	var p := road.profile
	var count := road.rows()
	var need := PackedByteArray()
	need.resize(count)
	var w := p.footprint_half_width()
	for i in count:
		var f := road.row_flags[i]
		if f & RoadPath.BRIDGE:
			continue
		var outside := p.guardrail_curve_radius > 0.0 and road.row_curv[i] * side < 0.0 \
			and absf(road.row_curv[i]) > 1.0 / p.guardrail_curve_radius
		var fill := road.row_pos[i].y - road.row_ground[i]
		var probe := road.row_point(i, side * w)
		var fill_side := fill
		if _ground_at.is_valid():
			var g: float = _ground_at.call(probe.x, probe.z)
			fill_side = road.row_pos[i].y - g
		if outside or maxf(fill, fill_side) > p.guardrail_fill:
			need[i] = 1
	# extend 12 rows each way, then drop short runs; never across flagged spans or bridges
	var ext := need.duplicate()
	for i in count:
		if need[i]:
			for j in range(maxi(i - 12, 0), mini(i + 13, count)):
				ext[j] = 1
	var no_flag := RoadPath.NO_GUARD_L if side < 0 else RoadPath.NO_GUARD_R
	var verge_flag := RoadPath.NO_VERGE_L if side < 0 else RoadPath.NO_VERGE_R
	for i in count:
		if road.row_flags[i] & (no_flag | verge_flag | RoadPath.BRIDGE):
			ext[i] = 0
	var i := 0
	while i < count:
		if ext[i]:
			var j := i
			while j + 1 < count and ext[j + 1]:
				j += 1
			if j - i < 20:
				for q in range(i, j + 1):
					ext[q] = 0
			i = j + 1
		else:
			i += 1
	return ext


var _ground_at := Callable() ## (x, z) -> natural ground height, set by the region
var _terrain_at := Callable() ## (x, z) -> height of the built terrain (its collision), set by the region


func build_furniture(road: RoadPath, parent: Node3D) -> void:
	for job in furniture_jobs(road, parent):
		job.call()


## (round 19) The furniture of a road as jobs: one per chunk of ROWS_PER_CHUNK rows (the meshes were
## already cut so), then the guardrails' collision body. Built in one job it took up to 26-39 ms in
## a frame on the test machine for a long road piece; the sectors' builder now spreads the chunks
## over its per-frame budget. The same meshes, names and collision as before.
func furniture_jobs(road: RoadPath, parent: Node3D) -> Array[Callable]:
	var out: Array[Callable] = []
	var st := {}
	# (round 22) the shared state (the guardrails' rows along the whole road) as a job of its own:
	# with the first chunk it took 15-20 ms in one frame on the PC
	out.append(_furniture_state.bind(road, st))
	var count := road.rows()
	var start := 0
	var chunk := 0
	while start < count - 1:
		var stop := mini(start + ROWS_PER_CHUNK, count - 1)
		out.append(_furniture_chunk.bind(road, parent, st, start, stop, chunk))
		start = stop
		chunk += 1
	out.append(func() -> void:
		_furniture_state(road, st)
		parent.add_child(st["body"]))
	return out


## The state the furniture's chunks share (made by the first chunk built).
func _furniture_state(road: RoadPath, st: Dictionary) -> void:
	if not st.is_empty():
		return
	st["rails"] = {-1: guardrail_rows(road, -1), 1: guardrail_rows(road, 1)}
	st["post"] = PropMeshes.box(Vector3(0.14, 1.0, 0.1), Vector3(0, 0.25, 0), Color.WHITE, true)
	var delin := MeshData.new()
	delin.use_colors = true
	delin.append(PropMeshes.box(Vector3(0.12, 1.0, 0.12), Vector3(0, 0.5, 0), Color(0.92, 0.92, 0.9)))
	delin.append(PropMeshes.box(Vector3(0.13, 0.18, 0.13), Vector3(0, 0.82, 0), Color(0.08, 0.08, 0.08)))
	delin.append(PropMeshes.box(Vector3(0.14, 0.08, 0.14), Vector3(0, 0.74, 0), Color(0.95, 0.6, 0.1)))
	st["delin"] = delin
	var body := StaticBody3D.new()
	body.name = "%s_guardrail_col" % road.id
	body.collision_layer = LAYER_BARRIER
	body.collision_mask = 0
	st["body"] = body
	st["medians"] = median_ranges(road)


func _furniture_chunk(road: RoadPath, parent: Node3D, st: Dictionary, start: int, stop: int, chunk: int) -> void:
	_furniture_state(road, st)
	var p := road.profile
	var w := p.paved_half_width()
	var rails: Dictionary = st["rails"]
	var post: MeshData = st["post"]
	var delin: MeshData = st["delin"]
	var body: StaticBody3D = st["body"]
	var medians: Array = st["medians"]
	var median := MeshData.new()
	if not medians.is_empty():
		_median_chunk(median, body, road, medians, start, stop)
		stats["median_tris"] += median.indices.size() / 3
	var beam := MeshData.new()
	var posts := MeshData.new()
	var paint := MeshData.new()
	paint.use_colors = true
	for side: int in [-1, 1]:
		var need: PackedByteArray = rails[side]
		var lateral: float = side * (w + 0.75)
		# beams: continuous runs inside this chunk
		var i := start
		while i < stop:
			if need[i] and need[i + 1]:
				var j := i
				while j + 1 <= stop and need[j + 1]:
					j += 1
				_beam(beam, road, i, j, lateral, side)
				_barrier_boxes(body, road, i, j, lateral, 0.3, 0.85)
				stats["guardrail_m"] += road.row_s[j] - road.row_s[i]
				i = j
			else:
				i += 1
		for i2 in range(start, stop):
			if need[i2] and i2 % 2 == 0:
				var fr := road.frame_at(road.row_s[i2], lateral)
				var xf := Transform3D(Basis(Vector3.UP, atan2(fr.basis.z.x, fr.basis.z.z)), fr.origin - Vector3(0, 0.05, 0))
				posts.append(post, xf)
	# delineators every N m where there is no guardrail
	if p.delineator_spacing > 0.0:
		for side: int in [-1, 1]:
			var need: PackedByteArray = rails[side]
			var vflag := RoadPath.NO_VERGE_L if side < 0 else RoadPath.NO_VERGE_R
			var s := ceilf(road.row_s[start] / p.delineator_spacing) * p.delineator_spacing
			while s < road.row_s[stop]:
				var ri := road.row_at(s)
				if not need[ri] and not (road.row_flags[ri] & (vflag | RoadPath.BRIDGE)):
					var fr := road.frame_at(s, side * (w + 1.3))
					var xf := Transform3D(Basis(Vector3.UP, atan2(fr.basis.z.x, fr.basis.z.z)), fr.origin - Vector3(0, 0.1, 0))
					paint.append(delin, xf)
				s += p.delineator_spacing
	var mesh := ArrayMesh.new()
	beam.commit(mesh, guard_metal)
	posts.commit(mesh, mats.metal)
	paint.commit(mesh, mats.painted)
	median.commit(mesh, mats.concrete)
	if mesh.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "%s_furniture_%03d" % [road.id, chunk]
		mi.mesh = mesh
		mi.visibility_range_end = FURNITURE_RANGE
		parent.add_child(mi)


# ------------------------------------------------------------------ median barrier

## Cross-section of the median barrier (lateral from the road axis, height): a low concrete
## wall, 0.6 m at the foot (sunk 5 cm into the deck), 0.24 m at the top, 0.8 m high.
const MEDIAN_PROFILE := [Vector2(-0.3, -0.05), Vector2(-0.12, 0.8), Vector2(0.12, 0.8), Vector2(0.3, -0.05)]
const MEDIAN_HEIGHT := 0.8


## Contiguous row ranges [first, last] of the median barrier (divided roads; gaps at junctions).
static func median_ranges(road: RoadPath) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not road.profile.median_barrier:
		return out
	var count := road.rows()
	var i := 0
	while i < count:
		if road.row_flags[i] & RoadPath.NO_MEDIAN:
			i += 1
			continue
		var j := i
		while j + 1 < count and not (road.row_flags[j + 1] & RoadPath.NO_MEDIAN):
			j += 1
		if j > i:
			out.append(Vector2i(i, j))
		i = j + 1
	return out


## Median barrier rows start..stop (one furniture chunk) into md, and its collision boxes into body
## (barrier layer). At each opening (junctions, U-turn crossovers) the barrier does not stop with
## a flat wall: it slopes down to MEDIAN_END_HEIGHT over MEDIAN_TAPER m (a ramped end, as on real
## concrete barriers), then a low end face. Part of the furniture chunk meshes: no extra nodes.
const MEDIAN_TAPER := 8.0
const MEDIAN_END_HEIGHT := 0.12


func _median_chunk(md: MeshData, body: StaticBody3D, road: RoadPath, ranges: Array[Vector2i], start: int, stop: int) -> void:
	for rng in ranges:
		var a := maxi(rng.x, start)
		var b := mini(rng.y, stop)
		if b <= a:
			continue
		# the barrier's whole run (beyond this piece if the road is a sector piece): only its real
		# ends at an opening or the road's end slope down, never a sector border
		var run := _median_run(road, rng)
		var s0 := run.x
		var s1 := run.y
		var hf := PackedFloat32Array()
		for i in range(a, b + 1):
			hf.append(_median_scale(road.row_s[i], s0, s1))
		_extrude_scaled(md, road, a, b, MEDIAN_PROFILE, hf)
		if a == rng.x and road.row_s[a] - s0 < 0.5:
			_median_cap(md, road, a, -1, hf[0])
		if b == rng.y and s1 - road.row_s[b] < 0.5:
			_median_cap(md, road, b, 1, hf[hf.size() - 1])
		# collision: full height, lower boxes on the sloped ends
		var i := a
		while i < b:
			var j := mini(i + 4, b)
			var h := MEDIAN_HEIGHT * minf(hf[i - a], hf[j - a])
			_barrier_boxes(body, road, i, j, 0.0, 0.5, maxf(h, 0.25))
			i = j
		stats["median_m"] += road.row_s[b] - road.row_s[a]


## s range (in road's own s) of the whole barrier run that rows rng belong to. For a RoadPiece the
## run is followed into the parent road's rows; on a closed road it wraps around.
static func _median_run(road: RoadPath, rng: Vector2i) -> Vector2:
	var src: RoadPath = road
	var off := 0
	var s_off := 0.0
	if road is RoadPiece:
		src = road.parent_road
		off = road.first_row
		s_off = road.s_offset
	var n := src.rows()
	var i0 := rng.x + off
	var i1 := rng.y + off
	var back := 0.0
	var k := i0
	for _step in n:
		var p := k - 1
		if p < 0:
			if not src.closed:
				break
			p = n - 1
		if src.row_flags[p] & RoadPath.NO_MEDIAN:
			break
		var d := src.row_s[k] - src.row_s[p]
		back += d if d > 0.0 else 0.0
		k = p
		if back > MEDIAN_TAPER * 2.0:
			break
	var fwd := 0.0
	k = i1
	for _step in n:
		var q := k + 1
		if q >= n:
			if not src.closed:
				break
			q = 0
		if src.row_flags[q] & RoadPath.NO_MEDIAN:
			break
		var d := src.row_s[q] - src.row_s[k]
		fwd += d if d > 0.0 else 0.0
		k = q
		if fwd > MEDIAN_TAPER * 2.0:
			break
	return Vector2(src.row_s[i0] - s_off - back, src.row_s[i1] - s_off + fwd)


## Height factor of the barrier at s in a run s0..s1 (1 in the middle, sloping at the ends).
static func _median_scale(s: float, s0: float, s1: float) -> float:
	var e := minf(s - s0, s1 - s)
	var lo := MEDIAN_END_HEIGHT / MEDIAN_HEIGHT
	return lerpf(lo, 1.0, clampf(e / MEDIAN_TAPER, 0.0, 1.0))


## Like _extrude (side 1, no offset), the profile's heights scaled per row by hf.
func _extrude_scaled(md: MeshData, road: RoadPath, r0: int, r1: int, profile: Array, hf: PackedFloat32Array) -> void:
	for k in profile.size() - 1:
		var base := md.verts.size()
		for i in range(r0, r1 + 1):
			var f := hf[i - r0]
			var pa: Vector2 = profile[k]
			var pb: Vector2 = profile[k + 1]
			pa.y = pa.y * f if pa.y > 0.0 else pa.y
			pb.y = pb.y * f if pb.y > 0.0 else pb.y
			var d := pb - pa
			var n2 := Vector2(-d.y, d.x).normalized()
			var rt := road.row_right[i]
			var up := road.row_up[i]
			var c := road.row_pos[i]
			var nrm := (rt * n2.x + up * n2.y).normalized()
			md.add_vertex(c + rt * pa.x + up * pa.y, nrm)
			md.add_vertex(c + rt * pb.x + up * pb.y, nrm)
		for i in range(r1 - r0):
			var q := base + i * 2
			var nrm := md.normals[q]
			PropMeshes.tri_facing(md, q, q + 1, q + 3, nrm)
			PropMeshes.tri_facing(md, q, q + 3, q + 2, nrm)


## End face of the median barrier at row i (height factor f), facing dir (-1 back, +1 forward).
func _median_cap(md: MeshData, road: RoadPath, i: int, dir: int, f := 1.0) -> void:
	var rt := road.row_right[i]
	var up := road.row_up[i]
	var nrm := road.row_tan[i] * dir
	var base := md.verts.size()
	for p: Vector2 in MEDIAN_PROFILE:
		md.add_vertex(road.row_pos[i] + rt * p.x + up * (p.y * f if p.y > 0.0 else p.y), nrm)
	for t in MEDIAN_PROFILE.size() - 2:
		PropMeshes.tri_facing(md, base, base + t + 1, base + t + 2, nrm)


## W-beam guardrail: a folded ribbon 0.55–0.85 m above the verge, facing the road.
func _beam(md: MeshData, road: RoadPath, r0: int, r1: int, lateral: float, side: int) -> void:
	var prof := [Vector2(0.0, 0.5), Vector2(-0.07, 0.58), Vector2(-0.07, 0.72), Vector2(0.0, 0.8)]
	for k in 3:
		var pa: Vector2 = prof[k]
		var pb: Vector2 = prof[k + 1]
		var base := md.verts.size()
		for i in range(r0, r1 + 1):
			var rt := _horizontal(road.row_right[i]) * side
			var o := road.row_point(i, lateral) - Vector3(0, 0.05, 0)
			var nrm := -rt
			md.add_vertex(o + rt * pa.x + Vector3.UP * pa.y, nrm, Vector2(road.row_s[i], pa.y))
			md.add_vertex(o + rt * pb.x + Vector3.UP * pb.y, nrm, Vector2(road.row_s[i], pb.y))
		for i in range(r1 - r0):
			var a := base + i * 2
			var b := a + 2
			md.add_tri(a, a + 1, b + 1)
			md.add_tri(a, b + 1, b)


# ------------------------------------------------------------------ junction corners

## T-junction corner fillets where `branch` meets `main` at main.s = s_main on `side` (+1 right).
## The branch must start (at_start) or end at the main road's paved edge. Returns the fillet
## polygons (x, z) for the terrain.
func build_fillets(main: RoadPath, s_main: float, branch: RoadPath, at_start: bool, radius: float, parent: Node3D) -> Array[PackedVector2Array]:
	var polys: Array[PackedVector2Array] = []
	var wb := branch.profile.paved_half_width()
	var bs := 0.0 if at_start else branch.length
	var bf := branch.frame_at(bs)
	var n := bf.basis.z if at_start else -bf.basis.z # away from the main road
	n = _horizontal(n)
	var mf := main.frame_at(s_main)
	var t_main := _horizontal(mf.basis.z)
	var md := MeshData.new()
	md.use_colors = true
	var skirt := MeshData.new()
	skirt.use_colors = true
	for sgn: float in [-1.0, 1.0]:
		# branch edge point on the main road's edge, and the direction along the main edge away from the mouth
		var corner := bf.origin + _horizontal(bf.basis.x) * (wb * sgn)
		var along := t_main * signf((corner - bf.origin).dot(t_main))
		var a := corner + along * radius
		var b := corner + n * radius
		var o := corner + along * radius + n * radius
		var pts: Array[Vector3] = [corner]
		# a curved main road (a roundabout): follow its edge first, so no gap is left between
		# the curved edge and the straight start of the fillet
		var wm := main.profile.paved_half_width()
		var side_m := signf((corner - mf.origin).dot(_horizontal(mf.basis.x)))
		var ds := signf(along.dot(t_main))
		var s_corner := s_main + (corner - mf.origin).dot(t_main)
		for k in range(1, 7):
			var e := main.frame_at(s_corner + ds * radius * k / 6.0, side_m * wm).origin
			var lin := corner + along * (radius * k / 6.0)
			if Vector2(e.x - lin.x, e.z - lin.z).length() > 0.05:
				pts.append(e)
		var first_arc := pts.size()
		pts.append(a)
		var steps := 10
		for k in range(1, steps):
			var phi := PI * 0.5 * k / steps
			pts.append(o - n * radius * cos(phi) - along * radius * sin(phi))
		pts.append(b)
		var poly := PackedVector2Array([Vector2(corner.x, corner.z), Vector2(a.x, a.z), Vector2(b.x, b.z)])
		var base := md.verts.size()
		for q in pts:
			var on_main := main.nearest_near(q, s_main)
			var h := main.surface_height(on_main.x, clampf(on_main.y, -main.profile.paved_half_width(), main.profile.paved_half_width()))
			var v := Vector3(q.x, h, q.z)
			md.add_vertex(v, Vector3.UP, Vector2(0.0, 0.0), Color(0, 0, 0, 0))
		for k in range(1, first_arc):
			PropMeshes.tri_facing(md, base, base + k, base + k + 1, Vector3.UP)
		# the curved outer edge carries the white edge line (COLOR.a 0.5; UV.x = metres from that
		# edge: 0 on the arc, the corner's distance from each arc segment at the corner)
		var cv := md.verts[base]
		for k in range(first_arc, pts.size() - 1):
			var p0 := md.verts[base + k]
			var p1 := md.verts[base + k + 1]
			var seg := Vector2(p1.x - p0.x, p1.z - p0.z)
			var rel := Vector2(cv.x - p0.x, cv.z - p0.z)
			var d := absf(seg.normalized().cross(rel)) if seg.length() > 0.001 else rel.length()
			var fb := md.verts.size()
			md.add_vertex(cv, Vector3.UP, Vector2(d, 0.0), Color(0, 1, 0, 0.5))
			md.add_vertex(p0, Vector3.UP, Vector2(0.0, 0.0), Color(0, 1, 0, 0.5))
			md.add_vertex(p1, Vector3.UP, Vector2(0.0, 0.0), Color(0, 1, 0, 0.5))
			PropMeshes.tri_facing(md, fb, fb + 1, fb + 2, Vector3.UP)
		polys.append(poly)
		# skirt (verge) along the arc, falling away from the corner
		# a level gravel band (a wheel that cuts the corner stays on the ground), then the verge
		var sbase := skirt.verts.size()
		for k in range(first_arc, pts.size()):
			var top := md.verts[base + k]
			var out := _horizontal(o - top)
			skirt.add_vertex(top, Vector3.UP, Vector2.ZERO, Color(1, 0, 0, 1))
			skirt.add_vertex(top + out * 1.5 - Vector3(0, 0.03, 0), Vector3.UP, Vector2.ZERO, Color(0.7, 0, 0, 1))
			skirt.add_vertex(top + out * 5.0 - Vector3(0, 0.45, 0), Vector3.UP, Vector2.ZERO, Color(0.4, 0, 0, 1))
		var border := []
		for k in range(first_arc, pts.size()):
			var top := md.verts[base + k]
			var out := _horizontal(o - top)
			border.append([top + out * 5.0 - Vector3(0, 0.45, 0), out])
		_batter_edges.append(border)
		for k in range(pts.size() - first_arc - 1):
			var i0 := sbase + k * 3
			for r in 2:
				PropMeshes.tri_facing(skirt, i0 + r, i0 + r + 1, i0 + r + 4, Vector3.UP)
				PropMeshes.tri_facing(skirt, i0 + r, i0 + r + 4, i0 + r + 3, Vector3.UP)
	# the mouth: on a curved main road its edge bows away from the branch's straight start line;
	# fill that thin lens (fan from the branch's start point over the main edge)
	var wm2 := main.profile.paved_half_width()
	var side2 := signf((bf.origin - mf.origin).dot(_horizontal(mf.basis.x)))
	var p_lo := (bf.origin + _horizontal(bf.basis.x) * -wb - mf.origin).dot(t_main)
	var p_hi := (bf.origin + _horizontal(bf.basis.x) * wb - mf.origin).dot(t_main)
	var mid_e := main.frame_at(s_main + (p_lo + p_hi) * 0.5, side2 * wm2).origin
	if Vector2(mid_e.x - bf.origin.x, mid_e.z - bf.origin.z).length() > 0.03:
		var mb := md.verts.size()
		var on0 := main.nearest_near(bf.origin, s_main)
		md.add_vertex(Vector3(bf.origin.x, main.surface_height(on0.x, clampf(on0.y, -wm2, wm2)), bf.origin.z), Vector3.UP, Vector2.ZERO, Color(0, 0, 0, 0))
		var lens: Array[Vector3] = [bf.origin + _horizontal(bf.basis.x) * -wb]
		for k in 9:
			var ext := signf(p_hi - p_lo) # 1 m past each corner, 0.3 m inside the main's edge
			lens.append(main.frame_at(s_main + lerpf(p_lo - ext, p_hi + ext, k / 8.0), side2 * (wm2 - 0.3)).origin)
		lens.append(bf.origin + _horizontal(bf.basis.x) * wb)
		for q in lens:
			var on_q := main.nearest_near(q, s_main)
			md.add_vertex(Vector3(q.x, main.surface_height(on_q.x, clampf(on_q.y, -wm2, wm2)), q.z), Vector3.UP, Vector2.ZERO, Color(0, 0, 0, 0))
		for k in lens.size() - 1:
			PropMeshes.tri_facing(md, mb, mb + 1 + k, mb + 2 + k, Vector3.UP)
	var mesh := ArrayMesh.new()
	md.commit(mesh, mats.road(main.profile))
	skirt.commit(mesh, mats.verge)
	var mi := MeshInstance3D.new()
	mi.name = "Junction_%s_%s" % [main.id, branch.id]
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_instance_shader_parameter("depth_rank", 0.0) # unmarked fillets go under every road
	mi.visibility_range_end = ROAD_RANGE
	parent.add_child(mi)
	var faces := md.collision_faces()
	faces.append_array(skirt.collision_faces())
	_static_trimesh(parent, faces, "Junction_col_%s_%s" % [main.id, branch.id])
	stats["fillets"] += 2
	return polys


# ------------------------------------------------------------------ paved areas

## Rectangular paved area at height h. frame: origin = corner on the road edge, basis.x = across
## (away from the road), basis.z = along. size = (depth across, length along). open_road_edge:
## no skirt on the edge that touches the road.
## A paved strip from a curved road's edge to the straight road-side edge of a lay-by (frame as
## for build_area: x across, away from the road; z along) from s0 to s1, where the two part: the
## road bends away from the rectangle, which used to leave a pit up to 0.6 m deep between them.
func build_lay_by_apron(road: RoadPath, s0: float, s1: float, side: int, frame: Transform3D, h: float, material: Material, parent: Node3D, area_name: String) -> void:
	var x := _horizontal(frame.basis.x)
	var w := road.profile.paved_half_width()
	var md := MeshData.new()
	md.use_colors = true
	var prev := -1
	var n := maxi(int((s1 - s0) / 2.0), 1)
	for k in n + 1:
		var s := lerpf(s0, s1, float(k) / n)
		var e := road.frame_at(s, side * w).origin
		var u := (e - frame.origin).dot(x) # < 0: the road edge lies short of the area's edge
		var gap := -u
		var a := Vector3(e.x, h, e.z) + x * maxf(gap, 0.0)
		var i := md.add_vertex(e, Vector3.UP, Vector2.ZERO, Color(0, 0, 0, 0))
		md.add_vertex(a + x * 0.05, Vector3.UP, Vector2.ZERO, Color(0, 0, 0, 0)) # tucked under the area
		if prev >= 0 and gap > 0.02:
			PropMeshes.tri_facing(md, prev, prev + 1, i + 1, Vector3.UP)
			PropMeshes.tri_facing(md, prev, i + 1, i, Vector3.UP)
		prev = i
	if md.indices.is_empty():
		return
	var mesh := ArrayMesh.new()
	md.commit(mesh, material)
	var mi := MeshInstance3D.new()
	mi.name = area_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = ROAD_RANGE
	parent.add_child(mi)
	_static_trimesh(parent, md.collision_faces(), area_name + "_col")


func build_area(frame: Transform3D, size: Vector2, h: float, material: Material, parent: Node3D, area_name: String) -> PackedVector2Array:
	var x := _horizontal(frame.basis.x)
	var z := _horizontal(frame.basis.z)
	var o := Vector3(frame.origin.x, h, frame.origin.z)
	var md := MeshData.new()
	md.use_colors = true
	var nx := maxi(int(size.x / 10.0), 1)
	var nz := maxi(int(size.y / 10.0), 1)
	for b in nz + 1:
		for a in nx + 1:
			var u := size.x * a / nx
			var v := size.y * b / nz
			md.add_vertex(o + x * u + z * v, Vector3.UP, Vector2(u, v), Color(0, 0, 0, 0))
	for b in nz:
		for a in nx:
			var i := b * (nx + 1) + a
			PropMeshes.tri_facing(md, i, i + 1, i + nx + 2, Vector3.UP)
			PropMeshes.tri_facing(md, i, i + nx + 2, i + nx + 1, Vector3.UP)
	# skirts on the three sides away from the road
	var skirt := MeshData.new()
	skirt.use_colors = true
	var corners := [o, o + x * size.x, o + x * size.x + z * size.y, o + z * size.y]
	var outs := [-z, x, z]
	for e in 3:
		var a: Vector3 = corners[e]
		var b: Vector3 = corners[e + 1]
		var out: Vector3 = outs[e]
		var i := skirt.add_vertex(a, Vector3.UP, Vector2.ZERO, Color(1, 0, 0, 1))
		skirt.add_vertex(b, Vector3.UP, Vector2.ZERO, Color(1, 0, 0, 1))
		skirt.add_vertex(b + out * 3.0 - Vector3(0, 0.45, 0), Vector3.UP, Vector2.ZERO, Color(0.4, 0, 0, 1))
		skirt.add_vertex(a + out * 3.0 - Vector3(0, 0.45, 0), Vector3.UP, Vector2.ZERO, Color(0.4, 0, 0, 1))
		PropMeshes.tri_facing(skirt, i, i + 1, i + 2, Vector3.UP)
		PropMeshes.tri_facing(skirt, i, i + 2, i + 3, Vector3.UP)
		_batter_edges.append([[a + out * 3.0 - Vector3(0, 0.45, 0), out], [b + out * 3.0 - Vector3(0, 0.45, 0), out]])
	var mesh := ArrayMesh.new()
	md.commit(mesh, material)
	skirt.commit(mesh, mats.verge)
	var mi := MeshInstance3D.new()
	mi.name = area_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = ROAD_RANGE
	parent.add_child(mi)
	var faces := md.collision_faces()
	faces.append_array(skirt.collision_faces())
	_static_trimesh(parent, faces, area_name + "_col")
	var poly := PackedVector2Array()
	for c in corners:
		var cv: Vector3 = c
		poly.append(Vector2(cv.x, cv.z))
	return poly
