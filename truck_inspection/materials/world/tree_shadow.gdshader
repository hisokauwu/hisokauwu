// Simulated tree shadows on the ground (10 Dec 2026, the owner: "distant simulated environmental
// shadows to 2 km"). The sun's real shadow map stays LOW (35 m, GraphicsSettings). Beyond it each
// tree lays a soft dark ellipse on the ground, cast away from the sun: from the tree's foot towards
// where its crown's shadow falls, as long as the sun is low (follows the time of day). Drawn from
// band.x (where the real shadow ends) to band.y (2 km), fading in and out, and through the haze.
// The rows are the far pictures' own (MasterVegetation.build_far: 16 floats per tree; basis x.x =
// the crown's width, y.y = the tree's height); the quad is made here from its UV.
// blend_mul: the ground (road, grass) behind the ellipse is darkened, never painted over; the
// trees, drawn before, hide the ellipse where they stand in front of it (depth test).
shader_type spatial;
render_mode blend_mul, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, world_vertex_coords;

uniform vec3 focus = vec3(0.0);
uniform vec3 sun_dir = vec3(0.3, -0.8, 0.3); // the direction the sunlight travels (world)
uniform float strength = 0.45; // darkness of a shadow in full sun (0: none)
uniform vec2 band = vec2(35.0, 2000.0); // drawn between these distances from the truck
uniform float thin_from = 1.0e9; // as the far pictures (veg_impostor.gdshader): the thinned ones cast none
uniform float thin_span = 500.0;
uniform float thin_keep = 1.0;
uniform float veg_fog_density = 0.00012; // the scene's haze (VegLibrary.set_fog)

varying vec2 v_q;
varying float v_k;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float w = MODEL_MATRIX[0].x;
	float h = MODEL_MATRIX[1].y;
	float d = distance(o.xz, focus.xz);
	float k = smoothstep(band.x, band.x + 25.0, d) * (1.0 - smoothstep(band.y - 250.0, band.y, d));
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
	// the ellipse: from the foot to past the crown's shadow
	float reach = per_m * h * 0.85;
	float along = 0.5 * (reach + w * 0.8);
	float across = 0.5 * w * 0.8;
	vec2 c = o.xz + dir * (along - w * 0.3);
	vec2 q = UV * 2.0 - 1.0;
	vec2 p = c + dir * q.y * along + side * q.x * across;
	// a little over the ground (slopes, verges): more for the long shadows
	VERTEX = vec3(p.x, o.y + 0.35 + 0.06 * along, p.y);
	v_q = q;
	v_k = k * exp(-d * veg_fog_density);
	if (k <= 0.0) {
		VERTEX = o;
	}
}

void fragment() {
	float r = length(v_q);
	float a = (1.0 - smoothstep(0.35, 1.0, r)) * v_k * strength;
	ALBEDO = vec3(1.0 - a);
}
