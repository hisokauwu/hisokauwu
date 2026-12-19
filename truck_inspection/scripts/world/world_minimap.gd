## Circular GPS minimap (top right, clear of the driving controls): terrain, forests, fields and
## water from the region's own terrain arrays, the real roads (paved width, centre line, bridges,
## tunnels) and lay-bys, the truck as an arrow, and a red route to the current destination.
##
## Cheap on a phone: the map is drawn ONCE in world coordinates on a Node2D (redrawn only when the
## zoom changes); following the truck only moves / rotates / scales that node. The route is
## recomputed every ROUTE_EVERY s at most; the frame and the arrow redraw at REFRESH Hz.
##
## Route progress: the truck is projected onto the route's segments within PROGRESS_WINDOW m ahead
## of its last position on it (never backwards, so a route that passes close to itself cannot make
## it jump); the driven part is not drawn, the red line starts at that projection. The full map
## draws the same route layer, so both always show the same remaining route.
##
## Edge: no hard frame – the map fades out over its outer FEATHER share of the radius (an alpha mask,
## the map itself is not blurred) over a soft dark halo, so it blends into the scene.
##
## Touch: tap the map = zoom (3 levels); tap the N badge = heading-up / north-up; tap the map badge
## (lower left of the circle) = full map (WorldFullMap); hold 0.6 s = next destination.
## Settings are saved in user://settings.cfg [minimap].
class_name WorldMinimap
extends Control

signal full_map_requested

const BASE_SIZE := 145.0 ## diameter at 1280×720 (UiLayout units)
const MARGIN := 6.0 ## clear gap to any control (units)
const RING := 7.0 ## edge band (units): the north badge sits on it; the map scale leaves it out
const FEATHER := 0.13 ## outer share of the radius over which the map fades out
const HALO := 0.06 ## the soft dark halo reaches this share of the radius beyond the circle
const MAP_BADGE_R := 10.0 ## full-map badge radius (units); its touch target is twice as large
const ZOOMS: Array[float] = [220.0, 450.0, 900.0] ## view radius (m)
const REFRESH := 20.0
const ROUTE_EVERY := 2.0
const OFF_ROUTE := 30.0 ## m: further than this from the route → recompute
const ARRIVED := 40.0 ## m from the destination → next destination
const PROGRESS_WINDOW := 300.0 ## m of route ahead of the last progress searched for the truck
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
## road colours of IMAGE 3 (used over a region's own map pictures)
const C_IMG_ROAD := {"highway": Color(0.98, 0.5, 0.08), "main": Color(1.0, 0.76, 0.12), "secondary": Color(0.97, 0.97, 0.95), "rural": Color(0.9, 0.88, 0.82), "dirt": Color(0.72, 0.56, 0.36)}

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
var route_along := 0.0 ## m of the route already driven (only grows until the route is recomputed)
var route_seg := 0 ## segment of route["points"] the truck is projected onto
var route_proj := Vector2.ZERO ## the truck's projection onto the route (where the red line starts)
var route_off := 0.0 ## m from the truck to that projection
var planner: RoutePlanner

## state for the tests: the world point at the centre and the map rotation (rad)
var centre_world := Vector2.ZERO
var map_rotation := 0.0

var _mask: Control
var _halo: Control
var _content: _MapContent
var _route_layer: _RouteLayer
var _overlay: _Overlay
var _tex: Texture2D
var _tex_big: Texture2D = null ## the full map's picture (a region with its own map pictures)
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
	"Fuel": "Gasolinera",
	"Truck workshop": "Taller de camiones",
	"Dirt road": "Camino de tierra",
	"Construction zone": "Zona de construcción",
	"Zona de construcción": "Zona de construcción",
	"Route": "Ruta",
	"Your truck": "Tu camión",
	"Full map": "Mapa completo",
	"City": "Ciudad",
	"Roads": "Autopista",
	"Main road": "Carretera nacional",
	"Secondary road": "Carretera secundaria",
	"Mountain pass": "Puerto de montaña",
	"Legend": "Leyenda",
	"Routes map": "Mapa de rutas",
	"Tap the map where you want to go": "Toca el mapa donde quieras ir",
	"Teleport": "Teletransporte",
	"TELEPORT…": "TELETRANSPORTE…",
	"ROUTES MAP": "MAPA DE RUTAS",
	"Teleported": "Teletransportado",
	"Teleporting": "Teletransportando",
	"Loading": "Cargando",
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
	_halo = _Halo.new()
	_halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_halo)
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
	_halo.position = Vector2.ZERO
	_halo.size = r.size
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
	_poll_reroute()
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
	var before := route_along
	_update_remaining()
	if route_along > before + 0.25:
		_route_layer.queue_redraw()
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


## (round 21) The route recomputed on a worker thread when the truck has left it (_check_route,
## every ROUTE_EVERY s while off the route, as before): finding the road under the truck (every
## sample of every road) and the shortest way (Dijkstra over the whole road graph) took 20–40 ms on
## the main thread of the test PC, a frame of 100–200 ms on a phone, every 2 s for as long as the
## player drove off the suggested route. The route found is put in place when the thread is done
## (a few frames later), exactly as update_route() would; a change of destination meanwhile (or
## update_route() itself, which still works at once) drops the thread's result.
static var async_reroute := true
var _route_task := -1
var _route_task_out := {}
var _route_gen := 0 ## bumped by every route put in place: a thread started before is stale


func _start_reroute() -> void:
	if _route_task >= 0:
		return
	var d := destination()
	if d.is_empty() or truck == null:
		update_route()
		return
	var pos := truck.global_position
	var bz := truck.global_transform.basis.z
	var gen := _route_gen
	var pl := planner
	_route_task_out = {}
	_route_task = WorkerThreadPool.add_task(func() -> void:
		var here := pl.locate(pos)
		var r0: RoadPath = here[0]
		var s0: float = here[1]
		var fwd := 1 if bz.dot(r0.frame_at(s0).basis.z) >= 0.0 else -1
		_route_task_out = {"gen": gen, "pos": pos, "route": pl.route(r0, s0, fwd, d["road"], float(d["s"]))}, true, "minimap route") # high priority: ahead of queued sector jobs


func _poll_reroute() -> void:
	if _route_task < 0 or not WorkerThreadPool.is_task_completed(_route_task):
		return
	WorkerThreadPool.wait_for_task_completion(_route_task)
	_route_task = -1
	var res := _route_task_out
	_route_task_out = {}
	if res.is_empty() or int(res["gen"]) != _route_gen:
		return
	_apply_route(res["route"], res["pos"])


func _exit_tree() -> void:
	if _route_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_route_task)
		_route_task = -1


func update_route() -> void:
	_route_gen += 1
	route = {}
	route_cum = PackedFloat32Array()
	route_along = 0.0
	route_seg = 0
	route_off = 0.0
	if truck != null: # the route starts where the truck is now, even before the next frame
		centre_world = Vector2(truck.global_position.x, truck.global_position.z)
	route_proj = centre_world
	var d := destination()
	if d.is_empty() or truck == null:
		_route_layer.queue_redraw()
		return
	var here := planner.locate(truck.global_position)
	var r0: RoadPath = here[0]
	var s0: float = here[1]
	var t := r0.frame_at(s0)
	var fwd := 1 if truck.global_transform.basis.z.dot(t.basis.z) >= 0.0 else -1
	_apply_route(planner.route(r0, s0, fwd, d["road"], float(d["s"])), truck.global_position)


## Puts a route in place (found here or on the worker thread): its lengths, the progress along it.
func _apply_route(r: Dictionary, from: Vector3) -> void:
	_route_gen += 1
	route = r
	route_cum = PackedFloat32Array()
	route_along = 0.0
	route_seg = 0
	route_off = 0.0
	centre_world = Vector2(from.x, from.z) if truck == null else Vector2(truck.global_position.x, truck.global_position.z)
	route_proj = centre_world
	var pts: PackedVector2Array = route.get("points", PackedVector2Array())
	var acc := 0.0
	for i in pts.size():
		if i > 0:
			acc += pts[i].distance_to(pts[i - 1])
		route_cum.append(acc)
	if pts.size() > 0:
		route_proj = pts[0]
	_update_remaining()
	_route_layer.queue_redraw()


func _check_route() -> void:
	if destinations.is_empty():
		return
	if centre_world.distance_to(destination_point()) < ARRIVED:
		next_destination()
		return
	var pts: PackedVector2Array = route.get("points", PackedVector2Array())
	if pts.is_empty():
		update_route()
		return
	_update_remaining()
	if route_off > OFF_ROUTE:
		if async_reroute:
			_start_reroute()
		else:
			update_route()


func _update_remaining() -> void:
	var pts: PackedVector2Array = route.get("points", PackedVector2Array())
	if pts.size() < 2 or route_cum.size() != pts.size():
		remaining_m = centre_world.distance_to(destination_point())
		route_proj = centre_world
		return
	_update_progress(pts)
	remaining_m = maxf(route_cum[route_cum.size() - 1] - route_along, 0.0)


## Projects the truck onto the route segments from route_seg up to PROGRESS_WINDOW m ahead of the
## last progress; the nearest projection that is not behind the last progress becomes the new one.
func _update_progress(pts: PackedVector2Array) -> void:
	var best := _project(pts, PROGRESS_WINDOW)
	if best[0] > OFF_ROUTE:
		# not on the next stretch (placed elsewhere, or a short cut): the rest of the route ahead
		var far := _project(pts, INF)
		if far[0] < best[0]:
			best = far
	var best_d: float = best[0]
	var best_i: int = best[1]
	var best_a: float = best[2]
	var best_p: Vector2 = best[3]
	if best_d > OFF_ROUTE:
		# off the route: nothing is erased; _check_route recomputes it
		route_off = minf(best_d, centre_world.distance_to(route_proj))
		return
	route_seg = best_i
	route_along = best_a
	route_proj = best_p
	route_off = best_d


## Nearest projection of the truck onto the route segments from route_seg up to `ahead` m past
## the last progress, never behind it: [distance, segment, metres along, point].
func _project(pts: PackedVector2Array, ahead: float) -> Array:
	var out: Array = [INF, route_seg, route_along, route_proj]
	var i := clampi(route_seg, 0, pts.size() - 2)
	while i < pts.size() - 1 and route_cum[i] <= route_along + ahead:
		var a := pts[i]
		var ab := pts[i + 1] - a
		var l2 := ab.length_squared()
		var l := sqrt(l2)
		var t := clampf((centre_world - a).dot(ab) / l2, 0.0, 1.0) if l2 > 1e-6 else 0.0
		# never behind the progress already made: on the segment that holds it, hold there
		if route_cum[i] + t * l < route_along and l > 1e-3:
			t = clampf((route_along - route_cum[i]) / l, 0.0, 1.0)
		var q := a + ab * t
		var along := route_cum[i] + t * l
		var d := q.distance_to(centre_world)
		if along >= route_along - 0.01 and d < float(out[0]) - 0.01:
			out = [d, i, maxf(along, route_along), q]
		i += 1
	return out


## The part of the route still to drive: from the truck's projection to the destination.
func remaining_points() -> PackedVector2Array:
	var pts: PackedVector2Array = route.get("points", PackedVector2Array())
	if pts.size() < 2 or route_cum.size() != pts.size():
		return pts
	var out := PackedVector2Array([route_proj])
	for k in range(route_seg + 1, pts.size()):
		out.append(pts[k])
	return out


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
		var u := UiLayout.unit(get_viewport_rect().size)
		if _press_pos.distance_to(map_badge_pos()) < MAP_BADGE_R * 2.0 * u:
			full_map_requested.emit()
			return
		if _press_pos.distance_to(north_badge_pos()) < 18.0 * u:
			heading_up = not heading_up
		else:
			zoom = (zoom + 1) % ZOOMS.size()
			_content.redraw_all()
		_save_settings()
		update_now()


func north_badge_pos() -> Vector2:
	var r := size.x * 0.5 - RING * UiLayout.unit(get_viewport_rect().size) * 0.5
	return size * 0.5 + Vector2(0, -1).rotated(map_rotation) * r


## Full-map badge: fixed at the lower left of the circle, on the edge band.
func map_badge_pos() -> Vector2:
	var r := size.x * 0.5 - RING * UiLayout.unit(get_viewport_rect().size) * 0.5 - MAP_BADGE_R * 0.4 * UiLayout.unit(get_viewport_rect().size)
	return size * 0.5 + Vector2(-0.7071, 0.7071) * r


## Places for the full map (and its legend): the region's own list.
func places() -> Array:
	return region.def.map_places(region)


func set_destination(i: int) -> void:
	if i < 0 or i >= destinations.size():
		return
	dest_index = i
	name_time = 4.0
	_save_settings()
	update_route()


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
	# a region with its own map pictures (the Swiss map: IMAGE 1 under the minimap, IMAGE 3 with
	# its names and legend as the full map), in the same coordinates as the 3D world
	if region.has_method("map_texture"):
		_tex = region.map_texture(false)
		_tex_big = region.map_texture(true)
		_tex_rect = region.map_rect()
		return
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

## Alpha mask of the map: opaque inside, fading to nothing over the outer FEATHER of the radius.
## One 128² radial gradient texture, shared; the map under it is not blurred.
class _CircleMask extends Control:
	static var _tex: GradientTexture2D

	static func feather_texture() -> GradientTexture2D:
		if _tex == null:
			var g := Gradient.new()
			g.set_color(0, Color(1, 1, 1, 1))
			g.set_color(1, Color(1, 1, 1, 0))
			g.add_point(1.0 - FEATHER, Color(1, 1, 1, 1))
			g.add_point(1.0 - FEATHER * 0.45, Color(1, 1, 1, 0.55))
			_tex = GradientTexture2D.new()
			_tex.gradient = g
			_tex.fill = GradientTexture2D.FILL_RADIAL
			_tex.fill_from = Vector2(0.5, 0.5)
			_tex.fill_to = Vector2(1.0, 0.5)
			_tex.width = 128
			_tex.height = 128
		return _tex

	func _draw() -> void:
		draw_texture_rect(feather_texture(), Rect2(Vector2.ZERO, size), false)


## Soft dark halo behind the map (keeps it readable over a bright sky), fading out past the edge.
class _Halo extends Control:
	static var _tex: GradientTexture2D

	func _draw() -> void:
		if _tex == null:
			var g := Gradient.new()
			g.set_color(0, Color(0, 0, 0, 0.32))
			g.set_color(1, Color(0, 0, 0, 0))
			g.add_point(0.8, Color(0, 0, 0, 0.3))
			_tex = GradientTexture2D.new()
			_tex.gradient = g
			_tex.fill = GradientTexture2D.FILL_RADIAL
			_tex.fill_from = Vector2(0.5, 0.5)
			_tex.fill_to = Vector2(1.0, 0.5)
			_tex.width = 128
			_tex.height = 128
		var grow := size.x * 0.5 * HALO
		draw_texture_rect(_tex, Rect2(-Vector2(grow, grow), size + Vector2(grow, grow) * 2.0), false)


## Everything that does not move: terrain, water, lay-bys, roads. World coordinates (x, z).
class _MapContent extends Node2D:
	var map: WorldMinimap
	var big := false ## the full map: draws the region's big picture (IMAGE 3) when it has one
	var k_override := 0.0 ## px per m when used by the full map (0 = the minimap's own)
	var routes_only := false ## the routes map: roads only, over a see-through background
	var _polys := [] ## per road: _road_points(), built on the first draw

	func redraw_all() -> void:
		queue_redraw()
		if map._route_layer:
			map._route_layer.queue_redraw()

	func _draw() -> void:
		var reg := map.region
		var k := k_override if k_override > 0.0 else map.px_per_m()
		if k <= 0.0:
			return
		var px := 1.0 / k # one pixel in metres
		var pictured := map._tex_big != null
		if not routes_only:
			# the full map draws the landscape colours (IMAGE 1 without its symbols) under the game's
			# own roads, like the minimap: IMAGE 3's painted roads did not lie exactly on the roads
			# of the 3D world and showed as a second, offset road network
			draw_rect(Rect2(-1e5, -1e5, 2e5, 2e5), Color(0.3, 0.36, 0.25))
			draw_texture_rect(map._tex, map._tex_rect, false)
		for lake: Dictionary in ([] if routes_only else reg.def.lakes()):
			var c: Vector2 = lake["centre"]
			var rr: Vector2 = lake["radii"]
			var poly := PackedVector2Array()
			for q in 40:
				var a := TAU * q / 40.0
				poly.append(c + Vector2(cos(a) * rr.x, sin(a) * rr.y))
			draw_colored_polygon(poly, C_WATER)
		for rv: Dictionary in ([] if routes_only else reg.def.rivers()):
			var pts := PackedVector2Array()
			for p: Vector3 in rv["points"]:
				pts.append(Vector2(p.x, p.z))
			draw_polyline(pts, C_WATER, maxf(float(rv["width"]) * 0.8, 2.0 * px))
		for lb: Dictionary in ([] if routes_only else reg.lay_bys):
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
			draw_polyline(polys[q][0], C_ROAD_EDGE, maxf(w + 3.0, (_min_px(r) + 2.4) * px))
		for q in reg.roads.size():
			var r: RoadPath = reg.roads[q]
			var w := r.profile.paved_half_width() * 2.0
			var col := C_HIGHWAY if r.id == "highway" else C_ROAD
			if pictured:
				col = C_IMG_ROAD.get(r.profile.name, C_ROAD)
			draw_polyline(polys[q][0], col, maxf(w, _min_px(r) * px))
			for seg: PackedVector2Array in polys[q][1]:
				draw_polyline(seg, C_BRIDGE if not pictured else col.darkened(0.15), maxf(w, _min_px(r) * px))
			for seg: PackedVector2Array in polys[q][2]:
				draw_polyline(seg, C_TUNNEL, maxf(w + 3.0, (_min_px(r) + 2.4) * px))
		# lane markings where the road is wide enough on screen to show them
		for q in reg.roads.size():
			var w := (reg.roads[q] as RoadPath).profile.paved_half_width() * 2.0
			var dashes: PackedVector2Array = polys[q][3]
			if w * k >= 3.0 and dashes.size() >= 2:
				draw_multiline(dashes, C_LINE, maxf(0.3, 0.7 * px))
			# divided roads: the median barrier as a solid line (open at the junctions)
			if w * k >= 3.0:
				for seg: PackedVector2Array in polys[q][4]:
					draw_polyline(seg, C_LINE, maxf(0.4, 0.9 * px))

	## Smallest drawn width of a road on screen, in pixels: on the full and routes maps the road
	## classes stay readable when zoomed out (highway widest); the minimap keeps 3.4 px.
	func _min_px(r: RoadPath) -> float:
		if not big:
			return 3.4
		match r.profile.name:
			"highway":
				return 7.0
			"main":
				return 5.5
			"secondary":
				return 4.2
		return 3.4

	## [whole polyline, bridge segments, tunnel segments, lane-line dashes (pairs), median segments]
	## Undivided roads dash the centre line; divided roads dash the lane dividers of each
	## direction and draw the median barrier as solid segments.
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
		var p := r.profile
		var lats: Array[float] = []
		if p.median > 0.0:
			for kk in range(1, p.lanes_per_side):
				var d := p.median_edge() + kk * p.lane_width
				lats.append_array([-d, d])
		else:
			lats.append(0.0)
		var dashes := PackedVector2Array()
		for lat in lats:
			var line := pts
			if lat != 0.0:
				line = PackedVector2Array()
				for q in n + 1:
					var s := r.length * q / n
					var o := r.frame_at(minf(s, r.length - 0.01) if r.closed else s, lat).origin
					line.append(Vector2(o.x, o.z))
			var dash := 0
			for q in line.size() - 1:
				if flags[q] & RoadPath.TUNNEL:
					continue
				if dash % 2 == 0:
					dashes.append(line[q])
					dashes.append(line[q + 1])
				dash += 1
		var median := []
		if p.median_barrier:
			var cur := PackedVector2Array()
			for q in pts.size():
				if not (flags[q] & RoadPath.NO_MEDIAN):
					cur.append(pts[q])
				else:
					if cur.size() >= 2:
						median.append(cur)
					cur = PackedVector2Array()
			if cur.size() >= 2:
				median.append(cur)
		return [pts, bridges, tunnels, dashes, median]


## The route and the destination marker (redrawn when the route changes).
class _RouteLayer extends Node2D:
	var map: WorldMinimap
	var k_override := 0.0

	func _draw() -> void:
		var k := k_override if k_override > 0.0 else map.px_per_m()
		if k <= 0.0:
			return
		var px := 1.0 / k
		var pts := map.remaining_points()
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
		# no frame: the edge is the feathered mask (_CircleMask) over the halo (_Halo)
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
		# full-map badge (lower left)
		var mb := map.map_badge_pos()
		var br := MAP_BADGE_R * u
		draw_circle(mb + Vector2(0.6, 1.0) * u, br, Color(0, 0, 0, 0.35))
		draw_circle(mb, br, Color(0.08, 0.09, 0.1, 0.92))
		draw_arc(mb, br, 0.0, TAU, 24, Color(0.7, 0.72, 0.75, 0.8), 1.0 * u, true)
		# folded-map glyph: three panels
		var gw := br * 1.1
		var gh := br * 0.9
		var tl := mb - Vector2(gw, gh) * 0.5
		var pw := gw / 3.0
		for q in 3:
			var x0 := tl.x + pw * q
			var dy := gh * 0.12 * (1 if q % 2 == 0 else -1)
			draw_colored_polygon(PackedVector2Array([Vector2(x0, tl.y + dy), Vector2(x0 + pw, tl.y - dy), Vector2(x0 + pw, tl.y + gh - dy), Vector2(x0, tl.y + gh + dy)]),
					Color(0.85, 0.87, 0.9) if q != 1 else Color(0.62, 0.66, 0.7))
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
