## Materials of the world, created once per region and shared by every builder.
## All textures are generated noise (NoiseTexture2D, made on a worker thread at load time): no image
## files, nothing to license. Sizes are small (256²) and tile in world space at two scales.
## Night-dependent materials (lamps, windows) are listed so the time of day can update them.
class_name WorldMaterials
extends RefCounted

const SHADERS := "res://materials/world/"

var grain: NoiseTexture2D
var grain_normal: NoiseTexture2D
var macro: NoiseTexture2D
var detail: NoiseTexture2D
var detail_normal: NoiseTexture2D

var terrain: ShaderMaterial
var verge: ShaderMaterial
var lot: ShaderMaterial
var water: ShaderMaterial
var foliage: ShaderMaterial
var grass: ShaderMaterial
var roof_shader: Shader
var building_shader: Shader
var lamp: ShaderMaterial
var lamp_white: ShaderMaterial
var concrete: StandardMaterial3D
var metal: StandardMaterial3D
var painted: StandardMaterial3D ## vertex colours (signs, posts, small props)
var wood: StandardMaterial3D
var dark: StandardMaterial3D
var glass: StandardMaterial3D
var tunnel_wall: StandardMaterial3D
var tunnel_light: StandardMaterial3D
var waterfall: ShaderMaterial
var foam: StandardMaterial3D

var road_materials := {} ## RoadProfile.name -> ShaderMaterial
var night_materials: Array[ShaderMaterial] = []
var wet_materials: Array[ShaderMaterial] = []
var _roofs := {}
var _walls := {}


func _init() -> void:
	TerrainLight.register_globals() # (the cloud and mountain light uniforms, before the shaders)
	grain = _noise(256, FastNoiseLite.TYPE_CELLULAR, 0.09, 3, false, 101)
	grain_normal = _noise(256, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.06, 4, true, 102, 5.0)
	macro = _noise(256, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.012, 4, false, 103)
	detail = _noise(256, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.035, 5, false, 104)
	detail_normal = _noise(256, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.04, 4, true, 105, 7.0)

	terrain = _shader("terrain.gdshader")
	terrain.set_shader_parameter("detail_tex", detail)
	terrain.set_shader_parameter("normal_tex", detail_normal)
	terrain.set_shader_parameter("macro_tex", macro)
	verge = terrain # the verges use the same ground material (seamless with the terrain)
	wet_materials.append(terrain)

	lot = _shader("lot.gdshader")
	_asphalt_textures(lot)
	wet_materials.append(lot)

	water = _shader("water.gdshader")
	water.set_shader_parameter("normal_tex", detail_normal)
	# (12 Dec 2026) the owner's water texture (the wave model's) on every river and lake

	foliage = _shader("foliage.gdshader")
	grass = _shader("grass.gdshader")
	grass.set_shader_parameter("wind", 0.2)
	roof_shader = load(SHADERS + "roof.gdshader")
	building_shader = load(SHADERS + "building.gdshader")

	lamp = _shader("lamp.gdshader")
	night_materials.append(lamp)
	lamp_white = _shader("lamp.gdshader")
	lamp_white.set_shader_parameter("on_color", Color(0.85, 0.92, 1.0))
	lamp_white.set_shader_parameter("energy", 3.0)
	night_materials.append(lamp_white)

	concrete = StandardMaterial3D.new()
	concrete.albedo_color = Color(0.66, 0.65, 0.62)
	concrete.albedo_texture = detail
	concrete.uv1_triplanar = true
	concrete.uv1_world_triplanar = true
	concrete.uv1_scale = Vector3(0.35, 0.35, 0.35)
	concrete.roughness = 0.88

	metal = StandardMaterial3D.new()
	metal.albedo_color = Color(0.72, 0.73, 0.74)
	metal.metallic = 0.75
	metal.roughness = 0.38

	painted = StandardMaterial3D.new()
	painted.vertex_color_use_as_albedo = true
	painted.roughness = 0.55

	wood = StandardMaterial3D.new()
	wood.albedo_color = Color(0.42, 0.31, 0.21)
	wood.albedo_texture = grain
	wood.uv1_triplanar = true
	wood.uv1_scale = Vector3(0.4, 2.0, 0.4)
	wood.roughness = 0.9

	dark = StandardMaterial3D.new()
	dark.albedo_color = Color(0.09, 0.09, 0.1)
	dark.roughness = 0.6

	tunnel_wall = concrete.duplicate() as StandardMaterial3D
	tunnel_wall.albedo_color = Color(0.5, 0.5, 0.48)
	tunnel_wall.cull_mode = BaseMaterial3D.CULL_DISABLED

	tunnel_light = StandardMaterial3D.new()
	tunnel_light.albedo_color = Color(1.0, 0.85, 0.55)
	tunnel_light.emission_enabled = true
	tunnel_light.emission = Color(1.0, 0.78, 0.45)
	tunnel_light.emission_energy_multiplier = 2.5
	tunnel_light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	waterfall = _shader("waterfall.gdshader")
	waterfall.set_shader_parameter("noise_tex", detail)

	foam = StandardMaterial3D.new()
	foam.albedo_color = Color(0.86, 0.9, 0.92)
	foam.albedo_texture = detail
	foam.uv1_triplanar = true
	foam.uv1_world_triplanar = true
	foam.uv1_scale = Vector3(0.3, 0.3, 0.3)
	foam.roughness = 0.4

	glass = StandardMaterial3D.new()
	glass.albedo_color = Color(0.12, 0.15, 0.17)
	glass.metallic = 0.3
	glass.roughness = 0.08


func _noise(size: int, type: int, freq: float, octaves: int, normal: bool, seed_v: int, bump := 8.0) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = type
	n.frequency = freq
	n.fractal_octaves = octaves
	n.seed = seed_v
	if type == FastNoiseLite.TYPE_CELLULAR:
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = n
	if normal:
		t.as_normal_map = true
		t.bump_strength = bump
	else:
		t.normalize = true
	return t


func _shader(file: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHADERS + file)
	return m


func _asphalt_textures(m: ShaderMaterial) -> void:
	m.set_shader_parameter("grain_tex", grain)
	m.set_shader_parameter("normal_tex", grain_normal)
	m.set_shader_parameter("macro_tex", macro)


## One asphalt material per road profile: the marking layout comes from the profile.
func road(p: RoadProfile) -> ShaderMaterial:
	if p.name in road_materials:
		return road_materials[p.name]
	if p.name == "dirt":
		# (19 Dec 2026) the dirt roads: the terrain's dirt, no markings
		var dm := _shader("dirt_road.gdshader")
		dm.set_shader_parameter("dirt_tex", load(MasterSectorRegion.DIRT_COL))
		dm.set_shader_parameter("dirt_nrm", load(MasterSectorRegion.DIRT_NRM))
		dm.set_shader_parameter("half_width", p.paved_half_width())
		road_materials[p.name] = dm
		return dm
	var m := _shader("road.gdshader")
	_asphalt_textures(m)
	m.set_shader_parameter("half_width", p.paved_half_width())
	m.set_shader_parameter("shoulder", p.shoulder)
	m.set_shader_parameter("lane_width", p.lane_width)
	m.set_shader_parameter("median_half", p.median_edge())
	m.set_shader_parameter("lanes", p.lanes_per_side)
	m.set_shader_parameter("line_width", p.line_width)
	m.set_shader_parameter("dash_length", p.dash_length)
	m.set_shader_parameter("dash_period", p.dash_length + p.dash_gap)
	m.set_shader_parameter("center_color", p.center_color)
	m.set_shader_parameter("edge_color", p.edge_color)
	m.set_shader_parameter("edge_inset", p.edge_inset)
	m.set_shader_parameter("edge_width", p.edge_width)
	road_materials[p.name] = m
	wet_materials.append(m)
	return m


## Lay-by material with a bay block (x0, y0, x1, y1 in the area's UV metres).
func lot_with_bays(bays: Vector4, bay_width: float) -> ShaderMaterial:
	var m := lot.duplicate() as ShaderMaterial
	m.set_shader_parameter("bays", bays)
	m.set_shader_parameter("bay_width", bay_width)
	wet_materials.append(m)
	return m


func roof(c: Color) -> ShaderMaterial:
	var key := c.to_html()
	if key in _roofs:
		return _roofs[key]
	var m := ShaderMaterial.new()
	m.shader = roof_shader
	m.set_shader_parameter("grain_tex", grain)
	m.set_shader_parameter("roof_color", c)
	_roofs[key] = m
	return m


func wall(c: Color, window := Vector2(1.3, 1.3), spacing := Vector2(3.2, 3.4), sill := 0.95) -> ShaderMaterial:
	var key := "%s %s %s %s" % [c.to_html(), window, spacing, sill]
	if key in _walls:
		return _walls[key]
	var m := ShaderMaterial.new()
	m.shader = building_shader
	m.set_shader_parameter("grain_tex", grain)
	m.set_shader_parameter("wall_color", c)
	m.set_shader_parameter("window_size", window)
	m.set_shader_parameter("window_spacing", spacing)
	m.set_shader_parameter("sill", sill)
	_walls[key] = m
	night_materials.append(m)
	return m


func set_night(f: float) -> void:
	for m in night_materials:
		m.set_shader_parameter("night", f)


## Prepared for rain (0 = dry … 1 = soaked): darker, glossier asphalt and ground.
func set_wetness(f: float) -> void:
	for m in wet_materials:
		m.set_shader_parameter("wetness", f)
