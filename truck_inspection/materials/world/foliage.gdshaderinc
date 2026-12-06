// Shared by foliage_cut / foliage_opaque: the user's vegetation materials (their own textures and
// colours) on MultiMesh instances, drawn only for instances whose base lies in [band.x, band.y)
// metres (horizontal) from `focus` (the truck): the same rule in every level of detail, so a
// tree is never drawn twice nor missing between two of them. The others collapse to a point.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform bool has_tex = true;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_normal = false;
uniform float roughness = 0.85;
uniform vec2 band = vec2(0.0, 100000.0);
uniform vec3 focus = vec3(0.0);

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float d = distance(o.xz, focus.xz);
	if (d < band.x || d >= band.y) {
		VERTEX = vec3(0.0);
	}
}

vec4 foliage_albedo(vec2 uv) {
	return has_tex ? texture(albedo_tex, uv) * albedo_color : albedo_color;
}
