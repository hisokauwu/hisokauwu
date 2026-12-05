## Entry scene of the master-map test sector (Ciudad Central – Aeropuerto – Puerto Comercial):
## the same driving scene, truck, controls, HUD, minimap, full map, dust and recovery as the
## current world (WorldDrive), with a MasterSectorRegion that streams 2 × 2 km master sectors
## around the truck. The current world stays the game's start scene; the full map has a button
## to come here and one to go back.
##
##   godot --path . res://scripts/world/master_sector/master_sector_drive.tscn                 play
##   godot --headless --path . --fixed-fps 60 <scene> -- --mastertest                        test
##   godot --path . <scene> -- --mastershots=<absolute dir>                                   screenshots
class_name MasterSectorDrive
extends WorldDrive

const SCENE := "res://scripts/world/master_sector/master_sector_drive.tscn"
const WORLD_SCENE := "res://scenes/world_drive.tscn"
const START_RADIUS := 1200.0 ## sectors built before the truck appears

var mregion: MasterSectorRegion
var start_ms := 0.0 ## sectors around the spawn, built before the truck is placed
var frame_ms := PackedFloat32Array() ## main-thread stream() time per frame while driving
var streaming := true
var not_ready_frames := 0 ## frames with the truck over a sector that was not built yet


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
		_label.text = "Construyendo sectores del mapa maestro… %d / %d" % [done, mregion.tiles.size()]
		_bar.value = 100.0 * (steps.size() + float(done) / mregion.tiles.size()) / (steps.size() + 1)
		if done == mregion.tiles.size():
			break
		await get_tree().process_frame
	add_child(mregion) # the static parts (junctions, landmarks) enter the tree here
	for s in wanted:
		mregion._finish_tile(s)
	start_ms = Time.get_ticks_msec() - t1
	print("MASTER SECTOR: static %.0f ms, start sectors %.0f ms (%d)" % [build_ms, start_ms, wanted.size()])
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
	(driving.get_node("Camera3D") as Camera3D).far = CAMERA_FAR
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
	full_map.add_switch_button("Volver al mundo actual", func() -> void:
		get_tree().paused = false
		streaming = false
		mregion.finish_tasks()
		get_tree().change_scene_to_file.call_deferred(WORLD_SCENE))
	dust = WheelDust.new()
	dust.name = "WheelDust"
	driving.add_child(dust)
	dust.setup(mregion, driving.get_node("Truck"))
	recovery = TruckRecovery.new()
	recovery.name = "TruckRecovery"
	add_child(recovery)
	recovery.setup(driving, mregion)
	_loading.queue_free()
	var testing := "--mastertest" in args
	for a in args:
		if a.begins_with("--mastershots="):
			testing = true
	if testing:
		var t := MasterSectorTest.new()
		add_child(t)
		t.run.call_deferred(self)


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
