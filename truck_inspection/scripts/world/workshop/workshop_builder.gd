## (phase E, 15 Dec 2026) The truck workshop near Lüen: a steel-framed service hall (44 x 30 m,
## eaves 8 m, ridge 10 m) with two drive-through lanes, one over the inspection pit (WorkshopPit,
## tested by PitTest) and one flat bay with mobile column lifts; four 5 x 5.5 m doors (both ends
## of both lanes), a concrete yard with truck parking, a fence with a gate where the access road
## comes in, lighting, signs and workshop equipment along the walls.
##
## Built once while the world loads (MasterLandmarks), in the site frame of WorkshopSite. Its
## geometry is merged per visibility group and material (a few draw calls), with visibility
## ranges: the shell from 3 km, the yard from 1.5 km, the interior from 300 m, small things from
## 140 m. Two flat areas level the ground: the hall's (lowered, under the pit) and the yard's.
class_name WorkshopBuilder
extends RefCounted

const T := 0.25 ## wall thickness
const PLINTH := 1.2
const WIN0 := 5.6 ## ribbon windows of the long walls
const WIN1 := 7.2
const C_CLAD := Color(0.86, 0.87, 0.86)
const C_CLAD_DARK := Color(0.2, 0.3, 0.45) ## the band at the eaves and the door frames' panels
const C_PLINTH := Color(0.62, 0.61, 0.58)
const C_FRAME := Color(0.18, 0.28, 0.42) ## the steel portal frames
const C_YELLOW := Color(0.98, 0.78, 0.08)
const C_BLACK := Color(0.07, 0.07, 0.07)
const C_WHITE := Color(0.93, 0.93, 0.9)
const C_FLOOR := Color(0.66, 0.66, 0.64)
const C_YARD := Color(0.58, 0.57, 0.54)
const C_RED := Color(0.75, 0.08, 0.06)

static var report := {} ## facts for the tests and the report
static var node: Node3D ## the workshop being built; after build(), the first workshop's node (site frame)
static var nodes: Array[Node3D] = [] ## every workshop's node (site frame), index = WorkshopSite index
static var site_reports: Array = [] ## per workshop: the facts below


## Builds every workshop of WorkshopSite (one per garage of the map) and registers their flat areas.
static func build(region: MasterSectorRegion) -> void:
	nodes.clear()
	site_reports.clear()
	for i in WorkshopSite.count():
		report = {}
		node = null
		_build_one(region, i)
		site_reports.append(report)
		nodes.append(node)
	report = site_reports[0] if not site_reports.is_empty() else {}
	node = nodes[0] if not nodes.is_empty() else null
	if not site_reports.is_empty():
		report["sites"] = site_reports


## The workshop of a world position (the nearest built one), null if none.
static func node_near(p: Vector3, max_d := 300.0) -> Node3D:
	var best: Node3D = null
	var bd := max_d
	for n in nodes:
		if n == null:
			continue
		var d := Vector2(n.global_position.x - p.x, n.global_position.z - p.z).length()
		if d < bd:
			bd = d
			best = n
	return best


## Builds one workshop. Needs its access road (WorkshopSite.inject).
static func _build_one(region: MasterSectorRegion, i: int) -> void:
	var rd := WorkshopSite.road(region, i)
	if rd == null:
		push_warning("WorkshopBuilder: no access road: the workshop %d is not built" % i)
		return
	var h := rd.height_at(rd.length) - 0.01
	WorkshopSite.sites[i]["height"] = h
	if i == 0:
		WorkshopSite.height = h
	var o2 := WorkshopSite.site_origin_local(i)
	var site := Transform3D(WorkshopSite.basis(i), Vector3(o2.x, h, o2.y))
	node = Node3D.new()
	node.name = "TruckWorkshop_%s" % WorkshopSite.sites[i]["town"]
	node.transform = site
	region.add_child(node)
	var wm := WorkshopMaterials.new(region.mats)
	var kit := WorkshopKit.new()
	kit.ranges = {"shell": 3000.0, "yard": 1500.0, "props": 600.0, "fence": 400.0, "interior": 300.0, "detail": 140.0}
	kit.shadows = {"yard": false, "fence": false, "detail": false}
	_hall(kit, wm)
	_interior(kit, wm)
	var pit_xf := pit_frame()
	var pit := WorkshopPit.build(kit, wm, pit_xf, "interior", "detail")
	var hw := WorkshopSite.HALL_SIZE * 0.5
	# the hall's floor (in the pit's frame: x across = -site z + PIT_LANE_Z, z along = site x)
	var fr := Rect2(-(hw.y - WorkshopSite.PIT_LANE_Z), -hw.x, hw.y * 2.0, hw.x * 2.0)
	WorkshopPit.floor_with_pit(kit, wm, pit_xf, fr, 0.0, 0.0, "interior", C_FLOOR)
	_yard(kit, wm, region)
	_fence(kit, wm)
	_props(kit, wm)
	kit.flush(node)
	_signs_and_lights(region, site)
	_interior_lights()
	# flat areas: the hall's first (lowered: the ground stays under the pit; its larger skirt wins
	# inside the hall), then the yard's (the access road's last metres are on it)
	var hall_poly := PackedVector2Array()
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		hall_poly.append(WorkshopSite.to_local2(c * (hw - Vector2(1.0, 1.0)), i))
	region.areas.append({"poly": hall_poly, "h": h - WorkshopPit.DEPTH - 0.4, "skirt": 2.0})
	var y := WorkshopSite.YARD
	var yard_poly := PackedVector2Array([WorkshopSite.to_local2(y.position, i), WorkshopSite.to_local2(Vector2(y.end.x, y.position.y), i),
		WorkshopSite.to_local2(y.end, i), WorkshopSite.to_local2(Vector2(y.position.x, y.end.y), i)])
	region.areas.append({"poly": yard_poly, "h": h, "skirt": 1.0})
	report["index"] = i
	report["id"] = WorkshopSite.sites[i]["id"]
	report["height"] = h
	report["master_hall"] = WorkshopSite.sites[i]["master"]
	report["local_hall"] = Vector3(o2.x, h, o2.y)
	report["stats"] = kit.stats.duplicate()
	report["road_length"] = rd.length


## The pit's frame in the site frame: its +Z along the lane (site +x), its X across (site -z).
static func pit_frame() -> Transform3D:
	return Transform3D(Basis(Vector3(0, 0, -1), Vector3.UP, Vector3(1, 0, 0)), Vector3(0, 0, WorkshopSite.PIT_LANE_Z))


## The pit's frame in the world (for the bay detector).
static func pit_world(n: Node3D = null) -> Transform3D:
	var nd := n if n != null else node
	return nd.global_transform * pit_frame() if nd else Transform3D()


# ------------------------------------------------------------------ the hall

static func _hall(kit: WorkshopKit, m: WorkshopMaterials) -> void:
	var hw := WorkshopSite.HALL_SIZE * 0.5
	var doors := [WorkshopSite.PIT_LANE_Z, WorkshopSite.BAY2_Z]
	var dh := WorkshopSite.DOOR_W * 0.5
	# long walls (z = ±hw.y): plinth, cladding, ribbon windows
	for side: float in [-1.0, 1.0]:
		var z := side * (hw.y - T * 0.5)
		_band_x(kit, m, z, -hw.x, hw.x, 0.0, PLINTH, m.rough_concrete, C_PLINTH)
		_band_x(kit, m, z, -hw.x, hw.x, PLINTH, WIN0, m.cladding, C_CLAD)
		_band_x(kit, m, z, -hw.x, -hw.x + 2.0, WIN0, WIN1, m.cladding, C_CLAD)
		_band_x(kit, m, z, hw.x - 2.0, hw.x, WIN0, WIN1, m.cladding, C_CLAD)
		_band_x(kit, m, z, -hw.x, hw.x, WIN1, WorkshopSite.EAVE, m.cladding, C_CLAD_DARK)
		kit.box("shell", m.glass, Vector3(hw.x * 2.0 - 4.0, WIN1 - WIN0, 0.06), Vector3(0, (WIN0 + WIN1) * 0.5, z), Color.WHITE)
		var mull := int((hw.x * 2.0 - 4.0) / 1.5)
		for k in mull + 1:
			var x := -hw.x + 2.0 + k * (hw.x * 2.0 - 4.0) / mull
			kit.box("shell", m.steel, Vector3(0.08, WIN1 - WIN0, T + 0.04), Vector3(x, (WIN0 + WIN1) * 0.5, z), Color(0.3, 0.32, 0.35))
		kit.box("shell", m.steel, Vector3(hw.x * 2.0 - 4.0, 0.1, T + 0.08), Vector3(0, WIN0, z), Color(0.3, 0.32, 0.35))
		kit.collider(2, Vector3(hw.x * 2.0, WorkshopSite.EAVE, T), Vector3(0, WorkshopSite.EAVE * 0.5, z))
	# gable walls (x = ±hw.x) with the two doors each
	for side: float in [-1.0, 1.0]:
		var x := side * (hw.x - T * 0.5)
		var spans := _spans(-hw.y, hw.y, doors, dh)
		for sp: Vector2 in spans:
			_band_z(kit, m, x, sp.x, sp.y, 0.0, PLINTH, m.rough_concrete, C_PLINTH)
			_band_z(kit, m, x, sp.x, sp.y, PLINTH, WorkshopSite.DOOR_H, m.cladding, C_CLAD)
			kit.collider(2, Vector3(T, WorkshopSite.DOOR_H, sp.y - sp.x), Vector3(x, WorkshopSite.DOOR_H * 0.5, (sp.x + sp.y) * 0.5))
		_band_z(kit, m, x, -hw.y, hw.y, WorkshopSite.DOOR_H, WorkshopSite.EAVE - 0.8, m.cladding, C_CLAD)
		_band_z(kit, m, x, -hw.y, hw.y, WorkshopSite.EAVE - 0.8, WorkshopSite.EAVE, m.cladding, C_CLAD_DARK)
		kit.collider(2, Vector3(T, WorkshopSite.EAVE - WorkshopSite.DOOR_H, hw.y * 2.0), Vector3(x, (WorkshopSite.EAVE + WorkshopSite.DOOR_H) * 0.5, 0))
		_gable(kit, m, side * hw.x, side)
		# door frames (yellow and black posts, a lintel), the rolled-up shutters' boxes, wall lamps
		for dz: float in doors:
			for e: float in [-1.0, 1.0]:
				var pz := dz + e * (dh + 0.1)
				for k in 11:
					var col := C_YELLOW if k % 2 == 0 else C_BLACK
					kit.box("shell", m.painted, Vector3(T + 0.12, 0.5, 0.2), Vector3(x, 0.25 + k * 0.5, pz), col)
			kit.box("shell", m.steel, Vector3(T + 0.12, 0.25, WorkshopSite.DOOR_W + 0.4), Vector3(x, WorkshopSite.DOOR_H + 0.12, dz), Color(0.35, 0.36, 0.38))
			kit.box("shell", m.cladding, Vector3(0.7, 0.7, WorkshopSite.DOOR_W + 0.3), Vector3(x - side * 0.5, WorkshopSite.DOOR_H + 0.6, dz), Color(0.7, 0.71, 0.72))
			kit.box("shell", m.steel, Vector3(0.06, 0.04, WorkshopSite.DOOR_W), Vector3(x - side * 0.5, WorkshopSite.DOOR_H + 0.23, dz), Color(0.4, 0.4, 0.42))
			kit.box("shell", m.lamp, Vector3(0.35, 0.12, 0.9), Vector3(x + side * 0.3, WorkshopSite.DOOR_H + 0.75, dz), Color.WHITE)
			# a threshold drain across the doorway
			kit.box("detail", m.steel, Vector3(0.25, 0.01, WorkshopSite.DOOR_W), Vector3(x, 0.004, dz), Color(0.2, 0.2, 0.21))
			# under it, one drivable box across the seam of the yard's and the floor's boxes, its top
			# 2 mm up (under the drain's 4 mm): a wheel ray exactly on that shared edge met the boxes'
			# side faces there and the wheel lost the ground for a tick; now it meets this top first
			kit.collider(1, Vector3(0.6, 0.6, WorkshopSite.DOOR_W + 0.4), Vector3(x, -0.298, dz))
	# the roof: two slopes, the ridge along x; underside drawn (seen from inside)
	var span := hw.y + 0.5
	var rise := WorkshopSite.RIDGE - WorkshopSite.EAVE
	var ang := atan2(rise, hw.y)
	var slope_len := span / cos(ang)
	for side: float in [-1.0, 1.0]:
		var b := Basis(Vector3.RIGHT, side * ang)
		var c := Vector3(0, WorkshopSite.RIDGE - (span * 0.5) * tan(ang) + 0.08, side * span * 0.5)
		kit.add("shell", m.roof, PropMeshes.box(Vector3(hw.x * 2.0 + 0.8, 0.16, slope_len), Vector3.ZERO, Color.WHITE, true, true), Transform3D(b, c))
		# gutter and two downpipes
		kit.box("shell", m.steel, Vector3(hw.x * 2.0 + 0.8, 0.18, 0.2), Vector3(0, WorkshopSite.EAVE - 0.5 * tan(ang) - 0.05, side * (span + 0.05)), Color(0.4, 0.42, 0.44))
		for px: float in [-hw.x + 1.0, hw.x - 1.0]:
			kit.box("shell", m.steel, Vector3(0.12, WorkshopSite.EAVE, 0.12), Vector3(px, WorkshopSite.EAVE * 0.5, side * (hw.y + 0.12)), Color(0.4, 0.42, 0.44))
	kit.box("shell", m.steel, Vector3(hw.x * 2.0 + 0.8, 0.18, 0.5), Vector3(0, WorkshopSite.RIDGE + 0.2, 0), Color(0.3, 0.32, 0.34))
	# roof lights (translucent panels) along the ridge, as darker strips
	for side: float in [-1.0, 1.0]:
		var b := Basis(Vector3.RIGHT, side * ang)
		for k in 5:
			var x := -16.0 + k * 8.0
			var c := Vector3(x, WorkshopSite.RIDGE - 3.5 * tan(ang) + 0.17, side * 3.5)
			kit.add("shell", m.glass, PropMeshes.box(Vector3(3.0, 0.03, 2.0), Vector3.ZERO, Color.WHITE), Transform3D(b, c))


## Solid spans along [a, b] minus the openings (centre ± half).
static func _spans(a: float, b: float, centres: Array, half: float) -> Array:
	var cuts := centres.duplicate()
	cuts.sort()
	var out := []
	var cur := a
	for c: float in cuts:
		if c - half > cur:
			out.append(Vector2(cur, c - half))
		cur = c + half
	if b > cur:
		out.append(Vector2(cur, b))
	return out


## A wall band (box, thickness T) along x at z, from x0 to x1, height y0..y1.
static func _band_x(kit: WorkshopKit, _m: WorkshopMaterials, z: float, x0: float, x1: float, y0: float, y1: float, mat: Material, col: Color) -> void:
	kit.box("shell", mat, Vector3(x1 - x0, y1 - y0, T), Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, z), col)


static func _band_z(kit: WorkshopKit, _m: WorkshopMaterials, x: float, z0: float, z1: float, y0: float, y1: float, mat: Material, col: Color) -> void:
	kit.box("shell", mat, Vector3(T, y1 - y0, z1 - z0), Vector3(x, (y0 + y1) * 0.5, (z0 + z1) * 0.5), col)


## The triangle of a gable wall above the eaves (both faces).
static func _gable(kit: WorkshopKit, m: WorkshopMaterials, x: float, side: float) -> void:
	var hz := WorkshopSite.HALL_SIZE.y * 0.5
	var e := WorkshopSite.EAVE
	var r := WorkshopSite.RIDGE
	for face: float in [-1.0, 1.0]:
		var md := kit.md("shell", m.cladding)
		var xx := x - side * T * 0.5 + face * T * 0.5
		var n := Vector3(face, 0, 0)
		var i := md.add_vertex(Vector3(xx, e, -hz), n, Vector2(0, r - e), C_CLAD)
		md.add_vertex(Vector3(xx, e, hz), n, Vector2(hz * 2.0, r - e), C_CLAD)
		md.add_vertex(Vector3(xx, r, 0), n, Vector2(hz, 0), C_CLAD)
		PropMeshes.tri_facing(md, i, i + 1, i + 2, n)


# ------------------------------------------------------------------ inside

static func _interior(kit: WorkshopKit, m: WorkshopMaterials) -> void:
	var hw := WorkshopSite.HALL_SIZE * 0.5
	var e := WorkshopSite.EAVE
	var ang := atan2(WorkshopSite.RIDGE - e, hw.y)
	# portal frames every 6 m: columns inside the long walls, rafters under the roof, purlins
	for k in 8:
		var x := -21.0 + k * 6.0
		for side: float in [-1.0, 1.0]:
			kit.solid("interior", m.steel, 2, Vector3(0.3, e, 0.4), Vector3(x, e * 0.5, side * (hw.y - T - 0.2)), C_FRAME)
			var b := Basis(Vector3.RIGHT, side * ang)
			var c := Vector3(x, WorkshopSite.RIDGE - (hw.y * 0.5) * tan(ang) - 0.35, side * hw.y * 0.5)
			kit.add("interior", m.steel, _plain_box(Vector3(0.22, 0.5, hw.y / cos(ang)), C_FRAME), Transform3D(b, c))
			# a fire extinguisher on every other column (inner face)
			if k % 2 == 1:
				var pz := side * (hw.y - T - 0.45)
				kit.add("detail", m.painted, PropMeshes.cylinder(0.09, 0.55, 8, C_RED, Vector3(x + 0.3, 0.9, pz)))
				kit.box("detail", m.painted, Vector3(0.3, 0.3, 0.02), Vector3(x + 0.3, 1.75, pz - side * 0.0), C_RED)
	for q in 4:
		for side: float in [-1.0, 1.0]:
			var zz := side * (1.5 + q * 3.6)
			var yy := WorkshopSite.RIDGE - absf(zz) * tan(ang) - 0.25
			kit.box("interior", m.steel, Vector3(hw.x * 2.0 - 0.5, 0.18, 0.1), Vector3(0, yy, zz), C_FRAME)
	# high-bay LED lamps over both lanes (on chains from the rafters)
	for lz: float in [WorkshopSite.PIT_LANE_Z, WorkshopSite.BAY2_Z]:
		for lx: float in [-15.0, -6.0, 3.0, 12.0]:
			kit.box("interior", m.lamp, Vector3(1.3, 0.06, 0.32), Vector3(lx + 1.5, 6.9, lz), Color.WHITE)
			kit.box("interior", m.steel, Vector3(1.4, 0.1, 0.4), Vector3(lx + 1.5, 6.98, lz), Color(0.75, 0.76, 0.78))
			for cx: float in [-0.6, 0.6]:
				kit.box("detail", m.steel, Vector3(0.02, WorkshopSite.RIDGE - absf(lz) * tan(ang) - 7.4, 0.02), Vector3(lx + 1.5 + cx, (7.0 + WorkshopSite.RIDGE - absf(lz) * tan(ang) - 0.4) * 0.5, lz), Color(0.3, 0.3, 0.3))
	# floor markings: walkways along both long walls, the flat bay's lane edges
	for side: float in [-1.0, 1.0]:
		var zz := side * 11.3
		_floor_line(kit, m, Vector3(-hw.x + 0.4, 0, zz), Vector3(hw.x - 0.4, 0, zz), 0.12, C_YELLOW)
	for e2: float in [-1.0, 1.0]:
		var zz := WorkshopSite.BAY2_Z + e2 * 2.9
		_floor_line(kit, m, Vector3(-hw.x + 0.4, 0, zz), Vector3(hw.x - 0.4, 0, zz), 0.1, C_YELLOW)
	# hatched no-parking zones beside the doors (inside)
	for sx: float in [-1.0, 1.0]:
		for dz: float in [WorkshopSite.PIT_LANE_Z, WorkshopSite.BAY2_Z]:
			for k in 4:
				var x0 := sx * (hw.x - 0.6 - k * 0.6)
				_floor_line(kit, m, Vector3(x0, 0, dz + 3.0), Vector3(x0 - sx * 0.6, 0, dz + 3.8), 0.12, C_YELLOW)
				_floor_line(kit, m, Vector3(x0, 0, dz - 3.0), Vector3(x0 - sx * 0.6, 0, dz - 3.8), 0.12, C_YELLOW)
	# the flat bay: four mobile column lifts, parked beside the lane
	for lx: float in [-2.2, 2.2]:
		for sz: float in [-1.0, 1.0]:
			_column_lift(kit, m, Vector3(lx, 0, WorkshopSite.BAY2_Z + sz * 2.55), sz)
	# along the north wall (site +z): racks, benches, tool cabinets, the oil station, a parts washer
	var nz := hw.y - T - 0.95
	_rack(kit, m, Vector3(-18.5, 0, nz), 1.0)
	_rack(kit, m, Vector3(-15.6, 0, nz), 1.0)
	_bench(kit, m, Vector3(-11.0, 0, nz + 0.25), 1.0)
	_cabinets(kit, m, Vector3(-6.5, 0, nz + 0.35), 1.0)
	_oil_station(kit, m, Vector3(-1.0, 0, nz + 0.2))
	_bench(kit, m, Vector3(4.5, 0, nz + 0.25), 1.0)
	kit.solid("interior", m.painted, 2, Vector3(1.4, 1.0, 0.8), Vector3(9.5, 0.5, nz + 0.3), Color(0.15, 0.45, 0.25)) # parts washer
	kit.box("detail", m.steel, Vector3(1.3, 0.6, 0.06), Vector3(9.5, 1.3, nz + 0.65), Color(0.6, 0.62, 0.64))
	_rack(kit, m, Vector3(14.0, 0, nz), 1.0)
	_rack(kit, m, Vector3(17.0, 0, nz), 1.0)
	# along the south wall (site -z): tyre rack, compressor, engine crane, jacks, a bench, the office
	var sz2 := -(hw.y - T - 0.95)
	_tyre_rack(kit, m, Vector3(-17.5, 0, sz2))
	_compressor(kit, m, Vector3(-11.5, 0, sz2 - 0.1))
	_engine_crane(kit, m, Vector3(-7.0, 0, sz2 + 0.2))
	kit.solid("interior", m.painted, 2, Vector3(0.7, 0.8, 1.2), Vector3(-3.5, 0.4, sz2 + 0.1), Color(0.85, 0.55, 0.05)) # transmission jack base
	kit.box("detail", m.steel, Vector3(0.2, 0.7, 0.2), Vector3(-3.5, 1.15, sz2 + 0.1), Color(0.6, 0.6, 0.62))
	kit.solid("interior", m.painted, 2, Vector3(0.6, 1.1, 0.5), Vector3(-1.5, 0.55, sz2 + 0.2), Color(0.12, 0.25, 0.55)) # battery charger
	_bench(kit, m, Vector3(3.0, 0, sz2 - 0.25), -1.0)
	_office(kit, m)


static func _plain_box(size: Vector3, col: Color, centre := Vector3.ZERO) -> MeshData:
	var b := PropMeshes.box(size, centre, col)
	for k in b.colors.size():
		b.colors[k] = col
	return b


## A painted line on the floor from a to b (y of a), w wide.
static func _floor_line(kit: WorkshopKit, m: WorkshopMaterials, a: Vector3, b: Vector3, w: float, col: Color, group := "detail") -> void:
	var d := (b - a)
	d.y = 0.0
	var n := Vector3(-d.z, 0, d.x).normalized() * w * 0.5
	var y := Vector3(0, a.y + 0.006, 0)
	var a2 := Vector3(a.x, 0, a.z) + y
	var b2 := Vector3(b.x, 0, b.z) + y
	kit.quad(group, m.painted, a2 - n, b2 - n, b2 + n, a2 + n, col)


static func _column_lift(kit: WorkshopKit, m: WorkshopMaterials, p: Vector3, side: float) -> void:
	kit.solid("interior", m.painted, 2, Vector3(0.55, 2.6, 0.45), p + Vector3(0, 1.3, side * 0.15), Color(0.95, 0.75, 0.05))
	kit.box("interior", m.painted, Vector3(0.9, 0.12, 0.8), p + Vector3(0, 0.06, side * 0.25), Color(0.2, 0.2, 0.22))
	kit.box("detail", m.steel, Vector3(0.36, 0.08, 0.25), p + Vector3(0, 0.25, -side * 0.12), Color(0.55, 0.56, 0.58)) # fork
	kit.box("detail", m.painted, Vector3(0.3, 0.35, 0.12), p + Vector3(0, 1.4, side * 0.42), Color(0.15, 0.15, 0.17)) # control box


static func _rack(kit: WorkshopKit, m: WorkshopMaterials, p: Vector3, _face: float) -> void:
	var w := 2.6
	var d := 0.7
	for x: float in [-w * 0.5, w * 0.5]:
		for z: float in [-d * 0.5, d * 0.5]:
			kit.box("interior", m.painted, Vector3(0.08, 2.6, 0.08), p + Vector3(x, 1.3, z), Color(0.12, 0.3, 0.62))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p.x * 13.0)
	for k in 4:
		var y := 0.15 + k * 0.75
		kit.box("interior", m.painted, Vector3(w, 0.05, d), p + Vector3(0, y, 0), Color(0.85, 0.45, 0.08))
		var x := -w * 0.5 + 0.2
		while x < w * 0.5 - 0.3:
			var bw := rng.randf_range(0.3, 0.6)
			var bh := rng.randf_range(0.2, 0.45)
			var cols := [Color(0.62, 0.48, 0.3), Color(0.2, 0.35, 0.6), Color(0.72, 0.2, 0.12), Color(0.85, 0.82, 0.75)]
			kit.box("detail", m.painted, Vector3(bw - 0.04, bh, d - 0.15), p + Vector3(x + bw * 0.5, y + 0.025 + bh * 0.5, 0), cols[rng.randi() % cols.size()])
			x += bw
	kit.collider(2, Vector3(w, 2.6, d), p + Vector3(0, 1.3, 0))


static func _bench(kit: WorkshopKit, m: WorkshopMaterials, p: Vector3, face: float) -> void:
	kit.solid("interior", m.painted, 2, Vector3(2.8, 0.9, 0.8), p + Vector3(0, 0.45, 0), Color(0.25, 0.27, 0.3))
	kit.box("interior", m.painted, Vector3(2.9, 0.05, 0.85), p + Vector3(0, 0.92, 0), Color(0.55, 0.42, 0.28)) # top
	kit.box("detail", m.steel, Vector3(0.25, 0.18, 0.2), p + Vector3(1.0, 1.04, -face * 0.25), Color(0.25, 0.3, 0.4)) # vice
	# pegboard with tools on the wall behind
	kit.box("interior", m.painted, Vector3(2.8, 1.1, 0.03), p + Vector3(0, 1.75, face * 0.42), Color(0.75, 0.72, 0.66))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p.x * 7.0 + 3.0)
	for k in 14:
		var x := -1.25 + rng.randf() * 2.5
		var y := 1.35 + rng.randf() * 0.75
		kit.box("detail", m.steel, Vector3(rng.randf_range(0.03, 0.06), rng.randf_range(0.15, 0.35), 0.03), p + Vector3(x, y, face * 0.39), Color(0.3, 0.3, 0.33) if k % 3 else C_RED)


static func _cabinets(kit: WorkshopKit, m: WorkshopMaterials, p: Vector3, face: float) -> void:
	for k in 3:
		var x := -1.4 + k * 1.4
		kit.solid("interior", m.painted, 2, Vector3(1.3, 1.0, 0.6), p + Vector3(x, 0.5, 0), C_RED)
		kit.box("interior", m.painted, Vector3(1.3, 0.5, 0.5), p + Vector3(x, 1.25, face * 0.05), Color(0.7, 0.07, 0.05))
		for d in 5:
			kit.box("detail", m.steel, Vector3(0.9, 0.02, 0.02), p + Vector3(x, 0.15 + d * 0.18, -face * 0.31), Color(0.75, 0.75, 0.77))


static func _oil_station(kit: WorkshopKit, m: WorkshopMaterials, p: Vector3) -> void:
	var cols := [Color(0.1, 0.3, 0.6), Color(0.1, 0.45, 0.2), Color(0.12, 0.12, 0.12), Color(0.85, 0.6, 0.05)]
	for k in 4:
		kit.add("interior", m.painted, PropMeshes.cylinder(0.29, 0.88, 10, cols[k], p + Vector3(-1.3 + k * 0.7, 0, 0)))
	kit.collider(2, Vector3(2.8, 0.9, 0.7), p + Vector3(-0.25, 0.45, 0))
	# hose reels on the wall above
	for k in 3:
		kit.add("detail", m.painted, PropMeshes.cylinder(0.22, 0.14, 10, Color(0.15, 0.15, 0.17), Vector3.ZERO), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), p + Vector3(-1.0 + k * 0.8, 2.2, 0.35)))


static func _tyre_rack(kit: WorkshopKit, m: WorkshopMaterials, p: Vector3) -> void:
	var w := 5.0
	for x: float in [-w * 0.5, 0.0, w * 0.5]:
		kit.box("interior", m.painted, Vector3(0.08, 2.4, 0.9), p + Vector3(x, 1.2, 0), Color(0.12, 0.3, 0.62))
	for lvl in 2:
		var y := 0.25 + lvl * 1.15
		kit.box("interior", m.painted, Vector3(w, 0.06, 0.9), p + Vector3(0, y, 0), Color(0.85, 0.45, 0.08))
		for k in 9:
			var x := -w * 0.5 + 0.35 + k * 0.53
			var b := Basis(Vector3.FORWARD, PI * 0.5)
			kit.add("interior", m.painted, PropMeshes.cylinder(0.5, 0.3, 12, Color(0.08, 0.08, 0.09), Vector3(0, -0.15, 0)), Transform3D(b, p + Vector3(x, y + 0.53, 0)))
	kit.collider(2, Vector3(w, 2.4, 0.9), p + Vector3(0, 1.2, 0))


static func _compressor(kit: WorkshopKit, m: WorkshopMaterials, p: Vector3) -> void:
	var b := Basis(Vector3.FORWARD, PI * 0.5)
	kit.add("interior", m.painted, PropMeshes.cylinder(0.4, 2.0, 12, Color(0.1, 0.35, 0.65), Vector3(0, -1.0, 0)), Transform3D(b, p + Vector3(0, 0.55, 0)))
	kit.box("interior", m.painted, Vector3(0.8, 0.5, 0.5), p + Vector3(0.2, 1.2, 0), Color(0.2, 0.2, 0.22))
	kit.box("interior", m.steel, Vector3(0.5, 0.4, 0.45), p + Vector3(-0.55, 1.15, 0), Color(0.55, 0.56, 0.58))
	kit.collider(2, Vector3(2.1, 1.5, 0.9), p + Vector3(0, 0.75, 0))


static func _engine_crane(kit: WorkshopKit, m: WorkshopMaterials, p: Vector3) -> void:
	var y := C_YELLOW * 0.95
	for x: float in [-0.45, 0.45]:
		kit.box("interior", m.painted, Vector3(0.1, 0.1, 1.6), p + Vector3(x, 0.08, 0.5), y)
	kit.box("interior", m.painted, Vector3(0.12, 1.7, 0.12), p + Vector3(0, 0.95, -0.2), y)
	kit.add("interior", m.painted, _plain_box(Vector3(0.1, 0.12, 1.6), y), Transform3D(Basis(Vector3.RIGHT, -0.35), p + Vector3(0, 1.75, 0.45)))
	kit.box("detail", m.steel, Vector3(0.03, 0.6, 0.03), p + Vector3(0, 1.75, 1.2), Color(0.3, 0.3, 0.3))
	kit.collider(2, Vector3(1.0, 1.9, 1.8), p + Vector3(0, 0.95, 0.45))


## The glazed office in the south-east corner.
static func _office(kit: WorkshopKit, m: WorkshopMaterials) -> void:
	var hw := WorkshopSite.HALL_SIZE * 0.5
	var x0 := 12.0
	var x1 := hw.x - T
	var z0 := -(hw.y - T)
	var z1 := -10.6
	var hh := 2.9
	# low walls, glass above, posts, the roof slab
	kit.solid("interior", m.painted, 2, Vector3(x1 - x0, 1.0, 0.12), Vector3((x0 + x1) * 0.5, 0.5, z1), Color(0.8, 0.8, 0.78))
	kit.solid("interior", m.painted, 2, Vector3(0.12, 1.0, z1 - z0 - 1.0), Vector3(x0, 0.5, (z0 + z1) * 0.5 - 0.5), Color(0.8, 0.8, 0.78))
	kit.box("interior", m.glass, Vector3(x1 - x0, hh - 1.0, 0.04), Vector3((x0 + x1) * 0.5, 1.0 + (hh - 1.0) * 0.5, z1), Color.WHITE)
	kit.box("interior", m.glass, Vector3(0.04, hh - 1.0, z1 - z0 - 1.0), Vector3(x0, 1.0 + (hh - 1.0) * 0.5, (z0 + z1) * 0.5 - 0.5), Color.WHITE)
	kit.box("interior", m.glass, Vector3(0.04, hh - 2.1, 1.0), Vector3(x0, 2.1 + (hh - 2.1) * 0.5, z1 - 0.5), Color.WHITE) # over the door
	kit.box("interior", m.painted, Vector3(0.05, 2.05, 0.95), Vector3(x0, 1.03, z1 - 0.5), Color(0.55, 0.57, 0.6)) # door
	var k := x0
	while k <= x1 + 0.01:
		kit.box("interior", m.steel, Vector3(0.08, hh, 0.08), Vector3(k, hh * 0.5, z1), Color(0.3, 0.32, 0.35))
		k += 2.0
	kit.box("interior", m.painted, Vector3(x1 - x0 + 0.2, 0.15, z1 - z0 + 0.1), Vector3((x0 + x1) * 0.5, hh + 0.075, (z0 + z1) * 0.5), Color(0.8, 0.8, 0.78))
	kit.box("interior", m.lamp, Vector3(1.2, 0.04, 0.3), Vector3((x0 + x1) * 0.5, hh - 0.03, (z0 + z1) * 0.5), Color.WHITE)
	# a desk, a chair, a cabinet
	kit.box("detail", m.painted, Vector3(1.6, 0.05, 0.8), Vector3(x0 + 3.0, 0.74, z0 + 1.2), Color(0.85, 0.83, 0.78))
	kit.box("detail", m.painted, Vector3(1.5, 0.7, 0.04), Vector3(x0 + 3.0, 0.37, z0 + 0.85), Color(0.3, 0.3, 0.32))
	kit.box("detail", m.painted, Vector3(0.5, 0.45, 0.5), Vector3(x0 + 3.0, 0.45, z0 + 2.0), Color(0.1, 0.1, 0.12))
	kit.box("detail", m.painted, Vector3(0.45, 0.3, 0.05), Vector3(x0 + 3.0, 0.95, z0 + 0.95), Color(0.05, 0.05, 0.06)) # screen
	kit.box("detail", m.painted, Vector3(1.0, 1.9, 0.45), Vector3(x1 - 1.0, 0.95, z0 + 0.3), Color(0.55, 0.57, 0.6))


# ------------------------------------------------------------------ the yard

static func _yard(kit: WorkshopKit, m: WorkshopMaterials, region: MasterSectorRegion) -> void:
	var y := WorkshopSite.YARD
	var hw := WorkshopSite.HALL_SIZE * 0.5
	var xs := [hw.x, -hw.x]
	var zs := [hw.y, -hw.y]
	var v := y.position.x
	while v <= y.end.x + 0.01:
		xs.append(v)
		v += 5.0
	v = y.position.y
	while v <= y.end.y + 0.01:
		zs.append(v)
		v += 5.0
	xs.sort()
	zs.sort()
	var hall := Rect2(-hw, hw * 2.0)
	for j in range(zs.size() - 1):
		for i in range(xs.size() - 1):
			var a := Vector2(xs[i], zs[j])
			var b := Vector2(xs[i + 1], zs[j + 1])
			if b.x - a.x < 0.01 or b.y - a.y < 0.01 or hall.has_point((a + b) * 0.5):
				continue
			# light variation per slab (the joints show)
			var t := 0.96 + 0.06 * float((i * 7 + j * 13) % 5) / 4.0
			kit.quad("yard", m.concrete, Vector3(a.x, 0, a.y), Vector3(b.x, 0, a.y), Vector3(b.x, 0, b.y), Vector3(a.x, 0, b.y), C_YARD * t)
	# the edge: a gravel skirt sloping down under the ground
	var corners := [Vector2(y.position.x, y.position.y), Vector2(y.end.x, y.position.y), Vector2(y.end.x, y.end.y), Vector2(y.position.x, y.end.y)]
	var c := y.get_center()
	for k in 4:
		var a: Vector2 = corners[k]
		var b: Vector2 = corners[(k + 1) % 4]
		var ao := a + (a - c).sign() * 1.6
		var bo := b + (b - c).sign() * 1.6
		kit.quad("yard", m.rough_concrete, Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), Vector3(bo.x, -1.3, bo.y), Vector3(ao.x, -1.3, ao.y), Color(0.46, 0.43, 0.39))
	# drivable (layer 1): the yard around the hall, 1 m deep
	var parts := [Rect2(y.position.x, y.position.y, -hw.x - y.position.x, y.size.y), Rect2(hw.x, y.position.y, y.end.x - hw.x, y.size.y),
		Rect2(-hw.x, y.position.y, hw.x * 2.0, -hw.y - y.position.y), Rect2(-hw.x, hw.y, hw.x * 2.0, y.end.y - hw.y)]
	for p: Rect2 in parts:
		kit.collider(1, Vector3(p.size.x, 1.0, p.size.y), Vector3(p.get_center().x, -0.5, p.get_center().y))
	# truck parking: six stalls on each side of the gate along the north edge, 4.5 x 16 m
	for sx: float in [-1.0, 1.0]:
		for k in 7:
			var x := sx * (14.0 + k * 4.5)
			_floor_line(kit, m, Vector3(x, 0, y.end.y - 17.0), Vector3(x, 0, y.end.y - 1.5), 0.15, C_WHITE, "yard")
		_floor_line(kit, m, Vector3(sx * 14.0, 0, y.end.y - 17.0), Vector3(sx * (14.0 + 6 * 4.5), 0, y.end.y - 17.0), 0.15, C_WHITE, "yard")
	# arrows towards the lanes' east doors (entry), and from the west doors (exit)
	for dz: float in [WorkshopSite.PIT_LANE_Z, WorkshopSite.BAY2_Z]:
		for ex: float in [hw.x + 6.0, -hw.x - 10.0]:
			_arrow(kit, m, Vector3(ex, 0, dz), -1.0)
	# "STOP" line at the gate
	_floor_line(kit, m, Vector3(-WorkshopSite.GATE_HALF + 0.5, 0, y.end.y - 6.0), Vector3(-0.3, 0, y.end.y - 6.0), 0.4, C_WHITE, "yard")
	report["yard"] = y
	report["region_mats"] = region.mats != null


static func _arrow(kit: WorkshopKit, m: WorkshopMaterials, p: Vector3, dir: float) -> void:
	_floor_line(kit, m, p + Vector3(-dir * 2.0, 0, 0), p + Vector3(dir * 1.0, 0, 0), 0.35, C_WHITE, "yard")
	var tip := p + Vector3(dir * 2.4, 0.007, 0)
	var b1 := p + Vector3(dir * 1.0, 0.007, 0.8)
	var b2 := p + Vector3(dir * 1.0, 0.007, -0.8)
	kit.quad("yard", m.painted, b1, tip, tip, b2, C_WHITE)


static func _fence(kit: WorkshopKit, m: WorkshopMaterials) -> void:
	var y := WorkshopSite.YARD.grow(-0.4)
	var g := WorkshopSite.GATE_HALF
	var runs := [
		[Vector2(y.position.x, y.position.y), Vector2(y.end.x, y.position.y)],
		[Vector2(y.end.x, y.position.y), Vector2(y.end.x, y.end.y)],
		[Vector2(y.end.x, y.end.y), Vector2(g, y.end.y)],
		[Vector2(-g, y.end.y), Vector2(y.position.x, y.end.y)],
		[Vector2(y.position.x, y.end.y), Vector2(y.position.x, y.position.y)],
	]
	var col := Color(0.16, 0.3, 0.2)
	for r: Array in runs:
		var a: Vector2 = r[0]
		var b: Vector2 = r[1]
		var L := a.distance_to(b)
		var dir := (b - a) / L
		var basis := Basis(Vector3(dir.x, 0, dir.y).cross(Vector3.UP).normalized(), Vector3.UP, Vector3(dir.x, 0, dir.y))
		var mid := (a + b) * 0.5
		var xf := Transform3D(basis, Vector3(mid.x, 0, mid.y))
		for ry: float in [0.1, 1.0, 1.95]:
			kit.box("fence", m.steel, Vector3(0.04, 0.05, L), Vector3(0, ry, 0), col, xf)
		var posts := int(L / 2.5)
		for k in posts + 1:
			kit.box("fence", m.steel, Vector3(0.07, 2.05, 0.07), Vector3(0, 1.02, -L * 0.5 + k * L / posts), col, xf)
		var bars := int(L / 0.25)
		for k in bars:
			kit.box("fence", m.steel, Vector3(0.015, 1.85, 0.015), Vector3(0, 1.0, -L * 0.5 + (k + 0.5) * L / bars), col, xf)
		kit.collider(2, Vector3(0.1, 2.0, L), Vector3(0, 1.0, 0), xf)
	# the gate: two heavy posts and the sliding gate, open (parked along the fence)
	for sx: float in [-1.0, 1.0]:
		kit.solid("fence", m.painted, 2, Vector3(0.3, 2.4, 0.3), Vector3(sx * g, 1.2, y.end.y), Color(0.25, 0.27, 0.3))
	kit.box("fence", m.steel, Vector3(8.0, 1.8, 0.06), Vector3(g + 4.0, 1.1, y.end.y - 0.3), Color(0.25, 0.27, 0.3))
	for k in 17:
		kit.box("fence", m.steel, Vector3(0.04, 1.7, 0.04), Vector3(g + 0.2 + k * 0.47, 1.1, y.end.y - 0.36), C_YELLOW if k % 4 == 0 else Color(0.25, 0.27, 0.3))


## Things standing in the yard: containers, an AdBlue tank, a skip, tyres, pallets, light poles.
static func _props(kit: WorkshopKit, m: WorkshopMaterials) -> void:
	var y := WorkshopSite.YARD
	# two 20 ft containers in the south-west corner
	var cols := [Color(0.62, 0.15, 0.1), Color(0.12, 0.35, 0.55)]
	for k in 2:
		var p := Vector3(y.position.x + 6.0, 0, y.position.y + 3.5 + k * 3.2)
		kit.solid("props", m.cladding, 2, Vector3(6.06, 2.59, 2.44), p + Vector3(0, 1.3, 0), cols[k])
	# AdBlue tank and a diesel tank by the north wall, east of the sign
	kit.add("props", m.painted, PropMeshes.cylinder(1.0, 2.4, 14, Color(0.15, 0.35, 0.75), Vector3(18.0, 0, 17.4)))
	kit.add("props", m.painted, PropMeshes.cylinder(1.0, 2.4, 14, Color(0.2, 0.2, 0.22), Vector3(21.0, 0, 17.4)))
	kit.collider(2, Vector3(5.2, 2.4, 2.0), Vector3(19.5, 1.2, 17.4))
	kit.box("props", m.painted, Vector3(5.6, 0.2, 2.4), Vector3(19.5, 0.1, 17.4), Color(0.5, 0.5, 0.48))
	# a skip and stacked old tyres by the south wall, west
	kit.solid("props", m.painted, 2, Vector3(3.6, 1.5, 1.8), Vector3(-14.0, 0.75, -18.0), Color(0.2, 0.45, 0.2))
	for k in 6:
		kit.add("props", m.painted, PropMeshes.cylinder(0.52, 0.3, 12, Color(0.08, 0.08, 0.09), Vector3(-8.0 + (k % 3) * 1.15, (k / 3) * 0.3, -18.0)))
	kit.collider(2, Vector3(3.4, 0.6, 1.1), Vector3(-6.85, 0.3, -18.0))
	for k in 3:
		kit.solid("props", m.painted, 2, Vector3(1.2, 0.15 * (k + 1), 0.8), Vector3(-2.0 + k * 1.4, 0.075 * (k + 1), -18.0), Color(0.62, 0.48, 0.3))
	# light poles round the yard (their lamps light up at night: StructureBuilder.night_light)
	for p: Vector2 in light_poles():
		kit.add("props", m.steel, PropMeshes.cylinder(0.12, 10.0, 8, Color(0.55, 0.56, 0.58), Vector3(p.x, 0, p.y), true, 0.08))
		kit.box("props", m.steel, Vector3(0.7, 0.18, 0.4), Vector3(p.x, 10.0, p.y), Color(0.3, 0.32, 0.34))
		kit.box("props", m.lamp, Vector3(0.6, 0.04, 0.3), Vector3(p.x, 9.9, p.y), Color.WHITE)
		kit.collider(2, Vector3(0.3, 10.0, 0.3), Vector3(p.x, 5.0, p.y))


static func light_poles() -> Array:
	var y := WorkshopSite.YARD.grow(-2.0)
	return [Vector2(y.position.x, y.position.y), Vector2(y.end.x, y.position.y), Vector2(y.position.x, 20.0), Vector2(y.end.x, 20.0),
		Vector2(-12.0, y.end.y), Vector2(12.0, y.end.y)]


# ------------------------------------------------------------------ signs and lights

static func _signs_and_lights(region: MasterSectorRegion, site: Transform3D) -> void:
	var s := region.structures
	var hw := WorkshopSite.HALL_SIZE * 0.5
	var y := WorkshopSite.YARD
	# the totem at the gate, facing the access road
	s.text_board(site * Vector3(WorkshopSite.GATE_HALF + 3.5, 0, y.end.y + 1.0), site.basis * Vector3(0, 0, 1), Vector2(4.4, 1.6), Color(0.08, 0.2, 0.42), Color.WHITE, "TALLER DE CAMIONES\nInspección · Servicio", 2, 2.2, 44)
	# the name on the hall's north wall, over a dark band
	var board := Transform3D(Basis(), Vector3(0, 3.9, hw.y + 0.02))
	var kit_board := WorkshopKit.new()
	var wm := WorkshopMaterials.new(region.mats)
	kit_board.ranges = {"signs": 1500.0}
	kit_board.box("signs", wm.painted, Vector3(16.0, 1.9, 0.1), board.origin, Color(0.08, 0.2, 0.42))
	kit_board.box("signs", wm.painted, Vector3(16.0, 0.12, 0.12), board.origin + Vector3(0, -0.95, 0.01), C_YELLOW)
	for sx: float in [-1.0, 1.0]:
		# lane names over the doors, outside and inside
		for dz: float in [WorkshopSite.PIT_LANE_Z, WorkshopSite.BAY2_Z]:
			kit_board.box("signs", wm.painted, Vector3(0.08, 0.7, 3.4), Vector3(sx * (hw.x + 0.06), 6.75, dz), Color(0.08, 0.2, 0.42))
			kit_board.box("signs", wm.painted, Vector3(0.08, 0.7, 3.4), Vector3(sx * (hw.x - T - 0.04), 6.75, dz), Color(0.08, 0.2, 0.42))
	kit_board.flush(node)
	var l := s.label("TALLER DE CAMIONES", site * Transform3D(Basis(), board.origin + Vector3(0, 0.12, 0.07)), 96, Color.WHITE)
	l.pixel_size = 0.011
	l.visibility_range_end = 900.0
	var l2 := s.label("Inspección · Mantenimiento · Neumáticos", site * Transform3D(Basis(), board.origin + Vector3(0, -0.6, 0.07)), 48, Color(0.95, 0.85, 0.4))
	l2.pixel_size = 0.009
	l2.visibility_range_end = 400.0
	for sx: float in [-1.0, 1.0]:
		var face := Basis(Vector3.UP, sx * PI * 0.5) # +z turned to face out of the wall at x = sx * hw.x
		for dz: float in [WorkshopSite.PIT_LANE_Z, WorkshopSite.BAY2_Z]:
			var txt := "FOSO DE INSPECCIÓN" if dz == WorkshopSite.PIT_LANE_Z else "BAHÍA 2 · ELEVADORES"
			var o := s.label(txt, site * Transform3D(face, Vector3(sx * (hw.x + 0.11), 6.75, dz)), 64, Color.WHITE)
			o.pixel_size = 0.006
			var i := s.label(txt, site * Transform3D(Basis(Vector3.UP, -sx * PI * 0.5), Vector3(sx * (hw.x - T - 0.08), 6.75, dz)), 64, Color.WHITE)
			i.pixel_size = 0.006
	# night lights: the yard's poles and the lamps over the doors
	for p: Vector2 in light_poles():
		s.night_light(site * Vector3(p.x, 9.0, p.y), 32.0, Color(1.0, 0.92, 0.8), 2.0)
	for sx: float in [-1.0, 1.0]:
		for dz: float in [WorkshopSite.PIT_LANE_Z, WorkshopSite.BAY2_Z]:
			s.night_light(site * Vector3(sx * (hw.x + 1.0), WorkshopSite.DOOR_H + 0.5, dz), 16.0, Color(1.0, 0.95, 0.85), 1.4)


## The hall's own lights (always on: a working hall is lit by day too), fading out with distance.
static func _interior_lights() -> void:
	for lx: float in [-11.0, 11.0]:
		for lz: float in [WorkshopSite.PIT_LANE_Z, WorkshopSite.BAY2_Z]:
			var l := OmniLight3D.new()
			l.name = "HallLight"
			l.position = Vector3(lx, 6.6, lz)
			l.omni_range = 18.0
			l.omni_attenuation = 0.8
			l.light_color = Color(1.0, 0.97, 0.92)
			l.light_energy = 1.6
			l.shadow_enabled = false
			l.distance_fade_enabled = true
			l.distance_fade_begin = 70.0
			l.distance_fade_length = 30.0
			node.add_child(l)
