## (phase E, 15 Dec 2026) The truck workshop in the real world scene, as a player uses it:
##   godot --path . res://scenes/world_drive.tscn -- --workshoptest=<shots dir> --save-path=<abs>/savegame.cfg
## (a new save file: 50 000). The truck is put once on the access road at the A1 (as the map's
## teleport does: on a road), then DRIVEN by its inputs (steering, throttle, brake; no teleport,
## no help) along the road, through the gate, across the yard, in through the east door of the pit
## lane, along the guide kerbs and stopped over the pit; the OPEN WORKSHOP button appears; it opens
## the Phase D screen; a part is bought; the screen is closed; the truck drives out of the west
## door. Then the service positions are checked one by one (the truck put in the hall in each pose,
## as the tests of the other phases do). Prints "WORKSHOPTEST: OK|FAIL ..." and quits 0 or 1.
class_name WorkshopTest
extends Node

var wd: Node
var gs: GameState
var driving: Node
var truck: TruckVehicle
var bay: WorkshopBay
var shots := ""
var fails := 0
var checks := 0
var cam: Camera3D
var site: Transform3D
var _shot_n := 0


func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		fails += 1
	print("WORKSHOPTEST: %s %s  [%s]" % ["OK  " if ok else "FAIL", label, detail])


func info(t: String) -> void:
	print("WORKSHOPTEST: info " + t)


func run(p_wd: Node, p_shots: String) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	wd = p_wd
	shots = p_shots
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	gs = wd.get("game_state")
	driving = wd.get("driving")
	truck = wd.call("truck") as TruckVehicle
	bay = wd.get("bay") as WorkshopBay
	I18n.set_language("es_419", false)
	for i in 60:
		await get_tree().physics_frame
	if gs == null or bay == null or WorkshopBuilder.node == null:
		check("the workshop exists (game state, hall, bay detector)", false, "gs %s bay %s node %s" % [gs, bay, WorkshopBuilder.node])
		_finish()
		return
	site = WorkshopBuilder.node.global_transform
	cam = Camera3D.new()
	cam.far = 4000.0
	wd.add_child(cam)
	await test_location()
	await test_far_no_prompt()
	await test_drive_in()
	await test_open_buy_close()
	await test_drive_out()
	await test_positions()
	_finish()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _phys(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _site(p: Vector3) -> Vector3:
	return site.affine_inverse() * p


func _world(p: Vector3) -> Vector3:
	return site * p


## A picture from the driving camera (current view).
func _shot(n: String) -> void:
	if shots == "":
		return
	await _frames(3)
	_shot_n += 1
	get_viewport().get_texture().get_image().save_jpg(shots.path_join("%02d_%s.jpg" % [_shot_n, n]), 0.88)


## A picture from a free camera at `from` looking at `at` (site frame), then back to the driving camera.
func _view(n: String, from: Vector3, at: Vector3, fov := 60.0) -> void:
	if shots == "":
		return
	var prev := get_viewport().get_camera_3d()
	cam.fov = fov
	cam.global_position = _world(from)
	cam.look_at(_world(at), Vector3.UP)
	cam.make_current()
	# the streaming follows the truck: these views are near it
	await _frames(12)
	await _shot(n)
	if prev:
		prev.make_current()


# ------------------------------------------------------------------ 1. location

func test_location() -> void:
	var reg: MasterSectorRegion = wd.get("mregion")
	var rd := WorkshopSite.road(reg)
	check("access road built from the map's road to the yard", rd != null and WorkshopSite.injected, "%s" % (rd.id if rd else "none"))
	if rd == null:
		return
	var j_ok := false
	var main_id := ""
	var dh := INF
	for j in reg.junctions:
		if j["branch"] == rd:
			var main: RoadPath = j["main"]
			main_id = main.id
			j_ok = true
			var e := rd.frame_at(0.0 if j["at_start"] else rd.length).origin
			dh = absf(e.y - main.surface_height(j["s"], int(j["side"]) * main.profile.paved_half_width()))
	check("T-junction with the map's road (built like the map's others), no step at the edge", j_ok and dh < 0.35, "main %s, step %.2f m" % [main_id, dh])
	var gmax := 0.0
	var s := 0.0
	while s < rd.length - 10.0:
		gmax = maxf(gmax, absf(rd.height_at(s + 10.0) - rd.height_at(s)) / 10.0)
		s += 10.0
	check("access road: %.0f m, grade at most %.1f %% (a truck climbs it)" % [rd.length, gmax * 100.0], rd.length > 60.0 and gmax < 0.09)
	var end := rd.frame_at(rd.length).origin
	var h := WorkshopSite.height
	check("the road ends on the yard, at its level", absf(end.y - h) < 0.05 and WorkshopSite.YARD.has_point(Vector2(_site(end).x, _site(end).z)), "road end %.2f, yard %.2f, site %s" % [end.y, h, _site(end)])
	# (Swiss Alpine Map) a working workshop at every garage symbol of the picture
	var garages := reg.sdef.world.sites.filter(func(st: Dictionary) -> bool: return str(st["kind"]) == "garage")
	var built := 0
	var bad := []
	for i in WorkshopSite.count():
		var w: Dictionary = WorkshopSite.sites[i]
		var wr := WorkshopSite.road(reg, i)
		var n := WorkshopBuilder.nodes[i] if i < WorkshopBuilder.nodes.size() else null
		var d_sym := (w["master"] as Vector2).distance_to(w["road_master"])
		info("workshop %d %s: hall at master %s, %.0f m from its road; access road %s" % [i, w["id"], w["master"], d_sym, "%.0f m" % wr.length if wr else "none"])
		if wr != null and n != null and absf(wr.frame_at(wr.length).origin.y - float(w["height"])) < 0.05:
			built += 1
		else:
			bad.append(w["id"])
	check("a workshop at every garage of the map (%d), each with its access road ending on its yard" % garages.size(),
		garages.size() >= 8 and WorkshopSite.count() == garages.size() and built == garages.size(), "built %d, not %s" % [built, bad])
	var st: Dictionary = WorkshopBuilder.report.get("stats", {})
	info("geometry: %s" % st)
	check("building scaled for the truck: hall 44 x 30 m, eaves 8 m; doors 5.0 x 5.5 m (truck 2.5 m wide, 4.08 m high)",
		WorkshopSite.HALL_SIZE == Vector2(44, 30) and WorkshopSite.DOOR_W >= 2.5 + 2.0 and WorkshopSite.DOOR_H >= 4.08 + 1.0)
	var on_map := 0
	if wd.get("minimap") != null:
		on_map = (wd.get("minimap") as WorldMinimap).places().filter(func(pl: Dictionary) -> bool: return str(pl["kind"]) == "workshop").size()
	check("the workshops are on the full map and the minimap (GPS destinations)", on_map == WorkshopSite.count(), "%d on the map" % on_map)


func test_far_no_prompt() -> void:
	await _phys(30)
	check("far from the workshop (map start): no workshop button, no hint", not bay.button.visible and not bay.box.visible and bay.state == "far", bay.state)
	bay.press()
	await _frames(3)
	var g := wd.get("garage") as GarageUi
	check("the button's action does nothing there (no workshop screen)", g == null or not g.visible)


# ------------------------------------------------------------------ 2. driving in

var _path: PackedVector3Array
var _seg := 0
var _button_while_moving := 0
var _max_tilt := 0.0
var _lost_contact := 0
var _door_err := INF


func _road_path() -> PackedVector3Array:
	var reg: MasterSectorRegion = wd.get("mregion")
	var rd := WorkshopSite.road(reg)
	var out := PackedVector3Array()
	var s := rd.nearest(truck.global_position).x + 15.0 # from just ahead of the truck
	while s < rd.length - 12.0:
		out.append(rd.frame_at(s, rd.profile.drive_lane(1), 1).origin)
		s += 10.0
	return out


func _append_site(path: PackedVector3Array, pts: Array) -> void:
	for p: Vector2 in pts:
		path.append(_world(Vector3(p.x, 0, p.y)))


## Drives along _path at `kmh` (the target given per point by speed_at) until stop() is true.
func _follow(speed_at: Callable, stop: Callable, max_s: float, label: String) -> bool:
	truck.drivetrain.start_engine(true)
	truck.drivetrain.set_selector("D", 0.0)
	truck.handbrake = false
	var t := 0.0
	var stuck := 0.0
	while t < max_s:
		var p := truck.global_position
		# progress along the path (the segment the truck is on)
		while _seg < _path.size() - 2:
			var a := _path[_seg]
			var b := _path[_seg + 1]
			var ab := Vector2(b.x - a.x, b.z - a.z)
			var tt := Vector2(p.x - a.x, p.z - a.z).dot(ab) / maxf(ab.length_squared(), 1e-4)
			if tt > 1.0:
				_seg += 1
			else:
				break
		var look := 7.0
		var target := _ahead(p, look)
		var loc := truck.global_transform.affine_inverse() * target
		var ang := atan2(loc.x, loc.z)
		truck.steer_input = clampf(ang * 2.2, -1.0, 1.0)
		var kmh: float = speed_at.call(_site(p))
		var v := truck.speed_kmh()
		truck.throttle_input = clampf((kmh - v) * 0.12, 0.0, 0.7)
		truck.brake_input = clampf((v - kmh - 1.5) * 0.15, 0.0, 0.8)
		# watch: the button never shows while moving, wheels on the ground, body level
		if bay.button.visible and absf(v) >= WorkshopBay.STOP_KMH:
			_button_while_moving += 1
		var sp := _site(p)
		if absf(sp.x) < 21.5 and absf(sp.z) < 14.5:
			for w: TruckWheel in truck.wheels:
				if not w.contact:
					_lost_contact += 1
					print("WORKSHOPTEST: info wheel off the ground at site (%.2f, %.2f, %.2f), wheel %s, %.1f km/h" % [sp.x, sp.y, sp.z, w.name, truck.speed_kmh()])
			_max_tilt = maxf(_max_tilt, rad_to_deg(acos(clampf(truck.global_basis.y.dot(Vector3.UP), -1.0, 1.0))))
		if absf(sp.x - WorkshopSite.HALL_SIZE.x * 0.5) < 0.5 and absf(sp.z - WorkshopSite.PIT_LANE_Z) < 3.0:
			_door_err = absf(sp.z - WorkshopSite.PIT_LANE_Z)
		if stop.call(sp):
			return true
		stuck = stuck + get_physics_process_delta_time() if absf(v) < 0.3 and kmh > 1.0 else 0.0
		if stuck > 6.0:
			info("%s: stuck at site %s" % [label, sp])
			return false
		t += get_physics_process_delta_time()
		await get_tree().physics_frame
	info("%s: out of time at site %s" % [label, _site(truck.global_position)])
	return false


func _ahead(p: Vector3, look: float) -> Vector3:
	var a := _path[_seg]
	var b := _path[mini(_seg + 1, _path.size() - 1)]
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var tt := clampf(Vector2(p.x - a.x, p.z - a.z).dot(ab) / maxf(ab.length_squared(), 1e-4), 0.0, 1.0)
	var cur := a.lerp(b, tt)
	var left := look
	var i := _seg
	var q := cur
	while i < _path.size() - 1:
		var nxt := _path[i + 1]
		var d := Vector2(nxt.x - q.x, nxt.z - q.z).length()
		if d >= left:
			return q.lerp(nxt, left / maxf(d, 1e-4))
		left -= d
		q = nxt
		i += 1
	# past the end: keep going straight on along the last segment
	var last := _path[_path.size() - 1]
	var dir := (last - _path[_path.size() - 2]).normalized()
	return q + dir * left


func _brake_to_stop() -> void:
	truck.throttle_input = 0.0
	truck.steer_input = 0.0
	truck.brake_input = 0.7
	for i in 240:
		await get_tree().physics_frame
		if absf(truck.speed_kmh()) < 0.05:
			break
	truck.brake_input = 0.3


func test_drive_in() -> void:
	(driving.get("input") as Node).set_physics_process(false) # the test drives the truck's inputs
	var reg: MasterSectorRegion = wd.get("mregion")
	var rd := WorkshopSite.road(reg)
	# (with pictures the CPU renderer runs at ~1 frame/s: there the drive starts 70 m before the
	# gate; without pictures it starts at the A1)
	var s0 := rd.length - 70.0 if shots != "" else 40.0
	var xf := rd.frame_at(s0, rd.profile.drive_lane(1), 1)
	await wd.load_around(xf.origin, "Teleporting", func() -> void:
		truck.place(Transform3D(xf.basis, xf.origin + Vector3(0, 0.3, 0)))
		truck.handbrake = true)
	truck.reset_physics_interpolation()
	await _phys(60)
	await _shot("acceso_desde_la_A1")
	_path = _road_path()
	var hx := WorkshopSite.HALL_SIZE.x * 0.5
	var lz := WorkshopSite.PIT_LANE_Z
	var stop_x := -0.87 # the axles' middle over the pit's centre (the truck faces -x)
	_append_site(_path, [Vector2(0, 50), Vector2(0, 44), Vector2(12, 36), Vector2(26, 30), Vector2(38, 22), Vector2(41, 14), Vector2(36, lz), Vector2(28, lz), Vector2(hx, lz), Vector2(14, lz), Vector2(stop_x, lz), Vector2(-30, lz)])
	_seg = 0
	var speed := func(sp: Vector3) -> float:
		if not WorkshopSite.YARD.grow(20.0).has_point(Vector2(sp.x, sp.z)):
			return 30.0
		if sp.x > hx + 6.0 or sp.z > 16.0:
			return 9.0
		return 4.0
	var once := {} # (a lambda captures locals by value: flags in a dictionary)
	var ok := await _follow(speed, func(sp: Vector3) -> bool:
		if not once.has("gate") and sp.z < WorkshopSite.YARD.end.y + 2.0:
			once["gate"] = true
			_shot.call_deferred("en_la_puerta_del_recinto")
		if not once.has("door") and sp.x < hx + 4.0 and absf(sp.z - lz) < 3.0:
			once["door"] = true
			_shot.call_deferred("entrando_por_la_puerta")
		return sp.x <= stop_x + 0.35, 400.0, "drive in")
	await _brake_to_stop()
	var sp := _site(truck.global_position)
	check("driven in physically: A1 → access road → gate → yard → east door → pit lane (no teleport, no automatic movement)", ok, "site %s" % sp)
	check("through the door in line (lane centre ±1.0 m at the door)", _door_err < 1.0, "%.2f m" % _door_err)
	check("in the hall: wheels on the ground all the way, body level", _lost_contact == 0 and _max_tilt < 3.0, "lost %d wheel-ticks, tilt %.1f°" % [_lost_contact, _max_tilt])
	var e := bay.evaluate()
	info("stopped: %s" % e)
	await _phys(2)
	check("just stopped over the pit: hint shown, no button yet (it needs %.1f s standing still)" % WorkshopBay.STOP_TIME, not bay.button.visible and bay.hint.visible, "%s: %s" % [bay.state, bay.hint.text])
	await _phys(int(WorkshopBay.STOP_TIME * 60.0) + 30)
	e = bay.detail
	check("both axles over the open pit, square, centred between the kerbs", e.get("lane", "") == "pit" and absf(float(e.get("offset", 9.0))) <= WorkshopBay.MAX_PIT_OFFSET and float(e.get("yaw", 99.0)) <= WorkshopBay.MAX_YAW and absf(float(e.get("front", 99.0))) <= WorkshopBay.PIT_ZONE and absf(float(e.get("rear", 99.0))) <= WorkshopBay.PIT_ZONE,
		"offset %.3f m, yaw %.2f°, front axle x %.2f, rear %.2f" % [float(e.get("offset", 9.0)), float(e.get("yaw", 99.0)), float(e.get("front", 99.0)), float(e.get("rear", 99.0))])
	check("parked: the OPEN WORKSHOP button is on screen", bay.state == "ready" and bay.button.visible and bay.button.text == "ABRIR TALLER", "%s / %s" % [bay.state, bay.button.text])
	check("the button never showed while the truck moved", _button_while_moving == 0, "%d ticks" % _button_while_moving)
	await _shot("aparcado_sobre_el_foso_boton")
	await _view("foso_bajo_el_camion", Vector3(-7.5, 1.0, lz + 0.9), Vector3(2.0, -0.8, lz))
	await _view("interior_nave_oeste", Vector3(-20.0, 5.0, -4.0), Vector3(6.0, 1.0, 6.0), 70.0)
	await _view("interior_equipos_norte", Vector3(4.0, 3.2, 2.0), Vector3(-10.0, 1.2, 13.5), 70.0)
	await _view("interior_equipos_sur_oficina", Vector3(-4.0, 3.2, 2.0), Vector3(12.0, 1.2, -13.0), 70.0)
	await _view("bahia_2_elevadores", Vector3(-17.0, 2.5, -7.0), Vector3(5.0, 1.0, -7.0), 65.0)


# ------------------------------------------------------------------ 3. the workshop screen

func test_open_buy_close() -> void:
	var bal := gs.economy.balance
	var pos := truck.global_position
	bay.button.pressed.emit()
	await _frames(4)
	var g := wd.get("garage") as GarageUi
	check("OPEN WORKSHOP opens the Phase D workshop screen (game paused)", g != null and g.visible and get_tree().paused)
	check("the prompt is hidden under the workshop screen", not bay.box.visible or not bay.enabled)
	await _shot("pantalla_del_taller")
	if g == null:
		return
	g.pick("paint_rims", "paint_rims", "#e8bf1e") # 400
	g.open_confirm()
	await _frames(2)
	var r := g.confirm_purchase()
	check("a purchase in the workshop: charged exactly once (400)", r == PurchaseOrder.Result.OK and gs.economy.balance == bal - 400, "%d → %d" % [bal, gs.economy.balance])
	var saved := ConfigFile.new()
	saved.load(gs.save.path)
	check("saved: the balance and the part in the save file", int(saved.get_value("economy", "balance", -1)) == bal - 400 and gs.setup.variant("paint_rims") == "#e8bf1e")
	g.exit()
	await _frames(4)
	check("EXIT: back to the truck in the hall, driving (not paused, no pause menu)", not g.visible and not get_tree().paused and not (driving.get("menu") as UiMenu).visible)
	check("the truck stayed where it was parked", truck.global_position.distance_to(pos) < 0.2, "%.2f m" % truck.global_position.distance_to(pos))
	check("money after closing = balance (HUD and save)", (wd.get("money_hud") as MoneyHud).label.text == MoneyHud.money(bal - 400))
	await _phys(30)
	check("the button is back (still parked)", bay.button.visible)


func test_drive_out() -> void:
	var lz := WorkshopSite.PIT_LANE_Z
	_path = PackedVector3Array()
	_append_site(_path, [Vector2(0, lz), Vector2(-14, lz), Vector2(-24, lz), Vector2(-34, lz), Vector2(-44, 14), Vector2(-44, 26), Vector2(-36, 38), Vector2(-20, 42)])
	_seg = 0
	_lost_contact = 0
	var once := {}
	var ok := await _follow(func(sp: Vector3) -> float: return 4.0 if sp.x > -24.0 else 8.0, func(sp: Vector3) -> bool:
		if not once.has("out") and sp.x < -27.0:
			once["out"] = true
			_shot.call_deferred("saliendo_por_la_puerta_oeste")
		return sp.z > 36.0, 300.0, "drive out")
	await _brake_to_stop()
	var sp := _site(truck.global_position)
	check("driven out through the west door and round the hall into the yard", ok and sp.z > 30.0, "site %s" % sp)
	await _phys(30)
	check("outside the hall: no button (the yard hint instead)", not bay.button.visible and bay.state == "yard", bay.state)
	await _view("exterior_vista_general", Vector3(75.0, 38.0, 95.0), Vector3(0.0, 2.0, 5.0), 55.0)
	await _view("exterior_puertas_este", Vector3(58.0, 4.0, 22.0), Vector3(22.0, 3.0, 0.0), 60.0)
	await _view("exterior_fachada_norte_cartel", Vector3(-8.0, 3.0, 52.0), Vector3(0.0, 4.0, 15.0), 60.0)
	await _view("acceso_y_puerta_del_recinto", Vector3(6.0, 6.0, 110.0), Vector3(0.0, 2.0, 30.0), 60.0)


# ------------------------------------------------------------------ 4. service positions

## Puts the truck (stopped, handbrake) in the hall facing -x with its axles' middle at (mid_x, z
## + off) and yaw `yaw_deg`, lets it settle, and returns the bay's state after STOP_TIME.
func _pose(mid_x: float, z: float, yaw_deg := 0.0) -> Dictionary:
	var b := Basis(Vector3.UP, -PI * 0.5 + deg_to_rad(yaw_deg))
	var fwd := b.z
	var o := Vector3(mid_x, 0.0, z) + fwd * 0.871
	truck.place(Transform3D(site.basis * b, _world(o) + Vector3(0, 0.25, 0)))
	truck.handbrake = true
	truck.throttle_input = 0.0
	truck.brake_input = 0.3
	truck.steer_input = 0.0
	truck.reset_physics_interpolation()
	await _phys(int(WorkshopBay.STOP_TIME * 60.0) + 90)
	var d := bay.detail.duplicate()
	d["state_now"] = bay.state
	d["button"] = bay.button.visible
	d["hint_text"] = bay.hint.text
	return d


func test_positions() -> void:
	var bz := WorkshopSite.BAY2_Z
	var d := await _pose(0.0, bz)
	check("flat bay, centred and square: button", d["button"] and d["state_now"] == "ready", "%s" % d)
	d = await _pose(0.0, bz + 0.3)
	check("flat bay, 0.30 m off the lane: still in position (bay tolerance 0.5 m)", d["button"], "offset %.2f" % float(d.get("offset", 0.0)))
	d = await _pose(0.0, bz + 0.8)
	check("flat bay, 0.80 m off: no button, hint to line up", not d["button"] and str(d["hint_text"]).contains("Alinea"), str(d["hint_text"]))
	d = await _pose(0.0, bz, 6.0)
	check("flat bay, 6° askew: no button, hint to straighten", not d["button"] and str(d["hint_text"]).contains("Endereza"), "yaw %.1f°: %s" % [float(d.get("yaw", 0.0)), d["hint_text"]])
	d = await _pose(-7.0, bz)
	check("flat bay, past the lifts: no button, hint to back up", not d["button"] and str(d["hint_text"]).contains("Retrocede"), str(d["hint_text"]))
	d = await _pose(9.0, bz)
	check("flat bay, short of the lifts: no button, hint to drive forward", not d["button"] and str(d["hint_text"]).contains("Avanza"), str(d["hint_text"]))
	d = await _pose(9.0, WorkshopSite.PIT_LANE_Z)
	check("pit lane, short of the pit's marks: no button, hint to drive forward", not d["button"] and str(d["hint_text"]).contains("Avanza"), str(d["hint_text"]))
	d = await _pose(0.0, WorkshopSite.PIT_LANE_Z, 180.0)
	check("pit lane, the other way round (reversed in): button", d["button"], "%s" % d.get("hint_text", ""))
	d = await _pose(0.0, 0.0)
	check("in the hall between the lanes: no button", not d["button"], str(d["hint_text"]))
	# rolling slowly over the pit: no button
	await _pose(4.0, WorkshopSite.PIT_LANE_Z)
	truck.handbrake = false
	truck.brake_input = 0.0
	truck.drivetrain.set_selector("D", 0.0)
	var seen := false
	for i in 150:
		truck.throttle_input = clampf((2.0 - truck.speed_kmh()) * 0.1, 0.0, 0.3)
		await get_tree().physics_frame
		if truck.speed_kmh() > WorkshopBay.STOP_KMH and bay.button.visible:
			seen = true
	check("rolling over the pit (about 2 km/h): no button", not seen)
	await _brake_to_stop()


func _finish() -> void:
	print("WORKSHOPTEST: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	get_tree().quit(0 if fails == 0 else 1)
