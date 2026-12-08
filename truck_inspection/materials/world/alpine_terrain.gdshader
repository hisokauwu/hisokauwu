// Ground of the Swiss Alps world. The large-scale colour is IMAGE 1 itself (data/swiss_map/
// terrain_color.png: the reference landscape with its drawn roads and symbols painted out), so the
// 3D world keeps the reference's greens, dark forests, grey rock, snow and blue water where the
// image has them. Close up, noise detail, rock on steep slopes and snow on high, flat-enough ground
// are added.
// Vertex colour: r dirt / gravel (verges), g forest floor, b wet banks, a unused (1).
// Bare ground (verges, forest floor, worn patches in the meadows, and through the rock) is the
// user's rocky dirt texture (assets/textures/ground_dirt_rocky020, 8 Dec 2026), its colour and
// normal map, sampled at two scales so it does not repeat.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D color_map : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float dirt_m = 2.6; // metres per tile of the dirt texture
uniform float dirt_bright = 1.15;
uniform vec2 map_origin = vec2(21184.0, 19008.0); // world position of scene (0, 0)
uniform vec2 map_size = vec2(42368.0, 38016.0);
uniform vec3 dirt : source_color = vec3(0.40, 0.34, 0.26);
uniform vec3 rock_light : source_color = vec3(0.55, 0.53, 0.50);
uniform vec3 rock_dark : source_color = vec3(0.26, 0.25, 0.24);
uniform vec3 snow : source_color = vec3(0.90, 0.92, 0.96);
uniform float snow_height = 2350.0;
uniform float rock_lo = 0.62;
uniform float rock_hi = 0.80;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 w = wpos.xz;
	vec2 muv = (w + map_origin) / map_size;
	vec3 ref = texture(color_map, muv).rgb;
	// a blurred sample too: the image is painted, its 32 m pixels would show up close to the camera
	vec3 ref_soft = textureLod(color_map, muv, 2.0).rgb;
	ref = mix(ref, ref_soft, 0.3);
	float d1 = texture(detail_tex, w * 0.13).r;
	float d2 = texture(detail_tex, w * 0.021).r;
	float mac = texture(macro_tex, w * 0.0017).r;
	// what the image shows here
	float lum = dot(ref, vec3(0.299, 0.587, 0.114));
	float sat = max(ref.r, max(ref.g, ref.b)) - min(ref.r, min(ref.g, ref.b));
	float is_green = smoothstep(0.02, 0.10, ref.g - max(ref.r, ref.b) * 0.9);
	float is_snow = smoothstep(0.62, 0.80, lum) * (1.0 - smoothstep(0.10, 0.25, sat));
	float is_water = smoothstep(0.15, 0.35, ref.b - ref.r) * (1.0 - is_green);
	// meadows and forests: the image's own green, varied by the detail noise
	vec3 base = ref;
	base = mix(base, base * vec3(0.92, 1.0, 0.88), mac * 0.4);
	base *= 0.80 + d1 * 0.30 + (d2 - 0.5) * 0.18;
	base *= 1.0 - COLOR.g * 0.22; // forest floor
	// water seen from above on the map is the lake bed here: a muddy dark shore
	base = mix(base, vec3(0.24, 0.26, 0.19), is_water * 0.5);
	// the dirt texture, two scales (the second turned) so its tiles do not show
	vec2 duv = w / dirt_m;
	vec2 duv2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * w / (dirt_m * 2.7);
	vec3 dtex = mix(texture(dirt_tex, duv).rgb, texture(dirt_tex, duv2).rgb, 0.35) * dirt_bright;
	vec3 dirt_col = mix(dtex, dirt, 0.15);
	// where it shows: verges, the forest floor, worn patches in the meadows
	float patch = smoothstep(0.64, 0.80, mac + (d2 - 0.5) * 0.35) * is_green * 0.55;
	float dirt_f = clamp(max(COLOR.r * (0.75 + d2 * 0.5), max(COLOR.g * 0.45, patch)), 0.0, 1.0);
	vec3 col = mix(base, dirt_col * (0.9 + d1 * 0.2), dirt_f);
	col = mix(col, col * vec3(0.7, 0.72, 0.7), COLOR.b);
	// rock: steep ground, and where the image shows grey stone (side projection: no stretching)
	float r1 = texture(detail_tex, vec2(wpos.x + wpos.z, wpos.y) * 0.09).r;
	vec3 rock = mix(rock_dark, rock_light, r1 * 0.8 + d2 * 0.3);
	rock = mix(rock, ref * 1.05, 0.35 * (1.0 - is_green));
	rock = mix(rock, rock * dtex / max(dot(dtex, vec3(0.333)), 0.05) * 0.85 + dtex * 0.15, 0.4); // the dirt's grain in the rock
	float steep = 1.0 - smoothstep(rock_lo, rock_hi, wnorm.y + (d2 - 0.5) * 0.15);
	float rock_f = max(steep, (1.0 - is_green) * (1.0 - is_snow) * (1.0 - is_water) * smoothstep(0.1, 0.3, 1.0 - sat * 3.0) * 0.6);
	col = mix(col, rock, rock_f);
	// snow: high ground, and the image's snowfields (not on cliffs)
	float hsnow = smoothstep(snow_height - 120.0, snow_height + 200.0, wpos.y + (d2 - 0.5) * 220.0);
	float snow_f = clamp(max(hsnow, is_snow * smoothstep(1500.0, 1900.0, wpos.y)), 0.0, 1.0) * smoothstep(0.45, 0.72, wnorm.y);
	col = mix(col, snow * (0.9 + d1 * 0.1), snow_f);
	ALBEDO = col * (1.0 - wetness * 0.25);
	ROUGHNESS = mix(0.95 - snow_f * 0.35 - rock_f * 0.1, 0.35, wetness);
	SPECULAR = 0.25;
	vec3 nm = texture(normal_tex, w * 0.13).rgb;
	vec3 dn = mix(texture(dirt_nrm, duv).rgb, texture(dirt_nrm, duv2).rgb, 0.35);
	NORMAL_MAP = mix(nm, dn, clamp(max(dirt_f, rock_f * 0.6) * (1.0 - snow_f), 0.0, 1.0));
	NORMAL_MAP_DEPTH = 0.9 + rock_f * 0.7;
}
