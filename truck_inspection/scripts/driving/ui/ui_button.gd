## Icon or text button with a silver bezel: rounded rectangle or circle. Optional toggle, "lit"
## state set from outside (selected / active function), a status LED and a "pending" (greyed) look
## for functions that are not available yet.
class_name UiButton
extends UiElement

signal toggled(on: bool)

enum Shape { RECT, CIRCLE }

var icon := ""
var text := ""
var text_size := 0 ## 0 = automatic
var shape := Shape.RECT
var toggle := false
var on := false
var lit := false
var led := Color(0, 0, 0, 0) ## LED above the label (engine running, cruise set …); alpha 0 = no LED
var pending := false
var is_down := false


func _ready() -> void:
	super()
	release_on_exit = true


func set_on(v: bool) -> void:
	if on != v:
		on = v
		queue_redraw()


func set_lit(v: bool) -> void:
	if lit != v:
		lit = v
		queue_redraw()


func set_led(c: Color) -> void:
	if led != c:
		led = c
		queue_redraw()


func set_icon(n: String) -> void:
	if icon != n:
		icon = n
		queue_redraw()


func set_text(t: String) -> void:
	if text != t:
		text = t
		queue_redraw()


func _down(_pos: Vector2) -> void:
	is_down = true
	if toggle:
		on = not on
		toggled.emit(on)
	pressed.emit()
	queue_redraw()


func _up(_pos: Vector2) -> void:
	is_down = false
	released.emit()
	queue_redraw()


func _has_point(point: Vector2) -> bool:
	if shape == Shape.CIRCLE:
		return (point - size * 0.5).length() <= minf(size.x, size.y) * 0.5 + 4.0
	return Rect2(Vector2.ZERO, size).grow(4.0).has_point(point)


var _g := UiGeom.new()
var _key := ""


func _draw() -> void:
	var state := 2 if is_down else (1 if (on or lit) else 0)
	var key := "%s|%d|%s|%s|%s|%s|%d|%d|%s" % [size, state, icon, text, led, pending, shape, text_size, I18n.current()]
	if key != _key:
		_key = key
		_build(state)
	_g.submit(self)


func _build(state: int) -> void:
	var g := _g
	g.clear()
	var s := minf(size.x, size.y)
	if shape == Shape.CIRCLE:
		UiTheme.round_button(g, size * 0.5, s * 0.5, state)
	else:
		UiTheme.rect_button(g, Rect2(Vector2.ZERO, size), state)
	var col := UiTheme.WHITE if (on or lit or is_down) else UiTheme.SILVER
	if pending:
		col = UiTheme.DIM
	var c := size * 0.5
	if led.a > 0.0:
		var lw := s * 0.22
		var ly := size.y * 0.5 - s * 0.32
		g.line(Vector2(c.x - lw * 0.5, ly), Vector2(c.x + lw * 0.5, ly), maxf(2.0, s * 0.06), led)
		c.y += s * 0.06
	if icon != "":
		UiIcons.draw(g, icon, c, s * (0.6 if shape == Shape.RECT else 0.5), col)
	if text != "":
		var fs := text_size if text_size > 0 else int(s * (0.42 if text.length() <= 2 else 0.17))
		g.text_centered(text, c, fs, col)
	if pending:
		g.line(Vector2(s * 0.18, size.y - s * 0.18), Vector2(size.x - s * 0.18, s * 0.18), 2.0, Color(0.55, 0.56, 0.58, 0.6))
