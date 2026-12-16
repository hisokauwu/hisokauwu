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
## The steps (LEVELS), one at a time, each from its own place, never all at once (reordered in
## thermal round 2, 16 Dec 2026: a real saving every other step; the last step as before):
##   1  the simulated tree shadows end at 1300 m (2000) and the far pictures thin out earlier
##   2  the 3D picture 95 % of the chosen 3D resolution
##   3  the sun's shadow reaches 80 % as far (35 -> 28 m on "low"): only its far part, past the
##      first split (10.5 m), gets shorter; the near shadow keeps its detail; simulated shadows 900 m
##   4  the 3D picture 90 %
##   5  the far pictures thin out much earlier (keep 55 %), the horizon trees merge earlier
##   6  the sun's shadow 65 % (35 -> 23 m)
##   7  the 3D picture 85 %
##   8  the sun's shadow map 1024 (2048): the shadow pass draws a quarter of the pixels. Measured
##      (thermal_cost): a shorter shadow distance hardly lowers the shadow's triangles, the map
##      size is what its pixel work follows; last, as near shadows get softer
##   and only at SEVERE or worse, with every step taken: the FPS limit one step lower (60 → 45 → 30)
## Also (thermal round 2) the battery's trend: a battery rising fast asks for steps (at most 5)
## before Android reports heat, kept until it has cooled 0.5 °C (trend_level).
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
const SUSTAIN_RETRY_MAX := 1800.0 ## the longest wait between two tries (5, 10, 20, 30, 30 … min)
const TRIAL_FAIL_S := 6.0 ## (thermal round 2) during a try, s over the limit's time that end it
const TRIAL_OK_S := 120.0 ## a try that holds this long: the limit is reached again (no more waiting)
const RETRY_MAX_STATUS := 1 ## a try only while Android's status is at most LIGERO …
const RETRY_MAX_HEADROOM := 0.85 ## … and the headroom (when known) is below this

## The steps: each level's values (the ones not named stay as in the level before).
const DEFAULTS := {"sim_end": 2000.0, "thin": 1.0, "keep": 0.75, "merge": 1.0, "shadow": 1.0, "res": 1.0, "map": 0}
## (thermal round 2) Reordered: measured on the PC (thermal_cost), the far steps alone (the old
## 1-4) took almost nothing off the GPU (2638 -> 2630 ms in the forest), only the 3D scale and the
## shadow map did; on the phone the protection reached its first real saving at minute 5 and
## the phone was already warm. Now a real saving comes at step 2 and every other step, the far
## ones in between; the last step is the same as before (85 % of the chosen 3D scale, the sun
## shadow 65 %, the far steps, the shadow map 1024): nothing goes further than before.
const LEVELS := [
	{},
	{"sim_end": 1300.0, "thin": 0.85},
	{"res": 0.95},
	{"shadow": 0.8, "sim_end": 900.0},
	{"res": 0.9},
	{"thin": 0.65, "keep": 0.55, "merge": 0.75},
	{"shadow": 0.65},
	{"res": 0.85},
	{"map": 1024},
]
const MAX_LEVEL := 8
const STATUS_NAMES := ["NINGUNO", "LIGERO", "MODERADO", "SEVERO", "CRÍTICO", "EMERGENCIA", "APAGADO"]
## Android's thermal status -> the level it asks for at least
const STATUS_LEVEL := [0, 2, 4, 8, 8, 8, 8]
## (thermal round 2) The headroom from which the steps start (each HEADROOM_STEP more, one more
## step): 0.55 -> 1 … 0.90 -> 8 (was 0.60 -> 1 … 0.95 -> 8: a little earlier)
const HEADROOM_START := 0.50
const HEADROOM_STEP := 0.05
## (thermal round 2) The battery's trend (both phone tests: 37 -> 43 °C in 15 min, then held at
## 47-48 °C by the phone itself, which slows its chips there): the battery a few minutes ahead at
## the rate it rises now asks for steps before Android reports any heat. TREND_WINDOW s of
## readings, at least TREND_MIN_SPAN s of them; only while it rises faster than TREND_MIN_RATE
## °C/min; the battery TREND_AHEAD s ahead: TREND_FROM °C -> 1, one more step each TREND_STEP °C,
## at most TREND_MAX (the rest only from Android's own readings).
const TREND_WINDOW := 240.0
const TREND_MIN_SPAN := 90.0
const TREND_MIN_RATE := 0.15
const TREND_AHEAD := 180.0
const TREND_FROM := 40.0
const TREND_STEP := 0.75
const TREND_MAX := 5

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
## (thermal round 2) the battery's trend (°C per minute, NaN until there are enough readings) and
## the power drawn from the battery (Android: BatteryManager current x voltage; NaN when unknown,
## or while charging: then the battery is not what the game draws)
var battery_rate := NAN
var current_ma := NAN
var voltage_v := NAN
var charging := false
var power_w := NAN
var _bat_hist := [] ## [seconds, °C]
var _pow_sum := 0.0
var _pow_n := 0
var _bm: Object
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
var _sustain_t := 0.0
## (thermal round 2) how many times in a row the chosen limit was not reached (the wait before the
## next try is SUSTAIN_RETRY doubled for each, sustain_wait); -1 = no try running, else its seconds
var sustain_fails := 0
var trial_t := -1.0
var retries := 0 ## tries made (reports, tests)
var _sustain_chosen := 0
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
		if _battery_t >= BATTERY_PERIOD:
			_battery_t = 0.0
			_note_battery()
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
	_read_power()
	if _battery_t >= BATTERY_PERIOD:
		_battery_t = 0.0
		battery_c = read_battery_c()
		if not is_nan(last_voltage):
			voltage_v = last_voltage
		charging = last_plugged
		_note_battery()


## (thermal round 2) The battery's readings of the last TREND_WINDOW s and its rate (least squares).
func _note_battery() -> void:
	if is_nan(battery_c):
		return
	_bat_hist.append([_t, battery_c])
	while _bat_hist.size() > 2 and _t - float(_bat_hist[0][0]) > TREND_WINDOW:
		_bat_hist.pop_front()
	battery_rate = trend_rate(_bat_hist)


## °C per minute of [seconds, °C] readings (least squares), NaN over less than TREND_MIN_SPAN s.
static func trend_rate(h: Array) -> float:
	if h.size() < 3 or float(h[-1][0]) - float(h[0][0]) < TREND_MIN_SPAN:
		return NAN
	var mt := 0.0
	var mc := 0.0
	for e in h:
		mt += float(e[0])
		mc += float(e[1])
	mt /= h.size()
	mc /= h.size()
	var num := 0.0
	var den := 0.0
	for e in h:
		num += (float(e[0]) - mt) * (float(e[1]) - mc)
		den += (float(e[0]) - mt) * (float(e[0]) - mt)
	return num / den * 60.0 if den > 0.0 else NAN


## The steps the battery's trend asks for (0 when it does not rise, or no trend yet). Once asked
## for, they are kept until the battery has cooled TREND_RELEASE °C below where they were asked
## for: a battery that stops rising because of the steps does not get them taken away (which
## would heat it again: steps up and down every few minutes).
const TREND_RELEASE := 0.5
var _trend_l := 0
var _trend_c := 0.0
func trend_level() -> int:
	if is_nan(battery_c):
		return 0
	var l := 0
	if not is_nan(battery_rate) and battery_rate >= TREND_MIN_RATE:
		var ahead := battery_c + battery_rate * TREND_AHEAD / 60.0
		l = clampi(floori((ahead - TREND_FROM) / TREND_STEP) + 1, 0, TREND_MAX)
	if l > _trend_l:
		_trend_l = l
		_trend_c = battery_c
	elif l < _trend_l and battery_c <= _trend_c - TREND_RELEASE:
		_trend_l = l
		_trend_c = battery_c
	else:
		_trend_c = maxf(_trend_c, battery_c) # the warmest since: the release counts from there
	return _trend_l


func reset_trend() -> void:
	_bat_hist.clear()
	battery_rate = NAN
	_trend_l = 0
	_trend_c = 0.0


## (thermal round 2) The power drawn from the battery: BatteryManager.getIntProperty(CURRENT_NOW)
## (microamperes by Android's documentation; some phones give milliamperes) and the battery's
## voltage (the sticky battery broadcast, millivolts), else the kernel's power supply files.
func _read_power() -> void:
	if simulated or not _android:
		return
	var cur := NAN
	if _bm == null:
		var act := _activity()
		if act != null:
			_bm = act.call("getSystemService", "batterymanager")
	if _bm != null:
		var v: Variant = _bm.call("getIntProperty", 2)
		if v != null and int(v) != 0 and int(v) != -2147483648:
			cur = float(v)
	if is_nan(cur):
		for path in ["/sys/class/power_supply/battery/current_now", "/sys/class/power_supply/Battery/current_now"]:
			if FileAccess.file_exists(path):
				var s := FileAccess.get_file_as_string(path).strip_edges()
				if s.is_valid_int() and int(s) != 0:
					cur = float(int(s))
					break
	if is_nan(cur):
		current_ma = NAN
		power_w = NAN
		return
	current_ma = current_to_ma(cur)
	if is_nan(voltage_v):
		for path in ["/sys/class/power_supply/battery/voltage_now", "/sys/class/power_supply/Battery/voltage_now"]:
			if FileAccess.file_exists(path):
				var s := FileAccess.get_file_as_string(path).strip_edges()
				if s.is_valid_int() and int(s) > 0:
					voltage_v = int(s) / 1000000.0 if int(s) > 100000 else int(s) / 1000.0
					break
	if charging or is_nan(voltage_v):
		power_w = NAN
		return
	power_w = current_ma / 1000.0 * voltage_v
	_pow_sum += power_w
	_pow_n += 1


## Milliamperes of a CURRENT_NOW reading: microamperes, or milliamperes on phones that give them
## (a running game draws far more than 10 mA, far less than 10 A); the sign (charge or discharge,
## by the phone) dropped.
static func current_to_ma(raw: float) -> float:
	return absf(raw) / 1000.0 if absf(raw) >= 10000.0 else absf(raw)


## The mean power since the last call (W; NaN without readings), and starts again.
func take_power() -> float:
	var w := _pow_sum / _pow_n if _pow_n > 0 else NAN
	_pow_sum = 0.0
	_pow_n = 0
	return w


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
## (thermal round 2) The same broadcast's voltage (V) and whether the phone is plugged in are kept
## in last_voltage / last_plugged.
static var last_voltage := NAN
static var last_plugged := false
static func read_battery_c() -> float:
	var act := _activity()
	if act != null:
		var filter_c: Object = JavaClassWrapper.wrap("android.content.IntentFilter")
		var f: Object = filter_c.call("IntentFilter", "android.intent.action.BATTERY_CHANGED") if filter_c != null else null
		if f != null:
			var it: Variant = act.call("registerReceiver", null, f)
			if it != null and it is Object:
				var mv: Variant = (it as Object).call("getIntExtra", "voltage", -1)
				if mv != null and int(mv) > 0:
					last_voltage = int(mv) / 1000.0 if int(mv) > 100 else float(int(mv))
				var pl: Variant = (it as Object).call("getIntExtra", "plugged", 0)
				last_plugged = pl != null and int(pl) > 0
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
		# 0.55 -> 1 … 0.90 -> 8: the steps start well before the phone throttles (1.0)
		t = maxi(t, clampi(floori((headroom - HEADROOM_START) / HEADROOM_STEP), 0, MAX_LEVEL))
	elif status < 0 and not is_nan(battery_c):
		# no thermal API: the battery, which warms later than the chips (38.75 °C -> 1 … 44 °C -> 8)
		t = maxi(t, clampi(floori((battery_c - 38.0) / 0.75), 0, MAX_LEVEL))
	# (thermal round 2) ahead of the heat: the battery's rise
	t = maxi(t, trend_level())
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
	if chosen != _sustain_chosen:
		# another limit chosen in the menu: start over (no cap, no failures counted)
		_sustain_chosen = chosen
		sustain_fails = 0
		trial_t = -1.0
		_sustain_t = 0.0
		GraphicsSettings.sustain_fps_cap = 0
	if GraphicsSettings.sustain_fps_cap > 0:
		_sustain_t += delta
		if chosen <= GraphicsSettings.sustain_fps_cap:
			GraphicsSettings.sustain_fps_cap = 0
		elif _sustain_t >= sustain_wait(sustain_fails):
			# (thermal round 2) a try only with the phone cool: a hot phone cannot hold the higher
			# limit and each try heats it more and breaks the frame pacing; wait until it cools
			if _cool_enough():
				GraphicsSettings.sustain_fps_cap = 0
				_sustain_t = 0.0
				_over_for = 0.0
				trial_t = 0.0
				retries += 1
				_note("límite de FPS: se prueba otra vez %d (intento %d)" % [GraphicsSettings.target_fps(), retries])
	if paused or hold or GraphicsSettings.fixed_fps or chosen <= 30:
		_frame_acc = 0.0
		_frame_n = 0
		_over_for = 0.0
		return
	if trial_t >= 0.0:
		trial_t += delta
		if trial_t >= TRIAL_OK_S:
			trial_t = -1.0
			sustain_fails = 0
			_note("límite de FPS %d sostenido otra vez" % GraphicsSettings.target_fps())
	_frame_acc += delta
	_frame_n += 1
	if _frame_acc < 1.0:
		return
	var avg := _frame_acc / _frame_n
	_frame_acc = 0.0
	_frame_n = 0
	var budget := 1.0 / float(GraphicsSettings.target_fps())
	_over_for = _over_for + 1.0 if avg > budget * 1.15 and avg < 0.5 else 0.0
	# during a try, a few seconds over the limit's time end it (not 20: the uneven pacing of a
	# limit that is not reached shows as stutter)
	var need := TRIAL_FAIL_S if trial_t >= 0.0 else SUSTAIN_S
	if _over_for >= need and GraphicsSettings.target_fps() > 30:
		var nxt := 45 if GraphicsSettings.target_fps() > 45 else 30
		sustain_fails += 1
		trial_t = -1.0
		GraphicsSettings.sustain_fps_cap = nxt
		_sustain_t = 0.0
		_over_for = 0.0
		_note("límite de FPS no sostenido (%.1f ms por fotograma): %d; próximo intento en %d min" % [avg * 1000.0, nxt, int(sustain_wait(sustain_fails) / 60.0)])


## (thermal round 2) The wait before trying a lowered limit again: 5 min after the first failure,
## then doubled each time (10, 20, 30 min at most).
static func sustain_wait(fails: int) -> float:
	return minf(SUSTAIN_RETRY * pow(2.0, float(maxi(fails, 1) - 1)), SUSTAIN_RETRY_MAX)


## Cool enough to try a higher FPS limit: Android's status at most LIGERO and the headroom (when
## known) below RETRY_MAX_HEADROOM. With no readings (a PC), always.
func _cool_enough() -> bool:
	if status > RETRY_MAX_STATUS:
		return false
	if not is_nan(headroom) and headroom >= RETRY_MAX_HEADROOM:
		return false
	return true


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
	if not is_nan(battery_rate):
		parts.append("tendencia %+.2f °C/min" % battery_rate)
	if charging:
		parts.append("cargando")
	elif not is_nan(power_w):
		parts.append("consumo %.2f W (%.0f mA)" % [power_w, current_ma])
	return ", ".join(parts)


## One line: the level, the readings and what is drawn now.
func describe() -> String:
	return "protección %s · nivel %d/%d · %s · 3D %d %% · sombra %s, mapa %d · sombras simuladas hasta %.0f m · FPS %d (elegido %d)" % [
		"encendida" if enabled else "apagada", level, MAX_LEVEL, reading_text(),
		roundi(GraphicsSettings.effective_scale() * 100.0),
		"%.1f m" % GraphicsSettings.shadow_distance(), GraphicsSettings.shadow_map_size(), float(_applied_far[0]) if _applied_far.size() > 0 else DEFAULTS["sim_end"],
		GraphicsSettings.target_fps(), GraphicsSettings.chosen_fps()]
