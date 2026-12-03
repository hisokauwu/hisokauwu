// Terreno: mezcla hierba verde / pradera con flores / hierba seca / tierra / roca / roca con musgo / nieve
// según pendiente, altura, ruido a gran escala y zonas aplanadas (carretera y depósitos).
// - Antirrepetición: cada capa se muestrea dos veces (una girada y a otra escala) y se funden con ruido.
// - La roca usa proyección triplanar para que no se estire en las laderas.
shader_type spatial;

uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_dry_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_flowers_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_moss_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float grass_tex_is_color = 0.0;
uniform float grass_dry_tex_is_color = 0.0;
uniform float grass_flowers_tex_is_color = 0.0;
uniform float dirt_tex_is_color = 0.0;
uniform float rock_tex_is_color = 0.0;
uniform float rock_moss_tex_is_color = 0.0;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 wpos;
varying vec3 wnrm;
varying float flatw;

const mat2 ROT = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6));   // giro de ~53°

// Muestra con antirrepetición: dos lecturas fundidas por ruido. Si no hay textura del usuario, colorea el ruido.
vec3 layer(sampler2D t, vec2 uv, float is_color, vec3 tint_a, vec3 tint_b, float n) {
	vec3 a = texture(t, uv).rgb;
	vec3 b = texture(t, ROT * uv * 0.73 + vec2(0.37, 0.21)).rgb;
	vec3 s = mix(a, b, smoothstep(0.35, 0.65, n));
	vec3 synth = mix(tint_a, tint_b, s.r);
	return mix(synth, s, is_color);
}

// Proyección triplanar (tres planos fundidos según la normal)
vec3 triplanar(sampler2D t, vec3 p, vec3 w) {
	return texture(t, p.zy).rgb * w.x + texture(t, p.xz).rgb * w.y + texture(t, p.xy).rgb * w.z;
}

// Igual, para el mapa de relieve (Godot no deja usar la misma función con texturas de distinto tipo)
vec3 triplanar_n(sampler2D t, vec3 p, vec3 w) {
	return texture(t, p.zy).rgb * w.x + texture(t, p.xz).rgb * w.y + texture(t, p.xy).rgb * w.z;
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
	float tile_n = texture(macro_noise, uv * 0.02 + 0.11).r;
	float slope = 1.0 - clamp(wnrm.y, 0.0, 1.0);

	// --- Hierba: verde de base, praderas con flores en unas zonas y hierba seca en otras
	vec3 grass = layer(grass_tex, uv * 0.16, grass_tex_is_color, vec3(0.16, 0.27, 0.09), vec3(0.34, 0.44, 0.17), tile_n);
	float w_flowers = smoothstep(0.30, 0.22, macro) * smoothstep(0.35, 0.6, macro2);
	float w_dry = smoothstep(0.56, 0.72, macro);
	if (w_flowers > 0.001) {
		vec3 fl = layer(grass_flowers_tex, uv * 0.16, grass_flowers_tex_is_color, vec3(0.2, 0.3, 0.1), vec3(0.4, 0.48, 0.2), tile_n);
		grass = mix(grass, fl, w_flowers);
	}
	if (w_dry > 0.001) {
		vec3 dry = layer(grass_dry_tex, uv * 0.16, grass_dry_tex_is_color, vec3(0.38, 0.35, 0.16), vec3(0.55, 0.5, 0.28), tile_n);
		grass = mix(grass, dry, w_dry);
	}
	// Variación suave de tono a gran escala para que los campos no sean de un solo color
	grass *= mix(0.86, 1.1, macro2);

	vec3 c = grass;
	float w_dirt = max(smoothstep(0.55, 0.95, flatw) * 0.8, smoothstep(0.08, 0.16, slope) * 0.55);
	if (w_dirt > 0.001) {
		vec3 dirt = layer(dirt_tex, uv * 0.2, dirt_tex_is_color, vec3(0.27, 0.22, 0.16), vec3(0.45, 0.38, 0.28), tile_n);
		c = mix(c, dirt, w_dirt);
	}

	// --- Roca en las laderas (triplanar: no se estira) con musgo en las caras que miran hacia arriba
	float w_rock = smoothstep(0.17, 0.30, slope);
	vec3 rock_n = vec3(0.5, 0.5, 1.0);
	if (w_rock > 0.001) {
		vec3 tw = pow(abs(wnrm), vec3(4.0));
		tw /= (tw.x + tw.y + tw.z);
		vec3 p = wpos * 0.085;
		vec3 rock = mix(mix(vec3(0.3, 0.29, 0.28), vec3(0.55, 0.54, 0.51), triplanar(rock_tex, p, tw).r),
			triplanar(rock_tex, p, tw), rock_tex_is_color);
		float w_moss = clamp((smoothstep(0.35, 0.65, macro2) + 0.25) * (1.0 - smoothstep(0.35, 0.65, slope)) * 1.3, 0.0, 1.0);
		if (w_moss > 0.001) {
			vec3 moss = mix(rock, triplanar(rock_moss_tex, p * 1.1, tw), rock_moss_tex_is_color);
			rock = mix(rock, moss, w_moss);
		}
		rock *= mix(0.72, 0.95, macro);   // la roca clara de la foto, algo más oscura para que no se confunda con el cielo
		c = mix(c, rock, w_rock);
		rock_n = triplanar_n(rock_normal, p, tw);
	}

	float snow = smoothstep(95.0, 115.0, wpos.y + macro2 * 12.0) * (1.0 - smoothstep(0.3, 0.5, slope));
	c = mix(c, vec3(0.92, 0.93, 0.96), snow);

	ALBEDO = c * (1.0 - wetness * 0.3);
	ROUGHNESS = mix(0.95, 0.6, wetness);
	SPECULAR = 0.3 + 0.3 * wetness;
	NORMAL_MAP = mix(texture(detail_normal, uv * 0.16).rgb, rock_n, w_rock);
	NORMAL_MAP_DEPTH = 0.8;
}
