## Engine, automatic clutch and 12-speed gearbox (automatic or manual +/-) of the generic
## tractor unit. Generic diesel numbers – not the specification of any real engine.
## Each physics tick: pre_step() gives the drive torque and the engine inertia seen by the
## driven wheels; the wheels are solved; post_step() reads their speed back.
class_name TruckDrivetrain
extends RefCounted

signal gear_changed(gear: int)
signal engine_state_changed(state: String)

enum EngineState { OFF, CRANKING, RUNNING }

const RPM_TO_RAD := TAU / 60.0
const CRANK_TIME := 0.45 ## matches the supplied start recording (fires at ~0.4 s)

var c: VehicleConfig

# --- inputs
var throttle := 0.0 ## 0..1 (pedal)
var selector := "N" ## "P", "R", "N", "D"
var manual := false ## false = automatic shifting, true = +/- only

# --- state
var engine_state := EngineState.OFF
var rpm := 0.0
var gear := 0 ## -1 = reverse, 0 = neutral, 1..n
var shifting := false
var clutch_locked := false
var clutch_engage := 0.0
var engine_torque := 0.0 ## last net engine torque (N·m), for sound / HUD
var load := 0.0 ## 0..1 engine load, for sound / HUD
var limiter_active := false
var traction_factor := 1.0 ## ASR (anti-slip regulation): 1 = full torque, set by the vehicle
## Transmission retarder, 0..1 of retarder_torque. It works on the gearbox output shaft, so it brakes
## the driven wheels through the final drive whatever the clutch does, without wearing the service
## brakes. Automatic downhill speed control: with the accelerator released in a forward gear it comes
## in from retarder_set_kmh + retarder_start_kmh and is full retarder_band_kmh above that.
var retarder := 0.0
## Phase F: the driver's brake pedal (0..1, set by the vehicle each tick). The first part of the
## pedal also works the retarder (brake blending, c.retarder_brake_blend), as on trucks whose
## retarder comes in with the brake pedal before the service brakes do most of the work.
var brake_demand := 0.0
## Phase F: set by the vehicle while ABS is releasing a driven wheel: the retarder lets go too
## (it brakes the driven wheels and would otherwise keep them slipping).
var retarder_abs_cut := false
## Phase F second correction round: the most retarder torque per driven wheel (N·m at the wheel),
## set by the vehicle from the rear axle's load (VehicleConfig.retarder_grip_share). INF = no limit.
var retarder_wheel_limit := INF
## Direction change in progress: -1 = R selected while rolling forward, +1 = D selected while
## rolling backward, 0 = none. Neutral is held and the service brakes are applied
## (transition_brake, read by the vehicle) until the truck nearly stops; then the gear engages.
var direction_change := 0
var transition_brake := 0.0 ## 0..1 service-brake demand of the direction change

var _shift_timer := 0.0
var _shift_target := 0
var _since_shift := 10.0
var _crank_timer := 0.0
var _n_driven := 2
var _free_engine := false
var _dt := 1.0 / 60.0
var _tc_mult := 1.0 ## torque converter multiplication used this tick (1 = none / locked)


func _init(config: VehicleConfig) -> void:
	c = config


func gear_count() -> int:
	return c.gear_ratios.size()


func ratio_for(g: int) -> float:
	if g == 0:
		return 0.0
	if g < 0:
		return -c.reverse_ratio * c.final_drive
	return c.gear_ratios[g - 1] * c.final_drive


func total_ratio() -> float:
	return ratio_for(gear)


func gear_label() -> String:
	if shifting:
		return "%s→%s" % [_label(gear), _label(_shift_target)]
	return _label(gear)


func _label(g: int) -> String:
	if selector == "P":
		return "P"
	if g < 0:
		return "R"
	if g == 0:
		return "N"
	return str(g)


func is_running() -> bool:
	return engine_state == EngineState.RUNNING


# ------------------------------------------------------------------ engine on/off

func start_engine(instant := false) -> void:
	if engine_state != EngineState.OFF:
		return
	if instant:
		rpm = c.idle_rpm
		_set_engine(EngineState.RUNNING)
	else:
		_crank_timer = 0.0
		_set_engine(EngineState.CRANKING)


func stop_engine() -> void:
	if engine_state == EngineState.OFF:
		return
	clutch_locked = false
	_set_engine(EngineState.OFF)


func _set_engine(s: EngineState) -> void:
	engine_state = s
	engine_state_changed.emit(["off", "starting", "running"][s])


# ------------------------------------------------------------------ selector / shifting

## Returns false when the request is refused (P while rolling).
## R while rolling forward (or D while rolling backward) is accepted: it starts a direction
## change (see direction_change) instead of engaging the gear against the wheels.
func set_selector(s: String, speed_ms: float) -> bool:
	if s == selector:
		return true
	if s == "P" and absf(speed_ms) > 0.8:
		return false
	selector = s
	direction_change = 0
	var engage := c.direction_change_engage_kmh / 3.6
	if (s == "R" and speed_ms > engage) or (s == "D" and speed_ms < -engage):
		direction_change = -1 if s == "R" else 1
		_begin_shift(0)
		return true
	match s:
		"P", "N":
			_begin_shift(0)
		"R":
			_begin_shift(-1)
		"D":
			_begin_shift(_start_gear(speed_ms))
	return true


func shift_up() -> bool:
	if selector != "D" or gear < 1:
		return false
	var g := (_shift_target if shifting else gear) + 1
	if g > gear_count():
		return false
	if not manual:
		manual = true # pressing +/- in automatic switches to manual
	_begin_shift(g)
	return true


func shift_down(wheel_omega := 0.0) -> bool:
	if selector != "D" or gear < 1:
		return false
	var g := (_shift_target if shifting else gear) - 1
	if g < 1:
		return false
	# refuse a downshift that would over-rev the engine
	if absf(wheel_omega * ratio_for(g)) / RPM_TO_RAD > c.max_rpm * 1.02:
		return false
	if not manual:
		manual = true
	_begin_shift(g)
	return true


## Neutral and a gradual brake demand while the truck still rolls the old way; near standstill
## the requested gear engages (the brakes hold until it has), then the demand fades out.
func _update_direction_change(dt: float, speed_ms: float) -> void:
	var demand := 0.0
	if direction_change != 0:
		var against := -speed_ms * direction_change # > 0 while rolling the old way
		var engage := c.direction_change_engage_kmh / 3.6
		var target := -1 if direction_change < 0 else _start_gear(0.0)
		if against > engage:
			if not (shifting and _shift_target == 0) and gear != 0:
				_begin_shift(0)
			var base := lerpf(c.direction_change_brake, c.direction_change_brake_max, clampf(throttle, 0.0, 1.0))
			# gentler close to the stop, so the truck does not pitch when it comes to rest
			demand = base * clampf(against / 4.0, 0.25, 1.0)
		elif gear == target and not shifting:
			direction_change = 0 # engaged: release the brakes, the truck moves the new way
		else:
			if not (shifting and _shift_target == target):
				_begin_shift(target)
			demand = c.direction_change_brake * 0.4 # hold while the gear engages
	transition_brake = move_toward(transition_brake, demand, c.direction_change_brake_rate * dt)


func _start_gear(speed_ms: float) -> int:
	# Pick the lowest gear in which the engine stays above idle at this speed (min: start gear).
	var omega := absf(speed_ms) / c.wheel_radius
	var g := clampi(c.auto_start_gear, 1, gear_count())
	while g < gear_count() and omega * ratio_for(g) / RPM_TO_RAD > c.auto_up_rpm_light:
		g += 1
	return g


func _begin_shift(target: int) -> void:
	if target == gear and not shifting:
		return
	_shift_target = target
	shifting = true
	clutch_locked = false
	_shift_timer = c.shift_time if (gear != 0 and target != 0) else c.shift_time * 0.5
	_since_shift = 0.0


# ------------------------------------------------------------------ per tick

## Returns [drive torque per driven wheel (N·m), extra inertia per driven wheel (kg·m²),
##          clutch torque limit per driven wheel (N·m, slipping clutch), wheel speed the clutch pulls towards (rad/s)].
## wheel_omega: mean angular speed of the driven wheels (rad/s, + = forward).
func pre_step(dt: float, wheel_omega: float, speed_ms: float, braking: bool) -> Array:
	_since_shift += dt
	if shifting:
		_shift_timer -= dt
		if _shift_timer <= 0.0:
			shifting = false
			gear = _shift_target
			gear_changed.emit(gear)
	_update_direction_change(dt, speed_ms)
	if not manual and selector == "D" and not shifting and engine_state == EngineState.RUNNING:
		_auto_shift(wheel_omega, speed_ms, braking)

	# engine state
	if engine_state == EngineState.CRANKING:
		_crank_timer += dt
		rpm = lerpf(0.0, c.idle_rpm * 0.9, clampf(_crank_timer / CRANK_TIME, 0.0, 1.0))
		if _crank_timer >= CRANK_TIME:
			_set_engine(EngineState.RUNNING)

	var ratio := total_ratio()
	var in_rpm := wheel_omega * ratio / RPM_TO_RAD if ratio != 0.0 else 0.0
	var running := engine_state == EngineState.RUNNING
	var thr := throttle if running else 0.0
	# speed limiter (D) / reverse limiter
	limiter_active = false
	var lim := c.speed_limit_kmh if gear > 0 else c.reverse_limit_kmh
	var kmh := absf(speed_ms) * 3.6
	if gear != 0 and kmh > lim - 3.0:
		var k := clampf((lim - kmh) / 3.0, 0.0, 1.0)
		limiter_active = k < 1.0 and thr > k
		thr = minf(thr, k)
	thr *= traction_factor
	if shifting or direction_change != 0:
		thr = 0.0 # the gearbox control ignores the pedal while it changes gear or direction
	# idle governor
	if running:
		thr = maxf(thr, clampf((c.idle_rpm + 30.0 - rpm) / 60.0, 0.0, 1.0))
		if rpm > c.max_rpm:
			thr = 0.0
	var t_engine := _engine_torque(rpm, thr) if engine_state != EngineState.OFF else -_friction(rpm)
	engine_torque = t_engine
	load = clampf(thr, 0.0, 1.0)

	# clutch
	if gear == 0 or shifting or engine_state != EngineState.RUNNING:
		clutch_locked = false
		clutch_engage = 0.0
	elif clutch_locked:
		# open before the engine would stall, and when braking near idle speed
		if in_rpm < c.idle_rpm * 0.8 or (braking and throttle < 0.05 and in_rpm < c.idle_rpm * 1.3):
			clutch_locked = false
	else:
		if absf(in_rpm - rpm) < 40.0 and in_rpm > c.idle_rpm * 0.9 and not (braking and throttle < 0.05):
			clutch_locked = true
			rpm = in_rpm

	var eff := c.driveline_efficiency
	var t_ret := _retarder_wheel_torque(dt, speed_ms)
	if clutch_locked:
		clutch_engage = 1.0
		return [t_engine * ratio * eff / _n_driven + t_ret, c.engine_inertia * ratio * ratio / _n_driven, 0.0, 0.0]

	# slipping or open clutch: the clutch is a torque-limited link solved with the wheels
	# (TruckVehicle._solve_tyres pulls the driven wheels towards the engine speed with at most
	# this torque); the engine speed is integrated in post_step() with the torque that was used.
	_free_engine = true
	_tc_mult = 1.0
	var cap_wheel := 0.0
	var omega_sync := 0.0
	if gear != 0 and not shifting and engine_state == EngineState.RUNNING:
		var want := 0.0
		if throttle > 0.02:
			# launch control: engage more as the engine rises past the launch speed for this
			# throttle, so the clutch passes about the engine's torque and the rpm stays there
			var launch := c.idle_rpm + (c.launch_rpm - c.idle_rpm) * clampf(throttle, 0.0, 1.0)
			want = clampf((rpm - (launch - 150.0)) / 300.0, 0.0, 1.0)
		elif not braking:
			want = 0.12 # creep, like an automated truck gearbox
		clutch_engage = move_toward(clutch_engage, want, dt * 4.0)
		cap_wheel = clutch_engage * c.clutch_max_torque * absf(ratio) * eff / _n_driven
		omega_sync = rpm * RPM_TO_RAD / ratio
		# torque converter (automatic gearbox): multiplies the torque while it slips
		_tc_mult = torque_converter_mult(in_rpm)
		cap_wheel *= _tc_mult
	if shifting and engine_state == EngineState.RUNNING and _shift_target != 0:
		# rev-match towards the new gear
		var target_rpm := clampf(absf(wheel_omega * ratio_for(_shift_target)) / RPM_TO_RAD, c.idle_rpm, c.max_rpm)
		rpm = move_toward(rpm, target_rpm, 2500.0 * dt)
		_free_engine = false
	elif engine_state == EngineState.CRANKING:
		_free_engine = false
	_dt = dt
	return [t_ret, 0.0, cap_wheel, omega_sync]


## Retarder torque per driven wheel (N·m, against forward rolling); updates `retarder`.
func _retarder_wheel_torque(dt: float, speed_ms: float) -> float:
	var want := 0.0
	if c.retarder_torque > 0.0 and gear > 0 and selector == "D" and throttle < 0.05 and speed_ms > 1.0:
		var set_kmh := c.retarder_set_kmh if c.retarder_set_kmh > 0.0 else c.speed_limit_kmh
		var over := speed_ms * 3.6 - (set_kmh + c.retarder_start_kmh)
		want = clampf(over / maxf(c.retarder_band_kmh, 0.1), 0.0, 1.0)
	# brake blending: the retarder with the first part of the brake pedal (a forward gear, rolling)
	if c.retarder_torque > 0.0 and c.retarder_brake_blend > 0.0 and gear > 0 and selector == "D" \
			and speed_ms * 3.6 > c.retarder_blend_min_kmh and brake_demand > 0.02:
		want = maxf(want, clampf(brake_demand / c.retarder_brake_blend, 0.0, 1.0))
	if retarder_abs_cut:
		want = 0.0
	retarder = move_toward(retarder, want, dt / maxf(c.retarder_response, 0.01))
	if retarder <= 0.0:
		return 0.0
	# (Phase F) a hydrodynamic retarder's torque falls away at low shaft speed: nothing at walking
	# pace, its full torque from retarder_full_kmh (it cannot lock the wheels as the truck stops)
	var fade := smoothstep(c.retarder_zero_kmh, c.retarder_full_kmh, absf(speed_ms) * 3.6)
	return -minf(retarder * fade * c.retarder_torque * c.final_drive * c.driveline_efficiency / _n_driven, retarder_wheel_limit)


## After the wheels were solved. Clutch locked: the engine turns with the wheels. Otherwise the
## engine speed follows its own torque minus what the clutch passed to the wheels
## (clutch_wheel_torque: sum over the driven wheels, N·m at the wheels).
func post_step(wheel_omega: float, clutch_wheel_torque := 0.0) -> void:
	if clutch_locked:
		rpm = maxf(wheel_omega * total_ratio() / RPM_TO_RAD, 0.0)
		return
	if not _free_engine:
		return
	var ratio := total_ratio()
	var t_clutch := 0.0
	if ratio != 0.0:
		t_clutch = clutch_wheel_torque / (ratio * c.driveline_efficiency * _tc_mult)
	rpm += (engine_torque - t_clutch) / c.engine_inertia * _dt / RPM_TO_RAD
	rpm = maxf(rpm, 0.0)
	if engine_state == EngineState.RUNNING and rpm < c.stall_rpm:
		stop_engine()


## Torque converter multiplication at this turbine speed (gearbox input, rpm): the stall ratio
## with the turbine stopped, 1 from the coupling point. 1 without a converter.
func torque_converter_mult(turbine_rpm: float) -> float:
	if c.torque_converter_ratio <= 1.0 or rpm < 1.0:
		return 1.0
	var sr := clampf(absf(turbine_rpm) / rpm, 0.0, 1.0)
	return lerpf(c.torque_converter_ratio, 1.0, clampf(sr / c.torque_converter_coupling, 0.0, 1.0))


## Phase C: the config's engine or gearbox was changed (another gearbox may have fewer gears).
## A gear the new gearbox does not have becomes its top gear; a gear change in progress ends.
func on_config_changed() -> void:
	var n := gear_count()
	if shifting:
		shifting = false
		gear = _shift_target
	if gear > n:
		gear = n
		clutch_locked = false
	rpm = clampf(rpm, 0.0, c.max_rpm) if engine_state == EngineState.RUNNING else rpm
	gear_changed.emit(gear)


func _engine_torque(r: float, thr: float) -> float:
	return thr * _full_load(r) - (1.0 - thr) * _friction(r)


func _friction(r: float) -> float:
	return c.engine_friction + c.engine_friction_per_rpm * r if r > 1.0 else 0.0


func _full_load(r: float) -> float:
	var xs := c.torque_rpm
	var ys := c.torque_nm
	if r <= xs[0]:
		return ys[0] * clampf(r / xs[0], 0.0, 1.0)
	for i in range(1, xs.size()):
		if r <= xs[i]:
			return lerpf(ys[i - 1], ys[i], (r - xs[i - 1]) / (xs[i] - xs[i - 1]))
	return 0.0


func _auto_shift(wheel_omega: float, speed_ms: float, braking: bool) -> void:
	if gear < 1:
		return
	var n := gear_count()
	var up_rpm := lerpf(c.auto_up_rpm_light, c.auto_up_rpm_full, clampf(throttle, 0.0, 1.0))
	var down_rpm := c.auto_down_rpm + 250.0 * clampf(throttle, 0.0, 1.0)
	var cur := absf(wheel_omega * ratio_for(gear)) / RPM_TO_RAD
	if _since_shift < 1.0:
		return
	if absf(speed_ms) < 1.0 and gear > c.auto_start_gear and not clutch_locked:
		_begin_shift(c.auto_start_gear)
		return
	if clutch_locked and gear < n and cur > up_rpm and not braking:
		var next := absf(wheel_omega * ratio_for(gear + 1)) / RPM_TO_RAD
		if next > c.auto_down_rpm + 100.0:
			_begin_shift(gear + 1)
			return
	if gear > 1 and cur < down_rpm:
		var lower := absf(wheel_omega * ratio_for(gear - 1)) / RPM_TO_RAD
		# (phase C) no downshift into a gear the upshift rule would leave at once (gearboxes with
		# big steps: the 6-speed automatic); near idle it still goes down
		var would_hunt := lower >= up_rpm and cur > c.idle_rpm * 1.25
		if lower < c.max_rpm * 0.95 and (clutch_locked or gear > c.auto_start_gear) and not would_hunt:
			_begin_shift(gear - 1)
