## Script principal: crea el mundo, el camión, el tráfico, las misiones, la interfaz,
## el sonido, las cámaras, el ciclo día/noche y el clima, y guarda la partida.
extends Node3D

const WorldGen = preload("res://scripts/world_gen.gd")
const TruckScript = preload("res://scripts/truck.gd")
const TrafficScript = preload("res://scripts/traffic.gd")
const MissionsScript = preload("res://scripts/missions.gd")
const HudScript = preload("res://scripts/hud.gd")
const AudioScript = preload("res://scripts/audio.gd")
const Mat = preload("res://scripts/materials.gd")

const SAVE_PATH := "user://partida.cfg"
const CAMERAS := ["Detrás", "Cabina", "Lejos"]
const WEATHERS := ["Despejado", "Nublado", "Lluvia", "Niebla"]
const QUALITIES := ["Baja", "Media", "Alta"]
const DAY_MINUTES := 24.0        # minutos reales que dura un día completo

var world
var truck
var traffic
var missions
var hud
var audio

var camera: Camera3D
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ShaderMaterial
var rain_fx: GPUParticles3D

var cam_mode := 0
var weather := 0
var quality := 1
var hours := 8.5                 # hora del día (0..24)
var wetness := 0.0
var rain_amount := 0.0
var _chase_pos := Vector3.ZERO
var _chase_init := false
var _save_timer := 0.0


func _ready() -> void:
	_load_settings()
	_build_environment()

	world = WorldGen.new()
	world.name = "Mundo"
	add_child(world)
	world.build()

	truck = TruckScript.new()
	truck.name = "Camion"
	add_child(truck)
	truck.setup(world, _spawn_transform(world.depots[0]))
	truck.impact.connect(_on_impact)

	traffic = TrafficScript.new()
	traffic.name = "Trafico"
	add_child(traffic)
	traffic.setup(world, truck)

	missions = MissionsScript.new()
	missions.name = "Misiones"
	add_child(missions)
	missions.setup(world, truck, int(Time.get_unix_time_from_system()))
	missions.message.connect(_on_message)
	_load_progress()
	missions.new_mission(world.depots[1])

	camera = Camera3D.new()
	camera.name = "Camara"
	camera.fov = 65.0
	camera.near = 0.08
	camera.far = 2500.0
	add_child(camera)
	camera.make_current()

	_build_rain()

	audio = AudioScript.new()
	audio.name = "Sonido"
	audio.truck = truck
	add_child(audio)

	var layer := CanvasLayer.new()
	layer.name = "Interfaz"
	layer.process_mode = Node.PROCESS_MODE_ALWAYS   # la interfaz funciona también en pausa
	add_child(layer)
	hud = HudScript.new()
	hud.main = self
	hud.truck = truck
	hud.missions = missions
	layer.add_child(hud)
	hud.show_message("Recoge la carga en %s. Sigue la flecha amarilla." % missions.from.name, 6.0)

	_apply_quality()
	_apply_camera()


func _spawn_transform(depot: Dictionary) -> Transform3D:
	var road = world.road
	var idx: int = road.index(depot.road_index - 40)
	var p: Vector3 = road.point(idx) + road.right(idx) * 1.8
	p.y = world.ground_height(p.x, p.z)
	return Transform3D(Basis(Vector3.UP, road.heading(idx)), p)


# ============================================================== Entorno
func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = Mat.shader_material("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("cloud_noise", Mat.noise_texture(77, 0.9, 256))
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.78, 0.86)
	env.fog_density = 0.0008
	env.fog_sky_affect = 0.4
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.name = "Sol"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 140.0
	sun.light_angular_distance = 0.5
	add_child(sun)


func _build_rain() -> void:
	rain_fx = GPUParticles3D.new()
	rain_fx.name = "Lluvia"
	rain_fx.amount = 2500
	rain_fx.lifetime = 0.9
	rain_fx.visibility_aabb = AABB(Vector3(-30, -30, -30), Vector3(60, 60, 60))
	rain_fx.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(25, 1, 25)
	pm.direction = Vector3(0.05, -1, 0)
	pm.spread = 2.0
	pm.initial_velocity_min = 26.0
	pm.initial_velocity_max = 32.0
	pm.gravity = Vector3(0, -9.8, 0)
	rain_fx.process_material = pm
	var drop := QuadMesh.new()
	drop.size = Vector2(0.025, 0.55)
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.78, 0.84, 0.92, 0.35)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	drop.material = dm
	rain_fx.draw_pass_1 = drop
	add_child(rain_fx)


# ============================================================== Bucle
func _process(delta: float) -> void:
	if truck == null or truck.tractor == null:
		return
	if not get_tree().paused:
		hours = fmod(hours + delta * 24.0 / (DAY_MINUTES * 60.0), 24.0)
	_update_daylight()
	_update_weather(delta)
	_update_camera(delta)
	truck.update_mirrors()
	audio.rain = rain_amount
	audio.cabin = cam_mode == 1

	# Grúa si el camión vuelca o queda destrozado
	if truck.flipped_time > 4.0:
		_tow("Camión volcado")
	elif truck.damage >= 100.0:
		_tow("Camión averiado")

	_save_timer += delta
	if _save_timer > 10.0:
		_save_timer = 0.0
		_save_progress()


func _tow(reason: String) -> void:
	var depot: Dictionary = missions.tow(reason)
	truck.place(_spawn_transform(depot))
	_chase_init = false


func _update_daylight() -> void:
	# El sol sale a las 6 y se pone a las 20
	var t := (hours - 6.0) / 14.0
	var elev := sin(clampf(t, -0.15, 1.15) * PI)            # -..1
	var azim := lerpf(-1.3, 1.3, clampf(t, 0.0, 1.0))
	sun.rotation = Vector3(-maxf(elev, -0.3) * 1.25 - 0.05, azim, 0)
	var day := clampf(elev * 3.0 + 0.2, 0.0, 1.0)
	var night := 1.0 - clampf(elev * 4.0 + 0.6, 0.0, 1.0)
	var cloud := 1.0 - 0.6 * clampf(rain_amount + (0.5 if weather == 1 else 0.0) + (0.4 if weather == 3 else 0.0), 0.0, 1.0)
	sun.light_energy = day * 1.25 * cloud
	sun.light_color = Color(1.0, 0.78, 0.6).lerp(Color(1.0, 0.97, 0.92), clampf(elev * 2.0, 0.0, 1.0))
	sun.visible = day > 0.01
	# De noche la luz ambiente pasa a ser un azul de luna para que se siga viendo algo
	env.ambient_light_sky_contribution = lerpf(0.0, 1.0, day)
	env.ambient_light_color = Color(0.32, 0.38, 0.55)
	env.ambient_light_energy = lerpf(0.55, 1.0, day)
	env.background_energy_multiplier = lerpf(0.35, 1.0, day)
	sky_mat.set_shader_parameter("night", night)
	var dark := night > 0.3
	for l in world.lamp_lights:
		l.light_energy = 1.6 * night
	traffic.set_lights(dark or weather >= 2)


func _update_weather(delta: float) -> void:
	var target_rain := 1.0 if weather == 2 else 0.0
	rain_amount = move_toward(rain_amount, target_rain, delta * 0.25)
	# La carretera se moja deprisa y se seca despacio
	wetness = move_toward(wetness, target_rain, delta * (0.12 if target_rain > wetness else 0.02))
	world.set_meta("wetness", wetness)
	world.road_material.set_shader_parameter("wetness", wetness)
	world.terrain_material.set_shader_parameter("wetness", wetness)
	world.nature.set_wetness(wetness)
	truck.set_rain(rain_amount)
	var cover: float = [0.25, 0.75, 0.95, 0.6][weather]
	sky_mat.set_shader_parameter("cloud_cover", cover)
	sky_mat.set_shader_parameter("storm", rain_amount * 0.9)
	var fog_target := 0.0008 + rain_amount * 0.004 + (0.012 if weather == 3 else 0.0)
	env.fog_density = lerpf(env.fog_density, fog_target, 1.0 - exp(-0.5 * delta))
	var night: float = sky_mat.get_shader_parameter("night")
	env.fog_light_color = Color(0.72, 0.78, 0.86).lerp(Color(0.03, 0.04, 0.06), night)
	rain_fx.emitting = rain_amount > 0.05
	rain_fx.amount_ratio = clampf(rain_amount, 0.05, 1.0)
	rain_fx.global_position = camera.global_position + Vector3(0, 14, 0) + truck.tractor.linear_velocity * 0.6


# ============================================================== Cámaras
func _update_camera(delta: float) -> void:
	var t: Transform3D = truck.tractor.global_transform
	var fwd := Vector3(t.basis.z.x, 0, t.basis.z.z).normalized()
	match cam_mode:
		0, 2:
			var dist := 17.0 if cam_mode == 0 else 34.0
			var height := 6.0 if cam_mode == 0 else 13.0
			# La cámara gira con la vista del jugador (arrastrar fuera de los controles)
			var yaw: float = hud.look.x * 1.8
			var back := fwd.rotated(Vector3.UP, yaw)
			var target := t.origin + Vector3(0, 2.6, 0) - back * dist + Vector3(0, height, 0)
			var ground: float = world.ground_height(target.x, target.z) + 1.5
			target.y = maxf(target.y, ground)
			if not _chase_init:
				_chase_pos = target
				_chase_init = true
			_chase_pos = _chase_pos.lerp(target, 1.0 - exp(-4.0 * delta))
			camera.global_position = _chase_pos
			camera.look_at(t.origin + Vector3(0, 2.6, 0) + fwd * 4.0, Vector3.UP)
		1:
			var anchor: Node3D = truck.cab_camera_anchor
			camera.global_transform = anchor.global_transform
			# El truck mira a +Z; la cámara de Godot mira a -Z
			camera.rotate_object_local(Vector3.UP, PI + hud.look.x)
			camera.rotate_object_local(Vector3.RIGHT, hud.look.y - 0.06)


func _apply_camera() -> void:
	truck.set_cabin_view(cam_mode == 1)
	camera.fov = 72.0 if cam_mode == 1 else 62.0
	camera.near = 0.05 if cam_mode == 1 else 0.3
	_chase_init = false


# ============================================================== Llamadas desde la interfaz
func cycle_camera() -> void:
	cam_mode = (cam_mode + 1) % CAMERAS.size()
	_apply_camera()


func camera_name() -> String:
	return CAMERAS[cam_mode]


func cycle_weather() -> void:
	weather = (weather + 1) % WEATHERS.size()
	if weather == 2:
		hud.show_message("Lluvia: frena antes, el asfalto agarra menos", 3.5)
	_save_settings()


func weather_name() -> String:
	return WEATHERS[weather]


func skip_time() -> void:
	hours = fmod(hours + 1.0, 24.0)


func clock_text() -> String:
	var h := int(hours)
	var m := int((hours - h) * 60.0)
	return "%02d:%02d" % [h, m]


func set_paused(p: bool) -> void:
	get_tree().paused = p
	if p:
		_save_progress()


func cycle_quality() -> void:
	quality = (quality + 1) % QUALITIES.size()
	_apply_quality()
	_save_settings()


func quality_name() -> String:
	return QUALITIES[quality]


func _apply_quality() -> void:
	var vp := get_viewport()
	match quality:
		0:
			vp.scaling_3d_scale = 0.7
			vp.msaa_3d = Viewport.MSAA_DISABLED
			sun.shadow_enabled = false
			camera.far = 900.0
			rain_fx.amount = 900
		1:
			vp.scaling_3d_scale = 0.85
			vp.msaa_3d = Viewport.MSAA_2X
			sun.shadow_enabled = true
			sun.directional_shadow_max_distance = 90.0
			camera.far = 1600.0
			rain_fx.amount = 1800
		2:
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_4X
			sun.shadow_enabled = true
			sun.directional_shadow_max_distance = 160.0
			camera.far = 2500.0
			rain_fx.amount = 3000
	for n in world.get_children():
		if n.name.begins_with("Hierba"):
			n.visible = quality > 0


func reset_truck() -> void:
	var road = world.road
	var p: Vector3 = truck.tractor.global_position
	if road.nearest(p.x, p.z, 2000.0):
		var idx: int = road.hit_index
		var q: Vector3 = road.point(idx) + road.right(idx) * 1.8
		q.y = world.ground_height(q.x, q.z)
		truck.place(Transform3D(Basis(Vector3.UP, road.heading(idx)), q))
	_chase_init = false


func _on_message(text: String, seconds: float) -> void:
	hud.show_message(text, seconds)


func _on_impact(strength: float) -> void:
	if strength > 4.0:
		hud.show_message("¡Golpe! Daños %d%%" % int(truck.damage), 1.5)
	if strength > 3.0:
		Input.vibrate_handheld(int(clampf(strength * 25.0, 40.0, 300.0)))


# ============================================================== Guardado
func _save_progress() -> void:
	var cf := ConfigFile.new()
	cf.load(SAVE_PATH)
	cf.set_value("progreso", "dinero", missions.money)
	cf.set_value("progreso", "entregas", missions.deliveries)
	cf.set_value("progreso", "km", truck.odometer / 1000.0 + _km_before)
	cf.save(SAVE_PATH)


var _km_before := 0.0


func _load_progress() -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return
	missions.money = cf.get_value("progreso", "dinero", missions.money)
	missions.deliveries = cf.get_value("progreso", "entregas", 0)
	_km_before = cf.get_value("progreso", "km", 0.0)


func _save_settings() -> void:
	var cf := ConfigFile.new()
	cf.load(SAVE_PATH)
	cf.set_value("ajustes", "calidad", quality)
	cf.set_value("ajustes", "clima", weather)
	cf.save(SAVE_PATH)


func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return
	quality = cf.get_value("ajustes", "calidad", quality)
	weather = cf.get_value("ajustes", "clima", 0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		if missions != null:
			_save_progress()
