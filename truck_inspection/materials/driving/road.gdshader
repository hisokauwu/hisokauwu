// Test road: dark asphalt with white edge lines and a dashed centre line, drawn from UVs
// (one plane, no textures). UV.x across the road (0..1), UV.y along it scaled by uv1 (metres).
shader_type spatial;
render_mode cull_back;

uniform vec3 asphalt : source_color = vec3(0.17, 0.175, 0.18);
uniform vec3 paint : source_color = vec3(0.85, 0.85, 0.82);
uniform float width_m = 12.0;
uniform float length_m = 1000.0;
uniform float line_w = 0.15;
uniform float dash = 4.0;
uniform float gap = 8.0;

void fragment() {
	float x = UV.x * width_m;
	float y = UV.y * length_m;
	float aa = fwidth(x) * 1.2;
	float edge = 1.0 - smoothstep(line_w - aa, line_w + aa, min(abs(x - 0.4), abs(x - (width_m - 0.4))));
	float centre = 1.0 - smoothstep(line_w * 0.5 - aa, line_w * 0.5 + aa, abs(x - width_m * 0.5));
	centre *= step(mod(y, dash + gap), dash);
	float m = max(edge, centre);
	ALBEDO = mix(asphalt, paint, m);
	ROUGHNESS = mix(0.88, 0.7, m);
	SPECULAR = 0.3;
}
