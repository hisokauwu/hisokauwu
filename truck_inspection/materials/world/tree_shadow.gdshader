// Simulated tree shadows on the ground (10 Dec 2026, the owner: "distant simulated environmental
// shadows to 2 km"). The sun's real shadow map stays LOW (35 m, GraphicsSettings). Beyond it each
// tree lays a soft dark ellipse on the ground, cast away from the sun: from the tree's foot towards
// where its crown's shadow falls, as long as the sun is low (follows the time of day). Drawn from
// band.x (where the real shadow ends) to band.y (2 km), fading in and out, and through the haze.
// The rows are the far pictures' own (MasterVegetation.build_far: 16 floats per tree; basis x.x =
// the crown's width, y.y = the tree's height); the quad is made here from its UV.
// The ground (road, grass) behind is darkened by a (black at alpha a: ground × (1 - a)), never
// painted over; the trees, drawn before, hide it where they stand in front of it (depth test).
// (11 Dec 2026) blend_mix, not blend_mul: on the Mobile renderer the scene's colour buffer holds
// half the colour, so blend_mul with white (no shadow) still halved the ground under the whole
// quad: the "square patches" the owner saw.
// (11 Dec 2026, the owner: "distant shadows must not look like square patches, pixelated blobs":
// the ellipse is now the tree's own outline) Each shadow is the tree's far picture (the impostor
// atlas, the same picture and mirroring as veg_impostor.gdshader) laid on the ground the way the
// sun throws it: the picture turned to face the sun, every point of it at height y moved y × the
// sun's run per metre away from the sun. So a pine throws a pointed shadow and a leafy tree a
// round crown on a trunk, with the gaps between the branches, sharp at the foot and softer
// towards the crown's end (a wider penumbra further from the caster: a lower mip level there).
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, world_vertex_coords;

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 focus = vec3(0.0);
uniform vec3 sun_dir = vec3(0.3, -0.8, 0.3); // the direction the sunlight travels (world)
uniform float strength = 0.45; // darkness of a shadow in full sun (0: none)
uniform vec2 band = vec2(35.0, 2000.0); // drawn between these distances from the truck
uniform float thin_from = 1.0e9; // as the far pictures (veg_impostor.gdshader): the thinned ones cast none
uniform float thin_span = 500.0;
uniform float thin_keep = 1.0;
uniform vec4 veg_fog_depth = vec4(40.0, 14000.0, 0.4, 0.8); // the scene's depth fog (VegLibrary.set_fog): begin, end, curve, density

varying vec2 v_q;
varying float v_k;
varying vec4 v_rect; // the picture's rectangle in the atlas
varying float v_flip;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float w = MODEL_MATRIX[0].x;
	float h = MODEL_MATRIX[1].y;
	float d = distance(o.xz, focus.xz);
	float k = smoothstep(band.x, band.x + 18.0, d) * (1.0 - smoothstep(band.y - 250.0, band.y, d));
	float rnd = fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453);
	if (rnd < 1.0 - thin_keep) {
		k *= clamp((thin_from + thin_span - d) / thin_span, 0.0, 1.0);
	}
	float e = -sun_dir.y; // the sun's height (sine)
	k *= smoothstep(0.04, 0.18, e);
	vec2 lh = sun_dir.xz;
	float ll = length(lh);
	vec2 dir = ll > 0.0001 ? lh / ll : vec2(1.0, 0.0);
	vec2 side = vec2(-dir.y, dir.x);
	float per_m = min(ll / max(e, 0.04), 3.5); // ground run of the shadow per metre of height
	// the picture laid on the ground: across = its width, along = its height × the sun's run
	float along = max(per_m * h, w * 0.35);
	vec2 q = vec2(UV.x - 0.5, UV.y); // x -0.5…0.5 across, y 0 (the foot) … 1 (the top's shadow)
	vec2 p = o.xz + side * q.x * w + dir * q.y * along;
	// a little over the ground (slopes, verges): more for the long shadows
	VERTEX = vec3(p.x, o.y + 0.35 + 0.03 * along * q.y, p.y);
	v_q = q;
	v_rect = INSTANCE_CUSTOM;
	v_flip = fract(rnd * 3.17) < 0.5 ? 1.0 : 0.0;
	// fainter in the haze: the scene's fog (Godot's depth formula) takes the shadow's contrast
	v_k = k * (1.0 - pow(smoothstep(veg_fog_depth.x, veg_fog_depth.y, d), veg_fog_depth.z) * veg_fog_depth.w);
	if (k <= 0.0) {
		VERTEX = o;
	}
}

void fragment() {
	vec2 uv = vec2(v_q.x + 0.5, 1.0 - v_q.y);
	if (v_flip > 0.5) {
		uv.x = 1.0 - uv.x; // mirrored as its picture
	}
	vec2 auv = v_rect.xy + uv * v_rect.zw;
	// the penumbra: the further from the caster, the softer (a wider edge towards the crown's end)
	float a = texture(atlas, auv).a;
	a = smoothstep(0.08, 0.55 + 0.35 * v_q.y, a) * v_k * strength;
	ALBEDO = vec3(0.0);
	ALPHA = a;
}
