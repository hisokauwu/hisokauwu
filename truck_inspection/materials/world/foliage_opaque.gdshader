// Bark, branches, stems. See foliage.gdshaderinc (bands and the level cross-fade).
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://materials/world/foliage.gdshaderinc"

void fragment() {
	if (veg_dither_cut(v_keep, FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = foliage_albedo(UV).rgb;
	ROUGHNESS = roughness;
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
}
