// Leaves, needles, grass: cut out with discard (no sorting, opaque pipeline), both sides, no
// normal map. See foliage.gdshaderinc.
// Not ALPHA + ALPHA_SCISSOR_THRESHOLD from a uniform: with the Mobile renderer and sky lighting
// that drew every leaf black (tested: tools render, 2026-12-06). No normal map: the leaf cards'
// tangents are not usable and the flat cards gain little from it (one texture read less).
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float alpha_cut = 0.5;
#include "res://materials/world/foliage.gdshaderinc"

void fragment() {
	vec4 a = foliage_albedo(UV);
	if (a.a < alpha_cut) {
		discard;
	}
	ALBEDO = a.rgb;
	ROUGHNESS = roughness;
}
