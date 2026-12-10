// (12 Dec 2026) The look of the rivers and lakes at every distance, shared by the sectors' water
// (water.gdshader) and the far lakes of the horizon terrain (alpine_terrain.gdshaderinc). Their
// colour and texture is the owner's water texture (assets/water/ocean_wave/woter.jpg, the same one
// the wave model under the bridges carries; here its tiling copy woter_tile.png, without the
// photo's light-to-dark gradient that showed as stripes, and with mipmaps), drifting slowly in two layers, with a broad variation
// on top so a lake far away keeps light and dark patches instead of one flat colour.
// The far water used to turn pale cyan or white: smooth water reflects the bright sky more and
// more towards a grazing view, and from far away every view is grazing. Godot's reflection at a
// grazing angle grows to (1 - roughness): water_roughness() raises the roughness with the distance
// (and the wave normals fade, they would only shimmer there), so far water keeps its own teal and
// shows only a soft, darker share of the sky.
uniform sampler2D water_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 water_tint : source_color = vec3(0.62, 0.74, 0.76); // water absorbs: darker than the texture lit as ground
uniform vec3 water_mean : source_color = vec3(0.21, 0.35, 0.38); // the texture's mean colour (its far mip)

const float WATER_TILE_M = 9.0; // metres per tile, as on the wave model (BridgeWater.TEX_TILE)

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
	vec3 a = texture(water_tex, w / WATER_TILE_M + TIME * vec2(0.011, 0.017)).rgb;
	vec3 b = texture(water_tex, mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * w / (WATER_TILE_M * 3.7) - TIME * vec2(0.008, 0.005)).rgb;
	vec3 t = mix(a, b, 0.45);
	// the small tiles would show a regular grid further away: there they give way to their mean
	// colour, and the broad patches below carry the texture's light and dark
	t = mix(t, water_mean, smoothstep(200.0, 700.0, d));
	vec3 c = texture(water_tex, mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * w / 97.0 + TIME * vec2(0.003, -0.002)).rgb;
	t = mix(t, c, 0.35 * smoothstep(60.0, 300.0, d));
	// broad light and dark patches (wind on the water), slowly moving: seen from far away
	float mm = water_noise(w / 140.0 + TIME * vec2(0.010, 0.006)) * 0.6 + water_noise(w / 520.0 - TIME * vec2(0.003, 0.005)) * 0.4;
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
