## Small world overlay at the top centre (clear of the driving controls): clock and, on request,
## a performance readout measured on the device itself (FPS, frame time, draw calls, triangles,
## memory). Tap the readout to cycle: clock → clock + FPS → full readout. Tap the speed button to
## run the day cycle at x1, x20 or pause it.
class_name WorldHud
extends CanvasLayer

var tod: TimeOfDay
var info: Button
var speed_btn: Button
var mode := 1
var _t := 0.0
var _frames := 0
var _fps := 0.0
var _worst_ms := 0.0
var _worst_acc := 0.0


func setup(p_tod: TimeOfDay) -> void:
	tod = p_tod
	layer = 0 # below the driving UI (its menu covers this)
	var box := HBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	box.offset_left = -260.0
	box.offset_right = 260.0
	box.offset_top = 4.0
	box.offset_bottom = 34.0
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	info = _button()
	info.pressed.connect(func() -> void: mode = (mode + 1) % 3; _refresh())
	box.add_child(info)
	speed_btn = _button()
	speed_btn.pressed.connect(func() -> void: tod.cycle_speed(); _refresh())
	box.add_child(speed_btn)
	_refresh()


func _button() -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.flat = false
	b.add_theme_font_size_override("font_size", 14)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.45)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	for st: String in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	return b


func _process(delta: float) -> void:
	_frames += 1
	_t += delta
	_worst_acc = maxf(_worst_acc, delta * 1000.0)
	if _t >= 0.5:
		_fps = _frames / _t
		_worst_ms = _worst_acc
		_frames = 0
		_t = 0.0
		_worst_acc = 0.0
		_refresh()


func _refresh() -> void:
	if tod == null:
		return
	var txt := tod.clock_text()
	if mode >= 1:
		txt += "   %d FPS" % roundi(_fps)
	if mode >= 2:
		var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var mem := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
		var vmem := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
		txt += "  max %.0f ms  %d draws  %.0fk tris  RAM %.0f MB  VRAM %.0f MB" % [_worst_ms, draws, prims / 1000.0, mem, vmem]
	info.text = txt
	speed_btn.text = ["x1", "x20", "||"][tod.speed_index]
