## Multi-touch pedal (accelerator or brake), drawn as a ridged metal plate. Touching it gives at
## least `min_value`; the higher the finger on the pedal, the harder it is pressed (top 20 % = full).
## Sliding the finger changes the value.
class_name UiPedal
extends UiElement

var min_value := 0.3
var value := 0.0
var ridges := 6


func _value_at(pos: Vector2) -> float:
	var t := 1.0 - clampf(pos.y / maxf(size.y, 1.0), 0.0, 1.0)
	return clampf(lerpf(min_value, 1.0, t / 0.8), min_value, 1.0)


func _set_value(v: float) -> void:
	if not is_equal_approx(v, value):
		value = v
		queue_redraw()


func _down(pos: Vector2) -> void:
	_set_value(_value_at(pos))
	pressed.emit()


func _move(pos: Vector2) -> void:
	_set_value(_value_at(pos))


func _up(_pos: Vector2) -> void:
	_set_value(0.0)
	released.emit()


var _g := UiGeom.new()
var _key := ""


func _draw() -> void:
	var key := "%s|%.2f" % [size, value]
	if key != _key:
		_key = key
		_build()
	_g.submit(self)


func _build() -> void:
	var g := _g
	g.clear()
	var sink := Vector2(0.0, 4.0 * value)
	var sk := size.x * 0.12 # slant of the plate
	var w := size.x
	var h := size.y
	g.convex(PackedVector2Array([Vector2(sk + 3, 5), Vector2(w + 2, 5), Vector2(w - sk + 2, h + 4), Vector2(1, h + 4)]), Color(0, 0, 0, 0.45), 3.0)
	var pts := PackedVector2Array([Vector2(sk, 0) + sink, Vector2(w, 0) + sink, Vector2(w - sk, h) + sink, Vector2(0, h) + sink])
	g.convex(pts, Color(0.2, 0.2, 0.22)) # dark edge
	var inner := PackedVector2Array([pts[0] + Vector2(1.5, 1.5), pts[1] + Vector2(-1.5, 1.5), pts[2] + Vector2(-1.5, -1.5), pts[3] + Vector2(1.5, -1.5)])
	g.gradient_quad(inner, UiTheme.SILVER.darkened(0.1 + 0.25 * value), UiTheme.RIM.darkened(0.45 + 0.2 * value))
	var inset := size.x * 0.17
	for i in ridges:
		var t := (i + 0.75) / (ridges + 0.5)
		var x_off := sk * (1.0 - t)
		var y := h * t + sink.y
		var thick := maxf(3.0, h / ridges * 0.38)
		g.line(Vector2(x_off + inset, y), Vector2(x_off + w - sk - inset * 0.5, y), thick, Color(0.12, 0.12, 0.13, 0.95))
		g.line(Vector2(x_off + inset, y + thick * 0.5), Vector2(x_off + w - sk - inset * 0.5, y + thick * 0.5), 1.0, Color(1, 1, 1, 0.18))
