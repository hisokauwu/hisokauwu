## The airport of the master map, complete: the runway drawn on the map (3 200 × 45 m, east–west)
## gets a parallel taxiway with four connectors, an apron with six contact stands (jet bridges)
## and remote stands, the passenger terminal with its drop-off kerb and canopy, car parks, the
## control tower, three maintenance hangars and a fire station, the cargo terminal with truck
## docks and its yard, an airport warehouse and a fuel farm; runway, taxiway and apron
## markings, edge / threshold / taxiway / approach lights, taxiway and direction signs,
## windsocks and parked aircraft. A landside road (MasterAirport.add_access_road, built with the
## graph's roads) runs from the end of S9 at the Aeropuerto place to the terminal.
##
## Every position is in master metres (x east, z south): the runway and the place come from the
## map; the rest is laid out around them on the north side, between the runway and the place.
## All of it stands on the level ground of the airfield (MasterTerrainModel flats).
class_name MasterAirport
extends RefCounted

const TAXI_Z := 62620.0 ## taxiway A centre line (190 m north of the runway's)
const TAXI_W := 23.0
const TAXI_X := Vector2(80040.0, 83900.0)
const CONNECTORS := [80070.0, 81100.0, 82150.0, 83210.0] ## x of the runway–taxiway links
const APRON := Rect2(82250.0, 62385.0, 1650.0, 223.5) ## x, z, width, depth (to the taxiway)
const HANGAR_APRON := Rect2(81600.0, 62515.0, 650.0, 93.5)
const FIRE_APRON := Rect2(81455.0, 62580.0, 50.0, 28.5)
const TERMINAL := Rect2(82600.0, 62315.0, 500.0, 70.0)
const KERB := Rect2(82610.0, 62245.0, 480.0, 68.0) ## drop-off, between the road and the terminal
const LOTS := [Rect2(82600.0, 62100.0, 500.0, 130.0), Rect2(83140.0, 62100.0, 360.0, 130.0)]
const CARGO := Rect2(83560.0, 62300.0, 320.0, 85.0)
const CARGO_YARD := Rect2(83540.0, 62245.0, 360.0, 53.0)
const WAREHOUSE := Rect2(83960.0, 62292.0, 190.0, 80.0)
const WAREHOUSE_YARD := Rect2(83950.0, 62245.0, 250.0, 45.0)
const TOWER := Vector2(83330.0, 62345.0)
const FUEL := Vector2(84290.0, 62335.0)
const ROAD_Z := 62238.0 ## landside road along the airport
const ROAD_WEST_X := 82480.0
const TURN := Rect2(82398.0, 62200.0, 80.0, 76.0) ## turning area at the road's west end
const STANDS := [82670.0, 82742.0, 82814.0, 82886.0, 82958.0, 83030.0]
const REMOTE := [83180.0, 83260.0, 83400.0]
const CARGO_STANDS := [83650.0, 83810.0]
const LIVERY := [Color(0.1, 0.25, 0.55), Color(0.7, 0.12, 0.12), Color(0.1, 0.45, 0.35), Color(0.95, 0.55, 0.1), Color(0.2, 0.2, 0.45), Color(0.55, 0.1, 0.35)]

const WHITE := Color(0.93, 0.93, 0.9)
const YELLOW := Color(0.95, 0.75, 0.1)

static var report := {}


## The landside road: from the end of the graph road that reaches the Aeropuerto place, on along
## the airport to the terminal (not a road of the graph: the tests keep it apart).
static func add_access_road(sdef: MasterSectorDefinition, r: WorldRegion) -> RoadPath:
	var place := Vector2.ZERO
	for p in sdef.world.places:
		if str(p["kind"]) == "airport":
			place = MasterSectorDefinition.to_local(Vector2(float(p["x"]), float(p["z"])))
	if place == Vector2.ZERO:
		return null
	var best: RoadPath = null
	var at_end := true
	var bd := 60.0
	for ri in sdef.road_info:
		var rd: RoadPath = ri["road"]
		for e in [true, false]:
			var o := rd.frame_at(rd.length if e else 0.0).origin
			var d := Vector2(o.x, o.z).distance_to(place)
			if d < bd:
				bd = d
				best = rd
				at_end = e
	if best == null:
		return null
	var o0 := best.frame_at(best.length if at_end else 0.0).origin
	var o1 := best.frame_at(best.length - 12.0 if at_end else 12.0).origin
	var p0 := Vector2(o0.x, o0.z)
	var dir := (p0 - Vector2(o1.x, o1.z)).normalized()
	var pts := PackedVector2Array([p0, p0 + dir * 120.0])
	for m in [Vector2(84720.0, 62030.0), Vector2(84350.0, 62215.0), Vector2(83950.0, ROAD_Z), Vector2(ROAD_WEST_X, ROAD_Z)]:
		pts.append(MasterSectorDefinition.to_local(m))
	var radii := PackedFloat32Array([0.0, 110.0, 160.0, 200.0, 300.0, 0.0])
	var rp := r.add_road("M_AEROPUERTO_ACCESO", "Acceso al Aeropuerto", MasterSectorDefinition.profile_for("secondary"), pts, radii, false)
	return rp


# ------------------------------------------------------------------ helpers

static func _l(m: Vector2) -> Vector2:
	return MasterSectorDefinition.to_local(m)


static func _v(m: Vector2, y: float) -> Vector3:
	var q := _l(m)
	return Vector3(q.x, y, q.y)


## A paved rectangle (master rect: x, z, width along x, depth along z) at height h.
static func _rect_pad(region: MasterSectorRegion, parent: Node3D, rc: Rect2, h: float, mat: Material, area_name: String) -> void:
	MasterLandmarks._pad(region, parent, _v(rc.get_center(), h), Vector3.RIGHT, rc.size, mat, area_name)


## A flat marking (painted box 4 cm thick) centred on master m, size (along x, along z), turned yaw.
static func _mark(s: StructureBuilder, m: Vector2, h: float, size: Vector2, col: Color, yaw := 0.0) -> void:
	s.add_part("airport_marks", s.mats.painted, MasterLandmarks._box(Vector3(size.x, 0.04, size.y), Vector3.ZERO, col), Transform3D(Basis(Vector3.UP, yaw), _v(m, h + 0.02)))


static func _lamp_mat(mats: WorldMaterials, col: Color, energy: float) -> ShaderMaterial:
	var m := mats.lamp.duplicate() as ShaderMaterial
	m.set_shader_parameter("on_color", col)
	m.set_shader_parameter("energy", energy)
	mats.night_materials.append(m)
	return m


# ------------------------------------------------------------------ build

## Everything but the runway pad itself (MasterLandmarks lays it): h = the runway surface height.
static func build(region: MasterSectorRegion, parent: Node3D, rc: Vector2, length: float, width: float, h: float) -> void:
	report.clear()
	var s := region.structures
	var mats := region.mats
	# paved areas: taxiway, connectors, aprons, kerb, car parks, yards, turning area
	_rect_pad(region, parent, Rect2(TAXI_X.x, TAXI_Z - TAXI_W * 0.5, TAXI_X.y - TAXI_X.x, TAXI_W), h, mats.lot, "TaxiwayA")
	var rw_n := rc.y - width * 0.5 # runway's north edge (z)
	var tx_s := TAXI_Z + TAXI_W * 0.5
	for k in CONNECTORS.size():
		_rect_pad(region, parent, Rect2(CONNECTORS[k] - TAXI_W * 0.5, tx_s, TAXI_W, rw_n - tx_s), h, mats.lot, "Connector%d" % k)
	_rect_pad(region, parent, APRON, h, mats.concrete, "Apron")
	_rect_pad(region, parent, HANGAR_APRON, h, mats.concrete, "HangarApron")
	_rect_pad(region, parent, FIRE_APRON, h, mats.lot, "FireApron")
	_rect_pad(region, parent, KERB, h, mats.lot, "Kerb")
	for k in LOTS.size():
		_rect_pad(region, parent, LOTS[k], h, mats.lot, "CarPark%d" % k)
	_rect_pad(region, parent, CARGO_YARD, h, mats.lot, "CargoYard")
	_rect_pad(region, parent, WAREHOUSE_YARD, h, mats.lot, "WarehouseYard")
	_rect_pad(region, parent, TURN, h, mats.lot, "TurningArea")
	# no buildings or trees of the towns on the airport
	var a0 := _l(Vector2(81350.0, 62060.0))
	var a1 := _l(Vector2(84400.0, 62660.0))
	region.no_build.append(PackedVector2Array([a0, Vector2(a1.x, a0.y), a1, Vector2(a0.x, a1.y)]))
	_markings(s, rc, length, width, h)
	_lights(region, s, rc, length, width, h)
	var aset := BuildingSet.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	_terminal(region, aset, s, h)
	_tower(aset, h)
	_hangars(aset, s, h)
	_cargo(aset, s, rng, h)
	var aircraft := _aircraft_all(s, h)
	var cars := _car_parks(s, rng, h)
	_signs(s, rc, h)
	var node := Node3D.new()
	node.name = "AirportBuildings"
	parent.add_child(node)
	aset.build(node, region.facade_mat, mats.painted, region.far_box, true)
	s.set_range("airport_marks", 2500.0)
	s.set_range("airport_lights", 3000.0)
	s.set_range("airport_aircraft", 2500.0)
	s.set_range("airport_cars", 900.0)
	s.set_range("airport_props", 1200.0)
	report.merge({"buildings": aset.counts.duplicate(), "aircraft": aircraft, "parked_cars": cars, "stands": STANDS.size() + REMOTE.size() + CARGO_STANDS.size(),
		"terminal": _v(TERMINAL.get_center(), h), "kerb": _v(KERB.get_center(), h), "tower": _v(TOWER, h), "cargo": _v(CARGO.get_center(), h),
		"facade_vertices": aset.facade.vertex_count(), "detail_vertices": aset.detail.vertex_count()})


# ------------------------------------------------------------------ markings

## Seven-segment numbers for the runway designators (9 m tall, read from the approach).
const SEGS := {"0": "abcdef", "2": "abged", "7": "abc", "9": "abcdfg"}


static func _digit(s: StructureBuilder, c: Vector2, up: Vector2, h: float, ch: String) -> void:
	var rt := Vector2(-up.y, up.x) # the reader's right (x east, z south)
	var W := 4.2
	var H := 9.0
	var t := 0.9
	var segs: String = SEGS.get(ch, "")
	var yaw_v := atan2(up.x, up.y) # box z along up
	for g in segs:
		var o := Vector2.ZERO
		var sz := Vector2.ZERO # (across, along up)
		match g:
			"a": o = up * (H * 0.5); sz = Vector2(W, t)
			"g": o = Vector2.ZERO; sz = Vector2(W, t)
			"d": o = -up * (H * 0.5); sz = Vector2(W, t)
			"b": o = rt * (W * 0.5) + up * (H * 0.25); sz = Vector2(t, H * 0.5)
			"c": o = rt * (W * 0.5) - up * (H * 0.25); sz = Vector2(t, H * 0.5)
			"e": o = -rt * (W * 0.5) - up * (H * 0.25); sz = Vector2(t, H * 0.5)
			"f": o = -rt * (W * 0.5) + up * (H * 0.25); sz = Vector2(t, H * 0.5)
		_mark(s, c + o, h, sz, WHITE, yaw_v)


static func _markings(s: StructureBuilder, rc: Vector2, length: float, width: float, h: float) -> void:
	var x0 := rc.x - length * 0.5
	var x1 := rc.x + length * 0.5
	var hw := width * 0.5
	# edge lines
	for e in [-1.0, 1.0]:
		_mark(s, Vector2(rc.x, rc.y + e * (hw - 0.6)), h, Vector2(length - 10.0, 0.9), WHITE)
	for end in [[x0, 1.0, "09"], [x1, -1.0, "27"]]:
		var ex: float = end[0]
		var dirx: float = end[1]
		# threshold piano keys: 8 stripes each side of the centre line
		for side in [-1.0, 1.0]:
			for q in 8:
				_mark(s, Vector2(ex + dirx * 21.0, rc.y + side * (3.0 + q * 2.4)), h, Vector2(30.0, 1.6), WHITE)
		# designator
		var up := Vector2(dirx, 0.0)
		var num: String = end[2]
		var rt := Vector2(0.0, dirx) # reader's right when facing +x is +z (south)
		_digit(s, Vector2(ex + dirx * 55.0, rc.y) - rt * 3.4, up, h, num[0])
		_digit(s, Vector2(ex + dirx * 55.0, rc.y) + rt * 3.4, up, h, num[1])
		# touchdown zone (150, 300, 450, 600 m) and aiming point (400 m)
		for tz in [[150.0, 3], [300.0, 3], [450.0, 2], [600.0, 2]]:
			for side in [-1.0, 1.0]:
				for b in int(tz[1]):
					_mark(s, Vector2(ex + dirx * (float(tz[0]) + 11.0), rc.y + side * (4.0 + b * 3.0)), h, Vector2(22.5, 1.8), WHITE)
		for side in [-1.0, 1.0]:
			_mark(s, Vector2(ex + dirx * 425.0, rc.y + side * 12.5), h, Vector2(50.0, 7.0), WHITE)
	# taxiway: yellow centre lines, holding positions (70 m from the runway centre line)
	_mark(s, Vector2((TAXI_X.x + TAXI_X.y) * 0.5, TAXI_Z), h, Vector2(TAXI_X.y - TAXI_X.x - 10.0, 0.3), YELLOW)
	var rw_n := rc.y - width * 0.5
	for cx in CONNECTORS:
		var z0 := TAXI_Z
		_mark(s, Vector2(cx, (z0 + rw_n) * 0.5 + 2.0), h, Vector2(0.3, rw_n - z0 + 4.0), YELLOW)
		var hz := rc.y - 70.0
		for q in 2:
			_mark(s, Vector2(cx, hz - q * 0.6), h, Vector2(TAXI_W - 1.0, 0.3), YELLOW)
		for d in 6:
			for q in 2:
				_mark(s, Vector2(cx - TAXI_W * 0.5 + 2.0 + d * 3.8, hz - 2.0 - q * 0.6), h, Vector2(2.0, 0.3), YELLOW)
	# stands: lead-in lines from the taxiway, stop bars (nose) and the apron's service road edge
	for sx in STANDS + REMOTE + CARGO_STANDS:
		var nose: float = APRON.position.y + (12.0 if sx in STANDS else 32.0)
		_mark(s, Vector2(sx, (nose + TAXI_Z) * 0.5), h, Vector2(0.3, TAXI_Z - nose), YELLOW)
		_mark(s, Vector2(sx, nose + 2.0), h, Vector2(4.0, 0.5), YELLOW)
	for e in [APRON.position.y + 6.0, APRON.position.y + 6.8]:
		_mark(s, Vector2(APRON.get_center().x, e), h, Vector2(APRON.size.x - 20.0, 0.25), WHITE)
	# car park bays: white lines, 2.5 m apart, rows of 5 m with 7 m aisles
	for lot: Rect2 in LOTS:
		var z: float = lot.position.y + 4.0
		while z + 5.0 < lot.end.y - 4.0:
			var x := lot.position.x + 6.0
			while x < lot.end.x - 6.0:
				_mark(s, Vector2(x, z + 2.5), h, Vector2(0.12, 5.0), WHITE)
				x += 2.5
			z += 12.0
	# kerb: zebra crossing to the terminal doors and the drop-off bays
	for q in 8:
		_mark(s, Vector2(82850.0 - 7.0 + q * 2.0, KERB.position.y + 30.0), h, Vector2(1.0, 8.0), WHITE)
	_mark(s, Vector2(KERB.get_center().x, KERB.position.y + 22.0), h, Vector2(KERB.size.x - 20.0, 0.2), WHITE)


# ------------------------------------------------------------------ lights

static func _lights(region: MasterSectorRegion, s: StructureBuilder, rc: Vector2, length: float, width: float, h: float) -> void:
	var mats := region.mats
	var green := _lamp_mat(mats, Color(0.25, 1.0, 0.4), 3.0)
	var red := _lamp_mat(mats, Color(1.0, 0.15, 0.1), 3.0)
	var blue := _lamp_mat(mats, Color(0.25, 0.4, 1.0), 3.0)
	var hw := width * 0.5
	var x0 := rc.x - length * 0.5
	var x1 := rc.x + length * 0.5
	var unit := PropMeshes.box(Vector3(0.3, 0.35, 0.3), Vector3(0, 0.17, 0))
	# runway edge lights every 60 m, threshold (green) and end (red) bars
	var x := x0 + 30.0
	while x < x1:
		for e in [-1.0, 1.0]:
			s.add_part("airport_lights", mats.lamp_white, unit, Transform3D(Basis(), _v(Vector2(x, rc.y + e * (hw + 1.5)), h)))
		x += 60.0
	for q in 12:
		var z: float = rc.y - hw + 2.0 + q * (width - 4.0) / 11.0
		s.add_part("airport_lights", green, unit, Transform3D(Basis(), _v(Vector2(x0 + 1.0, z), h)))
		s.add_part("airport_lights", red, unit, Transform3D(Basis(), _v(Vector2(x0 - 1.0, z), h)))
		s.add_part("airport_lights", green, unit, Transform3D(Basis(), _v(Vector2(x1 - 1.0, z), h)))
		s.add_part("airport_lights", red, unit, Transform3D(Basis(), _v(Vector2(x1 + 1.0, z), h)))
	# approach lights: a bar every 30 m out to 300 m, a cross bar at 150 m, on short posts
	for end in [[x0, -1.0], [x1, 1.0]]:
		for q in range(1, 11):
			var bx: float = float(end[0]) + float(end[1]) * q * 30.0
			var half := 15.0 if q == 5 else 7.5
			var n := 7 if q == 5 else 5
			for k in n:
				var z: float = rc.y - half + k * half * 2.0 / (n - 1)
				var p := _v(Vector2(bx, z), h)
				s.add_part("airport_lights", mats.metal, PropMeshes.cylinder(0.08, 1.2, 6), Transform3D(Basis(), p))
				s.add_part("airport_lights", mats.lamp_white, PropMeshes.box(Vector3(0.35, 0.3, 0.35), Vector3(0, 1.3, 0)), Transform3D(Basis(), p))
	# taxiway edge lights (blue) every 50 m on both sides
	x = TAXI_X.x + 25.0
	while x < TAXI_X.y:
		for e in [-1.0, 1.0]:
			var z: float = TAXI_Z + e * (TAXI_W * 0.5 + 1.2)
			if e < 0.0 and x > APRON.position.x - 5.0:
				continue # the apron side is open
			s.add_part("airport_lights", blue, unit, Transform3D(Basis(), _v(Vector2(x, z), h)))
		x += 50.0
	# apron flood-light masts and car-park lamps
	var mx := APRON.position.x + 60.0
	while mx < APRON.end.x:
		var p := _v(Vector2(mx, APRON.position.y + 4.0), h)
		s.lamp_post("airport_props", p, PI, 22.0, 1.2, false)
		mx += 160.0
	for lot: Rect2 in LOTS:
		var lx := lot.position.x + 20.0
		while lx < lot.end.x:
			s.lamp_post("airport_props", _v(Vector2(lx, lot.position.y + 64.0), h), 0.0, 9.0, 1.4, false)
			lx += 60.0
	for q in 6:
		s.night_light(_v(Vector2(KERB.position.x + 40.0 + q * 80.0, KERB.position.y + 40.0), h + 7.0), 30.0, Color(1.0, 0.88, 0.7), 1.5)


# ------------------------------------------------------------------ buildings

## Passenger terminal: a long glazed hall (two levels) with a higher central hall, a canopy over
## the drop-off kerb, six jet bridges to the contact stands.
static func _terminal(region: MasterSectorRegion, aset: BuildingSet, s: StructureBuilder, h: float) -> void:
	var c := TERMINAL.get_center()
	var xf := Transform3D(Basis(), _v(c, h - 0.05))
	var wall := Color(0.86, 0.88, 0.89)
	var roof := Color(0.62, 0.65, 0.68)
	BuildingKit.block(aset.facade, xf, Vector3.ZERO, TERMINAL.size.x, TERMINAL.size.y, 17.0, BuildingKit.S_TERMINAL, wall, 0, BuildingKit.S_ROOF_METAL, roof)
	BuildingKit.block(aset.facade, xf, Vector3(0, 0, -4.0), 190.0, 60.0, 26.0, BuildingKit.S_TERMINAL, wall, 1, BuildingKit.S_ROOF_METAL, roof * Color(0.92, 0.92, 0.92))
	# canopy over the kerb, on columns
	BuildingKit.block(aset.facade, xf, Vector3(0, 9.0, -TERMINAL.size.y * 0.5 - 12.0), TERMINAL.size.x - 40.0, 24.0, 1.4, BuildingKit.S_CONCRETE, Color(0.9, 0.9, 0.9), 0, BuildingKit.S_ROOF_METAL, roof, 0.0)
	for q in 12:
		BuildingKit.dbox(aset.detail, xf, Vector3(0.6, 9.0, 0.6), Vector3(-TERMINAL.size.x * 0.5 + 40.0 + q * 38.0, 4.5, -TERMINAL.size.y * 0.5 - 22.0), Color(0.75, 0.76, 0.78))
	BuildingKit.roof_units(aset, xf, 400.0, 50.0, 17.0, RandomNumberGenerator.new(), false)
	aset.add_hull(xf, Vector3(TERMINAL.size.x, 26.0, TERMINAL.size.y), wall, "terminal")
	aset.count("terminal")
	# jet bridges: from the front wall to the front door of the aircraft at each stand
	for sx in STANDS:
		var a := _v(Vector2(sx - 12.0, TERMINAL.end.y), h)
		var b := _v(Vector2(sx - 2.6, APRON.position.y + 19.0), h)
		var d := Vector3(b.x - a.x, 0, b.z - a.z)
		var mid := (a + b) * 0.5
		var bxf := Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), mid)
		BuildingKit.dbox(aset.detail, bxf, Vector3(3.2, 3.0, d.length()), Vector3(0, 4.6, 0), Color(0.78, 0.8, 0.82))
		BuildingKit.dcyl(aset.detail, Transform3D(Basis(), b), 2.2, 3.2, Vector3(0, 3.1, 0), Color(0.7, 0.72, 0.74), 10)
		BuildingKit.dbox(aset.detail, Transform3D(Basis(), b), Vector3(0.5, 3.1, 0.5), Vector3(0, 1.55, 0), Color(0.4, 0.4, 0.42))
		aset.count("jet_bridge")
	# the terminal's names (landside and airside)
	var front := _v(Vector2(c.x, TERMINAL.position.y - 0.5), h)
	s.text_board(front + Vector3(0, 12.0, 0), Vector3(0, 0, -1), Vector2(36.0, 4.0), Color(0.1, 0.25, 0.55), Color.WHITE, "AEROPUERTO  ·  TERMINAL 1", 0, 0.0, 96)
	s.text_board(front + Vector3(-120.0, 4.0, -24.5), Vector3(0, 0, -1), Vector2(10.0, 1.6), Color(0.1, 0.1, 0.12), Color(1.0, 0.85, 0.2), "SALIDAS", 0, 0.0, 72)
	s.text_board(front + Vector3(120.0, 4.0, -24.5), Vector3(0, 0, -1), Vector2(10.0, 1.6), Color(0.1, 0.1, 0.12), Color(1.0, 0.85, 0.2), "LLEGADAS", 0, 0.0, 72)


## Control tower: a base building, a concrete shaft, the glazed cab with its roof and antenna.
static func _tower(aset: BuildingSet, h: float) -> void:
	var xf := Transform3D(Basis(), _v(TOWER, h - 0.05))
	BuildingKit.block(aset.facade, xf, Vector3.ZERO, 32.0, 20.0, 9.0, BuildingKit.S_OFFICE, Color(0.75, 0.77, 0.79), 2)
	BuildingKit.block(aset.facade, xf, Vector3(0, 9.0, 0), 9.0, 9.0, 40.0, BuildingKit.S_CONCRETE, Color(0.86, 0.85, 0.82), 0, BuildingKit.S_CONCRETE, Color(0.8, 0.8, 0.78), 0.0)
	BuildingKit.block(aset.facade, xf, Vector3(0, 46.0, 0), 13.0, 13.0, 3.0, BuildingKit.S_CONCRETE, Color(0.86, 0.85, 0.82), 0, BuildingKit.S_CONCRETE, Color(0.8, 0.8, 0.78), 0.0)
	BuildingKit.block(aset.facade, xf, Vector3(0, 49.0, 0), 15.0, 15.0, 5.5, BuildingKit.S_TOWER_GLASS, Color(0.3, 0.3, 0.32), 0, BuildingKit.S_CONCRETE, Color(0.8, 0.8, 0.78), 0.0)
	BuildingKit.block(aset.facade, xf, Vector3(0, 54.5, 0), 17.0, 17.0, 1.4, BuildingKit.S_CONCRETE, Color(0.9, 0.9, 0.88), 0, BuildingKit.S_ROOF_FLAT, Color(0.4, 0.4, 0.4), 0.0)
	BuildingKit.dcyl(aset.detail, xf, 0.25, 9.0, Vector3(3.0, 55.9, 3.0), Color(0.85, 0.2, 0.15), 6)
	BuildingKit.dbox(aset.detail, xf, Vector3(3.0, 1.2, 3.0), Vector3(-4.0, 56.5, -4.0), Color(0.9, 0.9, 0.9))
	aset.add_hull(xf, Vector3(32.0, 9.0, 20.0), Color(0.75, 0.77, 0.79), "control_tower")
	aset.add_hull(xf, Vector3(17.0, 56.0, 17.0), Color(0.86, 0.85, 0.82), "control_tower_shaft")
	aset.count("control_tower")


## Three maintenance hangars facing the taxiway (big doors), and the fire station.
static func _hangars(aset: BuildingSet, s: StructureBuilder, h: float) -> void:
	var w := 195.0
	var d := 85.0
	for q in 3:
		var c := Vector2(HANGAR_APRON.position.x + 10.0 + w * 0.5 + q * (w + 10.0), HANGAR_APRON.position.y - d * 0.5)
		var xf := Transform3D(Basis(), _v(c, h - 0.05))
		var clad: Color = BuildingKit.IND_CLAD[q % BuildingKit.IND_CLAD.size()]
		BuildingKit.block(aset.facade, xf, Vector3.ZERO, w, d, 22.0, BuildingKit.S_INDUSTRIAL, clad, q, BuildingKit.S_ROOF_METAL, BuildingKit.IND_ROOF[q % 3], BuildingKit.SINK, 0.0, false)
		BuildingKit.pitched_roof(aset.facade, xf, Vector3(0, 22.0, 0), w, d, 5.0, BuildingKit.S_ROOF_METAL, BuildingKit.IND_ROOF[q % 3], BuildingKit.S_INDUSTRIAL, clad, q, 22.0, 0.6)
		# the hangar door (sliding panels) across most of the front
		BuildingKit.block(aset.facade, xf, Vector3(0, 0, d * 0.5 + 0.4), w - 14.0, 0.8, 19.0, BuildingKit.S_DOOR, Color(0.78, 0.8, 0.82), 0, BuildingKit.S_ROOF_FLAT, Color(0.5, 0.5, 0.5), 0.2)
		aset.add_hull(xf, Vector3(w, 25.0, d), clad, "hangar")
		aset.count("hangar")
		s.text_board(_v(c + Vector2(0, d * 0.5 + 1.2), h + 20.5), Vector3(0, 0, 1), Vector2(14.0, 2.2), Color(0.1, 0.25, 0.55), Color.WHITE, "HANGAR %d" % (q + 1), 0, 0.0, 80)
	# fire station: red doors to the taxiway
	var fc := Vector2(FIRE_APRON.get_center().x, FIRE_APRON.position.y - 13.0)
	var fxf := Transform3D(Basis(), _v(fc, h - 0.05))
	BuildingKit.block(aset.facade, fxf, Vector3.ZERO, 46.0, 24.0, 9.0, BuildingKit.S_BRICK, BuildingKit.BRICK[0], 1)
	BuildingKit.parapet(aset.facade, fxf, Vector3.ZERO, 46.0, 24.0, 9.0, Color(0.8, 0.8, 0.78))
	for q in 4:
		BuildingKit.block(aset.facade, fxf, Vector3(-16.5 + q * 11.0, 0, 12.3), 8.0, 0.6, 5.5, BuildingKit.S_DOOR, Color(0.72, 0.1, 0.08), 0, BuildingKit.S_ROOF_FLAT, Color(0.5, 0.5, 0.5), 0.2)
	aset.add_hull(fxf, Vector3(46.0, 9.0, 24.0), BuildingKit.BRICK[0], "fire_station")
	aset.count("fire_station")
	s.text_board(_v(fc + Vector2(0, 12.7), h + 7.4), Vector3(0, 0, 1), Vector2(12.0, 1.4), Color(0.75, 0.08, 0.06), Color.WHITE, "BOMBEROS AEROPUERTO", 0, 0.0, 64)


## Cargo terminal (airside front, truck docks on the landside), its office, an airport
## warehouse with docks to its yard, the fuel farm.
static func _cargo(aset: BuildingSet, s: StructureBuilder, rng: RandomNumberGenerator, h: float) -> void:
	var c := CARGO.get_center()
	var xf := Transform3D(Basis(), _v(c, h - 0.05))
	var clad := Color(0.62, 0.68, 0.74)
	BuildingKit.block(aset.facade, xf, Vector3.ZERO, CARGO.size.x, CARGO.size.y, 15.0, BuildingKit.S_INDUSTRIAL, clad, 1, BuildingKit.S_ROOF_METAL, BuildingKit.IND_ROOF[1])
	# airside doors
	for q in 6:
		BuildingKit.block(aset.facade, xf, Vector3(-125.0 + q * 50.0, 0, CARGO.size.y * 0.5 + 0.3), 14.0, 0.6, 9.0, BuildingKit.S_DOOR, Color(0.8, 0.8, 0.8), 0, BuildingKit.S_ROOF_FLAT, Color(0.5, 0.5, 0.5), 0.2)
	# landside truck docks: doors, dock levellers, buffers
	var back := -CARGO.size.y * 0.5
	var k := 0
	var x := -CARGO.size.x * 0.5 + 14.0
	while x < CARGO.size.x * 0.5 - 70.0:
		BuildingKit.dbox(aset.detail, xf, Vector3(3.2, 3.6, 0.15), Vector3(x, 2.9, back - 0.1), BuildingKit.IND_DOOR[0])
		BuildingKit.dbox(aset.detail, xf, Vector3(3.6, 1.2, 2.0), Vector3(x, 0.6, back - 1.0), Color(0.45, 0.46, 0.48))
		BuildingKit.dbox(aset.detail, xf, Vector3(4.0, 0.6, 0.5), Vector3(x, 4.95, back - 0.3), Color(0.15, 0.15, 0.16))
		x += 6.5
		k += 1
	# the office at the east end of the landside
	BuildingKit.office(aset, Transform3D(Basis(Vector3.UP, PI), _v(Vector2(CARGO.end.x - 35.0, CARGO.position.y - 11.0), h - 0.05)), rng, 60.0, 20.0, 12.0)
	aset.add_hull(xf, Vector3(CARGO.size.x, 15.0, CARGO.size.y), clad, "cargo_terminal")
	aset.count("cargo_terminal")
	report["cargo_docks"] = k
	s.text_board(_v(Vector2(c.x - 60.0, CARGO.position.y - 0.5), h + 12.0), Vector3(0, 0, -1), Vector2(26.0, 2.6), Color(0.1, 0.25, 0.55), Color.WHITE, "TERMINAL DE CARGA", 0, 0.0, 88)
	# airport warehouse: front (docks) to its yard on the road
	BuildingKit.warehouse(aset, Transform3D(Basis(Vector3.UP, PI), _v(WAREHOUSE.get_center(), h - 0.05)), rng, WAREHOUSE.size.x - 16.0, WAREHOUSE.size.y)
	# fuel farm: four tanks in a bund
	for q in 4:
		var tc := FUEL + Vector2((q % 2) * 34.0 - 17.0, (q / 2) * 34.0 - 17.0)
		var txf := Transform3D(Basis(), _v(tc, h - 0.05))
		BuildingKit.dcyl(aset.detail, txf, 12.0, 13.0, Vector3.ZERO, Color(0.9, 0.9, 0.88), 16, 11.0)
		aset.add_hull(txf, Vector3(24.0, 13.0, 24.0), Color(0.9, 0.9, 0.88), "fuel_tank")
		aset.count("fuel_tank")
	BuildingKit.block(aset.facade, Transform3D(Basis(), _v(FUEL, h - 0.05)), Vector3.ZERO, 80.0, 80.0, 0.0, BuildingKit.S_CONCRETE, Color(0.7, 0.7, 0.68), 0, BuildingKit.S_CONCRETE, Color(0.62, 0.62, 0.6), 0.5)


# ------------------------------------------------------------------ aircraft, cars, signs

## A twin-engine airliner (low poly, ~40 m long, 36 m span), nose towards +Z, on the ground.
static func airliner(tail: Color, sc := 1.0) -> MeshData:
	var md := MeshData.new()
	md.use_colors = true
	var white := Color(0.94, 0.94, 0.95)
	var grey := Color(0.7, 0.72, 0.75)
	var dark := Color(0.12, 0.13, 0.15)
	var along := Basis(Vector3.RIGHT, PI * 0.5) # cylinder axis (Y) along +Z
	var y := 3.6
	md.append(_cyl(2.0, 31.0, white, 12), Transform3D(along, Vector3(0, y, -16.0)))
	md.append(_cyl(2.0, 5.0, white, 12, 0.6), Transform3D(along, Vector3(0, y, 15.0))) # nose
	md.append(_cyl(2.0, 6.0, white, 12, 0.5), Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, y + 0.4, -16.0))) # tail cone
	md.append(PropMeshes.box(Vector3(2.6, 0.5, 1.0), Vector3(0, y + 1.0, 17.0), dark), Transform3D()) # cockpit windows
	# wings (swept), engines, tail
	for side in [-1.0, 1.0]:
		var wing := PropMeshes.box(Vector3(16.0, 0.5, 5.5), Vector3(side * 9.5, 0, 0), grey)
		md.append(wing, Transform3D(Basis(Vector3.UP, side * -0.42), Vector3(0, y - 1.1, -1.0)))
		md.append(_cyl(1.25, 4.6, grey, 10), Transform3D(along, Vector3(side * 6.2, y - 2.2, 0.8)))
		md.append(PropMeshes.box(Vector3(6.5, 0.3, 2.4), Vector3(side * 3.6, 0, 0), white), Transform3D(Basis(Vector3.UP, side * -0.5), Vector3(0, y + 0.6, -17.0)))
	md.append(PropMeshes.box(Vector3(0.45, 7.0, 5.0), Vector3(0, y + 4.8, -17.5), tail), Transform3D())
	# landing gear
	for g in [Vector3(0, 0, 12.0), Vector3(-2.8, 0, -1.5), Vector3(2.8, 0, -1.5)]:
		md.append(PropMeshes.box(Vector3(0.5, y - 1.6, 0.5), g + Vector3(0, (y - 1.6) * 0.5, 0), dark), Transform3D())
		md.append(PropMeshes.box(Vector3(0.9, 1.1, 1.1), g + Vector3(0, 0.55, 0), dark), Transform3D())
	var out := MeshData.new()
	out.use_colors = true
	out.append(md, Transform3D(Basis().scaled(Vector3.ONE * sc), Vector3.ZERO))
	return out


static func _cyl(r: float, len_m: float, col: Color, sides: int, top_scale := 1.0) -> MeshData:
	var c := PropMeshes.cylinder(r, len_m, sides, col, Vector3.ZERO, true, r * top_scale)
	for k in c.colors.size():
		c.colors[k] = col
	return c


static func _aircraft_all(s: StructureBuilder, h: float) -> int:
	var n := 0
	var spots := [] # [master pos of the centre, scale, tail colour]
	for q in STANDS.size():
		spots.append([Vector2(STANDS[q], APRON.position.y + 12.0 + 20.0), 1.0, LIVERY[q % LIVERY.size()]])
	for q in REMOTE.size():
		spots.append([Vector2(REMOTE[q], APRON.position.y + 32.0 + 20.0), 0.85, LIVERY[(q + 3) % LIVERY.size()]])
	for q in CARGO_STANDS.size():
		spots.append([Vector2(CARGO_STANDS[q], APRON.position.y + 32.0 + 26.0), 1.3, Color(0.85, 0.45, 0.1) if q == 0 else Color(0.35, 0.1, 0.45)])
	spots.append([Vector2(HANGAR_APRON.position.x + 107.0, HANGAR_APRON.position.y + 40.0), 0.6, LIVERY[1]])
	for sp in spots:
		var sc: float = sp[1]
		var xf := Transform3D(Basis(Vector3.UP, PI), _v(sp[0], h))
		s.add_part("airport_aircraft", s.mats.painted, airliner(sp[2], sc), xf)
		s.add_box_collider("airport", Vector3(4.2, 4.2, 40.0) * sc, xf * Transform3D(Basis(), Vector3(0, 3.6 * sc, 0)))
		s.add_box_collider("airport", Vector3(34.0, 1.0, 6.0) * sc, xf * Transform3D(Basis(), Vector3(0, 2.5 * sc, -1.0 * sc)))
		n += 1
	return n


## Parked cars in the car parks' bays (about two out of three taken).
static func _car_parks(s: StructureBuilder, rng: RandomNumberGenerator, h: float) -> int:
	var cols := [Color(0.85, 0.85, 0.86), Color(0.12, 0.12, 0.13), Color(0.55, 0.57, 0.6), Color(0.6, 0.1, 0.08), Color(0.12, 0.22, 0.45), Color(0.3, 0.32, 0.3), Color(0.92, 0.92, 0.9)]
	var n := 0
	for lot: Rect2 in LOTS:
		var z: float = lot.position.y + 4.0
		var row := 0
		while z + 5.0 < lot.end.y - 4.0:
			var x := lot.position.x + 7.25
			while x < lot.end.x - 6.0:
				if rng.randf() < 0.66:
					var col: Color = cols[rng.randi() % cols.size()]
					var face := 0.0 if row % 2 == 0 else PI
					var xf := Transform3D(Basis(Vector3.UP, face + rng.randf_range(-0.04, 0.04)), _v(Vector2(x, z + 2.5), h))
					s.add_part("airport_cars", s.mats.painted, MasterLandmarks._box(Vector3(1.8, 0.75, 4.3), Vector3(0, 0.55, 0), col), xf)
					s.add_part("airport_cars", s.mats.painted, MasterLandmarks._box(Vector3(1.6, 0.55, 2.2), Vector3(0, 1.2, -0.2), col * Color(0.7, 0.75, 0.8)), xf)
					n += 1
				x += 2.5
			z += 12.0
			row += 1
	return n


static func _signs(s: StructureBuilder, rc: Vector2, h: float) -> void:
	var navy := Color(0.1, 0.25, 0.55)
	# on the access road
	s.text_board(_v(Vector2(84600.0, 62125.0), h), Vector3(0.6, 0, -0.8).normalized(), Vector2(6.0, 2.4), navy, Color.WHITE, "AEROPUERTO\nSalidas · Llegadas\nCarga · Aparcamiento", 2, 2.4, 60)
	s.text_board(_v(Vector2(83930.0, ROAD_Z - 9.0), h), Vector3(1, 0, 0), Vector2(5.0, 1.6), navy, Color.WHITE, "CARGA  ↓\nTERMINAL  ←", 2, 2.2, 56)
	s.text_board(_v(Vector2(83120.0, ROAD_Z - 9.0), h), Vector3(1, 0, 0), Vector2(5.0, 1.6), navy, Color.WHITE, "P  Aparcamiento", 2, 2.2, 56)
	# taxiway signs (yellow on black: location, red: runway holding position)
	for k in CONNECTORS.size():
		var cx: float = CONNECTORS[k]
		var p := _v(Vector2(cx - TAXI_W * 0.5 - 4.0, rc.y - 72.0), h)
		s.text_board(p, Vector3(0, 0, -1), Vector2(3.0, 1.0), Color(0.75, 0.08, 0.06), Color.WHITE, "09-27", 2, 0.6, 64)
		s.text_board(_v(Vector2(cx + TAXI_W * 0.5 + 4.0, TAXI_Z - 18.0), h), Vector3(0, 0, -1), Vector2(2.4, 1.0), Color(0.08, 0.08, 0.08), YELLOW, "A%d" % (k + 1), 2, 0.6, 64)
	# windsocks next to both touchdown zones and mid-field
	for wx in [rc.x - 1200.0, rc.x, rc.x + 1200.0]:
		var p := _v(Vector2(wx, rc.y + 95.0), h)
		s.add_part("airport_props", s.mats.metal, PropMeshes.cylinder(0.1, 6.0, 6), Transform3D(Basis(), p))
		var sock := MeshData.new()
		sock.use_colors = true
		for q in 5:
			var col := Color(0.95, 0.4, 0.05) if q % 2 == 0 else Color(0.95, 0.95, 0.95)
			sock.append(_cyl(0.5 - q * 0.06, 0.7, col, 8, (0.5 - (q + 1) * 0.06) / (0.5 - q * 0.06)), Transform3D(Basis(Vector3(0, 0, 1), -PI * 0.5 + 0.25), Vector3(q * 0.68, 5.8 - q * 0.17, 0)))
		s.add_part("airport_props", s.mats.painted, sock, Transform3D(Basis(Vector3.UP, 0.6), p))
