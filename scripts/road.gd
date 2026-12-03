## Carretera cerrada: spline Catmull-Rom re-muestreada a distancia constante,
## con perfil de altura suavizado y una rejilla para búsquedas rápidas.
##
## Convención del proyecto: +Y arriba, los vehículos miran a +Z y su izquierda es +X.
## La "derecha" de una dirección (fx, fz) es (-fz, fx).
extends RefCounted

var half_width := 7.0
var count := 0
var spacing := 2.0
var length := 0.0
var xs := PackedFloat32Array()
var zs := PackedFloat32Array()
var ys := PackedFloat32Array()
var txs := PackedFloat32Array()
var tzs := PackedFloat32Array()

const CELL := 20.0
var _grid := {}

# Resultado de la última llamada a nearest()
var hit_found := false
var hit_index := 0
var hit_t := 0.0
var hit_distance := 0.0
var hit_y := 0.0
var hit_side := 0.0


func build(control_points: Array, p_half_width: float, target_spacing: float, height_func: Callable) -> void:
	half_width = p_half_width
	var n := control_points.size()
	var steps := 120
	var dx := PackedFloat32Array()
	var dz := PackedFloat32Array()
	dx.resize(n * steps)
	dz.resize(n * steps)
	for i in n:
		var p0: Vector2 = control_points[(i - 1 + n) % n]
		var p1: Vector2 = control_points[i]
		var p2: Vector2 = control_points[(i + 1) % n]
		var p3: Vector2 = control_points[(i + 2) % n]
		for s in steps:
			var t := float(s) / steps
			var p := _catmull(p0, p1, p2, p3, t)
			dx[i * steps + s] = p.x
			dz[i * steps + s] = p.y
	var dn := dx.size()
	var cum := PackedFloat32Array()
	cum.resize(dn + 1)
	cum[0] = 0.0
	for i in dn:
		var j := (i + 1) % dn
		cum[i + 1] = cum[i] + Vector2(dx[j] - dx[i], dz[j] - dz[i]).length()
	length = cum[dn]
	count = int(length / target_spacing)
	spacing = length / count

	xs.resize(count); zs.resize(count); ys.resize(count); txs.resize(count); tzs.resize(count)
	var seg := 0
	for k in count:
		var target := k * spacing
		while seg < dn - 1 and cum[seg + 1] < target:
			seg += 1
		var seg_len := cum[seg + 1] - cum[seg]
		var f := (target - cum[seg]) / seg_len if seg_len > 0.00001 else 0.0
		var j := (seg + 1) % dn
		xs[k] = lerpf(dx[seg], dx[j], f)
		zs[k] = lerpf(dz[seg], dz[j], f)

	for k in count:
		var a := index(k - 1)
		var b := index(k + 1)
		var tv := Vector2(xs[b] - xs[a], zs[b] - zs[a]).normalized()
		txs[k] = tv.x
		tzs[k] = tv.y

	# Altura: sigue al terreno, suavizada (media móvil circular, 3 pasadas)
	var h := PackedFloat32Array()
	h.resize(count)
	for k in count:
		h[k] = height_func.call(xs[k], zs[k])
	var radius := maxi(1, int(100.0 / spacing))
	for _pass in 3:
		var out := PackedFloat32Array()
		out.resize(count)
		var sum := 0.0
		for o in range(-radius, radius + 1):
			sum += h[index(o)]
		for k in count:
			out[k] = sum / (2 * radius + 1)
			sum += h[index(k + radius + 1)] - h[index(k - radius)]
		h = out
	ys = h

	_grid.clear()
	for k in count:
		var key := _key(_cell(xs[k]), _cell(zs[k]))
		if not _grid.has(key):
			_grid[key] = PackedInt32Array()
		var arr: PackedInt32Array = _grid[key]
		arr.append(k)
		_grid[key] = arr


func index(i: int) -> int:
	return ((i % count) + count) % count


func point(i: int) -> Vector3:
	i = index(i)
	return Vector3(xs[i], ys[i], zs[i])


func tangent(i: int) -> Vector3:
	i = index(i)
	return Vector3(txs[i], 0.0, tzs[i])


## Vector derecha (en el sentido de avance de la carretera)
func right(i: int) -> Vector3:
	i = index(i)
	return Vector3(-tzs[i], 0.0, txs[i])


func heading(i: int) -> float:
	i = index(i)
	return atan2(txs[i], tzs[i])


func _cell(v: float) -> int:
	return int(floor(v / CELL))


func _key(cx: int, cz: int) -> int:
	return (cx + 2000) * 4096 + (cz + 2000)


## Busca el punto de la carretera más cercano a (x, z). Rellena hit_*.
func nearest(x: float, z: float, max_dist: float) -> bool:
	hit_found = false
	hit_distance = INF
	var r := int(max_dist / CELL) + 1
	var cx := _cell(x)
	var cz := _cell(z)
	var best := -1
	var best_d2 := max_dist * max_dist
	for ix in range(cx - r, cx + r + 1):
		for iz in range(cz - r, cz + r + 1):
			var key := _key(ix, iz)
			if not _grid.has(key):
				continue
			for k in _grid[key]:
				var ddx := xs[k] - x
				var ddz := zs[k] - z
				var d2 := ddx * ddx + ddz * ddz
				if d2 < best_d2:
					best_d2 = d2
					best = k
	if best < 0:
		return false
	_project(index(best - 1), x, z)
	var d1 := hit_distance
	var i1 := hit_index
	var t1 := hit_t
	var y1 := hit_y
	var s1 := hit_side
	_project(best, x, z)
	if d1 < hit_distance:
		hit_distance = d1; hit_index = i1; hit_t = t1; hit_y = y1; hit_side = s1
	hit_found = hit_distance <= max_dist
	return hit_found


func _project(i: int, x: float, z: float) -> void:
	var j := index(i + 1)
	var ax := xs[i]
	var az := zs[i]
	var sx := xs[j] - ax
	var sz := zs[j] - az
	var l2 := sx * sx + sz * sz
	var t := 0.0
	if l2 > 0.000001:
		t = clampf(((x - ax) * sx + (z - az) * sz) / l2, 0.0, 1.0)
	var px := ax + sx * t
	var pz := az + sz * t
	var ex := x - px
	var ez := z - pz
	hit_distance = sqrt(ex * ex + ez * ez)
	hit_index = i
	hit_t = t
	hit_y = lerpf(ys[i], ys[j], t)
	hit_side = ex * (-sz) + ez * sx


## Distancia por carretera entre dos índices (la más corta en el circuito).
func road_distance(a: int, b: int) -> float:
	var d := absi(a - b)
	return mini(d, count - d) * spacing


## Punto interpolado en posición continua s (en muestras).
func sample(s: float) -> Dictionary:
	var sm := fposmod(s, float(count))
	var i := int(floor(sm))
	var j := index(i + 1)
	var f := sm - i
	return {
		"pos": Vector3(lerpf(xs[i], xs[j], f), lerpf(ys[i], ys[j], f), lerpf(zs[i], zs[j], f)),
		"tan": Vector3(lerpf(txs[i], txs[j], f), 0.0, lerpf(tzs[i], tzs[j], f)).normalized(),
	}


func _catmull(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
