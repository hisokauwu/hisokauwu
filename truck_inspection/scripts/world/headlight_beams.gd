## Low and high beams for the open map (Phase F correction round, night visibility).
## The truck's light script (truck_lights.gd, untouched) makes two shadowless SpotLight3D and
## switches them on and off; this node only shapes them, at runtime: a low beam that lights the road
## well ahead without reaching far, and a high beam that reaches about twice as far, narrower and
## aimed level. The change between them eases over a fraction of a second. It also drives the
## retroreflective glow of the road markings (road.gdshader: `retro`, `retro_range`) and a dim cabin
## light, both only at night with the headlights on. Costs: no shadows, no new lights in the scene
## except one small omni light in the cabin (range 1.6 m, no shadow).
class_name HeadlightBeams
extends Node

## low beam: lights about 80 m of road, aimed a little down
const LOW := {"range": 85.0, "angle": 33.0, "energy": 12.0, "atten": 0.55, "pitch": -0.065}
## high beam: about 190 m, narrower, aimed level, brighter
const HIGH := {"range": 190.0, "angle": 24.0, "energy": 26.0, "atten": 0.45, "pitch": -0.012}
const EASE := 6.0 ## per second
## how far the road markings glow back in each beam (m)
const RETRO_LOW := 90.0
const RETRO_HIGH := 190.0
const CABIN_ENERGY := 0.35

var lights: Node ## TruckLights
var tod: Node ## TimeOfDay (night_factor), may be null
var road_materials: Dictionary = {} ## WorldMaterials.road_materials (profile name -> material)
var _n_mats := -1
var high := false
var _k := 0.0 ## 0 = low, 1 = high (eased)
var _retro := -1.0
var _range := -1.0
var cabin_light: OmniLight3D


func setup(p_lights: Node, p_tod: Node, p_road_materials: Dictionary, truck: Node3D, cabin_pos: Vector3) -> void:
	lights = p_lights
	tod = p_tod
	road_materials = p_road_materials
	lights.set_meta("beams", self)
	cabin_light = OmniLight3D.new()
	cabin_light.name = "CabinNightLight"
	cabin_light.omni_range = 1.6
	cabin_light.light_energy = 0.0
	cabin_light.light_color = Color(1.0, 0.85, 0.65)
	cabin_light.shadow_enabled = false
	cabin_light.light_specular = 0.0
	cabin_light.position = cabin_pos
	cabin_light.visible = false
	truck.add_child(cabin_light)
	_apply(true)


func set_high(on: bool) -> void:
	high = on


func _process(delta: float) -> void:
	if lights == null:
		return
	var on: bool = lights.headlights
	var want := 1.0 if (high and on) else 0.0
	if not on:
		high = false
	var k := move_toward(_k, want, EASE * delta)
	var changed := not is_equal_approx(k, _k)
	_k = k
	_apply(changed)


func _apply(force: bool) -> void:
	var on: bool = lights.headlights
	var night: float = float(tod.get("night_factor")) if tod != null else 1.0
	if force:
		var t := smoothstep(0.0, 1.0, _k)
		for s: SpotLight3D in lights.spots:
			s.spot_range = lerpf(LOW["range"], HIGH["range"], t)
			s.spot_angle = lerpf(LOW["angle"], HIGH["angle"], t)
			s.light_energy = lerpf(LOW["energy"], HIGH["energy"], t)
			s.spot_attenuation = lerpf(LOW["atten"], HIGH["atten"], t)
			s.spot_angle_attenuation = 0.8
			var p := lerpf(LOW["pitch"], HIGH["pitch"], t)
			s.basis = Basis.looking_at(Vector3(0.0, p, 1.0))
	var retro := night if on else 0.0
	var rng := lerpf(RETRO_LOW, RETRO_HIGH, smoothstep(0.0, 1.0, _k))
	if not is_equal_approx(retro, _retro) or not is_equal_approx(rng, _range) or road_materials.size() != _n_mats:
		_retro = retro
		_range = rng
		_n_mats = road_materials.size()
		for m: ShaderMaterial in road_materials.values():
			m.set_shader_parameter("retro", retro)
			m.set_shader_parameter("retro_range", rng)
	if cabin_light:
		var e := CABIN_ENERGY * night if on else 0.0
		cabin_light.visible = e > 0.01
		cabin_light.light_energy = e
