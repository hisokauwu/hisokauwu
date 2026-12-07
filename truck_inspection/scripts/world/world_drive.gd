## Entry scene of the game world: the Swiss Alps map (three reference images, data/swiss_map),
## streamed in 2 × 2 km sectors around the truck (MasterSectorRegion), driven with the existing
## driving scene, unchanged: the driving scene is instanced, its test track is removed before it
## enters the tree and the region takes its place. Truck, physics, cameras, controls, menu and
## audio are exactly those of scenes/driving.tscn.
##
##   godot --path . res://scenes/world_drive.tscn                                         play
##   godot --headless --path . --fixed-fps 60 res://scenes/world_drive.tscn -- --worldtest  tests
##   godot --path . res://scenes/world_drive.tscn -- --worldshots=<absolute dir>          screenshots
class_name WorldDrive
extends Node3D

const DRIVING_SCENE := "res://scenes/driving.tscn"
const CAMERA_FAR := 4000.0
const START_RADIUS := 1200.0 ## sectors built before the truck appears
const CHASE_DISTANCE := 8.0 ## exterior view: metres behind the pivot (was 11)
const CHASE_HEIGHT := 2.7 ## exterior view: height term of the camera's pitch (was 3.6)
var cabin_eye_before := Vector3.ZERO ## the cabin view as the truck set it (not changed here)

var region: WorldRegion
var mregion: MasterSectorRegion
var driving: Node3D
var tod: TimeOfDay
var hud: WorldHud
var recovery: TruckRecovery
var minimap: WorldMinimap
var full_map: WorldFullMap
var dust: WheelDust
var build_ms := 0.0
var start_ms := 0.0 ## sectors around the spawn, built before the truck is placed
var frame_ms := PackedFloat32Array() ## main-thread stream() time per frame while driving
var streaming := true
var not_ready_frames := 0 ## frames with the truck over a sector that was not built yet
var _loading: CanvasLayer
var _label: Label
var _bar: ProgressBar


func _ready() -> void:
	_show_loading()
	var args := OS.get_cmdline_user_args()
	var t0 := Time.get_ticks_msec()
	mregion = MasterSectorRegion.new()
	mregion.setup_master(MasterSectorDefinition.new())
	region = mregion
	var steps := mregion.static_steps()
	for k in steps.size():
		_progress(k, steps.size() + 1, str(steps[k][0]))
		await get_tree().process_frame
		await get_tree().process_frame
		mregion.run_step(steps[k])
	build_ms = Time.get_ticks_msec() - t0
	# the sectors around the start, computed on worker threads while the bar moves
	var t1 := Time.get_ticks_msec()
	var sp := mregion.spawn_xf.origin
	var wanted := mregion.wanted_sectors(sp, START_RADIUS) # the rest streams in while driving
	for s in wanted:
		mregion._need(s)
	while true:
		mregion._poll()
		var done := 0
		for s in mregion.tiles:
			if mregion.tiles[s]["computed"]:
				done += 1
		_label.text = "Construyendo los Alpes suizos… %d / %d" % [done, mregion.tiles.size()]
		_bar.value = 100.0 * (steps.size() + float(done) / mregion.tiles.size()) / (steps.size() + 1)
		if done == mregion.tiles.size():
			break
		await get_tree().process_frame
	add_child(mregion) # the static parts (junctions, landmarks) enter the tree here
	for s in wanted:
		mregion._finish_tile(s)
	start_ms = Time.get_ticks_msec() - t1
	print("WORLD: built %s in %.0f ms (static), start sectors %.0f ms (%d)" % [mregion.def.id, build_ms, start_ms, wanted.size()])
	remove_child(mregion)
	var packed: PackedScene = load(DRIVING_SCENE)
	driving = packed.instantiate()
	var track := driving.get_node_or_null("TestTrack")
	if track:
		driving.remove_child(track)
		track.free()
	driving.add_child(mregion)
	(driving.get_node("Truck") as Node3D).transform = mregion.spawn_xf
	add_child(driving)
	var cam := driving.get_node("Camera3D") as Camera3D
	cam.far = CAMERA_FAR
	_closer_chase_camera(cam)
	tod = TimeOfDay.new()
	tod.name = "TimeOfDay"
	add_child(tod)
	tod.setup(driving.get_node("Sun"), (driving.get_node("WorldEnvironment") as WorldEnvironment).environment, mregion)
	hud = WorldHud.new()
	hud.name = "WorldHud"
	add_child(hud)
	hud.setup(tod)
	minimap = WorldMinimap.new()
	hud.add_child(minimap)
	minimap.setup(mregion, driving.get("controls"), hud, driving.get_node("Truck"))
	var map_layer := CanvasLayer.new()
	map_layer.name = "FullMapLayer"
	map_layer.layer = 5
	add_child(map_layer)
	full_map = WorldFullMap.new()
	map_layer.add_child(full_map)
	full_map.setup(minimap, driving)
	dust = WheelDust.new()
	dust.name = "WheelDust"
	driving.add_child(dust)
	dust.setup(mregion, driving.get_node("Truck"))
	recovery = TruckRecovery.new()
	recovery.name = "TruckRecovery"
	add_child(recovery)
	recovery.setup(driving, mregion)
	_loading.queue_free()
	var testing := "--worldtest" in args
	for a in args:
		if a.begins_with("--worldshots=") or a.begins_with("--vegshots=") or a.begins_with("--medianshots=") or a.begins_with("--mtonly="):
			testing = true
	if testing:
		var t := SwissWorldTest.new()
		add_child(t)
		t.run.call_deferred(self)


## The exterior (chase) view closer to the truck and lower, for a more immersive view like the
## mobile truck simulators: only the camera's exported settings are changed here, at runtime (the
## driving camera script, the truck and its size are untouched; pinch / wheel zoom still works,
## from 6 to 22 m; the cabin and wheel views are unchanged).
## Closed while still loading (the region is not in the tree yet): its sectors still computing on
## worker threads are waited for here, while the pool is alive, and the region is freed. Left
## for the engine's exit, the wait came after the pool had stopped and the game never closed.
func _exit_tree() -> void:
	if mregion != null and is_instance_valid(mregion) and not mregion.is_inside_tree():
		mregion.finish_tasks()
		mregion.free()
		mregion = null


func _closer_chase_camera(cam: Camera3D) -> void:
	if cam.get("chase_distance") == null:
		return
	cabin_eye_before = cam.get("cabin_eye")
	cam.set("chase_distance", CHASE_DISTANCE)
	cam.set("chase_height", CHASE_HEIGHT)
	cam.set("_distance", CHASE_DISTANCE)


func truck() -> Node3D:
	return driving.get_node("Truck") if driving else null


func _process(_delta: float) -> void:
	if not streaming or driving == null:
		return
	var t0 := Time.get_ticks_usec()
	var p := truck().global_position
	mregion.stream(p)
	frame_ms.append((Time.get_ticks_usec() - t0) / 1000.0)
	# the sector under the truck must already be built (streaming keeps ahead of the truck)
	var m := MasterSectorDefinition.to_master(p)
	var t: Dictionary = mregion.tiles.get(MasterWorld.sector_of(m.x, m.y), {})
	if t.is_empty() or not t["ready"]:
		not_ready_frames += 1
	if frame_ms.size() > 400000: # about 2 hours at 60 fps
		frame_ms.clear()


func _show_loading() -> void:
	_loading = CanvasLayer.new()
	_loading.layer = 10
	add_child(_loading)
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.08, 0.09)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading.add_child(bg)
	_label = Label.new()
	_label.set_anchors_preset(Control.PRESET_CENTER)
	_label.offset_left = -300
	_label.offset_right = 300
	_label.offset_top = -40
	_label.offset_bottom = -10
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 20)
	_loading.add_child(_label)
	_bar = ProgressBar.new()
	_bar.set_anchors_preset(Control.PRESET_CENTER)
	_bar.offset_left = -240
	_bar.offset_right = 240
	_bar.offset_top = 4
	_bar.offset_bottom = 22
	_bar.show_percentage = false
	_loading.add_child(_bar)


func _progress(k: int, n: int, what: String) -> void:
	var names := {"materials": "Preparando materiales", "terrain": "Construyendo terreno", "roads": "Trazando carreteras",
		"buildings": "Colocando edificios y señales", "vegetation": "Plantando vegetación", "water": "Llenando el río"}
	_label.text = "%s…" % names.get(what, what)
	_bar.value = 100.0 * k / n
