// Asphalt road surface with painted markings computed from the road UVs (no marking geometry,
// so lines always follow the surface and never z-fight).
// UV.x = metres across the paved surface from its left edge (0 .. 2 * half_width)
// UV.y = metres along the road (s)
// COLOR: r = solid centre line (else dashed), g = left edge line, b = right edge line,
//        a = markings on (0 for lay-bys and unmarked fillets; 0.5 = a junction corner fillet whose
//        curved outer edge carries the edge line: there UV.x = metres from that edge)
// Edge lines (8 Dec 2026): one continuous white line along each outer edge of the asphalt, on
// every road class (centre edge_inset m from the paved edge, all of it on the asphalt). The older
// line at the lane edge (at `shoulder` from the paved edge) is gone: no road has two edge lines.
// Divided roads (median_half > 0): ONE solid line exactly on the road's centre (x = half_width),
// across the painted median (9 Dec 2026, the owner: the two parallel lines at the median's edges
// are gone, not painted over), and dashed lane dividers between the `lanes` lanes of each
// direction. The median strip itself is plain asphalt (no lighter tint left of the old lines).
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D grain_tex : filter_linear_mipmap_anisotropic, repeat_enable; // (anisotropic: the graphics setting)
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 asphalt_dark : source_color = vec3(0.13, 0.13, 0.135);
uniform vec3 asphalt_light : source_color = vec3(0.33, 0.325, 0.32);
uniform vec3 center_color : source_color = vec3(0.93, 0.93, 0.9);
uniform vec3 edge_color : source_color = vec3(0.93, 0.93, 0.9);
uniform float half_width = 6.15;
uniform float shoulder = 2.5;
uniform float lane_width = 3.65;
uniform float median_half = 0.0; // half the paved median of a divided road (0 = undivided)
uniform int lanes = 1; // lanes per direction
uniform float line_width = 0.15;
uniform float edge_inset = 0.22; // centre of the outer edge line, metres from the paved edge
uniform float edge_width = 0.2; // outer edge line width (European roads: 0.15-0.30 m)
uniform float dash_length = 4.5;
uniform float dash_period = 12.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0; // prepared for rain (0 = dry)
// Retroreflective markings (Phase F correction, night visibility): road paint has glass beads that
// send the headlights' light back towards the truck, so at night the lines glow ahead of it, out to
// about the beam's reach. HeadlightBeams sets retro (0 = by day or with the lights off, 1 = night
// with the headlights on) and retro_range (low beam about 90 m, high beam about 190 m).
uniform float retro : hint_range(0.0, 1.0) = 0.0;
uniform float retro_range = 90.0;
// Depth priority of this mesh where road pieces overlap at the same height (junctions, where a
// branch runs onto the main road): road_builder sets it per mesh, higher wins. The vertex is
// slid along its view ray, so the picture does not move, only the depth test changes; without
// it the two surfaces' lines flickered against each other (z-fighting).
instance uniform float depth_rank = 0.0;

#include "res://materials/world/cloud_shadow.gdshaderinc"
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vp.xyz *= 1.0 - depth_rank * 2.5e-4;
	POSITION = PROJECTION_MATRIX * vp;
}

float band(float x, float centre, float w) {
	float fw = max(fwidth(x), 0.002);
	// (the soft border lies inside the line's width: a line drawn at the edge never spreads past it)
	return 1.0 - smoothstep(w * 0.5 - 2.0 * fw, w * 0.5, abs(x - centre));
}

void fragment() {
	float x = UV.x;
	float s = UV.y;
	vec2 w = world_pos.xz;
	float g1 = texture(grain_tex, w * 0.37).r;
	float g2 = texture(grain_tex, w * 0.053).r;
	float mac = texture(macro_tex, w * 0.0045).r;
	float tone = clamp(g1 * 0.5 + g2 * 0.3 + mac * 0.45 - 0.3, 0.0, 1.0);
	vec3 col = mix(asphalt_dark, asphalt_light, tone);
	// polished, darker wheel tracks in each lane
	float lat = abs(x - half_width);
	float lat_m = lat - median_half; // metres from the inner edge of this direction's lanes
	float in_lane = mod(max(lat_m, 0.0), lane_width) - lane_width * 0.5;
	float tracks = band(abs(in_lane), 0.95, 0.75) * step(lat, half_width - shoulder) * step(0.0, lat_m);
	col *= 1.0 - tracks * 0.12 * step(0.75, COLOR.a);
	// shoulder slightly lighter, worn edge
	float on_shoulder = step(half_width - shoulder, lat);
	col = mix(col, col * 1.12, on_shoulder * step(0.75, COLOR.a));
	// markings
	float dash = step(mod(s, dash_period), dash_length);
	float solid = step(0.5, COLOR.r);
	float c;
	if (median_half > 0.0) {
		c = band(x, half_width, line_width); // one solid centre line, nothing at the median's edges
	} else {
		c = band(x, half_width, line_width) * max(dash, solid);
	}
	// dashed dividers between the lanes of one direction
	float k = clamp(round(lat_m / lane_width), 1.0, max(float(lanes) - 1.0, 1.0));
	c = max(c, band(lat_m, k * lane_width, line_width) * dash * step(2.0, float(lanes)));
	float el = band(x, edge_inset, edge_width) * step(0.5, COLOR.g);
	float er = band(x, 2.0 * half_width - edge_inset, edge_width) * step(0.5, COLOR.b);
	float marked = step(0.75, COLOR.a);
	float fillet = step(0.25, COLOR.a) * (1.0 - marked);
	el *= marked;
	er *= marked;
	c *= marked;
	// junction corner fillet: the edge line follows its curved outer edge
	float ef = band(x, edge_inset, edge_width) * fillet;
	el = max(el, ef);
	float m = max(c, max(el, er));
	m *= smoothstep(0.05, 0.4, texture(grain_tex, w * 0.9 + vec2(0.31, 0.17)).r + 0.32);
	vec3 paint = mix(edge_color, center_color, step(max(el, er), c));
	ALBEDO = mix(col, paint * 0.95, m) * cloud_shade(world_pos);
	float wet = wetness * (0.6 + 0.4 * mac);
	ALBEDO *= 1.0 - wet * 0.35;
	ROUGHNESS = mix(mix(0.92 - tracks * 0.1, 0.62, m), 0.12, wet);
	SPECULAR = 0.4;
	NORMAL_MAP = texture(normal_tex, w * 0.37).rgb;
	NORMAL_MAP_DEPTH = 0.7 * (1.0 - m * 0.6) * (1.0 - wet * 0.7);
	if (retro > 0.001) {
		float d = length(VERTEX);
		// ahead of the camera (the beams point where the truck goes), fading out at the beam's reach
		float cone = smoothstep(0.72, 0.95, -VERTEX.z / max(d, 0.001));
		float reach = 1.0 - smoothstep(retro_range * 0.45, retro_range, d);
		EMISSION = paint * (m * retro * cone * reach * 0.32);
	}
}
