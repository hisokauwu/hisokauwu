// Level-of-detail cross-fade for the vegetation (foliage.gdshaderinc, veg_impostor.gdshader).
// veg_band_keep: 1 inside the band, falling to 0 across the fade zone centred on each band edge
// (none at band.x == 0). Two neighbouring levels get k and 1 - k at the same distance.
// veg_dither_cut: true where this pixel is left out, from a 4x4 ordered (Bayer) pattern on the
// screen: a level with keep k draws a fraction k of its pixels, the next level the others.
float veg_band_keep(float d, vec2 b, vec2 f) {
	float k_in = 1.0;
	if (b.x > 0.0) {
		k_in = f.x > 0.0 ? clamp((d - (b.x - 0.5 * f.x)) / f.x, 0.0, 1.0) : step(b.x, d);
	}
	float k_out = f.y > 0.0 ? clamp(((b.y + 0.5 * f.y) - d) / f.y, 0.0, 1.0) : step(d, b.y - 0.0001);
	return min(k_in, k_out);
}

float veg_bayer(vec2 frag) {
	ivec2 p = ivec2(mod(floor(frag), 4.0));
	int i = p.x + p.y * 4;
	// 4x4 Bayer matrix, row by row
	const float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}

bool veg_dither_cut(float keep, vec2 frag) {
	return keep < 0.999 && keep <= veg_bayer(frag);
}
