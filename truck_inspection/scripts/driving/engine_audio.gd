## Driving sounds, using only the supplied recordings (generic truck / diesel sounds – NOT an
## authentic Scania S 770 V8 recording). Files and gain trims come from AudioBank (unchanged).
##  * engine: start one-shot → two steady loops (idle, running) cross-faded and pitched by rpm,
##    louder under load; shutdown one-shot;
##  * turbo blow-off when lifting off at high rpm and load; air-brake sound when the parking
##    brake is applied or released; horn; reverse beeper while in R.
## The recordings' own engine speeds are unknown (nobody has listened to them yet), so the
## reference rpm values below are assumptions – tune them on the phone.
class_name EngineAudio
extends Node

@export var idle_ref_rpm := 600.0 ## engine speed assumed in the idle recording
@export var running_ref_rpm := 1100.0 ## engine speed assumed in the running recording
@export var idle_to_running := Vector2(750.0, 1150.0) ## rpm range of the cross-fade
@export var load_gain_db := 4.0 ## running loop: +this at full throttle, -this at none
@export var cabin_engine_db := -4.0
@export var start_fade := Vector2(1.6, 3.0) ## loops fade in between these times after START (s)

var truck: TruckVehicle
var camera: DrivingCamera
var players := {}

var _engine_on := false
var _since_start := 10.0
var _loop_fade := 0.0
var _prev_load := 0.0
var _high_load_time := 0.0
var _low_time := 0.0
var _turbo_cooldown := 0.0
var _prev_handbrake := true
var _air_cooldown := 0.0


func setup(p_truck: TruckVehicle, p_camera: DrivingCamera) -> void:
	truck = p_truck
	camera = p_camera
	_prev_handbrake = truck.handbrake
	for key in ["engine_idle", "engine_running", "engine_start", "engine_stop", "turbo_blowoff", "air_brake", "horn", "reverse_alarm"]:
		var def: Array = AudioBank.SOUNDS[key]
		var stream := load(AudioBank.DIR + def[1]) as AudioStream
		if stream == null:
			push_error("EngineAudio: could not load " + def[1])
			continue
		var p := AudioStreamPlayer.new()
		p.name = key
		p.stream = stream
		p.volume_db = AudioBank.GAIN_DB.get(key, 0.0)
		add_child(p)
		players[key] = p
	truck.drivetrain.engine_state_changed.connect(_on_engine_state)
	players["reverse_alarm"].finished.connect(func() -> void:
		if truck.drivetrain.selector == "R" and truck.drivetrain.is_running():
			players["reverse_alarm"].play())


func _on_engine_state(state: String) -> void:
	match state:
		"starting":
			players["engine_stop"].stop()
			players["engine_start"].play()
			_since_start = 0.0
			_engine_on = true
		"running":
			if not _engine_on: # started without the starter sequence (e.g. tests)
				_engine_on = true
				_since_start = start_fade.y
			if not players["engine_idle"].playing:
				_start_loops()
		"off":
			if _engine_on:
				_engine_on = false
				players["engine_start"].stop()
				players["engine_stop"].play()
				# loops fade out in _process


func _start_loops() -> void:
	for k in ["engine_idle", "engine_running"]:
		var p: AudioStreamPlayer = players[k]
		p.volume_db = -60.0
		p.play()


func _exit_tree() -> void:
	# stop playback so no stream is still referenced when the scene (or the app) closes
	for p in players.values():
		(p as AudioStreamPlayer).stop()


func horn(on: bool) -> void:
	var p: AudioStreamPlayer = players["horn"]
	if on:
		p.volume_db = AudioBank.GAIN_DB.get("horn", 0.0) + (-6.0 if camera and camera.mode == DrivingCamera.Mode.CABIN else 0.0)
		p.play()
	elif p.playing:
		var tw := create_tween()
		tw.tween_property(p, "volume_db", -40.0, 0.15)
		tw.tween_callback(p.stop)


func _process(delta: float) -> void:
	if truck == null:
		return
	var d := truck.drivetrain
	_since_start += delta
	_turbo_cooldown -= delta
	_air_cooldown -= delta
	# --- engine loops
	var target_fade := 0.0
	if _engine_on and d.engine_state == TruckDrivetrain.EngineState.RUNNING:
		target_fade = clampf((_since_start - start_fade.x) / maxf(start_fade.y - start_fade.x, 0.01), 0.0, 1.0)
	_loop_fade = move_toward(_loop_fade, target_fade, delta * (1.0 if target_fade > _loop_fade else 2.5))
	var rpm := maxf(d.rpm, 1.0)
	var mix := smoothstep(idle_to_running.x, idle_to_running.y, rpm)
	var cabin := cabin_engine_db if camera and camera.mode == DrivingCamera.Mode.CABIN else 0.0
	var load_db := lerpf(-load_gain_db, load_gain_db, d.load)
	_set_loop("engine_idle", (1.0 - mix) * _loop_fade, rpm / idle_ref_rpm, cabin)
	_set_loop("engine_running", mix * _loop_fade, rpm / running_ref_rpm, cabin + load_db * mix)
	# --- turbo blow-off: the load drops (lift-off or upshift) after a while at high load and rpm
	if d.load > 0.7 and rpm > 1300.0:
		_high_load_time += delta
		_low_time = 0.0
	elif d.load < 0.2:
		if _prev_load > 0.6 and _high_load_time > 1.0 and _turbo_cooldown <= 0.0 and d.is_running():
			players["turbo_blowoff"].play()
			_turbo_cooldown = 4.0
			_high_load_time = 0.0
		_low_time += delta
		if _low_time > 0.6:
			_high_load_time = 0.0
	_prev_load = d.load
	# --- air brake when the parking brake changes
	if truck.handbrake != _prev_handbrake:
		_prev_handbrake = truck.handbrake
		if _air_cooldown <= 0.0:
			players["air_brake"].play()
			_air_cooldown = 1.0
	# --- reverse beeper
	var rev := d.selector == "R" and d.is_running()
	var beeper: AudioStreamPlayer = players["reverse_alarm"]
	if rev and not beeper.playing:
		beeper.play()
	elif not rev and beeper.playing:
		beeper.stop()


func _set_loop(key: String, weight: float, pitch: float, extra_db: float) -> void:
	var p: AudioStreamPlayer = players[key]
	if weight <= 0.001:
		if p.playing and _loop_fade <= 0.001 and not _engine_on:
			p.stop()
		p.volume_db = -60.0
		return
	if not p.playing:
		p.play()
	p.pitch_scale = clampf(pitch, 0.5, 2.5)
	p.volume_db = AudioBank.GAIN_DB.get(key, 0.0) + linear_to_db(weight) + extra_db


## State summary for tests and the HUD debug line.
func describe() -> String:
	var parts := PackedStringArray()
	for k in players:
		var p: AudioStreamPlayer = players[k]
		if p.playing:
			parts.append("%s(%.1f dB, x%.2f)" % [k, p.volume_db, p.pitch_scale])
	return ", ".join(parts) if parts.size() else "silent"
