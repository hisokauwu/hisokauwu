## Graphics settings (9 Dec 2026, the owner: a graphics section in the settings menu, every
## option working, saved between sessions, three presets, an optional automatic resolution).
##
## The values are saved in user://settings.cfg, section [graphics] (the language and the other
## settings in that file are kept). apply() sets everything it can at once:
##   tree density / distance   -> GraphicsSettings.world_hook (WorldDrive: VegLibrary + rebuild)
##   anisotropic filtering     -> Viewport.anisotropic_filtering_level (the ground's textures use
##                                anisotropic samplers: road, terrain)
##   shadows                   -> the sun's shadow distance, the shadow map size and its filter
##                                (world_hook for the distance; off: no sun shadow at all)
##   texture quality           -> the mipmap bias: lower = sharper, smaller mip levels read
##                                (less memory bandwidth; Godot keeps the textures themselves)
##   3D render scale           -> Viewport.scaling_3d_scale (only the 3D picture: the HUD and
##                                the menus stay at full resolution). Bilinear on the Mobile
##                                renderer (FSR 1 is Forward+ only: Godot refuses it there)
##   anti-aliasing             -> Viewport.msaa_3d / screen_space_aa (both work on Mobile)
##   FPS limit                 -> Engine.max_fps
##   automatic resolution      -> AutoResolution lowers / restores the 3D scale (never above
##                                the chosen 3D render scale; off = the chosen scale exactly)
##   thermal protection        -> ThermalGovernor (thermal round, 15 Dec 2026): on Android, lowers
##                                the far shadows, the far trees' detail and the 3D scale step by
##                                step while the phone heats up, and gives them back slowly
##   image (9 Dec 2026)        -> PostProcess through world_hook: tonemapper (AgX / ACES), colour
##                                grading, colour LUT, bloom (glow), vignette; three looks
##                                (original / realistic / cinematic) set them together
## While a test runs (--worldtest / --drivetest / --viewtest) nothing is read or saved unless
## --gfxfile=<path> names a file: the tests start from the defaults and leave the player's
## choices alone.
class_name GraphicsSettings
extends RefCounted

const SECTION := "graphics"
const KEYS := ["tree_density", "tree_distance", "aniso", "shadows", "textures", "scale", "aa", "fps", "auto_res",
	"tonemap", "grading", "lut", "bloom", "vignette", "weather", "thermal"]
## the image filters' own menu (driving_main.open_image_menu)
const IMAGE_KEYS := ["tonemap", "grading", "lut", "bloom", "vignette"]
const CHOICES := {
	"tree_density": ["medium"], # fixed (10 Dec 2026): FIXED
	"tree_distance": ["short", "medium", "long", "very_long"],
	"aniso": ["off", "2x", "4x", "8x", "16x"],
	"shadows": ["low"], # fixed (10 Dec 2026): FIXED
	"textures": ["low", "medium", "high"],
	"scale": ["50", "75", "100"],
	"aa": ["off", "fxaa", "msaa2", "msaa4"],
	"fps": ["30", "45", "60"],
	"auto_res": ["off", "on"],
	"tonemap": ["agx", "aces"],
	"grading": ["off", "original", "natural", "cinematic"],
	"lut": ["off", "natural", "cinematic", "warm", "cool"],
	"bloom": ["off", "low", "medium", "high"],
	"vignette": ["off", "low", "medium", "high"],
	# (13 Dec 2026) the weather: the distance fog, the light and the sky (TimeOfDay.WEATHER)
	"weather": ["day_fog", "clear", "cloudy", "rain", "fog"],
	# (thermal round, 15 Dec 2026) ThermalGovernor
	"thermal": ["on", "off"],
}
## (15 Dec 2026) Raised when the default weather changes: a weather saved under an older one is
## replaced by the new default once (load_saved).
const WEATHER_REV := 2
## Menu captions (English keys, translated by I18n) and the names of the values.
const LABELS := {
	"tree_density": "TREE DENSITY: %s", "tree_distance": "TREE DISTANCE: %s", "aniso": "ANISOTROPIC: %s",
	"shadows": "SHADOWS: %s", "textures": "TEXTURES: %s", "scale": "3D RESOLUTION: %s",
	"aa": "ANTI-ALIASING: %s", "fps": "FPS LIMIT: %s", "auto_res": "AUTO RESOLUTION: %s",
	"tonemap": "TONEMAPPING: %s", "grading": "COLOR GRADING: %s", "lut": "LUT: %s", "bloom": "BLOOM: %s",
	"vignette": "VIGNETTE: %s", "weather": "WEATHER: %s", "thermal": "THERMAL PROTECTION: %s",
}
const VALUE_NAMES := {
	"low": "LOW", "medium": "MEDIUM", "high": "HIGH", "short": "SHORT", "long": "LONG", "off": "OFF", "on": "ON",
	"2x": "2x", "4x": "4x", "8x": "8x", "16x": "16x", "50": "50 %", "75": "75 %", "100": "100 %",
	"fxaa": "FXAA", "msaa2": "MSAA 2x", "msaa4": "MSAA 4x", "30": "30 FPS", "45": "45 FPS", "60": "60 FPS",
	"very_long": "VERY LONG", "agx": "AgX", "aces": "ACES", "original": "ORIGINAL", "natural": "NATURAL",
	"cinematic": "CINEMATIC", "warm": "WARM", "cool": "COOL",
	"day_fog": "DAY WITH FOG", "clear": "CLEAR", "cloudy": "CLOUDY", "rain": "RAIN", "fog": "FOG",
}
## The three looks of the picture (image filters): ORIGINAL is the picture as it was (AgX and the
## light grade of 8 Dec 2026, nothing else); REALISTIC: ACES, a natural grade and LUT, a subtle
## bloom; CINEMATIC: ACES, the cinematic grade and LUT, subtle bloom and vignette. Each setting
## can be changed afterwards.
const LOOKS := {
	"original": {"tonemap": "agx", "grading": "original", "lut": "off", "bloom": "off", "vignette": "off"},
	"realistic": {"tonemap": "aces", "grading": "natural", "lut": "natural", "bloom": "low", "vignette": "off"},
	"cinematic": {"tonemap": "aces", "grading": "cinematic", "lut": "cinematic", "bloom": "low", "vignette": "low"},
}
## (10 Dec 2026) the presets no longer touch shadows and tree density (FIXED); BALANCED, the
## phone's first-time profile, now draws the trees to LONG (was MEDIUM: the far pictures ended at
## 1.56 km, the owner wants the forests far down the road).
const PRESETS := {
	"performance": {"tree_distance": "short", "aniso": "2x", "textures": "medium", "scale": "50", "aa": "off"},
	"balanced": {"tree_distance": "long", "aniso": "4x", "textures": "high", "scale": "75", "aa": "msaa2"},
	"quality": {"tree_distance": "long", "aniso": "16x", "textures": "high", "scale": "100", "aa": "msaa4"},
}
## Settings with one value, not in the menu (10 Dec 2026, the owner): shadows always LOW (on, the
## low-cost 35 m shadows), tree density always MEDIUM (every tree near the road, the far
## pictures as before). An older saved file's other values are ignored (load_saved keeps only
## values in CHOICES), so no preset or file can raise them.
const FIXED := {"shadows": "low", "tree_density": "medium"}
const HIDDEN_KEYS := ["shadows", "tree_density"]
## Tree density: [fraction of the trees near the truck (models, lighter copies), of the far
## pictures] (VegSector.DENSITY_FRACS). Medium keeps every tree near the road and thins the far
## hillsides; low thins near too, and the far ones most.
const DENSITY := {"low": [0.55, 0.3], "medium": [1.0, 0.6], "high": [1.0, 1.0]}
## Tree distance: factors on the trees' band ends [model, lighter copy, picture]. The model's own
## band (the detailed trees next to the road) is never shortened; long = as designed (pictures
## to 2.4 km).
## very_long (9 Dec 2026): the models and the lighter copies reach 30 % / 50 % further, the
## pictures 15 % (to 2.76 km).
const DISTANCE := {"short": Vector3(1.0, 0.8, 0.4), "medium": Vector3(1.0, 1.0, 0.65), "long": Vector3(1.0, 1.0, 1.0), "very_long": Vector3(1.3, 1.5, 1.15)}
## Shadows: [distance m, split, shadow map size, soft filter quality]
## (11 Dec 2026, the owner: "the shadows are low resolution, pixelated, blocky, square") the fixed
## setting keeps its 35 m reach (every tree within it is drawn a second time, into the map: the
## reach is what costs on the phone) but its map is 4096 (was 1024: 16 times the texels, the first
## split's from about 8 to 2 cm on the ground) with the soft filter (was hard, one tap: square
## edges), split at half the reach. Beyond it the simulated shadows (tree_shadow.gdshader).
## (round 22) the map is 2048 again, with the split at 30 % of the reach (10.5 m): measured on the
## Infinix GT30 Pro (dense forest), the 2048 map took less GPU time than the 4096 one (a quarter of
## the texels for the leaves to fill), and with the nearer split the shadow next to the truck keeps
## the detail it had (about 1.5 × 3 cm on the ground, was 1.3 × 2.6); from 10.5 to 35 m about
## 5 × 10 cm (was 2.4 × 4.9 cm from 17.5 m), softened by the same filter. The old map is the phone
## test's A/B "shadow_4096".
const SHADOW_OLD_LOW := [35.0, 0.5, 4096, 2]
const SHADOW := {"low": [35.0, 0.3, 2048, 2], "medium": [60.0, 0.33, 2048, 1], "high": [90.0, 0.25, 4096, 2]}
const TEX_BIAS := {"low": 1.0, "medium": 0.5, "high": 0.0}
const ANISO := {"off": Viewport.ANISOTROPY_DISABLED, "2x": Viewport.ANISOTROPY_2X, "4x": Viewport.ANISOTROPY_4X, "8x": Viewport.ANISOTROPY_8X, "16x": Viewport.ANISOTROPY_16X}

static var values := {}
static var file := ""
static var persist := true
static var _setup_done := false
static var viewport: Viewport
static var base_mip_bias := 0.0 ## the scene's own bias (WorldDrive: 0.25)
static var world_hook := Callable() ## WorldDrive: tree density / distance, the sun's shadow distance
static var auto_scale := 1.0 ## AutoResolution's current factor (1 = the chosen scale)
static var changed_keys := [] ## the keys changed by the last set_value / preset (the hooks read it)
static var fixed_fps := false ## --fixed-fps (the tests): Engine.max_fps is left alone
## (thermal round, 15 Dec 2026) ThermalGovernor's part: a factor on the chosen 3D scale, a cap on
## the sun's shadow distance, and frame-rate caps (0 = none): thermal (the phone is hot),
## sustain (the chosen limit was not reached for a long while), pause (menus: 30 at most).
## refresh_hz: the screen's refresh rate on Android (0 = unknown / not Android): the cap is then
## put on a whole number of refreshes (see target_fps).
static var thermal_res_mul := 1.0
static var thermal_shadow_dist := INF
static var thermal_fps_cap := 0
static var sustain_fps_cap := 0
static var pause_fps_cap := 0
static var refresh_hz := 0.0
const THERMAL_MIN_SCALE := 0.5


static func defaults() -> Dictionary:
	var d := (PRESETS["balanced"] if OS.has_feature("mobile") else PRESETS["quality"]).duplicate()
	d["fps"] = "30"
	d["auto_res"] = "off"
	d["thermal"] = "on" # (thermal round) on by default: it does nothing until the phone heats up
	d["weather"] = "day_fog" # (15 Dec 2026) the default: DÍA CON NIEBLA
	d.merge(FIXED, true)
	d.merge(LOOKS["realistic"])
	if OS.has_feature("mobile"):
		# the phone starts without bloom: measured 9 Dec 2026 it is the dearest filter (~12 % of a
		# frame on BALANCED, a full-screen pass); the player can turn it on in IMAGE FILTERS
		d["bloom"] = "off"
	return d


static func setup() -> void:
	if _setup_done:
		return
	_setup_done = true
	values = defaults()
	file = I18n.FILE
	fixed_fps = "--fixed-fps" in OS.get_cmdline_args()
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a in ["--worldtest", "--drivetest", "--viewtest"]:
			persist = false
		# (15 Dec 2026) the world checks (10 km horizon, far trees, roadside rows) are written for the
		# clear weather: the world is built in it from the start, as before DÍA CON NIEBLA was the default
		if a == "--worldtest":
			values["weather"] = "clear"
	for a in args:
		if a.begins_with("--gfxfile="):
			file = a.substr(10)
			persist = true
	if persist:
		load_saved()


static func load_saved() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(file) != OK:
		return
	# (15 Dec 2026) a weather saved before DÍA CON NIEBLA became the default (no weather_rev) is
	# not kept: the game starts once with the new default, and from then on the player's choice
	var old_weather := int(cfg.get_value(SECTION, "weather_rev", 0)) < WEATHER_REV
	for k in KEYS:
		if k == "weather" and old_weather:
			continue
		var v := str(cfg.get_value(SECTION, k, values.get(k, "")))
		if v in CHOICES[k]:
			values[k] = v


static func save() -> void:
	if not persist:
		return
	var cfg := ConfigFile.new()
	cfg.load(file) # keeps the language and anything else in the file
	for k in KEYS:
		cfg.set_value(SECTION, k, values[k])
	cfg.set_value(SECTION, "weather_rev", WEATHER_REV)
	cfg.save(file)


static func get_value(k: String) -> String:
	setup()
	return values[k]


static func set_value(k: String, v: String) -> void:
	setup()
	if v not in CHOICES[k] or values[k] == v:
		return
	values[k] = v
	if k == "scale" or k == "auto_res":
		auto_scale = 1.0
	changed_keys = [k]
	save()
	apply()


## The next value of a setting (menu buttons cycle through them).
static func cycle(k: String) -> String:
	setup()
	var c: Array = CHOICES[k]
	set_value(k, c[(c.find(values[k]) + 1) % c.size()])
	return values[k]


static func apply_preset(pname: String) -> void:
	setup()
	var p: Dictionary = PRESETS.get(pname, {})
	changed_keys = []
	for k in p:
		if values[k] != p[k]:
			changed_keys.append(k)
		values[k] = p[k]
	auto_scale = 1.0
	save()
	apply()


static func apply_look(lname: String) -> void:
	setup()
	var p: Dictionary = LOOKS.get(lname, {})
	changed_keys = []
	for k in p:
		if values[k] != p[k]:
			changed_keys.append(k)
		values[k] = p[k]
	save()
	apply()


## The look the current image settings match ("" = custom).
static func current_look() -> String:
	setup()
	for ln in LOOKS:
		var same := true
		for k in LOOKS[ln]:
			same = same and values[k] == LOOKS[ln][k]
		if same:
			return ln
	return ""


## The preset the current values match ("" = custom).
static func current_preset() -> String:
	setup()
	for pn in PRESETS:
		var same := true
		for k in PRESETS[pn]:
			same = same and values[k] == PRESETS[pn][k]
		if same:
			return pn
	return ""


static func label(k: String) -> String:
	return I18n.t(LABELS[k]) % I18n.t(VALUE_NAMES[get_value(k)])


static func describe() -> String:
	setup()
	return str(values)


static func is_mobile_renderer() -> bool:
	return RenderingServer.get_current_rendering_method() != "forward_plus"


static func chosen_scale() -> float:
	return float(get_value("scale")) / 100.0


## The 3D scale drawn now: the chosen one, or lower while the automatic resolution needs it, or
## while the thermal protection lowers it (never below THERMAL_MIN_SCALE for that).
static func effective_scale() -> float:
	var s := chosen_scale()
	if get_value("auto_res") == "on":
		s = minf(s, auto_scale)
	if thermal_res_mul < 1.0:
		s = minf(s, maxf(snappedf(chosen_scale() * thermal_res_mul, 0.01), minf(chosen_scale(), THERMAL_MIN_SCALE)))
	return s


## The FPS limit the player chose (the menu's value).
static func chosen_fps() -> int:
	return int(get_value("fps"))


## The FPS limit used now: the chosen one, lowered by the thermal protection, by a limit that was
## not held, or in a menu; on Android put on a whole number of screen refreshes.
## (thermal round) Godot 4.5.1 gives Engine.max_fps to two limiters at once: a CPU sleep in the main
## loop and Swappy's presentation interval, max(refresh period, 1 / limit), shown for a whole
## number of refreshes. 60 on a 90 Hz screen is 1.5 refreshes: Swappy shows each frame 2
## refreshes (45 FPS) while the sleep aims at 60; both now aim at the same 45.
static func target_fps() -> int:
	var f := chosen_fps()
	for c in [thermal_fps_cap, sustain_fps_cap, pause_fps_cap]:
		if c > 0:
			f = mini(f, c)
	return aligned_fps(f, refresh_hz)


## The highest rate at or below `fps` that is a whole number of refreshes of a `hz` screen
## (hz <= 0: unknown, `fps` itself). 60 at 90 Hz -> 45, 30 at 90 Hz -> 30, 60 at 120 Hz -> 60.
static func aligned_fps(fps: int, hz: float) -> int:
	if hz <= 1.0 or fps <= 0:
		return fps
	var n := maxi(1, ceili(hz / float(fps) - 0.02))
	return maxi(1, roundi(hz / float(n)))


## The sun's shadow distance now: the shadow setting's, or less while the thermal protection
## shortens its far part.
static func shadow_distance() -> float:
	return minf(float(shadow()[0]), thermal_shadow_dist)


static func density() -> Array:
	return DENSITY[get_value("tree_density")]


static func distance_mul() -> Vector3:
	return DISTANCE[get_value("tree_distance")]


static func shadows_on() -> bool:
	return get_value("shadows") != "off"


## [distance, split, map size, filter] of the chosen shadow quality (off: the low values, unused).
static func shadow() -> Array:
	return SHADOW.get(get_value("shadows"), SHADOW["low"])


## (thermal round) The sun's shadow map size: the chosen one, or the thermal protection's smaller
## one at its last step (ThermalGovernor; 0 = none).
static var thermal_shadow_map := 0
static func shadow_map_size() -> int:
	var m := int(shadow()[2])
	return mini(m, thermal_shadow_map) if thermal_shadow_map > 0 else m


## (round 22) The phone test's / the shadow audit's A/B of the sun's shadow map; returns how to put
## it back. shadow_hard: the hard filter; shadow_4096: the map and split before round 22.
static func shadow_condition(c: String, sun: DirectionalLight3D) -> Callable:
	var sh := shadow()
	var split := sun.directional_shadow_split_1 if sun else 0.0
	if c == "shadow_hard":
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	elif c == "shadow_4096":
		RenderingServer.directional_shadow_atlas_set_size(int(SHADOW_OLD_LOW[2]), true)
		if sun:
			sun.directional_shadow_split_1 = float(SHADOW_OLD_LOW[1])
	return func() -> void:
		RenderingServer.directional_soft_shadow_filter_set_quality(int(sh[3]) as RenderingServer.ShadowQuality)
		RenderingServer.directional_shadow_atlas_set_size(shadow_map_size(), true)
		if sun and is_instance_valid(sun):
			sun.directional_shadow_split_1 = split


## Everything, now (the viewport given once by the scene: register()).
static func apply() -> void:
	setup()
	apply_viewport()
	if not fixed_fps:
		Engine.max_fps = target_fps()
	var sh := shadow()
	RenderingServer.directional_shadow_atlas_set_size(shadow_map_size(), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(int(sh[3]) as RenderingServer.ShadowQuality)
	if world_hook.is_valid():
		world_hook.call()


## The viewport's part (also on every step of the automatic resolution).
static func apply_viewport() -> void:
	if viewport == null or not is_instance_valid(viewport):
		return
	var s := effective_scale()
	# (FSR 1 is refused by the Mobile renderer: bilinear there, as the phone always drew)
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if s < 1.0 and not is_mobile_renderer() else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = s
	# Godot lowers the mipmap bias by log2(scale) when the picture is scaled up (sharper, more
	# glitter): cancelled here, then the texture setting's own bias
	viewport.texture_mipmap_bias = base_mip_bias + TEX_BIAS[get_value("textures")] - (log(s) / log(2.0) if s < 1.0 else 0.0)
	viewport.anisotropic_filtering_level = ANISO[get_value("aniso")]
	match get_value("aa"):
		"off":
			viewport.msaa_3d = Viewport.MSAA_DISABLED
			viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		"fxaa":
			viewport.msaa_3d = Viewport.MSAA_DISABLED
			viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		"msaa2":
			viewport.msaa_3d = Viewport.MSAA_2X
			viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		"msaa4":
			viewport.msaa_3d = Viewport.MSAA_4X
			viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED


## The driving scene's viewport: from now on the settings drive it.
static func register(vp: Viewport, mip_bias := 0.0) -> void:
	setup()
	viewport = vp
	base_mip_bias = mip_bias
	auto_scale = 1.0
	apply()


## Leaving the driving scenes (back to the inspection): the viewport as the project sets it.
static func release(vp: Viewport) -> void:
	if vp == null:
		return
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 1.0
	vp.texture_mipmap_bias = 0.0
	vp.anisotropic_filtering_level = int(ProjectSettings.get_setting("rendering/textures/default_filters/anisotropic_filtering_level", 2)) as Viewport.AnisotropicFiltering
	vp.msaa_3d = int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d", 0)) as Viewport.MSAA
	vp.screen_space_aa = int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/screen_space_aa", 0)) as Viewport.ScreenSpaceAA
	if viewport == vp:
		viewport = null
	world_hook = Callable()
