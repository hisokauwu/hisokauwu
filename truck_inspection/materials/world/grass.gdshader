// Grass blades (double sided); otherwise the same as foliage.gdshader. Trees, bushes and grass (vertex-coloured procedural meshes in MultiMeshes). Light wind sway
// weighted by COLOR.a; per-instance colour variation from the instance position.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

uniform float wind = 0.12;
uniform float tint_amount = 0.22;
uniform vec3 backlight_color : source_color = vec3(0.10, 0.14, 0.03);

varying float tint;

void vertex() {
	vec3 inst = MODEL_MATRIX[3].xyz;
	float h = fract(sin(dot(inst.xz, vec2(12.9898, 78.233))) * 43758.5453);
	tint = h;
	float sway = sin(TIME * 1.4 + inst.x * 0.11 + inst.z * 0.07) * wind * COLOR.a;
	VERTEX.x += sway * VERTEX.y * 0.12;
	VERTEX.z += sway * VERTEX.y * 0.08;
}

void fragment() {
	vec3 c = COLOR.rgb * (1.0 - tint_amount * 0.5 + tint * tint_amount);
	c.r *= 0.92 + tint * 0.16;
	ALBEDO = c;
	ROUGHNESS = 0.85;
	BACKLIGHT = backlight_color * COLOR.a;
}
