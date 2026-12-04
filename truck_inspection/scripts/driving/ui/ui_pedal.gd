## Multi-touch sliding pedal (accelerator or brake), drawn as a ridged metal plate.
## Progressive, like a real pedal: the value follows the finger's height on the pedal, from 0 at the
## bottom (lowest DEAD_BOTTOM share) to 1 in the top FULL_TOP share. Sliding the finger up presses
## harder, sliding it down eases off, lifting it releases (0). Each pedal follows its own finger.
## While held the plate turns partly transparent and a fill bar rises with the value (the bar
## eases towards the value so it moves smoothly; the input itself is immediate).
class_name UiPedal
extends UiElement

const DEAD_BOTTOM := 0.06 ## bottom share of the pedal that still gives 0
const FULL_TOP := 0.14 ## top share of the pedal that gives full travel
const HELD_ALPHA := 0.62 ## plate opacity while a finger is on it
const FILL_SPEED := 8.0 ## fill-bar easing (1/s)

var min_value := 0.0 ## value at the bottom of the pedal (0 = fully progressive)
var value := 0.0
var ridges := 6
var fill_color := Color(0.35, 0.85, 0.45)
var shown := 0.0 ## fill bar height 0..1 (eases towards value)


func _value_at(pos: Vector2) -> float:
	var t := 1.0 - clampf(pos.y / maxf(size.y, 1.0), 0.0, 1.0)
	var k := clampf((t - DEAD_BOTTOM) / (1.0 - DEAD_BOTTOM - FULL_TOP), 0.0, 1.0)
	return lerpf(min_value, 1.0, k)


func _set_value(v: float) -> void:
	if not is_equal_approx(v, value):
		value = v
		queue_redraw()


func _down(pos: Vector2) -> void:
	_set_value(_value_at(pos))
	modulate.a = HELD_ALPHA
	pressed.emit()


func _move(pos: Vector2) -> void:
	_set_value(_value_at(pos))


func _up(_pos: Vector2) -> void:
	_set_value(0.0)
	modulate.a = 1.0
	released.emit()


func _process(delta: float) -> void:
	if not is_equal_approx(shown, value):
		shown = move_toward(shown, value, maxf(absf(value - shown), 0.02) * FILL_SPEED * delta)
		if absf(shown - value) < 0.002:
			shown = value
		queue_redraw()


var _g := UiGeom.new()
var _key := ""


func _draw() -> void:
	var key := "%s|%.2f|%.3f" % [size, value, shown]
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
	# progress: a bar up the inner edge rising with the pedal travel, and a level line across
	if shown > 0.002:
		var bw := maxf(4.0, w * 0.09)
		var bx := w - sk * 0.5 - bw - 3.0
		var top := h - (h - 6.0) * shown
		g.rrect(Rect2(bx, 3.0 + sink.y, bw, h - 6.0), bw * 0.5, Color(0, 0, 0, 0.45))
		g.rrect(Rect2(bx, top + sink.y, bw, h - 3.0 - top), bw * 0.5, fill_color)
		var lx := sk * (1.0 - (top / h))
		g.line(Vector2(lx + 2.0, top + sink.y), Vector2(bx - 2.0, top + sink.y), 2.0, Color(fill_color, 0.8))
