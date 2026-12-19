## Road graph of the master world (map V2.0) and the GPS route search over it.
##
## Nodes are road ends, junctions and the access points of the places. Segments are the roads
## between two nodes, each with: id, road, category (highway / main / secondary / rural), length,
## speed limits (cars, trucks), lanes per direction, direction ("both"), connected nodes, bridges,
## tunnels and its polyline (master metres). Routes are A* searches (straight-line heuristic)
## over the segments, by distance or by travel time at the truck speed limits.
class_name MasterRoadGraph
extends RefCounted

const CATEGORIES := ["highway", "main", "secondary", "rural", "dirt"]

var node_pos: PackedVector2Array
var seg_id: PackedStringArray
var seg_road: PackedStringArray
var seg_cat: PackedStringArray
var seg_a: PackedInt32Array
var seg_b: PackedInt32Array
var seg_len: PackedFloat64Array ## m
var seg_speed: PackedFloat64Array ## km/h, cars
var seg_truck_speed: PackedFloat64Array ## km/h, trucks
var seg_lanes: PackedInt32Array ## per direction
var seg_dir: PackedStringArray
var seg_points: Array[PackedVector2Array] = []
var seg_bridges: Array = [] ## per segment: [[from_m, to_m], …]
var seg_tunnels: Array = [] ## per segment: [{from_m, to_m, name}, …]
var adj: Array = [] ## per node: Array of segment indices


static func from_data(d: Dictionary) -> MasterRoadGraph:
	var g := MasterRoadGraph.new()
	for n in d["nodes"]:
		g.node_pos.append(Vector2(float(n["x"]), float(n["z"])))
	g.adj.resize(g.node_pos.size())
	for i in g.adj.size():
		g.adj[i] = []
	for s in d["segments"]:
		var k := g.seg_id.size()
		g.seg_id.append(s["id"])
		g.seg_road.append(s["road"])
		g.seg_cat.append(s["category"])
		g.seg_a.append(int(s["a"]))
		g.seg_b.append(int(s["b"]))
		g.seg_len.append(float(s["length_m"]))
		g.seg_speed.append(float(s["speed_kmh"]))
		g.seg_truck_speed.append(float(s["truck_speed_kmh"]))
		g.seg_lanes.append(int(s["lanes_per_direction"]))
		g.seg_dir.append(s["direction"])
		var pts := PackedVector2Array()
		for p in s["points"]:
			pts.append(Vector2(float(p[0]), float(p[1])))
		g.seg_points.append(pts)
		g.seg_bridges.append(s["bridges_m"])
		g.seg_tunnels.append(s["tunnels"])
		g.adj[int(s["a"])].append(k)
		if s["direction"] == "both":
			g.adj[int(s["b"])].append(k)
	return g


func other_end(seg: int, node: int) -> int:
	return seg_b[seg] if seg_a[seg] == node else seg_a[seg]


## Length of a polyline (m).
static func polyline_length(pts: PackedVector2Array) -> float:
	var l := 0.0
	for i in range(1, pts.size()):
		l += pts[i - 1].distance_to(pts[i])
	return l


## Kilometres of road per category (and "total").
func km_by_category() -> Dictionary:
	var out := {"total": 0.0}
	for c in CATEGORIES:
		out[c] = 0.0
	for i in seg_id.size():
		out[seg_cat[i]] += seg_len[i] / 1000.0
		out["total"] += seg_len[i] / 1000.0
	return out


## Connected groups of nodes that have roads (largest first).
func components() -> Array:
	var seen := {}
	var out := []
	for start in node_pos.size():
		if seen.has(start) or adj[start].is_empty():
			continue
		var comp := [start]
		seen[start] = true
		var k := 0
		while k < comp.size():
			var u: int = comp[k]
			k += 1
			for s in adj[u]:
				var v := other_end(s, u)
				if not seen.has(v):
					seen[v] = true
					comp.append(v)
		out.append(comp)
	out.sort_custom(func(p: Array, q: Array) -> bool: return p.size() > q.size())
	return out


## Nearest node to a master position (by straight line).
func nearest_node(p: Vector2) -> int:
	var best := -1
	var bd := INF
	for i in node_pos.size():
		if adj[i].is_empty():
			continue
		var d := node_pos[i].distance_squared_to(p)
		if d < bd:
			bd = d
			best = i
	return best


## Cost of a segment: metres ("distance") or seconds at the truck speed limit ("time").
func seg_cost(s: int, mode: String) -> float:
	return seg_len[s] if mode == "distance" else seg_len[s] / (seg_truck_speed[s] / 3.6)


## Route from node to node. Returns {found, nodes, segments, length_m, time_s}. A* with the
## straight-line distance (or its time at the fastest truck limit) as the heuristic.
func route(from_node: int, to_node: int, mode := "time", use_heuristic := true) -> Dictionary:
	var res := {"found": false, "nodes": PackedInt32Array(), "segments": PackedInt32Array(), "length_m": 0.0, "time_s": 0.0}
	if from_node < 0 or to_node < 0:
		return res
	var vmax := 0.0
	for v in seg_truck_speed:
		vmax = maxf(vmax, v / 3.6)
	var target := node_pos[to_node]
	var g := {from_node: 0.0}
	var came := {} # node -> segment used to reach it
	var open := [[0.0, from_node]] # binary heap of [f, node]
	var closed := {}
	while not open.is_empty():
		var top: Array = _heap_pop(open)
		var u: int = top[1]
		if closed.has(u):
			continue
		closed[u] = true
		if u == to_node:
			break
		for s in adj[u]:
			var v := other_end(s, u)
			if closed.has(v):
				continue
			var ng: float = g[u] + seg_cost(s, mode)
			if not g.has(v) or ng < g[v]:
				g[v] = ng
				came[v] = s
				var h := 0.0
				if use_heuristic:
					h = node_pos[v].distance_to(target)
					if mode != "distance":
						h /= vmax
				_heap_push(open, [ng + h, v])
	if not closed.has(to_node):
		return res
	var nodes := PackedInt32Array([to_node])
	var segs := PackedInt32Array()
	var n := to_node
	while n != from_node:
		var s: int = came[n]
		segs.insert(0, s)
		n = other_end(s, n)
		nodes.insert(0, n)
	res.found = true
	res.nodes = nodes
	res.segments = segs
	for s in segs:
		res.length_m += seg_len[s]
		res.time_s += seg_len[s] / (seg_truck_speed[s] / 3.6)
	return res


## The route as one polyline (master metres), segments joined in travel order.
func route_polyline(r: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	var nodes: PackedInt32Array = r["nodes"]
	var segs: PackedInt32Array = r["segments"]
	for i in segs.size():
		var pts := seg_points[segs[i]]
		if seg_a[segs[i]] != nodes[i]:
			pts = pts.duplicate()
			pts.reverse()
		var start := 0 if out.is_empty() else 1
		for k in range(start, pts.size()):
			out.append(pts[k])
	return out


static func _heap_push(h: Array, item: Array) -> void:
	h.append(item)
	var i := h.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if h[p][0] <= h[i][0]:
			break
		var t = h[p]
		h[p] = h[i]
		h[i] = t
		i = p


static func _heap_pop(h: Array) -> Array:
	var top: Array = h[0]
	var last: Array = h.pop_back()
	if not h.is_empty():
		h[0] = last
		var i := 0
		while true:
			var l := 2 * i + 1
			var r := l + 1
			var m := i
			if l < h.size() and h[l][0] < h[m][0]:
				m = l
			if r < h.size() and h[r][0] < h[m][0]:
				m = r
			if m == i:
				break
			var t = h[m]
			h[m] = h[i]
			h[i] = t
			i = m
	return top
