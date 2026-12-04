## Geometry batch for the driving interface. Every shape of a control (bezels, icons, gauges,
## needles …) is collected into ONE triangle array with per-vertex colours and submitted with a
## single canvas command, plus its text. That keeps each control at 1–2 draw calls instead of one
## per circle / line / style box (Godot draws each canvas polygon separately).
## Edges get a 1-unit transparent fringe for anti-aliasing. Controls cache their batch and rebuild
## it only when their size or state changes.
class_name UiGeom
extends RefCounted

var aa := 1.0 ## anti-aliasing fringe width (canvas units)
var pts := PackedVector2Array()
var cols := PackedColorArray()
var idx := PackedInt32Array()
var texts := [] ## [position, text, size, colour]


func clear() -> void:
	pts.clear()
	cols.clear()
	idx.clear()
	texts.clear()


func submit(ci: CanvasItem) -> void:
	if not idx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, cols)
	if not texts.is_empty():
		var f := UiTheme.font()
		for t in texts:
			ci.draw_string(f, t[0], t[1], HORIZONTAL_ALIGNMENT_LEFT, -1, t[2], t[3])


func _v(p: Vector2, c: Color) -> int:
	pts.append(p)
	cols.append(c)
	return pts.size() - 1


func _tri(a: int, b: int, c: int) -> void:
	idx.append(a)
	idx.append(b)
	idx.append(c)


func _quad(a: int, b: int, c: int, d: int) -> void:
	_tri(a, b, c)
	_tri(a, c, d)


static func _signed_area(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		s += a.x * b.y - b.x * a.y
	return s


## Soft outer fringe (alpha 0 outside) around a closed polygon whose vertices start at `base`.
func _fringe(poly: PackedVector2Array, base: int, col: Color, width: float) -> void:
	var n := poly.size()
	var sgn := 1.0 if _signed_area(poly) > 0.0 else -1.0
	var clear_col := Color(col, 0.0)
	var fb := pts.size()
	for i in n:
		var p := poly[i]
		var d1 := (p - poly[(i - 1 + n) % n]).normalized()
		var d2 := (poly[(i + 1) % n] - p).normalized()
		var n1 := Vector2(d1.y, -d1.x) * sgn
		var n2 := Vector2(d2.y, -d2.x) * sgn
		var nm := (n1 + n2).normalized()
		if nm == Vector2.ZERO:
			nm = n1
		var k := 1.0 / maxf(nm.dot(n1), 0.35)
		_v(p + nm * width * k, clear_col)
	for i in n:
		var j := (i + 1) % n
		_quad(base + i, base + j, fb + j, fb + i)


## Filled convex polygon (points in order).
func convex(poly: PackedVector2Array, col: Color, fringe := -1.0) -> void:
	var n := poly.size()
	if n < 3:
		return
	var c := Vector2.ZERO
	for p in poly:
		c += p
	c /= n
	var ci := _v(c, col)
	var base := pts.size()
	for p in poly:
		_v(p, col)
	for i in n:
		_tri(ci, base + i, base + (i + 1) % n)
	_fringe(poly, base, col, aa if fringe < 0.0 else fringe)


## Filled polygon of any shape (triangulated).
func polygon(poly: PackedVector2Array, col: Color) -> void:
	var tri := Geometry2D.triangulate_polygon(poly)
	if tri.is_empty():
		convex(poly, col)
		return
	var base := pts.size()
	for p in poly:
		_v(p, col)
	for t in tri:
		idx.append(base + t)
	_fringe(poly, base, col, aa)


func rect(r: Rect2, col: Color, fringe := -1.0) -> void:
	convex(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), col, fringe)


static func rrect_points(r: Rect2, radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	radius = minf(radius, minf(r.size.x, r.size.y) * 0.5)
	var segs := clampi(int(radius * 0.5), 3, 8)
	var corners := [
		[Vector2(r.end.x - radius, r.position.y + radius), -PI * 0.5],
		[Vector2(r.end.x - radius, r.end.y - radius), 0.0],
		[Vector2(r.position.x + radius, r.end.y - radius), PI * 0.5],
		[Vector2(r.position.x + radius, r.position.y + radius), PI],
	]
	for c in corners:
		for i in segs + 1:
			out.append((c[0] as Vector2) + Vector2.RIGHT.rotated(c[1] + PI * 0.5 * i / segs) * radius)
	return out


func rrect(r: Rect2, radius: float, col: Color, fringe := -1.0) -> void:
	if radius < 0.5:
		rect(r, col, fringe)
	else:
		convex(rrect_points(r, radius), col, fringe)


static func _segs(radius: float, sweep: float) -> int:
	return clampi(int(radius * sweep / TAU * 0.9), 10, 72)


func circle(c: Vector2, radius: float, col: Color, fringe := -1.0) -> void:
	var n := _segs(radius, TAU)
	var poly := PackedVector2Array()
	for i in n:
		poly.append(c + Vector2.RIGHT.rotated(TAU * i / n) * radius)
	convex(poly, col, fringe)


## Thick arc (or full ring when a1 - a0 >= TAU), centred on radius r, width w.
func arc(c: Vector2, r: float, a0: float, a1: float, w: float, col: Color) -> void:
	var full := a1 - a0 >= TAU - 0.001
	var n := _segs(r, a1 - a0)
	var ri := r - w * 0.5
	var ro := r + w * 0.5
	var clear_col := Color(col, 0.0)
	var count := n if full else n + 1
	var base := pts.size()
	for i in count:
		var d := Vector2.RIGHT.rotated(a0 + (a1 - a0) * i / n)
		_v(c + d * (ri - aa), clear_col)
		_v(c + d * ri, col)
		_v(c + d * ro, col)
		_v(c + d * (ro + aa), clear_col)
	var segs := n if full else n
	for i in segs:
		var a := base + 4 * i
		var b := base + 4 * ((i + 1) % count)
		_quad(a, b, b + 1, a + 1)
		_quad(a + 1, b + 1, b + 2, a + 2)
		_quad(a + 2, b + 2, b + 3, a + 3)


func ring(c: Vector2, r: float, w: float, col: Color) -> void:
	arc(c, r, 0.0, TAU, w, col)


func line(p0: Vector2, p1: Vector2, w: float, col: Color) -> void:
	var d := (p1 - p0).normalized()
	if d == Vector2.ZERO:
		return
	var n := Vector2(-d.y, d.x) * w * 0.5
	convex(PackedVector2Array([p0 + n, p1 + n, p1 - n, p0 - n]), col)


func polyline(points: PackedVector2Array, w: float, col: Color, closed := false) -> void:
	var n := points.size()
	for i in (n if closed else n - 1):
		line(points[i], points[(i + 1) % n], w, col)
	for i in n: # round joins
		if closed or (i > 0 and i < n - 1):
			circle(points[i], w * 0.5, col, 0.6)


## Vertical gradient quad (no fringe) – pedals.
func gradient_quad(p: PackedVector2Array, top: Color, bottom: Color) -> void:
	var a := _v(p[0], top)
	var b := _v(p[1], top)
	var c := _v(p[2], bottom)
	var d := _v(p[3], bottom)
	_quad(a, b, c, d)


## Texts are English keys, drawn in the selected language (I18n); formatted texts arrive
## already translated and pass through unchanged.
func text(t: String, pos: Vector2, size: int, col: Color) -> void:
	texts.append([pos, I18n.t(t), size, col])


func text_centered(t: String, center: Vector2, size: int, col: Color) -> void:
	var f := UiTheme.font()
	var lines := I18n.t(t).split("\n")
	var lh := f.get_height(size) * 0.92
	var y := center.y - lh * (lines.size() - 1) * 0.5
	for l in lines:
		var w := f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		texts.append([Vector2(center.x - w * 0.5, y + (f.get_ascent(size) - f.get_descent(size)) * 0.5), l, size, col])
		y += lh
