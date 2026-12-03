## Materiales y texturas del juego.
## Si existe res://textures/<nombre>.png (o .jpg) se usa esa textura;
## si no, se genera una procedural. Así puedes añadir tus propias texturas sin tocar código.
extends RefCounted

static var _cache := {}


static func user_texture(tex_name: String) -> Texture2D:
	for ext in ["png", "jpg", "jpeg", "webp"]:
		var path := "res://textures/%s.%s" % [tex_name, ext]
		if ResourceLoader.exists(path):
			return load(path)
	return null


static func noise_texture(seed: int, frequency: float, size: int = 512, as_normal: bool = false, octaves: int = 5) -> NoiseTexture2D:
	var key := "noise_%d_%f_%d_%s_%d" % [seed, frequency, size, as_normal, octaves]
	if _cache.has(key):
		return _cache[key]
	var n := FastNoiseLite.new()
	n.seed = seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = frequency
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.noise = n
	t.as_normal_map = as_normal
	if as_normal:
		t.bump_strength = 6.0
	t.generate_mipmaps = true
	_cache[key] = t
	return t


static func tex_or_noise(tex_name: String, seed: int, frequency: float, as_normal: bool = false) -> Texture2D:
	var t := user_texture(tex_name)
	if t != null:
		return t
	return noise_texture(seed, frequency, 512, as_normal)


static func pbr(color: Color, roughness: float = 0.8, metallic: float = 0.0) -> StandardMaterial3D:
	var key := "pbr_%s_%f_%f" % [color.to_html(), roughness, metallic]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	_cache[key] = m
	return m


static func emissive(color: Color, energy: float = 2.0) -> StandardMaterial3D:
	var key := "emi_%s_%f" % [color.to_html(), energy]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	_cache[key] = m
	return m


static func glass() -> StandardMaterial3D:
	if _cache.has("glass"):
		return _cache["glass"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.12, 0.17, 0.22, 0.35)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.05
	m.metallic = 0.6
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cache["glass"] = m
	return m


static func chrome() -> StandardMaterial3D:
	return pbr(Color(0.85, 0.86, 0.88), 0.18, 1.0)


static func rubber() -> StandardMaterial3D:
	return pbr(Color(0.07, 0.07, 0.075), 0.92)


static func shader_material(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	return m


## Textura de mechones de hierba (alfa recortado), generada por código.
static func grass_blades_texture() -> Texture2D:
	var user := user_texture("grass_blades")
	if user != null:
		return user
	if _cache.has("grass_blades"):
		return _cache["grass_blades"]
	var w := 64
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for b in 26:
		var x0 := rng.randf_range(4.0, w - 4.0)
		var height := rng.randf_range(h * 0.45, h * 0.98)
		var lean := rng.randf_range(-10.0, 10.0)
		var shade := rng.randf_range(0.75, 1.15)
		for yy in int(height):
			var t := yy / height
			var x := x0 + lean * t * t
			var width := lerpf(2.2, 0.4, t)
			for dx in range(int(-width - 1), int(width + 2)):
				var px := int(x) + dx
				var py := h - 1 - yy
				if px < 0 or px >= w or py < 0:
					continue
				if absf(px - x) <= width:
					var c := Color(0.28, 0.45, 0.16).lerp(Color(0.62, 0.66, 0.3), t) * shade
					c.a = 1.0
					img.set_pixel(px, py, c)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache["grass_blades"] = tex
	return tex
