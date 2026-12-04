## Driver assistance on the input side: it only shapes the accelerator and brake commands the
## driver gives, so the vehicle physics and drivetrain are unchanged.
##  * Cruise control: holds the speed it was set at (D, engine running, ≥ 15 km/h). Braking, the
##    parking brake, leaving D or stopping the engine switch it off; pressing GAS harder overrides.
##  * Hill-hold: after stopping with the brake in D or R, releasing the brake keeps the truck braked
##    for up to 2 s or until GAS is pressed, so it does not roll back on a hill start.
class_name DriverAssists
extends RefCounted

const CRUISE_MIN_KMH := 15.0
const HOLD_TIME := 2.0
const HOLD_BRAKE := 0.55

var cruise_on := false
var cruise_kmh := 0.0
var hill_hold_enabled := true
var hill_hold_active := false
var message := "" ## last notice for the driver (read and cleared by VehicleInput)

var _i := 0.0
var _armed := false
var _hold_t := 0.0


func toggle_cruise(truck: TruckVehicle) -> void:
	if cruise_on:
		cruise_on = false
		message = "Cruise control off"
		return
	var d := truck.drivetrain
	var v := truck.speed_kmh()
	if not d.is_running() or d.selector != "D" or v < CRUISE_MIN_KMH:
		message = I18n.t("Cruise control: drive in D above %d km/h") % roundi(CRUISE_MIN_KMH)
		return
	cruise_on = true
	cruise_kmh = roundf(v)
	_i = 0.25 # roughly the throttle that holds a steady speed on the flat
	message = I18n.t("Cruise control set: %d km/h") % roundi(cruise_kmh)


func toggle_hill_hold() -> void:
	hill_hold_enabled = not hill_hold_enabled
	hill_hold_active = false
	_armed = false
	message = "Hill-hold on" if hill_hold_enabled else "Hill-hold off"


func reset() -> void:
	cruise_on = false
	hill_hold_active = false
	_armed = false


## Returns the [throttle, brake] to send to the truck.
func apply(truck: TruckVehicle, delta: float, thr: float, brk: float) -> Vector2:
	var d := truck.drivetrain
	var v := truck.speed_kmh()
	if cruise_on:
		if brk > 0.05 or truck.handbrake or d.selector != "D" or not d.is_running():
			cruise_on = false
			message = "Cruise control off"
		else:
			var err := cruise_kmh - v
			_i = clampf(_i + err * 0.06 * delta, 0.0, 1.0)
			thr = maxf(thr, clampf(0.25 * err + _i, 0.0, 1.0))
	var can_hold := hill_hold_enabled and d.is_running() and (d.selector == "D" or d.selector == "R") and not truck.handbrake
	if not can_hold:
		_armed = false
		hill_hold_active = false
	else:
		if brk > 0.2 and absf(v) < 0.5:
			_armed = true
			hill_hold_active = false
		elif _armed and brk <= 0.05:
			_armed = false
			hill_hold_active = true
			_hold_t = 0.0
		if hill_hold_active:
			_hold_t += delta
			if thr > 0.1 or _hold_t > HOLD_TIME or absf(v) > 2.0:
				hill_hold_active = false
			else:
				brk = maxf(brk, HOLD_BRAKE)
	return Vector2(thr, brk)
