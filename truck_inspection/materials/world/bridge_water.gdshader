// (11 Dec 2026) The owner's water model under the bridges over water ("ocean wave" by Andrea
// Marziano, CC BY 4.0): its own animated waves, kept to the river's shape by a mask of the water's
// edge (BridgeWater.mask_image). (10 Dec 2026) Its photo texture woter.jpg is gone (the owner's
// request): the waves take the colour of the rest of the water (water_look.gdshaderinc).
shader_type spatial;

#include "res://materials/world/water_look.gdshaderinc"
uniform sampler2D mask : filter_linear, repeat_disable;
uniform vec2 centre;
uniform vec2 axis_n;
uniform vec2 axis_d;
uniform vec2 half_size;
uniform float edge = 0.8;

varying vec2 v_m;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 w = wpos.xz - centre;
	v_m = vec2(dot(w, axis_n) / (2.0 * half_size.x) + 0.5, dot(w, axis_d) / (2.0 * half_size.y) + 0.5);
}

void fragment() {
	float sdf = texture(mask, v_m).r * 32.0 - 16.0;
	if (sdf > edge) {
		discard;
	}
	float d = length(VERTEX);
	ALBEDO = water_albedo(wpos.xz, d);
	ROUGHNESS = water_roughness(d);
	METALLIC = 0.0;
}
