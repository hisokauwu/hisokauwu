## The vegetation of one streamed sector, as data only (made on a worker thread by
## MasterVegetation.plan): per species, the instance transforms (MultiMesh buffer rows, 12 floats)
## sorted by 31.25 m cell, so the rings around the truck are cut out by copying whole cells; and
## the far pictures of the trees in four 1 km chunks (16 floats: transform + atlas rectangle).
class_name VegSector
extends RefCounted

const CELLS := 64 ## cells per sector side
const CELL_M := 31.25
const CHUNKS := 2 ## far chunks per sector side (1 km)

var sector := Vector2i.ZERO
var origin := Vector2.ZERO ## local position of the sector's corner
var xf := {} ## species id -> PackedFloat32Array (12 floats per instance, sorted by cell)
var start := {} ## species id -> PackedInt32Array (CELLS * CELLS + 1): first instance of each cell
var far := [] ## per chunk: PackedFloat32Array (16 floats per instance)
var far_count := PackedInt32Array()
var counts := {} ## species id -> number
var chunk_trees := PackedInt32Array() ## trees per far chunk (1 km)
var chunk_pines := PackedInt32Array() ## of them pines
var biomes := {} ## "pine" / "leafy" / "mixed" / "riparian" / "park" / "roadside" / "open" -> trees + bushes
var terrain: MasterTileTerrain ## for the grass near the truck (heights, cover, roads)
var mask := PackedByteArray() ## per terrain vertex: 1 = nothing grows (paved areas, airfield), 2 = no trees or bushes (junction sight lines)
## Tree density (graphics settings, 9 Dec 2026): every tree has a fixed rank in 0..1 from its
## position (rank()), and a density keeps the trees whose rank is below its fraction. Inside each
## cell (and each far chunk) the trees are sorted by rank, so a fraction is the first k of them:
## the same trees every time, wherever the truck is (the landscape does not change while
## driving). keep[id][f] / far_keep[f]: per cell / chunk, how many trees are below DENSITY_FRACS[f].
const DENSITY_FRACS := [0.3, 0.55, 0.6]
var keep := {} ## species id (trees only) -> Array (per fraction) of PackedInt32Array (per cell)
var far_keep := [] ## per fraction: PackedInt32Array (per far chunk)


## The tree's fixed rank (0..1) from its position: the same for its model, its lighter copy, its
## shadow and its far picture.
static func rank(x: float, z: float) -> float:
	var h := sin(x * 12.9898 + z * 78.233) * 43758.5453
	return h - floor(h)


## The forward-biased distance of a point (9 Dec 2026): the smaller of its distance to p (the
## truck) and, for each point a of the road ahead that is on (a.w), its distance to a plus a's cost
## (a.z). The same rule as veg_dist in materials/world/veg_dither.gdshaderinc. 1-Lipschitz: a cell
## whose centre has metric m holds only metrics within m ± its half diagonal.
static func metric(x: float, z: float, p: Vector2, ahead: PackedVector4Array) -> float:
	var d := Vector2(x - p.x, z - p.y).length()
	for a in ahead:
		if a.w > 0.5:
			d = minf(d, Vector2(x - a.x, z - a.y).length() + a.z)
	return d


static func frac_index(f: float) -> int:
	for i in DENSITY_FRACS.size():
		if is_equal_approx(f, DENSITY_FRACS[i]):
			return i
	return -1


func tree_count() -> int:
	var n := 0
	for id in counts:
		if VegLibrary.SPECIES[id]["kind"] in ["pine", "leafy"]:
			n += int(counts[id])
	return n


func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(clampi(floori((p.x - origin.x) / CELL_M), 0, CELLS - 1), clampi(floori((p.y - origin.y) / CELL_M), 0, CELLS - 1))


## Sorts the rows of each species by cell (counting sort) and fills `start`.
func finish(rows: Dictionary) -> void:
	for id in rows:
		var arr: Array = rows[id] # [cell index, Transform3D]
		var is_tree: bool = VegLibrary.SPECIES[id]["kind"] in ["pine", "leafy"]
		if is_tree:
			# by cell, then by rank (the counting sort below keeps this order inside a cell)
			for r in arr:
				var tr: Transform3D = r[1]
				r.append(rank(tr.origin.x, tr.origin.z))
			arr.sort_custom(func(a: Array, b: Array) -> bool: return a[2] < b[2])
		var cnt := PackedInt32Array()
		cnt.resize(CELLS * CELLS + 1)
		cnt.fill(0)
		for r in arr:
			cnt[int(r[0]) + 1] += 1
		for c in CELLS * CELLS:
			cnt[c + 1] += cnt[c]
		var st := cnt.duplicate()
		var buf := PackedFloat32Array()
		buf.resize(arr.size() * 12)
		var fill := cnt.duplicate()
		for r in arr:
			var q := fill[int(r[0])]
			fill[int(r[0])] += 1
			var t: Transform3D = r[1]
			var o := q * 12
			buf[o] = t.basis.x.x
			buf[o + 1] = t.basis.y.x
			buf[o + 2] = t.basis.z.x
			buf[o + 3] = t.origin.x
			buf[o + 4] = t.basis.x.y
			buf[o + 5] = t.basis.y.y
			buf[o + 6] = t.basis.z.y
			buf[o + 7] = t.origin.y
			buf[o + 8] = t.basis.x.z
			buf[o + 9] = t.basis.y.z
			buf[o + 10] = t.basis.z.z
			buf[o + 11] = t.origin.z
		xf[id] = buf
		start[id] = st
		counts[id] = arr.size()
		if is_tree:
			var per := []
			for f: float in DENSITY_FRACS:
				var kc := PackedInt32Array()
				kc.resize(CELLS * CELLS)
				kc.fill(0)
				for r in arr:
					if float(r[2]) < f:
						kc[int(r[0])] += 1
				per.append(kc)
			keep[id] = per


## Sorts each far chunk's pictures by rank and counts them per density fraction (worker thread).
func finish_far() -> void:
	far_keep.clear()
	for f in DENSITY_FRACS:
		var a := PackedInt32Array()
		a.resize(far.size())
		a.fill(0)
		far_keep.append(a)
	for c in far.size():
		var buf: PackedFloat32Array = far[c]
		var n := buf.size() / 16
		if n == 0:
			continue
		var order := []
		for i in n:
			# a roadside row's tree (MasterVegetation.roadside_rows, marked in the free basis entry
			# z.y) comes first: kept at every tree density, as the horizon keeps it
			order.append([-1.0 if buf[i * 16 + 6] > 0.5 else rank(buf[i * 16 + 3], buf[i * 16 + 11]), i])
		order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var out := PackedFloat32Array()
		out.resize(buf.size())
		for j in n:
			var i: int = order[j][1]
			for q in 16:
				out[j * 16 + q] = buf[i * 16 + q]
			for fi in DENSITY_FRACS.size():
				if float(order[j][0]) < DENSITY_FRACS[fi]:
					far_keep[fi][c] += 1
		far[c] = out


## The rows of species `id` between r_in and r_out (m) from p, appended to out: whole cells
## that lie inside the ring are copied at once, the cells on its edges instance by instance (the
## shaders then cut each instance exactly at the band, which moves with the truck). quad 0..3:
## only the cells whose centre lies in that quadrant around p (x >= p.x: +1, z >= p.y: +2), so
## each quadrant's MultiMesh has a small box and the renderer leaves out the ones behind the
## camera; -1: all. Read-only: safe on a worker thread.
## frac: tree density (1 = all; else one of DENSITY_FRACS: only the first trees of each cell by
## rank).
## ahead: the points on the road ahead (metric()): r_in / r_out are then forward-biased distances.
func gather(id: String, p: Vector2, r_in: float, r_out: float, out: PackedFloat32Array, quad := -1, frac := 1.0, ahead := PackedVector4Array()) -> void:
	if not xf.has(id):
		return
	var st: PackedInt32Array = start[id]
	var buf: PackedFloat32Array = xf[id]
	var kc := PackedInt32Array()
	if frac < 1.0 and keep.has(id):
		var fi := frac_index(frac)
		if fi >= 0:
			kc = keep[id][fi]
	# the box holding every point within r_out: round p and round each point ahead (less its cost)
	var bmin := p - Vector2(r_out, r_out)
	var bmax := p + Vector2(r_out, r_out)
	for a in ahead:
		if a.w > 0.5 and a.z < r_out:
			var r := r_out - a.z
			bmin = bmin.min(Vector2(a.x - r, a.y - r))
			bmax = bmax.max(Vector2(a.x + r, a.y + r))
	var lo := cell_of(bmin)
	var hi := cell_of(bmax)
	var biased := not ahead.is_empty()
	var diag := CELL_M * 0.7072
	var in2 := r_in * r_in
	var out2 := r_out * r_out
	for cz in range(lo.y, hi.y + 1):
		var row0 := cz * CELLS
		var zc := origin.y + (cz + 0.5) * CELL_M
		if quad >= 0 and ((quad & 2) != 0) != (zc >= p.y):
			continue
		var run_a := -1
		var run_b := -1
		for cx in range(lo.x, hi.x + 1):
			var c := row0 + cx
			var xc := origin.x + (cx + 0.5) * CELL_M
			if quad >= 0 and ((quad & 1) != 0) != (xc >= p.x):
				continue
			var d := metric(xc, zc, p, ahead) if biased else Vector2(xc, zc).distance_to(p)
			var c_end := st[c + 1] if kc.is_empty() else st[c] + kc[c]
			var whole := d + diag < r_out and d - diag >= r_in and c_end > st[c]
			if whole and not kc.is_empty():
				# a thinned cell: its first trees only (runs of whole cells do not join up)
				if run_a >= 0:
					out.append_array(buf.slice(run_a * 12, run_b * 12))
					run_a = -1
				out.append_array(buf.slice(st[c] * 12, c_end * 12))
				continue
			if whole:
				if run_a < 0:
					run_a = st[c]
				run_b = st[c + 1]
				continue
			if run_a >= 0:
				out.append_array(buf.slice(run_a * 12, run_b * 12))
				run_a = -1
			if d - diag >= r_out or d + diag < r_in:
				continue
			for k in range(st[c], c_end):
				var o := k * 12
				var d2: float
				if biased:
					d2 = metric(buf[o + 3], buf[o + 11], p, ahead)
					d2 *= d2
				else:
					var dx := buf[o + 3] - p.x
					var dz := buf[o + 11] - p.y
					d2 = dx * dx + dz * dz
				if d2 < out2 and d2 >= in2:
					out.append_array(buf.slice(o, o + 12))
		if run_a >= 0:
			out.append_array(buf.slice(run_a * 12, run_b * 12))
