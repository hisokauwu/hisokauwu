## Height-field terrain of a region: a regular grid (spacing m) with the region's natural height,
## then conformed to the roads (flat under the road and its verges, cut / fill slopes 1:2 beyond)
## and to flat areas (junction corners, lay-bys, building pads).
##
## Rendering: square chunks (CHUNK_CELLS cells) with two levels of detail chosen by distance
## (visibility ranges; the coarse level has skirts so LOD seams show no cracks). Collision: one
## HeightMapShape3D on layer 1 (the layer the truck's wheel rays read).
class_name WorldTerrain
extends RefCounted

const CHUNK_CELLS := 64
const FAR_STEP := 4 ## the coarse LOD uses every 4th vertex
const NEAR_RANGE := 900.0 ## m to the chunk centre: fine LOD closer than this
const FAR_RANGE := 4200.0
const SLOPE := 2.0 ## horizontal : vertical of cut and fill slopes
const MAX_BLEND := 45.0
const UNDER_SURFACE := 0.15 ## terrain sits this far below the verge / area edges it meets

var size := 4096.0
var spacing := 8.0
var n := 513 ## vertices per side
var origin := Vector2(-2048.0, -2048.0)
var natural := PackedFloat32Array()
var heights := PackedFloat32Array()
var road_dist := PackedFloat32Array() ## distance beyond the nearest road / area flat zone (m, <= 0 inside)
var dirt := PackedFloat32Array()
var forest := PackedFloat32Array()
var wet := PackedFloat32Array()
var _target := PackedFloat32Array()
var _ceiling := PackedFloat32Array() ## under bridge decks the terrain stays below this
var _floor := PackedFloat32Array() ## over tunnels the terrain stays above this
var hole := PackedByteArray() ## 1 = no terrain at this vertex (tunnel portals): render and collision skip its cells
var field := PackedFloat32Array() ## cultivated fields (vertex alpha of the render mesh)


func setup(p_size: float, p_spacing: float) -> void:
	size = p_size
	spacing = p_spacing
	n = int(round(size / spacing)) + 1
	origin = Vector2(-size * 0.5, -size * 0.5)
	var count := n * n
	natural.resize(count)
	heights.resize(count)
	road_dist.resize(count)
	road_dist.fill(1e9)
	_target.resize(count)
	_ceiling.resize(count)
	_ceiling.fill(1e9)
	_floor.resize(count)
	_floor.fill(-1e9)
	hole.resize(count)
	hole.fill(0)
	field.resize(count)
	dirt.resize(count)
	forest.resize(count)
	wet.resize(count)


func vertex_pos(i: int, j: int) -> Vector2:
	return Vector2(origin.x + i * spacing, origin.y + j * spacing)


var from_cache := false ## the natural layers came from the baked file


## Natural height, forest, wetness and fields at every vertex: from the baked file when it fits
## this grid, else computed from the region's functions.
func fill_natural(def: RegionDefinition) -> void:
	var path := RegionNaturalCache.path_for(def.id)
	if ResourceLoader.exists(path):
		var c := load(path) as RegionNaturalCache
		if c and c.n == n and is_equal_approx(c.size, size) and is_equal_approx(c.spacing, spacing) \
				and c.heights.size() == n * n and c.forest.size() == n * n and c.wet.size() == n * n and c.field.size() == n * n:
			natural = c.heights
			forest = c.forest
			wet = c.wet
			field = c.field
			heights = natural.duplicate()
			from_cache = true
			return
	compute_natural(def)


func compute_natural(def: RegionDefinition) -> void:
	for j in n:
		var z := origin.y + j * spacing
		for i in n:
			var x := origin.x + i * spacing
			var k := j * n + i
			natural[k] = def.natural_height(x, z)
			forest[k] = def.forest_density(x, z)
			wet[k] = def.wetness(x, z)
			field[k] = def.field(x, z)
	heights = natural.duplicate()
	from_cache = false


## Natural forest density / wetness at the nearest vertex (cheap lookups for the scatterers).
func forest_at(x: float, z: float) -> float:
	var i := clampi(int(round((x - origin.x) / spacing)), 0, n - 1)
	var j := clampi(int(round((z - origin.y) / spacing)), 0, n - 1)
	return forest[j * n + i]


func wet_at(x: float, z: float) -> float:
	var i := clampi(int(round((x - origin.x) / spacing)), 0, n - 1)
	var j := clampi(int(round((z - origin.y) / spacing)), 0, n - 1)
	return wet[j * n + i]


## Bilinear height of the final terrain (or of the natural one).
func height_at(x: float, z: float, use_natural := false) -> float:
	var arr := natural if use_natural else heights
	var fx := clampf((x - origin.x) / spacing, 0.0, n - 1.001)
	var fz := clampf((z - origin.y) / spacing, 0.0, n - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var k := j * n + i
	# the same diagonal split as the collision: Jolt's height field (behind HeightMapShape3D) cuts
	# each cell from (i+1, j) to (i, j+1), triangles (i,j)-(i+1,j)-(i,j+1) / (i+1,j)-(i+1,j+1)-(i,j+1).
	# (The other diagonal was used here and in the render mesh until 2026-12: up to 3.6 m off the
	# collision on steep cells; WORLDTEST "terrain: height_at() matches the collision" guards it.)
	if tx + tz <= 1.0:
		return arr[k] + (arr[k + 1] - arr[k]) * tx + (arr[k + n] - arr[k]) * tz
	return arr[k + n + 1] + (arr[k + n] - arr[k + n + 1]) * (1.0 - tx) + (arr[k + 1] - arr[k + n + 1]) * (1.0 - tz)


func distance_to_road(x: float, z: float) -> float:
	var i := clampi(int(round((x - origin.x) / spacing)), 0, n - 1)
	var j := clampi(int(round((z - origin.y) / spacing)), 0, n - 1)
	return road_dist[j * n + i]


## distance_to_road() between the vertices (bilinear): the nearest vertex is up to 0.7 of a cell
## off, which let wide grass clumps reach the asphalt.
func road_distance_at(x: float, z: float) -> float:
	var fx := clampf((x - origin.x) / spacing, 0.0, n - 1.001)
	var fz := clampf((z - origin.y) / spacing, 0.0, n - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var k := j * n + i
	var a := minf(road_dist[k], 1e6)
	var b := minf(road_dist[k + 1], 1e6)
	var c := minf(road_dist[k + n], 1e6)
	var d := minf(road_dist[k + n + 1], 1e6)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)


func normal_at(x: float, z: float) -> Vector3:
	var d := spacing
	return Vector3(height_at(x - d, z) - height_at(x + d, z), 2.0 * d, height_at(x, z - d) - height_at(x, z + d)).normalized()


# ------------------------------------------------------------------ conforming to roads and areas

func _record(k: int, e: float, target: float) -> void:
	if e < road_dist[k]:
		road_dist[k] = e
		_target[k] = target


func conform_road(road: RoadPath) -> void:
	var p := road.profile
	var w := p.paved_half_width()
	var flat := w + p.verge_width + 0.5
	var reach := flat + MAX_BLEND
	var count := road.rows()
	var stride := 4
	var i := 0
	while i < count - 1:
		var j := mini(i + stride, count - 1)
		# bridges: the valley stays natural under the deck, but never closer than
		# DECK_CLEARANCE below the deck surface
		if road.row_flags[i] & RoadPath.BRIDGE and road.row_flags[j] & RoadPath.BRIDGE:
			_ceiling_segment(road, i, j, w)
		elif road.row_flags[i] & RoadPath.TUNNEL and road.row_flags[j] & RoadPath.TUNNEL:
			_floor_segment(road, i, j, w)
		else: # includes the strides that reach onto a bridge end: abutment fill
			_conform_segment(road, i, j, w, flat, reach, p.verge_drop)
		i = j


const DECK_CLEARANCE := 2.2 ## terrain under a bridge stays this far below the road surface
const DECK_REACH := 14.0 ## beyond the deck edge the ceiling rises 1:1 for this far


func _ceiling_segment(road: RoadPath, ia: int, ib: int, w: float) -> void:
	var a3 := road.row_pos[ia]
	var b3 := road.row_pos[ib]
	var a := Vector2(a3.x, a3.z)
	var b := Vector2(b3.x, b3.z)
	var ab := b - a
	var len2 := maxf(ab.length_squared(), 1e-6)
	var reach := w + DECK_REACH
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(reach, reach)
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(reach, reach)
	var i0 := clampi(int(floor((lo.x - origin.x) / spacing)), 0, n - 1)
	var i1 := clampi(int(ceil((hi.x - origin.x) / spacing)), 0, n - 1)
	var j0 := clampi(int(floor((lo.y - origin.y) / spacing)), 0, n - 1)
	var j1 := clampi(int(ceil((hi.y - origin.y) / spacing)), 0, n - 1)
	for j in range(j0, j1 + 1):
		var z := origin.y + j * spacing
		for i in range(i0, i1 + 1):
			var q := Vector2(origin.x + i * spacing, z)
			var t := clampf((q - a).dot(ab) / len2, 0.0, 1.0)
			var d := q.distance_to(a + ab * t)
			if d > reach:
				continue
			var low := minf(a3.y, b3.y) - absf(road.row_bank[ia]) * w
			var k := j * n + i
			_ceiling[k] = minf(_ceiling[k], low - DECK_CLEARANCE + maxf(d - w, 0.0))


const TUNNEL_ROOF := 8.5 ## ground over a tunnel stays at least this far above the road
const TUNNEL_WIDTH := 7.0 ## beyond the paved edge


func _floor_segment(road: RoadPath, ia: int, ib: int, w: float) -> void:
	var a3 := road.row_pos[ia]
	var b3 := road.row_pos[ib]
	var a := Vector2(a3.x, a3.z)
	var b := Vector2(b3.x, b3.z)
	var ab := b - a
	var len2 := maxf(ab.length_squared(), 1e-6)
	var reach := w + TUNNEL_WIDTH
	# segment ends where the neighbouring stride is tunnel too (not the portal)
	var stride := ib - ia
	var open_a := ia - stride >= 0 and road.row_flags[ia - stride] & RoadPath.TUNNEL != 0
	var open_b := ib + stride < road.rows() and road.row_flags[ib + stride] & RoadPath.TUNNEL != 0
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(reach, reach)
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(reach, reach)
	var i0 := clampi(int(floor((lo.x - origin.x) / spacing)), 0, n - 1)
	var i1 := clampi(int(ceil((hi.x - origin.x) / spacing)), 0, n - 1)
	var j0 := clampi(int(floor((lo.y - origin.y) / spacing)), 0, n - 1)
	var j1 := clampi(int(ceil((hi.y - origin.y) / spacing)), 0, n - 1)
	for j in range(j0, j1 + 1):
		var z := origin.y + j * spacing
		for i in range(i0, i1 + 1):
			var q := Vector2(origin.x + i * spacing, z)
			var tu := (q - a).dot(ab) / len2
			# only beside the segment (a little overlap at joints, none at the portals):
			# the approach cutting stays at road level
			if tu < (-0.15 if open_a else 0.0) or tu > (1.15 if open_b else 1.0):
				continue
			var t := clampf(tu, 0.0, 1.0)
			if q.distance_to(a + ab * t) > reach:
				continue
			var k := j * n + i
			_floor[k] = maxf(_floor[k], lerpf(a3.y, b3.y, t) + TUNNEL_ROOF)


## Portal openings: no terrain where the tunnel mouth is (the portal structure hides the edges).
## Call after finish_conform().
func cut_portals(road: RoadPath) -> void:
	var w := road.profile.paved_half_width()
	for rng in RoadBuilder.tunnel_ranges(road):
		for end in 2:
			var ri := rng.x if end == 0 else rng.y
			var o := road.row_pos[ri]
			var t := RoadBuilder._horizontal(road.row_tan[ri]) * (1.0 if end == 0 else -1.0) # into the tunnel
			var rt := RoadBuilder._horizontal(road.row_right[ri])
			var reach := w + 20.0
			var i0 := clampi(int(floor((o.x - reach - origin.x) / spacing)), 0, n - 1)
			var i1 := clampi(int(ceil((o.x + reach - origin.x) / spacing)), 0, n - 1)
			var j0 := clampi(int(floor((o.z - reach - origin.y) / spacing)), 0, n - 1)
			var j1 := clampi(int(ceil((o.z + reach - origin.y) / spacing)), 0, n - 1)
			for j in range(j0, j1 + 1):
				for i in range(i0, i1 + 1):
					var q := Vector3(origin.x + i * spacing, 0.0, origin.y + j * spacing) - Vector3(o.x, 0.0, o.z)
					var along := q.dot(t)
					# as wide as the portal's side blocks hide (a raised vertex beside the mouth
					# would tilt its terrain cell over the lane edge)
					if absf(q.dot(rt)) < w + 9.0 and along > -2.0 and along < 18.0:
						hole[j * n + i] = 1


func _conform_segment(road: RoadPath, ia: int, ib: int, w: float, flat: float, reach: float, drop: float) -> void:
	var a3 := road.row_pos[ia]
	var b3 := road.row_pos[ib]
	var a := Vector2(a3.x, a3.z)
	var b := Vector2(b3.x, b3.z)
	var ab := b - a
	var len2 := maxf(ab.length_squared(), 1e-6)
	var right2 := Vector2(-ab.y, ab.x).normalized()
	var bank_a := road.row_bank[ia]
	var bank_b := road.row_bank[ib]
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(reach, reach)
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(reach, reach)
	var i0 := clampi(int(floor((lo.x - origin.x) / spacing)), 0, n - 1)
	var i1 := clampi(int(ceil((hi.x - origin.x) / spacing)), 0, n - 1)
	var j0 := clampi(int(floor((lo.y - origin.y) / spacing)), 0, n - 1)
	var j1 := clampi(int(ceil((hi.y - origin.y) / spacing)), 0, n - 1)
	for j in range(j0, j1 + 1):
		var z := origin.y + j * spacing
		for i in range(i0, i1 + 1):
			var q := Vector2(origin.x + i * spacing, z)
			var t := clampf((q - a).dot(ab) / len2, 0.0, 1.0)
			var c := a + ab * t
			var d := q.distance_to(c)
			if d > reach:
				continue
			var lat := clampf((q - c).dot(right2), -w, w)
			var h := lerpf(a3.y, b3.y, t) + lerpf(bank_a, bank_b, t) * lat - drop - UNDER_SURFACE
			_record(j * n + i, d - flat, h)


## A flat area: convex polygon (x, z) at height h; the terrain goes under its edge skirts.
func conform_area(poly: PackedVector2Array, h: float, skirt := 2.0, drop := 0.45) -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for v in poly:
		lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.y))
		hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.y))
	var reach := skirt + MAX_BLEND
	lo -= Vector2(reach, reach)
	hi += Vector2(reach, reach)
	var i0 := clampi(int(floor((lo.x - origin.x) / spacing)), 0, n - 1)
	var i1 := clampi(int(ceil((hi.x - origin.x) / spacing)), 0, n - 1)
	var j0 := clampi(int(floor((lo.y - origin.y) / spacing)), 0, n - 1)
	var j1 := clampi(int(ceil((hi.y - origin.y) / spacing)), 0, n - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var q := vertex_pos(i, j)
			var d := polygon_distance(poly, q)
			if d > reach:
				continue
			_record(j * n + i, d - skirt - 0.5, h - drop - UNDER_SURFACE)


## Distance from q to a convex polygon (0 inside).
static func polygon_distance(poly: PackedVector2Array, q: Vector2) -> float:
	var inside := true
	var best := INF
	var m := poly.size()
	var orient := 0.0
	for k in m:
		var a := poly[k]
		var b := poly[(k + 1) % m]
		var cr := (b - a).cross(q - a)
		if orient == 0.0 and absf(cr) > 1e-6:
			orient = signf(cr)
		if cr * orient < -1e-6:
			inside = false
		var ab := b - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		best = minf(best, q.distance_to(a + ab * t))
	return 0.0 if inside else best


## Applies the recorded flat zones and the cut / fill blend to the final heights.
func finish_conform() -> void:
	for k in heights.size():
		var e := road_dist[k]
		if e >= MAX_BLEND:
			dirt[k] = 0.0
			continue
		var tgt := _target[k]
		var nat := natural[k]
		if e <= 0.0:
			heights[k] = tgt
		else:
			var w := clampf(absf(nat - tgt) * SLOPE, 3.0, MAX_BLEND)
			heights[k] = lerpf(tgt, nat, smoothstep(0.0, w, e))
		dirt[k] = 1.0 - smoothstep(-2.0, 7.0, e)
	for k in heights.size():
		if _ceiling[k] < heights[k]:
			heights[k] = _ceiling[k]
		if _floor[k] > heights[k]:
			heights[k] = _floor[k]


# ------------------------------------------------------------------ meshes and collision

func build(parent: Node3D, material: Material) -> void:
	var chunks := (n - 1) / CHUNK_CELLS
	for cj in chunks:
		for ci in chunks:
			var near := _chunk_mesh(ci, cj, 1, false)
			var far := _chunk_mesh(ci, cj, FAR_STEP, true)
			var centre := vertex_pos(ci * CHUNK_CELLS + CHUNK_CELLS / 2, cj * CHUNK_CELLS + CHUNK_CELLS / 2)
			var mi := MeshInstance3D.new()
			mi.name = "TerrainNear_%d_%d" % [ci, cj]
			mi.mesh = near.to_mesh(material)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = NEAR_RANGE
			parent.add_child(mi)
			var mf := MeshInstance3D.new()
			mf.name = "TerrainFar_%d_%d" % [ci, cj]
			mf.mesh = far.to_mesh(material)
			mf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mf.visibility_range_begin = NEAR_RANGE
			mf.visibility_range_end = FAR_RANGE
			parent.add_child(mf)
			mi.set_meta("centre", centre)
	var body := StaticBody3D.new()
	body.name = "TerrainCollision"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	var scaled := PackedFloat32Array()
	scaled.resize(heights.size())
	for k in heights.size():
		scaled[k] = NAN if hole[k] else heights[k] / spacing
	shape.map_data = scaled
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.scale = Vector3(spacing, spacing, spacing)
	# the height map is centred on its node: vertex (i, j) at ((i - (n-1)/2), (j - (n-1)/2)) * spacing
	cs.position = Vector3(origin.x + (n - 1) * 0.5 * spacing, 0.0, origin.y + (n - 1) * 0.5 * spacing)
	body.add_child(cs)
	parent.add_child(body)


func _normal(i: int, j: int) -> Vector3:
	var il := maxi(i - 1, 0)
	var ir := mini(i + 1, n - 1)
	var jl := maxi(j - 1, 0)
	var jr := mini(j + 1, n - 1)
	var dx := (heights[j * n + ir] - heights[j * n + il]) / ((ir - il) * spacing)
	var dz := (heights[jr * n + i] - heights[jl * n + i]) / ((jr - jl) * spacing)
	return Vector3(-dx, 1.0, -dz).normalized()


func _chunk_mesh(ci: int, cj: int, step: int, skirts: bool) -> MeshData:
	var md := MeshData.new()
	md.use_colors = true
	var cells := CHUNK_CELLS / step
	var i0 := ci * CHUNK_CELLS
	var j0 := cj * CHUNK_CELLS
	var side := cells + 1
	for b in side:
		for a in side:
			var i := i0 + a * step
			var j := j0 + b * step
			var k := j * n + i
			var p := Vector3(origin.x + i * spacing, heights[k], origin.y + j * spacing)
			md.add_vertex(p, _normal(i, j), Vector2(p.x, p.z), Color(dirt[k], forest[k], wet[k], 1.0 - field[k] * (1.0 - dirt[k])))
	for b in cells:
		for a in cells:
			if step == 1:
				var kk := (j0 + b) * n + i0 + a
				if hole[kk] or hole[kk + 1] or hole[kk + n] or hole[kk + n + 1]:
					continue
			var v00 := b * side + a
			var v10 := v00 + 1
			var v01 := v00 + side
			var v11 := v01 + 1
			# up-facing, same diagonal as the collision height field and height_at()
			md.add_tri(v00, v10, v01)
			md.add_tri(v10, v11, v01)
	if skirts:
		var depth := 6.0 * step
		var edges := [[0, 1, 0, 0], [0, 1, cells, 0], [0, 0, 0, 1], [cells, 0, 0, 1]]
		for e in edges:
			for t in cells:
				var ia: int = e[0] + e[1] * t
				var ja: int = e[2] + e[3] * t
				var ib: int = e[0] + e[1] * (t + 1)
				var jb: int = e[2] + e[3] * (t + 1)
				var va := ja * side + ia
				var vb := jb * side + ib
				var pa := md.verts[va]
				var pb := md.verts[vb]
				var sa := md.add_vertex(pa - Vector3(0, depth, 0), md.normals[va], Vector2.ZERO, md.colors[va])
				var sb := md.add_vertex(pb - Vector3(0, depth, 0), md.normals[vb], Vector2.ZERO, md.colors[vb])
				# both windings: the skirt is seen from either side depending on the edge
				md.add_tri(va, vb, sb)
				md.add_tri(va, sb, sa)
				md.add_tri(va, sb, vb)
				md.add_tri(va, sa, sb)
	return md
