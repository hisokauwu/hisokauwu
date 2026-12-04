## Positions and sizes of the driving controls, responsive and user-editable.
##
## Each element has an anchor (0, 0.5 or 1 on each axis: a screen corner or edge centre), an
## offset from that anchor to its top-left corner and a size. Offsets and sizes are in layout units:
## 1 unit = 1 px of a 1280 × 720 screen, scaled by the shorter screen side, so the controls keep
## their physical size and proportions on any resolution and aspect ratio. Left/right anchored
## elements also move in by the display's safe area (camera cut-out, rounded corners), and every
## element is kept fully on screen.
##
## The layout editor changes elements and saves them to user://controls_layout.cfg, one layout per
## screen shape (aspect ratio rounded to 0.1). A screen shape with no saved layout uses the most
## recently saved one (it is anchored, so it adapts), or the defaults.
class_name UiLayout
extends RefCounted

const FILE := "user://controls_layout.cfg"
const BASE := Vector2(1280.0, 720.0)
const MIN_SIZE := 24.0 ## units

var file_path := FILE
var defaults := {} ## id -> [anchor: Vector2, offset: Vector2, size: Vector2]
var current := {}
var safe_left := 0.0
var safe_right := 0.0


func add(id: String, anchor: Vector2, offset: Vector2, sz: Vector2) -> void:
	defaults[id] = [anchor, offset, sz]
	current[id] = [anchor, offset, sz]


static func unit(vp: Vector2) -> float:
	return minf(vp.x / BASE.x, vp.y / BASE.y)


static func shape_key(vp: Vector2) -> String:
	return "aspect_%d" % roundi(vp.x / maxf(vp.y, 1.0) * 10.0)


func _anchor_point(anchor: Vector2, vp: Vector2) -> Vector2:
	var p := anchor * vp
	if anchor.x == 0.0:
		p.x += safe_left
	elif anchor.x == 1.0:
		p.x -= safe_right
	return p


func screen_rect(vp: Vector2) -> Rect2:
	return Rect2(safe_left, 0.0, vp.x - safe_left - safe_right, vp.y)


## Rectangle of an element on a viewport of size vp (pixels), kept inside the screen.
func rect_for(id: String, vp: Vector2) -> Rect2:
	var e: Array = current[id]
	var u := unit(vp)
	var r := Rect2(_anchor_point(e[0], vp) + e[1] * u, e[2] * u)
	var area := screen_rect(vp)
	r.size = r.size.min(area.size)
	r.position = r.position.clamp(area.position, area.end - r.size)
	return r


## Store a rectangle (pixels) for an element, re-anchored to the nearest corner / edge so that it
## follows that part of the screen on other aspect ratios.
func set_rect(id: String, r: Rect2, vp: Vector2) -> void:
	var u := unit(vp)
	var c := r.get_center() / vp
	var anchor := Vector2(_snap(c.x), _snap(c.y))
	var sz := (r.size / u).max(Vector2(MIN_SIZE, MIN_SIZE))
	current[id] = [anchor, (r.position - _anchor_point(anchor, vp)) / u, sz]


static func _snap(t: float) -> float:
	return 0.0 if t < 1.0 / 3.0 else (0.5 if t < 2.0 / 3.0 else 1.0)


func reset(id := "") -> void:
	if id == "":
		for k in defaults:
			current[k] = (defaults[k] as Array).duplicate()
	else:
		current[id] = (defaults[id] as Array).duplicate()


func snapshot() -> Dictionary:
	var d := {}
	for k in current:
		d[k] = (current[k] as Array).duplicate()
	return d


func restore(snap: Dictionary) -> void:
	for k in snap:
		current[k] = (snap[k] as Array).duplicate()


func save(vp: Vector2, prefs := {}) -> Error:
	var cfg := ConfigFile.new()
	cfg.load(file_path) # keep the other screen shapes
	var key := shape_key(vp)
	if cfg.has_section(key):
		cfg.erase_section(key)
	for id in current:
		var e: Array = current[id]
		var dflt: Array = defaults[id]
		if e[0] == dflt[0] and (e[1] as Vector2).is_equal_approx(dflt[1]) and (e[2] as Vector2).is_equal_approx(dflt[2]):
			continue # only changes are stored: new controls in later versions get their defaults
		cfg.set_value(key, id, [e[0], e[1], e[2]])
	if not cfg.has_section(key):
		cfg.set_value(key, "_default", true)
	cfg.set_value("meta", "last_shape", key)
	for p in prefs:
		cfg.set_value("prefs", p, prefs[p])
	return cfg.save(file_path)


## Loads the layout for this screen shape. Returns the stored preferences.
func load_for(vp: Vector2) -> Dictionary:
	reset()
	var cfg := ConfigFile.new()
	if cfg.load(file_path) != OK:
		return {}
	var key := shape_key(vp)
	if not cfg.has_section(key):
		key = cfg.get_value("meta", "last_shape", "")
	if key != "" and cfg.has_section(key):
		for id in cfg.get_section_keys(key):
			if not defaults.has(id):
				continue
			var e = cfg.get_value(key, id)
			if e is Array and e.size() == 3 and e[0] is Vector2 and e[1] is Vector2 and e[2] is Vector2:
				current[id] = [e[0], e[1], (e[2] as Vector2).max(Vector2(MIN_SIZE, MIN_SIZE))]
	var prefs := {}
	if cfg.has_section("prefs"):
		for p in cfg.get_section_keys("prefs"):
			prefs[p] = cfg.get_value("prefs", p)
	return prefs
