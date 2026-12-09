// Paved lay-by / parking area: asphalt like the roads plus parking bay lines.
// UV = metres in the area's own frame (x across, y along the road).
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D grain_tex : filter_linear_mipmap_anisotropic, repeat_enable; // (anisotropic: the graphics setting)
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 asphalt_dark : source_color = vec3(0.15, 0.15, 0.155);
uniform vec3 asphalt_light : source_color = vec3(0.36, 0.355, 0.35);
uniform vec3 paint : source_color = vec3(0.93, 0.93, 0.9);
uniform vec4 bays = vec4(0.0, 0.0, 0.0, 0.0); // x0, y0, x1, y1 of the bay block (x = bay depth)
uniform float bay_width = 4.5;
uniform float line_width = 0.14;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 w = world_pos.xz;
	float g1 = texture(grain_tex, w * 0.37).r;
	float g2 = texture(grain_tex, w * 0.05).r;
	float mac = texture(macro_tex, w * 0.01).r;
	vec3 col = mix(asphalt_dark, asphalt_light, clamp(g1 * 0.5 + g2 * 0.3 + mac * 0.5 - 0.3, 0.0, 1.0));
	float m = 0.0;
	if (bays.z > bays.x) {
		vec2 uv = UV;
		float inside = step(bays.x, uv.x) * step(uv.x, bays.z) * step(bays.y - 0.1, uv.y) * step(uv.y, bays.w + 0.1);
		float fw = max(fwidth(uv.y), 0.002);
		float ly = mod(uv.y - bays.y + line_width * 0.5, bay_width);
		float lines = 1.0 - smoothstep(line_width - fw, line_width + fw, ly);
		float back = 1.0 - smoothstep(line_width * 0.5 - fw, line_width * 0.5 + fw, abs(uv.x - bays.x));
		m = max(lines, back) * inside;
		m *= smoothstep(0.05, 0.4, texture(grain_tex, w * 0.9).r + 0.3);
	}
	ALBEDO = mix(col, paint, m) * (1.0 - wetness * 0.3);
	ROUGHNESS = mix(mix(0.9, 0.62, m), 0.15, wetness);
	SPECULAR = 0.4;
	NORMAL_MAP = texture(normal_tex, w * 0.37).rgb;
	NORMAL_MAP_DEPTH = 0.6;
}
