## Tuning values for the driving simulation of the generic tractor unit.
## All numbers are generic heavy-truck values chosen for plausible behaviour; they are NOT the
## specification of any real truck (in particular not of a Scania S 770).
## Units: SI (kg, m, s, N, N·m). Truck frame: +Z forward, +X left, +Y up.
class_name VehicleConfig
extends Resource

@export_group("Body")
## Mercedes 6x4 (17 Dec 2026): the second driven rear axle with its twin wheels, hubs and brakes adds
## about 0.8 t (the 4x2 Scania: 8200 kg); the centre of mass keeps ~60 % of the weight on the front
## axle (the Scania: z -0.49 with the 3.642 m wheelbase); the pitch / yaw inertia grow with the
## longer frame (the Scania: 29000 / 30000 / 9000).
@export var mass := 9000.0 ## unladen 6x4 tractor unit
@export var center_of_mass := Vector3(0.0, 1.1, -0.62) ## ~60 % of the weight on the front axle
@export var inertia := Vector3(36000.0, 37000.0, 9500.0) ## pitch (X), yaw (Y), roll (Z)
@export var drag_area := 5.4 ## Cd · A (m²)
@export var rolling_resistance := 0.007

@export_group("Geometry")
## Physical wheel positions, independent of the 3D model (TruckModel fits the model to these).
## Values measured on the Scania S730 model scaled to the 0.52 m tyre radius (scale 1.2287):
## wheelbase 3.642 m, front track 2.049 m, rear track 1.794 m between the centres of the twin tyres.
## (The original tractor unit: wheelbase 3.60 m, track 2.19 m on both axles.)
## Mercedes 6x4 (default since 17 Dec 2026): measured on the user's Mercedes truck model scaled to
## the 0.52 m tyre radius (scale 0.963): front axle to the middle of the rear tandem 3.977 m, the two
## rear axles 1.290 m apart, front track 2.109 m, rear track 1.795 m (twin tyre centres).
## The Scania 4x2 values were: wheelbase 3.642, front track 2.049, rear track 1.794, one rear axle.
@export var front_axle_z := 0.95 ## front axle, metres ahead of the truck origin
## Front axle to the rear axle (4x2) or to the middle of the rear tandem (6x4): the steering
## (Ackermann, turn radius) uses this, as for a real tandem.
@export var wheelbase := 3.977
@export var front_track := 2.109
@export var rear_track := 1.795
## Number of driven rear axles: 2 = 6x4 tandem (Mercedes), 1 = 4x2 (the Scania models).
@export_range(1, 2) var rear_axles := 2
@export var tandem_spacing := 1.290 ## distance between the two rear axles (6x4)
## How much of the tandem's geometric scrub the rear tyres feel in a turn (0..1). A rigid tandem
## (1.0) fights itself in every turn: at full lock (R 5.7 m) each axle sits at about 6° of slip, at
## the grip peak of this tyre curve, and the rear slid out at walking pace. Real tandems give way
## through tyre and suspension compliance; 0.3 keeps 30 % of the scrub (about 2° at full lock).
@export_range(0.0, 1.0) var tandem_scrub := 0.3
## The two rear axles share their load per side (load-equalising tandem suspension, see
## TruckVehicle._equalise_tandem). false = each axle's springs alone (A/B tests).
@export var tandem_equalise := true
## The physics geometry above is kept for every model (the visual model is fitted to it); the
## "scania_interior" model as modelled: wheelbase ~3.72 m, front track ~2.07 m, rear ~1.81 m.
## "scania_interior" (Scania Truck+Interior, with driver's cab, CC BY 4.0), "scania_s730" (Scania
## S730 2-Axle 2016, CC BY 4.0, backup) or "tractor_unit" (original model, backup).
## "mercedes_actros" (default): the user's Mercedes 6x4 truck (3 axles) outside, with the Scania
## cab's dashboard, live instruments, steering wheel and seats inside (MercedesModel).
@export_enum("mercedes_actros", "scania_interior", "scania_s730", "tractor_unit") var visual_model := "mercedes_actros"
## Cab textures of the "scania_interior" model (visual only): "v2" = Scania Cabin Textures V2 (the
## darker interior atlas on the 11 INT_* parts only + instrument cluster, GPS screen and control panel
## on the dashboard); "original" = the model's own atlas, no panels (as in phase 2). The original
## image files are kept either way; the exterior always uses its original textures.
@export_enum("v2", "original") var cabin_textures := "v2"

@export_group("Suspension")
@export var travel_up := 0.12 ## bump travel from the model's ride height
@export var travel_down := 0.16 ## rebound travel
@export var front_frequency := 1.6 ## natural frequency, Hz
@export var rear_frequency := 1.5
@export var damping_ratio := 0.38
## Anti-roll bars, N/m of left/right compression difference. Phase F (15 Dec 2026): 90000 / 70000
## gave 2.7° of body roll per g (1.6° at the 0.62 g limit): the cab, which here moves with the
## chassis, hardly leaned in a curve. 30000 / 20000: about 3.6 °/g (lean visible from the cab,
## the truck still flat enough at the grip limit).
@export var anti_roll_front := 30000.0
@export var anti_roll_rear := 20000.0
@export var bump_stop_rate := 900000.0 ## N/m beyond travel_up
## Phase F, 3rd correction round: the wheel load acts along the road's normal at the contact (as the
## ground pushes on a tyre), not along the body's up axis. With the body axis, the roll of the body
## in a curve tilted the load outward: a sideways force of load × sin(roll) pushed the truck out of
## every curve (0.84 g of tyre side force gave 0.79 g of turn at the grip limit), and a diving nose
## pushed it forward under braking. false = as before (A/B tests).
@export var load_along_ground_normal := true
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
## Phase F: grip of a braked tyre that slides (locks), as a share of its peak grip; the drop starts
## at slide_slip_start of braking slip and is complete at slide_slip_full. ABS keeps the slip below
## the start in normal braking (only without ABS, or past what ABS can do, does a tyre slide).
@export_range(0.5, 1.0) var grip_slide_factor := 0.85
@export var slide_slip_start := 0.25
@export var slide_slip_full := 0.8
@export var front_wheel_inertia := 18.0
@export var rear_wheel_inertia := 32.0 ## dual wheels

@export_group("Steering")
@export var max_steer_deg := 35.0
## Full steering input is limited, as speed rises, to the angle that gives this lateral
## acceleration plus the extra tyre slip angle it needs (keeps a full-lock swipe on a touchscreen
## from spinning the truck at speed). 0.6 before the device test; 0.7 with the full front slip
## angle reached 0.8 g and failed the lane-change and braking-in-a-turn tests, so 0.66.
## Phase F 3rd correction round: 0.66 -> 0.8. Measured (--physfonly=corner, steady input held): with
## 0.66 the normal range was spread over the whole wheel, so 70 % of the wheel gave only 0.46 g at
## 90 km/h, 70–90 % jumped to 0.75 g and the last 10 % only pushed the front tyres past their peak
## (11° slip, no more turn). With 0.8 (and the over-limit below from 80 %, +4°) the response grows
## evenly: 25/50/70/85/100 % → 0.24/0.47/0.61/0.72/0.84 g at 90 km/h, full input at the front
## tyres' peak (8° slip). The grip limit is the tyres' (front axle 100 % used), not this value.
@export var max_lateral_g := 0.8
## Response curve at speed: while the speed limit above is active, steering input u gives
## 1 - (1 - |u|)^this of the limited angle instead of |u| (1 = linear).
## Scania phase: 1.0 (was 2.5). Measured with 2.5: at 80–90 km/h 27° of touch-wheel rotation already
## gave 0.16 g and 68° gave 0.34 g, while the second half of the wheel added only 0.52 → 0.61 g (a
## twitchy centre and a dead end: not progressive). Linear: 68° → 0.18 g, 135° → 0.34 g, 202° →
## 0.49 g, full → 0.61 g; a 3.5 m lane change at 90 km/h takes about 100° of touch rotation.
@export_range(1.0, 4.0) var high_speed_response := 1.0
## Phase F correction (the player: "at speed I turn the wheel fully and the truck goes straight off
## the road"): the normal range above ends at the angle for max_lateral_g, which on the map's tight
## curves was less than the curve's own geometric angle (R 60 m at 80 km/h: 3.44° at full input,
## the curve needs 3.47° before any tyre slip). The last part of the input (from
## steer_overlimit_from) now turns the wheels up to this many degrees further (front tyre slip
## towards its peak, about 9.6° for the lateral curve below), never past max_steer_deg. Below that
## point of the input nothing changes (lane changes, normal curves).
## Phase F 3rd correction round: 8° from 70 % -> 4° from 80 % (with max_lateral_g 0.8 the normal
## range already reaches 0.72 g; 4° more brings the front tyres to their peak, 8° went 3° past it).
@export var steer_overlimit_deg := 4.0
@export_range(0.3, 0.95) var steer_overlimit_from := 0.8
## Progressive input (exponential curve, as on game wheels and RC radios): steering input u gives
## (1 - e)·|u| + e·|u|³ of the allowed angle, e from steer_expo_low (up to steer_rate_low_kmh) to
## steer_expo_high (from steer_rate_high_kmh). Centre gain 1 - e; full lock is unchanged (parking).
## 0.5 at low speed: a quarter of the touch wheel (68°) gives 4.7° of road wheel instead of 8.8°.
@export_range(0.0, 0.9) var steer_expo_low := 0.5
@export_range(0.0, 0.9) var steer_expo_high := 0.0
## Road-wheel degrees per second, up to steer_rate_low_kmh. Scania phase: 30 (was 40; heavy-truck
## power steering at parking speed is about 25–30 °/s: full lock from the centre in 1.2 s).
@export var steer_rate_deg := 30.0
## Steering gets slower with speed (power steering on a heavy truck): the road-wheel rate falls from
## steer_rate_deg at steer_rate_low_kmh to steer_rate_high_deg at steer_rate_high_kmh (smoothstep).
## At 80 km/h full lock is about 3.4°, so 10 °/s still reaches it in about a third of a second.
@export var steer_rate_high_deg := 10.0
@export var steer_rate_low_kmh := 20.0
@export var steer_rate_high_kmh := 80.0
## While braking, the speed limit on the steering angle (max_lateral_g) may open only this fast
## (°/s of road wheel) above 30 km/h, rising to steer_rate_deg at 10 km/h (so a junction can still
## be taken right after braking). Without it, a steering wheel held still in a curve turned the
## road wheels further as the speed fell (3.4° → 35° from 80 km/h to a stop) and the truck swung
## into the curve. Phase F 2nd correction round: 0.5 -> 3 °/s. At 0.5 °/s a part input stayed
## where it was at the start of the braking (brake 50 % from 90 km/h, input 0.5: 1.8° at 30 km/h,
## 6.3° without braking): braking into a curve the truck hardly turned. At 3 °/s the angle follows
## the speed down to ~50 km/h and reaches 4.1° at 30 km/h, still without the swing into the curve.
@export var steer_open_rate_braking_deg := 3.0
## Phase F, 2nd correction round: full steering input still reaches the full angle of the current
## speed while braking (the hold above applies to part inputs only). false = as before (A/B tests).
@export var steer_full_while_braking := true
## Cabin steering wheel / road-wheel angle (display only: the physics steers the road wheels).
## Heavy trucks: about 20:1 (17–24:1); with max_steer_deg 35 the wheel turns 700° each way, about
## 3.9 turns lock to lock (was 18).
@export var steering_ratio := 20.0
## Cabin steering wheel smoothing (display only, s): a critically damped follower of
## -steer_angle × steering_ratio, so the wheel eases in and out of a turn and settles on the centre
## without the corners of the rate-limited road-wheel angle. Steady state is exact; while the angle
## changes at a constant rate the wheel trails by about rate × this time. 0 = no smoothing.
@export_range(0.0, 0.2) var steering_wheel_smooth_s := 0.05

@export_group("Visual steering")
## Display only (physics, Ackermann and the cabin steering wheel are unchanged): the 3D front wheels
## show the physical angle × this factor at speed, so steering is visible on a phone at 70–90 km/h.
## Clamped to TruckVehicle.MAX_VISUAL_STEER_GAIN (2.5).
## Phase F (15 Dec 2026): 1.0, the 3D wheels show the physics angle at every speed (was 2.0: at
## 90 km/h they showed 5.6° while the tyres steered 2.8°).
@export_range(1.0, 2.5) var visual_steer_gain := 1.0
@export var visual_steer_start_kmh := 50.0 ## at or below: the wheels show the true angle
@export var visual_steer_full_kmh := 70.0 ## full visual_steer_gain from here (smoothstep in between)

@export_group("Engine")
## rpm -> full-load torque (N·m). Generic heavy diesel curve.
## Phase C (14 Dec 2026): the defaults are the stock engine of the workshop catalogue ("L6 450",
## 450 hp / 2200 N·m), built by Powertrain.engine() like every other engine: full torque from
## 1100 rpm to 1437 rpm, then constant power (331 kW) to the 1900 rpm rated speed, governor
## fall to 0 at 2250 rpm. The game puts the fitted engine here (Powertrain.apply); this curve is
## what the stand-alone driving scene and its tests use.
## Before phase C: [500, 800, 1000, 1400, 1700, 2000, 2200] rpm, [960, 1650, 2100, 2200, 1800,
## 1350, 0] N·m (peak 325 kW = 441 hp at 1525 rpm).
@export var torque_rpm := PackedFloat32Array([500.0, 800.0, 1000.0, 1100.0, 1436.6, 1500.0, 1600.0, 1700.0, 1800.0, 1900.0, 2250.0])
## Peak 2200 N·m at 1000 rpm, about 320 kW at 1700 rpm (8 Dec 2026, the owner: acceleration
## too weak; was 1800 N·m / 242 kW, 0–80 km/h in 20.4 s and only 88 km/h after 23 s): a 13-litre
## truck diesel's curve. 0–80 km/h about 16 s for the tractor alone; above that the air drag
## makes every km/h harder to gain.
@export var torque_nm := PackedFloat32Array([960.0, 1650.0, 2100.0, 2200.0, 2200.0, 2107.0, 1975.4, 1859.2, 1755.9, 1663.5, 0.0])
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
## Torque converter of an automatic gearbox (phase C): stall torque ratio while the converter slips
## (pulling away), falling to 1 at torque_converter_coupling (turbine / pump speed); then it locks up
## like the clutch. 0 = no converter (a dry clutch, the automated gearboxes).
@export var torque_converter_ratio := 0.0
@export_range(0.5, 0.95) var torque_converter_coupling := 0.85
@export var clutch_max_torque := 2700.0 ## at the gearbox input (2500 with the 1800 N·m engine; 3100 gave a 26–31 m/s³ jerk pulling away from rolling backwards); pulling away in 1st stays within the jerk limit
@export var launch_rpm := 1200.0 ## engine speed the automatic clutch holds while pulling away at full throttle
@export var shift_time := 0.7 ## torque interruption of an automated truck gearbox (was 0.45 s; 0.9 s nearly stopped the truck on an 8 % hill start)
@export var auto_up_rpm_light := 1250.0 ## upshift point at light throttle
@export var auto_up_rpm_full := 1850.0 ## upshift point at full throttle
@export var auto_down_rpm := 950.0
@export var auto_start_gear := 1 ## was 2; with the lower F4 torque 2nd lugged after the clutch locked and the gearbox fell back to 1st (2-1-2 hunting), and hill starts were slow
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
## Balanced for the unladen tractor (60 % of the weight on the front axle; more of it under
## braking): with 13000 N·m the rear tyres used all their grip on a straight stop and the truck
## spun when braking in a curve (F2: 52° of side slip in a R 250 m curve).
@export var brake_torque_front := 10500.0 ## per wheel, N·m (was 11000)
@export var brake_torque_rear := 5000.0 ## per wheel, N·m (was 13000)
@export var brake_lag := 0.18 ## air-brake pressure time constant, s
@export var parking_brake_torque := 16000.0 ## rear wheels
@export var abs_enabled := true
## ABS keeps the side grip a tyre is using in a turn: the brake torque is limited to the grip left
## in the friction circle after the side force of the last tick, times this factor (1.05 = the
## earlier straight-line cap).
@export var abs_grip_factor := 1.05
## Phase F, second correction round (the player: "the truck slides instead of slowing down in a
## controlled way"). Load-sensing brake distribution (EBS / ALB valve), as on every truck: the
## pressure each wheel gets follows the load on it, so no wheel is asked for more than ebs_grip_use
## of the grip its load gives. On the unladen tractor the rear axle carries only ~40 % of the weight
## and loses part of it under braking; with fixed torques and the retarder on top, half the braking
## went to the light rear axle (front share 47–56 % in normal and progressive stops) and on the
## map's −9.7 % downhill a progressive stop from 82–91 km/h ran the tyres at 8–9 % slip above
## 10 km/h with the rear stepping out (rear slip angle 1.2–1.3°, body slip 0.7–0.8°). With it: front
## share 63–73 %, slip ≤ 5 %, rear slip angle ≤ 0.6° (`--brakemeasure`). The brake force is not
## raised anywhere: brake_torque_front / _rear stay the most a wheel can get.
@export var ebs_load_sensing := true
@export_range(0.5, 1.0) var ebs_grip_use := 0.8
## time constant of the load each wheel's brake follows (s): the valve follows the axle load, not
## every bump of the road
@export var ebs_load_tau := 0.12
## The retarder brakes the rear axle only: it may use at most this share of the rear tyres' grip
## budget (ebs_grip_use × grip × load), the service brake adds what the pedal asks beyond it.
@export_range(0.1, 1.0) var retarder_grip_share := 0.35

@export_group("Retarder")
## Hydraulic transmission retarder on the gearbox output (N·m there; × final drive at the axle).
## Automatic downhill speed control with the accelerator released: comes in at
## retarder_set_kmh + retarder_start_kmh, full retarder_band_kmh higher. 0 = no retarder.
@export var retarder_torque := 2500.0
## The downhill speed the retarder holds with the pedals released (it was the speed limit, 90 km/h,
## before the limit became a separate setting). 0 = the speed limit.
@export var retarder_set_kmh := 90.0
@export var retarder_start_kmh := 0.5
@export var retarder_band_kmh := 2.5
@export var retarder_response := 0.6 ## s from off to full
## Phase F: brake blending. The first part of the brake pedal also works the retarder: full at this
## share of the pedal (0 = the retarder only works automatically downhill). Not below
## retarder_blend_min_kmh (it has no effect when slow) and never while ABS releases a driven wheel.
@export_range(0.0, 1.0) var retarder_brake_blend := 0.3
@export var retarder_blend_min_kmh := 8.0
## Phase F: the retarder's torque fades with speed below retarder_full_kmh, to nothing at
## retarder_zero_kmh (a hydrodynamic retarder works with the oil flow of its rotor).
@export var retarder_zero_kmh := 5.0
@export var retarder_full_kmh := 25.0
## Phase F: the retarder is cut while the driven (rear) tyres slide sideways more than this (stability control)
@export var retarder_cut_slip_deg := 2.0

@export_group("Limits")
## Top-speed ceiling in D (8 Dec 2026, the owner: the truck seemed stuck near 80–90 km/h; the cause
## was this limiter at 90 km/h, which starts closing the throttle 3 km/h before it). Now a
## configurable testing ceiling: the engine, gears and air drag decide how fast the truck really
## goes; set 90 for a European truck's legal limiter.
@export var speed_limit_kmh := 120.0
@export var reverse_limit_kmh := 12.0


## Number of axles (front + rear).
func axle_count() -> int:
	return 1 + rear_axles


## Z (truck frame, metres) of axle `axle`: 0 = front, 1.. = rear axles from front to back.
func axle_z(axle: int) -> float:
	if axle == 0:
		return front_axle_z
	var mid := front_axle_z - wheelbase
	if rear_axles < 2:
		return mid
	return mid + tandem_spacing * (0.5 - float(axle - 1))


## Physical wheel centre (truck frame) of the wheel on `axle`, left or right.
func wheel_centre(axle: int, left: bool) -> Vector3:
	var track := front_track if axle == 0 else rear_track
	return Vector3(track * 0.5 * (1.0 if left else -1.0), wheel_radius, axle_z(axle))


## The 4x2 geometry of the Scania models (used when visual_model is one of them: their 3D models
## have four wheels). The physics then is exactly the one tuned before the Mercedes.
func use_scania_geometry() -> void:
	wheelbase = 3.642
	front_track = 2.049
	rear_track = 1.794
	rear_axles = 1
	mass = 8200.0
	center_of_mass = Vector3(0.0, 1.1, -0.49)
	inertia = Vector3(29000.0, 30000.0, 9000.0)
