// (round 19) The leaves of the shadow level (VegLibrary: the lighter copy drawn only into the sun's
// shadow map, out to shadow_reach). The same vertices as foliage_cut (foliage.gdshaderinc: wind,
// band, cross-fade), so the shadow sways and fades exactly as before; the fragment keeps only what
// the shadow map uses: the leaf's outline (the same alpha, the same sharpening with the mip level,
// the same cut) and the cross-fade. No colour, light, fog or cloud work, and the texture is read
// without anisotropic filtering (FOLIAGE_SHADOW). Measured in the dense forest (docs/informes,
// round 19): the shadow level was the largest part of the frame there.
shader_type spatial;
render_mode cull_disabled, specular_disabled, unshaded, shadows_disabled;
uniform float alpha_cut = 0.5;
// (round 22) the outline read one mip level smaller (a quarter of the texture's bytes per read):
// the shadow map's texel (1.5 to 10 cm, VegLibrary.set_shadow_mip_bias) is larger than the leaf
// texture's texel at the level it would use, so the outline it keeps is the same. The sharpening
// below follows the level read. 0: as before (the phone test's A/B "leaf_mip_off").
uniform float mip_bias = 1.0;
#define FOLIAGE_SHADOW
#include "res://materials/world/foliage.gdshaderinc"

void fragment() {
	float a = has_tex ? texture(albedo_tex, UV, mip_bias).a * albedo_color.a : albedo_color.a;
	if (has_tex) {
		float lod = textureQueryLod(albedo_tex, UV).y + mip_bias;
		a *= 1.0 + max(lod, 0.0) * 0.25;
	}
	if (a < alpha_cut || veg_fade_cut(v_k, v_tri)) {
		discard;
	}
	ALBEDO = vec3(0.0);
}
