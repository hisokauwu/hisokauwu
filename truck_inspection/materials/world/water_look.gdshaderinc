// (12 Dec 2026) The look of the rivers and lakes at every distance, shared by the sectors' water
// (water.gdshader), the far lakes of the horizon terrain (alpine_terrain.gdshaderinc) and the wave
// model under the bridges (bridge_water.gdshader).
// (10 Dec 2026) Without the owner's photo texture woter.jpg (removed at the owner's request): the
// colour is the water's own blue-green (water_mean, the photo's mean colour) with light and dark
// made by value noise at four scales, slowly drifting (ripples, wind patches), so near water is not
// flat and a lake far away keeps light and dark patches instead of one flat colour.
// The far water used to turn pale cyan or white: smooth water reflects the bright sky more and
// more towards a grazing view, and from far away every view is grazing. Godot's reflection at a
// grazing angle grows to (1 - roughness): water_roughness() raises the roughness with the distance
// (and the wave normals fade, they would only shimmer there), so far water keeps its own teal and
// shows only a soft, darker share of the sky.
uniform vec3 water_tint : source_color = vec3(0.62, 0.74, 0.76); // water absorbs: darker than lit ground
uniform vec3 water_mean : source_color = vec3(0.21, 0.35, 0.38); // the water's colour

// smooth value noise 0..1 (a few operations, no texture)
float water_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float water_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(water_hash(i), water_hash(i + vec2(1.0, 0.0)), f.x), mix(water_hash(i + vec2(0.0, 1.0)), water_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// w: world xz; d: distance from the camera (m)
vec3 water_albedo(vec2 w, float d) {
	// ripples (3 m and 11 m, turned against each other), fading where they would only shimmer
	float r1 = water_noise(w / 3.0 + TIME * vec2(0.11, 0.17));
	float r2 = water_noise(mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * w / 11.0 - TIME * vec2(0.08, 0.05));
	float rip = (r1 * 0.45 + r2 * 0.55 - 0.5) * (1.0 - smoothstep(150.0, 600.0, d));
	// broad light and dark patches (wind on the water), slowly moving: seen from far away
	float mm = water_noise(w / 140.0 + TIME * vec2(0.010, 0.006)) * 0.6 + water_noise(w / 520.0 - TIME * vec2(0.003, 0.005)) * 0.4;
	vec3 t = water_mean * (1.0 + rip * 0.45);
	// the light ripples a little greener, the dark ones bluer
	t *= mix(vec3(1.0), vec3(0.94, 1.03, 1.0), clamp(rip * 2.0, -1.0, 1.0));
	t *= 1.0 + (mm - 0.5) * mix(0.35, 0.7, smoothstep(150.0, 1500.0, d));
	// far away a little deeper blue-green (the fog adds the air's own pale colour on top)
	t *= mix(vec3(1.0), vec3(0.86, 1.0, 1.06), smoothstep(300.0, 2000.0, d));
	return t * water_tint;
}

float water_roughness(float d) {
	return mix(0.22, 0.86, smoothstep(20.0, 350.0, d));
}

float water_normal_depth(float d) {
	return mix(0.55, 0.04, smoothstep(30.0, 500.0, d)); // (regular stripes further away)
}
