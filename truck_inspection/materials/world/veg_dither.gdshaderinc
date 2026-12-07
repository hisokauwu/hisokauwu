// Level-of-detail cross-fade for the vegetation (foliage.gdshaderinc, veg_impostor.gdshader).
// veg_band_keep: 1 inside the band, falling to 0 across the fade zone centred on each band edge
// (none at band.x == 0). Two neighbouring levels get k and 1 - k at the same distance.
// The fade is anchored to the object, never to the screen: a level with keep k leaves out the
// parts (leaf-card triangles, picture cells) whose own fixed random value is >= k. While the
// truck drives, a part changes state once, when its threshold is passed, and stays so; nothing
// crawls or shimmers over the moving trees (a pattern fixed to the screen did).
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
