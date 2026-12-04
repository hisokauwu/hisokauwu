// Ground: grass (two tones from a large-scale noise), dirt / gravel (vertex colour r: road
// verges, lay-bys), rock on steep slopes, snow on high peaks. Textures are noise generated at
// runtime (no image files). COLOR.g darkens the forest floor, COLOR.b wets the river banks.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 grass_green : source_color = vec3(0.20, 0.30, 0.10);
uniform vec3 grass_dry : source_color = vec3(0.42, 0.40, 0.20);
uniform vec3 dirt : source_color = vec3(0.38, 0.32, 0.25);
uniform vec3 rock_light : source_color = vec3(0.46, 0.44, 0.41);
uniform vec3 rock_dark : source_color = vec3(0.23, 0.22, 0.21);
uniform vec3 snow : source_color = vec3(0.88, 0.90, 0.94);
uniform float snow_height = 380.0;
uniform float rock_lo = 0.72;
uniform float rock_hi = 0.84;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 w = wpos.xz;
	float d1 = texture(detail_tex, w * 0.13).r;
	float d2 = texture(detail_tex, w * 0.021).r;
	float mac = texture(macro_tex, w * 0.0017).r;
	vec3 grass = mix(grass_green, grass_dry, smoothstep(0.3, 0.75, mac + (d2 - 0.5) * 0.35));
	grass *= 0.78 + d1 * 0.42;
	grass *= 1.0 - COLOR.g * 0.35;
	float dirt_f = clamp(COLOR.r * (0.75 + d2 * 0.5), 0.0, 1.0);
	vec3 col = mix(grass, dirt * (0.8 + d1 * 0.4), dirt_f);
	col = mix(col, col * vec3(0.7, 0.72, 0.7), COLOR.b);
	// cultivated fields (1 - COLOR.a): a patchwork of plots, each with its own crop and row direction
	float fld = 1.0 - COLOR.a;
	vec2 plot = floor(w / 85.0);
	float ph = fract(sin(dot(plot, vec2(12.9898, 78.233))) * 43758.5453);
	float pa = ph * 3.14159;
	float rows = sin(dot(w, vec2(cos(pa), sin(pa))) * 2.2) * 0.5 + 0.5;
	vec3 crop = ph < 0.3 ? vec3(0.62, 0.54, 0.26) : (ph < 0.62 ? vec3(0.27, 0.40, 0.12) : (ph < 0.85 ? vec3(0.38, 0.29, 0.19) : vec3(0.46, 0.48, 0.18)));
	crop *= 0.82 + rows * 0.26 + (d1 - 0.5) * 0.2;
	col = mix(col, crop, smoothstep(0.05, 0.5, fld));
	// rock: a side projection on steep slopes avoids the stretched look
	float r1 = texture(detail_tex, vec2(wpos.x + wpos.z, wpos.y) * 0.09).r;
	vec3 rock = mix(rock_dark, rock_light, r1 * 0.8 + d2 * 0.3);
	float rock_f = 1.0 - smoothstep(rock_lo, rock_hi, wnorm.y + (d2 - 0.5) * 0.15);
	col = mix(col, rock, rock_f);
	float snow_f = smoothstep(snow_height - 25.0, snow_height + 35.0, wpos.y + (d2 - 0.5) * 80.0) * smoothstep(0.5, 0.75, wnorm.y);
	col = mix(col, snow * (0.9 + d1 * 0.1), snow_f);
	ALBEDO = col * (1.0 - wetness * 0.25);
	ROUGHNESS = mix(0.95 - snow_f * 0.35 - rock_f * 0.1, 0.35, wetness);
	SPECULAR = 0.3;
	NORMAL_MAP = texture(normal_tex, w * 0.13).rgb;
	NORMAL_MAP_DEPTH = 0.9 + rock_f * 0.6;
}
