// Tronco y ramas de los árboles 3D (corteza que se repite). Mismo nivel de detalle que las copas.
shader_type spatial;

uniform sampler2D bark_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 cam_pos = vec3(0.0);
uniform float lod_dist = 120.0;
uniform float lod_band = 12.0;
uniform float wind = 0.4;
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
		float s = sin(TIME * (1.0 + wind * 0.8) + ph) * 0.6;
		VERTEX.x += s * 0.012 * h * h * (0.35 + wind);
		VERTEX.z += s * 0.008 * h * h * (0.35 + wind);
	}
}

void fragment() {
	if (fade < 0.999 && hash(FRAGCOORD.xy) > fade) {
		discard;
	}
	vec3 b = texture(bark_tex, UV).rgb;
	ALBEDO = b * mix(vec3(1.0), COLOR.rgb, 0.25) * (1.0 - wetness * 0.35);
	ROUGHNESS = mix(0.95, 0.55, wetness);
	SPECULAR = 0.2;
}
