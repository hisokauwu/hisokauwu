## Where the truck workshops stand on the map, and their access roads.
##
## (phase E, 15 Dec 2026) One workshop near Lüen on the old Swiss map. (17 Dec 2026) The Swiss
## Alpine Map has a garage symbol at each of its towns and by one construction zone: every one of
## them is a working workshop (the owner's choice), the same hall, pit and service bay as before.
## The map data (MasterWorld.sites, kind "garage") gives each one the point of the nearest road and
## the side of the road the symbol is on. The hall stands SETBACK metres from that road, square to
## it, its yard's gate towards the road; a short access road ("Acceso al taller") leaves the road
## there in a T-junction built like the map's other junctions.
##
## Site frame of each workshop (WorkshopBuilder): origin at the hall's centre at yard level, +z
## towards the road (the gate), +x along the road. The hall's two drive-through lanes run along x;
## the inspection pit is in the lane at z = PIT_LANE_Z.
class_name WorkshopSite
extends RefCounted

const ROAD_PREFIX := "TALLER_" ## an access road's chain is ROAD_PREFIX + index (its RoadPath "M_" + that)
const ROAD_ID := "TALLER_0" ## the first workshop's access road (older callers)
const ROAD_NAME := "Acceso al taller"
const MAP_NAME := "Truck workshop" ## on the maps and as a GPS destination ("Taller de camiones")
const VNODE := 9000000 ## the first workshop's virtual graph node (the others follow: VNODE + index)

const HALL_SIZE := Vector2(44.0, 30.0) ## x (along the lanes), z
const EAVE := 8.0
const RIDGE := 10.0
const PIT_LANE_Z := 7.0 ## the pit lane's centre line (site z)
const BAY2_Z := -7.0 ## the flat bay with the column lifts
const DOOR_W := 5.0
const DOOR_H := 5.5
const YARD := Rect2(-55.0, -26.0, 110.0, 84.0) ## site x, z
const GATE_HALF := 8.0 ## the opening in the fence where the road comes in (site x ±)
const ROAD_END_Z := 55.0 ## the access road ends 3 m inside the yard (paved over by the yard)
const SETBACK := 175.0 ## the hall's centre from the road's centre line (the access road is ~120 m)

## One entry per workshop: {"id", "town", "master" (hall centre, master m), "dir" (site +z, towards
## the road), "road_master" (the road point), "road_point" (where the access road leaves the road,
## local, set by inject), "injected", "height" (yard level, set by WorkshopBuilder)}
static var sites: Array = []
static var injected := false ## at least one access road was added
static var a1_point := Vector2.ZERO ## the first workshop's road point (local; older callers)
static var height := NAN ## the first workshop's yard level (older callers)


## The workshops of the map: every garage symbol of the picture. With the terrain model, each hall
## goes on the symbol's side of its road if its yard is dry there and clear of the other roads;
## otherwise on the other side, or a little along the road (up to 400 m each way).
static func setup(world: MasterWorld, model: MasterTerrainModel = null) -> void:
	sites.clear()
	if world == null:
		return
	for st in world.sites:
		if str(st["kind"]) != "garage":
			continue
		var rp := Vector2(float(st["road_point"][0]), float(st["road_point"][1]))
		var sym := Vector2(float(st["x"]), float(st["z"]))
		var rd := Vector2(float(st["road_dir"][0]), float(st["road_dir"][1])).normalized()
		var nrm := Vector2(-rd.y, rd.x)
		var side := 1.0 if (sym - rp).dot(nrm) >= 0.0 else -1.0
		var road_p := rp
		var away := nrm * side # from the road towards the hall
		if model != null:
			var found := false
			for shift: float in [0.0, 200.0, -200.0, 400.0, -400.0, 650.0, -650.0]:
				for sd: float in [side, -side]:
					var q := rp + rd * shift
					if _near_junction(world, q):
						continue
					if _fits(model, q + nrm * sd * SETBACK, -nrm * sd):
						road_p = q
						away = nrm * sd
						found = true
						break
				if found:
					break
			if not found:
				push_warning("WorkshopSite: no dry, clear place by the road for %s" % st["id"])
		sites.append({"id": str(st["id"]), "town": str(st["id"]).trim_prefix("garage_"), "master": road_p + away * SETBACK,
			"dir": -away, "road_master": road_p, "road_point": Vector2.ZERO, "injected": false, "height": NAN})


## The access road's junction keeps 250 m from the map's own junctions (two junctions close
## together make a knot of kerbs and rails).
static func _near_junction(world: MasterWorld, q: Vector2) -> bool:
	for n in world.data["nodes"]:
		if int(n["degree"]) >= 2 and q.distance_to(Vector2(float(n["x"]), float(n["z"]))) < 250.0:
			return true
	return false


## A hall at master c with +z along dir: its yard (and 20 m around) dry, and no road of the map
## within 30 m of it (the access road joins its own road beyond the gate).
static func _fits(model: MasterTerrainModel, c: Vector2, dir: Vector2) -> bool:
	var x := Vector2(dir.y, -dir.x)
	for u: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		for v: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var p := c + x * (YARD.get_center().x + u * (YARD.size.x * 0.5 + 20.0)) + dir * (YARD.get_center().y + v * (YARD.size.y * 0.5 + 20.0))
			if model.water_sdf(p.x, p.y) < 25.0 or model.road_distance(p.x, p.y) < 30.0 + YARD.size.y * 0.0:
				return false
	return true


static func count() -> int:
	return sites.size()


## The hall's centre (local metres of the region).
static func site_origin_local(i := 0) -> Vector2:
	return MasterSectorDefinition.to_local(sites[i]["master"]) if i < sites.size() else Vector2.ZERO


## The site frame's basis in the world (+z towards the road).
static func basis(i := 0) -> Basis:
	var d: Vector2 = sites[i]["dir"]
	var z := Vector3(d.x, 0.0, d.y).normalized()
	return Basis(Vector3.UP.cross(z).normalized(), Vector3.UP, z)


## Site (x, z) -> local (x, z) of the region.
static func to_local2(p: Vector2, i := 0) -> Vector2:
	var d: Vector2 = sites[i]["dir"]
	var x := Vector2(d.y, -d.x)
	return site_origin_local(i) + x * p.x + d * p.y


## Adds the access roads to the chains of the road graph, before the junctions are found: for each
## workshop a new chain from the nearest point of a road (a virtual node, also added to that road's
## chain as a "mid" node, so the layout makes it a T-junction like the others) to its yard.
static func inject(chains: Array, world: MasterWorld = null, model: MasterTerrainModel = null) -> void:
	if world != null:
		setup(world, model)
	injected = false
	for i in sites.size():
		var s: Dictionary = sites[i]
		s["injected"] = false
		var target := MasterSectorDefinition.to_local(s["road_master"])
		var best := -1
		var best_d := INF
		var best_at := 0.0
		var best_p := Vector2.ZERO
		for ci in chains.size():
			var c: Dictionary = chains[ci]
			if str(c["road"]).begins_with(ROAD_PREFIX):
				continue
			var pts: PackedVector2Array = c["pts"]
			var acc := 0.0
			for k in range(pts.size() - 1):
				var a := pts[k]
				var b := pts[k + 1]
				var q := Geometry2D.get_closest_point_to_segment(target, a, b)
				var d := q.distance_to(target)
				if d < best_d:
					best_d = d
					best = ci
					best_at = acc + a.distance_to(q)
					best_p = q
				acc += a.distance_to(b)
		if best < 0 or best_d > 80.0:
			push_warning("WorkshopSite: no road near the workshop %s (%.0f m)" % [s["id"], best_d])
			continue
		s["road_point"] = best_p
		(chains[best]["nodes"] as Array).append({"node": VNODE + i, "d": best_at})
		var end := to_local2(Vector2(0.0, ROAD_END_Z), i)
		var pts := PackedVector2Array()
		var L := best_p.distance_to(end)
		var steps := maxi(int(L / 30.0), 2)
		for k in steps + 1:
			pts.append(best_p.lerp(end, float(k) / steps))
		chains.append({"road": ROAD_PREFIX + str(i), "category": "rural", "pts": pts, "nodes": [{"node": VNODE + i, "d": 0.0}], "segs": [], "display": ROAD_NAME})
		s["injected"] = true
		injected = true
	if not sites.is_empty():
		a1_point = sites[0]["road_point"]


## The local point of a workshop's virtual node (or null if k is none of them).
static func vnode_point(k: int) -> Variant:
	var i := k - VNODE
	if i >= 0 and i < sites.size():
		return sites[i]["road_point"]
	return null


## After the layout: the access roads' last 60 m are level (the yard's height is the end height).
static func after_layout(r: WorldRegion) -> void:
	for i in sites.size():
		var rd: RoadPath = road(r, i)
		if rd:
			r.add_flat_section(rd, maxf(rd.length - 60.0, 0.0), rd.length)
			# no guard rails into the yard's gate
			for side: int in [-1, 1]:
				rd.add_span("no_guard", maxf(rd.length - 25.0, 0.0), rd.length, side)


static func road(r: WorldRegion, i := 0) -> RoadPath:
	return r.road_by_id.get("M_" + ROAD_PREFIX + str(i))


## The workshop nearest to a local point (index), -1 if there is none.
static func nearest(p_local: Vector2) -> int:
	var best := -1
	var bd := INF
	for i in sites.size():
		var d := site_origin_local(i).distance_to(p_local)
		if d < bd:
			bd = d
			best = i
	return best
