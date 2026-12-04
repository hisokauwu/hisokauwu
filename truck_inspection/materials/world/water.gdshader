// River: opaque water (no transparency or screen reading, cheap on mobile) with moving normals
// and a sky-coloured Fresnel rim.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 deep : source_color = vec3(0.04, 0.10, 0.11);
uniform vec3 rim : source_color = vec3(0.42, 0.52, 0.58);
uniform vec2 flow = vec2(0.0, -0.06);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wpos.xz * 0.045;
	vec3 n1 = texture(normal_tex, uv + TIME * flow).rgb;
	vec3 n2 = texture(normal_tex, uv * 1.9 + TIME * flow * 1.7 + vec2(0.37, 0.11)).rgb;
	NORMAL_MAP = normalize(mix(n1, n2, 0.5));
	NORMAL_MAP_DEPTH = 0.5;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = mix(deep, rim, fres * 0.6);
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
}
