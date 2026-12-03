// Mechones de hierba con viento.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D blades : source_color, filter_linear_mipmap;
uniform float wind = 1.0;

void vertex() {
	float h = 1.0 - UV.y;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = sin(TIME * 1.9 + wp.x * 0.35 + wp.z * 0.21) + 0.4 * sin(TIME * 3.7 + wp.z * 0.9);
	VERTEX.x += sway * 0.08 * h * h * wind;
	VERTEX.z += sway * 0.05 * h * h * wind;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec4 t = texture(blades, UV);
	vec3 col = t.rgb * (0.8 + 0.35 * COLOR.r);
	// Matas secas (amarillentas) donde el terreno tiene hierba seca
	col = mix(col, vec3(dot(col, vec3(0.4, 0.5, 0.1))) * vec3(1.35, 1.15, 0.62), COLOR.g * 0.85);
	ALBEDO = col;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.9;
	BACKLIGHT = vec3(0.25, 0.3, 0.1);
}
