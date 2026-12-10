// The sun's light that reaches a surface far from the truck: the clouds' shadows and the
// mountains' shadows (12 Dec 2026), for the ground, the roads, every plant and the water. The sun's
// shadow map covers only the first 35-90 m; these cover the whole map.
//
// Clouds: soft patches drifting over the land with the wind. One small seamless noise texture
// (TimeOfDay.cloud_texture()) in two layers of different size and direction (no visible repeat),
// moved with cloud_time (TerrainLight); TimeOfDay sets cloud_shadow from the daylight (0 at night: no patches).
// (12 Dec 2026) the patches were 1-2 km wide and pale: from the road one rarely saw an edge, the
// whole view was in or out of one. Now about 300-900 m, with a clear but blurred edge, so several
// drift across the valley and the hillsides at once.
// Mountains: TerrainLight's map of the light's shadow over the whole map (two maps cross-faded
// while the sun turns) and the valleys' shade of the sky's light.
// How: only the light from the sun is taken away, not the sky's: the surface's colour is scaled by
// (sky + sun x lit) / (sky + sun x cam_lit), with the sun's share from the surface's turn towards
// it, so a slope already turned away from the sun is not darkened twice; cam_lit: the scene's sun
// is already dimmed by the shadow at the camera (the truck and the near ground take it from the
// engine's own light), and the far surfaces in the sun get that light back.
uniform sampler2D cloud_tex : filter_linear, repeat_enable;
uniform float cloud_shadow = 0.0; // how dark the shade of a cloud is (0 = none; TimeOfDay.CLOUD_SHADE in full day)
uniform sampler2D land_sun_a : filter_linear, repeat_disable;
uniform sampler2D land_sun_b : filter_linear, repeat_disable;
uniform sampler2D land_ao : filter_linear, repeat_disable;
global uniform float land_mix; // (these five are global shader uniforms, registered at run time by TerrainLight.register_globals: it sets each once a frame for every material, instead of a material update for each)
global uniform float land_on; // the mountains' shadows shown (TerrainLight; 0 until its map is ready, and at night)
global uniform vec3 land_light_dir; // towards the sun (or the moon)
uniform vec2 land_map_origin = vec2(21184.0, 19008.0); // world position of scene (0, 0)
global uniform float land_cam_lit; // the light at the camera: the scene's sun is dimmed by it (TerrainLight)
global uniform float cloud_time; // the clouds' clock (TerrainLight: the same on the CPU)

const float CLOUD_M = 3100.0; // metres per tile of the noise (patches about 300-900 m across)
const vec2 CLOUD_WIND = vec2(9.0, 5.0); // m/s, the same way as the trees' wind
const float LAND_CELL = 64.0; // TerrainLight.CELL
const vec2 LAND_CELLS = vec2(663.0, 595.0); // TerrainLight's grid (ceil(42368 / 64) + 1, ceil(38016 / 64) + 1)
const float CLOUD_DARK = 0.65; // how much of the sun a cloud takes away (TerrainLight.CLOUD_DARK)
const float SKY_SHARE = 0.65; // the sky's light next to the sun's on ground facing the sun (measured: shade ~0.43 at noon)

// 0 = in a cloud's shadow, 1 = in the sun
float cloud_sun(vec3 wp) {
	if (cloud_shadow <= 0.0) {
		return 1.0;
	}
	vec2 p = wp.xz - CLOUD_WIND * cloud_time;
	float c1 = texture(cloud_tex, p / CLOUD_M).r;
	float c2 = texture(cloud_tex, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * (p - CLOUD_WIND * cloud_time * 0.3) / (CLOUD_M * 0.43)).r;
	float c = c1 * 0.68 + c2 * 0.32;
	// (the old strength 0.42 kept the sky's light: as a share of the sun's light it is ~0.9)
	return 1.0 - clamp(cloud_shadow / 0.42, 0.0, 1.0) * CLOUD_DARK * smoothstep(0.47, 0.6, c);
}

vec2 land_uv(vec3 wp) {
	return ((wp.xz + land_map_origin) / LAND_CELL + 0.5) / LAND_CELLS;
}

// 0 = in a mountain's shadow, 1 = in the sun
float land_sun(vec3 wp) {
	if (land_on <= 0.0) {
		return 1.0;
	}
	vec2 uv = land_uv(wp);
	float l = mix(texture(land_sun_a, uv).r, texture(land_sun_b, uv).r, land_mix);
	return mix(1.0, l, land_on);
}

// the sky's light in the valleys (1 on open ground)
float land_sky(vec3 wp) {
	if (land_on <= 0.0) {
		return 1.0;
	}
	return mix(1.0, texture(land_ao, land_uv(wp)).r, land_on);
}

// colour factor for a surface with world normal wn
float sun_shade(vec3 wp, vec3 wn) {
	float lit = cloud_sun(wp) * land_sun(wp);
	float ndl = max(dot(wn, land_light_dir), 0.0);
	float sky = SKY_SHARE * land_sky(wp);
	return (sky + ndl * lit) / (SKY_SHARE + ndl * land_cam_lit);
}

// for the ground (alpine_terrain): the same, plus the slope's own light and shade. Godot's light
// alone left the mountains flat: its sky light is the same on every slope, so a slope facing away
// from the sun was nearly as light as one facing it, and the haze took the rest. Here the slope
// facing away keeps only part of the sky's light (TERRAIN_SKY) while flat ground in the sun stays
// exactly as it was (the factor is divided by the one of flat sunlit ground): slopes facing the
// sun come out a little lighter, slopes facing away darker, so the shading follows the surface's
// orientation and the sun's direction, not a darkening of all the mountains.
const float TERRAIN_SKY = 0.3;

float terrain_shade(vec3 wp, vec3 wn) {
	float k = mix(1.0, TERRAIN_SKY, land_on);
	float lit = cloud_sun(wp) * land_sun(wp);
	float ndl = max(dot(wn, land_light_dir), 0.0);
	float sky = SKY_SHARE * k * land_sky(wp);
	float flat_ndl = max(land_light_dir.y, 0.0);
	float flat_f = (SKY_SHARE * k + flat_ndl) / (SKY_SHARE + flat_ndl);
	return (sky + ndl * lit) / (SKY_SHARE + ndl * land_cam_lit) / flat_f;
}

// for the plants, roads and water: the sun's share of a crown or a flat surface
float cloud_shade(vec3 wp) {
	return sun_shade(wp, normalize(vec3(0.0, 1.0, 0.0) + land_light_dir * 0.6));
}
