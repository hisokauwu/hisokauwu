## Performance test for the phone (20 Dec 2026, round 20: the game ran at ~45 FPS with the 60 FPS
## limit on the Infinix GT30 Pro, ~30 in dense forests). Started from the pause menu
## (PERFORMANCE TEST…) or with `-- --benchmark[=quick]` on the command line.
##
## Each round, always the same: the open road at the start, then a road in the dense forest (the
## "vista_montes" place of the round 19 audit), at 11:00, with the player's own graphics settings
## and weather. In each place: 6 s stopped, 20 s driving at 90 km/h (the truck is carried along the
## road, no physics), then A/B tests stopped: one thing changed at a time, twice, to see what each
## part costs on THIS phone (GPU time) and whether the frame rate is held back by the frame pacing
## (no limit / VSync off / the screen's own refresh rate). Everything is put back at the end.
##
## Recorded per phase: FPS (mean, 1 % low), frame time (p50 / p95 / p99 / worst, frames over 20 and
## 33 ms), the main thread's game time (process + physics), the render's CPU time, the GPU time of
## the 3D picture (Godot's own timestamps), draw calls, triangles, video memory, temperatures
## (thermal status / headroom from Android's PowerManager, the battery and the thermal zones that
## can be read). Also once: the screen's refresh rate and its modes, the FPS limit, VSync, the
## window and 3D sizes, the graphics settings, the phone's model, CPU and GPU.
## The text is shown at the end (COPY puts it in the clipboard) and saved in Pictures/TruckDrive
## (or user://benchmark).
class_name PhoneBenchmark
extends Node

signal finished(text: String)

## The dense-forest road of the round 19 audit (vista_montes: 221 full models and 959 lighter
## copies around the truck) and the open road at the start (the region's spawn).
const FOREST_POINT := Vector3(-3871.124, 1348.35, 9998.519)
const STOP_S := 6.0
const DRIVE_S := 20.0
const DRIVE_SPEED := 25.0 ## m/s (90 km/h)
const AB_SETTLE_S := 1.0
const AB_MEASURE_S := 2.0

const BODY := "Do not touch the screen. At the end: COPY or SHARE."
const SHARE := "SHARE FULL REPORT"
const TEXTS := {
	"PERFORMANCE TEST…": "PRUEBA DE RENDIMIENTO…",
	"PERFORMANCE TEST": "PRUEBA DE RENDIMIENTO",
	"QUICK TEST (≈3 MIN)": "PRUEBA RÁPIDA (≈3 MIN)",
	"WITH WARM-UP (≈12 MIN)": "CON CALENTAMIENTO (≈12 MIN)",
	"LAST RESULTS": "ÚLTIMOS RESULTADOS",
	SHARE: "COMPARTIR INFORME COMPLETO",
	"BACK": "VOLVER",
	BODY: "No toques la pantalla. Al final: COPIAR o COMPARTIR.",
	"THERMAL TEST 4×15 MIN (≈62 MIN)": "PRUEBA TÉRMICA 4×15 MIN (≈62 MIN)",
}

var wd: Node ## WorldDrive
var rounds := 1
var time_mul := 1.0
var running := false
var cancelled := false
var text := ""
var last_text := ""

var _vp: Viewport
var _rid: RID
var _layer: CanvasLayer
var _status: Label
var _t_prev := 0
var _rec := false
var _samples := {}
var _carry := {} ## the road the truck is carried along: road, s, dir, lane
var _start_ms := 0


static func register_texts() -> void:
	var table := Translation.new()
	table.locale = "es"
	for k in TEXTS:
		table.add_message(k, TEXTS[k])
	TranslationServer.add_translation(table)


## Markers that run first and last in every frame (process and physics): the game's own CPU time
## is the time between them (Performance.TIME_PROCESS is no use: in Godot 4.5 it also holds the
## render, RenderingServer.draw, and is the worst of each second).
class Marker extends Node:
	var on_process: Callable
	var on_physics: Callable

	func _process(_d: float) -> void:
		on_process.call()

	func _physics_process(_d: float) -> void:
		on_physics.call()


var _p_start := 0
var _ph_start := 0
var _ph_acc := 0.0
var _skip := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -100 # the truck is placed before its own physics step
	_start_ms = Time.get_ticks_msec()
	var first := Marker.new()
	first.process_priority = -100000
	first.process_physics_priority = -100000
	first.process_mode = Node.PROCESS_MODE_ALWAYS
	first.on_process = func() -> void: _p_start = Time.get_ticks_usec()
	first.on_physics = func() -> void: _ph_start = Time.get_ticks_usec()
	add_child(first)
	var last := Marker.new()
	last.process_priority = 100000
	last.process_physics_priority = 100000
	last.process_mode = Node.PROCESS_MODE_ALWAYS
	last.on_process = _frame_end
	last.on_physics = func() -> void: _ph_acc += (Time.get_ticks_usec() - _ph_start) / 1000.0
	add_child(last)


# ------------------------------------------------------------------ run

func start(n_rounds: int) -> void:
	if running:
		return
	running = true
	cancelled = false
	rounds = n_rounds
	if ThermalGovernor.node: # (thermal round) the A/B tests measure one change at a time
		ThermalGovernor.node.hold = true
	_spikes.clear()
	_spike_count = 0
	_spike_prev = 0
	_vp = get_viewport()
	_rid = _vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_rid, true)
	_make_overlay()
	var tod: Node = wd.get("tod")
	var hour0: float = tod.get("hour")
	tod.set("hour", 11.0)
	tod.call("apply")
	var out := PackedStringArray()
	out.append("PRUEBA DE RENDIMIENTO — %s" % Time.get_datetime_string_from_system(false, true))
	out.append_array(_device_info())
	for r in rounds:
		if cancelled:
			break
		out.append("")
		out.append("=== Vuelta %d de %d (minuto %.1f desde que abriste el juego) ===" % [r + 1, rounds, (Time.get_ticks_msec()) / 60000.0])
		out.append("Temperatura al empezar: %s" % _temps())
		for place in ["open", "forest"]:
			if cancelled:
				break
			out.append_array(await _place_block(place))
	out.append_array(_spike_lines())
	if cancelled:
		out.append("")
		out.append("(prueba cancelada)")
	tod.set("hour", hour0)
	tod.call("apply")
	_park()
	RenderingServer.viewport_set_measure_render_time(_rid, false)
	text = "\n".join(out)
	last_text = text
	_save(text)
	if _layer:
		_layer.queue_free()
		_layer = null
	if ThermalGovernor.node:
		ThermalGovernor.node.hold = false
	running = false
	finished.emit(text)


func _place_block(place: String) -> PackedStringArray:
	var out := PackedStringArray()
	var name_es := "Carretera abierta (salida)" if place == "open" else "Bosque denso (vista_montes)"
	_status_text("%s: cargando…" % name_es)
	var target: Vector3 = (wd.get("mregion").get("spawn_xf") as Transform3D).origin if place == "open" else FOREST_POINT
	if not _road_at(target):
		out.append("%s: no se encontró la carretera" % name_es)
		return out
	# the drive starts 100 m before the place and the stop is at the place itself
	var road: RoadPath = _carry["road"]
	var s_place: float = _carry["s"]
	var dirn: int = 1 if s_place + 450.0 < road.length else -1
	_carry["dir"] = dirn
	_carry["lane"] = road.profile.drive_lane(1)
	_carry["s"] = clampf(s_place - dirn * 100.0, 15.0, road.length - 15.0)
	await wd.call("load_around", _xf().origin, "Loading")
	_carry["speed"] = 0.0
	await _wait(2.5) # the trees around the truck in place, the first frames after loading
	out.append("")
	out.append("-- %s --" % name_es)
	# driving: 20 s at 90 km/h
	_status_text("%s: conduciendo %d s…" % [name_es, int(DRIVE_S * time_mul)])
	_carry["speed"] = DRIVE_SPEED
	out.append(await _measure("conduciendo a 90 km/h", DRIVE_S))
	# stopped at the place
	_carry["speed"] = 0.0
	_carry["s"] = s_place
	await _wait(1.5)
	_status_text("%s: parado %d s…" % [name_es, int(STOP_S * time_mul)])
	out.append(await _measure("parado", STOP_S))
	out.append("   veg: %s" % _veg_counts())
	out.append_array(await _ab(name_es, place == "forest"))
	out.append("   temperatura: %s" % _temps())
	return out


## Measures `secs` seconds (× time_mul) and returns one line.
func _measure(what: String, secs: float) -> String:
	_samples = _new_samples()
	_t_prev = Time.get_ticks_usec()
	_rec = true
	await _wait(secs)
	_rec = false
	return "   %-22s %s" % [what + ":", _summary(_samples)]


## (plain Arrays: a PackedFloat32Array read from a Dictionary is a copy, appending to it is lost)
func _new_samples() -> Dictionary:
	return {"frame": [], "gpu": [], "rcpu": [], "game": [], "draws": [], "tris": []}


func _summary(sm: Dictionary) -> String:
	var fr: Array = sm["frame"]
	if fr.size() < 3:
		return "pocos fotogramas (%d)" % fr.size()
	var srt := fr.duplicate()
	srt.sort()
	var total := 0.0
	for v in fr:
		total += v
	var n := fr.size()
	var low1 := 0.0 # mean of the worst 1 % (at least one frame)
	var k := maxi(1, n / 100)
	for i in k:
		low1 += srt[n - 1 - i]
	low1 /= k
	var o20 := 0
	var o33 := 0
	for v in fr:
		if v > 20.0:
			o20 += 1
		if v > 33.4:
			o33 += 1
	var gp: Array = sm["gpu"]
	var gs := gp.duplicate()
	gs.sort()
	return _refresh_histogram(fr) + "%.1f FPS · 1%% bajo %.0f FPS · fotograma p50 %.1f / p95 %.1f / p99 %.1f / peor %.1f ms · >20 ms %d, >33 ms %d · CPU juego %.1f ms · CPU render %.1f ms · GPU %.1f ms (p95 %.1f) · draws %d · triángulos %.2f M" % [
		1000.0 * n / total, 1000.0 / low1, srt[n / 2], srt[int(n * 0.95)], srt[mini(n - 1, int(n * 0.99))], srt[n - 1],
		o20, o33, _avg(sm["game"]), _avg(sm["rcpu"]), _avg(gp), gs[int(gs.size() * 0.95)] if gs.size() > 0 else 0.0,
		int(_avg(sm["draws"])), _avg(sm["tris"]) / 1.0e6]


## How many screen refreshes each frame stayed on screen (frame time / refresh period, rounded):
## with a 60 FPS limit on a 120 Hz screen every frame should take 2; a mix of 2 and 3 means frames
## that just missed their refresh (the frame pacing), all 3 on a 144 Hz screen a fixed 48 FPS.
func _refresh_histogram(fr: Array) -> String:
	var hz := DisplayServer.screen_get_refresh_rate()
	if is_nan(hz) or hz <= 0.0 or fr.is_empty():
		return ""
	var per := 1000.0 / hz
	var cnt := {}
	for v in fr:
		var k := clampi(roundi(v / per), 1, 9)
		cnt[k] = int(cnt.get(k, 0)) + 1
	var keys := cnt.keys()
	keys.sort()
	var parts := []
	for k in keys:
		parts.append("%d:%d%%" % [k, roundi(100.0 * cnt[k] / fr.size())])
	return "[refrescos por fotograma %s] " % " ".join(parts)


## A/B at the place, stopped: each change twice (A B A B …), its GPU time and FPS against the base.
func _ab(name_es: String, forest: bool) -> PackedStringArray:
	var out := PackedStringArray()
	var refresh := DisplayServer.screen_get_refresh_rate()
	if is_nan(refresh):
		refresh = 0.0
	var conds := [["base", "todo como está"],
		["no_limit", "sin límite de FPS"],
		["vsync_off", "VSync apagado"],
		["cap_62", "límite 62 FPS (holgura para el doble limitador)"]]
	if refresh > 0.0 and absf(refresh - 60.0) > 1.0:
		conds.append(["cap_refresh", "límite = %d FPS (Hz de la pantalla)" % roundi(refresh)])
	conds.append_array([["scale50", "resolución 3D al 50 %"],
		["msaa_off", "sin MSAA"],
		["sun_shadow_off", "sin sombra del sol"]])
	if forest:
		# (round 21) the shadow changes, each one off on its own, and all of them off (= round 20)
		conds.append_array([["r21_off", "ronda 21 desactivada (como la APK anterior)"],
			["bounds_off", "  sin cajas ajustadas de los árboles"],
			["view_cull_off", "  sin filtro de vista en la sombra de las hojas"],
			["split_off", "  sin filtro por corte de sombra"],
			["shadow_hard", "(diagnóstico) filtro de sombra duro"],
			["shadow_4096", "ronda 22: mapa de sombras 4096 como antes (ahora 2048)"],
			["leaf_mip_off", "ronda 22: hojas en la sombra sin la textura reducida"]])
		conds.append_array([["leaf_shadow_off", "sin la sombra de las hojas (nivel de sombra)"],
			["full_off", "sin modelos completos cercanos"],
			["light_off", "sin modelos ligeros"],
			["far_off", "sin árboles lejanos (fotos, sombras simuladas, horizonte)"]])
	var res := {}
	for rep in 2:
		for c in conds:
			if cancelled:
				return out
			_status_text("%s: A/B %s (%d/2)…" % [name_es, c[1], rep + 1])
			var undo: Callable = _set_cond(c[0])
			await _wait(AB_SETTLE_S)
			_samples = _new_samples()
			_t_prev = Time.get_ticks_usec()
			_rec = true
			await _wait(AB_MEASURE_S)
			_rec = false
			undo.call()
			var fr: Array = _samples["frame"]
			var tot := 0.0
			for v in fr:
				tot += v
			var fps := 1000.0 * fr.size() / tot if tot > 0.0 else 0.0
			var r: Array = res.get(c[0], [0.0, 0.0, 0.0, 0, []])
			var all_fr: Array = r[4]
			all_fr.append_array(fr)
			res[c[0]] = [r[0] + _avg(_samples["gpu"]), r[1] + fps, r[2] + _avg(_samples["rcpu"]) + _avg(_samples["game"]), r[3] + 1, all_fr]
	out.append("   A/B parado (media de 2 vueltas; GPU = ms del dibujo 3D en la GPU; diferencia frente a la base):")
	var b: Array = res["base"]
	var bg: float = b[0] / b[3]
	for c in conds:
		var r: Array = res[c[0]]
		var g: float = r[0] / r[3]
		out.append("     %-52s GPU %5.1f ms (%+5.1f) · %5.1f FPS · CPU %4.1f ms %s" % [c[1], g, g - bg, r[1] / r[3], r[2] / r[3], _refresh_histogram(r[4])])
	return out


## Applies one A/B condition; returns how to put it back.
func _set_cond(c: String) -> Callable:
	match c:
		"no_limit":
			var m := Engine.max_fps
			Engine.max_fps = 0
			return func() -> void: Engine.max_fps = m
		"cap_62":
			var m := Engine.max_fps
			Engine.max_fps = 62
			return func() -> void: Engine.max_fps = m
		"cap_refresh":
			var m := Engine.max_fps
			Engine.max_fps = roundi(DisplayServer.screen_get_refresh_rate())
			return func() -> void: Engine.max_fps = m
		"vsync_off":
			var vs := DisplayServer.window_get_vsync_mode()
			var m := Engine.max_fps
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			Engine.max_fps = 0
			return func() -> void:
				DisplayServer.window_set_vsync_mode(vs)
				Engine.max_fps = 0 # (a new swap chain: the limit is given to the frame pacer again)
				Engine.max_fps = m
		"scale50":
			var s := _vp.scaling_3d_scale
			_vp.scaling_3d_scale = 0.5
			return func() -> void: _vp.scaling_3d_scale = s
		"msaa_off":
			var a := _vp.msaa_3d
			_vp.msaa_3d = Viewport.MSAA_DISABLED
			return func() -> void: _vp.msaa_3d = a
		"sun_shadow_off":
			# TimeOfDay sets the light's shadow every frame from the setting: the setting, not saved
			var v: String = GraphicsSettings.values["shadows"]
			GraphicsSettings.values["shadows"] = "off"
			return func() -> void: GraphicsSettings.values["shadows"] = v
		"r21_off", "bounds_off", "view_cull_off", "split_off":
			var vc := ShadowViewCull.enabled
			var ps := ShadowViewCull.per_split
			var tb := MasterVegetation.tight_bounds
			if c == "r21_off" or c == "view_cull_off":
				ShadowViewCull.enabled = false
			if c == "split_off":
				ShadowViewCull.per_split = false
			if c == "r21_off" or c == "bounds_off":
				MasterVegetation.tight_bounds = false
				_rings_again()
			return func() -> void:
				ShadowViewCull.enabled = vc
				ShadowViewCull.per_split = ps
				if MasterVegetation.tight_bounds != tb:
					MasterVegetation.tight_bounds = tb
					_rings_again()
		"shadow_hard", "shadow_4096":
			return GraphicsSettings.shadow_condition(c, wd.get("_sun"))
		"leaf_mip_off":
			var b := VegLibrary.shadow_mip_bias
			VegLibrary.set_shadow_mip_bias(0.0)
			return func() -> void: VegLibrary.set_shadow_mip_bias(b)
		"leaf_shadow_off", "full_off", "light_off", "far_off":
			var nodes := _group(c)
			var was := []
			for n: Node3D in nodes:
				was.append(n.visible)
				n.visible = false
			return func() -> void:
				for i in nodes.size():
					if is_instance_valid(nodes[i]):
						(nodes[i] as Node3D).visible = was[i]
	return func() -> void: pass


## The rings around the truck put into their MultiMeshes again (round 21 A/B: their bounding boxes).
func _rings_again() -> void:
	var vs: MasterVegetation = wd.get("mregion").get("veg_stream")
	if vs:
		vs._applied.clear()
		vs.update((wd.call("truck") as Node3D).global_position, true)


func _group(c: String) -> Array:
	var reg: Node = wd.get("mregion")
	var out := []
	for n: Node in reg.find_children("*", "MultiMeshInstance3D", true, false):
		var nm := String(n.name)
		match c:
			"leaf_shadow_off":
				if "_lod1shadow_" in nm:
					out.append(n)
			"full_off":
				if "_lod0_" in nm:
					out.append(n)
			"light_off":
				if "_lod1_" in nm and not ("_lod1shadow_" in nm):
					out.append(n)
			"far_off":
				if nm.begins_with("FarTrees_") or nm.begins_with("TreeShadows_") or nm.begins_with("HorizonTrees_"):
					out.append(n)
	return out


func _veg_counts() -> String:
	var parts := []
	for g in [["full_off", "modelos completos"], ["light_off", "ligeros"], ["leaf_shadow_off", "nivel de sombra"]]:
		var n := 0
		for mi: MultiMeshInstance3D in _group(g[0]):
			if mi.is_visible_in_tree() and mi.multimesh:
				var c := mi.multimesh.visible_instance_count
				n += mi.multimesh.instance_count if c < 0 else c
		parts.append("%s %d" % [g[1], n])
	return ", ".join(parts)


# ------------------------------------------------------------------ thermal test (4 × 15 min)

## (thermal round, 15 Dec 2026; the owner: "run four consecutive 15-minute tests: open road, dense
## forest, mixed environments, night driving"). The truck is carried along a road at 90 km/h the
## whole time (no physics change, it turns round at a road's end); the clock stands still (11:00,
## night 22:00 with the headlights on); the player's graphics settings and THERMAL PROTECTION as
## they are: run it once with the protection OFF (before) and once ON (after), from a cool phone.
## Every minute one line: FPS, 1 % low, frame times, game / render CPU, GPU, the thermal readings,
## memory and what the thermal protection draws; at the end of each round its summary; a picture
## halfway through each round (next to the TXT, not on a computer without a screen).
## `-- --soak[=minutes]` runs it from the command line (`--soak=1`: one minute per round).
const SOAK_MIN := 15.0
const SOAK_ITEM := "THERMAL TEST 4×15 MIN (≈62 MIN)"
const SOAK_ROUNDS := [
	["open", "Carretera abierta (salida)", 11.0],
	["forest", "Bosque denso (vista_montes)", 11.0],
	["mixed", "Entornos mixtos (la carretera más larga: pueblos, campo, bosque, montaña)", 11.0],
	["night", "Conducción nocturna (salida, 22:00, luces encendidas)", 22.0],
]
var soak_min := SOAK_MIN
var soak_rows := [] ## per round: [name, summary Dictionary] (the tests read it)
var soak_shots := PackedStringArray()


func start_soak(minutes := SOAK_MIN) -> void:
	if running:
		return
	running = true
	cancelled = false
	soak_min = minutes
	soak_rows.clear()
	soak_shots.clear()
	_spikes.clear()
	_spike_count = 0
	_spike_prev = 0
	var tm0 := time_mul
	time_mul = 1.0
	_vp = get_viewport()
	_rid = _vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_rid, true)
	_make_overlay()
	var tod: Node = wd.get("tod")
	var hour0: float = tod.get("hour")
	var speed0: int = tod.get("speed_index")
	tod.set("speed_index", 2) # the clock stands still (TimeOfDay.SPEEDS: paused)
	var lights: Variant = wd.get("driving").get("lights")
	var lights0: bool = lights.get("headlights") if lights != null else false
	var gov := ThermalGovernor.node
	var out := PackedStringArray()
	out.append("PRUEBA TÉRMICA 4 × %s MIN — %s" % [_num(soak_min), Time.get_datetime_string_from_system(false, true)])
	out.append_array(_device_info())
	out.append("Protección térmica: %s" % (gov.describe() if gov else "no disponible"))
	out.append("Minuto desde que abriste el juego: %.1f" % (Time.get_ticks_msec() / 60000.0))
	var first_ms := Time.get_ticks_msec()
	for r in SOAK_ROUNDS:
		if cancelled:
			break
		out.append_array(await _soak_round(r[0], r[1], r[2], first_ms))
	out.append("")
	out.append("=== Resumen de las 4 pruebas ===")
	for row: Array in soak_rows:
		var d: Dictionary = row[1]
		var wt := "%.2f W" % float(d["watts"]) if not is_nan(float(d.get("watts", NAN))) else "no disponible"
		out.append("%s: %s · consumo medio %s · térmico al empezar %s / al acabar %s · nivel de protección máximo %d" % [row[0], d["line"], wt, d["t0"], d["t1"], int(d["max_level"])])
	out.append_array(_spike_lines())
	if cancelled:
		out.append("")
		out.append("(prueba cancelada)")
	tod.set("speed_index", speed0)
	tod.set("hour", hour0)
	tod.call("apply")
	if lights != null:
		lights.call("set_headlights", lights0)
	_park()
	RenderingServer.viewport_set_measure_render_time(_rid, false)
	time_mul = tm0
	text = "\n".join(out)
	last_text = text
	_save(text)
	if _layer:
		_layer.queue_free()
		_layer = null
	running = false
	finished.emit(text)


func _num(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v


func _soak_round(kind: String, name_es: String, hour: float, first_ms: int) -> PackedStringArray:
	var out := PackedStringArray()
	out.append("")
	out.append("=== %s ===" % name_es)
	_status_text("%s: cargando…" % name_es)
	var tod: Node = wd.get("tod")
	tod.set("hour", hour)
	tod.call("apply")
	var lights: Variant = wd.get("driving").get("lights")
	if lights != null:
		lights.call("set_headlights", kind == "night")
	var ok := false
	if kind == "mixed":
		ok = _longest_road()
	else:
		var target: Vector3 = FOREST_POINT if kind == "forest" else (wd.get("mregion").get("spawn_xf") as Transform3D).origin
		ok = _road_at(target)
	if not ok:
		out.append("no se encontró la carretera")
		return out
	var road: RoadPath = _carry["road"]
	_carry["bounce"] = true
	_carry["dir"] = 1 if float(_carry["s"]) < road.length * 0.5 else -1
	_carry["lane"] = road.profile.drive_lane(int(_carry["dir"]))
	out.append("carretera %s, %.1f km; empieza a %.1f km de su inicio" % [road.id + (" (%s)" % road.display_name if road.display_name != "" else ""), road.length / 1000.0, float(_carry["s"]) / 1000.0])
	await wd.call("load_around", _xf().origin, "Loading")
	_carry["speed"] = 0.0
	await _wait(2.5)
	out.append("al empezar — %s" % _soak_temps())
	var t0 := _soak_temps(true)
	_carry["speed"] = DRIVE_SPEED
	var total := soak_min * 60.0
	var n := maxi(1, ceili(total / 60.0 - 0.001))
	var every := total / n
	var all := _new_samples()
	var max_level := 0
	var gov := ThermalGovernor.node
	# (thermal round 2) the power drawn from the battery, per minute and over the round
	var w_sum := 0.0
	var w_n := 0
	if gov:
		gov.take_power()
	for m in n:
		if cancelled:
			break
		_status_text("%s: minuto %d de %d…" % [name_es, m + 1, n])
		_samples = _new_samples()
		_t_prev = Time.get_ticks_usec()
		_rec = true
		await _wait(every * 0.5)
		if m == n / 2:
			_soak_shot(kind)
		await _wait(every * 0.5)
		_rec = false
		for k in all:
			(all[k] as Array).append_array(_samples[k])
		var w := NAN
		if gov:
			max_level = maxi(max_level, gov.level)
			w = gov.take_power()
			if not is_nan(w):
				w_sum += w
				w_n += 1
		out.append("min %2d (%.1f desde el inicio de la prueba): %s · %s · %s · mem %.0f MB, vídeo %.0f MB · %s" % [
			m + 1, (Time.get_ticks_msec() - first_ms) / 60000.0, _summary(_samples), _load_text(_samples, w), _soak_temps(),
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0,
			_gov_short()])
	_carry["speed"] = 0.0
	var line := _summary(all)
	out.append("RESUMEN %s: %s · vueltas en los extremos de la carretera %d" % [name_es, line, int(_carry.get("turns", 0))])
	out.append("al acabar — %s" % _soak_temps())
	var w_avg := w_sum / w_n if w_n > 0 else NAN
	out.append("consumo medio de la vuelta: %s" % ("%.2f W" % w_avg if not is_nan(w_avg) else "no disponible (el móvil no lo da, o está cargando)"))
	soak_rows.append([name_es, {"line": line, "t0": t0, "t1": _soak_temps(true), "max_level": max_level, "watts": w_avg,
		"frames": (all["frame"] as Array).size(), "gpu": _avg(all["gpu"]), "game": _avg(all["game"]), "rcpu": _avg(all["rcpu"])}])
	return out


## The longest road of the region (it crosses villages, fields, forest and mountains), from its start.
func _longest_road() -> bool:
	var best: RoadPath = null
	for r: RoadPath in wd.get("mregion").get("roads"):
		if r.rows() >= 2 and (best == null or r.length > best.length):
			best = r
	if best == null:
		return false
	_carry = {"road": best, "s": 20.0, "dir": 1, "lane": best.profile.drive_lane(1), "speed": 0.0}
	return true


## The thermal readings (Android: status, headroom, battery; the readable zones), short.
func _soak_temps(short := false) -> String:
	var gov := ThermalGovernor.node
	if short:
		return gov.reading_text() if gov else "no disponible"
	var bat := ThermalGovernor.read_battery_c() if gov == null else gov.battery_c
	return "térmico: %s%s" % [gov.reading_text() if gov else "batería %s" % ("%.1f °C" % bat if not is_nan(bat) else "no disponible"), _zones_text()]


func _zones_text() -> String:
	var zones := []
	for i in 64:
		var base := "/sys/class/thermal/thermal_zone%d" % i
		if not FileAccess.file_exists(base + "/temp"):
			if i > 8:
				break
			continue
		var t := _read_num(base + "/temp")
		if t <= -1000.0:
			continue
		zones.append([t / 1000.0 if t > 1000.0 else t, FileAccess.get_file_as_string(base + "/type").strip_edges()])
	if zones.is_empty():
		return ""
	zones.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var zs := []
	for z in zones.slice(0, 3):
		zs.append("%s %.1f °C" % [z[1], z[0]])
	return ", zonas legibles: " + ", ".join(zs)


func _gov_short() -> String:
	var gov := ThermalGovernor.node
	if gov == null:
		return "protección: no disponible"
	return "protección %s nivel %d · 3D %d %% · sombra %.1f m · FPS límite %d · reintentos de FPS %d" % ["ON" if gov.enabled else "OFF", gov.level,
		roundi(GraphicsSettings.effective_scale() * 100.0), GraphicsSettings.shadow_distance(), GraphicsSettings.target_fps(), gov.retries]


## (thermal round 2) How busy the GPU and the CPU were (their time per frame over the frame's
## time: 100 % = no rest between frames, the chip never idles), and the power (W) of the minute.
func _load_text(sm: Dictionary, w: float) -> String:
	var fr := _avg(sm["frame"])
	if fr <= 0.0:
		return "carga: sin datos"
	return "carga GPU %d %% · CPU (juego + render) %d %% · consumo %s" % [roundi(_avg(sm["gpu"]) / fr * 100.0),
		roundi((_avg(sm["game"]) + _avg(sm["rcpu"])) / fr * 100.0), "%.2f W" % w if not is_nan(w) else "no disponible"]


func _soak_shot(kind: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var img := _vp.get_texture().get_image()
	if img == null or img.is_empty():
		return
	var dir := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join("TruckDrive")
	if dir == "TruckDrive" or DirAccess.make_dir_recursive_absolute(dir) != OK:
		dir = "user://benchmark"
		DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("termico_%s_%s.jpg" % [kind, Time.get_datetime_string_from_system().replace(":", "-")])
	if img.save_jpg(path, 0.85) == OK:
		soak_shots.append(ProjectSettings.globalize_path(path))


# ------------------------------------------------------------------ per frame

func _frame_end() -> void:
	var t := Time.get_ticks_usec()
	var game := (t - _p_start) / 1000.0 + _ph_acc
	_ph_acc = 0.0
	if running:
		_note_spike(t, game)
	if not _rec:
		_skip = true
		return
	if _skip: # the first frame after the start counts from the start, not from a frame
		_skip = false
		_t_prev = t
		return
	(_samples["frame"] as Array).append((t - _t_prev) / 1000.0)
	_t_prev = t
	(_samples["game"] as Array).append(game)
	(_samples["gpu"] as Array).append(RenderingServer.viewport_get_measured_render_time_gpu(_rid))
	(_samples["rcpu"] as Array).append(RenderingServer.viewport_get_measured_render_time_cpu(_rid) + RenderingServer.get_frame_setup_time_cpu())
	(_samples["draws"] as Array).append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	(_samples["tris"] as Array).append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))


## (round 21) Every frame of the whole test over SPIKE_MS (measured or not: loading, the A/B
## changes too), with what the frame did: the main thread's game time and, of it, the streaming
## (sectors freed, build jobs and which, the vegetation rings, the far landscape), the render's CPU
## time (a shader or pipeline compiled while drawing shows here), the GPU time, the memory.
const SPIKE_MS := 50.0
var _phase := ""
var _spikes := []
var _spike_prev := 0
var _spike_count := 0


func _note_spike(t: int, game: float) -> void:
	var fr := (t - _spike_prev) / 1000.0 if _spike_prev > 0 else 0.0
	_spike_prev = t
	if fr < SPIKE_MS:
		return
	_spike_count += 1
	var reg: Node = wd.get("mregion")
	var fl: Dictionary = reg.get("frame_log") if reg else {}
	var st := ""
	if not fl.is_empty():
		st = "streaming %.1f (liberar %.1f×%d, trabajos %.1f %s, árboles cercanos %.1f, paisaje lejano %.1f)" % [
			float(fl.get("total", 0.0)), float(fl.get("free", 0.0)), int(fl.get("freed", 0)), float(fl.get("jobs", 0.0)),
			str(fl.get("what", [])), float(fl.get("veg", 0.0)), float(fl.get("horizon", 0.0))]
	var e := [fr, "%.0f ms [%s] · juego %.1f ms · %s · CPU render %.1f · GPU %.1f · mem %.0f MB" % [fr, _phase, game, st,
		RenderingServer.viewport_get_measured_render_time_cpu(_rid) + RenderingServer.get_frame_setup_time_cpu(),
		RenderingServer.viewport_get_measured_render_time_gpu(_rid), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0]]
	_spikes.append(e)
	if _spikes.size() > 40: # the 40 worst are kept
		_spikes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		_spikes.resize(40)


func _spike_lines() -> PackedStringArray:
	var out := PackedStringArray()
	out.append("")
	out.append("Tirones (fotogramas de más de %d ms) en toda la prueba: %d. Los peores:" % [int(SPIKE_MS), _spike_count])
	_spikes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for i in mini(_spikes.size(), 15):
		out.append("   " + str(_spikes[i][1]))
	return out


func _physics_process(delta: float) -> void:
	if not running or _carry.is_empty() or wd.get("driving") == null:
		return
	var road: RoadPath = _carry["road"]
	var sp: float = _carry.get("speed", 0.0)
	_carry["s"] = clampf(float(_carry["s"]) + int(_carry["dir"]) * sp * delta, 15.0, road.length - 15.0)
	# (thermal test) at the end of the road the truck turns round and drives back
	if _carry.get("bounce", false) and sp > 0.0 and (float(_carry["s"]) <= 15.0 or float(_carry["s"]) >= road.length - 15.0):
		_carry["dir"] = -int(_carry["dir"])
		_carry["lane"] = road.profile.drive_lane(int(_carry["dir"]))
		_carry["turns"] = int(_carry.get("turns", 0)) + 1
	var tr := wd.call("truck") as TruckVehicle
	tr.place(_xf(), sp)
	tr.handbrake = sp == 0.0


func _xf() -> Transform3D:
	var road: RoadPath = _carry["road"]
	var xf := road.frame_at(float(_carry["s"]), float(_carry.get("lane", 0.0)), int(_carry.get("dir", 1)))
	return Transform3D(xf.basis, xf.origin + Vector3(0, 0.3, 0))


func _road_at(p: Vector3) -> bool:
	var best: RoadPath = null
	var best_s := 0.0
	var best_d := INF
	for r: RoadPath in wd.get("mregion").get("roads"):
		if r.rows() < 2 or r.length < 600.0:
			continue
		var sl := r.nearest(p)
		var c := r.frame_at(sl.x).origin
		var d := Vector2(c.x - p.x, c.z - p.z).length()
		if d < best_d:
			best_d = d
			best = r
			best_s = sl.x
	if best == null:
		return false
	_carry = {"road": best, "s": best_s, "dir": 1, "lane": best.profile.drive_lane(1), "speed": 0.0}
	return true


## The truck left stopped where the test ended, parking brake on, its physics as before.
func _park() -> void:
	if _carry.is_empty():
		return
	var tr := wd.call("truck") as TruckVehicle
	var xf := _xf()
	_carry = {}
	tr.place(xf)
	tr.handbrake = true
	tr.drivetrain.set_selector("N", 0.0)
	tr.reset_physics_interpolation()
	(wd.get("driving").get("camera") as Node).call("reset_physics_interpolation")


func _wait(secs: float) -> void:
	var end := Time.get_ticks_msec() + int(secs * time_mul * 1000.0)
	while Time.get_ticks_msec() < end and not cancelled:
		await get_tree().process_frame


func _avg(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for v in a:
		s += v
	return s / a.size()


# ------------------------------------------------------------------ the phone

func _device_info() -> PackedStringArray:
	var o := PackedStringArray()
	var gs := GraphicsSettings
	var win := DisplayServer.window_get_size()
	var s3 := _vp.scaling_3d_scale
	var vs_names := {DisplayServer.VSYNC_DISABLED: "apagado", DisplayServer.VSYNC_ENABLED: "encendido",
		DisplayServer.VSYNC_ADAPTIVE: "adaptativo", DisplayServer.VSYNC_MAILBOX: "mailbox"}
	o.append("Teléfono: %s · %s · Android %s" % [OS.get_model_name(), OS.get_processor_name(), OS.get_version()])
	o.append("GPU: %s (%s) · %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_api_version()])
	o.append("Pantalla: %s, refresco %s Hz · ventana %d x %d · 3D %d x %d (escala %d %%) · MSAA %s" % [
		str(DisplayServer.screen_get_size()), "desconocido" if is_nan(DisplayServer.screen_get_refresh_rate()) or DisplayServer.screen_get_refresh_rate() <= 0.0 else "%.1f" % DisplayServer.screen_get_refresh_rate(), win.x, win.y,
		int(win.x * s3), int(win.y * s3), roundi(s3 * 100.0), ["no", "2x", "4x", "8x"][int(_vp.msaa_3d)]])
	o.append("Modos de la pantalla (Android): %s" % _display_modes())
	o.append("Límite de FPS: %d · VSync %s · ritmo de fotogramas de Android (Swappy): %s, modo %s" % [
		Engine.max_fps, vs_names.get(DisplayServer.window_get_vsync_mode(), "?"),
		str(ProjectSettings.get_setting("display/window/frame_pacing/android/enable_frame_pacing", "?")),
		str(ProjectSettings.get_setting("display/window/frame_pacing/android/swappy_mode", "?"))])
	o.append("Física: %d Hz · hilos del render: %s" % [Engine.physics_ticks_per_second, str(ProjectSettings.get_setting("rendering/driver/threads/thread_model", "?"))])
	o.append("Ajustes gráficos: %s" % gs.describe())
	o.append("Memoria: estática %.0f MB · vídeo %.0f MB" % [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0])
	return o


func _activity() -> Variant:
	if not Engine.has_singleton("AndroidRuntime"):
		return null
	var rt: Object = Engine.get_singleton("AndroidRuntime")
	return rt.call("getActivity")


func _display_modes() -> String:
	var act: Variant = _activity()
	if act == null:
		return "no disponible"
	var wm: Variant = act.call("getWindowManager")
	if wm == null:
		return "no disponible"
	var disp: Variant = wm.call("getDefaultDisplay")
	if disp == null:
		return "no disponible"
	var cur: Variant = disp.call("getMode")
	var cur_id: int = int(cur.call("getModeId")) if cur != null else -1
	var modes: Variant = disp.call("getSupportedModes")
	var parts := []
	if modes is Array:
		for m: Variant in modes:
			if m == null:
				continue
			parts.append("%s%dx%d@%.0f" % ["*" if int(m.call("getModeId")) == cur_id else "", int(m.call("getPhysicalWidth")),
				int(m.call("getPhysicalHeight")), float(m.call("getRefreshRate"))])
	return "%s (actual: %.1f Hz)" % [", ".join(parts) if parts.size() > 0 else "?", float(disp.call("getRefreshRate"))]


## Temperatures that can be read: Android's thermal status (0 none … 6 shutdown) and headroom
## (1.0 = the point where the phone throttles), the battery, the hottest readable thermal zones.
func _temps() -> String:
	var parts := []
	var act: Variant = _activity()
	if act != null:
		var pm: Variant = act.call("getSystemService", "power")
		if pm != null:
			var st: Variant = pm.call("getCurrentThermalStatus")
			if st != null:
				parts.append("estado térmico %d (0 normal … 3 fuerte, 4+ crítico)" % int(st))
			var hr: Variant = pm.call("getThermalHeadroom", 10)
			if hr != null and not is_nan(float(hr)):
				parts.append("margen térmico %.2f (1.0 = empieza a bajar velocidad)" % float(hr))
	var bt := _read_num("/sys/class/power_supply/battery/temp")
	if bt > -1000.0:
		parts.append("batería %.1f °C" % (bt / 10.0))
	var zones := []
	for i in 64:
		var base := "/sys/class/thermal/thermal_zone%d" % i
		if not FileAccess.file_exists(base + "/temp"):
			if i > 8:
				break
			continue
		var t := _read_num(base + "/temp")
		if t <= -1000.0:
			continue
		var typ := FileAccess.get_file_as_string(base + "/type").strip_edges()
		var c := t / 1000.0 if t > 1000.0 else t
		zones.append([c, typ])
	if zones.size() > 0:
		zones.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		var zs := []
		for z in zones.slice(0, 4):
			zs.append("%s %.1f °C" % [z[1], z[0]])
		parts.append("zonas: " + ", ".join(zs))
	return "; ".join(parts) if parts.size() > 0 else "no disponible"


func _read_num(path: String) -> float:
	if not FileAccess.file_exists(path):
		return -1.0e9
	var s := FileAccess.get_file_as_string(path).strip_edges()
	return float(s) if s.is_valid_float() or s.is_valid_int() else -1.0e9


# ------------------------------------------------------------------ screen

func _make_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 20
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_layer)
	var block := Control.new() # the controls behind are not touched during the test
	block.set_anchors_preset(Control.PRESET_FULL_RECT)
	block.mouse_filter = Control.MOUSE_FILTER_STOP
	_layer.add_child(block)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	bg.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bg.offset_bottom = 64
	_layer.add_child(bg)
	_status = Label.new()
	_status.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_status.offset_top = 8
	_status.offset_left = 20
	_status.offset_right = -180
	_status.add_theme_font_size_override("font_size", 20)
	_layer.add_child(_status)
	var cancel := Button.new()
	cancel.text = "CANCELAR"
	cancel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	cancel.offset_left = -170
	cancel.offset_right = -12
	cancel.offset_top = 8
	cancel.offset_bottom = 56
	cancel.pressed.connect(func() -> void: cancelled = true)
	_layer.add_child(cancel)


func _status_text(s: String) -> void:
	_phase = s
	if _status:
		_status.text = "Prueba de rendimiento — no toques la pantalla. %s" % s


## The results on screen: a scrollable text, COPY (clipboard) and CLOSE.
func show_results(parent: Node, t: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.07, 0.94)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(bg)
	var te := TextEdit.new()
	te.text = t
	te.editable = false
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.set_anchors_preset(Control.PRESET_FULL_RECT)
	te.offset_left = 16
	te.offset_top = 16
	te.offset_right = -16
	te.offset_bottom = -80
	te.add_theme_font_size_override("font_size", 15)
	layer.add_child(te)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_top = -70
	row.offset_bottom = -12
	row.offset_left = 16
	row.offset_right = -16
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	layer.add_child(row)
	var copy := Button.new()
	copy.text = "COPIAR"
	copy.custom_minimum_size = Vector2(220, 56)
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(t)
		copy.text = "COPIADO ✓")
	row.add_child(copy)
	# the saved TXT, whole, through Android's share menu (ChatGPT, Drive, Files, mail…)
	var share := Button.new()
	share.name = "Share"
	share.text = "COMPARTIR INFORME COMPLETO"
	share.custom_minimum_size = Vector2(340, 56)
	share.disabled = _saved_res_path == ""
	share.pressed.connect(func() -> void:
		var r := share_report(_saved_res_path)
		share.text = "COMPARTIR INFORME COMPLETO" if r == "" else r)
	row.add_child(share)
	var close := Button.new()
	close.text = "CERRAR"
	close.custom_minimum_size = Vector2(220, 56)
	close.pressed.connect(func() -> void: layer.queue_free())
	row.add_child(close)
	var path_l := Label.new()
	path_l.text = "Guardado en: %s" % _saved_path
	path_l.add_theme_font_size_override("font_size", 13)
	path_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	path_l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	path_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(path_l)


var _saved_path := "" ## shown on screen (the file system's path)
var _saved_res_path := "" ## the same file for FileAccess ("" when it could not be saved)


func _save(t: String) -> void:
	var dir := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join("TruckDrive")
	if dir == "TruckDrive" or DirAccess.make_dir_recursive_absolute(dir) != OK:
		dir = "user://benchmark"
		DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("rendimiento_%s.txt" % Time.get_datetime_string_from_system().replace(":", "-"))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null and not dir.begins_with("user://"):
		DirAccess.make_dir_recursive_absolute("user://benchmark")
		path = "user://benchmark".path_join(path.get_file())
		f = FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(t)
		f.close()
		_saved_path = ProjectSettings.globalize_path(path)
		_saved_res_path = path
	else:
		_saved_path = "(no se pudo guardar)"
		_saved_res_path = ""


## The newest saved report (Pictures/TruckDrive, else user://benchmark), "" when there is none.
static func latest_report() -> String:
	var best := ""
	var best_t := -1
	var pics := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	var dirs := ["user://benchmark"]
	if pics != "":
		dirs.push_front(pics.path_join("TruckDrive"))
	for d: String in dirs:
		if not DirAccess.dir_exists_absolute(d):
			continue
		for f in DirAccess.get_files_at(d):
			if not (f.begins_with("rendimiento_") and f.ends_with(".txt")):
				continue
			var p := d.path_join(f)
			var t := int(FileAccess.get_modified_time(p))
			if t > best_t or (t == best_t and f > best.get_file()):
				best_t = t
				best = p
	return best


## Opens the saved TXT and shares its whole text through Android's share menu (ACTION_SEND
## with the text and the file itself, so it can go to ChatGPT, mail or chat apps, or be saved
## in Drive or Files). Elsewhere the file is opened with the system's text viewer. Returns ""
## when the menu was asked for, else what went wrong (Spanish, for the button).
func share_report(path: String) -> String:
	if path == "" or not FileAccess.file_exists(path):
		return "NO HAY INFORME GUARDADO"
	var body := FileAccess.get_file_as_string(path)
	if body.strip_edges() == "":
		return "NO SE PUDO LEER EL INFORME"
	var abs_path := ProjectSettings.globalize_path(path)
	if not Engine.has_singleton("AndroidRuntime"):
		return "" if OS.shell_open(abs_path) == OK else "NO SE PUDO ABRIR EL ARCHIVO"
	var rt: Object = Engine.get_singleton("AndroidRuntime")
	var act: Object = rt.call("getActivity")
	if act == null:
		return "NO SE PUDO ABRIR EL MENÚ"
	var job := func() -> void: _share_android(act, abs_path, body)
	act.call("runOnUiThread", rt.call("createRunnableFromGodotCallable", job))
	return ""


## (Android UI thread) The share menu with the report's text and, when Godot's FileProvider can
## give a link to the file, the TXT itself (read permission granted to the app chosen).
static func _share_android(act: Object, abs_path: String, body: String) -> void:
	var intent_c: Object = JavaClassWrapper.wrap("android.content.Intent")
	if intent_c == null:
		return
	var it: Object = intent_c.call("Intent", "android.intent.action.SEND")
	if it == null:
		return
	it.call("setType", "text/plain")
	it.call("putExtra", "android.intent.extra.SUBJECT", "Truck Drive · " + abs_path.get_file())
	it.call("putExtra", "android.intent.extra.TEXT", body)
	var fp: Object = JavaClassWrapper.wrap("androidx.core.content.FileProvider")
	var file_c: Object = JavaClassWrapper.wrap("java.io.File")
	if fp != null and file_c != null:
		var f: Object = file_c.call("File", abs_path)
		var uri: Object = fp.call("getUriForFile", act, str(act.call("getPackageName")) + ".fileprovider", f) if f != null else null
		if uri != null:
			it.call("putExtra", "android.intent.extra.STREAM", uri)
			it.call("addFlags", 1) # FLAG_GRANT_READ_URI_PERMISSION
	var chooser: Object = intent_c.call("createChooser", it, "Compartir informe completo")
	act.call("startActivity", chooser if chooser != null else it)
