## One thing the workshop can sell or fit (engine, gearbox, paint, accessory…). Data only: it
## changes nothing by itself. Generic names only (no real brand or model names in the game).
## Phase B (economy and save): the mechanical values are stored here for the later phases; nothing
## applies them to the truck yet.
class_name CatalogItem
extends Resource

@export var id := "" ## unique, never renamed (saves refer to it)
@export var category := "" ## see TruckCatalog.CATEGORIES
@export var slot := "" ## the place on the truck it fills (TruckSetup slot); one item per slot
@export var display_name := "" ## generic name shown in the game
@export var price := 0 ## in-game money; 0 only for the stock parts
@export var stock := false ## fitted to the truck from the start: owned, never charged
## Variants the player picks with the item (e.g. colours "#rrggbb"). Empty = the item alone.
## any_color = true: every "#rrggbb" colour is a valid variant.
@export var variants: PackedStringArray = []
@export var any_color := false
## Mechanical or visual data for the later phases (engine power, gear ratios, mounting point…).
@export var specs := {}
## True when the numbers in specs are estimates of the game, not verified data.
@export var estimated := false


func _init(p_id := "", p_category := "", p_slot := "", p_name := "", p_price := 0, p_stock := false) -> void:
	id = p_id
	category = p_category
	slot = p_slot
	display_name = p_name
	price = p_price
	stock = p_stock


const ORIGINAL := "original" ## the model's own look: free, owned by every truck


func has_original() -> bool:
	return ORIGINAL in variants


## What this item with this variant costs. The "original" variant (the model as it is) is free.
func price_for(v := "") -> int:
	return 0 if (stock or v == ORIGINAL) else price


## Owned without buying: the stock parts and every "original" variant.
func free_with_truck(v := "") -> bool:
	return stock or v == ORIGINAL


## A variant the item accepts ("" = none).
func accepts_variant(v: String) -> bool:
	if variants.is_empty() and not any_color:
		return v == ""
	if v in variants:
		return true
	return any_color and is_color(v)


## The key a bought item (with its variant) is kept under in Ownership.
func owned_key(v := "") -> String:
	return id if v == "" else "%s:%s" % [id, v.to_lower()]


static func is_color(v: String) -> bool:
	if v.length() != 7 or not v.begins_with("#"):
		return false
	return v.substr(1).is_valid_hex_number()
