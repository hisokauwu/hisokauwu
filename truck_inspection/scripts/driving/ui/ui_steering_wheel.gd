## On-screen steering wheel. Put a finger on it and turn it like a real wheel (the angle follows
## the finger around the centre). ±`max_turn_deg` of wheel rotation is full lock; it springs back to
## centre on release. Clockwise (right) gives a negative value (vehicle convention: + = left).
## `sensitivity` (0.5..1.5, settings) changes how far the wheel turns for full input – full lock is
## at max_turn_deg / sensitivity – never the truck's road-wheel angle. The drawn wheel always shows
## the rotation that gives the current value, and springs back in the same time at any sensitivity.
class_name UiSteeringWheel
extends UiElement

var max_turn_deg := 270.0 ## full lock (was 450°: on a phone a normal thumb turn gave only 20–40 % input)
var return_speed_deg := 432.0 ## spring-back, = 1.6 of full input per second (as with 450° / 720°/s)
var rotation_deg := 0.0 ## + = clockwise on screen
var value := 0.0 ## -1..1, + = left
var sensitivity := 1.0 ## steering responsiveness: 1.5 = full lock with 2/3 of the turn
var _last_angle := 0.0


func _angle(pos: Vector2) -> float:
	return rad_to_deg((pos - size * 0.5).angle())


func _down(pos: Vector2) -> void:
	_last_angle = _angle(pos)


func _move(pos: Vector2) -> void:
	if (pos - size * 0.5).length() < size.x * 0.08:
		return # too close to the centre: the angle is unstable
	var a := _angle(pos)
	var lock := lock_deg()
	rotation_deg = clampf(rotation_deg + wrapf(a - _last_angle, -180.0, 180.0), -lock, lock)
	_last_angle = a
	_update_value()


## Wheel rotation (degrees) that gives full input at the current sensitivity.
func lock_deg() -> float:
	return max_turn_deg / clampf(sensitivity, 0.25, 4.0)


func _update_value() -> void:
	value = -rotation_deg / lock_deg()
	queue_redraw()


## New sensitivity (VehicleInput eases it, so the input changes smoothly): the drawn wheel keeps
## its rotation – where the finger holds it – and the input follows the new ratio.
func set_sensitivity(s: float) -> void:
	if is_equal_approx(s, sensitivity):
		return
	sensitivity = s
	rotation_deg = clampf(rotation_deg, -lock_deg(), lock_deg())
	_update_value()


## Turn the drawn wheel from outside (arrow buttons / keyboard) while no finger holds it.
func show_value(v: float) -> void:
	if is_held():
		return
	_external = absf(v) > 0.001
	if _external and absf(-v * lock_deg() - rotation_deg) > 0.5:
		rotation_deg = -v * lock_deg()
		_update_value()


var _external := false ## true while the arrows / keyboard turn the drawn wheel


func _process(delta: float) -> void:
	if not is_held() and not _external and rotation_deg != 0.0:
		rotation_deg = move_toward(rotation_deg, 0.0, return_speed_deg * delta * lock_deg() / max_turn_deg)
		_update_value()


func _has_point(point: Vector2) -> bool:
	return (point - size * 0.5).length() <= minf(size.x, size.y) * 0.5


var _g := UiGeom.new()
var _key := Vector2.ZERO


func _draw() -> void:
	if size != _key:
		_key = size
		_build()
	draw_set_transform(size * 0.5, deg_to_rad(rotation_deg))
	_g.submit(self)
	draw_set_transform(Vector2.ZERO)


## Wheel geometry around (0, 0); rotated at draw time, so turning costs no rebuild.
func _build() -> void:
	var g := _g
	g.clear()
	var r := minf(size.x, size.y) * 0.5
	g.circle(Vector2.ZERO, r * 0.99, Color(0, 0, 0, 0.35), 4.0)
	g.ring(Vector2.ZERO, r * 0.84, r * 0.25, UiTheme.RIM_DARK)
	g.ring(Vector2.ZERO, r * 0.84, r * 0.2, Color(0.07, 0.07, 0.075))
	g.ring(Vector2.ZERO, r * 0.965, 1.5, UiTheme.RIM)
	g.ring(Vector2.ZERO, r * 0.715, 1.5, UiTheme.RIM)
	g.arc(Vector2.ZERO, r * 0.86, PI * 1.15, PI * 1.85, r * 0.05, Color(1, 1, 1, 0.12))
	for a in [PI * 1.04, -PI * 0.04, PI * 0.5]:
		var d := Vector2.RIGHT.rotated(a)
		var n := d.orthogonal()
		var w0 := r * 0.17
		var w1 := r * 0.1
		var pts := PackedVector2Array([d * r * 0.25 + n * w0, d * r * 0.74 + n * w1, d * r * 0.74 - n * w1, d * r * 0.25 - n * w0])
		g.convex(pts, UiTheme.RIM_DARK)
		g.line(pts[0], pts[1], 1.5, UiTheme.RIM)
	var hub := Rect2(-r * 0.32, -r * 0.3, r * 0.64, r * 0.58)
	g.rrect(hub, r * 0.1, UiTheme.RIM)
	g.rrect(hub.grow(-2.0), r * 0.1 - 2.0, Color(0.11, 0.11, 0.12))
	UiIcons.draw(g, "truck_wheel", Vector2.ZERO, r * 0.34, UiTheme.SILVER)
	g.line(Vector2(0, -r * 0.96), Vector2(0, -r * 0.72), 3.0, UiTheme.WHITE)
