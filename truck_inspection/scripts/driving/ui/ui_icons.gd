## Vector icons for the driving controls, drawn with canvas primitives (no image files).
## draw(geom, name, centre, size, colour): the icon fills a size × size square around the centre.
## Icon coordinates below are in -1..1 (y down).
class_name UiIcons
extends RefCounted

static var _g: UiGeom
static var _c := Vector2.ZERO
static var _u := 1.0
static var _col := Color.WHITE
static var _w := 2.0


static func _p(x: float, y: float) -> Vector2:
	return _c + Vector2(x, y) * _u


static func _pts(a: Array) -> PackedVector2Array:
	var v := PackedVector2Array()
	for i in range(0, a.size(), 2):
		v.append(_p(a[i], a[i + 1]))
	return v


static func _line(x0: float, y0: float, x1: float, y1: float, wk := 1.0) -> void:
	_g.line(_p(x0, y0), _p(x1, y1), _w * wk, _col)


static func _poly(a: Array) -> void:
	_g.polygon(_pts(a), _col)


static func _outline(a: Array, closed := true, wk := 1.0) -> void:
	_g.polyline(_pts(a), _w * wk, _col, closed)


static func _circle(x: float, y: float, r: float, filled := true, wk := 1.0) -> void:
	if filled:
		_g.circle(_p(x, y), r * _u, _col)
	else:
		_g.ring(_p(x, y), r * _u, _w * wk, _col)


static func _arc(x: float, y: float, r: float, a0: float, a1: float, wk := 1.0) -> void:
	_g.arc(_p(x, y), r * _u, a0, a1, _w * wk, _col)


static func _rrect(x0: float, y0: float, x1: float, y1: float) -> void:
	_g.rect(Rect2(_p(x0, y0), _p(x1, y1) - _p(x0, y0)), _col)


static func draw(g: UiGeom, icon: String, c: Vector2, size: float, col: Color) -> void:
	_g = g
	_c = c
	_u = size * 0.5
	_col = col
	_w = maxf(1.5, size * 0.085)
	match icon:
		"pause":
			_rrect(-0.42, -0.6, -0.12, 0.6)
			_rrect(0.12, -0.6, 0.42, 0.6)
		"video":
			_rrect(-0.85, -0.2, 0.35, 0.55)
			_poly([0.35, 0.05, 0.85, -0.2, 0.85, 0.6, 0.35, 0.35])
			_circle(-0.5, -0.45, 0.25)
			_circle(0.02, -0.45, 0.25)
		"photo":
			_outline([-0.85, -0.4, -0.35, -0.4, -0.22, -0.62, 0.22, -0.62, 0.35, -0.4, 0.85, -0.4, 0.85, 0.6, -0.85, 0.6])
			_circle(0.0, 0.1, 0.32, false)
			_circle(0.58, -0.2, 0.07)
		"truck":
			_rrect(-0.95, -0.55, 0.25, 0.35)
			_poly([0.32, -0.3, 0.68, -0.3, 0.92, 0.0, 0.92, 0.35, 0.32, 0.35])
			_col = Color(0, 0, 0, 0.75)
			_poly([0.42, -0.2, 0.64, -0.2, 0.8, 0.0, 0.42, 0.0])
			_col = col
			_circle(-0.6, 0.5, 0.17)
			_circle(-0.2, 0.5, 0.17)
			_circle(0.62, 0.5, 0.17)
		"wiper":
			_arc(0.0, 0.75, 1.3, PI * 1.22, PI * 1.78)
			_line(-0.82, 0.12, 0.82, 0.12, 0.8)
			_line(-0.82, 0.12, -1.0, -0.38, 0.8)
			_line(0.82, 0.12, 1.0, -0.38, 0.8)
			_line(-0.3, 0.12, -0.62, -0.38)
			_line(0.3, 0.12, -0.02, -0.38)
		"seatbelt":
			_circle(0.05, -0.7, 0.2)
			_poly([-0.25, -0.38, 0.3, -0.38, 0.38, 0.25, 0.75, 0.3, 0.75, 0.75, -0.05, 0.75, -0.25, 0.3])
			_col = Color(0, 0, 0, 0.9)
			_line(0.42, -0.42, -0.05, 0.6, 1.6)
			_col = col
			_line(0.42, -0.42, -0.05, 0.6, 0.6)
		"menu":
			_line(-0.65, -0.45, 0.65, -0.45, 1.2)
			_line(-0.65, 0.0, 0.65, 0.0, 1.2)
			_line(-0.65, 0.45, 0.65, 0.45, 1.2)
		"horn":
			_poly([-0.85, -0.2, -0.45, -0.2, 0.55, -0.62, 0.55, 0.62, -0.45, 0.2, -0.85, 0.2])
			_rrect(0.55, -0.7, 0.72, 0.7)
			_line(-0.6, 0.2, -0.6, 0.55)
		"headlight":
			_arc(0.18, 0.0, 0.5, -PI * 0.5, PI * 0.5)
			_line(0.18, -0.5, 0.18, 0.5)
			for y in [-0.42, -0.14, 0.14, 0.42]:
				_line(-0.85, y, -0.2, y, 0.8)
		"arrow_left":
			_poly([-0.85, 0.0, -0.15, -0.6, -0.15, -0.22, 0.8, -0.22, 0.8, 0.22, -0.15, 0.22, -0.15, 0.6])
		"arrow_right":
			_poly([0.85, 0.0, 0.15, -0.6, 0.15, -0.22, -0.8, -0.22, -0.8, 0.22, 0.15, 0.22, 0.15, 0.6])
		"hazard":
			_outline([0.0, -0.78, 0.86, 0.68, -0.86, 0.68], true, 1.0)
			_outline([0.0, -0.3, 0.42, 0.42, -0.42, 0.42], true, 0.8)
		"chevron_right":
			_outline([-0.25, -0.6, 0.3, 0.0, -0.25, 0.6], false, 1.3)
		"chevron_left":
			_outline([0.25, -0.6, -0.3, 0.0, 0.25, 0.6], false, 1.3)
		"tri_left":
			_poly([-0.6, 0.0, 0.45, -0.7, 0.45, 0.7])
		"tri_right":
			_poly([0.6, 0.0, -0.45, -0.7, -0.45, 0.7])
		"steer_mode":
			_circle(0.0, 0.0, 0.42, false)
			_circle(0.0, 0.0, 0.1)
			_line(-0.42, 0.0, -0.1, 0.0)
			_line(0.42, 0.0, 0.1, 0.0)
			_line(0.0, 0.1, 0.0, 0.42)
			_arc(0.0, 0.0, 0.78, PI * 1.05, PI * 1.6, 0.8)
			_poly([0.08, -0.95, 0.38, -0.78, 0.08, -0.58])
			_arc(0.0, 0.0, 0.78, PI * 0.05, PI * 0.6, 0.8)
			_poly([-0.08, 0.95, -0.38, 0.78, -0.08, 0.58])
		"manual":
			_line(-0.55, -0.5, -0.55, 0.5, 0.8)
			_line(0.0, -0.5, 0.0, 0.5, 0.8)
			_line(0.55, -0.5, 0.55, 0.5, 0.8)
			_line(-0.55, 0.0, 0.55, 0.0, 0.8)
			for p in [Vector2(-0.55, -0.6), Vector2(0.0, -0.6), Vector2(0.55, -0.6), Vector2(-0.55, 0.6), Vector2(0.0, 0.6), Vector2(0.55, 0.6)]:
				_circle(p.x, p.y, 0.13)
		"cruise":
			_arc(0.0, 0.2, 0.72, PI * 0.85, PI * 2.15)
			for a in [PI * 1.0, PI * 1.25, PI * 1.5, PI * 1.75, PI * 2.0]:
				var d := Vector2.RIGHT.rotated(a)
				_line(d.x * 0.5, 0.2 + d.y * 0.5, d.x * 0.68, 0.2 + d.y * 0.68, 0.7)
			_line(0.0, 0.2, 0.36, -0.2, 1.1)
			_circle(0.0, 0.2, 0.12)
			_poly([-0.85, -0.85, -0.72, -0.55, -0.55, -0.85]) # small star mark: "set speed"
		"hill":
			_poly([-0.95, 0.75, 0.95, 0.75, 0.95, -0.05])
			var tr := Transform2D(-0.4, Vector2.ZERO)
			var pts := [Vector2(-0.6, -0.05), Vector2(0.35, -0.05), Vector2(0.35, -0.55), Vector2(-0.1, -0.55), Vector2(-0.1, -0.35), Vector2(-0.6, -0.35)]
			var arr := []
			for q in pts:
				var r: Vector2 = tr * q + Vector2(-0.05, 0.25)
				arr.append_array([r.x, r.y])
			_poly(arr)
		"park":
			_circle(0.0, 0.0, 0.56, false, 1.0)
			_arc(0.0, 0.0, 0.86, PI * 0.72, PI * 1.28, 0.9)
			_arc(0.0, 0.0, 0.86, -PI * 0.28, PI * 0.28, 0.9)
			_g.text_centered("P", _c, int(_u * 0.8), col)
		"plus":
			_line(-0.5, 0.0, 0.5, 0.0, 1.4)
			_line(0.0, -0.5, 0.0, 0.5, 1.4)
		"minus":
			_line(-0.5, 0.0, 0.5, 0.0, 1.4)
		"fuel":
			_rrect(-0.55, -0.7, 0.2, 0.75)
			_col = Color(0, 0, 0, 0.8)
			_rrect(-0.42, -0.55, 0.07, -0.15)
			_col = col
			_outline([0.2, -0.35, 0.5, -0.1, 0.5, 0.45, 0.68, 0.45, 0.68, -0.45], false, 0.6)
		"wrench":
			_line(-0.6, 0.6, 0.2, -0.2, 1.4)
			_arc(0.38, -0.38, 0.32, -PI * 0.25, PI * 1.25, 1.2)
		"truck_wheel":
			_rrect(-0.32, -0.7, 0.32, 0.6)
			_circle(0.0, 0.0, 0.85, false, 0.6)
		_:
			_circle(0.0, 0.0, 0.5, false)
