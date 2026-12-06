## The user's vegetation models (assets/models/vegetation/, CC BY 4.0, credits in docs/CREDITS.md),
## as prepared by tools/build_vegetation.gd in data/vegetation/: per species the model itself
## (lod0, 1 m tall, the game scales it), a lighter copy for middle distances (lod1: part of its
## own leaf cards, simplified branches) and, for the trees, a picture of the model for the far
## distance (impostors.png). Nothing else is used for the vegetation of the master map.
##
## SPECIES is plain data (worker threads read it); load() runs once on the main thread.
class_name VegLibrary
extends RefCounted

const DIR := "res://data/vegetation/"

## kind: pine / leafy / bush / plant / grass. h: height range (m). bands: [lod0 end, lod1 end,
## impostor end] (m from the truck; 0 = that level is not drawn). trunk: collision radius per
## metre of height (0 = no collision).
const SPECIES := {
	"pine_a": {"kind": "pine", "h": [13.0, 22.0], "bands": [70.0, 200.0, 3200.0], "trunk": 0.018},
	"pine_b": {"kind": "pine", "h": [12.0, 21.0], "bands": [70.0, 200.0, 3200.0], "trunk": 0.018},
	"pine_c": {"kind": "pine", "h": [11.0, 19.0], "bands": [70.0, 200.0, 3200.0], "trunk": 0.018},
	"leafy_0_large": {"kind": "leafy", "h": [16.0, 23.0], "bands": [22.0, 80.0, 3200.0], "trunk": 0.022},
	"leafy_1_large001": {"kind": "leafy", "h": [15.0, 22.0], "bands": [22.0, 80.0, 3200.0], "trunk": 0.022},
	"leafy_1_large009": {"kind": "leafy", "h": [15.0, 21.0], "bands": [22.0, 80.0, 3200.0], "trunk": 0.024},
	"leafy_0_medium010": {"kind": "leafy", "h": [10.0, 15.0], "bands": [22.0, 80.0, 3200.0], "trunk": 0.022},
	"leafy_0_medium011": {"kind": "leafy", "h": [8.0, 13.0], "bands": [22.0, 80.0, 3200.0], "trunk": 0.022},
	"leafy_1_medium002": {"kind": "leafy", "h": [9.0, 14.0], "bands": [22.0, 80.0, 3200.0], "trunk": 0.02},
	"bush_1_bush006": {"kind": "bush", "h": [1.6, 3.2], "bands": [24.0, 70.0, 700.0], "trunk": 0.0},
	"yellow_plant": {"kind": "plant", "h": [1.0, 2.0], "bands": [40.0, 110.0, 0.0], "trunk": 0.0},
	"small_plant": {"kind": "plant", "h": [0.6, 1.3], "bands": [40.0, 90.0, 0.0], "trunk": 0.0},
	"grass_a": {"kind": "grass", "h": [0.35, 0.75], "bands": [55.0, 0.0, 0.0], "trunk": 0.0},
	"grass_b": {"kind": "grass", "h": [0.35, 0.8], "bands": [55.0, 0.0, 0.0], "trunk": 0.0},
	"grass_c": {"kind": "grass", "h": [0.3, 0.7], "bands": [55.0, 0.0, 0.0], "trunk": 0.0},
	"grass_d": {"kind": "grass", "h": [0.3, 0.7], "bands": [55.0, 0.0, 0.0], "trunk": 0.0},
}
const PINES := ["pine_a", "pine_b", "pine_c"]
const LEAFY := ["leafy_0_large", "leafy_1_large001", "leafy_1_large009", "leafy_0_medium010", "leafy_0_medium011", "leafy_1_medium002"]
const BUSHES := ["bush_1_bush006", "yellow_plant", "small_plant"]
const GRASS := ["grass_a", "grass_b", "grass_c", "grass_d"]
const TREES_AND_BUSHES := ["pine_a", "pine_b", "pine_c", "leafy_0_large", "leafy_1_large001", "leafy_1_large009", "leafy_0_medium010", "leafy_0_medium011", "leafy_1_medium002", "bush_1_bush006", "yellow_plant", "small_plant"]

static var loaded := false
static var meshes := {} ## id -> [lod0 ArrayMesh, lod1 ArrayMesh] with the band materials of each level
static var materials := [] ## every ShaderMaterial (the focus is set on all of them each frame)
static var impostor_mat: ShaderMaterial
static var impostor_quad: ArrayMesh
static var info := {} ## species.json
static var impostor_rect := {} ## id -> [Color (atlas u, v, du, dv), width per metre, height per metre]


static func load_all() -> void:
	if loaded:
		return
	loaded = true
	var f := FileAccess.open(DIR + "species.json", FileAccess.READ)
	if f == null:
		push_warning("VegLibrary: %sspecies.json missing (run tools/build_vegetation.gd)" % DIR)
		return
	info = JSON.parse_string(f.get_as_text())
	var cut := load("res://materials/world/foliage_cut.gdshader") as Shader
	var opaque := load("res://materials/world/foliage_opaque.gdshader") as Shader
	for id in SPECIES:
		var bands: Array = SPECIES[id]["bands"]
		var lods := []
		for lod in 2:
			var src := load(DIR + "%s_lod%d.res" % [id, lod]) as ArrayMesh
			var b0 := 0.0 if lod == 0 else float(bands[0])
			var b1 := float(bands[lod])
			if src == null or b1 <= b0:
				lods.append(null)
				continue
			lods.append(_with_band(src, Vector2(b0, b1), cut, opaque))
		meshes[id] = lods
		var imp: Dictionary = info.get(id, {}).get("impostor", {})
		if not imp.is_empty():
			var uv: Array = imp["uv"]
			impostor_rect[id] = [Color(uv[0], uv[1], uv[2], uv[3]), float(imp["width"]), float(imp["height"])]
	impostor_mat = ShaderMaterial.new()
	impostor_mat.shader = load("res://materials/world/veg_impostor.gdshader")
	impostor_mat.set_shader_parameter("atlas", load(DIR + "impostors.png"))
	materials.append(impostor_mat)
	impostor_quad = _quad()


## A copy of the mesh whose materials draw only in the band (m from the truck): the model's own
## textures and colours on the foliage shaders.
static func _with_band(src: ArrayMesh, band: Vector2, cut: Shader, opaque: Shader) -> ArrayMesh:
	var out := src.duplicate() as ArrayMesh
	for s in out.get_surface_count():
		var m := src.surface_get_material(s)
		var sm := ShaderMaterial.new()
		var leaf := m is BaseMaterial3D and (m as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		sm.shader = cut if leaf else opaque
		if m is BaseMaterial3D:
			var bm := m as BaseMaterial3D
			sm.set_shader_parameter("albedo_color", bm.albedo_color)
			sm.set_shader_parameter("has_tex", bm.albedo_texture != null)
			if bm.albedo_texture:
				sm.set_shader_parameter("albedo_tex", bm.albedo_texture)
			sm.set_shader_parameter("has_normal", bm.normal_enabled and bm.normal_texture != null)
			if bm.normal_enabled and bm.normal_texture:
				sm.set_shader_parameter("normal_tex", bm.normal_texture)
			sm.set_shader_parameter("roughness", clampf(bm.roughness, 0.5, 1.0))
			if leaf:
				sm.set_shader_parameter("alpha_cut", bm.alpha_scissor_threshold)
		sm.set_shader_parameter("band", band)
		out.surface_set_material(s, sm)
		materials.append(sm)
	return out


## Unit quad for the far pictures: x -0.5…0.5, y 0…1 (base on the ground), UV of the picture.
static func _quad() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.surface_set_material(0, impostor_mat)
	# the shader turns the quad: a big box so it is never culled while it faces another way
	m.custom_aabb = AABB(Vector3(-0.6, 0, -0.6), Vector3(1.2, 1.0, 1.2))
	return m


static func set_focus(p: Vector3) -> void:
	for m in materials:
		(m as ShaderMaterial).set_shader_parameter("focus", p)
