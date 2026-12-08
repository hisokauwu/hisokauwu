// Leaves, needles, grass: cut out with discard (no sorting, opaque pipeline), both sides, no
// normal map. See foliage.gdshaderinc (bands, the level cross-fade and the light).
// Not ALPHA + ALPHA_SCISSOR_THRESHOLD from a uniform: with the Mobile renderer and sky lighting
// that drew every leaf black (tested: tools render, 2026-12-06). No normal map: the leaf cards'
// tangents are not usable and the flat cards gain little from it (one texture read less).
// Far away the leaf texture's small mip levels average the leaf edges into half-transparent
// texels; cut at a fixed threshold the cards then thin out and flicker as they move. The alpha is
// sharpened with the mip level (as alpha-to-coverage tools do), so the crowns keep their fill.
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform float alpha_cut = 0.5;
#include "res://materials/world/foliage.gdshaderinc"

void fragment() {
	vec4 a = foliage_albedo(UV);
	if (has_tex) {
		float lod = textureQueryLod(albedo_tex, UV).y;
		a.a *= 1.0 + max(lod, 0.0) * 0.25;
	}
	if (a.a < alpha_cut || veg_fade_cut(v_k, v_tri)) {
		discard;
	}
	ALBEDO = a.rgb * cloud_shade((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	ROUGHNESS = 1.0;
	FOG = veg_fog(VERTEX);
	if (tree_light > 0.5) {
		// the leaf cards' own normals point every way: bent towards the sky, both sides alike
		NORMAL = normalize(NORMAL * (FRONT_FACING ? 1.0 : -1.0) + (VIEW_MATRIX * vec4(0.0, crown_light, 0.0, 0.0)).xyz);
		// (trees and bushes) the crown's rounded volume: a lit side and a shaded side, like a real tree
		NORMAL = normalize(mix(NORMAL, v_crown, crown_round));
		AO = mix(1.0 - crown_ao, 1.0, v_h);
		AO_LIGHT_AFFECT = crown_round * 0.5; // the lower crown also a little darker in the sun
	}
}
