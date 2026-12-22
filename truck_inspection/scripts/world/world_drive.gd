## Entry scene of the game world: the Swiss Alpine Map (the owner's picture, data/alpine_map),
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
const CAMERA_FAR := 10500.0 ## (10 Dec 2026, was 4 km) the land and mountains to 10 km (MasterHorizon)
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
var bench: PhoneBenchmark
var thermal: ThermalGovernor
var dust: WheelDust
var build_ms := 0.0
var playable_ms := 0.0 ## program start -> the loading screen closes (the truck can drive)
var start_ms := 0.0 ## sectors around the spawn, built before the truck is placed
var frame_ms := PackedFloat32Array() ## main-thread stream() time per frame while driving
var streaming := true
var not_ready_frames := 0 ## frames with the truck over a sector that was not built yet
var _loading: CanvasLayer
var _label: Label
var _bar: ProgressBar


func _ready() -> void:
	_show_loading()
	# the saved tree density and distance before any sector is planned (no rebuild later)
	GraphicsSettings.setup()
	var dens := GraphicsSettings.density()
	VegLibrary.set_tree_quality(float(dens[0]), float(dens[1]), GraphicsSettings.distance_mul())
	# (8 Dec 2026, loading time) the truck scene loads on a background thread while the roads
	# are laid out on this one
	ResourceLoader.load_threaded_request(DRIVING_SCENE, "PackedScene", true)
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
	# (phase B, 14 Dec 2026) the saved game: money, bought parts, fitted parts and the truck's place.
	# The game starts where the truck was left (the sectors there are built now); "reset" still goes
	# to the map's start.
	var saved_xf: Variant = _start_game_state(args)
	if saved_xf is Transform3D:
		sp = (saved_xf as Transform3D).origin
	var wanted := mregion.wanted_sectors(sp, START_RADIUS) # the rest streams in while driving
	mregion.urgent = true # every worker thread while the loading screen waits
	for s in wanted:
		mregion._need(s)
	mregion.urgent = false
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
	var packed := ResourceLoader.load_threaded_get(DRIVING_SCENE) as PackedScene
	if packed == null:
		packed = load(DRIVING_SCENE)
	driving = packed.instantiate()
	var track := driving.get_node_or_null("TestTrack")
	if track:
		driving.remove_child(track)
		track.free()
	driving.add_child(mregion)
	(driving.get_node("Truck") as Node3D).transform = mregion.spawn_xf
	add_child(driving)
	if game_state:
		_place_at_saved(saved_xf)
	var cam := driving.get_node("Camera3D") as Camera3D
	cam.far = CAMERA_FAR
	_closer_chase_camera(cam)
	_brighter_headlights()
	_world_shadows(driving.get_node("Sun") as DirectionalLight3D)
	_phone_render_scale()
	# (thermal round) the thermal protection (ThermalGovernor): reads Android's thermal state and
	# lowers the far work of the GPU step by step while the phone is hot
	ThermalGovernor.register_texts()
	thermal = ThermalGovernor.new()
	thermal.name = "ThermalGovernor"
	thermal.wd = self
	add_child(thermal)
	_realistic_grade(driving.get_node("WorldEnvironment") as WorldEnvironment)
	tod = TimeOfDay.new()
	tod.name = "TimeOfDay"
	add_child(tod)
	tod.setup(driving.get_node("Sun"), (driving.get_node("WorldEnvironment") as WorldEnvironment).environment, mregion)
	tod.set_weather(GraphicsSettings.get_value("weather")) # (13 Dec 2026) the fog and what it hides
	_headlight_beams(cam)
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
	full_map.teleport_requested.connect(teleport_to)
	# (20 Dec 2026) the performance test for the phone (PhoneBenchmark)
	PhoneBenchmark.register_texts()
	bench = PhoneBenchmark.new()
	bench.name = "PhoneBenchmark"
	bench.wd = self
	add_child(bench)
	bench.finished.connect(func(t: String) -> void:
		print("BENCHMARK:\n" + t)
		bench.show_results(self, t))
	var extra := [["teleport", "TELEPORT…"], ["routes_map", "ROUTES MAP"], ["benchmark", "PERFORMANCE TEST…"]]
	if game_state: # (phase C) the speed limiter is a setting of the saved game
		LimiterMenu.register_texts()
		extra.insert(0, [LimiterMenu.ITEM, "SPEED LIMITER…"])
		# (phase D) the money on screen; (phase E) the workshop screen opens only in the workshop's
		# halls (one at every garage of the map), with the truck parked over the pit or in the service bay (WorkshopBay):
		# it is no longer in the pause menu
		GarageUi.register_texts()
		money_hud = MoneyHud.new()
		hud.add_child(money_hud)
		money_hud.setup(game_state)
		if WorkshopBuilder.node:
			bay = WorkshopBay.new()
			add_child(bay)
			bay.setup(driving.get_node("Truck") as TruckVehicle, self)
			bay.open_requested.connect(open_garage)
	driving.set("extra_menu_items", extra)
	(driving.get("menu") as UiMenu).chosen.connect(_on_menu)
	dust = WheelDust.new()
	dust.name = "WheelDust"
	driving.add_child(dust)
	dust.setup(mregion, driving.get_node("Truck"))
	recovery = TruckRecovery.new()
	recovery.name = "TruckRecovery"
	add_child(recovery)
	recovery.setup(driving, mregion)
	_loading.queue_free()
	playable_ms = Time.get_ticks_msec()
	print("WORLD: playable %.1f s after the start of the program" % (playable_ms / 1000.0))
	var testing := "--worldtest" in args
	for a in args:
		if a.begins_with("--worldshots=") or a.begins_with("--vegshots=") or a.begins_with("--medianshots=") or a.begins_with("--mtonly="):
			testing = true
	for a in args:
		if a.begins_with("--garagetest="): # (phase D) the workshop, with its own save file
			var gt := GarageTest.new()
			add_child(gt)
			gt.run.call_deferred(self, a.trim_prefix("--garagetest="))
	for a in args:
		if a.begins_with("--workshoptest="): # (phase E) drive into the workshop, its own save file
			var wt := WorkshopTest.new()
			add_child(wt)
			wt.run.call_deferred(self, a.trim_prefix("--workshoptest="))
	for a in args:
		if a.begins_with("--nightshots="): # (phase F correction) night pictures and road brightness
			var ns := NightShots.new(); add_child(ns); ns.run.call_deferred(self)
		if a == "--sizemeasure": # (phase F correction) the truck's size and its share of the screen
			var sm := TruckSizeMeasure.new(); add_child(sm); sm.run.call_deferred(self)
		if a == "--braketest" or a == "--brakemeasure": # (phase F correction 2) stops on the map's roads
			var bm := BrakeMeasure.new(); add_child(bm); bm.run.call_deferred(self)
		if a == "--curvetest" or a == "--curvemeasure": # (phase F correction) the map's real curves
			var ct := RoadCurveTest.new()
			add_child(ct)
			ct.run.call_deferred(self)
	for a in args:
		if a.begins_with("--savetest="):
			var st := SaveWorldTest.new()
			add_child(st)
			st.run.call_deferred(self, a.trim_prefix("--savetest="))
	if testing:
		var t := SwissWorldTest.new()
		add_child(t)
		t.run.call_deferred(self)
	for a in args:
		if a.begins_with("--benchmark"):
			# -- --benchmark[=warm] [--bench-time=0.3] [--benchmark-quit]: the phone test from the command line
			for b in args:
				if b.begins_with("--bench-time="):
					bench.time_mul = float(b.substr(13))
			await get_tree().create_timer(1.0).timeout
			await bench.start(4 if a == "--benchmark=warm" else 1)
			if "--benchmark-quit" in args:
				get_tree().quit()
		elif a.begins_with("--soak"):
			# -- --soak[=minutes per round] [--benchmark-quit]: the thermal test (4 rounds)
			await get_tree().create_timer(1.0).timeout
			await bench.start_soak(float(a.substr(7)) if a.begins_with("--soak=") else PhoneBenchmark.SOAK_MIN)
			if "--benchmark-quit" in args:
				get_tree().quit()


## Closed while still loading (the region is not in the tree yet): its sectors still computing on
## worker threads are waited for here, while the pool is alive, and the region is freed. Left
## for the engine's exit, the wait came after the pool had stopped and the game never closed.
func _exit_tree() -> void:
	GraphicsSettings.release(get_viewport()) # the other scenes draw at full resolution
	if mregion != null and is_instance_valid(mregion) and not mregion.is_inside_tree():
		mregion.finish_tasks()
		mregion.free()
		mregion = null


## The exterior (chase) view closer to the truck and lower, for a more immersive view like the
## mobile truck simulators: only the camera's exported settings are changed here, at runtime (the
## driving camera script, the truck and its size are untouched; pinch / wheel zoom still works,
## from 6 to 22 m; the cabin and wheel views are unchanged).
## The view the driver turns with a finger stays where it was left (the owner, 8 Dec 2026: it
## eased back behind the truck 1.5 s after the finger was lifted): return_delay never reached.
## Changing the view with the camera button still starts it straight.
func _closer_chase_camera(cam: Camera3D) -> void:
	if cam.get("chase_distance") == null:
		return
	cabin_eye_before = cam.get("cabin_eye")
	cam.set("chase_distance", CHASE_DISTANCE)
	cam.set("chase_height", CHASE_HEIGHT)
	cam.set("_distance", CHASE_DISTANCE)
	cam.set("return_delay", INF)


## Stronger, longer, wider low beams for night driving on the open map (the owner asked for more
## light, 8 Dec 2026): only the two SpotLight3D the truck's light script made are retuned here, at
## runtime (truck_lights.gd and its switching are untouched; still no shadows).
const HEADLIGHT_RANGE := 95.0
const HEADLIGHT_ANGLE := 32.0
const HEADLIGHT_ENERGY := 11.0


## Phase F correction round: low / high beams, retroreflective markings and a dim cabin light at
## night (HeadlightBeams; the headlights button cycles off → low → high → off).
var beams: HeadlightBeams


func _headlight_beams(cam: Camera3D) -> void:
	var l = driving.get("lights")
	if l == null:
		return
	beams = HeadlightBeams.new()
	beams.name = "HeadlightBeams"
	add_child(beams)
	var eye: Vector3 = cabin_eye_before if cabin_eye_before != Vector3.ZERO else Vector3(0.45, 2.4, 1.6)
	beams.setup(l, tod, mregion.mats.road_materials, driving.get_node("Truck"), eye + Vector3(-0.45, 0.35, 0.15))


func _brighter_headlights() -> void:
	var l = driving.get("lights")
	if l == null:
		return
	for s: SpotLight3D in l.spots:
		s.spot_range = HEADLIGHT_RANGE
		s.spot_angle = HEADLIGHT_ANGLE
		s.spot_attenuation = 0.55
		s.spot_angle_attenuation = 0.8
		s.light_energy = HEADLIGHT_ENERGY


## The sun's shadow on the open map (8 Dec 2026, the player asked for dynamic shadows on
## everything): trees, bushes, buildings, bridges and the truck cast it (the grass does not, see
## MasterVegetation). Two splits: the first 22 m sharp, then out to 90 m, fading out over the last
## quarter so no shadow appears with a jump. The driving scene's own settings (35 m, one map) are
## left as they are in the scene; this is set at runtime for the world only.
const SHADOW_DISTANCE := 90.0
const SHADOW_SPLIT := 0.25
## On phones the shadow reaches 60 m (the frame rate fell to 15 FPS in the forests, 8 Dec 2026:
## every tree within the shadow's reach is drawn a second time, into the shadow map)
const PHONE_SHADOW_DISTANCE := 60.0
const PHONE_SHADOW_SPLIT := 0.33


## A more natural picture for the world (8 Dec 2026: "hazlo más realista por filtros realistas"):
## AgX instead of Filmic (closer to a camera: bright skies and sunlit leaves keep their colour
## instead of turning yellow-white, darks stay soft), then a light grade: a little more contrast,
## a little less saturation (the greens were too vivid). On a copy of the driving scene's
## Environment, so the scene itself is left as it is.
const GRADE_EXPOSURE := 1.15 ## AgX is darker than Filmic at the same light
const GRADE_CONTRAST := 1.08
const GRADE_SATURATION := 0.9


func _realistic_grade(we: WorldEnvironment) -> void:
	if we == null or we.environment == null:
		return
	var env := we.environment.duplicate() as Environment
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = GRADE_EXPOSURE
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = GRADE_CONTRAST
	env.adjustment_saturation = GRADE_SATURATION
	we.environment = env
	# (9 Dec 2026) the image settings (look, tonemapper, grade, LUT, bloom, vignette) on this
	# same Environment: the grade above is the ORIGINAL look; PostProcess sets the chosen one
	_env = env
	_vignette = PostProcess.make_vignette(self)
	PostProcess.apply(_env, _vignette)


var _env: Environment
var _vignette: ColorRect


func _world_shadows(sun: DirectionalLight3D) -> void:
	if sun == null:
		return
	_sun = sun
	# (round 21) the shadow level's leaves only where their shadow can be seen (ShadowViewCull)
	shadow_cull = ShadowViewCull.new()
	shadow_cull.name = "ShadowViewCull"
	shadow_cull.sun = sun
	add_child(shadow_cull)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_fade_start = 0.75
	sun.directional_shadow_blend_splits = false
	_apply_shadow_distance()


var _sun: DirectionalLight3D
var shadow_cull: ShadowViewCull


## The shadow's reach from the graphics settings (9 Dec 2026; was: 90 m on computers, 60 m on
## phones, now the "high" and "medium" shadows). The plants cast their shadow only this far from
## the truck (VegLibrary.shadow_reach); "off": no sun shadow (TimeOfDay keeps it off).
func _apply_shadow_distance() -> void:
	var sh := GraphicsSettings.shadow()
	# (thermal round) the thermal protection may shorten the far part of the shadow
	_sun.directional_shadow_max_distance = GraphicsSettings.shadow_distance()
	# (the split as a share of the distance: a shorter shadow keeps its near split where it was,
	# 10.5 m on "low", so only the far part loses reach)
	_sun.directional_shadow_split_1 = minf(float(sh[1]) * float(sh[0]) / maxf(_sun.directional_shadow_max_distance, 1.0), 0.6)
	if GraphicsSettings.shadows_on():
		VegLibrary.set_shadow_reach(_sun.directional_shadow_max_distance + 10.0)
	else:
		VegLibrary.set_shadow_reach(0.0)
		_sun.shadow_enabled = false


## (thermal round) ThermalGovernor: its sun shadow distance changed (a little at a time).
func apply_thermal_shadow() -> void:
	if _sun and GraphicsSettings.shadows_on():
		_apply_shadow_distance()


## Graphics settings that belong to the world (GraphicsSettings.world_hook): the shadow, the tree
## density and the tree distance. A change of trees cuts the rings out again and rebuilds the far
## pictures of the loaded sectors (the game is paused in the menu meanwhile).
func _apply_graphics() -> void:
	if _sun:
		_apply_shadow_distance()
	if _env:
		PostProcess.apply(_env, _vignette)
	# (13 Dec 2026) the weather: fog, light and sky (TimeOfDay.WEATHER)
	if tod and tod.weather != GraphicsSettings.get_value("weather"):
		tod.set_weather(GraphicsSettings.get_value("weather"))
	var d := GraphicsSettings.density()
	var mul := GraphicsSettings.distance_mul()
	if not is_equal_approx(float(d[0]), VegLibrary.density_near) or not is_equal_approx(float(d[1]), VegLibrary.density_far) or mul != VegLibrary.band_mul:
		VegLibrary.set_tree_quality(float(d[0]), float(d[1]), mul)
		if mregion:
			mregion.rebuild_far_trees()


## The phone got hot (8 Dec 2026). The 3D picture is drawn at 75 % of the screen's resolution on
## phones and scaled up with AMD FSR 1 (sharpened), the HUD and the menus stay at full resolution.
## On a 2800 x 1260 screen that is about 44 % fewer pixels to shade every frame, which pays for the
## longer shadows and the wind with room to spare. The frame cap stays at 30 FPS.
const PHONE_RENDER_SCALE := 0.7 ## (0.75 until 8 Dec 2026: the forests fell to 15 FPS)


## The picture looked over-sharp (8 Dec 2026: "la hierba, los árboles se ven con mucha nitidez":
## grass and leaf textures glittering). FSR's sharpening is now soft (0 = sharpest, 2 = softest),
## and the textures use slightly blurrier mipmaps: Godot lowers the mipmap bias by log2(scale)
## (-0.4 at 75 %) when the picture is scaled up, which made them sharper than at full resolution.
const PHONE_FSR_SHARPNESS := 1.6
const TEXTURE_MIP_BIAS := 0.25 ## the world's textures a little softer (all platforms)


## (9 Dec 2026) The 3D scale, anti-aliasing, anisotropic filtering, texture bias and FPS limit are
## the graphics settings' now (GraphicsSettings): the phone's default is the "balanced" preset
## (75 %). FSR 1 never worked on the phone: the Mobile renderer refuses it ("FSR1 is only
## available when using the Forward+ renderer"), so the phone drew bilinear all along; the
## settings use bilinear there. The automatic resolution, when the player turns it on, lowers
## the scale while the frames are slow.
func _phone_render_scale() -> void:
	GraphicsSettings.world_hook = _apply_graphics
	GraphicsSettings.register(get_viewport(), TEXTURE_MIP_BIAS) # (the driving scene runs the AutoResolution)


## Pause menu: "teleport" opens the map in teleport mode (a tap there moves the truck), "routes
## map" opens the see-through map of the roads with their numbers and the place names.
func _on_menu(item: String) -> void:
	if game_state and LimiterMenu.handle(item, driving.get("menu") as UiMenu, game_state):
		return
	match item:
		"reset_yes":
			# back at the start, maybe far from here (after a teleport or a long drive): its ground
			# first (instant when it is still loaded)
			load_around(truck().global_position, "Loading")
		"teleport", "routes_map":
			(driving.get("menu") as UiMenu).hide() # the map keeps the game paused
			full_map.open_mode("teleport" if item == "teleport" else "routes")
		"benchmark":
			var items := [["bench_quick", "QUICK TEST (≈3 MIN)"], ["bench_warm", "WITH WARM-UP (≈12 MIN)"], ["bench_soak", PhoneBenchmark.SOAK_ITEM]]
			if bench.last_text != "":
				items.append(["bench_last", "LAST RESULTS"])
			if PhoneBenchmark.latest_report() != "":
				items.append(["bench_share", PhoneBenchmark.SHARE])
			items.append(["back", "BACK"])
			(driving.get("menu") as UiMenu).open("PERFORMANCE TEST", items, PhoneBenchmark.BODY)
		"bench_quick", "bench_warm":
			driving.call("close_menu")
			bench.start(4 if item == "bench_warm" else 1)
		"bench_soak": # (thermal round) 4 × 15 min: open road, forest, mixed, night
			driving.call("close_menu")
			bench.start_soak()
		"bench_last":
			driving.call("close_menu")
			bench.show_results(self, bench.last_text)
		"bench_share": # the newest saved TXT, whole, through Android's share menu
			bench.share_report(PhoneBenchmark.latest_report())


## Moves the truck to the lane of the road nearest to the map point `w` (world x, z), facing
## along the road, stopped, parking brake on. The sectors there are built first (a short wait).
func teleport_to(w: Vector2) -> void:
	var tr := truck() as TruckVehicle
	var p := Vector3(w.x, 0.0, w.y)
	var best: RoadPath = null
	var best_s := 0.0
	var best_d := INF
	for r: RoadPath in mregion.roads:
		if r.rows() < 2:
			continue
		var sl := r.nearest(p)
		var c := r.frame_at(sl.x).origin
		var d := Vector2(c.x - p.x, c.z - p.z).length()
		if d < best_d:
			best_d = d
			best = r
			best_s = sl.x
	if best == null:
		return
	best_s = clampf(best_s, 15.0, maxf(best.length - 15.0, 15.0))
	var xf := best.frame_at(best_s, best.profile.drive_lane(1), 1)
	var t0 := Time.get_ticks_msec()
	# (round 22) the truck is put there as soon as the ground is in place, before the game runs again
	# under the loading screen (load_around): there the streaming already follows it
	await load_around(xf.origin, "Teleporting", func() -> void:
		teleport_ms = Time.get_ticks_msec() - t0
		tr.place(Transform3D(xf.basis, xf.origin + Vector3(0, 0.3, 0)))
		tr.handbrake = true
		tr.drivetrain.set_selector("N", 0.0)
		var assists: Variant = driving.get("assists")
		if assists:
			assists.reset())
	tr.reset_physics_interpolation()
	(driving.get("camera") as Node).call("reset_physics_interpolation")
	minimap.update_now()
	driving.call("flash", I18n.t("Teleported") + ": " + best.display_name)
	last_teleport = xf.origin


var last_teleport := Vector3.INF
var _jump_loading := false


## The ground around `p` built before the game goes on (after a teleport or a reset to the start):
## the game is paused behind a see-through panel with a progress bar while the sectors there are
## computed on the worker threads (the road pieces read several sectors: about 26 on the PC,
## ~14 s), then they are put in place. The screen never freezes.
func load_around(p: Vector3, what: String, place := Callable()) -> void:
	while _jump_loading: # one at a time
		await get_tree().process_frame
	_jump_loading = true
	var was_paused := get_tree().paused
	driving.call("set_paused", true)
	_show_loading(true)
	var wanted := mregion.wanted_sectors(p, JUMP_RADIUS)
	mregion.urgent = true
	for sct in wanted:
		mregion._need(sct)
	mregion.urgent = false
	while true:
		mregion._poll()
		var done := 0
		for sct in mregion.tiles:
			if mregion.tiles[sct]["computed"]:
				done += 1
		_label.text = "%s… %d / %d" % [I18n.t(what), done, mregion.tiles.size()]
		_bar.value = 100.0 * done / maxf(mregion.tiles.size(), 1)
		if done == mregion.tiles.size():
			break
		await get_tree().process_frame
	mregion.stream_now(p, JUMP_RADIUS) # everything computed: only puts the sectors in place
	if place.is_valid(): # (the truck moved there now: the frames below stream around it, not the old place)
		place.call()
	# (round 22) the physics engine (Jolt) builds the new sectors' collision shapes on its first step
	# after the pause (it is stopped while paused): ~1.3 s in one frame on the PC after a jump, seen
	# as a freeze once the loading screen had gone. Now it happens behind the loading screen: the
	# game runs again under it for JUMP_SETTLE_FRAMES frames.
	if not was_paused:
		driving.call("set_paused", false)
		for i in JUMP_SETTLE_FRAMES:
			await get_tree().process_frame
	_loading.queue_free()
	_loading = null
	_jump_loading = false
var teleport_ms := 0 ## how long the last teleport waited for the ground
const JUMP_SETTLE_FRAMES := 3 ## frames run under the loading screen after a jump (see load_around)
const JUMP_RADIUS := 900.0 ## sectors built at once after a jump (the full LOAD_RADIUS took ~13 s)


func truck() -> Node3D:
	return driving.get_node("Truck") if driving else null


var garage: GarageUi ## (phase D) the workshop screen (made the first time it is opened)
var money_hud: MoneyHud ## (phase D) the balance at the top of the screen


var bay: WorkshopBay ## (phase E) the service positions of the workshop hall


## (phase D) The workshop screen; (phase E) opened by WorkshopBay's button with the truck parked in
## the hall (also called by GarageTest): the game is paused while it is open; EXIT returns to the
## truck where it stands. Only with a saved game (money and parts belong to it).
func open_garage() -> void:
	if game_state == null:
		return
	if bay:
		bay.enabled = false
	var menu := driving.get("menu") as UiMenu
	menu.hide()
	if garage == null:
		var layer := CanvasLayer.new()
		layer.name = "GarageLayer"
		layer.layer = 6 # above the driving UI and the maps
		layer.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(layer)
		garage = GarageUi.new()
		layer.add_child(garage)
		garage.closed.connect(func() -> void:
			if bay:
				bay.enabled = true
			# back to the truck (Android back may have opened the pause menu on the way: closed too)
			if driving:
				driving.call("close_menu"))
	driving.call("set_paused", true)
	garage.open(game_state, driving, (truck() as TruckVehicle).config)


var game_state: GameState ## the saved game (null in the automated tests, which never touch it)
## (17 Dec 2026) the Swiss Alpine Map: a place saved on the old map ("world_drive") is not used;
## (21 Dec 2026) nor one saved on its first version ("alpine_map"): the roads of the second picture
## run elsewhere (the truck starts at the map start, money and owned items are kept)
const SAVE_SCENE_ID := "alpine_map_v2"


## Loads (or creates) the saved game. The automated tests run without it unless they name their
## own file (--save-path=...): the player's save is never touched by a test. Returns the saved
## truck transform for this world, or null.
func _start_game_state(args: PackedStringArray) -> Variant:
	var path := SaveGame.DEFAULT_PATH
	var testing := false
	for a in args:
		if a == "--worldtest" or a.begins_with("--worldshots=") or a.begins_with("--vegshots=") \
				or a.begins_with("--medianshots=") or a.begins_with("--mtonly=") or a.begins_with("--benchmark") \
				or a.begins_with("--soak"):
			testing = true
	var own_path := false
	for a in args:
		if a.begins_with("--save-path="):
			path = a.trim_prefix("--save-path=")
			own_path = true
	if testing and not own_path:
		return null
	game_state = GameState.new(path)
	add_child(game_state)
	var st := game_state.start(null, SAVE_SCENE_ID)
	print("SAVE: %s, balance %d, %s" % [["new game", "loaded", "recovered from the backup", "recovered from the temporary file", "DAMAGED (not written this session)"][st],
		game_state.economy.balance, "saved place" if game_state.saved_transform(SAVE_SCENE_ID) != null else "map start"])
	return game_state.saved_transform(SAVE_SCENE_ID)


## The truck at its saved place (stopped, parking brake, N), then followed by the game state.
func _place_at_saved(saved_xf: Variant) -> void:
	var tr := truck() as TruckVehicle
	if saved_xf is Transform3D:
		var xf: Transform3D = saved_xf
		tr.place(Transform3D(xf.basis.orthonormalized(), xf.origin + Vector3(0, 0.3, 0)))
		tr.handbrake = true
		tr.drivetrain.set_selector("N", 0.0)
	game_state.attach_truck(tr) # (phase C) its fitted engine, gearbox, retarder and limiter
	if game_state.save.status == SaveGame.Status.DAMAGED:
		driving.call("flash", I18n.t("The saved game is damaged: it is kept as it is and this session is not saved"))


func _process(_delta: float) -> void:
	if not streaming or driving == null:
		return
	var t0 := Time.get_ticks_usec()
	var p := truck().global_position
	if mregion.veg_stream:
		var fz := truck().global_basis.z # the truck's forward (+z): the trees ahead load first
		mregion.veg_stream.heading = Vector2(fz.x, fz.z).normalized()
	mregion.stream(p)
	frame_ms.append((Time.get_ticks_usec() - t0) / 1000.0)
	# the sector under the truck must already be built (streaming keeps ahead of the truck)
	var m := MasterSectorDefinition.to_master(p)
	var t: Dictionary = mregion.tiles.get(MasterWorld.sector_of(m.x, m.y), {})
	if t.is_empty() or not t["ready"]:
		not_ready_frames += 1
	if frame_ms.size() > 400000: # about 2 hours at 60 fps
		frame_ms.clear()


func _show_loading(see_through := false) -> void:
	_loading = CanvasLayer.new()
	_loading.layer = 10
	_loading.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_loading)
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.08, 0.09, 0.75 if see_through else 1.0)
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
