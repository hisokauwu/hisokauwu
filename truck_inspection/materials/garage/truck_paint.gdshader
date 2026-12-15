// Phase D (workshop): the truck's own textures with the player's paint, livery and finishes on top.
// Used only on the parts the player changed (the model keeps its own materials otherwise). The
// model's texture stays: the paint takes its shading (panel lines, shadows) from the texture's
// brightness, so the look of the parts does not change, only their colour.
// Positions are the mesh's own (model units of "Scania Truck+Interior": +Z forward, +X left, +Y up).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_tex = true;
uniform vec4 base_color : source_color = vec4(1.0);
uniform float metallic = 0.0;
uniform float roughness = 0.5;
uniform float specular = 0.5;

// paint: 0 none, 1 the light (white) texels = body paint, 2 the dark grey texels = chassis,
// 3 the whole part (rims, interior parts)
uniform int paint_mode = 0;
uniform vec4 paint_color : source_color = vec4(1.0);
uniform float paint_ref = 0.75; // texel brightness (linear) that becomes the paint colour itself
uniform float paint_metallic = 0.25;
uniform float paint_roughness = 0.35;
uniform vec3 paint_min = vec3(-1e6); // where the paint goes (box, model units)
uniform vec3 paint_max = vec3(1e6);
uniform vec3 keep_min = vec3(0.0); // a box the paint leaves as it is (the grille and its badge)
uniform vec3 keep_max = vec3(0.0);

// livery on the painted body: 0 none, 1 stripes, 2 flames
uniform int livery = 0;
uniform vec4 livery_a : source_color = vec4(1.0);
uniform vec4 livery_b : source_color = vec4(1.0);
uniform float livery_ref = 0.75;

// a finish zone (grille): the texels in the box get another colour / material
// 0 none, 1 the dark texels only, 2 every texel
uniform int zone_mode = 0;
uniform vec3 zone_min = vec3(0.0);
uniform vec3 zone_max = vec3(0.0);
uniform float zone_facing = -2.0; // the zone takes only faces whose normal.z is above this
uniform vec4 zone_color : source_color = vec4(1.0);
uniform float zone_metallic = 0.0;
uniform float zone_roughness = 0.5;
uniform bool zone_keep_shading = true;

// interior material looks: 0 none, 1 wood grain on the paint
uniform int pattern = 0;

varying vec3 mpos;
varying vec3 mnrm;

void vertex() {
	mpos = VERTEX;
	mnrm = NORMAL;
}

float lum(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

bool inside(vec3 p, vec3 a, vec3 b) {
	return all(greaterThanEqual(p, a)) && all(lessThanEqual(p, b));
}

// 0..1 triangle wave
float tri(float x) {
	return 1.0 - abs(fract(x) * 2.0 - 1.0);
}

// livery colour at this point (alpha = how much of it)
vec4 livery_at(vec3 p, vec3 n) {
	if (livery == 1) {
		// two bands round the cab below the windows, rising a little towards the back
		float y = p.y - max(0.0, 30.0 - p.z) * 0.06;
		float a = step(22.6, y) * step(y, 23.9);
		float b = step(24.5, y) * step(y, 25.0);
		float side = step(0.35, abs(n.x)) + step(0.5, n.z);
		return vec4(mix(livery_a.rgb, livery_b.rgb, b), min(1.0, side) * max(a, b));
	}
	if (livery == 2) {
		// flames from the front, licking back along the sides
		float u = 40.0 - p.z; // distance from the front
		float along = abs(n.x) > 0.35 ? u : abs(p.x) * 0.7; // front face: across it
		float top = 16.0 + max(0.0, 11.0 - along * 0.3) + 3.2 * tri(along / 4.5) + 1.2 * tri(along / 1.7);
		float f = step(p.y, top) * step(15.0, p.y) * step(u, 34.0);
		float h = clamp((p.y - 15.0) / max(top - 15.0, 0.5), 0.0, 1.0);
		return vec4(mix(livery_b.rgb, livery_a.rgb, h), f);
	}
	return vec4(0.0);
}

void fragment() {
	vec4 t = has_tex ? texture(albedo_tex, UV) : vec4(1.0);
	vec3 col = t.rgb * base_color.rgb;
	float met = metallic;
	float rough = roughness;
	float l = lum(col);
	float sat = max(col.r, max(col.g, col.b)) - min(col.r, min(col.g, col.b));
	if (paint_mode != 0 && inside(mpos, paint_min, paint_max) && !(inside(mpos, keep_min, keep_max) && mnrm.z > 0.35)) {
		float m = 1.0;
		if (paint_mode == 1) {
			m = smoothstep(0.16, 0.32, l) * (1.0 - smoothstep(0.04, 0.10, sat));
		} else if (paint_mode == 2) {
			m = (1.0 - smoothstep(0.10, 0.22, l)) * (1.0 - smoothstep(0.03, 0.08, sat));
		}
		vec3 pc = paint_color.rgb;
		if (pattern == 1) { // wood: rings along the rim, darker and lighter grain
			float g = tri(length(mpos.xy) * 1.9 + sin(mpos.z * 3.0) * 0.15);
			pc *= mix(0.72, 1.12, g);
		}
		vec3 painted = pc * clamp(l / paint_ref, 0.0, 1.25);
		float pm = paint_metallic;
		float pr = paint_roughness;
		if (paint_mode == 1 && livery != 0) {
			vec4 lv = livery_at(mpos, mnrm);
			painted = mix(painted, lv.rgb * clamp(l / livery_ref, 0.0, 1.25), lv.a);
			pm = mix(pm, 0.25, lv.a); // the livery is a satin paint of its own
			pr = mix(pr, 0.35, lv.a);
		}
		col = mix(col, painted, m);
		met = mix(met, pm, m);
		rough = mix(rough, pr, m);
	}
	if (zone_mode != 0 && inside(mpos, zone_min, zone_max) && mnrm.z > zone_facing) {
		float m = zone_mode == 1 ? 1.0 - smoothstep(0.12, 0.25, l) : 1.0;
		vec3 zc = zone_keep_shading ? zone_color.rgb * clamp(l / 0.18, 0.35, 1.3) : zone_color.rgb;
		col = mix(col, zc, m);
		met = mix(met, zone_metallic, m);
		rough = mix(rough, zone_roughness, m);
	}
	ALBEDO = col;
	METALLIC = met;
	ROUGHNESS = rough;
	SPECULAR = specular;
}
