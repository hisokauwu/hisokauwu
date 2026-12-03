// Cielo: degradado, sol, atardecer, noche con estrellas y nubes animadas (cobertura y tormenta ajustables).
shader_type sky;

uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.35;
uniform float storm : hint_range(0.0, 1.0) = 0.0;
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float flash : hint_range(0.0, 1.0) = 0.0;     // relámpago
uniform vec2 cloud_offset = vec2(0.0);                // las nubes se mueven con el viento
uniform float haze : hint_range(0.0, 1.0) = 0.0;      // neblina en el horizonte

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 top = mix(vec3(0.20, 0.42, 0.80), vec3(0.36, 0.39, 0.43), storm);
	vec3 hor = mix(vec3(0.70, 0.80, 0.90), vec3(0.62, 0.64, 0.66), storm);
	vec3 col = mix(hor, top, pow(clamp(h, 0.0, 1.0), 0.45));

	vec3 sun_dir = LIGHT0_DIRECTION;
	float sun_h = sun_dir.y;
	float dusk = (1.0 - smoothstep(0.0, 0.3, sun_h)) * smoothstep(-0.15, 0.02, sun_h);
	float toward_sun = pow(max(dot(normalize(vec3(d.x, 0.0, d.z) + 0.0001), normalize(vec3(sun_dir.x, 0.0, sun_dir.z) + 0.0001)), 0.0), 2.0);
	col = mix(col, vec3(1.0, 0.52, 0.25), dusk * pow(1.0 - abs(h), 4.0) * (0.35 + 0.65 * toward_sun) * (1.0 - storm * 0.7));

	vec3 night_col = mix(vec3(0.015, 0.02, 0.045), vec3(0.05, 0.07, 0.11), 1.0 - clamp(h, 0.0, 1.0));
	col = mix(col, night_col, night);
	if (h > 0.0) {
		vec2 sp = floor(d.xz / (h + 0.2) * 260.0);
		float star = step(0.9975, hash(sp)) * night * (1.0 - storm) * smoothstep(0.05, 0.3, h);
		col += vec3(star);
	}

	if (LIGHT0_ENABLED) {
		float sd = max(dot(d, sun_dir), 0.0);
		float vis = (1.0 - storm) * (1.0 - night);
		col += LIGHT0_COLOR * (smoothstep(0.99985, 0.99995, sd) * 12.0 + pow(sd, 400.0) * 0.6 + pow(sd, 12.0) * 0.12) * vis;
	}

	if (h > -0.02) {
		vec2 uv = d.xz / (max(h, 0.0) + 0.12) * 0.22 + cloud_offset;
		float n = texture(cloud_noise, uv).r * 0.6 + texture(cloud_noise, uv * 2.9 + 0.31).r * 0.3 + texture(cloud_noise, uv * 7.3).r * 0.1;
		float cover = mix(cloud_cover, 1.0, storm * 0.9);
		float c = smoothstep(1.05 - cover, 1.35 - cover, n);
		vec3 lit = mix(vec3(1.0, 0.98, 0.96), vec3(0.50, 0.52, 0.55), storm);
		lit = mix(lit, vec3(1.0, 0.65, 0.45), dusk * 0.6);
		vec3 shade = mix(vec3(0.62, 0.66, 0.72), vec3(0.28, 0.30, 0.33), storm);
		vec3 cc = mix(lit, shade, smoothstep(0.4, 1.0, n)) * mix(1.0, 0.06, night);
		col = mix(col, cc, c * smoothstep(-0.02, 0.12, h));
	}
	// Neblina: el horizonte se vuelve blanquecino
	col = mix(col, mix(vec3(0.78, 0.8, 0.82), vec3(0.04, 0.05, 0.07), night), haze * (1.0 - smoothstep(0.0, 0.35, abs(h))));
	// Relámpago: ilumina todo el cielo y sobre todo las nubes
	col += vec3(0.75, 0.8, 1.0) * flash * (0.6 + 0.4 * smoothstep(-0.05, 0.4, h));
	if (h < 0.0) {
		col = mix(col, hor * mix(0.55, 0.05, night), smoothstep(0.0, -0.15, h));
	}
	COLOR = col;
}
