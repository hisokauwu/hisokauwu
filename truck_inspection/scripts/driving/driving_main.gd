## Driving scene controller. Truck model: "Scania Truck+Interior" by jsa201077 (Sketchfab, CC BY 4.0,
## with the driver's cab); backups: "Scania S730 2-Axle 2016" by Asadawut.Kaewma (Sketchfab, CC BY
## 4.0) and the generic tractor unit (vinish.dev, CC BY 4.0). See docs/CREDITS.md.
## Generic truck sounds – not authentic Scania audio.
##
## Frame rate: capped at 30 FPS while driving (steady pacing, less heat on the phone); the menu
## switches to 60. Physics runs at 60 Hz with interpolation either way.
## Pause / menu: the whole scene is paused (vehicle physics, audio, input) while the menu, a
## confirmation or the layout editor is open. Android back button / Esc opens and closes the menu.
##
## Automated physics test (headless, fast):
##   godot --headless --path . --fixed-fps 60 res://scenes/driving.tscn -- --drivetest
## Rendering / touch test (needs a display):
##   godot --path . --fixed-fps 30 res://scenes/driving.tscn -- --viewtest --shots=<absolute dir>
extends Node3D

const CREDIT := "Model: \"Tractor Unit\" by vinish.dev (vinish.dev/free-3d-models) - CC BY 4.0"
const CREDIT_SCANIA := "Model: \"Scania S730 2-Axle 2016\" by Asadawut.Kaewma (Sketchfab) - CC BY 4.0"
const CREDIT_INTERIOR := "Model: \"Scania Truck+Interior\" by jsa201077 (Sketchfab) - CC BY 4.0"
const CREDIT_MERCEDES := "Model: \"Mercedes Truck\" (3dexport) - cab interior: \"Scania Truck+Interior\" by jsa201077 (Sketchfab) - CC BY 4.0"
const INSPECTION_SCENE := "res://scenes/inspection.tscn"
const DEFAULT_FPS_CAP := 30

@onready var truck: TruckVehicle = $Truck
@onready var camera: DrivingCamera = $Camera3D
@onready var ui_layer: CanvasLayer = $UI

var controls: DrivingControls
var message_label: Label
var menu: UiMenu
## Items a world adds to the pause menu (before "reset"): [id, label]; it handles them itself
## through menu.chosen (the open map's teleport and routes map).
var extra_menu_items: Array = []
var input: VehicleInput
var sound: EngineAudio
var lights: TruckLights
var assists := DriverAssists.new()
var screenshot_dir := "" ## "" = Pictures/TruckDrive if writable, else user://screenshots
var last_screenshot := ""
var _spawn := Transform3D()
var _message_time := 0.0
var _menu_title := "PAUSED"
var _prev_max_fps := 0
var auto_res: AutoResolution
var _prev_quit_on_back := true


func _enter_tree() -> void:
	# Physics interpolation smooths the 60 Hz physics at any frame rate. It must be on before the
	# children are built, and is turned off again on exit (the inspection scene does not use it).
	get_tree().physics_interpolation = true
	_prev_max_fps = Engine.max_fps
	_prev_quit_on_back = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false
	# the FPS limit of the graphics settings (30 by default; saved, 9 Dec 2026)
	GraphicsSettings.setup()
	if "--fixed-fps" not in OS.get_cmdline_args():
		Engine.max_fps = GraphicsSettings.target_fps()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back.call_deferred()


func _ready() -> void:
	reset_physics_interpolation()
	($Sun as DirectionalLight3D).rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	_spawn = truck.global_transform
	if truck.model and truck.model.has_cabin_eye: # driver's eye of the cab model (seat + sitting height)
		camera.cabin_eye = truck.model.cabin_eye
		camera.cabin_pitch = truck.model.cabin_pitch
	I18n.setup() # saved language, Latin American Spanish by default
	# levels of detail for the truck's heaviest meshes (the wheels: 146 000 triangles, drawn for
	# the picture and the shadow; same model, simpler triangle lists when small on screen)
	var tl := TruckLods.apply(truck)
	TruckPbr.apply(truck) # glossy paint, real chrome, clear glass (9 Dec 2026)
	print("DRIVING: truck LODs on %d meshes (%d triangles)" % [tl[0], tl[1]])
	# graphics settings (9 Dec 2026): saved choices on this viewport; the world adds its own part
	GraphicsSettings.register(get_viewport())
	auto_res = AutoResolution.new()
	auto_res.name = "AutoResolution"
	add_child(auto_res)
	_build_ui()
	flash("Press ENGINE START/STOP, select D, then press the accelerator")
	var args := OS.get_cmdline_user_args()
	if "--drivetest" in args:
		var tester := DriveTest.new()
		add_child(tester)
		tester.run.call_deferred(self)
	elif "--viewtest" in args:
		var vt := DriveViewTest.new()
		add_child(vt)
		vt.run.call_deferred(self)
	elif "--pittest" in args: # (phase E) the workshop's inspection pit prototype
		var pt := PitTest.new()
		add_child(pt)
		pt.run.call_deferred(self)
	elif "--physftest" in args or "--physfmeasure" in args: # (phase F) vehicle dynamics
		var pf := PhysicsFTest.new()
		add_child(pf)
		pf.run.call_deferred(self)


func _exit_tree() -> void:
	GraphicsSettings.release(get_viewport())
	get_tree().paused = false
	get_tree().physics_interpolation = false
	get_tree().quit_on_go_back = _prev_quit_on_back
	Engine.max_fps = _prev_max_fps


func _build_ui() -> void:
	ui_layer.process_mode = Node.PROCESS_MODE_ALWAYS # menus and the layout editor work while paused
	lights = TruckLights.new()
	lights.name = "Lights"
	truck.add_child(lights)
	lights.setup(truck)
	TruckPbr.lamps(lights) # HDR-bright lamps: what the bloom picks up (9 Dec 2026)
	if truck.model is MercedesModel:
		(truck.model as MercedesModel).fit_lights(lights) # the lamps onto the Mercedes' own lamps
	controls = DrivingControls.new()
	controls.name = "Controls"
	ui_layer.add_child(controls)
	message_label = Label.new()
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	message_label.offset_left = -360.0
	message_label.offset_right = 360.0
	message_label.offset_top = 92.0
	message_label.offset_bottom = 122.0
	message_label.add_theme_font_size_override("font_size", 18)
	message_label.add_theme_color_override("font_color", UiTheme.WHITE)
	message_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	message_label.add_theme_constant_override("outline_size", 6)
	message_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(message_label)
	var credit := Label.new()
	credit.name = "Credit"
	credit.text = CREDIT
	if truck.model and truck.model.model == "scania_s730":
		credit.text = CREDIT_SCANIA
	elif truck.model and truck.model.model == "scania_interior":
		credit.text = CREDIT_INTERIOR
	elif truck.model and truck.model.model == MercedesModel.MODEL_NAME:
		credit.text = CREDIT_MERCEDES
	credit.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	credit.offset_left = -280.0
	credit.offset_right = 280.0
	credit.offset_top = -24.0
	credit.offset_bottom = -6.0
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	credit.add_theme_font_size_override("font_size", 12)
	credit.modulate = Color(1, 1, 1, 0.75)
	credit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(credit)
	menu = UiMenu.new()
	menu.name = "Menu"
	ui_layer.add_child(menu)
	menu.chosen.connect(_on_menu)
	menu.slider_changed.connect(_on_menu_slider)
	input = VehicleInput.new()
	input.name = "VehicleInput"
	add_child(input)
	input.setup(truck, camera, controls, lights, assists)
	input.message.connect(flash)
	input.ui_action.connect(_on_ui_action)
	controls.truck = truck
	controls.lights = lights
	controls.assists = assists
	controls.camera = camera
	controls.vinput = input
	sound = EngineAudio.new()
	sound.name = "EngineAudio"
	add_child(sound)
	sound.setup(truck, camera)
	input.horn.connect(sound.horn)


func _process(delta: float) -> void:
	# Mercedes: the parts behind the cab are not drawn while the camera is in the cab (none can be seen)
	if truck.model is MercedesModel:
		var mm := truck.model as MercedesModel
		var in_cab := camera.mode == DrivingCamera.Mode.CABIN
		if in_cab != mm.cab_view:
			mm.set_cab_view(in_cab)
	if _message_time > 0.0:
		_message_time -= delta
		if _message_time <= 0.0:
			message_label.text = ""


func flash(text: String) -> void:
	message_label.text = I18n.t(text)
	_message_time = 2.5


# ------------------------------------------------------------------ pause, menu, reset, screenshot

func set_paused(on: bool) -> void:
	if on:
		controls.cancel_all_input()
		sound.horn(false)
	get_tree().paused = on


func open_menu(title := "PAUSED") -> void:
	set_paused(true)
	_menu_title = title
	menu.open(title, [
		["resume", "RESUME"],
		["layout", "EDIT CONTROL LAYOUT"],
		["controls", "CONTROLS…"],
		["graphics", "GRAPHICS…"],
		["fps", I18n.t("FRAME CAP: %d FPS") % GraphicsSettings.target_fps()],
		["language", I18n.t("LANGUAGE: %s") % I18n.SHORT_NAMES[I18n.current()]],
	] + extra_menu_items + [
		["reset", "RESET TRUCK…"],
		["inspect", "BACK TO INSPECTION"],
	])


## Language choice: one button per language (the current one lit), saved when chosen.
func open_language_menu() -> void:
	set_paused(true)
	var items := []
	for code in I18n.LANGUAGES:
		items.append(["lang_" + code, I18n.MENU_NAMES[code]])
	items.append(["back", "BACK"])
	menu.open("LANGUAGE", items)
	for code in I18n.LANGUAGES:
		menu.item_button("lang_" + code).set_lit(code == I18n.current())


## Controls settings: steering mode A (wheel) or B (◀ ▶ arrows) and the steering sensitivity
## (50–150 %, a slider). Both are saved with the control layout's preferences.
func open_controls_menu() -> void:
	set_paused(true)
	menu.open("CONTROLS", [
		["steer_wheel", "STEERING: WHEEL"],
		["steer_buttons", "STEERING: ◀ ▶ ARROWS"],
		["steer_sens", "STEERING SENSITIVITY: %d %%", {"slider": true, "min": DrivingControls.SENS_MIN,
			"max": DrivingControls.SENS_MAX, "step": DrivingControls.SENS_STEP, "value": controls.steer_sensitivity}],
		["back", "BACK"],
	])
	_light_steer_mode()


## Graphics settings (9 Dec 2026): three presets, then one button per setting; a tap moves to the
## next value and takes effect at once (saved). The preset the values match is lit; after a
## preset every setting can still be changed one by one.
func open_graphics_menu() -> void:
	set_paused(true)
	var items := [
		["gfx_preset_performance", "PRESET: PERFORMANCE"],
		["gfx_preset_balanced", "PRESET: BALANCED"],
		["gfx_preset_quality", "PRESET: QUALITY"],
	]
	for k in GraphicsSettings.KEYS:
		# (10 Dec 2026) shadows (always LOW) and tree density (always MEDIUM) are not offered
		if k not in GraphicsSettings.IMAGE_KEYS and k not in GraphicsSettings.HIDDEN_KEYS:
			items.append(["gfx_" + k, GraphicsSettings.label(k)])
	items.append(["image_filters", "IMAGE FILTERS…"])
	items.append(["back", "BACK"])
	menu.open("GRAPHICS", items)
	_refresh_graphics_menu()


## Image filters (9 Dec 2026): the three looks (ORIGINAL / REALISTIC / CINEMATIC), then the
## tonemapper, colour grading, LUT, bloom, vignette and the anisotropic filter one by one (saved,
## at once). BACK returns to the graphics menu.
func open_image_menu() -> void:
	set_paused(true)
	var items := [
		["gfx_look_original", "LOOK: ORIGINAL"],
		["gfx_look_realistic", "LOOK: REALISTIC"],
		["gfx_look_cinematic", "LOOK: CINEMATIC"],
	]
	for k in GraphicsSettings.IMAGE_KEYS:
		items.append(["gfx_" + k, GraphicsSettings.label(k)])
	items.append(["gfx_aniso", GraphicsSettings.label("aniso")])
	items.append(["graphics", "BACK"])
	menu.open("IMAGE FILTERS", items)
	_refresh_graphics_menu()


func _refresh_graphics_menu() -> void:
	var pr := GraphicsSettings.current_preset()
	for p in GraphicsSettings.PRESETS:
		var b := menu.item_button("gfx_preset_" + p)
		if b:
			b.set_lit(p == pr)
	var lk := GraphicsSettings.current_look()
	for l in GraphicsSettings.LOOKS:
		var b := menu.item_button("gfx_look_" + l)
		if b:
			b.set_lit(l == lk)
	for k in GraphicsSettings.KEYS:
		var b := menu.item_button("gfx_" + k)
		if b:
			b.set_text(GraphicsSettings.label(k))


func _light_steer_mode() -> void:
	menu.item_button("steer_wheel").set_lit(controls.steer_mode == "wheel")
	menu.item_button("steer_buttons").set_lit(controls.steer_mode == "buttons")


func _on_menu_slider(item: String, v: float) -> void:
	if item == "steer_sens":
		controls.set_steer_sensitivity(v)


func open_reset_confirm() -> void:
	set_paused(true)
	menu.open("RESET TRUCK?", [["reset_yes", "RESET TRUCK"], ["resume", "CANCEL"]],
		"The truck goes back to the start, upright, parking brake on.")


func close_menu() -> void:
	menu.hide()
	set_paused(false)


func _on_ui_action(a: String) -> void:
	match a:
		"pause":
			open_menu("PAUSED")
		"menu":
			open_menu("MENU")
		"truck_reset":
			open_reset_confirm()
		"photo":
			take_screenshot()
		"layout_saved", "layout_cancelled":
			set_paused(false)
			flash("Control layout saved" if a == "layout_saved" else "Layout changes discarded")


func _on_menu(item: String) -> void:
	match item:
		"resume":
			close_menu()
		"layout":
			menu.hide()
			controls.start_editing() # stays paused until Save / Cancel
		"fps":
			input.do_action("fps")
			var b := menu.item_button("fps")
			if b:
				b.set_text(I18n.t("FRAME CAP: %d FPS") % GraphicsSettings.target_fps())
		"graphics":
			open_graphics_menu()
		"image_filters":
			open_image_menu()
		_ when item.begins_with("gfx_look_"):
			GraphicsSettings.apply_look(item.substr(9))
			_refresh_graphics_menu()
		_ when item.begins_with("gfx_preset_"):
			GraphicsSettings.apply_preset(item.substr(11))
			_refresh_graphics_menu()
		_ when item.begins_with("gfx_"):
			var k := item.substr(4)
			GraphicsSettings.cycle(k)
			if k == "fps":
				Engine.max_fps = GraphicsSettings.target_fps() # (also under --fixed-fps: the player's choice)
			_refresh_graphics_menu()
		"language":
			open_language_menu()
		"controls":
			open_controls_menu()
		"steer_wheel", "steer_buttons":
			controls.set_steer_mode("buttons" if item == "steer_buttons" else "wheel")
			_light_steer_mode()
		"back":
			open_menu(_menu_title)
		"reset":
			open_reset_confirm()
		"reset_yes":
			reset_truck()
			close_menu()
			flash("Truck reset")
		_ when item.begins_with("lang_"):
			I18n.set_language(item.substr(5))
			open_menu(_menu_title)
			flash(I18n.t("Language: %s") % I18n.language_name())
		"inspect":
			get_tree().paused = false
			get_tree().change_scene_to_file.call_deferred(INSPECTION_SCENE)


## Android back / Esc: layout editor -> cancel; menu -> resume; driving -> pause menu.
func _back() -> void:
	if controls.editing:
		controls.editor._on_tool("cancel")
	elif menu.visible:
		close_menu()
	else:
		open_menu("PAUSED")


func reset_truck() -> void:
	truck.place(_spawn)
	truck.handbrake = true
	truck.drivetrain.set_selector("N", 0.0)
	assists.reset()
	lights.all_off()
	truck.reset_physics_interpolation()
	camera.reset_physics_interpolation()


func take_screenshot() -> void:
	controls.visible = false
	message_label.visible = false
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	controls.visible = true
	message_label.visible = true
	var dir := screenshot_dir
	if dir == "":
		dir = OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join("TruckDrive")
		if DirAccess.make_dir_recursive_absolute(dir) != OK:
			dir = "user://screenshots"
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("truck_%s.png" % Time.get_datetime_string_from_system().replace(":", "-"))
	var err := img.save_png(path)
	if err != OK and not dir.begins_with("user://"):
		DirAccess.make_dir_recursive_absolute("user://screenshots")
		path = "user://screenshots".path_join(path.get_file())
		err = img.save_png(path)
	last_screenshot = path if err == OK else ""
	flash(I18n.t("Screenshot saved: %s") % ProjectSettings.globalize_path(path) if err == OK else I18n.t("Screenshot failed (error %d)") % err)
