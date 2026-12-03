## Sonido sintetizado en tiempo real: motor diésel, turbo, lluvia, bocina, intermitente y aire de los frenos.
extends AudioStreamPlayer

const RATE := 22050.0

var truck
var rain := 0.0
var cabin := false

var _pb: AudioStreamGeneratorPlayback
var _phase := 0.0
var _phase2 := 0.0
var _horn_phase := 0.0
var _lp := 0.0
var _lp2 := 0.0
var _rain_lp := 0.0
var _freq := 30.0
var _vol := 0.2
var _air := 0.0
var _click := 0.0
var _last_blink := false
var _was_braking := false


func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.15
	stream = gen
	volume_db = -4.0
	play()
	_pb = get_stream_playback()


func _process(_delta: float) -> void:
	if _pb == null or truck == null:
		return
	var frames := _pb.get_frames_available()
	if frames <= 0:
		return
	var target_freq: float = truck.rpm / 60.0 * 3.0
	var eng_load: float = maxf(truck.engine_load, truck.throttle * 0.4)
	var target_vol: float = 0.16 + 0.3 * eng_load + 0.08 * (truck.rpm / 2300.0)
	var muffle := 0.16 if cabin else 0.28
	var horn_on: bool = truck.horn
	var offroad: bool = not truck.on_road and absf(truck.speed) > 1.0
	var road_noise: float = clampf(absf(truck.speed) / 25.0, 0.0, 1.0) * (0.35 if offroad else 0.12)

	# Aire de los frenos al soltar el freno, y clic del intermitente
	var braking: bool = truck.brake > 0.3
	if _was_braking and not braking and absf(truck.speed) < 2.0:
		_air = 1.0
	_was_braking = braking
	var blink := fmod(Time.get_ticks_msec() / 1000.0, 0.8) < 0.4
	if truck.indicator != 0 and blink != _last_blink:
		_click = 1.0
	_last_blink = blink

	var buf := PackedVector2Array()
	buf.resize(frames)
	for i in frames:
		_freq += (target_freq - _freq) * 0.002
		_vol += (target_vol - _vol) * 0.001
		_phase += _freq / RATE
		if _phase >= 1.0:
			_phase -= 1.0
		_phase2 += _freq * 9.5 / RATE
		if _phase2 >= 1.0:
			_phase2 -= 1.0
		var pulse := sin(_phase / 0.2 * PI) if _phase < 0.2 else 0.0
		var tone := 0.55 * pulse + 0.25 * sin(TAU * _phase * 0.5) + 0.12 * sin(TAU * _phase * 2.0)
		var noise := randf() - 0.5
		var raw := tone + noise * (0.25 + 0.4 * eng_load)
		_lp += (raw - _lp) * muffle
		_lp2 += (_lp - _lp2) * 0.4
		var s := _lp2 * _vol
		# Silbido del turbo
		s += sin(TAU * _phase2) * 0.025 * eng_load * clampf((truck.rpm - 1100.0) / 900.0, 0.0, 1.0)
		# Rodadura y viento
		s += noise * road_noise * 0.25
		# Lluvia (ruido filtrado, más fuerte dentro de la cabina por el techo)
		if rain > 0.0:
			_rain_lp += (randf() - 0.5 - _rain_lp) * 0.6
			s += _rain_lp * rain * (0.35 if cabin else 0.2)
		# Bocina de dos tonos
		if horn_on:
			_horn_phase += 1.0 / RATE
			s += (signf(sin(TAU * 185.0 * _horn_phase)) * 0.12 + signf(sin(TAU * 233.0 * _horn_phase)) * 0.1)
		if _air > 0.0:
			s += noise * _air * 0.5
			_air = maxf(0.0, _air - 1.0 / (RATE * 0.9))
		if _click > 0.0:
			s += _click * 0.4 * (1.0 if fmod(_click * 50.0, 1.0) < 0.5 else -1.0)
			_click = maxf(0.0, _click - 1.0 / (RATE * 0.015))
		s = clampf(s, -1.0, 1.0)
		buf[i] = Vector2(s, s)
	_pb.push_buffer(buf)
