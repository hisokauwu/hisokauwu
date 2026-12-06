// Shared by foliage_cut / foliage_opaque: the user's vegetation materials (their own textures and
// colours) on MultiMesh instances, drawn for instances whose base lies in the band [band.x,
// band.y) metres (horizontal) from `focus` (the truck). At each band edge there is a cross-fade
// zone `fade` m wide (fade.x at band.x, fade.y at band.y): the level ending there dissolves out
// pixel by pixel (ordered dither) while the next level dissolves in with the complementary
// pattern, so a tree changes level without a pop and is never missing; outside the zones a tree
// is drawn by one level only. Instances outside band ± fade/2 collapse to a point.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform bool has_tex = true;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_normal = false;
uniform float roughness = 0.85;
uniform vec2 band = vec2(0.0, 100000.0);
uniform vec2 fade = vec2(0.0, 0.0);
uniform vec3 focus = vec3(0.0);

varying float v_keep;

#include "res://materials/world/veg_dither.gdshaderinc"

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float d = distance(o.xz, focus.xz);
	v_keep = veg_band_keep(d, band, fade);
	if (v_keep <= 0.0) {
		VERTEX = vec3(0.0);
	}
}

vec4 foliage_albedo(vec2 uv) {
	return has_tex ? texture(albedo_tex, uv) * albedo_color : albedo_color;
}
