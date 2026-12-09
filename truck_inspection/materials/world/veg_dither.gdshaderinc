// Level-of-detail cross-fade for the vegetation (foliage.gdshaderinc, veg_impostor.gdshader).
// veg_band_keep: 1 inside the band, falling to 0 across the fade zone centred on each band edge
// (none at band.x == 0). Two neighbouring levels get k and 1 - k at the same distance.
// The fade is anchored to the object, never to the screen: a level with keep k leaves out the
// parts (leaf-card triangles, picture cells) whose own fixed random value is >= k. While the
// truck drives, a part changes state once, when its threshold is passed, and stays so; nothing
// crawls or shimmers over the moving trees (a pattern fixed to the screen did).
// Forward-biased distance (9 Dec 2026, the owner: trees must appear well ahead of the truck, along
// the road, before it gets there). veg_ahead: up to 6 points on the road ahead of the truck (x, z,
// cost, on), set every frame by MasterVegetation. A plant's distance is the smaller of its plain
// distance to the truck (focus) and, for each point, its distance to that point plus the point's
// cost (0.6 x how far along the road it lies). So a tree 250 m ahead beside the road counts as
// about 150 m: it is drawn with the level the truck would see at 150 m. Behind and beside the
// truck nothing changes. The same rule on the CPU: VegSector.metric (the rings hold exactly what
// these bands draw). The shadow level and the grass keep the plain distance (veg_ahead all off).
uniform vec4 veg_ahead[6];

float veg_dist(vec2 o, vec2 f) {
	float d = distance(o, f);
	for (int i = 0; i < 6; i++) {
		vec4 a = veg_ahead[i];
		if (a.w > 0.5) {
			d = min(d, distance(o, a.xy) + a.z);
		}
	}
	return d;
}

float veg_band_keep(float d, vec2 b, vec2 f) {
	float k_in = 1.0;
	if (b.x > 0.0) {
		k_in = f.x > 0.0 ? clamp((d - (b.x - 0.5 * f.x)) / f.x, 0.0, 1.0) : step(b.x, d);
	}
	float k_out = f.y > 0.0 ? clamp(((b.y + 0.5 * f.y) - d) / f.y, 0.0, 1.0) : step(d, b.y - 0.0001);
	return min(k_in, k_out);
}

float veg_hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

// The keep at the band's start and at its end separately (x: fading in, y: fading out).
vec2 veg_band_keeps(float d, vec2 b, vec2 f) {
	float k_in = 1.0;
	if (b.x > 0.0) {
		k_in = f.x > 0.0 ? clamp((d - (b.x - 0.5 * f.x)) / f.x, 0.0, 1.0) : step(b.x, d);
	}
	float k_out = f.y > 0.0 ? clamp(((b.y + 0.5 * f.y) - d) / f.y, 0.0, 1.0) : step(d, b.y - 0.0001);
	return vec2(k_in, k_out);
}

// true where a part with random value r is left out. Fading out it goes when k_out <= r,
// fading in it comes when k_in > 1 - r: with the same r in two neighbouring levels (k_in of the
// next = 1 - k_out of this one) exactly one of them draws the part.
bool veg_fade_cut(vec2 k, float r) {
	return (k.y < 0.999 && k.y <= r) || (k.x < 0.999 && k.x <= 1.0 - r);
}
