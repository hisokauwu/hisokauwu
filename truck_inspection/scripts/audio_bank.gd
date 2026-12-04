## Audio preview bank for the supplied sounds, organised by category.
## None of these recordings is an authentic Scania S 770 V8 recording: they are generic
## truck / diesel sounds. Continuous engine audio only uses clips analysed as steady
## (idle / running); the start, shutdown and rev clips are one-shots. Looping is configured
## in each file's .import (loop points avoid the fades at the end of the recordings).
class_name AudioBank
extends Node

signal engine_state_changed(state: String)

const DIR := "res://assets/audio/"

## key -> [category, path, label, kind]   kind: "loop" | "oneshot"
const SOUNDS := {
	"engine_idle": ["engine", "engine/Idling Truck 02.wav", "Idle loop (Idling Truck 02)", "loop"],
	"engine_running": ["engine", "engine/Motor de camión funcionando.wav", "Running loop (Motor de camión funcionando)", "loop"],
	"engine_v8label": ["engine", "engine/Motor V8.wav", "Low running loop (file named 'Motor V8')", "loop"],
	"engine_start": ["engine", "engine/Engine Start Truck 08.wav", "Start (one-shot)", "oneshot"],
	"engine_stop": ["engine", "engine/Engine Shutdown Truck 07.wav", "Shutdown (one-shot)", "oneshot"],
	"engine_rev": ["engine", "engine/Motor acelerando.wav", "Rev / acceleration (one-shot)", "oneshot"],
	"engine_rev_long": ["engine", "engine/Aceleración de motor diésel.wav", "Diesel accelerations 22 s (one-shot, van engine per metadata)", "oneshot"],
	"engine_rec_long": ["engine", "engine/Motor_diesel_funcionando_y_acelerando.ogg", "Diesel running + revs 3 min (reference, very quiet)", "oneshot"],
	"turbo_blowoff": ["turbo", "turbo/Turbo Blow Off.mp3", "Turbo blow-off", "oneshot"],
	"air_brake": ["brakes", "brakes/Air Brake Truck 01.wav", "Air brake release", "oneshot"],
	"horn": ["horn", "horn/Horn Blast Truck 10.wav", "Horn blast", "oneshot"],
	"passing_truck": ["environment", "environment/Passing Truck 03.wav", "Passing truck (pass-by)", "oneshot"],
	"gravel_road": ["environment", "environment/Gravel Road Truck 09.wav", "Truck on gravel road", "oneshot"],
	"cargo_door": ["effects", "effects/Cargo Door Truck 05.wav", "Cargo door", "oneshot"],
	"dump_bed": ["effects", "effects/Dump Bed Truck 06.wav", "Dump bed hydraulics", "oneshot"],
	"wiper": ["effects", "effects/Windshield Wiper.mp3", "Windshield wiper", "oneshot"],
	"reverse_alarm": ["effects", "effects/download.wav", "Reverse beeper ~2.9 kHz (file 'download.wav')", "oneshot"],
}

## Gain trims (dB) so the clips play at comparable loudness. Source files are not changed.
const GAIN_DB := {
	"engine_rec_long": 18.0,
	"engine_rev_long": 2.0,
	"air_brake": 6.0,
	"turbo_blowoff": 3.0,
	"reverse_alarm": 4.0,
}

var players := {}
var engine_loop_key := "engine_idle"
var engine_state := "off" # off | starting | running | stopping
var _engine_loop: AudioStreamPlayer


func _ready() -> void:
	for key in SOUNDS:
		var def: Array = SOUNDS[key]
		var stream := load(DIR + def[1]) as AudioStream
		if stream == null:
			push_error("AudioBank: could not load " + def[1])
			continue
		var p := AudioStreamPlayer.new()
		p.name = key
		p.stream = stream
		p.volume_db = GAIN_DB.get(key, 0.0)
		add_child(p)
		players[key] = p
	players["engine_start"].finished.connect(_on_start_finished)
	players["engine_stop"].finished.connect(func() -> void: _set_state("off"))


func keys_in(category: String) -> Array:
	var out := []
	for key in SOUNDS:
		if SOUNDS[key][0] == category:
			out.append(key)
	return out


func label(key: String) -> String:
	return SOUNDS[key][2]


func is_loop(key: String) -> bool:
	return SOUNDS[key][3] == "loop"


## Check that the import settings really made the loop clips loop.
func loop_report() -> String:
	var lines := PackedStringArray()
	for key in SOUNDS:
		var s: AudioStream = players[key].stream if players.has(key) else null
		var looped := false
		if s is AudioStreamWAV:
			looped = (s as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_DISABLED
		elif s is AudioStreamOggVorbis:
			looped = (s as AudioStreamOggVorbis).loop
		elif s is AudioStreamMP3:
			looped = (s as AudioStreamMP3).loop
		var ok := looped == is_loop(key)
		lines.append("%s %-16s loop=%s len=%.2fs %s" % ["OK " if ok else "BAD", key, looped, s.get_length() if s else -1.0, s.get_class() if s else "missing"])
	return "\n".join(lines)


func play(key: String) -> void:
	if not players.has(key):
		return
	var p: AudioStreamPlayer = players[key]
	if is_loop(key) and p.playing:
		p.stop()
	else:
		p.play()


func stop_all() -> void:
	for p in players.values():
		(p as AudioStreamPlayer).stop()
	_set_state("off")


func set_engine_loop(key: String) -> void:
	if not is_loop(key):
		return
	var was_running := engine_state == "running"
	if _engine_loop:
		_engine_loop.stop()
	engine_loop_key = key
	if was_running:
		_engine_loop = players[key]
		_engine_loop.play()


## Start one-shot, then the selected steady loop (never the start clip itself as the loop).
func engine_start() -> void:
	if engine_state != "off":
		return
	_set_state("starting")
	players["engine_start"].play()


func engine_stop() -> void:
	if engine_state == "off" or engine_state == "stopping":
		return
	if _engine_loop:
		var tw := create_tween()
		var loop := _engine_loop
		tw.tween_property(loop, "volume_db", -40.0, 0.4)
		tw.tween_callback(loop.stop)
		tw.tween_callback(func() -> void: loop.volume_db = GAIN_DB.get(engine_loop_key, 0.0))
		_engine_loop = null
	players["engine_start"].stop()
	players["engine_stop"].play()
	_set_state("stopping")


func engine_rev() -> void:
	players["engine_rev"].play()


func _on_start_finished() -> void:
	if engine_state != "starting":
		return
	_engine_loop = players[engine_loop_key]
	_engine_loop.volume_db = GAIN_DB.get(engine_loop_key, 0.0)
	_engine_loop.play()
	_set_state("running")


func _set_state(s: String) -> void:
	engine_state = s
	engine_state_changed.emit(s)
