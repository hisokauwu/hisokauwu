## Phase D: puts the visual parts of a TruckSetup (paint, livery, rims, extras, interior,
## accessories) on a truck model built by TruckModel: the driving truck, or the workshop's preview
## truck. For the model "Scania Truck+Interior" and for the Mercedes 6x4 with the Scania interior
## (MercedesModel; the parts are found by their node names). The Mercedes offers only the looks its
## parts can really show (visual_slots): cab paint, rims, window tint, headlamp tone and the interior.
## Nothing in the model's files or in TruckModel changes: a changed part gets a material override of
## its own (the original override is kept on the node and put back for the "original" look), the
## accessories are separate nodes (TruckAccessories). Applying the same setup twice gives the same
## result (nothing is added twice). The engine, gearbox and retarder are not visual (Powertrain).
class_name TruckLooks
extends RefCounted

const SHADER := preload("res://materials/garage/truck_paint.gdshader")
const MODEL := "scania_interior"
const META_ORIG := "garage_orig" ## the node's own override materials, one per surface
const META_GARAGE := "garage_material"

## The exterior parts that share the cab / chassis texture (one atlas)
const CAB_MESHES := ["Exterior_28", "Exterior_30", "Exterior_32"]
const CHASSIS_MESH := "Exterior_34"
const LOWER_MESH := "Exterior_36" ## bumper, lower grille, wheel arches, rear mudguards
const GRILLE_MESH := "Exterior_30"
const VISOR_MESH := "Exterior_18"
const WINDOW_MESH := "Exterior_20"
const HEADLIGHT_MESH := "Exterior_8"
## Grille zone (model units): the front face between the headlamps and the windscreen.
const GRILLE_MIN := Vector3(-12.6, 15.6, 36.0)
const GRILLE_MAX := Vector3(12.6, 28.2, 41.0)
## Lower grille zone: the front of the bumper.
const LOWER_MIN := Vector3(-16.5, 4.0, 33.0)
const LOWER_MAX := Vector3(16.5, 15.5, 41.0)
## Rim surfaces of a wheel node: the surfaces smaller than this (model units, radius); the tyre is ≈ 7.
const RIM_MAX_RADIUS := 5.0

## Interior slot -> its INT_* parts (TruckModel.interior_part names) / node names
const INTERIOR := {
	"int_dashboard": ["salpicadero", "cuadro_instrumentos", "consola_central"],
	"int_seats": ["asiento_conductor", "asiento_acompanante"],
	"int_trim": ["puerta_conductor", "puerta_acompanante", "pilares_a_marco_parabrisas",
		"paneles_interiores_otros", "pared_trasera", "techo"],
}
const WHEEL_NODE := "VolanteCabina"

## Named variants: colour (sRGB), roughness, metallic
const SEATS := {
	"black_leather": [Color(0.07, 0.07, 0.075), 0.45, 0.0],
	"brown_leather": [Color(0.36, 0.2, 0.1), 0.45, 0.0],
	"red_leather": [Color(0.55, 0.06, 0.05), 0.45, 0.0],
	"grey_fabric": [Color(0.42, 0.42, 0.43), 0.95, 0.0],
	"blue_fabric": [Color(0.12, 0.2, 0.45), 0.95, 0.0],
}
const WHEEL_LOOKS := {
	"black_leather": [Color(0.06, 0.06, 0.065), 0.5, 0.0],
	"brown_leather": [Color(0.33, 0.18, 0.09), 0.5, 0.0],
	"wood": [Color(0.45, 0.24, 0.1), 0.3, 0.0],
}
const STRIPES := {"red": Color(0.75, 0.05, 0.04), "blue": Color(0.05, 0.22, 0.72),
	"black": Color(0.03, 0.03, 0.035), "white": Color(0.93, 0.93, 0.93)}
const FLAMES := {"orange": [Color(1.0, 0.82, 0.1), Color(0.9, 0.18, 0.02)],
	"blue": [Color(0.55, 0.9, 1.0), Color(0.05, 0.2, 0.85)]}
const GRILLE := {"chrome": [Color(0.85, 0.86, 0.9), 1.0, 0.12], "black": [Color(0.03, 0.03, 0.035), 0.0, 0.45]}
const TINT := {"light": [Color(0.06, 0.08, 0.1), 0.62], "dark": [Color(0.01, 0.012, 0.015), 0.86]}
const HEADLIGHT := {"cool": Color(0.82, 0.9, 1.0), "warm": Color(1.0, 0.82, 0.58)}
const SPOT_ORIGINAL := Color(1.0, 0.96, 0.88) ## TruckLights' own colour
const SCREEN := {"white": Color(1.0, 1.0, 1.0), "blue": Color(0.55, 0.72, 1.0),
	"red": Color(1.0, 0.5, 0.45), "green": Color(0.55, 1.0, 0.6)}
const CAB_LIGHT := {"warm": Color(1.0, 0.8, 0.55), "cool": Color(0.82, 0.9, 1.0),
	"blue": Color(0.5, 0.65, 1.0), "red": Color(1.0, 0.45, 0.4)}
const CAB_LIGHT_ORIGINAL := Color(1.0, 0.96, 0.9) ## CabFillLight's own colour
const WHITE_BODY := Color(0.93, 0.93, 0.93)

## The Mercedes parts (MercedesModel; node name patterns of assets/models/mercedes_actros)
const MB_PAINT := "Body_01_*" ## the carpaint body (cab shell, wings, side skirts)
const MB_WINDOWS := ["Body_21_*", "Body_24_*"] ## windscreen / side windows
const MB_HEADLIGHT := "Body_11_*" ## headlamp lenses
const MB_TRIM := "MB_cabina" ## the cab's inner shell (doors, pillars, roof lining)
const MB_SLOTS := ["paint_cab", "paint_rims", "window_tint", "headlight_tone",
	"int_dashboard", "int_seats", "int_trim", "int_wheel", "int_cab_light"]


## Whether the looks can be shown on this model (the other models have none of these parts).
static func supported(model: TruckModel) -> bool:
	return model != null and model.root != null and (model.model == MODEL or _is_mercedes(model))


static func _is_mercedes(model: TruckModel) -> bool:
	return model is MercedesModel and model.model == MercedesModel.MODEL_NAME


## The slots this model can really show (the workshop offers nothing else).
static func visual_slots(model: TruckModel) -> PackedStringArray:
	if model != null and _is_mercedes(model):
		var mb := PackedStringArray(MB_SLOTS)
		if model.cabin_textures == "v2":
			mb.append("int_screens")
		return mb
	var out := PackedStringArray(["paint_cab", "paint_chassis", "paint_rims", "skin", "grille_finish",
		"lower_grille", "visor", "window_tint", "headlight_tone"])
	out.append_array(PackedStringArray(TruckAccessories.SLOTS))
	out.append_array(PackedStringArray(["int_dashboard", "int_seats", "int_trim", "int_wheel", "int_cab_light"]))
	if model != null and model.cabin_textures == "v2": # the screens exist with the V2 cab only
		out.append("int_screens")
	return out


## Shows `setup` on the model. lights: the driving truck's TruckLights (headlight colour), or null.
static func apply(model: TruckModel, setup: TruckSetup, lights: Node = null) -> bool:
	if not supported(model):
		return false
	var root := model.root
	var body := _color_of(setup, "paint_cab", WHITE_BODY)
	if _is_mercedes(model):
		_apply_mercedes_exterior(model, setup)
	else:
		_apply_scania_exterior(model, setup, body)
	var ht := setup.variant("headlight_tone")
	if lights:
		for s: Variant in lights.get("spots") if lights.get("spots") is Array else []:
			if s is SpotLight3D:
				(s as SpotLight3D).light_color = SPOT_ORIGINAL * (HEADLIGHT[ht] if HEADLIGHT.has(ht) else Color.WHITE)
	_apply_interior(model, setup)
	# --- accessories (Scania only: their mounts are on the Scania cab)
	if not _is_mercedes(model):
		TruckAccessories.apply(root, setup, body)
	return true


## The Scania's cab, chassis, grilles, rims, visor and glass.
static func _apply_scania_exterior(model: TruckModel, setup: TruckSetup, body: Color) -> void:
	var root := model.root
	# --- the cab: paint, livery, grille
	var cab_paint := setup.variant("paint_cab")
	var skin := setup.item_id("skin")
	var grille := setup.variant("grille_finish")
	for n in CAB_MESHES:
		var mi := _mesh(root, n)
		if mi == null:
			continue
		var p := {}
		if CatalogItem.is_color(cab_paint):
			p.merge({"paint_mode": 1, "paint_color": Color(cab_paint), "paint_ref": 0.72})
		if skin != "":
			if not p.has("paint_mode"): # the model's own white under the livery
				p.merge({"paint_mode": 1, "paint_color": Color(1, 1, 1), "paint_ref": 1.0,
					"paint_metallic": 1.0, "paint_roughness": 0.41167668})
			p.merge(_livery(skin, setup.variant("skin")))
		if not p.is_empty(): # the grille and its badge keep their own look under the paint
			p.merge({"keep_min": GRILLE_MIN, "keep_max": GRILLE_MAX})
		if n == GRILLE_MESH and grille != "" and grille != CatalogItem.ORIGINAL:
			p.merge(_zone(grille, body, GRILLE_MIN, GRILLE_MAX, 1))
		_put(mi, p)
	# --- chassis
	var ch := _mesh(root, CHASSIS_MESH)
	if ch:
		var cv := setup.variant("paint_chassis")
		_put(ch, {"paint_mode": 2, "paint_color": Color(cv), "paint_ref": 0.05, "paint_metallic": 0.2,
			"paint_roughness": 0.4} if CatalogItem.is_color(cv) else {})
	# --- lower grille (front of the bumper)
	var low := _mesh(root, LOWER_MESH)
	if low:
		var lg := setup.variant("lower_grille")
		_put(low, _zone(lg, body, LOWER_MIN, LOWER_MAX, 1) if lg != "" and lg != CatalogItem.ORIGINAL else {})
	# --- rims
	var rim := setup.variant("paint_rims")
	for w: Node3D in model.wheel_nodes.values():
		var mi := w as MeshInstance3D
		if mi == null:
			continue
		if CatalogItem.is_color(rim):
			_put(mi, {"paint_mode": 3, "paint_color": Color(rim), "paint_ref": 0.3, "paint_metallic": 0.5,
				"paint_roughness": 0.3}, _rim_surfaces(mi))
		else:
			_put(mi, {})
	# --- visor
	var vis := _mesh(root, VISOR_MESH)
	if vis:
		var vv := setup.variant("visor")
		_put(vis, {"paint_mode": 3, "paint_color": Color(vv), "paint_ref": 0.2, "paint_metallic": 0.25,
			"paint_roughness": 0.35} if CatalogItem.is_color(vv) else {})
	# --- glass
	_glass(_mesh(root, WINDOW_MESH), TINT.get(setup.variant("window_tint")))
	var ht := setup.variant("headlight_tone")
	_glass(_mesh(root, HEADLIGHT_MESH), [HEADLIGHT[ht], 0.5] if HEADLIGHT.has(ht) else null)


## The Mercedes: the carpaint body, the chrome rims, the windows and the headlamp lenses.
static func _apply_mercedes_exterior(model: TruckModel, setup: TruckSetup) -> void:
	var root := model.root
	var cab := setup.variant("paint_cab")
	for body in _meshes(root, MB_PAINT): # the cab and the parts behind it (*_rear)
		_put(body, {"paint_mode": 3, "paint_color": Color(cab), "paint_ref": _lum_of(body),
			"paint_metallic": 0.15, "paint_roughness": 0.3} if CatalogItem.is_color(cab) else {})
	var rim := setup.variant("paint_rims")
	for w: Node3D in model.wheel_nodes.values():
		var mi := w as MeshInstance3D
		if mi == null:
			continue
		var rims := _metal_surfaces(mi)
		_put(mi, {"paint_mode": 3, "paint_color": Color(rim), "paint_ref": 0.8, "paint_metallic": 0.5,
			"paint_roughness": 0.3} if CatalogItem.is_color(rim) else {}, rims)
	for n: String in MB_WINDOWS:
		for g in _meshes(root, n):
			_glass(g, TINT.get(setup.variant("window_tint")))
	var ht := setup.variant("headlight_tone")
	for g in _meshes(root, MB_HEADLIGHT):
		_glass(g, [HEADLIGHT[ht], 0.5] if HEADLIGHT.has(ht) else null)


## The interior (both trucks have the Scania interior), screens and cab light.
static func _apply_interior(model: TruckModel, setup: TruckSetup) -> void:
	var root := model.root
	for slot: String in INTERIOR:
		var v := setup.variant(slot)
		var p := {}
		if CatalogItem.is_color(v):
			p = {"paint_mode": 3, "paint_color": Color(v), "paint_ref": 0.18, "paint_metallic": 0.0, "paint_roughness": 0.6}
		elif SEATS.has(v):
			p = {"paint_mode": 3, "paint_color": SEATS[v][0], "paint_ref": 0.18, "paint_roughness": SEATS[v][1], "paint_metallic": SEATS[v][2]}
		for part: String in INTERIOR[slot]:
			var mi := model.interior_part(part)
			if mi:
				_put(mi, p)
		if slot == "int_trim" and _is_mercedes(model): # the Mercedes' own inner cab shell
			var shell := _mesh(root, MB_TRIM)
			if shell:
				if not p.is_empty():
					p["paint_ref"] = _lum_of(shell)
				_put(shell, p)
	var wl := setup.variant("int_wheel")
	var wheel := root.find_child(WHEEL_NODE, true, false)
	if wheel:
		for m in wheel.find_children("*", "MeshInstance3D", true, false) + [wheel]:
			if m is MeshInstance3D:
				var p := {}
				if WHEEL_LOOKS.has(wl):
					p = {"paint_mode": 3, "paint_color": WHEEL_LOOKS[wl][0], "paint_ref": 0.1,
						"paint_roughness": WHEEL_LOOKS[wl][1], "paint_metallic": WHEEL_LOOKS[wl][2], "pattern": 1 if wl == "wood" else 0}
				_put(m as MeshInstance3D, p)
	# --- screens and cab light
	var sc := setup.variant("int_screens")
	for pn in ["gps", "cuadro"]:
		var pm := model.panel(pn)
		if pm and pm.get_surface_override_material(0) is StandardMaterial3D:
			var mat := pm.get_surface_override_material(0) as StandardMaterial3D
			if not mat.has_meta(META_ORIG):
				mat.set_meta(META_ORIG, mat.albedo_color)
			var orig: Color = mat.get_meta(META_ORIG)
			mat.albedo_color = orig * SCREEN[sc] if SCREEN.has(sc) else orig
	if model.cab_light:
		var cl := setup.variant("int_cab_light")
		model.cab_light.light_color = CAB_LIGHT.get(cl, CAB_LIGHT_ORIGINAL)


## The cab colour of `setup` (or `fallback` for the model's own colour).
static func _color_of(setup: TruckSetup, slot: String, fallback: Color) -> Color:
	var v := setup.variant(slot)
	return Color(v) if CatalogItem.is_color(v) else fallback


static func _livery(id: String, v: String) -> Dictionary:
	if id == "skin_stripes" and STRIPES.has(v):
		return {"livery": 1, "livery_a": STRIPES[v], "livery_b": STRIPES[v], "livery_ref": 0.72}
	if id == "skin_flames" and FLAMES.has(v):
		return {"livery": 2, "livery_a": FLAMES[v][0], "livery_b": FLAMES[v][1], "livery_ref": 0.72}
	return {}


static func _zone(finish: String, body: Color, a: Vector3, b: Vector3, mode: int) -> Dictionary:
	var c := body
	var met := 0.25
	var rough := 0.35
	if GRILLE.has(finish):
		c = GRILLE[finish][0]
		met = GRILLE[finish][1]
		rough = GRILLE[finish][2]
	elif finish != "body":
		return {}
	return {"zone_mode": mode, "zone_min": a, "zone_max": b, "zone_facing": 0.35, "zone_color": c,
		"zone_metallic": met, "zone_roughness": rough}


static func _mesh(root: Node, n: String) -> MeshInstance3D:
	return root.find_child(n, true, false) as MeshInstance3D


## Every mesh whose name matches the pattern `n`.
static func _meshes(root: Node, n: String) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for m in root.find_children(n, "MeshInstance3D", true, false):
		out.append(m as MeshInstance3D)
	return out


## The node's own override materials (kept the first time the workshop touches it).
static func _originals(mi: MeshInstance3D) -> Array:
	var cur: Array = []
	for k in mi.mesh.get_surface_count():
		cur.append(mi.get_surface_override_material(k))
	if not mi.has_meta(META_ORIG):
		mi.set_meta(META_ORIG, cur)
		return cur
	var orig: Array = mi.get_meta(META_ORIG)
	# someone else (TruckModel's cab textures) put a new material since: that one is the original
	for k in cur.size():
		if cur[k] != null and not (cur[k] as Material).has_meta(META_GARAGE):
			orig[k] = cur[k]
	return orig


## Puts the shader with parameters `p` on the surfaces (all, or `only`) of `mi`; {} = the original.
static func _put(mi: MeshInstance3D, p: Dictionary, only: Array = []) -> void:
	var orig := _originals(mi)
	for k in mi.mesh.get_surface_count():
		if not only.is_empty() and k not in only:
			continue
		if p.is_empty():
			mi.set_surface_override_material(k, orig[k])
			continue
		var base: Material = orig[k] if orig[k] != null else mi.mesh.surface_get_material(k)
		var sm := ShaderMaterial.new()
		sm.shader = SHADER
		sm.set_meta(META_GARAGE, true)
		if base is BaseMaterial3D:
			var bm := base as BaseMaterial3D
			sm.set_shader_parameter("albedo_tex", bm.albedo_texture)
			sm.set_shader_parameter("has_tex", bm.albedo_texture != null)
			sm.set_shader_parameter("base_color", bm.albedo_color)
			sm.set_shader_parameter("metallic", bm.metallic)
			sm.set_shader_parameter("roughness", bm.roughness)
			sm.set_shader_parameter("specular", bm.metallic_specular)
		for key: String in p:
			sm.set_shader_parameter(key, p[key])
		mi.set_surface_override_material(k, sm)


## Window / headlamp glass: [colour, alpha] or null for the original.
static func _glass(mi: MeshInstance3D, look: Variant) -> void:
	if mi == null:
		return
	var orig := _originals(mi)
	for k in mi.mesh.get_surface_count():
		if look == null:
			mi.set_surface_override_material(k, orig[k])
			continue
		var base := (orig[k] if orig[k] != null else mi.mesh.surface_get_material(k)) as BaseMaterial3D
		if base == null:
			continue
		var g := base.duplicate() as BaseMaterial3D
		g.set_meta(META_GARAGE, true)
		var c: Color = (look as Array)[0]
		g.albedo_color = Color(c.r, c.g, c.b, float((look as Array)[1]))
		mi.set_surface_override_material(k, g)


## Linear brightness of the part's own colour (its first surface): the paint takes this as its
## reference, so the new colour shows as it is (the Mercedes parts have no texture).
static func _lum_of(mi: MeshInstance3D) -> float:
	var orig := _originals(mi)
	var m := (orig[0] if orig[0] != null else mi.mesh.surface_get_material(0)) as BaseMaterial3D
	if m == null:
		return 0.5
	var c := m.albedo_color.srgb_to_linear()
	return maxf(0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b, 0.01)


## The metal (chrome rim and hub) surfaces of a Mercedes wheel (cached on the node): every surface
## that is not the tyre.
static func _metal_surfaces(mi: MeshInstance3D) -> Array:
	if mi.has_meta("garage_rims"):
		return mi.get_meta("garage_rims")
	var out: Array = []
	for k in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(k) as BaseMaterial3D
		if m and m.metallic > 0.5:
			out.append(k)
	mi.set_meta("garage_rims", out)
	return out


## The rim surfaces of a wheel (cached on the node): every surface smaller than the tyre.
static func _rim_surfaces(mi: MeshInstance3D) -> Array:
	if mi.has_meta("garage_rims"):
		return mi.get_meta("garage_rims")
	var out: Array = []
	for k in mi.mesh.get_surface_count():
		var v := mi.mesh.surface_get_arrays(k)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var r := 0.0
		for p in v:
			r = maxf(r, Vector2(p.y, p.z).length())
		if r < RIM_MAX_RADIUS:
			out.append(k)
	mi.set_meta("garage_rims", out)
	return out
