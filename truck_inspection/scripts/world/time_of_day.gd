## Basic day / night cycle: moves the sun (a dim blue "moon" at night, no shadows), blends the
## procedural sky, ambient light and fog, and switches lamps, lit windows and the few night
## lights on. Updates once per second (sky changes re-render the small radiance map, so they are
## kept rare). One game day = day_minutes real minutes (default 24: one game hour per minute).
## The sky is the cielo.exr panorama (panorama_sky.gdshader, set here at setup); the cycle tints it.
## Sunrise / sunset tints are here, and (13 Dec 2026) the weather: it scales the daylight, the
## clouds and the distance fog (WEATHER, set_weather).
class_name TimeOfDay
extends Node

const UPDATE_INTERVAL := 1.0
const FAST_INTERVAL := 0.25 ## at the fast cycle speed, so dusk still changes in small steps
## (16 Dec 2026, thermal round 2) the sun, ambient and fog 10 times a second, not every frame (it
## cost 0.5 ms of the main thread a frame on the PC; the sun moves 0.17° a second at the normal
## speed: 0.02° a step, nothing to see)
const LIGHT_INTERVAL := 0.1
const MOON_ENERGY := 0.3 ## full moon light (cool blue); it casts soft shadows (8 Dec 2026; 0.22 before the Phase F correction round)
## Phase F correction round (the player: "the night is too dark"): the night ambient no longer comes
## only from the almost black night sky. It mixes towards this moonlit blue-grey (NIGHT_AMBIENT_MIX
## of it at full night) and its energy falls to NIGHT_AMBIENT_ENERGY instead of 0.35, so trees,
## signs and the roadside keep a readable shape outside the headlights; the sky itself stays dark.
const NIGHT_AMBIENT := Color(0.24, 0.28, 0.38)
const NIGHT_AMBIENT_MIX := 0.6
const NIGHT_AMBIENT_ENERGY := 0.55
## test only (the night before/after pictures): the night exactly as before the correction round
static var legacy_night := false
## Phase F second correction round (the player: the surroundings are still too dark: grass, trees,
## roadside, mountains). A clear night under a full moon: the land keeps its shapes and some of
## its colour and the mountains stand out against a dim blue horizon, still clearly night. Only
## the light of the world changes (moon, ambient, sky, the haze over the distance); no material is
## brightened, the headlights and the dashboard stay as they are.
##  * moonlight 0.3 -> 0.65 (lights the land, the trees and everything else the same way)
##  * night ambient energy 0.55 -> 1.1 (the shadowed side and the land beyond the moon's shadows)
##  * night sky: top (0.02, 0.03, 0.07) -> NIGHT_SKY_TOP, horizon (0.05, 0.07, 0.12) -> NIGHT_SKY_HOR,
##    sky energy at night 0.25 -> NIGHT_SKY_ENERGY: the ridges show as silhouettes against it
##  * the distance haze (fog) at night takes the horizon's moonlit colour, so far slopes fade into
##    a dim blue instead of into black
const MOON_ENERGY_2 := 0.65
const NIGHT_AMBIENT_ENERGY_2 := 1.1
const NIGHT_SKY_TOP := Color(0.035, 0.05, 0.1)
const NIGHT_SKY_HOR := Color(0.11, 0.145, 0.22)
const NIGHT_SKY_ENERGY := 0.4
## test only: the night of the first correction round (before/after pictures of this round)
static var night_round1 := false
const MOON_COLOR := Color(0.62, 0.72, 1.0)
## the sun near the horizon: golden, then orange-red in the last degrees (8 Dec 2026)
const SUN_GOLD := Color(1.0, 0.76, 0.5)
const SUN_LOW := Color(1.0, 0.52, 0.27)
const SUN_SCATTER := 0.35 ## warm haze in the fog towards a low sun
const SPEEDS := [1.0, 20.0, 0.0] ## cycle speed multipliers offered by the HUD (x1, x20, paused)
const SKY_SHADER := "res://materials/world/panorama_sky.gdshader"
const SKY_PANORAMA := "res://assets/textures/sky/cielo_panorama.png"

var hour := 10.0
var speed_index := 0
var day_minutes := 24.0
var night_factor := 0.0

var sun: DirectionalLight3D
var env: Environment
var sky: ProceduralSkyMaterial ## only when the panorama could not be loaded
var pano_sky: ShaderMaterial
var region: WorldRegion
var _accum := 0.0
var _light_accum := 0.0
var light_updates := 0 ## (tests) how many times the light was set
static var _cloud_tex: NoiseTexture2D
var _base_energy := 1.5
## (12 Dec 2026) the sun's (or moon's) energy before the shadow at the camera (TerrainLight dims
## the light by it every frame), the clouds' shadow strength and the mountains' shadow strength
var sun_energy := 0.0
var cloud_amount := 0.0
var land_strength := 0.0
var terrain_light: TerrainLight
var _base_ambient := 0.9
var weather := "clear"


## (13 Dec 2026, the owner: "realistic distance fog ... similar to the reference video", a soft
## atmospheric haze in the distance; clear weather very subtle, cloudy a little stronger, rain
## more, fog stronger but still realistic). Godot's depth fog (cheap: a few instructions per pixel
## in the materials, no full-screen pass, no volumetric fog): amount = smoothstep(begin, end,
## distance) ^ curve * density. Nothing within ~40 m (the road and the trees beside it stay sharp),
## then it grows smoothly with distance; in clear and cloudy weather it never quite hides the
## mountains (density under 1: 10 km away a mountain keeps a quarter of its contrast in clear
## weather). Its colour is the sky's near the horizon (cielo_panorama.png at the horizon, sRGB about
## 0.60-0.78 grey-blue), so far forests and hills blend into the sky; at dusk the cycle tints it.
## The fog also tells the world what it no longer needs to draw:
##   horizon_trees: the horizon trees end here (beyond, the forest colour painted on the
##                  horizon's ground, which the haze makes the same to the eye), was 5 km
##   far_pictures:  the loaded sectors' far tree pictures end here (INF: their own 2.4 km)
##   view_end:      the camera's far end where the fog hides the land completely (density 1)
## sun / ambient / shadow: the daylight under the clouds (the sun's energy, the ambient light, the
## sun shadows' opacity); clouds: the clouds' moving shadows (x CLOUD_SHADE, none when the sky is
## all grey); overcast: the sky's panorama turned grey (panorama_sky.gdshader).
const WEATHER := {
	"clear": {"fog": Vector4(40.0, 14000.0, 0.36, 0.78), "color": Color(0.66, 0.73, 0.82), "sky_affect": 0.4,
		"sun": 1.0, "ambient": 1.0, "shadow": 1.0, "clouds": 1.0, "overcast": 0.0,
		"horizon_trees": 3600.0, "far_pictures": INF, "view_end": INF},
	"cloudy": {"fog": Vector4(35.0, 11000.0, 0.36, 0.86), "color": Color(0.69, 0.72, 0.77), "sky_affect": 0.55,
		"sun": 0.7, "ambient": 0.95, "shadow": 0.7, "clouds": 1.0, "overcast": 0.45,
		"horizon_trees": 3200.0, "far_pictures": INF, "view_end": INF},
	"rain": {"fog": Vector4(25.0, 7000.0, 0.42, 1.0), "color": Color(0.56, 0.59, 0.63), "sky_affect": 0.8,
		"sun": 0.32, "ambient": 0.72, "shadow": 0.3, "clouds": 0.0, "overcast": 0.85,
		"horizon_trees": 2800.0, "far_pictures": INF, "view_end": 7300.0},
	"fog": {"fog": Vector4(15.0, 1900.0, 0.6, 1.0), "color": Color(0.74, 0.76, 0.78), "sky_affect": 0.95,
		"sun": 0.45, "ambient": 0.92, "shadow": 0.35, "clouds": 0.0, "overcast": 0.75,
		"horizon_trees": 0.0, "far_pictures": 1950.0, "view_end": 2150.0},
	# (15 Dec 2026, the owner: DÍA CON NIEBLA, the default) NIEBLA's fog exactly (curve, colour,
	# distances, what it culls) in DESPEJADO's light (sun, ambient, shadows, cloud shadows, a
	# clear sky). The sky keeps its clouds: the fog covers it only a little (sky_affect), and the
	# sky shader hazes its lower band (sky_haze) where the fogged land meets it; cloud_boost
	# makes the clouds stand out more against the blue
	"day_fog": {"fog": Vector4(15.0, 1900.0, 0.6, 1.0), "color": Color(0.74, 0.76, 0.78), "sky_affect": 0.12,
		"sun": 1.0, "ambient": 1.0, "shadow": 1.0, "clouds": 1.0, "overcast": 0.0,
		"horizon_trees": 0.0, "far_pictures": 1950.0, "view_end": 2150.0,
		"sky_haze": 0.9, "cloud_boost": 1.6},
}


## The weather (GraphicsSettings "weather", WorldDrive): the fog, the light, the sky, and the
## distances the fog leaves worth drawing.
func set_weather(w: String) -> void:
	if not WEATHER.has(w):
		return
	weather = w
	var p: Dictionary = WEATHER[w]
	VegLibrary.set_fog_reach(float(p["far_pictures"]), float(p["horizon_trees"]))
	MasterHorizon.fog_view_end = float(p["view_end"])
	if region is MasterSectorRegion and (region as MasterSectorRegion).veg_stream != null:
		(region as MasterSectorRegion).veg_stream.refresh_far_reach()
	if env != null:
		apply()
	# the horizon ground copies the haze every half second: copy the new weather's now, so no
	# frame draws it on the old curve (a seam against the plants and the sky)
	if region is MasterSectorRegion and (region as MasterSectorRegion).horizon != null:
		(region as MasterSectorRegion).horizon._sync_material()


## Shadows of the clouds (cloud_shadow.gdshaderinc) on the ground, the roads and the trees: how
## dark the shade is in full daylight; it fades out with the sun (none at night).
const CLOUD_SHADE := 0.42


## The clouds' noise: one small seamless texture shared by every material.
static func cloud_texture() -> NoiseTexture2D:
	if _cloud_tex == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.014 # ~3.5 clouds per tile: patches 1-2 km
		n.fractal_octaves = 2 # no small detail: small dark specks read as stains, not clouds
		n.fractal_gain = 0.4
		n.seed = 7
		_cloud_tex = NoiseTexture2D.new()
		_cloud_tex.width = 256
		_cloud_tex.height = 256
		_cloud_tex.seamless = true
		_cloud_tex.noise = n
	return _cloud_tex


## The materials that show the clouds' shadows: the ground, every road and every plant.
func cloud_materials() -> Array:
	var out := []
	if region == null or region.mats == null:
		return out
	out.append(region.mats.terrain)
	out.append(region.mats.water)
	if region is MasterSectorRegion and (region as MasterSectorRegion).horizon != null:
		out.append((region as MasterSectorRegion).horizon.terrain_mat)
	out.append_array(region.mats.road_materials.values())
	out.append_array(VegLibrary.materials)
	return out


func _cloud_shadows(amount: float) -> void:
	cloud_amount = amount
	var tex := cloud_texture()
	for m in cloud_materials():
		var sm := m as ShaderMaterial
		if sm == null:
			continue
		if sm.get_shader_parameter("cloud_tex") == null:
			sm.set_shader_parameter("cloud_tex", tex)
		sm.set_shader_parameter("cloud_shadow", amount)


func setup(p_sun: DirectionalLight3D, p_env: Environment, p_region: WorldRegion) -> void:
	TerrainLight.register_globals()
	sun = p_sun
	env = p_env
	region = p_region
	sky = (env.sky.sky_material as ProceduralSkyMaterial) if env and env.sky else null
	if env and env.sky:
		pano_sky = make_panorama_sky()
		if pano_sky:
			# a copy of the Sky, so the driving scene's own resource is left as it is
			env.sky = env.sky.duplicate()
			env.sky.sky_material = pano_sky
			sky = null
	_base_energy = sun.light_energy
	_base_ambient = env.ambient_light_energy
	# (12 Dec 2026) the mountains' shadows and the clouds' at the camera (TerrainLight)
	if region is MasterSectorRegion and (region.def as MasterSectorDefinition) != null:
		terrain_light = TerrainLight.new()
		terrain_light.name = "TerrainLight"
		add_child(terrain_light)
		terrain_light.setup((region.def as MasterSectorDefinition).model, self)
	hour = region.def.start_hour
	env.fog_enabled = true
	# (13 Dec 2026) depth fog (WEATHER): the curve and the colour are set in _apply
	env.fog_mode = Environment.FOG_MODE_DEPTH
	apply()


func speed() -> float:
	return SPEEDS[speed_index]


func cycle_speed() -> void:
	speed_index = (speed_index + 1) % SPEEDS.size()


func clock_text() -> String:
	var h := int(hour)
	var m := int((hour - h) * 60.0)
	return "%02d:%02d" % [h, m]


func _process(delta: float) -> void:
	hour = fposmod(hour + delta * speed() * 24.0 / (day_minutes * 60.0), 24.0)
	_accum += delta
	if _accum >= (UPDATE_INTERVAL if speed() <= 1.0 else FAST_INTERVAL):
		_accum = 0.0
		apply()
	elif speed() > 0.0:
		# the sun / moon, ambient and fog in small steps: none visible at dusk
		_light_accum += delta
		if _light_accum >= LIGHT_INTERVAL / maxf(speed(), 1.0): # (x20: every frame, as before)
			_light_accum = 0.0
			apply_light()


## Sun elevation in degrees for the current hour (sunrise 6:00, sunset 18:00, noon 62°).
func sun_elevation() -> float:
	return sin((hour - 6.0) / 12.0 * PI) * 62.0


## Everything but the sky (whose changes re-render its radiance map): cheap, every frame.
func apply_light() -> void:
	_apply(false)


func apply() -> void:
	_apply(true)


func _apply(with_sky: bool) -> void:
	light_updates += 1
	var def := region.def
	var elev := sun_elevation()
	var phase := (hour - 6.0) / 12.0
	# wide, gentle twilight bands (dusk takes about an in-game hour and a half): sky, fog, ambient
	# and the night materials all follow the same smooth curves, so nothing changes in one step
	var daylight := smoothstep(-18.0, 12.0, elev)
	var wp: Dictionary = WEATHER[weather]
	sun.shadow_opacity = float(wp["shadow"])
	var golden := (1.0 - smoothstep(3.0, 24.0, elev)) * smoothstep(-12.0, 1.0, elev)
	night_factor = 1.0 - smoothstep(-12.0, 6.0, elev)
	_cloud_shadows(CLOUD_SHADE * float(wp["clouds"]) * smoothstep(2.0, 14.0, elev))
	# the moon's path: rises in the east at dusk, highest after midnight, low in the west at dawn
	var mphase := fposmod(hour - 18.0, 24.0) / 12.0
	var moon_rot := Vector3(-30.0 * sin(clampf(mphase, 0.0, 1.0) * PI) - 28.0, lerpf(-80.0, 80.0, clampf(mphase, 0.0, 1.0)), 0.0)
	var az := lerpf(-110.0, 110.0, clampf(phase, 0.0, 1.0))
	if elev > -3.0:
		sun.rotation_degrees = Vector3(-maxf(elev, 1.0), az, 0.0)
		sun.light_energy = _base_energy * smoothstep(-3.0, 10.0, elev) * float(wp["sun"])
		# golden, then orange-red in the last degrees above the horizon (long warm shadows)
		var low := 1.0 - smoothstep(0.0, 8.0, elev)
		sun.light_color = Color(1.0, 0.98, 0.94).lerp(SUN_GOLD, golden).lerp(SUN_LOW, golden * low * 0.85)
		sun.shadow_enabled = elev > 2.0 and GraphicsSettings.shadows_on()
		land_strength = smoothstep(0.5, 4.0, elev)
	else:
		# moon: opposite side, dim and blue, with soft shadows. The sun has faded to 0 at -3
		# degrees and the moon fades in from 0 there, so the light never jumps when it changes side.
		sun.rotation_degrees = moon_rot
		sun.light_energy = (0.22 if legacy_night else (MOON_ENERGY if night_round1 else MOON_ENERGY_2)) * smoothstep(-3.0, -14.0, elev) * float(wp["sun"])
		sun.light_color = MOON_COLOR
		sun.shadow_enabled = sun.light_energy > 0.03 and GraphicsSettings.shadows_on()
		land_strength = smoothstep(-6.0, -14.0, elev) * 0.8
	sun_energy = sun.light_energy
	if terrain_light != null:
		sun.light_energy = sun_energy * terrain_light.cam_lit
	# (10 Dec 2026) the simulated tree shadows beyond the shadow map follow the sun (none by night)
	if sun.is_inside_tree():
		VegLibrary.set_sun(-sun.global_transform.basis.z, smoothstep(2.0, 12.0, elev) if elev > -3.0 else 0.0)
	env.fog_sun_scatter = SUN_SCATTER * golden * smoothstep(-4.0, 2.0, elev) * (1.0 - float(wp["overcast"]))
	var old_sky := legacy_night or night_round1
	var night_top := Color(0.02, 0.03, 0.07) if old_sky else NIGHT_SKY_TOP
	var night_hor := Color(0.05, 0.07, 0.12) if old_sky else NIGHT_SKY_HOR
	var top := night_top.lerp(def.sky_top, daylight)
	var hor := night_hor.lerp(def.sky_horizon, daylight).lerp(Color(0.95, 0.62, 0.4), golden * 0.7)
	if pano_sky and with_sky:
		pano_sky.set_shader_parameter("daylight", daylight)
		pano_sky.set_shader_parameter("golden", golden)
		pano_sky.set_shader_parameter("night_top", night_top)
		pano_sky.set_shader_parameter("night_horizon", night_hor)
		pano_sky.set_shader_parameter("ground_color", def.ground_horizon)
		pano_sky.set_shader_parameter("sun_dir", light_dir(Vector3(-elev, az, 0.0)))
		pano_sky.set_shader_parameter("moon_dir", light_dir(moon_rot))
		pano_sky.set_shader_parameter("moon_vis", moon_visibility() * (1.0 - float(wp["overcast"])))
		pano_sky.set_shader_parameter("overcast", float(wp["overcast"]))
		pano_sky.set_shader_parameter("overcast_color", wp["color"])
		pano_sky.set_shader_parameter("horizon_haze", float(wp.get("sky_haze", 0.0)))
		pano_sky.set_shader_parameter("cloud_boost", float(wp.get("cloud_boost", 0.0)))
	if sky and with_sky:
		sky.sky_top_color = top
		sky.sky_horizon_color = hor
		sky.ground_horizon_color = def.ground_horizon * (0.15 + 0.85 * daylight)
		sky.ground_bottom_color = def.ground_horizon * 0.5 * (0.15 + 0.85 * daylight)
		sky.sky_energy_multiplier = lerpf(0.25 if old_sky else NIGHT_SKY_ENERGY, 1.0, daylight)
	env.ambient_light_energy = lerpf(0.35 if legacy_night else (NIGHT_AMBIENT_ENERGY if night_round1 else NIGHT_AMBIENT_ENERGY_2), _base_ambient, daylight) * float(wp["ambient"])
	env.ambient_light_color = NIGHT_AMBIENT
	env.ambient_light_sky_contribution = 1.0 if legacy_night else 1.0 - NIGHT_AMBIENT_MIX * (1.0 - daylight)
	var fogc: Color = wp["color"]
	env.fog_light_color = fogc.lerp(night_hor, 1.0 - daylight).lerp(Color(0.95, 0.68, 0.5), golden * 0.5 * (1.0 - float(wp["overcast"])))
	if pano_sky and with_sky:
		pano_sky.set_shader_parameter("haze_color", env.fog_light_color) # the sky's horizon haze = the fog
	var fd: Vector4 = wp["fog"]
	env.fog_depth_begin = fd.x
	env.fog_depth_end = fd.y
	env.fog_depth_curve = fd.z
	env.fog_density = fd.w
	env.fog_sky_affect = float(wp["sky_affect"])
	# the plants' and the horizon's own haze follows the scene's (veg_fog.gdshaderinc)
	VegLibrary.set_fog(env.fog_light_color, fd)
	if not with_sky:
		return
	region.mats.set_night(night_factor)
	var lights_on := night_factor > 0.5
	for l in region.structures.night_lights:
		l.visible = lights_on


## Direction towards a directional light with these rotation degrees (its +Z axis).
static func light_dir(rot_deg: Vector3) -> Vector3:
	return Basis.from_euler(rot_deg * (PI / 180.0)).z.normalized()


## How much of the moon shows in the sky: none by day, fading in through dusk.
func moon_visibility() -> float:
	return 1.0 - smoothstep(-8.0, 4.0, sun_elevation())


## The panorama sky material (null if the shader or the image is missing).
static func make_panorama_sky() -> ShaderMaterial:
	if not ResourceLoader.exists(SKY_SHADER) or not ResourceLoader.exists(SKY_PANORAMA):
		return null
	var m := ShaderMaterial.new()
	m.shader = load(SKY_SHADER)
	m.set_shader_parameter("panorama", load(SKY_PANORAMA))
	return m
