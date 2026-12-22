## Geometry of one road: horizontal alignment, vertical profile, superelevation and span flags,
## sampled every ~STEP metres into "rows" that the mesh, collision, terrain, props and tests share.
##
## Horizontal alignment: a polyline of control points (x, z) whose corners are rounded with
## circular arcs of a given radius (tangent – arc – tangent, like a real road design). Open roads
## start and end at their first/last point; closed roads (loops) round every corner.
## Vertical profile: height keys (s, h) joined by a monotone cubic (no overshoot, flat where two
## keys have the same height). Superelevation follows curvature, smoothed, and is forced to zero
## on "flat" spans (junctions, lay-bys).
##
## Conventions: s = distance along the centre line (m). lateral = offset from the centre line,
## + = right when looking in the +s direction. Godot axes: +Y up.
class_name RoadPath
extends RefCounted

const STEP := 2.0

# row flags
const BRIDGE := 1
const NO_VERGE_L := 2
const NO_VERGE_R := 4
const NO_EDGE_L := 8
const NO_EDGE_R := 16
const SOLID_CENTER := 32
const FLAT := 64
const NO_MARKINGS := 128
const NO_GUARD_L := 256
const NO_GUARD_R := 512
const TUNNEL := 1024
const NO_MEDIAN := 2048 ## divided roads: gap in the median barrier (junctions)

var id := ""
var display_name := ""
var shortened := 0 ## curves shortened to fit between their neighbours (last set_alignment)
var profile: RoadProfile
var closed := false
var length := 0.0
var auto_signs := true ## curve warnings / chevrons / km markers (off for roundabouts)
var level := NAN ## if set, the road is level at this height (roundabouts)
var depth_offset := -1 ## tie-break of the surface's depth rank (RoadBuilder.assign_depth_ranks)
var auto_bridges := true ## false: high sections become embankments instead of bridges (mountain roads)

# horizontal elements
var _el_type := PackedInt32Array() ## 0 = line, 1 = arc
var _el_s0 := PackedFloat32Array()
var _el_len := PackedFloat32Array()
var _el_a := PackedVector2Array() ## line: start point / arc: centre
var _el_b := PackedVector2Array() ## line: unit direction / arc: start radius vector
var _el_sgn := PackedFloat32Array() ## arc: rotation sign
var _el_r := PackedFloat32Array() ## arc radius (0 = line)
var _el_turn := PackedFloat32Array() ## +1 = turns right, -1 = left
var corner_s := PackedFloat32Array() ## s of the middle of every corner (control points 1..n-2, or all when closed)
var corner_radius := PackedFloat32Array() ## radius actually used at each corner (after clamping)
var corner_len := PackedFloat32Array() ## arc length of each corner
var corner_turn := PackedFloat32Array() ## +1 = curve to the right (in the +s direction)
var start_point := Vector2.ZERO
var end_point := Vector2.ZERO

# vertical profile (monotone cubic)
var _vs := PackedFloat32Array()
var _vh := PackedFloat32Array()
var _vm := PackedFloat32Array()

## Spans: {"kind": "bridge"|"tunnel"|"no_verge"|"no_edge"|"flat"|"no_markings"|"no_guard"|"median_gap", "from": s, "to": s, "side": -1|0|1}
var spans: Array[Dictionary] = []

# rows (index 0..rows-1; a closed road repeats row 0 as its last row)
var row_s := PackedFloat32Array()
var row_pos := PackedVector3Array() ## centre-line surface point
var row_tan := PackedVector3Array() ## unit tangent (with grade)
var row_right := PackedVector3Array() ## unit right vector across the (banked) surface
var row_up := PackedVector3Array()
var row_bank := PackedFloat32Array() ## cross slope, + = right side higher
var row_curv := PackedFloat32Array() ## horizontal curvature 1/m, + = turning right
var row_flags := PackedInt32Array()
var row_ground := PackedFloat32Array() ## natural terrain height under the centre line (set by the region)
var bounds := Rect2() ## the centre line's x, z extent (build_rows)


func rows() -> int:
	return row_s.size()


# ------------------------------------------------------------------ horizontal alignment

func set_alignment(points: PackedVector2Array, radii: PackedFloat32Array, is_closed: bool) -> void:
	closed = is_closed
	var n := points.size()
	assert(n >= 2)
	_el_type.clear(); _el_s0.clear(); _el_len.clear(); _el_a.clear(); _el_b.clear()
	_el_sgn.clear(); _el_r.clear(); _el_turn.clear()
	corner_s.clear(); corner_radius.clear(); corner_len.clear(); corner_turn.clear()
	shortened = 0
	var corners: Array[int] = []
	if closed:
		for i in n:
			corners.append(i)
	else:
		for i in range(1, n - 1):
			corners.append(i)
	# tangent lengths, clamped so neighbouring curves never overlap
	var r := {}
	var t := {}
	for i in corners:
		var d_in := (points[i] - points[(i - 1 + n) % n]).normalized()
		var d_out := (points[(i + 1) % n] - points[i]).normalized()
		var theta := acos(clampf(d_in.dot(d_out), -1.0, 1.0))
		var rad := radii[i] if i < radii.size() else 0.0
		r[i] = rad
		t[i] = rad * tan(theta * 0.5)
	for _pass in 3:
		for k in range(n if closed else n - 1):
			var a := k
			var b := (k + 1) % n
			var seg := points[a].distance_to(points[b])
			var ta: float = t.get(a, 0.0)
			var tb: float = t.get(b, 0.0)
			if ta + tb > seg * 0.98 and ta + tb > 0.0:
				var f := seg * 0.98 / (ta + tb)
				if a in t:
					t[a] = ta * f
					r[a] = float(r[a]) * f
				if b in t:
					t[b] = tb * f
					r[b] = float(r[b]) * f
				shortened += 1 # (the traced roads have points every 8 m: this is normal, not warned)
	# elements
	var cur := points[0]
	if closed:
		var last := corners[corners.size() - 1]
		var d_last := (points[0] - points[last]).normalized()
		cur = points[last] + d_last * float(t[last])
	start_point = cur
	var s := 0.0
	for i in corners:
		var d_in := (points[i] - points[(i - 1 + n) % n]).normalized()
		var d_out := (points[(i + 1) % n] - points[i]).normalized()
		var tl: float = t[i]
		var t1 := points[i] - d_in * tl
		var t2 := points[i] + d_out * tl
		s = _add_line(cur, t1, s)
		var cross := d_in.x * d_out.y - d_in.y * d_out.x
		var theta := acos(clampf(d_in.dot(d_out), -1.0, 1.0))
		var rad: float = r[i]
		if theta > 1e-4 and rad > 0.5:
			var turn := signf(cross)
			var centre := t1 + Vector2(-d_in.y, d_in.x) * rad * turn
			var r0 := t1 - centre
			var sgn := 1.0 if Vector2(-r0.y, r0.x).dot(d_in) > 0.0 else -1.0
			_el_type.append(1)
			_el_s0.append(s)
			_el_len.append(rad * theta)
			_el_a.append(centre)
			_el_b.append(r0)
			_el_sgn.append(sgn)
			_el_r.append(rad)
			_el_turn.append(turn)
			corner_s.append(s + rad * theta * 0.5)
			corner_radius.append(rad)
			corner_len.append(rad * theta)
			corner_turn.append(turn)
			s += rad * theta
		else:
			corner_s.append(s)
			corner_radius.append(0.0)
			corner_len.append(0.0)
			corner_turn.append(0.0)
		cur = t2
	if closed:
		s = _add_line(cur, start_point, s)
	else:
		s = _add_line(cur, points[n - 1], s)
	end_point = points[n - 1] if not closed else start_point
	length = s


func _add_line(a: Vector2, b: Vector2, s: float) -> float:
	var l := a.distance_to(b)
	if l < 1e-3:
		return s
	_el_type.append(0)
	_el_s0.append(s)
	_el_len.append(l)
	_el_a.append(a)
	_el_b.append((b - a) / l)
	_el_sgn.append(0.0)
	_el_r.append(0.0)
	_el_turn.append(0.0)
	return s + l


func _element_at(s: float) -> int:
	var lo := 0
	var hi := _el_s0.size() - 1
	while lo < hi:
		var mid := (lo + hi + 1) >> 1
		if _el_s0[mid] <= s:
			lo = mid
		else:
			hi = mid - 1
	return lo


## [position (Vector2 x,z), direction (Vector2), curvature (+ = right)]
func eval_xz(s: float) -> Array:
	if closed:
		s = fposmod(s, length)
	s = clampf(s, 0.0, length)
	var e := _element_at(s)
	var t := s - _el_s0[e]
	if _el_type[e] == 0:
		return [_el_a[e] + _el_b[e] * t, _el_b[e], 0.0]
	var rad := _el_r[e]
	var rv := _el_b[e].rotated(t / rad * _el_sgn[e])
	var dir := Vector2(-rv.y, rv.x).normalized() * _el_sgn[e]
	return [_el_a[e] + rv, dir, _el_turn[e] / rad]


# ------------------------------------------------------------------ vertical profile

## keys: Array of Vector2(s, h). Sorted here; s outside [0, length] is clamped (open) or wrapped (closed).
func set_profile(keys: Array[Vector2]) -> void:
	var k := keys.duplicate()
	k.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	if closed and k.size() >= 2:
		var pre := [k[k.size() - 2] - Vector2(length, 0.0), k[k.size() - 1] - Vector2(length, 0.0)]
		var post := [k[0] + Vector2(length, 0.0), k[1] + Vector2(length, 0.0)]
		k = pre + k + post
	_vs.clear(); _vh.clear(); _vm.clear()
	for v in k:
		if _vs.size() > 0 and v.x - _vs[_vs.size() - 1] < 0.5:
			continue
		_vs.append(v.x)
		_vh.append(v.y)
	var m := _vs.size()
	var delta := PackedFloat32Array()
	delta.resize(maxi(m - 1, 0))
	for i in m - 1:
		delta[i] = (_vh[i + 1] - _vh[i]) / (_vs[i + 1] - _vs[i])
	_vm.resize(m)
	for i in m:
		if i == 0:
			_vm[i] = delta[0] if m > 1 else 0.0
		elif i == m - 1:
			_vm[i] = delta[m - 2]
		elif delta[i - 1] * delta[i] <= 0.0:
			_vm[i] = 0.0
		else:
			_vm[i] = (delta[i - 1] + delta[i]) * 0.5
	for i in m - 1:
		if absf(delta[i]) < 1e-6:
			_vm[i] = 0.0
			_vm[i + 1] = 0.0
			continue
		var a := _vm[i] / delta[i]
		var b := _vm[i + 1] / delta[i]
		var h := a * a + b * b
		if h > 9.0:
			var tau := 3.0 / sqrt(h)
			_vm[i] = tau * a * delta[i]
			_vm[i + 1] = tau * b * delta[i]


func height_at(s: float) -> float:
	if _vs.is_empty():
		return 0.0
	if closed:
		s = fposmod(s, length)
	if s <= _vs[0]:
		return _vh[0]
	var m := _vs.size()
	if s >= _vs[m - 1]:
		return _vh[m - 1]
	var lo := 0
	var hi := m - 2
	while lo < hi:
		var mid := (lo + hi + 1) >> 1
		if _vs[mid] <= s:
			lo = mid
		else:
			hi = mid - 1
	var dx := _vs[lo + 1] - _vs[lo]
	var t := (s - _vs[lo]) / dx
	var t2 := t * t
	var t3 := t2 * t
	return (2.0 * t3 - 3.0 * t2 + 1.0) * _vh[lo] + (t3 - 2.0 * t2 + t) * dx * _vm[lo] \
		+ (-2.0 * t3 + 3.0 * t2) * _vh[lo + 1] + (t3 - t2) * dx * _vm[lo + 1]


## height_at for increasing s (build_rows): the key interval found from the last one, not by a
## binary search. hint[0] holds the interval index between calls.
func _height_seq(s: float, hint: PackedInt32Array) -> float:
	if _vs.is_empty() or closed:
		return height_at(s)
	var m := _vs.size()
	if s <= _vs[0]:
		return _vh[0]
	if s >= _vs[m - 1]:
		return _vh[m - 1]
	var lo := clampi(hint[0], 0, m - 2)
	if _vs[lo] > s:
		lo = 0
	while lo < m - 2 and _vs[lo + 1] <= s:
		lo += 1
	hint[0] = lo
	var dx := _vs[lo + 1] - _vs[lo]
	var t := (s - _vs[lo]) / dx
	var t2 := t * t
	var t3 := t2 * t
	return (2.0 * t3 - 3.0 * t2 + 1.0) * _vh[lo] + (t3 - 2.0 * t2 + t) * dx * _vm[lo] \
		+ (-2.0 * t3 + 3.0 * t2) * _vh[lo + 1] + (t3 - t2) * dx * _vm[lo + 1]


func grade_at(s: float) -> float:
	return (height_at(s + 0.5) - height_at(s - 0.5)) if (closed or (s > 0.5 and s < length - 0.5)) \
		else (height_at(minf(s + 1.0, length)) - height_at(maxf(s - 1.0, 0.0))) * 0.5


# ------------------------------------------------------------------ spans

func add_span(kind: String, from_s: float, to_s: float, side := 0) -> void:
	spans.append({"kind": kind, "from": from_s, "to": to_s, "side": side})


func in_span(s: float, sp: Dictionary) -> bool:
	var a: float = sp["from"]
	var b: float = sp["to"]
	if closed:
		return fposmod(s - a, length) <= fposmod(b - a, length)
	return s >= a and s <= b


func is_bridge_at(s: float) -> bool:
	for sp in spans:
		if sp["kind"] == "bridge" and in_span(s, sp):
			return true
	return false


# ------------------------------------------------------------------ sampling

func build_rows() -> void:
	var n := maxi(int(ceil(length / STEP)), 2)
	var step := length / n
	var count := n + 1
	row_s.resize(count); row_pos.resize(count); row_tan.resize(count); row_right.resize(count)
	row_up.resize(count); row_bank.resize(count); row_curv.resize(count); row_flags.resize(count)
	var dirs := PackedVector2Array()
	dirs.resize(count)
	var hint := PackedInt32Array([0])
	# (8 Dec 2026, loading time) eval_xz inline: the element found from the previous row, no
	# temporary array per row
	var e := 0
	var ne := _el_s0.size()
	for i in count:
		var s := step * i
		if closed and i == n:
			s = 0.0
		var sc := clampf(fposmod(s, length) if closed else s, 0.0, length)
		if sc < _el_s0[e]:
			e = _element_at(sc)
		while e < ne - 1 and _el_s0[e + 1] <= sc:
			e += 1
		var t := sc - _el_s0[e]
		var p: Vector2
		if _el_type[e] == 0:
			p = _el_a[e] + _el_b[e] * t
			dirs[i] = _el_b[e]
			row_curv[i] = 0.0
		else:
			var rad := _el_r[e]
			var rv := _el_b[e].rotated(t / rad * _el_sgn[e])
			p = _el_a[e] + rv
			dirs[i] = Vector2(-rv.y, rv.x).normalized() * _el_sgn[e]
			row_curv[i] = _el_turn[e] / rad
		row_s[i] = step * i
		row_pos[i] = Vector3(p.x, _height_seq(s, hint), p.y)
	# flags: each span ORs its bits into the rows it covers (rows found from s; the same rows as
	# in_span(row_s[i], span) gives, without testing every span on every row)
	row_flags.fill(0)
	for sp in spans:
		var side: int = sp["side"]
		var f := 0
		match sp["kind"]:
			"bridge":
				f = BRIDGE | NO_VERGE_L | NO_VERGE_R | SOLID_CENTER
			"tunnel":
				f = TUNNEL | NO_VERGE_L | NO_VERGE_R | NO_GUARD_L | NO_GUARD_R | SOLID_CENTER
			"no_verge":
				f = (NO_VERGE_L if side <= 0 else 0) | (NO_VERGE_R if side >= 0 else 0)
			"no_edge":
				f = (NO_EDGE_L if side <= 0 else 0) | (NO_EDGE_R if side >= 0 else 0)
			"no_guard":
				f = (NO_GUARD_L if side <= 0 else 0) | (NO_GUARD_R if side >= 0 else 0)
			"flat":
				f = FLAT
			"no_markings":
				f = NO_MARKINGS
			"solid":
				f = SOLID_CENTER
			"median_gap":
				f = NO_MEDIAN
		if f == 0:
			continue
		if closed:
			for i in count:
				if in_span(row_s[i], sp):
					row_flags[i] |= f
			continue
		var a: float = sp["from"]
		var b: float = sp["to"]
		var i0 := maxi(int(floor(a / step)) - 1, 0)
		var i1 := mini(int(ceil(b / step)) + 1, count - 1)
		for i in range(i0, i1 + 1):
			if row_s[i] >= a and row_s[i] <= b:
				row_flags[i] |= f
	# no-passing zones: tight curves, extended 60 m before and after
	var tight := 1.0 / profile.no_passing_radius
	var ext := int(60.0 / step)
	if closed:
		var solid := PackedByteArray()
		solid.resize(count)
		for i in count:
			if absf(row_curv[i]) > tight:
				for j in range(i - ext, i + ext + 1):
					var jj := _wrap_row(j, count)
					if jj >= 0:
						solid[jj] = 1
		for i in count:
			if solid[i]:
				row_flags[i] |= SOLID_CENTER
	else:
		# (8 Dec 2026, loading time) one pass: a running count of the tight rows within ±ext
		var diff := PackedInt32Array()
		diff.resize(count + 1)
		for i in count:
			if absf(row_curv[i]) > tight:
				diff[maxi(i - ext, 0)] += 1
				diff[mini(i + ext + 1, count)] -= 1
		var run := 0
		for i in count:
			run += diff[i]
			if run > 0:
				row_flags[i] |= SOLID_CENTER
	# superelevation: from curvature, smoothed over ±30 m, zero on flat spans (eroded, then smoothed)
	var raw := PackedFloat32Array()
	raw.resize(count)
	var mask := PackedFloat32Array()
	mask.resize(count)
	for i in count:
		var k := row_curv[i]
		raw[i] = -signf(k) * minf(profile.max_bank, profile.max_bank * profile.bank_radius * absf(k))
		mask[i] = 0.0 if (row_flags[i] & FLAT) else 1.0
	var bank := _smooth(raw, int(30.0 / step))
	var m2 := _smooth(_erode(mask, int(12.0 / step)), int(12.0 / step))
	for i in count:
		row_bank[i] = bank[i] * m2[i]
	# frames
	var hint_a := PackedInt32Array([0])
	var hint_b := PackedInt32Array([0])
	for i in count:
		var s := row_s[i]
		var g := grade_at(s) if closed or s <= 0.5 or s >= length - 0.5 else _height_seq(s + 0.5, hint_b) - _height_seq(s - 0.5, hint_a)
		var d := dirs[i]
		var tan3 := Vector3(d.x, g, d.y).normalized()
		var right_h := Vector3(-d.y, 0.0, d.x)
		var rb := (right_h + Vector3.UP * row_bank[i]).normalized()
		var up := rb.cross(tan3).normalized()
		row_tan[i] = tan3
		row_up[i] = up
		row_right[i] = tan3.cross(up).normalized()
	if closed:
		row_pos[n] = row_pos[0]
		row_tan[n] = row_tan[0]
		row_right[n] = row_right[0]
		row_up[n] = row_up[0]
		row_bank[n] = row_bank[0]
		row_flags[n] = row_flags[0]
	bounds = Rect2(Vector2(row_pos[0].x, row_pos[0].z), Vector2.ZERO)
	for q in row_pos:
		bounds = bounds.expand(Vector2(q.x, q.z))


func _wrap_row(j: int, count: int) -> int:
	if closed:
		return posmod(j, count - 1)
	return j if j >= 0 and j < count else -1


func _smooth(a: PackedFloat32Array, half: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var count := a.size()
	out.resize(count)
	if not closed:
		# (8 Dec 2026, loading time) the same window mean from prefix sums: one pass, not 2·half+1
		var pre := PackedFloat64Array()
		pre.resize(count + 1)
		for i in count:
			pre[i + 1] = pre[i] + a[i]
		for i in count:
			var j0 := maxi(i - half, 0)
			var j1 := mini(i + half, count - 1)
			out[i] = (pre[j1 + 1] - pre[j0]) / (j1 - j0 + 1)
		return out
	for i in count:
		var sum := 0.0
		var cnt := 0
		for j in range(i - half, i + half + 1):
			var jj := _wrap_row(j, count)
			if jj >= 0:
				sum += a[jj]
				cnt += 1
		out[i] = sum / maxi(cnt, 1)
	return out


func _erode(a: PackedFloat32Array, half: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var count := a.size()
	out.resize(count)
	if not closed:
		# (8 Dec 2026, loading time) window minimum in one pass (a monotonic queue of indices)
		var q := PackedInt32Array()
		q.resize(count)
		var qh := 0
		var qt := 0
		var nxt := 0
		for i in count:
			var hi := mini(i + half, count - 1)
			while nxt <= hi:
				while qt > qh and a[q[qt - 1]] >= a[nxt]:
					qt -= 1
				q[qt] = nxt
				qt += 1
				nxt += 1
			while q[qh] < i - half:
				qh += 1
			out[i] = minf(1.0, a[q[qh]])
		return out
	for i in count:
		var v := 1.0
		for j in range(i - half, i + half + 1):
			var jj := _wrap_row(j, count)
			if jj >= 0:
				v = minf(v, a[jj])
		out[i] = v
	return out


# ------------------------------------------------------------------ queries

func row_at(s: float) -> int:
	var count := row_s.size()
	if closed:
		s = fposmod(s, length)
	var step := length / (count - 1)
	return clampi(int(s / step), 0, count - 2)


## Surface point at row i, lateral offset (m, + = right).
func row_point(i: int, lateral: float) -> Vector3:
	return row_pos[i] + row_right[i] * lateral


## Frame on the road surface at (s, lateral): basis x = left, y = up, z = forward (+s); the same
## convention as the truck (+Z forward, +X left), so a vehicle can be placed with it directly.
func frame_at(s: float, lateral := 0.0, dir := 1) -> Transform3D:
	if closed:
		s = fposmod(s, length)
	s = clampf(s, 0.0, length)
	var i := row_at(s)
	var t := clampf((s - row_s[i]) / maxf(row_s[i + 1] - row_s[i], 1e-4), 0.0, 1.0)
	var p := row_pos[i].lerp(row_pos[i + 1], t)
	var fw := row_tan[i].lerp(row_tan[i + 1], t).normalized()
	var rt := row_right[i].lerp(row_right[i + 1], t).normalized()
	var up := rt.cross(fw).normalized()
	p += rt * lateral
	if dir < 0:
		fw = -fw
		rt = -rt
	return Transform3D(Basis(-rt, up, fw), p)


## Surface height of the road at (s, lateral).
func surface_height(s: float, lateral := 0.0) -> float:
	return frame_at(s, lateral).origin.y


## Nearest point on the centre line to p (x, z only): Vector2(s, lateral).
func nearest(p: Vector3) -> Vector2:
	var best := INF
	var bi := 0
	var count := row_s.size()
	# (8 Dec 2026, loading time) rows in blocks of 16: a row is never farther from the first row
	# of its block than the distance along the road between them, so a block whose first row is
	# farther than the best so far plus that length cannot hold a nearer row and is skipped. The
	# same row is found as by testing every row.
	var i := 0
	var best_d := INF
	while i < count:
		var e := mini(i + 16, count)
		var d0 := Vector2(row_pos[i].x - p.x, row_pos[i].z - p.z).length()
		if d0 - (row_s[e - 1] - row_s[i]) > best_d:
			i = e
			continue
		for k in range(i, e):
			var d := Vector2(row_pos[k].x - p.x, row_pos[k].z - p.z).length_squared()
			if d < best:
				best = d
				bi = k
		best_d = sqrt(best)
		i = e
	var best_s := row_s[bi]
	var best_lat := 0.0
	best = INF
	for j: int in [bi - 1, bi]:
		if j < 0 or j >= count - 1:
			continue
		var a := Vector2(row_pos[j].x, row_pos[j].z)
		var b := Vector2(row_pos[j + 1].x, row_pos[j + 1].z)
		var ab := b - a
		var q := Vector2(p.x, p.z)
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var c := a + ab * t
		var d := q.distance_squared_to(c)
		if d < best:
			best = d
			best_s = lerpf(row_s[j], row_s[j + 1], t)
			var right2 := Vector2(-ab.y, ab.x).normalized()
			best_lat = (q - c).dot(right2)
	return Vector2(best_s, best_lat)


## (21 Dec 2026, loading time) nearest() over the rows within `reach` m of s_hint only (the junction
## builder asks about points beside a known spot of its main road: on a 170 km road nearest() went
## through the whole road for each of them). The same answer wherever the nearest row lies within
## the window; a closed road asks nearest().
func nearest_near(p: Vector3, s_hint: float, reach := 400.0) -> Vector2:
	if closed:
		return nearest(p)
	var count := row_s.size()
	var i0 := clampi(row_s.bsearch(s_hint - reach) - 1, 0, count - 1)
	var i1 := clampi(row_s.bsearch(s_hint + reach) + 1, 0, count - 1)
	var best := INF
	var bi := i0
	for k in range(i0, i1 + 1):
		var d := Vector2(row_pos[k].x - p.x, row_pos[k].z - p.z).length_squared()
		if d < best:
			best = d
			bi = k
	var best_s := row_s[bi]
	var best_lat := 0.0
	best = INF
	for j: int in [bi - 1, bi]:
		if j < 0 or j >= count - 1:
			continue
		var a := Vector2(row_pos[j].x, row_pos[j].z)
		var b := Vector2(row_pos[j + 1].x, row_pos[j + 1].z)
		var ab := b - a
		var q := Vector2(p.x, p.z)
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var c := a + ab * t
		var d := q.distance_squared_to(c)
		if d < best:
			best = d
			best_s = lerpf(row_s[j], row_s[j + 1], t)
			var right2 := Vector2(-ab.y, ab.x).normalized()
			best_lat = (q - c).dot(right2)
	return Vector2(best_s, best_lat)


## Points along a lane between s0 and s1 (either order), every `spacing` m, on the surface.
func lane_points(s0: float, s1: float, lateral: float, spacing := 2.0) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var d := s1 - s0
	var n := maxi(int(absf(d) / spacing), 1)
	for k in n + 1:
		var s := s0 + d * float(k) / n
		pts.append(frame_at(s, lateral).origin)
	return pts
