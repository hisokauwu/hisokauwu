## Horizontal slider for the menus (multi-touch like every UiElement): a caption with the value on
## top, a track with a round knob below. Touch or drag anywhere on the track to set
## the value; it snaps to `step`. Emits value_changed while it moves.
class_name UiSlider
extends UiElement

signal value_changed(v: float)

var min_value := 0.0
var max_value := 1.0
var step := 0.05
var value := 0.0
var label := "" ## translated with I18n.t; "%d" in it is replaced by the value in percent
var text_size := 0


func set_value(v: float, emit := false) -> void:
	var nv := clampf(snappedf(v, step), min_value, max_value)
	if is_equal_approx(nv, value):
		return
	value = nv
	queue_redraw()
	if emit:
		value_changed.emit(value)


func track_rect() -> Rect2:
	var m := size.y * 0.3
	return Rect2(m, size.y * 0.7 - 3.0, size.x - m * 2.0, 6.0)


## Local x of the knob for value v.
func knob_x(v: float) -> float:
	var t := track_rect()
	return t.position.x + t.size.x * inverse_lerp(min_value, max_value, v)


func _value_at(pos: Vector2) -> float:
	var t := track_rect()
	return lerpf(min_value, max_value, clampf((pos.x - t.position.x) / maxf(t.size.x, 1.0), 0.0, 1.0))


func _down(pos: Vector2) -> void:
	set_value(_value_at(pos), true)
	pressed.emit()


func _move(pos: Vector2) -> void:
	set_value(_value_at(pos), true)


func _up(_pos: Vector2) -> void:
	queue_redraw()
	released.emit()


func caption() -> String:
	var t := I18n.t(label)
	return t % roundi(value * 100.0) if "%d" in t else t


var _g := UiGeom.new()


func _draw() -> void:
	var g := _g
	g.clear()
	var r := Rect2(Vector2.ZERO, size)
	UiTheme.rect_button(g, r, 2 if is_held() else 0)
	var fs := text_size if text_size > 0 else int(size.y * 0.25)
	g.text_centered(caption(), Vector2(size.x * 0.5, size.y * 0.3), fs, UiTheme.WHITE)
	var t := track_rect()
	g.rrect(t, 3.0, UiTheme.RIM_DARK)
	var kx := knob_x(value)
	g.rrect(Rect2(t.position, Vector2(kx - t.position.x, t.size.y)), 3.0, UiTheme.LAMP_GREEN)
	# 100 % mark
	if min_value < 1.0 and max_value > 1.0:
		var mx := knob_x(1.0)
		g.rect(Rect2(mx - 1.0, t.position.y - 6.0, 2.0, t.size.y + 12.0), UiTheme.SILVER)
	var kr := size.y * 0.17
	UiTheme.round_button(g, Vector2(kx, t.get_center().y), kr, 2 if is_held() else 1)
	g.submit(self)
