// Shared by foliage_cut / foliage_opaque: the user's vegetation materials (their own textures and
// colours) on MultiMesh instances, drawn for instances whose base lies in the band [band.x,
// band.y) metres (horizontal) from `focus` (the truck). At each band edge there is a cross-fade
// zone `fade` m wide (fade.x at band.x, fade.y at band.y): the level ending there loses its leaf
// cards one by one while the next level gains its own (veg_dither.gdshaderinc, anchored to the
// tree), so a tree changes level without a pop and is never missing. Instances outside
// band ± fade/2 collapse to a point.
//
// Light (trees and bushes, `tree_light` 1): a custom light() so the crowns look the same at every
// distance and keep their own greens: soft wrapped light through the crown, light shining
// through backlit leaves (in the leaf's own colour), no glossy highlight, and no shadow received
// from the sun (the sun's shadow map reaches only 35 m from the camera: a crown going dark when
// it came within 35 m was a sudden brightness change while driving, and the far levels never
// had it). Self-shading comes from the height in the crown instead (lower and inner parts get
// less sky light). Grass and plants (`tree_light` 0) take the sun's shadow like the ground.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform bool has_tex = true;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_normal = false;
uniform float roughness = 0.85;
uniform vec2 band = vec2(0.0, 100000.0);
uniform vec2 fade = vec2(0.0, 0.0);
uniform vec3 focus = vec3(0.0);
uniform float tree_light = 0.0;
uniform float crown_light = 0.0; // normal bent towards the sky by this much (trees)
uniform float saturation = 1.0; // colour of the texture kept, a little richer for the leaves
uniform float wrap = 0.5;
uniform float translucency = 0.35;
uniform float crown_ao = 0.45; // sky light at the foot of the crown: 1 - crown_ao

varying float v_keep;
varying vec2 v_k; // keep fading in / fading out
varying flat float v_tri; // random per triangle (leaf card): the cross-fade
varying float v_inst; // random per instance: the cross-fade of trunks and branches
varying float v_h; // height in the model (0 foot, 1 top)

#include "res://materials/world/veg_dither.gdshaderinc"

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float d = distance(o.xz, focus.xz);
	v_k = veg_band_keeps(d, band, fade);
	v_keep = min(v_k.x, v_k.y);
	v_tri = veg_hash(VERTEX * 97.0 + o);
	v_inst = veg_hash(o * 1.37);
	v_h = clamp(VERTEX.y, 0.0, 1.0);
	if (v_keep <= 0.0) {
		VERTEX = vec3(0.0);
	}
}

vec4 foliage_albedo(vec2 uv) {
	vec4 a = has_tex ? texture(albedo_tex, uv) * albedo_color : albedo_color;
	float l = dot(a.rgb, vec3(0.2126, 0.7152, 0.0722));
	a.rgb = max(mix(vec3(l), a.rgb, saturation), vec3(0.0));
	return a;
}

const float HEADLIGHT_ON_LEAVES = 0.33; // share of a headlight / lamp that the leaves take

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (tree_light > 0.5) {
		float diff = max((ndl + wrap) / (1.0 + wrap), 0.0);
		float back = max(-ndl, 0.0) * translucency;
		if (LIGHT_IS_DIRECTIONAL) {
			// the sun / moon: ATTENUATION is the shadow only, not used (see above)
			DIFFUSE_LIGHT += LIGHT_COLOR * (diff + back) / PI;
		} else {
			// headlights, lamps: their distance fall-off and cone (ATTENUATION) count. Without it
			// every leaf within a headlight's range was lit at full strength, cone or not: the
			// woods and bushes glared white at night.
			// Leaf cards and plant blades face the truck, the ground beside them is lit at a grazing
			// angle: at full strength they glowed yellow in the dark (phone, 8 Dec 2026). A third.
			DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (max(ndl, 0.0) * 0.8 + back * 0.3) * (HEADLIGHT_ON_LEAVES / PI);
		}
	} else if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += LIGHT_COLOR * max(ndl, 0.0) * ATTENUATION / PI;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * max(ndl, 0.0) * ATTENUATION * (HEADLIGHT_ON_LEAVES / PI);
	}
}
