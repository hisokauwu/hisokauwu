## What is fitted to the truck: slot -> [item id, variant] ("" item = empty slot).
## Pure data. Phase B only stores it; the later phases apply it to the real truck.
class_name TruckSetup
extends RefCounted

var slots := {}
## Slots this version does not know (from a newer save): kept and written back unchanged.
var unknown := {}


func _init() -> void:
	reset_to_stock()


func reset_to_stock() -> void:
	slots = TruckCatalog.stock_setup()


func copy() -> TruckSetup:
	var t := TruckSetup.new()
	t.slots = slots.duplicate(true)
	t.unknown = unknown.duplicate(true)
	return t


func item_id(slot: String) -> String:
	return str((slots.get(slot, ["", ""]) as Array)[0])


func variant(slot: String) -> String:
	return str((slots.get(slot, ["", ""]) as Array)[1])


func same_as(o: TruckSetup) -> bool:
	for s in TruckCatalog.SLOTS:
		if item_id(s) != o.item_id(s) or variant(s) != o.variant(s):
			return false
	return true


## Why `item`+`v` cannot go in `slot` ("" = it can). Ownership is not checked here.
static func fit_problem(slot: String, item_id_: String, v: String) -> String:
	if slot not in TruckCatalog.SLOTS:
		return "unknown_slot"
	if item_id_ == "":
		return "" if slot in TruckCatalog.OPTIONAL_SLOTS else "slot_needs_an_item"
	var it := TruckCatalog.get_item(item_id_)
	if it == null:
		return "unknown_item"
	if it.slot != slot:
		return "wrong_slot"
	if not it.accepts_variant(v):
		return "bad_variant"
	return ""


func to_dict() -> Dictionary:
	var d := unknown.duplicate(true)
	for s in TruckCatalog.SLOTS:
		d[s] = [item_id(s), variant(s)]
	return d


## From a save. Every slot is checked: an unknown, misplaced, incompatible or NOT OWNED part (a
## hand-edited save) is replaced by the stock part of that slot; the list of fixes is returned.
func from_dict(d: Dictionary, owned: Ownership) -> PackedStringArray:
	var fixes := PackedStringArray()
	reset_to_stock()
	unknown = {}
	for key: Variant in d:
		var s := str(key)
		if s not in TruckCatalog.SLOTS:
			unknown[s] = d[key]
			continue
		var v: Variant = d[key]
		if typeof(v) != TYPE_ARRAY or (v as Array).size() != 2:
			fixes.append(s)
			continue
		var id := str((v as Array)[0])
		var vr := str((v as Array)[1])
		if fit_problem(s, id, vr) != "" or (id != "" and not owned.owns(TruckCatalog.get_item(id), vr)):
			fixes.append(s)
			continue
		slots[s] = [id, vr]
	if TruckCatalog.incompatibility(slots) != "":
		fixes.append("engine/gearbox")
		var stock := TruckCatalog.stock_setup()
		for s in ["engine", "gearbox", "retarder"]:
			slots[s] = stock[s]
	return fixes
