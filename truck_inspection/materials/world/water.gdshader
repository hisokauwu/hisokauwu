// River and lake surface: opaque water (no transparency or screen reading, cheap on mobile) with
// moving wave normals.
// (12 Dec 2026) Its colour and texture are the owner's water texture at every distance, and the
// sky's reflection is kept soft far away (water_look.gdshaderinc), so far water no longer turns
// flat cyan or white; the clouds' shadows drift over it as over the land.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://materials/world/water_look.gdshaderinc"
#include "res://materials/world/cloud_shadow.gdshaderinc"

uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec2 flow = vec2(0.0, -0.06);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float d = length(VERTEX);
	vec2 uv = wpos.xz * 0.045;
	vec3 n1 = texture(normal_tex, uv + TIME * flow).rgb;
	vec3 n2 = texture(normal_tex, uv * 1.9 + TIME * flow * 1.7 + vec2(0.37, 0.11)).rgb;
	NORMAL_MAP = normalize(mix(n1, n2, 0.5));
	NORMAL_MAP_DEPTH = water_normal_depth(d);
	ALBEDO = water_albedo(wpos.xz, d) * cloud_shade(wpos);
	ROUGHNESS = water_roughness(d);
	SPECULAR = 0.5;
}
