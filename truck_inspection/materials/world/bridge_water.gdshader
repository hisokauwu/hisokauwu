// (11 Dec 2026) The owner's water model under the bridges over water ("ocean wave" by Andrea
// Marziano, CC BY 4.0): its own texture, colour and roughness on its own animated waves, kept to
// the river's shape by a mask of the water's edge (BridgeWater.mask_image).
shader_type spatial;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness = 1.0;
uniform vec2 tex_scale = vec2(1.0);
uniform sampler2D mask : filter_linear, repeat_disable;
uniform vec2 centre;
uniform vec2 axis_n;
uniform vec2 axis_d;
uniform vec2 half_size;
uniform float edge = 0.8;

varying vec2 v_m;

void vertex() {
	vec2 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz - centre;
	v_m = vec2(dot(w, axis_n) / (2.0 * half_size.x) + 0.5, dot(w, axis_d) / (2.0 * half_size.y) + 0.5);
}

void fragment() {
	float sdf = texture(mask, v_m).r * 32.0 - 16.0;
	if (sdf > edge) {
		discard;
	}
	ALBEDO = albedo.rgb * texture(albedo_tex, UV * tex_scale).rgb;
	ROUGHNESS = roughness;
	METALLIC = 0.0;
}
