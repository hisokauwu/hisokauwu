## Driving scene controller. Generic tractor unit (vinish.dev, CC BY 4.0) – not an authentic
## Scania S 770; generic truck sounds – not authentic Scania audio.
##
## Frame rate: capped at 30 FPS while driving (steady pacing, less heat on the phone); the
## "30 FPS" button switches to 60. Physics runs at 60 Hz with interpolation either way.
## Android back button returns to the inspection scene.
##
## Automated physics test (headless, fast):
##   godot --headless --path . --fixed-fps 60 res://scenes/driving.tscn -- --drivetest
## Rendering / touch test (needs a display):
##   godot --path . --fixed-fps 30 res://scenes/driving.tscn -- --viewtest --shots=<absolute dir>
extends Node3D

const CREDIT := "Model: \"Tractor Unit\" by vinish.dev (vinish.dev/free-3d-models) - CC BY 4.0"
const INSPECTION_SCENE := "res://scenes/inspection.tscn"
const DEFAULT_FPS_CAP := 30

@onready var truck: TruckVehicle = $Truck
@onready var camera: DrivingCamera = $Camera3D
@onready var ui_layer: CanvasLayer = $UI

var touch: TouchControls
var hud: DrivingHud
var input: VehicleInput
var sound: EngineAudio
var _prev_max_fps := 0
var _prev_quit_on_back := true


func _enter_tree() -> void:
	# Physics interpolation smooths the 60 Hz physics at any frame rate. It must be on before the
	# children are built, and is turned off again on exit (the inspection scene does not use it).
	get_tree().physics_interpolation = true
	_prev_max_fps = Engine.max_fps
	_prev_quit_on_back = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false
	if "--fixed-fps" not in OS.get_cmdline_args():
		Engine.max_fps = DEFAULT_FPS_CAP


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		get_tree().change_scene_to_file.call_deferred(INSPECTION_SCENE)


func _ready() -> void:
	reset_physics_interpolation()
	($Sun as DirectionalLight3D).rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	_build_ui()
	hud.flash("Press ENGINE, select D, then GAS")
	var args := OS.get_cmdline_user_args()
	if "--drivetest" in args:
		var tester := DriveTest.new()
		add_child(tester)
		tester.run.call_deferred(self)
	elif "--viewtest" in args:
		var vt := DriveViewTest.new()
		add_child(vt)
		vt.run.call_deferred(self)


func _exit_tree() -> void:
	get_tree().physics_interpolation = false
	get_tree().quit_on_go_back = _prev_quit_on_back
	Engine.max_fps = _prev_max_fps


func _build_ui() -> void:
	touch = TouchControls.new()
	touch.name = "TouchControls"
	ui_layer.add_child(touch)
	hud = DrivingHud.new()
	hud.name = "Hud"
	hud.truck = truck
	hud.camera = camera
	ui_layer.add_child(hud)
	var credit := Label.new()
	credit.text = CREDIT
	credit.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	credit.offset_left = -280.0
	credit.offset_right = 280.0
	credit.offset_top = -30.0
	credit.offset_bottom = -8.0
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	credit.add_theme_font_size_override("font_size", 13)
	credit.modulate = Color(1, 1, 1, 0.8)
	credit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(credit)
	input = VehicleInput.new()
	input.name = "VehicleInput"
	add_child(input)
	input.setup(truck, camera, touch)
	input.message.connect(hud.flash)
	input.exit_requested.connect(func() -> void: get_tree().change_scene_to_file(INSPECTION_SCENE))
	sound = EngineAudio.new()
	sound.name = "EngineAudio"
	add_child(sound)
	sound.setup(truck, camera)
	input.horn.connect(sound.horn)
