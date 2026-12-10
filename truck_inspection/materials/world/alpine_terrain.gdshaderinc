// (shared body: alpine_terrain.gdshader, and the horizon terrain with HORIZON defined)
// Ground of the Swiss Alps world. The large-scale colour is IMAGE 1 itself (data/swiss_map/
// terrain_color.png: the reference landscape with its drawn roads and symbols painted out), so the
// 3D world keeps the reference's greens, dark forests, grey rock, snow and blue water where the
// image has them. Close up, noise detail, rock on steep slopes and snow on high, flat-enough ground
// are added.
// Vertex colour: r dirt / gravel (verges), g forest floor, b wet banks, a unused (1).
// Bare ground (verges, forest floor, worn patches in the meadows, and through the rock) is the
// user's rocky dirt texture (assets/textures/ground_dirt_rocky020, 8 Dec 2026), its colour and
// normal map, sampled at two scales so it does not repeat. All brown ground (what the image shows
// as bare, not green, snow or water) is that dirt, and the mountains' rock is mostly dirt-coloured.
// Green ground (meadows, forests) is the user's grass texture (assets/textures/
// grass_patchy_ground_4585, Poliigon), mostly in its own colours.

uniform sampler2D color_map : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D detail_tex : filter_linear_mipmap_anisotropic, repeat_enable; // (anisotropic: the graphics setting)
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float dirt_m = 2.6; // metres per tile of the dirt texture
uniform float dirt_bright = 1.15;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float grass_m = 3.2; // metres per tile of the grass texture
uniform float grass_mean_lum = 0.098; // mean luminance (linear) of the grass texture
uniform float grass_hue = 0.8; // 0: the image's green with the texture's light and dark, 1: the texture's own colours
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
uniform float hz_fog_density = 0.00012;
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
	float d1 = texture(detail_tex, w * 0.13).r;
	float d2 = texture(detail_tex, w * 0.021).r;
	float mac = texture(macro_tex, w * 0.0017).r;
	// what the image shows here
	float lum = dot(ref, vec3(0.299, 0.587, 0.114));
	float sat = max(ref.r, max(ref.g, ref.b)) - min(ref.r, min(ref.g, ref.b));
	float is_green = smoothstep(0.02, 0.10, ref.g - max(ref.r, ref.b) * 0.9);
	float is_snow = smoothstep(0.62, 0.80, lum) * (1.0 - smoothstep(0.10, 0.25, sat));
	float is_water = smoothstep(0.15, 0.35, ref.b - ref.r) * (1.0 - is_green);
	// meadows and forests: the grass texture, mostly in its own colours (a little of the image's
	// green), contrast raised so it reads from the cab
	vec2 guv = w / grass_m;
	vec2 guv2 = mat2(vec2(0.6, -0.8), vec2(0.8, 0.6)) * w / (grass_m * 3.1);
	vec3 gtex = mix(texture(grass_tex, guv).rgb, texture(grass_tex, guv2).rgb, 0.3);
	gtex = max(grass_mean_lum + (gtex - grass_mean_lum) * 1.6, vec3(0.0));
	float glum = dot(gtex, vec3(0.299, 0.587, 0.114));
	// brightness: the texture's own, a little lighter where the image is light (capped, so bright
	// lime areas of the image do not wash it out)
	float gk = clamp(lum / grass_mean_lum, 0.7, 1.8);
	vec3 gcol = mix(ref / max(lum, 0.02) * glum, gtex, grass_hue) * gk;
	vec3 base = mix(ref, gcol, is_green);
	base = mix(base, base * vec3(0.92, 1.0, 0.88), mac * 0.4);
	base *= 0.80 + d1 * 0.30 + (d2 - 0.5) * 0.18;
	base *= 1.0 - COLOR.g * 0.22; // forest floor
	// water seen from above on the map is the lake bed here: a muddy dark shore
	base = mix(base, vec3(0.24, 0.26, 0.19), is_water * 0.5);
	// the dirt texture, two scales (the second turned) so its tiles do not show
	vec2 duv = w / dirt_m;
	vec2 duv2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * w / (dirt_m * 2.7);
	vec3 dtex = mix(texture(dirt_tex, duv).rgb, texture(dirt_tex, duv2).rgb, 0.35) * dirt_bright;
	vec3 dirt_col = mix(dtex, dirt, 0.15);
	// where it shows: verges, the forest floor, worn patches in the meadows
	float patch = smoothstep(0.64, 0.80, mac + (d2 - 0.5) * 0.35) * is_green * 0.55;
	// and all the brown ground: what the image shows bare (not green, snow or water)
	float bare = (1.0 - is_green) * (1.0 - is_snow) * (1.0 - is_water);
	float dirt_f = clamp(max(max(COLOR.r * (0.75 + d2 * 0.5), bare), max(COLOR.g * 0.45, patch)), 0.0, 1.0);
	// the dirt takes a little of the image's own brown, so far slopes keep the reference's shades
	dirt_col = mix(dirt_col, dirt_col * ref / max(dot(ref, vec3(0.333)), 0.05), 0.25 * bare);
	vec3 col = mix(base, dirt_col * (0.9 + d1 * 0.2), dirt_f);
	col = mix(col, col * vec3(0.7, 0.72, 0.7), COLOR.b);
	// rock: steep ground, and where the image shows grey stone (side projection: no stretching)
	float r1 = texture(detail_tex, vec2(wpos.x + wpos.z, wpos.y) * 0.09).r;
	vec3 rock = mix(rock_dark, rock_light, r1 * 0.8 + d2 * 0.3);
	rock = mix(rock, ref * 1.05, 0.35 * (1.0 - is_green));
	// mountains: mostly the dirt texture, darker and a little grey; bare grey stone only on cliffs
	float steep = 1.0 - smoothstep(rock_lo, rock_hi, wnorm.y + (d2 - 0.5) * 0.15);
	float cliff = 1.0 - smoothstep(0.30, 0.50, wnorm.y);
	// (the dirt sampled from the side here, so it is not stretched down the slope)
	vec3 dside = texture(dirt_tex, vec2(wpos.x + wpos.z, wpos.y) / (dirt_m * 1.5)).rgb * dirt_bright;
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
	ROUGHNESS = mix(0.95 - snow_f * 0.35 - rock_f * 0.1, 0.35, wetness);
#ifdef HORIZON
	ROUGHNESS = mix(ROUGHNESS, water_roughness(hd), hw);
#endif
	SPECULAR = 0.25;
	vec3 nm = mix(texture(normal_tex, w * 0.13).rgb, mix(texture(grass_nrm, guv).rgb, texture(grass_nrm, guv2).rgb, 0.4), is_green);
	vec3 dn = mix(texture(dirt_nrm, duv).rgb, texture(dirt_nrm, duv2).rgb, 0.35);
	NORMAL_MAP = mix(nm, dn, clamp(max(dirt_f, rock_f * 0.8) * (1.0 - snow_f), 0.0, 1.0));
	NORMAL_MAP_DEPTH = 0.9 + rock_f * 0.7;
#ifdef HORIZON
	NORMAL_MAP_DEPTH = mix(NORMAL_MAP_DEPTH, 0.12, hw);
#endif
#ifdef HORIZON
	// the scene's exponential fog (TimeOfDay; Godot's own formula), thickening a little towards the
	// end; there the ground dissolves into the sky (an ordered dither: no band of fog colour, which
	// is not the sky's colour, and no stepped edge)
	float fe = smoothstep(hz_end - 2000.0, hz_end, hd);
	float fa = 1.0 - exp(-hd * hz_fog_density);
	FOG = vec4(hz_fog_color, max(fa, fe * 0.5));
	ivec2 fc = ivec2(FRAGCOORD.xy) & ivec2(3);
	float bayer = (float(((fc.x ^ fc.y) & 1) * 8 + (fc.y & 1) * 4 + ((fc.x ^ fc.y) & 2) + (fc.y & 2) / 2) + 0.5) / 16.0;
	if (fe > bayer || hd < hz_cut) {
		discard;
	}
#endif
}
