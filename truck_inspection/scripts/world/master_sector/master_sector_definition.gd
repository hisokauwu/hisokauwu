## The Swiss Alpine Map in 3D: the whole 70 x 60 km map of the owner's picture. Every road comes
## from the road graph, every height from the MasterTerrainModel, every place and symbol from the
## picture (tools/alpine_map/build_alpine_map.py).
##
## Coordinates: the scene works in local metres = world metres − ORIGIN (the map's centre), so the
## physics stays within ± 35 km of the origin (float32 precision better than 4 mm). Use
## to_master() / to_local() to convert; the world coordinates themselves never change.
class_name MasterSectorDefinition
extends RegionDefinition

## the whole map (22 × 20 sectors of 2 km; the last row and column are partly outside the images)
const ZONE := Rect2(0.0, 0.0, MasterWorld.WIDTH_M, MasterWorld.LENGTH_M)
const ORIGIN := Vector2(MasterWorld.WIDTH_M * 0.5, MasterWorld.LENGTH_M * 0.5) ## world position of local (0, 0): the map's centre
const EDGE_INSET := 120.0 ## roads stop this far inside the map's edge
const RADII := {"highway": 450.0, "main": 220.0, "secondary": 120.0, "rural": 60.0, "dirt": 45.0}
const HAIRPIN_RADIUS := 30.0
const RANK := {"highway": 4, "main": 3, "secondary": 2, "rural": 1, "dirt": 0}

var world: MasterWorld
var model: MasterTerrainModel
## Per built road: {"road": RoadPath, "category", "segments": [{"id", "from_s", "to_s"}], "master_ids"}
var road_info: Array = []
## Layout record for the tests: nodes of the graph inside the zone and how each was built.
var node_report: Array = []
var places_in_zone: Array = []


func _init() -> void:
	id = "mapa_alpino"
	display_name = "Mapa alpino suizo"
	country = "generic_sa"
	size = maxf(ZONE.size.x, ZONE.size.y)
	grid = 8.0
	treeline = MasterTerrainModel.TREELINE
	snow_height = 2350.0
	start_hour = 11.0
	fog_density = 0.0001 # (10 Dec 2026, was 0.00012) mountains 10 km away keep 37 % of their contrast (30 % before)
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


## The Swiss map's cross-sections: wider than the base profiles (the owner asked for wider roads,
## 8 Dec 2026) and no concrete barrier in the highways' median (only its painted lines).
static func profile_for(category: String) -> RoadProfile:
	var p: RoadProfile
	match category:
		"highway":
			p = RoadProfile.highway()
			# same 21.8 m paved (wider made the cut slopes of the wide branches' starting curves
			# sweep over their paved edge), but wider lanes and narrower hard shoulders
			p.lane_width = 4.15
			p.shoulder = 2.0
			p.median_barrier = false
		"main":
			# the width goes into the lanes (the edge lines move out), not into the shoulders
			p = RoadProfile.main_road()
			p.lane_width = 5.2
			p.shoulder = 1.6 # 13.6 m paved (was 12.3, with 3.65 m lanes)
		"secondary":
			p = RoadProfile.secondary()
			p.lane_width = 5.0
			p.shoulder = 0.6 # 11.2 m paved (was 9.5)
		"dirt":
			# (19 Dec 2026) the owner's green roads: one dirt track 7 m wide, no markings, no posts
			p = RoadProfile.rural()
			p.name = "dirt"
			p.lane_width = 3.5
			p.shoulder = 0.0
			p.speed_limit = 40
			p.design_speed = 50.0
			p.delineator_spacing = 0.0
			p.guardrail_fill = 6.0
		_:
			p = RoadProfile.rural()
			p.lane_width = 4.4
			p.shoulder = 0.4 # 9.6 m paved (was 8.0)
	return p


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
	# 1. nodes where only road ends meet: the straightest pair of the same class becomes one road.
	# Where just two ends meet (a road continued by a link to another), they are joined even if
	# they are of different classes (the joined road takes the bigger class): two ends that stayed
	# apart left a gap of earth between them (the player's picture at N_END4). One join at a time,
	# with the incidences found again after each (a road can be joined at both of its ends).
	var joining := true
	while joining:
		joining = false
		inc = _incidences(chains)
		for k in inc:
			var list: Array = inc[k]
			if list.size() < 2 or list.any(func(e: Dictionary) -> bool: return e["at"] == "mid"):
				continue
			var best := []
			var best_score := -INF
			for a in list:
				for b in list:
					if a == b or a["chain"] == b["chain"]:
						continue
					var ca: Dictionary = chains[a["chain"]]
					var cb: Dictionary = chains[b["chain"]]
					if ca["category"] != cb["category"] and list.size() > 2:
						continue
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
			ca["pts"] = PackedVector2Array(joined)
			for nd in cb["nodes"]:
				ca["nodes"].append({"node": nd["node"], "d": float(nd["d"]) + La})
			for sg in cb["segs"]:
				ca["segs"].append({"id": sg["id"], "d0": float(sg["d0"]) + La, "d1": float(sg["d1"]) + La})
			ca["road"] = "%s+%s" % [ca["road"], cb["road"]]
			if RANK[cb["category"]] > RANK[ca["category"]]:
				ca["category"] = cb["category"]
			chains.remove_at(b["chain"])
			node_report.append({"node": k, "kind": "joined", "roads": ca["road"]})
			joining = true
			break
	chains = chains.filter(func(c: Dictionary) -> bool: return (c["pts"] as PackedVector2Array).size() >= 2)
	# (phase E) the truck workshop's access road, a branch of the A1 like the others
	WorkshopSite.inject(chains, world, model)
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
		# (as WorldRegion.add_road, but the 2 m rows are built only where they are needed before
		# the trimming: on the main roads the branches look up; each road is built once otherwise)
		var rp := RoadPath.new()
		rp.id = rid
		rp.display_name = _display(c)
		rp.profile = prof
		rp.set_alignment(c["pts"], _radii(c["pts"], c["category"]), false)
		var keys: Array[Vector2] = [Vector2(0.0, 0.0)]
		rp.set_profile(keys)
		r.roads.append(rp)
		r.road_by_id[rid] = rp
		paths.append(rp)
	var built := {}
	for b in branches:
		if not built.has(b["main"]):
			(paths[b["main"]] as RoadPath).build_rows()
			built[b["main"]] = true
	# a main road can itself be a branch elsewhere (trimmed and fitted again): the edges are found
	# again on the trimmed main roads until nothing moves (each pass trims from the chain's own line)
	var orig := {} # chain -> [pts, segs]
	for _pass in 6:
		if _trim_branches(r, chains, branches, paths, built, orig) == 0:
			break
	_finish_layout(r, chains, branches, paths, built)
	WorkshopSite.after_layout(r)


## Returns how many roads were trimmed (fitted again) in this pass.
func _trim_branches(r: WorldRegion, chains: Array, branches: Array, paths: Array, built: Dictionary, orig: Dictionary) -> int:
	var done := 0
	var trims := {} # chain -> {"start": [edge, away], "end": [...]}
	var is_main := {}
	for b in branches:
		is_main[b["main"]] = true
	for b in branches:
		var main_r: RoadPath = paths[b["main"]]
		var c: Dictionary = chains[b["chain"]]
		var pts0: PackedVector2Array = orig[b["chain"]][0] if orig.has(b["chain"]) else c["pts"]
		var node_p := _node_local(int(b["node"]))
		var sm := r.s_near(main_r, node_p)
		var fr := main_r.frame_at(sm)
		var right := -Vector2(fr.basis.x.x, fr.basis.x.z).normalized()
		# (22 Dec 2026) the side the branch leaves on: the first of its points at 30, 60, 100 and
		# 150 m that lies clearly (8 m) to one side of the main road, else the one at 150 m. Only the
		# 150 m point was read: the second picture's M10 leaves the A1 to the left and curves back,
		# its 150 m point 1.2 m to the right, so it was joined on the right and crossed the A1's lanes
		var side := 0
		for d: float in [30.0, 60.0, 100.0, 150.0]:
			var q := _at(pts0, d) if b["at_start"] else _at(pts0, _plen(pts0) - d)
			var off := (q - Vector2(fr.origin.x, fr.origin.z)).dot(right)
			if absf(off) > 8.0 or d == 150.0:
				side = 1 if off > 0.0 else -1
				break
		b["side"] = side
		b["s"] = sm
		var hw := main_r.profile.paved_half_width()
		var edge := r.edge_point(main_r, sm, side)
		var away := r.away_from(main_r, sm, side)
		# on a bend of the main road the offset point can lie off its edge: moved onto it
		# (on a tight bend, the inner offset can cross the centre line: placed again from the nearest
		# point of the centre line, near sm only: not on the other leg of a hairpin)
		for _it in 4:
			edge = _closest_near(main_r, edge, sm, 40.0) + away * hw
		# then exactly hw from the centre line along the true normal there (on a bend, an offset
		# along the junction's own direction ended up to 1.3 m inside the paving of a wider road)
		for _it in 4:
			var cc := _closest_near(main_r, edge, sm, 40.0)
			var dv := edge - cc
			if dv.length() < 0.01:
				break
			edge = cc + dv.normalized() * hw
		# the branch is cut back until it is clear of the main road (it can run beside it for a
		# while before it turns away)
		var need := hw + profile_for(c["category"]).paved_half_width() + 4.0
		var L0 := _plen(pts0)
		# (the last place within 250 m where it is still too near: a traced line can turn away and
		# come back)
		var cut := hw + 70.0 + (30.0 if profile_for(c["category"]).paved_half_width() >= 8.0 else 0.0)
		var d := 8.0
		while d < minf(250.0, L0 * 0.4):
			# (the main road's rows within d + 60 m of the node: a point d m along the branch cannot
			# be nearer to the main road anywhere else that matters; the 800 m window cost ~1 s a pass)
			if _dist_near(main_r, _at(pts0, d if b["at_start"] else L0 - d), sm, d + 60.0) < need:
				cut = maxf(cut, d + 8.0)
			d += 8.0
		if not trims.has(b["chain"]):
			trims[b["chain"]] = {}
		trims[b["chain"]]["start" if b["at_start"] else "end"] = [edge, away, cut]
	for ci in trims:
		var c: Dictionary = chains[ci]
		# (rounded: an edge that moves by a few centimetres is the same)
		var key := ""
		for e in ["start", "end"]:
			if trims[ci].has(e):
				var t: Array = trims[ci][e]
				key += "%s %s %s %.0f;" % [e, (t[0] as Vector2).snapped(Vector2(0.05, 0.05)), (t[1] as Vector2).snapped(Vector2(0.001, 0.001)), t[2]]
		if orig.has(ci) and orig[ci][2] == key:
			continue # its main roads did not move here: nothing to do again
		if orig.has(ci):
			orig[ci][2] = key
			c["pts"] = orig[ci][0]
			c["segs"] = (orig[ci][1] as Array).duplicate(true)
		else:
			orig[ci] = [c["pts"], (c["segs"] as Array).duplicate(true), key]
		var pts: PackedVector2Array = c["pts"]
		var L := _plen(pts)
		var a := 0.0
		var bnd := L
		var head := PackedVector2Array()
		var tail := PackedVector2Array()
		# the straight run out of the main road and the curve after it: longer and wider for a wide
		# branch (a highway's 12 m half width on a 25 m curve made its cut slope and verge sweep over
		# the inner paved edge)
		var bhw := profile_for(c["category"]).paved_half_width()
		var run := 40.0 if bhw < 8.0 else 70.0
		var turn_r := 25.0 if bhw < 8.0 else 60.0
		if trims[ci].has("start"):
			var t: Array = trims[ci]["start"]
			a = float(t[2])
			head = PackedVector2Array([t[0], t[0] + t[1] * run])
		if trims[ci].has("end"):
			var t: Array = trims[ci]["end"]
			bnd = L - float(t[2])
			tail = PackedVector2Array([t[0] + t[1] * run, t[0]])
		var mid := _sub(pts, a, bnd)
		var np := head
		np.append_array(mid)
		np.append_array(tail)
		var shift := a - (head[1].distance_to(mid[0]) + run if not head.is_empty() else 0.0)
		for sg in c["segs"]:
			sg["d0"] = maxf(float(sg["d0"]) - shift, 0.0)
			sg["d1"] = float(sg["d1"]) - shift
		c["pts"] = np
		var rp: RoadPath = paths[ci]
		var radii := _radii(np, c["category"])
		if not head.is_empty():
			radii[1] = turn_r
		if not tail.is_empty():
			radii[np.size() - 2] = turn_r
		rp.set_alignment(np, radii, false)
		# rows (2 m) only for a road that other branches look up (a main road); the others get
		# theirs once, after the last pass (_finish_layout): most roads were trimmed in several
		# passes and their rows were built again each time (about 9 s of the loading)
		if is_main.has(ci):
			rp.build_rows()
			built[ci] = true
		else:
			built.erase(ci)
		done += 1
	return done


## Closest point (x, z) of the centre line of road to p, near s (rows within `window` m of s).
static func _closest_near(road: RoadPath, p: Vector2, s: float, window: float) -> Vector2:
	var i0 := maxi(road.row_s.bsearch(s - window), 0)
	var i1 := mini(road.row_s.bsearch(s + window), road.rows() - 1)
	var best := INF
	var out := p
	for i in range(i0, i1):
		var a := Vector2(road.row_pos[i].x, road.row_pos[i].z)
		var ab := Vector2(road.row_pos[i + 1].x, road.row_pos[i + 1].z) - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var c := a + ab * t
		if p.distance_squared_to(c) < best:
			best = p.distance_squared_to(c)
			out = c
	return out


## Distance (x, z) from p to the centre line of road near s (its rows within `window` m of s).
static func _dist_near(road: RoadPath, p: Vector2, s: float, window := 800.0) -> float:
	var i0 := maxi(road.row_s.bsearch(s - window), 0)
	var i1 := mini(road.row_s.bsearch(s + window), road.rows() - 1)
	var best := INF
	for i in range(i0, i1):
		var a := Vector2(road.row_pos[i].x, road.row_pos[i].z)
		var ab := Vector2(road.row_pos[i + 1].x, road.row_pos[i + 1].z) - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		best = minf(best, p.distance_squared_to(a + ab * t))
	return sqrt(best)


func _finish_layout(r: WorldRegion, chains: Array, branches: Array, paths: Array, built: Dictionary) -> void:
	for ci in chains.size():
		if not built.has(ci):
			(paths[ci] as RoadPath).build_rows()
	for b in branches:
		var main_r: RoadPath = paths[b["main"]]
		var br: RoadPath = paths[b["chain"]]
		var sm := r.s_near(main_r, _node_local(int(b["node"])))
		r.add_junction(main_r, sm, b["side"], br, b["at_start"], 18.0 if main_r.profile.lanes_per_side > 1 else 16.0)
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


## Where road r passes over another road (the map's flyovers, the owner's yellow zones):
## Vector3(s along r, half length kept high, natural ground height there).
func overpass_crossings(r: RoadPath) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var segs := {}
	for info in road_info:
		if info["road"] == r:
			for sg in info["segments"]:
				segs[str(sg["id"])] = true
	for o in world.data.get("overpasses", []):
		if not segs.has(str(o["segment"])):
			continue
		var q := to_local(Vector2(float(o["x"]), float(o["z"])))
		var ns := r.nearest(Vector3(q.x, 0.0, q.y))
		if absf(ns.y) > 40.0 or ns.x < 30.0 or ns.x > r.length - 30.0:
			continue
		out.append(Vector3(ns.x, 22.0, natural_height(q.x, q.y)))
	return out


func _node_local(k: int) -> Vector2:
	var vp: Variant = WorkshopSite.vnode_point(k)
	if vp != null:
		return vp
	var n: Dictionary = world.data["nodes"][k]
	return Vector2(float(n["x"]), float(n["z"])) - ORIGIN


func _radii(pts: PackedVector2Array, cat: String) -> PackedFloat32Array:
	var r := PackedFloat32Array()
	r.resize(pts.size())
	r.fill(RADII[cat])
	# a hairpin (the road turns back by more than 100 degrees at one point: where a road that
	# ended at the map's edge is continued by a link back into the map) is a tight bend: with
	# the class's radius the curve was clamped to the long straights beside it and cut the
	# corner by hundreds of metres, away from where the link began
	for i in range(1, pts.size() - 1):
		var d_in := (pts[i] - pts[i - 1]).normalized()
		var d_out := (pts[i + 1] - pts[i]).normalized()
		if d_in.dot(d_out) < cos(deg_to_rad(100.0)):
			r[i] = minf(r[i], HAIRPIN_RADIUS)
	return r


func _display(c: Dictionary) -> String:
	if c.has("display"):
		return str(c["display"])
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
	# the truck workshops: the end of each access road, at the yard's gate
	for i in WorkshopSite.count():
		var wr := WorkshopSite.road(r, i)
		if wr:
			out.append({"name": _workshop_name(i), "road": wr, "s": maxf(wr.length - 25.0, 0.0)})
	return out


## "Truck workshop · <town>" (the town of the garage symbol; the GPS lists them by name).
func _workshop_name(i: int) -> String:
	var town := str(WorkshopSite.sites[i]["town"])
	var names := {"bergtal": "Bergtal", "rothenbach": "Rothenbach", "seeberg_w": "Seeberg Nord", "cz_centre": "Baustelle Mitte",
		"seeberg": "Seeberg", "alpingen": "Alpingen", "edelbach": "Edelbach", "matterfeld": "Matterfeld"}
	return "%s · %s" % [I18n.t(WorkshopSite.MAP_NAME), names.get(town, town.capitalize())]


func map_places(r: WorldRegion) -> Array:
	var out := []
	var kinds := {"city": "city", "village": "town", "pass": "viewpoint", "industrial": "industrial", "service": "fuel", "construction": "construction"}
	var i := 0
	for p in places_in_zone:
		out.append({"name": p["name"], "kind": kinds.get(str(p["kind"]), "town"), "pos": to_local(Vector2(float(p["x"]), float(p["z"]))), "destination": i})
		i += 1
	# the truck workshops (the same indices as in destinations())
	WorkshopBay.register_texts()
	for w in WorkshopSite.count():
		if WorkshopSite.road(r, w):
			out.append({"name": _workshop_name(w), "kind": "workshop", "pos": WorkshopSite.site_origin_local(w), "destination": i})
			i += 1
	# the picture's fuel stations (markers only, no GPS destination)
	for st in world.sites:
		if str(st["kind"]) == "fuel":
			out.append({"name": "Fuel", "kind": "fuel", "pos": to_local(Vector2(float(st["x"]), float(st["z"]))), "destination": -1})
	return out


## The truck starts on the A1 south of Edelbach, by its fuel station, towards Matterfeld, in the
## outer lane.
const SPAWN_MASTER := Vector2(51960.0, 32320.0)


func spawn(r: WorldRegion) -> Transform3D:
	var start := to_local(SPAWN_MASTER)
	var best: RoadPath = null
	var bd := INF
	for rd in r.roads:
		if str(rd.id).begins_with("M_A") and rd.profile.name == "highway":
			var fr := rd.frame_at(r.s_near(rd, start))
			var d := Vector2(fr.origin.x, fr.origin.z).distance_to(start)
			if d < bd:
				bd = d
				best = rd
	if best:
		var s := r.s_near(best, start)
		# on a straight, level stretch near there (the truck stands square on the road)
		var best_s := s
		var best_v := INF
		var q := maxf(s - 1500.0, 60.0)
		while q < minf(s + 1500.0, best.length - 60.0):
			var i := clampi(best.row_s.bsearch(q), 0, best.rows() - 1)
			var v := absf(best.row_curv[i]) * 2000.0 + absf(best.row_bank[i]) * 50.0 + absf(best.height_at(q + 20.0) - best.height_at(q - 20.0)) / 40.0 * 50.0 + absf(q - s) / 3000.0
			if v < best_v:
				best_v = v
				best_s = q
			q += 25.0
		s = best_s
		# facing the way with more of the road ahead
		var fwd := best.length - s >= s
		var lane := best.profile.lane_offset(best.profile.lanes_per_side - 1, 1 if fwd else -1)
		var xf := best.frame_at(clampf(s, 50.0, best.length - 50.0), lane)
		if not fwd:
			xf.basis = xf.basis.rotated(Vector3.UP, PI)
		xf.origin.y += 1.2
		return xf
	return Transform3D(Basis(), Vector3(0, natural_height(0, 0) + 3.0, 0))
