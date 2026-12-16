// (shared body: alpine_terrain.gdshader, and the horizon terrain with HORIZON defined)
// Ground of the Swiss Alps world. The large-scale colour is IMAGE 1 itself (data/swiss_map/
// terrain_color.png: the reference landscape with its drawn roads and symbols painted out), so the
// 3D world keeps the reference's greens, dark forests, grey rock, snow and blue water where the
// image has them. Close up, noise detail, rock on steep slopes and snow on high, flat-enough ground
// are added.
// Vertex colour: r dirt / gravel (verges), g forest floor, b wet banks, a unused (1).
// Bare ground (verges, forest floor, worn patches and small bare spots in the meadows, steeper
// grassy banks, and through the rock) is the owner's Poly Haven "dirt" texture (14 Dec 2026; it
// replaced the rocky dirt GroundDirtRocky020): its colour with its height in the alpha, its OpenGL
// normal map, its roughness (in grass_rao's alpha; tools/pack_dirt_textures.py), sampled at two
// scales so it does not repeat. Grass and soil meet by the soil's height (the stones and clods
// come out of the grass first) through a band of thinner, olive grass. All brown ground (what the
// image shows as bare, not green, snow or water) is that dirt, and the mountains' rock is mostly
// dirt-coloured.
// Green ground (meadows, forests) is the owner's ambientCG grass (10 Dec 2026; it replaced the
// Poliigon GrassPatchyGround texture and the grama 3D clumps): two PBR grasses, Grass001 (a dense
// green lawn) and Grass004 "wild meadow" (taller, yellower), each with its colour, its OpenGL normal
// map and its roughness, the meadow also with its ambient occlusion (grass_rough_ao.png packs the
// grey maps: tools/pack_grass_textures.py). Real scale: 2.2 m and 3.4 m per tile; a broad noise
// chooses lawn or meadow, so the land is a patchwork of both, and dry and lush patches vary it.
// By distance (cost on the phone): up to NEAR_END m from the camera, each grass sampled twice
// (turned and shifted) so its tile does not repeat, with full normals; to MID_END m once each,
// normals fading; beyond, no grass texture at all: the two grasses' mean colours with the noise's
// light and dark patches (the textures' own far mips would give the same colour), so far meadows
// stay green and varied for the price of the noise. The horizon land is always far.
// (16 Dec 2026, thermal round 2) Far tier of the small textures: where one screen pixel covers a
// whole tile of the dirt texture (or of a fine noise), the GPU already reads that texture's last
// mip, one texel: the texture's mean. There the shader now uses the mean without reading the
// texture (each read costs the phone's GPU time and power, near or far); from half a tile per
// pixel it fades from the read to the mean, so nothing changes on screen. The means are those of
// the textures' last mips (measured from the imported textures: dirt colour and height,
// dirt normal, the noise 127/255).

uniform sampler2D color_map : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D detail_tex : filter_linear_mipmap_anisotropic, repeat_enable; // (anisotropic: the graphics setting)
uniform sampler2D macro_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float dirt_m = 2.2; // metres per tile of the dirt texture
// (the Poly Haven photo is a third brighter than the old rocky dirt: the mountains, mostly this
// dirt, keep the brightness they had)
uniform float dirt_bright = 0.85;
uniform float dirt_rough_mean = 0.944; // the dirt's roughness map on average (far, the horizon)
#ifndef HORIZON
uniform sampler2D grass_a_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable; // Grass001 Color (albedo)
uniform sampler2D grass_a_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable; // Grass001 NormalGL
uniform sampler2D grass_b_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable; // wild meadow colour (albedo)
uniform sampler2D grass_b_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable; // wild meadow NormalGL
// linear grey maps, not colour: r Grass001 roughness, g meadow roughness, b meadow ambient occlusion,
// a the dirt's roughness (sampled at the dirt's scale)
uniform sampler2D grass_rao : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
#endif
uniform float grass_a_m = 2.2; // metres per tile (Grass001)
uniform float grass_b_m = 3.4; // metres per tile (wild meadow)
// mean colours (linear) of the two textures: the far meadows, and the light the near ones keep
uniform vec3 grass_a_mean = vec3(0.0613, 0.1104, 0.0229);
uniform vec3 grass_b_mean = vec3(0.1294, 0.1635, 0.0353);
uniform float grass_hue = 0.85; // 0: the image's green with the texture's light and dark, 1: the texture's own colours
const float NEAR_END = 70.0; // two samples per grass, full normals
const float MID_END = 260.0; // one sample per grass; beyond, the mean colours
uniform vec2 map_origin = vec2(21184.0, 19008.0); // world position of scene (0, 0)
uniform vec2 map_size = vec2(42368.0, 38016.0);
uniform vec3 dirt : source_color = vec3(0.40, 0.34, 0.26);
uniform vec3 rock_light : source_color = vec3(0.55, 0.53, 0.50);
uniform vec3 rock_dark : source_color = vec3(0.26, 0.25, 0.24);
uniform vec3 snow : source_color = vec3(0.90, 0.92, 0.96);
uniform float snow_height = 2350.0;
uniform float rock_lo = 0.62;
uniform float rock_hi = 0.80;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

#include "res://materials/world/cloud_shadow.gdshaderinc"
// the last mips (1x1) of dirt_tex (linear colour, height in alpha), dirt_nrm, and the noise
const vec4 DIRT_MEAN = vec4(0.1248, 0.0908, 0.0545, 0.4039);
const vec3 DIRT_NRM_MEAN = vec3(0.4745, 0.4745, 0.0);
const float NOISE_MEAN = 0.498;
// tiles per pixel of a texture read with these uv derivatives (anisotropic filtering takes the
// narrow side, up to 16 times the wide: the mip the GPU reads)
float tiles_px(vec2 dx, vec2 dy) {
	float a = length(dx);
	float b = length(dy);
	return max(min(a, b), max(a, b) / 16.0);
}
// 0 near (read the texture), 1 where the GPU's read is the last mip (the mean)
float far_k(float tiles) {
	return smoothstep(0.5, 1.0, tiles);
}
varying vec3 wpos;
varying vec3 wnorm;
#ifdef HORIZON
// (10 Dec 2026) the horizon terrain (MasterHorizon): forests seen as a canopy beyond the far trees,
// the meadows' grass shading out to grass_far, and the haze closing the view at the camera's end
uniform float canopy_from = 4000.0; // the canopy colour comes in over here (the trees end at 5 km)
uniform float canopy_to = 5200.0;
uniform vec3 canopy_pine : source_color = vec3(0.105, 0.155, 0.10);
uniform vec3 canopy_leafy : source_color = vec3(0.15, 0.21, 0.11);
uniform float grass_far = 8000.0; // the meadows keep their grass shading to here
uniform vec3 hz_fog_color : source_color = vec3(0.70, 0.75, 0.80);
uniform vec4 hz_fog_depth = vec4(40.0, 14000.0, 0.4, 0.8); // the scene's depth fog: begin, end, curve, density
uniform float hz_end = 10000.0; // the view closes in haze at the camera's far end
// over a loaded sector the horizon starts where the sector's far ground ends (its 400 m chunks
// go at WorldTerrain.FAR_RANGE); 0 where the sector is not loaded (MasterHorizon)
instance uniform float hz_cut = 0.0;
#include "res://materials/world/water_look.gdshaderinc"
#endif

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 w = wpos.xz;
	vec2 muv = (w + map_origin) / map_size;
	vec3 ref = texture(color_map, muv).rgb;
	// a blurred sample too: the image is painted, its 32 m pixels would show up close to the camera
	vec3 ref_soft = textureLod(color_map, muv, 2.0).rgb;
	ref = mix(ref, ref_soft, 0.3);
	vec2 wdx = dFdx(w), wdy = dFdy(w);
	float wtp = tiles_px(wdx, wdy); // metres per pixel
	float d1 = NOISE_MEAN;
	float d1_k = far_k(wtp * 0.13);
	if (d1_k < 1.0) {
		d1 = mix(textureGrad(detail_tex, w * 0.13, wdx * 0.13, wdy * 0.13).r, NOISE_MEAN, d1_k);
	}
	float d2 = texture(detail_tex, w * 0.021).r;
	float mac = texture(macro_tex, w * 0.0017).r;
	// what the image shows here
	float lum = dot(ref, vec3(0.299, 0.587, 0.114));
	float sat = max(ref.r, max(ref.g, ref.b)) - min(ref.r, min(ref.g, ref.b));
	// (10 Dec 2026) the image's dull olive greens (half of its land: grassy hills, dry meadows)
	// count as grass too: they were read as half bare, a brown-olive mix of dirt and grass
	float gm = ref.g - max(ref.r, ref.b) * 0.9;
	float is_green = smoothstep(0.0, 0.055, gm);
	float is_snow = smoothstep(0.62, 0.80, lum) * (1.0 - smoothstep(0.10, 0.25, sat));
	float is_water = smoothstep(0.15, 0.35, ref.b - ref.r) * (1.0 - is_green);
	// meadows and forests: the owner's two PBR grasses (see the head of this file)
	float cam_d = length(VERTEX);
	float lumA = dot(grass_a_mean, vec3(0.299, 0.587, 0.114));
	// which grass: a broad patchwork of lawn and wild meadow (macro noise, 600 m, and the detail
	// noise, 50 m, for ragged edges), and dry / lush patches over both
	float meadow = smoothstep(0.40, 0.66, mac + (d2 - 0.5) * 0.5);
	float dry = smoothstep(0.55, 0.85, texture(detail_tex, w * 0.0063 + vec2(0.31, 0.77)).r);
	// where the image's green is dull, the grass is the drier, yellower wild meadow
	float dull = 1.0 - smoothstep(0.03, 0.08, gm);
	meadow = max(meadow, dull * 0.8);
	dry = max(dry, dull * 0.5);
	vec3 gmean = mix(grass_a_mean, grass_b_mean * (lumA / dot(grass_b_mean, vec3(0.299, 0.587, 0.114))) * 1.08, meadow);
	vec3 gtex = gmean;
	vec3 gn = vec3(0.5, 0.5, 1.0);
	float grough = 0.86;
	float gao = 1.0;
	float near_f = 1.0 - smoothstep(NEAR_END - 20.0, NEAR_END, cam_d);
	float mid_f = 1.0 - smoothstep(MID_END - 80.0, MID_END, cam_d);
#ifndef HORIZON
	if (mid_f > 0.0 && is_green > 0.0) {
		// (gradients taken outside the branch: the mip level stays right at its edge)
		vec2 ua = w / grass_a_m;
		vec2 ub = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * w / grass_b_m + vec2(0.37, 0.61);
		vec2 dax = dFdx(ua), day = dFdy(ua), dbx = dFdx(ub), dby = dFdy(ub);
		vec3 ca = textureGrad(grass_a_col, ua, dax, day).rgb;
		vec3 na = textureGrad(grass_a_nrm, ua, dax, day).rgb;
		float ra = textureGrad(grass_rao, ua, dax, day).r;
		vec3 cb = textureGrad(grass_b_col, ub, dbx, dby).rgb;
		vec3 nb = textureGrad(grass_b_nrm, ub, dbx, dby).rgb;
		vec2 rb = textureGrad(grass_rao, ub, dbx, dby).gb;
		if (near_f > 0.0) {
			// near: a second sample of each, turned and shifted, mixed by a 9 m noise: the tiles'
			// repeat breaks up (no grid of identical tiles along the road)
			float k = smoothstep(0.3, 0.7, texture(detail_tex, w * 0.11 + vec2(0.53, 0.19)).r) * near_f;
			vec2 ua2 = mat2(vec2(0.0, 1.0), vec2(-1.0, 0.0)) * ua * 0.83 + vec2(0.21, 0.47);
			vec2 ub2 = mat2(vec2(-0.6, 0.8), vec2(-0.8, -0.6)) * ub * 0.79 + vec2(0.63, 0.12);
			mat2 ra2 = mat2(vec2(0.0, 1.0), vec2(-1.0, 0.0)) * 0.83;
			mat2 rb2 = mat2(vec2(-0.6, 0.8), vec2(-0.8, -0.6)) * 0.79;
			ca = mix(ca, textureGrad(grass_a_col, ua2, ra2 * dax, ra2 * day).rgb, k * 0.5);
			na = mix(na, textureGrad(grass_a_nrm, ua2, ra2 * dax, ra2 * day).rgb, k * 0.5);
			cb = mix(cb, textureGrad(grass_b_col, ub2, rb2 * dbx, rb2 * dby).rgb, k * 0.5);
			nb = mix(nb, textureGrad(grass_b_nrm, ub2, rb2 * dbx, rb2 * dby).rgb, k * 0.5);
		}
		// the blades' light and dark a little stronger (the photos are lit flat; from the cab the
		// grass read as a flat green), and the meadow at the lawn's brightness (its photo is lighter)
		ca = max(grass_a_mean + (ca - grass_a_mean) * 1.45, vec3(0.0));
		cb = max(grass_b_mean + (cb - grass_b_mean) * 1.3, vec3(0.0));
		cb *= lumA / dot(grass_b_mean, vec3(0.299, 0.587, 0.114)) * 1.08;
		// tufts and clumps seen from the cab: the lawn photo once more at 3.4 times its size (7.5 m),
		// only its light and dark, so the grass keeps a visible texture at 10-200 m where the
		// blades themselves are smaller than a pixel
		vec2 um = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * w / (grass_a_m * 3.4) + vec2(0.11, 0.83);
		mat2 rm = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) / 3.4;
		float tuft = dot(textureGrad(grass_a_col, um, rm * dax, rm * day).rgb, vec3(0.299, 0.587, 0.114)) / lumA;
		// clumps (0.5-2.5 m): the photos are even at that size, so from the cab, past the blades,
		// the grass read as a smooth green; two noise octaves make the clumps and hollows a meadow has
		float clump = texture(detail_tex, w * 0.21 + vec2(0.17, 0.41)).r * 0.6 + texture(detail_tex, w * 0.55 + vec2(0.62, 0.05)).r * 0.4;
		float cl = (clump - 0.5) * mix(0.55, 0.3, smoothstep(40.0, MID_END, cam_d));
		vec3 gnear = mix(ca, cb, meadow) * mix(1.0, clamp(tuft, 0.4, 1.8), 0.55) * (1.0 + cl) * mix(vec3(1.0), vec3(0.96, 1.0, 1.1), cl);
		gtex = mix(gtex, gnear, mid_f);
		gn = mix(gn, mix(na, nb, meadow), mid_f);
		// roughness: the maps, kept to grass's matt range (the meadow's map is glossy, 0.26 on
		// average; grass blades are matt, so no shine at a low sun)
		grough = mix(grough, mix(0.62 + 0.38 * ra, 0.62 + 0.38 * rb.x, meadow), mid_f);
		gao = mix(1.0, mix(1.0, rb.y, meadow), mid_f);
	}
#endif
	// dry patches (late summer), and broad lighter and darker stretches (soil, moisture, mowing):
	// meadows are never one even green, near or far
	gtex *= mix(vec3(1.0), vec3(1.12, 1.0, 0.78), dry * 0.65);
	float broad = texture(detail_tex, w * 0.0021 + vec2(0.71, 0.13)).r;
	gtex *= 0.84 + 0.32 * broad + (d2 - 0.5) * 0.16;
	float glum = dot(gtex, vec3(0.299, 0.587, 0.114));
	// brightness: the texture's own, a little lighter or darker where the image is (capped, so
	// bright lime areas of the image do not wash it out)
	float gk = clamp(lum / lumA, 0.75, 1.45);
	vec3 gcol = mix(ref / max(lum, 0.02) * glum, gtex, grass_hue) * gk;
	vec3 base = mix(ref, gcol, is_green);
	base = mix(base, base * vec3(0.92, 1.0, 0.88), mac * 0.4);
	base *= 0.80 + d1 * 0.30 + (d2 - 0.5) * 0.18;
	base *= 1.0 - COLOR.g * 0.22; // forest floor
	// water seen from above on the map is the lake bed here: a muddy dark shore
	base = mix(base, vec3(0.24, 0.26, 0.19), is_water * 0.5);
	// the dirt texture, two scales (the second turned) so its tiles do not show; its alpha is its
	// height (stones and clods high, hollows low; 0.40 on average, spread +-0.09, so widened here).
	// Far, the mips average it: the relief and the height blend below fade out by themselves
	vec2 duv = w / dirt_m;
	mat2 drot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) / (dirt_m * 2.7);
	vec2 duv2 = drot * w;
	vec2 ddx = wdx / dirt_m, ddy = wdy / dirt_m;
	vec2 ddx2 = drot * wdx, ddy2 = drot * wdy;
	float dk1 = far_k(wtp / dirt_m);
	float dk2 = far_k(wtp / (dirt_m * 2.7));
	vec4 dta = DIRT_MEAN;
	vec4 dtb = DIRT_MEAN;
	vec3 dna = DIRT_NRM_MEAN;
	vec3 dnb = DIRT_NRM_MEAN;
	if (dk1 < 1.0) {
		dta = mix(textureGrad(dirt_tex, duv, ddx, ddy), DIRT_MEAN, dk1);
		dna = mix(textureGrad(dirt_nrm, duv, ddx, ddy).rgb, DIRT_NRM_MEAN, dk1);
	}
	if (dk2 < 1.0) {
		dtb = mix(textureGrad(dirt_tex, duv2, ddx2, ddy2), DIRT_MEAN, dk2);
		dnb = mix(textureGrad(dirt_nrm, duv2, ddx2, ddy2).rgb, DIRT_NRM_MEAN, dk2);
	}
	vec4 dt4 = mix(dta, dtb, 0.35);
	float dh = clamp((dt4.a - 0.397) * 2.8 + 0.5, 0.0, 1.0);
	// the photo is lit flat: its hollows a little darker, so the soil keeps its relief from the cab
	vec3 dtex = dt4.rgb * dirt_bright * (0.88 + 0.24 * dh);
	vec3 dirt_col = mix(dtex, dirt, 0.15);
	// where it shows: verges, the forest floor, worn patches in the meadows
	float patch = smoothstep(0.64, 0.80, mac + (d2 - 0.5) * 0.35) * is_green * 0.55;
	// (14 Dec 2026) small bare spots in the meadows (1-5 m: trodden ground, molehills, thin grass),
	// more in the wild meadow than on the lawn, none on the forest floor (it has its own)
	float sp_n = NOISE_MEAN;
	float sp_k = far_k(wtp * 0.083);
	if (sp_k < 1.0) {
		sp_n = mix(textureGrad(detail_tex, w * 0.083 + vec2(0.27, 0.66), wdx * 0.083, wdy * 0.083).r, NOISE_MEAN, sp_k);
	}
	float spots = smoothstep(0.76, 0.90, sp_n * 0.7 + d1 * 0.3);
	spots *= is_green * (0.3 + 0.7 * meadow) * (1.0 - COLOR.g) * 0.8;
	// steeper grassy banks, before the rock: thinner grass, the soil showing through
	float bank = (1.0 - smoothstep(0.80, 0.93, wnorm.y + (d1 - 0.5) * 0.08)) * is_green * 0.45;
	// and all the brown ground: what the image shows bare (not green, snow or water)
	float bare = (1.0 - is_green) * (1.0 - is_snow) * (1.0 - is_water);
	// (10 Dec 2026) the verges' dirt only on the gravel strip along the asphalt (COLOR.r near 1):
	// the ground grid (8 m) spread it into a band of brown earth 8-15 m wide beside every road,
	// where the grass belongs
	float verge_dirt = smoothstep(0.55, 1.0, COLOR.r) * (0.8 + d2 * 0.4);
	float dirt_f = clamp(max(max(verge_dirt, bare), max(max(COLOR.g * 0.45, patch), max(spots, bank))), 0.0, 1.0);
	// grass and soil meet by the soil's height: the stones and clods come out of the grass first,
	// the hollows keep their grass (the ends stay: all grass is grass, all soil is soil)
	// (only where there is soil to speak of: a trace of it would speckle the whole meadow)
	float edge = dirt_f * (1.0 - dirt_f) * 4.0 * smoothstep(0.08, 0.3, dirt_f);
	// and the grass thins towards the soil: olive and yellow-green, the soil's colour in it
	float thin = smoothstep(0.12, 0.45, dirt_f) * (1.0 - smoothstep(0.55, 0.95, dirt_f));
	dirt_f = clamp(dirt_f + (dh - 0.5) * 1.1 * edge, 0.0, 1.0);
	// a crisp edge: each spot is grass or soil, not a smear of both (the soil is smooth, a half
	// mix would blur the blades)
	dirt_f = mix(dirt_f, smoothstep(0.3, 0.7, dirt_f), edge);
	// (the grass's own texture tinted, not the soil's flat colour mixed in: the blades stay sharp)
	base = mix(base, base * vec3(1.08, 1.0, 0.72), thin * is_green * 0.55);
	// the dirt takes a little of the image's own brown, so far slopes keep the reference's shades
	dirt_col = mix(dirt_col, dirt_col * ref / max(dot(ref, vec3(0.333)), 0.05), 0.25 * bare);
	vec3 col = mix(base, dirt_col * (0.9 + d1 * 0.2), dirt_f);
	col = mix(col, col * vec3(0.7, 0.72, 0.7), COLOR.b);
	// rock: steep ground, and where the image shows grey stone (side projection: no stretching)
	// (the side projection's own footprint: on a cliff it is far smaller than the top view's)
	vec2 sw = vec2(wpos.x + wpos.z, wpos.y);
	vec2 sdx = dFdx(sw), sdy = dFdy(sw);
	float stp = tiles_px(sdx, sdy);
	float r1 = NOISE_MEAN;
	float r1_k = far_k(stp * 0.09);
	if (r1_k < 1.0) {
		r1 = mix(textureGrad(detail_tex, sw * 0.09, sdx * 0.09, sdy * 0.09).r, NOISE_MEAN, r1_k);
	}
	vec3 rock = mix(rock_dark, rock_light, r1 * 0.8 + d2 * 0.3);
	rock = mix(rock, ref * 1.05, 0.35 * (1.0 - is_green));
	// mountains: mostly the dirt texture, darker and a little grey; bare grey stone only on cliffs
	float steep = 1.0 - smoothstep(rock_lo, rock_hi, wnorm.y + (d2 - 0.5) * 0.15);
	float cliff = 1.0 - smoothstep(0.30, 0.50, wnorm.y);
	// (the dirt sampled from the side here, so it is not stretched down the slope)
	vec3 dside = DIRT_MEAN.rgb;
	float ds_k = far_k(stp / (dirt_m * 1.5));
	if (ds_k < 1.0) {
		float sm = 1.0 / (dirt_m * 1.5);
		dside = mix(textureGrad(dirt_tex, sw * sm, sdx * sm, sdy * sm).rgb, DIRT_MEAN.rgb, ds_k);
	}
	dside *= dirt_bright;
	dside = mix(dside, dside * ref / max(dot(ref, vec3(0.333)), 0.05), 0.25 * bare);
	rock = mix(rock, mix(dside * 0.82, rock * dside / max(dot(dside, vec3(0.333)), 0.05), 0.3), 0.75 - cliff * 0.35);
	float rock_f = steep;
	col = mix(col, rock, rock_f);
	// snow: high ground, and the image's snowfields (not on cliffs)
	float hsnow = smoothstep(snow_height - 120.0, snow_height + 200.0, wpos.y + (d2 - 0.5) * 220.0);
	float snow_f = clamp(max(hsnow, is_snow * smoothstep(1500.0, 1900.0, wpos.y)), 0.0, 1.0) * smoothstep(0.45, 0.72, wnorm.y);
	col = mix(col, snow * (0.9 + d1 * 0.1), snow_f);
#ifdef HORIZON
	float hd = length(VERTEX);
	// meadows: the grass's mid-scale light and dark (tufts, mown strips) seen from afar, to grass_far
	float gsh = 0.84 + 0.32 * texture(detail_tex, w * 0.0047).r;
	col *= mix(1.0, gsh, is_green * (1.0 - COLOR.g) * (1.0 - smoothstep(grass_far - 1200.0, grass_far, hd)));
	// forests beyond the far trees: a dark canopy of crowns (clumps from the noise), pine or leafy
	float clumps = 0.72 + 0.56 * texture(detail_tex, w * 0.019).r * (0.7 + 0.6 * mac);
	vec3 can = mix(canopy_leafy, canopy_pine, smoothstep(900.0, 1400.0, wpos.y)) * clumps;
	col = mix(col, can, clamp(COLOR.g * 1.25, 0.0, 1.0) * (1.0 - snow_f) * (1.0 - rock_f * 0.7) * smoothstep(canopy_from, canopy_to, hd));
	// the far lakes (the ground lies at their surface here): water, smooth, reflecting the sky
	// (12 Dec 2026) in the owner's water texture and with the same soft reflection as the
	// sectors' water (water_look.gdshaderinc), so the far lakes match the near ones
	float hw = is_water * smoothstep(0.85, 0.98, COLOR.b);
	col = mix(col, water_albedo(w, hd), hw);
#endif
	// (12 Dec 2026) the mountains' and the clouds' shadows, by the slope's own turn to the sun
	ALBEDO = col * (1.0 - wetness * 0.25) * terrain_shade(wpos, wnorm);
	// the dirt's roughness map near (one sample; far, its mean)
	float drough = dirt_rough_mean;
#ifndef HORIZON
	if (mid_f > 0.0) {
		drough = mix(drough, textureGrad(grass_rao, duv, ddx, ddy).a, mid_f);
	}
#endif
	float grass_r = mix(drough, grough, is_green * (1.0 - dirt_f) * (1.0 - rock_f));
	ROUGHNESS = mix(grass_r - snow_f * 0.35 - rock_f * 0.1, 0.35, wetness);
#ifdef HORIZON
	ROUGHNESS = mix(ROUGHNESS, water_roughness(hd), hw);
#endif
	SPECULAR = 0.25;
	vec3 dn = mix(dna, dnb, 0.35);
	// grass: its own normals (flat beyond MID_END); snow and the rest: the dirt's, softened
	vec3 nm = mix(mix(vec3(0.5, 0.5, 1.0), dn, 0.45), gn, is_green);
	NORMAL_MAP = mix(nm, dn, clamp(max(dirt_f, rock_f * 0.8) * (1.0 - snow_f), 0.0, 1.0));
	float gdepth = mix(1.0, 0.35, smoothstep(25.0, MID_END, cam_d));
	NORMAL_MAP_DEPTH = mix(0.9, gdepth, is_green * (1.0 - dirt_f)) + rock_f * 0.7;
	// the meadow's ambient occlusion: the dark between its blades (ambient light; a little of the
	// sun too, so the depth reads in daylight)
	AO = mix(1.0, gao, is_green * (1.0 - dirt_f));
	AO_LIGHT_AFFECT = 0.3;
#ifdef HORIZON
	NORMAL_MAP_DEPTH = mix(NORMAL_MAP_DEPTH, 0.12, hw);
#endif
#ifdef HORIZON
	// the scene's depth fog (TimeOfDay.WEATHER; Godot's own formula, as the sectors get it),
	// thickening a little towards the end; there the ground dissolves into the sky (an ordered
	// dither: no band of fog colour, which is not the sky's colour, and no stepped edge)
	float fe = smoothstep(hz_end - min(2000.0, hz_end * 0.3), hz_end, hd);
	float fa = pow(smoothstep(hz_fog_depth.x, hz_fog_depth.y, length(VERTEX)), hz_fog_depth.z) * hz_fog_depth.w;
	FOG = vec4(hz_fog_color, max(fa, fe * 0.5));
	ivec2 fc = ivec2(FRAGCOORD.xy) & ivec2(3);
	float bayer = (float(((fc.x ^ fc.y) & 1) * 8 + (fc.y & 1) * 4 + ((fc.x ^ fc.y) & 2) + (fc.y & 2) / 2) + 0.5) / 16.0;
	if (fe > bayer || hd < hz_cut) {
		discard;
	}
#endif
}
