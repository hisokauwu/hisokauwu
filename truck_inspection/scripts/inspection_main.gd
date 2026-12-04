## Inspection scene controller: camera views, UI, and an automated test mode.
##
## Automated test (used to produce docs/screenshots):
##   godot --path . -- --autotest --shots=<absolute dir>
extends Node3D

const TITLE := "GENERIC TRACTOR UNIT - INSPECTION  (not an authentic Scania S 770)"
const CREDIT := "Model: \"Tractor Unit\" by vinish.dev (vinish.dev/free-3d-models) - CC BY 4.0"

const TRUCK_CENTER := Vector3(0.0, 1.7, -0.45)

@onready var truck: TruckInspector = $Truck
@onready var rig: OrbitCamera = $CameraRig
@onready var audio: AudioBank = $AudioBank
@onready var ui_layer: CanvasLayer = $UI

var _views := {}
var _view_order: Array[String] = []
var _stats_label: Label
var _info_text: RichTextLabel
var _mat_option: OptionButton
var _engine_label: Label
var _steer_value: Label
var _steer_slider: HSlider
var _spin_slider: HSlider
var _mode_buttons: Array[Button] = []
var _ui_root: Control


func _ready() -> void:
	($KeyLight as DirectionalLight3D).rotation_degrees = Vector3(-52.0, 38.0, 0.0)
	($FillLight as DirectionalLight3D).rotation_degrees = Vector3(-25.0, -145.0, 0.0)
	var turntable_mat := StandardMaterial3D.new()
	turntable_mat.albedo_color = Color(0.29, 0.3, 0.32)
	turntable_mat.roughness = 0.7
	($Turntable as MeshInstance3D).material_override = turntable_mat
	I18n.setup() # language chosen in the driving menu (Latin American Spanish by default)
	_define_views()
	_build_ui()
	set_view("3/4 front", true)
	truck.materials_changed.connect(_refresh_material_info)
	audio.engine_state_changed.connect(func(s: String) -> void: _engine_label.text = I18n.t("Engine: %s") % I18n.t(s))
	if "--autotest" in OS.get_cmdline_user_args():
		_autotest.call_deferred()
	elif "--inputtest" in OS.get_cmdline_user_args():
		_inputtest.call_deferred()


# ---------------------------------------------------------------- views

func _define_views() -> void:
	var w1 := truck.node_global_position("Wheel_1_Left")
	var w2 := truck.node_global_position("Wheel_2_Left")
	var sw := truck.node_global_position("Steering_Wheel")
	# [target, yaw, pitch, distance, min_d, max_d, min_pitch, max_pitch]
	_add_view("3/4 front", [TRUCK_CENTER, 0.72, 0.2, 10.5, 3.0, 22.0, -0.05, 1.45])
	_add_view("Front", [TRUCK_CENTER, 0.0, 0.08, 9.5, 3.0, 22.0, -0.05, 1.45])
	_add_view("Left side", [TRUCK_CENTER, PI / 2.0, 0.06, 10.5, 3.0, 22.0, -0.05, 1.45])
	_add_view("Right side", [TRUCK_CENTER, -PI / 2.0, 0.06, 10.5, 3.0, 22.0, -0.05, 1.45])
	_add_view("Rear", [TRUCK_CENTER, PI, 0.14, 10.5, 3.0, 22.0, -0.05, 1.45])
	_add_view("Top", [TRUCK_CENTER, 0.3, 1.42, 13.0, 3.0, 22.0, -0.05, 1.45])
	# Driver's eye: behind the steering wheel (x = +0.66 -> left-hand-drive cab), looking forward (+Z).
	# Seat (measured from the GLB): backrest z 0.8-1.1 up to y 2.57, cushion top y 1.83 at z 1.1-1.5.
	_add_view("Cabin (driver)", [Vector3(0.62, 2.5, 1.12), PI, 0.42, 0.06, 0.03, 0.4, -1.2, 1.2])
	_add_view("Steering wheel", [sw, PI + 0.25, 0.75, 0.6, 0.3, 0.75, 0.2, 1.2])
	_add_view("Front wheel", [w1, PI / 2.0 + 0.35, 0.12, 2.5, 1.0, 7.0, -0.05, 1.3])
	_add_view("Rear wheels", [w2, PI / 2.0 - 0.35, 0.12, 2.8, 1.0, 7.0, -0.05, 1.3])


func _add_view(view_name: String, v: Array) -> void:
	_views[view_name] = v
	_view_order.append(view_name)


func set_view(view_name: String, instant := false) -> void:
	var v: Array = _views[view_name]
	rig.set_view(v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], instant)


## Frames the surfaces of a material without putting the camera inside the truck:
## cab-interior parts are seen from a free point inside the cab, everything else from outside
## the truck's bounding box, looking from the side the part is on.
func focus_material(mat_name: String) -> void:
	var box := truck.material_aabb(mat_name)
	var c := box.get_center()
	var cab := AABB(Vector3(-1.1, 1.2, 0.25), Vector3(2.2, 2.3, 1.85))
	if cab.grow(0.12).encloses(box):
		var eye := Vector3(clampf(c.x * 0.5, -0.6, 0.6), 2.45, 1.0) if c.z > 1.4 else Vector3(0.0, 2.6, 1.9)
		var off := eye - c
		rig.set_view(c, atan2(off.x, off.z), asin(clampf(off.y / off.length(), -1.0, 1.0)), off.length(),
			0.2, off.length() * 1.5, -1.2, 1.4)
		return
	var dir := Vector3(c.x, 0.0, c.z - TRUCK_CENTER.z)
	var pitch := 0.25
	if absf(c.x) < 0.5: # on the centre line: look from the front, or from above/behind for parts behind the cab
		dir = Vector3(0.35, 0.0, 1.0) if c.z > 0.3 else Vector3(0.35, 0.0, -1.0)
		pitch = 0.25 if c.z > 0.3 else 0.6
	dir = dir.normalized()
	var d := clampf(box.size.length() * 1.1, 1.2, 14.0)
	var truck_box := AABB(Vector3(-1.7, -0.1, -3.6), Vector3(3.4, 3.9, 6.3))
	var view_dir := Vector3(dir.x * cos(pitch), sin(pitch), dir.z * cos(pitch))
	while truck_box.has_point(c + view_dir * d) and d < 14.0:
		d += 0.25
	d += 0.6
	rig.set_view(c, atan2(dir.x, dir.z), pitch, d, 0.3, 22.0, -0.6, 1.45)


# ---------------------------------------------------------------- UI

func _build_ui() -> void:
	_ui_root = Control.new()
	_ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(_ui_root)

	var title := Label.new()
	title.text = TITLE
	title.add_theme_font_size_override("font_size", 18)
	title.position = Vector2(16, 10)
	_ui_root.add_child(title)

	# left: camera views
	var left := _panel(Vector2(12, 44), Vector2(180, 0))
	var lv := VBoxContainer.new()
	left.add_child(lv)
	lv.add_child(_header("Camera views"))
	for view_name in _view_order:
		var b := _button(view_name)
		b.pressed.connect(set_view.bind(view_name))
		lv.add_child(b)
	var zoom_row := HBoxContainer.new()
	var zin := _button("Zoom +")
	zin.pressed.connect(rig.zoom.bind(0.8))
	var zout := _button("Zoom -")
	zout.pressed.connect(rig.zoom.bind(1.25))
	zoom_row.add_child(zin)
	zoom_row.add_child(zout)
	lv.add_child(zoom_row)

	# right: tabs
	var right := _panel(Vector2(0, 44), Vector2(400, 0))
	right.anchor_left = 1.0
	right.anchor_right = 1.0
	right.offset_left = -412.0
	right.offset_right = -12.0
	right.offset_top = 44.0
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var tabs := TabContainer.new()
	tabs.custom_minimum_size = Vector2(390, 500)
	right.add_child(tabs)
	tabs.add_child(_materials_tab())
	tabs.add_child(_wheels_tab())
	tabs.add_child(_audio_tab())
	tabs.add_child(_info_tab())

	_stats_label = Label.new()
	_stats_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_stats_label.position = Vector2(16, -56)
	_stats_label.add_theme_font_size_override("font_size", 14)
	_ui_root.add_child(_stats_label)

	var credit := Label.new()
	credit.text = CREDIT
	credit.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	credit.position = Vector2(16, -28)
	credit.add_theme_font_size_override("font_size", 13)
	credit.modulate = Color(1, 1, 1, 0.8)
	_ui_root.add_child(credit)

	var hide := _button("Hide UI")
	hide.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hide.position = Vector2(-120, -56)
	hide.toggle_mode = true
	hide.toggled.connect(func(on: bool) -> void:
		left.visible = not on
		right.visible = not on
		hide.text = "Show UI" if on else "Hide UI")
	_ui_root.add_child(hide)

	# Driving phase: open the driving scene (scenes/driving.tscn).
	var drive := _button("Drive")
	drive.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	drive.position = Vector2(-240, -56)
	drive.custom_minimum_size = Vector2(110, 40)
	drive.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/driving.tscn"))
	_ui_root.add_child(drive)


func _materials_tab() -> Control:
	var v := VBoxContainer.new()
	v.name = "Materials"
	var row := HBoxContainer.new()
	var group := ButtonGroup.new()
	for i in 2:
		var b := _button(["Original (GLB)", "Enhanced PBR"][i])
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == int(truck.material_mode)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(truck.set_material_mode.bind(i))
		row.add_child(b)
		_mode_buttons.append(b)
	v.add_child(row)
	v.add_child(_header(I18n.t("Inspect material (%d)") % truck.catalog.size()))
	_mat_option = OptionButton.new()
	_mat_option.custom_minimum_size.y = 44
	_mat_option.add_item("- none -")
	for n in truck.material_names():
		_mat_option.add_item("%s  [%s]" % [n, MaterialLibrary.new().category_of(n)])
		_mat_option.set_item_metadata(_mat_option.item_count - 1, n)
	_mat_option.item_selected.connect(_on_material_selected)
	v.add_child(_mat_option)
	var nav := HBoxContainer.new()
	var prev := _button("< Prev")
	prev.pressed.connect(func() -> void: _step_material(-1))
	var nxt := _button("Next >")
	nxt.pressed.connect(func() -> void: _step_material(1))
	var focus := _button("Focus camera")
	focus.pressed.connect(func() -> void:
		if truck.highlighted != "":
			focus_material(truck.highlighted))
	for b in [prev, nxt, focus]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nav.add_child(b)
	v.add_child(nav)
	_info_text = RichTextLabel.new()
	_info_text.bbcode_enabled = true
	_info_text.fit_content = true
	_info_text.custom_minimum_size = Vector2(370, 220)
	_info_text.add_theme_font_size_override("normal_font_size", 14)
	_info_text.add_theme_font_size_override("bold_font_size", 15)
	v.add_child(_info_text)
	_refresh_material_info()
	return v


func _wheels_tab() -> Control:
	var v := VBoxContainer.new()
	v.name = "Wheels"
	v.add_child(_header("Steering (front axle + steering wheel)"))
	_steer_value = Label.new()
	v.add_child(_steer_value)
	_steer_slider = HSlider.new()
	_steer_slider.min_value = -truck.steer_max_deg
	_steer_slider.max_value = truck.steer_max_deg
	_steer_slider.step = 0.5
	_steer_slider.custom_minimum_size.y = 40
	_steer_slider.value_changed.connect(_on_steer)
	v.add_child(_steer_slider)
	var c := _button("Centre steering")
	c.pressed.connect(func() -> void: _steer_slider.value = 0.0)
	v.add_child(c)
	v.add_child(_header("Wheel rotation preview"))
	var spin_label := Label.new()
	spin_label.text = I18n.t("Rolling speed: %d km/h") % 0
	v.add_child(spin_label)
	_spin_slider = HSlider.new()
	_spin_slider.min_value = -10
	_spin_slider.max_value = 30
	_spin_slider.step = 1
	_spin_slider.custom_minimum_size.y = 40
	_spin_slider.value_changed.connect(func(kmh: float) -> void:
		truck.set_spin_speed(kmh)
		spin_label.text = I18n.t("Rolling speed: %d km/h") % kmh)
	v.add_child(_spin_slider)
	var go := HBoxContainer.new()
	for item in [["Front wheel", "Front wheel"], ["Rear wheels", "Rear wheels"], ["Steering wheel", "Steering wheel"]]:
		var b := _button(item[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(set_view.bind(item[1]))
		go.add_child(b)
	v.add_child(go)
	var note := Label.new()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD
	note.custom_minimum_size.x = 360
	note.text = I18n.t("Visual preview only (no vehicle physics). Steering ratio %.0f:1. Wheel nodes from the GLB: Wheel_1_Left/Right (front, single), Wheel_2_Left/Right (rear, dual). Radius %.2f m.") % [TruckInspector.STEERING_RATIO, TruckInspector.WHEEL_RADIUS]
	v.add_child(note)
	_on_steer(0.0)
	return v


func _audio_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Audio"
	scroll.custom_minimum_size = Vector2(380, 480)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	var warn := Label.new()
	warn.autowrap_mode = TextServer.AUTOWRAP_WORD
	warn.custom_minimum_size.x = 360
	warn.text = "Generic truck/diesel recordings - NOT authentic Scania S 770 V8 audio."
	warn.modulate = Color(1, 0.85, 0.5)
	v.add_child(warn)
	v.add_child(_header("Engine"))
	_engine_label = Label.new()
	_engine_label.text = I18n.t("Engine: %s") % I18n.t("off")
	v.add_child(_engine_label)
	var er := HBoxContainer.new()
	for item in [["Start", audio.engine_start], ["Stop", audio.engine_stop], ["Rev", audio.engine_rev]]:
		var b := _button(item[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(item[1])
		er.add_child(b)
	v.add_child(er)
	var loop_opt := OptionButton.new()
	loop_opt.custom_minimum_size.y = 40
	for key in audio.keys_in("engine"):
		if audio.is_loop(key):
			loop_opt.add_item(I18n.t("Loop: %s") % audio.label(key))
			loop_opt.set_item_metadata(loop_opt.item_count - 1, key)
	loop_opt.item_selected.connect(func(i: int) -> void: audio.set_engine_loop(loop_opt.get_item_metadata(i)))
	v.add_child(loop_opt)
	for cat in ["engine", "turbo", "brakes", "horn", "environment", "effects"]:
		v.add_child(_header(I18n.t(cat.capitalize() + (" (individual clips)" if cat == "engine" else ""))))
		for key in audio.keys_in(cat):
			var b := _button(("[loop] " if audio.is_loop(key) else "") + audio.label(key))
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.clip_text = true
			b.custom_minimum_size.x = 360
			b.pressed.connect(audio.play.bind(key))
			v.add_child(b)
	var stop := _button("Stop all audio")
	stop.pressed.connect(audio.stop_all)
	v.add_child(stop)
	return scroll


func _info_tab() -> Control:
	var v := VBoxContainer.new()
	v.name = "Info"
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.custom_minimum_size = Vector2(370, 420)
	t.add_theme_font_size_override("normal_font_size", 14)
	t.text = "\n".join(PackedStringArray([
		I18n.t("[b]Model[/b]: tractor-unit.glb (original, unmodified)"),
		I18n.t("Generic tractor unit. Not a Scania S 770: no Scania branding or licence."),
		"Nodes: Body, Steering_Wheel, Wheel_1_Left/Right, Wheel_2_Left/Right",
		"Triangles: %d   Surfaces: %d   Materials: %d" % [truck.total_triangles(), truck.surface_count(), truck.catalog.size()],
		"Scale: metres (glTF). Size approx. 3.1 x 3.7 x 6.0 m. Faces +Z.",
		"",
		I18n.t("[b]Credits / licences[/b]"),
		CREDIT,
		"Textures: Metal055A, Metal059A, Fabric049 (ambientCG naming; licence file not supplied), rubber tread block pattern (source unknown).",
		"Audio: see docs/ASSET_INVENTORY.md - most clips have no licence information.",
		"",
		I18n.t("[b]Controls[/b]"),
		I18n.t("Drag: orbit.  Pinch / wheel: zoom.  Two-finger / right-drag: pan."),
	]))
	v.add_child(t)
	return v


func _panel(pos: Vector2, min_size: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.position = pos
	p.custom_minimum_size = min_size
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.11, 0.78)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", sb)
	_ui_root.add_child(p)
	return p


func _header(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	l.modulate = Color(0.65, 0.8, 1.0)
	return l


func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 40)
	b.focus_mode = Control.FOCUS_NONE
	return b


func _on_material_selected(idx: int) -> void:
	var mat_name: String = "" if idx == 0 else str(_mat_option.get_item_metadata(idx))
	truck.set_highlight(mat_name)


func _step_material(d: int) -> void:
	var n := _mat_option.item_count
	var i := wrapi(_mat_option.selected + d, 1, n)
	_mat_option.select(i)
	_on_material_selected(i)


func _refresh_material_info() -> void:
	if _info_text == null:
		return
	if truck.highlighted == "":
		var counts := {}
		for n in truck.catalog:
			var c := MaterialLibrary.new().category_of(n)
			counts[c] = counts.get(c, 0) + 1
		var parts := PackedStringArray()
		for c in counts:
			parts.append("%s %d" % [c, counts[c]])
		_info_text.text = I18n.t("Mode: [b]%s[/b]\nPick a material to highlight its surfaces (orange pulse) and read its properties.\nCategories: %s") % [
			I18n.t("Original GLB materials" if truck.material_mode == TruckInspector.MaterialMode.ORIGINAL else "Enhanced PBR set"), ", ".join(parts)]
	else:
		_info_text.text = truck.describe(truck.highlighted)


func _on_steer(deg: float) -> void:
	truck.set_steer(deg)
	_steer_value.text = I18n.t("Road wheels: %+.1f deg   Steering wheel: %+.0f deg") % [deg, deg * TruckInspector.STEERING_RATIO]


func _process(_delta: float) -> void:
	if _stats_label:
		_stats_label.text = I18n.t("FPS %d   draw calls %d   primitives %d   video mem %.0f MB") % [
			Engine.get_frames_per_second(),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0]


# ---------------------------------------------------------------- automated test

func _autotest() -> void:
	var shots_dir := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots_dir = a.substr(8)
	print("AUTOTEST: model triangles=%d surfaces=%d materials=%d" % [truck.total_triangles(), truck.surface_count(), truck.catalog.size()])
	print("AUTOTEST: materials without UV0: ", ", ".join(PackedStringArray(truck.material_names().filter(func(n): return not truck.catalog[n]["has_uv"]))))
	print("AUTOTEST: audio loop check\n" + audio.loop_report())
	await _frames(20)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--near="):
			rig.camera.near = float(a.substr(7))
		if a == "--original":
			truck.set_material_mode(TruckInspector.MaterialMode.ORIGINAL)
		if a == "--noshadow":
			($KeyLight as DirectionalLight3D).shadow_enabled = false
		if a == "--nomsaa":
			get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			var target_name := a.substr(7)
			if _views.has(target_name):
				set_view(target_name, true)
			else: # a material name: frame it like the "Focus camera" button
				truck.set_highlight(target_name)
				focus_material(target_name)
				rig.set_view(rig._goal_target, rig._goal_yaw, rig._goal_pitch, rig._goal_distance, 0.3, 22.0, -0.6, 1.45, true)
				print("AUTOTEST: camera at ", rig.camera.global_position, " target ", rig.target)
			var t0 := Time.get_ticks_msec()
			await _shot(shots_dir, "only")
			print("AUTOTEST: --only view took %d ms for 12 frames" % (Time.get_ticks_msec() - t0))
			get_tree().quit()
			return
	var n := 0
	for view_name in _view_order:
		set_view(view_name, true)
		n += 1
		await _shot(shots_dir, "%02d_view_%s" % [n, view_name.to_lower().replace(" ", "_").replace("/", "-").replace("(", "").replace(")", "")])
	# original vs enhanced
	set_view("3/4 front", true)
	truck.set_material_mode(TruckInspector.MaterialMode.ORIGINAL)
	await _shot(shots_dir, "20_materials_original")
	truck.set_material_mode(TruckInspector.MaterialMode.ENHANCED)
	await _shot(shots_dir, "21_materials_enhanced")
	# grille close-up (back-face culling of the alpha-scissor grille must not remove visible faces)
	var g := truck.material_aabb("Mesh")
	rig.set_view(g.get_center(), 0.25, 0.12, 2.2, 0.3, 22.0, -0.6, 1.45, true)
	truck.set_material_mode(TruckInspector.MaterialMode.ORIGINAL)
	await _shot(shots_dir, "22_grille_original")
	truck.set_material_mode(TruckInspector.MaterialMode.ENHANCED)
	await _shot(shots_dir, "23_grille_enhanced")
	# material inspection examples
	var k := 0
	for mat_name in ["Glass", "Seat_Insert", "Alu", "Tread_Drive", "Chrome"]:
		k += 1
		var idx := truck.material_names().find(mat_name) + 1
		_mat_option.select(idx)
		_on_material_selected(idx)
		focus_material(mat_name)
		rig.set_view(rig._goal_target, rig._goal_yaw, rig._goal_pitch, rig._goal_distance, 0.3, 22.0, -0.6, 1.45, true)
		print("AUTOTEST: describe ", mat_name, "\n", truck.describe(mat_name))
		await _shot(shots_dir, "3%d_inspect_%s" % [k, mat_name.to_lower()])
	_mat_option.select(0)
	_on_material_selected(0)
	# steering + wheel
	_steer_slider.value = 30.0
	set_view("Front wheel", true)
	await _shot(shots_dir, "40_steer_front_wheel")
	set_view("Steering wheel", true)
	await _shot(shots_dir, "41_steer_steering_wheel")
	set_view("Front", true)
	rig.set_view(Vector3(0.0, 0.9, 0.95), 0.0, 0.35, 5.0, 3.0, 22.0, -0.05, 1.45, true)
	await _shot(shots_dir, "42_steer_front_axle")
	_steer_slider.value = 0.0
	# interior with enhanced glass
	set_view("Cabin (driver)", true)
	await _shot(shots_dir, "43_cabin_enhanced")
	# audio state machine
	audio.engine_start()
	print("AUTOTEST: engine state after start(): ", audio.engine_state)
	await get_tree().create_timer(4.6).timeout
	print("AUTOTEST: engine state 4.6 s later: ", audio.engine_state, " loop playing=", audio.players[audio.engine_loop_key].playing)
	audio.engine_stop()
	await get_tree().create_timer(3.3).timeout
	print("AUTOTEST: engine state after stop: ", audio.engine_state)
	_ui_root.visible = false
	set_view("3/4 front", true)
	await _shot(shots_dir, "50_clean_3-4_front")
	set_view("Cabin (driver)", true)
	await _shot(shots_dir, "51_clean_cabin")
	_ui_root.visible = true
	print("AUTOTEST: renderer=", RenderingServer.get_current_rendering_method(), " adapter=", RenderingServer.get_video_adapter_name())
	print("AUTOTEST: DONE")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(dir: String, shot_name: String) -> void:
	await _frames(12)
	print("AUTOTEST: %-28s draw_calls=%d primitives=%d" % [shot_name,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	if dir != "":
		var img := get_viewport().get_texture().get_image()
		img.save_png(dir.path_join(shot_name + ".png"))


# ---------------------------------------------------------------- input test
## Sends real input events through the viewport (GUI first, then the camera's _unhandled_input).
##   godot --path . -- --inputtest
func _inputtest() -> void:
	await _frames(10)
	var fails := 0
	var centre := Vector2(640, 400) # 3D area, between the two panels
	# 1. mouse drag orbits
	var y0 := rig._goal_yaw
	_send_mouse_button(centre, MOUSE_BUTTON_LEFT, true)
	var mm := InputEventMouseMotion.new()
	mm.position = centre + Vector2(100, 0)
	mm.relative = Vector2(100, 0)
	mm.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(mm)
	_send_mouse_button(centre + Vector2(100, 0), MOUSE_BUTTON_LEFT, false)
	await _frames(3)
	fails += _check("mouse drag orbits", is_equal_approx(rig._goal_yaw, y0 - 100 * rig.drag_sensitivity), "yaw %.3f -> %.3f" % [y0, rig._goal_yaw])
	# 2. mouse wheel zooms
	var d0 := rig._goal_distance
	_send_mouse_button(centre, MOUSE_BUTTON_WHEEL_UP, true)
	_send_mouse_button(centre, MOUSE_BUTTON_WHEEL_UP, false)
	await _frames(3)
	fails += _check("mouse wheel zooms in", is_equal_approx(rig._goal_distance, d0 * 0.9), "dist %.2f -> %.2f" % [d0, rig._goal_distance])
	# 3. one-finger drag orbits once (emulated mouse events must not double it)
	var p0 := rig._goal_pitch
	y0 = rig._goal_yaw
	_send_touch(0, centre, true)
	_send_drag(0, centre + Vector2(40, 30), Vector2(40, 30))
	_send_touch(0, centre + Vector2(40, 30), false)
	await _frames(3)
	var ok3 := is_equal_approx(rig._goal_yaw, y0 - 40 * rig.drag_sensitivity) and is_equal_approx(rig._goal_pitch, clampf(p0 + 30 * rig.drag_sensitivity, rig.min_pitch, rig.max_pitch))
	fails += _check("touch drag orbits (no double input)", ok3, "yaw %.3f -> %.3f, pitch %.3f -> %.3f" % [y0, rig._goal_yaw, p0, rig._goal_pitch])
	# 4. pinch zooms
	d0 = rig._goal_distance
	var a := centre - Vector2(100, 0)
	var b := centre + Vector2(100, 0)
	_send_touch(0, a, true)
	_send_touch(1, b, true)
	_send_drag(1, b + Vector2(100, 0), Vector2(100, 0)) # fingers 200 px -> 300 px apart
	_send_touch(1, b + Vector2(100, 0), false)
	_send_touch(0, a, false)
	await _frames(3)
	var expect := clampf(d0 * 200.0 / 300.0, rig.min_distance, rig.max_distance)
	fails += _check("pinch zooms in", absf(rig._goal_distance - expect) < 0.01, "dist %.2f -> %.2f (expected %.2f)" % [d0, rig._goal_distance, expect])
	# 5. clicking a UI button changes the view and does not orbit the camera
	var front_btn: Button = null
	for n in _ui_root.find_children("*", "Button", true, false):
		if (n as Button).text == "Front":
			front_btn = n
	var c := front_btn.get_global_rect().get_center()
	_send_mouse_button(c, MOUSE_BUTTON_LEFT, true)
	_send_mouse_button(c, MOUSE_BUTTON_LEFT, false)
	await _frames(3)
	fails += _check("click 'Front' button sets the view", absf(wrapf(rig._goal_yaw, -PI, PI)) < 0.001 and absf(rig._goal_pitch - 0.08) < 0.001, "yaw %.3f pitch %.3f" % [rig._goal_yaw, rig._goal_pitch])
	# 6. wheel-spin slider rolls all four wheels
	var w1 := truck.find_child("Wheel_1_Left", true, false) as Node3D
	var w2 := truck.find_child("Wheel_2_Right", true, false) as Node3D
	var b1 := w1.transform.basis
	var b2 := w2.transform.basis
	_spin_slider.value = 20.0
	await get_tree().create_timer(0.5).timeout
	var rolled := not w1.transform.basis.is_equal_approx(b1) and not w2.transform.basis.is_equal_approx(b2)
	fails += _check("spin slider rolls the wheels", rolled and truck.spin_speed_kmh == 20.0, "speed %.0f km/h" % truck.spin_speed_kmh)
	_spin_slider.value = 0.0
	print("INPUTTEST: %s (%d failed)" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(1 if fails else 0)


func _check(label: String, ok: bool, detail: String) -> int:
	print("INPUTTEST: %s  %s  [%s]" % ["OK  " if ok else "FAIL", label, detail])
	return 0 if ok else 1


func _send_mouse_button(pos: Vector2, button: MouseButton, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = pos
	e.global_position = pos
	e.button_index = button
	e.pressed = pressed
	Input.parse_input_event(e)


func _send_touch(index: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	Input.parse_input_event(e)


func _send_drag(index: int, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	e.relative = rel
	Input.parse_input_event(e)
