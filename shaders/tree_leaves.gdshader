// Copas de los árboles 3D: racimos de hojas (tarjetas con transparencia) repartidos en una copa redondeada.
// Las normales salen del centro de la copa, así se ilumina como un volumen y no como cartones planos.
// Nivel de detalle: lejos de la cámara (lod_dist) el árbol 3D se desvanece con un tramado y aparece
// su versión ligera (foto en planos cruzados, foliage.gdshader).
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 cam_pos = vec3(0.0);
uniform float lod_dist = 120.0;
uniform float lod_band = 12.0;
uniform float wind = 0.4;
uniform float sway = 1.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying float fade;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float d = distance(cam_pos.xz, o.xz);
	fade = 1.0 - smoothstep(lod_dist - lod_band, lod_dist + lod_band, d);
	if (fade <= 0.0) {
		VERTEX = vec3(0.0);
	} else {
		float h = clamp(VERTEX.y, 0.0, 1.2);
		float ph = o.x * 0.11 + o.z * 0.07;
		float w = 0.35 + wind;
		float s = sin(TIME * (1.0 + wind * 0.8) + ph) * 0.6 + sin(TIME * 2.7 + ph * 1.7 + VERTEX.x * 5.0) * 0.25;
		float flutter = sin(TIME * 8.0 + dot(VERTEX, vec3(23.0, 17.0, 31.0))) * 0.004 * w;
		VERTEX.x += s * 0.018 * h * h * sway * w + flutter;
		VERTEX.z += s * 0.012 * h * h * sway * w + flutter;
		VERTEX.y += flutter * 0.5;
	}
}

void fragment() {
	if (fade < 0.999 && hash(FRAGCOORD.xy) > fade) {
		discard;
	}
	vec4 t = texture(albedo_tex, UV);
	ALBEDO = t.rgb * COLOR.rgb * (1.0 - wetness * 0.2);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = mix(0.85, 0.5, wetness);
	SPECULAR = 0.3;
	BACKLIGHT = vec3(0.25, 0.3, 0.14);
}
