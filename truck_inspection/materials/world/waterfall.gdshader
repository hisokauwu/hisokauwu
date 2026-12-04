// Waterfall: an opaque sheet with white streaks running down (scrolling noise), lighter at the lip
// and in the spray at the foot. UV.y = 0 at the lip, 1 at the foot.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 water_col : source_color = vec3(0.32, 0.44, 0.48);
uniform vec3 white_col : source_color = vec3(0.88, 0.92, 0.94);
uniform float speed = 0.9;

void fragment() {
	float n1 = texture(noise_tex, vec2(UV.x * 3.0, UV.y * 0.6 - TIME * speed)).r;
	float n2 = texture(noise_tex, vec2(UV.x * 7.0 + 0.3, UV.y * 1.3 - TIME * speed * 1.6)).r;
	float streak = smoothstep(0.35, 0.75, n1 * 0.6 + n2 * 0.6);
	float spray = smoothstep(0.7, 1.0, UV.y);
	vec3 col = mix(water_col, white_col, clamp(streak * 0.8 + spray * 0.7 + 0.15, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = 0.3;
	SPECULAR = 0.4;
}
