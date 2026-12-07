## Procedural alpine buildings for the town plots of the Swiss map (no imported models, no
## placeholder cubes): chalets with a stone ground floor, timber upper floors, deep eaves and
## balconies; rendered stone houses; apartment blocks; hotels; shops with glass fronts and awnings;
## restaurants with a terrace; workshops, barns, farms, warehouses and industry with a chimney and
## silos; fuel stations and a truck stop with a canopy high enough for a truck.
##
## Real sizes, against the truck (16.5 m long, 2.55 m wide, about 4 m tall): a storey is 2.8 m
## (3.2 m for shops), a chalet is 11-14 m wide and 10-13 m to the ridge, a hotel 30-40 m long and
## five storeys, a warehouse 40-64 m long and 10 m tall, a fuel canopy 5.2 m clear (6.2 m at the
## truck stop).
##
## Everything of one sector is ONE mesh with ONE material (alpine_building.gdshader): the vertex
## colour holds the base colour, its alpha the surface type (plaster, timber, stone, metal, roof,
## shop front, plain; with or without windows), the UVs are metres on the surface (the shader draws
## windows, shutters, boards, stone courses, ribs and roof tiles from them). Runs on the worker
## thread with the town planner; collision is one box per building body.
class_name AlpineBuildings
extends RefCounted

## surface types (vertex colour alpha × 10)
const T_PLASTER := 0
const T_TIMBER := 1
const T_STONE := 2
const T_METAL := 3
const T_ROOF := 4
const T_SHOP := 5
const T_PLAIN := 6
const T_PLASTER_BLANK := 7
const T_TIMBER_BLANK := 8
const T_STONE_BLANK := 9

const STOREY := 2.8
const WIN_SPACING := {T_PLASTER: 3.0, T_TIMBER: 2.6, T_STONE: 3.0, T_SHOP: 2.6}

const PLASTER := [Color(0.93, 0.91, 0.86), Color(0.94, 0.88, 0.74), Color(0.93, 0.86, 0.62), Color(0.9, 0.79, 0.72), Color(0.84, 0.84, 0.81), Color(0.86, 0.9, 0.84)]
const TIMBER := [Color(0.36, 0.22, 0.12), Color(0.46, 0.29, 0.15), Color(0.3, 0.22, 0.16), Color(0.52, 0.36, 0.2)]
const STONE := [Color(0.62, 0.6, 0.56), Color(0.56, 0.55, 0.53), Color(0.66, 0.62, 0.55)]
const ROOFS := [Color(0.28, 0.29, 0.31), Color(0.3, 0.21, 0.16), Color(0.48, 0.22, 0.15), Color(0.21, 0.21, 0.23), Color(0.36, 0.33, 0.3)]
const METAL := [Color(0.55, 0.6, 0.64), Color(0.32, 0.43, 0.35), Color(0.84, 0.85, 0.85), Color(0.52, 0.27, 0.2), Color(0.7, 0.68, 0.62)]
const AWNINGS := [Color(0.72, 0.12, 0.1), Color(0.12, 0.35, 0.22), Color(0.15, 0.25, 0.5), Color(0.85, 0.6, 0.1)]

var md := MeshData.new()
var boxes := [] ## [Transform3D, size Vector3] collision boxes (sector local)
var counts := {} ## kind -> buildings made
var rng := RandomNumberGenerator.new()
var _xf := Transform3D.IDENTITY ## current building: local -> sector


func _init() -> void:
	md.use_colors = true


## Footprint (width along the front, depth) of a plot for a building of this kind, in metres.
static func footprint(kind: String, r: RandomNumberGenerator) -> Vector2:
	match kind:
		"chalet":
			return Vector2(r.randf_range(11.0, 14.0), r.randf_range(9.5, 12.0))
		"chalet_big":
			return Vector2(r.randf_range(16.0, 20.0), r.randf_range(12.0, 15.0))
		"house":
			return Vector2(r.randf_range(9.0, 12.0), r.randf_range(8.0, 10.0))
		"apartments":
			return Vector2(r.randf_range(24.0, 32.0), r.randf_range(12.0, 15.0))
		"hotel":
			return Vector2(r.randf_range(30.0, 40.0), r.randf_range(14.0, 18.0))
		"shop":
			return Vector2(r.randf_range(14.0, 22.0), r.randf_range(11.0, 14.0))
		"restaurant":
			return Vector2(r.randf_range(15.0, 19.0), r.randf_range(15.0, 18.0))
		"workshop":
			return Vector2(r.randf_range(20.0, 28.0), r.randf_range(15.0, 20.0))
		"warehouse":
			return Vector2(r.randf_range(40.0, 64.0), r.randf_range(24.0, 34.0))
		"industrial":
			return Vector2(r.randf_range(46.0, 64.0), r.randf_range(32.0, 42.0))
		"barn":
			return Vector2(r.randf_range(18.0, 24.0), r.randf_range(11.0, 14.0))
		"farm":
			return Vector2(60.0, 40.0)
		"fuel":
			return Vector2(40.0, 30.0)
		"truck_stop":
			return Vector2(64.0, 44.0)
	return Vector2(12.0, 10.0)


## The buildings of a town layout (every plot), into one mesh and its collision boxes.
static func build_layout(set: TownLayout, seed_v: int) -> void:
	var b := AlpineBuildings.new()
	b.rng.seed = seed_v
	for lot in set.lots:
		b.build_lot(lot[0], lot[1] * 2.0, lot[2], str(lot[3]), float(lot[4]), float(lot[5]))
	set.buildings = b.md
	set.boxes = b.boxes
	set.building_counts = b.counts


func build_lot(p: Vector2, fp: Vector2, yaw: float, kind: String, lo: float, hi: float) -> void:
	var floor_y := hi + 0.15
	_xf = Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, floor_y, p.y))
	var base := lo - floor_y - 0.6 # (negative) down to below the lowest ground: the plinth
	counts[kind] = int(counts.get(kind, 0)) + 1
	match kind:
		"chalet":
			_chalet(fp.x, fp.y, rng.randi_range(2, 3), base, false)
		"chalet_big":
			_chalet(fp.x, fp.y, rng.randi_range(3, 4), base, true)
		"house":
			_house(fp.x, fp.y, base)
		"apartments":
			_apartments(fp.x, fp.y, base)
		"hotel":
			_hotel(fp.x, fp.y, base)
		"shop":
			_shop(fp.x, fp.y, base)
		"restaurant":
			_restaurant(fp.x, fp.y, base)
		"workshop":
			_shed(fp.x, fp.y, base, 6.5, 10.0, false)
		"warehouse":
			_shed(fp.x, fp.y, base, 10.0, 5.0, true)
		"industrial":
			_industrial(fp.x, fp.y, base)
		"barn":
			_barn(fp.x, fp.y, base)
		"farm":
			_farm(fp.x, fp.y, base)
		"fuel":
			_fuel(fp.x, fp.y, base, false)
		"truck_stop":
			_fuel(fp.x, fp.y, base, true)


# ------------------------------------------------------------------ building types

## Chalet: stone (or rendered) ground floor, timber storeys above, gable to the front with deep
## eaves, a balcony across the front on every upper floor, shutters, a chimney.
func _chalet(w: float, d: float, floors: int, base: float, big: bool) -> void:
	var stone := rng.randf() < 0.6
	var wall0: int = T_STONE if stone else T_PLASTER
	var c0: Color = STONE.pick_random() if stone else PLASTER.pick_random()
	var ct: Color = TIMBER.pick_random()
	var hx := w * 0.5
	var hz := d * 0.5
	_plinth(hx, hz, base, c0 if stone else STONE[0])
	_walls(hx, hz, 0.0, STOREY, wall0, c0)
	var top := STOREY * floors
	_walls(hx, hz, STOREY, top, T_TIMBER, ct)
	var ang := deg_to_rad(rng.randf_range(22.0, 27.0))
	# gable to the front: the ridge runs front to back (along z), the eaves along the sides
	_roof(hx, hz, top, ang, 1.1, 1.5, true, ROOFS.pick_random(), T_TIMBER, ct)
	for f in range(1, floors):
		_balcony(Vector3(0, STOREY * f, hz), w - 0.4, 1.5, ct)
	if big:
		for f in range(1, floors):
			_balcony_side(hx, STOREY * f, d - 2.0, 1.3, ct)
	_chimney(Vector3(hx * 0.45, 0, -hz * 0.3), top + hx * tan(ang) * 0.6 + 1.2, c0 if stone else STONE[1])
	_box_collision(Vector3(0, (base + top) * 0.5, 0), Vector3(w, top - base, d))


## Village house: rendered walls on a stone base, steeper roof, eaves to the front.
func _house(w: float, d: float, base: float) -> void:
	var c: Color = PLASTER.pick_random()
	var hx := w * 0.5
	var hz := d * 0.5
	_plinth(hx, hz, base, STONE.pick_random())
	var top := STOREY * 2 + 0.3
	_walls(hx, hz, 0.0, top, T_PLASTER, c)
	var ang := deg_to_rad(rng.randf_range(32.0, 40.0))
	_roof(hz, hx, top, ang, 0.7, 0.6, false, ROOFS.pick_random(), T_PLASTER, c)
	_chimney(Vector3(-hx * 0.5, 0, 0), top + hz * tan(ang) + 0.8, STONE[1])
	_box_collision(Vector3(0, (base + top) * 0.5, 0), Vector3(w, top - base, d))


## Apartment block: four rendered storeys, low roof, a row of balconies at the front.
func _apartments(w: float, d: float, base: float) -> void:
	var c: Color = PLASTER.pick_random()
	var ct: Color = TIMBER.pick_random()
	var hx := w * 0.5
	var hz := d * 0.5
	var floors := rng.randi_range(3, 4)
	_plinth(hx, hz, base, STONE[1])
	var top := STOREY * floors + 0.2
	_walls(hx, hz, 0.0, top, T_PLASTER, c)
	_roof(hz, hx, top, deg_to_rad(20.0), 1.0, 0.9, false, ROOFS.pick_random(), T_PLASTER, c)
	var n := int(w / 6.5)
	for f in range(1, floors):
		for i in n:
			var x := -hx + (i + 0.5) * w / n
			_balcony(Vector3(x, STOREY * f, hz), w / n - 1.6, 1.3, ct)
	_box_collision(Vector3(0, (base + top) * 0.5, 0), Vector3(w, top - base, d))


## Hotel: four rendered storeys and a timber top floor, balconies on every floor, a sign board.
func _hotel(w: float, d: float, base: float) -> void:
	var c: Color = PLASTER.pick_random()
	var ct: Color = TIMBER.pick_random()
	var hx := w * 0.5
	var hz := d * 0.5
	_plinth(hx, hz, base, STONE[0])
	_walls(hx, hz, 0.0, STOREY * 4, T_PLASTER, c)
	var top := STOREY * 5
	_walls(hx, hz, STOREY * 4, top, T_TIMBER, ct)
	_roof(hz, hx, top, deg_to_rad(24.0), 1.4, 1.2, false, ROOFS.pick_random(), T_TIMBER, ct)
	for f in range(1, 5):
		_balcony(Vector3(0, STOREY * f, hz), w - 2.0, 1.6, ct)
	# the name board above the entrance (plain colour; no text)
	_box(Vector3(0, STOREY * 0.8 + 2.6, hz + 0.2), Vector3(minf(w * 0.4, 12.0), 1.1, 0.25), T_PLAIN, Color(0.55, 0.12, 0.1))
	_box(Vector3(0, 2.9, hz + 1.6), Vector3(6.0, 0.25, 3.2), T_PLAIN, ct) # entrance canopy
	_box_collision(Vector3(0, (base + top) * 0.5, 0), Vector3(w, top - base, d))


## Shop: glass shop front on a tall ground floor, rendered storeys above, an awning.
func _shop(w: float, d: float, base: float) -> void:
	var c: Color = PLASTER.pick_random()
	var hx := w * 0.5
	var hz := d * 0.5
	var floors := rng.randi_range(2, 3)
	_plinth(hx, hz, base, STONE[1])
	var g := 3.2
	_wall_quad(Vector2(-hx, hz), Vector2(hx, hz), 0.0, g, T_SHOP, c) # front
	_wall_quad(Vector2(hx, hz), Vector2(hx, -hz), 0.0, g, T_PLASTER_BLANK, c)
	_wall_quad(Vector2(hx, -hz), Vector2(-hx, -hz), 0.0, g, T_PLASTER_BLANK, c)
	_wall_quad(Vector2(-hx, -hz), Vector2(-hx, hz), 0.0, g, T_PLASTER_BLANK, c)
	var top := g + STOREY * (floors - 1)
	_walls(hx, hz, g, top, T_PLASTER, c, g - STOREY)
	_roof(hz, hx, top, deg_to_rad(26.0), 0.9, 0.7, false, ROOFS.pick_random(), T_PLASTER, c)
	# awning over the shop front, sloping down to the street
	var aw: Color = AWNINGS.pick_random()
	_slab(Vector3(-hx + 0.3, g - 0.2, hz), Vector3(hx - 0.3, g - 0.2, hz), Vector3(hx - 0.3, g - 0.8, hz + 1.8), Vector3(-hx + 0.3, g - 0.8, hz + 1.8), aw)
	_box_collision(Vector3(0, (base + top) * 0.5, 0), Vector3(w, top - base, d))


## Restaurant: a chalet with a timber terrace in front.
func _restaurant(w: float, d: float, base: float) -> void:
	var dd := d - 4.5
	var ct: Color = TIMBER.pick_random()
	var hx := w * 0.5
	var hz := dd * 0.5
	var z0 := -2.25
	var saved := _xf
	_xf = _xf * Transform3D(Basis(), Vector3(0, 0, z0))
	_plinth(hx, hz, base, STONE[0])
	_walls(hx, hz, 0.0, STOREY, T_PLASTER, PLASTER[0])
	_walls(hx, hz, STOREY, STOREY * 2, T_TIMBER, ct)
	_roof(hx, hz, STOREY * 2, deg_to_rad(25.0), 1.2, 1.6, true, ROOFS.pick_random(), T_TIMBER, ct)
	_balcony(Vector3(0, STOREY, hz), w - 0.4, 1.4, ct)
	_xf = saved
	# terrace: a deck on posts in front, with a railing and two parasols
	var tz0 := z0 + hz
	_box(Vector3(0, 0.15, tz0 + 2.25), Vector3(w - 1.0, 0.3, 4.5), T_PLAIN, ct)
	_box(Vector3(0, base * 0.5, tz0 + 2.25), Vector3(w - 1.4, -base, 4.1), T_STONE_BLANK, STONE[0])
	_rail(Vector3(-hx + 0.5, 0.3, tz0 + 4.5), Vector3(hx - 0.5, 0.3, tz0 + 4.5), ct)
	for x in [-w * 0.22, w * 0.22]:
		_box(Vector3(x, 1.4, tz0 + 2.3), Vector3(0.08, 2.2, 0.08), T_PLAIN, Color(0.8, 0.8, 0.8))
		_cone(Vector3(x, 2.5, tz0 + 2.3), 1.6, 0.5, AWNINGS.pick_random())
	_box_collision(Vector3(0, (base + STOREY * 2) * 0.5, z0), Vector3(w, STOREY * 2 - base, dd))


## Workshop or warehouse: a metal hall with a low roof and big doors at the front.
func _shed(w: float, d: float, base: float, h: float, roof_deg: float, docks: bool) -> void:
	var c: Color = METAL.pick_random()
	var hx := w * 0.5
	var hz := d * 0.5
	_plinth(hx, hz, base, Color(0.6, 0.6, 0.58))
	_walls(hx, hz, 0.0, h, T_METAL, c)
	_roof(hx, hz, h, deg_to_rad(roof_deg), 0.4, 0.4, true, Color(0.42, 0.44, 0.46), T_METAL, c)
	var n := int(w / (8.0 if docks else 7.0))
	for i in n:
		var x := -hx + (i + 0.5) * w / n
		var dw := 3.6 if docks else 4.2
		var dh := 4.2 if docks else 4.6
		_box(Vector3(x, dh * 0.5, hz + 0.03), Vector3(dw, dh, 0.08), T_PLAIN, Color(0.24, 0.25, 0.26))
		if docks:
			_box(Vector3(x, 0.6, hz + 1.0), Vector3(dw + 0.8, 1.2, 2.0), T_PLAIN, Color(0.5, 0.5, 0.48))
	# a small office at one end
	_box(Vector3(-hx + 4.0, 1.6, hz + 3.0), Vector3(7.0, 3.2, 6.0), T_PLASTER, PLASTER[4])
	_box(Vector3(-hx + 4.0, 3.3, hz + 3.0), Vector3(7.6, 0.25, 6.6), T_PLAIN, Color(0.3, 0.3, 0.32))
	_box_collision(Vector3(0, (base + h) * 0.5, 0), Vector3(w, h - base, d))
	_box_collision(Vector3(-hx + 4.0, 1.6, hz + 3.0), Vector3(7.0, 3.2, 6.0))


## Factory: a high hall, a chimney and silos.
func _industrial(w: float, d: float, base: float) -> void:
	_shed(w - 10.0, d, base, 12.0, 6.0, true)
	var hx := w * 0.5
	_prism(Vector3(hx - 3.0, base, -d * 0.25), 1.6, 1.1, 32.0 - base, 10, Color(0.6, 0.55, 0.5), T_STONE_BLANK)
	_box(Vector3(hx - 3.0, 31.0, -d * 0.25), Vector3(2.0, 0.6, 2.0), T_PLAIN, Color(0.7, 0.2, 0.15))
	for k in 2:
		var z := d * 0.25 - k * 7.5
		_prism(Vector3(hx - 3.0, base, z), 3.0, 3.0, 17.0 - base, 12, Color(0.78, 0.79, 0.8), T_METAL)
		_cone(Vector3(hx - 3.0, 17.0, z), 3.1, 1.5, Color(0.6, 0.61, 0.62))
		_box_collision(Vector3(hx - 3.0, (base + 17.0) * 0.5, z), Vector3(6.0, 17.0 - base, 6.0))
	_box_collision(Vector3(hx - 3.0, (base + 32.0) * 0.5, -d * 0.25), Vector3(3.2, 32.0 - base, 3.2))


## Barn: timber on a stone base, a big roof, a large door.
func _barn(w: float, d: float, base: float) -> void:
	var ct: Color = TIMBER.pick_random()
	var hx := w * 0.5
	var hz := d * 0.5
	_plinth(hx, hz, base, STONE[2])
	_walls(hx, hz, 0.0, 1.4, T_STONE_BLANK, STONE[2])
	_walls(hx, hz, 1.4, 5.5, T_TIMBER_BLANK, ct)
	_roof(hz, hx, 5.5, deg_to_rad(30.0), 1.0, 0.8, false, ROOFS.pick_random(), T_TIMBER_BLANK, ct)
	_box(Vector3(0, 1.9, hz + 0.04), Vector3(4.0, 3.8, 0.1), T_PLAIN, ct.darkened(0.35))
	_box_collision(Vector3(0, (base + 5.5) * 0.5, 0), Vector3(w, 5.5 - base, d))


## Farm: a chalet and a barn on one farmyard.
func _farm(w: float, d: float, base: float) -> void:
	var saved := _xf
	_xf = saved * Transform3D(Basis(), Vector3(-w * 0.25, 0, d * 0.12))
	_chalet(13.0, 11.0, 2, base, false)
	_xf = saved * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(w * 0.22, 0, -d * 0.05))
	_barn(24.0, 13.0, base)
	_xf = saved


## Fuel station (or the truck stop): a canopy on pillars over the pump islands, the shop, a
## price pylon. Clear height 5.2 m (6.2 m at the truck stop) above the forecourt.
func _fuel(w: float, d: float, base: float, trucks: bool) -> void:
	var cw := 28.0 if trucks else 18.0
	var cd := 16.0 if trucks else 12.0
	var clear := 6.2 if trucks else 5.2
	var cz := d * 0.5 - cd * 0.5 - 3.0
	var brand := Color(0.85, 0.12, 0.1) if trucks else Color(0.1, 0.38, 0.7)
	# forecourt slab (concrete, follows the floor; its edge hides the step to the ground)
	_box(Vector3(0, -0.15 + base * 0.5, cz), Vector3(cw + 10.0, -base + 0.3, cd + 8.0), T_PLAIN, Color(0.5, 0.5, 0.49))
	_box(Vector3(0, clear + 0.45, cz), Vector3(cw, 0.9, cd), T_PLAIN, Color(0.92, 0.92, 0.9))
	_box(Vector3(0, clear + 0.45, cz + cd * 0.5 + 0.02), Vector3(cw, 0.5, 0.06), T_PLAIN, brand)
	_box(Vector3(0, clear + 0.45, cz - cd * 0.5 - 0.02), Vector3(cw, 0.5, 0.06), T_PLAIN, brand)
	var islands := 3 if trucks else 2
	for i in islands:
		var x := -cw * 0.5 + (i + 0.5) * cw / islands
		_box(Vector3(x, clear * 0.5, cz), Vector3(0.5, clear, 0.5), T_PLAIN, Color(0.85, 0.85, 0.85))
		_box_collision(Vector3(x, clear * 0.5, cz), Vector3(0.5, clear, 0.5))
		_box(Vector3(x, 0.12, cz), Vector3(1.4, 0.24, cd * 0.55), T_PLAIN, Color(0.75, 0.74, 0.7))
		for z in [-cd * 0.15, cd * 0.15]:
			_box(Vector3(x, 0.95, cz + z), Vector3(0.7, 1.6, 0.45), T_PLAIN, brand)
			_box(Vector3(x, 1.3, cz + z), Vector3(0.72, 0.5, 0.47), T_PLAIN, Color(0.15, 0.15, 0.16))
	# the shop (and restaurant) behind the forecourt
	var sw := 24.0 if trucks else 14.0
	var sd := 12.0 if trucks else 9.0
	var sz := cz - cd * 0.5 - 4.0 - sd * 0.5
	var saved := _xf
	_xf = _xf * Transform3D(Basis(), Vector3(0, 0, sz))
	_plinth(sw * 0.5, sd * 0.5, base, STONE[1])
	_wall_quad(Vector2(-sw * 0.5, sd * 0.5), Vector2(sw * 0.5, sd * 0.5), 0.0, 3.6, T_SHOP, PLASTER[0])
	_wall_quad(Vector2(sw * 0.5, sd * 0.5), Vector2(sw * 0.5, -sd * 0.5), 0.0, 3.6, T_PLASTER_BLANK, PLASTER[0])
	_wall_quad(Vector2(sw * 0.5, -sd * 0.5), Vector2(-sw * 0.5, -sd * 0.5), 0.0, 3.6, T_PLASTER_BLANK, PLASTER[0])
	_wall_quad(Vector2(-sw * 0.5, -sd * 0.5), Vector2(-sw * 0.5, sd * 0.5), 0.0, 3.6, T_PLASTER_BLANK, PLASTER[0])
	if trucks:
		_walls(sw * 0.5, sd * 0.5, 3.6, 3.6 + STOREY, T_TIMBER, TIMBER[1])
		_roof(sd * 0.5, sw * 0.5, 3.6 + STOREY, deg_to_rad(22.0), 1.2, 1.0, false, ROOFS[0], T_TIMBER, TIMBER[1])
	else:
		_box(Vector3(0, 3.75, 0), Vector3(sw + 0.6, 0.3, sd + 0.6), T_PLAIN, Color(0.3, 0.3, 0.32))
	_box(Vector3(0, 3.0, sd * 0.5 + 0.1), Vector3(sw * 0.5, 0.7, 0.12), T_PLAIN, brand)
	_xf = saved
	var top := 3.6 + (STOREY if trucks else 0.0)
	_box_collision(Vector3(0, (base + top) * 0.5, sz), Vector3(sw, top - base, sd))
	# price pylon at the road
	var px := w * 0.5 - 2.0
	var pz := d * 0.5 - 1.0
	_box(Vector3(px, 3.5 + base * 0.0, pz), Vector3(1.6, 7.0, 0.4), T_PLAIN, brand)
	_box(Vector3(px, 5.2, pz), Vector3(1.4, 2.6, 0.42), T_PLAIN, Color(0.95, 0.95, 0.95))
	_box_collision(Vector3(px, 3.5, pz), Vector3(1.6, 7.0, 0.4))


# ------------------------------------------------------------------ parts

## Four walls of a box [-hx, hx] × [-hz, hz] from y0 to y1 (the floor at 0). `uv0` shifts the
## window rows (so a shop's tall ground floor keeps the upper windows in their storeys).
func _walls(hx: float, hz: float, y0: float, y1: float, type: int, c: Color, uv0 := 0.0) -> void:
	_wall_quad(Vector2(-hx, hz), Vector2(hx, hz), y0, y1, type, c, uv0)
	_wall_quad(Vector2(hx, hz), Vector2(hx, -hz), y0, y1, type, c, uv0)
	_wall_quad(Vector2(hx, -hz), Vector2(-hx, -hz), y0, y1, type, c, uv0)
	_wall_quad(Vector2(-hx, -hz), Vector2(-hx, hz), y0, y1, type, c, uv0)


## One wall from a to b (x, z; the outside is on the left of a -> b seen from above, i.e. the
## walls go clockwise round the building seen from below… counter-clockwise from above).
func _wall_quad(a: Vector2, b: Vector2, y0: float, y1: float, type: int, c: Color, uv0 := 0.0) -> void:
	var len := a.distance_to(b)
	var sp: float = WIN_SPACING.get(type, 3.0)
	var u0 := (sp - fmod(len, sp)) * 0.5 # windows centred on the wall
	var col := _col(c, type)
	_quad(Vector3(a.x, y0, a.y), Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), Vector3(b.x, y0, b.y),
		Vector2(u0, y0 - uv0), Vector2(u0, y1 - uv0), Vector2(u0 + len, y1 - uv0), Vector2(u0 + len, y0 - uv0), col)


## Stone base under the floor, down to below the lowest ground of the plot.
func _plinth(hx: float, hz: float, base: float, c: Color) -> void:
	if base > -0.05:
		return
	_walls(hx + 0.05, hz + 0.05, base, 0.0, T_STONE_BLANK, c)


## Gable roof over [-hx, hx] × [-hz, hz]: eaves at height e, slope ang; ridge along z when
## `ridge_z`, along x otherwise (then hx is the half depth across the slopes and hz the half
## length along the ridge, in the rotated frame). Overhang o_side at the eaves, o_gable at the
## gables. The gable triangles take the wall type `gtype` and colour `gc`.
func _roof(hx: float, hz: float, e: float, ang: float, o_side: float, o_gable: float, ridge_z: bool, rc: Color, gtype: int, gc: Color) -> void:
	var saved := _xf
	if not ridge_z:
		_xf = _xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	var t := tan(ang)
	var r := e + hx * t
	var ex := hx + o_side
	var ee := e - o_side * t
	var lz := hz + o_gable
	var roof_c := _col(rc, T_ROOF)
	var under := _col(Color(0.42, 0.3, 0.2), T_PLAIN)
	var slope := sqrt(ex * ex + (r - ee) * (r - ee))
	for side in [-1.0, 1.0]:
		var s: float = side
		# top surface: from the eave up to the ridge (outward normal up and to the side)
		var a := Vector3(s * ex, ee, -lz)
		var b := Vector3(0, r, -lz)
		var cc := Vector3(0, r, lz)
		var dd := Vector3(s * ex, ee, lz)
		if s > 0.0:
			_quad(dd, cc, b, a, Vector2(lz * 2, slope), Vector2(lz * 2, 0), Vector2(0, 0), Vector2(0, slope), roof_c)
		else:
			_quad(a, b, cc, dd, Vector2(0, slope), Vector2(0, 0), Vector2(lz * 2, 0), Vector2(lz * 2, slope), roof_c)
		# underside (the timber soffit, seen under the deep eaves) 0.25 m lower
		var dn := Vector3(0, -0.25, 0)
		if s > 0.0:
			_quad(a + dn, b + dn, cc + dn, dd + dn, Vector2.ZERO, Vector2(0, slope), Vector2(lz, slope), Vector2(lz, 0), under)
		else:
			_quad(dd + dn, cc + dn, b + dn, a + dn, Vector2.ZERO, Vector2(0, slope), Vector2(lz, slope), Vector2(lz, 0), under)
		# fascia boards at the eave edge
		_quad(Vector3(s * ex, ee - 0.25, lz if s > 0 else -lz), Vector3(s * ex, ee, lz if s > 0 else -lz), Vector3(s * ex, ee, -lz if s > 0 else lz), Vector3(s * ex, ee - 0.25, -lz if s > 0 else lz),
			Vector2.ZERO, Vector2(0, 0.25), Vector2(lz * 2, 0.25), Vector2(lz * 2, 0), under)
	# verge boards at the gable ends
	for gz in [-lz, lz]:
		var zz: float = gz
		var sg := 1.0 if zz > 0 else -1.0
		for side in [-1.0, 1.0]:
			var s: float = side
			var p0 := Vector3(s * ex, ee, zz)
			var p1 := Vector3(0, r, zz)
			if (s < 0) == (sg > 0):
				_quad(p0 + Vector3(0, -0.25, 0), p0, p1, p1 + Vector3(0, -0.25, 0), Vector2.ZERO, Vector2(0, 0.25), Vector2(slope, 0.25), Vector2(slope, 0), under)
			else:
				_quad(p1 + Vector3(0, -0.25, 0), p1, p0, p0 + Vector3(0, -0.25, 0), Vector2.ZERO, Vector2(0, 0.25), Vector2(slope, 0.25), Vector2(slope, 0), under)
	# gable triangles on the walls (front +z and back -z)
	var gcol := _col(gc, gtype)
	for gz in [hz, -hz]:
		var zz: float = gz
		var sp: float = WIN_SPACING.get(gtype, 3.0)
		var u0 := (sp - fmod(hx * 2.0, sp)) * 0.5
		if zz > 0:
			_tri(Vector3(-hx, e, zz), Vector3(0, r, zz), Vector3(hx, e, zz), Vector2(u0, e), Vector2(u0 + hx, r), Vector2(u0 + hx * 2, e), gcol)
		else:
			_tri(Vector3(hx, e, zz), Vector3(0, r, zz), Vector3(-hx, e, zz), Vector2(u0, e), Vector2(u0 + hx, r), Vector2(u0 + hx * 2, e), gcol)
	_xf = saved


## Balcony on the front wall (centre c at the floor level of the storey, on the wall face): a slab,
## a timber railing, brackets.
func _balcony(c: Vector3, w: float, depth: float, ct: Color) -> void:
	_box(c + Vector3(0, -0.12, depth * 0.5), Vector3(w, 0.24, depth), T_PLAIN, ct)
	_rail(c + Vector3(-w * 0.5, 0.0, depth), c + Vector3(w * 0.5, 0.0, depth), ct)
	_box(c + Vector3(-w * 0.5 + 0.05, 0.5, depth * 0.5), Vector3(0.08, 1.0, depth), T_PLAIN, ct)
	_box(c + Vector3(w * 0.5 - 0.05, 0.5, depth * 0.5), Vector3(0.08, 1.0, depth), T_PLAIN, ct)


func _balcony_side(hx: float, y: float, w: float, depth: float, ct: Color) -> void:
	_box(Vector3(hx + depth * 0.5, y - 0.12, 0), Vector3(depth, 0.24, w), T_PLAIN, ct)
	_rail(Vector3(hx + depth, y, w * 0.5), Vector3(hx + depth, y, -w * 0.5), ct)


## Timber railing (a solid board panel 1 m high, with a cap) from a to b.
func _rail(a: Vector3, b: Vector3, ct: Color) -> void:
	var c := (a + b) * 0.5
	var len := a.distance_to(b)
	var yaw := atan2(b.x - a.x, b.z - a.z)
	var saved := _xf
	_xf = _xf * Transform3D(Basis(Vector3.UP, yaw - PI * 0.5), c)
	_box(Vector3(0, 0.5, 0), Vector3(len, 1.0, 0.06), T_TIMBER_BLANK, ct.lightened(0.08))
	_box(Vector3(0, 1.02, 0), Vector3(len + 0.1, 0.06, 0.14), T_PLAIN, ct.darkened(0.2))
	_xf = saved


func _chimney(p: Vector3, top: float, c: Color) -> void:
	_box(Vector3(p.x, top * 0.5 + 2.0, p.z), Vector3(0.7, top - 4.0, 0.7), T_STONE_BLANK, c)
	_box(Vector3(p.x, top + 0.05, p.z), Vector3(0.9, 0.12, 0.9), T_PLAIN, Color(0.3, 0.3, 0.3))


## Axis-aligned box (in the building frame) with all six faces.
func _box(c: Vector3, s: Vector3, type: int, col: Color) -> void:
	var h := s * 0.5
	var k := _col(col, type)
	var x0 := c.x - h.x
	var x1 := c.x + h.x
	var y0 := c.y - h.y
	var y1 := c.y + h.y
	var z0 := c.z - h.z
	var z1 := c.z + h.z
	# +z, -z, +x, -x, top, bottom
	_quad(Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector2(0, y0), Vector2(0, y1), Vector2(s.x, y1), Vector2(s.x, y0), k)
	_quad(Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector2(0, y0), Vector2(0, y1), Vector2(s.x, y1), Vector2(s.x, y0), k)
	_quad(Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector2(0, y0), Vector2(0, y1), Vector2(s.z, y1), Vector2(s.z, y0), k)
	_quad(Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector2(0, y0), Vector2(0, y1), Vector2(s.z, y1), Vector2(s.z, y0), k)
	_quad(Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector2(0, 0), Vector2(0, s.z), Vector2(s.x, s.z), Vector2(s.x, 0), k)
	_quad(Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector2(0, 0), Vector2(0, s.z), Vector2(s.x, s.z), Vector2(s.x, 0), k)


## A one-sided sloping slab a-b-c-d (awnings), drawn from both sides.
func _slab(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	var k := _col(col, T_PLAIN)
	_quad(a, b, c, d, Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), k)
	_quad(d, c, b, a, Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), k)


## Upright n-sided prism (chimneys, silos) from base point p (radius r0 at the bottom, r1 at the top).
func _prism(p: Vector3, r0: float, r1: float, h: float, n: int, col: Color, type: int) -> void:
	var k := _col(col, type)
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var b0 := p + Vector3(sin(a0) * r0, 0, cos(a0) * r0)
		var b1 := p + Vector3(sin(a1) * r0, 0, cos(a1) * r0)
		var t0 := p + Vector3(sin(a0) * r1, h, cos(a0) * r1)
		var t1 := p + Vector3(sin(a1) * r1, h, cos(a1) * r1)
		var u := TAU * r0 * i / n
		_quad(b0, t0, t1, b1, Vector2(u, p.y), Vector2(u, p.y + h), Vector2(u + TAU * r0 / n, p.y + h), Vector2(u + TAU * r0 / n, p.y), k)


func _cone(p: Vector3, r: float, h: float, col: Color) -> void:
	var k := _col(col, T_PLAIN)
	var n := 8
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		_tri(p + Vector3(sin(a0) * r, 0, cos(a0) * r), p + Vector3(0, h, 0), p + Vector3(sin(a1) * r, 0, cos(a1) * r), Vector2.ZERO, Vector2(0, 1), Vector2(1, 0), k)
		_tri(p + Vector3(sin(a1) * r, 0, cos(a1) * r), p + Vector3(0, -0.02, 0), p + Vector3(sin(a0) * r, 0, cos(a0) * r), Vector2.ZERO, Vector2(0, 1), Vector2(1, 0), k)


func _box_collision(c: Vector3, s: Vector3) -> void:
	boxes.append([_xf * Transform3D(Basis(), c), s])


static func _col(c: Color, type: int) -> Color:
	return Color(c.r, c.g, c.b, (type + 0.5) / 10.0)


## Quad a-b-c-d, clockwise seen from the front (bottom-left, top-left, top-right, bottom-right).
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, col: Color) -> void:
	var pa := _xf * a
	var pb := _xf * b
	var pc := _xf * c
	var pd := _xf * d
	var n := (pc - pa).cross(pb - pa).normalized()
	if n == Vector3.ZERO:
		n = (pd - pa).cross(pc - pa).normalized()
	var i := md.add_vertex(pa, n, ua, col)
	md.add_vertex(pb, n, ub, col)
	md.add_vertex(pc, n, uc, col)
	md.add_vertex(pd, n, ud, col)
	md.add_quad(i, i + 1, i + 2, i + 3)


func _tri(a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, col: Color) -> void:
	var pa := _xf * a
	var pb := _xf * b
	var pc := _xf * c
	var n := (pc - pa).cross(pb - pa).normalized()
	var i := md.add_vertex(pa, n, ua, col)
	md.add_vertex(pb, n, ub, col)
	md.add_vertex(pc, n, uc, col)
	md.add_tri(i, i + 1, i + 2)
