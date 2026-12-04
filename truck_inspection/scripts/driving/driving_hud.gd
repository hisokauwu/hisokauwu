## Driving HUD (top centre): speed, gear, rpm bar, transmission mode, warning lamps, camera name,
## short messages. Drawn in one _draw call and refreshed at 10 Hz to keep the UI cheap on mobile.
class_name DrivingHud
extends Control

var truck: TruckVehicle
var camera: DrivingCamera
var show_fps := true

var _accum := 1.0
var _message := ""
var _message_time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -230.0
	offset_right = 230.0
	offset_top = 12.0
	offset_bottom = 150.0


func flash(text: String) -> void:
	_message = text
	_message_time = 2.5
	queue_redraw()


func _process(delta: float) -> void:
	_accum += delta
	if _message_time > 0.0:
		_message_time -= delta
		if _message_time <= 0.0:
			queue_redraw()
	if _accum >= 0.1:
		_accum = 0.0
		queue_redraw()


func _draw() -> void:
	if truck == null:
		return
	var d := truck.drivetrain
	var font := ThemeDB.fallback_font
	var w := size.x
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.07, 0.09, 0.62)
	bg.set_corner_radius_all(12)
	draw_style_box(bg, Rect2(0, 0, w, 104))
	# speed
	var kmh := absf(truck.speed_kmh())
	var sp := "%d" % roundi(kmh)
	draw_string(font, Vector2(20, 62), sp, HORIZONTAL_ALIGNMENT_LEFT, -1, 52, Color.WHITE)
	draw_string(font, Vector2(20 + font.get_string_size(sp, HORIZONTAL_ALIGNMENT_LEFT, -1, 52).x + 6, 62), "km/h",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.7))
	# gear + mode
	var gl := d.gear_label()
	var gs := font.get_string_size(gl, HORIZONTAL_ALIGNMENT_LEFT, -1, 46)
	draw_string(font, Vector2(w - 24 - gs.x, 58), gl, HORIZONTAL_ALIGNMENT_LEFT, -1, 46, Color(1.0, 0.75, 0.3))
	var mode := ("MANUAL" if d.manual else "AUTO") if d.selector == "D" else d.selector
	draw_string(font, Vector2(w - 24 - gs.x - 90, 30), mode, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.75))
	# rpm bar
	var c := truck.config
	var frac := clampf(d.rpm / (c.max_rpm + 200.0), 0.0, 1.0)
	var bar := Rect2(20, 74, w - 40, 12)
	draw_rect(bar, Color(1, 1, 1, 0.15))
	var col := Color(0.3, 0.8, 0.4) if d.rpm < c.auto_up_rpm_full else Color(0.95, 0.45, 0.15)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)), col)
	var green_lo := 1000.0 / (c.max_rpm + 200.0)
	var green_hi := 1500.0 / (c.max_rpm + 200.0)
	draw_line(Vector2(bar.position.x + bar.size.x * green_lo, 88), Vector2(bar.position.x + bar.size.x * green_hi, 88), Color(0.3, 0.8, 0.4, 0.8), 2.0)
	draw_string(font, Vector2(20, 101), "%d rpm" % roundi(d.rpm), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.65))
	# lamps
	var lamps: Array[String] = []
	if truck.handbrake or d.selector == "P":
		lamps.append("PARK")
	if d.engine_state == TruckDrivetrain.EngineState.OFF:
		lamps.append("ENGINE OFF")
	elif d.engine_state == TruckDrivetrain.EngineState.CRANKING:
		lamps.append("STARTING")
	if truck.abs_active():
		lamps.append("ABS")
	if truck.asr_active:
		lamps.append("ASR")
	if d.limiter_active:
		lamps.append("LIMIT %d" % roundi(c.speed_limit_kmh))
	var x := w - 24.0
	for l in lamps:
		var ls := font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
		x -= ls.x + 14.0
		var lc := Color(0.95, 0.3, 0.2) if l == "PARK" or l == "ENGINE OFF" else Color(0.95, 0.7, 0.2)
		draw_string(font, Vector2(x, 101), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, lc)
	# second line: camera, fps, message
	var info := camera.mode_name() + " view"
	if show_fps:
		info += "   %d FPS" % Engine.get_frames_per_second()
	draw_string(font, Vector2(8, 124), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.7))
	if _message_time > 0.0:
		var ms := font.get_string_size(_message, HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
		draw_string(font, Vector2((w - ms.x) * 0.5, 146), _message, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 0.85, 0.4))
