// Facades and roofs of the master-map buildings: ONE material for every procedural building of a
// sector (one draw call), the look chosen per vertex:
//   COLOR.rgb  base colour of the face (sRGB: plaster, brick, cladding, roof tiles…)
//   COLOR.a    style code / 20 (see BuildingKit.S_*)
//   UV.x       variant * 1000 + metres along the wall (the variant picks frames, shutters, sign
//              and glass colours from fixed, realistic palettes; never a random colour)
//   UV.y       metres above the ground floor (walls) or down the slope (pitched roofs)
// Windows, brick courses, shop fronts, curtain walls, cladding ribs and planks are drawn here, so
// the meshes stay boxes (cheap on Android). Lit windows at night (night = 0..1, set by TimeOfDay).
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D grain_tex : filter_linear_mipmap, repeat_enable;
uniform float night = 0.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 lin(vec3 c) {
	return pow(c, vec3(2.2));
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 17.7))) * 9137.1);
}

// Window grid: x = glass, y = frame (masks 0/1), z = lit (0/1 at random per window).
vec3 windows(float u, float v, vec2 size, vec2 spacing, float sill, float v0) {
	if (v < v0) {
		return vec3(0.0);
	}
	float vv = v - v0;
	vec2 cell = vec2(mod(u, spacing.x) - spacing.x * 0.5, mod(vv, spacing.y) - sill);
	vec2 id = floor(vec2(u / spacing.x, vv / spacing.y));
	float g = step(abs(cell.x), size.x * 0.5) * step(0.0, cell.y) * step(cell.y, size.y);
	float f = step(abs(cell.x), size.x * 0.5 + 0.1) * step(-0.12, cell.y) * step(cell.y, size.y + 0.1);
	float lit = step(0.62, hash(id + floor(wpos.xz * 0.05)));
	return vec3(g, f, lit);
}

// Accent colours (sRGB): frames / shutters / shop fascias / glass tints, by palette and variant.
vec3 shutter(float k) {
	int i = int(mod(k, 5.0));
	if (i == 0) return vec3(0.24, 0.38, 0.28); // green
	if (i == 1) return vec3(0.40, 0.28, 0.18); // brown
	if (i == 2) return vec3(0.34, 0.42, 0.50); // blue-grey
	if (i == 3) return vec3(0.93, 0.92, 0.88); // white
	return vec3(0.48, 0.20, 0.17);             // dark red
}

vec3 fascia(float k) {
	int i = int(mod(k, 6.0));
	if (i == 0) return vec3(0.70, 0.12, 0.10); // red
	if (i == 1) return vec3(0.10, 0.28, 0.55); // blue
	if (i == 2) return vec3(0.13, 0.42, 0.24); // green
	if (i == 3) return vec3(0.85, 0.52, 0.10); // orange
	if (i == 4) return vec3(0.18, 0.18, 0.20); // anthracite
	return vec3(0.92, 0.92, 0.90);             // white
}

vec3 tint(float k) {
	int i = int(mod(k, 4.0));
	if (i == 0) return vec3(0.22, 0.33, 0.40); // blue-green
	if (i == 1) return vec3(0.25, 0.27, 0.30); // grey
	if (i == 2) return vec3(0.33, 0.28, 0.22); // bronze
	return vec3(0.18, 0.30, 0.45);             // blue
}

void fragment() {
	int s = int(round(COLOR.a * 20.0));
	float variant = floor(UV.x / 1000.0 + 0.0001);
	float u = UV.x - variant * 1000.0;
	float v = UV.y;
	float g = texture(grain_tex, (wpos.xz + wpos.yy) * 0.6).r;
	vec3 base = lin(COLOR.rgb) * (0.9 + g * 0.18);
	vec3 col = base;
	float rough = 0.88;
	float metal = 0.0;
	float glass = 0.0;
	float lit = 0.0;
	vec3 glass_col = lin(vec3(0.10, 0.13, 0.15));
	// fine patterns (brick courses, tiles, ribs, boards) fade to their mean colour when a pixel
	// covers more than a few centimetres: no moire in the distance
	float px = max(fwidth(u), fwidth(v));
	float fine = 1.0 - smoothstep(0.03, 0.08, px);

	if (s == 1) { // flat roof: bitumen / gravel
		col = base * (0.8 + g * 0.3);
		rough = 0.95;
	} else if (s == 2) { // clay tiles: courses down the slope, staggered joints
		float course = fract(v / 0.34);
		float row = floor(v / 0.34);
		float joint = step(0.92, fract(u / 0.26 + row * 0.5));
		col = base * mix(0.9, (0.78 + 0.25 * smoothstep(0.0, 0.85, course)) * (1.0 - joint * 0.25), fine);
		rough = 0.8;
	} else if (s == 3) { // profiled metal sheet roof
		float rib = abs(fract(u / 0.6) - 0.5) * 2.0;
		col = base * mix(0.92, 0.85 + 0.15 * rib, fine);
		rough = 0.5;
		metal = 0.4;
	} else if (s == 4 || s == 9) { // plaster (town) / rural render with stone plinth
		bool rural = s == 9;
		vec2 sz = rural ? vec2(0.95, 1.15) : vec2(1.25 + mod(variant, 2.0) * 0.2, 1.45);
		vec2 sp = rural ? vec2(4.2, 3.0) : vec2(3.1 + mod(variant, 3.0) * 0.3, 3.0);
		vec3 w = windows(u, v, sz, sp, rural ? 1.0 : 0.9, 0.0);
		vec3 frame = rural ? lin(shutter(variant + 1.0)) : lin(vec3(0.93, 0.92, 0.88));
		// shutters beside the windows (most variants)
		float cx = mod(u, sp.x) - sp.x * 0.5;
		float cy = mod(max(v, 0.0), sp.y) - (rural ? 1.0 : 0.9);
		float sh = step(sz.x * 0.5 + 0.1, abs(cx)) * step(abs(cx), sz.x * 0.5 + 0.1 + sz.x * 0.45) * step(0.0, cy) * step(cy, sz.y);
		sh *= step(0.5, mod(variant, 4.0)) * step(0.0, v);
		col = mix(col, lin(shutter(variant)), sh);
		col = mix(col, frame, w.y);
		glass = w.x;
		lit = w.z;
		// plinth
		float pl = 1.0 - step(rural ? 0.8 : 0.5, v);
		col = mix(col, rural ? lin(vec3(0.55, 0.5, 0.44)) * (0.8 + g * 0.4) : base * 0.72, pl);
	} else if (s == 5) { // brick with stone lintels and white frames
		float row = floor(v / 0.075);
		float mortar = max(step(0.86, fract(v / 0.075)), step(0.95, fract(u / 0.24 + row * 0.5)));
		vec3 bcol = base * (0.85 + 0.3 * hash(vec2(floor(u / 0.24 + row * 0.5), row)));
		bcol = mix(bcol, lin(vec3(0.78, 0.76, 0.72)), mortar * 0.7);
		col = mix(mix(base, lin(vec3(0.78, 0.76, 0.72)), 0.12), bcol, fine);
		vec3 w = windows(u, v, vec2(1.2, 1.6), vec2(3.0, 3.1), 0.85, 0.0);
		float cx = mod(u, 3.0) - 1.5;
		float cy = mod(max(v, 0.0), 3.1) - 0.85;
		float lintel = step(abs(cx), 0.75) * step(1.6, cy) * step(cy, 1.85);
		col = mix(col, lin(vec3(0.82, 0.8, 0.74)), lintel);
		col = mix(col, lin(vec3(0.92, 0.92, 0.88)), w.y);
		glass = w.x;
		lit = w.z;
	} else if (s == 6) { // shops: glazed ground floor, fascia band, windows above
		if (v < 3.4) {
			float m = step(0.92, fract(u / 3.0)) + step(v, 0.45) + step(3.15, v);
			glass = (1.0 - min(m, 1.0)) * step(0.0, v);
			col = mix(lin(vec3(0.16, 0.16, 0.17)), col, step(v, 0.0));
			lit = 1.0;
			glass_col = lin(vec3(0.16, 0.2, 0.22));
		} else if (v < 4.3) {
			col = lin(fascia(variant)) * (0.92 + g * 0.1);
			rough = 0.4;
		} else {
			vec3 w = windows(u, v, vec2(1.6, 1.5), vec2(3.4, 3.2), 0.9, 4.3);
			col = mix(col, lin(vec3(0.2, 0.2, 0.21)), w.y);
			glass = w.x;
			lit = w.z;
		}
	} else if (s == 7) { // offices: curtain wall, spandrel band per floor, mullions
		float fl = mod(max(v, 0.0), 3.6);
		float spandrel = step(fl, 0.9);
		float mull = step(0.95, fract(u / 1.5));
		glass_col = lin(tint(variant));
		glass = (1.0 - spandrel) * (1.0 - mull) * step(0.0, v);
		col = mix(col, lin(vec3(0.6, 0.62, 0.64)), mull);
		lit = step(0.6, hash(floor(vec2(u / 1.5, v / 3.6)) + floor(wpos.xz * 0.03)));
		metal = 0.3 * (1.0 - glass);
		rough = mix(0.5, 0.88, spandrel);
	} else if (s == 8) { // industrial cladding: vertical ribs, concrete plinth, clerestory strip
		float rib = abs(fract(u / 0.25) - 0.5) * 2.0;
		col = base * mix(0.94, 0.86 + 0.16 * rib, fine);
		metal = 0.3;
		rough = 0.55;
		float strip = step(5.0, v) * step(v, 5.8) * step(0.5, mod(variant, 2.0));
		col = mix(col, lin(vec3(0.75, 0.8, 0.82)), strip * step(0.06, fract(u / 2.0)));
		float pl = 1.0 - step(1.1, v);
		col = mix(col, lin(vec3(0.62, 0.62, 0.6)) * (0.85 + g * 0.3), pl);
	} else if (s == 10) { // timber boards (barns, sheds)
		float board = abs(fract(u / 0.22) - 0.5);
		col = base * mix(0.92, (0.8 + 0.3 * hash(vec2(floor(u / 0.22), 3.0))) * (1.0 - step(0.46, board) * 0.45), fine);
		rough = 0.9;
	} else if (s == 11) { // plain concrete with panel joints
		float j = max(step(0.985, fract(u / 3.0)), step(0.985, fract(v / 3.0)));
		col = base * (1.0 - j * 0.25);
	} else if (s == 12) { // airport terminal: full-height glazing, mullions and transoms
		float mull = step(0.94, fract(u / 2.5));
		float tran = step(0.95, fract(v / 4.5));
		glass_col = lin(vec3(0.30, 0.42, 0.48));
		glass = (1.0 - max(mull, tran)) * step(0.4, v);
		col = mix(col, lin(vec3(0.85, 0.86, 0.87)), max(mull, tran));
		lit = 1.0;
		metal = 0.4;
		rough = 0.35;
	} else if (s == 13) { // hangar / roller doors: panels with horizontal ribs
		float rib = step(0.88, fract(v / 0.6));
		float panel = step(0.97, fract(u / 6.0));
		col = base * (1.0 - rib * 0.2 - panel * 0.35);
		metal = 0.35;
		rough = 0.5;
	} else if (s == 14) { // control tower cab: dark tilted glazing with slim mullions
		float mull = step(0.95, fract(u / 2.0));
		glass_col = lin(vec3(0.10, 0.17, 0.20));
		glass = 1.0 - mull;
		col = lin(vec3(0.3, 0.3, 0.32));
		lit = 1.0;
	}
	ALBEDO = mix(col, glass_col, glass);
	ROUGHNESS = mix(rough, 0.07, glass);
	METALLIC = mix(metal, 0.25, glass);
	EMISSION = lin(vec3(1.0, 0.8, 0.5)) * glass * lit * night * 0.9;
}
