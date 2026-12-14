## What the player has bought (item ids, and "id:variant" for colours and versions).
## Stock parts and every "original" variant are owned without buying. A bought item is never
## charged again: PurchaseOrder prices it at 0.
class_name Ownership
extends RefCounted

var _owned := {} ## key -> true


func owns(item: CatalogItem, variant := "") -> bool:
	if item == null:
		return false
	if item.free_with_truck(variant):
		return true
	return _owned.has(item.owned_key(variant))


func add(item: CatalogItem, variant := "") -> void:
	if item != null and not item.free_with_truck(variant):
		_owned[item.owned_key(variant)] = true


func keys() -> PackedStringArray:
	var k := PackedStringArray(_owned.keys())
	k.sort()
	return k


func to_array() -> Array:
	return Array(keys())


## From a save: keys of items that no longer exist in the catalogue are KEPT (a later version may
## bring them back; nothing bought is ever lost), they simply match nothing.
func from_array(a: Variant) -> bool:
	if typeof(a) != TYPE_ARRAY and typeof(a) != TYPE_PACKED_STRING_ARRAY:
		return false
	_owned = {}
	for k: Variant in a:
		_owned[str(k)] = true
	return true
