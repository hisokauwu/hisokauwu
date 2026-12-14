## Restart test of the saved game in the real world (two separate runs of the game):
##   1. -- --savetest=write --save-path=<dir>/savegame.cfg
##      new game (50 000), teleport, buy two parts, quit: the expectations go to <dir>/expect.cfg
##   2. -- --savetest=check --save-path=<dir>/savegame.cfg
##      the same save is loaded: money, parts, fitted setup and the truck's place are checked
## Prints "SAVETEST: OK|FAIL ..." and quits with 0 (all passed) or 1.
class_name SaveWorldTest
extends Node

var wd: Node
var fails := 0
var checks := 0


func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		fails += 1
	print("SAVETEST: %s %s  [%s]" % ["OK  " if ok else "FAIL", label, detail])


func run(p_wd: Node, mode: String) -> void:
	wd = p_wd
	var gs: GameState = wd.get("game_state")
	if gs == null:
		check("the game state exists", false)
		_finish()
		return
	var expect_path := gs.save.path.get_base_dir().path_join("expect.cfg")
	for i in 120:
		await get_tree().physics_frame
	var truck := wd.call("truck") as TruckVehicle
	if mode == "write":
		check("new save: status NEW and exactly 50 000", gs.save.status == SaveGame.Status.NEW and gs.economy.balance == 50000,
			"status %d, balance %d" % [gs.save.status, gs.economy.balance])
		await wd.teleport_to(Vector2(576.0, -12448.0)) # near Arosa
		for i in 180:
			await get_tree().physics_frame
		var order := gs.new_order()
		check("select cab paint", order.select("paint_cab", "paint_cab", "#c01010") == "")
		check("select beacon", order.select("roof_beacon", "acc_beacon") == "")
		check("total 1 600", order.total() == 1600, str(order.total()))
		var writes_before := gs.save.writes
		check("confirm OK", order.confirm() == PurchaseOrder.Result.OK)
		check("saved after the purchase", gs.save.writes == writes_before + 1)
		check("balance 48 400", gs.economy.balance == 48400, str(gs.economy.balance))
		for i in 70: # > 1 s: the position noted by the 1-second capture
			await get_tree().physics_frame
		var e := ConfigFile.new()
		e.set_value("expect", "balance", gs.economy.balance)
		e.set_value("expect", "transform", truck.global_transform)
		e.save(expect_path)
		_finish()
	else:
		var e := ConfigFile.new()
		check("expectations of the first run", e.load(expect_path) == OK)
		check("save loaded (not new): status LOADED", gs.save.status == SaveGame.Status.LOADED and not gs.is_new_game, "status %d" % gs.save.status)
		check("balance kept after the restart (not reset to 50 000)", gs.economy.balance == int(e.get_value("expect", "balance", -1)),
			"%d vs %d" % [gs.economy.balance, int(e.get_value("expect", "balance", -1))])
		check("bought parts still owned", gs.ownership.owns(TruckCatalog.get_item("paint_cab"), "#c01010") and gs.ownership.owns(TruckCatalog.get_item("acc_beacon")))
		check("fitted setup restored", gs.setup.item_id("roof_beacon") == "acc_beacon" and gs.setup.variant("paint_cab") == "#c01010")
		var xf: Transform3D = e.get_value("expect", "transform", Transform3D())
		var d := Vector2(truck.global_position.x - xf.origin.x, truck.global_position.z - xf.origin.z).length()
		check("truck back at its saved place (< 2 m)", d < 2.0, "%.2f m" % d)
		check("truck standing on the ground", truck.wheels.filter(func(w: TruckWheel) -> bool: return w.contact).size() >= 3)
		var fwd_now := Vector2(truck.global_basis.z.x, truck.global_basis.z.z).normalized()
		var fwd_then := Vector2(xf.basis.z.x, xf.basis.z.z).normalized()
		check("same heading (< 5°)", fwd_now.dot(fwd_then) > cos(deg_to_rad(5.0)), "%.1f°" % rad_to_deg(acos(clampf(fwd_now.dot(fwd_then), -1, 1))))
		_finish()


func _finish() -> void:
	print("SAVETEST: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	get_tree().quit(0 if fails == 0 else 1)
