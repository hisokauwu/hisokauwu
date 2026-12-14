## The player's game: money (Economy), bought parts (Ownership), the truck's fitted parts
## (TruckSetup) and where the truck is, kept in a SaveGame.
## Saved: when the game is closed or sent to the background (Android), after every purchase and
## every 2 minutes. 50 000 only when no save exists at all (a brand-new game); a save that is
## loaded - also after a game update - keeps its balance.
## Phase B: the fitted parts are stored only; nothing applies them to the truck yet.
class_name GameState
extends Node

signal saved(reason: String)

const AUTOSAVE_SECONDS := 120.0
const MIN_WHEELS_ON_GROUND := 3 ## a truck in the air (jump, fall) does not overwrite the position

var save: SaveGame
var economy := Economy.new()
var ownership := Ownership.new()
var setup := TruckSetup.new()
var truck: Node3D ## the driving truck (position)
var scene_id := "" ## where the position belongs ("world_drive")
## Saved position: {"scene", "transform"}; {} = none (start at the map's start).
var position := {}
var setup_fixes := PackedStringArray() ## parts of a damaged / edited save replaced by stock
var is_new_game := false
var autosave_seconds := AUTOSAVE_SECONDS
var save_count := 0
var _since_save := 0.0
var _since_capture := 0.0
var _started := false


const ES := {
	"The saved game is damaged: it is kept as it is and this session is not saved":
		"La partida guardada está dañada: se conserva tal cual y esta sesión no se guarda",
}
static var _texts_added := false


## Spanish of the messages above (the world's other scripts register theirs the same way).
static func register_texts() -> void:
	if _texts_added:
		return
	var tr := Translation.new()
	tr.locale = "es_419"
	for k in ES:
		tr.add_message(k, ES[k])
	TranslationServer.add_translation(tr)
	_texts_added = true


func _init(save_path := SaveGame.DEFAULT_PATH) -> void:
	register_texts()
	save = SaveGame.new(save_path)
	name = "GameState"
	process_mode = Node.PROCESS_MODE_ALWAYS # the 2-minute save counts also while the menu is open


## Loads the save (or makes a new game) and writes it at once when it is new or recovered.
func start(p_truck: Node3D = null, p_scene := "") -> SaveGame.Status:
	truck = p_truck
	scene_id = p_scene
	var data := save.load_game()
	if save.status == SaveGame.Status.NEW:
		_new_game()
	elif save.status == SaveGame.Status.DAMAGED:
		# never reset: play this session with the stock truck and 0 shown nowhere as progress;
		# nothing is written, the damaged files stay as they are
		economy = Economy.new()
		ownership = Ownership.new()
		setup = TruckSetup.new()
		position = {}
	else:
		if not _apply(data):
			# readable and verified, but not usable by this version: treated as damaged
			save.status = SaveGame.Status.DAMAGED
			save.read_only = true
	_started = true
	if save.status in [SaveGame.Status.NEW, SaveGame.Status.RECOVERED_BACKUP, SaveGame.Status.RECOVERED_TEMP] or not setup_fixes.is_empty():
		save_now("start")
	return save.status


func _new_game() -> void:
	is_new_game = true
	economy = Economy.new()
	economy.balance = Economy.STARTING_BALANCE
	ownership = Ownership.new()
	setup = TruckSetup.new()
	position = {}


func _apply(data: Dictionary) -> bool:
	var e := Economy.new()
	if not e.from_dict(data.get("economy", {})):
		return false
	var o := Ownership.new()
	if not o.from_array((data.get("ownership", {}) as Dictionary).get("items", [])):
		return false
	economy = e
	ownership = o
	setup = TruckSetup.new()
	setup_fixes = setup.from_dict((data.get("truck", {}) as Dictionary).get("setup", {}), ownership)
	var pos: Dictionary = data.get("position", {})
	position = {}
	if pos.has("scene") and typeof(pos.get("transform")) == TYPE_TRANSFORM3D:
		var xf: Transform3D = pos["transform"]
		if xf.origin.is_finite() and xf.basis.is_finite():
			position = {"scene": str(pos["scene"]), "transform": xf}
	return true


func new_order() -> PurchaseOrder:
	return PurchaseOrder.new(self)


## Called by PurchaseOrder after a confirmed purchase.
func on_purchase(_order: PurchaseOrder) -> void:
	save_now("purchase")


## Saved transform for `scene` (or null).
func saved_transform(scene: String) -> Variant:
	if position.get("scene", "") == scene:
		return position["transform"]
	return null


func can_write() -> bool:
	return not save.read_only


func save_now(reason: String) -> bool:
	_capture_position()
	var data := {
		"economy": economy.to_dict(),
		"ownership": {"items": ownership.to_array()},
		"truck": {"setup": setup.to_dict()},
		"position": position.duplicate() if not position.is_empty() else {"scene": ""},
	}
	_since_save = 0.0
	var ok := save.write_game(data)
	if ok:
		save_count += 1
		saved.emit(reason)
	else:
		push_warning("GameState: not saved (%s): %s" % [reason, save.last_error])
	return ok


## The truck's place now, if it stands (at least 3 wheels on the ground) - else the last good one.
func _capture_position() -> void:
	if truck == null or not is_instance_valid(truck) or not truck.is_inside_tree() or scene_id == "":
		return
	var wheels: Variant = truck.get("wheels")
	if wheels is Array:
		var on := 0
		for w: Variant in wheels:
			if w != null and w.get("contact"):
				on += 1
		if on < MIN_WHEELS_ON_GROUND:
			return
	var xf := truck.global_transform
	if xf.origin.is_finite():
		position = {"scene": scene_id, "transform": xf}


func _process(delta: float) -> void:
	tick(delta)


## The 2-minute save (separate from _process so the tests can drive the clock).
func tick(delta: float) -> void:
	if not _started:
		return
	_since_save += delta
	# the place is noted every second: on exit the truck may already have left the tree
	_since_capture += delta
	if _since_capture >= 1.0:
		_since_capture = 0.0
		_capture_position()
	if _since_save >= autosave_seconds:
		save_now("autosave")


func _notification(what: int) -> void:
	if not _started:
		return
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED:
			save_now("exit" if what == NOTIFICATION_WM_CLOSE_REQUEST else "background")
		NOTIFICATION_EXIT_TREE:
			save_now("exit")
			_started = false
