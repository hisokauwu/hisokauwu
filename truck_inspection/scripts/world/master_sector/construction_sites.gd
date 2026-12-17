## The construction zones of the Swiss Alpine Map (the picture's yellow "earth transport" signs):
## a level dirt pit (MasterTerrainModel levels it, the land cover makes it bare earth) with spoil
## heaps, site cabins, parked earth-moving machines (excavators, dump trucks) and a board at the
## gate. Built once while the world loads, like the other landmarks. The machines are scenery made
## of simple boxes: there is no earth-transport job in the game.
class_name ConstructionSites
extends RefCounted

const C_EARTH := Color(0.47, 0.37, 0.27)
const C_EARTH_DARK := Color(0.36, 0.28, 0.21)
const C_GRAVEL := Color(0.6, 0.58, 0.54)
const C_YELLOW := Color(0.95, 0.72, 0.08)
const C_DARK := Color(0.13, 0.13, 0.14)
const C_CABIN := Color(0.85, 0.86, 0.84)
const C_GLASS := Color(0.25, 0.32, 0.38)

static var report := {} ## per zone: {"id", "master", "radius", "props"}


static func build(region: MasterSectorRegion) -> void:
	report.clear()
	var rng := RandomNumberGenerator.new()
	for p in region.sdef.world.places:
		if str(p["kind"]) != "construction":
			continue
		var m := Vector2(float(p["x"]), float(p["z"]))
		if not MasterSectorDefinition.ZONE.has_point(m):
			continue
		rng.seed = hash(str(p["id"]))
		var r := float(p.get("radius_m", 600.0))
		var gate := Vector2(float(p["road_point"][0]), float(p["road_point"][1]))
		report[str(p["id"])] = {"master": m, "radius": r, "props": _zone(region, m, r, gate, rng, "construction_" + str(p["id"]))}


static func _h(region: MasterSectorRegion, m: Vector2) -> float:
	return region.model.height(m.x, m.y)


static func _at(region: MasterSectorRegion, m: Vector2, dy := 0.0) -> Vector3:
	var q := MasterSectorDefinition.to_local(m)
	return Vector3(q.x, _h(region, m) + dy, q.y)


static func _box(size: Vector3, centre: Vector3, col: Color) -> MeshData:
	var md := PropMeshes.box(size, centre, col)
	for k in md.colors.size():
		md.colors[k] = col
	return md


static func _zone(region: MasterSectorRegion, m: Vector2, r: float, gate: Vector2, rng: RandomNumberGenerator, cl: String) -> int:
	var s := region.structures
	var mats := region.mats
	var n := 0
	var to_gate := (gate - m).normalized() if gate.distance_to(m) > 1.0 else Vector2(0, 1)
	var yaw_gate := atan2(to_gate.x, to_gate.y)
	# spoil heaps: low mounds of earth (stepped cones) around the pit
	for k in 14:
		var a := rng.randf() * TAU
		var d := r * rng.randf_range(0.25, 0.8)
		var c := m + Vector2(cos(a), sin(a)) * d
		var hr := rng.randf_range(9.0, 22.0)
		var hh := hr * rng.randf_range(0.35, 0.55)
		var md := PropMeshes.cone(hr, hh, 9, C_EARTH if k % 3 else C_EARTH_DARK, Vector3.ZERO, 0.18, rng)
		s.add_part(cl, mats.painted, md, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), _at(region, c, -0.6)))
		n += 1
	# gravel heaps near the gate
	for k in 4:
		var c := m + to_gate * r * 0.55 + Vector2(-to_gate.y, to_gate.x) * (k - 1.5) * 26.0
		var md := PropMeshes.cone(7.0, 4.0, 8, C_GRAVEL, Vector3.ZERO, 0.1, rng)
		s.add_part(cl, mats.painted, md, Transform3D(Basis(), _at(region, c, -0.3)))
		n += 1
	# site cabins (stacked containers) by the gate
	var side := Vector2(-to_gate.y, to_gate.x)
	for k in 4:
		var c := m + to_gate * r * 0.72 + side * (40.0 + k * 3.2)
		var p := _at(region, c)
		var xf := Transform3D(Basis(Vector3.UP, yaw_gate), p)
		s.add_part(cl, mats.painted, _box(Vector3(2.5, 2.6, 6.1), Vector3(0, 1.3, 0), C_CABIN), xf)
		s.add_part(cl, mats.painted, _box(Vector3(2.55, 0.9, 1.6), Vector3(0, 1.5, 1.4), C_GLASS), xf)
		if k % 2 == 0:
			s.add_part(cl, mats.painted, _box(Vector3(2.5, 2.6, 6.1), Vector3(0, 3.9, 0), C_CABIN), xf)
		s.add_box_collider(cl, Vector3(2.5, 2.6, 6.1), xf * Transform3D(Basis(), Vector3(0, 1.3, 0)))
		n += 1
	# earth-moving machines: excavators and dump trucks
	for k in 5:
		var a := rng.randf() * TAU
		var c := m + Vector2(cos(a), sin(a)) * r * rng.randf_range(0.15, 0.5)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), _at(region, c))
		if k % 2 == 0:
			_excavator(s, mats, xf, rng, cl)
		else:
			_dump_truck(s, mats, xf, cl)
		n += 1
	# the board at the gate
	var gp := m + to_gate * r * 0.8 - side * 14.0
	s.text_board(_at(region, gp), Vector3(to_gate.x, 0, to_gate.y), Vector2(5.2, 1.7), C_YELLOW, C_DARK,
		"ZONA DE CONSTRUCCIÓN\nTransporte de tierra", 2, 1.6, 44)
	s.set_range(cl, 2500.0)
	return n


static func _excavator(s: StructureBuilder, mats: WorldMaterials, xf: Transform3D, rng: RandomNumberGenerator, cl: String) -> void:
	# tracks, turntable body, cab, boom and arm (boxes), bucket
	for sx in [-1.3, 1.3]:
		s.add_part(cl, mats.painted, _box(Vector3(0.8, 1.0, 4.6), Vector3(sx, 0.5, 0), C_DARK), xf)
	var turn := xf * Transform3D(Basis(Vector3.UP, rng.randf_range(-1.0, 1.0)), Vector3(0, 1.0, 0))
	s.add_part(cl, mats.painted, _box(Vector3(2.8, 1.3, 3.6), Vector3(0, 0.65, -0.4), C_YELLOW), turn)
	s.add_part(cl, mats.painted, _box(Vector3(1.0, 1.5, 1.4), Vector3(-0.85, 2.05, 0.6), C_YELLOW), turn)
	s.add_part(cl, mats.painted, _box(Vector3(0.95, 0.9, 1.0), Vector3(-0.85, 2.2, 0.65), C_GLASS), turn)
	var boom := turn * Transform3D(Basis(Vector3.RIGHT, -0.55), Vector3(0.5, 1.4, 1.0))
	s.add_part(cl, mats.painted, _box(Vector3(0.5, 0.6, 4.6), Vector3(0, 0, 2.3), C_YELLOW), boom)
	var arm := boom * Transform3D(Basis(Vector3.RIGHT, 1.4), Vector3(0, 0, 4.5))
	s.add_part(cl, mats.painted, _box(Vector3(0.4, 0.5, 3.0), Vector3(0, 0, 1.5), C_YELLOW), arm)
	s.add_part(cl, mats.painted, _box(Vector3(1.2, 0.9, 0.8), Vector3(0, -0.2, 3.1), C_DARK), arm)
	s.add_box_collider(cl, Vector3(3.4, 2.4, 4.6), xf * Transform3D(Basis(), Vector3(0, 1.2, 0)))


static func _dump_truck(s: StructureBuilder, mats: WorldMaterials, xf: Transform3D, cl: String) -> void:
	# an articulated dump truck: cab unit, tipping body, six wheels
	s.add_part(cl, mats.painted, _box(Vector3(2.4, 1.6, 2.6), Vector3(0, 1.9, 3.4), C_YELLOW), xf)
	s.add_part(cl, mats.painted, _box(Vector3(2.0, 1.0, 1.4), Vector3(0, 3.1, 3.6), C_GLASS), xf)
	s.add_part(cl, mats.painted, _box(Vector3(2.8, 1.8, 5.4), Vector3(0, 2.6, -1.3), C_YELLOW), xf)
	s.add_part(cl, mats.painted, _box(Vector3(2.4, 0.4, 5.0), Vector3(0, 3.6, -1.3), C_EARTH), xf)
	for wz in [3.4, -0.2, -2.8]:
		for sx in [-1.3, 1.3]:
			var md := PropMeshes.cylinder(0.85, 0.7, 10, C_DARK)
			s.add_part(cl, mats.painted, md, xf * Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(sx - 0.35 * signf(sx), 0.85, wz)))
	s.add_box_collider(cl, Vector3(2.8, 3.4, 8.6), xf * Transform3D(Basis(), Vector3(0, 1.7, 0.2)))
