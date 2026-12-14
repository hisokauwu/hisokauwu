## Everything the workshop sells, with its price (approved plan, 14 Dec 2026: 50 000 to start).
## Generic names only: no real brands or model codes in the game. The "ref" in specs is the
## reference of the owner's specification, kept for the developers (never shown).
## Only options that really exist are listed: the 4x2 chassis and the current cab (stock) only;
## other chassis and cabs are a future update and are NOT in the catalogue.
## Phase B: data only. Engines and gearboxes are not applied to the physics yet (phase C).
class_name TruckCatalog
extends RefCounted

const CATEGORIES := ["engine", "gearbox", "retarder", "chassis", "cabin", "paint", "extra",
	"accessory", "lighting", "exhaust", "interior"]

## Slots of the truck (TruckSetup): one item (or none) each.
const SLOTS := ["engine", "gearbox", "retarder", "chassis", "cabin",
	"paint_cab", "paint_chassis", "paint_rims", "skin",
	"grille_finish", "lower_grille", "visor", "window_tint", "headlight_tone",
	"roof_front", "roof_center", "roof_beacon", "horns", "bumper_lights", "bull_bar",
	"side_skirts", "marker_lights", "mudflaps", "exhaust_stacks",
	"int_dashboard", "int_seats", "int_trim", "int_wheel", "int_screens", "int_cab_light"]

## Slots that may be empty (an accessory taken off). The others always hold an item.
const OPTIONAL_SLOTS := ["retarder", "skin", "roof_front", "roof_center", "roof_beacon", "horns",
	"bumper_lights", "bull_bar", "side_skirts", "marker_lights", "mudflaps", "exhaust_stacks"]

static var _items: Dictionary = {}
static var _order: Array[String] = []


static func items() -> Array[CatalogItem]:
	_build()
	var out: Array[CatalogItem] = []
	for k in _order:
		out.append(_items[k])
	return out


static func get_item(id: String) -> CatalogItem:
	_build()
	return _items.get(id)


static func has(id: String) -> bool:
	_build()
	return _items.has(id)


static func in_category(cat: String) -> Array[CatalogItem]:
	var out: Array[CatalogItem] = []
	for it in items():
		if it.category == cat:
			out.append(it)
	return out


static func for_slot(slot: String) -> Array[CatalogItem]:
	var out: Array[CatalogItem] = []
	for it in items():
		if it.slot == slot:
			out.append(it)
	return out


## The truck as it leaves the factory: slot -> [item id, variant] ("" = empty slot).
static func stock_setup() -> Dictionary:
	_build()
	var d := {}
	for s in SLOTS:
		d[s] = ["", ""]
	for k in _order:
		var it: CatalogItem = _items[k]
		if it.stock:
			d[it.slot] = [it.id, ""]
		elif it.has_original() and (d[it.slot] as Array)[0] == "":
			# the model's own colours / parts: fitted from the start, free (variant "original")
			d[it.slot] = [it.id, CatalogItem.ORIGINAL]
	return d


## Data rule (no physics): the engine's torque must fit the gearbox. Returns "" or the reason.
static func incompatibility(setup: Dictionary) -> String:
	var e := get_item(str((setup.get("engine", ["", ""]) as Array)[0]))
	var g := get_item(str((setup.get("gearbox", ["", ""]) as Array)[0]))
	if e != null and g != null:
		if float(e.specs.get("torque_nm", 0.0)) > float(g.specs.get("max_input_torque_nm", INF)):
			return "engine_torque_exceeds_gearbox"
	var r := str((setup.get("retarder", ["", ""]) as Array)[0])
	if g != null and r != "" and g.specs.get("builtin_retarder", false):
		return "retarder_already_built_in"
	return ""


static func _add(it: CatalogItem) -> CatalogItem:
	assert(not _items.has(it.id), "duplicate catalogue id " + it.id)
	assert(it.slot in SLOTS, "unknown slot " + it.slot)
	assert(it.stock == (it.price == 0), "only stock parts are free: " + it.id)
	_items[it.id] = it
	_order.append(it.id)
	return it


static func _engine(id: String, name: String, price: int, hp: int, nm: int, family: String, ref: String, stock := false) -> void:
	var it := _add(CatalogItem.new(id, "exhaust" if id == "eng_v8_750_open" else "engine", "engine", name, price, stock))
	it.specs = {"hp": hp, "torque_nm": nm, "family": family, "ref": ref}


static func _gearbox(id: String, name: String, price: int, ratios: Array, cap: int, ref: String, est: bool, stock := false, retarder := false) -> void:
	var it := _add(CatalogItem.new(id, "gearbox", "gearbox", name, price, stock))
	it.specs = {"ratios": ratios, "max_input_torque_nm": cap, "ref": ref, "builtin_retarder": retarder}
	it.estimated = est


static func _colored(id: String, cat: String, slot: String, name: String, price: int, stock := false) -> void:
	var it := _add(CatalogItem.new(id, cat, slot, name, price, stock))
	it.any_color = true
	it.variants = PackedStringArray(["original"])


static func _choice(id: String, cat: String, slot: String, name: String, price: int, variants: Array, stock := false) -> void:
	var it := _add(CatalogItem.new(id, cat, slot, name, price, stock))
	it.variants = PackedStringArray(variants)


static func _build() -> void:
	if not _items.is_empty():
		return
	# --- engines (generic names; CV / N·m from the owner's specification table)
	_engine("eng_l6_450", "L6 450", 0, 450, 2200, "inline6", "330", true)
	_engine("eng_l6_420", "L6 420", 4000, 420, 2100, "inline6", "310")
	_engine("eng_l6_475", "L6 475", 7000, 475, 2300, "inline6", "350")
	_engine("eng_l6_510", "L6 510", 12000, 510, 2500, "inline6", "375")
	_engine("eng_l6_520", "L6 520", 14000, 520, 2600, "inline6", "380")
	_engine("eng_l6_580", "L6 580", 19000, 580, 2800, "inline6", "425")
	_engine("eng_v8_625", "V8 625", 24000, 625, 3000, "v8", "460")
	_engine("eng_v8_750", "V8 750 Custom", 30000, 750, 3600, "v8", "V8 Custom 750")
	_engine("eng_v8_750_open", "V8 750 Open Exhaust", 31000, 750, 3550, "v8", "Custom Exhaust")
	_engine("eng_v8_770", "V8 770 Custom", 33000, 770, 3700, "v8", "V8 Custom 770")
	# --- gearboxes. 12V direct = the ratios the game already uses (project values, not verified).
	# 12V and 16V overdrive: geometric steps between the specified end ratios (ESTIMATES).
	# Automatic 6V: the commonly published 6-speed series, still to be verified (marked estimated).
	_gearbox("gb_12_direct", "12-speed direct", 0,
		[14.93, 11.64, 9.02, 7.04, 5.4, 4.21, 3.54, 2.76, 2.14, 1.67, 1.28, 1.0], 2800, "G281-12", false, true, true)
	_gearbox("gb_12_overdrive", "12-speed overdrive", 8000,
		[11.64, 9.09, 7.1, 5.55, 4.34, 3.39, 2.65, 2.07, 1.61, 1.26, 0.99, 0.77], 3300, "G330-12", true)
	_gearbox("gb_6_auto", "6-speed automatic", 7000,
		[4.7, 2.21, 1.53, 1.0, 0.76, 0.67], 2400, "4500-6", true)
	_gearbox("gb_16_overdrive", "16-speed overdrive", 12000,
		[11.72, 9.7, 8.03, 6.65, 5.51, 4.56, 3.77, 3.13, 2.59, 2.14, 1.77, 1.47, 1.22, 1.01, 0.83, 0.69], 3800, "G280-16", true)
	var ret := _add(CatalogItem.new("retarder", "retarder", "retarder", "Retarder", 3500))
	ret.specs = {"torque_nm": 2500}
	# --- chassis and cab: only what exists (stock). Other versions are a future update.
	_add(CatalogItem.new("chassis_4x2", "chassis", "chassis", "4x2 chassis", 0, true))
	_add(CatalogItem.new("cabin_high", "cabin", "cabin", "High cab", 0, true))
	# --- paint (any colour; "original" = the model's own colours, always free)
	_colored("paint_cab", "paint", "paint_cab", "Cab paint", 1200)
	_colored("paint_chassis", "paint", "paint_chassis", "Chassis paint", 600)
	_colored("paint_rims", "paint", "paint_rims", "Rim colour", 400)
	_choice("skin_stripes", "paint", "skin", "Stripes livery", 1500, ["red", "blue", "black", "white"])
	_choice("skin_flames", "paint", "skin", "Flames livery", 1500, ["orange", "blue"])
	# --- extras of the parts the model really has (material changes)
	_choice("grille_finish", "extra", "grille_finish", "Grille finish", 800, ["original", "chrome", "black", "body"])
	_choice("lower_grille", "extra", "lower_grille", "Lower grille", 500, ["original", "black", "body", "chrome"])
	_colored("visor", "extra", "visor", "Sun visor colour", 400)
	_choice("window_tint", "extra", "window_tint", "Window tint", 300, ["original", "light", "dark"])
	_choice("headlight_tone", "extra", "headlight_tone", "Headlight tone", 300, ["original", "cool", "warm"])
	# --- original accessories (procedural models of the game), mounted on fixed points
	_add(CatalogItem.new("acc_light_bar", "lighting", "roof_front", "Roof light bar", 1800)).specs = {"mount": "roof_front"}
	_add(CatalogItem.new("acc_roof_spoiler", "accessory", "roof_center", "Roof spoiler", 1500)).specs = {"mount": "roof_center"}
	_add(CatalogItem.new("acc_beacon", "lighting", "roof_beacon", "Beacon light", 400)).specs = {"mount": "roof_center"}
	_add(CatalogItem.new("acc_air_horns", "accessory", "horns", "Air horns", 900)).specs = {"mount": "roof_center"}
	_add(CatalogItem.new("acc_spot_lights", "lighting", "bumper_lights", "Auxiliary spot lights", 1000)).specs = {"mount": "bumper_front"}
	_add(CatalogItem.new("acc_bull_bar", "accessory", "bull_bar", "Front bull bar", 2500)).specs = {"mount": "bumper_front"}
	_add(CatalogItem.new("acc_side_skirts", "accessory", "side_skirts", "Side skirts", 2000)).specs = {"mount": "chassis_side"}
	_add(CatalogItem.new("acc_marker_leds", "lighting", "marker_lights", "LED marker lights", 600)).specs = {"mount": "cab_side"}
	_add(CatalogItem.new("acc_mudflaps", "accessory", "mudflaps", "Mudflaps", 300)).specs = {"mount": "chassis_rear"}
	_add(CatalogItem.new("acc_exhaust_stacks", "exhaust", "exhaust_stacks", "Vertical exhaust stacks", 2200)).specs = {"mount": "chassis_rear"}
	# --- interior (colours of the cab's own parts)
	_colored("int_dashboard", "interior", "int_dashboard", "Dashboard colour", 600)
	_choice("int_seats", "interior", "int_seats", "Seats", 900, ["original", "black_leather", "brown_leather", "red_leather", "grey_fabric", "blue_fabric"])
	_colored("int_trim", "interior", "int_trim", "Door and roof trim colour", 500)
	_choice("int_wheel", "interior", "int_wheel", "Steering wheel", 400, ["original", "black_leather", "brown_leather", "wood"])
	_choice("int_screens", "interior", "int_screens", "Screen backlight", 200, ["original", "white", "blue", "red", "green"])
	_choice("int_cab_light", "interior", "int_cab_light", "Cab light", 150, ["original", "warm", "cool", "blue", "red"])
