## Soft light inside the truck cab (visual only). Without global illumination the cab interior gets
## nothing but the sky's ambient light: the dashboard, seats and doors render almost black, while a
## real cab is lit by the daylight coming through its large windows and bouncing inside. This light
## stands for that daylight: no shadows, it lights only the cab-interior render layer (the INT_*
## parts and the steering wheel, see TruckModel), and it follows the scene's sun, so it fades with
## the time of day and is off at night (the scene's lighting and weather are not changed).
class_name CabFillLight
extends OmniLight3D

const LAYER := 1 << 10 ## render layer 11: cab interior
## light energy per unit of sun energy (the sun is ~1.0-1.3 by day)
@export var sun_share := 0.55

var _sun: DirectionalLight3D


func _ready() -> void:
	light_cull_mask = LAYER
	shadow_enabled = false
	omni_range = 2.6
	omni_attenuation = 0.6
	light_color = Color(1.0, 0.96, 0.9)
	light_specular = 0.15
	light_energy = 0.0


func _process(_delta: float) -> void:
	if _sun == null or not is_instance_valid(_sun):
		_sun = _find_sun()
		if _sun == null:
			return
	light_energy = sun_share * (_sun.light_energy if _sun.visible else 0.0)


func _find_sun() -> DirectionalLight3D:
	var scene := get_tree().current_scene
	if scene == null:
		return null
	var best: DirectionalLight3D = null
	for n in scene.find_children("*", "DirectionalLight3D", true, false):
		var d := n as DirectionalLight3D
		if best == null or d.light_energy > best.light_energy:
			best = d
	return best
