## Driving scene controller. Generic tractor unit (vinish.dev, CC BY 4.0) – not an authentic
## Scania S 770; generic truck sounds – not authentic Scania audio.
##
## Automated physics test (headless, fast):
##   godot --headless --path . --fixed-fps 60 res://scenes/driving.tscn -- --drivetest
extends Node3D

const CREDIT := "Model: \"Tractor Unit\" by vinish.dev (vinish.dev/free-3d-models) - CC BY 4.0"
const INSPECTION_SCENE := "res://scenes/inspection.tscn"

@onready var truck: TruckVehicle = $Truck
@onready var camera: Camera3D = $Camera3D
@onready var ui_layer: CanvasLayer = $UI

var _ui_root: Control
var _stats: Label


func _enter_tree() -> void:
	# Physics interpolation smooths the 60 Hz physics at any frame rate. It must be on before the
	# children are built, and is turned off again on exit (the inspection scene does not use it).
	get_tree().physics_interpolation = true


func _ready() -> void:
	reset_physics_interpolation()
	($Sun as DirectionalLight3D).rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_build_ui()
	var args := OS.get_cmdline_user_args()
	if "--drivetest" in args:
		var tester := DriveTest.new()
		add_child(tester)
		tester.run.call_deferred(self)


func _exit_tree() -> void:
	get_tree().physics_interpolation = false


func _process(_delta: float) -> void:
	# Simple chase view (replaced by DrivingCamera in M4).
	var xf := truck.get_global_transform_interpolated()
	var back := -xf.basis.z
	back.y = 0.0
	back = back.normalized() if back.length() > 0.01 else Vector3.BACK
	camera.global_position = xf.origin + back * 12.0 + Vector3.UP * 4.5
	camera.look_at(xf.origin + Vector3.UP * 1.6)
	if _stats:
		_stats.text = "%d FPS   %.1f km/h" % [Engine.get_frames_per_second(), truck.speed_kmh()]


func _build_ui() -> void:
	_ui_root = Control.new()
	_ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(_ui_root)
	var credit := Label.new()
	credit.text = CREDIT
	credit.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	credit.position = Vector2(16, -28)
	credit.add_theme_font_size_override("font_size", 13)
	credit.modulate = Color(1, 1, 1, 0.8)
	_ui_root.add_child(credit)
	_stats = Label.new()
	_stats.position = Vector2(16, 10)
	_stats.add_theme_font_size_override("font_size", 16)
	_ui_root.add_child(_stats)
	var back := Button.new()
	back.text = "Inspection"
	back.focus_mode = Control.FOCUS_NONE
	back.custom_minimum_size = Vector2(130, 48)
	back.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	back.position = Vector2(-146, 10)
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(INSPECTION_SCENE))
	_ui_root.add_child(back)
