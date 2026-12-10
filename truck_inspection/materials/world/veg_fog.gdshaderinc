// The haze over the plants of the master map (foliage_cut / foliage_opaque / veg_impostor).
// (13 Dec 2026, the owner's reference video: a soft atmospheric haze in the distance) The scene's
// fog is Godot's depth fog now (TimeOfDay.WEATHER: clear near the truck, growing with distance,
// never quite hiding the mountains in clear weather): amount = smoothstep(begin, end, distance)
// ^ curve * density, Godot's own formula (scene_forward_mobile.glsl fog_process). The plants take
// the same fog, of the same colour, times veg_fog_keep: a far forest stays a little deeper green
// than the bare land around it (the old complaint, 8 Dec 2026: pale, washed-out forests), but it
// still melts into the distance with the hills. The colour and the curve follow the scene's fog
// every frame (VegLibrary.set_fog).
uniform vec3 veg_fog_color : source_color = vec3(0.70, 0.75, 0.80);
uniform vec4 veg_fog_depth = vec4(40.0, 14000.0, 0.4, 0.8); // begin, end, curve, density (the most)
uniform float veg_fog_keep = 0.85;

// view: the fragment's position in view space (VERTEX in fragment())
vec4 veg_fog(vec3 view) {
	float a = pow(smoothstep(veg_fog_depth.x, veg_fog_depth.y, length(view)), veg_fog_depth.z) * veg_fog_depth.w * veg_fog_keep;
	return vec4(veg_fog_color, clamp(a, 0.0, 1.0));
}
