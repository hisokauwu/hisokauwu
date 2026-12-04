// Neutral inspection floor: matte grey with a faint 1 m grid (scale reference) that fades out.
shader_type spatial;
render_mode cull_back;

uniform vec3 base_color : source_color = vec3(0.34, 0.35, 0.37);
uniform vec3 line_color : source_color = vec3(0.24, 0.25, 0.27);
uniform float fade_radius = 14.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 g = abs(fract(world_pos.xz - 0.5) - 0.5) / fwidth(world_pos.xz);
	float line = 1.0 - min(min(g.x, g.y), 1.0);
	float fade = 1.0 - smoothstep(fade_radius * 0.5, fade_radius, length(world_pos.xz));
	ALBEDO = mix(base_color, line_color, line * fade);
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
}
