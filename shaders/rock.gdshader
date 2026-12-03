// Rocas 3D: textura de roca proyectada en tres planos (no se estira), musgo en las caras de arriba,
// tinte por instancia y aspecto mojado con lluvia.
shader_type spatial;

uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float moss_amount : hint_range(0.0, 1.0) = 0.4;
uniform float tex_scale = 0.22;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 wpos;
varying vec3 wnrm;

vec3 tri(sampler2D t, vec3 p, vec3 w) {
	return texture(t, p.zy).rgb * w.x + texture(t, p.xz).rgb * w.y + texture(t, p.xy).rgb * w.z;
}

vec3 tri_n(sampler2D t, vec3 p, vec3 w) {
	return texture(t, p.zy).rgb * w.x + texture(t, p.xz).rgb * w.y + texture(t, p.xy).rgb * w.z;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 w = pow(abs(wnrm), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 p = wpos * tex_scale;
	vec3 c = tri(rock_tex, p, w) * COLOR.rgb;
	// Musgo donde la roca mira hacia arriba; el dibujo de la propia roca hace el borde irregular
	float lum = dot(c, vec3(0.33));
	float m = smoothstep(0.35, 0.8, wnrm.y + (lum - 0.4) * 0.6) * moss_amount;
	if (m > 0.001) {
		c = mix(c, tri(moss_tex, p * 1.3, w), m);
	}
	ALBEDO = c * (1.0 - wetness * 0.35);
	ROUGHNESS = mix(0.92, 0.45, wetness);
	SPECULAR = 0.35 + 0.25 * wetness;
	NORMAL_MAP = tri_n(rock_normal, p, w);
	NORMAL_MAP_DEPTH = 1.0;
}
