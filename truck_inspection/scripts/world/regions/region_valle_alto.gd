## First playable region: "Valle Alto" (fictional, generic South American valley; signs in
## Spanish, right-hand traffic, km/h).
##
##  * Carretera del Valle – a ~10.5 km two-lane highway loop (90 km/h, trucks 80) that climbs to
##    the Paso del Cóndor on the flank of the north-east massif and crosses the Río Claro twice
##    (bridges are created automatically where the road runs high above the valley).
##  * Camino Los Álamos – a ~2.8 km secondary road (60 km/h) across the loop, joining the highway at
##    two T-junctions, past a rest area with fuel station and through the hamlet of Los Álamos.
##  * Border ranges all around, forests on the hills, farmland near the hamlet.
extends RegionDefinition

const HIGHWAY_POINTS := [
	Vector2(-1150, -950), Vector2(-200, -1200), Vector2(1100, -1000), Vector2(1300, -150), Vector2(1050, 650),
	Vector2(1250, 1150), Vector2(650, 1300), Vector2(-600, 1100), Vector2(-1250, 500), Vector2(-1050, -200)]
const HIGHWAY_RADII := [300.0, 900.0, 350.0, 600.0, 300.0, 220.0, 500.0, 400.0, 350.0, 500.0]

var _hills := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _ridge := FastNoiseLite.new()
var _forest := FastNoiseLite.new()

var lot: Dictionary
var hamlet_s := 0.0
var hamlet_houses: Array[Dictionary] = []
var s_j1 := 0.0
var s_j2 := 0.0


func _init() -> void:
	id = "valle_alto"
	display_name = "Valle Alto"
	country = "generic_sa"
	treeline = 300.0
	snow_height = 390.0
	_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_hills.frequency = 0.0011
	_hills.fractal_octaves = 4
	_hills.seed = 7
	_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_detail.frequency = 0.012
	_detail.fractal_octaves = 3
	_detail.seed = 8
	_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_ridge.frequency = 0.0025
	_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ridge.fractal_octaves = 4
	_ridge.seed = 9
	_forest.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_forest.frequency = 0.004
	_forest.fractal_octaves = 3
	_forest.seed = 10


# ------------------------------------------------------------------ landscape

func river_x(z: float) -> float:
	return 260.0 + 110.0 * sin(z / 480.0) + 40.0 * sin(z / 170.0 + 1.3)


func river_bed(z: float) -> float:
	return -16.0 + z * 0.003


func natural_height(x: float, z: float) -> float:
	var h := _hills.get_noise_2d(x, z) * 26.0 + _detail.get_noise_2d(x, z) * 3.0
	h += x * 0.004 + z * 0.005
	# the massif of the pass (north-east)
	var dm := Vector2(x - 1700.0, z - 950.0).length()
	h += 270.0 * exp(-pow(dm / 520.0, 2.0)) * (0.85 + 0.3 * _ridge.get_noise_2d(x, z))
	# rounded hills in the west
	var dw := Vector2(x + 1500.0, z + 100.0).length()
	h += 90.0 * exp(-pow(dw / 420.0, 2.0))
	# border ranges
	var b := maxf(absf(x), absf(z))
	h += smoothstep(1450.0, 2000.0, b) * (230.0 + 260.0 * (_ridge.get_noise_2d(x * 0.7, z * 0.7) * 0.5 + 0.5))
	# river valley: low banks, then the valley sides
	var dr := absf(x - river_x(z))
	var bed := river_bed(z)
	var bank := bed + 3.0 * smoothstep(14.0, 30.0, dr)
	return lerpf(bank, maxf(h, bank), smoothstep(30.0, 170.0, dr))


func forest_density(x: float, z: float) -> float:
	var f := smoothstep(-0.05, 0.4, _forest.get_noise_2d(x, z)) * 0.6
	# hills and border ranges are wooded, farmland around the hamlet is not
	f += smoothstep(1100.0, 1600.0, maxf(absf(x), absf(z))) * 0.25
	f *= smoothstep(150.0, 420.0, Vector2(x + 450.0, z - 380.0).length()) * 0.85 + 0.15
	f *= smoothstep(30.0, 90.0, absf(x - river_x(z)))
	return clampf(f, 0.0, 0.9)


func wetness(x: float, z: float) -> float:
	return 1.0 - smoothstep(18.0, 40.0, absf(x - river_x(z)))


func rivers() -> Array[Dictionary]:
	var pts := PackedVector3Array()
	var z := -2100.0
	while z <= 2100.0:
		pts.append(Vector3(river_x(z), river_bed(z) + 1.6, z))
		z += 20.0
	return [{"points": pts, "width": 52.0}]


# ------------------------------------------------------------------ roads

func layout(r: WorldRegion) -> void:
	var hw_pts := PackedVector2Array(HIGHWAY_POINTS)
	var hw := r.add_road("highway", "Carretera del Valle", RoadProfile.highway(), hw_pts, PackedFloat32Array(HIGHWAY_RADII), true)
	s_j1 = r.s_near(hw, Vector2(-715, -1064))
	s_j2 = r.s_near(hw, Vector2(-894, 829))
	var e1 := r.edge_point(hw, s_j1, 1)
	var n1 := r.away_from(hw, s_j1, 1)
	var e2 := r.edge_point(hw, s_j2, 1)
	var n2 := r.away_from(hw, s_j2, 1)
	var sec_pts := PackedVector2Array([e1, e1 + n1 * 330.0, Vector2(-520, -430), Vector2(-790, 10),
		Vector2(-430, 380), Vector2(-380, 640), e2 + n2 * 90.0, e2])
	var sec_r := PackedFloat32Array([0.0, 140.0, 150.0, 160.0, 110.0, 120.0, 60.0, 0.0])
	var sec := r.add_road("secondary", "Camino Los Álamos", RoadProfile.secondary(), sec_pts, sec_r, false)
	r.add_junction(hw, s_j1, 1, sec, true, 16.0)
	r.add_junction(hw, s_j2, 1, sec, false, 16.0)
	# rest area with fuel station on the west side of the secondary road, just after junction 1
	lot = r.add_lay_by(sec, 70.0, 210.0, 1, 100.0, Vector4(72.0, 8.0, 94.0, 132.0), 4.5)
	r.add_flat_section(sec, 0.0, 70.0)
	# hamlet pads
	hamlet_s = r.s_near(sec, Vector2(-430, 380))
	var houses := [
		[-150.0, 1, 26.0, Vector3(9, 7, 3.0), 2.4, Color(0.86, 0.80, 0.66), Color(0.55, 0.2, 0.12)],
		[-80.0, -1, 27.0, Vector3(10, 8, 3.0), 2.6, Color(0.9, 0.9, 0.86), Color(0.25, 0.25, 0.27)],
		[0.0, 1, 30.0, Vector3(12, 7, 3.2), 2.6, Color(0.88, 0.8, 0.55), Color(0.5, 0.19, 0.12)],
		[90.0, -1, 26.0, Vector3(8, 7, 2.9), 2.2, Color(0.7, 0.74, 0.76), Color(0.35, 0.24, 0.16)],
		[150.0, 1, 28.0, Vector3(9, 8, 3.0), 2.4, Color(0.8, 0.62, 0.4), Color(0.52, 0.2, 0.13)],
		[30.0, -1, 52.0, Vector3(16, 12, 5.0), 4.0, Color(0.5, 0.16, 0.12), Color(0.36, 0.37, 0.38)],
	]
	for hd in houses:
		var s: float = hamlet_s + float(hd[0])
		var side: int = hd[1]
		var fr := sec.frame_at(s)
		var left := Vector2(fr.basis.x.x, fr.basis.x.z).normalized()
		var c := Vector2(fr.origin.x, fr.origin.z) - left * side * float(hd[2])
		var size: Vector3 = hd[3]
		var to_road := left * side
		var yaw := atan2(to_road.x, to_road.y)
		var pos := r.add_pad(c, Vector2(size.x + 8.0, size.y + 8.0), yaw)
		hamlet_houses.append({"pos": pos, "yaw": yaw, "size": size, "roof": hd[4], "wall": hd[5], "roof_col": hd[6], "barn": size.x > 14.0})


# ------------------------------------------------------------------ buildings, signs, lights

func decorate(r: WorldRegion) -> void:
	var st := r.structures
	var hw := r.road("highway")
	var sec := r.road("secondary")
	var green := r.style.guide_sign
	var blue := r.style.service_sign
	var white := r.style.guide_text
	# --- rest area "Valle Alto" (lot frame: u across from the road edge, v along)
	var across := Vector3(lot["frame"].basis.x)
	var along := Vector3(lot["frame"].basis.z)
	var lot_yaw := StructureBuilder.yaw_of(along)
	st.set_range("rest_area", 1800.0)
	st.flat_building("rest_area", r.lay_by_point(lot, 32.0, 116.0), StructureBuilder.yaw_of(-across), Vector3(14, 24, 4.2), Color(0.86, 0.84, 0.8))
	st.flat_building("rest_area", r.lay_by_point(lot, 32.0, 133.5), StructureBuilder.yaw_of(-across), Vector3(6, 10, 3.2), Color(0.72, 0.74, 0.76), Vector2(0.9, 0.6), Vector2(2.5, 4.0), 1.9)
	st.fuel_canopy("rest_area", r.lay_by_point(lot, 24.0, 45.0), lot_yaw, Vector2(16, 30), 5.6, Color(0.1, 0.35, 0.65))
	for u: float in [19.0, 29.0]:
		st.pump_island("rest_area", r.lay_by_point(lot, u, 45.0), lot_yaw, 9.0)
	for v: float in [10.0, 40.0, 70.0, 100.0, 130.0]:
		st.lamp_post("rest_area", r.lay_by_point(lot, 60.0, v), lot_yaw + PI * 0.5, 9.0, 1.6, v == 70.0 or v == 130.0)
		st.lamp_post("rest_area", r.lay_by_point(lot, 3.0, v), lot_yaw - PI * 0.5, 9.0, 1.6, v == 100.0)
	for v: float in [100.0, 108.0, 124.0]:
		st.picnic_table("rest_area", r.lay_by_point(lot, 12.0, v), lot_yaw)
	st.bench("rest_area", r.lay_by_point(lot, 23.5, 110.0), StructureBuilder.yaw_of(-across))
	st.bench("rest_area", r.lay_by_point(lot, 23.5, 120.0), StructureBuilder.yaw_of(-across))
	for v: float in [96.0, 129.0]:
		st.trash_bin("rest_area", r.lay_by_point(lot, 23.0, v))
	st.text_board(r.lay_by_point(lot, 4.0, 4.0), -across, Vector2(2.6, 1.0), blue, white,
		"%s\nVALLE ALTO" % r.style.word("rest_area"), 2, 2.4, 40)
	st.exclude(r.lay_by_point(lot, 50.0, 70.0), 95.0)
	# --- hamlet Los Álamos
	st.set_range("hamlet", 1800.0)
	for h in hamlet_houses:
		var pos: Vector3 = h["pos"]
		var size: Vector3 = h["size"]
		if h["barn"]:
			st.house("hamlet", pos, h["yaw"], size, h["roof"], h["wall"], h["roof_col"])
			st.water_tank("hamlet", pos + Basis(Vector3.UP, h["yaw"]) * Vector3(size.x * 0.5 + 6.0, 0, -3.0))
			var b := Basis(Vector3.UP, h["yaw"])
			var fence := PackedVector3Array()
			for c in [Vector2(-14, -12), Vector2(-14, 14), Vector2(18, 14), Vector2(18, -26), Vector2(-14, -26), Vector2(-14, -16)]:
				var p := pos + b * Vector3(c.x, 0, c.y)
				fence.append(Vector3(p.x, r.ground(p.x, p.z), p.z))
			st.fence("hamlet", fence)
			for k in 4:
				var hp := pos + b * Vector3(-10.0 + k * 2.2, 0, -19.0)
				var bale := PropMeshes.cylinder(0.75, 1.2, 10, Color(0.75, 0.62, 0.32))
				st.add_part("hamlet", r.mats.painted, bale, Transform3D(Basis(Vector3.FORWARD, PI * 0.5) * Basis(), Vector3(hp.x, r.ground(hp.x, hp.z) + 0.75, hp.z) + b * Vector3(0, 0, 0.6)))
		else:
			st.house("hamlet", pos, h["yaw"], size, h["roof"], h["wall"], h["roof_col"])
	# bus shelter
	var bs := r.roadside(sec, hamlet_s + 40.0, 1, 2.8)
	if bs["ok"]:
		var bp: Vector3 = bs["pos"]
		var yaw := StructureBuilder.yaw_of(-Vector3(bs["along"]).cross(Vector3.UP))
		var xf := StructureBuilder.yaw_xf(bp, yaw)
		st.add_part("hamlet", r.mats.metal, PropMeshes.box(Vector3(3.2, 0.1, 1.6), Vector3(0, 2.4, 0)), xf)
		st.add_part("hamlet", r.mats.glass, PropMeshes.box(Vector3(3.2, 2.2, 0.05), Vector3(0, 1.2, -0.75)), xf)
		for x: float in [-1.55, 1.55]:
			st.add_part("hamlet", r.mats.metal, PropMeshes.box(Vector3(0.08, 2.4, 1.5), Vector3(x, 1.2, 0)), xf)
		st.bench("hamlet", bp, yaw)
	# --- signs on the secondary road
	var hs := hamlet_s
	_board(r, sec, hs - 260.0, 1, "LOS ÁLAMOS", Vector2(2.4, 0.7))
	_board(r, sec, hs + 260.0, -1, "LOS ÁLAMOS", Vector2(2.4, 0.7))
	_speed(r, sec, hs - 230.0, 1, 40)
	_speed(r, sec, hs + 230.0, -1, 40)
	_speed(r, sec, hs + 240.0, 1, 60)
	_speed(r, sec, hs - 240.0, -1, 60)
	_speed(r, sec, 240.0, 1, 60)
	_speed(r, sec, sec.length - 90.0, -1, 60)
	var stop1 := r.roadside(sec, 22.0, -1, 1.8)
	st.stop_sign(stop1["pos"], stop1["face"])
	var stop2 := r.roadside(sec, sec.length - 22.0, 1, 1.8)
	st.stop_sign(stop2["pos"], stop2["face"])
	var ra := r.roadside(sec, 40.0, 1, 2.4)
	st.text_board(ra["pos"], ra["face"], Vector2(2.2, 0.9), blue, white, "%s\n%s" % [r.style.word("rest_area"), r.style.word("fuel")], 1, 2.0, 36)
	# utility poles with wires along the secondary road (left side), avoiding junctions and lay-bys
	var prev: Array[Vector3] = []
	var s := 260.0
	while s < sec.length - 160.0:
		var rs := r.roadside(sec, s, -1, 5.6)
		if rs["ok"] and absf(s - hs) > 12.0:
			var pole_pos: Vector3 = rs["pos"]
			pole_pos.y = r.ground(pole_pos.x, pole_pos.z)
			var tops := st.utility_pole("poles", pole_pos, StructureBuilder.yaw_of(rs["along"]) + PI * 0.5)
			if prev.size() == 3:
				for k in 3:
					st.wire("poles", prev[k], tops[k], 0.7)
			prev = tops
		else:
			prev = []
		s += 45.0
	st.set_range("poles", 900.0)
	# --- highway signs
	for dir: int in [1, -1]:
		var j1_side := "  >" if dir > 0 else "<  "
		var txt1 := ("LOS ÁLAMOS" + j1_side) if dir > 0 else (j1_side + "LOS ÁLAMOS")
		_board(r, hw, s_j1 - dir * 320.0, dir, "%s\n%s 1 km" % [txt1, r.style.word("rest_area")], Vector2(3.6, 1.3), 2, 44)
		_board(r, hw, s_j1 - dir * 1100.0, dir, "%s · %s\n1 km" % [r.style.word("rest_area"), r.style.word("fuel")], Vector2(3.4, 1.1), 2, 38, blue)
		var txt2 := ("LOS ÁLAMOS  >") if dir > 0 else ("<  LOS ÁLAMOS")
		_board(r, hw, s_j2 - dir * 300.0, dir, txt2, Vector2(3.0, 0.8), 2, 48)
		_speed(r, hw, s_j1 + dir * 250.0, dir, 90, r.style.word("trucks") + " 80")
		_speed(r, hw, s_j2 + dir * 250.0, dir, 90, r.style.word("trucks") + " 80")
	# bridges: name boards at both ends
	for rng in RoadBuilder.bridge_ranges(hw):
		var a := hw.row_s[rng.x]
		var b := hw.row_s[rng.y]
		_board(r, hw, a - 60.0, 1, "%s RÍO CLARO" % r.style.word("bridge"), Vector2(2.8, 0.6), 1, 40)
		_board(r, hw, b + 60.0, -1, "%s RÍO CLARO" % r.style.word("bridge"), Vector2(2.8, 0.6), 1, 40)
	# mountain pass at the highest point of the highway
	var top_s := 0.0
	var top_h := -INF
	for i in hw.rows():
		if hw.row_pos[i].y > top_h:
			top_h = hw.row_pos[i].y
			top_s = hw.row_s[i]
	_board(r, hw, top_s - 40.0, 1, "PASO DEL CÓNDOR", Vector2(3.0, 0.7), 1, 44)
	_board(r, hw, top_s + 40.0, -1, "PASO DEL CÓNDOR", Vector2(3.0, 0.7), 1, 44)
	# junction lamps (opposite side of the highway)
	st.set_range("junctions", 1500.0)
	for sj: float in [s_j1, s_j2]:
		for d: float in [-25.0, 25.0]:
			var lp := r.roadside(hw, sj + d, -1, 1.6)
			st.lamp_post("junctions", lp["pos"], StructureBuilder.yaw_of(-Vector3(lp["along"]).cross(Vector3.UP)), 10.0, 2.4)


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


# ------------------------------------------------------------------ test routes and screenshots

## Rest area -> secondary road back to junction 1 -> a full lap of the highway -> junction 2 ->
## the whole secondary road (hamlet) back towards the rest area.
func test_routes(r: WorldRegion) -> Array:
	var hw := r.road("highway")
	var sec := r.road("secondary")
	var s_end := s_j2
	while s_end < s_j1 + hw.length:
		s_end += hw.length
	return [[["lot", 0], ["secondary", -1.0, 0.0], ["highway", s_j1, s_end], ["secondary", sec.length, 260.0]]]


func shot_spots(r: WorldRegion) -> Array:
	var hw := r.road("highway")
	var lw := hw.profile.lane_width * 0.5
	var out := [["w02_junction1.jpg", "secondary", 60.0, -1.6, -1], ["w03_highway_east.jpg", "highway", s_j1 + 400.0, lw, 1],
		["w04_hamlet.jpg", "secondary", hamlet_s - 150.0, 1.6, 1]]
	var br := RoadBuilder.bridge_ranges(hw)
	for k in br.size():
		out.append(["w05_bridge_%d.jpg" % k, "highway", hw.row_s[br[k].x] - 60.0, lw, 1])
	out.append(["w09_junction2.jpg", "highway", s_j2 - 150.0, lw, 1])
	return out
