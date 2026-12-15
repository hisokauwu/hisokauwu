## (phase E, 15 Dec 2026) Where the truck workshop stands on the Swiss map, and its access road.
##
## Lüen (the industrial place of IMAGE 3, master (19200, 6336)) lies on a hillside about 900 m
## from the nearest road. The flat valley floor west of it (master x 18840-19400, z 6416-6776,
## ground 580-588 m) is where the workshop is built: its yard is centred at master (19150, 6718),
## about 480 m from the A1, which runs east-west there at z 7232 on a flat, straight stretch
## (grade under 0.5 %, no bridge or tunnel). A new rural access road ("Acceso al taller") leaves the
## A1 at master x 19150 in a T-junction built like the map's other junctions and runs south to the
## yard's gate.
##
## Site frame (WorkshopBuilder): origin at the hall's centre at yard level, axes along the world's
## (x = master x, z = master z). The hall's two drive-through lanes run along x; the inspection pit
## is in the lane at z = PIT_LANE_Z.
class_name WorkshopSite
extends RefCounted

const ROAD_ID := "TALLER" ## the access road's chain (its RoadPath is "M_TALLER")
const ROAD_NAME := "Acceso al taller"
const MAP_NAME := "Truck workshop" ## on the maps and as a GPS destination ("Taller de camiones")
const VNODE := 9000000 ## the virtual graph node where the access road meets the A1

const HALL_MASTER := Vector2(19150.0, 6702.0) ## the hall's centre (master metres)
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
const A1_Z := 7232.0 ## the A1 there (master z)

static var a1_point := Vector2.ZERO ## where the access road leaves the A1 (local), set by inject()
static var injected := false
static var height := NAN ## yard / hall floor level (set by WorkshopBuilder)


static func site_origin_local() -> Vector2:
	return MasterSectorDefinition.to_local(HALL_MASTER)


## Site (x, z) -> local (x, z) of the region.
static func to_local2(p: Vector2) -> Vector2:
	return site_origin_local() + p


## Adds the access road to the chains of the road graph, before the junctions are found: a new
## chain from a point on the A1 (a virtual node, also added to the A1's chain as a "mid" node, so
## the layout makes it a T-junction like the others) south to the yard.
static func inject(chains: Array) -> void:
	injected = false
	var target := MasterSectorDefinition.to_local(Vector2(HALL_MASTER.x, A1_Z))
	var best := -1
	var best_d := INF
	var best_at := 0.0
	var best_p := Vector2.ZERO
	for ci in chains.size():
		var c: Dictionary = chains[ci]
		if c["category"] != "highway" or not str(c["road"]).contains("A1"):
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
	if best < 0 or best_d > 60.0:
		push_warning("WorkshopSite: the A1 was not found near the workshop (%.0f m)" % best_d)
		return
	a1_point = best_p
	(chains[best]["nodes"] as Array).append({"node": VNODE, "d": best_at})
	var end := to_local2(Vector2(0.0, ROAD_END_Z))
	var pts := PackedVector2Array()
	var L := best_p.distance_to(end)
	var steps := maxi(int(L / 40.0), 2)
	for k in steps + 1:
		pts.append(best_p.lerp(end, float(k) / steps))
	chains.append({"road": ROAD_ID, "category": "rural", "pts": pts, "nodes": [{"node": VNODE, "d": 0.0}], "segs": [], "display": ROAD_NAME})
	injected = true


## After the layout: the access road's last 60 m are level (the yard's height is its end height).
static func after_layout(r: WorldRegion) -> void:
	var rd: RoadPath = r.road_by_id.get("M_" + ROAD_ID)
	if rd:
		r.add_flat_section(rd, maxf(rd.length - 60.0, 0.0), rd.length)
		# no guard rails into the yard's gate
		for side: int in [-1, 1]:
			rd.add_span("no_guard", maxf(rd.length - 25.0, 0.0), rd.length, side)


static func road(r: WorldRegion) -> RoadPath:
	return r.road_by_id.get("M_" + ROAD_ID)
