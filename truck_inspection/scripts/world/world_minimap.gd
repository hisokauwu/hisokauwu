## Circular GPS minimap (top right, clear of the driving controls): terrain, forests, fields and
## water from the region's own terrain arrays, the real roads (paved width, centre line, bridges,
## tunnels) and lay-bys, the truck as an arrow, and a red route to the current destination.
##
## Cheap on a phone: the map is drawn ONCE in world coordinates on a Node2D (redrawn only when the
## zoom changes); following the truck only moves / rotates / scales that node. The route is
## recomputed every ROUTE_EVERY s at most; the frame and the arrow redraw at REFRESH Hz.
##
## Touch: tap the map = zoom (3 levels); tap the N badge = heading-up / north-up;
## hold 0.6 s = next destination. Settings are saved in user://settings.cfg [minimap].
class_name WorldMinimap
extends Control

const BASE_SIZE := 145.0 ## diameter at 1280×720 (UiLayout units)
const MARGIN := 6.0 ## clear gap to any control (units)
const RING := 7.0 ## frame width (units)
const ZOOMS: Array[float] = [220.0, 450.0, 900.0] ## view radius (m)
const REFRESH := 20.0
const ROUTE_EVERY := 2.0
const OFF_ROUTE := 30.0 ## m: further than this from the route → recompute
const ARRIVED := 40.0 ## m from the destination → next destination
const HOLD := 0.6
const TEX_STRIDE := 2 ## terrain vertices per minimap texel
const SETTINGS := "user://settings.cfg"

const C_ROAD_EDGE := Color(0.16, 0.17, 0.18)
const C_ROAD := Color(0.47, 0.48, 0.5)
const C_HIGHWAY := Color(0.58, 0.57, 0.52)
const C_LINE := Color(0.95, 0.93, 0.85)
const C_TUNNEL := Color(0.2, 0.2, 0.22, 0.75)
const C_BRIDGE := Color(0.72, 0.7, 0.66)
const C_LOT := Color(0.42, 0.43, 0.45)
const C_WATER := Color(0.25, 0.47, 0.72)
const C_ROUTE := Color(0.93, 0.13, 0.12)

var region: WorldRegion
var controls: DrivingControls
var hud: WorldHud
var truck: Node3D

var zoom := 1
var heading_up := true
var destinations := []
var dest_index := 0
var route: Dictionary = {}
var route_cum := PackedFloat32Array() ## cumulative length along route["points"]
var remaining_m := 0.0
var planner: RoutePlanner

## state for the tests: the world point at the centre and the map rotation (rad)
var centre_world := Vector2.ZERO
var map_rotation := 0.0

var _mask: Control
var _content: _MapContent
var _route_layer: _RouteLayer
var _overlay: _Overlay
var _tex: ImageTexture
var _tex_rect := Rect2()
var _acc := 0.0
var _route_acc := 0.0
var _press_t := -1.0
var _press_pos := Vector2.ZERO
var _layout_acc := 0.0
var name_time := 4.0 ## s left showing the destination's name instead of the distance
var _last_vp := Vector2.ZERO


## Spanish names of the destinations (English keys, like I18n's table; registered beside it so
## the driving game's language files stay untouched).
const ES := {
	"Rest area": "Área de descanso",
	"Industrial park": "Polígono industrial",
	"Village": "Pueblo",
	"Viewpoint": "Mirador",
	"Truck stop": "Parador de camiones",
}
static var _tr_done := false


static func register_translations() -> void:
	if _tr_done:
		return
	var table := Translation.new()
	table.locale = "es"
	for k in ES:
		table.add_message(k, ES[k])
	TranslationServer.add_translation(table)
	_tr_done = true


func setup(p_region: WorldRegion, p_controls: DrivingControls, p_hud: WorldHud, p_truck: Node3D) -> void:
	register_translations()
	region = p_region
	controls = p_controls
	hud = p_hud
	truck = p_truck
	name = "WorldMinimap"
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false
	_load_settings()
	_mask = _CircleMask.new()
	_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	add_child(_mask)
	_content = _MapContent.new()
	_content.map = self
	_content.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_mask.add_child(_content)
	_route_layer = _RouteLayer.new()
	_route_layer.map = self
	_content.add_child(_route_layer)
	_overlay = _Overlay.new()
	_overlay.map = self
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)
	_build_texture()
	planner = RoutePlanner.new(region)
	destinations = region.def.destinations(region)
	dest_index = clampi(dest_index, 0, maxi(destinations.size() - 1, 0))
	relayout()
	update_now()
	update_route()


# ------------------------------------------------------------------ placement

## Diameter, top-left corner: the right-most free spot along the top edge, clear of every visible
## driving control, the dashboard and the clock.
func relayout() -> void:
	var vp := get_viewport_rect().size
	_last_vp = vp
	var r := place(vp, blocked_rects())
	position = r.position
	size = r.size
	_mask.position = Vector2.ZERO
	_mask.size = r.size
	_overlay.position = Vector2.ZERO
	_overlay.size = r.size
	_content.redraw_all()


func blocked_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if controls:
		for id in controls.element_ids():
			var e: Control = controls.elements[id]
			if e.visible:
				out.append(controls.element_rect(id))
	if hud:
		for b: Control in [hud.info, hud.speed_btn]:
			if b and b.visible:
				out.append(b.get_global_rect())
	return out


static func place(vp: Vector2, blocked: Array[Rect2]) -> Rect2:
	var u := UiLayout.unit(vp)
	var d := roundf(BASE_SIZE * u)
	var m := MARGIN * u
	var y := 8.0 * u
	while y < vp.y * 0.45:
		var x := vp.x - d - m
		while x > vp.x * 0.35:
			var r := Rect2(x, y, d, d)
			var free := true
			for b in blocked:
				if r.grow(m).intersects(b):
					free = false
					x = minf(x, b.position.x - m - d) + 1.0 # jump left of the obstacle
					break
			if free:
				return r
			x -= 1.0
		y += 10.0 * u
	return Rect2(vp.x - d - m, vp.y * 0.45, d, d)


func _has_point(p: Vector2) -> bool:
	return p.distance_to(size * 0.5) <= size.x * 0.5


# ------------------------------------------------------------------ update

func _process(delta: float) -> void:
	_layout_acc += delta
	if _layout_acc >= 0.5:
		_layout_acc = 0.0
		var vp := get_viewport_rect().size
		if vp != _last_vp or _layout_moved():
			relayout()
	if _press_t >= 0.0:
		_press_t += delta
		if _press_t >= HOLD:
			_press_t = -1.0
			next_destination()
	name_time = maxf(name_time - delta, 0.0)
	_acc += delta
	if _acc >= 1.0 / REFRESH:
		_acc = 0.0
		update_now()
	_route_acc += delta
	if _route_acc >= ROUTE_EVERY:
		_route_acc = 0.0
		_check_route()


func _layout_moved() -> bool:
	var r := place(get_viewport_rect().size, blocked_rects())
	return not r.position.is_equal_approx(position)


## Truck forward on the map (x, z).
func truck_forward() -> Vector2:
	var f := truck.global_transform.basis.z
	var v := Vector2(f.x, f.z)
	return v.normalized() if v.length() > 1e-4 else Vector2(0, -1)


func view_radius() -> float:
	return ZOOMS[zoom]


func px_per_m() -> float:
	return (size.x * 0.5 - RING * UiLayout.unit(get_viewport_rect().size)) / view_radius()


## Map transform from the truck's position and heading (no redraw of the map itself).
func update_now() -> void:
	if truck == null or size.x <= 0.0:
		return
	var p := truck.global_position
	centre_world = Vector2(p.x, p.z)
	var f := truck_forward()
	map_rotation = (-PI * 0.5 - f.angle()) if heading_up else 0.0
	var k := px_per_m()
	_content.transform = Transform2D(map_rotation, Vector2(k, k), 0.0, size * 0.5) * Transform2D(0.0, -centre_world)
	_update_remaining()
	_overlay.queue_redraw()


## Screen position (local) of a world point (x, z): for the tests and the overlay.
func world_to_local(w: Vector2) -> Vector2:
	return _content.transform * w


# ------------------------------------------------------------------ route

func destination() -> Dictionary:
	return destinations[dest_index] if dest_index < destinations.size() else {}


func destination_point() -> Vector2:
	var d := destination()
	if d.is_empty():
		return Vector2.ZERO
	var o := (d["road"] as RoadPath).frame_at(float(d["s"])).origin
	return Vector2(o.x, o.z)


func next_destination() -> void:
	if destinations.is_empty():
		return
	dest_index = (dest_index + 1) % destinations.size()
	name_time = 4.0
	_save_settings()
	update_route()


func update_route() -> void:
	route = {}
	route_cum = PackedFloat32Array()
	var d := destination()
	if d.is_empty() or truck == null:
		_route_layer.queue_redraw()
		return
	var here := planner.locate(truck.global_position)
	var r0: RoadPath = here[0]
	var s0: float = here[1]
	var t := r0.frame_at(s0)
	var fwd := 1 if truck.global_transform.basis.z.dot(t.basis.z) >= 0.0 else -1
	route = planner.route(r0, s0, fwd, d["road"], float(d["s"]))
	var pts: PackedVector2Array = route.get("points", PackedVector2Array())
	var acc := 0.0
	for i in pts.size():
		if i > 0:
			acc += pts[i].distance_to(pts[i - 1])
		route_cum.append(acc)
	_update_remaining()
	_route_layer.queue_redraw()


func _check_route() -> void:
	if destinations.is_empty():
		return
	if centre_world.distance_to(destination_point()) < ARRIVED:
		next_destination()
		return
	var pts: PackedVector2Array = route.get("points", PackedVector2Array())
	if pts.is_empty() or _nearest_route_index(pts)[1] > OFF_ROUTE:
		update_route()


func _nearest_route_index(pts: PackedVector2Array) -> Array:
	var bi := 0
	var bd := INF
	for i in pts.size():
		var d := pts[i].distance_squared_to(centre_world)
		if d < bd:
			bd = d
			bi = i
	return [bi, sqrt(bd)]


func _update_remaining() -> void:
	var pts: PackedVector2Array = route.get("points", PackedVector2Array())
	if pts.is_empty() or route_cum.is_empty():
		remaining_m = centre_world.distance_to(destination_point())
		return
	var bi: int = _nearest_route_index(pts)[0]
	remaining_m = route_cum[route_cum.size() - 1] - route_cum[bi]


# ------------------------------------------------------------------ input

func _gui_input(event: InputEvent) -> void:
	var pressed := false
	var released := false
	var pos := Vector2.ZERO
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		pressed = event.pressed
		released = not event.pressed
		pos = (event as InputEventMouseButton).position
	elif event is InputEventScreenTouch:
		pressed = event.pressed
		released = not event.pressed
		pos = (event as InputEventScreenTouch).position
	else:
		return
	accept_event()
	if pressed:
		_press_t = 0.0
		_press_pos = pos
	elif released and _press_t >= 0.0:
		_press_t = -1.0
		if _press_pos.distance_to(north_badge_pos()) < 18.0 * UiLayout.unit(get_viewport_rect().size):
			heading_up = not heading_up
		else:
			zoom = (zoom + 1) % ZOOMS.size()
			_content.redraw_all()
		_save_settings()
		update_now()


func north_badge_pos() -> Vector2:
	var r := size.x * 0.5 - RING * UiLayout.unit(get_viewport_rect().size) * 0.5
	return size * 0.5 + Vector2(0, -1).rotated(map_rotation) * r


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		zoom = clampi(int(cfg.get_value("minimap", "zoom", zoom)), 0, ZOOMS.size() - 1)
		heading_up = bool(cfg.get_value("minimap", "heading_up", heading_up))
		dest_index = int(cfg.get_value("minimap", "destination", dest_index))


func _save_settings() -> void:
	if "--worldtest" in OS.get_cmdline_user_args():
		return # the tests do not touch the player's settings
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("minimap", "zoom", zoom)
	cfg.set_value("minimap", "heading_up", heading_up)
	cfg.set_value("minimap", "destination", dest_index)
	cfg.save(SETTINGS)


# ------------------------------------------------------------------ terrain texture

func _build_texture() -> void:
	var t := region.terrain
	var n := t.n
	var m := (n - 1) / TEX_STRIDE + 1
	var img := Image.create(m, m, false, Image.FORMAT_RGB8)
	var grass := Color(0.43, 0.55, 0.31)
	var forest := Color(0.17, 0.33, 0.17)
	var crop := Color(0.72, 0.66, 0.38)
	var rock := Color(0.55, 0.53, 0.5)
	var snow := Color(0.92, 0.93, 0.95)
	var tl := region.def.treeline
	var sh := region.def.snow_height
	var sp := t.spacing * TEX_STRIDE
	for jj in m:
		var j := mini(jj * TEX_STRIDE, n - 1)
		for ii in m:
			var i := mini(ii * TEX_STRIDE, n - 1)
			var k := j * n + i
			var h := t.heights[k]
			var c := grass
			c = c.lerp(rock, clampf((h - tl) / 60.0, 0.0, 1.0))
			if h > sh:
				c = snow
			c = c.lerp(forest, clampf(t.forest[k], 0.0, 1.0) * 0.85)
			c = c.lerp(crop, clampf(t.field[k], 0.0, 1.0) * 0.8)
			c = c.lerp(C_WATER, clampf(t.wet[k] * 1.4 - 0.4, 0.0, 1.0))
			# hillshade (light from the north-west)
			var hx := t.heights[j * n + mini(i + TEX_STRIDE, n - 1)] - h
			var hz := t.heights[mini(j + TEX_STRIDE, n - 1) * n + i] - h
			var shade := clampf(1.0 + (-hx - hz) / sp * 0.9, 0.7, 1.2)
			img.set_pixel(ii, jj, Color(c.r * shade, c.g * shade, c.b * shade))
	_tex = ImageTexture.create_from_image(img)
	var span := float((m - 1) * TEX_STRIDE) * t.spacing
	_tex_rect = Rect2(t.origin - Vector2(sp, sp) * 0.5, Vector2(span, span) + Vector2(sp, sp))


# ------------------------------------------------------------------ drawing layers

class _CircleMask extends Control:
	func _draw() -> void:
		draw_circle(size * 0.5, size.x * 0.5, Color(1, 1, 1, 1))


## Everything that does not move: terrain, water, lay-bys, roads. World coordinates (x, z).
class _MapContent extends Node2D:
	var map: WorldMinimap
	var _polys := [] ## per road: _road_points(), built on the first draw

	func redraw_all() -> void:
		queue_redraw()
		if map._route_layer:
			map._route_layer.queue_redraw()

	func _draw() -> void:
		var reg := map.region
		var k := map.px_per_m()
		if k <= 0.0:
			return
		var px := 1.0 / k # one pixel in metres
		draw_rect(Rect2(-1e5, -1e5, 2e5, 2e5), Color(0.3, 0.36, 0.25))
		draw_texture_rect(map._tex, map._tex_rect, false)
		for lake: Dictionary in reg.def.lakes():
			var c: Vector2 = lake["centre"]
			var rr: Vector2 = lake["radii"]
			var poly := PackedVector2Array()
			for q in 40:
				var a := TAU * q / 40.0
				poly.append(c + Vector2(cos(a) * rr.x, sin(a) * rr.y))
			draw_colored_polygon(poly, C_WATER)
		for rv: Dictionary in reg.def.rivers():
			var pts := PackedVector2Array()
			for p: Vector3 in rv["points"]:
				pts.append(Vector2(p.x, p.z))
			draw_polyline(pts, C_WATER, maxf(float(rv["width"]) * 0.8, 2.0 * px))
		for lb: Dictionary in reg.lay_bys:
			if not lb.has("frame"):
				continue
			var fr: Transform3D = lb["frame"]
			var dep: float = lb["depth"]
			var ln: float = float(lb["s1"]) - float(lb["s0"])
			var poly := PackedVector2Array()
			for uv: Vector2 in [Vector2(0, 0), Vector2(dep, 0), Vector2(dep, ln), Vector2(0, ln)]:
				var p := fr.origin + fr.basis.x * uv.x + fr.basis.z * uv.y
				poly.append(Vector2(p.x, p.z))
			draw_colored_polygon(poly, C_LOT)
		# roads: dark edge, then asphalt, then bridges / tunnels, then the centre line
		if _polys.size() != reg.roads.size():
			_polys.clear()
			for r in reg.roads:
				_polys.append(_road_points(r))
		var polys := _polys
		for q in reg.roads.size():
			var r: RoadPath = reg.roads[q]
			var w := r.profile.paved_half_width() * 2.0
			draw_polyline(polys[q][0], C_ROAD_EDGE, maxf(w + 3.0, 5.0 * px))
		for q in reg.roads.size():
			var r: RoadPath = reg.roads[q]
			var w := r.profile.paved_half_width() * 2.0
			var col := C_HIGHWAY if r.id == "highway" else C_ROAD
			draw_polyline(polys[q][0], col, maxf(w, 3.4 * px))
			for seg: PackedVector2Array in polys[q][1]:
				draw_polyline(seg, C_BRIDGE, maxf(w, 3.4 * px))
			for seg: PackedVector2Array in polys[q][2]:
				draw_polyline(seg, C_TUNNEL, maxf(w + 3.0, 5.0 * px))
		# lane markings where the road is wide enough on screen to show them
		for q in reg.roads.size():
			var w := (reg.roads[q] as RoadPath).profile.paved_half_width() * 2.0
			var dashes: PackedVector2Array = polys[q][3]
			if w * k >= 3.0 and dashes.size() >= 2:
				draw_multiline(dashes, C_LINE, maxf(0.3, 0.7 * px))

	## [whole polyline, bridge segments, tunnel segments, centre-line dashes (pairs)]
	func _road_points(r: RoadPath) -> Array:
		var step := 6.0
		var n := maxi(int(r.length / step), 2)
		var pts := PackedVector2Array()
		var flags := PackedInt32Array()
		var ri := 0
		for q in n + 1:
			var s := r.length * q / n
			var o := r.frame_at(minf(s, r.length - 0.01) if r.closed else s).origin
			pts.append(Vector2(o.x, o.z))
			while ri < r.rows() - 1 and r.row_s[ri + 1] <= s:
				ri += 1
			flags.append(r.row_flags[ri])
		var bridges := []
		var tunnels := []
		for which: int in [RoadPath.BRIDGE, RoadPath.TUNNEL]:
			var cur := PackedVector2Array()
			for q in pts.size():
				if flags[q] & which:
					cur.append(pts[q])
				elif cur.size() > 0:
					cur.append(pts[q])
					if cur.size() >= 2:
						(bridges if which == RoadPath.BRIDGE else tunnels).append(cur)
					cur = PackedVector2Array()
			if cur.size() >= 2:
				(bridges if which == RoadPath.BRIDGE else tunnels).append(cur)
		var dashes := PackedVector2Array()
		var dash := 0
		for q in pts.size() - 1:
			if flags[q] & RoadPath.TUNNEL:
				continue
			if dash % 2 == 0:
				dashes.append(pts[q])
				dashes.append(pts[q + 1])
			dash += 1
		return [pts, bridges, tunnels, dashes]


## The route and the destination marker (redrawn when the route changes).
class _RouteLayer extends Node2D:
	var map: WorldMinimap

	func _draw() -> void:
		var k := map.px_per_m()
		if k <= 0.0:
			return
		var px := 1.0 / k
		var pts: PackedVector2Array = map.route.get("points", PackedVector2Array())
		if pts.size() >= 2:
			draw_polyline(pts, Color(0.35, 0.0, 0.0, 0.8), 6.0 * px)
			draw_polyline(pts, C_ROUTE, 3.6 * px)
		if not map.destination().is_empty():
			var d := map.destination_point()
			draw_circle(d, 7.0 * px, Color(0.15, 0.0, 0.0))
			draw_circle(d, 5.5 * px, C_ROUTE)
			draw_circle(d, 2.2 * px, Color(1, 1, 1))


## Frame, player arrow, north badge, distance to the destination (screen space, redrawn at REFRESH Hz).
class _Overlay extends Control:
	var map: WorldMinimap

	func _draw() -> void:
		var u := UiLayout.unit(map.get_viewport_rect().size)
		var c := size * 0.5
		var r := size.x * 0.5
		var ring := RING * u
		# dark metallic ring: shadow, body, a bright bevel on top, a dark inner lip
		draw_arc(c, r - ring * 0.5, 0.0, TAU, 72, Color(0.05, 0.06, 0.07, 0.8), ring + 2.0 * u, true)
		draw_arc(c, r - ring * 0.5, 0.0, TAU, 72, Color(0.22, 0.24, 0.26, 0.92), ring, true)
		draw_arc(c, r - ring * 0.3, PI * 1.05, PI * 1.95, 36, Color(0.75, 0.77, 0.8, 0.55), ring * 0.25, true)
		draw_arc(c, r - ring * 0.7, PI * 0.05, PI * 0.95, 36, Color(0.45, 0.47, 0.5, 0.35), ring * 0.2, true)
		draw_arc(c, r - ring, 0.0, TAU, 72, Color(0.02, 0.02, 0.03, 0.9), 1.2 * u, true)
		# player arrow
		var f := map.truck_forward().rotated(map.map_rotation)
		var side := Vector2(-f.y, f.x)
		var a := 9.0 * u
		var tip := c + f * a
		var poly := PackedVector2Array([tip, c - f * a * 0.7 + side * a * 0.75, c - f * a * 0.35, c - f * a * 0.7 - side * a * 0.75])
		var shadow := PackedVector2Array()
		for p in poly:
			shadow.append(p + Vector2(0.8, 1.2) * u)
		draw_colored_polygon(shadow, Color(0, 0, 0, 0.45))
		draw_colored_polygon(poly, Color(1.0, 0.97, 0.9))
		draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]]), Color(0.1, 0.35, 0.85), 1.6 * u, true)
		# north badge on the ring
		var font := ThemeDB.fallback_font
		var nb := map.north_badge_pos()
		draw_circle(nb, 7.5 * u, Color(0.08, 0.09, 0.1, 0.95))
		draw_arc(nb, 7.5 * u, 0.0, TAU, 24, Color(0.7, 0.72, 0.75, 0.8), 1.0 * u, true)
		var fs := int(round(10.0 * u))
		var tw := font.get_string_size("N", HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(font, nb + Vector2(-tw.x * 0.5, tw.y * 0.32), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
				Color(1, 0.35, 0.3) if map.heading_up else Color(1, 1, 1))
		# distance to the destination, bottom of the circle
		if not map.destination().is_empty():
			var txt := "%.1f km" % (map.remaining_m / 1000.0)
			if map.name_time > 0.0:
				txt = I18n.t(str(map.destination()["name"]))
			var fs2 := int(round(10.0 * u))
			var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2)
			var bp := c + Vector2(0, r - ring - 9.0 * u)
			draw_rect(Rect2(bp - Vector2(ts.x * 0.5 + 4.0 * u, ts.y * 0.5 + 1.0 * u), Vector2(ts.x + 8.0 * u, ts.y + 2.0 * u)), Color(0, 0, 0, 0.55))
			draw_string(font, bp + Vector2(-ts.x * 0.5, ts.y * 0.3), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(1, 1, 1, 0.95))
