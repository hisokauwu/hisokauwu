// Asfalto con marcas viales, rodadas, grietas y efecto mojado con charcos que reflejan el cielo.
shader_type spatial;

uniform sampler2D asphalt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float asphalt_is_color = 0.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float road_width = 14.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float across = UV.x * road_width;   // metros desde el borde izquierdo
	float along = UV.y;                 // metros a lo largo de la carretera
	vec2 tuv = vec2(across, along) * 0.22;
	vec4 at = texture(asphalt_tex, tuv);
	float big = texture(noise_tex, wpos.xz * 0.04).r;
	float fine = texture(noise_tex, wpos.xz * 0.9).r;
	vec3 asphalt = mix(vec3(0.11, 0.11, 0.115) + vec3(0.12) * at.r, at.rgb, asphalt_is_color);
	asphalt *= 0.82 + 0.35 * big;
	asphalt += vec3(0.04) * step(0.82, fine);   // árido claro

	// Rodadas más oscuras y pulidas en cada carril
	float half_w = road_width * 0.5;
	float lane_pos = mod(across, half_w) - half_w * 0.5;
	float tracks = smoothstep(0.55, 0.1, abs(abs(lane_pos) - 0.95));
	asphalt *= 1.0 - 0.18 * tracks;

	// Parches de reparación
	float patch = step(0.74, texture(noise_tex, vec2(across * 0.05, along * 0.012)).r);
	asphalt = mix(asphalt, asphalt * 0.65, patch * 0.8);

	// Marcas: líneas de borde continuas y central discontinua (6 m / 6 m)
	float edge = step(0.30, across) * step(across, 0.48) + step(road_width - 0.48, across) * step(across, road_width - 0.30);
	float center = step(abs(across - half_w), 0.075) * step(0.5, fract(along / 12.0));
	float mark = clamp(edge + center, 0.0, 1.0) * (0.75 + 0.25 * at.r) * (0.8 + 0.2 * fine);
	vec3 c = mix(asphalt, vec3(0.86, 0.86, 0.82), mark);

	// Mojado + charcos en las rodadas y zonas bajas
	float puddle = smoothstep(0.6, 0.7, texture(noise_tex, wpos.xz * 0.025).r + tracks * 0.12) * wetness;
	float w = clamp(wetness * 0.75 + puddle, 0.0, 1.0);
	ALBEDO = c * (1.0 - 0.5 * w * (1.0 - mark * 0.5));
	ROUGHNESS = mix(mix(0.88, 0.62, mark), 0.04, w);
	SPECULAR = mix(0.45, 1.0, w);
	METALLIC = 0.0;
	NORMAL_MAP = mix(texture(normal_tex, tuv * 2.0).rgb, vec3(0.5, 0.5, 1.0), clamp(puddle * 1.5 + w * 0.3, 0.0, 1.0));
	NORMAL_MAP_DEPTH = 0.8;
}
