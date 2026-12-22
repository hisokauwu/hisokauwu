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


## Concrete gravity dam of the picture, built under its crest road (21 Dec 2026): the wall follows
## the road the map runs over the dam, section by section, its top just under the road's deck, so
## the road always runs on its crest whatever its line and grade (a straight, level wall left the
## climbing road running through it). The upstream face is vertical under the deck's upstream edge,
## the wall grows downstream (a gravity dam's batter) down to the valley floor. Where the valley is
## shallower than 3 m (the flanks) no section is built. Each section's box is kept in the report so
## the tests can check that no road runs inside the wall.
static func _dam(region: MasterSectorRegion, d: Dictionary) -> void:
	if d.is_empty():
		return
	var dm := Vector2(float(d["x"]), float(d["z"]))
	if not MasterSectorDefinition.ZONE.has_point(dm):
		return
	var dir := Vector2(float(d["dir"][0]), float(d["dir"][1])).normalized() # river -> reservoir
	var to_res := Vector3(dir.x, 0.0, dir.y)
	var q := MasterSectorDefinition.to_local(dm)
	var c3 := Vector3(q.x, 0.0, q.y)
	# the crest road: the road passing nearest the dam's point
	var road: RoadPath = null
	var bd := INF
	for rd: RoadPath in region.roads:
		var o := rd.frame_at(rd.nearest(c3).x).origin
		var dd := Vector2(o.x - c3.x, o.z - c3.z).length()
		if dd < bd:
			bd = dd
			road = rd
	if road == null or bd > 80.0:
		return
	var s0 := road.nearest(c3).x
	var half := float(d["length_m"]) * 0.5
	var hw := road.profile.paved_half_width() + 1.2 # under the deck's guard rails
	var cl := "dam_" + str(d.get("name", "dam")).to_lower().replace(" ", "_")
	var st := region.structures
	var step := 12.0
	var boxes := []
	var top_max := -INF
	var foot_min := INF
	var hmax := 0.0
	var built := 0.0
	var sa := maxf(s0 - half, 0.0)
	while sa < minf(s0 + half, road.length) - 1.0:
		var sb := minf(sa + step, road.length)
		var pa := road.frame_at(sa).origin
		var pb := road.frame_at(sb).origin
		var t := Vector3(pb.x - pa.x, 0.0, pb.z - pa.z)
		if t.length() < 0.5:
			sa = sb
			continue
		t = t.normalized()
		var dn := Vector3(-t.z, 0.0, t.x) # across the road, towards the river (downstream)
		if dn.dot(to_res) > 0.0:
			dn = -dn
		var m := (pa + pb) * 0.5
		var top := minf(pa.y, pb.y) - 0.6
		var foot := INF
		for k: float in [-1.0, 0.0, 1.0, 2.0, 3.0]:
			var g: Vector3 = m + dn * (hw * k)
			foot = minf(foot, region.ground(g.x, g.z))
		foot -= 4.0
		var hgt := top - foot
		if hgt >= 3.0:
			var basis := Basis(Vector3.UP.cross(dn), Vector3.UP, dn)
			var origin := Vector3(m.x, foot, m.z)
			var layers := 4
			for k in layers:
				var t0 := float(k) / layers
				var lh := hgt / layers
				var thick := lerpf(maxf(hgt * 0.75, hw * 2.0), hw * 2.0, t0)
				var size := Vector3(step + 0.6, lh + 0.05, thick)
				var centre := Vector3(0.0, hgt * t0 + lh * 0.5, thick * 0.5 - hw)
				st.add_part(cl, region.mats.concrete, _box(size, centre), Transform3D(basis, origin))
				var bxf := Transform3D(basis, origin + basis * centre)
				st.add_box_collider(cl, Vector3(size.x, lh, thick), bxf)
				boxes.append({"xf": bxf, "size": Vector3(size.x, lh, thick)})
			top_max = maxf(top_max, top)
			foot_min = minf(foot_min, foot)
			hmax = maxf(hmax, hgt)
			built += sb - sa
		sa = sb
	if boxes.is_empty():
		return
	st.set_range(cl, 6000.0)
	report["dam"] = {"name": str(d.get("name", "")), "master": dm, "road": road.id, "crest_m": top_max, "foot_m": foot_min,
		"length_m": built, "height_m": hmax, "boxes": boxes}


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
