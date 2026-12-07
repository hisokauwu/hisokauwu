// Alpine buildings (AlpineBuildings): one material for every wall, roof and part of a sector.
// COLOR.rgb = base colour; COLOR.a * 10 = surface type:
//   0 plaster + windows, 1 timber boards + windows, 2 stone + windows, 3 metal cladding,
//   4 roof (tiles / slate), 5 shop front (glass), 6 plain, 7 plaster, 8 timber, 9 stone (no windows).
// UV = metres on the surface (x along, y up; on roofs y down the slope). Windows have frames and
// painted wooden shutters (green or red-brown, per building), and glow at night.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D grain_tex : filter_linear_mipmap, repeat_enable;
uniform float night = 0.0;

varying vec3 wpos;
varying flat int type;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	type = int(COLOR.a * 10.0);
}

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 17.7))) * 9137.1);
}

void fragment() {
	vec3 base = COLOR.rgb;
	float g = texture(grain_tex, (wpos.xz + wpos.yy) * 0.6).r;
	vec2 uv = UV;
	vec3 col = base * (0.9 + g * 0.18);
	float rough = 0.88;
	float win = 0.0;
	float lit_win = 0.0;
	// surface pattern
	if (type == 1 || type == 8) {
		// horizontal timber boards, dark joints, a little colour per board
		float board = floor(uv.y / 0.21);
		float j = smoothstep(0.0, 0.03, fract(uv.y / 0.21)) * smoothstep(1.0, 0.94, fract(uv.y / 0.21));
		col *= (0.82 + 0.18 * j) * (0.92 + 0.16 * hash2(vec2(board, floor(wpos.x * 0.1 + wpos.z * 0.1))));
	} else if (type == 2 || type == 9) {
		// coursed rubble stone: blocks with lighter mortar
		float row = floor(uv.y / 0.36);
		float bx = uv.x / 0.62 + mod(row, 2.0) * 0.5;
		vec2 f = vec2(fract(bx), fract(uv.y / 0.36));
		float m = smoothstep(0.0, 0.06, f.x) * smoothstep(1.0, 0.94, f.x) * smoothstep(0.0, 0.1, f.y) * smoothstep(1.0, 0.9, f.y);
		float v = hash2(vec2(floor(bx), row));
		col = mix(vec3(0.78, 0.76, 0.72), base * (0.75 + 0.45 * v) * (0.9 + g * 0.2), m);
	} else if (type == 3) {
		// trapezoidal metal sheet: vertical ribs
		float r = fract(uv.x / 0.3);
		col *= 0.86 + 0.14 * smoothstep(0.35, 0.5, r) * smoothstep(0.85, 0.7, r);
		rough = 0.55;
	} else if (type == 4) {
		// roof: courses of tiles / slates down the slope
		float row = mod(uv.y, 0.32) / 0.32;
		float groove = smoothstep(0.0, 0.16, row);
		float tile = mod(uv.x + step(0.5, mod(floor(uv.y / 0.32), 2.0)) * 0.14, 0.28) / 0.28;
		float seam = smoothstep(0.0, 0.08, tile) * smoothstep(1.0, 0.92, tile);
		col = base * (0.66 + 0.34 * groove) * (0.86 + 0.14 * seam) * (0.86 + g * 0.26);
		rough = 0.75;
	}
	// windows: plaster, timber, stone walls (a grid per storey); the shop front's big panes
	if (type <= 2 || type == 5) {
		vec2 sp = type == 1 ? vec2(2.6, 2.8) : (type == 5 ? vec2(2.6, 3.2) : vec2(3.0, 2.8));
		vec2 ws = type == 1 ? vec2(1.0, 1.25) : (type == 5 ? vec2(2.2, 2.4) : vec2(1.1, 1.35));
		float sill = type == 5 ? 0.35 : 0.95;
		vec2 cell = vec2(mod(uv.x, sp.x) - sp.x * 0.5, mod(uv.y, sp.y) - sill);
		vec2 id = floor(vec2(uv.x / sp.x, uv.y / sp.y));
		float inside = step(0.0, uv.y);
		win = step(abs(cell.x), ws.x * 0.5) * step(0.0, cell.y) * step(cell.y, ws.y) * inside;
		float fr = step(abs(cell.x), ws.x * 0.5 + 0.09) * step(-0.09, cell.y) * step(cell.y, ws.y + 0.09) * inside;
		// mullions: a cross in the house windows
		float mull = max(win * (1.0 - step(0.035, abs(cell.x))), win * (1.0 - step(0.035, abs(cell.y - ws.y * 0.6)))) * step(float(type), 2.5);
		vec3 frame = type == 5 ? vec3(0.18, 0.18, 0.19) : vec3(0.93, 0.92, 0.88);
		col = mix(col, frame, max(fr - win, mull));
		// shutters beside the windows (painted timber, per building colour)
		if (type <= 1) {
			float sh = step(ws.x * 0.5 + 0.12, abs(cell.x)) * step(abs(cell.x), ws.x * 0.5 + 0.62) * step(0.0, cell.y) * step(cell.y, ws.y) * inside;
			float pick = hash2(floor(wpos.xz / 40.0));
			vec3 shc = pick < 0.5 ? vec3(0.12, 0.3, 0.15) : (pick < 0.8 ? vec3(0.45, 0.12, 0.08) : vec3(0.75, 0.74, 0.7));
			float slat = 0.85 + 0.15 * step(0.5, fract(cell.y / 0.12));
			col = mix(col, shc * slat, sh);
		}
		win *= 1.0 - mull;
		vec3 glass = vec3(0.09, 0.12, 0.15) + vec3(0.12, 0.14, 0.16) * smoothstep(0.2, 1.0, cell.y / ws.y);
		col = mix(col, glass, win);
		lit_win = win * step(0.45, hash2(id + floor(wpos.xz * 0.05)));
	}
	ALBEDO = col;
	ROUGHNESS = mix(rough, 0.08, win);
	METALLIC = win * 0.2 + (type == 3 ? 0.25 : 0.0);
	EMISSION = vec3(1.0, 0.78, 0.45) * lit_win * night * 1.6;
}
