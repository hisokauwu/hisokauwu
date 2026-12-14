## The player's money (normal economy only: no free mode, nothing unlocked for free).
## STARTING_BALANCE is given ONLY by GameState when a brand-new save is created; loading a save
## (also after a game update) restores its balance and never touches it otherwise.
## Ready for later systems (deliveries, fuel, repairs) through credit() / charge() with a reason,
## but nothing in the game pays money yet (no invented income).
class_name Economy
extends RefCounted

signal changed(balance: int)

const STARTING_BALANCE := 50000
const LEDGER_SIZE := 100 ## the last operations kept in the save (for checking, never shown)

var balance := 0
## [{"id", "amount" (+ credit / - charge), "reason", "time"}], newest last
var ledger: Array = []
var _charged_ids := {} ## operation ids already charged (no charge twice for the same order)


func can_afford(amount: int) -> bool:
	return amount >= 0 and amount <= balance


## Takes `amount` once for the operation `op_id`. False (nothing changes) when the amount is
## invalid, the money is not enough or this operation was already charged.
func charge(amount: int, reason: String, op_id: String) -> bool:
	if amount <= 0 or op_id == "" or _charged_ids.has(op_id) or not can_afford(amount):
		return false
	balance -= amount
	_record(op_id, -amount, reason)
	return true


## Money in (for future systems: delivery payments, refunds). Positive amounts only.
func credit(amount: int, reason: String, op_id: String) -> bool:
	if amount <= 0 or op_id == "" or _charged_ids.has(op_id):
		return false
	balance += amount
	_record(op_id, amount, reason)
	return true


func was_charged(op_id: String) -> bool:
	return _charged_ids.has(op_id)


func _record(op_id: String, amount: int, reason: String) -> void:
	_charged_ids[op_id] = true
	ledger.append({"id": op_id, "amount": amount, "reason": reason, "time": int(Time.get_unix_time_from_system())})
	while ledger.size() > LEDGER_SIZE:
		ledger.pop_front()
	changed.emit(balance)


func to_dict() -> Dictionary:
	return {"balance": balance, "ledger": ledger.duplicate(true)}


## From a save. Returns false when the data is not usable (the caller treats the save as damaged).
func from_dict(d: Dictionary) -> bool:
	var b: Variant = d.get("balance")
	if typeof(b) != TYPE_INT or int(b) < 0:
		return false
	balance = int(b)
	ledger = []
	_charged_ids = {}
	var l: Variant = d.get("ledger", [])
	if typeof(l) == TYPE_ARRAY:
		for e: Variant in l:
			if typeof(e) == TYPE_DICTIONARY and (e as Dictionary).has("id"):
				ledger.append(e)
				_charged_ids[str((e as Dictionary)["id"])] = true
	changed.emit(balance)
	return true
