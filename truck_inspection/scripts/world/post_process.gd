## The picture's post-processing (9 Dec 2026, the owner: "complete visual realism"): tonemapping,
## colour grading, a colour LUT, bloom and a vignette, all on Godot's own Environment (one tonemap
## pass, nothing stacked) plus one screen-wide canvas rectangle for the vignette. Everything here
## exists on the Mobile renderer: the tonemap pass does the tonemapper, the adjustments and the 3D
## LUT (Environment.adjustment_color_correction); glow is Mobile's own; the vignette is a 2D
## rectangle drawn over the 3D picture and under the HUD (no extra 3D pass, no SSAO, no SSR).
##
## The LUTs are made here, in code (no file to download): a 32³ Texture3D per profile, the colour
## after tonemapping (sRGB, 0..1) in, the graded colour out. "natural" calms the greens and
## yellows a little and keeps neutrals (asphalt, concrete, the truck's grey and chrome) neutral;
## "cinematic" a light teal-orange split with a soft S-curve; "warm" / "cool" a white balance.
##
## The values come from GraphicsSettings (tonemap, grading, lut, bloom, vignette); WorldDrive
## calls apply() from its graphics hook, so a change in the menu shows at once.
class_name PostProcess
extends RefCounted

const LUT_SIZE := 32
## [exposure, white] per tonemapper. AgX with 1.15 is the picture as it was since 8 Dec 2026;
## ACES (Godot's fitted curve) is brighter in the mid-tones and harder on highlights: a lower
## exposure keeps the same overall brightness (measured at the start by day, 9 Dec 2026: AgX 1.15
## mean 0.403; ACES 0.90 0.397, 0.95 0.410: 0.93 sits within 1 %), white 6 rolls the highlights
## (sky, sunlit sides) off softly.
const TONEMAP := {"agx": [Environment.TONE_MAPPER_AGX, 1.15, 6.0], "aces": [Environment.TONE_MAPPER_ACES, 0.93, 6.0]}
## [brightness, contrast, saturation]. "original": the grade of 8 Dec 2026.
const GRADING := {"off": [1.0, 1.0, 1.0], "original": [1.0, 1.08, 0.9], "natural": [1.0, 1.05, 0.93], "cinematic": [0.98, 1.1, 0.9]}
## glow [intensity, strength, HDR threshold]: only what is brighter than white after exposure
## (headlights, lamps, the low sun's glare) blooms; the daylight scene does not go hazy.
const BLOOM := {"low": [0.22, 0.9, 1.1], "medium": [0.4, 1.0, 1.0], "high": [0.65, 1.1, 0.9]}
## vignette: darkening in the corners (0..1)
const VIGNETTE := {"low": 0.16, "medium": 0.28, "high": 0.42}

static var _luts := {} ## profile -> ImageTexture3D (made once)


## The grade of the picture into env; the vignette into rect (may be null).
static func apply(env: Environment, rect: CanvasItem) -> void:
	if env != null:
		var tm: Array = TONEMAP[GraphicsSettings.get_value("tonemap")]
		env.tonemap_mode = tm[0]
		env.tonemap_exposure = tm[1]
		env.tonemap_white = tm[2]
		var g: Array = GRADING[GraphicsSettings.get_value("grading")]
		var lut := GraphicsSettings.get_value("lut")
		env.adjustment_enabled = GraphicsSettings.get_value("grading") != "off" or lut != "off"
		env.adjustment_brightness = g[0]
		env.adjustment_contrast = g[1]
		env.adjustment_saturation = g[2]
		env.adjustment_color_correction = lut_texture(lut) if lut != "off" else null
		var b := GraphicsSettings.get_value("bloom")
		env.glow_enabled = b != "off"
		if b != "off":
			var bv: Array = BLOOM[b]
			env.glow_intensity = bv[0]
			env.glow_strength = bv[1]
			env.glow_hdr_threshold = bv[2]
			env.glow_hdr_scale = 2.0
			env.glow_hdr_luminance_cap = 8.0
			env.glow_bloom = 0.0
			env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
			# the wider levels only: a soft halo round the lights, not a sharp ring
			for lv in 7:
				env.set_glow_level(lv, 1.0 if lv in [2, 3, 4] else 0.0)
	if rect != null:
		var v := GraphicsSettings.get_value("vignette")
		rect.visible = v != "off"
		if v != "off":
			((rect as CanvasItem).material as ShaderMaterial).set_shader_parameter("strength", VIGNETTE[v])


## A full-screen rectangle with the vignette shader, in a canvas layer over the 3D picture and
## under the HUD (layer -1; the HUD is on 0 and 1). It catches no touches.
static func make_vignette(parent: Node) -> ColorRect:
	var layer := CanvasLayer.new()
	layer.name = "Vignette"
	layer.layer = -1
	parent.add_child(layer)
	var r := ColorRect.new()
	r.name = "VignetteRect"
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = load("res://materials/world/vignette.gdshader")
	r.material = m
	r.visible = false
	layer.add_child(r)
	return r


## The LUT of a profile (made on first use, ~0.1 s, then kept).
static func lut_texture(profile: String) -> ImageTexture3D:
	if _luts.has(profile):
		return _luts[profile]
	var n := LUT_SIZE
	var slices: Array[Image] = []
	for bi in n:
		var data := PackedByteArray()
		data.resize(n * n * 3)
		var o := 0
		for gi in n:
			for ri in n:
				var c := grade(Color(ri / float(n - 1), gi / float(n - 1), bi / float(n - 1)), profile)
				data[o] = clampi(roundi(c.r * 255.0), 0, 255)
				data[o + 1] = clampi(roundi(c.g * 255.0), 0, 255)
				data[o + 2] = clampi(roundi(c.b * 255.0), 0, 255)
				o += 3
		slices.append(Image.create_from_data(n, n, false, Image.FORMAT_RGB8, data))
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_RGB8, n, n, n, false, slices)
	_luts[profile] = t
	return t


## One colour (sRGB 0..1) through a profile: the rule the LUT is sampled from.
static func grade(c: Color, profile: String) -> Color:
	var l := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
	match profile:
		"identity":
			return c
		"natural":
			# greens and yellow-greens (grass, leaves) a little less saturated and a touch less
			# yellow; neutrals (asphalt, concrete, grey paint, chrome) untouched: the change
			# grows with how far the colour is from grey and how green it is
			var mx := maxf(c.r, maxf(c.g, c.b))
			var mn := minf(c.r, minf(c.g, c.b))
			var sat := (mx - mn) / maxf(mx, 1e-4)
			var green := clampf((c.g - maxf(c.r, c.b)) * 4.0, 0.0, 1.0)
			var k := 1.0 - 0.14 * green * sat
			var out := Color(l, l, l).lerp(c, k)
			out.r -= 0.012 * green * sat
			# a very soft S-curve (deeper darks, highlights kept)
			return _curve(out, 0.06)
		"cinematic":
			# split toning: shadows a little teal, highlights a little warm, a soft S-curve,
			# slightly less saturation; skin-like and neutral mid-tones stay close
			var sh := 1.0 - smoothstep(0.0, 0.5, l)
			var hi := smoothstep(0.45, 1.0, l)
			var out := Color(c.r - 0.025 * sh + 0.035 * hi, c.g + 0.008 * sh + 0.012 * hi, c.b + 0.03 * sh - 0.03 * hi)
			out = Color(l, l, l).lerp(out, 0.92)
			return _curve(out, 0.12)
		"warm":
			return Color(c.r * 1.04 + 0.01, c.g * 1.01, c.b * 0.93)
		"cool":
			return Color(c.r * 0.95, c.g * 1.0, c.b * 1.05 + 0.01)
	return c


## A soft S-curve around mid-grey (amount 0..~0.2), ends fixed at 0 and 1.
static func _curve(c: Color, amount: float) -> Color:
	return Color(_s(c.r, amount), _s(c.g, amount), _s(c.b, amount))


static func _s(x: float, a: float) -> float:
	x = clampf(x, 0.0, 1.0)
	var s := x * x * (3.0 - 2.0 * x)
	return clampf(lerpf(x, s, a * 2.0), 0.0, 1.0)
