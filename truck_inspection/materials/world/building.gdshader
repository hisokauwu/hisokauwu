// Building walls: plaster / cladding with a window grid computed from the wall UVs (metres:
// x along the wall, y up). COLOR.g = 1 where windows are allowed. Windows glow at night.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D grain_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 wall_color : source_color = vec3(0.78, 0.74, 0.66);
uniform vec3 frame_color : source_color = vec3(0.2, 0.2, 0.21);
uniform vec3 glass_color : source_color = vec3(0.10, 0.13, 0.15);
uniform vec3 lit_color : source_color = vec3(1.0, 0.78, 0.45);
uniform vec2 window_size = vec2(1.3, 1.3);
uniform vec2 window_spacing = vec2(3.2, 3.4);
uniform float sill = 0.95;
uniform float night = 0.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float g = texture(grain_tex, (wpos.xz + wpos.yy) * 0.6).r;
	vec3 wall = wall_color * (0.9 + g * 0.18);
	vec2 cell = vec2(mod(UV.x, window_spacing.x) - window_spacing.x * 0.5, mod(UV.y, window_spacing.y) - sill);
	vec2 id = floor(vec2(UV.x / window_spacing.x, UV.y / window_spacing.y));
	float win = step(abs(cell.x), window_size.x * 0.5) * step(0.0, cell.y) * step(cell.y, window_size.y) * step(0.5, COLOR.g);
	float fr = step(abs(cell.x), window_size.x * 0.5 + 0.08) * step(-0.08, cell.y) * step(cell.y, window_size.y + 0.08) * step(0.5, COLOR.g);
	float lit = step(0.45, fract(sin(dot(id + floor(wpos.xz * 0.05), vec2(41.3, 17.7))) * 9137.1));
	vec3 col = mix(wall, frame_color, fr);
	col = mix(col, glass_color, win);
	ALBEDO = col;
	ROUGHNESS = mix(0.88, 0.08, win);
	METALLIC = win * 0.2;
	EMISSION = lit_color * win * lit * night * 1.6;
}
