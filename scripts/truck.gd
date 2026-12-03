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
var rpm := 0.0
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
var engine_state := "off"         # "off", "starting", "on", "stopping"
var _engine_timer := 0.0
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
	start_engine()


# ======================================================================= Motor (arranque y parada)
const START_TIME := 1.25          # el motor de arranque gira y prende
const STOP_TIME := 1.4


func start_engine() -> void:
	if engine_state == "off" or engine_state == "stopping":
		engine_state = "starting"
		_engine_timer = START_TIME


func stop_engine() -> void:
	if engine_state == "on" or engine_state == "starting":
		engine_state = "stopping"
		_engine_timer = STOP_TIME


func toggle_engine() -> void:
	if engine_state == "on" or engine_state == "starting":
		stop_engine()
	else:
		start_engine()


func is_running() -> bool:
	return engine_state == "on"


## 0 con el motor parado, 1 en marcha (para el sonido y la vibración).
func engine_running_amount() -> float:
	return clampf(rpm / 300.0, 0.0, 1.0) if engine_state != "on" else 1.0


## 0..1 cuánto está reteniendo el motor (sin gas, con marcha metida y rodando).
func engine_braking_amount() -> float:
	if engine_state != "on" or gear_mode != "D" or throttle > 0.05 or shift_timer > 0.0:
		return 0.0
	return clampf((absf(speed) - 1.0) / 6.0, 0.0, 1.0) * clampf((rpm - 800.0) / 600.0, 0.0, 1.0)


func _update_engine_state(delta: float) -> float:
	# Devuelve las rpm que marca el motor cuando no está en marcha normal (o -1)
	match engine_state:
		"starting":
			_engine_timer -= delta
			var k := 1.0 - _engine_timer / START_TIME
			if _engine_timer <= 0.0:
				engine_state = "on"
				return -1.0
			# motor de arranque (~180 rpm) y luego sube por encima del ralentí y se asienta
			if k < 0.35:
				return 180.0
			return lerpf(180.0, IDLE_RPM * 1.25, smoothstep(0.35, 0.8, k)) - IDLE_RPM * 0.25 * smoothstep(0.8, 1.0, k)
		"stopping":
			_engine_timer -= delta
			if _engine_timer <= 0.0:
				engine_state = "off"
				return 0.0
			return IDLE_RPM * pow(_engine_timer / STOP_TIME, 1.5)
		"off":
			return 0.0
	return -1.0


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
	if engine_state == "off" and throttle > 0.5:
		start_engine()             # pisar el gas con el motor parado lo arranca
	var forced_rpm := _update_engine_state(delta)
	var target_rpm: float
	if forced_rpm >= 0.0:
		target_rpm = forced_rpm
	elif gear_mode == "N" or shift_timer > 0.0:
		target_rpm = IDLE_RPM + accel * 1500.0 if gear_mode == "N" else maxf(IDLE_RPM, coupled * 0.8)
	else:
		target_rpm = maxf(coupled, IDLE_RPM + accel * 450.0 * (1.0 - clampf(coupled / 1000.0, 0.0, 1.0)))
	rpm = move_toward(rpm, minf(target_rpm, MAX_RPM), 4000.0 * delta)
	if forced_rpm >= 0.0:
		accel = 0.0                # sin motor no hay tracción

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
	if gear_mode == "D" and accel < 0.05 and shift_timer <= 0.0 and speed > 1.0 and engine_state == "on":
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


## Caja con aristas achaflanadas (más realista que una caja simple). taper_x/taper_z estrechan
## la parte de arriba y shift_z la inclina hacia atrás (para el techo y el parabrisas).
func chamfer_box(size: Vector3, r: float, taper_x := 1.0, shift_z := 0.0) -> ArrayMesh:
	var h := size * 0.5
	r = minf(r, minf(h.x, minf(h.y, h.z)) * 0.95)
	var pts := []
	pts.resize(24)
	# 24 puntos: cada esquina se convierte en 3 vértices
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var i0 := _corner(sx, sy, sz, 0)
				pts[i0] = Vector3(sx * h.x, sy * (h.y - r), sz * (h.z - r))
				pts[i0 + 1] = Vector3(sx * (h.x - r), sy * h.y, sz * (h.z - r))
				pts[i0 + 2] = Vector3(sx * (h.x - r), sy * (h.y - r), sz * h.z)
	# Deformación: techo más estrecho e inclinado hacia atrás
	for i in pts.size():
		var v: Vector3 = pts[i]
		var t := (v.y / h.y + 1.0) * 0.5          # 0 abajo, 1 arriba
		pts[i] = Vector3(v.x * lerpf(1.0, taper_x, t), v.y, v.z + shift_z * t)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector3(0, 0, shift_z * 0.5)
	var tri := func(ia: int, ib: int, ic: int) -> void:
		var a: Vector3 = pts[ia]
		var b: Vector3 = pts[ib]
		var c: Vector3 = pts[ic]
		var n := (b - a).cross(c - a)
		if n.length_squared() < 1e-12:
			return
		if n.dot((a + b + c) / 3.0 - center) > 0.0:
			var tmp := b
			b = c
			c = tmp
			n = -n
		n = -n.normalized()
		for v in [a, b, c]:
			st.set_normal(n)
			st.add_vertex(v)
	var quad := func(a: int, b: int, c: int, d: int) -> void:
		tri.call(a, b, c)
		tri.call(a, c, d)
	var S := [-1.0, 1.0]
	# Caras principales
	for s in S:
		quad.call(_corner(s, -1, -1, 0), _corner(s, 1, -1, 0), _corner(s, 1, 1, 0), _corner(s, -1, 1, 0))
		quad.call(_corner(-1, s, -1, 1), _corner(1, s, -1, 1), _corner(1, s, 1, 1), _corner(-1, s, 1, 1))
		quad.call(_corner(-1, -1, s, 2), _corner(1, -1, s, 2), _corner(1, 1, s, 2), _corner(-1, 1, s, 2))
	# Chaflanes de las 12 aristas
	for a in S:
		for b in S:
			# arista a lo largo de Z (x=a, y=b)
			quad.call(_corner(a, b, -1, 0), _corner(a, b, 1, 0), _corner(a, b, 1, 1), _corner(a, b, -1, 1))
			# a lo largo de X (y=a, z=b)
			quad.call(_corner(-1, a, b, 1), _corner(1, a, b, 1), _corner(1, a, b, 2), _corner(-1, a, b, 2))
			# a lo largo de Y (x=a, z=b)
			quad.call(_corner(a, -1, b, 0), _corner(a, 1, b, 0), _corner(a, 1, b, 2), _corner(a, -1, b, 2))
	# Esquinas
	for sx in S:
		for sy in S:
			for sz in S:
				var i0 := _corner(sx, sy, sz, 0)
				tri.call(i0, i0 + 1, i0 + 2)
	return st.commit()


static func _corner(sx: float, sy: float, sz: float, k: int) -> int:
	return ((4 if sx > 0.0 else 0) + (2 if sy > 0.0 else 0) + (1 if sz > 0.0 else 0)) * 3 + k


func _rbox(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, r := 0.06, rot := Vector3.ZERO, taper_x := 1.0, shift_z := 0.0) -> MeshInstance3D:
	return _part(parent, chamfer_box(size, r, taper_x, shift_z), pos, mat, rot)


func _wheel_mesh(dual: bool) -> Node3D:
	var n := Node3D.new()
	var tire := Mat.rubber()
	var rim := Mat.pbr(Color(0.74, 0.75, 0.77), 0.32, 0.85)
	var hub := Mat.pbr(Color(0.18, 0.18, 0.2), 0.5, 0.6)
	var hole_mat := Mat.pbr(Color(0.05, 0.05, 0.05), 0.8)
	var widths := [0.0]
	if dual:
		widths = [-0.17, 0.17]
	for o in widths:
		_cyl(n, WHEEL_R, 0.32, Vector3(o, 0, 0), tire, Vector3(0, 0, PI / 2.0), 24)
		var tor := TorusMesh.new()
		tor.inner_radius = WHEEL_R - 0.1
		tor.outer_radius = WHEEL_R + 0.005
		tor.rings = 24
		tor.ring_segments = 6
		_part(n, tor, Vector3(o, 0, 0), Mat.pbr(Color(0.09, 0.09, 0.09), 0.85), Vector3(0, 0, PI / 2.0))
	var face := 0.18 if not dual else 0.35
	_cyl(n, WHEEL_R * 0.64, face * 2.0, Vector3.ZERO, rim, Vector3(0, 0, PI / 2.0), 24)
	# Llanta de acero con agujeros redondos (como las del Scania de la foto)
	for i in 10:
		var a := i * TAU / 10.0
		for s: float in [-1.0, 1.0]:
			_cyl(n, 0.045, 0.012, Vector3(s * (face + 0.002), cos(a) * 0.25, sin(a) * 0.25), hole_mat, Vector3(0, 0, PI / 2.0), 8)
	_cyl(n, 0.15, face * 2.0 + 0.06, Vector3.ZERO, hub, Vector3(0, 0, PI / 2.0), 12)
	# 10 tuercas para que se note el giro
	for i in 10:
		var a := i * TAU / 10.0 + 0.3
		_box(n, Vector3(face * 2.0 + 0.1, 0.035, 0.035), Vector3(0, cos(a) * 0.12, sin(a) * 0.12), Mat.chrome())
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


## Texto de la marca en la rejilla y en el volante (cámbialo si publicas el juego en una tienda).
const BRAND := "SCANIA"
const MODEL_BADGE := "770 S"
const PAINT := Color(0.28, 0.69, 0.9)          # azul de la foto de referencia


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
	for s in [[Vector3(1.9, 0.55, 7.0), Vector3(0, 1.15, 1.4)], [Vector3(2.5, 2.6, 2.2), Vector3(0, 2.45, 4.05)]]:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = s[0]
		cs.shape = bs
		cs.position = s[1]
		tractor.add_child(cs)

	var paint := StandardMaterial3D.new()
	paint.albedo_color = PAINT
	paint.metallic = 0.45
	paint.roughness = 0.3
	paint.clearcoat_enabled = true
	paint.clearcoat = 0.9
	paint.clearcoat_roughness = 0.15
	var black := Mat.pbr(Color(0.035, 0.035, 0.04), 0.55, 0.2)          # paragolpes y bajos negros
	var grille_grey := Mat.pbr(Color(0.2, 0.21, 0.23), 0.4, 0.6)        # gris oscuro metalizado
	var silver := Mat.pbr(Color(0.62, 0.64, 0.67), 0.25, 0.9)           # lamas de la rejilla
	var mesh_mat := Mat.pbr(Color(0.02, 0.02, 0.025), 0.7)
	var chrome := Mat.chrome()
	var plastic := Mat.pbr(Color(0.08, 0.08, 0.09), 0.7)
	head_mat = Mat.emissive(Color(1.0, 0.97, 0.9), 0.15).duplicate()
	tail_mat = Mat.emissive(Color(0.9, 0.05, 0.03), 0.0).duplicate()
	brake_mat = Mat.emissive(Color(1.0, 0.05, 0.03), 0.0).duplicate()
	ind_mats["L"] = Mat.emissive(Color(1.0, 0.55, 0.05), 0.0).duplicate()
	ind_mats["R"] = Mat.emissive(Color(1.0, 0.55, 0.05), 0.0).duplicate()
	var drl := Mat.emissive(Color(0.92, 0.96, 1.0), 2.2)
	var lens := Mat.pbr(Color(0.75, 0.78, 0.82), 0.05, 0.9)

	var body := Node3D.new()
	body.name = "Carroceria"
	tractor.add_child(body)
	# Partes de la cabina que se ocultan en la vista interior (para ver el salpicadero)
	var shell := Node3D.new()
	shell.name = "CabinaExterior"
	body.add_child(shell)
	exterior_only.append(shell)

	# --- Bastidor y quinta rueda
	for x in [-0.45, 0.45]:
		_box(body, Vector3(0.16, 0.32, 7.3), Vector3(x, 0.95, 1.35), black)
	_box(body, Vector3(1.9, 0.12, 1.7), Vector3(0, 1.17, 0.3), Mat.pbr(Color(0.05, 0.05, 0.05), 0.4, 0.6))
	_cyl(body, 0.6, 0.08, Vector3(0, 1.24, 0.3), Mat.pbr(Color(0.1, 0.1, 0.1), 0.3, 0.8))

	# --- Cabina S (techo alto y suelo plano)
	_rbox(shell, Vector3(2.5, 2.1, 2.12), Vector3(0, 2.33, 4.04), paint, 0.1)                 # cuerpo
	_rbox(shell, Vector3(2.46, 0.62, 2.05), Vector3(0, 3.62, 3.98), paint, 0.2, Vector3.ZERO, 0.97, -0.08)   # techo alto
	_rbox(shell, Vector3(2.3, 0.2, 1.9), Vector3(0, 3.98, 3.92), paint, 0.09, Vector3.ZERO, 0.95)            # remate del techo
	# Marco negro del parabrisas y panel gris en V debajo
	var win_ext := StandardMaterial3D.new()          # cristal visto desde fuera: oscuro y con reflejos
	win_ext.albedo_color = Color(0.025, 0.035, 0.045, 0.9)
	win_ext.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	win_ext.metallic = 0.5
	win_ext.roughness = 0.04
	_box(shell, Vector3(2.32, 1.07, 0.01), Vector3(0, 2.68, 5.125), win_ext)
	_rbox(shell, Vector3(2.44, 0.08, 0.05), Vector3(0, 3.24, 5.11), plastic, 0.02)
	_rbox(shell, Vector3(2.44, 0.07, 0.05), Vector3(0, 2.13, 5.11), plastic, 0.02)
	for s2: float in [-1.0, 1.0]:
		_rbox(shell, Vector3(0.07, 1.16, 0.05), Vector3(1.18 * s2, 2.68, 5.11), plastic, 0.02)
	_rbox(body, Vector3(2.0, 0.24, 0.08), Vector3(0, 2.02, 5.13), grille_grey, 0.03)
	for s: float in [-1.0, 1.0]:
		_rbox(body, Vector3(0.62, 0.24, 0.08), Vector3(0.82 * s, 1.88, 5.13), grille_grey, 0.03, Vector3(0, 0, 0.35 * s))
	var brand := Label3D.new()
	brand.text = BRAND
	brand.font_size = 64
	brand.pixel_size = 0.0042
	brand.outline_size = 0
	brand.modulate = Color(0.93, 0.94, 0.96)
	brand.position = Vector3(0, 2.02, 5.178)
	brand.double_sided = false
	body.add_child(brand)
	# Rejilla: fondo negro de malla y lamas plateadas horizontales
	_rbox(body, Vector3(1.72, 0.82, 0.06), Vector3(0, 1.46, 5.13), mesh_mat, 0.03)
	for i in 4:
		var y := 1.18 + i * 0.2
		var w := 1.74 - i * 0.03
		_rbox(body, Vector3(w, 0.07, 0.07), Vector3(0, y, 5.17), silver, 0.025)
		_rbox(body, Vector3(w - 0.1, 0.11, 0.02), Vector3(0, y + 0.1, 5.15), grille_grey, 0.01)
	_cyl(body, 0.055, 0.025, Vector3(0.48, 1.86, 5.18), chrome, Vector3(PI / 2.0, 0, 0), 16)   # escudo redondo
	var badge := Label3D.new()
	badge.text = MODEL_BADGE
	badge.font_size = 40
	badge.pixel_size = 0.0022
	badge.modulate = Color(0.85, 0.86, 0.88)
	badge.position = Vector3(0.52, 1.05, 5.215)
	badge.double_sided = false
	body.add_child(badge)
	# Laterales del frontal (pintados) junto a la rejilla
	for s: float in [-1.0, 1.0]:
		_rbox(body, Vector3(0.36, 0.95, 0.12), Vector3(1.05 * s, 1.55, 5.1), paint, 0.05)
	# --- Paragolpes negro con faros LED en las esquinas
	_rbox(body, Vector3(2.52, 0.55, 0.42), Vector3(0, 0.93, 5.08), black, 0.08)
	_rbox(body, Vector3(1.3, 0.16, 0.04), Vector3(0, 0.82, 5.295), mesh_mat, 0.02)              # toma de aire baja
	_rbox(body, Vector3(2.3, 0.08, 0.3), Vector3(0, 0.62, 5.12), plastic, 0.03)                  # labio inferior
	for s: float in [-1.0, 1.0]:
		var hx := 0.88 * s
		_rbox(body, Vector3(0.56, 0.22, 0.06), Vector3(hx, 1.08, 5.28), plastic, 0.03)          # carcasa del faro
		_rbox(body, Vector3(0.34, 0.12, 0.03), Vector3(hx + 0.06 * s, 1.09, 5.31), head_mat, 0.02)   # luz de cruce
		_cyl(body, 0.055, 0.03, Vector3(hx - 0.17 * s, 1.09, 5.31), lens, Vector3(PI / 2.0, 0, 0), 14)   # proyector
		_box(body, Vector3(0.5, 0.025, 0.02), Vector3(hx, 1.2, 5.31), drl)                      # luz diurna en L
		_box(body, Vector3(0.025, 0.14, 0.02), Vector3(hx + 0.24 * s, 1.13, 5.31), drl)
		_box(body, Vector3(0.1, 0.07, 0.03), Vector3(hx + 0.2 * s, 1.0, 5.31), ind_mats["L" if s > 0 else "R"])
		_rbox(body, Vector3(0.2, 0.09, 0.04), Vector3(0.75 * s, 0.8, 5.3), plastic, 0.02)       # antiniebla
		_box(body, Vector3(0.14, 0.05, 0.02), Vector3(0.75 * s, 0.8, 5.32), Mat.emissive(Color(1, 1, 0.92), 0.4))
		_box(body, Vector3(0.3, 0.05, 0.25), Vector3(1.0 * s, 0.58, 4.95), black)              # escalón del paragolpes

	# --- Laterales: puerta, ventanilla, deflectores y escalones
	for s: float in [-1.0, 1.0]:
		var sx := 1.255 * s
		_box(shell, Vector3(0.02, 0.72, 0.92), Vector3(sx + 0.005 * s, 2.78, 4.45), win_ext)               # ventanilla
		_box(shell, Vector3(0.015, 0.05, 1.3), Vector3(sx + 0.01 * s, 1.42, 4.3), plastic)                 # junta de la puerta
		_box(shell, Vector3(0.015, 1.7, 0.03), Vector3(sx + 0.01 * s, 2.25, 3.65), plastic)
		_box(shell, Vector3(0.04, 0.05, 0.18), Vector3(sx + 0.025 * s, 2.15, 3.82), plastic)               # tirador
		_box(shell, Vector3(0.015, 0.06, 0.35), Vector3(sx + 0.01 * s, 2.62, 3.32), plastic)               # rejilla lateral
		_box(shell, Vector3(0.05, 0.45, 0.32), Vector3(sx + 0.01 * s, 1.95, 3.25), paint)                   # escalón superior pintado
		_rbox(body, Vector3(0.1, 2.45, 0.42), Vector3(1.27 * s, 2.65, 3.08), paint, 0.04)                  # deflector trasero de la cabina
		_box(shell, Vector3(0.06, 1.2, 0.08), Vector3(1.24 * s, 2.7, 5.06), paint)                         # pilares A
		_rbox(body, Vector3(0.12, 0.04, 0.26), Vector3(1.24 * s, 0.98, 3.25), silver, 0.01)                # escalones
		_rbox(body, Vector3(0.12, 0.04, 0.26), Vector3(1.24 * s, 0.66, 3.25), silver, 0.01)
		_rbox(body, Vector3(0.5, 0.22, 1.25), Vector3(1.02 * s, 1.5, 3.9), black, 0.08)                     # aleta delantera
		# Faldón lateral negro entre los ejes (tapa el depósito)
		_rbox(body, Vector3(0.08, 0.62, 1.65), Vector3(1.2 * s, 0.98, 2.15), black, 0.03)
		_box(body, Vector3(0.09, 0.03, 1.6), Vector3(1.21 * s, 1.18, 2.15), grille_grey)
		# Guardabarros traseros y faldillas
		_rbox(body, Vector3(0.62, 0.08, 1.95), Vector3(0.95 * s, 1.48, 0.0), black, 0.03)
		_box(body, Vector3(0.04, 0.5, 0.5), Vector3(1.15 * s, 0.75, -0.95), Mat.rubber())
		_box(body, Vector3(0.3, 0.12, 0.08), Vector3(0.6 * s, 0.98, -1.25), tail_mat)
		_box(body, Vector3(0.2, 0.12, 0.08), Vector3(0.9 * s, 0.98, -1.25), brake_mat)
		_box(body, Vector3(0.14, 0.04, 0.04), Vector3(1.25 * s, 1.25, 3.35), ind_mats["L" if s > 0 else "R"])   # intermitente lateral
		# Luces de techo en las esquinas (como en la foto)
		_rbox(body, Vector3(0.3, 0.1, 0.08), Vector3(0.95 * s, 3.88, 4.98), plastic, 0.03)
		_box(body, Vector3(0.24, 0.05, 0.02), Vector3(0.95 * s, 3.88, 5.025), drl)
	# Depósito de combustible (asoma por detrás del faldón) y escape horizontal (sin chimeneas)
	_cyl(body, 0.3, 1.3, Vector3(0.95, 0.95, 2.15), Mat.pbr(Color(0.55, 0.57, 0.6), 0.35, 0.8), Vector3(PI / 2.0, 0, 0), 16)
	_rbox(body, Vector3(0.7, 0.5, 0.6), Vector3(-0.85, 0.95, 2.4), grille_grey, 0.08)            # silenciador
	_cyl(body, 0.06, 0.25, Vector3(-1.08, 0.62, 2.15), Mat.pbr(Color(0.25, 0.25, 0.25), 0.6, 0.7), Vector3.ZERO, 10)
	_box(body, Vector3(1.9, 0.05, 0.12), Vector3(0, 0.98, -1.28), black)                      # travesaño trasero
	_cyl(body, 0.05, 0.4, Vector3(0.45, 4.07, 3.6), chrome, Vector3(PI / 2.0, 0, 0))          # bocinas de aire en el techo
	_cyl(body, 0.05, 0.4, Vector3(-0.45, 4.07, 3.6), chrome, Vector3(PI / 2.0, 0, 0))

	# Luces delanteras reales
	for s: float in [-1.0, 1.0]:
		var sl := SpotLight3D.new()
		sl.position = Vector3(0.88 * s, 1.09, 5.4)
		sl.rotation = Vector3(deg_to_rad(-4), PI, 0)   # el foco mira a -Z; lo giramos hacia +Z
		sl.spot_range = 70.0
		sl.spot_angle = 32.0
		sl.light_energy = 6.0
		sl.light_color = Color(1.0, 0.97, 0.92)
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
	var frame := Mat.pbr(Color(0.05, 0.05, 0.055), 0.45, 0.3)
	var housing := StandardMaterial3D.new()
	housing.albedo_color = PAINT
	housing.metallic = 0.45
	housing.roughness = 0.3
	for s: float in [1.0, -1.0]:
		var arm_pos := Vector3(1.6 * s, 2.72, 4.95)
		# Brazo curvo desde el pilar
		_rbox(body, Vector3(0.42, 0.06, 0.06), Vector3(1.42 * s, 3.22, 4.98), frame, 0.02)
		_rbox(body, Vector3(0.06, 0.5, 0.06), Vector3(1.6 * s, 3.0, 4.98), frame, 0.02)
		# Carcasas aerodinámicas (principal y gran angular), del color de la cabina por fuera
		_rbox(body, Vector3(0.3, 0.68, 0.13), arm_pos + Vector3(0, 0, 0.03), housing, 0.05)
		_rbox(body, Vector3(0.3, 0.36, 0.13), arm_pos + Vector3(0, -0.56, 0.03), frame, 0.05)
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
		q.size = Vector2(0.25, 0.6)
		# El cristal mira hacia atrás (al conductor)
		_part(body, q, arm_pos + Vector3(0, 0, -0.04), mm, Vector3(0, PI, 0))
		var q2 := QuadMesh.new()
		q2.size = Vector2(0.25, 0.3)
		_part(body, q2, arm_pos + Vector3(0, -0.56, -0.04), mm, Vector3(0, PI, 0))
	# Espejo de bordillo delantero (sobre el parabrisas, lado del acompañante)
	_rbox(body, Vector3(0.36, 0.06, 0.06), Vector3(-0.95, 3.35, 5.2), frame, 0.02)
	_rbox(body, Vector3(0.26, 0.2, 0.08), Vector3(-0.8, 3.24, 5.32), frame, 0.04, Vector3(deg_to_rad(-25), 0, 0))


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


## Imagen de la pantalla central (mapa de navegación como en la foto del salpicadero).
static func _nav_screen_texture() -> ImageTexture:
	var w := 192
	var h := 112
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	img.fill(Color(0.06, 0.1, 0.2))
	for y in h:
		for x in w:
			var c := Color(0.08, 0.16, 0.3).lerp(Color(0.12, 0.3, 0.45), float(y) / h)
			if x > 128:
				c = Color(0.05, 0.08, 0.16)          # columna de información
			img.set_pixel(x, y, c)
	# carreteras del mapa
	for i in 3:
		for x in 128:
			var y := int(h * (0.3 + i * 0.22) + sin(x * 0.05 + i) * 10.0)
			for d in 2:
				if y + d < h:
					img.set_pixel(x, y + d, Color(0.55, 0.75, 0.95))
	for y in range(20, h - 10):
		img.set_pixel(64 + int(sin(y * 0.06) * 6.0), y, Color(0.2, 0.85, 0.75))
		img.set_pixel(65 + int(sin(y * 0.06) * 6.0), y, Color(0.2, 0.85, 0.75))
	# tarjetas de información a la derecha
	for k in 3:
		for y in range(12 + k * 32, 36 + k * 32):
			for x in range(136, 186):
				img.set_pixel(x, y, Color(0.12, 0.22, 0.42) if k != 1 else Color(0.1, 0.55, 0.5))
	return ImageTexture.create_from_image(img)


func _build_interior() -> void:
	interior = Node3D.new()
	interior.name = "Interior"
	interior.visible = false
	tractor.add_child(interior)
	var dash_mat := Mat.pbr(Color(0.1, 0.1, 0.11), 0.75)
	var dash_top := Mat.pbr(Color(0.06, 0.06, 0.065), 0.85)
	var trim := Mat.pbr(Color(0.2, 0.2, 0.22), 0.65)
	var light_grey := Mat.pbr(Color(0.62, 0.62, 0.62), 0.85)          # revestimiento claro del techo y armarios
	var mid_grey := Mat.pbr(Color(0.42, 0.42, 0.43), 0.8)
	var leather := Mat.pbr(Color(0.045, 0.045, 0.05), 0.5)
	var stitch := Mat.pbr(Color(0.55, 0.08, 0.08), 0.6)               # costuras rojas del cuero
	var screen_black := Mat.pbr(Color(0.01, 0.012, 0.015), 0.1, 0.3)
	var chrome := Mat.chrome()

	# --- Salpicadero envolvente
	_rbox(interior, Vector3(2.4, 0.42, 0.6), Vector3(0, 2.0, 4.78), dash_mat, 0.08, Vector3(deg_to_rad(-10), 0, 0))
	_rbox(interior, Vector3(2.38, 0.08, 0.55), Vector3(0, 2.24, 4.82), dash_top, 0.03)
	_rbox(interior, Vector3(1.0, 0.36, 0.42), Vector3(0.55, 2.2, 4.6), dash_mat, 0.07, Vector3(deg_to_rad(-25), 0, 0))   # visera del cuadro
	# Gran bandeja sobre el salpicadero (en la foto)
	_rbox(interior, Vector3(0.9, 0.08, 0.45), Vector3(-0.15, 2.3, 4.85), dash_top, 0.04)
	# Consola central inclinada hacia el conductor con la pantalla táctil
	var center := Node3D.new()
	center.position = Vector3(-0.05, 2.14, 4.55)
	center.rotation = Vector3(deg_to_rad(-22), PI - deg_to_rad(14), 0)
	interior.add_child(center)
	_rbox(center, Vector3(0.62, 0.36, 0.1), Vector3.ZERO, dash_mat, 0.03)
	_box(center, Vector3(0.52, 0.29, 0.01), Vector3(0, 0.01, 0.052), screen_black)
	var nav := StandardMaterial3D.new()
	nav.albedo_texture = _nav_screen_texture()
	nav.emission_enabled = true
	nav.emission_texture = nav.albedo_texture
	nav.emission_energy_multiplier = 0.9
	nav.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var nq := QuadMesh.new()
	nq.size = Vector2(0.48, 0.27)
	_part(center, nq, Vector3(0, 0.01, 0.058), nav)
	_rbox(interior, Vector3(0.18, 0.2, 0.06), Vector3(0.2, 2.17, 4.6), dash_mat, 0.02, Vector3(deg_to_rad(-22), 0, 0))   # mando del freno de mano
	_cyl(interior, 0.03, 0.1, Vector3(0.2, 2.22, 4.55), chrome, Vector3(deg_to_rad(68), 0, 0), 10)
	# Parte baja de la consola con portavasos (suelo plano del S)
	_rbox(interior, Vector3(0.7, 0.55, 0.55), Vector3(-0.1, 1.58, 4.55), dash_mat, 0.08)
	for x in [-0.22, 0.0]:
		_cyl(interior, 0.05, 0.02, Vector3(x, 1.86, 4.45), screen_black, Vector3.ZERO, 14)
	# Rejillas de ventilación
	for x in [1.05, 0.12, -0.75, -1.05]:
		_rbox(interior, Vector3(0.16, 0.08, 0.03), Vector3(x, 2.14, 4.5), trim, 0.015)
	_box(interior, Vector3(2.45, 0.08, 1.95), Vector3(0, 3.62, 4.0), light_grey)                    # techo claro
	for s: float in [-1.0, 1.0]:
		_rbox(interior, Vector3(0.12, 1.15, 0.14), Vector3(1.17 * s, 2.72, 5.0), trim, 0.04, Vector3(deg_to_rad(-6), 0, 0))   # pilares A
		_rbox(interior, Vector3(0.08, 0.95, 1.6), Vector3(1.2 * s, 1.75, 4.15), dash_mat, 0.03)       # puertas
		_rbox(interior, Vector3(0.1, 0.06, 0.6), Vector3(1.14 * s, 2.18, 4.15), trim, 0.02)           # reposabrazos de la puerta
		_rbox(interior, Vector3(0.6, 0.04, 0.32), Vector3(0.6 * s, 3.5, 4.88), mid_grey, 0.015, Vector3(deg_to_rad(15), 0, 0))   # parasoles
	# Panel sobre el parabrisas y paneles laterales alrededor de las ventanillas (cierran la cabina por dentro)
	_box(interior, Vector3(2.44, 0.42, 0.06), Vector3(0, 3.42, 5.06), light_grey)
	var side_glass := Mat.glass()
	for s: float in [-1.0, 1.0]:
		var x := 1.21 * s
		_box(interior, Vector3(0.05, 1.42, 1.0), Vector3(x, 2.91, 3.49), light_grey)       # detrás de la ventanilla
		_box(interior, Vector3(0.05, 0.48, 1.1), Vector3(x, 3.38, 4.5), light_grey)        # encima de la ventanilla
		_box(interior, Vector3(0.05, 0.24, 1.1), Vector3(x, 2.31, 4.5), dash_mat)          # debajo de la ventanilla
		_box(interior, Vector3(0.05, 1.2, 0.12), Vector3(x, 2.8, 5.0), trim)               # junto al pilar
		_box(interior, Vector3(0.01, 0.72, 0.92), Vector3(1.235 * s, 2.78, 4.45), side_glass)   # cristal
	# Armarios superiores sobre el parabrisas
	_rbox(interior, Vector3(2.2, 0.32, 0.45), Vector3(0, 3.42, 4.72), light_grey, 0.05)
	# --- Zona trasera: pared clara, litera y armarios (como en la foto)
	_box(interior, Vector3(2.4, 2.3, 0.08), Vector3(0, 2.45, 3.0), light_grey)
	_rbox(interior, Vector3(2.3, 0.22, 0.72), Vector3(0, 1.72, 3.4), Mat.pbr(Color(0.25, 0.25, 0.26), 0.95), 0.06)   # litera
	_rbox(interior, Vector3(2.3, 0.5, 0.5), Vector3(0, 3.3, 3.3), light_grey, 0.05)                 # armarios de arriba
	for x in [-0.8, 0.0, 0.8]:
		_box(interior, Vector3(0.02, 0.4, 0.01), Vector3(x, 3.3, 3.56), mid_grey)
	_rbox(interior, Vector3(0.45, 0.4, 0.4), Vector3(-0.85, 1.45, 3.45), light_grey, 0.04)          # nevera bajo la litera
	# Cortinas oscuras en las ventanillas traseras
	for s: float in [-1.0, 1.0]:
		_rbox(interior, Vector3(0.04, 1.3, 0.3), Vector3(1.18 * s, 2.7, 3.2), dash_top, 0.02)

	# --- Asientos de cuero negro con costuras rojas (conductor y acompañante)
	for sx: float in [0.6, -0.6]:
		var seat := Node3D.new()
		seat.position = Vector3(sx, 1.42, 3.62)
		interior.add_child(seat)
		_rbox(seat, Vector3(0.55, 0.22, 0.4), Vector3(0, 0.0, 0.05), dash_mat, 0.04)        # base y suspensión
		_rbox(seat, Vector3(0.58, 0.14, 0.58), Vector3(0, 0.17, 0.05), leather, 0.06)       # cojín
		var back := Node3D.new()
		back.position = Vector3(0, 0.22, -0.22)
		back.rotation = Vector3(deg_to_rad(-12), 0, 0)
		seat.add_child(back)
		_rbox(back, Vector3(0.56, 0.85, 0.16), Vector3(0, 0.45, 0), leather, 0.07)
		_rbox(back, Vector3(0.36, 0.28, 0.14), Vector3(0, 1.0, -0.01), leather, 0.06)        # reposacabezas
		for i in 5:
			_box(back, Vector3(0.4, 0.008, 0.005), Vector3(0, 0.15 + i * 0.13, 0.082), stitch)
		_box(back, Vector3(0.005, 0.8, 0.005), Vector3(0.2, 0.45, 0.082), stitch)
		_box(back, Vector3(0.005, 0.8, 0.005), Vector3(-0.2, 0.45, 0.082), stitch)
		var arm := 0.31 if sx > 0 else -0.31
		_rbox(seat, Vector3(0.06, 0.06, 0.35), Vector3(-arm, 0.48, 0.0), leather, 0.02)     # reposabrazos

	# --- Cuadro de instrumentos digital
	var dial := Mat.pbr(Color(0.02, 0.025, 0.035), 0.2)
	var needle_mat := Mat.emissive(Color(1.0, 0.3, 0.15), 1.8)
	var tick_mat := Mat.emissive(Color(0.55, 0.8, 1.0), 1.2)
	var ring_mat := Mat.emissive(Color(0.15, 0.45, 0.85), 1.4)
	var gauge_root := Node3D.new()
	gauge_root.position = Vector3(0.58, 2.33, 4.53)
	gauge_root.rotation = Vector3(deg_to_rad(-24), PI, 0)
	interior.add_child(gauge_root)
	_box(gauge_root, Vector3(0.68, 0.24, 0.012), Vector3(0, 0, -0.004), dial)      # pantalla
	for gx in [-0.2, 0.2]:
		var tor := TorusMesh.new()
		tor.inner_radius = 0.088
		tor.outer_radius = 0.094
		tor.rings = 32
		tor.ring_segments = 4
		_part(gauge_root, tor, Vector3(gx, 0, 0.004), ring_mat, Vector3(PI / 2.0, 0, 0))
		for i in 11:
			var a := lerpf(-2.3, 2.3, i / 10.0)
			_box(gauge_root, Vector3(0.006, 0.018, 0.004), Vector3(gx + sin(a) * 0.075, cos(a) * 0.075, 0.006), tick_mat, Vector3(0, 0, -a))
		var needle := Node3D.new()
		needle.position = Vector3(gx, 0, 0.009)
		gauge_root.add_child(needle)
		_box(needle, Vector3(0.006, 0.07, 0.003), Vector3(0, 0.032, 0), needle_mat)
		if gx < 0:
			speed_needle = needle
		else:
			rpm_needle = needle
	dash_label = Label3D.new()
	dash_label.font_size = 26
	dash_label.pixel_size = 0.0011
	dash_label.modulate = Color(0.6, 0.9, 1.0)
	dash_label.position = Vector3(0, 0.0, 0.008)
	dash_label.double_sided = false
	dash_label.no_depth_test = false
	gauge_root.add_child(dash_label)

	# --- Volante (dos radios abajo, botones en los radios y escudo cromado)
	var tilt := Node3D.new()
	tilt.position = Vector3(0.6, 2.33, 4.3)
	tilt.rotation = Vector3(deg_to_rad(-62), 0, 0)
	interior.add_child(tilt)
	_cyl(tilt, 0.045, 0.5, Vector3(0, -0.25, 0), dash_mat)                                  # columna
	_rbox(tilt, Vector3(0.16, 0.12, 0.1), Vector3(0, -0.08, 0.0), dash_mat, 0.03)          # cubierta y palancas
	_cyl(tilt, 0.012, 0.18, Vector3(0.12, -0.08, 0.0), trim, Vector3(0, 0, PI / 2.0), 8)
	_cyl(tilt, 0.012, 0.18, Vector3(-0.12, -0.08, 0.0), trim, Vector3(0, 0, PI / 2.0), 8)
	steering_spin = Node3D.new()
	tilt.add_child(steering_spin)
	var wheel := TorusMesh.new()
	wheel.inner_radius = 0.2
	wheel.outer_radius = 0.24
	wheel.rings = 36
	wheel.ring_segments = 10
	var wheel_leather := Mat.pbr(Color(0.05, 0.05, 0.055), 0.6)
	_part(steering_spin, wheel, Vector3.ZERO, wheel_leather)
	_rbox(steering_spin, Vector3(0.2, 0.06, 0.15), Vector3(0, 0.02, 0.0), wheel_leather, 0.03)      # centro
	for s: float in [-1.0, 1.0]:
		_rbox(steering_spin, Vector3(0.13, 0.035, 0.06), Vector3(0.14 * s, 0.0, 0.03), wheel_leather, 0.015)   # radios
		_rbox(steering_spin, Vector3(0.06, 0.012, 0.05), Vector3(0.12 * s, 0.022, 0.03), trim, 0.005)          # botones
	_rbox(steering_spin, Vector3(0.05, 0.035, 0.14), Vector3(0, 0.0, 0.14), wheel_leather, 0.015)              # radio inferior
	_cyl(steering_spin, 0.035, 0.012, Vector3(0, 0.055, 0.0), chrome, Vector3.ZERO, 16)
	var logo := Label3D.new()
	logo.text = "V8"
	logo.font_size = 24
	logo.pixel_size = 0.0012
	logo.position = Vector3(0, 0.063, 0)
	logo.rotation = Vector3(-PI / 2.0, PI, 0)
	logo.modulate = Color(0.12, 0.12, 0.14)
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
		var arm_m := CapsuleMesh.new()
		arm_m.radius = 0.05
		arm_m.height = 0.42
		_part(hand, arm_m, Vector3(0, 0.17, -0.1), skin, Vector3(deg_to_rad(-50), 0, 0))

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
