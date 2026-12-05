## "Valle Grande" (fictional South American region, signs in Spanish, right-hand traffic, km/h),
## laid out after the owner's reference map (map px (u, v) -> world x = (u - 836) * 2.8,
## z = (v - 470) * 2.8, north = -z):
##
##  * Autopista del Valle – a ~14 km highway loop round the whole valley: five tunnels through the
##    mountain spurs in the north (one in the NW, three in a row in the north, one in the NE), a
##    bridge over the upper river between the lake and the waterfall, a bridge over the lower river
##    in the south-east.
##  * Ruta Central – a highway from the west side of the loop across the valley on the long
##    Viaducto del Valle over the river gorge, ending at the roundabout (Rotonda Este).
##  * Calle Mayor – through the village of San Isidro (church, square, houses, farms and fields).
##  * Acceso Parador – from the south side of the loop past the big truck stop "Parador La
##    Cascada" to the Ruta Central.
##  * Camino del Río – from the truck stop over the river (second bridge) to the roundabout.
##  * Calle Industrial – from the roundabout through the industrial estate (warehouses, factory,
##    loading yards, truck parking) to the east side of the loop.
##  * Camino del Mirador – mountain road with hairpins north of the loop up to a viewpoint.
##  * Lago Azul in the north with the river leaving it over the Salto del Cóndor (waterfall)
##    into the valley; snowy ranges in the north, north-east and south-east; dense pine forests.
extends RegionDefinition

const LOOP_POINTS := [
	Vector2(-1750, 400), Vector2(-1980, -300), Vector2(-1880, -900), Vector2(-1300, -1150),
	Vector2(-650, -1020), Vector2(150, -1000), Vector2(1000, -990), Vector2(1500, -1000),
	Vector2(2050, -760), Vector2(2150, -150), Vector2(2000, 650), Vector2(1250, 1230),
	Vector2(200, 1200), Vector2(-900, 1100)]
const LOOP_RADII := [450.0, 450.0, 320.0, 420.0, 500.0, 900.0, 1500.0, 500.0, 360.0, 600.0, 420.0, 380.0, 1200.0, 450.0]

## mountain spurs the loop tunnels through: (x, z, height, radius)
const SPURS := [
	Vector4(-1620, -1012, 82, 72), Vector4(330, -995, 74, 56), Vector4(600, -993, 74, 56),
	Vector4(870, -991, 74, 56), Vector4(1740, -895, 88, 72)]
## big peaks for the skyline: (x, z, height, radius)
const PEAKS := [Vector4(2300, -1500, 280, 480), Vector4(2150, 1550, 240, 430), Vector4(-2250, -1500, 200, 460),
	Vector4(-600, -1800, 220, 420), Vector4(500, -1950, 260, 460), Vector4(1800, -1900, 240, 420)]

## river centre line x(z): control points (z, x), north (lake) to south-east (edge of the map)
const RIVER := [
	Vector2(-1075, -190), Vector2(-990, -140), Vector2(-905, -92), Vector2(-850, -58), Vector2(-836, -52),
	Vector2(-760, -20), Vector2(-600, 10), Vector2(-420, 25), Vector2(-250, 15), Vector2(-150, 0),
	Vector2(0, 40), Vector2(120, 130), Vector2(300, 300), Vector2(470, 520), Vector2(640, 760),
	Vector2(800, 960), Vector2(896, 1103), Vector2(990, 1260), Vector2(1130, 1420), Vector2(1320, 1560),
	Vector2(1600, 1720), Vector2(1950, 1900), Vector2(2400, 2050), Vector2(2900, 2150)]
## water level along the river: (z, level)
const RIVER_LEVEL := [
	Vector2(-1075, 100.0), Vector2(-850, 98.8), Vector2(-836, 58.0), Vector2(-600, 55.0), Vector2(-150, 50.0),
	Vector2(300, 45.0), Vector2(896, 38.0), Vector2(1600, 31.0), Vector2(2900, 24.0)]
const FALL_Z := -843.0 ## the escarpment the river falls over
const LAKE_C := Vector2(-269, -1180)
const LAKE_R := Vector2(230, 140)
const LAKE_LEVEL := 100.5
const RB_C := Vector2(1350, -250) ## roundabout centre
const RB_R := 30.0
const RB_H := 58.0
const VILLAGE_C := Vector2(-1470, -560)
const STOP_C := Vector2(-140, 620)
const IND_C := Vector2(1720, -300)
const FIELDS := [Vector3(-1680, -230, 330), Vector3(1700, 300, 300), Vector3(-1230, -640, 170), Vector3(-1180, -330, 150)]

var _hills := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _ridge := FastNoiseLite.new()
var _forest := FastNoiseLite.new()
var _plots := FastNoiseLite.new()

var _warp := FastNoiseLite.new()
const TAB_Z0 := -1110.0
const TAB_DZ := 4.0
var _tab_x := PackedFloat32Array() ## river centre x, slope and water level every TAB_DZ in z
var _tab_slope := PackedFloat32Array()
var _tab_lvl := PackedFloat32Array()

var lot: Dictionary ## the truck stop
var plaza: Dictionary
var view_lot: Dictionary
var yard_n: Dictionary
var yard_s: Dictionary
var village_houses: Array[Dictionary] = []
var s_village := 0.0 ## Calle Mayor: village centre
var j := {} ## junction positions (s on the main road) by name


func _init() -> void:
	id = "valle_grande"
	display_name = "Valle Grande"
	country = "generic_sa"
	size = 5632.0
	grid = 8.0
	treeline = 330.0
	snow_height = 360.0
	_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_hills.frequency = 0.0012
	_hills.fractal_octaves = 4
	_hills.seed = 21
	_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_detail.frequency = 0.012
	_detail.fractal_octaves = 3
	_detail.seed = 22
	_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_ridge.frequency = 0.0022
	_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ridge.fractal_octaves = 4
	_ridge.seed = 23
	_forest.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_forest.frequency = 0.0035
	_forest.fractal_octaves = 3
	_forest.seed = 24
	_plots.noise_type = FastNoiseLite.TYPE_CELLULAR
	_plots.frequency = 0.008
	_plots.seed = 25
	_warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_warp.frequency = 0.0009
	_warp.fractal_octaves = 2
	_warp.seed = 26
	var z := TAB_Z0
	while z <= 2950.0:
		var c := _catmull(RIVER, z)
		_tab_x.append(c.x)
		_tab_slope.append(c.y)
		_tab_lvl.append(_level_slow(z))
		z += TAB_DZ


# ------------------------------------------------------------------ landscape

static func _catmull(pts: Array, z: float) -> Vector2:
	## returns (value, slope) of a Catmull-Rom curve through (z, value) points
	var n := pts.size()
	if z <= pts[0].x:
		return Vector2(pts[0].y, 0.0)
	if z >= pts[n - 1].x:
		return Vector2(pts[n - 1].y, 0.0)
	var i := 0
	while i < n - 2 and pts[i + 1].x < z:
		i += 1
	var p0: Vector2 = pts[maxi(i - 1, 0)]
	var p1: Vector2 = pts[i]
	var p2: Vector2 = pts[i + 1]
	var p3: Vector2 = pts[mini(i + 2, n - 1)]
	var dz := p2.x - p1.x
	var t := (z - p1.x) / dz
	var m1 := (p2.y - p0.y) / maxf(p2.x - p0.x, 1e-3) * dz
	var m2 := (p3.y - p1.y) / maxf(p3.x - p1.x, 1e-3) * dz
	var t2 := t * t
	var t3 := t2 * t
	var v := (2 * t3 - 3 * t2 + 1) * p1.y + (t3 - 2 * t2 + t) * m1 + (-2 * t3 + 3 * t2) * p2.y + (t3 - t2) * m2
	var d := ((6 * t2 - 6 * t) * p1.y + (3 * t2 - 4 * t + 1) * m1 + (-6 * t2 + 6 * t) * p2.y + (3 * t2 - 2 * t) * m2) / dz
	return Vector2(v, d)


func _tab(arr: PackedFloat32Array, z: float) -> float:
	var f := clampf((z - TAB_Z0) / TAB_DZ, 0.0, arr.size() - 1.001)
	var i := int(f)
	return lerpf(arr[i], arr[i + 1], f - i)


func river_x(z: float) -> float:
	return _tab(_tab_x, z)


func river_level(z: float) -> float:
	return _tab(_tab_lvl, z)


func _level_slow(z: float) -> float:
	var n := RIVER_LEVEL.size()
	if z <= RIVER_LEVEL[0].x:
		return RIVER_LEVEL[0].y
	for i in range(1, n):
		if z <= RIVER_LEVEL[i].x:
			var a: Vector2 = RIVER_LEVEL[i - 1]
			var b: Vector2 = RIVER_LEVEL[i]
			return lerpf(a.y, b.y, (z - a.x) / (b.x - a.x))
	return RIVER_LEVEL[n - 1].y


## (distance across the river centre line, half width of the water); distance INF north of the lake outlet
func _river_d(x: float, z: float) -> Vector2:
	if z < RIVER[0].x:
		return Vector2(INF, 0.0)
	var sl := _tab(_tab_slope, z)
	return Vector2(absf(x - _tab(_tab_x, z)) / sqrt(1.0 + sl * sl), 12.0 if z < FALL_Z else 20.0)


func _lake_e(x: float, z: float) -> float:
	return Vector2((x - LAKE_C.x) / LAKE_R.x, (z - LAKE_C.y) / LAKE_R.y).length()


func natural_height(x: float, z: float) -> float:
	var r01 := _ridge.get_noise_2d(x * 0.7, z * 0.7) * 0.5 + 0.5
	var h := 52.0 + _hills.get_noise_2d(x, z) * 22.0 + _detail.get_noise_2d(x, z) * 3.0
	# the northern plateau: a cliff where the river falls, a long slope elsewhere
	var wdt := lerpf(14.0, 230.0, smoothstep(160.0, 600.0, absf(x + 55.0)))
	h += 46.0 * (1.0 - smoothstep(FALL_Z - wdt * 0.5, FALL_Z + wdt * 0.5, z))
	# high ground both sides of the river gorge (the viaduct crosses it)
	h += 34.0 * exp(-pow((z + 150.0) / 330.0, 2.0)) * (1.0 - smoothstep(600.0, 1300.0, absf(x)))
	# ranges round the valley (edges wander with a large-scale noise)
	var wv := _warp.get_noise_2d(x, z) * 260.0
	h += (1.0 - smoothstep(-1760.0, -1280.0, z + wv)) * (250.0 + r01 * 270.0)
	h += smoothstep(1300.0, 1800.0, z + wv) * (170.0 + r01 * 200.0)
	h += smoothstep(2150.0, 2700.0, absf(x) + wv) * (170.0 + r01 * 200.0)
	for p: Vector4 in PEAKS:
		var dd := (x - p.x) * (x - p.x) + (z - p.y) * (z - p.y)
		if dd < 6.0 * p.w * p.w:
			h += p.z * exp(-dd / (p.w * p.w)) * (0.8 + 0.4 * r01)
	for sp: Vector4 in SPURS:
		var dd := (x - sp.x) * (x - sp.x) + (z - sp.y) * (z - sp.y)
		if dd < 6.0 * sp.w * sp.w:
			h += sp.z * exp(-dd / (sp.w * sp.w))
	# gentle ground for the village, the truck stop, the industrial estate and the roundabout
	h = lerpf(lerpf(h, 62.0, 0.7), h, smoothstep(220.0, 480.0, Vector2(x, z).distance_to(VILLAGE_C)))
	h = lerpf(lerpf(h, 60.0, 0.6), h, smoothstep(160.0, 360.0, Vector2(x, z).distance_to(STOP_C)))
	h = lerpf(lerpf(h, 60.0, 0.75), h, smoothstep(220.0, 450.0, Vector2(x, z).distance_to(IND_C)))
	h = lerpf(RB_H, h, smoothstep(90.0, 260.0, Vector2(x, z).distance_to(RB_C)))
	# the even mountainside the hairpins of the Camino del Mirador climb
	var mm := smoothstep(0.0, 90.0, minf(minf(x - 1020.0, 1540.0 - x), minf(z + 1440.0, -980.0 - z)))
	if mm > 0.0:
		var side := 112.0 + (-1040.0 - z) * 0.27 + _detail.get_noise_2d(x, z) * 2.0
		h = lerpf(h, side, mm)
	# the lake basin
	var e := _lake_e(x, z)
	if e < 1.7:
		var bed := LAKE_LEVEL - 1.5 - 7.0 * clampf(1.0 - e, 0.0, 1.0)
		h = lerpf(bed, maxf(h, LAKE_LEVEL + 1.0), smoothstep(0.92, 1.6, e))
	# the river: bed, low banks, then the valley sides
	var rd := _river_d(x, z)
	if rd.x < 400.0:
		var lvl := river_level(z)
		var half := rd.y
		var bank := lerpf(lvl - 2.5, lvl + 0.8, smoothstep(half - 6.0, half + 6.0, rd.x))
		var vw := lerpf(150.0, 390.0, exp(-pow((z + 150.0) / 380.0, 2.0)))
		h = lerpf(bank, maxf(h, bank), smoothstep(half + 6.0, vw, rd.x))
	return h


func forest_density(x: float, z: float) -> float:
	var f := smoothstep(-0.2, 0.35, _forest.get_noise_2d(x, z)) * 0.7 + 0.08
	f += (1.0 - smoothstep(-1500.0, -950.0, z)) * 0.3
	f += smoothstep(1000.0, 1500.0, z) * 0.25
	f += smoothstep(1700.0, 2300.0, absf(x)) * 0.25
	f *= 1.0 - field(x, z)
	var p := Vector2(x, z)
	f *= smoothstep(160.0, 430.0, p.distance_to(VILLAGE_C)) * 0.9 + 0.1
	f *= smoothstep(150.0, 260.0, p.distance_to(STOP_C))
	f *= smoothstep(220.0, 340.0, p.distance_to(IND_C))
	f *= smoothstep(60.0, 120.0, p.distance_to(RB_C))
	var rd := _river_d(x, z)
	f *= smoothstep(rd.y + 8.0, rd.y + 50.0, rd.x)
	f *= smoothstep(1.05, 1.3, _lake_e(x, z))
	return clampf(f, 0.0, 0.92)


func wetness(x: float, z: float) -> float:
	var rd := _river_d(x, z)
	var w := 1.0 - smoothstep(rd.y - 2.0, rd.y + 16.0, rd.x)
	return maxf(w, 1.0 - smoothstep(1.0, 1.12, _lake_e(x, z)))


func field(x: float, z: float) -> float:
	var f := 0.0
	for c: Vector3 in FIELDS:
		var d := Vector2(x - c.x, z - c.y).length()
		f = maxf(f, 1.0 - smoothstep(c.z - 60.0, c.z, d))
	if f <= 0.0:
		return 0.0
	# some plots lie fallow (meadow)
	return f * smoothstep(-0.6, -0.4, _plots.get_noise_2d(x, z))


func rivers() -> Array[Dictionary]:
	var upper := PackedVector3Array()
	var z := RIVER[0].x - 30.0
	while z <= -852.0:
		upper.append(Vector3(river_x(z), river_level(z) - 0.4, z))
		z += 15.0
	upper.append(Vector3(river_x(-851.0), river_level(-851.0) - 0.4, -851.0))
	var lower := PackedVector3Array()
	z = -834.0
	while z <= 2900.0:
		lower.append(Vector3(river_x(z), river_level(z) - 0.4, z))
		z += 20.0
	return [{"points": upper, "width": 26.0}, {"points": lower, "width": 42.0}]


func lakes() -> Array[Dictionary]:
	return [{"centre": LAKE_C, "radii": LAKE_R, "level": LAKE_LEVEL - 0.4}]


func waterfalls() -> Array[Dictionary]:
	var top := Vector3(river_x(-851.0), river_level(-851.0) - 0.4, -851.0)
	var bottom := Vector3(river_x(-834.0), river_level(-834.0) - 0.4, -834.0)
	return [{"top": top, "bottom": bottom, "width": 22.0}]


# ------------------------------------------------------------------ roads

## Side of `main` at s on which the point `toward` lies (+1 = right of the +s direction).
static func _side(main: RoadPath, s: float, toward: Vector2) -> int:
	var fr := main.frame_at(s)
	var right := Vector2(-fr.basis.x.x, -fr.basis.x.z)
	return 1 if (toward - Vector2(fr.origin.x, fr.origin.z)).dot(right) > 0.0 else -1


func layout(r: WorldRegion) -> void:
	var hw := r.add_road("highway", "Autopista del Valle", RoadProfile.highway(), PackedVector2Array(LOOP_POINTS), PackedFloat32Array(LOOP_RADII), true)
	# --- roundabout (counter-clockwise: +s runs anticlockwise seen from above, right = outside)
	var rb_pts := PackedVector2Array([RB_C + Vector2(RB_R, RB_R), RB_C + Vector2(RB_R, -RB_R), RB_C + Vector2(-RB_R, -RB_R), RB_C + Vector2(-RB_R, RB_R)])
	var rb := r.add_road("rotonda", "Rotonda Este", RoadProfile.secondary(), rb_pts, PackedFloat32Array([RB_R * 0.97, RB_R * 0.97, RB_R * 0.97, RB_R * 0.97]), true)
	rb.auto_signs = false
	rb.level = RB_H
	var rb_w := RB_C + Vector2(-RB_R - 60.0, 0.0)
	var rb_s := RB_C + Vector2(0.0, RB_R + 60.0)
	var rb_e := RB_C + Vector2(RB_R + 60.0, 0.0)
	j["rb_w"] = r.s_near(rb, rb_w)
	j["rb_s"] = r.s_near(rb, rb_s)
	j["rb_e"] = r.s_near(rb, rb_e)
	# --- Ruta Central: loop (west side) -> viaduct -> roundabout
	j["central"] = r.s_near(hw, Vector2(-1891, -30))
	var side_c := _side(hw, j["central"], Vector2(0, -150))
	var c0 := r.edge_point(hw, j["central"], side_c)
	var cn := r.away_from(hw, j["central"], side_c)
	var ce := r.edge_point(rb, j["rb_w"], 1)
	var central := r.add_road("central", "Ruta Central", RoadProfile.main_road(), PackedVector2Array([c0, c0 + cn * 160.0,
		Vector2(-1450, -150), Vector2(-900, -160), Vector2(-350, -150), Vector2(350, -150), Vector2(900, -205),
		ce + r.away_from(rb, j["rb_w"], 1) * 110.0, ce]),
		PackedFloat32Array([0.0, 300.0, 900.0, 1500.0, 2000.0, 2000.0, 800.0, 200.0, 0.0]), false)
	r.add_junction(hw, j["central"], side_c, central, true, 18.0)
	r.add_junction(rb, j["rb_w"], 1, central, false, 10.0)
	# --- Calle Mayor: Ruta Central -> village -> loop (west side)
	j["c_village"] = r.s_near(central, Vector2(-1450, -150))
	var side_v := _side(central, j["c_village"], VILLAGE_C)
	var v0 := r.edge_point(central, j["c_village"], side_v)
	var vn := r.away_from(central, j["c_village"], side_v)
	j["village"] = r.s_near(hw, Vector2(-1922, -650))
	var side_v2 := _side(hw, j["village"], VILLAGE_C)
	var v1 := r.edge_point(hw, j["village"], side_v2)
	var vn1 := r.away_from(hw, j["village"], side_v2)
	var village := r.add_road("village", "Calle Mayor", RoadProfile.rural(), PackedVector2Array([v0, v0 + vn * 90.0,
		Vector2(-1452, -380), VILLAGE_C, Vector2(-1610, -690), Vector2(-1760, -680), v1 + vn1 * 80.0, v1]),
		PackedFloat32Array([0.0, 120.0, 400.0, 160.0, 140.0, 120.0, 60.0, 0.0]), false)
	r.add_junction(central, j["c_village"], side_v, village, true, 16.0)
	r.add_junction(hw, j["village"], side_v2, village, false, 16.0)
	s_village = r.s_near(village, VILLAGE_C)
	# --- Acceso Parador: loop (south side) -> truck stop -> Ruta Central
	j["acceso"] = r.s_near(hw, Vector2(-130, 1170))
	var side_a := _side(hw, j["acceso"], Vector2(-130, 600))
	var a0 := r.edge_point(hw, j["acceso"], side_a)
	var an := r.away_from(hw, j["acceso"], side_a)
	j["c_acceso"] = r.s_near(central, Vector2(-1040, -158))
	var side_a2 := _side(central, j["c_acceso"], Vector2(-700, 0))
	var a1 := r.edge_point(central, j["c_acceso"], side_a2)
	var an1 := r.away_from(central, j["c_acceso"], side_a2)
	var acceso := r.add_road("acceso", "Acceso Parador", RoadProfile.secondary(), PackedVector2Array([a0, a0 + an * 110.0,
		Vector2(-140, 840), Vector2(-140, 440), Vector2(-280, 230), Vector2(-760, 20), a1 + an1 * 90.0, a1]),
		PackedFloat32Array([0.0, 200.0, 300.0, 250.0, 260.0, 220.0, 70.0, 0.0]), false)
	r.add_junction(hw, j["acceso"], side_a, acceso, true, 16.0)
	r.add_junction(central, j["c_acceso"], side_a2, acceso, false, 16.0)
	# the truck stop: east side of the Acceso, between the loop and the river road
	var s_lot0 := r.s_near(acceso, Vector2(-140, 790))
	var lot_side := _side(acceso, s_lot0 + 100.0, Vector2(400, 600))
	lot = r.add_lay_by(acceso, s_lot0, s_lot0 + 260.0, lot_side, 112.0, Vector4(72.0, 8.0, 104.0, 250.0), 4.5)
	# --- Camino del Río: Acceso (north of the truck stop) -> river bridge -> roundabout
	j["a_rio"] = r.s_near(acceso, Vector2(-205, 330))
	var side_r := _side(acceso, j["a_rio"], Vector2(400, 330))
	var r0p := r.edge_point(acceso, j["a_rio"], side_r)
	var rn := r.away_from(acceso, j["a_rio"], side_r)
	var re := r.edge_point(rb, j["rb_s"], 1)
	var rio := r.add_road("rio", "Camino del Río", RoadProfile.rural(), PackedVector2Array([r0p, r0p + rn * 80.0,
		Vector2(100, 420), Vector2(600, 310), Vector2(1000, 150), Vector2(1290, 20), re + r.away_from(rb, j["rb_s"], 1) * 90.0, re]),
		PackedFloat32Array([0.0, 120.0, 260.0, 300.0, 260.0, 150.0, 50.0, 0.0]), false)
	r.add_junction(acceso, j["a_rio"], side_r, rio, true, 16.0)
	r.add_junction(rb, j["rb_s"], 1, rio, false, 10.0)
	# --- Calle Industrial: roundabout -> industrial estate -> loop (east side)
	var i0p := r.edge_point(rb, j["rb_e"], 1)
	var i_n := r.away_from(rb, j["rb_e"], 1)
	j["industrial"] = r.s_near(hw, Vector2(2125, -300))
	var side_i := _side(hw, j["industrial"], IND_C)
	var i1p := r.edge_point(hw, j["industrial"], side_i)
	var in1 := r.away_from(hw, j["industrial"], side_i)
	var ind := r.add_road("industrial", "Calle Industrial", RoadProfile.secondary(), PackedVector2Array([i0p, i0p + i_n * 90.0,
		Vector2(1560, -290), Vector2(1990, -320), i1p + in1 * 80.0, i1p]),
		PackedFloat32Array([0.0, 60.0, 200.0, 70.0, 40.0, 0.0]), false)
	r.add_junction(rb, j["rb_e"], 1, ind, true, 10.0)
	r.add_junction(hw, j["industrial"], side_i, ind, false, 16.0)
	var s_y := r.s_near(ind, Vector2(1640, -296))
	var north_side := _side(ind, s_y + 50.0, Vector2(1700, -600))
	yard_n = r.add_lay_by(ind, s_y, s_y + 230.0, north_side, 120.0, Vector4(8.0, 150.0, 30.0, 226.0), 4.5)
	yard_s = r.add_lay_by(ind, s_y + 20.0, s_y + 230.0, -north_side, 100.0, Vector4(70.0, 10.0, 96.0, 200.0), 4.5)
	# --- Camino del Mirador: loop (north) -> hairpins -> viewpoint
	j["mirador"] = r.s_near(hw, Vector2(1150, -996))
	var side_m := _side(hw, j["mirador"], Vector2(1150, -1300))
	var m0 := r.edge_point(hw, j["mirador"], side_m)
	var mn := r.away_from(hw, j["mirador"], side_m)
	# hairpins: each is two 90° corners 60 m apart (a single corner of ~165° would need very long tangents)
	var mir := r.add_road("mirador", "Camino del Mirador", RoadProfile.rural(), PackedVector2Array([m0, m0 + mn * 50.0,
		Vector2(1450, -1090), Vector2(1450, -1150), Vector2(1110, -1190), Vector2(1110, -1250), Vector2(1450, -1290),
		Vector2(1450, -1350), Vector2(1160, -1385)]),
		PackedFloat32Array([0.0, 40.0, 25.0, 25.0, 25.0, 25.0, 25.0, 25.0, 0.0]), false)
	mir.auto_bridges = false
	r.add_junction(hw, j["mirador"], side_m, mir, true, 16.0)
	var view_side := _side(mir, mir.length - 120.0, Vector2(1100, -1200))
	view_lot = r.add_lay_by(mir, mir.length - 150.0, mir.length - 30.0, view_side, 36.0)
	# --- tunnels through the spurs (the loop runs straight through each one)
	for sp: Vector4 in SPURS:
		var sc := r.s_near(hw, Vector2(sp.x, sp.y))
		var half := sp.w * 1.75
		r.add_tunnel(hw, sc - half, sc + half)
	# --- village: church square and houses along the Calle Mayor
	var church_side := _side(village, s_village, Vector2(-1300, -560))
	plaza = r.add_lay_by(village, s_village - 35.0, s_village + 35.0, church_side, 48.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 314
	var walls := [Color(0.92, 0.9, 0.84), Color(0.88, 0.8, 0.62), Color(0.86, 0.74, 0.6), Color(0.8, 0.84, 0.86), Color(0.9, 0.86, 0.72), Color(0.76, 0.56, 0.42)]
	var roofs := [Color(0.55, 0.2, 0.12), Color(0.5, 0.19, 0.12), Color(0.35, 0.24, 0.16), Color(0.28, 0.28, 0.3)]
	var s := s_village - 330.0
	while s < s_village + 330.0:
		for side: int in [-1, 1]:
			if absf(s - s_village) < 60.0 and side == church_side:
				continue
			if absf(s - s_village) < 22.0:
				continue
			if rng.randf() < 0.18:
				continue
			var fr := village.frame_at(s)
			var left := Vector2(fr.basis.x.x, fr.basis.x.z).normalized()
			var off := rng.randf_range(20.0, 27.0)
			var c := Vector2(fr.origin.x, fr.origin.z) - left * side * off
			var size := Vector3(rng.randf_range(7.5, 11.0), rng.randf_range(6.5, 9.0), rng.randf_range(2.8, 5.8))
			var to_road := left * side
			var yaw := atan2(to_road.x, to_road.y)
			var pos := r.add_pad(c, Vector2(size.x + 6.0, size.y + 6.0), yaw)
			village_houses.append({"pos": pos, "yaw": yaw, "size": size, "roof": rng.randf_range(2.0, 2.8),
				"wall": walls[rng.randi() % walls.size()], "roof_col": roofs[rng.randi() % roofs.size()]})
		s += rng.randf_range(24.0, 34.0)
	# farms by the fields
	for fp: Vector3 in [Vector3(-1720, -420, 0.6), Vector3(1690, 120, 2.2), Vector3(-1600, 30, 1.2)]:
		var pos := r.add_pad(Vector2(fp.x, fp.y), Vector2(40, 34), fp.z)
		village_houses.append({"pos": pos, "yaw": fp.z, "size": Vector3(16, 12, 5.0), "roof": 4.0,
			"wall": Color(0.5, 0.16, 0.12), "roof_col": Color(0.36, 0.37, 0.38), "barn": true})


# ------------------------------------------------------------------ buildings, signs, lights

func decorate(r: WorldRegion) -> void:
	var st := r.structures
	var hw := r.road("highway")
	var blue := r.style.service_sign
	var white := r.style.guide_text
	_truck_stop(r)
	_village(r)
	_industrial(r)
	_viewpoint(r)
	# roundabout: a stone monument on the island and signs at the entries
	st.set_range("roundabout", 1500.0)
	var rbp := Vector3(RB_C.x, RB_H, RB_C.y)
	st.add_part("roundabout", r.mats.concrete, PropMeshes.cylinder(3.2, 0.6, 16, Color.WHITE, Vector3.ZERO), Transform3D(Basis(), rbp))
	st.add_part("roundabout", r.mats.concrete, PropMeshes.cylinder(0.9, 7.0, 10, Color.WHITE, Vector3(0, 0.6, 0), true, 0.6), Transform3D(Basis(), rbp))
	st.add_part("roundabout", r.mats.metal, PropMeshes.box(Vector3(1.6, 2.2, 0.5), Vector3(0, 8.7, 0)), Transform3D(Basis(), rbp))
	st.add_box_collider("roundabout", Vector3(2.0, 8.0, 2.0), Transform3D(Basis(), rbp + Vector3(0, 4.0, 0)))
	for k in [["central", 1, 1], ["rio", 1, 1], ["industrial", 1, -1]]:
		var rd := r.road(k[0])
		var at_end: bool = k[0] != "industrial"
		var sb := rd.length - 70.0 if at_end else 70.0
		var dir: int = 1 if at_end else -1
		_board(r, rd, sb, dir, "ROTONDA", Vector2(2.2, 0.6), 1, 40, blue)
	# tunnel names at both portals
	var names := ["TÚNEL LAS ÁGUILAS", "TÚNEL EL CÓNDOR I", "TÚNEL EL CÓNDOR II", "TÚNEL EL CÓNDOR III", "TÚNEL SAN PEDRO"]
	var k := 0
	for t in r.tunnels:
		if t.has("a"):
			var nm: String = names[k % names.size()]
			_board(r, hw, float(t["a"]) - 70.0, 1, nm, Vector2(3.4, 0.6), 1, 40)
			_board(r, hw, float(t["b"]) + 70.0, -1, nm, Vector2(3.4, 0.6), 1, 40)
		k += 1
	# bridges: names at both ends
	for rd in r.roads:
		for rng in RoadBuilder.bridge_ranges(rd):
			var a := rd.row_s[rng.x]
			var b := rd.row_s[rng.y]
			var nm := "VIADUCTO DEL VALLE" if rd.id == "central" and b - a > 250.0 else "%s RÍO GRANDE" % r.style.word("bridge")
			if rd.id == "highway" and rd.row_pos[rng.x].z < -800.0:
				nm = "%s RÍO AZUL" % r.style.word("bridge")
			_board(r, rd, a - 60.0, 1, nm, Vector2(3.4, 0.6), 1, 40)
			_board(r, rd, b + 60.0, -1, nm, Vector2(3.4, 0.6), 1, 40)
	# direction boards on the loop before each junction
	var loop_signs := [["central", "RUTA CENTRAL  >\nVIADUCTO"], ["village", "SAN ISIDRO  >"], ["acceso", "PARADOR LA CASCADA  >"],
		["industrial", "ZONA INDUSTRIAL  >"], ["mirador", "MIRADOR  >"]]
	for ls in loop_signs:
		var sj: float = j[ls[0]]
		for dir: int in [1, -1]:
			_board(r, hw, sj - dir * 350.0, dir, ls[1], Vector2(3.6, 1.1), 2, 42)
			_speed(r, hw, sj + dir * 260.0, dir, 90, r.style.word("trucks") + " 80")
	_board(r, hw, j["acceso"] - 1200.0, 1, "%s · %s\n1 km" % [r.style.word("rest_area"), r.style.word("fuel")], Vector2(3.4, 1.1), 2, 38, blue)
	_board(r, hw, j["acceso"] + 1200.0, -1, "%s · %s\n1 km" % [r.style.word("rest_area"), r.style.word("fuel")], Vector2(3.4, 1.1), 2, 38, blue)
	# speed limits and stop signs on the secondary roads
	for rid in ["village", "acceso", "rio", "industrial", "mirador"]:
		var rd := r.road(rid)
		_speed(r, rd, 140.0, 1, 60 if rid != "mirador" else 40)
		if rid != "mirador":
			_speed(r, rd, rd.length - 140.0, -1, 60)
		var stp := r.roadside(rd, 20.0, -1, 1.8)
		if stp["ok"] and rid != "industrial":
			st.stop_sign(stp["pos"], stp["face"])
		var stp2 := r.roadside(rd, rd.length - 20.0, 1, 1.8)
		if stp2["ok"] and rid != "mirador":
			st.stop_sign(stp2["pos"], stp2["face"])
	# junction lamps on the highways
	st.set_range("junctions", 1500.0)
	for jn in r.junctions:
		var main: RoadPath = jn["main"]
		if main.id == "rotonda":
			continue
		var sj: float = jn["s"]
		for d: float in [-25.0, 25.0]:
			var lp := r.roadside(main, sj + d, -int(jn["side"]), 1.6)
			if lp["ok"]:
				st.lamp_post("junctions", lp["pos"], StructureBuilder.yaw_of(-Vector3(lp["along"]).cross(Vector3.UP)), 10.0, 2.4)
	# lamps round the roundabout
	for q in 6:
		var a := TAU * q / 6.0 + 0.3
		var p := Vector3(RB_C.x + cos(a) * (RB_R + 9.5), RB_H - 0.3, RB_C.y + sin(a) * (RB_R + 9.5))
		if _clear_of_roads(r, p, 6.0):
			st.lamp_post("roundabout", p, atan2(RB_C.x - p.x, RB_C.y - p.z), 10.0, 2.2, q % 2 == 0)


func _clear_of_roads(r: WorldRegion, p: Vector3, m: float) -> bool:
	for rd in r.roads:
		var sl := rd.nearest(p)
		if absf(sl.y) < rd.profile.paved_half_width() + m:
			return false
	return true


func _truck_stop(r: WorldRegion) -> void:
	var st := r.structures
	var across := Vector3(lot["frame"].basis.x)
	var along := Vector3(lot["frame"].basis.z)
	var lot_yaw := StructureBuilder.yaw_of(along)
	var face_road := StructureBuilder.yaw_of(-across)
	st.set_range("truck_stop", 2000.0)
	# restaurant and shop, toilets, workshop
	st.flat_building("truck_stop", r.lay_by_point(lot, 30.0, 118.0), face_road, Vector3(16, 30, 4.6), Color(0.88, 0.85, 0.78))
	st.flat_building("truck_stop", r.lay_by_point(lot, 30.0, 145.0), face_road, Vector3(8, 12, 3.4), Color(0.72, 0.74, 0.76), Vector2(0.9, 0.6), Vector2(2.5, 4.0), 1.9)
	st.flat_building("truck_stop", r.lay_by_point(lot, 30.0, 190.0), face_road, Vector3(18, 34, 7.0), Color(0.62, 0.66, 0.7), Vector2(4.0, 4.5), Vector2(6.0, 6.0), 0.2)
	st.fuel_canopy("truck_stop", r.lay_by_point(lot, 24.0, 45.0), lot_yaw, Vector2(18, 34), 6.2, Color(0.82, 0.18, 0.12))
	for u: float in [18.0, 30.0]:
		st.pump_island("truck_stop", r.lay_by_point(lot, u, 45.0), lot_yaw, 10.0)
	for v: float in [10.0, 50.0, 90.0, 130.0, 170.0, 210.0, 250.0]:
		st.lamp_post("truck_stop", r.lay_by_point(lot, 108.0, v), lot_yaw + PI * 0.5, 10.0, 1.6, int(v) % 80 == 10)
		st.lamp_post("truck_stop", r.lay_by_point(lot, 3.0, v), lot_yaw - PI * 0.5, 9.0, 1.6, v == 130.0)
	for v: float in [100.0, 106.0]:
		st.picnic_table("truck_stop", r.lay_by_point(lot, 12.0, v), lot_yaw)
	st.bench("truck_stop", r.lay_by_point(lot, 21.0, 112.0), face_road)
	st.trash_bin("truck_stop", r.lay_by_point(lot, 21.0, 98.0))
	# parked trucks in the bays (away from the area the tests drive over)
	var cols := [Color(0.85, 0.85, 0.82), Color(0.15, 0.3, 0.6), Color(0.7, 0.12, 0.1), Color(0.2, 0.45, 0.25), Color(0.9, 0.7, 0.15)]
	var k := 0
	for v: float in [124.0, 142.0, 155.5, 178.0, 196.0, 223.0, 241.0]:
		_parked_truck(r, "truck_stop", r.lay_by_point(lot, 88.0, v), lot_yaw + PI * 0.5, cols[k % cols.size()])
		k += 1
	st.text_board(r.lay_by_point(lot, 4.0, 4.0), -across, Vector2(3.0, 1.2), blue_or(r), r.style.guide_text,
		"PARADOR\nLA CASCADA", 2, 3.0, 40)
	st.exclude(r.lay_by_point(lot, 56.0, 130.0), 150.0)


func blue_or(r: WorldRegion) -> Color:
	return r.style.service_sign


## A parked tractor unit with a box trailer (static scenery with a collider).
func _parked_truck(r: WorldRegion, cluster: String, pos: Vector3, yaw: float, col: Color) -> void:
	var st := r.structures
	var xf := StructureBuilder.yaw_xf(pos, yaw)
	st.add_part(cluster, r.mats.painted, PropMeshes.box(Vector3(2.5, 2.9, 13.6), Vector3(0, 2.75, -2.6), Color(0.92, 0.92, 0.9)), xf)
	st.add_part(cluster, r.mats.painted, PropMeshes.box(Vector3(2.5, 2.6, 2.3), Vector3(0, 2.3, 5.5), col), xf)
	st.add_part(cluster, r.mats.painted, PropMeshes.box(Vector3(2.4, 0.5, 6.0), Vector3(0, 0.9, 4.0), Color(0.12, 0.12, 0.12)), xf)
	for z: float in [6.0, 2.5, -6.5, -8.0]:
		for x: float in [-1.05, 1.05]:
			st.add_part(cluster, r.mats.dark, PropMeshes.cylinder(0.52, 0.5, 10, Color.WHITE, Vector3(0, -0.25, 0)), xf * Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(x + 0.25 * signf(x), 0.52, z)))
	st.add_box_collider(cluster, Vector3(2.6, 4.2, 19.0), xf * Transform3D(Basis(), Vector3(0, 2.1, -0.6)))


func _village(r: WorldRegion) -> void:
	var st := r.structures
	var village := r.road("village")
	st.set_range("village", 2000.0)
	for h in village_houses:
		var pos: Vector3 = h["pos"]
		var size: Vector3 = h["size"]
		st.house("village", pos, h["yaw"], size, h["roof"], h["wall"], h["roof_col"])
		if h.get("barn", false):
			var b := Basis(Vector3.UP, h["yaw"])
			st.water_tank("village", pos + b * Vector3(size.x * 0.5 + 6.0, 0, -3.0))
			for q in 5:
				var hp := pos + b * Vector3(-10.0 + q * 2.2, 0, -16.0)
				var bale := PropMeshes.cylinder(0.75, 1.2, 10, Color(0.75, 0.62, 0.32))
				st.add_part("village", r.mats.painted, bale, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(hp.x, r.ground(hp.x, hp.z) + 0.75, hp.z)))
			st.exclude(pos, 26.0)
	# the church on the square
	var across := Vector3(plaza["frame"].basis.x)
	var along := Vector3(plaza["frame"].basis.z)
	var cp := r.lay_by_point(plaza, 32.0, 35.0)
	var yaw := StructureBuilder.yaw_of(-across)
	st.house("village", cp, yaw, Vector3(11, 24, 8.0), 4.2, Color(0.93, 0.91, 0.86), Color(0.5, 0.2, 0.13))
	var b := Basis(Vector3.UP, yaw)
	var tower := cp + b * Vector3(0, 0, 14.5)
	st.add_part("village", r.mats.wall(Color(0.93, 0.91, 0.86), Vector2(0.9, 1.6), Vector2(3.0, 6.0), 12.0), PropMeshes.box(Vector3(6, 22, 6), Vector3(0, 11, 0)), StructureBuilder.yaw_xf(tower, yaw))
	st.add_part("village", r.mats.roof(Color(0.3, 0.3, 0.33)), PropMeshes.cone(4.4, 9.0, 4, Color.WHITE, Vector3(0, 22, 0)), Transform3D(b * Basis(Vector3.UP, PI * 0.25), tower))
	st.add_part("village", r.mats.metal, PropMeshes.box(Vector3(0.15, 2.2, 0.15), Vector3(0, 32.0, 0)), StructureBuilder.yaw_xf(tower, yaw))
	st.add_part("village", r.mats.metal, PropMeshes.box(Vector3(1.2, 0.15, 0.15), Vector3(0, 32.5, 0)), StructureBuilder.yaw_xf(tower, yaw))
	st.add_box_collider("village", Vector3(6, 22, 6), StructureBuilder.yaw_xf(tower, yaw) * Transform3D(Basis(), Vector3(0, 11, 0)))
	for v: float in [12.0, 24.0, 46.0, 58.0]:
		st.bench("village", r.lay_by_point(plaza, 14.0, v), yaw)
	for v: float in [8.0, 62.0]:
		st.lamp_post("village", r.lay_by_point(plaza, 6.0, v), StructureBuilder.yaw_of(along), 6.0, 0.6, true)
	_board(r, village, s_village - 380.0, 1, "SAN ISIDRO", Vector2(2.4, 0.7))
	_board(r, village, s_village + 380.0, -1, "SAN ISIDRO", Vector2(2.4, 0.7))
	_speed(r, village, s_village - 350.0, 1, 40)
	_speed(r, village, s_village + 350.0, -1, 40)
	# street lamps through the village
	var s := s_village - 300.0
	var side := 1
	while s < s_village + 300.0:
		var lp := r.roadside(village, s, side, 1.4)
		if lp["ok"] and absf(s - s_village) > 45.0:
			st.lamp_post("village", lp["pos"], StructureBuilder.yaw_of(-Vector3(lp["along"]).cross(Vector3.UP)), 7.0, 1.2, int(s) % 3 == 0)
		s += 45.0
		side = -side
	# fences round the fields
	for fc: Vector3 in FIELDS:
		var pts := PackedVector3Array()
		var steps := 36
		var ok := 0
		for q in steps + 1:
			var a := TAU * q / steps
			var p := Vector2(fc.x + cos(a) * (fc.z + 6.0), fc.y + sin(a) * (fc.z + 6.0))
			if r.terrain.distance_to_road(p.x, p.y) < 6.0:
				if pts.size() >= 2:
					st.fence("village", pts)
				pts = PackedVector3Array()
				continue
			pts.append(Vector3(p.x, r.ground(p.x, p.y), p.y))
			ok += 1
		if pts.size() >= 2:
			st.fence("village", pts)


func _industrial(r: WorldRegion) -> void:
	var st := r.structures
	st.set_range("industrial", 2400.0)
	# north yard: two warehouses with loading docks, trucks at the docks, container stacks
	var nyaw := StructureBuilder.yaw_of(-Vector3(yard_n["frame"].basis.x))
	st.flat_building("industrial", r.lay_by_point(yard_n, 92.0, 60.0), nyaw, Vector3(44, 70, 11.0), Color(0.7, 0.72, 0.74), Vector2(4.2, 4.8), Vector2(7.0, 8.0), 0.2)
	st.flat_building("industrial", r.lay_by_point(yard_n, 92.0, 160.0), nyaw, Vector3(44, 60, 9.0), Color(0.78, 0.66, 0.5), Vector2(4.2, 4.8), Vector2(7.0, 8.0), 0.2)
	var cols := [Color(0.7, 0.2, 0.12), Color(0.15, 0.35, 0.6), Color(0.2, 0.5, 0.3), Color(0.85, 0.6, 0.15), Color(0.5, 0.5, 0.52)]
	var k := 0
	for v: float in [35.0, 60.0, 85.0]:
		_parked_truck(r, "industrial", r.lay_by_point(yard_n, 58.0, v), StructureBuilder.yaw_of(Vector3(yard_n["frame"].basis.x)), cols[k % 5])
		k += 1
	var yaw_along := StructureBuilder.yaw_of(Vector3(yard_n["frame"].basis.z))
	for q in 5:
		for lvl in 1 + q % 3:
			var p := r.lay_by_point(yard_n, 20.0 + (q % 2) * 3.0, 160.0 + q * 13.0)
			st.add_part("industrial", r.mats.painted, PropMeshes.box(Vector3(2.44, 2.59, 12.2), Vector3(0, 1.3 + lvl * 2.6, 0), cols[(q + lvl) % 5]), StructureBuilder.yaw_xf(p, yaw_along))
		st.add_box_collider("industrial", Vector3(2.6, 8.0, 12.4), StructureBuilder.yaw_xf(r.lay_by_point(yard_n, 20.0 + (q % 2) * 3.0, 160.0 + q * 13.0), yaw_along) * Transform3D(Basis(), Vector3(0, 4.0, 0)))
	# south yard: factory with chimneys and silos, truck parking in bays
	var syaw := StructureBuilder.yaw_of(-Vector3(yard_s["frame"].basis.x))
	var fpos := r.lay_by_point(yard_s, 40.0, 100.0)
	st.flat_building("industrial", fpos, syaw, Vector3(36, 80, 13.0), Color(0.62, 0.6, 0.58), Vector2(2.4, 2.0), Vector2(4.0, 5.0), 6.0)
	for q in 3:
		var cpos := r.lay_by_point(yard_s, 36.0, 70.0 + q * 18.0)
		st.add_part("industrial", r.mats.concrete, PropMeshes.cylinder(1.4, 34.0, 12, Color.WHITE, Vector3.ZERO, true, 1.0), Transform3D(Basis(), cpos))
		st.add_part("industrial", r.mats.painted, PropMeshes.cylinder(1.05, 2.0, 12, Color(0.75, 0.15, 0.1), Vector3(0, 30.0, 0), false), Transform3D(Basis(), cpos))
	for q in 4:
		var spos := r.lay_by_point(yard_s, 58.0, 26.0 + q * 11.0)
		st.add_part("industrial", r.mats.metal, PropMeshes.cylinder(4.5, 15.0, 16, Color.WHITE, Vector3.ZERO), Transform3D(Basis(), spos))
		st.add_part("industrial", r.mats.metal, PropMeshes.cone(4.6, 3.0, 16, Color.WHITE, Vector3(0, 15.0, 0)), Transform3D(Basis(), spos))
		st.add_box_collider("industrial", Vector3(8.0, 18.0, 8.0), Transform3D(Basis(), spos + Vector3(0, 9.0, 0)))
	k = 0
	for v: float in [30.0, 61.5, 88.5, 120.0, 151.5, 183.0]:
		_parked_truck(r, "industrial", r.lay_by_point(yard_s, 83.0, v), StructureBuilder.yaw_of(Vector3(yard_s["frame"].basis.x)), cols[(k + 2) % 5])
		k += 1
	for lb in [yard_n, yard_s]:
		var f: Transform3D = lb["frame"]
		var len: float = float(lb["s1"]) - float(lb["s0"])
		for v in range(0, int(len) + 1, 45):
			st.lamp_post("industrial", r.lay_by_point(lb, float(lb["depth"]) - 3.0, float(v)), StructureBuilder.yaw_of(f.basis.x) + PI, 11.0, 1.8, v % 90 == 0)
		st.exclude(r.lay_by_point(lb, float(lb["depth"]) * 0.5, len * 0.5), len * 0.6 + 40.0)
	st.text_board(r.lay_by_point(yard_n, 4.0, 4.0), -Vector3(yard_n["frame"].basis.x), Vector2(3.2, 1.1), r.style.guide_sign, r.style.guide_text, "ZONA INDUSTRIAL\nLOS ANDES", 2, 2.6, 36)


func _viewpoint(r: WorldRegion) -> void:
	var st := r.structures
	st.set_range("viewpoint", 1600.0)
	var across := Vector3(view_lot["frame"].basis.x)
	var yaw := StructureBuilder.yaw_of(across)
	for v: float in [30.0, 50.0, 70.0, 90.0]:
		st.bench("viewpoint", r.lay_by_point(view_lot, 30.0, v), yaw)
	var tp := r.lay_by_point(view_lot, 33.0, 60.0)
	st.add_part("viewpoint", r.mats.metal, PropMeshes.cylinder(0.06, 1.2, 6, Color.WHITE, Vector3.ZERO), Transform3D(Basis(), tp))
	st.add_part("viewpoint", r.mats.dark, PropMeshes.box(Vector3(0.18, 0.18, 0.6), Vector3(0, 1.3, 0)), StructureBuilder.yaw_xf(tp, yaw))
	var rail := PackedVector3Array()
	for v in range(0, 121, 10):
		rail.append(r.lay_by_point(view_lot, 35.0, float(v)))
	st.fence("viewpoint", rail)
	st.text_board(r.lay_by_point(view_lot, 4.0, 2.0), -across, Vector2(2.6, 0.9), r.style.service_sign, r.style.guide_text, "MIRADOR\nEL CÓNDOR", 2, 2.4, 40)
	st.exclude(r.lay_by_point(view_lot, 18.0, 60.0), 70.0)


func _board(r: WorldRegion, road: RoadPath, s: float, dir: int, text: String, size: Vector2, posts := 1, font := 44, bg := Color(-1, 0, 0)) -> void:
	var col := r.style.guide_sign if bg.r < 0.0 else bg
	r._sign_at(road, s, dir, func(rs: Dictionary) -> void:
		r.structures.text_board(rs["pos"], rs["face"], size, col, r.style.guide_text, text, posts, 2.2, font), 2.6)


func _speed(r: WorldRegion, road: RoadPath, s: float, dir: int, kmh: int, extra := "") -> void:
	r._sign_at(road, s, dir, func(rs: Dictionary) -> void:
		r.structures.speed_limit(rs["pos"], rs["face"], kmh, extra))


func spawn(r: WorldRegion) -> Transform3D:
	var p := r.lay_by_point(lot, 62.0, 30.0)
	var fwd := Vector3(lot["frame"].basis.z)
	var left := Vector3.UP.cross(fwd).normalized()
	return Transform3D(Basis(left, Vector3.UP, fwd), p + Vector3(0, 0.05, 0))


# ------------------------------------------------------------------ test routes

## 1: truck stop -> loop, a full lap (every tunnel, both loop bridges) -> back to the Acceso.
## 2: Acceso north -> Ruta Central west -> Calle Mayor (village) -> loop.
## 3: Ruta Central from the loop over the viaduct -> roundabout -> Calle Industrial -> loop.
## 4: Camino del Río from the roundabout over the river -> Acceso -> Ruta Central -> roundabout -> Camino del Río.
## 5 / 6: Camino del Mirador up to the viewpoint, and back down to the loop.
## Minimap destinations, in the order the route cycles through them.
func destinations(_r: WorldRegion) -> Array:
	var out := []
	for d: Array in [["Industrial park", yard_n], ["Village", plaza], ["Viewpoint", view_lot], ["Truck stop", lot]]:
		var lb: Dictionary = d[1]
		out.append({"name": d[0], "road": lb["road"], "s": (float(lb["s0"]) + float(lb["s1"])) * 0.5})
	return out


## Full map: the truck stop (fuel and rest), the village, the industrial estate, the viewpoint and
## the highway lay-bys, from the same records that build them.
func map_places(r: WorldRegion) -> Array:
	var out := []
	var c := func(lb: Dictionary) -> Vector2:
		var p := r.lay_by_point(lb, float(lb["depth"]) * 0.5, (float(lb["s1"]) - float(lb["s0"])) * 0.5)
		return Vector2(p.x, p.z)
	var fuel := r.lay_by_point(lot, 24.0, 45.0)
	out.append({"name": "Parador La Cascada", "kind": "fuel", "pos": Vector2(fuel.x, fuel.z), "destination": 3})
	out.append({"name": "Rest area", "kind": "rest", "pos": c.call(lot), "destination": 3}) # truck parking bays
	out.append({"name": "San Isidro", "kind": "town", "pos": VILLAGE_C, "destination": 1})
	out.append({"name": "Industrial park", "kind": "industrial", "pos": c.call(yard_n), "destination": 0})
	out.append({"name": "Viewpoint", "kind": "viewpoint", "pos": c.call(view_lot), "destination": 2})
	for lb: Dictionary in r.lay_bys:
		if lb in [lot, plaza, view_lot, yard_n, yard_s] or not lb.has("frame"):
			continue
		out.append({"name": "Rest area", "kind": "rest", "pos": c.call(lb), "destination": -1})
	return out


func test_routes(r: WorldRegion) -> Array:
	var hw := r.road("highway")
	var acc := r.road("acceso")
	var cen := r.road("central")
	var vil := r.road("village")
	var rb := r.road("rotonda")
	var ind := r.road("industrial")
	var rio := r.road("rio")
	var mir := r.road("mirador")
	var L := hw.length
	var sa: float = j["acceso"]
	return [
		[["lot", 0], ["acceso", -1.0, 0.0], ["highway", sa, sa + L], ["acceso", 0.0, float(lot["s0"]) - 60.0]],
		[["acceso", float(lot["s1"]) + 40.0, acc.length], ["central", j["c_acceso"], j["c_village"]], ["village", 0.0, vil.length],
			["highway", j["village"], j["village"] + 300.0]],
		[["central", 40.0, cen.length], ["rotonda", j["rb_w"], _ccw(rb, j["rb_w"], j["rb_e"])], ["industrial", 0.0, ind.length],
			["highway", j["industrial"], j["industrial"] + 300.0]],
		[["rio", rio.length - 60.0, 0.0], ["acceso", j["a_rio"], acc.length], ["central", j["c_acceso"], cen.length],
			["rotonda", j["rb_w"], _ccw(rb, j["rb_w"], j["rb_s"])], ["rio", rio.length, rio.length - 400.0]],
		[["highway", j["mirador"] - 400.0, j["mirador"]], ["mirador", 0.0, mir.length - 160.0]],
		[["mirador", mir.length - 165.0, 0.0], ["highway", j["mirador"], j["mirador"] + 300.0]],
	]


## s_to for going anticlockwise (+s) round a roundabout from s_a to s_b.
static func _ccw(rb: RoadPath, s_a: float, s_b: float) -> float:
	var s := s_b
	while s <= s_a + 5.0:
		s += rb.length
	return s


## Screenshot spots: [file, road id, s, lateral, dir]
func shot_spots(r: WorldRegion) -> Array:
	var hw := r.road("highway")
	var out := []
	out.append(["g02_truck_stop_entry.jpg", "acceso", float(lot["s0"]) - 120.0, r.road("acceso").profile.drive_lane(1), 1])
	out.append(["g03_village.jpg", "village", s_village - 180.0, r.road("village").profile.drive_lane(1), 1])
	out.append(["g04_church_square.jpg", "village", s_village + 70.0, r.road("village").profile.drive_lane(-1), -1])
	var cb := RoadBuilder.bridge_ranges(r.road("central"))
	var longest := Vector2i()
	for b in cb:
		if b.y - b.x > longest.y - longest.x:
			longest = b
	var cen := r.road("central")
	out.append(["g05_viaduct_approach.jpg", "central", cen.row_s[longest.x] - 120.0, r.road("central").profile.drive_lane(1), 1])
	out.append(["g06_on_viaduct.jpg", "central", 0.5 * (cen.row_s[longest.x] + cen.row_s[longest.y]), r.road("central").profile.drive_lane(1), 1])
	var k := 0
	for t in r.tunnels:
		if t.has("a") and k < 2:
			out.append(["g07_tunnel_portal_%d.jpg" % k, "highway", float(t["a"]) - 90.0, 1.8, 1])
			k += 1
	for t in r.tunnels:
		if t.has("a"):
			out.append(["g08_inside_tunnel.jpg", "highway", 0.5 * (float(t["a"]) + float(t["b"])), r.road("highway").profile.drive_lane(1), 1])
			break
	out.append(["g09_roundabout.jpg", "central", cen.length - 140.0, r.road("central").profile.drive_lane(1), 1])
	out.append(["g10_industrial.jpg", "industrial", float(yard_n["s0"]) - 60.0, r.road("industrial").profile.drive_lane(1), 1])
	var mir := r.road("mirador")
	out.append(["g11_hairpins.jpg", "mirador", mir.length * 0.45, r.road("mirador").profile.drive_lane(1), 1])
	out.append(["g12_viewpoint.jpg", "mirador", mir.length - 170.0, r.road("mirador").profile.drive_lane(1), 1])
	var rio := r.road("rio")
	for b in RoadBuilder.bridge_ranges(rio):
		out.append(["g13_river_bridge.jpg", "rio", rio.row_s[b.x] - 100.0, r.road("rio").profile.drive_lane(1), 1])
		break
	for b in RoadBuilder.bridge_ranges(hw):
		if hw.row_pos[b.x].z < -800.0:
			out.append(["g14_waterfall_bridge.jpg", "highway", hw.row_s[b.y] + 140.0, r.road("highway").profile.drive_lane(-1), -1])
			break
	out.append(["g15_north_forest.jpg", "highway", float(j["mirador"]) + 600.0, r.road("highway").profile.drive_lane(1), 1])
	return out
