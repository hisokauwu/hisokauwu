## Tractora + semirremolque con física real (VehicleBody3D + articulación de quinta rueda).
## Convención: el camión mira a +Z local y su izquierda es +X. El origen está en el eje trasero, a ras de suelo.
extends Node3D

const Mat = preload("res://scripts/materials.gd")

signal impact(strength: float)

# --- Parámetros físicos
const TRACTOR_MASS := 8200.0
const TRAILER_MASS := 6800.0
const WHEEL_R := 0.52
const IDLE_RPM := 650.0
const MAX_RPM := 2300.0
const SPEED_LIMIT := 25.0        # 90 km/h (limitador típico de camión)
const REVERSE_LIMIT := 5.5
const FINAL_DRIVE := 3.4
const REVERSE_RATIO := 11.5
const GEARS := [12.3, 9.2, 6.9, 5.2, 3.95, 3.0, 2.3, 1.75, 1.32, 1.0]
const KINGPIN := Vector3(0, 1.25, 0.3)

var world                         # world_gen.gd
var tractor: VehicleBody3D
var trailer: VehicleBody3D
var joint: Generic6DOFJoint3D
var drive_wheels: Array = []
var steer_wheels: Array = []
var all_wheels: Array = []
var trailer_wheels: Array = []

# --- Entradas (las escribe el HUD)
var throttle := 0.0
var brake := 0.0
var steer := 0.0                  # -1..1, positivo = derecha
var gear_mode := "D"              # "D", "N", "R"
var manual := false
var handbrake := false
var lights_on := false
var indicator := 0                # -1 izq, 1 der, 2 emergencia
var wipers_on := false
var horn := false

# --- Estado
var speed := 0.0                  # m/s hacia delante
var rpm := IDLE_RPM
var gear := 1
var shift_timer := 0.0
var cargo_mass := 0.0
var cargo_color := Color(0.85, 0.85, 0.87)
var damage := 0.0
var odometer := 0.0
var on_road := true
var flipped_time := 0.0
var wipe_time := 0.0
var steer_visual := 0.0
var engine_load := 0.0
var _prev_velocity := Vector3.ZERO
var _impact_cooldown := 0.0

# --- Visuales que cambian
var brake_mat: StandardMaterial3D
var tail_mat: StandardMaterial3D
var head_mat: StandardMaterial3D
var ind_mats := {}
var headlights: Array = []
var trailer_box_mat: StandardMaterial3D
var interior: Node3D
var steering_spin: Node3D
var speed_needle: Node3D
var rpm_needle: Node3D
var dash_label: Label3D
var windshield_mat: ShaderMaterial
var wiper_pivots: Array = []
var mirror_cams: Array = []
var mirror_viewports: Array = []
var mirror_mats: Array = []
var cab_camera_anchor: Node3D
var exterior_only: Array = []


func setup(p_world, spawn: Transform3D) -> void:
	world = p_world
	_build_tractor()
	_build_trailer()
	place(spawn)
	_build_joint()


# ======================================================================= Física
func place(t: Transform3D) -> void:
	tractor.global_transform = Transform3D(t.basis, t.origin + Vector3(0, 0.15, 0))
	trailer.global_transform = Transform3D(t.basis, t.origin + t.basis * KINGPIN + Vector3(0, 0.15 - KINGPIN.y, 0))
	for b in [tractor, trailer]:
		b.linear_velocity = Vector3.ZERO
		b.angular_velocity = Vector3.ZERO
	_prev_velocity = Vector3.ZERO
	speed = 0.0
	flipped_time = 0.0


func _physics_process(delta: float) -> void:
	if tractor == null:
		return
	var basis := tractor.global_basis
	var fwd := basis.z
	var vel := tractor.linear_velocity
	speed = vel.dot(fwd)
	odometer += absf(speed) * delta
	var pos := tractor.global_position
	on_road = world.is_on_road(pos.x, pos.z)

	# --- Cambio de sentido automático (D/R) como en los juegos de móvil
	# Solo cuenta un pisotón de freno que empieza ya parado (frenar hasta parar no mete la R)
	if brake > 0.5 and not _brake_was_down:
		_brake_from_stop = absf(speed) < 0.5
	if brake <= 0.5:
		_brake_from_stop = false
	_brake_was_down = brake > 0.5
	if not manual:
		if gear_mode == "D" and absf(speed) < 0.5 and brake > 0.5 and throttle < 0.1 and _brake_from_stop:
			_reverse_hold += delta
			if _reverse_hold > 0.8:
				gear_mode = "R"
				_reverse_hold = 0.0
		elif gear_mode == "R" and absf(speed) < 0.5 and throttle > 0.5 and brake < 0.1:
			_reverse_hold += delta
			if _reverse_hold > 0.2:
				gear_mode = "D"
				_reverse_hold = 0.0
		else:
			_reverse_hold = 0.0

	var accel := throttle
	var brk := brake
	if gear_mode == "R" and not manual:
		accel = brake
		brk = throttle

	# --- Motor y caja de cambios
	var ratio: float = (REVERSE_RATIO if gear_mode == "R" else GEARS[gear - 1]) * FINAL_DRIVE
	var wheel_rpm := absf(speed) / WHEEL_R * 60.0 / TAU
	var coupled := wheel_rpm * ratio
	var target_rpm: float
	if gear_mode == "N" or shift_timer > 0.0:
		target_rpm = IDLE_RPM + accel * 1500.0 if gear_mode == "N" else maxf(IDLE_RPM, coupled * 0.8)
	else:
		target_rpm = maxf(coupled, IDLE_RPM + accel * 450.0 * (1.0 - clampf(coupled / 1000.0, 0.0, 1.0)))
	rpm = move_toward(rpm, minf(target_rpm, MAX_RPM), 4000.0 * delta)

	if shift_timer > 0.0:
		shift_timer -= delta
	if gear_mode == "D" and not manual and shift_timer <= 0.0:
		var up_rpm := lerpf(1300.0, 1800.0, accel)
		if coupled > up_rpm and gear < GEARS.size() and accel > 0.05:
			gear += 1
			shift_timer = 0.45
		elif coupled < 950.0 and gear > 1:
			gear -= 1
			shift_timer = 0.35

	var total_mass := TRACTOR_MASS + TRAILER_MASS + cargo_mass
	var drive := 0.0
	if gear_mode != "N" and shift_timer <= 0.0 and accel > 0.0:
		drive = accel * _torque(maxf(rpm, 1000.0)) * ratio * 0.9 / WHEEL_R
		drive = minf(drive, 0.24 * 9.81 * total_mass)
		if gear_mode == "D" and speed > SPEED_LIMIT:
			drive = 0.0
		if gear_mode == "R":
			drive = -drive if speed > -REVERSE_LIMIT else 0.0
	engine_load = clampf(absf(drive) / (0.24 * 9.81 * total_mass), 0.0, 1.0)

	# Freno de servicio, freno motor y retención en parado
	var brake_force := brk * 0.65 * 9.81 * total_mass
	if gear_mode == "D" and accel < 0.05 and shift_timer <= 0.0 and speed > 1.0:
		brake_force += 0.02 * 9.81 * total_mass * clampf(rpm / 1500.0, 0.3, 1.3)
	var holding := absf(speed) < 0.3 and accel < 0.05
	if handbrake or holding:
		brake_force = maxf(brake_force, 0.5 * 9.81 * total_mass)

	var dt := delta
	for w in drive_wheels:
		w.engine_force = drive / drive_wheels.size() if brk < 0.05 or drive != 0.0 else 0.0
	var per_wheel := brake_force / (all_wheels.size() + trailer_wheels.size())
	for w in all_wheels:
		w.brake = per_wheel * dt * 1.0 if drive == 0.0 or brk > 0.05 else 0.0
	for w in trailer_wheels:
		w.brake = (per_wheel + (0.004 * 9.81 * total_mass / trailer_wheels.size())) * dt

	# Agarre según superficie y lluvia
	var wet: float = world.get_meta("wetness", 0.0)
	var grip := (10.0 if on_road else 4.5) * lerpf(1.0, 0.68, wet)
	for w in all_wheels + trailer_wheels:
		w.wheel_friction_slip = grip

	# Dirección: menos ángulo a más velocidad, giro progresivo del volante
	var max_steer := 0.6 / (1.0 + absf(speed) * 0.07)
	steer_visual = move_toward(steer_visual, steer, 2.2 * delta)
	tractor.steering = -steer_visual * max_steer

	# Daños por golpes (cambios bruscos de velocidad)
	if _impact_cooldown > 0.0:
		_impact_cooldown -= delta
	var dv := (vel - _prev_velocity).length()
	_prev_velocity = vel
	if dv > 2.2 and _impact_cooldown <= 0.0:
		var hit := (dv - 2.2) * 3.0
		damage = minf(100.0, damage + hit)
		_impact_cooldown = 0.4
		impact.emit(dv)

	# ¿Volcado?
	if basis.y.dot(Vector3.UP) < 0.4:
		flipped_time += delta
	else:
		flipped_time = 0.0

	wipe_time = wipe_time + delta if wipers_on else 0.0


var _reverse_hold := 0.0
var _brake_was_down := false
var _brake_from_stop := false


func _torque(r: float) -> float:
	if r < 1000.0:
		return lerpf(1150.0, 2400.0, (r - IDLE_RPM) / (1000.0 - IDLE_RPM))
	if r < 1450.0:
		return 2400.0
	if r < 1900.0:
		return lerpf(2400.0, 1900.0, (r - 1450.0) / 450.0)
	if r < MAX_RPM:
		return lerpf(1900.0, 0.0, (r - 1900.0) / (MAX_RPM - 1900.0))
	return 0.0


func shift_up() -> void:
	if gear_mode == "D" and gear < GEARS.size():
		gear += 1
		shift_timer = 0.45


func shift_down() -> void:
	if gear_mode == "D" and gear > 1:
		gear -= 1
		shift_timer = 0.35


func set_cargo(mass: float, color: Color) -> void:
	cargo_mass = mass
	cargo_color = color
	trailer.mass = TRAILER_MASS + mass
	trailer.center_of_mass = Vector3(0, 1.6 + (0.6 if mass > 0 else 0.0), -6.0)
	trailer_box_mat.albedo_color = color.lerp(Color.WHITE, 0.15) if mass > 0 else Color(0.86, 0.86, 0.88)


func articulation() -> float:
	return wrapf(tractor.global_rotation.y - trailer.global_rotation.y, -PI, PI)


func kingpin_global() -> Vector3:
	return tractor.global_transform * KINGPIN


func gear_label() -> String:
	if gear_mode == "R":
		return "R"
	if gear_mode == "N":
		return "N"
	return ("M" if manual else "D") + str(gear)


# ======================================================================= Visuales por frame
func _process(delta: float) -> void:
	if tractor == null:
		return
	var t := Time.get_ticks_msec() / 1000.0
	var blink := fmod(t, 0.8) < 0.4
	var braking := (brake > 0.05 and gear_mode != "R") or (throttle > 0.05 and gear_mode == "R")
	brake_mat.emission_energy_multiplier = 3.5 if braking else (0.6 if lights_on else 0.0)
	tail_mat.emission_energy_multiplier = 1.2 if lights_on else 0.0
	head_mat.emission_energy_multiplier = 3.0 if lights_on else 0.15
	for l in headlights:
		l.visible = lights_on
	ind_mats["L"].emission_energy_multiplier = 4.0 if blink and (indicator == -1 or indicator == 2) else 0.0
	ind_mats["R"].emission_energy_multiplier = 4.0 if blink and (indicator == 1 or indicator == 2) else 0.0

	# Volante y relojes de la cabina
	if interior.visible:
		steering_spin.rotation.y = -steer_visual * 7.5
		speed_needle.rotation.z = -lerpf(-2.3, 2.3, clampf(absf(speed) * 3.6 / 125.0, 0.0, 1.0))
		rpm_needle.rotation.z = -lerpf(-2.3, 2.3, clampf(rpm / 2500.0, 0.0, 1.0))
		dash_label.text = "%s   %d km/h\n%.1f km" % [gear_label(), int(absf(speed) * 3.6), odometer / 1000.0]
	# Limpiaparabrisas
	var sweep := 1.9
	var period := 1.7
	var ang := 0.06
	if wipers_on:
		ang = 0.06 + sweep * (1.0 - cos(TAU * wipe_time / period)) * 0.5
	for p in wiper_pivots:
		p.rotation.z = ang
	windshield_mat.set_shader_parameter("wiper_on", 1.0 if wipers_on else 0.0)
	windshield_mat.set_shader_parameter("wipe_time", wipe_time)
	windshield_mat.set_shader_parameter("wiper_period", period)
	windshield_mat.set_shader_parameter("wiper_sweep", sweep)


## Muestra el interior y activa los retrovisores solo en la vista de cabina.
func set_cabin_view(enabled: bool) -> void:
	interior.visible = enabled
	for n in exterior_only:
		n.visible = not enabled
	for vp in mirror_viewports:
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if enabled else SubViewport.UPDATE_DISABLED


func set_rain(amount: float) -> void:
	windshield_mat.set_shader_parameter("rain", amount)
	for m in mirror_mats:
		m.set_shader_parameter("rain", amount)


# ======================================================================= Construcción
func _part(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	if mat != null:
		mi.material_override = mat
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _part(parent, b, pos, mat, rot)


func _cyl(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material, rot := Vector3.ZERO, seg := 16) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return _part(parent, c, pos, mat, rot)


func _wheel_mesh(dual: bool) -> Node3D:
	var n := Node3D.new()
	var tire := Mat.rubber()
	var rim := Mat.pbr(Color(0.78, 0.79, 0.8), 0.3, 0.9)
	var hub := Mat.pbr(Color(0.2, 0.2, 0.22), 0.5, 0.6)
	var widths := [0.0]
	if dual:
		widths = [-0.17, 0.17]
	for o in widths:
		_cyl(n, WHEEL_R, 0.32, Vector3(o, 0, 0), tire, Vector3(0, 0, PI / 2.0), 20)
		var tor := TorusMesh.new()
		tor.inner_radius = WHEEL_R - 0.09
		tor.outer_radius = WHEEL_R + 0.005
		tor.rings = 20
		tor.ring_segments = 6
		_part(n, tor, Vector3(o, 0, 0), Mat.pbr(Color(0.1, 0.1, 0.1), 0.8), Vector3(0, 0, PI / 2.0))
	_cyl(n, WHEEL_R * 0.62, 0.34 if not dual else 0.68, Vector3.ZERO, rim, Vector3(0, 0, PI / 2.0), 16)
	_cyl(n, 0.13, 0.5 if not dual else 0.8, Vector3.ZERO, hub, Vector3(0, 0, PI / 2.0), 8)
	# tuercas para que se note el giro
	for i in 6:
		var a := i * TAU / 6.0
		_box(n, Vector3(0.72 if dual else 0.38, 0.045, 0.045), Vector3(0, cos(a) * 0.2, sin(a) * 0.2), Mat.chrome())
	return n


func _add_wheel(body: VehicleBody3D, pos: Vector3, steering: bool, traction: bool, dual: bool) -> VehicleWheel3D:
	var w := VehicleWheel3D.new()
	w.position = pos
	w.use_as_steering = steering
	w.use_as_traction = traction
	w.wheel_radius = WHEEL_R
	w.wheel_rest_length = 0.32
	w.suspension_travel = 0.22
	w.suspension_stiffness = 38.0
	w.suspension_max_force = 400000.0
	w.damping_compression = 1.6
	w.damping_relaxation = 2.2
	w.wheel_friction_slip = 10.0
	w.wheel_roll_influence = 0.12
	body.add_child(w)
	var vis := _wheel_mesh(dual)
	w.add_child(vis)
	return w


func _build_tractor() -> void:
	tractor = VehicleBody3D.new()
	tractor.name = "Tractora"
	tractor.mass = TRACTOR_MASS
	tractor.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	tractor.center_of_mass = Vector3(0, 0.95, 1.9)
	tractor.can_sleep = false
	tractor.angular_damp = 0.4
	add_child(tractor)

	# Colisiones: bastidor y cabina (separadas del suelo)
	for s in [[Vector3(1.9, 0.55, 7.0), Vector3(0, 1.15, 1.4)], [Vector3(2.5, 2.4, 2.2), Vector3(0, 2.3, 4.05)]]:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = s[0]
		cs.shape = bs
		cs.position = s[1]
		tractor.add_child(cs)

	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.72, 0.09, 0.07)
	paint.metallic = 0.55
	paint.roughness = 0.28
	paint.clearcoat_enabled = true
	paint.clearcoat = 0.8
	var paint_dark := Mat.pbr(Color(0.45, 0.06, 0.05), 0.35, 0.5)
	var dark := Mat.pbr(Color(0.1, 0.1, 0.11), 0.6, 0.3)
	var chrome := Mat.chrome()
	var plastic := Mat.pbr(Color(0.15, 0.15, 0.16), 0.7)
	head_mat = Mat.emissive(Color(1.0, 0.97, 0.85), 0.15).duplicate()
	tail_mat = Mat.emissive(Color(0.9, 0.05, 0.03), 0.0).duplicate()
	brake_mat = Mat.emissive(Color(1.0, 0.05, 0.03), 0.0).duplicate()
	ind_mats["L"] = Mat.emissive(Color(1.0, 0.55, 0.05), 0.0).duplicate()
	ind_mats["R"] = Mat.emissive(Color(1.0, 0.55, 0.05), 0.0).duplicate()

	var body := Node3D.new()
	body.name = "Carroceria"
	tractor.add_child(body)
	# Bastidor
	for x in [-0.45, 0.45]:
		_box(body, Vector3(0.16, 0.32, 7.3), Vector3(x, 0.95, 1.35), dark)
	_box(body, Vector3(1.9, 0.12, 1.7), Vector3(0, 1.17, 0.3), Mat.pbr(Color(0.05, 0.05, 0.05), 0.4, 0.6))  # quinta rueda
	_cyl(body, 0.6, 0.08, Vector3(0, 1.24, 0.3), Mat.pbr(Color(0.1, 0.1, 0.1), 0.3, 0.8))
	# Cabina
	var cab := _box(body, Vector3(2.5, 2.25, 2.1), Vector3(0, 2.35, 4.05), paint)
	exterior_only.append(cab)
	_box(body, Vector3(2.42, 0.55, 1.6), Vector3(0, 3.72, 3.8), paint)                    # techo alto
	_box(body, Vector3(2.36, 0.5, 0.9), Vector3(0, 4.1, 3.35), paint_dark)                # deflector
	_box(body, Vector3(2.46, 0.9, 0.55), Vector3(0, 1.35, 4.85), paint)                   # morro bajo
	_box(body, Vector3(2.52, 0.08, 0.35), Vector3(0, 3.48, 5.12), plastic)                # visera
	# Parabrisas, rejilla y frontal
	var glass := Mat.glass()
	_box(body, Vector3(2.3, 1.05, 0.03), Vector3(0, 2.68, 5.11), glass)
	_box(body, Vector3(1.55, 0.95, 0.05), Vector3(0, 1.7, 5.13), dark)
	for i in 5:
		_box(body, Vector3(1.5, 0.05, 0.03), Vector3(0, 1.35 + i * 0.18, 5.17), chrome)
	_box(body, Vector3(0.5, 0.12, 0.02), Vector3(0, 2.05, 5.19), chrome)                 # emblema
	_box(body, Vector3(2.55, 0.38, 0.3), Vector3(0, 0.88, 5.2), Mat.pbr(Color(0.2, 0.2, 0.21), 0.5, 0.4))  # parachoques
	for s: float in [-1.0, 1.0]:
		_box(body, Vector3(0.48, 0.2, 0.05), Vector3(0.85 * s, 1.2, 5.13), head_mat)      # faros
		_box(body, Vector3(0.14, 0.12, 0.04), Vector3(1.18 * s, 1.2, 5.12), ind_mats["L" if s > 0 else "R"])
		_box(body, Vector3(0.2, 0.1, 0.04), Vector3(0.95 * s, 0.88, 5.36), Mat.emissive(Color(1, 1, 0.9), 0.3))  # antiniebla
		_box(body, Vector3(0.05, 0.75, 0.75), Vector3(1.255 * s, 2.75, 4.4), glass)       # ventanillas
		_box(body, Vector3(0.06, 1.2, 0.08), Vector3(1.24 * s, 2.7, 5.06), paint)         # pilares
		_box(body, Vector3(0.3, 0.22, 0.9), Vector3(1.08 * s, 0.95, 2.2), chrome)         # depósitos (caja)
		_cyl(body, 0.32, 1.3, Vector3(1.0 * s, 0.95, 2.1), chrome, Vector3(PI / 2.0, 0, 0))
		_cyl(body, 0.09, 2.2, Vector3(1.15 * s, 3.0, 2.92), chrome)                        # escapes
		_box(body, Vector3(0.3, 0.06, 1.3), Vector3(1.15 * s, 1.42, 0.0), dark)            # guardabarros traseros
		_box(body, Vector3(0.3, 0.06, 0.9), Vector3(1.15 * s, 1.5, 3.9), paint_dark)       # aletas delanteras
		_box(body, Vector3(0.04, 0.5, 0.5), Vector3(1.15 * s, 0.75, -0.75), Mat.rubber())  # faldillas
		_box(body, Vector3(0.12, 0.08, 0.3), Vector3(1.22 * s, 1.28, 3.15), chrome)        # escalones
		_cyl(body, 0.06, 0.5, Vector3(0.35 * s, 4.3, 3.6), chrome, Vector3(PI / 2.0, 0, 0))  # bocinas de aire
		_box(body, Vector3(0.3, 0.12, 0.08), Vector3(0.6 * s, 0.98, -1.25), tail_mat)      # pilotos
		_box(body, Vector3(0.2, 0.12, 0.08), Vector3(0.9 * s, 0.98, -1.25), brake_mat)
	for i in 5:
		_box(body, Vector3(0.18, 0.08, 0.08), Vector3(-0.6 + i * 0.3, 3.98, 4.2), Mat.emissive(Color(1, 0.75, 0.2), 0.8))  # luces de techo

	# Luces delanteras reales
	for s: float in [-1.0, 1.0]:
		var sl := SpotLight3D.new()
		sl.position = Vector3(0.85 * s, 1.2, 5.3)
		sl.rotation = Vector3(deg_to_rad(-4), PI, 0)   # el foco mira a -Z; lo giramos hacia +Z
		sl.spot_range = 70.0
		sl.spot_angle = 32.0
		sl.light_energy = 6.0
		sl.light_color = Color(1.0, 0.96, 0.88)
		sl.shadow_enabled = false
		sl.visible = false
		tractor.add_child(sl)
		headlights.append(sl)

	# Ruedas: delanteras directrices, eje motriz trasero tándem (gemelas)
	for s: float in [-1.0, 1.0]:
		var fw := _add_wheel(tractor, Vector3(1.05 * s, 0.8, 3.9), true, false, false)
		steer_wheels.append(fw); all_wheels.append(fw)
		for z in [0.65, -0.65]:
			var rw := _add_wheel(tractor, Vector3(0.95 * s, 0.8, z), false, true, true)
			drive_wheels.append(rw); all_wheels.append(rw)

	_build_mirrors(body)
	_build_interior()


func _build_mirrors(body: Node3D) -> void:
	var frame := Mat.pbr(Color(0.08, 0.08, 0.09), 0.5, 0.3)
	for s: float in [1.0, -1.0]:
		var arm_pos := Vector3(1.55 * s, 2.72, 4.95)
		_box(body, Vector3(0.36, 0.05, 0.05), Vector3(1.38 * s, 3.1, 4.97), frame)
		_box(body, Vector3(0.36, 0.05, 0.05), Vector3(1.38 * s, 2.3, 4.97), frame)
		_box(body, Vector3(0.05, 0.62, 0.12), arm_pos + Vector3(0.0, 0.0, -0.06), frame)   # carcasa
		_box(body, Vector3(0.05, 0.32, 0.12), arm_pos + Vector3(0.0, -0.55, -0.06), frame)
		_box(body, Vector3(0.3, 0.7, 0.08), arm_pos + Vector3(0, 0, 0.02), frame)
		_box(body, Vector3(0.3, 0.38, 0.08), arm_pos + Vector3(0, -0.55, 0.02), frame)
		# Cámara del retrovisor (mira hacia atrás, -Z del camión)
		var vp := SubViewport.new()
		vp.size = Vector2i(128, 240)
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.positional_shadow_atlas_size = 0
		add_child(vp)
		var cam := Camera3D.new()
		cam.fov = 38.0
		cam.far = 400.0
		cam.current = true
		vp.add_child(cam)
		mirror_cams.append({"cam": cam, "pos": arm_pos + Vector3(0.0, 0.0, -0.1), "side": s})
		mirror_viewports.append(vp)
		var mm := Mat.shader_material("res://shaders/mirror_frame.gdshader")
		mm.set_shader_parameter("view", vp.get_texture())
		mirror_mats.append(mm)
		var q := QuadMesh.new()
		q.size = Vector2(0.26, 0.64)
		# El cristal mira hacia atrás (al conductor)
		_part(body, q, arm_pos + Vector3(0, 0, -0.025), mm, Vector3(0, PI, 0))
		var q2 := QuadMesh.new()
		q2.size = Vector2(0.26, 0.32)
		_part(body, q2, arm_pos + Vector3(0, -0.55, -0.025), mm, Vector3(0, PI, 0))


## Actualiza las cámaras de los retrovisores (llamado por main cada frame).
func update_mirrors() -> void:
	if not interior.visible:
		return
	var t := tractor.global_transform
	for m in mirror_cams:
		var cam: Camera3D = m.cam
		var p: Vector3 = t * m.pos
		var target: Vector3 = t * (m.pos + Vector3(0.9 * m.side, -0.9, -20.0))
		cam.global_position = p
		cam.look_at(target, Vector3.UP)


func _build_interior() -> void:
	interior = Node3D.new()
	interior.name = "Interior"
	interior.visible = false
	tractor.add_child(interior)
	var dash_mat := Mat.pbr(Color(0.13, 0.13, 0.14), 0.75)
	var trim := Mat.pbr(Color(0.25, 0.25, 0.27), 0.7)
	var fabric := Mat.pbr(Color(0.32, 0.3, 0.28), 0.95)
	# Salpicadero inclinado y consola central
	_box(interior, Vector3(2.4, 0.5, 0.55), Vector3(0, 2.0, 4.78), dash_mat, Vector3(deg_to_rad(-12), 0, 0))
	_box(interior, Vector3(0.85, 0.32, 0.45), Vector3(0.6, 2.28, 4.62), dash_mat, Vector3(deg_to_rad(-28), 0, 0))  # cuadro
	_box(interior, Vector3(0.5, 0.9, 0.55), Vector3(-0.1, 1.55, 4.4), dash_mat)
	_box(interior, Vector3(2.45, 0.08, 1.9), Vector3(0, 3.45, 4.05), fabric)              # techo
	for s: float in [-1.0, 1.0]:
		_box(interior, Vector3(0.12, 1.1, 0.14), Vector3(1.17 * s, 2.72, 5.0), trim, Vector3(deg_to_rad(-8), 0, 0))  # pilares A
		_box(interior, Vector3(0.06, 0.9, 1.6), Vector3(1.22 * s, 1.75, 4.15), trim)     # puertas
		_box(interior, Vector3(0.6, 0.04, 0.32), Vector3(0.6 * s, 3.36, 4.88), trim, Vector3(deg_to_rad(15), 0, 0))  # parasoles
	_box(interior, Vector3(2.4, 2.0, 0.08), Vector3(0, 2.35, 3.0), fabric)                # pared trasera
	_box(interior, Vector3(0.6, 0.15, 0.55), Vector3(0.6, 1.5, 3.6), fabric)              # asiento
	_box(interior, Vector3(0.6, 0.85, 0.15), Vector3(0.6, 2.0, 3.32), fabric, Vector3(deg_to_rad(10), 0, 0))
	# Relojes
	var dial := Mat.pbr(Color(0.04, 0.04, 0.05), 0.3)
	var ring := Mat.chrome()
	var needle_mat := Mat.emissive(Color(1.0, 0.25, 0.1), 1.5)
	var gauge_root := Node3D.new()
	gauge_root.position = Vector3(0.6, 2.36, 4.5)
	gauge_root.rotation = Vector3(deg_to_rad(-28), PI, 0)
	interior.add_child(gauge_root)
	for gx in [-0.17, 0.17]:
		_cyl(gauge_root, 0.13, 0.02, Vector3(gx, 0, 0), dial, Vector3(PI / 2.0, 0, 0), 24)
		var tor := TorusMesh.new()
		tor.inner_radius = 0.125
		tor.outer_radius = 0.14
		_part(gauge_root, tor, Vector3(gx, 0, 0.01), ring, Vector3(PI / 2.0, 0, 0))
		for i in 9:
			var a := lerpf(-2.3, 2.3, i / 8.0)
			_box(gauge_root, Vector3(0.008, 0.025, 0.005), Vector3(gx + sin(a) * 0.105, cos(a) * 0.105, 0.012), Mat.emissive(Color(0.9, 0.9, 0.9), 1.0), Vector3(0, 0, -a))
		var needle := Node3D.new()
		needle.position = Vector3(gx, 0, 0.016)
		gauge_root.add_child(needle)
		_box(needle, Vector3(0.008, 0.1, 0.004), Vector3(0, 0.045, 0), needle_mat)
		if gx < 0:
			speed_needle = needle
		else:
			rpm_needle = needle
	dash_label = Label3D.new()
	dash_label.font_size = 28
	dash_label.pixel_size = 0.0012
	dash_label.modulate = Color(0.5, 0.9, 1.0)
	dash_label.position = Vector3(0, -0.075, 0.013)
	dash_label.double_sided = false
	dash_label.no_depth_test = false
	gauge_root.add_child(dash_label)

	# Volante con manos
	var tilt := Node3D.new()
	tilt.position = Vector3(0.6, 2.33, 4.3)
	tilt.rotation = Vector3(deg_to_rad(-62), 0, 0)
	interior.add_child(tilt)
	_cyl(tilt, 0.04, 0.5, Vector3(0, -0.25, 0), dash_mat)                                  # columna
	steering_spin = Node3D.new()
	tilt.add_child(steering_spin)
	var wheel := TorusMesh.new()
	wheel.inner_radius = 0.2
	wheel.outer_radius = 0.24
	wheel.rings = 32
	wheel.ring_segments = 10
	var leather := Mat.pbr(Color(0.06, 0.06, 0.065), 0.65)
	_part(steering_spin, wheel, Vector3.ZERO, leather)
	_box(steering_spin, Vector3(0.42, 0.03, 0.05), Vector3(0, 0.0, 0.02), leather)
	_box(steering_spin, Vector3(0.05, 0.03, 0.2), Vector3(0, 0.0, 0.11), leather)
	_cyl(steering_spin, 0.08, 0.06, Vector3(0, 0.02, 0), Mat.pbr(Color(0.12, 0.12, 0.13), 0.5), Vector3.ZERO, 16)
	var logo := Label3D.new()
	logo.text = "RDC"
	logo.font_size = 32
	logo.pixel_size = 0.0015
	logo.position = Vector3(0, 0.055, 0)
	logo.rotation = Vector3(-PI / 2.0, PI, 0)
	logo.modulate = Color(0.75, 0.75, 0.78)
	steering_spin.add_child(logo)
	var glove := Mat.pbr(Color(0.05, 0.05, 0.05), 0.8)
	var skin := Mat.pbr(Color(0.75, 0.55, 0.42), 0.7)
	for s: float in [-1.0, 1.0]:
		var hand := Node3D.new()
		var a: float = deg_to_rad(62.0) * s
		hand.position = Vector3(sin(a) * 0.22, 0.03, -cos(a) * 0.22 * -1.0)
		hand.rotation = Vector3(0, -a, 0)
		steering_spin.add_child(hand)
		var cap := CapsuleMesh.new()
		cap.radius = 0.045
		cap.height = 0.16
		_part(hand, cap, Vector3(0, 0.02, 0), glove, Vector3(PI / 2.0, 0, 0))
		_box(hand, Vector3(0.09, 0.05, 0.11), Vector3(0, 0.04, 0.03), glove)
		var arm := CapsuleMesh.new()
		arm.radius = 0.05
		arm.height = 0.42
		_part(hand, arm, Vector3(0, 0.17, -0.1), skin, Vector3(deg_to_rad(-50), 0, 0))

	# Parabrisas con gotas y limpiaparabrisas
	windshield_mat = Mat.shader_material("res://shaders/windshield.gdshader")
	var wq := QuadMesh.new()
	wq.size = Vector2(2.3, 1.05)
	var ws := _part(tractor, wq, Vector3(0, 2.68, 5.09), windshield_mat)
	ws.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# El quad mira a +Z: UV.x=0 está en x local = -1.15 (lado derecho del camión)
	for px in [0.55, 1.6]:
		var pivot := Node3D.new()
		pivot.position = Vector3(px - 1.15, 2.68 - 0.525 - 0.02, 5.14)
		tractor.add_child(pivot)
		_box(pivot, Vector3(0.95, 0.025, 0.025), Vector3(0.475, 0, 0), Mat.pbr(Color(0.05, 0.05, 0.05), 0.5, 0.3))
		_box(pivot, Vector3(0.85, 0.04, 0.02), Vector3(0.52, 0.0, 0.015), Mat.rubber())
		wiper_pivots.append(pivot)

	cab_camera_anchor = Node3D.new()
	cab_camera_anchor.position = Vector3(0.6, 2.78, 3.95)
	tractor.add_child(cab_camera_anchor)


func _build_trailer() -> void:
	trailer = VehicleBody3D.new()
	trailer.name = "Remolque"
	trailer.mass = TRAILER_MASS
	trailer.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	trailer.center_of_mass = Vector3(0, 1.6, -6.0)
	trailer.can_sleep = false
	trailer.angular_damp = 0.4
	add_child(trailer)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(2.55, 2.85, 13.6)
	cs.shape = bs
	cs.position = Vector3(0, 2.65, -5.6)
	trailer.add_child(cs)

	trailer_box_mat = StandardMaterial3D.new()
	trailer_box_mat.albedo_color = Color(0.86, 0.86, 0.88)
	trailer_box_mat.roughness = 0.55
	trailer_box_mat.metallic = 0.15
	var dark := Mat.pbr(Color(0.1, 0.1, 0.11), 0.6, 0.3)
	var alu := Mat.pbr(Color(0.75, 0.76, 0.78), 0.35, 0.8)
	var t_tail := tail_mat
	var t_brake := brake_mat
	var vis := Node3D.new()
	vis.name = "CarroceriaRemolque"
	trailer.add_child(vis)
	_box(vis, Vector3(2.55, 2.85, 13.6), Vector3(0, 2.65, -5.6), trailer_box_mat)
	_box(vis, Vector3(2.58, 0.12, 13.64), Vector3(0, 4.12, -5.6), alu)                   # techo
	_box(vis, Vector3(2.58, 0.18, 13.64), Vector3(0, 1.23, -5.6), alu)                   # larguero inferior
	for i in 8:
		for s: float in [-1.0, 1.0]:
			_box(vis, Vector3(0.03, 2.85, 0.07), Vector3(1.29 * s, 2.65, 1.0 - i * 1.94), alu)   # postes laterales
	_box(vis, Vector3(2.4, 2.7, 0.04), Vector3(0, 2.65, -12.42), Mat.pbr(Color(0.8, 0.8, 0.82), 0.4, 0.6))  # puertas
	_box(vis, Vector3(0.05, 2.6, 0.03), Vector3(0, 2.65, -12.45), alu)
	for x in [-0.45, 0.45]:
		_box(vis, Vector3(0.18, 0.4, 12.8), Vector3(x, 0.95, -5.8), dark)               # chasis
	_box(vis, Vector3(2.3, 0.12, 0.12), Vector3(0, 0.7, -12.3), Mat.pbr(Color(0.75, 0.2, 0.1), 0.5))  # paragolpes
	for s: float in [-1.0, 1.0]:
		_box(vis, Vector3(0.06, 0.06, 5.0), Vector3(1.2 * s, 0.75, -3.8), alu)          # protección lateral
		_box(vis, Vector3(0.06, 0.06, 5.0), Vector3(1.2 * s, 1.0, -3.8), alu)
		_box(vis, Vector3(0.1, 0.9, 0.1), Vector3(0.8 * s, 0.55, -1.7), dark)           # patas de apoyo
		_box(vis, Vector3(0.25, 0.05, 0.25), Vector3(0.8 * s, 0.12, -1.7), dark)
		_box(vis, Vector3(0.32, 0.18, 0.05), Vector3(0.85 * s, 1.0, -12.43), t_tail)
		_box(vis, Vector3(0.2, 0.18, 0.05), Vector3(1.1 * s, 1.0, -12.43), t_brake)
		_box(vis, Vector3(0.12, 0.12, 0.05), Vector3(0.55 * s, 1.0, -12.43), ind_mats["L" if s > 0 else "R"])
		_box(vis, Vector3(0.04, 0.5, 0.45), Vector3(1.15 * s, 0.75, -10.8), Mat.rubber())
		_box(vis, Vector3(0.3, 0.06, 3.9), Vector3(1.15 * s, 1.45, -8.7), dark)          # guardabarros
		for z in [-1.0, -6.0, -11.0]:
			_box(vis, Vector3(0.03, 0.08, 0.08), Vector3(1.3 * s, 1.3, z), Mat.emissive(Color(1.0, 0.55, 0.1), 0.6))  # gálibos
		var lbl := Label3D.new()
		lbl.text = "TRANSPORTES RUTA"
		lbl.font_size = 120
		lbl.pixel_size = 0.0065
		lbl.modulate = Color(0.12, 0.2, 0.42)
		lbl.outline_size = 0
		lbl.double_sided = false
		lbl.position = Vector3(1.29 * s, 3.0, -5.6)
		lbl.rotation = Vector3(0, PI / 2.0 * s, 0)
		vis.add_child(lbl)
		var lbl2 := Label3D.new()
		lbl2.text = "Logística nacional · 24 h"
		lbl2.font_size = 64
		lbl2.pixel_size = 0.006
		lbl2.modulate = Color(0.4, 0.42, 0.45)
		lbl2.double_sided = false
		lbl2.position = Vector3(1.29 * s, 2.2, -5.6)
		lbl2.rotation = Vector3(0, PI / 2.0 * s, 0)
		vis.add_child(lbl2)
	var plate := Label3D.new()
	plate.text = "RDC 2026"
	plate.font_size = 48
	plate.pixel_size = 0.004
	plate.modulate = Color(0.05, 0.05, 0.05)
	plate.position = Vector3(0, 0.95, -12.48)
	plate.rotation = Vector3(0, PI, 0)
	vis.add_child(plate)
	_box(vis, Vector3(0.55, 0.14, 0.02), Vector3(0, 0.95, -12.46), Mat.pbr(Color(0.95, 0.95, 0.9), 0.5))

	for s: float in [-1.0, 1.0]:
		for z in [-7.4, -8.7, -10.0]:
			trailer_wheels.append(_add_wheel(trailer, Vector3(0.95 * s, 0.8, z), false, false, true))


func _build_joint() -> void:
	joint = Generic6DOFJoint3D.new()
	joint.name = "QuintaRueda"
	add_child(joint)
	joint.global_transform = Transform3D(tractor.global_basis, kingpin_global())
	joint.node_a = joint.get_path_to(tractor)
	joint.node_b = joint.get_path_to(trailer)
	joint.exclude_nodes_from_collision = true
	for axis in ["x", "y", "z"]:
		joint.call("set_flag_" + axis, Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
		joint.call("set_param_" + axis, Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
		joint.call("set_param_" + axis, Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
		joint.call("set_flag_" + axis, Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	# Cabeceo (X) y balanceo (Z) limitados; giro (Y) amplio hasta la tijera
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(-12))
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(12))
	joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(-80))
	joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(80))
	joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(-6))
	joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(6))
