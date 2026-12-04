// Driving-area ground: matte grey with a faint 1 m grid and a stronger 10 m grid.
// Lines fade with distance from the camera (avoids shimmering). Cheap: no textures.
shader_type spatial;
render_mode cull_back;

uniform vec3 base_color : source_color = vec3(0.33, 0.34, 0.35);
uniform vec3 line_color : source_color = vec3(0.25, 0.26, 0.27);
uniform float fade_distance = 60.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grid(vec2 p, float cell) {
	vec2 q = p / cell;
	vec2 g = abs(fract(q - 0.5) - 0.5) / fwidth(q);
	return 1.0 - min(min(g.x, g.y), 1.0);
}

void fragment() {
	float d = length(world_pos - CAMERA_POSITION_WORLD);
	float fine = grid(world_pos.xz, 1.0) * (1.0 - smoothstep(fade_distance * 0.25, fade_distance * 0.5, d));
	float coarse = grid(world_pos.xz, 10.0) * (1.0 - smoothstep(fade_distance, fade_distance * 3.0, d));
	ALBEDO = mix(base_color, line_color, max(fine * 0.6, coarse));
	ROUGHNESS = 0.9;
	SPECULAR = 0.25;
}
