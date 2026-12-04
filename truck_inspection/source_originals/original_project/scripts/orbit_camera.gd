extends Node3D

@export var target := Vector3(0.0, 1.65, 0.0)
@export var distance := 9.0
@export var min_distance := 4.0
@export var max_distance := 18.0
@export var drag_sensitivity := 0.008
@export var zoom_sensitivity := 0.8

var yaw := 0.65
var pitch := 0.22
var dragging := false
var last_pointer := Vector2.ZERO

@onready var camera: Camera3D = $Camera3D

func _ready() -> void:
    _update_camera()

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseButton:
        if event.button_index == MOUSE_BUTTON_LEFT:
            dragging = event.pressed
            last_pointer = event.position
        elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
            distance = max(min_distance, distance - zoom_sensitivity)
            _update_camera()
        elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            distance = min(max_distance, distance + zoom_sensitivity)
            _update_camera()
    elif event is InputEventMouseMotion and dragging:
        var delta := event.position - last_pointer
        last_pointer = event.position
        yaw -= delta.x * drag_sensitivity
        pitch = clamp(pitch - delta.y * drag_sensitivity, -0.15, 1.05)
        _update_camera()
    elif event is InputEventScreenTouch:
        dragging = event.pressed
        last_pointer = event.position
    elif event is InputEventScreenDrag:
        var delta := event.position - last_pointer
        last_pointer = event.position
        yaw -= delta.x * drag_sensitivity
        pitch = clamp(pitch - delta.y * drag_sensitivity, -0.15, 1.05)
        _update_camera()

func _update_camera() -> void:
    var offset := Vector3(
        sin(yaw) * cos(pitch),
        sin(pitch),
        cos(yaw) * cos(pitch)
    ) * distance
    camera.position = target + offset
    camera.look_at(target, Vector3.UP)
