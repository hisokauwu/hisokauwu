## Tuning values for the driving simulation of the generic tractor unit.
## All numbers are generic heavy-truck values chosen for plausible behaviour; they are NOT the
## specification of any real truck (in particular not of a Scania S 770).
## Units: SI (kg, m, s, N, N·m). Truck frame: +Z forward, +X left, +Y up.
class_name VehicleConfig
extends Resource

@export_group("Body")
@export var mass := 8200.0 ## unladen 4x2 tractor unit
@export var center_of_mass := Vector3(0.0, 1.1, -0.49) ## gives ~60 % of the weight on the front axle
@export var inertia := Vector3(29000.0, 30000.0, 9000.0) ## pitch (X), yaw (Y), roll (Z)
@export var drag_area := 5.4 ## Cd · A (m²)
@export var rolling_resistance := 0.007

@export_group("Suspension")
@export var travel_up := 0.12 ## bump travel from the model's ride height
@export var travel_down := 0.16 ## rebound travel
@export var front_frequency := 1.6 ## natural frequency, Hz
@export var rear_frequency := 1.5
@export var damping_ratio := 0.38
@export var anti_roll_front := 90000.0 ## N/m of left/right compression difference
@export var anti_roll_rear := 70000.0
@export var bump_stop_rate := 900000.0 ## N/m beyond travel_up
@export var force_height := 0.35 ## tyre forces act this far above the contact (roll-centre approx.)

@export_group("Tyres")
@export var wheel_radius := 0.52
@export var grip := 0.9 ## friction coefficient, dry asphalt
@export var rear_grip_factor := 1.15 ## twin rear tyres: larger contact patch
@export var lateral_b := 14.0 ## simplified Pacejka: F = μN · sin(C · atan(B · α))
@export var lateral_c := 1.35
## Share of the grip a tyre keeps for cornering while it drives or brakes hard (combined slip).
## 0 = the old behaviour: a tyre at its drive/brake limit had no side grip left and slid away.
@export_range(0.0, 1.0) var lateral_reserve := 0.6
@export var front_wheel_inertia := 18.0
@export var rear_wheel_inertia := 32.0 ## dual wheels

@export_group("Steering")
@export var max_steer_deg := 35.0
## Full steering input is limited, as speed rises, to the angle that gives this lateral
## acceleration plus the extra tyre slip angle it needs (keeps a full-lock swipe on a touchscreen
## from spinning the truck at speed). 0.6 before the device test; 0.7 with the full front slip
## angle reached 0.8 g and failed the lane-change and braking-in-a-turn tests, so 0.66.
@export var max_lateral_g := 0.66
## Response curve at speed: while the speed limit above is active, steering input u gives
## 1 - (1 - |u|)^this of the limited angle instead of |u| (1 = linear). Full lock is unchanged;
## a part turn of the touch wheel gives a usable angle on the highway (with the linear
## mapping a quarter turn gave only 0.4° at 90 km/h). Not used at low speed, where the limit is off.
@export_range(1.0, 4.0) var high_speed_response := 2.5
@export var steer_rate_deg := 40.0 ## road-wheel degrees per second
@export var steering_ratio := 18.0 ## steering-wheel / road-wheel angle

@export_group("Visual steering")
## Display only (physics, Ackermann and the cabin steering wheel are unchanged): the 3D front wheels
## show the physical angle × this factor at speed, so steering is visible on a phone at 70–90 km/h.
## Clamped to TruckVehicle.MAX_VISUAL_STEER_GAIN (2.5).
@export_range(1.0, 2.5) var visual_steer_gain := 2.0
@export var visual_steer_start_kmh := 50.0 ## at or below: the wheels show the true angle
@export var visual_steer_full_kmh := 70.0 ## full visual_steer_gain from here (smoothstep in between)

@export_group("Engine")
## rpm -> full-load torque (N·m). Generic heavy diesel curve.
@export var torque_rpm := PackedFloat32Array([500.0, 800.0, 1000.0, 1400.0, 1700.0, 2000.0, 2200.0])
@export var torque_nm := PackedFloat32Array([1200.0, 2100.0, 2500.0, 2500.0, 2250.0, 1800.0, 0.0])
@export var idle_rpm := 600.0
@export var max_rpm := 2100.0 ## governor cut-off
@export var stall_rpm := 350.0
@export var engine_inertia := 3.5 ## engine + flywheel, kg·m²
@export var engine_friction := 90.0 ## N·m at idle (engine braking grows with rpm)
@export var engine_friction_per_rpm := 0.09

@export_group("Transmission")
@export var gear_ratios := PackedFloat32Array([14.93, 11.64, 9.02, 7.04, 5.4, 4.21, 3.54, 2.76, 2.14, 1.67, 1.28, 1.0])
@export var reverse_ratio := 13.0
@export var final_drive := 2.85
@export var driveline_efficiency := 0.92
@export var clutch_max_torque := 3500.0 ## at the gearbox input
@export var launch_rpm := 1200.0 ## engine speed the automatic clutch holds while pulling away at full throttle
@export var shift_time := 0.45
@export var auto_up_rpm_light := 1250.0 ## upshift point at light throttle
@export var auto_up_rpm_full := 1850.0 ## upshift point at full throttle
@export var auto_down_rpm := 950.0
@export var auto_start_gear := 2
## Direction change while rolling: R selected while moving forward (or D while rolling back).
## The gearbox goes to neutral at once, the service brakes are applied gradually with this
## demand (0..1, through the normal air-brake lag and ABS) until the truck is below
## direction_change_engage_kmh, then the new gear engages and the brake demand fades out.
## Pressing the accelerator meanwhile raises the demand towards direction_change_brake_max.
@export_range(0.0, 1.0) var direction_change_brake := 0.3
@export_range(0.0, 1.0) var direction_change_brake_max := 0.45
@export var direction_change_engage_kmh := 2.0
@export var direction_change_brake_rate := 1.0 ## demand change per second (ramp in and out)

@export_group("Brakes")
@export var brake_torque_front := 11000.0 ## per wheel, N·m
@export var brake_torque_rear := 13000.0
@export var brake_lag := 0.18 ## air-brake pressure time constant, s
@export var parking_brake_torque := 16000.0 ## rear wheels
@export var abs_enabled := true

@export_group("Limits")
@export var speed_limit_kmh := 90.0
@export var reverse_limit_kmh := 12.0
