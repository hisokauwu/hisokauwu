// Lamp lenses / light strips: emissive only at night (`night` set by the time of day).
shader_type spatial;
render_mode cull_back, unshaded;

uniform vec3 off_color : source_color = vec3(0.75, 0.75, 0.72);
uniform vec3 on_color : source_color = vec3(1.0, 0.86, 0.6);
uniform float night = 0.0;
uniform float energy = 2.5;

void fragment() {
	ALBEDO = mix(off_color, on_color * energy, night);
}
