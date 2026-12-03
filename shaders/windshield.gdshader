// Gotas de lluvia en el parabrisas que los limpiaparabrisas van barriendo.
// El parabrisas mide `size` metros; los ejes de los limpias están abajo, en pivot_l y pivot_r.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float rain : hint_range(0.0, 1.0) = 0.0;
uniform float wiper_on = 0.0;
uniform float wipe_time = 0.0;
uniform float wiper_period = 1.7;
uniform float wiper_sweep = 1.9;
uniform float wiper_len = 1.0;
uniform vec2 size = vec2(2.3, 1.05);
uniform vec2 pivot_l = vec2(0.55, -0.02);
uniform vec2 pivot_r = vec2(1.6, -0.02);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

// Segundos desde la última pasada del limpiaparabrisas por este punto.
float wipe_age(vec2 p, vec2 pivot) {
	vec2 d = p - pivot;
	if (wiper_on < 0.5 || length(d) > wiper_len) return 1000.0;
	// Ángulo desde la posición de reposo (horizontal hacia la derecha), girando hacia arriba
	float phi = clamp(atan(d.y, d.x), 0.0, PI);
	if (phi > wiper_sweep) return 1000.0;
	float omega = TAU / wiper_period;
	float p1 = acos(clamp(1.0 - 2.0 * phi / wiper_sweep, -1.0, 1.0)) / omega;
	float T = wiper_period;
	if (wipe_time < p1) return 1000.0;
	float m = mod(wipe_time, T);
	float age;
	if (m >= T - p1) age = m - (T - p1);
	else if (m >= p1) age = m - p1;
	else age = m + p1;
	return age;
}

void fragment() {
	vec2 p = vec2(UV.x, 1.0 - UV.y) * size;
	float age = min(wipe_age(p, pivot_l), wipe_age(p, pivot_r));
	float alpha = 0.0;
	vec3 col = vec3(0.0);
	// Varias capas de gotas de distinto tamaño
	for (int li = 0; li < 3; li++) {
		float scale = 26.0 + float(li) * 17.0;
		vec2 g = p * scale;
		vec2 cell = floor(g);
		vec2 f = fract(g) - 0.5;
		float r = hash(cell + float(li) * 13.1);
		vec2 off = vec2(hash(cell + 3.7), hash(cell + 9.2)) - 0.5;
		float radius = mix(0.12, 0.38, hash(cell + 5.3));
		// cada gota aparece al cabo de un tiempo tras la pasada del limpia
		float appear = r * 4.0 / max(rain, 0.05);
		float present = step(r, rain * 0.85) * smoothstep(appear, appear + 0.4, age);
		float dist = length((f - off * 0.5) * vec2(1.0, 0.8));
		float drop = smoothstep(radius, radius * 0.6, dist) * present;
		float rim = smoothstep(radius * 0.55, radius * 0.95, dist) * drop;
		alpha = max(alpha, drop * 0.45 + rim * 0.25);
		col += vec3(0.78, 0.82, 0.88) * drop * 0.35 + vec3(1.0) * rim * 0.2;
	}
	// Película de agua general cuando llueve sin limpias
	float film = rain * 0.08 * smoothstep(0.0, 6.0, age);
	ALBEDO = col + vec3(0.7, 0.75, 0.8) * film;
	ALPHA = clamp(alpha + film, 0.0, 0.85);
}
