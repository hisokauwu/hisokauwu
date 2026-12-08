// Sky from the cielo.exr panorama (Poly Haven, CC0), stored as the upper half of the
// equirectangular image in an 8-bit PNG (values / 2.5, sRGB). The day / night cycle tints it:
// time_of_day.gd sets daylight, golden and the night colours once per second, so the radiance
// map is only re-rendered then. Below the horizon (hidden by the terrain) it fades to the
// ground colour.
shader_type sky;

uniform sampler2D panorama : source_color, filter_linear, repeat_enable;
uniform float pano_gain = 0.62; // keeps ambient light close to the old procedural sky
uniform float pano_rows_ratio = 1.96923; // full image height / stored rows (1024 / 520)
uniform float rotation = 0.0; // turns the clouds around the vertical axis (0..1)
uniform float daylight = 1.0;
uniform float golden = 0.0;
uniform vec3 night_top : source_color = vec3(0.02, 0.03, 0.07);
uniform vec3 night_horizon : source_color = vec3(0.05, 0.07, 0.12);
uniform vec3 ground_color : source_color = vec3(0.45, 0.47, 0.45);
uniform vec3 golden_tint : source_color = vec3(0.95, 0.62, 0.4);

void sky() {
	vec3 d = normalize(EYEDIR);
	float u = atan(d.x, -d.z) / 6.2831853 + 0.5 + rotation;
	float v = acos(clamp(d.y, -1.0, 1.0)) / 3.1415927; // 0 top, 0.5 horizon
	float vt = min(v, 0.5) * pano_rows_ratio;
	vec3 pano = textureLod(panorama, vec2(u, vt), 0.0).rgb * 2.5 * pano_gain;
	float up = clamp(d.y, 0.0, 1.0);
	// warm horizon at sunrise / sunset
	float low = 1.0 - smoothstep(0.0, 0.45, up);
	vec3 day = pano * mix(vec3(1.0), golden_tint * 1.25, golden * low * 0.75);
	day *= mix(1.0, 0.8, golden);
	// night: dark gradient with the clouds barely visible
	float lum = dot(pano, vec3(0.3, 0.5, 0.2));
	vec3 night = mix(night_horizon, night_top, smoothstep(0.0, 0.5, up)) + vec3(0.25, 0.3, 0.45) * lum * 0.05;
	vec3 col = mix(night, day, daylight);
	// the sun: soft glow plus a small disc, only where the light is the sun (above the horizon)
	if (LIGHT0_ENABLED && daylight > 0.05) {
		float sd = dot(d, LIGHT0_DIRECTION);
		float glow = pow(max(sd, 0.0), 300.0) * 0.6 + pow(max(sd, 0.0), 12.0) * 0.08;
		float disc = smoothstep(0.99985, 0.99995, sd);
		col += LIGHT0_COLOR * (glow + disc * 6.0) * daylight * min(LIGHT0_ENERGY, 1.5);
	}
	// below the horizon: ground colour (the terrain hides this almost everywhere)
	float below = smoothstep(0.0, -0.06, d.y);
	vec3 ground = ground_color * (0.15 + 0.85 * daylight);
	COLOR = mix(col, ground, below);
}
