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

## kind: pine / leafy / bush / plant. h: height range (m). bands: [lod0 end, lod1 end,
## impostor end] (m from the truck; 0 = that level is not drawn). At each band end the two
## levels cross-fade over fade_width(end) m centred on it. trunk: collision radius per metre of
## height (0 = no collision).
## Distances (measured, docs/informes/2026-12-06_optimizacion_vegetacion_mediana.md): the pines
## are light (450–600 triangles) and keep their model to 90 m, the lighter copy to 200 m (260 m until 8 Dec 2026, round 7: the pine forest's largest cost); the
## leafy trees weigh 7 000–42 000 triangles (lighter copy 1 000–5 800), model to 22 m, copy to
## 90 m. The pictures end at 2.4 km and are gone (dissolved) by 2.55 km, inside the 2.6 km of
## loaded sectors, so no tree appears at the edge of a sector being loaded.
## Wind (8 Dec 2026): how far each kind bends at its top in a mean gust, in model units (the models
## are one unit high, so x the plant's height in metres): pines are stiff, plants bend most.
const WIND := {"pine": 0.016, "leafy": 0.024, "bush": 0.03}
const SPECIES := {
	"pine_a": {"kind": "pine", "h": [13.0, 22.0], "bands": [90.0, 200.0, 2400.0], "trunk": 0.018},
	"pine_b": {"kind": "pine", "h": [12.0, 21.0], "bands": [90.0, 200.0, 2400.0], "trunk": 0.018},
	"pine_c": {"kind": "pine", "h": [11.0, 19.0], "bands": [90.0, 200.0, 2400.0], "trunk": 0.018},
	# the broadleaf trees: the owner's elm (tree_elm.glb, 8 Dec 2026; it replaced the six trees
	# and the bush of realistic_trees_collection.glb) in three variants: full, mirrored with 88 %
	# of its leaf cards, and a narrower crown (0.8) for the younger trees. Heights as the trees
	# it replaced (large 14-23 m, medium 9-15 m); trunk: 48 cm thick on a 23 m tree.
	"elm_a": {"kind": "leafy", "h": [16.0, 23.0], "bands": [40.0, 110.0, 2400.0], "trunk": 0.014},
	"elm_b": {"kind": "leafy", "h": [14.0, 21.0], "bands": [40.0, 110.0, 2400.0], "trunk": 0.014},
	"elm_c": {"kind": "leafy", "h": [9.0, 15.0], "bands": [40.0, 110.0, 2400.0], "trunk": 0.016},
	# (12 Dec 2026) the same trees standing away from the road (the forests behind the roadside):
	# full models only by the road. TREE_PRIORITY explains; MasterVegetation picks the variant by
	# the tree's distance from the road (ROADSIDE_FULL). Same models, same far pictures, same
	# heights; only the distances at which they change to the lighter copy and to the picture.
	"pine_a_f": {"kind": "pine", "h": [13.0, 22.0], "bands": [30.0, 120.0, 2400.0], "trunk": 0.018, "base": "pine_a"},
	"pine_b_f": {"kind": "pine", "h": [12.0, 21.0], "bands": [30.0, 120.0, 2400.0], "trunk": 0.018, "base": "pine_b"},
	"pine_c_f": {"kind": "pine", "h": [11.0, 19.0], "bands": [30.0, 120.0, 2400.0], "trunk": 0.018, "base": "pine_c"},
	"elm_a_f": {"kind": "leafy", "h": [16.0, 23.0], "bands": [20.0, 70.0, 2400.0], "trunk": 0.014, "base": "elm_a"},
	"elm_b_f": {"kind": "leafy", "h": [14.0, 21.0], "bands": [20.0, 70.0, 2400.0], "trunk": 0.014, "base": "elm_b"},
	"elm_c_f": {"kind": "leafy", "h": [9.0, 15.0], "bands": [20.0, 70.0, 2400.0], "trunk": 0.016, "base": "elm_c"},
	"yellow_plant": {"kind": "plant", "h": [1.0, 2.0], "bands": [45.0, 120.0, 0.0], "trunk": 0.0},
	"small_plant": {"kind": "plant", "h": [0.6, 1.3], "bands": [40.0, 100.0, 0.0], "trunk": 0.0},
	# (10 Dec 2026) the grama grass clumps (grass_a..d, grass.glb) are gone: the meadows are the
	# ground's PBR grass textures now
}
## Colour factor of the far pictures per kind (1 = the picture as rendered). Measured under the
## game's sun and sky (four sun directions, 150 m): with the leaves lit along their own card
## normals the models came out at half the brightness of the pictures, so every change of level
## changed colour; the leaves are now lit more like a crown (foliage_cut.gdshader). The pines
## then match their pictures; the leafy pictures are still a little lighter (about 0.8–0.9 of
## the model's brightness), corrected here.
## (11 Dec 2026) the pictures are now lit as the crowns are (veg_impostor.gdshader light()):
## measured again at 8, 11, 14 and 17 h (lod_colour_check), the pines' pictures 0.99-1.03 of the
## model's brightness, the leafy ones 1.09-1.19: those a little darker again.
const IMPOSTOR_TINT := {"pine": Color(1, 1, 1), "leafy": Color(0.77, 0.79, 0.83), "bush": Color(0.86, 0.86, 0.95)}
## (11 Dec 2026) the leaves of the lighter model (fewer, larger cards, less of the crown's inner
## shade): the leafy trees' came out 1.21-1.27 times as bright as the full model's, a step in
## colour at 40 m; this factor on their leaf tint evens it.
const LIGHT_LEVEL_SHADE := {"leafy": 0.82}
## Leaf lighting of the trees and bushes (foliage_cut.gdshader crown_light; plants: 0).
const CROWN_LIGHT := 0.8
## leaf normals turned towards the crown's rounded shape: a sunlit and a shaded side (8 Dec 2026,
## "los árboles se ven poco realistas por la iluminación")
const CROWN_ROUND := 0.7 ## (0.55 until the second pass of 8 Dec 2026: crowns still read a little flat)
## colour of the leaf textures: a little less saturated than the textures for the trees and
## bushes (the owner, 8 Dec 2026: "los árboles se ven demasiado verde claro, no se ve realista")
const SATURATION := {"pine": 0.95, "leafy": 0.9, "bush": 0.92, "plant": 1.0}
## and darker, deeper greens (less red and less light): real crowns, seen from the road, are a
## dark green, far darker than the light yellow-green of the textures. The far pictures
## (IMPOSTOR_TINT) take the same factor, so the change of level keeps the colour.
## (8 Dec 2026, "deep green pines, natural green deciduous trees, no artificial yellow-green":
## the leaf colours after this tint, measured on the textures: pines hue 101° -> 113°, a deep
## blue-green like spruce (brightness 0.33 -> 0.30); leafy trees 93-98° -> 99-104°; the bush
## 85° -> 91°. The yellow and the small plant keep their own colours.)
## (the elm, 8 Dec 2026: its photographed leaves are already a dark natural green, hue 86°,
## brightness 0.32; the tint made for the old pack's light textures left them at 0.24, darker
## than the pines. Now a rich green: hue 101°, saturation 0.55, brightness 0.34, lighter than
## the deep pines (0.30), as broadleaf crowns are next to spruce.)
const LEAF_TINT := {"pine": Color(0.58, 0.74, 0.85), "leafy": Color(0.85, 1.07, 0.9), "bush": Color(0.64, 0.78, 0.72)}
## (12 Dec 2026, "full detail only beside the road") Tree priority: the trees that stand within
## MasterVegetation.ROADSIDE_FULL m of a road (the first trees on both sides, the start of the
## roadside rows) keep their full model to 90 m (pines) / 40 m (elms) and the lighter copy to
## 200 / 110 m. The trees further from the road (the forests behind) are their "_f" variants:
## model only to 30 / 20 m (in practice never, the truck being on the road), lighter copy to
## 120 / 70 m, then the far picture, which keeps the forest green and whole to 2.4 km as before.
## The forest's coverage and visibility distance do not change; the many trees deep in the
## forest no longer draw the heavy models (elm: 7 000-42 000 triangles, its lighter copy
## 1 000-5 800) where a picture (two triangles) looks the same from the road.
const FOREST_OF := {"pine_a": "pine_a_f", "pine_b": "pine_b_f", "pine_c": "pine_c_f", "elm_a": "elm_a_f", "elm_b": "elm_b_f", "elm_c": "elm_c_f"}
const PINES := ["pine_a", "pine_b", "pine_c"]
## (17 Dec 2026) Only pines on the Swiss Alpine Map: the broadleaf trees (the elm) stay in the
## library but no tree of the world is one.
const PINES_ONLY := true
const LEAFY := ["elm_a", "elm_b", "elm_c"]
const BUSHES := ["yellow_plant", "small_plant"] ## (the bush of the old pack is gone: hedges and undergrowth of the plants pack)
const TREES_AND_BUSHES := ["pine_a", "pine_b", "pine_c", "elm_a", "elm_b", "elm_c", "yellow_plant", "small_plant"]

## The sun's shadow of the plants (8 Dec 2026, forest frame rate): the levels the camera sees
## cast no shadow. A third level per species, drawn only into the shadow map, casts it: the
## lighter copy (lod1), for the plants within shadow_reach m of the truck. Before, every level
## cast, and a MultiMesh casts all its instances: the leafy models (up to 42 000 triangles each)
## and the lighter copies out to 110 m (leafy) and 260 m (pines) were drawn into both shadow
## splits although the shadow ends at 60 m: in the densest leafy wood 5.6 million triangles per
## frame for the shadow against 3.2 million for the picture itself. The shadow of the lighter
## copy has the same outline (the same crown and trunk, fewer leaf cards).
## WorldDrive._world_shadows sets the reach to the sun's shadow distance + 10 m (a tree a little
## beyond it still throws its shadow into it).
static var shadow_reach := 70.0
static var shadow_materials := [] ## the shadow level's materials (their band follows shadow_reach)

static var loaded := false
## Graphics settings (9 Dec 2026, GraphicsSettings): tree density near the truck (the models and
## the lighter copies) and far away (the pictures), 1 or one of VegSector.DENSITY_FRACS; and the
## tree distance: factors on the band ends [model, lighter copy, picture] of the trees.
static var density_near := 1.0
static var density_far := 1.0
static var band_mul := Vector3(1.0, 1.0, 1.0)
static var level_materials := {} ## id -> [[lod0 materials], [lod1 materials]]
static var meshes := {} ## id -> [lod0 ArrayMesh, lod1 ArrayMesh, shadow ArrayMesh] with the band materials of each level
static var materials := [] ## every ShaderMaterial (the focus is set on all of them each frame)
## The far pictures' thinning (10 Dec 2026; was half of them from 1300 m over 600 m): a quarter
## of them go from 1800 m over 500 m (times the tree distance), so the forests stay full far down
## the road; the pictures are two triangles each.
const THIN_FROM := 1800.0
const THIN_SPAN := 500.0
const THIN_KEEP := 0.75
static var impostor_mat: ShaderMaterial
## (10 Dec 2026) the horizon trees (MasterHorizon): the far pictures again, from where the loaded
## sectors' pictures end (2.4 km x tree distance) to HORIZON_TREE_END (5 km x tree distance), half
## of them merged into larger ones beyond HORIZON_MERGE
const HORIZON_TREE_END := 5000.0
const HORIZON_MERGE := 3400.0
static var horizon_mat: ShaderMaterial
## (10 Dec 2026) simulated tree shadows on the ground (tree_shadow.gdshader), from the end of the
## sun's shadow map to SIM_SHADOW_END: every tree's shadow out to SIM_SHADOW_NEAR (shadow_near_mat,
## the trees the far pictures leave out at medium density), the trees with a far picture beyond
const SIM_SHADOW_END := 2000.0
const SIM_SHADOW_NEAR := 220.0
const SIM_SHADOW_STRENGTH := 0.42
static var shadow_far_mat: ShaderMaterial
static var shadow_near_mat: ShaderMaterial
static var shadow_quad: ArrayMesh
static var sun := [Vector3(0.3, -0.8, 0.3), 1.0]
## (9 Dec 2026) the materials whose bands use the forward-biased distance (veg_ahead: the models and
## lighter copies of trees and bushes, and the far pictures; not the shadow level)
static var ahead_materials := []
static var ahead := PackedVector4Array() ## the points on the road ahead (MasterVegetation)
static var impostor_quad: ArrayMesh
## (thermal round, 15 Dec 2026) ThermalGovernor's far-vegetation factors: shader parameters only
## (no MultiMesh is rebuilt, nothing near the truck changes). thermal_sim_end: where the simulated
## tree shadows end (m, at most SIM_SHADOW_END); thermal_thin: factor on where the far pictures
## start to thin out (1 = THIN_FROM); thermal_keep: the share of them kept beyond (THIN_KEEP
## normally); thermal_merge: factor on where the horizon trees merge into larger pictures.
static var thermal_sim_end := 2000.0
static var thermal_thin := 1.0
static var thermal_keep := 0.75
static var thermal_merge := 1.0
static var info := {} ## species.json
static var impostor_rect := {} ## id -> [Color (atlas u, v, du, dv), width per metre, height per metre]


static func load_all() -> void:
	if loaded:
		return
	loaded = true
	ShadowViewCull.register_globals() # (round 21) read by the shadow level's leaf shader
	var f := FileAccess.open(DIR + "species.json", FileAccess.READ)
	if f == null:
		push_warning("VegLibrary: %sspecies.json missing (run tools/build_vegetation.gd)" % DIR)
		return
	info = JSON.parse_string(f.get_as_text())
	var cut := load("res://materials/world/foliage_cut.gdshader") as Shader
	# (round 19) the shadow level's leaves: the outline only (foliage_shadow.gdshader). Measured on
	# the road in the dense forest (software renderer, docs/informes round 19): the shadow level was
	# about 70 % of the frame there, nearly all of it the leaf cards filling the 4096 shadow map;
	# with this shader that part costs about 60 % less, the same shadow (outline, wind, fade).
	var leaf_shadow := load("res://materials/world/foliage_shadow.gdshader") as Shader
	var opaque := load("res://materials/world/foliage_opaque.gdshader") as Shader
	for id in SPECIES:
		var bb: Array = bands(id)
		var lods := []
		level_materials[id] = [[], []]
		var kind: String = SPECIES[id]["kind"]
		var crown := CROWN_LIGHT if kind in ["pine", "leafy", "bush"] else 0.0
		for lod in 2:
			var src := load(DIR + "%s_lod%d.res" % [base_of(id), lod]) as ArrayMesh
			var b0 := 0.0 if lod == 0 else float(bb[0])
			var b1 := float(bb[lod])
			if src == null or b1 <= b0:
				lods.append(null)
				continue
			var fd := Vector2(fade_width(b0) if b0 > 0.0 else 0.0, fade_width(b1))
			var m0 := materials.size()
			var lt: Color = LEAF_TINT.get(kind, Color.WHITE) * (float(LIGHT_LEVEL_SHADE.get(kind, 1.0)) if lod == 1 else 1.0)
			lods.append(_with_band(src, Vector2(b0, b1), fd, cut, opaque, crown, SATURATION.get(kind, 1.0), WIND.get(kind, 0.03), lt))
			level_materials[id][lod] = materials.slice(m0)
			ahead_materials.append_array(materials.slice(m0))
		# the shadow level: the lighter copy from the truck
		# out to shadow_reach, with the same wind, so the shadows sway with the plants
		var light := load(DIR + "%s_lod1.res" % base_of(id)) as ArrayMesh
		if light != null:
			var n0 := materials.size()
			lods.append(_with_band(light, Vector2(0.0, shadow_reach), Vector2(0.0, fade_width(shadow_reach)), leaf_shadow, opaque, crown, SATURATION.get(kind, 1.0), WIND.get(kind, 0.03), LEAF_TINT.get(kind, Color.WHITE)))
			shadow_materials.append_array(materials.slice(n0))
		meshes[id] = lods
		var imp: Dictionary = info.get(base_of(id), {}).get("impostor", {})
		if not imp.is_empty():
			var uv: Array = imp["uv"]
			impostor_rect[id] = [Color(uv[0], uv[1], uv[2], uv[3]), float(imp["width"]), float(imp["height"])]
	impostor_mat = ShaderMaterial.new()
	impostor_mat.shader = load("res://materials/world/veg_impostor.gdshader")
	impostor_mat.set_shader_parameter("atlas", load(DIR + "impostors.png"))
	impostor_mat.set_shader_parameter("band_mul", Vector2(band_mul.y, band_mul.z))
	_thin_params(impostor_mat)
	materials.append(impostor_mat)
	ahead_materials.append(impostor_mat)
	horizon_mat = impostor_mat.duplicate() as ShaderMaterial
	horizon_mat.set_shader_parameter("thin_keep", 1.0) # their own density (MasterHorizon), no thinning
	horizon_mat.set_shader_parameter("merge_from", HORIZON_MERGE * band_mul.z * thermal_merge)
	horizon_mat.set_shader_parameter("band_mul", Vector2(band_mul.z, band_mul.z))
	materials.append(horizon_mat)
	ahead_materials.append(horizon_mat)
	_band_params()
	var sh := load("res://materials/world/tree_shadow.gdshader") as Shader
	shadow_far_mat = ShaderMaterial.new()
	shadow_far_mat.shader = sh
	shadow_near_mat = ShaderMaterial.new()
	shadow_near_mat.shader = sh
	for m in [shadow_far_mat, shadow_near_mat]:
		m.set_shader_parameter("atlas", impostor_mat.get_shader_parameter("atlas")) # (the trees' outlines)
		materials.append(m)
	_shadow_params()
	shadow_quad = _plain_quad(shadow_far_mat)
	impostor_quad = _quad()


## A copy of the mesh whose materials draw only in the band (m from the truck): the model's own
## textures and colours on the foliage shaders.
static func _with_band(src: ArrayMesh, band: Vector2, fade: Vector2, cut: Shader, opaque: Shader, crown := 0.0, sat := 1.0, sway := 0.03, tint := Color.WHITE) -> ArrayMesh:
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
				sm.set_shader_parameter("crown_light", crown)
				# leaves of trees and bushes: soft crown lighting without the shadow map. Alpha-cut
				# leaf cards receiving cascaded shadows shimmer as the truck moves (the shadow texels
				# slide over thousands of small cards): the main cause of the flicker in the forests
				# near the road. The trees still cast their shadows on the ground.
				sm.set_shader_parameter("tree_light", 1.0 if crown > 0.0 else 0.0)
				sm.set_shader_parameter("saturation", sat)
				sm.set_shader_parameter("leaf_tint", Vector3(tint.r, tint.g, tint.b))
				sm.set_shader_parameter("crown_round", CROWN_ROUND if crown > 0.0 else 0.0)
		sm.set_shader_parameter("band", band)
		sm.set_shader_parameter("fade", fade)
		# wind: the whole plant sways (trunk and leaves alike, so they stay together); leaf cards
		# also flutter
		sm.set_shader_parameter("wind_sway", sway)
		sm.set_shader_parameter("wind_flutter", sway * 0.3 if leaf else 0.0)
		out.surface_set_material(s, sm)
		materials.append(sm)
	return out


## A unit quad with UV 0..1 (the shader builds the shape from the UV), a box so it is never culled.
static func _plain_quad(mat: Material) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.surface_set_material(0, mat)
	return m


## The simulated shadows' distances and thinning (they follow the sun's shadow reach and the tree
## distance setting, like the far pictures).
static func _shadow_params() -> void:
	if shadow_far_mat == null:
		return
	# (11 Dec 2026) from where the sun's shadow map starts to fade out (WorldDrive: the last
	# quarter of its reach), so the two cross over instead of leaving a gap or doubling up
	var start := maxf((shadow_reach - 10.0) * 0.75, 20.0)
	shadow_far_mat.set_shader_parameter("band", Vector2(start, maxf(minf(SIM_SHADOW_END, thermal_sim_end), SIM_SHADOW_NEAR)))
	_thin_params(shadow_far_mat)
	shadow_near_mat.set_shader_parameter("band", Vector2(start, SIM_SHADOW_NEAR))
	_sun_params()


static func _sun_params() -> void:
	for m in [shadow_far_mat, shadow_near_mat]:
		if m:
			(m as ShaderMaterial).set_shader_parameter("sun_dir", sun[0])
			(m as ShaderMaterial).set_shader_parameter("strength", SIM_SHADOW_STRENGTH * float(sun[1]))


## The sunlight's direction and how strong its shadows are (0 at night) (TimeOfDay, every frame).
static func set_sun(dir: Vector3, strength: float) -> void:
	if (sun[0] as Vector3).is_equal_approx(dir) and is_equal_approx(float(sun[1]), strength):
		return
	sun = [dir, strength]
	_sun_params()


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


## Width (m) of the cross-fade zone centred on a band end at distance d: 15 % of it, 4–300 m
## (the same formula is in veg_impostor.gdshader). In the zone both levels are drawn (each a
## part of the pixels), so it is kept narrow; at least 6 m, so a level never switches within a
## couple of metres of driving (that read as pop-in near the truck).
static func fade_width(d: float) -> float:
	return clampf(d * 0.15, 6.0, 300.0)


## How much of an instance at distance d a level with band b and fade widths f draws (0..1): the
## same rule as veg_band_keep in materials/world/veg_dither.gdshaderinc (used by the tests).
static func band_keep(d: float, b: Vector2, f: Vector2) -> float:
	var k_in := 1.0
	if b.x > 0.0:
		k_in = clampf((d - (b.x - 0.5 * f.x)) / f.x, 0.0, 1.0) if f.x > 0.0 else (1.0 if d >= b.x else 0.0)
	var k_out := clampf(((b.y + 0.5 * f.y) - d) / f.y, 0.0, 1.0) if f.y > 0.0 else (1.0 if d < b.y else 0.0)
	return minf(k_in, k_out)


## The model a species draws (a forest variant draws its roadside species' files).
static func base_of(id: String) -> String:
	return str(SPECIES[id].get("base", id))


## The band ends of a species with the tree-distance setting applied (only the trees: pines and
## leafy; the model's own band never grows beyond SPECIES).
static func bands(id: String) -> Array:
	var b: Array = SPECIES[id]["bands"]
	if SPECIES[id]["kind"] not in ["pine", "leafy"] or band_mul == Vector3.ONE:
		return b
	return [float(b[0]) * band_mul.x, float(b[1]) * band_mul.y, float(b[2]) * band_mul.z]


## Where the trees' far pictures end (m from the truck, fade zone included).
static func far_reach() -> float:
	var r := 0.0
	for id in PINES + LEAFY:
		r = maxf(r, reach(float(bands(id)[2])))
	# (13 Dec 2026) not beyond the weather's fog (set_fog_reach)
	return minf(r, reach(fog_far_pictures)) if fog_far_pictures < INF else r


## Tree density and distance (GraphicsSettings): the materials' bands follow at once; the
## MultiMeshes are cut out again by MasterVegetation.settings_changed / rebuild_far.
static func set_tree_quality(near: float, far: float, mul: Vector3) -> void:
	density_near = near
	density_far = far
	band_mul = mul
	if impostor_mat:
		_thin_params(impostor_mat)
	if horizon_mat:
		horizon_mat.set_shader_parameter("merge_from", HORIZON_MERGE * mul.z * thermal_merge)
	_band_params()
	_shadow_params()
	for id in level_materials:
		var b := bands(id)
		for lod in 2:
			var b0 := 0.0 if lod == 0 else float(b[0])
			var b1 := float(b[lod])
			var fd := Vector2(fade_width(b0) if b0 > 0.0 else 0.0, fade_width(b1))
			for m in level_materials[id][lod]:
				(m as ShaderMaterial).set_shader_parameter("band", Vector2(b0, b1))
				(m as ShaderMaterial).set_shader_parameter("fade", fd)


## The far pictures' thinning (and the simulated shadows', which follow the same pictures):
## the tree distance setting times ThermalGovernor's factor.
static func _thin_params(m: ShaderMaterial) -> void:
	m.set_shader_parameter("thin_from", THIN_FROM * band_mul.z * thermal_thin)
	m.set_shader_parameter("thin_span", THIN_SPAN * band_mul.z * thermal_thin)
	m.set_shader_parameter("thin_keep", thermal_keep)


## (thermal round) ThermalGovernor: the far vegetation's cost, by shader parameters only (the
## near trees, the MultiMeshes and the bands of the models and lighter copies are not touched).
static func set_thermal_far(sim_end: float, thin: float, keep: float, merge: float) -> void:
	thermal_sim_end = sim_end
	thermal_thin = thin
	thermal_keep = keep
	thermal_merge = merge
	if impostor_mat:
		_thin_params(impostor_mat)
	if horizon_mat:
		horizon_mat.set_shader_parameter("merge_from", HORIZON_MERGE * band_mul.z * thermal_merge)
	_shadow_params()


## The levels of a species: [band, fade] per level drawn (models, lighter copy, picture).
static func levels(id: String) -> Array:
	var bb: Array = bands(id)
	var out := []
	var start := 0.0
	for k in 3:
		var e := float(bb[k])
		if e <= start:
			break
		out.append([Vector2(start, e), Vector2(fade_width(start) if start > 0.0 else 0.0, fade_width(e))])
		start = e
	return out


## Outer reach of a band ending at d (the fade zone's far half included).
static func reach(d: float) -> float:
	return d + fade_width(d) * 0.5


## The shadow level's reach (m from the truck): WorldDrive._world_shadows.
static func set_shadow_reach(r: float) -> void:
	shadow_reach = r
	for m in shadow_materials:
		(m as ShaderMaterial).set_shader_parameter("band", Vector2(0.0, r))
		(m as ShaderMaterial).set_shader_parameter("fade", Vector2(0.0, fade_width(r)))
	_shadow_params()


## (round 22) the shadow level's leaves: how many mip levels smaller their outline is read
## (foliage_shadow.gdshader mip_bias; the phone test's A/B puts 0).
static var shadow_mip_bias := 1.0
static func set_shadow_mip_bias(b: float) -> void:
	shadow_mip_bias = b
	for m in shadow_materials:
		var sm := m as ShaderMaterial
		if sm and sm.shader and sm.shader.resource_path.ends_with("foliage_shadow.gdshader"):
			sm.set_shader_parameter("mip_bias", b)


## The scene's fog, every frame (TimeOfDay): the plants take its colour and its depth curve
## (begin, end, curve, density: Godot's depth fog, materials/world/veg_fog.gdshaderinc), times
## veg_fog_keep.
static var _fog := [Color(), Vector4(-1.0, 0.0, 0.0, 0.0)]


static func set_fog(color: Color, depth: Vector4) -> void:
	if _fog[0] == color and (_fog[1] as Vector4).is_equal_approx(depth):
		return # (TimeOfDay calls every frame; the colour changes only slowly)
	_fog = [color, depth]
	for m in materials:
		(m as ShaderMaterial).set_shader_parameter("veg_fog_color", color)
		(m as ShaderMaterial).set_shader_parameter("veg_fog_depth", depth)
	for m in [shadow_far_mat, shadow_near_mat]:
		if m != null:
			(m as ShaderMaterial).set_shader_parameter("veg_fog_depth", depth)


## (13 Dec 2026) The distances the weather's fog leaves worth drawing (TimeOfDay.set_weather):
## the far pictures of the loaded sectors end at fog_far_pictures, the horizon trees at
## fog_horizon_trees (beyond, the canopy colour painted on the horizon's ground, which the haze
## makes the same to the eye). INF: the tree distance setting alone.
static var fog_far_pictures := INF
static var fog_horizon_trees := INF


static func set_fog_reach(far_pictures: float, horizon_trees: float) -> void:
	fog_far_pictures = far_pictures
	fog_horizon_trees = horizon_trees
	_band_params()


## The far pictures' and horizon trees' band factors: the tree distance setting, capped by the fog.
static func _band_params() -> void:
	if impostor_mat:
		var pe := float(SPECIES["pine_a"]["bands"][2])
		impostor_mat.set_shader_parameter("band_mul", Vector2(band_mul.y, minf(band_mul.z, fog_far_pictures / pe)))
	if horizon_mat:
		horizon_mat.set_shader_parameter("band_mul", Vector2(band_mul.z, minf(band_mul.z, fog_horizon_trees / HORIZON_TREE_END)))


static func set_focus(p: Vector3) -> void:
	for m in materials:
		(m as ShaderMaterial).set_shader_parameter("focus", p)


## The points on the road ahead (x, z, cost, on), MasterVegetation.AHEAD_POINTS of them, for the
## forward-biased distance of the trees and bushes (veg_dither.gdshaderinc veg_dist).
static func set_ahead(pts: PackedVector4Array) -> void:
	if pts == ahead:
		return
	ahead = pts
	for m in ahead_materials:
		(m as ShaderMaterial).set_shader_parameter("veg_ahead", pts)
