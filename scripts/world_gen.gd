## Genera el mundo: terreno, carretera, vegetación, depósitos y decorado.
## Todo es procedural y determinista (misma semilla = mismo mundo).
extends Node3D

const Road = preload("res://scripts/road.gd")
const Mat = preload("res://scripts/materials.gd")
const Nature = preload("res://scripts/nature.gd")

const MAP_RADIUS := 700.0
const HALF := 780.0
const STEP := 7.5
var N := 0                       # vértices por lado de la rejilla del terreno

var road: Road
var depots: Array = []           # Array[Dictionary]
var hgrid := PackedFloat32Array()   # altura del terreno (la que se dibuja y colisiona)
var fgrid := PackedFloat32Array()   # peso de zona aplanada (carretera/depósitos)

var terrain_material: ShaderMaterial
var road_material: ShaderMaterial
var grass_material: ShaderMaterial
var lamp_lights: Array = []      # OmniLight3D que se encienden de noche

var rng := RandomNumberGenerator.new()
var nature: Nature                 # árboles, arbustos y rocas con las texturas del usuario
var _macro := FastNoiseLite.new()

const DEPOT_NAMES := ["Puerto", "Aserradero", "Granja", "Fábrica", "Mina", "Ciudad"]
const DEPOT_COLORS := [Color("3e7cb1"), Color("8b5a2b"), Color("6ba34a"), Color("8f9499"), Color("7a6248"), Color("c9a227")]


func build(seed: int = 1977) -> void:
	rng.seed = seed
	var cps := [
		Vector2(0, -520), Vector2(250, -480), Vector2(470, -330), Vector2(540, -80), Vector2(430, 120),
		Vector2(520, 330), Vector2(380, 520), Vector2(120, 470), Vector2(-60, 300), Vector2(-250, 480),
		Vector2(-480, 420), Vector2(-540, 150), Vector2(-420, -60), Vector2(-520, -280), Vector2(-330, -470),
	]
	for i in cps.size():
		cps[i] *= 0.88
	road = Road.new()
	road.build(cps, 7.0, 2.0, base_height)
	_place_depots()
	_compute_terrain_grid()
	_build_terrain()
	_build_road()
	_build_guardrails_and_posts()
	_build_depots()
	_setup_macro()
	nature = Nature.new()
	nature.build(self)
	if not Nature.has_vegetation():
		_build_trees()            # árboles hechos con formas simples si no hay fotos de árboles
	_build_grass()
	_build_props()


# ------------------------------------------------------------------ Zonas secas
## El mismo ruido que usa el sombreador del terreno para las zonas de hierba seca (0..1).
func _setup_macro() -> void:
	_macro.seed = 5
	_macro.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_macro.frequency = 0.004
	_macro.fractal_type = FastNoiseLite.FRACTAL_FBM
	_macro.fractal_octaves = 5


## Cuánto de "hierba seca" hay en un punto (coincide aproximadamente con el terreno).
func macro_at(x: float, z: float) -> float:
	var px := fposmod(x * 0.0012, 1.0) * 512.0
	var pz := fposmod(z * 0.0012, 1.0) * 512.0
	var m := _macro.get_noise_2d(px, pz) * 0.5 + 0.5
	return smoothstep(0.56, 0.72, m)


# ------------------------------------------------------------------ Alturas
func base_height(x: float, z: float) -> float:
	var h := 14.0 * sin(x * 0.0062 + 0.5) * cos(z * 0.0071) \
		+ 6.0 * sin(x * 0.017 + 1.3) * sin(z * 0.015 + 0.7) \
		+ 2.0 * sin(x * 0.051) * cos(z * 0.047 + 2.0)
	var r := sqrt(x * x + z * z)
	if r > 590.0:
		# Montañas del borde: crestas y picos irregulares en vez de un cuenco liso
		var e := r - 590.0
		var ang := atan2(z, x)
		var ridge := 0.55 + 0.3 * sin(ang * 5.0 + 1.3) + 0.2 * sin(ang * 13.0 + 0.4) + 0.12 * sin(ang * 31.0)
		var rough := 6.0 * sin(x * 0.045 + z * 0.02) * cos(z * 0.05 - x * 0.015) + 3.0 * sin(x * 0.11) * sin(z * 0.13)
		h += e * e * 0.005 * ridge + rough * clampf(e / 60.0, 0.0, 1.0)
	return h


func _gi(i: int, j: int) -> int:
	return j * N + i


## Altura del terreno en (x, z), coherente con la malla y la colisión.
func terrain_height(x: float, z: float) -> float:
	var fx := (x + HALF) / STEP
	var fz := (z + HALF) / STEP
	var i := clampi(int(floor(fx)), 0, N - 2)
	var j := clampi(int(floor(fz)), 0, N - 2)
	var u := clampf(fx - i, 0.0, 1.0)
	var v := clampf(fz - j, 0.0, 1.0)
	var h00 := hgrid[_gi(i, j)]
	var h10 := hgrid[_gi(i + 1, j)]
	var h01 := hgrid[_gi(i, j + 1)]
	var h11 := hgrid[_gi(i + 1, j + 1)]
	# Mismos triángulos que la malla: diagonal (i,j)-(i+1,j+1)
	if u >= v:
		return h00 + (h10 - h00) * u + (h11 - h10) * v
	return h00 + (h11 - h01) * u + (h01 - h00) * v


## Altura del suelo transitable (carretera si se está encima, si no terreno).
func ground_height(x: float, z: float) -> float:
	var t := terrain_height(x, z)
	if road.nearest(x, z, road.half_width + 2.0):
		return maxf(t, road.hit_y + 0.04)
	return t


func is_on_road(x: float, z: float) -> bool:
	if road.nearest(x, z, road.half_width + 2.0) and road.hit_distance <= road.half_width + 0.8:
		return true
	for d in depots:
		if Vector2(d.pos.x - x, d.pos.z - z).length() < 21.0:
			return true
	return false


func _compute_terrain_grid() -> void:
	N = int(HALF * 2.0 / STEP) + 1
	var total := N * N
	hgrid.resize(total)
	fgrid.resize(total)
	var dist := PackedFloat32Array()
	dist.resize(total)
	var ry := PackedFloat32Array()
	ry.resize(total)
	for j in N:
		var z := -HALF + j * STEP
		for i in N:
			var x := -HALF + i * STEP
			var k := _gi(i, j)
			hgrid[k] = base_height(x, z)
			fgrid[k] = 0.0
			dist[k] = 1.0e9

	# Distancia a la carretera "estampando" cada muestra sobre la rejilla
	var reach := 46.0
	var cells := int(ceil(reach / STEP))
	for s in road.count:
		var px := road.xs[s]
		var pz := road.zs[s]
		var ci := int(round((px + HALF) / STEP))
		var cj := int(round((pz + HALF) / STEP))
		for j in range(maxi(0, cj - cells), mini(N, cj + cells + 1)):
			var z := -HALF + j * STEP
			for i in range(maxi(0, ci - cells), mini(N, ci + cells + 1)):
				var x := -HALF + i * STEP
				var d := sqrt((x - px) * (x - px) + (z - pz) * (z - pz))
				var k := j * N + i
				if d < dist[k]:
					dist[k] = d
					ry[k] = road.ys[s]

	# Explanadas de los depósitos y luego la carretera
	for d in depots:
		var ci := int(round((d.pos.x + HALF) / STEP))
		var cj := int(round((d.pos.z + HALF) / STEP))
		var c := int(ceil(66.0 / STEP))
		for j in range(maxi(0, cj - c), mini(N, cj + c + 1)):
			for i in range(maxi(0, ci - c), mini(N, ci + c + 1)):
				var x := -HALF + i * STEP
				var z := -HALF + j * STEP
				var dd := Vector2(x - d.pos.x, z - d.pos.z).length()
				if dd < 66.0:
					var w := smoothstep(40.0, 66.0, dd)
					var k := _gi(i, j)
					hgrid[k] = lerpf(d.pos.y, hgrid[k], w)
					fgrid[k] = maxf(fgrid[k], 1.0 - w)
	var hw := road.half_width
	for k in total:
		if dist[k] < reach:
			var w := smoothstep(hw + 5.0, hw + 32.0, dist[k])
			hgrid[k] = lerpf(ry[k], hgrid[k], w)
			fgrid[k] = maxf(fgrid[k], 1.0 - w)
		# Bajo la carretera el terreno queda algo hundido para no asomar
		hgrid[k] -= 0.35 * fgrid[k]


# ------------------------------------------------------------------ Terreno
func _build_terrain() -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	verts.resize(N * N); normals.resize(N * N); colors.resize(N * N); uvs.resize(N * N)
	for j in N:
		for i in N:
			var k := _gi(i, j)
			var x := -HALF + i * STEP
			var z := -HALF + j * STEP
			verts[k] = Vector3(x, hgrid[k], z)
			var hl := hgrid[_gi(maxi(i - 1, 0), j)]
			var hr := hgrid[_gi(mini(i + 1, N - 1), j)]
			var hd := hgrid[_gi(i, maxi(j - 1, 0))]
			var hu := hgrid[_gi(i, mini(j + 1, N - 1))]
			normals[k] = Vector3(hl - hr, 2.0 * STEP, hd - hu).normalized()
			colors[k] = Color(fgrid[k], randf(), 0.0)
			uvs[k] = Vector2(x, z) / 8.0
	var idx := PackedInt32Array()
	idx.resize((N - 1) * (N - 1) * 6)
	var p := 0
	for j in N - 1:
		for i in N - 1:
			var a := _gi(i, j)
			var b := _gi(i + 1, j)
			var c := _gi(i + 1, j + 1)
			var d := _gi(i, j + 1)
			# Sentido horario visto desde arriba = cara frontal en Godot
			idx[p] = a; idx[p + 1] = b; idx[p + 2] = c
			idx[p + 3] = a; idx[p + 4] = c; idx[p + 5] = d
			p += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	terrain_material = Mat.shader_material("res://shaders/terrain.gdshader")
	_set_tex(terrain_material, "grass_tex", "grass", 21, 0.08)
	_set_tex(terrain_material, "dirt_tex", "dirt", 22, 0.12)
	_set_tex(terrain_material, "rock_tex", "rock", 23, 0.05)
	_set_tex(terrain_material, "grass_dry_tex", "grass_dry", 25, 0.08)
	_set_tex(terrain_material, "grass_flowers_tex", "grass_flowers", 26, 0.08)
	_set_tex(terrain_material, "rock_moss_tex", "rock_moss", 27, 0.05)
	terrain_material.set_shader_parameter("macro_noise", Mat.noise_texture(5, 0.004, 512))
	terrain_material.set_shader_parameter("detail_normal", Mat.tex_or_noise("grass_normal", 24, 0.06, true))
	terrain_material.set_shader_parameter("rock_normal", Mat.tex_or_noise("rock_normal", 28, 0.05, true))
	mesh.surface_set_material(0, terrain_material)

	var mi := MeshInstance3D.new()
	mi.name = "Terreno"
	mi.mesh = mesh
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "TerrenoColision"
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)


## Usa la textura del usuario si existe (flag = 1) o ruido procedural (flag = 0).
func _set_tex(m: ShaderMaterial, param: String, tex_name: String, seed: int, freq: float) -> void:
	var t := Mat.user_texture(tex_name)
	if t != null:
		m.set_shader_parameter(param, t)
		m.set_shader_parameter(param + "_is_color", 1.0)
	else:
		m.set_shader_parameter(param, Mat.noise_texture(seed, freq))
		m.set_shader_parameter(param + "_is_color", 0.0)


# ------------------------------------------------------------------ Carretera
func _build_road() -> void:
	var hw := road.half_width
	var sh := 1.8
	var asphalt := SurfaceTool.new()
	asphalt.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gravel := SurfaceTool.new()
	gravel.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in road.count:
		var j := road.index(k + 1)
		var v0 := k * road.spacing
		var v1 := (k + 1) * road.spacing
		var p0 := road.point(k); var p1 := road.point(j)
		var r0 := road.right(k); var r1 := road.right(j)
		var lift := Vector3(0, 0.04, 0)
		var al0 := p0 - r0 * hw + lift; var ar0 := p0 + r0 * hw + lift
		var al1 := p1 - r1 * hw + lift; var ar1 := p1 + r1 * hw + lift
		_quad(asphalt, al0, ar0, ar1, al1, Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1))
		# Arcenes de grava que bajan hacia el terreno
		var down := Vector3(0, -0.3, 0)
		var ol0 := p0 - r0 * (hw + sh) + down; var ol1 := p1 - r1 * (hw + sh) + down
		var or0 := p0 + r0 * (hw + sh) + down; var or1 := p1 + r1 * (hw + sh) + down
		var gl0 := al0 - Vector3(0, 0.02, 0); var gl1 := al1 - Vector3(0, 0.02, 0)
		var gr0 := ar0 - Vector3(0, 0.02, 0); var gr1 := ar1 - Vector3(0, 0.02, 0)
		_quad(gravel, ol0, gl0, gl1, ol1, Vector2(0, v0 / 2), Vector2(1, v0 / 2), Vector2(1, v1 / 2), Vector2(0, v1 / 2))
		_quad(gravel, gr0, or0, or1, gr1, Vector2(0, v0 / 2), Vector2(1, v0 / 2), Vector2(1, v1 / 2), Vector2(0, v1 / 2))
	asphalt.generate_normals()
	asphalt.generate_tangents()
	gravel.generate_normals()
	var mesh := asphalt.commit()
	road_material = Mat.shader_material("res://shaders/road.gdshader")
	var at := Mat.user_texture("asphalt")
	road_material.set_shader_parameter("asphalt_tex", at if at != null else Mat.noise_texture(31, 0.35, 512, false, 3))
	road_material.set_shader_parameter("asphalt_is_color", 1.0 if at != null else 0.0)
	road_material.set_shader_parameter("noise_tex", Mat.noise_texture(32, 0.01, 512))
	road_material.set_shader_parameter("normal_tex", Mat.tex_or_noise("asphalt_normal", 33, 0.4, true))
	road_material.set_shader_parameter("road_width", hw * 2.0)
	mesh.surface_set_material(0, road_material)
	gravel.commit(mesh)
	var gm := StandardMaterial3D.new()
	var gt := Mat.user_texture("gravel")
	gm.albedo_texture = gt if gt != null else Mat.noise_texture(34, 0.5, 256, false, 3)
	gm.albedo_color = Color(1, 1, 1) if gt != null else Color(0.55, 0.5, 0.42)
	gm.roughness = 0.95
	mesh.surface_set_material(1, gm)

	var mi := MeshInstance3D.new()
	mi.name = "Carretera"
	mi.mesh = mesh
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "CarreteraColision"
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	# Godot considera frontales las caras en sentido horario: a, c, b
	st.set_uv(ua); st.add_vertex(a)
	st.set_uv(uc); st.add_vertex(c)
	st.set_uv(ub); st.add_vertex(b)
	st.set_uv(ua); st.add_vertex(a)
	st.set_uv(ud); st.add_vertex(d)
	st.set_uv(uc); st.add_vertex(c)


# ------------------------------------------------------- Guardarraíles y postes
func _build_guardrails_and_posts() -> void:
	var hw := road.half_width
	var rail := SurfaceTool.new()
	rail.begin(Mesh.PRIMITIVE_TRIANGLES)
	var posts := []
	var has_rail := false
	for side: float in [-1.0, 1.0]:
		for k in road.count:
			var j := road.index(k + 1)
			if not _needs_rail(k, side) or not _needs_rail(j, side):
				continue
			if _near_depot(road.point(k), 60.0):
				continue
			has_rail = true
			var off := hw + 1.3
			var a: Vector3 = road.point(k) + road.right(k) * off * side
			var b: Vector3 = road.point(j) + road.right(j) * off * side
			for band in [[0.55, 0.92]]:
				var y0: float = band[0]
				var y1: float = band[1]
				_quad(rail, a + Vector3(0, y0, 0), b + Vector3(0, y0, 0), b + Vector3(0, y1, 0), a + Vector3(0, y1, 0),
					Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
				_quad(rail, b + Vector3(0, y0, 0), a + Vector3(0, y0, 0), a + Vector3(0, y1, 0), b + Vector3(0, y1, 0),
					Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
			if k % 2 == 0:
				posts.append(Transform3D(Basis(), a + Vector3(0, 0.45, 0)))
	if has_rail:
		rail.generate_normals()
		var rmesh := rail.commit()
		rmesh.surface_set_material(0, Mat.pbr(Color(0.72, 0.74, 0.76), 0.35, 0.8))
		var rmi := MeshInstance3D.new()
		rmi.name = "Guardarrailes"
		rmi.mesh = rmesh
		add_child(rmi)
		var rb := StaticBody3D.new()
		var rcs := CollisionShape3D.new()
		var shape := rmesh.create_trimesh_shape()
		shape.backface_collision = true
		rcs.shape = shape
		rb.add_child(rcs)
		add_child(rb)
		var pm := BoxMesh.new()
		pm.size = Vector3(0.12, 0.95, 0.12)
		pm.material = Mat.pbr(Color(0.55, 0.56, 0.58), 0.5, 0.7)
		_multimesh("PostesGuardarrail", pm, posts)

	# Hitos de borde cada 50 m con reflectante
	var marks := []
	for k in range(0, road.count, 25):
		for side: float in [-1.0, 1.0]:
			if _near_depot(road.point(k), 40.0):
				continue
			var p: Vector3 = road.point(k) + road.right(k) * (hw + 1.0) * side
			marks.append(Transform3D(Basis(Vector3.UP, road.heading(k)), p + Vector3(0, 0.55, 0)))
	var hm := _combine([
		[_box_mesh(Vector3(0.12, 1.1, 0.12)), Transform3D(), Mat.pbr(Color(0.93, 0.93, 0.93), 0.6)],
		[_box_mesh(Vector3(0.13, 0.18, 0.13)), Transform3D(Basis(), Vector3(0, 0.35, 0)), Mat.pbr(Color(0.08, 0.08, 0.08), 0.6)],
		[_box_mesh(Vector3(0.06, 0.12, 0.135)), Transform3D(Basis(), Vector3(0, 0.36, 0)), Mat.emissive(Color(1.0, 0.55, 0.1), 0.6)],
	])
	_multimesh("Hitos", hm, marks)

	# Postes de la luz a un lado de la carretera
	var poles := []
	for k in range(10, road.count, 35):
		var p := road.point(k) + road.right(k) * (hw + 11.0)
		if _near_depot(p, 50.0):
			continue
		if road.nearest(p.x, p.z, hw + 8.0):
			continue
		poles.append(Transform3D(Basis(Vector3.UP, road.heading(k)), Vector3(p.x, terrain_height(p.x, p.z), p.z)))
	var pole := _combine([
		[_cyl_mesh(0.13, 0.17, 9.0), Transform3D(Basis(), Vector3(0, 4.5, 0)), Mat.pbr(Color(0.35, 0.26, 0.18), 0.9)],
		[_box_mesh(Vector3(2.4, 0.14, 0.14)), Transform3D(Basis(), Vector3(0, 8.4, 0)), Mat.pbr(Color(0.3, 0.22, 0.15), 0.9)],
		[_cyl_mesh(0.06, 0.06, 0.25), Transform3D(Basis(), Vector3(-1.0, 8.6, 0)), Mat.pbr(Color(0.8, 0.8, 0.75), 0.3)],
		[_cyl_mesh(0.06, 0.06, 0.25), Transform3D(Basis(), Vector3(1.0, 8.6, 0)), Mat.pbr(Color(0.8, 0.8, 0.75), 0.3)],
	])
	_multimesh("PostesLuz", pole, poles)


func _needs_rail(k: int, side: float) -> bool:
	# Guardarraíl donde hay desnivel junto al arcén o en el exterior de curvas cerradas
	var p := road.point(k) + road.right(k) * (road.half_width + 6.0) * side
	var drop := road.ys[road.index(k)] - terrain_height(p.x, p.z)
	if drop > 1.2:
		return true
	var t0 := road.tangent(k - 6)
	var t1 := road.tangent(k + 6)
	var turn := t0.x * t1.z - t0.z * t1.x   # >0 gira hacia la izquierda (+X)
	return absf(turn) > 0.22 and signf(turn) == -side


func _near_depot(p: Vector3, r: float) -> bool:
	for d in depots:
		if Vector2(d.pos.x - p.x, d.pos.z - p.z).length() < r:
			return true
	return false


# ------------------------------------------------------------------ Depósitos
func _place_depots() -> void:
	depots.clear()
	for i in DEPOT_NAMES.size():
		var idx := road.index(road.count * i / DEPOT_NAMES.size() + road.count / 20)
		var r := road.right(idx)
		var off := road.half_width + 22.0
		var side := 1.0
		var c := road.point(idx) + r * off
		if road.nearest(c.x, c.z, 40.0) and road.hit_distance < off - 4.0:
			side = -1.0
		var pos := road.point(idx) + r * off * side
		depots.append({
			"id": i, "name": DEPOT_NAMES[i], "pos": pos, "road_index": idx,
			"heading": road.heading(idx), "side": side, "color": DEPOT_COLORS[i], "radius": 14.0,
		})


func _build_depots() -> void:
	var concrete := StandardMaterial3D.new()
	var ct := Mat.user_texture("concrete")
	concrete.albedo_texture = ct if ct != null else Mat.noise_texture(41, 0.08, 256)
	concrete.albedo_color = Color(1, 1, 1) if ct != null else Color(0.72, 0.71, 0.68)
	concrete.uv1_triplanar = true
	concrete.uv1_scale = Vector3(0.15, 0.15, 0.15)
	concrete.roughness = 0.85
	var corrugated := _corrugated_texture()
	for d in depots:
		var root := Node3D.new()
		root.name = "Deposito_" + d.name
		root.position = d.pos
		root.rotation.y = d.heading
		add_child(root)
		var s: float = d.side
		# Explanada y acceso
		_box(root, Vector3(36, 0.4, 36), Vector3(0, -0.17, 0), concrete, true)
		_box(root, Vector3(7.0, 0.4, 24), Vector3(18.5 * s, -0.18, 0), concrete, true)
		# Nave: X local (+izquierda) = -derecha; la nave está a la derecha*side → X local = -28*side
		var wall := StandardMaterial3D.new()
		wall.albedo_texture = corrugated
		wall.albedo_color = d.color
		wall.uv1_triplanar = true
		wall.uv1_scale = Vector3(0.5, 0.5, 0.5)
		wall.roughness = 0.55
		wall.metallic = 0.3
		var bx := -28.0 * s
		var hy := 6.0 + rng.randf() * 2.0
		_box(root, Vector3(16, hy, 28), Vector3(bx, hy / 2.0, 0), wall, true)
		var roof := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(17, 2.2, 28.6)
		pm.material = Mat.pbr(Color(0.32, 0.33, 0.36), 0.5, 0.5)
		roof.mesh = pm
		roof.position = Vector3(bx, hy + 1.1, 0)
		root.add_child(roof)
		for dz in [-6.5, 6.5]:
			_box(root, Vector3(0.2, 4.8, 5.0), Vector3(bx + 8.05 * s, 2.4, dz), Mat.pbr(Color(0.3, 0.31, 0.33), 0.6, 0.4), false)
			_box(root, Vector3(1.6, 1.2, 6.0), Vector3(bx + 8.8 * s, 0.6, dz), concrete, true)   # muelle de carga
		# Oficina
		var ox := -14.0 * s
		_box(root, Vector3(5, 3, 6), Vector3(ox, 1.5, 15.5), Mat.pbr(Color(0.9, 0.88, 0.82), 0.8), true)
		_box(root, Vector3(5.6, 0.3, 6.6), Vector3(ox, 3.15, 15.5), Mat.pbr(Color(0.6, 0.18, 0.14), 0.7), false)
		_box(root, Vector3(0.05, 1.0, 3.0), Vector3(ox + 2.53 * s, 1.8, 15.5), Mat.glass(), false)
		# Contenedores y palés
		var colors := [Color("b0442c"), Color("2f6bab"), Color("3c8a46"), Color("c4a032")]
		for c in 3:
			var cm := StandardMaterial3D.new()
			cm.albedo_texture = corrugated
			cm.albedo_color = colors[(d.id + c) % 4]
			cm.uv1_triplanar = true
			cm.uv1_scale = Vector3(0.5, 0.5, 0.5)
			cm.roughness = 0.6
			cm.metallic = 0.35
			_box(root, Vector3(2.44, 2.6, 6.06), Vector3(-15.5 * s, 1.3, -14.0 + c * 3.2), cm, true)
		for p in 4:
			_box(root, Vector3(1.2, 0.9, 1.0), Vector3(-17.5 * s, 0.45, 8.0 + p * 1.6), Mat.pbr(Color(0.62, 0.48, 0.3), 0.9), false)
		# Cartel con el nombre
		var sx := 4.0 * s
		for zz in [-1.8, 1.8]:
			_box(root, Vector3(0.18, 5.5, 0.18), Vector3(sx, 2.75, -19.0 + zz), Mat.pbr(Color(0.5, 0.5, 0.52), 0.4, 0.7), false)
		_box(root, Vector3(0.15, 1.6, 4.4), Vector3(sx, 5.0, -19.0), Mat.pbr(d.color, 0.5), false)
		for face in [-1.0, 1.0]:
			var lbl := Label3D.new()
			lbl.text = d.name.to_upper()
			lbl.font_size = 96
			lbl.pixel_size = 0.006
			lbl.outline_size = 0
			lbl.modulate = Color.WHITE
			lbl.double_sided = false
			lbl.position = Vector3(sx + 0.09 * face, 5.0, -19.0)
			lbl.rotation.y = PI / 2.0 * face
			root.add_child(lbl)
		# Farolas
		for zz in [-12.0, 12.0]:
			var lx := 6.0 * s
			_box(root, Vector3(0.18, 7.0, 0.18), Vector3(lx, 3.5, zz), Mat.pbr(Color(0.4, 0.4, 0.42), 0.4, 0.7), false)
			_box(root, Vector3(1.2, 0.2, 0.45), Vector3(lx - 0.5 * s, 7.0, zz), Mat.emissive(Color(1.0, 0.85, 0.6), 0.0), false)
			var light := OmniLight3D.new()
			light.position = Vector3(lx - 0.5 * s, 6.6, zz)
			light.omni_range = 26.0
			light.light_energy = 0.0
			light.light_color = Color(1.0, 0.85, 0.6)
			light.shadow_enabled = false
			root.add_child(light)
			lamp_lights.append(light)


func _corrugated_texture() -> Texture2D:
	var t := Mat.user_texture("corrugated")
	if t != null:
		return t
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for x in 64:
		var v := 0.78 + 0.22 * sin(x / 64.0 * TAU * 8.0)
		for y in 64:
			var n := 0.97 + 0.03 * sin(y * 1.7 + x * 0.3)
			img.set_pixel(x, y, Color(v * n, v * n, v * n))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _box(parent: Node3D, size: Vector3, pos: Vector3, material: Material, collide: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = material
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		body.position = pos
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
		parent.add_child(body)
	return mi


# ------------------------------------------------------------------ Vegetación
func _build_trees() -> void:
	var pine := _combine([
		[_cyl_mesh(0.12, 0.2, 2.2), Transform3D(Basis(), Vector3(0, 1.1, 0)), _bark()],
		[_cyl_mesh(0.0, 2.3, 3.6), Transform3D(Basis(), Vector3(0, 2.8, 0)), _leaves(Color(0.17, 0.32, 0.17))],
		[_cyl_mesh(0.0, 1.8, 3.0), Transform3D(Basis(), Vector3(0, 4.3, 0)), _leaves(Color(0.19, 0.35, 0.18))],
		[_cyl_mesh(0.0, 1.2, 2.4), Transform3D(Basis(), Vector3(0, 5.7, 0)), _leaves(Color(0.21, 0.38, 0.2))],
	])
	var broad := _combine([
		[_cyl_mesh(0.14, 0.24, 3.0), Transform3D(Basis(), Vector3(0, 1.5, 0)), _bark()],
		[_sphere_mesh(2.3), Transform3D(Basis().scaled(Vector3(1, 0.85, 1)), Vector3(0, 4.2, 0)), _leaves(Color(0.27, 0.42, 0.18))],
		[_sphere_mesh(1.6), Transform3D(Basis(), Vector3(0.9, 3.4, 0.6)), _leaves(Color(0.3, 0.45, 0.2))],
	])
	var pines := []
	var broads := []
	var body := StaticBody3D.new()
	body.name = "ArbolesColision"
	add_child(body)
	var attempts := 0
	var placed := 0
	while placed < 1100 and attempts < 25000:
		attempts += 1
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 680.0
		var x := cos(a) * r
		var z := sin(a) * r
		if road.nearest(x, z, 16.0):
			continue
		if _near_depot(Vector3(x, 0, z), 72.0):
			continue
		var forest := sin(x * 0.013 + 1.7) * cos(z * 0.011 - 0.4) + 0.35 * sin(x * 0.041) * sin(z * 0.037)
		if forest < 0.05 and rng.randf() > 0.12:
			continue
		var y := terrain_height(x, z)
		var sc := rng.randf_range(0.8, 1.6)
		var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * rng.randf_range(0.9, 1.2), sc)), Vector3(x, y - 0.1, z))
		if y > 28.0 or rng.randf() < 0.6:
			pines.append(t)
		else:
			broads.append(t)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.3 * sc
		cyl.height = 4.0
		cs.shape = cyl
		cs.position = Vector3(x, y + 2.0, z)
		body.add_child(cs)
		placed += 1
	_multimesh_chunked("Pinos", pine, pines, 8, 0.0)
	_multimesh_chunked("Arboles", broad, broads, 8, 0.0)


func _bark() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var t := Mat.user_texture("bark")
	m.albedo_texture = t if t != null else Mat.noise_texture(51, 0.2, 128)
	m.albedo_color = Color(1, 1, 1) if t != null else Color(0.36, 0.26, 0.18)
	m.roughness = 0.95
	return m


func _leaves(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var t := Mat.user_texture("leaves")
	m.albedo_texture = t if t != null else Mat.noise_texture(52, 0.25, 128)
	m.albedo_color = c * (1.0 if t == null else 1.6)
	m.roughness = 0.9
	return m


func _build_grass() -> void:
	# Mechones de hierba alta (dos planos cruzados) junto a la carretera y en los campos
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 2:
		var ang := k * PI / 2.0
		var dx := cos(ang) * 0.7
		var dz := sin(ang) * 0.7
		var a := Vector3(-dx, 0, -dz); var b := Vector3(dx, 0, dz)
		var c := Vector3(dx, 1, dz); var d := Vector3(-dx, 1, -dz)
		st.set_uv(Vector2(0, 1)); st.add_vertex(a)
		st.set_uv(Vector2(1, 0)); st.add_vertex(c)
		st.set_uv(Vector2(1, 1)); st.add_vertex(b)
		st.set_uv(Vector2(0, 1)); st.add_vertex(a)
		st.set_uv(Vector2(0, 0)); st.add_vertex(d)
		st.set_uv(Vector2(1, 0)); st.add_vertex(c)
	st.generate_normals()
	var mesh := st.commit()
	grass_material = Mat.shader_material("res://shaders/grass.gdshader")
	grass_material.set_shader_parameter("blades", Mat.grass_blades_texture())
	mesh.surface_set_material(0, grass_material)

	var items := []
	var chunks := 24
	for c in chunks:
		items.append([])
	for n in 14000:
		var k := rng.randi_range(0, road.count - 1)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var off := road.half_width + rng.randf_range(2.6, 40.0) * (0.3 + 0.7 * rng.randf())
		if off < road.half_width + 2.6:
			off = road.half_width + 2.6
		var p := road.point(k) + road.right(k) * off * side + road.tangent(k) * rng.randf_range(-1.0, 1.0)
		if _near_depot(p, 42.0):
			continue
		if road.nearest(p.x, p.z, road.half_width + 2.4):
			continue
		# Densidad variable: matas agrupadas en unas zonas y claros en otras
		var clump := 0.5 + 0.5 * sin(p.x * 0.09 + 0.3) * cos(p.z * 0.07 - 1.1)
		if rng.randf() > 0.35 + 0.65 * clump:
			continue
		var sc := rng.randf_range(0.6, 1.4)
		var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * rng.randf_range(0.7, 1.3), sc)),
			Vector3(p.x, terrain_height(p.x, p.z) - 0.05, p.z))
		items[k * chunks / road.count].append([t, macro_at(p.x, p.z)])
	for c in chunks:
		var mmi := _grass_chunk("Hierba_%d" % c, mesh, items[c])
		if mmi != null:
			mmi.visibility_range_end = 170.0
			mmi.visibility_range_end_margin = 20.0
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Matas de hierba de un sector. Color por instancia: R = brillo al azar, G = cuánto de seca está.
func _grass_chunk(node_name: String, mesh: Mesh, entries: Array) -> MultiMeshInstance3D:
	if entries.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = entries.size()
	for i in entries.size():
		mm.set_instance_transform(i, entries[i][0])
		mm.set_instance_color(i, Color(rng.randf(), entries[i][1], 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	add_child(mmi)
	return mmi


func _build_props() -> void:
	# Pacas de heno en los campos
	var bale := _combine([
		[_cyl_mesh(0.75, 0.75, 1.2), Transform3D(Basis(Vector3.FORWARD, PI / 2.0), Vector3.ZERO), _hay()],
	])
	var bales := []
	var body := StaticBody3D.new()
	body.name = "PacasColision"
	add_child(body)
	var groups := 0
	var tries := 0
	while groups < 22 and tries < 4000:
		tries += 1
		var k := rng.randi_range(0, road.count - 1)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var c := road.point(k) + road.right(k) * rng.randf_range(20.0, 60.0) * side
		if _near_depot(c, 70.0) or road.nearest(c.x, c.z, 14.0):
			continue
		groups += 1
		for b in rng.randi_range(3, 7):
			var p := c + Vector3(rng.randf_range(-12, 12), 0, rng.randf_range(-12, 12))
			if road.nearest(p.x, p.z, 11.0):
				continue
			var y := terrain_height(p.x, p.z) + 0.72
			var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(p.x, y, p.z))
			bales.append(t)
			var cs := CollisionShape3D.new()
			var sh := CylinderShape3D.new()
			sh.radius = 0.75
			sh.height = 1.2
			cs.shape = sh
			cs.transform = t * Transform3D(Basis(Vector3.FORWARD, PI / 2.0), Vector3.ZERO)
			body.add_child(cs)
	_multimesh("Pacas", bale, bales)


func _hay() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var t := Mat.user_texture("hay")
	m.albedo_texture = t if t != null else Mat.noise_texture(61, 0.6, 128)
	m.albedo_color = Color(1, 1, 1) if t != null else Color(0.8, 0.68, 0.38)
	m.roughness = 1.0
	return m


# ------------------------------------------------------------------ Utilidades de mallas
func _box_mesh(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _cyl_mesh(top: float, bottom: float, height: float, segments: int = 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = segments
	c.rings = 1
	return c


func _sphere_mesh(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 10
	s.rings = 6
	return s


## Combina varias primitivas [mesh, transform, material] en una malla (una superficie por pieza).
func _combine(parts: Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	for part in parts:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.append_from(part[0], 0, part[1])
		st.commit(out)
		out.surface_set_material(out.get_surface_count() - 1, part[2])
	return out


func _multimesh(node_name: String, mesh: Mesh, transforms: Array, colors: bool = false) -> MultiMeshInstance3D:
	if transforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		if colors:
			mm.set_instance_color(i, Color(rng.randf(), 0, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	add_child(mmi)
	return mmi


## Reparte instancias en sectores para que el motor pueda descartar los que no se ven.
func _multimesh_chunked(node_name: String, mesh: Mesh, transforms: Array, sectors: int, range_end: float) -> void:
	var buckets := []
	for s in sectors * 2:
		buckets.append([])
	for t in transforms:
		var o: Vector3 = t.origin
		var sector := int(floor((atan2(o.z, o.x) + PI) / TAU * sectors)) % sectors
		var ring := 0 if Vector2(o.x, o.z).length() < 420.0 else 1
		buckets[sector * 2 + ring].append(t)
	for i in buckets.size():
		var mmi := _multimesh("%s_%d" % [node_name, i], mesh, buckets[i])
		if mmi != null and range_end > 0.0:
			mmi.visibility_range_end = range_end
