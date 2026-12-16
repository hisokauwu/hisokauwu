## Thermal protection (thermal round, 15 Dec 2026; the owner: "the game still causes excessive
## heating… prioritise thermal stability over maximum FPS"). Graphics setting THERMAL PROTECTION
## (on by default). It reads what Android tells about the phone's heat and lowers the GPU's work
## step by step, the far things first, and gives it back slowly once the phone has cooled.
##
## What it reads (every SENSOR_PERIOD s, on Android only; nothing on a computer unless a test
## simulates it with --thermalsim):
##   - PowerManager.getCurrentThermalStatus(): 0 none, 1 light, 2 moderate, 3 severe, 4 critical,
##     5 emergency, 6 shutdown (Android 10+);
##   - PowerManager.getThermalHeadroom(10): the forecast for the next 10 s, 1.0 = the point where the
##     phone throttles hard (Android 11+; NaN when it cannot say);
##   - the battery's temperature (the system's battery broadcast, else /sys/class/power_supply),
##     used only when the two above are missing. Android does not give an app the exact CPU or GPU
##     temperature: none is claimed here.
##
## The steps (LEVELS), one at a time, each from its own place, never all at once:
##   1  the simulated tree shadows end at 1300 m (2000) and the far pictures thin out earlier
##   2  the sun's shadow reaches 80 % as far (35 -> 28 m on "low"): only its far part, past the
##      first split (10.5 m), gets shorter; the near shadow keeps its detail
##   3  the sun's shadow 65 % (35 -> 23 m), the simulated shadows 900 m
##   4  the far pictures thin out much earlier (keep 55 %), the horizon trees merge earlier
##   5–7  the 3D picture 5 % smaller each step (95, 90, 85 % of the chosen 3D resolution)
##   8  the sun's shadow map 1024 (2048): the shadow pass draws a quarter of the pixels. Measured
##      (thermal_cost): a shorter shadow distance (steps 2-3) hardly lowers the shadow's
##      triangles, the map size is what its pixel work follows; last, as near shadows get softer
##   and only at SEVERE or worse, with every step taken: the FPS limit one step lower (60 → 45 → 30)
## The models of the trees near the road (the four first trees on each side of the road and all
## the near ones), their lighter copies and the near shadow are never touched; no tree is removed;
## the physics stays at 60 Hz.
##
## Smoothly: the shadow distance moves 1 m/s and the far parameters a little at a time (no jump);
## the 3D scale moves 5 % per step, at most one step every RAISE_EVERY s; a step is given back
## only after RESTORE_HOLD s of lower pressure, one every RESTORE_EVERY s.
##
## Also (not only when hot): the FPS limit is put on a whole number of screen refreshes on Android
## (GraphicsSettings.target_fps), a limit that the phone does not reach for SUSTAIN_S s is lowered
## one step (and tried again later), and the menus run at 30 FPS at most.
class_name ThermalGovernor
extends Node

const SENSOR_PERIOD := 2.0
const BATTERY_PERIOD := 10.0
const RAISE_EVERY := 15.0 ## s between two steps up
const RESTORE_HOLD := 60.0 ## s of lower pressure before a step is given back
const RESTORE_EVERY := 45.0 ## s between two steps given back
const SHADOW_SPEED := 1.0 ## m/s of the sun's shadow distance
const FAR_SPEED := 60.0 ## m/s of the simulated shadows' end
const FPS_STEP_HOLD := 30.0 ## s at SEVERE or worse (all steps taken) before the FPS limit is lowered
const FPS_RESTORE_HOLD := 120.0
const SUSTAIN_S := 20.0 ## s of frames over the limit's time before the limit is lowered
const SUSTAIN_RETRY := 300.0 ## s before a lowered limit is tried again (doubles each time it fails)

## The steps: each level's values (the ones not named stay as in the level before).
const DEFAULTS := {"sim_end": 2000.0, "thin": 1.0, "keep": 0.75, "merge": 1.0, "shadow": 1.0, "res": 1.0, "map": 0}
const LEVELS := [
	{},
	{"sim_end": 1300.0, "thin": 0.85},
	{"shadow": 0.8},
	{"shadow": 0.65, "sim_end": 900.0},
	{"thin": 0.65, "keep": 0.55, "merge": 0.75},
	{"res": 0.95},
	{"res": 0.9},
	{"res": 0.85},
	{"map": 1024},
]
const MAX_LEVEL := 8
const STATUS_NAMES := ["NINGUNO", "LIGERO", "MODERADO", "SEVERO", "CRÍTICO", "EMERGENCIA", "APAGADO"]
## Android's thermal status -> the level it asks for at least
const STATUS_LEVEL := [0, 2, 4, 8, 8, 8, 8]

static var node: ThermalGovernor ## the running one (the reports read it)

## The texts of the setting (Spanish), registered like PhoneBenchmark's.
const TEXTS := {"THERMAL PROTECTION: %s": "PROTECCIÓN TÉRMICA: %s"}


static func register_texts() -> void:
	var table := Translation.new()
	table.locale = "es"
	for k in TEXTS:
		table.add_message(k, TEXTS[k])
	TranslationServer.add_translation(table)

var wd: Node ## WorldDrive (its sun's shadow)
var enabled := true ## the setting (read every second)
var hold := false ## the old performance test's A/B: nothing changes while it measures
var level := 0
var target := 0
var status := -1 ## -1 unknown
var headroom := NAN
var battery_c := NAN
var simulated := false
var sim_status := -1
var sim_headroom := NAN
var sim_battery := NAN
var sim_ramp := 0.0 ## > 0: the readings follow a heat-up and cool-down of this many seconds each
var steps_up := 0
var steps_down := 0
var log_lines := PackedStringArray() ## every change, with the time and the reason (reports)

var _t := 0.0
var _sensor_t := 100.0
var _battery_t := 100.0
var _since_change := 1000.0
var _low_for := 0.0
var _severe_for := 0.0
var _cool_for := 0.0
var _cur := DEFAULTS.duplicate() ## the values drawn now (they move towards the level's)
var _applied_shadow := INF
var _applied_far := []
var _frame_acc := 0.0
var _frame_n := 0
var _over_for := 0.0
var _sustain_retry := SUSTAIN_RETRY
var _sustain_t := 0.0
var _refresh_t := 100.0
var _last_cap := -1
var _pm: Object
var _android := false


func _ready() -> void:
	node = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	_android = OS.has_feature("android")
	for a in OS.get_cmdline_user_args():
		# --thermalsim=<status>[,<headroom>[,<battery °C>]] (tests): the readings as if from the phone
		# --thermalsim=ramp:<s> (tests): the headroom climbs 0.5 -> 1.05 in <s> seconds (the status
		# light from 0.85, moderate from 0.95, severe from 1.0), holds, then falls back to 0.5
		if a.begins_with("--thermalsim=ramp:"):
			simulate(0, 0.5)
			sim_ramp = float(a.substr(18))
		elif a.begins_with("--thermalsim="):
			var p := a.substr(13).split(",")
			simulate(int(p[0]), float(p[1]) if p.size() > 1 and p[1] != "" else NAN, float(p[2]) if p.size() > 2 and p[2] != "" else NAN)


func _exit_tree() -> void:
	if node == self:
		node = null
	GraphicsSettings.thermal_res_mul = 1.0
	GraphicsSettings.thermal_shadow_dist = INF
	GraphicsSettings.thermal_fps_cap = 0
	GraphicsSettings.sustain_fps_cap = 0
	GraphicsSettings.pause_fps_cap = 0
	if GraphicsSettings.thermal_shadow_map != 0:
		GraphicsSettings.thermal_shadow_map = 0
		RenderingServer.directional_shadow_atlas_set_size(GraphicsSettings.shadow_map_size(), true)
	VegLibrary.set_thermal_far(DEFAULTS["sim_end"], 1.0, DEFAULTS["keep"], 1.0)


## Tests: the readings from here on (status -1 / NaN = not given).
func simulate(st: int, hr := NAN, bat := NAN) -> void:
	simulated = true
	sim_status = st
	sim_headroom = hr
	sim_battery = bat
	_sensor_t = 100.0


func _process(delta: float) -> void:
	var dt := minf(delta, 0.25)
	_t += dt
	_frames(delta)
	_sensor_t += dt
	_battery_t += dt
	if _sensor_t >= SENSOR_PERIOD:
		_sensor_t = 0.0
		_read_sensors()
	_refresh_t += dt
	if _refresh_t >= 5.0:
		_refresh_t = 0.0
		_read_refresh()
	enabled = GraphicsSettings.get_value("thermal") == "on"
	if not hold:
		_decide(dt)
	_move(dt)
	_apply_fps()


# ------------------------------------------------------------------ readings

func _read_sensors() -> void:
	if simulated and sim_ramp > 0.0:
		# up for sim_ramp s, held for sim_ramp / 2, down for sim_ramp
		var u := clampf(_t / sim_ramp, 0.0, 1.0) - clampf((_t - sim_ramp * 1.5) / sim_ramp, 0.0, 1.0)
		sim_headroom = 0.5 + 0.55 * u
		sim_status = 3 if sim_headroom >= 1.0 else (2 if sim_headroom >= 0.95 else (1 if sim_headroom >= 0.85 else 0))
	if simulated:
		status = sim_status
		headroom = sim_headroom
		battery_c = sim_battery
		return
	if not _android:
		return
	if _pm == null:
		var act := _activity()
		if act != null:
			_pm = act.call("getSystemService", "power")
	if _pm != null:
		var st: Variant = _pm.call("getCurrentThermalStatus")
		status = int(st) if st != null else -1
		var hr: Variant = _pm.call("getThermalHeadroom", 10)
		# (NaN when asked again within a second, or when the phone cannot forecast: the last kept)
		if hr != null and not is_nan(float(hr)) and float(hr) >= 0.0:
			headroom = float(hr)
	if _battery_t >= BATTERY_PERIOD:
		_battery_t = 0.0
		battery_c = read_battery_c()


func _read_refresh() -> void:
	if not _android:
		return
	var hz := DisplayServer.screen_get_refresh_rate()
	GraphicsSettings.refresh_hz = hz if not is_nan(hz) and hz > 1.0 else 0.0


static func _activity() -> Object:
	if not Engine.has_singleton("AndroidRuntime"):
		return null
	return Engine.get_singleton("AndroidRuntime").call("getActivity")


## The battery's temperature (°C), NaN when it cannot be read: the system's sticky battery
## broadcast (registerReceiver(null, ACTION_BATTERY_CHANGED), "temperature" in tenths of a
## degree), else the kernel's power supply file.
static func read_battery_c() -> float:
	var act := _activity()
	if act != null:
		var filter_c: Object = JavaClassWrapper.wrap("android.content.IntentFilter")
		var f: Object = filter_c.call("IntentFilter", "android.intent.action.BATTERY_CHANGED") if filter_c != null else null
		if f != null:
			var it: Variant = act.call("registerReceiver", null, f)
			if it != null and it is Object:
				var t: Variant = (it as Object).call("getIntExtra", "temperature", -10000)
				if t != null and int(t) > -1000:
					return int(t) / 10.0
	for path in ["/sys/class/power_supply/battery/temp", "/sys/class/power_supply/Battery/temp"]:
		if FileAccess.file_exists(path):
			var s := FileAccess.get_file_as_string(path).strip_edges()
			if s.is_valid_int():
				var v := int(s)
				return v / 10.0 if absi(v) > 200 else float(v)
	return NAN


# ------------------------------------------------------------------ decision

## The level the readings ask for.
func wanted_level() -> int:
	var t := 0
	if status >= 0:
		t = maxi(t, STATUS_LEVEL[clampi(status, 0, 6)])
	if not is_nan(headroom):
		# 0.6 -> 1 … 0.95 -> 8: the steps start well before the phone throttles (1.0)
		t = maxi(t, clampi(floori((headroom - 0.55) / 0.05), 0, MAX_LEVEL))
	elif status < 0 and not is_nan(battery_c):
		# no thermal API: the battery, which warms later than the chips (38.75 °C -> 1 … 44 °C -> 8)
		t = maxi(t, clampi(floori((battery_c - 38.0) / 0.75), 0, MAX_LEVEL))
	return t


func _decide(dt: float) -> void:
	_since_change += dt
	target = wanted_level() if enabled else 0
	if target > level:
		_low_for = 0.0
		# the first step comes at once, the next ones RAISE_EVERY apart (faster when far behind)
		var wait := RAISE_EVERY if target - level < 3 else RAISE_EVERY * 0.5
		if _since_change >= wait:
			_set_level(level + 1, "sube: %s" % reading_text())
	elif target < level:
		_low_for += dt
		if not enabled:
			# switched off: given back at once, but still a step at a time (smooth)
			if _since_change >= 2.0:
				_set_level(level - 1, "protección apagada")
		elif _low_for >= RESTORE_HOLD and _since_change >= RESTORE_EVERY:
			_set_level(level - 1, "baja: %s" % reading_text())
	else:
		_low_for = 0.0
	# the FPS limit, the last resort: only at SEVERE or worse with every step taken
	var chosen := GraphicsSettings.chosen_fps()
	if enabled and status >= 3 and level >= MAX_LEVEL:
		_severe_for += dt
		_cool_for = 0.0
		if _severe_for >= FPS_STEP_HOLD and _effective_cap() > 30:
			var nxt := 45 if _effective_cap() > 45 else 30
			GraphicsSettings.thermal_fps_cap = nxt
			_severe_for = 0.0
			_note("límite de FPS por calor: %d (%s)" % [nxt, reading_text()])
	else:
		_severe_for = 0.0
		if GraphicsSettings.thermal_fps_cap > 0:
			_cool_for += dt
			if not enabled or (status <= 1 and (is_nan(headroom) or headroom < 0.7) and _cool_for >= FPS_RESTORE_HOLD):
				var up := 45 if GraphicsSettings.thermal_fps_cap < 45 and chosen > 45 else 0
				GraphicsSettings.thermal_fps_cap = up
				_cool_for = 0.0
				_note("límite de FPS por calor: %s" % (str(up) if up > 0 else "quitado"))


func _effective_cap() -> int:
	return GraphicsSettings.target_fps()


func _set_level(l: int, why: String) -> void:
	if l > level:
		steps_up += 1
	else:
		steps_down += 1
	level = clampi(l, 0, MAX_LEVEL)
	_since_change = 0.0
	_low_for = 0.0
	_note("nivel %d: %s" % [level, why])
	# the 3D scale: one 5 % step, now (the others move smoothly in _move)
	var v := level_values(level)
	var r: float = v["res"]
	if not is_equal_approx(r, GraphicsSettings.thermal_res_mul):
		GraphicsSettings.thermal_res_mul = r
		GraphicsSettings.apply_viewport()
	# the shadow map: one change (the map is made again once, a short hitch, only at step 8)
	if int(v["map"]) != GraphicsSettings.thermal_shadow_map:
		GraphicsSettings.thermal_shadow_map = int(v["map"])
		RenderingServer.directional_shadow_atlas_set_size(GraphicsSettings.shadow_map_size(), true)


func _note(s: String) -> void:
	var line := "%5.1f min · %s" % [_t / 60.0, s]
	log_lines.append(line)
	if log_lines.size() > 200:
		log_lines = log_lines.slice(log_lines.size() - 200)
	print("THERMAL: " + line)


## The values of a level (each level adds its own on top of the ones before).
static func level_values(l: int) -> Dictionary:
	var v := DEFAULTS.duplicate()
	for i in range(1, clampi(l, 0, MAX_LEVEL) + 1):
		v.merge(LEVELS[i], true)
	return v


# ------------------------------------------------------------------ applying, smoothly

func _move(dt: float) -> void:
	var goal := level_values(level)
	# the sun's shadow: 1 m/s, applied every 0.5 m (each change re-renders the shadow anyway)
	var full := float(GraphicsSettings.shadow()[0])
	var want_sh := full * float(goal["shadow"])
	var cur_sh := minf(float(_cur["shadow_m"]) if _cur.has("shadow_m") else full, full)
	cur_sh = move_toward(cur_sh, want_sh, SHADOW_SPEED * dt)
	_cur["shadow_m"] = cur_sh
	var sh_now := INF if cur_sh >= full - 0.001 else snappedf(cur_sh, 0.5)
	if sh_now != _applied_shadow:
		_applied_shadow = sh_now
		GraphicsSettings.thermal_shadow_dist = sh_now
		if wd != null and wd.has_method("apply_thermal_shadow"):
			wd.call("apply_thermal_shadow")
	# the far vegetation: the simulated shadows' end 60 m/s, the thinning factors 4 % per s
	_cur["sim_end"] = move_toward(float(_cur["sim_end"]), float(goal["sim_end"]), FAR_SPEED * dt)
	_cur["thin"] = move_toward(float(_cur["thin"]), float(goal["thin"]), 0.04 * dt)
	_cur["keep"] = move_toward(float(_cur["keep"]), float(goal["keep"]), 0.04 * dt)
	_cur["merge"] = move_toward(float(_cur["merge"]), float(goal["merge"]), 0.04 * dt)
	var far := [snappedf(float(_cur["sim_end"]), 20.0), snappedf(float(_cur["thin"]), 0.01), snappedf(float(_cur["keep"]), 0.01), snappedf(float(_cur["merge"]), 0.01)]
	if far != _applied_far:
		_applied_far = far
		VegLibrary.set_thermal_far(far[0], far[1], far[2], far[3])


# ------------------------------------------------------------------ frame rate

func _frames(delta: float) -> void:
	# menus (the game paused): 30 FPS at most, there is nothing moving to show
	var paused := get_tree().paused
	GraphicsSettings.pause_fps_cap = 30 if paused else 0
	# a limit that is not reached for SUSTAIN_S s (frames slower than the limit's time by 15 %,
	# while driving, not in a menu or loading): one step lower; tried again later
	var chosen := GraphicsSettings.chosen_fps()
	if GraphicsSettings.sustain_fps_cap > 0:
		_sustain_t += delta
		if _sustain_t >= _sustain_retry or chosen <= GraphicsSettings.sustain_fps_cap:
			GraphicsSettings.sustain_fps_cap = 0
			_sustain_t = 0.0
			_over_for = 0.0
			_note("límite de FPS: se prueba otra vez %d" % chosen)
	if paused or hold or GraphicsSettings.fixed_fps or chosen <= 30:
		_frame_acc = 0.0
		_frame_n = 0
		_over_for = 0.0
		return
	_frame_acc += delta
	_frame_n += 1
	if _frame_acc < 1.0:
		return
	var avg := _frame_acc / _frame_n
	_frame_acc = 0.0
	_frame_n = 0
	var budget := 1.0 / float(GraphicsSettings.target_fps())
	_over_for = _over_for + 1.0 if avg > budget * 1.15 and avg < 0.5 else 0.0
	if _over_for >= SUSTAIN_S and GraphicsSettings.target_fps() > 30:
		var nxt := 45 if GraphicsSettings.target_fps() > 45 else 30
		if GraphicsSettings.sustain_fps_cap > 0:
			_sustain_retry = minf(_sustain_retry * 2.0, 1800.0) # failed again: longer before the next try
		GraphicsSettings.sustain_fps_cap = nxt
		_sustain_t = 0.0
		_over_for = 0.0
		_note("límite de FPS no sostenido (%.1f ms por fotograma): %d" % [avg * 1000.0, nxt])


func _apply_fps() -> void:
	var cap := GraphicsSettings.target_fps()
	if cap == _last_cap:
		return
	_last_cap = cap
	if not GraphicsSettings.fixed_fps and Engine.max_fps != cap:
		Engine.max_fps = cap


# ------------------------------------------------------------------ text

func reading_text() -> String:
	var parts := []
	parts.append("estado Android %s" % (STATUS_NAMES[clampi(status, 0, 6)] if status >= 0 else "no disponible"))
	parts.append("margen %s" % ("%.2f" % headroom if not is_nan(headroom) else "no disponible"))
	parts.append("batería %s" % ("%.1f °C" % battery_c if not is_nan(battery_c) else "no disponible"))
	return ", ".join(parts)


## One line: the level, the readings and what is drawn now.
func describe() -> String:
	return "protección %s · nivel %d/%d · %s · 3D %d %% · sombra %s, mapa %d · sombras simuladas hasta %.0f m · FPS %d (elegido %d)" % [
		"encendida" if enabled else "apagada", level, MAX_LEVEL, reading_text(),
		roundi(GraphicsSettings.effective_scale() * 100.0),
		"%.1f m" % GraphicsSettings.shadow_distance(), GraphicsSettings.shadow_map_size(), float(_applied_far[0]) if _applied_far.size() > 0 else DEFAULTS["sim_end"],
		GraphicsSettings.target_fps(), GraphicsSettings.chosen_fps()]
