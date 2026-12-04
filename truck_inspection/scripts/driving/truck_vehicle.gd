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

var wheels: Array[TruckWheel] = []
var visual: Node3D
var steering_wheel: Node3D
var _steering_wheel_base: Transform3D
var _ray := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	if config == null:
		config = VehicleConfig.new()
	mass = config.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = config.center_of_mass
	inertia = config.inertia
	can_sleep = false
	continuous_cd = false
	visual = $Visual
	_setup_wheels()
	_ray.collision_mask = GROUND_MASK
	_ray.exclude = [get_rid()]
	_ray.hit_back_faces = false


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
		else:
			z_rear = w.center.z
	# Static axle loads from the centre-of-mass position -> spring preload, rate and damping.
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
	for w in wheels:
		_suspension(w, space, xf, up, delta)
	_anti_roll(up)
	for w in wheels:
		if w.contact:
			apply_force(up * w.load_n, w.hit_point - xf.origin)
		w.update_visual()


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


## Place the truck at rest (wheels at ride height) on a ground point.
func place(at: Transform3D) -> void:
	global_transform = at
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	for w in wheels:
		w.compression = 0.0
		w.omega = 0.0
	reset_physics_interpolation()
