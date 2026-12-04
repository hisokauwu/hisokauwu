## Entry scene for the open world. Builds a region step by step behind a loading screen, then
## instances the unchanged driving scene (truck, camera, controls, UI), swaps its test track for
## the region and places the truck at the region's spawn point.
##
## driving.tscn and scripts/driving/* are NOT modified: this scene only removes the TestTrack node
## from the instance before it enters the tree, and adds the region, day cycle and HUD next to it.
##
## User arguments (after "--"):
##   --region=<id>     region from RegionRegistry (default RegionRegistry.DEFAULT)
##   --worldreport     print build times and statistics, then quit (headless check)
##   --worldtest       run WorldTest (scripts/world/world_test.gd) once the world is up
##
##   godot --headless --path . res://scenes/world_drive.tscn -- --worldreport
class_name WorldDrive
extends Node

const DRIVING_SCENE := "res://scenes/driving.tscn"
const WORLD_TEST := "res://scripts/world/world_test.gd"
const CAMERA_FAR := 4000.0

var region: WorldRegion
var driving: Node3D
var tod: TimeOfDay
var hud: WorldHud
var build_ms := 0.0

var _loading_layer: CanvasLayer
var _loading_label: Label


func _ready() -> void:
	_show_loading()
	_build.call_deferred()


func _user_arg(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


func _show_loading() -> void:
	_loading_layer = CanvasLayer.new()
	_loading_layer.layer = 100
	add_child(_loading_layer)
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.07, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_layer.add_child(bg)
	_loading_label = Label.new()
	_loading_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_loading_label.add_theme_font_size_override("font_size", 28)
	_loading_layer.add_child(_loading_label)


func _set_loading(text: String) -> void:
	if _loading_label:
		_loading_label.text = text


func _build() -> void:
	var t_start := Time.get_ticks_usec()
	var id := _user_arg("--region=")
	if id == "":
		id = RegionRegistry.DEFAULT
	var def := RegionRegistry.create(id)
	region = WorldRegion.new()
	region.setup(def)

	var steps := region.build_steps()
	for i in steps.size():
		var st: Array = steps[i]
		_set_loading("Cargando %s… (%d/%d)\n%s" % [def.display_name, i + 1, steps.size(), st[0]])
		await get_tree().process_frame
		await get_tree().process_frame
		region.run_step(st)
	_set_loading("Cargando camión…")
	await get_tree().process_frame

	driving = load(DRIVING_SCENE).instantiate()
	var track := driving.get_node_or_null("TestTrack")
	if track:
		driving.remove_child(track)
		track.free()
	driving.add_child(region)
	(driving.get_node("Truck") as Node3D).transform = region.spawn_xf
	add_child(driving) # driving_main._ready(): spawn = reset point, UI built as before

	(driving.get_node("Camera3D") as Camera3D).far = CAMERA_FAR
	tod = TimeOfDay.new()
	tod.name = "TimeOfDay"
	add_child(tod)
	tod.setup(driving.get_node("Sun"), (driving.get_node("WorldEnvironment") as WorldEnvironment).environment, region)
	hud = WorldHud.new()
	hud.name = "WorldHud"
	add_child(hud)
	hud.setup(tod)

	build_ms = (Time.get_ticks_usec() - t_start) / 1000.0
	_loading_layer.queue_free()
	_loading_layer = null
	_loading_label = null

	var args := OS.get_cmdline_user_args()
	if "--worldreport" in args:
		print_report()
		await _report_settle()
		get_tree().quit(0)
	elif "--worldtest" in args:
		if ResourceLoader.exists(WORLD_TEST):
			var tester: Node = (load(WORLD_TEST) as GDScript).new()
			add_child(tester)
			tester.call_deferred("run", self)
		else:
			push_error("WORLDTEST: %s not found" % WORLD_TEST)
			print("WORLDTEST: FAIL (no test script)")
			get_tree().quit(1)


func print_report() -> void:
	print("WORLD: region '%s' built in %.0f ms (incl. frame waits)" % [region.def.display_name, build_ms])
	var total := 0.0
	for k in region.step_ms:
		var ms: float = region.step_ms[k]
		total += ms
		print("WORLD:   step %-32s %8.1f ms" % [k, ms])
	print("WORLD:   steps total %.1f ms" % total)
	for r in region.roads:
		var bridge_m := 0.0
		var nb := 0
		for sp in r.spans:
			if sp["kind"] == "bridge":
				nb += 1
				bridge_m += float(sp["to"]) - float(sp["from"])
		var hmin := INF
		var hmax := -INF
		var fill_max := 0.0
		var cut_max := 0.0
		var grade_max := 0.0
		for i in r.rows():
			var h := r.row_pos[i].y
			hmin = minf(hmin, h)
			hmax = maxf(hmax, h)
			var d := h - r.row_ground[i]
			if not r.is_bridge_at(r.row_s[i]):
				fill_max = maxf(fill_max, d)
			cut_max = maxf(cut_max, -d)
			grade_max = maxf(grade_max, absf(r.grade_at(r.row_s[i])))
		print("WORLD:   road %-10s %7.0f m, %d rows, h %.1f..%.1f, %d bridges (%.0f m), max fill %.1f m (off bridges), max cut %.1f m, max grade %.1f %%"
				% [r.id, r.length, r.rows(), hmin, hmax, nb, bridge_m, fill_max, cut_max, grade_max * 100.0])
	print("WORLD:   road builder %s" % str(region.road_builder.stats))
	print("WORLD:   vegetation   %s" % str(region.vegetation.stats))
	print("WORLD:   junctions %d, lay-bys %d, pads %d" % [region.junctions.size(), region.lay_bys.size(), region.pads.size()])
	var truck := driving.get_node("Truck") as Node3D
	print("WORLD:   spawn %s, truck at %s" % [region.spawn_xf.origin, truck.global_position])
	print("WORLD:   nodes in tree %d, static memory %.0f MB" % [get_tree().get_node_count(), OS.get_static_memory_usage() / 1048576.0])


## Lets the truck stand at the spawn for 3 s of physics and prints whether it settled.
func _report_settle() -> void:
	var truck := driving.get_node("Truck") as TruckVehicle
	for _i in 180:
		await get_tree().physics_frame
	var contacts := 0
	for w in truck.wheels:
		if w.contact:
			contacts += 1
	var drop := region.spawn_xf.origin.y - truck.global_position.y
	print("WORLD:   after 3 s: truck at %s (sank %.2f m), speed %.2f m/s, up.y %.3f, wheels in contact %d/%d"
			% [truck.global_position, drop, truck.linear_velocity.length(), truck.global_basis.y.y, contacts, truck.wheels.size()])
