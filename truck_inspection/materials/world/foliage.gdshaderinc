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
// from the sun (the sun's shadow map reaches 90 m from the camera: a crown going dark when it came
// within it was a sudden brightness change while driving, the far levels never had it, and the
// small leaf cards shimmered in it). The plants do cast their shadow on the ground. Self-shading comes from the height in the crown instead (lower and inner parts get
// less sky light). Grass and plants (`tree_light` 0) take the sun's shadow like the ground.
#ifdef FOLIAGE_SHADOW
// (round 19) the shadow level's leaves (foliage_shadow.gdshader): only the leaf's outline is used,
// read without anisotropic filtering (the sun sees most leaf cards edge-on: up to 16 texture reads
// per shadow-map texel for the same outline)
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
#else
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
#endif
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
uniform float saturation = 1.0; // colour of the texture kept (VegLibrary.SATURATION)
uniform vec3 leaf_tint = vec3(1.0); // darker, deeper green of the leaves (VegLibrary.LEAF_TINT)
uniform float wrap = 0.25; // (0.5, then 0.35 until 8 Dec 2026: crowns looked flat, lit the same all round; the shaded side is now deeper)
uniform float translucency = 0.22; // light through the leaves from behind (was 0.35: crowns glowed light green against the sun)
uniform float crown_ao = 0.55; // sky light at the foot of the crown: 1 - crown_ao
uniform float crown_round = 0.0; // leaf normals turned this much towards the crown's rounded shape (trees, bushes)
// Wind (8 Dec 2026): the plant bends with the wind, more towards its top (the models are one unit
// high: VERTEX.y 0 at the foot, 1 at the top), in gusts that travel across the land; leaf cards
// also flutter a little on their own. In model units, so a tall tree sways more than a bush.
uniform float wind_sway = 0.022; // bend at the top (model units) in a mean gust
uniform float wind_flutter = 0.0; // leaves' own quick movement (model units; leaf cards only)
uniform vec2 wind_dir = vec2(0.8, 0.6); // where the wind blows to (world XZ)

#include "res://materials/world/cloud_shadow.gdshaderinc"
#include "res://materials/world/veg_fog.gdshaderinc"
varying float v_keep;
varying vec2 v_k; // keep fading in / fading out
varying flat float v_tri; // random per triangle (leaf card): the cross-fade
varying float v_inst; // random per instance: the cross-fade of trunks and branches
varying float v_h; // height in the model (0 foot, 1 top)
varying vec3 v_crown; // view-space normal of the crown as one rounded mass (crown_round)

#include "res://materials/world/veg_dither.gdshaderinc"

#ifdef FOLIAGE_SHADOW
// (round 21) Only the plants whose shadow can fall on what the camera sees are drawn into the
// sun's shadow map. Godot fits each shadow split around a sphere holding the camera's slice of
// view: a square much larger than the part seen, so the leaves beside and behind the camera were
// drawn into it too (the phone: the shadow level's leaves ~7 ms of GPU in the dense forest, all of
// it filling the shadow map). Here the plant's bounding sphere is swept along the sun's light down
// to the ground below it; if that whole volume is outside one plane of the camera's view (its four
// sides, behind the camera, or beyond the shadow's distance), with a margin for a frame's movement,
// its triangles collapse to a point and fill nothing. Set every frame by ShadowViewCull (the
// camera's planes, world space, normals pointing out of the view); shc_on 0 = off.
global uniform float shc_on;
global uniform vec4 shc_p0;
global uniform vec4 shc_p1;
global uniform vec4 shc_p2;
global uniform vec4 shc_p3;
global uniform vec4 shc_p4; // behind the camera
global uniform vec4 shc_p5; // beyond the shadow's distance
global uniform vec4 shc_light; // xyz: where the sun's light goes (down), w: the margin (m)
// (ShadowViewCull._send_splits) half size of the first split's square, of the second's, the depth
// where the second starts, on (w > 0.5): each split only gets the plants whose shadow can fall on
// its own depth range of the view
global uniform vec4 shc_split;

bool shc_outside(vec4 pl, vec3 a, vec3 b, float r) {
	return dot(pl.xyz, a) - pl.w > r && dot(pl.xyz, b) - pl.w > r;
}

bool shc_casts_into_view(vec3 o, float h, float split_hs) {
	vec3 c = o + vec3(0.0, 0.55 * h, 0.0); // the middle of the plant (models 1 high, crowns ~0.6 wide)
	float r = 0.7 * h + shc_light.w;
	// down to 12 m below its foot (slopes), along the light; at most 150 m
	float drop = 0.55 * h + 12.0;
	vec3 e = c + shc_light.xyz * min(drop / max(-shc_light.y, 0.08), 150.0);
	vec4 near_p = shc_p4;
	vec4 far_p = shc_p5;
	if (shc_split.w > 0.5) {
		bool first = abs(split_hs - shc_split.x) < 0.12 * shc_split.x;
		bool second = abs(split_hs - shc_split.y) < 0.12 * shc_split.y;
		if (shc_split.w > 1.5) { // (the tests: 2 = nothing in the first split, 3 = nothing in the second)
			return !((first && shc_split.w < 2.5) || (second && shc_split.w > 2.5));
		}
		if (first && !second) {
			// the first split: depths up to where the second starts (shc_p5 is at the shadow's end)
			far_p.w -= (shc_p5.w + shc_p4.w) - shc_split.z; // (p5.w + p4.w = the shadow's distance)
		} else if (second && !first) {
			near_p.w -= shc_split.z;
		}
	}
	return !(shc_outside(shc_p0, c, e, r) || shc_outside(shc_p1, c, e, r) || shc_outside(shc_p2, c, e, r)
		|| shc_outside(shc_p3, c, e, r) || shc_outside(near_p, c, e, r) || shc_outside(far_p, c, e, r));
}
#endif

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
#ifdef FOLIAGE_SHADOW
	// a plant whose shadow is not seen: every vertex to one point (nothing drawn), and none of the
	// wind's work below
	if (shc_on > 0.5 && !shc_casts_into_view(o, length(MODEL_MATRIX[1].xyz), 1.0 / PROJECTION_MATRIX[0][0])) {
		VERTEX = vec3(0.0);
		v_k = vec2(0.0);
		v_keep = 0.0;
		v_tri = 0.0;
		v_inst = 0.0;
		v_h = 0.0;
		v_crown = vec3(0.0, 1.0, 0.0);
	} else {
#endif
	float d = veg_dist(o.xz, focus.xz);
	v_k = veg_band_keeps(d, band, fade);
	v_keep = min(v_k.x, v_k.y);
	v_tri = veg_hash(VERTEX * 97.0 + o);
	v_inst = veg_hash(o * 1.37);
	v_h = clamp(VERTEX.y, 0.0, 1.0);
	// the crown as one rounded volume around its middle (models are 1 high, crowns about half as
	// wide as tall): the side towards the sun lit, the far side and the underside in shade
	vec3 cn = VERTEX - vec3(0.0, 0.62, 0.0);
	cn.y *= 0.6;
	v_crown = normalize((MODELVIEW_MATRIX * vec4(cn, 0.0)).xyz);
	// wind: a gust wave crossing the land (about 60 m long, at 7 m/s), the plant's own rocking and
	// the leaves' flutter; bent mostly downwind, with a little side to side
	float ph = v_inst * 6.2831;
	float gust = 0.6 + 0.4 * sin(dot(o.xz, wind_dir) * 0.105 - TIME * 0.73 + ph * 0.15);
	float rock = sin(TIME * 1.35 + ph) * 0.55 + sin(TIME * 2.9 + ph * 1.7) * 0.25;
	float bend = wind_sway * v_h * v_h * gust * (0.65 + rock);
	vec2 side = vec2(-wind_dir.y, wind_dir.x) * sin(TIME * 1.1 + ph * 2.3) * 0.35;
	// the wind in world XZ, into the model's own axes (the instance may be turned and scaled)
	// (rotation and scale only: the transpose over the squared scale is the inverse)
	vec3 wdir_m = transpose(mat3(MODEL_MATRIX)) * vec3(wind_dir.x + side.x, 0.0, wind_dir.y + side.y) / max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 1e-4);
	wdir_m.y = 0.0;
	VERTEX += wdir_m * length(MODEL_MATRIX[1].xyz) * bend;
	VERTEX += vec3(sin(TIME * 7.0 + v_tri * 40.0), sin(TIME * 8.3 + v_tri * 29.0) * 0.5, cos(TIME * 6.1 + v_tri * 33.0)) * wind_flutter * v_h * gust;
	if (v_keep <= 0.0) {
		VERTEX = vec3(0.0);
	}
#ifdef FOLIAGE_SHADOW
	}
#endif
}

vec4 foliage_albedo(vec2 uv) {
	vec4 a = has_tex ? texture(albedo_tex, uv) * albedo_color : albedo_color;
	float l = dot(a.rgb, vec3(0.2126, 0.7152, 0.0722));
	a.rgb = max(mix(vec3(l), a.rgb, saturation), vec3(0.0)) * leaf_tint;
	return a;
}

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
			DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (max(ndl, 0.0) * 0.8 + back * 0.5) / PI;
		}
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * max(ndl, 0.0) * ATTENUATION / PI;
	}
}
