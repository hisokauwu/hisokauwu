// Bark, branches, stems. See foliage.gdshaderinc (bands, the level cross-fade and the light).
// In a cross-fade zone a trunk is drawn by one level or the other (its own random threshold),
// never with holes.
shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://materials/world/foliage.gdshaderinc"

void fragment() {
	if (veg_fade_cut(v_k, v_inst)) {
		discard;
	}
	ALBEDO = foliage_albedo(UV).rgb * cloud_shade((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	ROUGHNESS = 1.0;
	FOG = veg_fog(VERTEX);
	if (tree_light > 0.5) {
		AO = mix(1.0 - crown_ao, 1.0, v_h);
		AO_LIGHT_AFFECT = 0.0;
	}
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
}
