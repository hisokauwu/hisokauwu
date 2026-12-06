// Leaves, needles, grass: cut out with discard (no sorting, opaque pipeline), both sides, no
// normal map. See foliage.gdshaderinc (bands and the level cross-fade).
// Not ALPHA + ALPHA_SCISSOR_THRESHOLD from a uniform: with the Mobile renderer and sky lighting
// that drew every leaf black (tested: tools render, 2026-12-06). No normal map: the leaf cards'
// tangents are not usable and the flat cards gain little from it (one texture read less).
// Far away the leaf texture's small mip levels average the leaf edges into half-transparent
// texels; cut at a fixed threshold the cards then thin out and flicker as they move. The alpha is
// sharpened with the mip level (as alpha-to-coverage tools do), so the crowns keep their fill.
// Lighting: the leaf cards' own normals point every way (half of them away from the sun and sky),
// which drew the crowns almost black-green in the game's light and twice as dark as the far
// pictures of the same trees. For the trees and bushes the normal is bent towards the sky (as
// foliage shaders do), so a crown is lit as a whole and keeps the colours of the model's own
// textures at every level. Grass and plants (no far picture) keep their own normals.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float alpha_cut = 0.5;
uniform float crown_light = 0.0; // how far the normal is bent to the sky (trees: VegLibrary.CROWN_LIGHT)
#include "res://materials/world/foliage.gdshaderinc"

void fragment() {
	vec4 a = foliage_albedo(UV);
	if (has_tex) {
		float lod = textureQueryLod(albedo_tex, UV).y;
		a.a *= 1.0 + max(lod, 0.0) * 0.25;
	}
	if (a.a < alpha_cut || veg_dither_cut(v_keep, FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = a.rgb;
	ROUGHNESS = roughness;
	if (crown_light > 0.0) {
		NORMAL = normalize(NORMAL * (FRONT_FACING ? 1.0 : -1.0) + (VIEW_MATRIX * vec4(0.0, crown_light, 0.0, 0.0)).xyz);
		SPECULAR = 0.25;
	}
}
