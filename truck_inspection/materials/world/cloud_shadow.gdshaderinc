// Shadows of the clouds: large soft patches drifting over the land with the wind. One small
// seamless noise texture (TimeOfDay.cloud_texture()) tiled every CLOUD_M metres and moved with
// TIME; TimeOfDay sets cloud_shadow from the daylight (0 at night: no patches). The patches darken
// the surface's colour (the sun and the sky's light together), one texture read per pixel.
uniform sampler2D cloud_tex : filter_linear, repeat_enable;
uniform float cloud_shadow = 0.0; // how dark the shade of a cloud is (0 = none)

const float CLOUD_M = 7000.0; // metres per tile of the noise (patches about 1-2 km across)
const vec2 CLOUD_WIND = vec2(8.0, 4.5); // m/s, the same way as the trees' wind

// wp: world position (fragment: (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz)
float cloud_shade(vec3 wp) {
	if (cloud_shadow <= 0.0) {
		return 1.0;
	}
	float c = texture(cloud_tex, (wp.xz - CLOUD_WIND * TIME) / CLOUD_M).r;
	return 1.0 - cloud_shadow * smoothstep(0.46, 0.66, c); // soft edges (a cloud's shadow is blurred)
}
