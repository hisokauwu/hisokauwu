// Overlay pass drawn on top of the selected material's surfaces (material inspection).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;

uniform vec4 tint : source_color = vec4(1.0, 0.55, 0.1, 1.0);

void fragment() {
	float pulse = 0.55 + 0.45 * sin(TIME * 4.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = tint.rgb * (0.25 + 0.75 * rim) * pulse;
}
