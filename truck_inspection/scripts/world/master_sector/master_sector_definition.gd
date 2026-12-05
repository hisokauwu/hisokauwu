## The first 3D test zone of the master world (phases 4–5): Ciudad Central – Aeropuerto – Puerto
## Comercial, with the A4 tunnel and the dam of Represa del Norte. It is a window of the 120 × 110 km master world, not a new map:
## every road comes from the master road graph (same segments, same polylines), every height from
## the MasterTerrainModel, every place from the master data.
##
## Coordinates: the scene works in local metres = master metres − ORIGIN (the zone's centre), so
## the physics stays within ± 19 km of the origin (float32 precision better than 2 mm). Use
## to_master() / to_local() to convert; the master coordinates themselves never change.
class_name MasterSectorDefinition
extends RegionDefinition

## master metres: sectors 40..58 × 18..35 (19 × 18 = 342 sectors, 1 368 km²), with the reservoir's
## south shore and its dam (Represa del Norte) and the A4 tunnel
const ZONE := Rect2(80000.0, 36000.0, 38000.0, 36000.0)
const ORIGIN := Vector2(99000.0, 54000.0) ## master position of local (0, 0)
const EDGE_INSET := 300.0 ## roads stop this far inside the zone's edge
const RADII := {"highway": 450.0, "main": 220.0, "secondary": 120.0, "rural": 60.0}
const RANK := {"highway": 4, "main": 3, "secondary": 2, "rural": 1}

var world: MasterWorld
var model: MasterTerrainModel
## Per built road: {"road": RoadPath, "category", "segments": [{"id", "from_s", "to_s"}], "master_ids"}
var road_info: Array = []
var airport_road: RoadPath = null ## MasterAirport's access road (not in road_info: not a graph road)
## Layout record for the tests: nodes of the graph inside the zone and how each was built.
var node_report: Array = []
var places_in_zone: Array = []


func _init() -> void:
	id = "master_sector_ccap"
	display_name = "Mapa maestro – sector de prueba"
	country = "generic_sa"
	size = maxf(ZONE.size.x, ZONE.size.y)
	grid = 8.0
	treeline = 900.0
	snow_height = 760.0
	start_hour = 11.0
	fog_density = 0.00022
	world = MasterWorld.load_default()
	model = MasterTerrainModel.load_default(world)


static func to_master(local: Vector3) -> Vector2:
	return Vector2(local.x, local.z) + ORIGIN


static func to_local(master: Vector2) -> Vector2:
	return master - ORIGIN


func natural_height(x: float, z: float) -> float:
	return model.height(x + ORIGIN.x, z + ORIGIN.y)


func forest_density(x: float, z: float) -> float:
	return model.sample(x + ORIGIN.x, z + ORIGIN.y)["forest"]


func wetness(x: float, z: float) -> float:
	return model.sample(x + ORIGIN.x, z + ORIGIN.y)["wet"]


func field(x: float, z: float) -> float:
	return model.sample(x + ORIGIN.x, z + ORIGIN.y)["field"]


static func profile_for(category: String) -> RoadProfile:
	match category:
		"highway":
			return RoadProfile.highway()
		"main":
			return RoadProfile.main_road()
		"secondary":
			return RoadProfile.secondary()
	return RoadProfile.rural()


# ------------------------------------------------------------------ layout from the road graph

## Chains: one polyline per road of the graph (its segments joined), clipped to the zone.
## Each: {"road": id, "category", "pts": PackedVector2Array (local), "nodes": [{"node", "d"}],
## "segs": [{"id", "d0", "d1"}]} with d = distance along pts.
func _chains() -> Array:
	var inner := ZONE.grow(-EDGE_INSET)
	var by_road := {}
	var order := []
	for s in world.data["segments"]:
		var rid: String = s["road"]
		if not by_road.has(rid):
			by_road[rid] = []
			order.append(rid)
		by_road[rid].append(s)
	var out := []
	for rid in order:
		var pts := PackedVector2Array()
		var nodes := []
		var segs := []
		var acc := 0.0
		var cat := ""
		for s in by_road[rid]:
			cat = s["category"]
			var sp: Array = s["points"]
			var d0 := acc
			for k in sp.size():
				var p := Vector2(float(sp[k][0]), float(sp[k][1]))
				if pts.size() > 0:
					if k == 0:
						continue
					acc += pts[pts.size() - 1].distance_to(p)
				pts.append(p)
			if nodes.is_empty() or int(nodes[nodes.size() - 1]["node"]) != int(s["a"]):
				nodes.append({"node": int(s["a"]), "d": d0})
			nodes.append({"node": int(s["b"]), "d": acc})
			segs.append({"id": s["id"], "d0": d0, "d1": acc})
		# clip: runs of points inside the zone (cut exactly at the zone's inner edge)
		var runs := _clip(pts, inner)
		for run in runs:
			var rp: PackedVector2Array = run["pts"]
			var rd0: float = run["d0"]
			var rd1: float = run["d1"]
			var c := {"road": rid, "category": cat, "pts": PackedVector2Array(), "nodes": [], "segs": []}
			for p in rp:
				c["pts"].append(p - ORIGIN)
			for nd in nodes:
				if float(nd["d"]) >= rd0 - 1.0 and float(nd["d"]) <= rd1 + 1.0:
					c["nodes"].append({"node": nd["node"], "d": clampf(float(nd["d"]) - rd0, 0.0, rd1 - rd0)})
			for sg in segs:
				var a := maxf(float(sg["d0"]), rd0)
				var b := minf(float(sg["d1"]), rd1)
				if b - a > 1.0:
					c["segs"].append({"id": sg["id"], "d0": a - rd0, "d1": b - rd0})
			out.append(c)
	return out


## Pieces of a polyline inside rect: [{"pts", "d0", "d1"}] (d along the original polyline).
static func _clip(pts: PackedVector2Array, rect: Rect2) -> Array:
	var out := []
	var cur := PackedVector2Array()
	var d := 0.0
	var d0 := 0.0
	for k in pts.size():
		var p := pts[k]
		var inside := rect.has_point(p)
		if k > 0:
			var a := pts[k - 1]
			var seg := a.distance_to(p)
			var was_in := rect.has_point(a)
			if was_in != inside:
				# crossing point on the rect border (bisection)
				var lo := 0.0
				var hi := 1.0
				for _it in 30:
					var mid := (lo + hi) * 0.5
					if rect.has_point(a.lerp(p, mid)) == was_in:
						lo = mid
					else:
						hi = mid
				var t := (lo + hi) * 0.5
				var x := a.lerp(p, t)
				if was_in:
					cur.append(x)
					out.append({"pts": cur, "d0": d0, "d1": d + seg * t})
					cur = PackedVector2Array()
				else:
					cur = PackedVector2Array([x])
					d0 = d + seg * t
			d += seg
		if inside:
			if cur.is_empty():
				d0 = d
			cur.append(p)
	if cur.size() >= 2:
		out.append({"pts": cur, "d0": d0, "d1": d})
	return out.filter(func(r: Dictionary) -> bool: return (r["pts"] as PackedVector2Array).size() >= 2 and float(r["d1"]) - float(r["d0"]) > 200.0)


static func _plen(pts: PackedVector2Array) -> float:
	var l := 0.0
	for k in range(1, pts.size()):
		l += pts[k - 1].distance_to(pts[k])
	return l


## Point at distance d along pts.
static func _at(pts: PackedVector2Array, d: float) -> Vector2:
	var acc := 0.0
	for k in range(1, pts.size()):
		var l := pts[k - 1].distance_to(pts[k])
		if acc + l >= d:
			return pts[k - 1].lerp(pts[k], (d - acc) / maxf(l, 1e-6))
		acc += l
	return pts[pts.size() - 1]


## Part of pts from distance a to b.
static func _sub(pts: PackedVector2Array, a: float, b: float) -> PackedVector2Array:
	var out := PackedVector2Array([_at(pts, a)])
	var acc := 0.0
	for k in range(1, pts.size()):
		acc += pts[k - 1].distance_to(pts[k])
		if acc > a + 1.0 and acc < b - 1.0:
			out.append(pts[k])
	out.append(_at(pts, b))
	return out


static func _dir_at(pts: PackedVector2Array, d: float, toward_end: bool) -> Vector2:
	var p := _at(pts, d)
	var q := _at(pts, d + 120.0 if toward_end else d - 120.0)
	return (q - p).normalized()


func layout(r: WorldRegion) -> void:
	var chains := _chains()
	# incidences of the graph's nodes on the chains
	var inc := {}
	for ci in chains.size():
		var c: Dictionary = chains[ci]
		var L := _plen(c["pts"])
		for nd in c["nodes"]:
			var at := "mid"
			if float(nd["d"]) < 1.0:
				at = "start"
			elif float(nd["d"]) > L - 1.0:
				at = "end"
			var k: int = nd["node"]
			if not inc.has(k):
				inc[k] = []
			inc[k].append({"chain": ci, "at": at, "d": float(nd["d"])})
	# 1. nodes where only road ends meet: the straightest pair of the same class becomes one road
	var merged_into := {}
	for k in inc:
		var list: Array = inc[k]
		if list.size() < 2 or list.any(func(e: Dictionary) -> bool: return e["at"] == "mid"):
			continue
		var best := []
		var best_score := -INF
		for a in list:
			for b in list:
				if a == b or chains[a["chain"]]["category"] != chains[b["chain"]]["category"]:
					continue
				var ca: Dictionary = chains[a["chain"]]
				var cb: Dictionary = chains[b["chain"]]
				var da := _dir_at(ca["pts"], a["d"], a["at"] == "start")
				var db := _dir_at(cb["pts"], b["d"], b["at"] == "start")
				var score: float = -da.dot(db) + float(RANK[ca["category"]]) # straight on: the two point away from each other
				if score > best_score:
					best_score = score
					best = [a, b]
		if best.is_empty():
			continue
		var a: Dictionary = best[0]
		var b: Dictionary = best[1]
		if merged_into.has(a["chain"]) or merged_into.has(b["chain"]) or a["chain"] == b["chain"]:
			continue
		var ca: Dictionary = chains[a["chain"]]
		var cb: Dictionary = chains[b["chain"]]
		# orient: ca ends at the node, cb starts at it
		if a["at"] == "start":
			_reverse(ca)
		if b["at"] == "end":
			_reverse(cb)
		var La := _plen(ca["pts"])
		var joined: Array = ca["pts"].duplicate()
		for q in range(1, cb["pts"].size()):
			joined.append(cb["pts"][q])
		ca["pts"] = joined
		for nd in cb["nodes"]:
			ca["nodes"].append({"node": nd["node"], "d": float(nd["d"]) + La})
		for sg in cb["segs"]:
			ca["segs"].append({"id": sg["id"], "d0": float(sg["d0"]) + La, "d1": float(sg["d1"]) + La})
		ca["road"] = "%s+%s" % [ca["road"], cb["road"]]
		merged_into[b["chain"]] = a["chain"]
		cb["pts"] = PackedVector2Array()
		node_report.append({"node": k, "kind": "joined", "roads": ca["road"]})
	chains = chains.filter(func(c: Dictionary) -> bool: return (c["pts"] as PackedVector2Array).size() >= 2)
	# 2. junctions: the main road passes through; every other road meeting it ends at its edge.
	# A minor road that crosses it is split into two roads (a crossroads = two T-junctions). The
	# splits go one at a time, with the incidences found again after each (a road can be split at
	# several nodes).
	var splitting := true
	while splitting:
		splitting = false
		inc = _incidences(chains)
		for k in inc:
			var list: Array = inc[k]
			var mids := list.filter(func(e: Dictionary) -> bool: return e["at"] == "mid")
			if list.size() < 2 or mids.size() < 2:
				continue
			mids.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return RANK[chains[p["chain"]]["category"]] > RANK[chains[q["chain"]]["category"]])
			var e: Dictionary = mids[1]
			var c: Dictionary = chains[e["chain"]]
			var d: float = e["d"]
			var tail := {"road": str(c["road"]) + "/b", "category": c["category"], "pts": _sub(c["pts"], d, _plen(c["pts"])), "nodes": [], "segs": []}
			for nd in c["nodes"]:
				if float(nd["d"]) >= d - 1.0:
					tail["nodes"].append({"node": nd["node"], "d": maxf(float(nd["d"]) - d, 0.0)})
			for sg in c["segs"]:
				if float(sg["d1"]) > d + 1.0:
					tail["segs"].append({"id": sg["id"], "d0": maxf(float(sg["d0"]) - d, 0.0), "d1": float(sg["d1"]) - d})
			c["pts"] = _sub(c["pts"], 0.0, d)
			c["nodes"] = c["nodes"].filter(func(nd: Dictionary) -> bool: return float(nd["d"]) <= d + 1.0)
			c["segs"] = c["segs"].filter(func(sg: Dictionary) -> bool: return float(sg["d0"]) < d - 1.0)
			for sg in c["segs"]:
				sg["d1"] = minf(float(sg["d1"]), d)
			c["road"] = str(c["road"]) + "/a"
			chains.append(tail)
			node_report.append({"node": k, "kind": "crossing: %s split" % c["road"]})
			splitting = true
			break
	inc = _incidences(chains)
	var branches := [] # {"chain", "at_start", "node", "main"}
	for k in inc:
		var list: Array = inc[k]
		if list.size() < 2:
			continue
		var mids := list.filter(func(e: Dictionary) -> bool: return e["at"] == "mid")
		if mids.is_empty():
			node_report.append({"node": k, "kind": "road ends meet (not built as a junction)", "roads": list.map(func(e): return chains[e["chain"]]["road"])})
			continue
		var main: Dictionary = mids[0]
		var kinds := []
		for e in list:
			if e == main:
				continue
			branches.append({"chain": e["chain"], "at_start": e["at"] == "start", "node": k, "main": main["chain"]})
			kinds.append("T " + str(chains[e["chain"]]["road"]))
		node_report.append({"node": k, "kind": ", ".join(kinds), "main": chains[main["chain"]]["road"]})
	# 3. roads (provisional alignment), then the branches end on their main road's paved edge with a
	# short square approach, then the junctions
	var paths := []
	for ci in chains.size():
		var c: Dictionary = chains[ci]
		var prof := profile_for(c["category"])
		var rid := "M_%s" % str(c["road"]).replace("+", "_").replace("/", "_")
		var rp := r.add_road(rid, _display(c), prof, c["pts"], _radii(c["pts"], c["category"]), false)
		paths.append(rp)
	var trims := {} # chain -> {"start": [edge, away], "end": [...]}
	for b in branches:
		var main_r: RoadPath = paths[b["main"]]
		var c: Dictionary = chains[b["chain"]]
		var node_p := _node_local(int(b["node"]))
		var sm := r.s_near(main_r, node_p)
		var far := _at(c["pts"], 150.0) if b["at_start"] else _at(c["pts"], _plen(c["pts"]) - 150.0)
		var fr := main_r.frame_at(sm)
		var right := -Vector2(fr.basis.x.x, fr.basis.x.z).normalized()
		var side := 1 if (far - Vector2(fr.origin.x, fr.origin.z)).dot(right) > 0.0 else -1
		b["side"] = side
		b["s"] = sm
		var edge := r.edge_point(main_r, sm, side)
		var away := r.away_from(main_r, sm, side)
		if not trims.has(b["chain"]):
			trims[b["chain"]] = {}
		trims[b["chain"]]["start" if b["at_start"] else "end"] = [edge, away, main_r.profile.paved_half_width()]
	for ci in trims:
		var c: Dictionary = chains[ci]
		var pts: PackedVector2Array = c["pts"]
		var L := _plen(pts)
		var a := 0.0
		var bnd := L
		var head := PackedVector2Array()
		var tail := PackedVector2Array()
		if trims[ci].has("start"):
			var t: Array = trims[ci]["start"]
			a = float(t[2]) + 70.0
			head = PackedVector2Array([t[0], t[0] + t[1] * 40.0])
		if trims[ci].has("end"):
			var t: Array = trims[ci]["end"]
			bnd = L - float(t[2]) - 70.0
			tail = PackedVector2Array([t[0] + t[1] * 40.0, t[0]])
		var mid := _sub(pts, a, bnd)
		var np := head
		np.append_array(mid)
		np.append_array(tail)
		var shift := a - (head[1].distance_to(mid[0]) + 40.0 if not head.is_empty() else 0.0)
		for sg in c["segs"]:
			sg["d0"] = maxf(float(sg["d0"]) - shift, 0.0)
			sg["d1"] = float(sg["d1"]) - shift
		c["pts"] = np
		var rp: RoadPath = paths[ci]
		var radii := _radii(np, c["category"])
		if not head.is_empty():
			radii[1] = 25.0
		if not tail.is_empty():
			radii[np.size() - 2] = 25.0
		rp.set_alignment(np, radii, false)
		rp.build_rows()
	for b in branches:
		var main_r: RoadPath = paths[b["main"]]
		var br: RoadPath = paths[b["chain"]]
		var sm := r.s_near(main_r, _node_local(int(b["node"])))
		r.add_junction(main_r, sm, b["side"], br, b["at_start"], 18.0 if main_r.profile.median_barrier else 16.0)
	# tunnels drawn on the map
	for ci in chains.size():
		var c: Dictionary = chains[ci]
		for sg in c["segs"]:
			for s in world.data["segments"]:
				if s["id"] != sg["id"]:
					continue
				for t in s["tunnels"]:
					var spts := PackedVector2Array()
					for p in s["points"]:
						spts.append(Vector2(float(p[0]), float(p[1])) - ORIGIN)
					var p0 := _at(spts, float(t["from_m"]))
					var p1 := _at(spts, float(t["to_m"]))
					var rp: RoadPath = paths[ci]
					var s0 := r.s_near(rp, p0)
					var s1 := r.s_near(rp, p1)
					r.add_tunnel(rp, minf(s0, s1), minf(maxf(s0, s1), rp.length - 2.0))
	for ci in chains.size():
		var c: Dictionary = chains[ci]
		road_info.append({"road": paths[ci], "category": c["category"], "graph_road": c["road"], "segments": c["segs"]})
	for p in world.places:
		var q := Vector2(float(p["x"]), float(p["z"]))
		if ZONE.has_point(q):
			places_in_zone.append(p)
	# the airport's landside road (not a road of the graph): on from the end of S9 to the terminal
	airport_road = MasterAirport.add_access_road(self, r)


## Graph nodes on the chains: node -> [{"chain", "at": "start" | "mid" | "end", "d"}].
func _incidences(chains: Array) -> Dictionary:
	var inc := {}
	for ci in chains.size():
		var c: Dictionary = chains[ci]
		var L := _plen(c["pts"])
		for nd in c["nodes"]:
			var at := "mid"
			if float(nd["d"]) < 1.0:
				at = "start"
			elif float(nd["d"]) > L - 1.0:
				at = "end"
			var k: int = nd["node"]
			if not inc.has(k):
				inc[k] = []
			# a joined road lists its joining node twice (end of one part, start of the next)
			var dup := false
			for e in inc[k]:
				if e["chain"] == ci and absf(float(e["d"]) - float(nd["d"])) < 1.0:
					dup = true
			if not dup:
				inc[k].append({"chain": ci, "at": at, "d": float(nd["d"])})
	return inc


func _reverse(c: Dictionary) -> void:
	var L := _plen(c["pts"])
	var pts: PackedVector2Array = c["pts"]
	pts.reverse()
	c["pts"] = pts
	for nd in c["nodes"]:
		nd["d"] = L - float(nd["d"])
	for sg in c["segs"]:
		var d0 := L - float(sg["d1"])
		sg["d1"] = L - float(sg["d0"])
		sg["d0"] = d0


func _node_local(k: int) -> Vector2:
	var n: Dictionary = world.data["nodes"][k]
	return Vector2(float(n["x"]), float(n["z"])) - ORIGIN


func _radii(pts: PackedVector2Array, cat: String) -> PackedFloat32Array:
	var r := PackedFloat32Array()
	r.resize(pts.size())
	r.fill(RADII[cat])
	return r


func _display(c: Dictionary) -> String:
	var names := []
	for part in str(c["road"]).split("+"):
		var rid := part.split("/")[0]
		for rd in world.data["roads"]:
			if rd["id"] == rid:
				names.append("%s %s" % [rid, rd["name"]])
	return " / ".join(names)


# ------------------------------------------------------------------ places, spawn

func destinations(r: WorldRegion) -> Array:
	var out := []
	for p in places_in_zone:
		var q := to_local(Vector2(float(p["x"]), float(p["z"])))
		var best: RoadPath = null
		var bd := INF
		for rd in r.roads:
			var ns := rd.nearest(Vector3(q.x, 0, q.y))
			var fr := rd.frame_at(ns.x)
			var d := Vector2(fr.origin.x, fr.origin.z).distance_to(q)
			if d < bd:
				bd = d
				best = rd
		if best:
			out.append({"name": p["name"], "road": best, "s": r.s_near(best, q)})
	return out


func map_places(r: WorldRegion) -> Array:
	var out := []
	var kinds := {"city": "town", "port": "industrial", "airport": "industrial", "dam": "viewpoint"}
	var i := 0
	for p in places_in_zone:
		out.append({"name": p["name"], "kind": kinds.get(str(p["kind"]), "town"), "pos": to_local(Vector2(float(p["x"]), float(p["z"]))), "destination": i})
		i += 1
	return out


## The truck starts on the A3 at Ciudad Central, eastbound in the outer lane.
func spawn(r: WorldRegion) -> Transform3D:
	var cc := to_local(Vector2(89062.5, 53281.2))
	var best: RoadPath = null
	var bd := INF
	for rd in r.roads:
		if "A3" in str(rd.id):
			var fr := rd.frame_at(r.s_near(rd, cc))
			var d := Vector2(fr.origin.x, fr.origin.z).distance_to(cc)
			if d < bd:
				bd = d
				best = rd
	if best:
		var s := r.s_near(best, cc)
		var lane := best.profile.lane_offset(best.profile.lanes_per_side - 1, 1)
		var xf := best.frame_at(minf(s + 300.0, best.length - 50.0), lane)
		xf.origin.y += 1.2
		return xf
	return Transform3D(Basis(), Vector3(0, natural_height(0, 0) + 3.0, 0))
