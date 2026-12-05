## Procedural buildings of the master map, by purpose, written into a BuildingSet (data only:
## safe on worker threads). Walls and roofs go to the facade mesh (facade.gdshader draws
## windows, brick, shop fronts, curtain walls, cladding and planks from the style code in the
## vertex colour); balconies, doors, awnings, signs and roof units are small boxes with vertex
## colours. Every colour comes from a fixed palette per building type (realistic combinations,
## never a random colour), and the variant number picks frames, shutters and shop fascias.
## Local frame of a building: base centre at the origin, front face towards +Z.
class_name BuildingKit
extends RefCounted

# facade styles (facade.gdshader)
const S_ROOF_FLAT := 1
const S_ROOF_TILE := 2
const S_ROOF_METAL := 3
const S_PLASTER := 4
const S_BRICK := 5
const S_SHOP := 6
const S_OFFICE := 7
const S_INDUSTRIAL := 8
const S_RURAL := 9
const S_WOOD := 10
const S_CONCRETE := 11
const S_TERMINAL := 12
const S_DOOR := 13
const S_TOWER_GLASS := 14

const SINK := 2.5 ## walls go this far below the lowest ground corner (slopes)

# palettes (sRGB)
const PLASTER := [Color(0.89, 0.84, 0.72), Color(0.85, 0.7, 0.48), Color(0.8, 0.56, 0.44), Color(0.8, 0.8, 0.78),
	Color(0.93, 0.86, 0.62), Color(0.94, 0.93, 0.9), Color(0.88, 0.68, 0.58), Color(0.76, 0.79, 0.72)]
const BRICK := [Color(0.6, 0.32, 0.24), Color(0.66, 0.4, 0.3), Color(0.52, 0.3, 0.24), Color(0.74, 0.58, 0.44)]
const TILE := [Color(0.66, 0.32, 0.22), Color(0.56, 0.28, 0.2), Color(0.4, 0.38, 0.38), Color(0.62, 0.42, 0.3)]
const FLAT_ROOF := [Color(0.45, 0.45, 0.44), Color(0.56, 0.55, 0.52), Color(0.36, 0.36, 0.37)]
const SHOP_WALL := [Color(0.92, 0.92, 0.9), Color(0.82, 0.82, 0.8), Color(0.86, 0.8, 0.7), Color(0.42, 0.44, 0.47), Color(0.76, 0.71, 0.63)]
const FASCIA := [Color(0.7, 0.12, 0.1), Color(0.1, 0.28, 0.55), Color(0.13, 0.42, 0.24), Color(0.85, 0.52, 0.1), Color(0.18, 0.18, 0.2), Color(0.92, 0.92, 0.9)]
const OFFICE_CLAD := [Color(0.75, 0.77, 0.79), Color(0.45, 0.47, 0.5), Color(0.86, 0.84, 0.8), Color(0.3, 0.32, 0.35)]
const IND_CLAD := [Color(0.78, 0.8, 0.8), Color(0.62, 0.68, 0.74), Color(0.86, 0.83, 0.74), Color(0.92, 0.92, 0.9), Color(0.52, 0.57, 0.55)]
const IND_ROOF := [Color(0.62, 0.64, 0.66), Color(0.45, 0.5, 0.56), Color(0.7, 0.7, 0.68)]
const IND_DOOR := [Color(0.2, 0.32, 0.55), Color(0.38, 0.39, 0.41), Color(0.78, 0.58, 0.16), Color(0.6, 0.16, 0.12)]
const RURAL_WALL := [Color(0.94, 0.93, 0.88), Color(0.86, 0.8, 0.68), Color(0.76, 0.69, 0.58)]
const BARN := [Color(0.52, 0.2, 0.15), Color(0.46, 0.35, 0.25), Color(0.56, 0.54, 0.5)]
const DOOR_WOOD := [Color(0.36, 0.24, 0.15), Color(0.22, 0.32, 0.24), Color(0.3, 0.3, 0.32)]
const GREY := Color(0.62, 0.63, 0.64)
const DARK := Color(0.16, 0.16, 0.17)
const WHITE := Color(0.93, 0.93, 0.9)


static func pick(rng: RandomNumberGenerator, arr: Array) -> Color:
	return arr[rng.randi() % arr.size()]


# ------------------------------------------------------------------ geometry primitives

## Walls (and the top face) of a w × d box from y0 - sink to y0 + h, in the facade mesh.
## UV.x = variant * 1000 + metres along the walls (front face first, from its left corner),
## UV.y = metres above y0 + v0 (so an upper volume can go on with the floors below it).
static func block(md: MeshData, xf: Transform3D, centre: Vector3, w: float, d: float, h: float, style: int, col: Color,
		variant: int, top_style := S_ROOF_FLAT, top_col := Color(0.45, 0.45, 0.44), sink := SINK, v0 := 0.0, top := true) -> void:
	var c := Color(col.r, col.g, col.b, style / 20.0)
	var hx := w * 0.5
	var hz := d * 0.5
	var y_lo := centre.y - sink
	var y_hi := centre.y + h
	# corners seen from outside, counter-clockwise from the front-left: front (+Z), right (+X), back, left
	var ring := [Vector3(-hx, 0, hz), Vector3(hx, 0, hz), Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz)]
	var u := variant * 1000.0
	var nb := xf.basis
	for k in 4:
		var a: Vector3 = ring[k] + Vector3(centre.x, 0, centre.z)
		var b: Vector3 = ring[(k + 1) % 4] + Vector3(centre.x, 0, centre.z)
		var el := a.distance_to(b)
		var n := (nb * Vector3(a.z - b.z, 0, b.x - a.x)).normalized()
		var i := md.add_vertex(xf * Vector3(a.x, y_lo, a.z), n, Vector2(u, v0 - sink), c)
		md.add_vertex(xf * Vector3(b.x, y_lo, b.z), n, Vector2(u + el, v0 - sink), c)
		md.add_vertex(xf * Vector3(b.x, y_hi, b.z), n, Vector2(u + el, v0 + h), c)
		md.add_vertex(xf * Vector3(a.x, y_hi, a.z), n, Vector2(u, v0 + h), c)
		md.add_tri(i, i + 3, i + 2)
		md.add_tri(i, i + 2, i + 1)
		u += ceilf(el / 6.0) * 6.0 # keep window grids whole at the corners
	if top:
		var t := Color(top_col.r, top_col.g, top_col.b, top_style / 20.0)
		var up := (nb * Vector3.UP).normalized()
		var i := md.add_vertex(xf * Vector3(centre.x - hx, y_hi, centre.z - hz), up, Vector2(-hx, -hz), t)
		md.add_vertex(xf * Vector3(centre.x + hx, y_hi, centre.z - hz), up, Vector2(hx, -hz), t)
		md.add_vertex(xf * Vector3(centre.x + hx, y_hi, centre.z + hz), up, Vector2(hx, hz), t)
		md.add_vertex(xf * Vector3(centre.x - hx, y_hi, centre.z + hz), up, Vector2(-hx, hz), t)
		md.add_tri(i, i + 1, i + 2)
		md.add_tri(i, i + 2, i + 3)


## Pitched roof (ridge along X) on a w × d block whose eaves are at height y; the gable
## triangles use the wall style. Roof faces: UV.y = metres down the slope.
static func pitched_roof(md: MeshData, xf: Transform3D, centre: Vector3, w: float, d: float, rh: float, roof_style: int,
		roof_col: Color, wall_style: int, wall_col: Color, variant: int, wall_v: float, overhang := 0.45) -> void:
	var rc := Color(roof_col.r, roof_col.g, roof_col.b, roof_style / 20.0)
	var wc := Color(wall_col.r, wall_col.g, wall_col.b, wall_style / 20.0)
	var hx := w * 0.5 + overhang
	var hz := d * 0.5 + overhang
	var drop := rh * overhang / (d * 0.5)
	var c := centre
	var slope := Vector2(hz, rh + drop).length()
	for side: float in [-1.0, 1.0]:
		var n := (xf.basis * Vector3(0, hz, side * (rh + drop))).normalized()
		var r0 := xf * (c + Vector3(-hx, rh, 0))
		var r1 := xf * (c + Vector3(hx, rh, 0))
		var e0 := xf * (c + Vector3(-hx, -drop, side * hz))
		var e1 := xf * (c + Vector3(hx, -drop, side * hz))
		var i := md.add_vertex(r0, n, Vector2(0, 0), rc)
		md.add_vertex(r1, n, Vector2(2.0 * hx, 0), rc)
		md.add_vertex(e1, n, Vector2(2.0 * hx, slope), rc)
		md.add_vertex(e0, n, Vector2(0, slope), rc)
		PropMeshes.tri_facing(md, i, i + 1, i + 2, n)
		PropMeshes.tri_facing(md, i, i + 2, i + 3, n)
		# underside of the eaves
		var dn := -n
		var j := md.add_vertex(r0 - Vector3(0, 0.15, 0), dn, Vector2.ZERO, wc)
		md.add_vertex(r1 - Vector3(0, 0.15, 0), dn, Vector2.ZERO, wc)
		md.add_vertex(e1 - Vector3(0, 0.15, 0), dn, Vector2.ZERO, wc)
		md.add_vertex(e0 - Vector3(0, 0.15, 0), dn, Vector2.ZERO, wc)
		PropMeshes.tri_facing(md, j, j + 1, j + 2, dn)
		PropMeshes.tri_facing(md, j, j + 2, j + 3, dn)
	# gable triangles on the ±X walls
	for side: float in [-1.0, 1.0]:
		var n := (xf.basis * Vector3(side, 0, 0)).normalized()
		var x := c.x + side * w * 0.5
		var u := variant * 1000.0 + 500.0
		var i := md.add_vertex(xf * Vector3(x, c.y, c.z - d * 0.5), n, Vector2(u, wall_v), wc)
		md.add_vertex(xf * Vector3(x, c.y, c.z + d * 0.5), n, Vector2(u + d, wall_v), wc)
		md.add_vertex(xf * Vector3(x, c.y + rh, c.z), n, Vector2(u + d * 0.5, wall_v + rh), wc)
		PropMeshes.tri_facing(md, i, i + 1, i + 2, n)


## Detail box (every face the colour col; no bottom face).
static func dbox(md: MeshData, xf: Transform3D, size: Vector3, centre: Vector3, col: Color) -> void:
	var h := size * 0.5
	var c := centre
	var p := [c + Vector3(-h.x, -h.y, -h.z), c + Vector3(h.x, -h.y, -h.z), c + Vector3(h.x, h.y, -h.z), c + Vector3(-h.x, h.y, -h.z),
		c + Vector3(-h.x, -h.y, h.z), c + Vector3(h.x, -h.y, h.z), c + Vector3(h.x, h.y, h.z), c + Vector3(-h.x, h.y, h.z)]
	var faces := [[1, 0, 3, 2, Vector3(0, 0, -1)], [4, 5, 6, 7, Vector3(0, 0, 1)], [0, 4, 7, 3, Vector3(-1, 0, 0)],
		[5, 1, 2, 6, Vector3(1, 0, 0)], [7, 6, 2, 3, Vector3.UP]]
	for f in faces:
		var n: Vector3 = (xf.basis * (f[4] as Vector3)).normalized()
		var i := md.add_vertex(xf * (p[f[0]] as Vector3), n, Vector2.ZERO, col)
		md.add_vertex(xf * (p[f[1]] as Vector3), n, Vector2.ZERO, col)
		md.add_vertex(xf * (p[f[2]] as Vector3), n, Vector2.ZERO, col)
		md.add_vertex(xf * (p[f[3]] as Vector3), n, Vector2.ZERO, col)
		md.add_tri(i, i + 3, i + 2)
		md.add_tri(i, i + 2, i + 1)


static func dcyl(md: MeshData, xf: Transform3D, r: float, h: float, base: Vector3, col: Color, sides := 10, cap_r := -1.0) -> void:
	var cyl := PropMeshes.cylinder(r, h, sides, col, base, true, cap_r)
	for k in cyl.colors.size():
		cyl.colors[k] = col
	md.append(cyl, xf)


## Flat roof edge: a parapet ring (in the facade mesh, concrete) on top of a w × d volume at y.
static func parapet(md: MeshData, xf: Transform3D, centre: Vector3, w: float, d: float, y: float, col: Color, hgt := 0.9, t := 0.3) -> void:
	for spec in [[Vector3(0, 0, d * 0.5 - t * 0.5), w, t], [Vector3(0, 0, -d * 0.5 + t * 0.5), w, t],
			[Vector3(w * 0.5 - t * 0.5, 0, 0), t, d - 2.0 * t], [Vector3(-w * 0.5 + t * 0.5, 0, 0), t, d - 2.0 * t]]:
		var o: Vector3 = spec[0]
		block(md, xf, centre + o + Vector3(0, y, 0), spec[1], spec[2], hgt, S_CONCRETE, col, 0, S_CONCRETE, col, 0.0, 0.0)


## Roof units of a flat roof: HVAC boxes, a lift / stair housing, sometimes water tanks.
static func roof_units(set: BuildingSet, xf: Transform3D, w: float, d: float, y: float, rng: RandomNumberGenerator, housing := true) -> void:
	if housing and w > 10.0 and d > 8.0:
		block(set.facade, xf, Vector3(rng.randf_range(-w, w) * 0.2, y, rng.randf_range(-d, d) * 0.2), 3.2, 4.0, 3.0, S_CONCRETE, Color(0.78, 0.77, 0.74), 0, S_ROOF_FLAT, Color(0.4, 0.4, 0.4), 0.0)
	var n := clampi(int(w * d / 180.0), 1, 6)
	for k in n:
		var p := Vector3(rng.randf_range(-w * 0.35, w * 0.35), y + 0.7, rng.randf_range(-d * 0.35, d * 0.35))
		dbox(set.detail, xf, Vector3(2.2, 1.4, 1.6), p, Color(0.72, 0.73, 0.74))


# ------------------------------------------------------------------ building types

## Detached / terraced house: 1–2 floors, render (town) or rural plaster, tiled pitched roof,
## door, chimney, sometimes a garage.
static func house(set: BuildingSet, xf: Transform3D, rng: RandomNumberGenerator, rural := false) -> Vector2:
	var w := rng.randf_range(8.0, 12.0)
	var d := rng.randf_range(7.0, 9.5)
	var floors := 1 if rng.randf() < 0.35 else 2
	var h := floors * 3.0
	var style := S_RURAL if rural else S_PLASTER
	var col := pick(rng, RURAL_WALL if rural else PLASTER)
	var variant := rng.randi() % 8
	var roof := pick(rng, TILE)
	var rh := d * rng.randf_range(0.26, 0.36)
	block(set.facade, xf, Vector3.ZERO, w, d, h, style, col, variant, S_ROOF_FLAT, roof, SINK, 0.0, false)
	pitched_roof(set.facade, xf, Vector3(0, h, 0), w, d, rh, S_ROOF_TILE, roof, style, col, variant, h)
	var door := pick(rng, DOOR_WOOD)
	dbox(set.detail, xf, Vector3(1.0, 2.15, 0.12), Vector3(-w * 0.18, 1.07, d * 0.5 + 0.04), door)
	dbox(set.detail, xf, Vector3(1.8, 0.18, 1.0), Vector3(-w * 0.18, 0.09, d * 0.5 + 0.5), Color(0.7, 0.69, 0.66))
	dbox(set.detail, xf, Vector3(0.6, 1.8, 0.6), Vector3(w * 0.28, h + rh * 0.7, -d * 0.12), col * Color(0.9, 0.9, 0.9))
	var full := Vector3(w, h + rh, d)
	if rng.randf() < 0.3:
		var gx := w * 0.5 + 1.9
		block(set.facade, xf, Vector3(gx, 0, 0.6), 3.8, d - 1.2, 2.8, style, col, variant, S_ROOF_FLAT, pick(rng, FLAT_ROOF))
		dbox(set.detail, xf, Vector3(2.6, 2.2, 0.1), Vector3(gx, 1.1, d * 0.5 + 0.05 - 0.6 + 0.6), Color(0.85, 0.85, 0.84))
		full.x += 3.8
		set.add_hull(xf, Vector3(w + 3.8, h + rh * 0.5, d), col, "house", Vector3(1.9, 0, 0))
	else:
		set.add_hull(xf, Vector3(w, h + rh * 0.5, d), col, "house")
	set.count("rural_house" if rural else "house")
	return Vector2(full.x, full.z)


## Apartment block: 2–9 floors of render or brick, balconies on the street front (solid
## fronts, every second bay), flat roof with parapet and lift housing; shops on the ground floor
## along busy streets.
static func apartments(set: BuildingSet, xf: Transform3D, rng: RandomNumberGenerator, w: float, d: float, floors: int, shops := false) -> void:
	var brick := rng.randf() < 0.3
	var style := S_BRICK if brick else S_PLASTER
	var col := pick(rng, BRICK if brick else PLASTER)
	var variant := rng.randi() % 8
	var roof := pick(rng, FLAT_ROOF)
	var gh := 0.0
	if shops:
		gh = 4.3
		block(set.facade, xf, Vector3.ZERO, w, d, gh, S_SHOP, pick(rng, SHOP_WALL), rng.randi() % 6, S_ROOF_FLAT, roof, SINK, 0.0, false)
	var h := floors * 3.0
	block(set.facade, xf, Vector3(0, gh, 0), w, d, h, style, col, variant, S_ROOF_FLAT, roof, 0.05 if shops else SINK, 0.0)
	var top := gh + h
	parapet(set.facade, xf, Vector3.ZERO, w, d, top, Color(0.8, 0.79, 0.76) if not brick else Color(0.74, 0.72, 0.68))
	roof_units(set, xf, w, d, top, rng)
	# balconies in front of the windows of every second bay (the shader's window grid)
	var sp := 3.0 if brick else 3.1 + (variant % 3) * 0.3
	var bays := int(w / sp)
	var bal := Color(0.92, 0.91, 0.88) if not brick else Color(0.82, 0.8, 0.76)
	if variant % 3 == 2:
		bal = Color(0.36, 0.4, 0.42) # dark metal fronts
	var first := 1 if not shops else 0
	for b in range(variant % 2, bays, 2):
		var x := -w * 0.5 + (b + 0.5) * sp
		if absf(x) > w * 0.5 - 1.6:
			continue
		for f in range(first, floors):
			var y := gh + f * 3.0
			# slab and solid front in one box (front face only: the cheapest believable balcony)
			dbox(set.detail, xf, Vector3(2.6, 1.1, 1.3), Vector3(x, y + 0.5, d * 0.5 + 0.65), bal)
	# entrance canopy and door on the front
	dbox(set.detail, xf, Vector3(2.0, 2.4, 0.12), Vector3(0, 1.2, d * 0.5 + 0.06), Color(0.2, 0.22, 0.24))
	dbox(set.detail, xf, Vector3(3.2, 0.2, 1.6), Vector3(0, 2.9, d * 0.5 + 0.8), Color(0.75, 0.75, 0.73))
	set.add_hull(xf, Vector3(w, top, d), col, "apartments")
	set.count("apartments")


## Shops / commercial block: glazed shop fronts with fascia, awnings, offices or flats above,
## roof units; a single-storey supermarket gets a roof sign.
static func shops(set: BuildingSet, xf: Transform3D, rng: RandomNumberGenerator, w: float, d: float, floors: int) -> void:
	var col := pick(rng, SHOP_WALL)
	var variant := rng.randi() % 6
	var roof := pick(rng, FLAT_ROOF)
	var h := 4.3 + maxi(floors - 1, 0) * 3.2
	block(set.facade, xf, Vector3.ZERO, w, d, h, S_SHOP, col, variant, S_ROOF_FLAT, roof)
	parapet(set.facade, xf, Vector3.ZERO, w, d, h, col * Color(0.92, 0.92, 0.92), 0.8)
	roof_units(set, xf, w, d, h, rng, floors > 2)
	var awning: Color = FASCIA[variant] * Color(0.85, 0.85, 0.85)
	var n := maxi(int(w / 9.0), 1)
	for k in n:
		var x := -w * 0.5 + (k + 0.5) * w / n
		dbox(set.detail, xf, Vector3(w / n - 1.2, 0.18, 1.7), Vector3(x, 3.3, d * 0.5 + 0.85), awning)
	if floors == 1 and w > 25.0:
		dbox(set.detail, xf, Vector3(minf(w * 0.5, 18.0), 2.4, 0.3), Vector3(0, h + 2.2, d * 0.5 - 1.0), FASCIA[variant])
		for x: float in [-4.0, 4.0]:
			dbox(set.detail, xf, Vector3(0.2, 1.6, 0.2), Vector3(x, h + 0.8, d * 0.5 - 1.0), GREY)
	set.add_hull(xf, Vector3(w, h, d), col, "shops")
	set.count("shops")


## Office building: curtain wall, a podium and a set-back tower, mechanical floor on top.
static func office(set: BuildingSet, xf: Transform3D, rng: RandomNumberGenerator, w: float, d: float, h: float) -> void:
	var clad := pick(rng, OFFICE_CLAD)
	var variant := rng.randi() % 4
	var roof := pick(rng, FLAT_ROOF)
	var podium := 7.2 if h > 30.0 else 0.0
	if podium > 0.0:
		block(set.facade, xf, Vector3.ZERO, w, d, podium, S_OFFICE, clad, variant, S_ROOF_FLAT, roof)
		parapet(set.facade, xf, Vector3.ZERO, w, d, podium, clad, 1.1)
	var tw := w * (0.75 if podium > 0.0 else 1.0)
	var td := d * (0.75 if podium > 0.0 else 1.0)
	block(set.facade, xf, Vector3(0, podium, 0), tw, td, h - podium, S_OFFICE, clad, variant, S_ROOF_FLAT, roof, 0.05 if podium > 0.0 else SINK, podium)
	block(set.facade, xf, Vector3(0, h, 0), tw * 0.6, td * 0.6, 3.6, S_CONCRETE, Color(0.7, 0.71, 0.72), 0, S_ROOF_FLAT, roof, 0.0)
	roof_units(set, xf, tw, td, h, rng, false)
	dbox(set.detail, xf, Vector3(w * 0.4, 0.3, 3.0), Vector3(0, 3.6, d * 0.5 + 1.5), Color(0.82, 0.83, 0.84))
	set.add_hull(xf, Vector3(w, h, d), clad, "office")
	set.count("office")


## Warehouse / factory: metal cladding with a concrete plinth, shallow metal roof, loading doors
## with a canopy and dock bumpers on the front, an office annex at one end; some have a silo or a
## chimney.
static func warehouse(set: BuildingSet, xf: Transform3D, rng: RandomNumberGenerator, w: float, d: float) -> void:
	var clad := pick(rng, IND_CLAD)
	var variant := rng.randi() % 4
	var roof := pick(rng, IND_ROOF)
	var h := rng.randf_range(7.5, 12.0)
	block(set.facade, xf, Vector3.ZERO, w, d, h, S_INDUSTRIAL, clad, variant, S_ROOF_FLAT, roof, SINK, 0.0, false)
	pitched_roof(set.facade, xf, Vector3(0, h, 0), w, d, d * 0.07, S_ROOF_METAL, roof, S_INDUSTRIAL, clad, variant, h, 0.3)
	var door := pick(rng, IND_DOOR)
	var n := clampi(int(w / 14.0), 1, 8)
	for k in n:
		var x := -w * 0.5 + (k + 0.5) * w / n
		block(set.facade, xf, Vector3(x, 0, d * 0.5 + 0.08), 4.2, 0.16, 4.8, S_DOOR, door, 0, S_ROOF_FLAT, door, 0.2, 0.0, false)
		dbox(set.detail, xf, Vector3(0.3, 0.6, 0.25), Vector3(x - 1.6, 0.9, d * 0.5 + 0.2), DARK)
		dbox(set.detail, xf, Vector3(0.3, 0.6, 0.25), Vector3(x + 1.6, 0.9, d * 0.5 + 0.2), DARK)
	dbox(set.detail, xf, Vector3(w - 4.0, 0.3, 3.2), Vector3(0, 5.6, d * 0.5 + 1.6), Color(0.7, 0.71, 0.72))
	# office annex
	var ow := minf(14.0, w * 0.3)
	var side := 1.0 if variant % 2 == 0 else -1.0
	block(set.facade, xf, Vector3(side * (w * 0.5 + ow * 0.5), 0, d * 0.25), ow, d * 0.5, 7.0, S_PLASTER if variant < 2 else S_CONCRETE,
		Color(0.86, 0.86, 0.84), variant, S_ROOF_FLAT, Color(0.45, 0.45, 0.44))
	var extra := 0.0
	if variant == 3:
		dcyl(set.detail, xf, 2.6, 16.0, Vector3(-side * (w * 0.5 + 3.5), 0, -d * 0.25), Color(0.78, 0.79, 0.8), 12)
		extra = 6.0
	elif variant == 2 and w > 40.0:
		dcyl(set.detail, xf, 0.9, h + 14.0, Vector3(-side * w * 0.3, 0, -d * 0.3), Color(0.6, 0.55, 0.5), 8, 0.7)
	set.add_hull(xf, Vector3(w + ow + extra, h, d), clad, "warehouse", Vector3(side * (ow - extra) * 0.5, 0, 0))
	set.count("warehouse")


## Farmstead: farmhouse, a timber barn with a big door and a metal or tiled roof, a shed, and
## often a grain silo.
static func farm(set: BuildingSet, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	house(set, xf, rng, true)
	var bw := rng.randf_range(14.0, 22.0)
	var bd := rng.randf_range(10.0, 14.0)
	var bh := rng.randf_range(5.0, 7.0)
	var wood := pick(rng, BARN)
	var bx := Transform3D(xf.basis.rotated(xf.basis.y.normalized(), PI * 0.5 * (rng.randi() % 2)), xf * Vector3(rng.randf_range(16.0, 22.0), 0, rng.randf_range(-8.0, 8.0)))
	var metal_roof := rng.randf() < 0.5
	var roof := pick(rng, IND_ROOF) if metal_roof else pick(rng, TILE)
	block(set.facade, bx, Vector3.ZERO, bw, bd, bh, S_WOOD, wood, 0, S_ROOF_FLAT, roof, SINK, 0.0, false)
	pitched_roof(set.facade, bx, Vector3(0, bh, 0), bw, bd, bd * 0.32, S_ROOF_METAL if metal_roof else S_ROOF_TILE, roof, S_WOOD, wood, 0, bh)
	dbox(set.detail, bx, Vector3(4.0, 4.2, 0.15), Vector3(0, 2.1, bd * 0.5 + 0.06), wood * Color(0.75, 0.75, 0.75))
	set.add_hull(bx, Vector3(bw, bh + bd * 0.16, bd), wood, "barn")
	set.count("barn")
	var sx := Transform3D(xf.basis, xf * Vector3(rng.randf_range(-20.0, -14.0), 0, rng.randf_range(-6.0, 6.0)))
	block(set.facade, sx, Vector3.ZERO, 6.0, 4.5, 2.8, S_WOOD, pick(rng, BARN), 0, S_ROOF_METAL, pick(rng, IND_ROOF))
	set.add_hull(sx, Vector3(6.0, 2.8, 4.5), wood, "shed")
	if rng.randf() < 0.6:
		var sp := bx * Vector3(bw * 0.5 + 4.0, 0, -bd * 0.2)
		var silo := Transform3D(Basis(), sp)
		dcyl(set.detail, silo, 2.4, 11.0, Vector3.ZERO, Color(0.76, 0.77, 0.78), 12, 0.6)
		set.add_hull(silo, Vector3(4.8, 11.0, 4.8), Color(0.76, 0.77, 0.78), "silo")


## The facade material (one per world, its night glow driven with the other night materials).
static func facade_material(mats: WorldMaterials) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://materials/world/facade.gdshader")
	m.set_shader_parameter("grain_tex", mats.grain)
	mats.night_materials.append(m)
	return m
