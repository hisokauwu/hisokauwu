// Carretera: asfalto de la foto del usuario (textures/asphalt.png, sin las marcas) + marcas viales
// dibujadas aquí en su sitio (bordes blancos continuos y central amarilla discontinua, como en la foto),
// rodadas, parches, desgaste de la pintura y efecto mojado con charcos que reflejan el cielo.
// Para que no se note la repetición se mezclan dos lecturas del asfalto a escalas y giros distintos.
shader_type spatial;

uniform sampler2D asphalt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float asphalt_is_color = 0.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float road_width = 14.0;
// Tamaño real de la loseta de asfalto (m): a lo largo y a lo ancho de la carretera
uniform vec2 tile_m = vec2(16.0, 8.0);
// Marcas (medidas de la foto, ajustadas a medidas reales)
uniform float edge_offset = 0.35;     // distancia del borde a la línea blanca
uniform float edge_width = 0.2;
uniform float center_width = 0.15;
uniform float dash_len = 3.7;
uniform float dash_period = 8.3;
uniform vec3 edge_color : source_color = vec3(0.88, 0.88, 0.85);
uniform vec3 center_color : source_color = vec3(0.86, 0.62, 0.12);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 asphalt_at(vec2 m, float sel) {
	// m = (a lo largo, a lo ancho) en metros
	vec2 uv1 = m / tile_m;
	// segunda lectura girada 90° y a otra escala, con desplazamiento
	vec2 uv2 = vec2(m.y, -m.x) / (tile_m * 1.37) + vec2(0.37, 0.61);
	vec3 a = mix(texture(asphalt_tex, uv1).rgb, texture(asphalt_tex, uv2).rgb, sel * 0.6);
	// grano fino cerca de la cámara
	a *= 0.9 + 0.2 * texture(asphalt_tex, m * 0.6).r;
	return a;
}

void fragment() {
	float across = UV.x * road_width;   // metros desde el borde izquierdo
	float along = UV.y;                 // metros a lo largo de la carretera
	vec2 m = vec2(along, across);
	float big = texture(noise_tex, wpos.xz * 0.04).r;
	float fine = texture(noise_tex, wpos.xz * 0.9).r;
	vec3 asphalt;
	if (asphalt_is_color > 0.5) {
		float sel = smoothstep(0.35, 0.65, texture(noise_tex, wpos.xz * 0.012).r);
		asphalt = asphalt_at(m, sel);
	} else {
		asphalt = vec3(0.11, 0.11, 0.115) + vec3(0.12) * texture(asphalt_tex, m * 0.22).r;
	}
	asphalt *= 0.86 + 0.28 * big;

	// Rodadas más oscuras y pulidas en cada carril
	float half_w = road_width * 0.5;
	float lane_pos = mod(across, half_w) - half_w * 0.5;
	float tracks = smoothstep(0.55, 0.1, abs(abs(lane_pos) - 0.95));
	asphalt *= 1.0 - 0.14 * tracks;

	// Parches de reparación
	float patch = step(0.76, texture(noise_tex, vec2(across * 0.05, along * 0.012)).r);
	asphalt = mix(asphalt, asphalt * 0.7, patch * 0.8);

	// Marcas viales con bordes suaves (sin dientes de sierra a distancia)
	float aa = max(fwidth(across), 0.01);
	float e1 = smoothstep(edge_offset - aa, edge_offset + aa, across) * (1.0 - smoothstep(edge_offset + edge_width - aa, edge_offset + edge_width + aa, across));
	float e2r = road_width - edge_offset;
	float e2 = smoothstep(e2r - edge_width - aa, e2r - edge_width + aa, across) * (1.0 - smoothstep(e2r - aa, e2r + aa, across));
	float edge = e1 + e2;
	float cw = center_width * 0.5;
	float cline = 1.0 - smoothstep(cw - aa, cw + aa, abs(across - half_w));
	float aal = max(fwidth(along), 0.02);
	float ph = mod(along, dash_period);
	cline *= smoothstep(0.0, aal, ph) * (1.0 - smoothstep(dash_len - aal, dash_len + aal, ph));
	// Pintura gastada: deja ver las grietas del asfalto
	float wear = smoothstep(0.25, 0.55, texture(noise_tex, vec2(across * 0.4, along * 0.07)).r * 0.6 + fine * 0.4);
	float crack = smoothstep(0.05, 0.16, dot(asphalt, vec3(0.333)));
	float paint = clamp(edge + cline, 0.0, 1.0) * mix(1.0, 0.75, wear) * mix(0.55, 1.0, crack);
	vec3 paint_col = mix(edge_color, center_color, step(0.5, cline));
	vec3 c = mix(asphalt, paint_col, paint);

	// Mojado + charcos en las rodadas y zonas bajas
	float puddle = smoothstep(0.6, 0.7, texture(noise_tex, wpos.xz * 0.025).r + tracks * 0.12) * wetness;
	float w = clamp(wetness * 0.75 + puddle, 0.0, 1.0);
	ALBEDO = c * (1.0 - 0.5 * w * (1.0 - paint * 0.5));
	ROUGHNESS = mix(mix(0.9, 0.6, paint), 0.04, w);
	SPECULAR = mix(0.4, 1.0, w);
	METALLIC = 0.0;
	vec3 nm = texture(normal_tex, m / tile_m * 2.0).rgb;
	NORMAL_MAP = mix(nm, vec3(0.5, 0.5, 1.0), clamp(puddle * 1.5 + w * 0.3 + paint * 0.5, 0.0, 1.0));
	NORMAL_MAP_DEPTH = 1.0;
}
