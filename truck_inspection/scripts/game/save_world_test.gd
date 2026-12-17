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
		# phase D: the looks on the driving truck and the money on screen at once
		var hud := wd.get("money_hud") as MoneyHud
		# process_frame fires before the nodes' _process: wait a few frames for the HUD refresh
		for _f in 3:
			await get_tree().process_frame
		check("phase D: HUD shows 48 400 after the purchase", hud != null and hud.label.text == MoneyHud.money(48400), hud.label.text if hud else "no HUD")
		check("phase D: the driving truck shows the red cab and one beacon (Mercedes: no roof mount, the beacon is kept in the save only)", _cab_color(truck) == Color("#c01010")
			and TruckAccessories.fitted(truck.model.root) == _beacons(truck), str(TruckAccessories.fitted(truck.model.root)))
		# phase C: a stronger engine and the 16-speed, fitted to the driving truck at once
		check("phase C: the stock truck drives with the stock engine and gearbox", truck.config.torque_nm == VehicleConfig.new().torque_nm and truck.drivetrain.gear_count() == 12)
		order = gs.new_order()
		order.select("gearbox", "gb_16_overdrive")
		order.select("engine", "eng_l6_510")
		check("phase C: L6 510 + 16-speed bought (24 000)", order.total() == 24000 and order.confirm() == PurchaseOrder.Result.OK and gs.economy.balance == 24400,
			"%d left" % gs.economy.balance)
		check("phase C: the truck has them at once (2 500 N·m, 16 gears)", Array(truck.config.torque_nm).max() == 2500.0 and truck.drivetrain.gear_count() == 16)
		# the limiter through the world's pause menu, as the player does it: SPEED LIMITER…, −5 × 4
		var menu := (wd.get("driving") as Node).get("menu") as UiMenu
		menu.chosen.emit(LimiterMenu.ITEM)
		for i in 4:
			menu.chosen.emit("lim_down")
		check("phase C: limiter set to 100 km/h in the pause menu (page shown, truck limited, saved)",
			menu.visible and menu.item_button("lim_down") != null and truck.config.speed_limit_kmh == 100.0 and gs.limiter_kmh == 100.0,
			"%.0f km/h" % truck.config.speed_limit_kmh)
		(wd.get("driving") as Node).call("close_menu")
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
		check("phase C: engine and gearbox restored and driving (L6 510, 16 gears, 2 500 N·m)",
			gs.setup.item_id("engine") == "eng_l6_510" and gs.setup.item_id("gearbox") == "gb_16_overdrive"
			and Array(truck.config.torque_nm).max() == 2500.0 and truck.drivetrain.gear_count() == 16 and truck.config.retarder_torque == 0.0)
		check("phase D: the looks are back on the driving truck (red cab, one beacon; Mercedes: no beacon)", _cab_color(truck) == Color("#c01010")
			and TruckAccessories.fitted(truck.model.root) == _beacons(truck), str(TruckAccessories.fitted(truck.model.root)))
		var hud := wd.get("money_hud") as MoneyHud
		# process_frame fires before the nodes' _process: wait a few frames for the HUD refresh
		for _f in 3:
			await get_tree().process_frame
		check("phase D: HUD shows the saved balance after the restart", hud != null and hud.label.text == MoneyHud.money(int(e.get_value("expect", "balance", -1))),
			hud.label.text if hud else "no HUD")
		check("phase C: limiter restored at 100 km/h", gs.limiter_on and gs.limiter_kmh == 100.0 and truck.config.speed_limit_kmh == 100.0)
		var xf: Transform3D = e.get_value("expect", "transform", Transform3D())
		var d := Vector2(truck.global_position.x - xf.origin.x, truck.global_position.z - xf.origin.z).length()
		check("truck back at its saved place (< 2 m)", d < 2.0, "%.2f m" % d)
		check("truck standing on the ground", truck.wheels.filter(func(w: TruckWheel) -> bool: return w.contact).size() >= 3)
		var fwd_now := Vector2(truck.global_basis.z.x, truck.global_basis.z.z).normalized()
		var fwd_then := Vector2(xf.basis.z.x, xf.basis.z.z).normalized()
		check("same heading (< 5°)", fwd_now.dot(fwd_then) > cos(deg_to_rad(5.0)), "%.1f°" % rad_to_deg(acos(clampf(fwd_now.dot(fwd_then), -1, 1))))
		# and it drives: D, full throttle for 6 s on the road it stands on (the test drives the inputs)
		((wd.get("driving") as Node).get("input") as Node).set_physics_process(false)
		truck.handbrake = false
		truck.drivetrain.start_engine(true)
		truck.drivetrain.set_selector("D", 0.0)
		truck.throttle_input = 1.0
		for i in 6 * Engine.physics_ticks_per_second:
			await get_tree().physics_frame
		truck.throttle_input = 0.0
		check("phase C: the restored truck pulls away in D (16-speed)", truck.speed_kmh() > 15.0 and truck.drivetrain.gear >= 2,
			"%.1f km/h in gear %d" % [truck.speed_kmh(), truck.drivetrain.gear])
		_finish()


## The accessories the driving truck should show: the Mercedes has no accessory mounts (TruckLooks).
func _beacons(truck: TruckVehicle) -> Array:
	return [] if TruckLooks._is_mercedes(truck.model) else ["acc_beacon"]


func _cab_color(truck: TruckVehicle) -> Variant:
	var cab := TruckLooks.MB_PAINT if TruckLooks._is_mercedes(truck.model) else "Exterior_28"
	var mi := truck.model.root.find_child(cab, true, false) as MeshInstance3D
	var m := mi.get_surface_override_material(0) if mi else null
	return (m as ShaderMaterial).get_shader_parameter("paint_color") if m is ShaderMaterial else null


func _finish() -> void:
	print("SAVETEST: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	get_tree().quit(0 if fails == 0 else 1)
