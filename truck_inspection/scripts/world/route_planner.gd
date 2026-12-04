## Shortest route over a region's road network (for the minimap and the tests).
##
## Graph: a node wherever a road meets a junction or ends; edges run along the roads between
## consecutive nodes (both ways, except roundabouts: only +s, anticlockwise) and join the main
## road and the branch at each junction. A query puts temporary nodes at the start (the truck's
## nearest road; turning round costs extra) and the destination, and runs Dijkstra.
class_name RoutePlanner
extends RefCounted

const U_TURN_COST := 600.0 ## m: starting against the truck's heading

var region: WorldRegion
var _stations := {} ## road id -> PackedFloat32Array of s (sorted)
var _edges := {} ## node key -> Array of [node key, cost, road id, s_from, s_to]
var _samples := {} ## road id -> PackedVector3Array every SAMPLE m
var _sample_s := {} ## road id -> PackedFloat32Array (s of each sample)

const SAMPLE := 8.0


func _init(p_region: WorldRegion) -> void:
	region = p_region
	for r in region.roads:
		_stations[r.id] = []
		var pts := PackedVector3Array()
		var ss := PackedFloat32Array()
		var n := maxi(int(r.length / SAMPLE), 1)
		for q in n + 1:
			var sq := r.length * q / n
			pts.append(r.frame_at(minf(sq, r.length - 0.01) if r.closed else sq).origin)
			ss.append(sq)
		_samples[r.id] = pts
		_sample_s[r.id] = ss
	for j in region.junctions:
		var main: RoadPath = j["main"]
		var br: RoadPath = j["branch"]
		_stations[main.id].append(float(j["s"]))
		_stations[br.id].append(0.0 if j["at_start"] else br.length)
	for r in region.roads:
		var st: Array = _stations[r.id]
		if not r.closed:
			st.append(0.0)
			st.append(r.length)
		st.sort()
		var uniq := PackedFloat32Array()
		for s: float in st:
			if uniq.is_empty() or absf(s - uniq[uniq.size() - 1]) > 0.5:
				uniq.append(s)
		_stations[r.id] = uniq
	for r in region.roads:
		var st: PackedFloat32Array = _stations[r.id]
		var m := st.size()
		for k in m:
			var a := st[k]
			if k + 1 < m:
				_link(r, a, st[k + 1])
			elif r.closed and m > 1:
				_link(r, a, st[0] + r.length)
	for j in region.junctions:
		var main: RoadPath = j["main"]
		var br: RoadPath = j["branch"]
		var ka := key(main.id, float(j["s"]))
		var kb := key(br.id, 0.0 if j["at_start"] else br.length)
		_add_edge(ka, [kb, 15.0, "", 0.0, 0.0])
		_add_edge(kb, [ka, 15.0, "", 0.0, 0.0])


static func key(road_id: String, s: float) -> String:
	return "%s@%d" % [road_id, roundi(s)]


func _add_edge(from: String, e: Array) -> void:
	if from not in _edges:
		_edges[from] = []
	_edges[from].append(e)


## Edge(s) along r from a to b (b may exceed the length of a closed road).
func _link(r: RoadPath, a: float, b: float) -> void:
	var ka := key(r.id, a)
	var kb := key(r.id, fposmod(b, r.length) if r.closed else b)
	_add_edge(ka, [kb, b - a, r.id, a, b])
	if not _one_way(r):
		_add_edge(kb, [ka, b - a, r.id, b, a])


## Nearest road and s to a world point: [RoadPath, s] (to about 4 m, from the 8 m samples).
func locate(p: Vector3) -> Array:
	var best: RoadPath = null
	var best_s := 0.0
	var best_d := INF
	for r in region.roads:
		var pts: PackedVector3Array = _samples[r.id]
		var ss: PackedFloat32Array = _sample_s[r.id]
		for i in pts.size():
			var c := pts[i]
			var d := Vector2(c.x - p.x, c.z - p.z).length_squared() + (c.y - p.y) * (c.y - p.y) * 4.0
			if d < best_d:
				best_d = d
				best = r
				best_s = ss[i]
	return [best, best_s]


## Route from (road, s) heading `fwd` (+1 = towards +s) to (road, s). Returns
## {"ok", "length", "legs": [[road id, s_from, s_to]], "points": PackedVector2Array (x, z)}.
func route(r0: RoadPath, s0: float, fwd: int, r1: RoadPath, s1: float) -> Dictionary:
	var edges := _edges.duplicate()
	var start := "START"
	var goal := "GOAL"
	# start: to the neighbouring stations on its road (behind = U-turn)
	edges[start] = []
	for e in _neighbours(r0, s0):
		var ahead: bool = _one_way(r0) or (e[1] >= 0) == (fwd >= 0)
		var cost: float = absf(float(e[1])) + (0.0 if ahead else U_TURN_COST)
		edges[start].append([e[0], cost, r0.id, s0, s0 + float(e[1])])
	# goal: from the neighbouring stations on its road
	for e in _neighbours(r1, s1):
		var k: String = e[0]
		var arr: Array = (edges.get(k, []) as Array).duplicate()
		var from_s: float = s1 + float(e[1])
		arr.append([goal, absf(float(e[1])), r1.id, from_s, s1])
		edges[k] = arr
	# same road, directly (a closed road: either way round, or only +s on a roundabout)
	if r0 == r1:
		var cands: Array[float] = [s1 - s0]
		if r0.closed:
			var df := fposmod(s1 - s0, r0.length)
			cands = [df] if _one_way(r0) else [df, df - r0.length]
		for d in cands:
			var ahead := _one_way(r0) or (d >= 0) == (fwd >= 0)
			edges[start].append([goal, absf(d) + (0.0 if ahead else U_TURN_COST), r0.id, s0, s0 + d])
	# Dijkstra (the graph is small)
	var dist := {start: 0.0}
	var prev := {}
	var done := {}
	while true:
		var u := ""
		var best := INF
		for k: String in dist:
			if k not in done and float(dist[k]) < best:
				best = dist[k]
				u = k
		if u == "" or u == goal:
			break
		done[u] = true
		for e: Array in edges.get(u, []):
			var v: String = e[0]
			var nd: float = best + float(e[1])
			if nd < float(dist.get(v, INF)):
				dist[v] = nd
				prev[v] = [u, e]
	if goal not in dist:
		return {"ok": false, "length": 0.0, "legs": [], "points": PackedVector2Array()}
	var legs := []
	var k := goal
	while k != start:
		var pe: Array = prev[k]
		var e: Array = pe[1]
		if str(e[2]) != "":
			legs.push_front([e[2], e[3], e[4]])
		k = pe[0]
	var pts := PackedVector2Array()
	var total := 0.0
	for leg: Array in legs:
		var rd := region.road(str(leg[0]))
		var a: float = leg[1]
		var b: float = leg[2]
		total += absf(b - a)
		var n := maxi(int(absf(b - a) / 8.0), 1)
		for q in n + 1:
			var s := lerpf(a, b, float(q) / n)
			if rd.closed:
				s = fposmod(s, rd.length)
			var o := rd.frame_at(s).origin
			var p2 := Vector2(o.x, o.z)
			if pts.is_empty() or pts[pts.size() - 1].distance_to(p2) > 1.0:
				pts.append(p2)
	return {"ok": true, "length": total, "legs": legs, "points": pts}


## [station key, signed distance] of the stations either side of s on r.
func _neighbours(r: RoadPath, s: float) -> Array:
	var st: PackedFloat32Array = _stations[r.id]
	var out := []
	if st.is_empty():
		return out
	var m := st.size()
	var after := -1
	for k in m:
		if st[k] >= s:
			after = k
			break
	var one_way := _one_way(r)
	if r.closed:
		var ai := after if after >= 0 else 0
		var bi := (ai - 1 + m) % m
		var da := fposmod(st[ai] - s, r.length)
		var db := fposmod(s - st[bi], r.length)
		out.append([key(r.id, st[ai]), da])
		if not one_way:
			out.append([key(r.id, st[bi]), -db])
	else:
		if after >= 0:
			out.append([key(r.id, st[after]), st[after] - s])
		if after != 0:
			var bi := m - 1 if after < 0 else after - 1
			out.append([key(r.id, st[bi]), st[bi] - s])
	return out


## Roundabouts (level, closed, no automatic signs) are driven only towards +s (anticlockwise).
static func _one_way(r: RoadPath) -> bool:
	return r.closed and not is_nan(r.level) and not r.auto_signs
