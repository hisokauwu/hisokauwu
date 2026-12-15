## (phase E, 15 Dec 2026) The materials of the truck workshop: few, shared, vertex-coloured where
## the colour is the only difference (one draw call per material and visibility group). Built from
## the world's own textures when there are WorldMaterials (the noise textures of the roads and
## buildings), else from small generated noise (the prototype pit on the test track). No image
## files, nothing downloaded.
class_name WorkshopMaterials
extends RefCounted

var concrete: StandardMaterial3D ## polished workshop floor and the yard (vertex colour × texture)
var rough_concrete: StandardMaterial3D ## pit walls, plinths, kerbs
var painted: StandardMaterial3D ## vertex colours: equipment, markings, signs
var steel: StandardMaterial3D ## edge angles, guide kerbs, frames, grates (vertex colour)
var cladding: StandardMaterial3D ## the sandwich panels of the walls (ribbed texture)
var roof: StandardMaterial3D
var glass: StandardMaterial3D
var lamp: Material ## emissive lamps (the world's night-aware lamp when there is one)
var pit_lamp: StandardMaterial3D ## the light strips in the pit walls (always on)
var all: Array[Material] = []


func _init(world: WorldMaterials = null) -> void:
	var detail: Texture2D = world.detail if world else _noise(128, 0.05, 31)
	var grain: Texture2D = world.grain if world else _noise(128, 0.09, 32)

	concrete = StandardMaterial3D.new()
	concrete.vertex_color_use_as_albedo = true
	concrete.albedo_texture = detail
	concrete.uv1_triplanar = true
	concrete.uv1_world_triplanar = true
	concrete.uv1_scale = Vector3(0.22, 0.22, 0.22)
	concrete.roughness = 0.62 # sealed (polished) floor: a soft sheen under the hall lights

	rough_concrete = StandardMaterial3D.new()
	rough_concrete.vertex_color_use_as_albedo = true
	rough_concrete.albedo_texture = grain
	rough_concrete.uv1_triplanar = true
	rough_concrete.uv1_world_triplanar = true
	rough_concrete.uv1_scale = Vector3(0.5, 0.5, 0.5)
	rough_concrete.roughness = 0.9

	painted = StandardMaterial3D.new()
	painted.vertex_color_use_as_albedo = true
	painted.roughness = 0.5

	steel = StandardMaterial3D.new()
	steel.vertex_color_use_as_albedo = true
	steel.metallic = 0.7
	steel.roughness = 0.42

	cladding = StandardMaterial3D.new()
	cladding.vertex_color_use_as_albedo = true
	cladding.albedo_texture = _ribs()
	cladding.uv1_scale = Vector3(1.0 / 0.25, 1.0, 1.0) # wall UVs are in metres: a rib every 25 cm
	cladding.metallic = 0.35
	cladding.roughness = 0.5

	roof = StandardMaterial3D.new()
	roof.albedo_color = Color(0.36, 0.38, 0.4)
	roof.albedo_texture = _ribs()
	roof.uv1_scale = Vector3(1.0 / 0.33, 1.0, 1.0)
	roof.metallic = 0.4
	roof.roughness = 0.55

	glass = StandardMaterial3D.new()
	glass.albedo_color = Color(0.14, 0.19, 0.22)
	glass.metallic = 0.4
	glass.roughness = 0.06

	if world:
		lamp = world.lamp_white
	else:
		var l := StandardMaterial3D.new()
		l.albedo_color = Color(0.95, 0.97, 1.0)
		l.emission_enabled = true
		l.emission = Color(0.9, 0.95, 1.0)
		l.emission_energy_multiplier = 3.0
		l.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lamp = l

	pit_lamp = StandardMaterial3D.new()
	pit_lamp.albedo_color = Color(1.0, 0.97, 0.9)
	pit_lamp.emission_enabled = true
	pit_lamp.emission = Color(1.0, 0.95, 0.85)
	pit_lamp.emission_energy_multiplier = 2.2
	pit_lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	all = [concrete, rough_concrete, painted, steel, cladding, roof, glass, lamp, pit_lamp]


static func _noise(size: int, freq: float, seed_v: int) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.seed = seed_v
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.noise = n
	return t


## The trapezoidal ribs of steel sandwich panels: a light/dark gradient across one rib (u),
## constant along it (v). Made once (a 64 × 1 image).
static var _rib_tex: ImageTexture
static func _ribs() -> ImageTexture:
	if _rib_tex:
		return _rib_tex
	var img := Image.create(64, 4, false, Image.FORMAT_RGB8)
	for x in 64:
		var u := x / 64.0
		var v := 1.0
		if u < 0.12:
			v = 0.78 # the rib's shaded flank
		elif u < 0.2:
			v = 1.06 # its lit crest
		elif u < 0.28:
			v = 0.9
		for y in 4:
			img.set_pixel(x, y, Color(v * 0.92, v * 0.92, v * 0.92))
	_rib_tex = ImageTexture.create_from_image(img)
	return _rib_tex
