## Terrain of one 2 × 2 km streaming sector of the master world: a WorldTerrain grid (8 m) placed
## at the sector's corner, filled from the MasterTerrainModel and conformed to every road that
## passes near it (the same cut / fill, bridge and tunnel rules as the current world). The grid
## includes the sector's edges, and the natural height is one function of the master position, so
## two neighbouring sectors have the same heights along their shared edge.
##
## compute() is pure data work (thread-safe); build_nodes() makes the meshes and the collision
## and must run on the main thread.
class_name MasterTileTerrain
extends WorldTerrain

const TILE_CHUNK := 50 ## cells per render chunk (400 m)
const TILE_FAR_STEP := 5 ## the far level of detail uses every 5th vertex (40 m)

var sector := Vector2i.ZERO
var master_origin := Vector2.ZERO ## master position of local (0, 0)
var terrain_model: MasterTerrainModel ## the model the tile was computed from (compute)
var level := PackedFloat32Array() ## water surface of the nearest water at each vertex
var urban := PackedFloat32Array()
var quarry := PackedFloat32Array()
var sdf := PackedFloat32Array() ## signed distance to water (m)
var compute_ms := 0.0
var blocked := PackedByteArray() ## 1 streets and access roads (nothing grows), 2 open plots (no trees), set by MasterTownPlanner
var town: TownLayout = null ## town streets and plots, planned on the worker thread after the terrain
var veg: VegSector = null ## the vegetation of the sector, planned on the worker thread after the town
var town_ms := 0.0
var veg_ms := 0.0
## (thermal round 2) made on the worker thread after the vegetation, so the sector's main-thread
## water jobs only hand them to the engine: the flat water (water_mesh) and the mask of each river
## patch under a bridge in the sector (index in bridge_waters -> Image; BridgeWater.mask_image
## took ~90 ms per patch on the PC's main thread, 260-600 ms on the phone)
var water_md: MeshData = null
var water_masks := {}
var water_ms := 0.0
var far_h := PackedFloat32Array() ## heights of the far (40 m) mesh: lowered near the roads (_far_heights)
var _meshes := [] ## [near MeshData, far MeshData, centre] per chunk, made in compute()


func setup_tile(p_sector: Vector2i, p_master_origin: Vector2) -> void:
	sector = p_sector
	master_origin = p_master_origin
	setup(MasterWorld.SECTOR_M, 8.0)
	origin = Vector2(sector.x * MasterWorld.SECTOR_M, sector.y * MasterWorld.SECTOR_M) - master_origin
	var count := n * n
	level.resize(count)
	urban.resize(count)
	quarry.resize(count)
	sdf.resize(count)


func rect() -> Rect2:
	return Rect2(origin, Vector2(size, size))


## Natural layers from the model, conform to the roads and flat areas, render meshes (data only).
func compute(model: MasterTerrainModel, roads: Array, areas: Array) -> void:
	var t0 := Time.get_ticks_usec()
	terrain_model = model
	# the model at every 2nd vertex (16 m; both edges are on it, so neighbours share them), the
	# vertices between interpolated (the model's finest relief is 160 m)
	for j in range(0, n, 2):
		var z := origin.y + j * spacing + master_origin.y
		for i in range(0, n, 2):
			var x := origin.x + i * spacing + master_origin.x
			var k := j * n + i
			var s := model.sample(x, z)
			natural[k] = s["h"]
			forest[k] = s["forest"]
			wet[k] = s["wet"]
			field[k] = s["field"]
			level[k] = s["level"]
			urban[k] = s["urban"]
			quarry[k] = s["quarry"]
			sdf[k] = s["sdf"]
	for arr: PackedFloat32Array in [natural, forest, wet, field, level, urban, quarry, sdf]:
		_fill_odd(arr)
	heights = natural.duplicate()
	var box := rect().grow(MAX_BLEND + 40.0)
	for road: RoadPath in roads:
		_conform_near(road, box)
	for a: Dictionary in areas:
		var poly: PackedVector2Array = a["poly"]
		var bb := Rect2(poly[0], Vector2.ZERO)
		for v in poly:
			bb = bb.expand(v)
		if bb.grow(MAX_BLEND + 10.0).intersects(rect()):
			conform_area(poly, a["h"], a.get("skirt", 3.0))
	finish_conform()
	for road: RoadPath in roads:
		if not RoadBuilder.tunnel_ranges(road).is_empty():
			cut_portals(road)
	_far_heights()
	var chunks := (n - 1) / TILE_CHUNK
	for cj in chunks:
		for ci in chunks:
			_meshes.append([_tile_chunk(ci, cj, 1, false), _tile_chunk(ci, cj, TILE_FAR_STEP, true),
				vertex_pos(ci * TILE_CHUNK + TILE_CHUNK / 2, cj * TILE_CHUNK + TILE_CHUNK / 2)])
	# the shaping buffers are not needed any more
	_target = PackedFloat32Array()
	_ceiling = PackedFloat32Array()
	_floor = PackedFloat32Array()
	compute_ms = (Time.get_ticks_usec() - t0) / 1000.0


## (8 Dec 2026, the owner: green ground crossing the roads in the distance) The far mesh's 40 m
## triangles cut the corners of the 8 m ground, and where a road runs in a cut they rose up to 4 m
## over the asphalt. Near the roads (a 40 m cell holding a vertex the roads reshaped) each far
## vertex takes the lowest height of the 8 m vertices in the four cells around it: every point of
## a far triangle is then at or under the 8 m ground, which is under the road. Elsewhere (hills,
## mountains) the far mesh keeps its heights.
func _far_heights() -> void:
	far_h = heights.duplicate()
	var st := TILE_FAR_STEP
	var cells := (n - 1) / st
	var shaped := PackedByteArray()
	shaped.resize(cells * cells)
	var cell_min := PackedFloat32Array()
	cell_min.resize(cells * cells)
	for cj in cells:
		for ci in cells:
			var lo := INF
			var any := false
			for j in range(cj * st, cj * st + st + 1):
				for i in range(ci * st, ci * st + st + 1):
					var k := j * n + i
					lo = minf(lo, heights[k])
					if absf(heights[k] - natural[k]) > 0.05:
						any = true
			cell_min[cj * cells + ci] = lo
			shaped[cj * cells + ci] = 1 if any else 0
	for vj in cells + 1:
		for vi in cells + 1:
			var lo := INF
			var near := false
			for dj in [-1, 0]:
				for di in [-1, 0]:
					var ci: int = vi + di
					var cj: int = vj + dj
					if ci < 0 or cj < 0 or ci >= cells or cj >= cells:
						continue
					if shaped[cj * cells + ci]:
						near = true
					lo = minf(lo, cell_min[cj * cells + ci])
			if near:
				var k := vj * st * n + vi * st
				far_h[k] = minf(far_h[k], lo)


## Fills the vertices between the even ones (sampled) by linear / bilinear interpolation.
func _fill_odd(a: PackedFloat32Array) -> void:
	for j in range(0, n, 2):
		for i in range(1, n, 2):
			var k := j * n + i
			a[k] = (a[k - 1] + a[k + 1]) * 0.5
	for j in range(1, n, 2):
		for i in n:
			var k := j * n + i
			a[k] = (a[k - n] + a[k + n]) * 0.5


## Same rules as WorldTerrain.conform_road, only for the parts of the road near this sector.
func _conform_near(road: RoadPath, box: Rect2) -> void:
	var p := road.profile
	var w := p.paved_half_width()
	var flat := w + p.verge_width + 0.5
	var reach := flat + MAX_BLEND
	var count := road.rows()
	var i := 0
	while i < count - 1:
		var j := mini(i + 4, count - 1)
		var a := road.row_pos[i]
		var b := road.row_pos[j]
		var seg := Rect2(Vector2(a.x, a.z), Vector2.ZERO).expand(Vector2(b.x, b.z)).grow(reach)
		if seg.intersects(box):
			if road.row_flags[i] & RoadPath.BRIDGE and road.row_flags[j] & RoadPath.BRIDGE:
				_ceiling_segment(road, i, j, w)
			elif road.row_flags[i] & RoadPath.TUNNEL and road.row_flags[j] & RoadPath.TUNNEL:
				_floor_segment(road, i, j, w)
			else:
				_conform_segment(road, i, j, w, flat, reach, p.verge_drop)
		i = j


## Meshes (two levels of detail per 400 m chunk) and the height-field collision. Main thread.
func build_nodes(parent: Node3D, material: Material) -> void:
	build_collision(parent)
	build_meshes(parent, material, 0, _meshes.size())
	_meshes.clear()


func mesh_count() -> int:
	return _meshes.size()


## Render chunks c0..c1-1 (main thread; the streaming builds a few per frame).
func build_meshes(parent: Node3D, material: Material, c0: int, c1: int) -> void:
	for ci in range(c0, mini(c1, _meshes.size())):
		var c: Array = _meshes[ci]
		if c.is_empty():
			continue
		var near: MeshData = c[0]
		var far: MeshData = c[1]
		var mi := MeshInstance3D.new()
		mi.name = "TerrainNear"
		mi.mesh = near.to_mesh(material)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = NEAR_RANGE
		parent.add_child(mi)
		var mf := MeshInstance3D.new()
		mf.name = "TerrainFar"
		mf.mesh = far.to_mesh(material)
		mf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mf.visibility_range_begin = NEAR_RANGE
		mf.visibility_range_end = FAR_RANGE
		parent.add_child(mf)
		_meshes[ci] = []


## (round 22) The collision's heights (in spacing units, NAN in the holes), made on the worker
## thread with the sector's data (MasterSectorRegion._start_tile): on the main thread this loop
## took ~17 ms of the collision's job on the PC.
var collision_h := PackedFloat32Array()


func collision_heights() -> PackedFloat32Array:
	var scaled := PackedFloat32Array()
	scaled.resize(heights.size())
	for k in heights.size():
		scaled[k] = NAN if hole[k] else heights[k] / spacing
	return scaled


func build_collision(parent: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "TerrainCollision"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = collision_h if collision_h.size() == heights.size() else collision_heights()
	collision_h = PackedFloat32Array() # (the shape has its own copy)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.scale = Vector3(spacing, spacing, spacing)
	cs.position = Vector3(origin.x + (n - 1) * 0.5 * spacing, 0.0, origin.y + (n - 1) * 0.5 * spacing)
	body.add_child(cs)
	parent.add_child(body)


func _tile_chunk(ci: int, cj: int, step: int, skirts: bool) -> MeshData:
	var md := MeshData.new()
	md.use_colors = true
	var cells := TILE_CHUNK / step
	var i0 := ci * TILE_CHUNK
	var j0 := cj * TILE_CHUNK
	var side := cells + 1
	for b in side:
		for a in side:
			var i := i0 + a * step
			var j := j0 + b * step
			var k := j * n + i
			var p := Vector3(origin.x + i * spacing, heights[k] if step == 1 or far_h.is_empty() else far_h[k], origin.y + j * spacing)
			# uv in master metres (seamless texture across sectors)
			md.add_vertex(p, _normal(i, j), Vector2(p.x + master_origin.x, p.z + master_origin.y),
				Color(dirt[k], forest[k], wet[k], 1.0 - field[k] * (1.0 - dirt[k])))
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
				md.add_tri(va, vb, sb)
				md.add_tri(va, sb, sa)
				md.add_tri(va, sb, vb)
				md.add_tri(va, sa, sb)
	return md


## Water surface over the cells that lie under the water level (sea, rivers, the reservoir), on a
## 40 m grid (data; main thread turns it into a mesh).
## (11 Dec 2026) skip: the bridge water patches (BridgeWater): a cell wholly inside one is left
## to it (its flat water would show through the patch's waves, and over the banks).
func water_mesh(skip: Array = []) -> MeshData:
	var md := MeshData.new()
	var st := 5
	var cells := (n - 1) / st
	var idx := {}
	var near := []
	for bw: Dictionary in skip:
		var r := maxf(float(bw["half_w"]), float(bw["half_l"])) * 1.5
		if rect().grow(r).has_point(bw["centre"]):
			near.append(bw)
	for b in cells:
		for a in cells:
			var inside := false
			for bw: Dictionary in near:
				if BridgeWater.holds_square(bw, Vector2(origin.x + a * st * spacing, origin.y + b * st * spacing), st * spacing):
					inside = true
			if inside:
				continue
			var wetc := false
			for dj: int in [0, st]:
				for di: int in [0, st]:
					var k: int = (b * st + dj) * n + a * st + di
					if natural[k] < level[k] + 0.2 and sdf[k] < 60.0:
						wetc = true
			if not wetc:
				continue
			var vs := []
			for c: Vector2i in [Vector2i(a, b), Vector2i(a + 1, b), Vector2i(a, b + 1), Vector2i(a + 1, b + 1)]:
				if not idx.has(c):
					var k := (c.y * st) * n + c.x * st
					idx[c] = md.add_vertex(Vector3(origin.x + c.x * st * spacing, level[k], origin.y + c.y * st * spacing), Vector3.UP,
						Vector2(origin.x + c.x * st * spacing, origin.y + c.y * st * spacing))
				vs.append(idx[c])
			md.add_tri(vs[0], vs[1], vs[2])
			md.add_tri(vs[1], vs[3], vs[2])
	return md
