## Procedural building blocks for props (no model files): boxes, cylinders, cones, prisms,
## discs, rocks and plants. Every function returns MeshData that builders transform and merge,
## so a whole group of props becomes one mesh (one draw call).
## UVs of walls are in metres (u along the face, v up), which the building shader uses for windows.
class_name PropMeshes
extends RefCounted


## Axis-aligned box centred on `centre`. col.g = 1 marks faces that may show windows.
static func box(size: Vector3, centre := Vector3.ZERO, col := Color.WHITE, top := true, bottom := false) -> MeshData:
	var md := MeshData.new()
	md.use_colors = true
	var h := size * 0.5
	var c := centre
	var p := [
		c + Vector3(-h.x, -h.y, -h.z), c + Vector3(h.x, -h.y, -h.z), c + Vector3(h.x, h.y, -h.z), c + Vector3(-h.x, h.y, -h.z),
		c + Vector3(-h.x, -h.y, h.z), c + Vector3(h.x, -h.y, h.z), c + Vector3(h.x, h.y, h.z), c + Vector3(-h.x, h.y, h.z),
	]
	# side faces: (bottom-a, bottom-b, top-b, top-a) seen from outside
	_wall(md, p[1], p[0], p[3], p[2], Vector3(0, 0, -1), size.x, size.y, col) # -Z
	_wall(md, p[4], p[5], p[6], p[7], Vector3(0, 0, 1), size.x, size.y, col) # +Z
	_wall(md, p[0], p[4], p[7], p[3], Vector3(-1, 0, 0), size.z, size.y, col) # -X
	_wall(md, p[5], p[1], p[2], p[6], Vector3(1, 0, 0), size.z, size.y, col) # +X
	var flat := Color(col.r, 0.0, col.b, col.a)
	if top:
		_face(md, [p[3], p[2], p[6], p[7]], Vector3.UP, flat)
	if bottom:
		_face(md, [p[0], p[4], p[5], p[1]], Vector3.DOWN, flat)
	return md


## Wall quad from bottom-left (a) to bottom-right (b), top-right (c), top-left (d) seen from outside.
static func _wall(md: MeshData, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, w: float, h: float, col: Color) -> void:
	var i := md.add_vertex(a, n, Vector2(0, 0), col)
	md.add_vertex(b, n, Vector2(w, 0), col)
	md.add_vertex(c, n, Vector2(w, h), col)
	md.add_vertex(d, n, Vector2(0, h), col)
	# Godot front faces are clockwise seen from the front: a, d, c / a, c, b
	md.add_tri(i, i + 3, i + 2)
	md.add_tri(i, i + 2, i + 1)


## Convex polygon face; points in counter-clockwise order seen from outside are fixed here
## by checking against the wanted normal.
static func _face(md: MeshData, pts: Array, n: Vector3, col: Color) -> void:
	var base := md.verts.size()
	for v in pts:
		var q: Vector3 = v
		md.add_vertex(q, n, Vector2(q.x, q.z), col)
	for k in range(1, pts.size() - 1):
		var a: Vector3 = pts[0]
		var b: Vector3 = pts[k]
		var c: Vector3 = pts[k + 1]
		if (c - a).cross(b - a).dot(n) >= 0.0:
			md.add_tri(base, base + k, base + k + 1)
		else:
			md.add_tri(base, base + k + 1, base + k)


## Triangle with the winding chosen so its front faces `outward`.
static func tri_facing(md: MeshData, a: int, b: int, c: int, outward: Vector3) -> void:
	var pa := md.verts[a]
	if (md.verts[c] - pa).cross(md.verts[b] - pa).dot(outward) >= 0.0:
		md.add_tri(a, b, c)
	else:
		md.add_tri(a, c, b)


static func cylinder(radius: float, height: float, sides := 8, col := Color.WHITE, base := Vector3.ZERO, caps := true, radius_top := -1.0) -> MeshData:
	var md := MeshData.new()
	md.use_colors = true
	var rt := radius if radius_top < 0.0 else radius_top
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var i := md.add_vertex(base + d0 * radius, d0, Vector2(radius * a0, 0), col)
		md.add_vertex(base + d1 * radius, d1, Vector2(radius * a1, 0), col)
		md.add_vertex(base + d1 * rt + Vector3(0, height, 0), d1, Vector2(radius * a1, height), col)
		md.add_vertex(base + d0 * rt + Vector3(0, height, 0), d0, Vector2(radius * a0, height), col)
		tri_facing(md, i, i + 1, i + 2, (d0 + d1))
		tri_facing(md, i, i + 2, i + 3, (d0 + d1))
	if caps and rt > 0.0:
		var top := []
		for k in sides:
			var a := TAU * k / sides
			top.append(base + Vector3(cos(a) * rt, height, sin(a) * rt))
		_face(md, top, Vector3.UP, col)
	return md


static func cone(radius: float, height: float, sides := 8, col := Color.WHITE, base := Vector3.ZERO, jitter := 0.0, rng: RandomNumberGenerator = null) -> MeshData:
	var md := MeshData.new()
	md.use_colors = true
	var tip := base + Vector3(0, height, 0)
	var ring := []
	for k in sides:
		var a := TAU * k / sides
		var r := radius * (1.0 + (rng.randf_range(-jitter, jitter) if rng else 0.0))
		ring.append(base + Vector3(cos(a) * r, (rng.randf_range(-jitter, jitter) * height * 0.3 if rng else 0.0), sin(a) * r))
	var slope := radius / height
	for k in sides:
		var p0: Vector3 = ring[k]
		var p1: Vector3 = ring[(k + 1) % sides]
		var mid := ((p0 + p1) * 0.5 - base)
		mid.y = 0.0
		var n := (mid.normalized() + Vector3.UP * slope).normalized()
		var n0 := (Vector3(p0.x - base.x, 0, p0.z - base.z).normalized() + Vector3.UP * slope).normalized()
		var n1 := (Vector3(p1.x - base.x, 0, p1.z - base.z).normalized() + Vector3.UP * slope).normalized()
		var tip_col := Color(col.r * 1.15, col.g * 1.15, col.b * 1.1, col.a)
		var i := md.add_vertex(p0, n0, Vector2.ZERO, col)
		md.add_vertex(p1, n1, Vector2.ZERO, col)
		md.add_vertex(tip, n, Vector2.ZERO, tip_col)
		tri_facing(md, i, i + 1, i + 2, n)
	# underside (seen from below when looking up at a tree)
	var under := []
	for v in ring:
		under.append(v)
	_face(md, under, Vector3.DOWN, Color(col.r * 0.6, col.g * 0.6, col.b * 0.6, col.a))
	return md


## Gable roof over a w (x) × d (z) footprint, ridge along z, eaves at height 0, ridge at h.
## UV.y = metres down the slope from the ridge (roof shader tile courses).
static func gable_roof(w: float, d: float, h: float, overhang := 0.4, centre := Vector3.ZERO) -> MeshData:
	var md := MeshData.new()
	var hw := w * 0.5 + overhang
	var hd := d * 0.5 + overhang
	var drop := h * overhang / (w * 0.5) # keep the slope over the overhang
	var c := centre
	var ridge_a := c + Vector3(0, h, -hd)
	var ridge_b := c + Vector3(0, h, hd)
	var slope_len := Vector2(hw, h + drop).length()
	for side: float in [-1.0, 1.0]:
		var ea := c + Vector3(side * hw, -drop, -hd)
		var eb := c + Vector3(side * hw, -drop, hd)
		var n := Vector3(side * (h + drop), hw, 0).normalized()
		var i := md.add_vertex(ridge_a, n, Vector2(0, 0))
		md.add_vertex(ridge_b, n, Vector2(2 * hd, 0))
		md.add_vertex(eb, n, Vector2(2 * hd, slope_len))
		md.add_vertex(ea, n, Vector2(0, slope_len))
		tri_facing(md, i, i + 1, i + 2, n)
		tri_facing(md, i, i + 2, i + 3, n)
		# underside of the overhang
		var j := md.add_vertex(ridge_a - Vector3(0, 0.12, 0), -n, Vector2.ZERO)
		md.add_vertex(ridge_b - Vector3(0, 0.12, 0), -n, Vector2.ZERO)
		md.add_vertex(eb - Vector3(0, 0.12, 0), -n, Vector2.ZERO)
		md.add_vertex(ea - Vector3(0, 0.12, 0), -n, Vector2.ZERO)
		tri_facing(md, j, j + 1, j + 2, -n)
		tri_facing(md, j, j + 2, j + 3, -n)
	return md


## Triangular gable ends (walls) for a gable roof of the same size, without overhang.
static func gable_ends(w: float, d: float, h: float, centre := Vector3.ZERO, col := Color.WHITE) -> MeshData:
	var md := MeshData.new()
	md.use_colors = true
	var c := centre
	var flat := Color(col.r, 0.0, col.b, col.a)
	for side: float in [-1.0, 1.0]:
		var z := side * d * 0.5
		var n := Vector3(0, 0, side)
		var i := md.add_vertex(c + Vector3(-w * 0.5, 0, z), n, Vector2(0, 0), flat)
		md.add_vertex(c + Vector3(w * 0.5, 0, z), n, Vector2(w, 0), flat)
		md.add_vertex(c + Vector3(0, h, z), n, Vector2(w * 0.5, h), flat)
		tri_facing(md, i, i + 1, i + 2, n)
	return md


## Flat disc in the XY plane facing +Z (sign faces), centred at `centre`.
static func disc(radius: float, sides: int, col: Color, centre := Vector3.ZERO, both := true) -> MeshData:
	var md := MeshData.new()
	md.use_colors = true
	var pts := []
	for k in sides:
		var a := TAU * (k + 0.5) / sides
		pts.append(centre + Vector3(cos(a) * radius, sin(a) * radius, 0))
	_face(md, pts, Vector3.BACK, col)
	if both:
		var back := []
		for v in pts:
			back.append(v - Vector3(0, 0, 0.01))
		_face(md, back, Vector3.FORWARD, Color(0.55, 0.56, 0.58))
	return md


## Ring (annulus) in the XY plane facing +Z.
static func ring(r_in: float, r_out: float, sides: int, col: Color, centre := Vector3.ZERO) -> MeshData:
	var md := MeshData.new()
	md.use_colors = true
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var i := md.add_vertex(centre + Vector3(cos(a0) * r_in, sin(a0) * r_in, 0), Vector3.BACK, Vector2.ZERO, col)
		md.add_vertex(centre + Vector3(cos(a0) * r_out, sin(a0) * r_out, 0), Vector3.BACK, Vector2.ZERO, col)
		md.add_vertex(centre + Vector3(cos(a1) * r_out, sin(a1) * r_out, 0), Vector3.BACK, Vector2.ZERO, col)
		md.add_vertex(centre + Vector3(cos(a1) * r_in, sin(a1) * r_in, 0), Vector3.BACK, Vector2.ZERO, col)
		tri_facing(md, i, i + 1, i + 2, Vector3.BACK)
		tri_facing(md, i, i + 2, i + 3, Vector3.BACK)
	return md


## Flat polygon (points in the XY plane) facing +Z.
static func plate(pts: Array, col: Color, z := 0.0) -> MeshData:
	var md := MeshData.new()
	md.use_colors = true
	var p3 := []
	for v in pts:
		var q: Vector2 = v
		p3.append(Vector3(q.x, q.y, z))
	_face(md, p3, Vector3.BACK, col)
	return md


## Lumpy sphere (icosphere, 1 subdivision = 80 triangles) for rocks and leaf crowns.
static func blob(radius: Vector3, col: Color, rng: RandomNumberGenerator, roughness := 0.25, centre := Vector3.ZERO, sway := 0.0, subdiv := 1) -> MeshData:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var v: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var f: Array[Vector3i] = [
		Vector3i(0, 11, 5), Vector3i(0, 5, 1), Vector3i(0, 1, 7), Vector3i(0, 7, 10), Vector3i(0, 10, 11),
		Vector3i(1, 5, 9), Vector3i(5, 11, 4), Vector3i(11, 10, 2), Vector3i(10, 7, 6), Vector3i(7, 1, 8),
		Vector3i(3, 9, 4), Vector3i(3, 4, 2), Vector3i(3, 2, 6), Vector3i(3, 6, 8), Vector3i(3, 8, 9),
		Vector3i(4, 9, 5), Vector3i(2, 4, 11), Vector3i(6, 2, 10), Vector3i(8, 6, 7), Vector3i(9, 8, 1)]
	for k in v.size():
		v[k] = v[k].normalized()
	for _s in subdiv:
		var mids := {}
		var nf: Array[Vector3i] = []
		for tri in f:
			var a := _mid(v, mids, tri.x, tri.y)
			var b := _mid(v, mids, tri.y, tri.z)
			var c := _mid(v, mids, tri.z, tri.x)
			nf.append(Vector3i(tri.x, a, c))
			nf.append(Vector3i(tri.y, b, a))
			nf.append(Vector3i(tri.z, c, b))
			nf.append(Vector3i(a, b, c))
		f = nf
	var pos: Array[Vector3] = []
	for d in v:
		pos.append(centre + d * radius * (1.0 + rng.randf_range(-roughness, roughness)))
	var md := MeshData.new()
	md.use_colors = true
	for tri in f:
		var a := pos[tri.x]
		var b := pos[tri.y]
		var c := pos[tri.z]
		var n := (a + b + c) / 3.0 - centre
		var shade := 0.82 + 0.25 * clampf(n.normalized().y * 0.5 + 0.5, 0.0, 1.0)
		var cc := Color(col.r * shade, col.g * shade, col.b * shade, sway)
		var i := md.add_vertex(a, (a - centre).normalized(), Vector2.ZERO, cc)
		md.add_vertex(b, (b - centre).normalized(), Vector2.ZERO, cc)
		md.add_vertex(c, (c - centre).normalized(), Vector2.ZERO, cc)
		tri_facing(md, i, i + 1, i + 2, n)
	return md


static func _mid(v: Array[Vector3], cache: Dictionary, a: int, b: int) -> int:
	var key := Vector2i(mini(a, b), maxi(a, b))
	if key in cache:
		return cache[key]
	v.append(((v[a] + v[b]) * 0.5).normalized())
	cache[key] = v.size() - 1
	return v.size() - 1


# ------------------------------------------------------------------ plants (unit size, scaled per instance)

static func conifer(rng: RandomNumberGenerator, lod := 0) -> MeshData:
	var md := MeshData.new()
	md.use_colors = true
	var bark := Color(0.30, 0.22, 0.16, 0.0)
	var green := Color(0.13, 0.24, 0.12, 1.0)
	if lod == 0:
		md.append(cylinder(0.22, 2.5, 6, bark, Vector3.ZERO, false, 0.12))
		var tiers := 4
		for t in tiers:
			var y := 1.6 + t * 2.3
			var r := 2.5 * (1.0 - t * 0.19)
			var shade := 0.9 + t * 0.07
			md.append(cone(r, 3.6 - t * 0.35, 9, Color(green.r * shade, green.g * shade, green.b * shade, 1.0), Vector3(0, y, 0), 0.12, rng))
	else:
		md.append(cone(2.4, 11.0, 5, green, Vector3(0, 1.0, 0)))
	return md


static func broadleaf(rng: RandomNumberGenerator, lod := 0) -> MeshData:
	var md := MeshData.new()
	md.use_colors = true
	var bark := Color(0.33, 0.27, 0.2, 0.0)
	var leaf := Color(0.22, 0.33, 0.12, 1.0)
	if lod == 0:
		md.append(cylinder(0.28, 3.6, 6, bark, Vector3.ZERO, false, 0.16))
		md.append(blob(Vector3(2.8, 2.3, 2.8), leaf, rng, 0.22, Vector3(0, 5.2, 0), 1.0))
		md.append(blob(Vector3(2.0, 1.7, 2.0), leaf * 1.08, rng, 0.25, Vector3(1.3, 6.3, 0.6), 1.0, 0))
		md.append(blob(Vector3(1.9, 1.6, 1.9), leaf * 0.94, rng, 0.25, Vector3(-1.1, 6.0, -0.9), 1.0, 0))
	else:
		md.append(blob(Vector3(3.0, 3.0, 3.0), leaf, rng, 0.15, Vector3(0, 5.5, 0), 1.0, 0))
	return md


## Tall narrow spruce (six tiers); lod 1 = one narrow cone.
static func spruce(rng: RandomNumberGenerator, lod := 0) -> MeshData:
	var md := MeshData.new()
	md.use_colors = true
	var green := Color(0.10, 0.20, 0.12, 1.0)
	if lod == 0:
		md.append(cylinder(0.2, 2.0, 5, Color(0.28, 0.2, 0.15, 0.0), Vector3.ZERO, false, 0.1))
		for t in 6:
			var r := 1.85 * (1.0 - t * 0.15)
			var shade := 0.88 + t * 0.05
			md.append(cone(r, 2.9 - t * 0.2, 7, Color(green.r * shade, green.g * shade, green.b * shade, 1.0), Vector3(0, 1.2 + t * 1.9, 0), 0.1, rng))
	else:
		md.append(cone(1.7, 13.0, 5, green, Vector3(0, 0.8, 0)))
	return md


## Pine: long bare trunk, crown at the top.
static func pine(rng: RandomNumberGenerator) -> MeshData:
	var md := MeshData.new()
	md.use_colors = true
	md.append(cylinder(0.24, 8.0, 6, Color(0.42, 0.28, 0.18, 0.0), Vector3.ZERO, false, 0.13))
	var green := Color(0.16, 0.27, 0.13, 1.0)
	md.append(cone(2.8, 2.4, 8, green * 0.92, Vector3(0, 6.2, 0), 0.18, rng))
	md.append(cone(2.3, 2.3, 8, green, Vector3(0, 7.7, 0), 0.18, rng))
	md.append(cone(1.5, 2.2, 7, green * 1.08, Vector3(0, 9.2, 0), 0.15, rng))
	return md


## Birch-like tree: pale trunk, light oval crown.
static func birch(rng: RandomNumberGenerator) -> MeshData:
	var md := MeshData.new()
	md.use_colors = true
	md.append(cylinder(0.18, 5.5, 6, Color(0.82, 0.8, 0.74, 0.0), Vector3.ZERO, false, 0.1))
	md.append(blob(Vector3(1.9, 3.3, 1.9), Color(0.33, 0.44, 0.15, 1.0), rng, 0.2, Vector3(0, 6.6, 0), 1.0, 0))
	md.append(blob(Vector3(1.3, 1.9, 1.3), Color(0.36, 0.47, 0.16, 1.0), rng, 0.25, Vector3(0.6, 8.6, 0.3), 1.0, 0))
	return md


static func bush(rng: RandomNumberGenerator) -> MeshData:
	var md := blob(Vector3(1.0, 0.7, 1.0), Color(0.2, 0.29, 0.11, 0.6), rng, 0.3, Vector3(0, 0.45, 0), 0.6, 0)
	return md


static func rock(rng: RandomNumberGenerator) -> MeshData:
	var g := rng.randf_range(0.38, 0.48)
	var md := blob(Vector3(1.0, 0.6, 0.85), Color(g, g * 0.97, g * 0.92, 0.0), rng, 0.3, Vector3(0, 0.15, 0), 0.0, 1)
	return md


## Grass clump: thin blades (double sided via the grass material), unit height.
static func grass_clump(rng: RandomNumberGenerator) -> MeshData:
	var md := MeshData.new()
	md.use_colors = true
	var blades := 7
	for b in blades:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.0, 0.25)
		var base := Vector3(cos(a) * r, 0, sin(a) * r)
		var dir := Vector3(cos(a + 1.3), 0, sin(a + 1.3))
		var lean := Vector3(rng.randf_range(-0.25, 0.25), 0, rng.randf_range(-0.25, 0.25))
		var h := rng.randf_range(0.5, 1.0)
		var w := 0.06
		var col_base := Color(0.16, 0.24, 0.08, 0.0)
		var col_tip := Color(0.42, 0.48, 0.2, 1.0)
		var n := dir.cross(Vector3.UP).normalized()
		var i := md.add_vertex(base - dir * w, n, Vector2.ZERO, col_base)
		md.add_vertex(base + dir * w, n, Vector2.ZERO, col_base)
		md.add_vertex(base + lean + Vector3(0, h, 0), n, Vector2.ZERO, col_tip)
		md.add_tri(i, i + 1, i + 2)
	return md
