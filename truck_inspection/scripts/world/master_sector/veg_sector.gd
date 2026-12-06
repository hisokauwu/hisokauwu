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


## The rows of species `id` between r_in and r_out (m) from p, appended to out: whole cells
## that lie inside the ring are copied at once, the cells on its edges instance by instance (the
## shaders then cut each instance exactly at the band, which moves with the truck). quad 0..3:
## only the cells whose centre lies in that quadrant around p (x >= p.x: +1, z >= p.y: +2), so
## each quadrant's MultiMesh has a small box and the renderer leaves out the ones behind the
## camera; -1: all. Read-only: safe on a worker thread.
func gather(id: String, p: Vector2, r_in: float, r_out: float, out: PackedFloat32Array, quad := -1) -> void:
	if not xf.has(id):
		return
	var st: PackedInt32Array = start[id]
	var buf: PackedFloat32Array = xf[id]
	var lo := cell_of(p - Vector2(r_out, r_out))
	var hi := cell_of(p + Vector2(r_out, r_out))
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
			var d := Vector2(xc, zc).distance_to(p)
			var whole := d + diag < r_out and d - diag >= r_in and st[c + 1] > st[c]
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
			for k in range(st[c], st[c + 1]):
				var o := k * 12
				var dx := buf[o + 3] - p.x
				var dz := buf[o + 11] - p.y
				var d2 := dx * dx + dz * dz
				if d2 < out2 and d2 >= in2:
					out.append_array(buf.slice(o, o + 12))
		if run_a >= 0:
			out.append_array(buf.slice(run_a * 12, run_b * 12))
