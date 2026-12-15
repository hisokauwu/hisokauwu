## Automated tests of the economy, ownership, purchases and the save file (phase B).
## Headless, a few seconds, writes only under user://savetest_unit/ (never the player's save):
##   godot --headless --path truck_inspection --script res://scripts/game/game_save_test.gd
## Prints "SAVEUNIT: OK|FAIL ..." per check and "SAVEUNIT: PASS|FAIL (n checks, m failed)".
extends SceneTree

const DIR := "user://savetest_unit"
var fails := 0
var checks := 0


func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		fails += 1
	print("SAVEUNIT: %s %s%s" % ["OK  " if ok else "FAIL", label, ("  [%s]" % detail) if detail != "" else ""])


func _initialize() -> void:
	_run.call_deferred()


func _path(n: String) -> String:
	return DIR.path_join(n + ".cfg")


func _clean() -> void:
	var abs := ProjectSettings.globalize_path(DIR)
	if DirAccess.dir_exists_absolute(abs):
		for f in DirAccess.get_files_at(abs):
			DirAccess.remove_absolute(abs.path_join(f))
	DirAccess.make_dir_recursive_absolute(abs)


## A started GameState in the tree, as the game uses it.
func _state(n: String) -> GameState:
	var gs := GameState.new(_path(n))
	root.add_child(gs)
	gs.start()
	return gs


func _drop(gs: GameState) -> void:
	root.remove_child(gs) # exit -> saved, like closing the game
	gs.free()


func _bytes(p: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(p) if FileAccess.file_exists(p) else PackedByteArray()


func _run() -> void:
	_clean()
	_test_catalog()
	_test_new_game()
	_test_purchases()
	_test_colours_and_owned()
	_test_restart()
	_test_autosave_and_exit()
	_test_position()
	_test_damaged()
	_test_compat_and_versions()
	_test_powertrain_and_limiter()
	print("SAVEUNIT: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	quit(0 if fails == 0 else 1)


func _test_catalog() -> void:
	var ids := {}
	var free_bad := []
	var brands := []
	for it in TruckCatalog.items():
		ids[it.id] = true
		if (it.price <= 0) != it.stock:
			free_bad.append(it.id)
		for b in ["scania", "allison", "volvo", "mercedes", "man ", "daf", "iveco", "renault", "g281", "g330", "g280", "4500"]:
			if it.display_name.to_lower().contains(b):
				brands.append(it.display_name)
	check("catalogue: unique ids", ids.size() == TruckCatalog.items().size())
	check("catalogue: every part that is sold has a price (only stock parts are free)", free_bad.is_empty(), str(free_bad))
	check("catalogue: generic names only (no brands or model codes)", brands.is_empty(), str(brands))
	check("catalogue: only the existing chassis and cab", TruckCatalog.in_category("chassis").size() == 1 and TruckCatalog.in_category("cabin").size() == 1)
	var engines := TruckCatalog.for_slot("engine")
	check("catalogue: 10 engines, 4 gearboxes", engines.size() == 10 and TruckCatalog.for_slot("gearbox").size() == 4)
	# 50 000 allows the biggest single upgrade (V8 770 + 16-speed + retarder = 48 500)
	var big := TruckCatalog.get_item("eng_v8_770").price + TruckCatalog.get_item("gb_16_overdrive").price + TruckCatalog.get_item("retarder").price
	check("prices: the biggest upgrade fits in 50 000", big <= Economy.STARTING_BALANCE, str(big))
	var stock := TruckCatalog.stock_setup()
	check("stock truck: stock engine, gearbox, chassis, cab", stock["engine"][0] == "eng_l6_450" and stock["gearbox"][0] == "gb_12_direct" and stock["chassis"][0] == "chassis_4x2" and stock["cabin"][0] == "cabin_high")
	check("stock truck: compatible", TruckCatalog.incompatibility(stock) == "")


func _test_new_game() -> void:
	var gs := _state("new")
	check("new game: status NEW", gs.save.status == SaveGame.Status.NEW)
	check("new game: exactly 50 000", gs.economy.balance == 50000, str(gs.economy.balance))
	check("new game: the save file is written at once", FileAccess.file_exists(_path("new")))
	check("new game: no temporary file left", not FileAccess.file_exists(_path("new") + ".tmp"))
	_drop(gs)


func _test_purchases() -> void:
	var gs := _state("buy")
	# cancel: nothing charged, nothing changed
	var o := gs.new_order()
	check("preview: select L6 510", o.select("engine", "eng_l6_510") == "")
	check("preview: the price shows", o.total() == 12000, str(o.total()))
	check("preview: the truck itself is unchanged", gs.setup.item_id("engine") == "eng_l6_450")
	o.cancel()
	check("cancel: no money taken", gs.economy.balance == 50000)
	check("cancel: the truck as before", gs.setup.item_id("engine") == "eng_l6_450")
	check("cancel: not owned", not gs.ownership.owns(TruckCatalog.get_item("eng_l6_510")))
	check("cancelled order cannot be confirmed afterwards", o.confirm() == PurchaseOrder.Result.ALREADY_CLOSED and gs.economy.balance == 50000)
	# confirm: charged once, fitted, owned, saved
	var w0 := gs.save.writes
	o = gs.new_order()
	o.select("engine", "eng_l6_510")
	o.select("gearbox", "gb_12_overdrive")
	check("two parts: total 20 000", o.total() == 20000, str(o.total()))
	check("confirm: OK", o.confirm() == PurchaseOrder.Result.OK)
	check("confirm: exactly the total taken (30 000 left)", gs.economy.balance == 30000, str(gs.economy.balance))
	check("confirm: fitted", gs.setup.item_id("engine") == "eng_l6_510" and gs.setup.item_id("gearbox") == "gb_12_overdrive")
	check("confirm: owned", gs.ownership.owns(TruckCatalog.get_item("eng_l6_510")) and gs.ownership.owns(TruckCatalog.get_item("gb_12_overdrive")))
	check("confirm: saved after the purchase", gs.save.writes == w0 + 1)
	check("confirm twice: no second charge", o.confirm() == PurchaseOrder.Result.ALREADY_CLOSED and gs.economy.balance == 30000)
	check("the same operation id cannot be charged again", not gs.economy.charge(100, "repeat", o.id) and gs.economy.balance == 30000)
	# owned parts are free when fitted again
	o = gs.new_order()
	o.select("engine", "eng_l6_450")
	check("back to the stock engine: free", o.total() == 0)
	check("free change: confirm OK, balance unchanged", o.confirm() == PurchaseOrder.Result.OK and gs.economy.balance == 30000)
	o = gs.new_order()
	o.select("engine", "eng_l6_510")
	check("refit a bought engine: free (never charged twice)", o.total() == 0 and o.lines().size() == 1 and o.lines()[0]["owned"])
	check("refit: confirm OK, balance unchanged", o.confirm() == PurchaseOrder.Result.OK and gs.economy.balance == 30000)
	# nothing changed
	o = gs.new_order()
	check("no change: NO_CHANGES, nothing taken", o.confirm() == PurchaseOrder.Result.NO_CHANGES and gs.economy.balance == 30000)
	# not enough money: nothing at all changes
	o = gs.new_order()
	o.select("gearbox", "gb_16_overdrive")
	o.select("engine", "eng_v8_770")
	o.select("retarder", "retarder")
	var before := gs.setup.copy()
	var wb := gs.save.writes
	check("too expensive: total 48 500", o.total() == 48500, str(o.total()))
	check("too expensive: INSUFFICIENT_FUNDS", o.confirm() == PurchaseOrder.Result.INSUFFICIENT_FUNDS)
	check("too expensive: no money taken", gs.economy.balance == 30000)
	check("too expensive: truck unchanged, nothing bought, not saved", gs.setup.same_as(before) and not gs.ownership.owns(TruckCatalog.get_item("eng_v8_770")) and gs.save.writes == wb)
	# invalid amounts
	check("economy: refuses negative / zero / unaffordable charges", not gs.economy.charge(-5, "x", "neg") and not gs.economy.charge(0, "x", "zero") and not gs.economy.charge(999999, "x", "big") and gs.economy.balance == 30000)
	_drop(gs)


func _test_colours_and_owned() -> void:
	var gs := _state("paint")
	var o := gs.new_order()
	check("paint: any colour accepted", o.select("paint_cab", "paint_cab", "#C01010") == "")
	check("paint: a non-colour refused", o.select("paint_cab", "paint_cab", "pink") == "bad_variant")
	check("paint: 1 200", o.total() == 1200)
	o.confirm()
	o = gs.new_order()
	o.select("paint_cab", "paint_cab", "#1030c0")
	check("paint: another colour is a new paint job (1 200)", o.total() == 1200)
	o.confirm()
	o = gs.new_order()
	o.select("paint_cab", "paint_cab", "#c01010")
	check("paint: a colour already paid is free", o.total() == 0)
	o.confirm()
	o = gs.new_order()
	o.select("paint_cab", "paint_cab", "original")
	check("paint: the original colours are always free", o.total() == 0)
	o.cancel()
	check("paint: 2 400 spent in all", gs.economy.balance == 47600, str(gs.economy.balance))
	# an accessory: fit, take off (free), refit (free)
	o = gs.new_order()
	o.select("roof_front", "acc_light_bar")
	o.confirm()
	o = gs.new_order()
	check("accessory: taking it off is allowed and free", o.select("roof_front", "") == "" and o.total() == 0)
	o.confirm()
	o = gs.new_order()
	o.select("roof_front", "acc_light_bar")
	check("accessory: refitting a bought one is free", o.total() == 0)
	o.confirm()
	check("accessory: one item per slot (no duplicates)", gs.setup.item_id("roof_front") == "acc_light_bar")
	check("a required slot cannot be emptied", gs.new_order().select("engine", "") == "slot_needs_an_item")
	check("wrong slot refused", gs.new_order().select("roof_front", "acc_beacon") == "wrong_slot")
	_drop(gs)


func _test_restart() -> void:
	# a game with purchases, closed and opened again ("restart" and "game update")
	var gs := _state("restart")
	var o := gs.new_order()
	o.select("engine", "eng_l6_475")
	o.select("roof_beacon", "acc_beacon")
	o.confirm()
	var bal := gs.economy.balance
	_drop(gs)
	var gs2 := _state("restart")
	check("restart: status LOADED, not a new game", gs2.save.status == SaveGame.Status.LOADED and not gs2.is_new_game)
	check("restart: balance kept (not reset to 50 000)", gs2.economy.balance == bal and bal == 42600, "%d" % gs2.economy.balance)
	check("restart: bought parts kept", gs2.ownership.owns(TruckCatalog.get_item("eng_l6_475")) and gs2.ownership.owns(TruckCatalog.get_item("acc_beacon")))
	check("restart: fitted setup kept", gs2.setup.item_id("engine") == "eng_l6_475" and gs2.setup.item_id("roof_beacon") == "acc_beacon")
	check("restart: ledger kept (old operation ids still refused)", gs2.economy.ledger.size() == 1 and gs2.economy.was_charged(str(gs2.economy.ledger[0]["id"])))
	_drop(gs2)
	# a balance that is not 50 000 and not a round number survives as it is
	var gs3 := _state("odd")
	gs3.economy.balance = 1234
	gs3.save_now("test")
	_drop(gs3)
	var gs4 := _state("odd")
	check("loading never resets the balance (1 234 stays 1 234)", gs4.economy.balance == 1234, str(gs4.economy.balance))
	_drop(gs4)


func _test_autosave_and_exit() -> void:
	var gs := _state("auto")
	var w := gs.save.writes
	gs.tick(119.0)
	check("autosave: not before 2 minutes", gs.save.writes == w)
	gs.tick(1.5)
	check("autosave: at 2 minutes", gs.save.writes == w + 1)
	gs.tick(60.0)
	check("autosave: the clock starts again after a save", gs.save.writes == w + 1)
	gs.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check("saved when Android sends the game to the background", gs.save.writes == w + 2)
	var before := gs.save.writes
	gs.economy.balance = 777 # changed just before closing
	var p := gs.save.path
	root.remove_child(gs)
	check("saved on exit", gs.save.writes == before + 1)
	gs.free()
	var cfg := ConfigFile.new()
	cfg.load(p)
	check("exit save holds the latest balance", int(cfg.get_value("economy", "balance", -1)) == 777)


func _test_position() -> void:
	var truck := Node3D.new()
	root.add_child(truck)
	truck.global_transform = Transform3D(Basis(Vector3.UP, 0.7), Vector3(120.5, 33.25, -480.0))
	var gs := GameState.new(_path("pos"))
	root.add_child(gs)
	gs.start(truck, "world_drive")
	gs.save_now("test")
	_drop(gs)
	var gs2 := GameState.new(_path("pos"))
	root.add_child(gs2)
	gs2.start(null, "world_drive")
	var xf: Variant = gs2.saved_transform("world_drive")
	check("position: saved and loaded", xf is Transform3D and (xf as Transform3D).origin.distance_to(Vector3(120.5, 33.25, -480.0)) < 0.001)
	check("position: heading kept", xf is Transform3D and (xf as Transform3D).basis.z.distance_to(Basis(Vector3.UP, 0.7).z) < 0.001)
	check("position: only for its own scene", gs2.saved_transform("driving") == null)
	_drop(gs2)
	truck.free()


func _test_damaged() -> void:
	# main file damaged, good backup -> the backup is used
	var gs := _state("dmg")
	var o := gs.new_order()
	o.select("engine", "eng_l6_420")
	o.confirm() # 46 000, saved (backup = the new game)
	gs.save_now("again") # backup = 46 000 too
	_drop(gs)
	var f := FileAccess.open(_path("dmg"), FileAccess.WRITE)
	f.store_string("[economy\nbalance=garbage")
	f.close()
	var gs2 := _state("dmg")
	check("damaged file: the backup is used", gs2.save.status == SaveGame.Status.RECOVERED_BACKUP, "status %d" % gs2.save.status)
	check("damaged file: the balance of the backup (46 000)", gs2.economy.balance == 46000, str(gs2.economy.balance))
	check("damaged file: repaired at once", SaveGame.new(_path("dmg")).load_game() != {} )
	_drop(gs2)
	# hand-edited balance -> the checksum does not match -> backup
	var cfg := ConfigFile.new()
	cfg.load(_path("dmg"))
	cfg.set_value("economy", "balance", 9999999)
	cfg.save(_path("dmg"))
	var gs3 := _state("dmg")
	check("edited balance: not trusted (checksum), backup used", gs3.save.status == SaveGame.Status.RECOVERED_BACKUP and gs3.economy.balance == 46000, "status %d, %d" % [gs3.save.status, gs3.economy.balance])
	_drop(gs3)
	# every file damaged -> NOT reset, nothing written, files untouched
	for p in [_path("dmg"), _path("dmg") + ".bak"]:
		var g := FileAccess.open(p, FileAccess.WRITE)
		g.store_string("not a save")
		g.close()
	var b_main := _bytes(_path("dmg"))
	var b_bak := _bytes(_path("dmg") + ".bak")
	var gs4 := _state("dmg")
	check("all damaged: status DAMAGED, read-only", gs4.save.status == SaveGame.Status.DAMAGED and not gs4.can_write())
	check("all damaged: no new 50 000 save written over them", not gs4.save_now("try"))
	_drop(gs4)
	check("all damaged: the files are left exactly as they were", _bytes(_path("dmg")) == b_main and _bytes(_path("dmg") + ".bak") == b_bak)
	# main file missing, backup present (crash between two steps) -> backup
	var gs5 := _state("miss")
	gs5.economy.balance = 31000
	gs5.save_now("a")
	gs5.save_now("b")
	_drop(gs5)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_path("miss")))
	var gs6 := _state("miss")
	check("main file missing: the backup is used, not a new game", gs6.save.status == SaveGame.Status.RECOVERED_BACKUP and gs6.economy.balance == 31000 and not gs6.is_new_game, "status %d, %d" % [gs6.save.status, gs6.economy.balance])
	_drop(gs6)
	# only a finished temporary file left -> it is used
	var gs7 := _state("tmp")
	gs7.economy.balance = 22000
	gs7.save_now("a")
	_drop(gs7)
	var abs := ProjectSettings.globalize_path(_path("tmp"))
	DirAccess.rename_absolute(abs, abs + ".tmp")
	DirAccess.remove_absolute(abs + ".bak")
	var gs8 := _state("tmp")
	check("only the temporary file left: it is used", gs8.save.status == SaveGame.Status.RECOVERED_TEMP and gs8.economy.balance == 22000, "status %d, %d" % [gs8.save.status, gs8.economy.balance])
	_drop(gs8)
	# write order: the previous good file becomes the backup
	var gs9 := _state("order")
	gs9.economy.balance = 40000
	gs9.save_now("one")
	gs9.economy.balance = 39000
	gs9.save_now("two")
	var c1 := ConfigFile.new()
	c1.load(_path("order") + ".bak")
	check("backup holds the previous save", int(c1.get_value("economy", "balance", -1)) == 40000)
	_drop(gs9)


func _test_compat_and_versions() -> void:
	var gs := _state("compat")
	var o := gs.new_order()
	check("V8 770 on the stock gearbox (2 800 N·m): refused", o.select("engine", "eng_v8_770") == "engine_torque_exceeds_gearbox")
	check("V8 770 after the 16-speed: accepted", o.select("gearbox", "gb_16_overdrive") == "" and o.select("engine", "eng_v8_770") == "")
	check("back to the stock gearbox with the V8 770 fitted: refused", o.select("gearbox", "gb_12_direct") == "engine_torque_exceeds_gearbox")
	o.select("engine", "eng_l6_450")
	o.select("gearbox", "gb_12_direct")
	check("extra retarder on the 12-speed direct (built in): refused", o.select("retarder", "retarder") == "retarder_already_built_in")
	o.cancel()
	# a hand-made save with a part that was never bought -> stock part fitted again
	gs.setup.slots["engine"] = ["eng_v8_625", ""] # not owned (and needs the other gearbox)
	gs.setup.slots["bull_bar"] = ["acc_bull_bar", ""] # not owned
	gs.setup.unknown["future_slot"] = ["thing", "x"]
	gs.save_now("edited")
	var bal := gs.economy.balance
	_drop(gs)
	var gs2 := _state("compat")
	check("parts that were never bought: stock part fitted instead", gs2.setup.item_id("engine") == "eng_l6_450" and gs2.setup.item_id("bull_bar") == "", str(gs2.setup_fixes))
	check("fixed setup: balance untouched", gs2.economy.balance == bal)
	check("unknown slots of a newer version are kept", gs2.setup.unknown.has("future_slot"))
	_drop(gs2)
	# a save from a NEWER version with extra sections: read, extras kept on writing
	var gs3 := _state("future")
	gs3.economy.balance = 12345
	gs3.save_now("a")
	_drop(gs3)
	var cfg := ConfigFile.new()
	cfg.load(_path("future"))
	cfg.set_value("meta", "version", 7)
	cfg.set_value("cargo", "jobs_done", 3)
	cfg.set_value("economy", "future_key", "kept")
	cfg.set_value("meta", "checksum", SaveGame._checksum(cfg))
	cfg.save(_path("future"))
	var gs4 := _state("future")
	check("newer version: loaded, balance kept", gs4.save.status == SaveGame.Status.LOADED and gs4.economy.balance == 12345, "status %d" % gs4.save.status)
	gs4.save_now("b")
	_drop(gs4)
	var c2 := ConfigFile.new()
	c2.load(_path("future"))
	check("newer version: unknown sections and keys written back", int(c2.get_value("cargo", "jobs_done", 0)) == 3 and str(c2.get_value("economy", "future_key", "")) == "kept")
	check("newer version: version number not lowered", int(c2.get_value("meta", "version", 0)) == 7)


## Phase C: a stand-in for the driving truck (GameState only reads its config and drivetrain).
class FakeTruck:
	extends Node3D
	var config := VehicleConfig.new()
	var drivetrain: TruckDrivetrain

	func _init() -> void:
		drivetrain = TruckDrivetrain.new(config)


func _peak_nm(c: VehicleConfig) -> float:
	var m := 0.0
	for v in c.torque_nm:
		m = maxf(m, v)
	return m


## Phase C: engine and gearbox bought, fitted, re-fitted free, applied to the truck, saved and
## loaded again; the speed limiter setting saved and loaded.
func _test_powertrain_and_limiter() -> void:
	var gs := _state("power")
	var tr := FakeTruck.new()
	gs.attach_truck(tr)
	check("phase C: a new game has the limiter on at 120 km/h", gs.limiter_on and gs.limiter_kmh == 120.0 and tr.config.speed_limit_kmh == 120.0)
	check("phase C: the stock truck gets the stock engine and gearbox (= the driving defaults)",
		tr.config.torque_nm == VehicleConfig.new().torque_nm and tr.config.gear_ratios.size() == 12 and tr.config.retarder_torque == 2500.0)
	# buy V8 770 + 16-speed: charged once, applied to the truck at once
	var o := gs.new_order()
	o.select("gearbox", "gb_16_overdrive")
	o.select("engine", "eng_v8_770")
	check("phase C: V8 770 + 16-speed costs 45 000", o.total() == 45000, str(o.total()))
	var w0 := gs.save.writes
	check("phase C: purchase confirmed", o.confirm() == PurchaseOrder.Result.OK)
	check("phase C: charged exactly once (5 000 left), saved", gs.economy.balance == 5000 and gs.save.writes == w0 + 1, str(gs.economy.balance))
	check("phase C: the truck has the V8 (3 700 N·m, governor 2 050) and 16 gears at once, no retarder",
		_peak_nm(tr.config) == 3700.0 and tr.config.max_rpm == 2050.0 and tr.config.gear_ratios.size() == 16 and tr.config.retarder_torque == 0.0,
		"%.0f N·m, %d gears" % [_peak_nm(tr.config), tr.config.gear_ratios.size()])
	check("phase C: charging the same order again is refused", o.confirm() == PurchaseOrder.Result.ALREADY_CLOSED and gs.economy.balance == 5000)
	# fitting owned parts again: free
	o = gs.new_order()
	o.select("engine", "eng_l6_450")
	o.select("gearbox", "gb_12_direct")
	check("phase C: back to the stock engine and gearbox: free, applied", o.total() == 0 and o.confirm() == PurchaseOrder.Result.OK
		and gs.economy.balance == 5000 and _peak_nm(tr.config) == 2200.0 and tr.config.gear_ratios.size() == 12)
	o = gs.new_order()
	o.select("gearbox", "gb_16_overdrive")
	o.select("engine", "eng_v8_770")
	check("phase C: the V8 and the 16-speed again: owned, free, applied", o.total() == 0 and o.confirm() == PurchaseOrder.Result.OK
		and gs.economy.balance == 5000 and _peak_nm(tr.config) == 3700.0)
	# not owned and not affordable: refused, truck unchanged
	o = gs.new_order()
	o.select("retarder", "retarder")
	o.select("engine", "eng_v8_750")
	check("phase C: unaffordable parts are not fitted", o.confirm() == PurchaseOrder.Result.INSUFFICIENT_FUNDS and _peak_nm(tr.config) == 3700.0 and gs.economy.balance == 5000)
	# gearbox too weak for the engine: refused by the order, truck unchanged
	o = gs.new_order()
	o.select("gearbox", "gb_12_direct")
	check("phase C: a gearbox too weak for the fitted V8 cannot be chosen", o.select("gearbox", "gb_12_direct") != "" or o.confirm() == PurchaseOrder.Result.INCOMPATIBLE)
	check("phase C: ... and the truck keeps the 16-speed", tr.config.gear_ratios.size() == 16)
	# limiter: off, then 95; saved each time
	var w1 := gs.save.writes
	gs.set_limiter(false, gs.limiter_kmh)
	check("phase C: limiter off: no speed limit in the truck, saved", is_inf(tr.config.speed_limit_kmh) and gs.save.writes == w1 + 1)
	gs.set_limiter(true, 95.0)
	check("phase C: limiter on at 95", tr.config.speed_limit_kmh == 95.0 and gs.limiter_on)
	gs.set_limiter(true, 1000.0)
	check("phase C: limiter values are kept within 40-180 km/h", gs.limiter_kmh == 180.0)
	gs.set_limiter(true, 95.0)
	_drop(gs)
	tr.free()
	# closed and opened again: everything back, also in the truck
	var gs2 := _state("power")
	var tr2 := FakeTruck.new()
	gs2.attach_truck(tr2)
	check("phase C: after a restart the V8 770 and the 16-speed are fitted and applied",
		gs2.setup.item_id("engine") == "eng_v8_770" and gs2.setup.item_id("gearbox") == "gb_16_overdrive" and _peak_nm(tr2.config) == 3700.0 and tr2.config.gear_ratios.size() == 16)
	check("phase C: after a restart the limiter is on at 95 and the balance is 5 000",
		gs2.limiter_on and gs2.limiter_kmh == 95.0 and tr2.config.speed_limit_kmh == 95.0 and gs2.economy.balance == 5000)
	gs2.set_limiter(false, 95.0)
	_drop(gs2)
	var gs3 := _state("power")
	check("phase C: limiter off is kept after a restart", not gs3.limiter_on)
	_drop(gs3)
	tr2.free()
	# a phase-B save (no settings section) and a save with nonsense in it: the defaults
	var cfg := ConfigFile.new()
	var gs4 := _state("old")
	_drop(gs4)
	cfg.load(_path("old"))
	cfg.erase_section("settings")
	cfg.set_value("meta", "checksum", SaveGame._checksum(cfg))
	cfg.save(_path("old"))
	var gs5 := _state("old")
	check("phase C: a phase-B save (no settings) loads with the limiter on at 120, balance kept",
		gs5.save.status == SaveGame.Status.LOADED and gs5.limiter_on and gs5.limiter_kmh == 120.0 and gs5.economy.balance == 50000)
	_drop(gs5)
	cfg.load(_path("old"))
	cfg.set_value("settings", "limiter_on", "maybe")
	cfg.set_value("settings", "limiter_kmh", "fast")
	cfg.set_value("meta", "checksum", SaveGame._checksum(cfg))
	cfg.save(_path("old"))
	var gs6 := _state("old")
	check("phase C: limiter values of the wrong type are ignored (on, 120)", gs6.limiter_on and gs6.limiter_kmh == 120.0)
	_drop(gs6)
