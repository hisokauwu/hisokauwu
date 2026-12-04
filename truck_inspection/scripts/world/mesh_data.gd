## Small helper that collects triangle data for one ArrayMesh surface (faster than SurfaceTool
## for the large procedural meshes of the world: plain packed arrays, indexed triangles).
class_name MeshData
extends RefCounted

var verts := PackedVector3Array()
var normals := PackedVector3Array()
var uvs := PackedVector2Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()
var use_colors := false


func vertex_count() -> int:
	return verts.size()


func is_empty() -> bool:
	return indices.is_empty()


func add_vertex(p: Vector3, n: Vector3, uv := Vector2.ZERO, c := Color.WHITE) -> int:
	verts.append(p)
	normals.append(n)
	uvs.append(uv)
	colors.append(c)
	return verts.size() - 1


func add_tri(a: int, b: int, c: int) -> void:
	indices.append(a)
	indices.append(b)
	indices.append(c)


## Quad a-b-c-d (counter-clockwise seen from the front face in Godot = clockwise winding order
## below, because Godot's front faces are clockwise).
func add_quad(a: int, b: int, c: int, d: int) -> void:
	add_tri(a, b, c)
	add_tri(a, c, d)


## A flat-shaded triangle with its own vertices (used by small props).
func add_flat_tri(a: Vector3, b: Vector3, c: Vector3, col := Color.WHITE) -> void:
	var n := (c - a).cross(b - a).normalized()
	var i := add_vertex(a, n, Vector2(a.x + a.z, a.y), col)
	add_vertex(b, n, Vector2(b.x + b.z, b.y), col)
	add_vertex(c, n, Vector2(c.x + c.z, c.y), col)
	add_tri(i, i + 1, i + 2)


func add_flat_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col := Color.WHITE) -> void:
	add_flat_tri(a, b, c, col)
	add_flat_tri(a, c, d, col)


## Appends another MeshData transformed by xf (props built from parts).
func append(other: MeshData, xf := Transform3D.IDENTITY, tint := Color.WHITE) -> void:
	var base := verts.size()
	var nb := xf.basis.inverse().transposed()
	for i in other.verts.size():
		verts.append(xf * other.verts[i])
		normals.append((nb * other.normals[i]).normalized())
		uvs.append(other.uvs[i])
		colors.append(other.colors[i] * tint)
	for idx in other.indices:
		indices.append(base + idx)
	use_colors = use_colors or other.use_colors


func arrays() -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = normals
	a[Mesh.ARRAY_TEX_UV] = uvs
	if use_colors:
		a[Mesh.ARRAY_COLOR] = colors
	a[Mesh.ARRAY_INDEX] = indices
	return a


## Adds this data as a new surface of mesh (nothing when empty).
func commit(mesh: ArrayMesh, material: Material = null) -> void:
	if indices.is_empty():
		return
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays())
	if material:
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)


func to_mesh(material: Material = null) -> ArrayMesh:
	var m := ArrayMesh.new()
	commit(m, material)
	return m


## Triangle soup for a ConcavePolygonShape3D (every triangle as three points).
func collision_faces() -> PackedVector3Array:
	var f := PackedVector3Array()
	f.resize(indices.size())
	for i in indices.size():
		f[i] = verts[indices[i]]
	return f
