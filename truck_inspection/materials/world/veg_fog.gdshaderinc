// The haze over the plants of the master map (foliage_cut / foliage_opaque / veg_impostor).
// Distant forests looked pale and washed out (8 Dec 2026): the scene's fog (exponential,
// TimeOfDay) laid its light grey-blue over the dark crowns; 4-5 km away a pine wood kept less
// than half of its green (measured on a picture: saturation 0.14 near, 0.06 far, lightness 0.33
// to 0.49). The plants take the same fog, of the same colour, as the rest of the scene, but only
// veg_fog_keep of its density (as Godot's own exponential fog: 1 - exp(-distance * density)), so
// a far forest stays a deeper natural green while the land, the roads and the sky keep the
// scene's haze. The colour and density follow the scene's fog every frame (VegLibrary.set_fog).
uniform vec3 veg_fog_color : source_color = vec3(0.70, 0.75, 0.80);
uniform float veg_fog_density = 0.00012;
uniform float veg_fog_keep = 0.55;

// view: the fragment's position in view space (VERTEX in fragment())
vec4 veg_fog(vec3 view) {
	float a = 1.0 - exp(-length(view) * veg_fog_density * veg_fog_keep);
	return vec4(veg_fog_color, clamp(a, 0.0, 1.0));
}
