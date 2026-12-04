// Pitched roofs: tile courses from UV.y (metres down the slope), colour per building.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D grain_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 roof_color : source_color = vec3(0.45, 0.18, 0.12);
uniform float course = 0.34;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float g = texture(grain_tex, wpos.xz * 0.5 + wpos.yy * 0.3).r;
	float row = mod(UV.y, course) / course;
	float groove = smoothstep(0.0, 0.18, row);
	float tile = mod(UV.x + step(0.5, mod(floor(UV.y / course), 2.0)) * 0.12, 0.24) / 0.24;
	float seam = smoothstep(0.0, 0.08, tile) * smoothstep(1.0, 0.92, tile);
	ALBEDO = roof_color * (0.65 + 0.35 * groove) * (0.85 + 0.15 * seam) * (0.88 + g * 0.24);
	ROUGHNESS = 0.8;
}
