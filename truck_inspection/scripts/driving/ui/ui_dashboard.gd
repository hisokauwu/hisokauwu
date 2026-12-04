## Instrument cluster: rev counter (×100 rpm), speedometer (km/h), speed and gear readout, turn
## signal lamps, a lamp/info strip with ◀ ▶ page arrows, and a fuel gauge (display only).
## Drawn in a 510 × 122 design space and scaled to the element's size.
## Cost: the static face (dials, ticks, numbers) is drawn only when resized; needles, readouts and
## lamps are a child canvas item redrawn at most 15 times a second.
## Only the page arrows take touches; the rest of the cluster lets touches through to the camera.
class_name UiDashboard
extends UiElement

signal page_changed(page: int)

const DESIGN := Vector2(510, 122)
const RPM_C := Vector2(58, 64)
const SPD_C := Vector2(452, 64)
const GAUGE_R := 54.0
const A0 := PI * 0.75 ## dial start (bottom left)
const SWEEP := PI * 1.5
const PAGE_L := Rect2(104, 12, 34, 36)
const PAGE_R := Rect2(372, 12, 34, 36)
const PAGES := 3
const REFRESH := 1.0 / 15.0
const ICON_LAMPS := ["headlight", "seatbelt", "park", "hazard", "wrench", "cruise"]

## Live values, written by DrivingControls.
var rpm := 0.0
var rpm_max := 3000.0
var rpm_red := 2100.0
var kmh := 0.0
var gear_text := "N"
var turn_left := false ## lamp lit (already blinking)
var turn_right := false
var lamps := {} ## name -> Color (alpha 0 = off)
var info_text := ""
var trip_text := ""
var fuel := 0.72 ## display only
var page := 0

var _live: Control
var _accum := 0.0


func _ready() -> void:
	super()
	_live = Control.new()
	_live.name = "Live"
	_live.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_live.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_live.draw.connect(_draw_live)
	add_child(_live)


func _process(delta: float) -> void:
	_accum += delta
	if _accum >= REFRESH:
		_accum = 0.0
		_live.queue_redraw()


func _k() -> float:
	return minf(size.x / DESIGN.x, size.y / DESIGN.y)


func _origin() -> Vector2:
	return (size - DESIGN * _k()) * 0.5


func _to_design(pos: Vector2) -> Vector2:
	return (pos - _origin()) / _k()


func page_arrow_center(right: bool) -> Vector2:
	return _origin() + (PAGE_R if right else PAGE_L).get_center() * _k()


func _has_point(point: Vector2) -> bool:
	var d := _to_design(point)
	return PAGE_L.grow(4.0).has_point(d) or PAGE_R.grow(4.0).has_point(d)


func _down(pos: Vector2) -> void:
	var d := _to_design(pos)
	var step := 1 if PAGE_R.grow(4.0).has_point(d) else (-1 if PAGE_L.grow(4.0).has_point(d) else 0)
	if step != 0:
		page = posmod(page + step, PAGES)
		page_changed.emit(page)
		_live.queue_redraw()
	pressed.emit()


func _up(_pos: Vector2) -> void:
	released.emit()


static func _dial_dir(frac: float) -> Vector2:
	return Vector2.RIGHT.rotated(A0 + SWEEP * clampf(frac, 0.0, 1.0))


var _g_static := UiGeom.new()
var _g_live := UiGeom.new()
var _static_key := Vector2.ZERO


func _draw() -> void:
	if _static_key != size:
		_static_key = size
		_build_static()
	draw_set_transform(_origin(), 0.0, Vector2.ONE * _k())
	_g_static.submit(self)
	draw_set_transform(Vector2.ZERO)


## Face, dial ticks and numbers in design space – rebuilt only on resize.
func _build_static() -> void:
	var g := _g_static
	g.clear()
	# centre body
	var body := Rect2(92, 4, 326, 114)
	g.rrect(Rect2(body.position + Vector2(0, 3), body.size), 30.0, Color(0, 0, 0, 0.5), 4.0)
	g.rrect(body, 30.0, UiTheme.RIM)
	g.rrect(body.grow(-2.0), 28.0, UiTheme.BLACK)
	# strip frame
	g.rrect(Rect2(142, 12, 226, 36), 10.0, UiTheme.RIM_DARK)
	g.rrect(Rect2(144, 14, 222, 32), 8.0, Color(0.12, 0.12, 0.13))
	UiIcons.draw(g, "tri_left", PAGE_L.get_center(), 18.0, UiTheme.WHITE)
	UiIcons.draw(g, "tri_right", PAGE_R.get_center(), 18.0, UiTheme.WHITE)
	# gear box frame + separator + fuel symbol
	g.rrect(Rect2(306, 56, 50, 34), 6.0, UiTheme.RIM_DARK)
	g.rrect(Rect2(308, 58, 46, 30), 5.0, Color(0.14, 0.14, 0.15))
	g.rect(Rect2(150, 96, 210, 1), Color(1, 1, 1, 0.18), 0.5)
	UiIcons.draw(g, "fuel", Vector2(160, 107), 14.0, UiTheme.SILVER)
	_dial(g, RPM_C, rpm_max / 100.0, 5.0, 1.0, rpm_red / 100.0, "RPM", "x100")
	_dial(g, SPD_C, 120.0, 20.0, 5.0, -1.0, "km/h", "")


func _dial(g: UiGeom, c: Vector2, vmax: float, major: float, minor: float, red_from: float, label: String, sub: String) -> void:
	g.circle(c, GAUGE_R + 2.0, Color(0, 0, 0, 0.55), 4.0)
	g.circle(c, GAUGE_R, UiTheme.RIM)
	g.circle(c, GAUGE_R - 3.0, UiTheme.RIM_DARK)
	g.circle(c, GAUGE_R - 4.5, Color(0.045, 0.046, 0.05))
	var ro := GAUGE_R - 8.0
	if red_from > 0.0:
		g.arc(c, ro - 2.5, A0 + SWEEP * red_from / vmax, A0 + SWEEP, 5.0, UiTheme.LAMP_RED)
	var f := UiTheme.font()
	for i in roundi(vmax / minor) + 1:
		var v := i * minor
		var d := _dial_dir(v / vmax)
		var is_major := is_zero_approx(fmod(v, major))
		var tl := 9.0 if is_major else 4.5
		g.line(c + d * ro, c + d * (ro - tl), 2.0 if is_major else 1.0, UiTheme.WHITE if is_major else UiTheme.SILVER)
		if is_major:
			var t := "%d" % roundi(v)
			var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			g.text(t, c + d * (ro - 19.0) + Vector2(-tw * 0.5, 4.0), 11, UiTheme.WHITE)
	g.text_centered(label, c + Vector2(0, 24), 10, UiTheme.SILVER)
	if sub != "":
		g.text_centered(sub, c + Vector2(0, 35), 9, UiTheme.SILVER)


## Needles, readouts and lamps – rebuilt at most 15 times a second.
func _draw_live() -> void:
	var g := _g_live
	g.clear()
	var f := UiTheme.font()
	for n in [[RPM_C, rpm / rpm_max], [SPD_C, absf(kmh) / 120.0]]:
		var c: Vector2 = n[0]
		var d := _dial_dir(n[1])
		g.line(c - d * 8.0, c + d * (GAUGE_R - 12.0), 2.5, UiTheme.WHITE)
		g.circle(c, 6.0, UiTheme.RIM)
		g.circle(c, 3.5, UiTheme.RIM_DARK)
	var sp := "%d" % roundi(absf(kmh))
	var sw := f.get_string_size(sp, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
	g.text(sp, Vector2(252.0 - sw, 86), 34, UiTheme.WHITE)
	g.text("km/h", Vector2(257, 86), 13, UiTheme.SILVER)
	g.text_centered(gear_text, Vector2(331, 73), 20, UiTheme.WHITE)
	var unlit := Color(0.2, 0.21, 0.22)
	UiIcons.draw(g, "arrow_left", Vector2(126, 72), 22.0, UiTheme.LAMP_GREEN if turn_left else unlit)
	UiIcons.draw(g, "arrow_right", Vector2(384, 72), 22.0, UiTheme.LAMP_GREEN if turn_right else unlit)
	for i in 8:
		g.rect(Rect2(176 + i * 22, 102, 18, 10), Color(0.4, 0.82, 0.3) if float(i) < fuel * 8.0 else Color(0.22, 0.22, 0.23), 0.5)
	match page:
		0:
			# lay the lamps out to fit the strip (152..360)
			var widths := []
			var total := 0.0
			for nme in lamps:
				var w := 16.0 if nme in ICON_LAMPS else f.get_string_size(I18n.t(nme), HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
				widths.append(w)
				total += w
			var gap := clampf((206.0 - total) / maxf(lamps.size() - 1, 1), 2.0, 10.0)
			var x := 256.0 - (total + gap * (lamps.size() - 1)) * 0.5
			var i := 0
			for nme in lamps:
				var col: Color = lamps[nme]
				var c2 := col if col.a > 0.0 else Color(0.32, 0.33, 0.35)
				if nme in ICON_LAMPS:
					UiIcons.draw(g, nme, Vector2(x + 8.0, 30), 16.0, c2)
				else:
					g.text(nme, Vector2(x, 34), 10, c2)
				x += widths[i] + gap
				i += 1
		1:
			g.text_centered(info_text, Vector2(255, 30), 13, UiTheme.WHITE)
		2:
			g.text_centered(trip_text, Vector2(255, 30), 13, UiTheme.WHITE)
	_live.draw_set_transform(_origin(), 0.0, Vector2.ONE * _k())
	g.submit(_live)
	_live.draw_set_transform(Vector2.ZERO)
