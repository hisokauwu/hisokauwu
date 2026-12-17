## Phase D: the workshop and the money on screen in the real world scene, as the player uses them:
##   godot --path . res://scenes/world_drive.tscn -- --garagetest=<shots dir> --save-path=<abs>/savegame.cfg
## (a new save file: the game starts as a brand-new game with 50 000; the player's save is never
## touched). Prints "GARAGETEST: OK|FAIL ..." and quits with 0 (all passed) or 1.
class_name GarageTest
extends Node

var wd: Node
var gs: GameState
var driving: Node
var truck: TruckVehicle
var shots := ""
var fails := 0
var checks := 0
## The Mercedes (default truck) offers fewer looks than the Scania (TruckLooks.visual_slots): no
## livery, accessories, chassis paint, grille or visor. Its test uses looks it has instead (trim
## colour for the livery, window tint for the bull bar), so the money checks stay the same shape.
var mb := false


func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		fails += 1
	print("GARAGETEST: %s %s  [%s]" % ["OK  " if ok else "FAIL", label, detail])


func run(p_wd: Node, p_shots: String) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	wd = p_wd
	shots = p_shots
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	gs = wd.get("game_state")
	if gs == null:
		check("the game state exists", false)
		_finish()
		return
	driving = wd.get("driving")
	truck = wd.call("truck") as TruckVehicle
	mb = TruckLooks._is_mercedes(truck.model)
	print("GARAGETEST: model %s" % truck.model.model)
	I18n.set_language("es_419", false)
	for i in 90:
		await get_tree().physics_frame
	await test_money_hud()
	await test_open_and_categories()
	await test_prices()
	await test_compatibility()
	await test_preview_and_cancel()
	await test_insufficient_funds()
	await test_purchase_once()
	await test_owned_free()
	await test_back_navigation()
	await test_hud_after()
	_finish()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(n: String) -> void:
	if shots == "":
		return
	await _frames(3)
	get_viewport().get_texture().get_image().save_jpg(shots.path_join(n + ".jpg"), 0.88)


func _garage() -> GarageUi:
	return wd.get("garage") as GarageUi


func _open() -> GarageUi:
	# (phase E) in the game the workshop opens only from WorkshopBay's button, with the truck
	# parked in the hall (WorkshopTest drives it there); this test of the screen opens it directly
	wd.call("open_garage")
	await _frames(4)
	return _garage()


func _paint_param(mi: MeshInstance3D) -> Variant:
	var m := mi.get_surface_override_material(0) if mi else null
	return (m as ShaderMaterial).get_shader_parameter("paint_color") if m is ShaderMaterial else null


func _driving_mesh(n: String) -> MeshInstance3D:
	return truck.model.root.find_child(n, true, false) as MeshInstance3D


func _cab_mesh() -> String:
	return TruckLooks.MB_PAINT if mb else "Exterior_28"


## The second look of the test: the stripes livery (Scania) / the trim colour (Mercedes)
func _pick_second(g: GarageUi) -> String:
	return g.pick("int_trim", "int_trim", "#3b3e43") if mb else g.pick("skin", "skin_stripes", "white")


## The third: the bull bar (Scania) / dark windows (Mercedes); "" takes it off
func _pick_third(g: GarageUi, on := true) -> String:
	if mb:
		return g.pick("window_tint", "window_tint", "dark" if on else "original")
	return g.pick("bull_bar", "acc_bull_bar" if on else "")


## Whether the driving truck shows the third look
func _third_on_truck() -> bool:
	if not mb:
		return TruckAccessories.fitted(truck.model.root) == ["acc_bull_bar"]
	var w := _driving_mesh(TruckLooks.MB_WINDOWS[0])
	var m := w.get_surface_override_material(0) if w else null
	return m is BaseMaterial3D and m.has_meta(TruckLooks.META_GARAGE) and is_equal_approx((m as BaseMaterial3D).albedo_color.a, 0.86)


# 1-3: money on screen = the saved balance; a new game has exactly 50 000
func test_money_hud() -> void:
	var hud := wd.get("money_hud") as MoneyHud
	check("money HUD on screen", hud != null and hud.is_visible_in_tree())
	check("new game: exactly 50 000 (status NEW)", gs.save.status == SaveGame.Status.NEW and gs.is_new_game and gs.economy.balance == 50000,
		"balance %d" % gs.economy.balance)
	await _frames(2)
	check("HUD shows the Economy balance ($ 50 000)", hud.label.text == MoneyHud.money(gs.economy.balance) and hud.label.text == "$ 50 000", hud.label.text)
	var saved := ConfigFile.new()
	saved.load(gs.save.path)
	check("HUD matches the balance in the save file", int(saved.get_value("economy", "balance", -1)) == gs.economy.balance and hud.label.text == MoneyHud.money(int(saved.get_value("economy", "balance", -1))))
	# readable and clear of the driving controls (and of the clock above it)
	var r := hud.get_global_rect()
	var ctl := driving.get("controls") as DrivingControls
	var vp := get_viewport().get_visible_rect().size
	var hit := ""
	for id: String in ctl.layout.current:
		var e: Control = ctl.elements.get(id)
		if e and e.visible and ctl.layout.rect_for(id, vp).intersects(r):
			hit += id + " "
	check("HUD clear of every driving control", hit == "", hit if hit != "" else "rect %s" % r)
	var clock := (wd.get("hud") as WorldHud).info.get_global_rect()
	check("HUD under the clock, not over it", not clock.intersects(r), "%s / %s" % [clock, r])
	check("HUD text large enough for a phone (≥ 20 px at 1280×720)", hud.label.get_theme_font_size("font_size") >= 20)
	await _shot("01_conduccion_dinero")


# 4: every category opens and shows only catalogue items
func test_open_and_categories() -> void:
	var g := await _open()
	check("the workshop screen opens (game paused)", g != null and g.visible and get_tree().paused)
	var menu_items: Array = driving.get("extra_menu_items")
	check("the pause menu has no WORKSHOP item (phase E: only in the workshop hall)", not menu_items.any(func(it: Array) -> bool: return it[0] == GarageUi.ITEM), str(menu_items))
	check("the pause menu is hidden under the workshop", not (driving.get("menu") as UiMenu).visible)
	check("the world behind is not drawn while the workshop is open", get_viewport().disable_3d)
	await _shot("02_taller_motores")
	var n := 1
	for c in g.category_ids():
		g.select_category(c)
		await _frames(3)
		var items := g.items_of(c)
		var rows := 0
		var unknown := 0
		for row in g._list.get_children():
			if row.name.begins_with("Row_") and row.name != "Row_none":
				rows += 1
				if not TruckCatalog.has(str(row.name).trim_prefix("Row_")):
					unknown += 1
		check("category %s opens with its catalogue parts" % c, items.size() > 0 and rows == items.size() and unknown == 0,
			"%d items, %d rows" % [items.size(), rows])
		n += 1
		await _shot("%02d_taller_%s" % [n + 1, c])
	# only what the model can show: every visual slot offered is one TruckLooks really draws
	var bad := ""
	for c in g.category_ids():
		for it in g.items_of(c):
			if g._is_visual(it.slot) and it.slot not in g.visual_slots:
				bad += it.id + " "
	check("no look offered that the model cannot show", bad == "", bad)


# 5: the prices on screen are the catalogue's
func test_prices() -> void:
	var g := _garage()
	var wrong := ""
	var seen := 0
	for c in g.category_ids():
		g.select_category(c)
		await _frames(2)
		for it in g.items_of(c):
			var row := g._list.get_node_or_null("Row_" + it.id)
			var lbl := row.find_child("Price", true, false) as Label if row else null
			if lbl == null:
				wrong += it.id + "(no row) "
				continue
			seen += 1
			var want := GarageUi.t("Free") if it.stock else MoneyHud.money(it.price)
			if not lbl.text.contains(want) and not lbl.text.contains(GarageUi.t("INSTALLED")) and not lbl.text.contains(GarageUi.t("STOCK")):
				wrong += "%s(%s≠%s) " % [it.id, lbl.text, want]
	check("every row shows its catalogue price (%d rows)" % seen, wrong == "" and seen == TruckCatalog.items().size() - _hidden_count(g), wrong)
	var cat := TruckCatalog.get_item("eng_v8_770")
	check("catalogue prices unchanged (V8 770 = 33 000, bull bar = 2 500)", cat.price == 33000 and TruckCatalog.get_item("acc_bull_bar").price == 2500)


func _hidden_count(g: GarageUi) -> int:
	var shown := {}
	for c in g.category_ids():
		for it in g.items_of(c):
			shown[it.id] = true
	return TruckCatalog.items().size() - shown.size()


# 6: engine torque vs gearbox, retarder already in the gearbox
func test_compatibility() -> void:
	var g := _garage()
	g.select_category("engines")
	await _frames(2)
	var before := g.order.preview.item_id("engine")
	var why := g.pick("engine", "eng_v8_770")
	check("V8 770 (3 700 N·m) with the stock 12-speed (2 800) refused", why == "engine_torque_exceeds_gearbox" and g.order.preview.item_id("engine") == before, why)
	var row := g._list.get_node_or_null("Row_eng_v8_770")
	var warn := row.find_child("Warning", true, false) as Label if row else null
	var pick_b := row.find_child("Pick", true, false) as Button if row else null
	check("its row shows a clear warning and cannot be chosen", warn != null and warn.text.contains("2800") and pick_b != null and pick_b.disabled,
		warn.text if warn else "no warning")
	check("the message bar says why", g._msg_lbl.text != "", g._msg_lbl.text)
	if row:
		g._scroll.ensure_control_visible(row)
		await _frames(2)
	await _shot("12_incompatible")
	check("16-speed first, then the V8 770: allowed", g.pick("gearbox", "gb_16_overdrive") == "" and g.pick("engine", "eng_v8_770") == "")
	check("the 12-speed is now refused (too weak for the V8 770)", g.pick("gearbox", "gb_12_direct") == "engine_torque_exceeds_gearbox" and g.order.preview.item_id("gearbox") == "gb_16_overdrive")
	check("compatibility text for a fitting engine", g.compat_text(TruckCatalog.get_item("eng_l6_450")).contains("3800"), g.compat_text(TruckCatalog.get_item("eng_l6_450")))
	g.undo_changes()
	check("retarder with the 12-speed direct (built in) refused", g.pick("retarder", "retarder") == "retarder_already_built_in" and g.order.preview.item_id("retarder") == "")
	check("retarder with the 12-speed overdrive allowed", g.pick("gearbox", "gb_12_overdrive") == "" and g.pick("retarder", "retarder") == "")
	check("a confirm with an incompatible setup is refused by the order itself (nothing charged)",
		_incompatible_confirm_refused())
	g.undo_changes()


func _incompatible_confirm_refused() -> bool:
	var o := gs.new_order()
	o.preview.slots["engine"] = ["eng_v8_770", ""] # forced past select(): confirm must still refuse
	var bal := gs.economy.balance
	var r := o.confirm()
	return r == PurchaseOrder.Result.INCOMPATIBLE and gs.economy.balance == bal and gs.setup.item_id("engine") == "eng_l6_450"


# 10-11: the preview changes, the driving truck does not; cancel restores everything
func test_preview_and_cancel() -> void:
	var g := _garage()
	var bal := gs.economy.balance
	var setup_before := gs.setup.copy()
	var cab_before := _driving_mesh(_cab_mesh()).get_surface_override_material(0)
	g.select_category("cab_paint")
	await _frames(2)
	var img0 := g.preview.snapshot()
	check("cab paint red in the preview", g.pick("paint_cab", "paint_cab", "#b3121a") == "")
	check("trim colour in the preview" if mb else "stripes livery in the preview", _pick_second(g) == "")
	if mb:
		check("Mercedes: no livery, accessory, chassis paint, grille or visor offered (it cannot show them)",
			"accessories" not in g.category_ids() and "chassis_paint" not in g.category_ids()
			and not g.items_of("cab_paint").any(func(it: CatalogItem) -> bool: return it.slot == "skin")
			and not g.items_of("more").any(func(it: CatalogItem) -> bool: return it.slot in ["grille_finish", "lower_grille", "visor"]),
			str(g.category_ids()))
		check("dark windows in the preview", _pick_third(g) == "")
	else:
		g.select_category("accessories")
		check("bull bar and light bar in the preview", g.pick("bull_bar", "acc_bull_bar") == "" and g.pick("roof_front", "acc_light_bar") == "")
	g.select_category("wheels")
	check("rim colour in the preview", g.pick("paint_rims", "paint_rims", "#e8bf1e") == "")
	g.select_category("interior")
	check("brown leather seats in the preview", g.pick("int_seats", "int_seats", "brown_leather") == "")
	g.preview.set_view("three_quarter")
	await _frames(6)
	var img1 := g.preview.snapshot()
	var pm := g.preview.model.root.find_child(_cab_mesh(), true, false) as MeshInstance3D
	var pc: Variant = _paint_param(pm)
	check("preview cab material is the paint (red)", pc is Color and (pc as Color).is_equal_approx(Color("#b3121a")), str(pc))
	if mb:
		var rimmi := g.preview.model.wheel_nodes.values()[0] as MeshInstance3D
		var rk: int = TruckLooks._metal_surfaces(rimmi)[0]
		var rm := rimmi.get_surface_override_material(rk)
		check("preview rims yellow, tyre untouched", rm is ShaderMaterial and Color((rm as ShaderMaterial).get_shader_parameter("paint_color")).is_equal_approx(Color("#e8bf1e"))
			and not (rimmi.get_surface_override_material(0) is ShaderMaterial), str(TruckLooks._metal_surfaces(rimmi)))
		var trim := g.preview.model.root.find_child(TruckLooks.MB_TRIM, true, false) as MeshInstance3D
		check("preview cab trim (Mercedes inner shell) changed", trim != null and trim.get_surface_override_material(0) is ShaderMaterial)
	else:
		check("preview has the two accessories, once each", TruckAccessories.fitted(g.preview.model.root).size() == 2, str(TruckAccessories.fitted(g.preview.model.root)))
	var seat := g.preview.model.interior_part("asiento_conductor")
	check("preview seats changed", seat.get_surface_override_material(0) is ShaderMaterial)
	check("preview image changed (%.1f %% of pixels)" % (_diff(img0, img1) * 100.0), _diff(img0, img1) > 0.02)
	g.order.preview # the totals on screen
	check("bottom bar shows the price of the changes and the balance after",
		g._total_lbl.text.contains(MoneyHud.money(g.order.total())) and g._after_lbl.text.contains(MoneyHud.money(bal - g.order.total())),
		"%s | %s" % [g._total_lbl.text, g._after_lbl.text])
	await _shot("13_vista_previa_cambios")
	g.preview.set_view("front")
	await _shot("14_vista_frente")
	g.preview.set_view("rear")
	await _shot("15_vista_atras")
	g.preview.set_view("interior")
	await _shot("16_vista_cabina")
	g.preview.orbit(-120.0, 30.0)
	g.preview.set_view("three_quarter")
	g.preview.orbit(300.0, -20.0)
	await _shot("17_vista_girada")
	check("the driving truck did not change while trying (paint, accessories)",
		_driving_mesh(_cab_mesh()).get_surface_override_material(0) == cab_before and TruckAccessories.fitted(truck.model.root).is_empty() and not _third_on_truck())
	g.exit()
	await _frames(4)
	check("EXIT: workshop closed, back to the truck (not paused, no pause menu)", not g.visible and not (driving.get("menu") as UiMenu).visible and not get_tree().paused)
	check("EXIT: nothing charged", gs.economy.balance == bal and gs.economy.ledger.size() == 0, "%d" % gs.economy.balance)
	check("EXIT: the truck's setup as before", gs.setup.same_as(setup_before))
	check("EXIT: the driving truck looks as before", _driving_mesh(_cab_mesh()).get_surface_override_material(0) == cab_before and TruckAccessories.fitted(truck.model.root).is_empty() and not _third_on_truck())
	check("EXIT: the preview truck is freed and the world drawn again", g.preview == null and not get_viewport().disable_3d)


func _diff(a: Image, b: Image) -> float:
	if a == null or b == null or a.get_size() != b.get_size():
		return 0.0
	var n := 0
	var tot := 0
	for y in range(0, a.get_height(), 4):
		for x in range(0, a.get_width(), 4):
			tot += 1
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.1:
				n += 1
	return float(n) / maxf(tot, 1)


# 8: not enough money: refused, nothing changes
func test_insufficient_funds() -> void:
	var g := await _open()
	var bal := gs.economy.balance
	var setup_before := gs.setup.copy()
	g.pick("gearbox", "gb_16_overdrive")
	g.pick("engine", "eng_v8_770")
	if mb: # retarder 3 500, red cab 1 200, brown seats 900
		g.pick("retarder", "retarder")
		g.pick("paint_cab", "paint_cab", "#b3121a")
		g.pick("int_seats", "int_seats", "brown_leather")
	else:
		g.pick("bull_bar", "acc_bull_bar")
		g.pick("exhaust_stacks", "acc_exhaust_stacks")
		g.pick("roof_front", "acc_light_bar")
	var want := 50600 if mb else 51500
	var tot := g.order.total()
	check("changes cost more than the balance (%d > 50 000)" % want, tot == want and tot > bal, str(tot))
	g.open_confirm()
	await _frames(2)
	check("confirmation shows the shortfall, CONFIRM disabled", g.dialog_open() and g._dialog_confirm.disabled and g._dialog_info.text.contains(MoneyHud.money(tot - bal)), g._dialog_info.text)
	await _shot("18_sin_dinero")
	var writes := gs.save.writes
	var r := g.confirm_purchase()
	check("purchase refused: INSUFFICIENT_FUNDS", r == PurchaseOrder.Result.INSUFFICIENT_FUNDS)
	check("nothing charged, nothing fitted, nothing owned, nothing saved",
		gs.economy.balance == bal and gs.setup.same_as(setup_before) and gs.ownership.keys().is_empty() and gs.save.writes == writes)
	check("the driving truck keeps its engine (2 200 N·m) and gearbox (12)", Array(truck.config.torque_nm).max() == 2200.0 and truck.drivetrain.gear_count() == 12)
	g.undo_changes()


# 7, 12 (part): a purchase charges exactly once and fits the parts to the driving truck
func test_purchase_once() -> void:
	var g := _garage()
	var bal := gs.economy.balance
	g.pick("paint_cab", "paint_cab", "#b3121a") # 1 200
	_pick_second(g) # livery 1 500 / trim 500
	_pick_third(g) # bull bar 2 500 / window tint 300
	g.pick("paint_rims", "paint_rims", "#e8bf1e") # 400
	g.pick("int_seats", "int_seats", "brown_leather") # 900
	g.pick("gearbox", "gb_12_overdrive") # 8 000
	g.pick("retarder", "retarder") # 3 500
	var tot := g.order.total()
	var spent := 14800 if mb else 18000
	check("total = sum of the catalogue prices (%d)" % spent, tot == spent, str(tot))
	g.open_confirm()
	await _frames(2)
	var lines := g._dialog_lines.get_child_count()
	check("confirmation lists each change + balance, total and balance after", g.dialog_open() and lines == 7 + 3 and not g._dialog_confirm.disabled, "%d lines" % lines)
	await _shot("19_confirmar_compra")
	var ledger := gs.economy.ledger.size()
	var writes := gs.save.writes
	var old_order := g.order
	var r := g.confirm_purchase()
	check("CONFIRM: OK, charged exactly %d once" % spent, r == PurchaseOrder.Result.OK and gs.economy.balance == bal - spent and gs.economy.ledger.size() == ledger + 1,
		"%d" % gs.economy.balance)
	check("saved right after the purchase", gs.save.writes == writes + 1)
	check("the same order again: ALREADY_CLOSED, no second charge", old_order.confirm() == PurchaseOrder.Result.ALREADY_CLOSED and gs.economy.balance == bal - spent)
	check("pressing CONFIRM again does nothing (no changes left)", g.confirm_purchase() == PurchaseOrder.Result.NO_CHANGES and gs.economy.balance == bal - spent)
	check("the parts are owned and fitted", (gs.ownership.owns(TruckCatalog.get_item("window_tint"), "dark") if mb else gs.ownership.owns(TruckCatalog.get_item("acc_bull_bar"))) and gs.setup.variant("paint_cab") == "#b3121a" and gs.setup.item_id("retarder") == "retarder")
	await _frames(2)
	var pc: Variant = _paint_param(_driving_mesh(_cab_mesh()))
	check("the driving truck now shows the red cab", pc is Color and (pc as Color).is_equal_approx(Color("#b3121a")), str(pc))
	check("the driving truck has the dark windows" if mb else "the driving truck has the bull bar, once", _third_on_truck(), str(TruckAccessories.fitted(truck.model.root)))
	check("the driving truck has the 12-speed overdrive and the retarder", truck.drivetrain.gear_count() == 12 and truck.config.retarder_torque > 0.0 and is_equal_approx(truck.config.gear_ratios[0], 11.64))
	check("the HUD shows the new balance at once", (wd.get("money_hud") as MoneyHud).label.text == MoneyHud.money(gs.economy.balance))
	check("the workshop shows the new balance", g._balance_lbl.text.contains(MoneyHud.money(gs.economy.balance)))
	await _shot("20_compra_hecha")


# 9: parts already owned are fitted for free
func test_owned_free() -> void:
	var g := _garage()
	var bal := gs.economy.balance
	g.pick("paint_cab", "paint_cab", "original")
	_pick_third(g, false)
	check("back to the original paint and the bull bar off: free", g.order.total() == 0 and g.order.has_changes())
	check("BUY button says FIT (FREE)", g._buy_btn.text == GarageUi.t("FIT (FREE)"), g._buy_btn.text)
	check("fitted for free", g.confirm_purchase() == PurchaseOrder.Result.OK and gs.economy.balance == bal)
	check("the driving truck lost the bull bar and the red cab", not _third_on_truck() and TruckAccessories.fitted(truck.model.root).is_empty() and _paint_param(_driving_mesh(_cab_mesh())) != Color("#b3121a"))
	g.pick("paint_cab", "paint_cab", "#b3121a")
	_pick_third(g)
	check("the red paint and the bull bar again: owned, 0 to pay", g.order.total() == 0, str(g.order.total()))
	var row_status := g.item_status(TruckCatalog.get_item("window_tint"), "dark") if mb else g.item_status(TruckCatalog.get_item("acc_bull_bar"))
	check("its status reads SELECTED (owned)", row_status == "SELECTED", row_status)
	check("fitted again without paying", g.confirm_purchase() == PurchaseOrder.Result.OK and gs.economy.balance == bal)
	check("a new colour costs again (1 200)", g.pick("paint_cab", "paint_cab", "#1f50b5") == "" and g.order.total() == 1200)
	g.undo_changes()
	check("UNDO: no changes left", not g.order.has_changes())


# back navigation (Android back)
func test_back_navigation() -> void:
	var g := _garage()
	var bslot := "paint_rims" if mb else "visor"
	var bvar := gs.setup.variant(bslot)
	g.pick(bslot, bslot, "#111214")
	g.open_confirm()
	g.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	driving.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(5)
	check("back with the confirmation open: only the confirmation closes", g.visible and not g.dialog_open() and not (driving.get("menu") as UiMenu).visible)
	var bal := gs.economy.balance
	g.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	driving.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(5)
	check("back again: workshop closed (cancelled), back to the truck", not g.visible and not (driving.get("menu") as UiMenu).visible and gs.economy.balance == bal and gs.setup.variant(bslot) == bvar)
	driving.call("close_menu")
	await _frames(3)
	check("driving again: not paused", not get_tree().paused)


func test_hud_after() -> void:
	var hud := wd.get("money_hud") as MoneyHud
	var left := 35200 if mb else 32000
	check("HUD = balance after the workshop (%d)" % left, gs.economy.balance == left and hud.label.text == MoneyHud.money(left), hud.label.text)
	await _frames(20)
	await _shot("21_conduccion_camion_nuevo")


func _finish() -> void:
	print("GARAGETEST: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	get_tree().quit(0 if fails == 0 else 1)
