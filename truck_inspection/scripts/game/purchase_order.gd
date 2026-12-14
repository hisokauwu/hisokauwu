## A visit to the workshop: the player tries parts on a COPY of the truck's setup (preview), sees
## the price of each change and the total, then confirms (charged once, saved) or cancels (nothing
## charged, the truck exactly as before). Parts already owned cost 0; stock parts and the
## "original" look are always free.
class_name PurchaseOrder
extends RefCounted

enum Result { OK, NO_CHANGES, INSUFFICIENT_FUNDS, INCOMPATIBLE, ALREADY_CLOSED, CHARGE_FAILED }

static var _serial := 0

var id := "" ## unique operation id: the economy never charges the same id twice
var preview: TruckSetup
var closed := false ## confirmed or cancelled: nothing more happens
var last_result := Result.OK
var _state: GameState


func _init(state: GameState) -> void:
	_state = state
	_serial += 1
	id = "order-%d-%d-%d" % [int(Time.get_unix_time_from_system()), Time.get_ticks_usec(), _serial]
	preview = state.setup.copy()


## Tries a part in the preview. "" = done, else the reason it does not fit (nothing changes).
func select(slot: String, item_id: String, variant := "") -> String:
	if closed:
		return "closed"
	var p := TruckSetup.fit_problem(slot, item_id, variant)
	if p != "":
		return p
	var old: Array = preview.slots[slot]
	preview.slots[slot] = [item_id, variant]
	var inc := TruckCatalog.incompatibility(preview.slots)
	if inc != "":
		preview.slots[slot] = old
		return inc
	return ""


## Puts a slot back as it is on the truck now.
func revert(slot: String) -> void:
	if not closed and slot in TruckCatalog.SLOTS:
		preview.slots[slot] = (_state.setup.slots[slot] as Array).duplicate()


## One line per changed slot: {slot, item, variant, price, owned}.
func lines() -> Array:
	var out: Array = []
	for s in TruckCatalog.SLOTS:
		var id_ := preview.item_id(s)
		var v := preview.variant(s)
		if id_ == _state.setup.item_id(s) and v == _state.setup.variant(s):
			continue
		var it := TruckCatalog.get_item(id_)
		var owned := id_ == "" or _state.ownership.owns(it, v)
		out.append({"slot": s, "item": id_, "variant": v, "price": 0 if owned else it.price_for(v), "owned": owned})
	return out


## Total to pay. The same part in two slots never happens (one slot per item).
func total() -> int:
	var t := 0
	for l: Dictionary in lines():
		t += int(l["price"])
	return t


func has_changes() -> bool:
	return not lines().is_empty()


## Pays (once) and fits the parts to the truck, then saves the game. Nothing at all changes
## unless the result is OK.
func confirm() -> Result:
	if closed:
		last_result = Result.ALREADY_CLOSED
		return last_result
	var ls := lines()
	if ls.is_empty():
		last_result = Result.NO_CHANGES
		return last_result
	if TruckCatalog.incompatibility(preview.slots) != "":
		last_result = Result.INCOMPATIBLE
		return last_result
	var t := total()
	if not _state.economy.can_afford(t):
		last_result = Result.INSUFFICIENT_FUNDS
		return last_result
	if t > 0 and not _state.economy.charge(t, "workshop: " + ", ".join(ls.map(func(l: Dictionary) -> String: return str(l["item"]))), id):
		last_result = Result.CHARGE_FAILED
		return last_result
	for l: Dictionary in ls:
		if str(l["item"]) != "":
			_state.ownership.add(TruckCatalog.get_item(str(l["item"])), str(l["variant"]))
	_state.setup = preview.copy()
	closed = true
	last_result = Result.OK
	_state.on_purchase(self)
	return last_result


## Leaves the workshop without buying: nothing is charged, the truck stays as it was.
func cancel() -> void:
	closed = true
	preview = _state.setup.copy()
