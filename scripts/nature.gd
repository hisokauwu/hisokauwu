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
func _build_trees() -> void:
	var meshes := []
	var aspects := []
	var transforms := []
	var colors := []
	for sp in TREES:
		var tex: Texture2D = Mat.user_texture(sp.tex)
		var aspect := float(tex.get_width()) / float(tex.get_height())
		aspects.append(aspect)
		meshes.append(_cross_mesh(aspect, 3, _foliage_material(tex, 1.0)))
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
	# Hileras irregulares a lo largo de la carretera (a distancia segura)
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
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(h, h * rng.randf_range(0.92, 1.08), h))
		transforms[sp].append(Transform3D(basis, Vector3(x, y - 0.2, z)))
		colors[sp].append(_leaf_tint(world.macro_at(x, z)))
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
