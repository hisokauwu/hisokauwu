// Far trees: a picture of each of the user's tree models (data/vegetation/impostors.png, rendered
// from the model by tools/build_vegetation.gd) on a quad that turns about its vertical axis to the
// camera. MultiMesh rows (MasterVegetation._put): basis x.x / z.z = the quad's width, y.y = its
// height, y.x / y.z = the distances from `focus` (the truck) between which the picture is drawn,
// / 10000 (each species has its own: it starts where the species' lighter model ends); custom
// data = the picture's rectangle in the atlas.
// Level changes cross-fade (veg_dither.gdshaderinc): at its start the picture comes in cell by
// cell (cells fixed on the picture) while the lighter model loses its leaf cards over the same
// zone (VegLibrary.fade_width), at its end it goes the same way before the edge of the loaded
// sectors. Beyond thin_from a share (1 - thin_keep) of the pictures go over thin_span m (no pop
// of every second tree). Each tree's picture is mirrored or
// not and a little lighter or darker (from its position), so a forest is not one picture
// repeated; the per-instance tint (VegLibrary.IMPOSTOR_TINT) matches the pictures to the models
// under the game's light. The normal points mostly up, so the pictures are lit almost the same
// from every side, like the models' crowns.
// world_vertex_coords: the quad is built here from its UV, so the band values never bend it.
shader_type spatial;
render_mode cull_disabled, specular_disabled, world_vertex_coords;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 focus = vec3(0.0);
uniform float thin_from = 1300.0;
uniform float thin_span = 600.0;
uniform float thin_keep = 0.5; // the share of the pictures kept beyond thin_from + thin_span
uniform vec3 tint = vec3(1.0); // on top of the per-instance tint
uniform vec2 band_mul = vec2(1.0); // tree distance (graphics settings): factors on the band's start and end
// (10 Dec 2026) the horizon trees (MasterHorizon, 2.4-5 km): beyond merge_from half of the pictures
// go over merge_span m and the others grow by sqrt(2), so the forest covers the same ground with
// half as many pictures of one or two pixels (no flicker of thousands of specks far away). The
// near pictures keep merge_from far off (never).
uniform float merge_from = 1.0e9;
uniform float merge_span = 900.0;

varying float v_keep;
varying vec2 v_k; // keep fading in / fading out (thinning included)
varying vec2 v_q; // position on the picture (0..1), for the cross-fade cells
varying float v_seed;
varying float v_shade;
varying vec3 v_tint;
// (11 Dec 2026) lit as the models' crowns are (foliage.gdshaderinc: tree_light): the same soft
// wrapped sun, light through the leaves, the crown as one rounded mass (a lit and a shaded side)
// and less sky light at its foot. With a flat, upward normal the pictures followed the sun's
// height and came out 1.2-2 times as bright as the models (more at noon): the trees changed
// colour where the picture took over. The values are the trees' (VegLibrary: CROWN_ROUND,
// foliage.gdshaderinc: wrap, translucency, crown_ao).
uniform float wrap = 0.25;
uniform float translucency = 0.22;
uniform float crown_ao = 0.55;
uniform float crown_round = 0.7;
varying vec3 v_right; // world: the picture's right and the way to the camera
varying vec3 v_fwd;

#include "res://materials/world/veg_dither.gdshaderinc"
#include "res://materials/world/cloud_shadow.gdshaderinc"
#include "res://materials/world/veg_fog.gdshaderinc"

float veg_fade_width(float d) {
	return clamp(d * 0.15, 6.0, 300.0); // as VegLibrary.fade_width
}

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float w = MODEL_MATRIX[0].x;
	float h = MODEL_MATRIX[1].y;
	vec2 band = vec2(MODEL_MATRIX[1].x, MODEL_MATRIX[1].z) * 10000.0 * band_mul;
	float d = veg_dist(o.xz, focus.xz);
	float rnd = fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453);
	v_k = veg_band_keeps(d, band, vec2(veg_fade_width(band.x), veg_fade_width(band.y)));
	// (11 Dec 2026) a roadside row's tree (basis z.y = 1: MasterVegetation.roadside_rows) is never
	// thinned or merged: the rows of four stay whole from the horizon to the truck
	bool row = MODEL_MATRIX[2].y > 0.5;
	if (rnd < 1.0 - thin_keep && !row) {
		v_k.y = min(v_k.y, clamp((thin_from + thin_span - d) / thin_span, 0.0, 1.0));
	}
	float mk = row ? 0.0 : clamp((d - merge_from) / merge_span, 0.0, 1.0);
	if (fract(rnd * 5.71) < 0.5) {
		v_k.y = min(v_k.y, 1.0 - mk);
	} else {
		w *= 1.0 + 0.414 * mk;
		h *= 1.0 + 0.414 * mk;
	}
	v_keep = min(v_k.x, v_k.y);
	v_q = UV;
	v_seed = rnd * 61.7;
	v_shade = 0.92 + 0.16 * fract(rnd * 7.31);
	// the kind's tint (MasterVegetation._put: basis x.y, x.z, z.x; 0 = none)
	v_tint = MODEL_MATRIX[0].y > 0.0 ? vec3(MODEL_MATRIX[0].y, MODEL_MATRIX[0].z, MODEL_MATRIX[2].x) : vec3(1.0);
	vec3 to_cam = CAMERA_POSITION_WORLD - o;
	vec2 flat_dir = normalize(to_cam.xz + vec2(0.0001, 0.0));
	vec3 right = vec3(flat_dir.y, 0.0, -flat_dir.x);
	vec2 q = vec2(UV.x - 0.5, 1.0 - UV.y); // the unit quad: x -0.5…0.5, y 0…1
	VERTEX = o + right * (q.x * w) + vec3(0.0, q.y * h, 0.0);
	NORMAL = vec3(0.0, 1.0, 0.0); // (the fragment's crown normal; for the shadow pass only)
	v_right = right;
	v_fwd = vec3(flat_dir.x, 0.0, flat_dir.y);
	if (v_keep <= 0.0) {
		VERTEX = o;
	}
	vec2 uv = UV;
	if (fract(rnd * 3.17) < 0.5) {
		uv.x = 1.0 - uv.x; // mirrored picture
	}
	UV = INSTANCE_CUSTOM.xy + uv * INSTANCE_CUSTOM.zw;
}

void fragment() {
	vec4 a = texture(atlas, UV);
	// (10 Dec 2026) far away the atlas's small mip levels average the needles and leaves with the
	// gaps between them: cut at a fixed threshold the crowns shrank and the far forests thinned
	// out and went blurry before their band ended. The alpha is sharpened with the mip level
	// (as the models' leaves, foliage_cut.gdshader), so a far picture keeps its crown's outline.
	a.a *= 1.0 + max(textureQueryLod(atlas, UV).y, 0.0) * 0.3;
	// cells of the picture (fixed on it, not on the screen) appear / go one by one
	vec2 cell = floor(v_q * vec2(10.0, 20.0));
	if (veg_fade_cut(v_k, veg_hash(vec3(cell, v_seed)))) {
		discard;
	}
	ALBEDO = a.rgb * tint * v_tint * v_shade * cloud_shade((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	// the crown as one rounded mass seen from the camera (as foliage.gdshaderinc: centre at 0.62
	// of the height, half as wide as tall), the leaves' own normals bent to the sky (crown_light)
	float hq = 1.0 - v_q.y;
	vec2 cq = vec2((v_q.x - 0.5) * 2.0, (hq - 0.62) * 1.2);
	vec3 nc = normalize(v_right * cq.x + vec3(0.0, cq.y * 0.6, 0.0) + v_fwd * sqrt(max(1.0 - dot(cq, cq), 0.05)));
	vec3 nw = normalize(mix(vec3(0.0, 1.0, 0.0), nc, crown_round));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	AO = mix(1.0 - crown_ao, 1.0, hq);
	AO_LIGHT_AFFECT = crown_round * 0.5;
	ALPHA = a.a;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	ROUGHNESS = 0.95;
	FOG = veg_fog(VERTEX);
}


// as foliage.gdshaderinc (tree_light): soft wrapped light, light through the leaves from behind
void light() {
	float ndl = dot(NORMAL, LIGHT);
	float back = max(-ndl, 0.0) * translucency;
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += LIGHT_COLOR * (max((ndl + wrap) / (1.0 + wrap), 0.0) + back) / PI;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (max(ndl, 0.0) * 0.8 + back * 0.5) / PI;
	}
}
