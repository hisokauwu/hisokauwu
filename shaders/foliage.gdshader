// Árboles y arbustos hechos con planos cruzados y una foto recortada (como en los juegos de móvil).
// Recorte por alfa (rápido y con sombras), luz suave, viento en las copas y tinte por instancia.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float sway = 1.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	float h = 1.0 - UV.y;                       // 0 en la base, 1 arriba
	vec3 origin = MODEL_MATRIX[3].xyz;
	float ph = origin.x * 0.11 + origin.z * 0.07;
	float s = sin(TIME * 1.3 + ph) * 0.6 + sin(TIME * 2.9 + ph * 1.7) * 0.25;
	VERTEX.x += s * 0.035 * h * h * sway;
	VERTEX.z += s * 0.025 * h * h * sway;
	// Normal casi vertical: la copa se ilumina como un volumen y no como un cartón
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.6));
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	ALBEDO = t.rgb * COLOR.rgb * (1.0 - wetness * 0.2);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ROUGHNESS = mix(0.9, 0.55, wetness);
	SPECULAR = 0.25;
	BACKLIGHT = vec3(0.22, 0.25, 0.15);
}
