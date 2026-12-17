## Custom vehicle physics of the tractor unit: 6x4 (Mercedes, default) or 4x2 (Scania models).
## A RigidBody3D with ray-cast wheels (six: front axle + driven rear tandem; or four) at the
## positions given by VehicleConfig (Geometry). The 3D model under the child "Visual" is fitted to
## those wheels by MercedesModel / TruckModel; this script moves its wheel nodes.
## Truck frame: +Z forward, +X left, +Y up. Origin at ground level under the model's origin.
class_name TruckVehicle
extends RigidBody3D

const GROUND_MASK := 1 ## wheels only see collision layer 1 (drivable ground)
const MAX_VISUAL_STEER_GAIN := 2.5
const TIPPED_NORMAL_MIN := 0.34 ## cos 70°: ground steeper than this to the wheel axis gives no tyre contact
const TIPPED_NORMAL_FULL := 0.57 ## cos 55°: full tyre load from here on
const MAX_DAMPER_SPEED := 4.0 ## m/s; real dampers on hard hits stay below this
const MAX_LOAD_FACTOR := 10.0
const BUMP_STOP_RETURN := 0.25 ## share of the bump-stop force while it extends again ## a tyre never carries more than 10 × its static load (hard landings) ## hard cap of the display-only front-wheel steering exaggeration

@export var config: VehicleConfig

# --- driver inputs (written by the input layer)
var steer_input := 0.0 ## -1..1, + = left
var throttle_input := 0.0 ## 0..1
var brake_input := 0.0 ## 0..1
var handbrake := true ## parking brake (rear axle)

# --- state
var steer_angle := 0.0 ## centre road-wheel angle (rad), + = left
var _steer_limit := PI ## speed limit on the steering angle as last applied (rad), see _update_steering
var brake_pressure := 0.0 ## 0..1, follows brake_input with the air-brake lag
var _brake_load := PackedFloat32Array() ## per wheel: the load its brake valve follows (N, smoothed)
var asr_active := false ## anti-slip regulation is cutting engine torque
var drivetrain: TruckDrivetrain
var wheelbase := 3.642 ## from VehicleConfig (set in _setup_wheels)
var track := 2.049 ## front track, used for the Ackermann angles

var wheels: Array[TruckWheel] = []
var wheel_axle := PackedInt32Array() ## per wheel: its axle (0 = front, 1.. = rear axles, front to back)
var visual: Node3D
var model: TruckModel ## the 3D model in use and how it was fitted to the wheels
var steering_wheel: Node3D
var _steering_wheel_base: Transform3D
var steering_wheel_angle := 0.0 ## cabin steering wheel angle shown (rad, about the column, see _update_steering_wheel)
var _steering_wheel_vel := 0.0
var _ray := PhysicsRayQueryParameters3D.new()
var _gravity := Vector3.DOWN * 9.8
var _raw_compression := {} ## TruckWheel -> unclamped compression of the last tick


func _ready() -> void:
	if config == null:
		config = VehicleConfig.new()
	if config.visual_model != MercedesModel.MODEL_NAME:
		config.use_scania_geometry() # the Scania / tractor models have four wheels (4x2)
	mass = config.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = config.center_of_mass
	inertia = config.inertia
	can_sleep = false
	# No engine-default damping: rolling resistance, drag and the tyres provide all the losses.
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	continuous_cd = false
	visual = $Visual
	drivetrain = TruckDrivetrain.new(config)
	_setup_wheels()
	_ray.collision_mask = GROUND_MASK
	_ray.exclude = [get_rid()]
	_ray.hit_back_faces = false
	_gravity = ProjectSettings.get_setting("physics/3d/default_gravity_vector", Vector3.DOWN) \
		* float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))


func _setup_wheels() -> void:
	var c := config
	# physical wheels from the configuration; the 3D model is fitted to them
	model = MercedesModel.new()
	if not model.build(visual, c, c.visual_model):
		push_error("TruckVehicle: no usable 3D model; the truck has no visual wheels")
	# one wheel per axle and side, front to back, left before right (FL, FR, RL, RR[, RL2, RR2])
	wheel_axle = PackedInt32Array()
	for axle in c.axle_count():
		for left in [true, false]:
			var w := TruckWheel.new()
			w.is_front = axle == 0
			w.is_left = left
			w.center = c.wheel_centre(axle, left)
			for n in model.wheel_info:
				var info: Array = model.wheel_info[n]
				if MercedesModel.axle_of(info) == axle and bool(info[1]) == left:
					w.name = n
					w.node = model.wheel_nodes[n]
					w.base = w.node.transform
			if w.name == "":
				w.name = "WHEEL_%d%s" % [axle, "L" if left else "R"]
			w.driven = not w.is_front # 4x2: rear axle driven; 6x4: both rear axles
			w.radius = c.wheel_radius
			w.inertia = c.front_wheel_inertia if w.is_front else c.rear_wheel_inertia
			wheels.append(w)
			wheel_axle.append(axle)
	var n_driven := 0
	for w in wheels:
		n_driven += 1 if w.driven else 0
	drivetrain._n_driven = maxi(n_driven, 1)
	var z_front := c.front_axle_z
	var z_rear := c.front_axle_z - c.wheelbase # middle of the rear tandem on a 6x4
	track = c.front_track
	# Static axle loads from the centre-of-mass position -> spring preload, rate and damping.
	# A tandem shares the rear load equally between its two axles (equalising suspension).
	wheelbase = c.wheelbase
	var front_share := clampf((c.center_of_mass.z - z_rear) / maxf(z_front - z_rear, 0.1), 0.1, 0.9)
	var g: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	for w in wheels:
		var share := front_share if w.is_front else (1.0 - front_share) / float(c.rear_axles)
		var corner_mass := c.mass * share * 0.5
		var f := c.front_frequency if w.is_front else c.rear_frequency
		w.preload_n = corner_mass * g
		w.spring_rate = corner_mass * pow(TAU * f, 2.0)
		w.damper_rate = 2.0 * c.damping_ratio * sqrt(w.spring_rate * corner_mass)
	_add_tyre_side_shapes()
	steering_wheel = model.steering_wheel
	if steering_wheel:
		_steering_wheel_base = steering_wheel.transform


func _physics_process(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var xf := global_transform
	var up := xf.basis.y
	_update_steering(delta)
	for w in wheels:
		_suspension(w, space, xf, up, delta)
	_anti_roll(up)
	_equalise_tandem()
	_update_drive_and_brakes(delta)
	for w in wheels:
		if w.contact:
			# Normal driving (ground within ~18° of the wheel axis): the spring pushes along the
			# suspension axis, as before. A strongly tilted truck rests on the tyre sidewalls,
			# which can only push straight off the ground: blend towards the ground normal so
			# the suspension cannot shove a truck lying on its side back onto its wheels.
			var facing := w.hit_normal.dot(up)
			var dir := up
			if config.load_along_ground_normal:
				# Phase F 3rd correction: the road holds the tyre up along its own normal; the
				# side and fore-aft forces are the tyre's friction (_solve_tyres). Along the body's
				# up axis, the load of a body leaning out of a curve pushed the truck outward
				# (load × sin(roll): ~0.05 g at 0.8 g) and a diving nose pushed it forward.
				dir = w.hit_normal
			elif facing < 0.95:
				dir = up.lerp(w.hit_normal, 1.0 - smoothstep(0.8, 0.95, facing)).normalized()
			apply_force(dir * w.load_n, w.hit_point - xf.origin)
	_solve_tyres(xf, delta)
	var vis_gain := visual_steer_gain(absf(speed_kmh()))
	for w in wheels:
		w.spin = wrapf(w.spin + w.omega * delta, -PI, PI)
		w.visual_steer = w.steer * vis_gain
		w.update_visual()
	var clutch_sum := 0.0
	for w in wheels:
		clutch_sum += w.clutch_torque
	drivetrain.post_step(_driven_omega(), clutch_sum)
	_traction_control(delta)
	_aero()
	_update_steering_wheel(delta)


## Thin collision plates on the outer face of each wheel. The wheels themselves are rays, so
## without these an overturned truck rested only on the cab box edge (which is at the height of
## the centre of mass) and rocked back onto its wheels by itself. A real truck on its side lies
## on the cab and the tyre sidewalls. The plates sit 0.2 m above the ground at ride height, so
## they do not touch the road in normal driving.
func _add_tyre_side_shapes() -> void:
	for w in wheels:
		var side := 1.0 if w.is_left else -1.0
		var outer := absf(w.center.x) + (0.18 if w.is_front else 0.3)
		var cs := CollisionShape3D.new()
		cs.name = "TyreSide_" + w.name
		var box := BoxShape3D.new()
		box.size = Vector3(0.12, 0.62, 0.9)
		cs.shape = box
		cs.position = Vector3(side * (outer - 0.06), w.center.y, w.center.z)
		add_child(cs)


## ASR: cut engine torque while a driven wheel spins faster than the ground, restore it gently.
func _traction_control(dt: float) -> void:
	var spin := false
	for w in wheels:
		if w.driven and w.contact:
			var slip_v := absf(w.omega * w.radius) - absf(w.long_speed)
			if slip_v > maxf(0.6, 0.12 * absf(w.long_speed)):
				spin = true
	asr_active = spin and drivetrain.throttle > 0.05
	if spin:
		drivetrain.traction_factor = maxf(0.15, drivetrain.traction_factor - dt * 5.0)
	else:
		drivetrain.traction_factor = minf(1.0, drivetrain.traction_factor + dt * 1.5)


func _driven_omega() -> float:
	var sum := 0.0
	var n := 0
	for w in wheels:
		if w.driven:
			sum += w.omega
			n += 1
	return sum / maxf(n, 1)


## Drivetrain torque, air-brake pressure (first-order lag), ABS and the parking brake.
func _update_drive_and_brakes(dt: float) -> void:
	var c := config
	var speed := linear_velocity.dot(global_transform.basis.z)
	# the driver's brake, or the gearbox's demand while it changes direction (R while rolling forward)
	var target := clampf(maxf(brake_input, drivetrain.transition_brake), 0.0, 1.0)
	brake_pressure += (target - brake_pressure) * clampf(dt / c.brake_lag, 0.0, 1.0)
	drivetrain.throttle = clampf(throttle_input, 0.0, 1.0)
	drivetrain.brake_demand = clampf(brake_input, 0.0, 1.0)
	var abs_driven := false
	var cut_tan := tan(deg_to_rad(config.retarder_cut_slip_deg))
	for w in wheels:
		if w.driven and w.abs_factor < 0.9:
			abs_driven = true
		# Phase F: like a truck's stability control, the retarder lets go when the driven (rear)
		# tyres slide sideways: its braking on the rear axle would push the rear out further
		# (full brake + full steering at 80 km/h: heading turned 64° without this cut, 44° with it)
		if w.driven and absf(w.long_speed) > 1.0 and absf(w.lat_speed) > cut_tan * absf(w.long_speed):
			abs_driven = true
	drivetrain.retarder_abs_cut = abs_driven
	# (Phase F, 2nd correction) load-sensing brakes: each wheel's brake follows its (smoothed) load
	if _brake_load.size() != wheels.size():
		_brake_load.resize(wheels.size())
		for i in wheels.size():
			_brake_load[i] = wheels[i].load_n
	var k_load := 1.0 - exp(-dt / maxf(c.ebs_load_tau, 0.001))
	var ret_limit := INF
	for i in wheels.size():
		var w := wheels[i]
		_brake_load[i] = lerpf(_brake_load[i], w.load_n if w.contact else 0.0, k_load)
		if c.ebs_load_sensing and w.driven:
			ret_limit = minf(ret_limit, _brake_budget(i) * c.retarder_grip_share)
	drivetrain.retarder_wheel_limit = ret_limit
	var out := drivetrain.pre_step(dt, _driven_omega(), speed, brake_pressure > 0.05)
	var parked := handbrake or drivetrain.selector == "P"
	for i in wheels.size():
		var w := wheels[i]
		w.drive_torque = out[0] if w.driven else 0.0
		w.extra_inertia = out[1] if w.driven else 0.0
		w.clutch_cap = out[2] if w.driven else 0.0
		w.clutch_omega = out[3] if w.driven else 0.0
		w.clutch_torque = 0.0
		# ABS: release a wheel that starts to lock, reapply when it rolls again
		if c.abs_enabled and brake_pressure > 0.05 and absf(w.long_speed) > 1.5 and w.contact:
			var slip := (w.omega * w.radius - w.long_speed) / absf(w.long_speed)
			if slip < -0.12:
				w.abs_factor = maxf(0.0, w.abs_factor - dt * 16.0)
			else:
				w.abs_factor = minf(1.0, w.abs_factor + dt * 6.0)
		else:
			w.abs_factor = 1.0
		var b_max := c.brake_torque_front if w.is_front else c.brake_torque_rear
		if c.ebs_load_sensing:
			# the distribution acts while rolling (faded in over 3-6 km/h, as EBS/ABS): at walking
			# pace and at a stop the brake holds with its full torque (no change to hill hold and
			# pulling away against a dragging brake)
			b_max = lerpf(b_max, minf(b_max, _brake_budget(i)), smoothstep(0.83, 1.67, absf(w.long_speed)))
		var b := brake_pressure * w.abs_factor * b_max
		if c.ebs_load_sensing and w.driven and absf(w.long_speed) > 1.0:
			# blending: the retarder / engine braking already gives part of what the pedal asks of
			# this wheel. Only torque against the way the wheel rolls counts, and none near a stop
			# (there the service brake holds the truck on its own).
			b = maxf(b - maxf(-w.drive_torque * signf(w.long_speed), 0.0), 0.0)
		if c.abs_enabled and absf(w.long_speed) > 1.5 and w.contact:
			# pressure modulation: about the torque the tyre can transmit at its current load,
			# less the side force it is using in a turn (friction circle, last tick's side force)
			var f_max := c.grip * (1.0 if w.is_front else c.rear_grip_factor) * w.load_n
			var side := clampf(absf(w.force_lat) / maxf(f_max, 1.0), 0.0, 1.0)
			# (Phase F) the retarder already brakes the driven wheels: the service brake adds only
			# what the tyre can still take
			var cap := f_max * sqrt(1.0 - side * side) * w.radius * c.abs_grip_factor
			b = minf(b, maxf(cap - maxf(-w.drive_torque, 0.0), 0.0))
		if parked and not w.is_front:
			b += c.parking_brake_torque
		w.brake_torque = b


## Brake torque the load-sensing valve allows wheel i (N·m): ebs_grip_use of the grip its load gives.
func _brake_budget(i: int) -> float:
	var c := config
	var w := wheels[i]
	return c.ebs_grip_use * c.grip * (1.0 if w.is_front else c.rear_grip_factor) * _brake_load[i] * w.radius


func _suspension(w: TruckWheel, space: PhysicsDirectSpaceState3D, xf: Transform3D, up: Vector3, dt: float) -> void:
	var c := config
	var top := xf * (w.center + Vector3(0.0, c.travel_up, 0.0))
	var length := c.travel_up + c.travel_down + w.radius
	_ray.from = top
	_ray.to = top - up * length
	var hit := space.intersect_ray(_ray)
	var prev := w.compression
	if hit.is_empty():
		_raw_compression.erase(w)
		w.contact = false
		w.compression = -c.travel_down
		w.compression_vel = 0.0
		w.load_n = 0.0
		return
	# A tyre can only stand on ground that faces it. When the truck lies on its side or roof the
	# suspension rays graze the ground; those hits used to fire the bump stop (MN of force) and
	# made an overturned truck bounce and spin. Ignore hits steeper than ~70° to the wheel axis
	# and fade the load in up to ~55° (normal driving: the road is always within a few degrees).
	var facing: float = (hit["normal"] as Vector3).dot(up)
	if facing < TIPPED_NORMAL_MIN:
		_raw_compression.erase(w)
		w.contact = false
		w.compression = -c.travel_down
		w.compression_vel = 0.0
		w.load_n = 0.0
		return
	var dist: float = top.distance_to(hit["position"])
	w.contact = true
	w.hit_point = hit["position"]
	w.hit_normal = hit["normal"]
	w.compression = c.travel_up - (dist - w.radius)
	# the damper speed comes from the unclamped compression of the last tick: the stored value
	# is clamped at the bump stop, and differencing against it made every tick past the bump
	# stop look like a fresh 0.5 m stroke (tens of m/s), so the damper pushed the truck back up
	var raw_prev: float = _raw_compression.get(w, prev)
	_raw_compression[w] = w.compression
	if prev <= -c.travel_down + 0.0001:
		# first tick of contact after the wheel hung at full droop: the damper sees the real
		# closing speed of the hub towards the ground, not the whole travel in one tick
		var hub_v := linear_velocity + angular_velocity.cross(top - xf * center_of_mass)
		w.compression_vel = maxf(-hub_v.dot(up), 0.0)
	else:
		w.compression_vel = (w.compression - raw_prev) / dt
	w.compression_vel = clampf(w.compression_vel, -MAX_DAMPER_SPEED, MAX_DAMPER_SPEED)
	var f := w.preload_n + w.spring_rate * w.compression + w.damper_rate * w.compression_vel
	if w.compression > c.travel_up:
		# rubber bump stop: stiff while it is being compressed, but it gives back only part of
		# the energy on the way out (hysteresis), so a truck that falls back onto its wheels
		# after tipping is not thrown up again
		var bump := c.bump_stop_rate * (w.compression - c.travel_up)
		f += bump if w.compression_vel >= 0.0 else bump * BUMP_STOP_RETURN
	w.compression = minf(w.compression, c.travel_up)
	var fade := smoothstep(TIPPED_NORMAL_MIN, TIPPED_NORMAL_FULL, facing)
	w.load_n = minf(maxf(f, 0.0), w.preload_n * MAX_LOAD_FACTOR) * fade


## Rate-limited steering with a speed-dependent maximum angle and Ackermann geometry.
## At speed the maximum is the geometric angle for max_lateral_g plus the extra angle the tyres
## need for it (front minus rear slip angle from the tyre curve), and part inputs follow a
## progressive curve (high_speed_response).
func _update_steering(dt: float) -> void:
	var c := config
	var v := absf(linear_velocity.dot(global_transform.basis.z))
	var max_rad := steer_normal_max(v)
	var full_rad := max_rad # the end of the normal range at this speed, not held (full input)
	# while braking the limit opens only slowly as the speed falls (a held wheel keeps its angle)
	var kmh := v * 3.6
	if brake_pressure > 0.1 and max_rad > _steer_limit:
		var open_rate := lerpf(c.steer_rate_deg, c.steer_open_rate_braking_deg, smoothstep(10.0, 30.0, kmh))
		max_rad = minf(max_rad, _steer_limit + deg_to_rad(open_rate) * dt)
	_steer_limit = max_rad
	var target := steer_target(steer_input, kmh, max_rad, full_rad if c.steer_full_while_braking else max_rad)
	var rate := lerpf(c.steer_rate_deg, c.steer_rate_high_deg, smoothstep(c.steer_rate_low_kmh, c.steer_rate_high_kmh, kmh))
	steer_angle = move_toward(steer_angle, target, deg_to_rad(rate) * dt)
	for w in wheels:
		if not w.is_front:
			continue
		if absf(steer_angle) < 0.0005:
			w.steer = steer_angle
			continue
		var r := wheelbase / tan(steer_angle) # turn radius at the rear axle, + = centre to the left
		var side := track * 0.5 if w.is_left else -track * 0.5
		w.steer = atan(wheelbase / (r - side))


## End of the normal steering range at speed v (m/s, rad): the geometric angle for max_lateral_g
## plus the understeer the tyres need for it; the static full lock at low speed.
func steer_normal_max(v: float) -> float:
	var c := config
	var static_max := deg_to_rad(c.max_steer_deg)
	if v <= 1.0:
		return static_max
	var a := c.max_lateral_g * _gravity.length()
	return minf(static_max, atan(wheelbase * a / (v * v)) + _understeer_angle(c.max_lateral_g))


## Road-wheel angle (rad, + = left) for steering input u at kmh, with max_rad the end of the normal
## range (steer_normal_max, or the value held while braking). Up to steer_overlimit_from of the input
## the angle is unchanged from before (progressive centre, linear at speed); the last part of the
## input adds the over-limit range (Phase F correction): the wheels keep turning, up to
## steer_overlimit_deg of extra front tyre slip past the angle for the grip limit (never past the
## static full lock). Past the grip the tyres scrub and the truck runs wide (understeer): the
## steering itself no longer stops short of the curve.
##
## full_rad (Phase F, 2nd correction round): the end of the normal range at this speed without the
## hold while braking (steer_normal_max). The over-limit part of the input reaches past it, so full
## input gives the same wheel angle braking or not: a held part input keeps its angle while the
## truck slows (stability), but full input can still take the tighter curve the lower speed
## allows. Before, braking from 90 to 30 km/h left full input at about 13° instead of 35°
## (28° on the flat at 30 km/h): the truck ran straight on in a hairpin while braking.
func steer_target(input: float, kmh: float, max_rad: float, full_rad := -1.0) -> float:
	var c := config
	var static_max := deg_to_rad(c.max_steer_deg)
	var u := clampf(input, -1.0, 1.0)
	var e := lerpf(c.steer_expo_low, c.steer_expo_high, smoothstep(c.steer_rate_low_kmh, c.steer_rate_high_kmh, kmh))
	var au := absf(u)
	var shaped := (1.0 - e) * au + e * au * au * au
	# 0 while the speed limit is off (low speed: linear, unchanged), towards 1 on the highway
	var blend := clampf(1.0 - max_rad / static_max, 0.0, 1.0)
	var curved := 1.0 - pow(1.0 - shaped, c.high_speed_response)
	var angle := lerpf(shaped, curved, blend) * max_rad
	if full_rad < max_rad:
		full_rad = max_rad
	var extra := minf(full_rad + deg_to_rad(c.steer_overlimit_deg), static_max) - max_rad
	if extra > 0.0 and au > c.steer_overlimit_from:
		var k := (au - c.steer_overlimit_from) / (1.0 - c.steer_overlimit_from)
		angle += extra * k * k
	return signf(u) * angle


## Slip angle (rad) a tyre needs to give `ratio` of its grip: inverse of the lateral curve
## used in _solve_tyres (sin(C · atan(B · α))).
func _slip_for(ratio: float) -> float:
	var c := config
	return tan(asin(clampf(ratio, 0.0, 0.999)) / c.lateral_c) / c.lateral_b


## Steady-state understeer angle (front minus rear slip angle) at lateral acceleration lat_g:
## each axle carries its share of the side force in proportion to its load.
func _understeer_angle(lat_g: float) -> float:
	var c := config
	return maxf(_slip_for(lat_g / c.grip) - _slip_for(lat_g / (c.grip * c.rear_grip_factor)), 0.0)


## Cabin steering wheel (display only). The node's origin is the rim centre and its local +Z the
## column axis (tools/cabina/build_scania_interior.py), so it turns in place about the column.
## Same convention as TruckInspector: negative = counter-clockwise (a left turn).
func _update_steering_wheel(dt: float) -> void:
	if steering_wheel == null:
		return
	var target := -steer_angle * config.steering_ratio
	var t := config.steering_wheel_smooth_s
	if t <= 0.0:
		steering_wheel_angle = target
		_steering_wheel_vel = 0.0
	else:
		# critically damped follower (exact-step form: stable at any frame time)
		var w := 2.0 / t
		var x := w * dt
		var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
		var change := steering_wheel_angle - target
		var tmp := (_steering_wheel_vel + w * change) * dt
		_steering_wheel_vel = (_steering_wheel_vel - w * tmp) * e
		steering_wheel_angle = target + (change + tmp) * e
	steering_wheel.transform = Transform3D(_steering_wheel_base.basis * Basis(Vector3.BACK, steering_wheel_angle), _steering_wheel_base.origin)


## Tyre forces, solved together for the whole body (sequential impulses over the four wheels,
## using the true effective mass at each contact, so e.g. the two braked rear wheels can hold
## the whole truck on a hill while the front wheels roll freely).
## Per wheel and iteration:
##  * longitudinal: first assume the brake holds the wheel (static hold, or a skid when the tyre
##    force saturates); if that needs more brake torque than available, the brake slips at full
##    torque and the tyre force brings wheel and ground speed together (limited by grip);
##  * lateral: cancels the sideways speed, capped by a simplified Pacejka curve of the slip
##    angle (no jitter at low speed) and by what the longitudinal force leaves of the grip.
func _solve_tyres(xf: Transform3D, dt: float) -> void:
	var c := config
	var com := xf * center_of_mass
	var inv_i := get_inverse_inertia_tensor()
	var inv_m := 1.0 / mass
	var v_lin := linear_velocity + _gravity * dt
	var v_ang := angular_velocity
	var g := _gravity.length()
	var active: Array[TruckWheel] = []
	var data := [] # per active wheel: [fwd, lat, rel, mx, my, inertia, limit, lat_cap, p_x, p_y, p_b, brake_cap]
	for w in wheels:
		var inertia := w.inertia + w.extra_inertia
		if not w.contact:
			w.omega += w.drive_torque / inertia * dt
			if w.clutch_cap > 0.0:
				var dpc := clampf((w.clutch_omega - w.omega) * inertia, -w.clutch_cap * dt, w.clutch_cap * dt)
				w.omega += dpc / inertia
				w.clutch_torque = dpc / dt
			w.omega = move_toward(w.omega, 0.0, (w.brake_torque + 20.0) / inertia * dt)
			w.force_long = 0.0
			w.force_lat = 0.0
			w.skid = 0.0
			continue
		var n := w.hit_normal
		var heading := xf.basis * Basis(Vector3.UP, w.steer).z
		var fwd := (heading - n * heading.dot(n)).normalized()
		var lat := n.cross(fwd)
		var rel := w.hit_point + n * c.force_height - com
		# 6x4 tandem: the side force of a rear tyre acts as if the tyre stood tandem_scrub of the
		# way from the middle of the tandem to its own axle (tyre and suspension compliance; 1 =
		# rigid tandem, every turn scrubs both axles at the full geometric angle; 0 = one axle in
		# the middle). The drive / brake force acts at the tyre itself.
		var rel_y := rel
		if not w.is_front and c.rear_axles > 1:
			var z_mid := c.front_axle_z - c.wheelbase
			rel_y = rel + xf.basis.z * ((z_mid - w.center.z) * (1.0 - c.tandem_scrub))
		var rc_x := rel.cross(fwd)
		var rc_y := rel_y.cross(lat)
		var mx := 1.0 / (inv_m + rc_x.dot(inv_i * rc_x))
		var my := 1.0 / (inv_m + rc_y.dot(inv_i * rc_y))
		var v := v_lin + v_ang.cross(rel)
		var vx := v.dot(fwd)
		var vy := (v_lin + v_ang.cross(rel_y)).dot(lat)
		w.long_speed = vx
		w.lat_speed = vy
		var mu := c.grip * (1.0 if w.is_front else c.rear_grip_factor)
		# Phase F: past the peak (about 10–15 % slip) a braked tyre that locks loses grip
		# progressively, down to grip_slide_factor of the peak when it slides (last tick's slip).
		# Only under braking: a spinning driven wheel is held by the traction control (ASR), and
		# with the drop there it made the rear step out at full throttle on full lock (3.6° → 6.4°).
		var braked := w.brake_torque > 1.0 or w.drive_torque < 0.0
		var slide := smoothstep(c.slide_slip_start, c.slide_slip_full, -w.slip_ratio) if braked and absf(w.long_speed) > 1.0 else 0.0
		mu *= 1.0 - (1.0 - c.grip_slide_factor) * slide
		var f_max := mu * w.load_n
		var alpha := atan2(vy, absf(vx))
		var curve := sin(c.lateral_c * atan(c.lateral_b * absf(alpha)))
		w.omega += w.drive_torque / inertia * dt
		var brake_cap := (w.brake_torque + c.rolling_resistance * w.load_n * w.radius) * dt
		active.append(w)
		var lat_cap := maxf(curve, 0.05) * f_max * dt
		# Combined grip: a tyre that drives or brakes at its limit still holds a side force (real
		# tyres reach their longitudinal peak at ~10 % slip with most of the cornering force left).
		# Keep the side force of the last tick (up to lateral_reserve of the grip) out of reach of
		# the drive / brake force, so the rear axle cannot let go completely under power or braking.
		var reserve := minf(minf(absf(w.force_lat) * dt, lat_cap), c.lateral_reserve * f_max * dt)
		data.append([fwd, lat, rel, mx, my, inertia, f_max * dt, lat_cap, 0.0, 0.0, 0.0, brake_cap, 0.0, reserve, rel_y])
	for it in 6:
		for i in active.size():
			var w := active[i]
			var d: Array = data[i]
			var fwd: Vector3 = d[0]
			var lat: Vector3 = d[1]
			var rel: Vector3 = d[2]
			var mx: float = d[3]
			var my: float = d[4]
			var inertia: float = d[5]
			var limit: float = d[6]
			# longitudinal share of the friction circle: leave the lateral reserve (or the side
			# force already found in this solve, if larger) to the cornering force
			var keep := minf(maxf(float(d[13]), absf(float(d[9]))), float(d[7]))
			var long_lim := sqrt(maxf(limit * limit - keep * keep, 0.0))
			var r := w.radius
			# slipping clutch: pulls the wheel towards the engine speed, at most its torque
			if w.clutch_cap > 0.0:
				var p_c: float = d[12]
				var cap_c := w.clutch_cap * dt
				var new_pc := clampf(p_c + (w.clutch_omega - w.omega) * inertia, -cap_c, cap_c)
				w.omega += (new_pc - p_c) / inertia
				d[12] = new_pc
			# longitudinal
			var vx := (v_lin + v_ang.cross(rel)).dot(fwd)
			var p_x: float = d[8]
			var p_b: float = d[10]
			var cap: float = d[11]
			var new_px := clampf(p_x - vx * mx, -long_lim, long_lim)
			var dp := new_px - p_x
			var new_pb := p_b + dp * r - inertia * w.omega
			if absf(new_pb) <= cap:
				w.omega = 0.0
			else:
				new_pb = signf(new_pb) * cap
				var om := w.omega + (new_pb - p_b) / inertia
				new_px = clampf(p_x + (om * r - vx) / (r * r / inertia + 1.0 / mx), -long_lim, long_lim)
				dp = new_px - p_x
				w.omega = om - dp * r / inertia
			d[8] = new_px
			d[10] = new_pb
			v_lin += fwd * (dp * inv_m)
			v_ang += inv_i * rel.cross(fwd * dp)
			# lateral
			var rel_y: Vector3 = d[14]
			var vy := (v_lin + v_ang.cross(rel_y)).dot(lat)
			var p_y: float = d[9]
			var lat_lim := minf(float(d[7]), sqrt(maxf(limit * limit - new_px * new_px, 0.0)))
			var new_py := clampf(p_y - vy * my, -lat_lim, lat_lim)
			var dpy := new_py - p_y
			d[9] = new_py
			v_lin += lat * (dpy * inv_m)
			v_ang += inv_i * rel_y.cross(lat * dpy)
	for i in active.size():
		var w := active[i]
		var d: Array = data[i]
		var fx: float = d[8] / dt
		var fy: float = d[9] / dt
		w.force_long = fx
		w.force_lat = fy
		w.clutch_torque = d[12] / dt
		var f_max: float = d[6] / dt
		w.slip_ratio = (w.omega * w.radius - w.long_speed) / maxf(absf(w.long_speed), 1.0)
		var used := Vector2(fx, fy).length() / maxf(f_max, 1.0)
		w.skid = clampf(maxf(absf(w.slip_ratio) * 3.0, (used - 0.97) * 30.0) if absf(w.long_speed) + absf(w.lat_speed) > 0.5 else 0.0, 0.0, 1.0)
		apply_force(d[0] * fx, d[2] + com - xf.origin)
		apply_force(d[1] * fy, d[14] + com - xf.origin)


func _aero() -> void:
	var v := linear_velocity
	var s := v.length()
	if s > 0.1:
		apply_central_force(-v * s * 0.5 * 1.2 * config.drag_area)


func _anti_roll(up: Vector3) -> void:
	for axle in config.axle_count():
		var front := axle == 0
		var l: TruckWheel
		var r: TruckWheel
		for i in wheels.size():
			var w := wheels[i]
			if wheel_axle[i] == axle:
				if w.is_left:
					l = w
				else:
					r = w
		if l == null or r == null:
			continue
		# the bar only transfers load between two wheels on the ground: with one wheel in the air
		# it has nothing to push against (it would otherwise hold a tipping truck up)
		if not (l.contact and r.contact):
			continue
		# the rear roll stiffness is shared by the axles of a tandem (same total as one rear axle)
		var k := config.anti_roll_front if front else config.anti_roll_rear / float(config.rear_axles)
		var f := k * (l.compression - r.compression)
		l.load_n = maxf(l.load_n + f, 0.0)
		r.load_n = maxf(r.load_n - f, 0.0)


## 6x4: the two rear axles of a side share their load equally, as a real tandem's load-equalising
## suspension does (walking beam, or linked air bags): the tandem carries the truck at its middle.
## Without it each axle's springs worked alone and a pitching body (pulling away, braking, a bump)
## put most of the rear load on one axle, leaving the other's tyres light and spinning.
func _equalise_tandem() -> void:
	if config.rear_axles < 2 or not config.tandem_equalise:
		return
	for left in [true, false]:
		var pair: Array[TruckWheel] = []
		for i in wheels.size():
			if wheel_axle[i] > 0 and wheels[i].is_left == left and wheels[i].contact:
				pair.append(wheels[i])
		if pair.size() != 2:
			continue # one tyre in the air: nothing to share through
		var mean := (pair[0].load_n + pair[1].load_n) * 0.5
		pair[0].load_n = mean
		pair[1].load_n = mean


## Display only: how much the 3D front wheels exaggerate the physical steering angle at this speed.
## 1 up to visual_steer_start_kmh, then a smoothstep to visual_steer_gain at visual_steer_full_kmh,
## never above MAX_VISUAL_STEER_GAIN. Tyre forces, Ackermann and the cabin steering wheel use the
## physical angle; at highway speed that is only 2–4°, too small to see on a phone screen.
func visual_steer_gain(kmh: float) -> float:
	var c := config
	var g := clampf(c.visual_steer_gain, 1.0, MAX_VISUAL_STEER_GAIN)
	var t := smoothstep(c.visual_steer_start_kmh, maxf(c.visual_steer_full_kmh, c.visual_steer_start_kmh + 1.0), kmh)
	return lerpf(1.0, g, t)


func abs_active() -> bool:
	if brake_pressure < 0.05:
		return false
	for w in wheels:
		if w.abs_factor < 0.95:
			return true
	return false


## Slip angle of the rear axle(s) now (deg, the larger side; rear wheels on the ground and rolling
## faster than min_speed m/s). A 6x4 tandem: the slip at the middle of the tandem (mean of its two
## axles per side), the angle at which the rear of the truck slides. In every turn the two axles of
## a tandem also scrub in opposite directions about that middle (pure geometry, both tyres still
## gripping): that part is not the rear breaking away, see rear_axle_slips_deg for each axle.
func rear_slip_deg(min_speed := 2.0) -> float:
	var sum := {true: 0.0, false: 0.0}
	var n := {true: 0, false: 0}
	for w in wheels:
		if not w.is_front and w.contact and absf(w.long_speed) > min_speed:
			sum[w.is_left] += rad_to_deg(atan2(w.lat_speed, absf(w.long_speed)))
			n[w.is_left] += 1
	var out := 0.0
	for side in [true, false]:
		if n[side] > 0:
			out = maxf(out, absf(sum[side] / float(n[side])))
	return out


## Slip angle of each rear wheel (deg, signed), as "name: value" (tests, reports).
func rear_axle_slips_deg() -> Dictionary:
	var out := {}
	for w in wheels:
		if not w.is_front and w.contact and absf(w.long_speed) > 0.5:
			out[w.name] = rad_to_deg(atan2(w.lat_speed, absf(w.long_speed)))
	return out


func speed_kmh() -> float:
	return linear_velocity.dot(global_transform.basis.z) * 3.6


## Place the truck (wheels at ride height) on a ground point, optionally rolling forward.
func place(at: Transform3D, speed := 0.0) -> void:
	_raw_compression.clear()
	global_transform = at
	linear_velocity = at.basis.z * speed
	angular_velocity = Vector3.ZERO
	steer_angle = 0.0
	steering_wheel_angle = 0.0
	_steering_wheel_vel = 0.0
	_steer_limit = PI
	_brake_load.clear()
	steer_input = 0.0
	throttle_input = 0.0
	brake_input = 0.0
	brake_pressure = 0.0
	if speed != 0.0:
		handbrake = false
	for w in wheels:
		w.compression = 0.0
		w.omega = speed / w.radius
		w.steer = 0.0
		w.abs_factor = 1.0
	if drivetrain:
		drivetrain.traction_factor = 1.0
		drivetrain.direction_change = 0
		drivetrain.transition_brake = 0.0
	reset_physics_interpolation()
