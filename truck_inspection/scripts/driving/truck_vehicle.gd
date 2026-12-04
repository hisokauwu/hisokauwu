## Custom vehicle physics for the generic tractor unit (not an authentic Scania S 770).
## A RigidBody3D with four ray-cast wheels read from the GLB's wheel nodes. The visual model
## (with its TruckInspector materials) is the child "Visual"; this script moves its wheel nodes.
## Truck frame: +Z forward, +X left, +Y up. Origin at ground level under the model's origin.
class_name TruckVehicle
extends RigidBody3D

const WHEEL_NODES := {
	"Wheel_1_Left": [true, true], # [front, left]
	"Wheel_1_Right": [true, false],
	"Wheel_2_Left": [false, true],
	"Wheel_2_Right": [false, false],
}
const GROUND_MASK := 1 ## wheels only see collision layer 1 (drivable ground)

@export var config: VehicleConfig

# --- driver inputs (written by the input layer)
var steer_input := 0.0 ## -1..1, + = left

# --- state
var steer_angle := 0.0 ## centre road-wheel angle (rad), + = left
var wheelbase := 3.6
var track := 2.19

var wheels: Array[TruckWheel] = []
var visual: Node3D
var steering_wheel: Node3D
var _steering_wheel_base: Transform3D
var _ray := PhysicsRayQueryParameters3D.new()
var _gravity := Vector3.DOWN * 9.8


func _ready() -> void:
	if config == null:
		config = VehicleConfig.new()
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
	_setup_wheels()
	_ray.collision_mask = GROUND_MASK
	_ray.exclude = [get_rid()]
	_ray.hit_back_faces = false
	_gravity = ProjectSettings.get_setting("physics/3d/default_gravity_vector", Vector3.DOWN) \
		* float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))


func _setup_wheels() -> void:
	var c := config
	var z_front := 0.0
	var z_rear := 0.0
	for n in WHEEL_NODES:
		var node := visual.find_child(n, true, false) as Node3D
		if node == null:
			push_error("TruckVehicle: wheel node %s not found in the model" % n)
			continue
		var w := TruckWheel.new()
		w.name = n
		w.node = node
		w.base = node.transform
		w.center = global_transform.affine_inverse() * node.global_position
		w.is_front = WHEEL_NODES[n][0]
		w.is_left = WHEEL_NODES[n][1]
		w.driven = not w.is_front # 4x2: rear axle driven
		w.radius = c.wheel_radius
		w.inertia = c.front_wheel_inertia if w.is_front else c.rear_wheel_inertia
		wheels.append(w)
		if w.is_front:
			z_front = w.center.z
			if w.is_left:
				track = w.center.x * 2.0
		else:
			z_rear = w.center.z
	# Static axle loads from the centre-of-mass position -> spring preload, rate and damping.
	wheelbase = z_front - z_rear
	var front_share := clampf((c.center_of_mass.z - z_rear) / maxf(z_front - z_rear, 0.1), 0.1, 0.9)
	var g: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	for w in wheels:
		var share := front_share if w.is_front else 1.0 - front_share
		var corner_mass := c.mass * share * 0.5
		var f := c.front_frequency if w.is_front else c.rear_frequency
		w.preload_n = corner_mass * g
		w.spring_rate = corner_mass * pow(TAU * f, 2.0)
		w.damper_rate = 2.0 * c.damping_ratio * sqrt(w.spring_rate * corner_mass)
	steering_wheel = visual.find_child("Steering_Wheel", true, false) as Node3D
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
	var com := xf * center_of_mass
	for w in wheels:
		if w.contact:
			apply_force(up * w.load_n, w.hit_point - xf.origin)
		_tyre(w, xf, com, delta)
		w.spin = wrapf(w.spin + w.omega * delta, -PI, PI)
		w.update_visual()
	_aero()
	_update_steering_wheel()


func _suspension(w: TruckWheel, space: PhysicsDirectSpaceState3D, xf: Transform3D, up: Vector3, dt: float) -> void:
	var c := config
	var top := xf * (w.center + Vector3(0.0, c.travel_up, 0.0))
	var length := c.travel_up + c.travel_down + w.radius
	_ray.from = top
	_ray.to = top - up * length
	var hit := space.intersect_ray(_ray)
	var prev := w.compression
	if hit.is_empty():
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
	w.compression_vel = (w.compression - prev) / dt
	var f := w.preload_n + w.spring_rate * w.compression + w.damper_rate * w.compression_vel
	if w.compression > c.travel_up:
		f += c.bump_stop_rate * (w.compression - c.travel_up)
	w.compression = minf(w.compression, c.travel_up)
	w.load_n = maxf(f, 0.0)


## Rate-limited steering with a speed-dependent maximum angle and Ackermann geometry.
func _update_steering(dt: float) -> void:
	var c := config
	var v := absf(linear_velocity.dot(global_transform.basis.z))
	var max_rad := deg_to_rad(c.max_steer_deg)
	if v > 1.0:
		max_rad = minf(max_rad, atan(wheelbase * c.max_lateral_g * _gravity.length() / (v * v)))
	var target := clampf(steer_input, -1.0, 1.0) * max_rad
	steer_angle = move_toward(steer_angle, target, deg_to_rad(c.steer_rate_deg) * dt)
	for w in wheels:
		if not w.is_front:
			continue
		if absf(steer_angle) < 0.0005:
			w.steer = steer_angle
			continue
		var r := wheelbase / tan(steer_angle) # turn radius at the rear axle, + = centre to the left
		var side := track * 0.5 if w.is_left else -track * 0.5
		w.steer = atan(wheelbase / (r - side))


func _update_steering_wheel() -> void:
	if steering_wheel == null:
		return
	# Same convention as TruckInspector: rotate about the column (local Z), negative = counter-clockwise.
	var a := -steer_angle * config.steering_ratio
	steering_wheel.transform = Transform3D(_steering_wheel_base.basis * Basis(Vector3.BACK, a), _steering_wheel_base.origin)


## Tyre forces. Longitudinal: sequential impulses between brake, wheel and ground (stable at
## standstill and when locking). Lateral: simplified Pacejka curve, capped by the force that
## would just cancel the sideways speed (no jitter at low speed). Friction circle: lateral
## grip is what the longitudinal force leaves.
func _tyre(w: TruckWheel, xf: Transform3D, com: Vector3, dt: float) -> void:
	var c := config
	var drive := w.drive_torque
	var brake := w.brake_torque
	if not w.contact:
		w.omega += drive / w.inertia * dt
		w.omega = move_toward(w.omega, 0.0, (brake + 20.0) / w.inertia * dt)
		w.force_long = 0.0
		w.force_lat = 0.0
		w.skid = 0.0
		return
	var n := w.hit_normal
	var heading := xf.basis * Basis(Vector3.UP, w.steer).z
	var fwd := (heading - n * heading.dot(n)).normalized()
	var lat := n.cross(fwd)
	var p := w.hit_point
	var v := linear_velocity + angular_velocity.cross(p - com) + _gravity * dt
	var vx := v.dot(fwd)
	var vy := v.dot(lat)
	w.long_speed = vx
	w.lat_speed = vy
	var g := _gravity.length()
	var load := w.load_n
	var m_eff := clampf(load / g, mass * 0.03, mass * 0.6)
	var mu := c.grip * (1.0 if w.is_front else c.rear_grip_factor)
	var f_max := mu * load
	var r := w.radius
	# --- longitudinal: brake (and rolling resistance) vs. wheel vs. ground
	var omega := w.omega + drive / w.inertia * dt
	var brake_cap := (brake + c.rolling_resistance * load * r) * dt
	var p_brake := 0.0
	var p_tyre := 0.0
	var gx := vx
	for i in 4:
		var target := clampf(p_brake - omega * w.inertia, -brake_cap, brake_cap)
		omega += (target - p_brake) / w.inertia
		p_brake = target
		var slip_v := omega * r - gx
		var dp := slip_v / (r * r / w.inertia + 1.0 / m_eff)
		var new_p := clampf(p_tyre + dp, -f_max * dt, f_max * dt)
		dp = new_p - p_tyre
		p_tyre = new_p
		omega -= dp * r / w.inertia
		gx += dp / m_eff
	w.omega = omega
	var fx := p_tyre / dt
	# --- lateral
	var alpha := atan2(vy, absf(vx))
	var curve := sin(c.lateral_c * atan(c.lateral_b * absf(alpha)))
	var f_curve := mu * load * curve
	var f_hold := absf(vy) * m_eff / dt
	var f_lat_max := sqrt(maxf(f_max * f_max - fx * fx, 0.0))
	var fy := -signf(vy) * minf(minf(f_curve, f_hold), f_lat_max)
	w.force_long = fx
	w.force_lat = fy
	w.slip_ratio = (omega * r - vx) / maxf(absf(vx), 1.0)
	var over := (minf(f_curve, f_hold) - f_lat_max) / maxf(f_max, 1.0)
	w.skid = clampf(maxf(absf(w.slip_ratio) * 3.0, over * 4.0), 0.0, 1.0)
	var at := p + n * c.force_height - xf.origin
	apply_force(fwd * fx + lat * fy, at)


func _aero() -> void:
	var v := linear_velocity
	var s := v.length()
	if s > 0.1:
		apply_central_force(-v * s * 0.5 * 1.2 * config.drag_area)


func _anti_roll(up: Vector3) -> void:
	for front in [true, false]:
		var l: TruckWheel
		var r: TruckWheel
		for w in wheels:
			if w.is_front == front:
				if w.is_left:
					l = w
				else:
					r = w
		if l == null or r == null:
			continue
		var k := config.anti_roll_front if front else config.anti_roll_rear
		var f := k * (l.compression - r.compression)
		if l.contact:
			l.load_n = maxf(l.load_n + f, 0.0)
		if r.contact:
			r.load_n = maxf(r.load_n - f, 0.0)


func speed_kmh() -> float:
	return linear_velocity.dot(global_transform.basis.z) * 3.6


## Place the truck (wheels at ride height) on a ground point, optionally rolling forward.
func place(at: Transform3D, speed := 0.0) -> void:
	global_transform = at
	linear_velocity = at.basis.z * speed
	angular_velocity = Vector3.ZERO
	steer_angle = 0.0
	steer_input = 0.0
	for w in wheels:
		w.compression = 0.0
		w.omega = speed / w.radius
		w.steer = 0.0
	reset_physics_interpolation()
