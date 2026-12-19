// (19 Dec 2026) Dirt road surface (the owner's green roads): the Poly Haven dirt (the terrain's
// bare-ground texture) in the road's UVs, compacted and a little darker in the two wheel tracks,
// no markings. UV.x = metres across from the left edge, UV.y = metres along the road.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D dirt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable; // rgb colour, a height
uniform sampler2D dirt_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float half_width = 4.0;
uniform float tile = 3.5; // metres per texture repeat
uniform vec3 tint : source_color = vec3(0.78, 0.7, 0.6);
instance uniform float depth_rank = 0.0;

void vertex() {
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vp.xyz *= 1.0 - depth_rank * 2.5e-4;
	POSITION = PROJECTION_MATRIX * vp;
}

void fragment() {
	vec2 uv = UV / tile;
	vec4 d = texture(dirt_tex, uv);
	// two wheel tracks, 1.1 m either side of the middle: packed, darker, smoother
	float x = UV.x - half_width;
	float track = 1.0 - smoothstep(0.25, 0.65, abs(abs(x) - 1.1));
	vec3 col = d.rgb * tint * (1.0 - 0.18 * track);
	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.85, track);
	NORMAL_MAP = texture(dirt_nrm, uv).rgb;
	NORMAL_MAP_DEPTH = mix(1.0, 0.4, track);
}
