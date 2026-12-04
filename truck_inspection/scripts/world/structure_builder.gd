## Buildings, roadside furniture, signs and lights, built from PropMeshes parts and merged per
## cluster and material (a rest area or a hamlet becomes a handful of meshes / draw calls).
## Text on signs uses Label3D (the default font; no image files). Collision boxes of buildings,
## canopies and pumps are on layer 2 (the truck body collides, the wheel rays ignore them).
class_name StructureBuilder
extends RefCounted

const CLUSTER_RANGE := 1600.0
const LABEL_RANGE := 260.0

var mats: WorldMaterials
var style: CountryStyle
var root: Node3D
var night_lights: Array[Light3D] = []
var exclusion: Array[Vector3] = [] ## (x, z, radius): no vegetation here
var stats := {"buildings": 0, "signs": 0, "lamps": 0, "labels": 0, "lights": 0}

var _batches := {} ## cluster -> {Material: MeshData}
var _ranges := {} ## cluster -> visibility range end
var _bodies := {} ## cluster -> StaticBody3D


func _init(p_mats: WorldMaterials, p_style: CountryStyle, p_root: Node3D) -> void:
	mats = p_mats
	style = p_style
	root = p_root


func batch(cluster: String, mat: Material) -> MeshData:
	if cluster not in _batches:
		_batches[cluster] = {}
	var b: Dictionary = _batches[cluster]
	if mat not in b:
		var md := MeshData.new()
		md.use_colors = true
		b[mat] = md
	return b[mat]


func set_range(cluster: String, r: float) -> void:
	_ranges[cluster] = r


func add_part(cluster: String, mat: Material, md: MeshData, xf: Transform3D) -> void:
	batch(cluster, mat).append(md, xf)


func body(cluster: String) -> StaticBody3D:
	if cluster not in _bodies:
		var b := StaticBody3D.new()
		b.name = cluster + "_col"
		b.collision_layer = 2
		b.collision_mask = 0
		_bodies[cluster] = b
	return _bodies[cluster]


func add_box_collider(cluster: String, size: Vector3, xf: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.transform = xf
	body(cluster).add_child(cs)


func exclude(p: Vector3, radius: float) -> void:
	exclusion.append(Vector3(p.x, p.z, radius))


func flush() -> void:
	for cluster in _batches:
		var node := Node3D.new()
		node.name = cluster
		root.add_child(node)
		var b: Dictionary = _batches[cluster]
		for mat in b:
			var md: MeshData = b[mat]
			if md.is_empty():
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = md.to_mesh(mat)
			mi.visibility_range_end = float(_ranges.get(cluster, CLUSTER_RANGE))
			node.add_child(mi)
	for cluster in _bodies:
		root.add_child(_bodies[cluster])
	_batches.clear()
	_bodies.clear()


static func yaw_xf(pos: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), pos)


## Yaw that turns +Z towards the horizontal direction f.
static func yaw_of(f: Vector3) -> float:
	return atan2(f.x, f.z)


# ------------------------------------------------------------------ buildings

## House / small building with a gable roof. size = (width x, depth z, wall height).
func house(cluster: String, pos: Vector3, yaw: float, size: Vector3, roof_h: float, wall_col: Color, roof_col: Color) -> void:
	var xf := yaw_xf(pos, yaw)
	var wall := mats.wall(wall_col, Vector2(1.2, 1.3), Vector2(3.0, 3.3), 0.9)
	var walls := PropMeshes.box(Vector3(size.x, size.z, size.y), Vector3(0, size.z * 0.5, 0), Color(1, 1, 1), false)
	add_part(cluster, wall, walls, xf)
	add_part(cluster, wall, PropMeshes.gable_ends(size.x, size.y, roof_h, Vector3(0, size.z, 0)), xf)
	add_part(cluster, mats.roof(roof_col), PropMeshes.gable_roof(size.x, size.y, roof_h, 0.5, Vector3(0, size.z, 0)), xf)
	add_part(cluster, mats.concrete, PropMeshes.box(Vector3(size.x + 0.3, 1.0, size.y + 0.3), Vector3(0, -0.45, 0)), xf)
	# door on the front (+Z) face
	add_part(cluster, mats.painted, PropMeshes.box(Vector3(1.0, 2.1, 0.08), Vector3(size.x * 0.25, 1.05, size.y * 0.5 + 0.03), Color(0.32, 0.22, 0.15)), xf)
	add_box_collider(cluster, Vector3(size.x, size.z + roof_h, size.y), xf * Transform3D(Basis(), Vector3(0, (size.z + roof_h) * 0.5, 0)))
	exclude(pos, maxf(size.x, size.y) * 0.75 + 3.0)
	stats["buildings"] += 1


## Flat-roofed building (shop, toilets): big windows, roof slab with a parapet.
func flat_building(cluster: String, pos: Vector3, yaw: float, size: Vector3, wall_col: Color, window := Vector2(2.4, 2.0), spacing := Vector2(3.0, 4.0), sill := 0.5) -> void:
	var xf := yaw_xf(pos, yaw)
	var wall := mats.wall(wall_col, window, spacing, sill)
	add_part(cluster, wall, PropMeshes.box(Vector3(size.x, size.z, size.y), Vector3(0, size.z * 0.5, 0), Color.WHITE, false), xf)
	add_part(cluster, mats.concrete, PropMeshes.box(Vector3(size.x + 0.8, 0.45, size.y + 0.8), Vector3(0, size.z + 0.2, 0)), xf)
	add_part(cluster, mats.concrete, PropMeshes.box(Vector3(size.x + 0.4, 0.8, size.y + 0.4), Vector3(0, -0.3, 0)), xf)
	add_box_collider(cluster, Vector3(size.x, size.z, size.y), xf * Transform3D(Basis(), Vector3(0, size.z * 0.5, 0)))
	exclude(pos, maxf(size.x, size.y) * 0.75 + 3.0)
	stats["buildings"] += 1


## Fuel station canopy: columns, a deep roof slab with a coloured fascia and light strips underneath.
func fuel_canopy(cluster: String, pos: Vector3, yaw: float, size: Vector2, height: float, fascia: Color) -> void:
	var xf := yaw_xf(pos, yaw)
	for ix: int in [-1, 1]:
		for iz: int in [-1, 0, 1]:
			var c := Vector3(ix * (size.x * 0.5 - 1.2), 0, iz * (size.y * 0.5 - 2.0))
			add_part(cluster, mats.concrete, PropMeshes.box(Vector3(0.6, height, 0.6), c + Vector3(0, height * 0.5, 0)), xf)
			add_box_collider(cluster, Vector3(0.7, height, 0.7), xf * Transform3D(Basis(), c + Vector3(0, height * 0.5, 0)))
	add_part(cluster, mats.painted, PropMeshes.box(Vector3(size.x, 1.1, size.y), Vector3(0, height + 0.55, 0), Color(0.92, 0.92, 0.9), true, true), xf)
	for side: float in [-1.0, 1.0]:
		add_part(cluster, mats.painted, PropMeshes.box(Vector3(size.x + 0.1, 0.5, 0.06), Vector3(0, height + 0.6, side * (size.y * 0.5 + 0.02)), fascia), xf)
		add_part(cluster, mats.painted, PropMeshes.box(Vector3(0.06, 0.5, size.y + 0.1), Vector3(side * (size.x * 0.5 + 0.02), height + 0.6, 0), fascia), xf)
	for k in 4:
		var z := -size.y * 0.5 + size.y * (k + 0.5) / 4.0
		add_part(cluster, mats.lamp_white, PropMeshes.box(Vector3(size.x * 0.7, 0.05, 0.4), Vector3(0, height - 0.02, z), Color.WHITE, false, true), xf)
	night_light(pos + Vector3(0, height - 0.5, 0), 14.0, Color(0.92, 0.96, 1.0), 2.0)
	exclude(pos, maxf(size.x, size.y) * 0.7 + 4.0)
	stats["buildings"] += 1


func pump_island(cluster: String, pos: Vector3, yaw: float, length: float) -> void:
	var xf := yaw_xf(pos, yaw)
	add_part(cluster, mats.concrete, PropMeshes.box(Vector3(1.4, 0.22, length), Vector3(0, 0.11, 0)), xf)
	for z: float in [-length * 0.25, length * 0.25]:
		add_part(cluster, mats.painted, PropMeshes.box(Vector3(0.8, 1.9, 0.6), Vector3(0, 1.17, z), Color(0.85, 0.85, 0.83)), xf)
		add_part(cluster, mats.painted, PropMeshes.box(Vector3(0.82, 0.35, 0.62), Vector3(0, 1.95, z), Color(0.1, 0.35, 0.65)), xf)
		add_part(cluster, mats.dark, PropMeshes.box(Vector3(0.84, 0.4, 0.3), Vector3(0, 1.35, z)), xf)
	add_box_collider(cluster, Vector3(1.4, 2.1, length), xf * Transform3D(Basis(), Vector3(0, 1.05, 0)))


func lamp_post(cluster: String, pos: Vector3, yaw: float, height := 9.0, arm := 1.6, light := false) -> void:
	var xf := yaw_xf(pos, yaw)
	add_part(cluster, mats.metal, PropMeshes.cylinder(0.12, height, 8, Color.WHITE, Vector3.ZERO, true, 0.07), xf)
	add_part(cluster, mats.metal, PropMeshes.box(Vector3(0.1, 0.1, arm), Vector3(0, height - 0.05, arm * 0.5)), xf)
	add_part(cluster, mats.dark, PropMeshes.box(Vector3(0.38, 0.14, 0.75), Vector3(0, height - 0.12, arm + 0.2)), xf)
	add_part(cluster, mats.lamp, PropMeshes.box(Vector3(0.3, 0.03, 0.6), Vector3(0, height - 0.2, arm + 0.2), Color.WHITE, false, true), xf)
	if light:
		night_light(xf * Vector3(0, height - 0.6, arm + 0.2), 22.0, Color(1.0, 0.85, 0.62), 1.6)
	add_box_collider(cluster, Vector3(0.24, 3.0, 0.24), xf * Transform3D(Basis(), Vector3(0, 1.5, 0)))
	stats["lamps"] += 1


func night_light(pos: Vector3, rng: float, col: Color, energy: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.omni_range = rng
	l.light_color = col
	l.light_energy = energy
	l.shadow_enabled = false
	l.visible = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 120.0
	l.distance_fade_length = 40.0
	root.add_child(l)
	night_lights.append(l)
	stats["lights"] += 1


func bench(cluster: String, pos: Vector3, yaw: float) -> void:
	var xf := yaw_xf(pos, yaw)
	add_part(cluster, mats.wood, PropMeshes.box(Vector3(1.8, 0.06, 0.45), Vector3(0, 0.45, 0)), xf)
	add_part(cluster, mats.wood, PropMeshes.box(Vector3(1.8, 0.4, 0.06), Vector3(0, 0.75, -0.22)), xf)
	for x: float in [-0.75, 0.75]:
		add_part(cluster, mats.metal, PropMeshes.box(Vector3(0.06, 0.45, 0.4), Vector3(x, 0.22, 0)), xf)


func picnic_table(cluster: String, pos: Vector3, yaw: float) -> void:
	var xf := yaw_xf(pos, yaw)
	add_part(cluster, mats.wood, PropMeshes.box(Vector3(2.0, 0.07, 0.9), Vector3(0, 0.76, 0)), xf)
	for z: float in [-0.7, 0.7]:
		add_part(cluster, mats.wood, PropMeshes.box(Vector3(2.0, 0.06, 0.3), Vector3(0, 0.45, z)), xf)
	for x: float in [-0.8, 0.8]:
		add_part(cluster, mats.wood, PropMeshes.box(Vector3(0.08, 0.75, 1.6), Vector3(x, 0.37, 0)), xf)
	exclude(pos, 2.0)


func trash_bin(cluster: String, pos: Vector3) -> void:
	add_part(cluster, mats.painted, PropMeshes.cylinder(0.28, 0.9, 8, Color(0.12, 0.35, 0.2)), Transform3D(Basis(), pos))


func water_tank(cluster: String, pos: Vector3) -> void:
	var xf := Transform3D(Basis(), pos)
	for a in 4:
		var d := Vector3(cos(a * PI * 0.5 + 0.78), 0, sin(a * PI * 0.5 + 0.78)) * 1.6
		add_part(cluster, mats.metal, PropMeshes.box(Vector3(0.15, 6.0, 0.15), d + Vector3(0, 3.0, 0)), xf)
	add_part(cluster, mats.metal, PropMeshes.cylinder(2.0, 3.2, 12, Color.WHITE, Vector3(0, 6.0, 0)), xf)
	exclude(pos, 4.0)


## Fence along a polyline (posts every 2.5 m, two rails), wood.
func fence(cluster: String, pts: PackedVector3Array) -> void:
	for k in pts.size() - 1:
		var a := pts[k]
		var b := pts[k + 1]
		var d := b - a
		var l := Vector2(d.x, d.z).length()
		var yaw := atan2(d.x, d.z)
		var steps := maxi(int(l / 2.5), 1)
		for q in steps:
			var p := a.lerp(b, float(q) / steps)
			add_part(cluster, mats.wood, PropMeshes.box(Vector3(0.1, 1.2, 0.1), Vector3(0, 0.6, 0)), yaw_xf(p, yaw))
		for hgt: float in [0.5, 1.0]:
			var mid := (a + b) * 0.5 + Vector3(0, hgt, 0)
			var pitch := atan2(d.y, l)
			var xf := Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch), mid)
			add_part(cluster, mats.wood, PropMeshes.box(Vector3(0.05, 0.1, d.length()), Vector3.ZERO), xf)


## Wooden utility pole with a cross-arm; returns the three wire attachment points.
func utility_pole(cluster: String, pos: Vector3, yaw: float) -> Array[Vector3]:
	var xf := yaw_xf(pos, yaw)
	add_part(cluster, mats.wood, PropMeshes.cylinder(0.14, 9.0, 6, Color.WHITE, Vector3.ZERO, true, 0.11), xf)
	add_part(cluster, mats.wood, PropMeshes.box(Vector3(2.0, 0.12, 0.12), Vector3(0, 8.4, 0)), xf)
	var out: Array[Vector3] = []
	for x: float in [-0.9, 0.0, 0.9]:
		var h := 8.55 if x != 0.0 else 8.95
		add_part(cluster, mats.dark, PropMeshes.cylinder(0.05, 0.15, 5, Color.WHITE, Vector3(x, 8.46 if x != 0.0 else 8.8, 0)), xf)
		out.append(xf * Vector3(x, h, 0))
	return out


## Sagging wire between two points (6 thin segments).
func wire(cluster: String, a: Vector3, b: Vector3, sag := 0.6) -> void:
	var n := 6
	var prev := a
	for k in range(1, n + 1):
		var t := float(k) / n
		var p := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		var d := p - prev
		var l := d.length()
		if l > 0.01:
			var z := d / l
			var x := Vector3.UP.cross(z).normalized()
			var y := z.cross(x)
			add_part(cluster, mats.dark, PropMeshes.box(Vector3(0.03, 0.03, l), Vector3.ZERO), Transform3D(Basis(x, y, z), (p + prev) * 0.5))
		prev = p


# ------------------------------------------------------------------ signs

func _post(cluster: String, pos: Vector3, height: float, radius := 0.045) -> void:
	add_part(cluster, mats.metal, PropMeshes.cylinder(radius, height, 6, Color.WHITE), Transform3D(Basis(), pos))


func label(text: String, xf: Transform3D, font_px: int, col: Color, width := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.transform = xf
	l.font_size = font_px
	l.pixel_size = 0.004
	l.modulate = col
	l.outline_size = 0
	l.double_sided = false
	l.shaded = true
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	l.visibility_range_end = LABEL_RANGE
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if width > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.width = width / l.pixel_size
	root.add_child(l)
	stats["labels"] += 1
	return l


## Round speed-limit sign: white disc, red ring, black number. face = direction the sign faces.
func speed_limit(pos: Vector3, face: Vector3, kmh: int, extra := "") -> void:
	var xf := yaw_xf(pos, yaw_of(face))
	var h := 2.2
	_post("signs", pos, h + 0.4)
	var c := Vector3(0, h + 0.4, 0.06)
	add_part("signs", mats.painted, PropMeshes.disc(0.4, 24, Color(0.95, 0.95, 0.95), c), xf)
	add_part("signs", mats.painted, PropMeshes.ring(0.32, 0.4, 24, style.regulatory_ring, c + Vector3(0, 0, 0.005)), xf)
	label(str(kmh), xf * Transform3D(Basis(), c + Vector3(0, 0.0, 0.012)), 110, Color(0.05, 0.05, 0.05))
	if extra != "":
		add_part("signs", mats.painted, PropMeshes.box(Vector3(0.8, 0.26, 0.03), c + Vector3(0, -0.6, -0.01), Color(0.95, 0.95, 0.95)), xf)
		label(extra, xf * Transform3D(Basis(), c + Vector3(0, -0.6, 0.012)), 34, Color(0.05, 0.05, 0.05))
	stats["signs"] += 1


func stop_sign(pos: Vector3, face: Vector3) -> void:
	var xf := yaw_xf(pos, yaw_of(face))
	var c := Vector3(0, 2.4, 0.06)
	_post("signs", pos, 2.4)
	add_part("signs", mats.painted, PropMeshes.disc(0.42, 8, Color(0.95, 0.95, 0.95), c), xf)
	add_part("signs", mats.painted, PropMeshes.disc(0.38, 8, Color(0.78, 0.06, 0.06), c + Vector3(0, 0, 0.006), false), xf)
	label(style.stop_word, xf * Transform3D(Basis(), c + Vector3(0, 0, 0.014)), 64, Color(0.97, 0.97, 0.97))
	stats["signs"] += 1


## Diamond warning sign with a curve arrow (right = curve to the right).
func curve_warning(pos: Vector3, face: Vector3, right: bool, advisory := 0) -> void:
	var xf := yaw_xf(pos, yaw_of(face))
	var c := Vector3(0, 2.5, 0.06)
	_post("signs", pos, 2.5)
	var d := 0.5
	add_part("signs", mats.painted, PropMeshes.plate([Vector2(0, -d), Vector2(d, 0), Vector2(0, d), Vector2(-d, 0)], style.warning_border, 0.0), xf * Transform3D(Basis(), c))
	var e := d - 0.05
	add_part("signs", mats.painted, PropMeshes.plate([Vector2(0, -e), Vector2(e, 0), Vector2(0, e), Vector2(-e, 0)], style.warning_sign, 0.004), xf * Transform3D(Basis(), c))
	# arrow: stem + bent head
	var s := 1.0 if right else -1.0
	var arrow := [Vector2(-0.04 * s - 0.08 * s, -0.25), Vector2(0.04 * s - 0.08 * s, -0.25), Vector2(0.04 * s - 0.08 * s, 0.02),
		Vector2(0.12 * s, 0.14), Vector2(0.06 * s, 0.2)]
	var stem := [Vector2(-0.12 * s, -0.25), Vector2(-0.04 * s, -0.25), Vector2(-0.04 * s, 0.03), Vector2(-0.12 * s, 0.03)]
	var bend := [Vector2(-0.12 * s, 0.03), Vector2(-0.04 * s, 0.03), Vector2(0.1 * s, 0.13), Vector2(0.04 * s, 0.18)]
	var head := [Vector2(0.0, 0.2), Vector2(0.2 * s, 0.22), Vector2(0.14 * s, 0.04)]
	for poly in [stem, bend, head]:
		add_part("signs", mats.painted, PropMeshes.plate(_ccw(poly), Color(0.05, 0.05, 0.05), 0.008), xf * Transform3D(Basis(), c))
	if advisory > 0:
		add_part("signs", mats.painted, PropMeshes.box(Vector3(0.5, 0.3, 0.03), c + Vector3(0, -0.72, -0.01), style.warning_sign), xf)
		label("%d km/h" % advisory, xf * Transform3D(Basis(), c + Vector3(0, -0.72, 0.012)), 40, Color(0.05, 0.05, 0.05))
	stats["signs"] += 1


static func _ccw(poly: Array) -> Array:
	var area := 0.0
	for k in poly.size():
		var a: Vector2 = poly[k]
		var b: Vector2 = poly[(k + 1) % poly.size()]
		area += a.x * b.y - b.x * a.y
	if area < 0.0:
		var r := poly.duplicate()
		r.reverse()
		return r
	return poly


## Chevron board for the outside of tight curves (points the way the road turns).
func chevron(pos: Vector3, face: Vector3, right: bool) -> void:
	var xf := yaw_xf(pos, yaw_of(face))
	var c := Vector3(0, 1.6, 0.05)
	_post("signs", pos, 1.6)
	add_part("signs", mats.painted, PropMeshes.box(Vector3(0.6, 0.75, 0.03), c, style.warning_sign), xf)
	var s := 1.0 if right else -1.0
	var ch := [Vector2(-0.18 * s, 0.3), Vector2(-0.02 * s, 0.3), Vector2(0.18 * s, 0.0), Vector2(-0.02 * s, -0.3), Vector2(-0.18 * s, -0.3), Vector2(0.02 * s, 0.0)]
	# split the chevron into two convex quads
	var q1 := [ch[0], ch[1], ch[2], ch[5]]
	var q2 := [ch[5], ch[2], ch[3], ch[4]]
	for q in [q1, q2]:
		add_part("signs", mats.painted, PropMeshes.plate(_ccw(q), Color(0.05, 0.05, 0.05), 0.018), xf * Transform3D(Basis(), c))
	stats["signs"] += 1


## Rectangular sign board with text lines (direction signs, services, place names).
func text_board(pos: Vector3, face: Vector3, size: Vector2, bg: Color, fg: Color, text: String, posts := 1, height := 2.0, font_px := 56) -> void:
	var xf := yaw_xf(pos, yaw_of(face))
	var c := Vector3(0, height + size.y * 0.5, 0.06)
	if posts == 1:
		_post("signs", pos, height + size.y, 0.05)
	else:
		for x: float in [-size.x * 0.35, size.x * 0.35]:
			_post("signs", xf * Vector3(x, 0, 0), height + size.y, 0.07)
	add_part("signs", mats.painted, PropMeshes.box(Vector3(size.x + 0.06, size.y + 0.06, 0.04), c, fg), xf)
	add_part("signs", mats.painted, PropMeshes.box(Vector3(size.x - 0.04, size.y - 0.04, 0.05), c + Vector3(0, 0, 0.003), bg), xf)
	var l := label(text, xf * Transform3D(Basis(), c + Vector3(0, 0, 0.032)), font_px, fg)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.line_spacing = 4.0
	stats["signs"] += 1


func km_marker(pos: Vector3, face: Vector3, km: int) -> void:
	var xf := yaw_xf(pos, yaw_of(face))
	add_part("signs", mats.painted, PropMeshes.box(Vector3(0.36, 0.9, 0.14), Vector3(0, 0.45, 0), Color(0.95, 0.95, 0.93)), xf)
	add_part("signs", mats.painted, PropMeshes.box(Vector3(0.37, 0.2, 0.15), Vector3(0, 0.8, 0), Color(0.08, 0.3, 0.6)), xf)
	label(str(km), xf * Transform3D(Basis(), Vector3(0, 0.5, 0.075)), 40, Color(0.05, 0.05, 0.05))
	stats["signs"] += 1
