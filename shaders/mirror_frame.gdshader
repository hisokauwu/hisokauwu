// Espejo retrovisor: muestra la imagen de una cámara trasera invertida horizontalmente.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D view : source_color, filter_linear;
uniform float rain = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec2 uv = vec2(1.0 - UV.x, UV.y);
	vec3 c = texture(view, uv).rgb;
	// gotas en el espejo cuando llueve
	vec2 g = UV * vec2(14.0, 22.0);
	float d = length(fract(g) - 0.5);
	float drop = step(hash(floor(g)), rain * 0.5) * smoothstep(0.3, 0.15, d);
	c = mix(c, c * 1.25 + 0.08, drop);
	// viñeta
	float v = smoothstep(0.75, 0.35, length(UV - 0.5));
	ALBEDO = c * mix(0.75, 1.0, v);
}
