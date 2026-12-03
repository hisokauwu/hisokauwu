// Terreno: mezcla hierba / tierra / roca / nieve según pendiente, altura y zonas aplanadas.
shader_type spatial;

uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float grass_tex_is_color = 0.0;
uniform float dirt_tex_is_color = 0.0;
uniform float rock_tex_is_color = 0.0;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 wpos;
varying vec3 wnrm;
varying float flatw;

vec3 layer(sampler2D t, vec2 uv, float is_color, vec3 tint_a, vec3 tint_b) {
	vec4 s = texture(t, uv);
	vec3 synth = mix(tint_a, tint_b, s.r);
	return mix(synth, s.rgb, is_color);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	flatw = COLOR.r;
}

void fragment() {
	vec2 uv = wpos.xz;
	float macro = texture(macro_noise, uv * 0.0012).r;
	float macro2 = texture(macro_noise, uv * 0.006 + 0.37).r;
	vec3 grass = layer(grass_tex, uv * 0.18, grass_tex_is_color, vec3(0.16, 0.27, 0.09), vec3(0.34, 0.44, 0.17));
	// zonas secas y variación a gran escala para que no se note la repetición
	grass *= mix(0.78, 1.18, macro);
	grass = mix(grass, vec3(0.45, 0.42, 0.22) * (0.8 + 0.3 * macro2), smoothstep(0.58, 0.78, macro) * 0.55);
	vec3 dirt = layer(dirt_tex, uv * 0.22, dirt_tex_is_color, vec3(0.27, 0.22, 0.16), vec3(0.45, 0.38, 0.28));
	vec3 rock = layer(rock_tex, uv * 0.08, rock_tex_is_color, vec3(0.30, 0.29, 0.28), vec3(0.55, 0.54, 0.51));

	float slope = 1.0 - clamp(wnrm.y, 0.0, 1.0);
	vec3 c = grass;
	c = mix(c, dirt, smoothstep(0.55, 0.95, flatw) * 0.8);
	c = mix(c, dirt, smoothstep(0.08, 0.16, slope) * 0.6);
	c = mix(c, rock, smoothstep(0.18, 0.32, slope));
	float snow = smoothstep(58.0, 72.0, wpos.y + macro2 * 10.0) * (1.0 - smoothstep(0.35, 0.55, slope));
	c = mix(c, vec3(0.92, 0.93, 0.96), snow);

	ALBEDO = c * (1.0 - wetness * 0.3);
	ROUGHNESS = mix(0.95, 0.6, wetness);
	SPECULAR = 0.3 + 0.3 * wetness;
	NORMAL_MAP = texture(detail_normal, uv * 0.25).rgb;
	NORMAL_MAP_DEPTH = 0.6;
}
