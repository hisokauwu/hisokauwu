## Phase C (14 Dec 2026): the mechanical data of every engine and gearbox of the catalogue, and
## how the fitted ones are put into the truck's VehicleConfig (the values the drivetrain reads
## every physics tick: torque curve, governor, engine braking, gear ratios, shift time, torque
## converter, retarder, speed limiter). Nothing else of the truck is changed (steering,
## suspension, brakes, tyres, mass and camera stay as they are).
##
## Generic engines: the catalogue gives each one its power (hp) and peak torque (N·m); the curve
## is built from them the same way for every engine of a family (estimates, not the data of any
## real engine):
##   * rising torque from idle to the start of the plateau (the family's low-speed shape);
##   * full torque from there until torque × speed reaches the rated power;
##   * constant power from that speed up to the rated speed (torque = power / speed);
##   * the governor's fall to zero torque above the rated speed (cut-off at max_rpm).
## Engine braking (the engine's friction with the pedal released) and the inertia grow with the
## square root of the peak torque (a bigger engine drags more): exactly the project values for
## the stock 450 hp engine.
class_name Powertrain
extends RefCounted

const HP_TO_W := 735.49875 ## metric horsepower (CV)
const RPM_TO_RAD := TAU / 60.0
const STOCK_TORQUE_NM := 2200.0 ## the stock engine: the scale of the per-engine values below

## Speed limiter (the player's setting; saved with the game): 120 km/h by default.
const LIMITER_DEFAULT_KMH := 120.0
const LIMITER_MIN_KMH := 40.0
const LIMITER_MAX_KMH := 180.0
const LIMITER_STEP_KMH := 5.0

## Low-speed torque shape [rpm, share of the peak torque] up to the start of the plateau, the
## rated speed (end of constant power), the speed where the governor has cut the torque to zero,
## the governor cut-off (max_rpm) and the automatic gearbox's shift points for the family.
const FAMILIES := {
	"inline6": {
		"low": [[500.0, 960.0 / 2200.0], [800.0, 1650.0 / 2200.0], [1000.0, 2100.0 / 2200.0], [1100.0, 1.0]],
		"rated_rpm": 1900.0, "zero_rpm": 2250.0, "max_rpm": 2100.0, "inertia": 3.5,
		"launch_rpm": 1200.0, "up_light": 1250.0, "up_full": 1850.0, "down": 950.0,
	},
	# big V8: more torque low down, full torque earlier, a slightly lower governor
	"v8": {
		"low": [[500.0, 0.48], [800.0, 0.82], [950.0, 1.0]],
		"rated_rpm": 1900.0, "zero_rpm": 2200.0, "max_rpm": 2050.0, "inertia": 4.4,
		"launch_rpm": 1100.0, "up_light": 1150.0, "up_full": 1800.0, "down": 900.0,
	},
}

## Gearbox data not in the catalogue (the ratios and the torque limit are there).
## reverse: reverse ratio (the 12-speed direct: the project value; the others ESTIMATED);
## shift_time: torque interruption of a gear change (automated manual gearboxes 0.6–0.7 s; the
## automatic changes under load in 0.25 s); tc_ratio: torque converter stall ratio (0 = none, a
## dry clutch); kind: "automated" (automated manual: automatic or +/-) or "automatic" (planetary
## automatic with torque converter; +/- holds a gear the same way); down_rpm: the automatic
## shifting's downshift speed when the gearbox needs its own (the 6-speed's steps are about 1.5–2:
## after an upshift the engine drops to about 900 rpm, which the converter accepts).
const GEARBOXES := {
	"gb_12_direct": {"reverse": 13.0, "shift_time": 0.7, "tc_ratio": 0.0, "kind": "automated"},
	"gb_12_overdrive": {"reverse": 10.1, "shift_time": 0.7, "tc_ratio": 0.0, "kind": "automated"},
	"gb_16_overdrive": {"reverse": 10.2, "shift_time": 0.6, "tc_ratio": 0.0, "kind": "automated"},
	"gb_6_auto": {"reverse": 4.8, "shift_time": 0.25, "tc_ratio": 1.9, "kind": "automatic", "down_rpm": 800.0},
}

## The axle (final drive) is not a catalogue part: every gearbox drives the same axle.
const FINAL_DRIVE := 2.85
const STOCK_CLUTCH_NM := 2700.0
const STOCK_FRICTION := 90.0
const STOCK_FRICTION_PER_RPM := 0.09


## Every engine's data: {"id", "name", "hp", "torque_nm", "family", "rpm": PackedFloat32Array,
## "nm": PackedFloat32Array, "max_rpm", "peak_kw", "peak_kw_rpm", "plateau": [from, to], ...}.
static func engine(id: String) -> Dictionary:
	var it := TruckCatalog.get_item(id)
	if it == null or it.slot != "engine":
		return {}
	var fam: Dictionary = FAMILIES[str(it.specs["family"])]
	var hp := float(it.specs["hp"])
	var t := float(it.specs["torque_nm"])
	var p := hp * HP_TO_W
	var rpm := PackedFloat32Array()
	var nm := PackedFloat32Array()
	for pt: Array in fam["low"]:
		rpm.append(pt[0])
		nm.append(_r(t * float(pt[1])))
	var plateau_end := p / t / RPM_TO_RAD # torque × speed = rated power
	var rated := float(fam["rated_rpm"])
	assert(plateau_end > rpm[rpm.size() - 1] and plateau_end < rated, "engine %s: plateau end %.0f rpm" % [id, plateau_end])
	rpm.append(_r(plateau_end))
	nm.append(_r(t))
	var r := ceilf((plateau_end + 1.0) / 100.0) * 100.0
	while r < rated:
		rpm.append(r)
		nm.append(_r(p / (r * RPM_TO_RAD)))
		r += 100.0
	rpm.append(rated)
	nm.append(_r(p / (rated * RPM_TO_RAD)))
	rpm.append(float(fam["zero_rpm"]))
	nm.append(0.0)
	var scale := sqrt(t / STOCK_TORQUE_NM)
	return {
		"id": id, "name": it.display_name, "hp": hp, "torque_nm": t, "family": it.specs["family"],
		"rpm": rpm, "nm": nm, "plateau": [rpm[fam["low"].size() - 1], _r(plateau_end)],
		"rated_rpm": rated, "max_rpm": float(fam["max_rpm"]), "idle_rpm": 600.0,
		"inertia": _r(float(fam["inertia"]) * scale, 100.0),
		"friction": _r(STOCK_FRICTION * scale, 100.0),
		"friction_per_rpm": _r(STOCK_FRICTION_PER_RPM * scale, 10000.0),
		"clutch_nm": maxf(STOCK_CLUTCH_NM, _r(t * STOCK_CLUTCH_NM / STOCK_TORQUE_NM)),
		"launch_rpm": fam["launch_rpm"], "up_light": fam["up_light"], "up_full": fam["up_full"], "down": fam["down"],
	}


static func gearbox(id: String) -> Dictionary:
	var it := TruckCatalog.get_item(id)
	if it == null or it.slot != "gearbox" or not GEARBOXES.has(id):
		return {}
	var g: Dictionary = (GEARBOXES[id] as Dictionary).duplicate()
	g["id"] = id
	g["name"] = it.display_name
	g["ratios"] = PackedFloat32Array(it.specs["ratios"])
	g["max_input_torque_nm"] = float(it.specs["max_input_torque_nm"])
	g["builtin_retarder"] = bool(it.specs.get("builtin_retarder", false))
	g["estimated"] = it.estimated
	g["final_drive"] = FINAL_DRIVE
	return g


## Full-load torque of the curve at `r` rpm (the same interpolation as TruckDrivetrain).
static func torque_at(e: Dictionary, r: float) -> float:
	var xs: PackedFloat32Array = e["rpm"]
	var ys: PackedFloat32Array = e["nm"]
	if r <= xs[0]:
		return ys[0] * clampf(r / xs[0], 0.0, 1.0)
	for i in range(1, xs.size()):
		if r <= xs[i]:
			return lerpf(ys[i - 1], ys[i], (r - xs[i - 1]) / (xs[i] - xs[i - 1]))
	return 0.0


## Highest power of the curve (kW) and where (rpm), searched every 5 rpm.
static func peak_power(e: Dictionary) -> Vector2:
	var best := Vector2.ZERO
	var r := 500.0
	while r <= float(e["max_rpm"]):
		var kw := torque_at(e, r) * r * RPM_TO_RAD / 1000.0
		if kw > best.x:
			best = Vector2(kw, r)
		r += 5.0
	return best


## Puts the engine, gearbox and retarder of `setup` (a TruckSetup) and the speed limiter into
## `c`. Returns "" or why nothing was changed (unknown or incompatible parts).
static func apply(c: VehicleConfig, setup: TruckSetup, limiter_on := true, limiter_kmh := LIMITER_DEFAULT_KMH) -> String:
	if TruckCatalog.incompatibility(setup.slots) != "":
		return TruckCatalog.incompatibility(setup.slots)
	var e := engine(setup.item_id("engine"))
	var g := gearbox(setup.item_id("gearbox"))
	if e.is_empty() or g.is_empty():
		return "unknown_engine_or_gearbox"
	c.torque_rpm = e["rpm"]
	c.torque_nm = e["nm"]
	c.idle_rpm = e["idle_rpm"]
	c.max_rpm = e["max_rpm"]
	c.engine_inertia = e["inertia"]
	c.engine_friction = e["friction"]
	c.engine_friction_per_rpm = e["friction_per_rpm"]
	c.clutch_max_torque = e["clutch_nm"]
	c.launch_rpm = e["launch_rpm"]
	c.auto_up_rpm_light = e["up_light"]
	c.auto_up_rpm_full = e["up_full"]
	c.auto_down_rpm = g.get("down_rpm", e["down"])
	c.gear_ratios = g["ratios"]
	c.reverse_ratio = g["reverse"]
	c.final_drive = g["final_drive"]
	c.shift_time = g["shift_time"]
	c.torque_converter_ratio = g["tc_ratio"]
	c.auto_start_gear = 1
	var ret := 0.0
	if g["builtin_retarder"]:
		ret = 2500.0
	elif setup.item_id("retarder") != "":
		ret = float(TruckCatalog.get_item(setup.item_id("retarder")).specs.get("torque_nm", 0.0))
	c.retarder_torque = ret
	set_limiter(c, limiter_on, limiter_kmh)
	return ""


## The speed limiter: on at `kmh`, or off (no limit at all: the engine, the gears and the air
## decide the top speed). The reverse limit stays.
static func set_limiter(c: VehicleConfig, on: bool, kmh: float) -> void:
	c.speed_limit_kmh = clamp_limit(kmh) if on else INF


static func clamp_limit(kmh: float) -> float:
	return clampf(snappedf(kmh, LIMITER_STEP_KMH), LIMITER_MIN_KMH, LIMITER_MAX_KMH)


static func _r(x: float, k := 10.0) -> float:
	return roundf(x * k) / k
