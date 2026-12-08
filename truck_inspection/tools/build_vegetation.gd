## Prepares the user's vegetation models for the master map (run once, after the packs change):
##   xvfb-run -a godot --path . --rendering-method mobile --script res://tools/build_vegetation.gd
## (needs a real renderer: the far pictures are rendered, and the LOD indices of the import are read
## from the RenderingServer). For every species of the packs in assets/models/vegetation/ (pines:
## pinos.glb; broadleaf trees: olmo/tree_elm.glb, the owner's new tree pack of 8 Dec 2026, which
## replaced realistic_trees_collection.glb; plants: plantas.glb; grass: grama/grass.glb):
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
const OLMO := "res://assets/models/vegetation/olmo/tree_elm.glb"
## The elm (one tree, 22.9 m tall, 23 m wide: 34 096 bark triangles and 550 leaf cards of 8
## triangles) in three variants so a wood is not one tree repeated: [id, mirrored, share of the
## leaf cards kept, horizontal scale of the crown]. Its 12-triangle "bark for small bottom
## branch (circle)" caps (their own texture: one more draw call per tree level) are left out.
const ELMS := [["elm_a", false, 1.0, 1.0], ["elm_b", true, 0.88, 1.0], ["elm_c", false, 0.92, 0.8]]
## The elm's bark is 155 separate tubes (trunk, limbs, twigs): the simplifier cannot join them
## (their open ends are kept), it stops near 7 600 triangles. The thinnest pieces are dropped
## first (twigs inside the crown, hidden by the leaf cards): thinner than 3 cm in the near
## model, thinner than 9 cm in the lighter copy (the trunk is 48 cm thick, the main limbs 11-40 cm).
const ELM_TWIG_M := [0.03, 0.09]
## the elm's bark and branches in its near model, simplified (meshoptimizer) to about this many
## triangles: the full 34 096 cost more than its leaves and a pine wood together, and from the
## road the simplified branches look the same
const ELM_BARK_LOD0 := 7000
const PLANTAS := "res://assets/models/vegetation/plantas/plantas.glb"
const GRAMA := "res://assets/models/vegetation/grama/grass.glb"
## The grass clumps (2026-12-08, the user's grama pack): its patches are dense (1 100 to 55 000
## blade triangles: thinned to a few hundred they looked like loose single blades), so each clump
## is a picture of the whole model, rendered from the side here (_grass_card), on crossed cards:
## a tuft is one star of 3 cards, a lawn patch several small stars over its ground, each showing
## a slice of the picture. [id, pack node, surface material names (empty: all), stars]
const GRAMA_SPECIES := [
	["grass_a", "Grass1", [], 1],
	["grass_b", "GrassAutumn3", [], 1],
	["grass_c", "GrassLawnAutumn", ["Grass_Mat1", "Grass1_Mat1"], 9],
	["grass_d", "GrassLawnAutumn", ["Grass2_Mat1", "Grass3_Mat"], 9],
]
const GRASS_CARD_H := 256 ## picture height (px)
## Mean colour of a clump's picture (sRGB): the pack's blades render dark olive (about 0.15) next
## to the game's bright meadows, so each channel of the picture is scaled to this mean, a
## little darker than the meadow so the tufts read on it. The blade-to-blade variation stays.
const GRASS_MEAN := Color(0.34, 0.44, 0.13)
const CELL := 512 ## atlas cell (px)
const ATLAS_COLS := 4

## leaf share kept in LOD1 and the branch triangle budget, per species kind
## (leafy: the elm has few, large leaf cards: a quarter of them, larger, keep its crown full)
const LOD1 := {"pine": [0.3, 200], "leafy": [0.25, 600], "bush": [0.08, 400], "plant": [0.25, 300], "grass": [1.0, 100]}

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
	# broadleaf trees: the elm (every mesh but the branch-end caps), in its variants
	var er := (load(OLMO) as PackedScene).instantiate()
	roots.append(er)
	var elm_parts := []
	for e in _meshes(er):
		var mat := (e[0] as MeshInstance3D).mesh.surface_get_material(0)
		if mat != null and "circle" in mat.resource_name:
			continue
		elm_parts.append(e)
	for v in ELMS:
		species.append({"id": v[0], "kind": "leafy", "src": "tree_elm.glb: Tree Elm%s%s%s" % [" (mirrored)" if v[1] else "", ", %d %% of the leaf cards" % roundi(v[2] * 100) if v[2] < 1.0 else "", ", crown x%.2f" % v[3] if v[3] != 1.0 else ""],
			"parts": elm_parts, "mirror": v[1], "keep": v[2], "crown": v[3], "bark0": ELM_BARK_LOD0, "twig_m": ELM_TWIG_M})
	# grass clumps: the user's grama pack (grass.glb): its three patches, the large lawn in two
	# (by its blade materials)
	var gr := (load(GRAMA) as PackedScene).instantiate()
	roots.append(gr)
	var gall := _meshes(gr)
	for g in GRAMA_SPECIES:
		var parts := []
		for e in gall:
			var mi := e[0] as MeshInstance3D
			var mat := mi.mesh.surface_get_material(0)
			if str(mi.get_parent().name) == g[1] and ((g[2] as Array).is_empty() or (mat != null and mat.resource_name in g[2])):
				parts.append(e)
		if not parts.is_empty():
			var names := ", ".join(parts.map(func(e: Array) -> String: return str((e[0] as Node).name)))
			species.append({"id": g[0], "kind": "grass", "src": "grass.glb: %s (%s)" % [g[1], names], "parts": parts, "stars": g[3]})
	# plants: the small plant and the yellow plant (stem + its nearest leaves)
	var plr := (load(PLANTAS) as PackedScene).instantiate()
	roots.append(plr)
	var all := _meshes(plr)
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


## The surfaces of the parts, baked by `bake` (base at the origin, 1 m tall), into one ArrayMesh
## with one surface per material (the elm's 550 leaf cards are 550 meshes in its pack: merged,
## one draw call). lod1: keep `share` of the leaf cards (larger) and the import's lowest LOD of
## the other surfaces within `budget` triangles. Variants (sp "keep", "mirror", "crown"): part of
## the leaf cards, mirrored, a narrower crown; sp "bark0": the near model's bark simplified too.
func _bake(sp: Dictionary, bake: Transform3D, lod1: bool) -> ArrayMesh:
	var out := ArrayMesh.new()
	var share: float = LOD1[sp["kind"]][0]
	var budget: int = LOD1[sp["kind"]][1]
	var grow := 2.2
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(sp["id"])
	var keep: float = sp.get("keep", 1.0)
	var shape := Basis().scaled(Vector3(-1.0 if sp.get("mirror", false) else 1.0, 1.0, 1.0) * Vector3(sp.get("crown", 1.0), 1.0, sp.get("crown", 1.0)))
	var bake2 := Transform3D(shape, Vector3.ZERO) * bake
	var buckets := {} # material -> merged arrays
	var order := []
	for e in sp["parts"]:
		var mi := e[0] as MeshInstance3D
		var xf := bake2 * (e[1] as Transform3D)
		var nb := xf.basis.inverse().transposed()
		for si in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(si)
			if not lod1 and keep < 1.0 and _is_leaf(mat) and rng.randf() >= keep:
				continue # a variant: part of the leaf cards (a card is one mesh in the elm pack)
			var src := mi.mesh.surface_get_arrays(si)
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = (src[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
			a[Mesh.ARRAY_NORMAL] = src[Mesh.ARRAY_NORMAL].duplicate() if src[Mesh.ARRAY_NORMAL] != null else null
			a[Mesh.ARRAY_TANGENT] = src[Mesh.ARRAY_TANGENT].duplicate() if src[Mesh.ARRAY_TANGENT] != null else null
			a[Mesh.ARRAY_TEX_UV] = src[Mesh.ARRAY_TEX_UV]
			a[Mesh.ARRAY_INDEX] = src[Mesh.ARRAY_INDEX]
			_transform(a, xf, nb)
			if shape.determinant() < 0.0: # mirrored: keep the triangles' winding
				var ix: PackedInt32Array = (a[Mesh.ARRAY_INDEX] as PackedInt32Array).duplicate()
				for t in range(0, ix.size(), 3):
					var tmp := ix[t + 1]
					ix[t + 1] = ix[t + 2]
					ix[t + 2] = tmp
				a[Mesh.ARRAY_INDEX] = ix
			if not buckets.has(mat):
				buckets[mat] = a
				order.append(mat)
			else:
				_append(buckets[mat], a)
	for mat in order:
		var a: Array = buckets[mat]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		if lod1 and _is_leaf(mat) and share * keep < 1.0:
			# (a variant keeps a matching share of its own lighter copy's cards)
			a[Mesh.ARRAY_INDEX] = _cards(idx, a[Mesh.ARRAY_VERTEX], share, rng, grow)
			a[Mesh.ARRAY_VERTEX] = _grown
		elif not _is_leaf(mat) and (lod1 or sp.has("bark0")):
			if sp.has("twig_m"):
				# (bake: 1 unit = the native height)
				a[Mesh.ARRAY_INDEX] = _drop_thin(a, float(sp["twig_m"][1 if lod1 else 0]) / float(sp["native_h"]))
			a[Mesh.ARRAY_INDEX] = _import_lod(a, budget if lod1 else int(sp["bark0"]))
		_compact(a)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(out.get_surface_count() - 1, _material(mat))
	return out


## The triangles of the pieces (connected by position) at least min_d thick: a piece's thickness
## is its surface area over its length / pi (a tube's diameter).
func _drop_thin(a: Array, min_d: float) -> PackedInt32Array:
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var key := {}
	var wid := PackedInt32Array()
	wid.resize(v.size())
	for i in v.size():
		var k := Vector3i(roundi(v[i].x * 1e5), roundi(v[i].y * 1e5), roundi(v[i].z * 1e5))
		if not key.has(k):
			key[k] = key.size()
		wid[i] = key[k]
	var parent := PackedInt32Array()
	parent.resize(key.size())
	for i in parent.size():
		parent[i] = i
	var find := func(x: int) -> int:
		while parent[x] != x:
			parent[x] = parent[parent[x]]
			x = parent[x]
		return x
	for t in range(0, idx.size(), 3):
		var r0: int = find.call(wid[idx[t]])
		for c in [1, 2]:
			var r1: int = find.call(wid[idx[t + c]])
			if r1 != r0:
				parent[r1] = r0
	var area := {}
	var box := {}
	for t in range(0, idx.size(), 3):
		var r: int = find.call(wid[idx[t]])
		var p0 := v[idx[t]]
		area[r] = float(area.get(r, 0.0)) + (v[idx[t + 1]] - p0).cross(v[idx[t + 2]] - p0).length() * 0.5
		var b: AABB = box.get(r, AABB(p0, Vector3.ZERO))
		for k in 3:
			b = b.expand(v[idx[t + k]])
		box[r] = b
	var out := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		var r: int = find.call(wid[idx[t]])
		if float(area[r]) / maxf((box[r] as AABB).get_longest_axis_size(), 1e-6) / PI >= min_d:
			out.append_array(idx.slice(t, t + 3))
	return out if out.size() > 0 else idx


## Appends surface arrays b to a (same format; indices shifted).
func _append(a: Array, b: Array) -> void:
	var n := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var ib: PackedInt32Array = (b[Mesh.ARRAY_INDEX] as PackedInt32Array).duplicate()
	for i in ib.size():
		ib[i] += n
	var ia: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	ia.append_array(ib)
	a[Mesh.ARRAY_INDEX] = ia
	for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV]:
		if a[slot] == null or b[slot] == null:
			a[slot] = null if slot == Mesh.ARRAY_TANGENT else a[slot]
			continue
		var x = a[slot]
		x.append_array(b[slot])
		a[slot] = x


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
func _cards(idx: PackedInt32Array, v: PackedVector3Array, share: float, rng: RandomNumberGenerator, max_grow := 2.2) -> PackedInt32Array:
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
	var grow := minf(1.0 / sqrt(share), max_grow)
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
func _import_lod(a: Array, budget: int) -> PackedInt32Array:
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	if idx.size() / 3 <= budget:
		return idx
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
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
	# VEG_ONLY=grass: rebuild only the grass clumps; the other species, the far pictures and their
	# entries in species.json stay as they are
	var only := OS.get_environment("VEG_ONLY")
	if only != "":
		species = species.filter(func(sp: Dictionary) -> bool: return sp["kind"] == only)
		var old := FileAccess.open(OUT + "species.json", FileAccess.READ)
		if old:
			info = JSON.parse_string(old.get_as_text())
			for id in info: # JSON reads every number as a float: the counts back to integers
				for k in ["surfaces", "tris_lod0", "tris_lod1"]:
					if info[id].has(k):
						info[id][k] = int(info[id][k])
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
		sp["native_h"] = h
		var base := Vector3(trunk.get_center().x, bb.position.y, trunk.get_center().z)
		var bake := Transform3D(Basis().scaled(Vector3.ONE / h), Vector3.ZERO) * Transform3D(Basis(), -base)
		var m0 := _bake(sp, bake, false)
		var m1 := _bake(sp, bake, true)
		if sp.has("stars"): # the grama clumps: crossed cards with the picture of the whole model
			var b3 := bake * bb
			m0 = await _grass_card(sp, m0, b3)
			m1 = m0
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
	if only == "":
		await _impostors(trees)
	var f := FileAccess.open(OUT + "species.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(info, "  ", true))
	f.close()
	print("VEG done: %d species" % info.size())
	quit()


## A grama clump as crossed cards: the whole model (`full`, baked 1 m tall) rendered from the side
## with even light into a picture (data/vegetation/grass_card_<id>.res, mipmapped, colour bled
## into the transparent pixels), on sp["stars"] stars of 3 vertical cards (60° apart) placed over
## the model's ground; with several stars each shows its own slice of the picture. Normals point
## up, so the cards are lit like the ground, alike from every side.
func _grass_card(sp: Dictionary, full: ArrayMesh, bb: AABB) -> ArrayMesh:
	var w := maxf(bb.size.x, bb.size.z)
	var aspect := clampf(w / bb.size.y, 0.5, 6.0)
	var vp := SubViewport.new()
	vp.size = Vector2i(int(GRASS_CARD_H * aspect * 1.02), GRASS_CARD_H)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 1.25 # a little lighter than the trees' pictures: lit again in the game
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.5
	sun.rotation = Vector3(-0.6, 0.3, 0.0)
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = bb.size.y * 1.02
	cam.position = Vector3(bb.get_center().x, bb.position.y + cam.size * 0.5, bb.end.z + 10.0)
	cam.near = 0.05
	cam.far = 30.0 + bb.size.z
	vp.add_child(cam)
	var mi := MeshInstance3D.new()
	mi.mesh = full
	vp.add_child(mi)
	for _f in 4:
		await process_frame
	var img := vp.get_texture().get_image()
	vp.queue_free()
	img.convert(Image.FORMAT_RGBA8)
	# to the game's grass colour (GRASS_MEAN), channel by channel
	var sum := Color(0, 0, 0, 0)
	var cnt := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.5:
				sum += Color(c.r, c.g, c.b, 0.0)
				cnt += 1
	if cnt > 0:
		var gain := Vector3(GRASS_MEAN.r / maxf(sum.r / cnt, 0.02), GRASS_MEAN.g / maxf(sum.g / cnt, 0.02), GRASS_MEAN.b / maxf(sum.b / cnt, 0.02))
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a > 0.0:
					img.set_pixel(x, y, Color(minf(c.r * gain.x, 1.0), minf(c.g * gain.y, 1.0), minf(c.b * gain.z, 1.0), c.a))
	img.fix_alpha_edges()
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var tpath := OUT + "grass_card_%s.res" % sp["id"]
	ResourceSaver.save(tex, tpath, ResourceSaver.FLAG_COMPRESS)
	tex = load(tpath) as ImageTexture
	var mat := StandardMaterial3D.new()
	mat.resource_name = "grass_card"
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.9
	# the cards
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(sp["id"])
	var stars: int = sp["stars"]
	var h := bb.size.y / bb.size.y # 1: the meshes are 1 m tall
	var cw := w if stars == 1 else w * 0.3 # a lawn: smaller stars over its ground
	var slice := 1.0 if stars == 1 else 0.3
	for k in stars:
		var c := Vector3.ZERO
		if stars > 1:
			var a := TAU * k / stars + rng.randf() * 0.5
			var r := (0.0 if k == 0 else rng.randf_range(0.35, 0.95)) * (w - cw) * 0.5
			c = Vector3(cos(a) * r, 0.0, sin(a) * r)
		var u0 := 0.0 if stars == 1 else rng.randf() * (1.0 - slice)
		var turn := rng.randf() * PI
		var ch := h * (1.0 if stars == 1 else rng.randf_range(0.6, 1.0))
		for q in 3:
			var ang := turn + q * PI / 3.0
			var dx := Vector3(cos(ang), 0.0, sin(ang)) * cw * 0.5
			var nrm := Vector3.UP # lit like the ground under it, from both sides (VegLibrary.GRASS_CARD_LIGHT)
			var pts := [c - dx, c + dx, c + dx + Vector3(0, ch, 0), c - dx + Vector3(0, ch, 0)]
			var uvs := [Vector2(u0, 1), Vector2(u0 + slice, 1), Vector2(u0 + slice, 0), Vector2(u0, 0)]
			for t in [[0, 1, 2], [0, 2, 3]]:
				for v in t:
					st.set_normal(nrm)
					st.set_uv(uvs[v])
					st.add_vertex(pts[v])
	st.index()
	st.generate_tangents()
	st.set_material(mat)
	var out := st.commit()
	return out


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
