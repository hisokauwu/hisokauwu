## Prepares the user's vegetation models for the master map (run once, after the packs change):
##   xvfb-run -a godot --path . --rendering-method mobile --script res://tools/build_vegetation.gd
## (needs a real renderer: the far pictures are rendered, and the LOD indices of the import are read
## from the RenderingServer). For every species of the three packs in assets/models/vegetation/:
##   data/vegetation/<id>_lod0.res   the model itself, baked: base centred on the origin, 1 m tall
##                                   (the game scales it to the species' height), its own materials
##                                   and textures (translucent leaves switched to alpha scissor)
##   data/vegetation/<id>_lod1.res   the same model, lighter, for middle distances: a share of its
##                                   own leaf cards (each a little larger, so the crown stays full)
##                                   and the import's simplified branches / trunk
##   data/vegetation/impostors.png   a picture of each tree model, rendered from the side, for the
##                                   far distance (one atlas)
##   data/vegetation/species.json    sizes, triangles, atlas rectangles
## Nothing is downloaded or drawn by hand: every mesh and every pixel comes from the packs.
extends SceneTree

const OUT := "res://data/vegetation/"
const PINOS := "res://assets/models/vegetation/pinos/pinos.glb"
const ARBOLES := "res://assets/models/vegetation/arboles/realistic_trees_collection.glb"
const PLANTAS := "res://assets/models/vegetation/plantas/plantas.glb"
const CELL := 512 ## atlas cell (px)
const ATLAS_COLS := 4

## leaf share kept in LOD1 and the branch triangle budget, per species kind
const LOD1 := {"pine": [0.3, 200], "leafy": [0.1, 500], "bush": [0.08, 400], "plant": [0.25, 300], "grass": [1.0, 100]}

var species := [] ## [{id, kind, parts: [[MeshInstance3D, Transform3D]], ...}]
var info := {}


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_run.call_deferred()


func _xf(n: Node, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	while n != null and n != root:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


func _meshes(root: Node) -> Array:
	var out := []
	for n in root.find_children("*", "MeshInstance3D", true, false):
		out.append([n, _xf(n, root)])
	return out


func _centre(e: Array) -> Vector3:
	return ((e[1] as Transform3D) * (e[0] as MeshInstance3D).mesh.get_aabb()).get_center()


func _collect() -> Array:
	var roots := []
	# pines: one group per parent (bark + leaf card mesh)
	var pr := (load(PINOS) as PackedScene).instantiate()
	roots.append(pr)
	var groups := {}
	for e in _meshes(pr):
		var key := str((e[0] as Node).get_parent().name)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(e)
	var keys := groups.keys()
	keys.sort()
	for q in keys.size():
		species.append({"id": "pine_%s" % "abcdefgh"[q], "kind": "pine", "src": "pinos.glb: " + str(keys[q]), "parts": groups[keys[q]]})
	# leafy trees and the bush: one group per tree node
	var ar := (load(ARBOLES) as PackedScene).instantiate()
	roots.append(ar)
	groups = {}
	for e in _meshes(ar):
		var key := str((e[0] as Node).get_parent().name)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(e)
	keys = groups.keys()
	keys.sort()
	for key in keys:
		var tag := str(key).replace("Tree EZTree", "").to_lower()
		var kind := "bush" if "bush" in tag else "leafy"
		species.append({"id": ("bush_" if kind == "bush" else "leafy_") + tag, "kind": kind, "src": "realistic_trees_collection.glb: " + str(key), "parts": groups[key]})
	# plants: the first of each grass clump type, the small plant and the yellow plant (stem + its
	# nearest leaves)
	var plr := (load(PLANTAS) as PackedScene).instantiate()
	roots.append(plr)
	var all := _meshes(plr)
	var grass := RegEx.create_from_string("^(Grass_jumbled_Low_Spread_1|Grass_jumbled_Low_Dense_1|Grass_Jumbled_Low_Dense|Grass_jumbled_Low_Spread)(_\\d{3})?_\\d+$")
	var got := {}
	var gnames := ["Grass_Jumbled_Low_Dense", "Grass_jumbled_Low_Spread_1", "Grass_jumbled_Low_Dense_1", "Grass_jumbled_Low_Spread"]
	for e in all:
		var m := grass.search(str((e[0] as Node).get_parent().name))
		if m and not got.has(m.get_string(1)):
			got[m.get_string(1)] = e
	for q in gnames.size():
		if got.has(gnames[q]):
			species.append({"id": "grass_%s" % "abcd"[q], "kind": "grass", "src": "plantas.glb: " + gnames[q], "parts": [got[gnames[q]]]})
	for pair in [["small_plant", "SmallPlantStem", "Leaves"], ["yellow_plant", "YellowPlantStem", "Leaves_Yellow"]]:
		var stem: Array = []
		for e in all:
			if str((e[0] as Node).get_parent().name).begins_with(pair[1]):
				stem = e
				break
		if stem.is_empty():
			continue
		var best: Array = []
		var bd := INF
		for e in all:
			var mi := e[0] as MeshInstance3D
			var mat := mi.mesh.surface_get_material(0)
			if mat == null or mat.resource_name != pair[2]:
				continue
			var d := _centre(e).distance_to(_centre(stem))
			if d < bd:
				bd = d
				best = e
		species.append({"id": pair[0], "kind": "plant", "src": "plantas.glb: %s + %s" % [pair[1], pair[2]], "parts": [stem, best] if not best.is_empty() else [stem]})
	return roots


func _is_leaf(mat: Material) -> bool:
	if mat == null:
		return false
	var n := mat.resource_name.to_lower()
	return "leaf" in n or "leaves" in n or "grass" in n


func _material(mat: Material) -> Material:
	if mat is BaseMaterial3D:
		var m2 := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
		if m2.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			m2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR # no sorting, no overdraw
			m2.alpha_scissor_threshold = 0.5
		return m2
	return mat


## The surfaces of the parts, baked by `bake` (base at the origin, 1 m tall), into one ArrayMesh.
## lod1: keep `share` of the leaf cards (larger) and the import's lowest LOD of the other surfaces
## within `budget` triangles.
func _bake(sp: Dictionary, bake: Transform3D, lod1: bool) -> ArrayMesh:
	var out := ArrayMesh.new()
	var share: float = LOD1[sp["kind"]][0]
	var budget: int = LOD1[sp["kind"]][1]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(sp["id"])
	for e in sp["parts"]:
		var mi := e[0] as MeshInstance3D
		var xf := bake * (e[1] as Transform3D)
		var nb := xf.basis.inverse().transposed()
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s)
			var src := mi.mesh.surface_get_arrays(s)
			var idx: PackedInt32Array = src[Mesh.ARRAY_INDEX]
			var v: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
			var nrm = src[Mesh.ARRAY_NORMAL]
			if lod1 and _is_leaf(mat) and share < 1.0:
				idx = _cards(idx, v, share, rng)
				v = _grown
			elif lod1 and not _is_leaf(mat):
				idx = _import_lod(mi.mesh, s, idx, budget)
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = v
			a[Mesh.ARRAY_NORMAL] = nrm
			a[Mesh.ARRAY_TANGENT] = src[Mesh.ARRAY_TANGENT]
			a[Mesh.ARRAY_TEX_UV] = src[Mesh.ARRAY_TEX_UV]
			a[Mesh.ARRAY_INDEX] = idx
			_transform(a, xf, nb)
			_compact(a)
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			out.surface_set_material(out.get_surface_count() - 1, _material(mat))
	return out


func _transform(a: Array, xf: Transform3D, nb: Basis) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in v.size():
		v[i] = xf * v[i]
	a[Mesh.ARRAY_VERTEX] = v
	if a[Mesh.ARRAY_NORMAL] != null:
		var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for i in nn.size():
			nn[i] = (nb * nn[i]).normalized()
		a[Mesh.ARRAY_NORMAL] = nn
	if a[Mesh.ARRAY_TANGENT] != null:
		var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
		for i in range(0, t.size(), 4):
			var tv := (xf.basis * Vector3(t[i], t[i + 1], t[i + 2])).normalized()
			t[i] = tv.x
			t[i + 1] = tv.y
			t[i + 2] = tv.z
		a[Mesh.ARRAY_TANGENT] = t


## Drops the vertices no index uses (after a LOD cut).
func _compact(a: Array) -> void:
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var remap := PackedInt32Array()
	remap.resize(v.size())
	remap.fill(-1)
	var keep := PackedInt32Array()
	for i in idx.size():
		var o := idx[i]
		if remap[o] < 0:
			remap[o] = keep.size()
			keep.append(o)
		idx[i] = remap[o]
	a[Mesh.ARRAY_INDEX] = idx
	for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]:
		if a[slot] == null:
			continue
		var src = a[slot]
		var dst = src.duplicate()
		dst.resize(keep.size())
		for i in keep.size():
			dst[i] = src[keep[i]]
		a[slot] = dst
	if a[Mesh.ARRAY_TANGENT] != null:
		var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
		var t2 := PackedFloat32Array()
		t2.resize(keep.size() * 4)
		for i in keep.size():
			for c in 4:
				t2[i * 4 + c] = t[keep[i] * 4 + c]
		a[Mesh.ARRAY_TANGENT] = t2


var _grown := PackedVector3Array()


## Leaf cards (connected pieces of the leaf surface): keeps `share` of them, each scaled about its
## centre by 1 / sqrt(share) (at most 2.2×) so the crown keeps its fullness. Sets _grown.
func _cards(idx: PackedInt32Array, v: PackedVector3Array, share: float, rng: RandomNumberGenerator) -> PackedInt32Array:
	var parent := PackedInt32Array()
	parent.resize(v.size())
	for i in v.size():
		parent[i] = i
	var find := func(x: int) -> int:
		while parent[x] != x:
			parent[x] = parent[parent[x]]
			x = parent[x]
		return x
	for t in range(0, idx.size(), 3):
		var r0: int = find.call(idx[t])
		for c in [1, 2]:
			var r1: int = find.call(idx[t + c])
			if r1 != r0:
				parent[r1] = r0
	var comps := {} ## root -> [triangle starts]
	for t in range(0, idx.size(), 3):
		var r: int = find.call(idx[t])
		if not comps.has(r):
			comps[r] = []
		comps[r].append(t)
	_grown = v.duplicate()
	var grow := minf(1.0 / sqrt(share), 2.2)
	var out := PackedInt32Array()
	var moved := {}
	for r in comps:
		if rng.randf() >= share:
			continue
		var tris: Array = comps[r]
		var c := Vector3.ZERO
		var verts := {}
		for t in tris:
			for k in 3:
				verts[idx[t + k]] = true
		for o in verts:
			c += v[o]
		c /= verts.size()
		for o in verts:
			if not moved.has(o):
				_grown[o] = c + (v[o] - c) * grow
				moved[o] = true
		for t in tris:
			out.append(idx[t])
			out.append(idx[t + 1])
			out.append(idx[t + 2])
	if out.is_empty():
		return idx.slice(0, mini(idx.size(), 6))
	return out


## A simplified version of a surface (meshoptimizer, through ImporterMesh.generate_lods): the most
## detailed LOD within `budget` triangles, else the lightest one.
func _import_lod(mesh: Mesh, s: int, idx: PackedInt32Array, budget: int) -> PackedInt32Array:
	if idx.size() / 3 <= budget:
		return idx
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(s))
	im.generate_lods(25.0, 60.0, [])
	var best := idx
	for k in im.get_surface_lod_count(0):
		var arr := im.get_surface_lod_indices(0, k)
		if arr.size() < best.size():
			best = arr
			if arr.size() / 3 <= budget:
				break
	return best


func _tris(m: Mesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		n += m.surface_get_array_index_len(s) / 3
	return n


func _run() -> void:
	var roots := _collect()
	var trees := []
	for sp in species:
		# bounds of the whole plant in the pack's coordinates; the base is the centre of the trunk
		# (bark / branches / stem) at the lowest point
		var bb := AABB()
		var trunk := AABB()
		var first := true
		var tfirst := true
		for e in sp["parts"]:
			var b := (e[1] as Transform3D) * (e[0] as MeshInstance3D).mesh.get_aabb()
			bb = b if first else bb.merge(b)
			first = false
			if not _is_leaf((e[0] as MeshInstance3D).mesh.surface_get_material(0)):
				trunk = b if tfirst else trunk.merge(b)
				tfirst = false
		if tfirst:
			trunk = bb
		var h := bb.size.y
		var base := Vector3(trunk.get_center().x, bb.position.y, trunk.get_center().z)
		var bake := Transform3D(Basis().scaled(Vector3.ONE / h), Vector3.ZERO) * Transform3D(Basis(), -base)
		var m0 := _bake(sp, bake, false)
		var m1 := _bake(sp, bake, true)
		ResourceSaver.save(m0, OUT + "%s_lod0.res" % sp["id"])
		ResourceSaver.save(m1, OUT + "%s_lod1.res" % sp["id"])
		var nb := Transform3D(Basis().scaled(Vector3.ONE / h), Vector3.ZERO) * Transform3D(Basis(), -base)
		var b2 := nb * bb
		info[sp["id"]] = {"kind": sp["kind"], "source": sp["src"], "native_height": h,
			"width": maxf(b2.size.x, b2.size.z), "tris_lod0": _tris(m0), "tris_lod1": _tris(m1),
			"surfaces": m0.get_surface_count()}
		print("VEG %-22s %-6s native h %.2f  w/h %.2f  tris %d -> %d" % [sp["id"], sp["kind"], h, maxf(b2.size.x, b2.size.z), _tris(m0), _tris(m1)])
		if sp["kind"] in ["pine", "leafy", "bush"]:
			trees.append([sp["id"], m0, b2])
	for r in roots:
		r.free()
	await _impostors(trees)
	var f := FileAccess.open(OUT + "species.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(info, "  ", true))
	f.close()
	print("VEG done: %d species" % info.size())
	quit()


## One picture per tree model, from the side, with even light (close to its own colours), in an
## atlas; the game draws it on a quad that turns to the camera, far away.
func _impostors(trees: Array) -> void:
	var rows := ceili(trees.size() / float(ATLAS_COLS))
	var atlas := Image.create(CELL * ATLAS_COLS, CELL * rows, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))
	var vp := SubViewport.new()
	vp.size = Vector2i(CELL, CELL)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.35
	sun.rotation = Vector3(-0.6, 0.3, 0.0)
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	var mi := MeshInstance3D.new()
	vp.add_child(mi)
	for q in trees.size():
		var id: String = trees[q][0]
		var bb: AABB = trees[q][2]
		mi.mesh = trees[q][1]
		var w := maxf(bb.size.x, bb.size.z)
		var side := maxf(w, 1.0) * 1.02 # the cell spans the full height (1 m) and the width
		cam.size = side
		cam.position = Vector3(0.0, side * 0.5, 10.0)
		cam.near = 0.05
		cam.far = 30.0
		for _f in 4:
			await process_frame
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		var used := img.get_used_rect()
		var cx := (q % ATLAS_COLS) * CELL
		var cy := (q / ATLAS_COLS) * CELL
		atlas.blit_rect(img, Rect2i(0, 0, CELL, CELL), Vector2i(cx, cy))
		# the quad: width / height of the picture in metres for a 1 m tree, its rectangle in the
		# atlas (the cell's full height from the ground; the used width only)
		var px_m := side / CELL
		var x0 := used.position.x
		var x1 := used.end.x
		var top := used.position.y
		info[id]["impostor"] = {"uv": [float(cx + x0) / atlas.get_width(), float(cy + top) / atlas.get_height(), float(x1 - x0) / atlas.get_width(), float(CELL - top) / atlas.get_height()],
			"width": (x1 - x0) * px_m, "height": (CELL - top) * px_m, "centre": ((x0 + x1) * 0.5 - CELL * 0.5) * px_m}
		print("VEG impostor %s used %s" % [id, used])
	# bleed the colour of the leaves into the transparent pixels (no dark fringes in the mipmaps)
	atlas.fix_alpha_edges()
	atlas.save_png(ProjectSettings.globalize_path(OUT + "impostors.png"))
	vp.queue_free()
