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
uniform vec3 golden_tint : source_color = vec3(1.0, 0.56, 0.28); // the horizon towards the sun at sunset
uniform vec3 pink_tint : source_color = vec3(0.92, 0.56, 0.62); // the horizon away from the sun (belt of Venus)
uniform vec3 sun_dir = vec3(0.0, 0.5, -0.8); // towards the sun (also below the horizon: the afterglow)
// the moon (8 Dec 2026): a disc with soft grey seas, a faint cool halo; moon_vis fades it in at dusk
uniform vec3 moon_dir = vec3(0.0, 0.6, 0.8);
uniform float moon_vis = 0.0;
// (13 Dec 2026) the weather (TimeOfDay.WEATHER): 0 the panorama as it is, 1 a grey overcast sky
// of overcast_color (the fog's colour) that keeps a little of the clouds' shading
uniform float overcast = 0.0;
uniform vec3 overcast_color : source_color = vec3(0.69, 0.72, 0.77);
// (15 Dec 2026) DÍA CON NIEBLA: the scene's fog over the sky only near the horizon, where the
// fogged land meets it (the clouds above stay clear), and the clouds a little more contrasted
// against the blue (0 = the panorama as it is: the other weathers)
uniform float horizon_haze = 0.0;
uniform vec3 haze_color : source_color = vec3(0.70, 0.75, 0.80);
uniform float cloud_boost = 0.0;

void sky() {
	vec3 d = normalize(EYEDIR);
	float u = atan(d.x, -d.z) / 6.2831853 + 0.5 + rotation;
	float v = acos(clamp(d.y, -1.0, 1.0)) / 3.1415927; // 0 top, 0.5 horizon
	float vt = min(v, 0.5) * pano_rows_ratio;
	vec3 pano = textureLod(panorama, vec2(u, vt), 0.0).rgb * 2.5 * pano_gain;
	float up = clamp(d.y, 0.0, 1.0);
	// sunrise / sunset: golden-orange towards the sun, pink away from it, both low in the sky;
	// the clouds of the panorama take the same tint
	float low = 1.0 - smoothstep(0.0, 0.55, up);
	vec2 hd = d.xz / max(length(d.xz), 1e-4);
	vec2 hs = sun_dir.xz / max(length(sun_dir.xz), 1e-4);
	float toward = dot(hd, hs) * 0.5 + 0.5;
	vec3 tint = mix(pink_tint, golden_tint, smoothstep(0.25, 0.95, toward));
	vec3 day = pano * mix(vec3(1.0), tint * 1.4, golden * low * 0.9);
	// a warm band on the horizon under the sun
	day += golden_tint * pow(toward, 5.0) * low * low * golden * 0.28;
	day *= mix(1.0, 0.82, golden);
	// overcast: grey, brighter towards the horizon, the panorama's clouds only as soft shading
	float plum = dot(pano, vec3(0.3, 0.55, 0.15));
	// clouds clearer: white where the panorama is cloud (bright, little blue cast), the blue
	// between them a little deeper
	float sat = max(pano.r, max(pano.g, pano.b)) - min(pano.r, min(pano.g, pano.b));
	float cloud = smoothstep(0.45, 0.85, plum) * (1.0 - smoothstep(0.12, 0.3, sat / max(plum, 0.05)));
	day = mix(day, mix(day * vec3(0.88, 0.94, 1.02), day * 1.1, cloud), clamp(cloud_boost, 0.0, 1.0) * (1.0 - golden));
	day = mix(day, day * vec3(0.9, 0.95, 1.0) + vec3(0.06) * cloud, max(cloud_boost - 1.0, 0.0) * (1.0 - golden));
	// the horizon in the haze: the fog's colour rising from the horizon to about 12 degrees
	// (a bank of mist on the land, the blue sky and its clouds above it)
	day = mix(day, haze_color, horizon_haze * (1.0 - smoothstep(0.0, 0.21, up)));
	vec3 grey = overcast_color * mix(1.0, 0.82, smoothstep(0.0, 0.7, up)) * (0.86 + 0.28 * clamp(plum / 0.9, 0.0, 1.0));
	day = mix(day, grey * mix(1.0, 0.85, golden), overcast);
	// night: dark blue gradient with the clouds barely visible
	float lum = dot(pano, vec3(0.3, 0.5, 0.2));
	vec3 night = mix(night_horizon, night_top, smoothstep(0.0, 0.5, up)) + vec3(0.25, 0.3, 0.45) * lum * 0.05;
	vec3 col = mix(night, day, daylight);
	// afterglow: just after sunset (and before sunrise) a red-orange glow stays on the horizon
	// above where the sun went down, fading as the sky darkens
	float glow_h = pow(toward, 4.0) * pow(low, 3.0);
	col += vec3(0.9, 0.38, 0.2) * glow_h * golden * (1.0 - daylight) * 0.8;
	// the sun: soft glow plus a small disc, only where the light is the sun (above the horizon);
	// at sunset a wider warm haze around it (cheap light shafts: the haze, not geometry)
	if (LIGHT0_ENABLED && daylight > 0.05 && sun_dir.y > -0.05) {
		float sd = dot(d, LIGHT0_DIRECTION);
		float glow = pow(max(sd, 0.0), 300.0) * 0.6 + pow(max(sd, 0.0), 12.0) * 0.08 + pow(max(sd, 0.0), 5.0) * 0.12 * golden;
		float disc = smoothstep(0.99985, 0.99995, sd);
		col += LIGHT0_COLOR * (glow + disc * 6.0) * daylight * min(LIGHT0_ENERGY, 1.5) * (1.0 - overcast * 0.9);
	}
	// the moon
	if (moon_vis > 0.001) {
		float md = dot(d, moon_dir);
		float r_cos = 0.99976; // about 1.25 degrees across: a little larger than the real moon, as in photos
		if (md > 0.999) {
			vec3 t = normalize(cross(moon_dir, vec3(0.0, 1.0, 0.0)));
			vec3 b = cross(t, moon_dir);
			vec2 q = vec2(dot(d, t), dot(d, b)) / 0.0219;
			float r = length(q);
			float seas = 0.84 + 0.16 * smoothstep(-0.3, 0.6, sin(q.x * 4.1 + 1.7) * sin(q.y * 3.3 - 0.4) + 0.5 * sin((q.x + q.y) * 7.0));
			float limb = pow(max(1.0 - r * r, 0.0), 0.25);
			float disc = smoothstep(r_cos - 0.00004, r_cos + 0.00004, md);
			col = mix(col, vec3(0.93, 0.95, 1.0) * 1.5 * seas * limb, disc * moon_vis);
		}
		float halo = pow(max(md, 0.0), 1800.0) * 0.18 + pow(max(md, 0.0), 90.0) * 0.035;
		col += vec3(0.55, 0.65, 0.9) * halo * moon_vis;
	}
	// below the horizon: ground colour (the terrain hides this almost everywhere)
	float below = smoothstep(0.0, -0.06, d.y);
	vec3 ground = ground_color * (0.15 + 0.85 * daylight);
	COLOR = mix(col, ground, below);
}
