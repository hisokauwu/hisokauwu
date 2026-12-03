## Naturaleza con las texturas del usuario (textures/ y textures/vegetacion/):
## árboles y arbustos con planos cruzados, rocas 3D con colisión, peñascos en las laderas
## y paredes de roca junto a la carretera. Todo por instancias (MultiMesh) para que vaya bien en Android.
extends RefCounted

const Mat = preload("res://scripts/materials.gd")

# Especies de árbol: textura, altura mínima/máxima (m), tipo
const TREES := [
	{"tex": "vegetacion/tree_oak", "h": Vector2(10.0, 15.0)},
	{"tex": "vegetacion/tree_birch", "h": Vector2(11.0, 16.0)},
	{"tex": "vegetacion/tree_spruce", "h": Vector2(13.0, 21.0)},
	{"tex": "vegetacion/tree_pine", "h": Vector2(13.0, 19.0)},
	{"tex": "vegetacion/tree_shrub", "h": Vector2(4.0, 6.5)},
]
const OAK := 0
const BIRCH := 1
const SPRUCE := 2
const PINE := 3
const SHRUB := 4
const BUSHES := ["vegetacion/bush_tall", "vegetacion/bush_round", "vegetacion/bush_flowers_yellow",
	"vegetacion/bush_yellow", "vegetacion/bush_flowers_white"]
# Texturas de roca y cuánto musgo llevan
const ROCK_LOOKS := [["rock", 0.25], ["rock_warm", 0.45], ["rock_rust", 0.12], ["rock_moss", 0.85]]
const ROCK_SHAPES := 3

var world
var rng := RandomNumberGenerator.new()
var materials: Array = []        # materiales que reaccionan a la lluvia (parámetro "wetness")
var tree_count := 0
var bush_count := 0
var rock_count := 0


static func has_vegetation() -> bool:
	return Mat.user_texture("vegetacion/tree_oak") != null


static func has_rocks() -> bool:
	return Mat.user_texture("rock") != null


func build(p_world, seed: int = 4242) -> void:
	world = p_world
	rng.seed = seed
	if has_rocks():
		_build_rocks()
	if has_vegetation():
		_build_trees()
		_build_bushes()


func set_wetness(w: float) -> void:
	for m in materials:
		m.set_shader_parameter("wetness", w)


# ================================================================ Utilidades
func _clear_of_road(x: float, z: float, margin: float) -> bool:
	return not world.road.nearest(x, z, world.road.half_width + margin)


func _far_from_depots(x: float, z: float, r: float) -> bool:
	return not world._near_depot(Vector3(x, 0, z), r)


func _forest(x: float, z: float) -> float:
	return sin(x * 0.013 + 1.7) * cos(z * 0.011 - 0.4) + 0.35 * sin(x * 0.041) * sin(z * 0.037)


func _slope(x: float, z: float) -> float:
	var dx: float = world.terrain_height(x + 3.0, z) - world.terrain_height(x - 3.0, z)
	var dz: float = world.terrain_height(x, z + 3.0) - world.terrain_height(x, z - 3.0)
	return Vector2(dx, dz).length() / 6.0


## Varios planos verticales cruzados con la foto (alto 1 m; se escala por instancia).
func _cross_mesh(aspect: float, planes: int, mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in planes:
		var ang := PI * k / planes
		var half := Vector3(cos(ang), 0.0, sin(ang)) * aspect * 0.5
		var n := Vector3(-sin(ang), 0.0, cos(ang))
		var a := -half
		var b := half
		var c := half + Vector3.UP
		var d := -half + Vector3.UP
		for v in [[a, Vector2(0, 1)], [c, Vector2(1, 0)], [b, Vector2(1, 1)], [a, Vector2(0, 1)], [d, Vector2(0, 0)], [c, Vector2(1, 0)]]:
			st.set_normal(n)
			st.set_color(Color.WHITE)
			st.set_uv(v[1])
			st.add_vertex(v[0])
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh


func _foliage_material(tex: Texture2D, sway: float) -> ShaderMaterial:
	var m := Mat.shader_material("res://shaders/foliage.gdshader")
	m.set_shader_parameter("albedo_tex", tex)
	m.set_shader_parameter("sway", sway)
	materials.append(m)
	return m


## Reparte instancias en sectores (el motor descarta los que no se ven) y aplica distancia máxima de dibujo.
func _instances(node_name: String, mesh: Mesh, transforms: Array, colors: Array, range_end: float, shadows: bool) -> void:
	var sectors := 8
	var buckets := []
	for s in sectors * 2:
		buckets.append([])
	for i in transforms.size():
		var o: Vector3 = transforms[i].origin
		var sector := int(floor((atan2(o.z, o.x) + PI) / TAU * sectors)) % sectors
		var ring := 0 if Vector2(o.x, o.z).length() < 400.0 else 1
		buckets[sector * 2 + ring].append(i)
	for bi in buckets.size():
		var ids: Array = buckets[bi]
		if ids.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = ids.size()
		for j in ids.size():
			mm.set_instance_transform(j, transforms[ids[j]])
			mm.set_instance_color(j, colors[ids[j]])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%d" % [node_name, bi]
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if range_end > 0.0:
			mmi.visibility_range_end = range_end
			mmi.visibility_range_end_margin = range_end * 0.1
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		world.add_child(mmi)


func _leaf_tint(dry: float) -> Color:
	var v := rng.randf_range(0.82, 1.08)
	var c := Color(v * rng.randf_range(0.93, 1.04), v, v * rng.randf_range(0.85, 1.0))
	return c.lerp(Color(1.08, 0.98, 0.7), dry * 0.35)


# ================================================================ Árboles
# Árboles 3D de verdad cerca de la cámara (tronco, ramas y copa redondeada hecha con racimos de hojas)
# y, a lo lejos, la foto del usuario en planos cruzados (muy ligera). El cambio es suave (tramado).
# Forma de cada especie (todo en unidades de la altura del árbol = 1):
#   trunk: altura del tronco visible, r: radio del tronco, c: centro de la copa, R: radios de la copa,
#   blobs: racimos grandes, br: radio de cada racimo, cards: hojas por racimo, cs: tamaño de cada tarjeta
const SHAPES := [
	{"leaf": "cluster_oak", "bark": "bark_oak", "trunk": 0.55, "r": 0.03, "c": Vector3(0, 0.6, 0), "R": Vector3(0.4, 0.32, 0.4), "blobs": 10, "br": Vector2(0.13, 0.2), "cards": 9, "cs": Vector2(0.2, 0.3)},
	{"leaf": "cluster_birch", "bark": "bark_birch", "trunk": 0.86, "r": 0.018, "c": Vector3(0, 0.62, 0), "R": Vector3(0.23, 0.36, 0.23), "blobs": 11, "br": Vector2(0.09, 0.14), "cards": 8, "cs": Vector2(0.15, 0.23)},
	{"conifer": true, "leaf": "cluster_spruce", "bark": "bark_pine", "r": 0.024, "tiers": 12, "base": 0.08, "radius": 0.3},
	{"leaf": "cluster_pine", "bark": "bark_pine", "trunk": 0.84, "r": 0.024, "c": Vector3(0, 0.79, 0), "R": Vector3(0.3, 0.17, 0.3), "blobs": 8, "br": Vector2(0.1, 0.16), "cards": 9, "cs": Vector2(0.2, 0.3)},
	{"leaf": "cluster_shrub", "bark": "bark_oak", "trunk": 0.35, "r": 0.04, "c": Vector3(0, 0.53, 0), "R": Vector3(0.44, 0.4, 0.44), "blobs": 8, "br": Vector2(0.15, 0.22), "cards": 9, "cs": Vector2(0.24, 0.34)},
]
const VARIANTS := 2
const CELL := 100.0              # tamaño de los trozos de árboles 3D (m)

var tree_lod_materials: Array = []   # materiales que cambian con la cámara (cam_pos) y la distancia
var lod_distance := 120.0


func has_3d_trees() -> bool:
	return Mat.user_texture("vegetacion/cluster_oak") != null


## Llamar cada frame con la posición de la cámara (decide qué árboles se ven en 3D).
func set_camera(pos: Vector3) -> void:
	for m in tree_lod_materials:
		m.set_shader_parameter("cam_pos", pos)


func set_wind(w: float) -> void:
	for m in materials:
		m.set_shader_parameter("wind", w)


func set_lod_distance(d: float) -> void:
	lod_distance = d
	for m in tree_lod_materials:
		if m.shader.resource_path.ends_with("foliage.gdshader"):
			m.set_shader_parameter("lod_start", d)
		else:
			m.set_shader_parameter("lod_dist", d)
	for mmi in tree_cells:
		mmi.visibility_range_end = d + CELL * 0.75 + 20.0


# ---------------------------------------------------------------- Geometría de los árboles 3D
## Triángulo con normales dadas; lo orienta para que su cara delantera mire hacia "outward".
func _tri(st: SurfaceTool, p: Array, n: Array, uv: Array, col: Color, outward: Vector3) -> void:
	var order := [0, 1, 2]
	if (p[1] - p[0]).cross(p[2] - p[0]).dot(outward) > 0.0:
		order = [0, 2, 1]
	for i in order:
		st.set_color(col)
		st.set_normal(n[i])
		st.set_uv(uv[i])
		st.add_vertex(p[i])


## Cilindro con forma cónica (tronco o rama) de a hasta b.
func _limb(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, sides: int, v_scale: float) -> void:
	var dir := (b - a).normalized()
	var u := dir.cross(Vector3.RIGHT if absf(dir.y) > 0.9 else Vector3.UP).normalized()
	var v := dir.cross(u)
	var length := a.distance_to(b)
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var d0 := u * cos(a0) + v * sin(a0)
		var d1 := u * cos(a1) + v * sin(a1)
		var p := [a + d0 * r0, a + d1 * r0, b + d1 * r1, b + d0 * r1]
		var uv := [Vector2(float(i) / sides, 0), Vector2(float(i + 1) / sides, 0), Vector2(float(i + 1) / sides, length * v_scale), Vector2(float(i) / sides, length * v_scale)]
		var out := (d0 + d1).normalized()
		_tri(st, [p[0], p[1], p[2]], [d0, d1, d1], [uv[0], uv[1], uv[2]], Color.WHITE, out)
		_tri(st, [p[0], p[2], p[3]], [d0, d1, d0], [uv[0], uv[2], uv[3]], Color.WHITE, out)


## Tarjeta de hojas: centro, dirección a la que mira, eje "u" y tamaño. Normales redondeadas hacia fuera de la copa.
func _card(st: SurfaceTool, c: Vector3, facing: Vector3, u_axis: Vector3, w: float, h: float, crown_c: Vector3, ao: float) -> void:
	var u := (u_axis - facing * u_axis.dot(facing)).normalized()
	var v := facing.cross(u)
	var p := [c - u * w * 0.5 - v * h * 0.5, c + u * w * 0.5 - v * h * 0.5, c + u * w * 0.5 + v * h * 0.5, c - u * w * 0.5 + v * h * 0.5]
	var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	var n := []
	for q in p:
		var radial: Vector3 = (q - crown_c).normalized()
		n.append((radial * 0.75 + facing * 0.25 + Vector3.UP * 0.15).normalized())
	var col := Color(ao, ao, ao)
	_tri(st, [p[0], p[1], p[2]], [n[0], n[1], n[2]], [uv[0], uv[1], uv[2]], col, facing)
	_tri(st, [p[0], p[2], p[3]], [n[0], n[2], n[3]], [uv[0], uv[2], uv[3]], col, facing)


func _rand_dir() -> Vector3:
	var z := rng.randf_range(-1.0, 1.0)
	var a := rng.randf() * TAU
	var r := sqrt(1.0 - z * z)
	return Vector3(r * cos(a), z, r * sin(a))


## Árbol de hoja ancha (roble, abedul, pino piñonero, arbolillo): copa redondeada e irregular.
func _broadleaf(shape: Dictionary, bark: SurfaceTool, leaves: SurfaceTool) -> void:
	var r0: float = shape.r
	var top: float = shape.trunk
	var cc: Vector3 = shape.c
	var R: Vector3 = shape.R
	# Copa irregular: el centro y los radios cambian un poco en cada variante
	cc += Vector3(rng.randf_range(-0.03, 0.03), rng.randf_range(-0.02, 0.02), rng.randf_range(-0.03, 0.03))
	R *= Vector3(rng.randf_range(0.9, 1.1), rng.randf_range(0.92, 1.08), rng.randf_range(0.9, 1.1))
	var lean := Vector3(rng.randf_range(-0.03, 0.03), 0, rng.randf_range(-0.03, 0.03))
	# Tronco con base ensanchada
	_limb(bark, Vector3.ZERO, Vector3(0, 0.08, 0) + lean * 0.1, r0 * 1.7, r0, 7, 3.0)
	_limb(bark, Vector3(0, 0.08, 0) + lean * 0.1, Vector3(0, top, 0) + lean, r0, r0 * 0.55, 7, 3.0)
	# Racimos grandes repartidos por la copa (más arriba y a los lados que abajo)
	var blobs := []
	for i in int(shape.blobs):
		var d := _rand_dir()
		d.y = d.y * 0.8 + 0.15
		var bc := cc + d.normalized() * R * rng.randf_range(0.35, 0.72)
		blobs.append([bc, rng.randf_range(shape.br.x, shape.br.y)])
		# Rama desde el tronco hacia el racimo
		var from := Vector3(0, rng.randf_range(top * 0.7, top), 0) + lean
		var to := from.lerp(bc, 0.8)
		_limb(bark, from, to, r0 * 0.5, r0 * 0.15, 5, 3.0)
	# Hojas: tarjetas sobre la superficie de cada racimo, mirando hacia fuera de la copa
	for b in blobs:
		var bc: Vector3 = b[0]
		var br: float = b[1]
		for k in int(shape.cards):
			var e := _rand_dir()
			if e.y < -0.7:
				e.y = -e.y * 0.5
			var pos := bc + e.normalized() * br * rng.randf_range(0.55, 1.0)
			var out := ((pos - cc).normalized() * 0.5 + e * 0.5).normalized()
			var facing := (out + _rand_dir() * 0.35).normalized()
			var sz := rng.randf_range(shape.cs.x, shape.cs.y)
			var rel := (pos - cc) / R
			var ao := clampf(0.5 + 0.5 * rel.length(), 0.5, 1.05) * lerpf(0.8, 1.05, clampf(rel.y * 0.5 + 0.5, 0.0, 1.0))
			_card(leaves, pos, facing, _rand_dir(), sz, sz, cc, ao)
	# Relleno interior para que la copa no se vea hueca
	for k in 8:
		var pos := cc + _rand_dir() * R * rng.randf_range(0.1, 0.4)
		var sz := rng.randf_range(shape.cs.x, shape.cs.y) * 1.2
		_card(leaves, pos, _rand_dir(), _rand_dir(), sz, sz, cc, 0.55)


## Conífera (abeto): tronco hasta la punta y pisos de ramas caídas, cada vez más cortas.
func _conifer(shape: Dictionary, bark: SurfaceTool, leaves: SurfaceTool) -> void:
	var r0: float = shape.r
	_limb(bark, Vector3.ZERO, Vector3(0, 0.06, 0), r0 * 1.6, r0, 7, 3.0)
	_limb(bark, Vector3(0, 0.06, 0), Vector3(0, 1.0, 0), r0, r0 * 0.1, 6, 3.0)
	var tiers: int = shape.tiers
	var base: float = shape.base
	var cc := Vector3(0, 0.45, 0)
	for t in tiers:
		var y := lerpf(base, 0.93, float(t) / float(tiers - 1)) + rng.randf_range(-0.015, 0.015)
		var k := (y - base) / (1.0 - base)
		var rad: float = shape.radius * pow(1.0 - k, 0.95) + 0.035
		var n := 6 if t < tiers - 3 else 4
		var off := rng.randf() * TAU
		for i in n:
			var a := off + TAU * i / n + rng.randf_range(-0.25, 0.25)
			var dir := Vector3(cos(a), 0, sin(a))
			var blen := rad * rng.randf_range(0.85, 1.1)
			var droop := blen * rng.randf_range(0.18, 0.3)
			var c := Vector3(0, y, 0) + dir * blen * 0.55 - Vector3(0, droop * 0.5, 0)
			var tilt := (Vector3.UP * 0.85 + dir * 0.35).normalized()
			var ao := lerpf(0.6, 1.05, k) * lerpf(0.85, 1.0, rng.randf())
			# Rama vista desde arriba y otra más inclinada (volumen desde cualquier ángulo)
			_card(leaves, c, tilt, dir, blen * 1.05, blen * 0.55, cc + Vector3(0, y - 0.45, 0) * 0.6, ao)
			_card(leaves, c + Vector3(0, 0.02, 0), (dir * 0.8 + Vector3.UP * 0.3).normalized(), dir.cross(Vector3.UP), blen * 0.55, blen * 0.6, cc + Vector3(0, y - 0.45, 0) * 0.6, ao * 0.92)
	# Punta
	_card(leaves, Vector3(0, 0.97, 0), Vector3(1, 0.2, 0).normalized(), Vector3.UP, 0.1, 0.1, Vector3(0, 0.9, 0), 1.0)
	_card(leaves, Vector3(0, 0.97, 0), Vector3(0, 0.2, 1).normalized(), Vector3.UP, 0.1, 0.1, Vector3(0, 0.9, 0), 1.0)


func _tree_mesh(shape: Dictionary, leaf_mat: Material, bark_mat: Material) -> ArrayMesh:
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	if shape.get("conifer", false):
		_conifer(shape, bark, leaves)
	else:
		_broadleaf(shape, bark, leaves)
	var mesh := bark.commit()
	mesh.surface_set_material(0, bark_mat)
	leaves.commit(mesh)
	mesh.surface_set_material(1, leaf_mat)
	return mesh


func _tree3d_materials(shape: Dictionary) -> Array:
	var lm := Mat.shader_material("res://shaders/tree_leaves.gdshader")
	lm.set_shader_parameter("albedo_tex", Mat.user_texture("vegetacion/" + shape.leaf))
	lm.set_shader_parameter("sway", 0.6 if shape.get("conifer", false) else 1.0)
	var bm := Mat.shader_material("res://shaders/tree_bark.gdshader")
	bm.set_shader_parameter("bark_tex", Mat.user_texture("vegetacion/" + shape.bark))
	for m in [lm, bm]:
		m.set_shader_parameter("lod_dist", lod_distance)
		materials.append(m)
		tree_lod_materials.append(m)
	return [lm, bm]


## Árboles 3D cercanos agrupados en celdas (el motor descarta las celdas lejanas por distancia).
func _cells(node_name: String, mesh: Mesh, transforms: Array, colors: Array) -> void:
	var cells := {}
	for i in transforms.size():
		var o: Vector3 = transforms[i].origin
		var key := Vector2i(int(floor(o.x / CELL)), int(floor(o.z / CELL)))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(i)
	for key in cells:
		var ids: Array = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = ids.size()
		for j in ids.size():
			mm.set_instance_transform(j, transforms[ids[j]])
			mm.set_instance_color(j, colors[ids[j]])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%d_%d" % [node_name, key.x, key.y]
		mmi.multimesh = mm
		mmi.position = Vector3.ZERO
		# La celda se deja de procesar cuando ningún árbol suyo puede estar dentro de la distancia 3D
		mmi.visibility_range_end = lod_distance + CELL * 0.75 + 20.0
		mmi.set_meta("cell_center", Vector3((key.x + 0.5) * CELL, 0, (key.y + 0.5) * CELL))
		world.add_child(mmi)
		tree_cells.append(mmi)


var tree_cells: Array = []


func _build_trees() -> void:
	var meshes := []
	var aspects := []
	var transforms := []
	var colors := []
	var use3d := has_3d_trees()
	var meshes3d := []            # [especie][variante]
	var tf3d := []                # [especie][variante] -> transforms
	var col3d := []
	for sp in TREES.size():
		var tex: Texture2D = Mat.user_texture(TREES[sp].tex)
		var aspect := float(tex.get_width()) / float(tex.get_height())
		aspects.append(aspect)
		var im := _foliage_material(tex, 1.0)
		if use3d:
			im.set_shader_parameter("lod_start", lod_distance)
			tree_lod_materials.append(im)
			var mats := _tree3d_materials(SHAPES[sp])
			var vs := []
			for v in VARIANTS:
				vs.append(_tree_mesh(SHAPES[sp], mats[0], mats[1]))
			meshes3d.append(vs)
			tf3d.append([[], []])
			col3d.append([[], []])
		meshes.append(_cross_mesh(aspect, 3, im))
		transforms.append([])
		colors.append([])
	var body := StaticBody3D.new()
	body.name = "ArbolesColision"
	world.add_child(body)

	var candidates := []    # [x, z, species]
	# Bosques y árboles sueltos por el campo
	var attempts := 0
	while candidates.size() < 2600 and attempts < 40000:
		attempts += 1
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 690.0
		var x := cos(a) * r
		var z := sin(a) * r
		var f := _forest(x, z)
		if f < 0.05 and rng.randf() > 0.08:
			continue
		candidates.append([x, z, _pick_species(x, z)])
	# Hileras irregulares a lo largo de la carretera (a distancia segura, sin tapar la visibilidad)
	var road = world.road
	for k in range(0, road.count, 7):
		for side: float in [-1.0, 1.0]:
			if rng.randf() > 0.4:
				continue
			var off: float = road.half_width + rng.randf_range(12.0, 30.0)
			var p: Vector3 = road.point(k) + road.right(k) * off * side
			candidates.append([p.x, p.z, _pick_species(p.x, p.z)])

	for cnd in candidates:
		var x: float = cnd[0]
		var z: float = cnd[1]
		var sp: int = cnd[2]
		var h := rng.randf_range(TREES[sp].h.x, TREES[sp].h.y)
		var crown: float = aspects[sp] * 0.5 * h * 0.8
		if not _clear_of_road(x, z, 4.0 + crown) or not _far_from_depots(x, z, 58.0 + crown):
			continue
		if _slope(x, z) > 0.75:
			continue
		var y: float = world.terrain_height(x, z)
		var yaw := rng.randf() * TAU
		var wide := rng.randf_range(0.88, 1.12)
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(h * wide, h * rng.randf_range(0.92, 1.08), h * wide))
		var tf := Transform3D(basis, Vector3(x, y - 0.2, z))
		var tint := _leaf_tint(world.macro_at(x, z))
		transforms[sp].append(tf)
		colors[sp].append(tint)
		if use3d:
			var v := rng.randi_range(0, VARIANTS - 1)
			tf3d[sp][v].append(tf)
			col3d[sp][v].append(tint)
		# Tronco con colisión
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.18 if sp == SHRUB else 0.22 + h * 0.012
		cyl.height = 5.0
		cs.shape = cyl
		cs.position = Vector3(x, y + 2.5, z)
		body.add_child(cs)
		tree_count += 1
	for sp in TREES.size():
		var range_end := 320.0 if sp == SHRUB else 0.0
		_instances("Arbol_%d" % sp, meshes[sp], transforms[sp], colors[sp], range_end, true)
		if use3d:
			for v in VARIANTS:
				_cells("Arbol3D_%d_%d" % [sp, v], meshes3d[sp][v], tf3d[sp][v], col3d[sp][v])


func _pick_species(x: float, z: float) -> int:
	if rng.randf() < 0.1:
		return SHRUB
	var y: float = world.terrain_height(x, z)
	var conifer := sin(x * 0.009 - 0.6) * cos(z * 0.012 + 1.1)
	if y > 24.0 or conifer > 0.2:
		return SPRUCE if rng.randf() < 0.55 else PINE
	return BIRCH if rng.randf() < 0.35 else OAK


# ================================================================ Arbustos
func _build_bushes() -> void:
	var meshes := []
	var aspects := []
	var transforms := []
	var colors := []
	for name in BUSHES:
		var tex: Texture2D = Mat.user_texture(name)
		var aspect := float(tex.get_width()) / float(tex.get_height())
		aspects.append(aspect)
		meshes.append(_cross_mesh(aspect, 2, _foliage_material(tex, 0.6)))
		transforms.append([])
		colors.append([])
	var road = world.road
	var spots := []
	# Junto a la carretera, detrás del arcén y sin tapar las señales ni los postes
	for k in range(0, road.count, 3):
		for side: float in [-1.0, 1.0]:
			if rng.randf() > 0.33:
				continue
			var off: float = road.half_width + (rng.randf_range(4.5, 8.0) if rng.randf() < 0.5 else rng.randf_range(14.0, 30.0))
			var p: Vector3 = road.point(k) + road.right(k) * off * side + road.tangent(k) * rng.randf_range(-1.0, 1.0)
			spots.append(p)
	# Bordes de los bosques y matorral suelto por los campos
	var attempts := 0
	while attempts < 9000:
		attempts += 1
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 680.0
		var x := cos(a) * r
		var z := sin(a) * r
		var f := _forest(x, z)
		if (f > -0.15 and f < 0.25) or rng.randf() < 0.08:
			spots.append(Vector3(x, 0, z))
			if spots.size() > 2400:
				break
	for p in spots:
		var kind := rng.randi_range(0, BUSHES.size() - 1)
		var h := rng.randf_range(0.9, 2.0) * (1.35 if kind == 0 else 1.0)
		var r: float = aspects[kind] * 0.5 * h
		if not _clear_of_road(p.x, p.z, 3.5 + r) or not _far_from_depots(p.x, p.z, 44.0):
			continue
		var y: float = world.terrain_height(p.x, p.z)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(h, h, h))
		transforms[kind].append(Transform3D(basis, Vector3(p.x, y - 0.12, p.z)))
		colors[kind].append(_leaf_tint(world.macro_at(p.x, p.z)))
		bush_count += 1
	for kind in BUSHES.size():
		_instances("Arbusto_%d" % kind, meshes[kind], transforms[kind], colors[kind], 240.0, false)


# ================================================================ Rocas
## Roca irregular: esfera deformada con ruido y con la base aplanada.
func _rock_shape(seed: int) -> Array:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 14
	sm.rings = 8
	var arr := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.frequency = 0.8
	noise.fractal_octaves = 3
	var stretch := Vector3(rng.randf_range(1.0, 1.5), rng.randf_range(0.6, 0.9), rng.randf_range(0.8, 1.2))
	for i in verts.size():
		var v := verts[i]
		var d := 1.0 + noise.get_noise_3dv(v * 1.3) * 0.5
		v = v.normalized() * d
		# Caras planas (aspecto de roca partida)
		v = (v * 3.0).round() / 3.0 * 0.35 + v * 0.65
		if v.y < -0.25:
			v.y = -0.25 + (v.y + 0.25) * 0.25
		verts[i] = v * stretch
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_TEX_UV] = arr[Mesh.ARRAY_TEX_UV]
	out[Mesh.ARRAY_INDEX] = arr[Mesh.ARRAY_INDEX]
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	var st := SurfaceTool.new()
	st.create_from(am, 0)
	st.generate_normals()
	st.generate_tangents()
	return [st.commit(), verts]


func _build_rocks() -> void:
	var shapes := []
	for i in ROCK_SHAPES:
		shapes.append(_rock_shape(900 + i * 17))
	var looks := []
	var moss: Texture2D = Mat.user_texture("rock_moss")
	var normal_tex: Texture2D = Mat.tex_or_noise("rock_normal", 28, 0.05, true)
	for look in ROCK_LOOKS:
		var t: Texture2D = Mat.user_texture(look[0])
		if t == null:
			t = Mat.user_texture("rock")
		var m := Mat.shader_material("res://shaders/rock.gdshader")
		m.set_shader_parameter("rock_tex", t)
		m.set_shader_parameter("moss_tex", moss if moss != null else t)
		m.set_shader_parameter("rock_normal", normal_tex)
		m.set_shader_parameter("moss_amount", look[1])
		materials.append(m)
		looks.append(m)
	# Lista de rocas: [forma, aspecto, transform, colisión]
	var rocks := []
	var road = world.road
	var hw: float = road.half_width

	# 1) Piedras sueltas y grupos junto a la carretera
	for g in 90:
		var k := rng.randi_range(0, road.count - 1)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var c: Vector3 = road.point(k) + road.right(k) * (hw + rng.randf_range(7.0, 24.0)) * side
		for n in rng.randi_range(1, 4):
			var s := rng.randf_range(0.5, 2.0)
			var p := c + Vector3(rng.randf_range(-4, 4), 0, rng.randf_range(-4, 4))
			_add_rock(rocks, p, s, 0.35, Vector3.ZERO, hw)

	# 2) Peñascos en las laderas empinadas y en las montañas del borde
	var tries := 0
	var big := 0
	while big < 240 and tries < 20000:
		tries += 1
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 740.0
		var x := cos(a) * r
		var z := sin(a) * r
		var sl := _slope(x, z)
		if sl < 0.32 and not (r > 610.0 and rng.randf() < 0.4):
			continue
		var s := rng.randf_range(2.5, 7.5) * (1.3 if r > 610.0 else 1.0)
		if _add_rock(rocks, Vector3(x, 0, z), s, 0.45, Vector3.ZERO, hw):
			big += 1

	# 3) Paredes de roca donde la carretera atraviesa un desmonte (terreno alto al lado)
	for k in range(0, road.count, 4):
		for side: float in [-1.0, 1.0]:
			var probe: Vector3 = road.point(k) + road.right(k) * (hw + 16.0) * side
			var rise: float = world.terrain_height(probe.x, probe.z) - road.ys[road.index(k)]
			if rise < 3.0:
				continue
			var s := clampf(rise * 0.55, 2.0, 6.0)
			var p: Vector3 = road.point(k) + road.right(k) * (hw + 9.0 + s * 0.5) * side
			_add_rock(rocks, p, s, 0.3, Vector3(1.6, 1.2, 1.0), hw, road.heading(k), true)

	# Instancias y colisiones
	var body := StaticBody3D.new()
	body.name = "RocasColision"
	world.add_child(body)
	var groups := {}
	for rk in rocks:
		var key: int = rk[0] * 10 + rk[1]
		if not groups.has(key):
			groups[key] = [[], []]
		groups[key][0].append(rk[2])
		var v := rng.randf_range(0.82, 1.1)
		groups[key][1].append(Color(v, v * rng.randf_range(0.96, 1.02), v * rng.randf_range(0.92, 1.0)))
		if rk[3]:
			var t: Transform3D = rk[2]
			var pts := PackedVector3Array()
			var src: PackedVector3Array = shapes[rk[0]][1]
			for i in range(0, src.size(), 2):
				pts.append(t.basis * src[i])
			var cs := CollisionShape3D.new()
			var cvx := ConvexPolygonShape3D.new()
			cvx.points = pts
			cs.shape = cvx
			cs.position = t.origin
			body.add_child(cs)
	for key in groups:
		var shape_i: int = key / 10
		var look_i: int = key % 10
		var mesh: ArrayMesh = shapes[shape_i][0].duplicate()
		mesh.surface_set_material(0, looks[look_i])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		var ts: Array = groups[key][0]
		var cs2: Array = groups[key][1]
		mm.instance_count = ts.size()
		for i in ts.size():
			mm.set_instance_transform(i, ts[i])
			mm.set_instance_color(i, cs2[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Rocas_%d" % key
		mmi.multimesh = mm
		world.add_child(mmi)


## Coloca una roca si no invade la carretera ni un depósito. sink = parte enterrada (0..1).
func _add_rock(rocks: Array, p: Vector3, s: float, sink: float, stretch: Vector3, hw: float, heading := 0.0, aligned := false) -> bool:
	var reach := s * (1.6 if stretch != Vector3.ZERO else 1.3)
	if not _clear_of_road(p.x, p.z, 3.0 + reach) or not _far_from_depots(p.x, p.z, 40.0 + reach):
		return false
	var y: float = world.terrain_height(p.x, p.z)
	var yaw := heading if aligned else rng.randf() * TAU
	var sc := Vector3(s, s, s)
	if stretch != Vector3.ZERO:
		sc = Vector3(s * stretch.z, s * stretch.y, s * stretch.x)   # alargada a lo largo de la carretera (eje Z)
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3(1, 0, 0), rng.randf_range(-0.15, 0.15)) * Basis.from_scale(sc)
	var shape_i := rng.randi_range(0, ROCK_SHAPES - 1)
	var look_i := rng.randi_range(0, ROCK_LOOKS.size() - 1)
	# Más musgo en las rocas de las zonas húmedas del bosque
	if _forest(p.x, p.z) > 0.3 and rng.randf() < 0.5:
		look_i = 3
	rocks.append([shape_i, look_i, Transform3D(basis, Vector3(p.x, y - s * sink * 0.8, p.z)), s > 0.7])
	rock_count += 1
	return true
