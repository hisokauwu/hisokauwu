// Árboles lejanos y arbustos hechos con planos cruzados y una foto recortada (como en los juegos de móvil).
// Recorte por alfa (rápido y con sombras), luz suave, viento en las copas y tinte por instancia.
// Si lod_start > 0 (árboles), cerca de la cámara se desvanecen y se ve el árbol 3D en su lugar.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float sway = 1.0;
uniform float wind = 0.4;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform vec3 cam_pos = vec3(0.0);
uniform float lod_start = 0.0;
uniform float lod_band = 12.0;

varying float fade;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	fade = 1.0;
	if (lod_start > 0.0) {
		fade = smoothstep(lod_start - lod_band, lod_start + lod_band, distance(cam_pos.xz, origin.xz));
	}
	if (fade <= 0.0) {
		VERTEX = vec3(0.0);
	} else {
		float h = 1.0 - UV.y;                       // 0 en la base, 1 arriba
		float ph = origin.x * 0.11 + origin.z * 0.07;
		float s = sin(TIME * (1.0 + wind * 0.8) + ph) * 0.6 + sin(TIME * 2.9 + ph * 1.7) * 0.25;
		VERTEX.x += s * 0.035 * h * h * sway * (0.35 + wind);
		VERTEX.z += s * 0.025 * h * h * sway * (0.35 + wind);
	}
	// Normal casi vertical: la copa se ilumina como un volumen y no como un cartón
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.6));
}

void fragment() {
	if (fade < 0.999 && hash(FRAGCOORD.xy) <= 1.0 - fade) {
		discard;
	}
	vec4 t = texture(albedo_tex, UV);
	ALBEDO = t.rgb * COLOR.rgb * (1.0 - wetness * 0.2);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ROUGHNESS = mix(0.9, 0.55, wetness);
	SPECULAR = 0.25;
	BACKLIGHT = vec3(0.22, 0.25, 0.15);
}
