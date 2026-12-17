## Fixed landmarks of the Swiss Alpine Map, built once while loading: the picture's two dams (the
## road runs over their crest), the barriers where a road ends at the edge of the map or inside a
## tunnel, and the truck workshops at the picture's garages.
class_name MasterLandmarks
extends RefCounted

const BARRIER_TEXT := "FIN DE LA CARRETERA\nlímite del mapa"

static var report := {} ## name -> facts, for the tests and the report


static func build_static(region: MasterSectorRegion) -> void:
	report.clear()
	var parent := Node3D.new()
	parent.name = "Landmarks"
	region.add_child(parent)
	var dams: Array = region.model.dams
	report["dams"] = []
	for d: Dictionary in dams:
		report.erase("dam")
		_dam(region, d)
		if report.has("dam"):
			(report["dams"] as Array).append(report["dam"])
	_road_ends(region)
	# the truck workshops (one per garage of the map), each with its yard at the end of its access road
	if WorkshopSite.injected:
		WorkshopBuilder.build(region)
	ConstructionSites.build(region)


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


## Concrete gravity dam across the outlet of the Altiga reservoir (position, crest and foot from the
## terrain data): crest at the reservoir level + 6 m, foot at the river level below.
static func _dam(region: MasterSectorRegion, d: Dictionary) -> void:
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
	var cl := "dam_" + str(d.get("name", "dam")).to_lower().replace(" ", "_")
	var base_t := hgt * 0.75 # downstream batter of a gravity dam
	var layers := 6
	for k in layers:
		var t0 := float(k) / layers
		var thick := lerpf(base_t, 8.0, t0)
		var y := hgt * t0
		var lh := hgt / layers
		# the upstream face is vertical: the block grows downstream
		s.add_part(cl, region.mats.concrete, _box(Vector3(length, lh + 0.05, thick), Vector3(0, y + lh * 0.5, thick * 0.5 - 4.0)), Transform3D(basis, c))
		s.add_box_collider(cl, Vector3(length, lh, thick), Transform3D(basis, c + basis * Vector3(0, y + lh * 0.5, thick * 0.5 - 4.0)))
	# crest parapets (not where the map's road runs over the crest: its own guard rails)
	if bool(d.get("parapets", true)):
		for side in [-4.3, 3.6]:
			s.add_part(cl, region.mats.concrete, _box(Vector3(length, 1.1, 0.4), Vector3(0, hgt + 0.55, side)), Transform3D(basis, c))
	s.set_range(cl, 6000.0)
	report["dam"] = {"name": str(d.get("name", "")), "master": dm, "crest_m": crest, "foot_m": foot, "length_m": length, "height_m": hgt}


## A barrier across every road end at the edge of the map (and any road end inside a tunnel),
## with a board.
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
