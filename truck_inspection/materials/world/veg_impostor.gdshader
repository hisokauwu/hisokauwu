// Far trees: a picture of each of the user's tree models (data/vegetation/impostors.png, rendered
// from the model by tools/build_vegetation.gd) on a quad that turns about its vertical axis to the
// camera. MultiMesh rows (MasterVegetation._put): basis x.x / z.z = the quad's width, y.y = its
// height, y.x / y.z = the distances from `focus` (the truck) between which the picture is drawn,
// / 10000 (each species has its own: it starts where the species' lighter model ends); custom
// data = the picture's rectangle in the atlas. Beyond `thin_from` every second tree is left out.
// world_vertex_coords: the quad is built here from its UV, so the band values never bend it.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled, world_vertex_coords;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 focus = vec3(0.0);
uniform float thin_from = 1600.0;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float w = MODEL_MATRIX[0].x;
	float h = MODEL_MATRIX[1].y;
	vec2 band = vec2(MODEL_MATRIX[1].x, MODEL_MATRIX[1].z) * 10000.0;
	float d = distance(o.xz, focus.xz);
	vec3 to_cam = CAMERA_POSITION_WORLD - o;
	vec2 flat_dir = normalize(to_cam.xz + vec2(0.0001, 0.0));
	vec3 right = vec3(flat_dir.y, 0.0, -flat_dir.x);
	vec2 q = vec2(UV.x - 0.5, 1.0 - UV.y); // the unit quad: x -0.5…0.5, y 0…1
	VERTEX = o + right * (q.x * w) + vec3(0.0, q.y * h, 0.0);
	NORMAL = normalize(vec3(flat_dir.x, 1.2, flat_dir.y));
	if (d < band.x || d >= band.y || (d > thin_from && (INSTANCE_ID % 2) == 1)) {
		VERTEX = o;
	}
	UV = INSTANCE_CUSTOM.xy + UV * INSTANCE_CUSTOM.zw;
}

void fragment() {
	vec4 a = texture(atlas, UV);
	ALBEDO = a.rgb;
	ALPHA = a.a;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	ROUGHNESS = 0.95;
}
