## Entry scene of the world: builds a region (with a loading screen) and drives it with the
## existing driving scene, unchanged: the driving scene is instanced, its test track is removed
## before it enters the tree and the region takes its place. Truck, physics, cameras, controls,
## menu and audio are exactly those of scenes/driving.tscn.
##
##   godot --path . res://scenes/world_drive.tscn                      play
##   godot --headless --path . --fixed-fps 60 res://scenes/world_drive.tscn -- --worldtest
##   godot --path . res://scenes/world_drive.tscn -- --worldshots=<absolute dir>
##   -- --region=<id>   another region from RegionRegistry
class_name WorldDrive
extends Node3D

const DRIVING_SCENE := "res://scenes/driving.tscn"
const CAMERA_FAR := 4000.0

var region: WorldRegion
var driving: Node3D
var tod: TimeOfDay
var hud: WorldHud
var recovery: TruckRecovery
var minimap: WorldMinimap
var full_map: WorldFullMap
var dust: WheelDust
var build_ms := 0.0
var _loading: CanvasLayer
var _label: Label
var _bar: ProgressBar


func _ready() -> void:
	_show_loading()
	var args := OS.get_cmdline_user_args()
	var region_id := RegionRegistry.DEFAULT
	for a in args:
		if a.begins_with("--region="):
			region_id = a.substr(9)
	var t0 := Time.get_ticks_msec()
	region = WorldRegion.new()
	region.setup(RegionRegistry.create(region_id))
	var steps := region.build_steps()
	for k in steps.size():
		_progress(k, steps.size(), str(steps[k][0]))
		await get_tree().process_frame
		await get_tree().process_frame
		region.run_step(steps[k])
	build_ms = Time.get_ticks_msec() - t0
	print("WORLD: built %s in %.0f ms" % [region.def.id, build_ms])
	var packed: PackedScene = load(DRIVING_SCENE)
	driving = packed.instantiate()
	var track := driving.get_node_or_null("TestTrack")
	if track:
		driving.remove_child(track)
		track.free()
	driving.add_child(region)
	(driving.get_node("Truck") as Node3D).transform = region.spawn_xf
	add_child(driving)
	(driving.get_node("Camera3D") as Camera3D).far = CAMERA_FAR
	tod = TimeOfDay.new()
	tod.name = "TimeOfDay"
	add_child(tod)
	tod.setup(driving.get_node("Sun"), (driving.get_node("WorldEnvironment") as WorldEnvironment).environment, region)
	hud = WorldHud.new()
	hud.name = "WorldHud"
	add_child(hud)
	hud.setup(tod)
	minimap = WorldMinimap.new()
	hud.add_child(minimap)
	minimap.setup(region, driving.get("controls"), hud, driving.get_node("Truck"))
	var map_layer := CanvasLayer.new()
	map_layer.name = "FullMapLayer"
	map_layer.layer = 5 # above the driving controls and the pause menu
	add_child(map_layer)
	full_map = WorldFullMap.new()
	map_layer.add_child(full_map)
	full_map.setup(minimap, driving)
	full_map.add_switch_button("Probar sector del mapa maestro", func() -> void:
		get_tree().paused = false
		get_tree().change_scene_to_file.call_deferred(MasterSectorDrive.SCENE))
	dust = WheelDust.new()
	dust.name = "WheelDust"
	driving.add_child(dust)
	dust.setup(region, driving.get_node("Truck"))
	recovery = TruckRecovery.new()
	recovery.name = "TruckRecovery"
	add_child(recovery)
	recovery.setup(driving, region)
	_loading.queue_free()
	var testing := "--worldtest" in args or "--rollovertest" in args
	for a in args:
		if a.begins_with("--worldshots="):
			testing = true
	if testing:
		var t := WorldTest.new()
		add_child(t)
		t.run.call_deferred(self)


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
