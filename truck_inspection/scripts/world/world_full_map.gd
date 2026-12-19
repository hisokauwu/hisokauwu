## Full-screen map of the region, opened from the minimap's map badge. Drawn from the region's own
## data, like the minimap (same terrain texture, roads, bridges, tunnels, water, lay-bys): never a
## picture. Shows the truck (position and heading), the route and the destination, and the places
## of the region (fuel, rest areas, towns, industrial areas, viewpoints) with a legend.
##
## While it is open the game is paused (vehicle physics, audio and driving input stop; held
## controls are released), exactly as with the pause menu; closing resumes.
##
## Touch: drag = pan, pinch = zoom (two fingers), + / − buttons = zoom, truck button = centre on the
## truck, tap a place that is a destination = route there, X / Esc / Android back = close.
## Mouse: drag, wheel. Cheap: the map is drawn once per zoom step (Node2D canvas, cached); panning
## and pinching only change its transform until the zoom has moved more than REDRAW_ZOOM.
class_name WorldFullMap
extends Control

## Teleport mode: the point of the map the player tapped (world x, z).
signal teleport_requested(w: Vector2)

const MIN_ZOOM := 0.02 ## px per m (whole region on a phone)
const MAX_ZOOM := 2.0 ## px per m (individual lanes)
const BUTTON := 58.0 ## units
const REDRAW_ZOOM := 1.35 ## redraw the map (line widths) once the zoom changed by this factor
const TAP_SLOP := 12.0 ## units: a press that moved less than this is a tap
const C_BG := Color(0.06, 0.07, 0.08, 0.97)
const C_BG_ROUTES := Color(0.02, 0.03, 0.05, 0.32) ## the routes map: the game shows through
const LABEL_EVERY := 1600.0 ## m between road-number labels along a road (shown when far apart on screen)

const KINDS := {
	"city": ["City", Color(0.86, 0.1, 0.1)],
	"fuel": ["Fuel", Color(0.86, 0.2, 0.16)],
	"rest": ["Rest area", Color(0.2, 0.45, 0.85)],
	"town": ["Village", Color(0.72, 0.5, 0.28)],
	"industrial": ["Industrial park", Color(0.45, 0.47, 0.52)],
	"viewpoint": ["Viewpoint", Color(0.2, 0.62, 0.35)],
	"workshop": ["Truck workshop", Color(0.12, 0.3, 0.72)],
	"construction": ["Construction zone", Color(0.95, 0.7, 0.05)],
}

var minimap: WorldMinimap
var driving: Node ## driving_main (set_paused / menu)
var region: WorldRegion
var zoom := 0.1 ## px per m
var centre := Vector2.ZERO ## world (x, z) at the centre of the view
var is_open := false
## "full": the map with the landscape; "routes": only the roads, their numbers and the place
## names over a see-through background; "teleport": the full map, a tap moves the truck there.
var mode := "full"
const MINIMAP_OPENS := "routes" ## the mode a tap on the minimap opens
var _labels := [] ## road-number anchors: [world point, text, road profile name]

var _clip: Control
var _content: Node2D ## WorldMinimap._MapContent
var _route: Node2D ## WorldMinimap._RouteLayer
var _marks: _Marks
var _close: UiButton
var _zin: UiButton
var _zout: UiButton
var _follow: UiButton
var _switch: UiButton ## optional: go to another world (the master-map test sector and back)
var _drawn_zoom := 0.0
var _touches := {} ## index -> position
var _press_pos := Vector2.ZERO
var _press_moved := false
var _pinch_d := 0.0
var _pinch_zoom := 0.0
var _mouse_down := false


func setup(p_minimap: WorldMinimap, p_driving: Node) -> void:
	minimap = p_minimap
	driving = p_driving
	region = minimap.region
	name = "WorldFullMap"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_clip = Control.new()
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clip)
	var mc := WorldMinimap._MapContent.new()
	mc.big = true
	mc.map = minimap
	mc.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_content = mc
	_clip.add_child(_content)
	var rl := WorldMinimap._RouteLayer.new()
	rl.map = minimap
	_route = rl
	_content.add_child(_route)
	_marks = _Marks.new()
	_marks.fm = self
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.add_child(_marks)
	_close = _button("close", "", "Close map")
	_close.text = "X"
	_close.pressed.connect(close)
	_zin = _button("zoom_in", "plus", "Zoom in")
	_zin.pressed.connect(func() -> void: zoom_by(1.6, _clip.size * 0.5))
	_zout = _button("zoom_out", "minus", "Zoom out")
	_zout.pressed.connect(func() -> void: zoom_by(1.0 / 1.6, _clip.size * 0.5))
	_follow = _button("centre", "truck", "Centre on the truck")
	_follow.pressed.connect(centre_on_truck)
	# a tap on the minimap opens the routes map (roads by kind with their numbers, the place names,
	# the route; the owner's choice, 8 Dec 2026: "quiero que ese mapa sea el minimapa oficial")
	minimap.full_map_requested.connect(func() -> void: open_mode(MINIMAP_OPENS))
	hide()
	resized.connect(_layout)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_BG_ROUTES if mode == "routes" else C_BG)


## Opens the map in one of its modes ("full", "routes", "teleport").
func open_mode(m: String) -> void:
	if is_open:
		close()
	mode = m
	_content.set("routes_only", m == "routes")
	queue_redraw()
	open()


## Short road number for the labels: the first word of the display name ("41 Julierpass" -> "41").
static func road_number(r: RoadPath) -> String:
	var d := r.display_name.strip_edges()
	if d == "":
		return ""
	return d.split(" ")[0]


func road_labels() -> Array:
	if _labels.is_empty():
		for r: RoadPath in region.roads:
			var num := road_number(r)
			if num == "" or r.length < 400.0:
				continue
			var s := minf(LABEL_EVERY * 0.5, r.length * 0.5)
			while s < r.length:
				var o := r.frame_at(s).origin
				_labels.append([Vector2(o.x, o.z), num, r.profile.name])
				s += LABEL_EVERY
	return _labels


## A wide button at the bottom left of the map that closes it and runs `action` (switching world).
func add_switch_button(label: String, action: Callable) -> void:
	_switch = _button("switch_world", "", label)
	_switch.text = label
	_switch.pressed.connect(func() -> void:
		close()
		action.call())
	_layout()


func _button(id: String, icon: String, nice: String) -> UiButton:
	var b := UiButton.new()
	b.id = id
	b.icon = icon
	b.display_name = nice
	add_child(b)
	return b


# ------------------------------------------------------------------ open / close

func open() -> void:
	if is_open:
		return
	is_open = true
	if driving and driving.has_method("set_paused"):
		driving.set_paused(true) # truck held: physics, audio and driving input stop
	else:
		get_tree().paused = true
	show()
	_layout()
	minimap.update_route()
	centre_on_truck()
	zoom = clampf(_fit_zoom() * 3.0, MIN_ZOOM, MAX_ZOOM)
	_apply(true)


func close() -> void:
	if not is_open:
		return
	is_open = false
	_touches.clear()
	hide()
	if driving and driving.has_method("set_paused"):
		var menu = driving.get("menu")
		if menu and menu.visible:
			menu.hide() # the back button opened the pause menu in the same frame: close both
		driving.set_paused(false)
	else:
		get_tree().paused = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_open:
		close.call_deferred()


func _unhandled_key_input(event: InputEvent) -> void:
	if is_open and event.is_pressed() and not event.is_echo() and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ view

func _u() -> float:
	return UiLayout.unit(size if size.x > 0.0 else get_viewport_rect().size)


func _layout() -> void:
	var u := _u()
	var m := 10.0 * u
	_clip.position = Vector2(m, m)
	_clip.size = size - Vector2(m, m) * 2.0
	var b := BUTTON * u
	_close.position = Vector2(size.x - m - b - 8.0 * u, m + 8.0 * u)
	_close.size = Vector2(b, b)
	_close.text_size = int(26 * u)
	_zin.position = Vector2(size.x - m - b - 8.0 * u, size.y * 0.5 - b - 6.0 * u)
	_zout.position = Vector2(size.x - m - b - 8.0 * u, size.y * 0.5 + 6.0 * u)
	_follow.position = Vector2(size.x - m - b - 8.0 * u, size.y * 0.5 + b + 18.0 * u)
	for bb in [_zin, _zout, _follow]:
		(bb as UiButton).size = Vector2(b, b)
	if _switch:
		_switch.size = Vector2(b * 5.0, b * 0.9)
		_switch.position = Vector2(m + 8.0 * u, size.y - m - b * 0.9 - 8.0 * u)
		_switch.text_size = int(17 * u)
	_marks.position = Vector2.ZERO
	_marks.size = _clip.size
	if is_open:
		_apply(false)


## Region bounds (x, z) from the terrain grid.
func bounds() -> Rect2:
	var t := region.terrain
	var span := float(t.n - 1) * t.spacing
	return Rect2(t.origin, Vector2(span, span))


func _fit_zoom() -> float:
	var b := bounds()
	var s := _clip.size if _clip.size.x > 0.0 else get_viewport_rect().size
	return minf(s.x / b.size.x, s.y / b.size.y)


func zoom_by(f: float, at: Vector2) -> void:
	var w := screen_to_world(at)
	zoom = clampf(zoom * f, maxf(MIN_ZOOM, _fit_zoom() * 0.9), MAX_ZOOM)
	# keep the world point under `at` where it is
	centre = w - (at - _clip.size * 0.5) / zoom
	_apply(false)


func centre_on_truck() -> void:
	var p := minimap.truck.global_position
	centre = Vector2(p.x, p.z)
	_apply(false)


func pan_by(px: Vector2) -> void:
	centre -= px / zoom
	_apply(false)


## Map transform (north up) and, after a large zoom change, a redraw for the line widths.
func _apply(force: bool) -> void:
	var b := bounds().grow(400.0)
	centre = centre.clamp(b.position, b.end)
	_content.transform = Transform2D(0.0, Vector2(zoom, zoom), 0.0, _clip.size * 0.5) * Transform2D(0.0, -centre)
	if force or _drawn_zoom <= 0.0 or maxf(zoom / _drawn_zoom, _drawn_zoom / zoom) > REDRAW_ZOOM:
		_drawn_zoom = zoom
		_content.set("k_override", zoom)
		_route.set("k_override", zoom)
		_content.queue_redraw()
		_route.queue_redraw()
	_marks.queue_redraw()


func world_to_screen(w: Vector2) -> Vector2:
	return _content.transform * w


func screen_to_world(p: Vector2) -> Vector2:
	return _content.transform.affine_inverse() * p


# ------------------------------------------------------------------ input

func _gui_input(event: InputEvent) -> void:
	if not is_open:
		return
	var off := _clip.position
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position - off
			if _touches.size() == 1:
				_press_pos = t.position - off
				_press_moved = false
			_start_pinch()
		else:
			var was_single := _touches.size() == 1
			_touches.erase(t.index)
			if was_single and not _press_moved:
				tap(t.position - off)
			_start_pinch()
		accept_event()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if not _touches.has(d.index):
			return
		var prev: Vector2 = _touches[d.index]
		_touches[d.index] = d.position - off
		if _touches.size() >= 2:
			_pinch()
		else:
			pan_by(d.position - off - prev)
		if (d.position - off).distance_to(_press_pos) > TAP_SLOP * _u():
			_press_moved = true
		accept_event()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_by(1.25, mb.position - off)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_by(0.8, mb.position - off)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			_mouse_down = mb.pressed
			if mb.pressed:
				_press_pos = mb.position - off
				_press_moved = false
			elif not _press_moved:
				tap(mb.position - off)
		accept_event()
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		var mm := event as InputEventMouseMotion
		if _mouse_down:
			pan_by(mm.relative)
			if (mm.position - off).distance_to(_press_pos) > TAP_SLOP * _u():
				_press_moved = true
		accept_event()
	else:
		accept_event()


func _start_pinch() -> void:
	if _touches.size() >= 2:
		var ks := _touches.keys()
		_pinch_d = (_touches[ks[0]] as Vector2).distance_to(_touches[ks[1]])
		_pinch_zoom = zoom
		_press_moved = true


func _pinch() -> void:
	var ks := _touches.keys()
	var a: Vector2 = _touches[ks[0]]
	var b: Vector2 = _touches[ks[1]]
	var d := a.distance_to(b)
	if _pinch_d < 1.0:
		return
	var target := _pinch_zoom * d / _pinch_d
	zoom_by(target / zoom, (a + b) * 0.5)


## A tap on a place that is a destination routes there.
func tap(p: Vector2) -> void:
	var best := -1
	var bd := 26.0 * _u()
	for pl: Dictionary in minimap.places():
		var d := world_to_screen(pl["pos"]).distance_to(p)
		if d < bd and int(pl.get("destination", -1)) >= 0:
			bd = d
			best = int(pl["destination"])
	if mode == "teleport":
		var w := screen_to_world(p)
		close()
		teleport_requested.emit(w)
		return
	if best >= 0:
		minimap.set_destination(best)
		_route.queue_redraw()
		_marks.queue_redraw()


# ------------------------------------------------------------------ markers, legend

## Screen-space layer: places, destination flag, the truck, scale bar and legend.
class _Marks extends Control:
	var fm: WorldFullMap

	func _draw() -> void:
		var u := fm._u()
		var font := ThemeDB.fallback_font
		var fs := int(round(14.0 * u))
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0), false) # keeps the canvas item alive
		# places
		var dest_i := fm.minimap.dest_index
		for pl: Dictionary in fm.minimap.places():
			var p := fm.world_to_screen(pl["pos"])
			if not Rect2(Vector2.ZERO, size).grow(30.0 * u).has_point(p):
				continue
			var kind: String = pl["kind"]
			var col: Color = (KINDS.get(kind, ["", Color.WHITE]) as Array)[1]
			WorldFullMap.draw_place_icon(self, p, kind, col, 11.0 * u)
			var label := I18n.t(str(pl["name"]))
			# the names are drawn here (the map no longer shows IMAGE 3's printed names)
			if fm.zoom > fm._fit_zoom() * 1.6 or kind != "rest":
				var ts := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
				var tp := p + Vector2(14.0 * u, ts.y * 0.32)
				draw_rect(Rect2(tp - Vector2(3.0 * u, ts.y * 0.8), Vector2(ts.x + 6.0 * u, ts.y * 1.05)), Color(0, 0, 0, 0.5))
				draw_string(font, tp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.95))
			if int(pl.get("destination", -1)) == dest_i:
				draw_arc(p, 16.0 * u, 0.0, TAU, 32, WorldMinimap.C_ROUTE, 2.5 * u, true)
		# road numbers along the roads (shields in the road's colour), kept apart on screen
		var placed: Array[Vector2] = []
		var gap := 150.0 * u
		var lfs := int(round(13.0 * u))
		for lb: Array in fm.road_labels():
			var lp := fm.world_to_screen(lb[0])
			if not Rect2(Vector2.ZERO, size).grow(-20.0 * u).has_point(lp):
				continue
			var near := false
			for q in placed:
				if q.distance_to(lp) < gap:
					near = true
					break
			if near:
				continue
			placed.append(lp)
			var txt: String = lb[1]
			var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs)
			var rc := Rect2(lp - Vector2(ts.x * 0.5 + 5.0 * u, 10.0 * u), Vector2(ts.x + 10.0 * u, 20.0 * u))
			var bg: Color = {"highway": Color(0.1, 0.45, 0.2), "main": Color(0.15, 0.3, 0.75)}.get(lb[2], Color(0.95, 0.95, 0.92))
			var ink2 := Color.WHITE if lb[2] in ["highway", "main"] else Color(0.1, 0.1, 0.1)
			draw_rect(rc, bg)
			draw_rect(rc, Color(1, 1, 1, 0.9) if lb[2] in ["highway", "main"] else Color(0.2, 0.2, 0.2), false, 1.5 * u)
			draw_string(font, Vector2(rc.position.x + 5.0 * u, lp.y + ts.y * 0.32), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, ink2)
		# teleport mode: what to do, at the top
		if fm.mode == "teleport":
			var msg := I18n.t("Tap the map where you want to go")
			var mfs := int(round(20.0 * u))
			var ms := font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, mfs)
			var mr := Rect2(Vector2((size.x - ms.x) * 0.5 - 14.0 * u, 14.0 * u), Vector2(ms.x + 28.0 * u, 40.0 * u))
			draw_rect(mr, Color(0.05, 0.25, 0.6, 0.9))
			draw_string(font, Vector2(mr.position.x + 14.0 * u, mr.position.y + 27.0 * u), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, mfs, Color.WHITE)
		# destination flag
		if not fm.minimap.destination().is_empty():
			var dp := fm.world_to_screen(fm.minimap.destination_point())
			draw_line(dp, dp + Vector2(0, -30.0 * u), Color(0.1, 0.1, 0.1), 2.0 * u, true)
			draw_colored_polygon(PackedVector2Array([dp + Vector2(0, -30.0 * u), dp + Vector2(18.0 * u, -24.0 * u), dp + Vector2(0, -18.0 * u)]), WorldMinimap.C_ROUTE)
		# the truck: arrow along its heading (north up)
		var t3 := fm.minimap.truck.global_position
		var c := fm.world_to_screen(Vector2(t3.x, t3.z))
		var f := fm.minimap.truck_forward()
		var side := Vector2(-f.y, f.x)
		var a := 14.0 * u
		draw_circle(c, a * 1.25, Color(0.1, 0.35, 0.85, 0.25))
		var poly := PackedVector2Array([c + f * a, c - f * a * 0.7 + side * a * 0.75, c - f * a * 0.35, c - f * a * 0.7 - side * a * 0.75])
		draw_colored_polygon(poly, Color(1.0, 0.97, 0.9))
		draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]]), Color(0.1, 0.35, 0.85), 2.0 * u, true)
		# scale bar (bottom left, above the legend)
		var metres := _nice(120.0 * u / fm.zoom)
		var bar := metres * fm.zoom
		var bp := Vector2(16.0 * u, size.y - 16.0 * u)
		draw_line(bp, bp + Vector2(bar, 0), Color.WHITE, 3.0 * u)
		draw_line(bp, bp + Vector2(0, -6.0 * u), Color.WHITE, 2.0 * u)
		draw_line(bp + Vector2(bar, 0), bp + Vector2(bar, -6.0 * u), Color.WHITE, 2.0 * u)
		var st := ("%d m" % metres) if metres < 1000.0 else ("%.0f km" % (metres / 1000.0))
		draw_string(font, bp + Vector2(bar + 8.0 * u, 4.0 * u), st, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		# legend (top left)
		var rows := []
		var pictured := fm.minimap._tex_big != null
		if fm.mode == "routes":
			rows.append(["line", I18n.t("Roads"), WorldMinimap.C_IMG_ROAD["highway"]])
			rows.append(["line", I18n.t("Main road"), WorldMinimap.C_IMG_ROAD["main"]])
			rows.append(["line", I18n.t("Secondary road"), WorldMinimap.C_IMG_ROAD["secondary"]])
		elif pictured:
			# the legend of IMAGE 3: cities, villages, roads by class, then the game's own marks
			for k: String in ["city", "town"]:
				rows.append([k, I18n.t(str(KINDS[k][0])), KINDS[k][1]])
			rows.append(["line", I18n.t("Roads"), WorldMinimap.C_IMG_ROAD["highway"]])
			rows.append(["line", I18n.t("Main road"), WorldMinimap.C_IMG_ROAD["main"]])
			rows.append(["line", I18n.t("Secondary road"), WorldMinimap.C_IMG_ROAD["secondary"]])
			rows.append(["line", I18n.t("Dirt road"), WorldMinimap.C_IMG_ROAD["dirt"]])
			for k: String in ["fuel", "workshop", "construction"]:
				rows.append([k, I18n.t(str(KINDS[k][0])), KINDS[k][1]])
		else:
			for k: String in ["fuel", "rest", "town", "industrial", "viewpoint"]:
				rows.append([k, I18n.t(str(KINDS[k][0])), KINDS[k][1]])
		rows.append(["route", I18n.t("Route"), WorldMinimap.C_ROUTE])
		rows.append(["truck", I18n.t("Your truck"), Color(1.0, 0.97, 0.9)])
		var lw := 0.0
		for r: Array in rows:
			lw = maxf(lw, font.get_string_size(r[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		var lh := 22.0 * u
		var box := Rect2(Vector2(12.0 * u, 12.0 * u), Vector2(lw + 46.0 * u, lh * rows.size() + 34.0 * u))
		# over IMAGE 3 the legend looks like the picture's own: a white card with dark text
		var ink := Color(0.08, 0.08, 0.08) if pictured else Color(1, 1, 1, 0.95)
		draw_rect(box, Color(0.97, 0.97, 0.95, 0.94) if pictured else Color(0, 0, 0, 0.6))
		if pictured:
			draw_rect(box, Color(0.2, 0.2, 0.2), false, 1.5 * u)
		var title := I18n.t("Routes map") if fm.mode == "routes" else (I18n.t("Legend") if pictured else I18n.t("Full map"))
		draw_string(font, box.position + Vector2(10.0 * u, 20.0 * u), title, HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(16.0 * u)), ink)
		for i in rows.size():
			var r: Array = rows[i]
			var y := box.position.y + 34.0 * u + lh * (i + 0.5)
			var ic := Vector2(box.position.x + 18.0 * u, y)
			match r[0]:
				"route":
					draw_line(ic - Vector2(9.0 * u, 0), ic + Vector2(9.0 * u, 0), r[2], 4.0 * u)
				"line":
					draw_line(ic - Vector2(10.0 * u, 0), ic + Vector2(10.0 * u, 0), Color(0.15, 0.15, 0.15), 6.0 * u)
					draw_line(ic - Vector2(9.0 * u, 0), ic + Vector2(9.0 * u, 0), r[2], 4.0 * u)
				"truck":
					draw_colored_polygon(PackedVector2Array([ic + Vector2(0, -8.0 * u), ic + Vector2(6.0 * u, 6.0 * u), ic + Vector2(0, 3.0 * u), ic + Vector2(-6.0 * u, 6.0 * u)]), r[2])
				_:
					WorldFullMap.draw_place_icon(self, ic, r[0], r[2], 8.0 * u)
			draw_string(font, Vector2(box.position.x + 34.0 * u, y + fs * 0.35), r[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)

	static func _nice(m: float) -> float:
		var p := pow(10.0, floor(log(m) / log(10.0)))
		for k in [1.0, 2.0, 5.0, 10.0]:
			if k * p >= m:
				return k * p
		return 10.0 * p


## Round place icon with a white glyph for its kind (drawn, no font glyphs needed).
static func draw_place_icon(ci: CanvasItem, p: Vector2, kind: String, col: Color, r: float) -> void:
	ci.draw_circle(p + Vector2(0.5, 1.0) * r * 0.12, r * 1.08, Color(0, 0, 0, 0.45))
	ci.draw_circle(p, r, col)
	ci.draw_arc(p, r, 0.0, TAU, 24, Color(1, 1, 1, 0.85), maxf(1.0, r * 0.12), true)
	var w := Color(1, 1, 1)
	var g := r * 0.55
	match kind:
		"fuel": # pump: body and nozzle
			ci.draw_rect(Rect2(p + Vector2(-g * 0.7, -g * 0.8), Vector2(g * 1.0, g * 1.6)), w)
			ci.draw_rect(Rect2(p + Vector2(-g * 0.5, -g * 0.6), Vector2(g * 0.6, g * 0.45)), col)
			ci.draw_line(p + Vector2(g * 0.3, -g * 0.4), p + Vector2(g * 0.8, -g * 0.1), w, maxf(1.0, r * 0.14))
			ci.draw_line(p + Vector2(g * 0.8, -g * 0.1), p + Vector2(g * 0.8, g * 0.6), w, maxf(1.0, r * 0.14))
		"rest": # P
			ci.draw_rect(Rect2(p + Vector2(-g * 0.55, -g * 0.85), Vector2(g * 0.3, g * 1.7)), w)
			ci.draw_arc(p + Vector2(-g * 0.1, -g * 0.35), g * 0.45, -PI * 0.5, PI * 0.5, 12, w, maxf(1.0, g * 0.3))
		"town": # house
			ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -g), p + Vector2(g, -g * 0.1), p + Vector2(-g, -g * 0.1)]), w)
			ci.draw_rect(Rect2(p + Vector2(-g * 0.7, -g * 0.1), Vector2(g * 1.4, g * 0.95)), w)
		"industrial": # factory roof (saw-tooth) and chimney
			ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-g, g * 0.8), p + Vector2(-g, -g * 0.1), p + Vector2(-g * 0.35, -g * 0.55),
				p + Vector2(-g * 0.35, -g * 0.1), p + Vector2(g * 0.3, -g * 0.55), p + Vector2(g * 0.3, -g * 0.1), p + Vector2(g, -g * 0.1), p + Vector2(g, g * 0.8)]), w)
			ci.draw_rect(Rect2(p + Vector2(g * 0.55, -g), Vector2(g * 0.3, g * 0.9)), w)
		"workshop": # wrench: a handle and an open jaw
			ci.draw_line(p + Vector2(-g * 0.75, g * 0.75), p + Vector2(g * 0.2, -g * 0.2), w, maxf(1.5, r * 0.22))
			ci.draw_arc(p + Vector2(g * 0.4, -g * 0.4), g * 0.42, PI * 0.95, PI * 2.55, 10, w, maxf(1.5, r * 0.2))
		"construction": # warning triangle
			ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -g * 0.9), p + Vector2(g * 0.9, g * 0.7), p + Vector2(-g * 0.9, g * 0.7)]), Color(0.1, 0.1, 0.1))
			ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -g * 0.5), p + Vector2(g * 0.55, g * 0.5), p + Vector2(-g * 0.55, g * 0.5)]), col)
		"viewpoint": # mountain
			ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-g, g * 0.7), p + Vector2(-g * 0.2, -g * 0.7), p + Vector2(g * 0.25, 0), p + Vector2(g * 0.5, -g * 0.35), p + Vector2(g, g * 0.7)]), w)
