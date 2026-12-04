## One wheel of the custom vehicle: ray-cast suspension and tyre forces.
## The tyre is solved with a few sequential-impulse iterations (brake / ground / lateral), which
## stays stable from standstill (parking on a slope) to motorway speed without a slip-ratio
## singularity at low speed.
class_name TruckWheel
extends RefCounted

var name := ""
var node: Node3D ## visual wheel node of the GLB
var base: Transform3D ## visual node transform as imported (local to the truck body)
var center: Vector3 ## wheel centre at ride height, truck-local
var is_front := false
var is_left := false
var driven := false
var radius := 0.52
var inertia := 20.0
var preload_n := 0.0 ## static load at ride height
var spring_rate := 0.0
var damper_rate := 0.0

# --- state
var contact := false
var compression := 0.0 ## + = bump (wheel moves up relative to the body), 0 = model ride height
var compression_vel := 0.0
var load_n := 0.0 ## tyre normal load
var steer := 0.0 ## rad, + = left (physics: tyre forces use this)
var visual_steer := 0.0 ## rad, angle the 3D wheel shows (steer × visual gain at speed; see TruckVehicle)
var omega := 0.0 ## rad/s, + = rolling forward
var spin := 0.0 ## visual roll angle
var hit_point := Vector3.ZERO
var hit_normal := Vector3.UP
var long_speed := 0.0
var lat_speed := 0.0
var force_long := 0.0
var force_lat := 0.0
var slip_ratio := 0.0
var abs_factor := 1.0
var drive_torque := 0.0 ## N·m from the drivetrain (set each tick)
var brake_torque := 0.0 ## N·m available from service + parking brake (set each tick)
var clutch_cap := 0.0 ## slipping clutch: max torque it can put on this wheel (N·m)
var clutch_omega := 0.0 ## slipping clutch: wheel speed matching the engine (rad/s)
var clutch_torque := 0.0 ## torque the clutch actually put on the wheel last tick
var extra_inertia := 0.0 ## engine inertia reflected through the gearbox (driven wheels, clutch locked)
var skid := 0.0 ## 0..1, how far the tyre is past its grip


## Visual update (call from the physics tick; physics interpolation smooths it).
func update_visual() -> void:
	if node == null:
		return
	var roll := Basis(Vector3.RIGHT, spin)
	node.transform = Transform3D(Basis(Vector3.UP, visual_steer) * roll * base.basis,
		base.origin + Vector3(0.0, compression, 0.0))
