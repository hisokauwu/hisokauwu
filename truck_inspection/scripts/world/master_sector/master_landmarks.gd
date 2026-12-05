## Fixed landmarks of the master test zone, built once while loading (they are few and small next
## to the streamed terrain): the airport runway and apron, the commercial port's container yard
## and cranes, the dam of Represa del Norte, and the barriers where a road of the graph leaves the
## test zone (the road goes on in the master graph, but that sector is not built yet).
## Every paved area is also added to region.areas, so each sector's terrain is levelled to it.
class_name MasterLandmarks
extends RefCounted

const BARRIER_TEXT := "FIN DEL SECTOR DE PRUEBA\nla carretera sigue en el mapa maestro"

static var report := {} ## name -> facts, for the tests and the report


static func build_static(region: MasterSectorRegion) -> void:
	report.clear()
	var parent := Node3D.new()
	parent.name = "Landmarks"
	region.add_child(parent)
	for p in region.sdef.places_in_zone:
		match str(p["kind"]):
			"airport":
				_airport(region, parent, p)
			"port":
				_port(region, parent, p)
	_dam(region)
	_road_ends(region)


## A box whose every face has the colour (PropMeshes.box codes its top face for roof shaders).
static func _box(size: Vector3, centre := Vector3.ZERO, col := Color.WHITE) -> MeshData:
	var md := PropMeshes.box(size, centre, col)
	for k in md.colors.size():
		md.colors[k] = col
	return md


static func _local3(region: MasterSectorRegion, m: Vector2, h: float) -> Vector3:
	var q := MasterSectorDefinition.to_local(m)
	return Vector3(q.x, h, q.y)


## Paved rectangle centred on c (local), long side along dir; levelled terrain under it.
static func _pad(region: MasterSectorRegion, parent: Node3D, c: Vector3, dir: Vector3, size: Vector2, mat: Material, area_name: String) -> PackedVector2Array:
	var x := dir.normalized()
	var z := Vector3(-x.z, 0.0, x.x)
	var corner := c - x * size.x * 0.5 - z * size.y * 0.5
	var frame := Transform3D(Basis(x, Vector3.UP, z), corner)
	var poly := region.road_builder.build_area(frame, size, c.y, mat, parent, area_name)
	region.areas.append({"poly": poly, "h": c.y - 0.05, "skirt": 6.0})
	return poly


## Runway (3 200 × 45 m, east–west, at the levelled height of the model), taxiway, apron,
## terminal and control tower next to the Aeropuerto location.
static func _airport(region: MasterSectorRegion, parent: Node3D, p: Dictionary) -> void:
	var m := region.model
	var rc: Vector2 = m.runway["centre"]
	var length := float(m.runway["length"])
	var width := float(m.runway["width"])
	var h := m.flat_at(rc.x, rc.y).y + 0.12
	var c := _local3(region, rc, h)
	_pad(region, parent, c, Vector3.RIGHT, Vector2(length, width), region.mats.lot, "Runway")
	# the airfield: no buildings or trees within 150 m of the runway (and 300 m beyond its ends)
	var half := Vector2(length * 0.5 + 300.0, 150.0)
	region.no_build.append(PackedVector2Array([Vector2(c.x - half.x, c.z - half.y), Vector2(c.x + half.x, c.z - half.y),
		Vector2(c.x + half.x, c.z + half.y), Vector2(c.x - half.x, c.z + half.y)]))
	# markings: centre-line dashes, threshold bars
	var white := Color(0.93, 0.93, 0.9)
	var s := region.structures
	var d := -length * 0.5 + 120.0
	while d < length * 0.5 - 120.0:
		s.add_part("airport", region.mats.painted, _box(Vector3(30.0, 0.04, 0.9), Vector3.ZERO, white), Transform3D(Basis(), c + Vector3(d, 0.02, 0)))
		d += 60.0
	for e in [-1.0, 1.0]:
		for q in 8:
			var off := -width * 0.5 + 4.0 + q * 5.2
			s.add_part("airport", region.mats.painted, _box(Vector3(40.0, 0.04, 1.8), Vector3.ZERO, white), Transform3D(Basis(), c + Vector3(e * (length * 0.5 - 40.0), 0.02, off)))
	# apron and terminal between the runway and the place
	var place := _local3(region, Vector2(float(p["x"]), float(p["z"])), 0.0)
	var to_place := Vector3(place.x - c.x, 0, place.z - c.z)
	var side := signf(to_place.z) if absf(to_place.z) > 1.0 else 1.0
	var ax := clampf(place.x - c.x, -length * 0.35, length * 0.35)
	var apron := c + Vector3(ax, 0.0, side * (width * 0.5 + 160.0))
	_pad(region, parent, apron, Vector3.RIGHT, Vector2(520.0, 200.0), region.mats.lot, "Apron")
	var taxi := c + Vector3(ax, 0.0, side * (width * 0.5 + 30.0))
	_pad(region, parent, taxi, Vector3.FORWARD, Vector2(60.0, 23.0), region.mats.lot, "Taxiway")
	var term := apron + Vector3(0, 0, side * 135.0)
	s.flat_building("airport", Vector3(term.x, h - 0.1, term.z), 0.0, Vector3(300.0, 40.0, 16.0), Color(0.78, 0.8, 0.82))
	s.add_box_collider("airport", Vector3(300.0, 16.0, 40.0), Transform3D(Basis(), Vector3(term.x, h + 8.0, term.z)))
	var tower := apron + Vector3(310.0, 0, side * 40.0)
	s.add_part("airport", region.mats.concrete, PropMeshes.cylinder(3.5, 38.0, 12, Color.WHITE), Transform3D(Basis(), Vector3(tower.x, h - 0.1, tower.z)))
	s.add_part("airport", region.mats.glass, PropMeshes.cylinder(7.0, 6.0, 12, Color.WHITE, Vector3(0, 38.0, 0)), Transform3D(Basis(), Vector3(tower.x, h - 0.1, tower.z)))
	s.add_box_collider("airport", Vector3(7.0, 44.0, 7.0), Transform3D(Basis(), Vector3(tower.x, h + 22.0, tower.z)))
	s.set_range("airport", 6000.0)
	s.text_board(Vector3(apron.x - 280.0, h, apron.z + side * 110.0), Vector3(0, 0, -side), Vector2(5.0, 1.6), Color(0.1, 0.25, 0.55), Color.WHITE, "AEROPUERTO", 2, 2.2, 72)
	report["airport"] = {"runway_m": length, "runway_width_m": width, "runway_h": h, "runway_centre_master": rc, "apron": Vector2(apron.x, apron.z)}


## Container yard at 3.5 m on the commercial port's location, with stacks of containers and
## three ship-to-shore cranes on the side that faces the sea.
static func _port(region: MasterSectorRegion, parent: Node3D, p: Dictionary) -> void:
	var m := region.model
	var pm := Vector2(float(p["x"]), float(p["z"]))
	# direction of the nearest sea
	var best := Vector2.RIGHT
	var bd := INF
	for a in 16:
		var dir := Vector2.from_angle(TAU * a / 16.0)
		for k in range(1, 30):
			var q := pm + dir * k * 50.0
			if m.height(q.x, q.y) < 0.0:
				if k * 50.0 < bd:
					bd = k * 50.0
					best = dir
				break
	var h := 3.6
	var sea := Vector3(best.x, 0, best.y)
	var along := Vector3(-sea.z, 0, sea.x)
	var centre := _local3(region, pm + best * minf(bd * 0.5, 220.0), h)
	_pad(region, parent, centre, along, Vector2(620.0, 300.0), region.mats.lot, "PortYard")
	var s := region.structures
	var rng := RandomNumberGenerator.new()
	rng.seed = 6801
	var cols := [Color(0.72, 0.18, 0.14), Color(0.15, 0.35, 0.62), Color(0.2, 0.5, 0.3), Color(0.85, 0.6, 0.15), Color(0.6, 0.6, 0.62)]
	var basis := Basis(along, Vector3.UP, along.cross(Vector3.UP)).orthonormalized()
	var count := 0
	for row in 6:
		for col in 14:
			if rng.randf() < 0.2:
				continue
			var lp := Vector3(-260.0 + col * 38.0, 0, -100.0 + row * 22.0)
			var stack := rng.randi_range(1, 4)
			for lvl in stack:
				var pos := centre + basis * lp + Vector3(0, lvl * 2.6, 0)
				s.add_part("port", region.mats.painted, _box(Vector3(12.2, 2.6, 2.45), Vector3(0, 1.3, 0), cols[rng.randi() % cols.size()]), Transform3D(basis, pos))
				count += 1
			s.add_box_collider("port", Vector3(12.2, 2.6 * stack, 2.45), Transform3D(basis, centre + basis * lp + Vector3(0, 1.3 * stack, 0)))
	# cranes on the quay (the sea side of the yard)
	for q in 3:
		var base := centre + basis * Vector3(-150.0 + q * 150.0, 0, 0) + sea * 140.0
		for leg in [Vector3(-9, 0, -8), Vector3(9, 0, -8), Vector3(-9, 0, 8), Vector3(9, 0, 8)]:
			s.add_part("port", region.mats.painted, _box(Vector3(1.2, 40.0, 1.2), Vector3(0, 20.0, 0), Color(0.15, 0.4, 0.75)), Transform3D(basis, base + basis * leg))
		s.add_part("port", region.mats.painted, _box(Vector3(3.0, 3.0, 90.0), Vector3(0, 41.5, 20.0), Color(0.15, 0.4, 0.75)), Transform3D(basis.rotated(Vector3.UP, 0.0), base))
		s.add_box_collider("port", Vector3(20.0, 3.0, 18.0), Transform3D(basis, base + Vector3(0, 0.5, 0)))
	s.set_range("port", 5000.0)
	s.text_board(centre - sea * 160.0 + along * 200.0, -sea, Vector2(6.0, 1.6), Color(0.1, 0.25, 0.55), Color.WHITE, "PUERTO COMERCIAL", 2, 2.2, 72)
	report["port"] = {"containers": count, "sea_dir": best, "sea_dist_m": bd, "yard_h": h}


## Concrete gravity dam across the outlet of Represa del Norte (position, crest and foot from the
## terrain data): crest at the reservoir level + 6 m, foot at the river level below.
static func _dam(region: MasterSectorRegion) -> void:
	var d: Dictionary = region.model.dam
	if d.is_empty():
		return
	var dm := Vector2(float(d["x"]), float(d["z"]))
	if not MasterSectorDefinition.ZONE.has_point(dm):
		return
	var dir := Vector2(float(d["dir"][0]), float(d["dir"][1])).normalized() # river -> reservoir
	var crest := float(d["crest_m"])
	var foot := float(d["foot_m"]) - 4.0
	var length := float(d["length_m"]) + 120.0 # 60 m into each flank
	var hgt := crest - foot
	var c := _local3(region, dm, foot)
	var up := Vector3(dir.x, 0, dir.y) # towards the reservoir
	var basis := Basis(up.cross(Vector3.UP).normalized(), Vector3.UP, -up)
	var s := region.structures
	var base_t := hgt * 0.75 # downstream batter of a gravity dam
	var layers := 6
	for k in layers:
		var t0 := float(k) / layers
		var thick := lerpf(base_t, 8.0, t0)
		var y := hgt * t0
		var lh := hgt / layers
		# the upstream face is vertical: the block grows downstream
		s.add_part("dam", region.mats.concrete, _box(Vector3(length, lh + 0.05, thick), Vector3(0, y + lh * 0.5, thick * 0.5 - 4.0)), Transform3D(basis, c))
		s.add_box_collider("dam", Vector3(length, lh, thick), Transform3D(basis, c + basis * Vector3(0, y + lh * 0.5, thick * 0.5 - 4.0)))
	# crest parapets
	for side in [-4.3, 3.6]:
		s.add_part("dam", region.mats.concrete, _box(Vector3(length, 1.1, 0.4), Vector3(0, hgt + 0.55, side)), Transform3D(basis, c))
	s.set_range("dam", 6000.0)
	report["dam"] = {"master": dm, "crest_m": crest, "foot_m": foot, "length_m": length, "height_m": hgt}


## A barrier across every road end that the zone cuts (and the A4 end inside its tunnel), with a
## board that says the road goes on in the master map.
static func _road_ends(region: MasterSectorRegion) -> void:
	var inner := MasterSectorDefinition.ZONE.grow(-MasterSectorDefinition.EDGE_INSET - 150.0)
	var s := region.structures
	var ends := []
	for r in region.roads:
		for at_start in [true, false]:
			var i := 0 if at_start else r.rows() - 1
			var p := r.row_pos[i]
			var m := MasterSectorDefinition.to_master(p)
			var cut := not inner.has_point(m)
			var in_tunnel := (r.row_flags[i] & RoadPath.TUNNEL) != 0
			if not cut and not in_tunnel:
				continue
			var sv := 6.0 if at_start else r.length - 6.0
			var xf := r.frame_at(sv)
			var face := xf.basis.z if at_start else -xf.basis.z # towards the driver coming in
			var w := r.profile.paved_half_width() * 2.0 + 1.0
			var basis := Basis(xf.basis.x, Vector3.UP, xf.basis.x.cross(Vector3.UP))
			var stripes := int(w / 1.5)
			for q in stripes:
				var col := Color(0.85, 0.1, 0.08) if q % 2 == 0 else Color(0.95, 0.95, 0.95)
				var lx := -w * 0.5 + (q + 0.5) * w / stripes
				s.add_part("road_ends", region.mats.painted, _box(Vector3(w / stripes, 0.5, 0.25), Vector3(lx, 0.95, 0)), Transform3D(basis, xf.origin))
				s.add_part("road_ends", region.mats.painted, _box(Vector3(0.12, 1.2, 0.12), Vector3(lx, 0.6, 0)), Transform3D(basis, xf.origin))
			s.add_box_collider("road_ends", Vector3(w, 1.4, 0.6), Transform3D(basis, xf.origin + Vector3(0, 0.7, 0)))
			s.text_board(xf.origin + face * 3.0, face, Vector2(5.4, 1.5), Color(0.95, 0.75, 0.1), Color(0.08, 0.08, 0.08), BARRIER_TEXT, 2, 1.3, 44)
			ends.append({"road": r.id, "at_start": at_start, "tunnel": in_tunnel, "master": m})
	s.set_range("road_ends", 1500.0)
	report["road_ends"] = ends
