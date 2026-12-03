## Sonido del camión.
## Motor: grabación real del Scania V8 del usuario (sounds/motor_*.ogg, preparada con
## tools/preparar_sonido_motor.py). Varias capas en bucle que se mezclan y cambian de tono
## según las rpm, el acelerador y la carga: ralentí, carga media, carga alta y retención
## (freno motor). Además: arranque, apagado, cambios de marcha y escape.
## Dentro de la cabina el motor pasa por un filtro (suena apagado y grave, con vibración);
## fuera suena abierto, con más escape, y más lejos con la cámara lejana.
## Lo demás (turbo, rodadura, lluvia, bocina, intermitente, aire de los frenos) se sintetiza.
extends Node

const RATE := 22050.0

# Capas en bucle: archivo y rpm del juego a las que se grabó (tono original).
# La grabación va de 500 rpm (ralentí real) a ~1170; el juego usa ralentí 650, así que se escala x1.3.
const LAYERS := {
	"idle": ["res://sounds/motor_ralenti.ogg", 650.0],
	"mid": ["res://sounds/motor_carga_media.ogg", 1300.0],
	"high": ["res://sounds/motor_carga_alta.ogg", 1521.0],
	"off": ["res://sounds/motor_retencion.ogg", 1417.0],
}

var truck
var rain := 0.0
var cabin := false
var far := false                  # cámara lejana

var engine_bus := -1
var _lowpass: AudioEffectLowPassFilter
var _shelf: AudioEffectLowShelfFilter
var _players := {}                # nombre -> AudioStreamPlayer
var _start_player: AudioStreamPlayer
var _stop_player: AudioStreamPlayer
var _muffle := 0.0                # 0 fuera, 1 dentro de la cabina (transición suave)
var _load := 0.0                  # carga del motor suavizada
var _last_state := ""
var _last_gear := 1
var _shift_dip := 0.0             # caída del sonido al pisar el embrague
var levels := {}                  # volumen lineal de cada capa (para las pruebas)

# --- Sintetizador para los efectos pequeños
var _gen: AudioStreamPlayer
var _pb: AudioStreamGeneratorPlayback
var _horn_phase := 0.0
var _turbo_phase := 0.0
var _rain_lp := 0.0
var _road_lp := 0.0
var _air := 0.0
var _air_lp := 0.0
var _shift_air := 0.0
var _click := 0.0
var _last_blink := false
var _was_braking := false
var _thunder_wait := -1.0
var _thunder := 0.0
var _thunder_lp := 0.0
var _thunder_lp2 := 0.0
var _thunder_t := 0.0


## Trueno que suena tras un relámpago (más retraso = más lejos y más grave).
func thunder(delay: float, strength: float) -> void:
	_thunder_wait = delay
	_thunder = strength * clampf(1.4 - delay * 0.25, 0.4, 1.0)


func _ready() -> void:
	_build_bus()
	for key in LAYERS:
		var p := AudioStreamPlayer.new()
		p.name = "Motor_" + key
		var s: AudioStream = load(LAYERS[key][0])
		if s is AudioStreamOggVorbis:
			s.loop = true
		p.stream = s
		p.bus = AudioServer.get_bus_name(engine_bus)
		p.volume_db = -80.0
		add_child(p)
		_players[key] = p
		levels[key] = 0.0
	_start_player = _one_shot("res://sounds/motor_arranque.ogg", "Arranque")
	_stop_player = _one_shot("res://sounds/motor_parada.ogg", "Parada")

	_gen = AudioStreamPlayer.new()
	_gen.name = "Efectos"
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.15
	_gen.stream = gen
	_gen.volume_db = -4.0
	add_child(_gen)
	_gen.play()
	_pb = _gen.get_stream_playback()


func _one_shot(path: String, n: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = n
	var s: AudioStream = load(path)
	if s is AudioStreamOggVorbis:
		s.loop = false
	p.stream = s
	p.bus = AudioServer.get_bus_name(engine_bus)
	add_child(p)
	return p


## Bus "Motor": filtro paso bajo (cabina / distancia) y realce de graves (escape y vibración).
func _build_bus() -> void:
	engine_bus = AudioServer.get_bus_index("Motor")
	if engine_bus == -1:
		engine_bus = AudioServer.bus_count
		AudioServer.add_bus(engine_bus)
		AudioServer.set_bus_name(engine_bus, "Motor")
		AudioServer.set_bus_send(engine_bus, "Master")
		_lowpass = AudioEffectLowPassFilter.new()
		_lowpass.cutoff_hz = 16000.0
		_lowpass.resonance = 0.5
		AudioServer.add_bus_effect(engine_bus, _lowpass)
		_shelf = AudioEffectLowShelfFilter.new()
		_shelf.cutoff_hz = 160.0
		_shelf.gain = 1.3
		AudioServer.add_bus_effect(engine_bus, _shelf)
		var comp := AudioEffectCompressor.new()   # equilibra el volumen entre capas
		comp.threshold = -10.0
		comp.ratio = 3.0
		comp.attack_us = 8000.0
		comp.release_ms = 200.0
		AudioServer.add_bus_effect(engine_bus, comp)
	else:
		_lowpass = AudioServer.get_bus_effect(engine_bus, 0)
		_shelf = AudioServer.get_bus_effect(engine_bus, 1)


func _process(delta: float) -> void:
	if truck == null:
		return
	_update_engine(delta)
	_update_effects()


# ================================================================ Motor
func _update_engine(delta: float) -> void:
	var state: String = truck.engine_state
	if state != _last_state:
		if state == "starting":
			_stop_player.stop()
			_start_player.play()
		elif state == "stopping":
			_stop_player.play()
		_last_state = state

	# Cambio de marcha: el embrague corta la carga un momento y suelta aire
	if truck.gear != _last_gear:
		_shift_dip = 1.0
		_shift_air = 1.0
		_last_gear = truck.gear
	_shift_dip = move_toward(_shift_dip, 0.0, delta * 2.5)

	var r: float = truck.rpm
	var running: float = truck.engine_running_amount()      # 0 parado, 1 en marcha
	# Carga: acelerador + esfuerzo real del motor (cuesta arriba, peso)
	var target_load: float = 0.0
	if state == "on" and truck.gear_mode != "N" and truck.shift_timer <= 0.0:
		var accel: float = truck.throttle if truck.gear_mode != "R" else truck.brake
		target_load = clampf(maxf(accel * 0.75, truck.engine_load) + accel * 0.25, 0.0, 1.0)
	elif state == "on" and truck.gear_mode == "N":
		target_load = truck.throttle * 0.6
	_load = move_toward(_load, target_load, delta * (3.5 if target_load > _load else 2.2))
	var ld := _load * (1.0 - _shift_dip * 0.8)

	# Peso de cada capa según las rpm (fundidos de potencia constante)
	var g_idle := 1.0 - smoothstep(620.0, 1050.0, r)
	var hi := smoothstep(1300.0, 1650.0, r)
	var moving := 1.0 - g_idle
	var coast: float = truck.engine_braking_amount()       # 0..1 freno motor
	var g_mid := moving * (1.0 - hi) * lerpf(0.35, 1.0, ld)
	var g_high := moving * hi * lerpf(0.3, 1.0, ld)
	var g_off := moving * (1.0 - ld) * lerpf(0.75, 1.15, coast)
	# El ralentí suena más ronco con carga (arrancando cuesta arriba)
	g_idle *= lerpf(0.85, 1.2, ld)
	var master := lerpf(0.78, 1.0, clampf((r - 650.0) / 1600.0, 0.0, 1.0)) * lerpf(0.85, 1.08, ld) * running
	var gains := {"idle": g_idle, "mid": g_mid, "high": g_high, "off": g_off}
	for key in _players:
		var p: AudioStreamPlayer = _players[key]
		var lin: float = sqrt(clampf(gains[key], 0.0, 1.5)) * master
		levels[key] = lin
		if lin > 0.004:
			if not p.playing:
				p.play(randf() * 2.0)
			p.volume_db = linear_to_db(lin)
			p.pitch_scale = clampf(maxf(r, 120.0) / LAYERS[key][1], 0.3, 2.0)
		elif p.playing:
			p.stop()

	# Cabina / exterior / lejos: filtro y graves del bus
	_muffle = move_toward(_muffle, 1.0 if cabin else 0.0, delta * 3.0)
	var cut_out := 7000.0 if far else 16000.0
	_lowpass.cutoff_hz = lerpf(cut_out, 950.0, _muffle)
	_lowpass.resonance = lerpf(0.5, 0.9, _muffle)           # resonancia de la cabina
	_shelf.gain = lerpf(1.35 + 0.35 * ld, 1.9, _muffle)     # escape fuera / vibración grave dentro
	var bus_db := lerpf(-1.0 if not far else -6.0, -3.5, _muffle)
	AudioServer.set_bus_volume_db(engine_bus, bus_db)


# ================================================================ Efectos sintetizados
func _update_effects() -> void:
	if _pb == null:
		return
	var frames := _pb.get_frames_available()
	if frames <= 0:
		return
	var eng_load := _load
	var horn_on: bool = truck.horn
	var offroad: bool = not truck.on_road and absf(truck.speed) > 1.0
	var road_noise: float = clampf(absf(truck.speed) / 25.0, 0.0, 1.0) * (0.35 if offroad else 0.12)
	var turbo: float = eng_load * clampf((truck.rpm - 1000.0) / 900.0, 0.0, 1.0) * truck.engine_running_amount()
	var turbo_f: float = 2200.0 + truck.rpm * 1.6
	var inside := 0.55 if cabin else 1.0

	# Aire de los frenos al soltar el freno parado, y clic del intermitente
	var braking: bool = truck.brake > 0.3
	if _was_braking and not braking and absf(truck.speed) < 2.0:
		_air = 1.0
	_was_braking = braking
	var blink := fmod(Time.get_ticks_msec() / 1000.0, 0.8) < 0.4
	if truck.indicator != 0 and blink != _last_blink:
		_click = 1.0
	_last_blink = blink

	if _thunder_wait >= 0.0:
		_thunder_wait -= get_process_delta_time()
		if _thunder_wait < 0.0:
			_thunder_t = 0.0
	var thunder_on := _thunder_wait < 0.0 and _thunder > 0.0
	var buf := PackedVector2Array()
	buf.resize(frames)
	for i in frames:
		var noise := randf() - 0.5
		var s := 0.0
		# Trueno: retumbo grave que crece y se apaga en unos 4 s
		if thunder_on:
			_thunder_t += 1.0 / RATE
			_thunder_lp += (noise - _thunder_lp) * 0.02
			_thunder_lp2 += (_thunder_lp - _thunder_lp2) * 0.05
			var env := minf(_thunder_t / 0.15, 1.0) * exp(-_thunder_t * 0.9) * (0.7 + 0.3 * sin(_thunder_t * 9.0 + sin(_thunder_t * 3.1) * 4.0))
			s += _thunder_lp2 * 9.0 * env * _thunder * (0.7 if cabin else 1.0)
			if _thunder_t > 5.0:
				_thunder = 0.0
		# Silbido del turbo
		_turbo_phase = fmod(_turbo_phase + turbo_f / RATE, 1.0)
		s += sin(TAU * _turbo_phase) * 0.018 * turbo * inside
		# Rodadura y viento (ruido grave)
		_road_lp += (noise - _road_lp) * 0.08
		s += _road_lp * road_noise * 0.9
		# Lluvia (más fuerte dentro de la cabina por el techo)
		if rain > 0.0:
			_rain_lp += (randf() - 0.5 - _rain_lp) * 0.6
			s += _rain_lp * rain * (0.35 if cabin else 0.2)
		# Bocina de aire de dos tonos
		if horn_on:
			_horn_phase += 1.0 / RATE
			s += (signf(sin(TAU * 185.0 * _horn_phase)) * 0.12 + signf(sin(TAU * 233.0 * _horn_phase)) * 0.1)
		# Aire: frenos (largo) y caja de cambios (soplido corto al cambiar)
		var air := _air * 0.5 + _shift_air * 0.22
		if air > 0.0:
			_air_lp += (noise - _air_lp) * 0.55
			s += (noise - _air_lp) * air
			_air = maxf(0.0, _air - 1.0 / (RATE * 0.9))
			_shift_air = maxf(0.0, _shift_air - 1.0 / (RATE * 0.25))
		if _click > 0.0:
			s += _click * 0.4 * (1.0 if fmod(_click * 50.0, 1.0) < 0.5 else -1.0)
			_click = maxf(0.0, _click - 1.0 / (RATE * 0.015))
		s = clampf(s, -1.0, 1.0)
		buf[i] = Vector2(s, s)
	_pb.push_buffer(buf)
