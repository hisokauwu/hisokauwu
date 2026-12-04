## Gear selector column: auto/manual switch on top, then P, R, N, D. One element in the layout;
## each cell is its own touch target. Emits `cell_pressed` with "mode", "P", "R", "N" or "D".
class_name UiGearSelector
extends UiElement

signal cell_pressed(cell: String)

const CELLS := ["mode", "P", "R", "N", "D"]

var selector := "N"
var manual := false
var _down_cell := -1


func set_state(p_selector: String, p_manual: bool) -> void:
	if p_selector != selector or p_manual != manual:
		selector = p_selector
		manual = p_manual
		queue_redraw()


func cell_rect(i: int) -> Rect2:
	var pad := size.x * 0.12
	var h := (size.y - pad * 2.0) / CELLS.size()
	return Rect2(pad, pad + h * i, size.x - pad * 2.0, h).grow(-size.x * 0.03)


func cell_center(cell: String) -> Vector2:
	return cell_rect(CELLS.find(cell)).get_center()


func _cell_at(pos: Vector2) -> int:
	var pad := size.x * 0.12
	var h := (size.y - pad * 2.0) / CELLS.size()
	return clampi(int((pos.y - pad) / h), 0, CELLS.size() - 1)


func _down(pos: Vector2) -> void:
	_down_cell = _cell_at(pos)
	cell_pressed.emit(CELLS[_down_cell])
	pressed.emit()
	queue_redraw()


func _up(_pos: Vector2) -> void:
	_down_cell = -1
	released.emit()
	queue_redraw()


var _g := UiGeom.new()
var _key := ""


func _draw() -> void:
	var key := "%s|%s|%s|%d" % [size, selector, manual, _down_cell]
	if key != _key:
		_key = key
		_build()
	_g.submit(self)


func _build() -> void:
	var g := _g
	g.clear()
	UiTheme.panel(g, Rect2(Vector2.ZERO, size))
	var fs := int(minf(size.x * 0.4, size.y * 0.12))
	for i in CELLS.size():
		var r := cell_rect(i)
		var cell: String = CELLS[i]
		var sel := (cell == selector) if i > 0 else manual
		var state := 2 if i == _down_cell else (1 if sel else 0)
		UiTheme.rect_button(g, r, state)
		if sel and i > 0:
			var rr := r.grow(-3.0)
			g.polyline(PackedVector2Array([rr.position, Vector2(rr.end.x, rr.position.y), rr.end, Vector2(rr.position.x, rr.end.y)]), 2.0, UiTheme.WHITE, true)
		var col := UiTheme.WHITE if sel or i == _down_cell else UiTheme.SILVER
		if i == 0:
			UiIcons.draw(g, "manual", r.get_center(), minf(r.size.x, r.size.y) * 0.62, col)
		else:
			g.text_centered(cell, r.get_center(), fs, col)
