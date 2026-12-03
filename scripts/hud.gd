## Interfaz táctil multitáctil dibujada a mano: dirección, pedales, marchas, botones, velocímetro, minimapa.
extends Control

const Missions = preload("res://scripts/missions.gd")

var main          # main.gd
var truck
var missions

var font: Font

# Modos de dirección
const STEER_MODES := ["Volante", "Flechas", "Inclinar", "Inclinar inv."]
var steer_mode := 0

# Zonas táctiles (se recalculan con el tamaño)
var wheel_c := Vector2.ZERO
var wheel_r := 90.0
var left_btn := Rect2()
var right_btn := Rect2()
var gas_rect := Rect2()
var brake_rect := Rect2()
var gear_rects := {}           # "D","N","R" o "+","-"
var top_buttons: Array = []    # [{rect, id}]
var ind_rects := {}
var horn_rect := Rect2()
var hand_rect := Rect2()
var engine_rect := Rect2()
var map_rect := Rect2()
var pause_panel := Rect2()
var pause_buttons: Array = []

# Estado táctil
var touches := {}              # index -> {"role": String, "pos": Vector2, "start": Vector2}
var wheel_angle := 0.0
var wheel_last := 0.0
const MAX_WHEEL := 1.35 * PI
var look := Vector2.ZERO       # giro de cabeza en cabina (yaw, pitch)

var msg_text := ""
var msg_time := 0.0
var map_points := PackedVector2Array()
var paused := false


func _ready() -> void:
	font = ThemeDB.fallback_font
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # ocupar toda la pantalla
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout)
	_layout()


func show_message(text: String, seconds: float) -> void:
	msg_text = text
	msg_time = seconds


func _layout() -> void:
	var s := size
	if s.x <= 0:
		return
	var pad := 22.0
	var h := s.y
	wheel_r = minf(h * 0.2, 120.0)
	wheel_c = Vector2(pad + wheel_r * 1.15, h - pad - wheel_r * 1.05)
	var bs := minf(h * 0.2, 120.0)
	left_btn = Rect2(pad, h - pad - bs, bs, bs)
	right_btn = Rect2(pad + bs + 18.0, h - pad - bs, bs, bs)
	var pw := minf(h * 0.15, 95.0)
	var ph := minf(h * 0.38, 230.0)
	gas_rect = Rect2(s.x - pad - pw, h - pad - ph, pw, ph)
	brake_rect = Rect2(gas_rect.position.x - 20.0 - pw * 1.2, h - pad - ph * 0.7, pw * 1.2, ph * 0.7)
	var gw := 56.0
	var gy := gas_rect.position.y - 20.0 - gw * 3.0
	gear_rects = {
		"D": Rect2(s.x - pad - gw, gy, gw, gw),
		"N": Rect2(s.x - pad - gw, gy + gw, gw, gw),
		"R": Rect2(s.x - pad - gw, gy + gw * 2.0, gw, gw),
	}
	var ids := ["cam", "lights", "wipers", "weather", "time", "steer", "trans", "pause"]
	top_buttons.clear()
	var bw := 98.0
	var bh := 44.0
	var total := ids.size() * (bw + 8.0)
	var x0 := (s.x - total) * 0.5 - 40.0
	for i in ids.size():
		top_buttons.append({"rect": Rect2(x0 + i * (bw + 8.0), 10.0, bw, bh), "id": ids[i]})
	var iy := minf(h - pad - bs - 70.0, wheel_c.y - wheel_r * 1.25 - 50.0)   # encima del volante
	ind_rects = {
		-1: Rect2(pad, iy, 62, 44),
		2: Rect2(pad + 70, iy, 62, 44),
		1: Rect2(pad + 140, iy, 62, 44),
	}
	horn_rect = Rect2(s.x * 0.5 - 250.0, h - 78.0, 88.0, 56.0)
	hand_rect = Rect2(s.x * 0.5 + 162.0, h - 78.0, 88.0, 56.0)
	engine_rect = Rect2(s.x * 0.5 + 162.0, h - 142.0, 88.0, 56.0)
	var ms := minf(h * 0.36, 210.0)
	map_rect = Rect2(s.x - pad - ms, 64.0, ms, ms)
	pause_panel = Rect2(s.x * 0.5 - 220, h * 0.5 - 170, 440, 340)
	pause_buttons = [
		{"rect": Rect2(pause_panel.position + Vector2(40, 90), Vector2(360, 56)), "id": "resume"},
		{"rect": Rect2(pause_panel.position + Vector2(40, 160), Vector2(360, 56)), "id": "quality"},
		{"rect": Rect2(pause_panel.position + Vector2(40, 230), Vector2(360, 56)), "id": "reset"},
	]
	_build_map()


func _build_map() -> void:
	if main == null or main.world == null:
		return
	var road = main.world.road
	map_points = PackedVector2Array()
	for i in range(0, road.count, 4):
		map_points.append(_map_xy(Vector3(road.xs[i], 0, road.zs[i])))
	if map_points.size() > 0:
		map_points.append(map_points[0])


## Minimapa con el norte (+Z) arriba y +X a la izquierda (vista cenital coherente con el 3D).
func _map_xy(p: Vector3) -> Vector2:
	var sc := map_rect.size.x * 0.5 / 640.0
	return map_rect.get_center() + Vector2(-p.x * sc, -p.z * sc)


# ============================================================== Entrada
func _input(event: InputEvent) -> void:
	if truck == null:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_down(event.index, event.position)
		else:
			touches.erase(event.index)
		_apply()
	elif event is InputEventScreenDrag:
		_touch_move(event.index, event.position, event.relative)
		_apply()
	elif event is InputEventKey and event.echo == false:
		_key(event)


func _touch_down(idx: int, p: Vector2) -> void:
	if paused:
		for b in pause_buttons:
			if b.rect.has_point(p):
				_pause_action(b.id)
		return
	for b in top_buttons:
		if b.rect.has_point(p):
			_top_action(b.id)
			return
	for k in ind_rects:
		if ind_rects[k].has_point(p):
			truck.indicator = 0 if truck.indicator == k else k
			return
	if hand_rect.has_point(p):
		truck.handbrake = not truck.handbrake
		return
	if engine_rect.has_point(p):
		_toggle_engine()
		return
	for g in gear_rects:
		if gear_rects[g].has_point(p):
			_gear_action(g)
			return
	var role := ""
	if horn_rect.has_point(p):
		role = "horn"
	elif gas_rect.grow(14).has_point(p):
		role = "gas"
	elif brake_rect.grow(14).has_point(p):
		role = "brake"
	elif steer_mode == 0 and p.distance_to(wheel_c) < wheel_r * 1.5:
		role = "wheel"
		wheel_last = (p - wheel_c).angle()
	elif steer_mode == 1 and left_btn.grow(10).has_point(p):
		role = "left"
	elif steer_mode == 1 and right_btn.grow(10).has_point(p):
		role = "right"
	elif not map_rect.has_point(p):
		role = "look"
	touches[idx] = {"role": role, "pos": p, "start": p}


func _touch_move(idx: int, p: Vector2, rel: Vector2) -> void:
	if not touches.has(idx):
		return
	var t: Dictionary = touches[idx]
	t.pos = p
	match t.role:
		"wheel":
			if p.distance_to(wheel_c) > wheel_r * 0.25:
				var a := (p - wheel_c).angle()
				wheel_angle = clampf(wheel_angle + wrapf(a - wheel_last, -PI, PI), -MAX_WHEEL, MAX_WHEEL)
				wheel_last = a
		"gas", "brake":
			# Permite deslizar el dedo de un pedal a otro
			if t.role == "gas" and brake_rect.has_point(p):
				t.role = "brake"
			elif t.role == "brake" and gas_rect.has_point(p):
				t.role = "gas"
		"look":
			look.x = clampf(look.x - rel.x * 0.004, -1.5, 1.5)
			look.y = clampf(look.y - rel.y * 0.003, -0.5, 0.4)


func _has_role(r: String) -> bool:
	for t in touches.values():
		if t.role == r:
			return true
	return false


func _apply() -> void:
	truck.throttle = 1.0 if _has_role("gas") or Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W) else 0.0
	truck.brake = 1.0 if _has_role("brake") or Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_SPACE) else 0.0
	truck.horn = _has_role("horn") or Input.is_key_pressed(KEY_H)


func _key(e: InputEventKey) -> void:
	if not e.pressed:
		_apply()
		return
	match e.keycode:
		KEY_C: _top_action("cam")
		KEY_L: _top_action("lights")
		KEY_K: _top_action("wipers")
		KEY_P, KEY_ESCAPE: _top_action("pause")
		KEY_Q: truck.indicator = 0 if truck.indicator == -1 else -1
		KEY_E: truck.indicator = 0 if truck.indicator == 1 else 1
		KEY_B: truck.handbrake = not truck.handbrake
		KEY_I: _toggle_engine()
		KEY_PAGEUP: truck.shift_up()
		KEY_PAGEDOWN: truck.shift_down()
	_apply()


func _toggle_engine() -> void:
	if truck.is_running() and absf(truck.speed) > 3.0:
		show_message("Para el camión antes de apagar el motor", 2.5)
		return
	truck.toggle_engine()
	if truck.engine_state == "stopping":
		show_message("Motor apagado. Pulsa Motor (o pisa el gas) para arrancar", 3.0)


func _top_action(id: String) -> void:
	match id:
		"cam": main.cycle_camera()
		"lights": truck.lights_on = not truck.lights_on
		"wipers": truck.wipers_on = not truck.wipers_on
		"weather": main.cycle_weather()
		"time": main.skip_time()
		"steer":
			steer_mode = (steer_mode + 1) % STEER_MODES.size()
			wheel_angle = 0.0
		"trans":
			truck.manual = not truck.manual
			show_message("Caja manual: usa + y -" if truck.manual else "Caja automática", 2.5)
		"pause":
			paused = not paused
			main.set_paused(paused)


func _pause_action(id: String) -> void:
	match id:
		"resume":
			paused = false
			main.set_paused(false)
		"quality":
			main.cycle_quality()
		"reset":
			paused = false
			main.set_paused(false)
			main.reset_truck()


func _gear_action(g: String) -> void:
	if truck.manual:
		if g == "D":
			if truck.gear_mode != "D":
				truck.gear_mode = "D"
			else:
				truck.shift_up()
		elif g == "R":
			if truck.gear_mode == "D" and truck.gear > 1:
				truck.shift_down()
			elif absf(truck.speed) < 1.0:
				truck.gear_mode = "R"
		else:
			truck.gear_mode = "N"
		return
	if g == "R" and absf(truck.speed) > 1.5:
		show_message("Detén el camión para meter la marcha atrás", 2.0)
		return
	truck.gear_mode = g
	if g == "D":
		truck.gear = 1


# ============================================================== Por frame
func _process(delta: float) -> void:
	if truck == null:
		return
	if msg_time > 0.0:
		msg_time -= delta
	# Dirección
	var target := 0.0
	match steer_mode:
		0:
			if not _has_role("wheel"):
				wheel_angle *= exp(-5.0 * delta)
			target = wheel_angle / MAX_WHEEL
		1:
			var dir := 0.0
			if _has_role("left"): dir -= 1.0
			if _has_role("right"): dir += 1.0
			# Las flechas giran el volante poco a poco y vuelve solo al soltar
			if dir != 0.0:
				wheel_angle = clampf(wheel_angle + dir * 3.2 * delta, -MAX_WHEEL, MAX_WHEEL)
			else:
				wheel_angle *= exp(-4.0 * delta)
			target = wheel_angle / MAX_WHEEL
		2, 3:
			var acc := Input.get_accelerometer()
			var sgn := -1.0 if steer_mode == 2 else 1.0
			target = clampf(sgn * acc.x / 4.5, -1.0, 1.0)
			if absf(target) < 0.04:
				target = 0.0
			wheel_angle = target * MAX_WHEEL
	var kb := 0.0
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A): kb -= 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D): kb += 1.0
	if kb != 0.0:
		target = kb
	truck.steer = target
	# Volver la vista al frente poco a poco cuando no se toca
	if not _has_role("look"):
		look = look.lerp(Vector2.ZERO, 1.0 - exp(-1.5 * delta))
	_apply()
	queue_redraw()


# ============================================================== Dibujo
func _text(pos: Vector2, txt: String, sz: int = 18, col: Color = Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string(font, pos + Vector2(1.5, 1.5), txt, align, width, sz, Color(0, 0, 0, 0.6 * col.a))
	draw_string(font, pos, txt, align, width, sz, col)


func _panel(r: Rect2, col := Color(0.04, 0.06, 0.09, 0.55)) -> void:
	draw_rect(r, col, true)


func _draw() -> void:
	if truck == null or missions == null:
		return
	_draw_info()
	_draw_map()
	_draw_top_buttons()
	_draw_steering()
	_draw_pedals()
	_draw_gears()
	_draw_speedo()
	_draw_small_buttons()
	if msg_time > 0.0 and msg_text != "":
		var a := clampf(msg_time, 0.0, 1.0)
		var w := font.get_string_size(msg_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 40.0
		var r := Rect2(size.x * 0.5 - w * 0.5, size.y * 0.26, w, 48)
		_panel(r, Color(0.04, 0.06, 0.09, 0.7 * a))
		_text(r.position + Vector2(20, 32), msg_text, 22, Color(1.0, 0.9, 0.55, a))
	if paused:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.5))
		_panel(pause_panel, Color(0.06, 0.08, 0.12, 0.95))
		_text(pause_panel.position + Vector2(0, 60), "PAUSA", 34, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, pause_panel.size.x)
		for b in pause_buttons:
			var label: String = {"resume": "Continuar", "quality": "Gráficos: " + main.quality_name(), "reset": "Recolocar camión (sin coste)"}[b.id]
			draw_rect(b.rect, Color(0.18, 0.4, 0.7, 0.9))
			_text(b.rect.position + Vector2(0, 37), label, 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, b.rect.size.x)


func _draw_info() -> void:
	var r := Rect2(14, 64, 360, 150)
	_panel(r)
	var x := r.position.x + 12
	var y := r.position.y + 26
	_text(Vector2(x, y), "$ %d   ·   Entregas: %d" % [missions.money, missions.deliveries], 19, Color(0.55, 0.92, 0.5))
	y += 26
	var tgt: Dictionary = missions.target()
	var line := ""
	match missions.state:
		Missions.State.TO_PICKUP: line = "Recoge %s en %s" % [missions.cargo.name, missions.from.name]
		Missions.State.LOADING: line = "Cargando... %d%%" % int(missions.timer / 3.0 * 100.0)
		Missions.State.DELIVERING: line = "Entrega %s en %s" % [missions.cargo.name, missions.to.name]
		Missions.State.UNLOADING: line = "Descargando... %d%%" % int(missions.timer / 3.0 * 100.0)
	_text(Vector2(x, y), line, 18)
	y += 24
	var p: Vector3 = truck.tractor.global_position
	var dist := Vector2(tgt.pos.x - p.x, tgt.pos.z - p.z).length()
	var dist_txt := ("%.1f km" % (dist / 1000.0)) if dist > 1000.0 else ("%d m" % int(dist))
	var extra := ""
	if missions.state == Missions.State.DELIVERING:
		var left := int(missions.par_time - missions.timer)
		extra = (" · bonus %d:%02d" % [left / 60, left % 60]) if left > 0 else " · sin bonus"
	else:
		extra = " · pago ~$%d" % missions.estimated_pay()
	_text(Vector2(x, y), "Destino a " + dist_txt + extra, 15, Color(0.85, 0.85, 0.85))
	y += 22
	var load_txt := ("%d t" % int(truck.cargo_mass / 1000.0)) if truck.cargo_mass > 0.0 else "vacío"
	_text(Vector2(x, y), "Carga: %s  ·  %s  ·  %s" % [load_txt, main.clock_text(), main.weather_name()], 15, Color(0.85, 0.85, 0.85))
	y += 12
	var bw := r.size.x - 24
	draw_rect(Rect2(x, y, bw, 8), Color(0.25, 0.25, 0.25, 0.8))
	var d: float = truck.damage / 100.0
	draw_rect(Rect2(x, y, bw * d, 8), Color(0.3 + 0.7 * d, 0.8 * (1.0 - d), 0.2))
	_text(Vector2(x, y + 24), "Daños %d%%%s" % [int(truck.damage), "   ·   ¡Fuera de la carretera!" if not truck.on_road else ""], 14)

	# Flecha de navegación
	var c := Vector2(r.end.x + 46, r.position.y + 46)
	draw_circle(c, 34, Color(0.04, 0.06, 0.09, 0.55))
	var ang := atan2(tgt.pos.x - p.x, tgt.pos.z - p.z)
	var rel := wrapf(ang - truck.tractor.global_rotation.y, -PI, PI)   # positivo = izquierda
	var rot := -rel
	var pts := PackedVector2Array([Vector2(0, -24), Vector2(15, 16), Vector2(0, 8), Vector2(-15, 16)])
	for i in pts.size():
		pts[i] = c + pts[i].rotated(rot)
	draw_colored_polygon(pts, Color(1.0, 0.82, 0.16))


func _draw_map() -> void:
	_panel(map_rect)
	if map_points.size() > 1:
		draw_polyline(map_points, Color(0.35, 0.35, 0.38), 6.0, true)
		draw_polyline(map_points, Color(0.85, 0.85, 0.85), 2.0, true)
	var tgt: Dictionary = missions.target()
	for d in main.world.depots:
		var q := _map_xy(d.pos)
		var is_t: bool = d.id == tgt.id
		draw_circle(q, 7.0 if is_t else 5.0, Color(1.0, 0.82, 0.16) if is_t else d.color)
		_text(q + Vector2(8, -5), d.name, 13, Color(1, 0.9, 0.5) if is_t else Color(0.9, 0.9, 0.9))
	for car in main.traffic.cars:
		draw_circle(_map_xy(car.pos), 2.2, Color(0.7, 0.75, 1.0))
	var p: Vector3 = truck.tractor.global_position
	var mp := _map_xy(p)
	var h: float = truck.tractor.global_rotation.y
	var tri := PackedVector2Array([Vector2(0, -10), Vector2(7, 7), Vector2(-7, 7)])
	for i in tri.size():
		tri[i] = mp + tri[i].rotated(-h)
	draw_colored_polygon(tri, Color(1.0, 0.3, 0.2))


func _btn(r: Rect2, label: String, on: bool, sz := 16) -> void:
	draw_rect(r, Color(0.16, 0.45, 0.8, 0.85) if on else Color(0.04, 0.06, 0.09, 0.6))
	draw_rect(r, Color(1, 1, 1, 0.25), false, 1.5)
	_text(Vector2(r.position.x, r.position.y + r.size.y * 0.5 + sz * 0.38), label, sz, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


func _draw_top_buttons() -> void:
	for b in top_buttons:
		var label := ""
		var on := false
		match b.id:
			"cam": label = "Cám: " + main.camera_name()
			"lights":
				label = "Luces"
				on = truck.lights_on
			"wipers":
				label = "Limpias"
				on = truck.wipers_on
			"weather": label = main.weather_name()
			"time": label = main.clock_text() + " +1h"
			"steer": label = STEER_MODES[steer_mode]
			"trans":
				label = "Manual" if truck.manual else "Auto"
				on = truck.manual
			"pause": label = "Pausa"
		_btn(b.rect, label, on, 15 if label.length() <= 11 else (12 if label.length() <= 15 else 10))


func _draw_steering() -> void:
	match steer_mode:
		0:
			var a := 210
			draw_arc(wheel_c, wheel_r, 0, TAU, 48, Color8(25, 25, 28, a), wheel_r * 0.17, true)
			draw_arc(wheel_c, wheel_r, 0, TAU, 48, Color8(80, 80, 86, a), wheel_r * 0.07, true)
			var rot := wheel_angle
			var spoke := Vector2(wheel_r, 0).rotated(rot)
			draw_line(wheel_c - spoke, wheel_c + spoke, Color8(40, 40, 44, a), wheel_r * 0.12)
			draw_line(wheel_c, wheel_c + Vector2(0, wheel_r).rotated(rot), Color8(40, 40, 44, a), wheel_r * 0.12)
			draw_circle(wheel_c + Vector2(0, -wheel_r).rotated(rot), wheel_r * 0.09, Color8(210, 50, 40, a))
			draw_circle(wheel_c, wheel_r * 0.28, Color8(55, 55, 60, a))
		1:
			for pair in [[left_btn, -1.0, "left"], [right_btn, 1.0, "right"]]:
				var r: Rect2 = pair[0]
				var pressed := _has_role(pair[2])
				draw_circle(r.get_center(), r.size.x * 0.5, Color(1, 1, 1, 0.35) if pressed else Color(0.04, 0.06, 0.09, 0.5))
				draw_arc(r.get_center(), r.size.x * 0.5, 0, TAU, 40, Color(1, 1, 1, 0.5), 2.0, true)
				var c := r.get_center()
				var dsz := r.size.x * 0.22
				var tri := PackedVector2Array([c + Vector2(dsz * pair[1], 0), c + Vector2(-dsz * 0.6 * pair[1], -dsz), c + Vector2(-dsz * 0.6 * pair[1], dsz)])
				draw_colored_polygon(tri, Color(1, 1, 1, 0.85))
		_:
			_text(wheel_c + Vector2(-wheel_r, 0), "Inclina el móvil", 18, Color(1, 1, 1, 0.8))


func _draw_pedals() -> void:
	for item in [[brake_rect, "FRENO", Color(0.8, 0.22, 0.18), "brake"], [gas_rect, "GAS", Color(0.25, 0.68, 0.32), "gas"]]:
		var r: Rect2 = item[0]
		var pressed := _has_role(item[3])
		var col: Color = item[2]
		draw_rect(r, col if pressed else Color(col.r * 0.45, col.g * 0.45, col.b * 0.45, 0.65))
		var y := r.position.y + 16
		while y < r.end.y - 36:
			draw_line(Vector2(r.position.x + 12, y), Vector2(r.end.x - 12, y), Color(1, 1, 1, 0.3), 3.0)
			y += 14
		_text(Vector2(r.position.x, r.end.y - 12), item[1], 16, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


func _draw_gears() -> void:
	var labels := {"D": "D", "N": "N", "R": "R"}
	if truck.manual:
		labels = {"D": "+", "N": "N", "R": "-"}
	for g in gear_rects:
		var on: bool = (truck.gear_mode == g) and not truck.manual
		if truck.manual and g == "N":
			on = truck.gear_mode == "N"
		_btn(gear_rects[g], labels[g], on, 22)


func _draw_speedo() -> void:
	var c := Vector2(size.x * 0.5, size.y - 92)
	var r := 74.0
	draw_circle(c, r * 1.15, Color(0.04, 0.06, 0.09, 0.6))
	var kmh := absf(truck.speed) * 3.6
	draw_arc(c, r, deg_to_rad(135), deg_to_rad(405), 48, Color(1, 1, 1, 0.3), 8.0, true)
	var f := clampf(kmh / 120.0, 0.0, 1.0)
	draw_arc(c, r, deg_to_rad(135), deg_to_rad(135 + 270 * f), 48, Color(1, 0.45, 0.25) if kmh > 88 else Color(0.35, 0.8, 1.0), 8.0, true)
	var rf := clampf(truck.rpm / 2300.0, 0.0, 1.0)
	draw_arc(c, r * 0.8, deg_to_rad(135), deg_to_rad(135 + 270 * rf), 40, Color(1, 0.35, 0.25) if truck.rpm > 1900 else Color(1, 0.82, 0.35), 4.0, true)
	_text(c + Vector2(-r, 12), "%d" % int(kmh), 40, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r * 2)
	_text(c + Vector2(-r, 34), "km/h", 14, Color(0.8, 0.8, 0.8), HORIZONTAL_ALIGNMENT_CENTER, r * 2)
	var gcol := Color(1, 0.82, 0.35) if truck.shift_timer > 0.0 else Color.WHITE
	_text(c + Vector2(-r, 62), "%s · %d rpm" % [truck.gear_label(), int(truck.rpm / 50.0) * 50], 15, gcol, HORIZONTAL_ALIGNMENT_CENTER, r * 2)
	if truck.handbrake:
		_text(c + Vector2(-r, -30), "(P) FRENO DE MANO", 13, Color(1, 0.35, 0.3), HORIZONTAL_ALIGNMENT_CENTER, r * 2)
	if truck.gear_mode == "R":
		_text(c + Vector2(-r * 2, -r - 30), "MARCHA ATRÁS: el freno acelera hacia atrás", 15, Color(1, 0.8, 0.3), HORIZONTAL_ALIGNMENT_CENTER, r * 4)


func _draw_small_buttons() -> void:
	var blink := fmod(Time.get_ticks_msec() / 1000.0, 0.8) < 0.4
	for k in ind_rects:
		var r: Rect2 = ind_rects[k]
		var on: bool = truck.indicator == k
		draw_rect(r, Color(0.95, 0.6, 0.1, 0.9) if on and blink else Color(0.04, 0.06, 0.09, 0.6))
		var label := "<" if k == -1 else (">" if k == 1 else "!!")
		_text(Vector2(r.position.x, r.position.y + 30), label, 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	_btn(horn_rect, "Bocina", _has_role("horn"), 15)
	_btn(hand_rect, "Freno P", truck.handbrake, 15)
	var es: String = truck.engine_state
	_btn(engine_rect, "Motor" if es != "starting" else "Arrancando", es == "on" or es == "starting", 15 if es != "starting" else 12)
