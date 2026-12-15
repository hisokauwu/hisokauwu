## (phase E, 15 Dec 2026) The inspection pit of the truck workshop, and the concrete floor around it.
##
## Pit frame: origin at the middle of the pit on the floor surface, +Z along the bay (the truck
## drives along ±Z), +X across, +Y up. The truck's wheels roll on the floor either side of the pit:
## its rear twin tyres' inner faces are 0.60 m from the truck's centre line and the front tyres'
## 0.86 m, so a 0.70 m pit (±0.35 m) leaves 25 cm at the rear. The guide kerbs (inner faces ±1.30 m)
## stop the tyre sides 9-10 cm before they reach them: once between the kerbs the truck cannot be
## more than ~0.10 m off the pit's line, and its tyres never reach the pit. The kerbs open into a
## funnel at both ends (from ±1.30 to ±2.30 m over 6 m) that brings a truck in up to ~1 m off line.
## Grates (2 m) cover both ends of the pit, flush with the floor.
##
## The kerbs are on collision layer 2: the wheel rays do not see them (a wheel never climbs one),
## the truck's tyre side shapes (0.21-0.83 m above the ground) bump into them. They are smooth
## steel (no friction): a tyre pressed against one slides along it and is turned in, not held.
class_name WorkshopPit
extends RefCounted

const HALF_W := 0.35 ## pit half width (0.70 m)
const OPEN := 12.0 ## open length between the grates
const GRATE := 2.0 ## grate at each end
const DEPTH := 1.5
const KERB_IN := 1.30 ## inner face of the guide kerbs from the pit's centre line
const KERB_W := 0.16
const KERB_H := 0.35
const FUNNEL_LEN := 6.0 ## the kerbs open out over this length at each end (9.5°)
const FUNNEL_OPEN := 1.0 ## ... by this much on each side (inner faces ±2.30 m at the mouth)
const EDGE := 0.06 ## the steel edge angles along the pit's rim
const STRIPE_W := 0.16 ## yellow and black safety stripes along the rim

const YELLOW := Color(0.96, 0.74, 0.06)
const BLACK := Color(0.06, 0.06, 0.06)
const PIT_WALL := Color(0.83, 0.83, 0.8) ## the pit is painted light (better seen under the truck)
const FLOOR := Color(0.6, 0.6, 0.58)


static func half_len() -> float:
	return OPEN * 0.5 + GRATE


## Whole length of the installation, funnels included.
static func total_len() -> float:
	return (half_len() + FUNNEL_LEN) * 2.0


## Builds the pit into kit (visibility group `group`, `detail` for small parts) in the frame xf.
## The floor around it is not built here (see floor_with_pit).
static func build(kit: WorkshopKit, m: WorkshopMaterials, xf: Transform3D, group: String, detail: String) -> Dictionary:
	var hl := half_len()
	var hw := HALF_W
	# --- the trench: walls, end walls, bottom (visible from above, collision for the bottom only)
	for side: float in [-1.0, 1.0]:
		kit.wall(group, m.rough_concrete, Vector3(side * hw, -DEPTH, hl * side), Vector3(side * hw, -DEPTH, -hl * side), DEPTH, Vector3(-side, 0, 0), PIT_WALL, xf)
		kit.wall(group, m.rough_concrete, Vector3(hw * side * -1.0, -DEPTH, side * hl), Vector3(hw * side, -DEPTH, side * hl), DEPTH, Vector3(0, 0, -side), PIT_WALL, xf)
	kit.quad(group, m.rough_concrete, Vector3(-hw, -DEPTH, -hl), Vector3(hw, -DEPTH, -hl), Vector3(hw, -DEPTH, hl), Vector3(-hw, -DEPTH, hl), PIT_WALL * 0.82, xf)
	kit.collider(1, Vector3(hw * 2.0, 0.3, hl * 2.0), Vector3(0, -DEPTH - 0.15, 0), xf)
	# drain channel along the bottom
	kit.box(detail, m.steel, Vector3(0.12, 0.01, hl * 2.0 - 0.4), Vector3(0, -DEPTH + 0.005, 0), Color(0.25, 0.25, 0.26), xf)
	# --- light strips in both walls (always on: a pit light), every 2.4 m
	var n_l := int(OPEN / 2.4)
	for k in n_l:
		var z := -OPEN * 0.5 + (k + 0.5) * OPEN / n_l
		for side: float in [-1.0, 1.0]:
			kit.box(detail, m.pit_lamp, Vector3(0.03, 0.07, 0.9), Vector3(side * (hw - 0.015), -0.5, z), Color.WHITE, xf)
	# --- steel edge angles along the rim (flush with the floor), and the safety stripes
	for side: float in [-1.0, 1.0]:
		kit.box(group, m.steel, Vector3(EDGE, 0.1, hl * 2.0), Vector3(side * (hw + EDGE * 0.5), -0.05, 0), Color(0.55, 0.56, 0.58), xf)
		var seg := 0.5
		var n_s := int(hl * 2.0 / seg)
		for k in n_s:
			var z0 := -hl + k * seg
			var x0 := side * (hw + EDGE)
			var x1 := side * (hw + EDGE + STRIPE_W)
			kit.quad(detail, m.painted, Vector3(x0, 0.004, z0), Vector3(x1, 0.004, z0), Vector3(x1, 0.004, z0 + seg), Vector3(x0, 0.004, z0 + seg), YELLOW if k % 2 == 0 else BLACK, xf)
	for end: float in [-1.0, 1.0]:
		kit.box(group, m.steel, Vector3(hw * 2.0 + EDGE * 2.0, 0.1, EDGE), Vector3(0, -0.05, end * (hl + EDGE * 0.5)), Color(0.55, 0.56, 0.58), xf)
	# --- grates over both ends: a frame and cross bars, flush with the floor; drivable (layer 1)
	for end: float in [-1.0, 1.0]:
		var zc := end * (OPEN * 0.5 + GRATE * 0.5)
		kit.collider(1, Vector3(hw * 2.0, 0.1, GRATE), Vector3(0, -0.05, zc), xf)
		for side: float in [-1.0, 1.0]:
			kit.box(detail, m.steel, Vector3(0.04, 0.06, GRATE), Vector3(side * (hw - 0.02), -0.03, zc), Color(0.3, 0.31, 0.32), xf)
		var bars := int(GRATE / 0.065)
		for k in bars:
			var z := zc - GRATE * 0.5 + (k + 0.5) * GRATE / bars
			kit.box(detail, m.steel, Vector3(hw * 2.0 - 0.06, 0.05, 0.022), Vector3(0, -0.025, z), Color(0.33, 0.34, 0.35), xf)
		kit.box(detail, m.steel, Vector3(0.025, 0.05, GRATE), Vector3(0, -0.026, zc), Color(0.33, 0.34, 0.35), xf)
	# a ladder down at the +Z end (under the grate) and a pit jack on its rails at the -Z end
	for k in 5:
		kit.box(detail, m.steel, Vector3(0.45, 0.03, 0.03), Vector3(0, -0.25 - k * 0.27, hl - 0.06), Color(0.5, 0.5, 0.52), xf)
	for side: float in [-1.0, 1.0]:
		kit.box(detail, m.steel, Vector3(0.04, DEPTH, 0.04), Vector3(side * 0.24, -DEPTH * 0.5, hl - 0.06), Color(0.5, 0.5, 0.52), xf)
	kit.box(detail, m.painted, Vector3(0.5, 0.35, 0.7), Vector3(0, -DEPTH + 0.175, -OPEN * 0.5 + 0.6), Color(0.9, 0.62, 0.05), xf)
	kit.box(detail, m.steel, Vector3(0.14, 0.5, 0.14), Vector3(0, -DEPTH + 0.6, -OPEN * 0.5 + 0.6), Color(0.6, 0.6, 0.62), xf)
	# --- guide kerbs: straight along the pit, then the funnel at both ends (drawn and solid, layer 2)
	var kerbs := []
	for side: float in [-1.0, 1.0]:
		var xc := side * (KERB_IN + KERB_W * 0.5)
		kit.solid(group, m.painted, 4, Vector3(KERB_W, KERB_H, hl * 2.0), Vector3(xc, KERB_H * 0.5, 0), YELLOW, xf)
		kerbs.append([Vector3(xc, 0, -hl), Vector3(xc, 0, hl)])
		for end: float in [-1.0, 1.0]:
			# from the kerb's end (z = ±hl, x = KERB_IN) out to the mouth (z = ±(hl + FUNNEL_LEN), x + FUNNEL_OPEN)
			var a := Vector3(xc, 0, end * hl)
			var b := Vector3(xc + side * FUNNEL_OPEN, 0, end * (hl + FUNNEL_LEN))
			var mid := (a + b) * 0.5
			var dir := (b - a).normalized()
			var basis := Basis(Vector3.UP.cross(dir).normalized(), Vector3.UP, dir)
			var fx := xf * Transform3D(basis, mid)
			var ln := a.distance_to(b) + KERB_W * 0.4
			kit.solid(group, m.painted, 4, Vector3(KERB_W, KERB_H, ln), Vector3(0, KERB_H * 0.5, 0), YELLOW, fx)
			# black chevron bands on the funnel's kerb (the mouth is what a driver aims at)
			for q in 4:
				kit.box(detail, m.painted, Vector3(KERB_W + 0.01, KERB_H + 0.005, 0.25), Vector3(0, KERB_H * 0.5, -ln * 0.5 + 0.6 + q * 1.5), BLACK, fx)
			kerbs.append([a, b])
		# black bands on the straight kerbs
		var bands := int(hl * 2.0 / 2.0)
		for q in bands:
			var z := -hl + (q + 0.5) * hl * 2.0 / bands
			kit.box(detail, m.painted, Vector3(KERB_W + 0.01, KERB_H + 0.005, 0.25), Vector3(xc, KERB_H * 0.5, z), BLACK, xf)
	# --- markings between the kerbs: white wheel tracks with the zone where both axles stop
	for side: float in [-1.0, 1.0]:
		var x0 := side * (hw + EDGE + STRIPE_W + 0.05)
		var x1 := side * (KERB_IN - 0.05)
		for end: float in [-1.0, 1.0]:
			# chevrons in the funnel pointing in
			for q in 4:
				var z := end * (hl + 0.8 + q * 1.3)
				kit.quad(detail, m.painted, Vector3(x0, 0.004, z), Vector3(x1, 0.004, z - end * 0.35), Vector3(x1, 0.004, z - end * 0.6), Vector3(x0, 0.004, z - end * 0.25), Color(0.92, 0.92, 0.9), xf)
			# the ends of the inspection zone (both axles between these bars)
			var zz := end * (OPEN * 0.5 - 0.5)
			kit.quad(detail, m.painted, Vector3(x0, 0.004, zz - 0.06), Vector3(x1, 0.004, zz - 0.06), Vector3(x1, 0.004, zz + 0.06), Vector3(x0, 0.004, zz + 0.06), Color(0.92, 0.92, 0.9), xf)
	return {"kerbs": kerbs}


## The floor of a rectangle (frame xf: x across, z along, y up, top at y = 0) with the pit at
## pit_x (across) cut out: drawn (top faces) and drivable (box colliders, 0.6 m deep, layer 1).
static func floor_with_pit(kit: WorkshopKit, m: WorkshopMaterials, xf: Transform3D, rect: Rect2, pit_x: float, pit_z: float, group: String, col := FLOOR) -> void:
	var hl := half_len()
	# drawn: the visible hole is the pit plus its edge angles; colliders stop at the pit's walls
	_floor_parts(kit, m, xf, rect, Rect2(pit_x - HALF_W - EDGE, pit_z - hl - EDGE, (HALF_W + EDGE) * 2.0, (hl + EDGE) * 2.0), group, col, false)
	_floor_parts(kit, m, xf, rect, Rect2(pit_x - HALF_W, pit_z - hl, HALF_W * 2.0, hl * 2.0), group, col, true)


static func _floor_parts(kit: WorkshopKit, m: WorkshopMaterials, xf: Transform3D, r: Rect2, hole: Rect2, group: String, col: Color, collide: bool) -> void:
	# four rectangles around the hole: left and right strips full length, front and back between
	var parts := [
		Rect2(r.position.x, r.position.y, hole.position.x - r.position.x, r.size.y),
		Rect2(hole.end.x, r.position.y, r.end.x - hole.end.x, r.size.y),
		Rect2(hole.position.x, r.position.y, hole.size.x, hole.position.y - r.position.y),
		Rect2(hole.position.x, hole.end.y, hole.size.x, r.end.y - hole.end.y),
	]
	for p: Rect2 in parts:
		if p.size.x <= 0.001 or p.size.y <= 0.001:
			continue
		if collide:
			kit.collider(1, Vector3(p.size.x, 0.6, p.size.y), Vector3(p.get_center().x, -0.3, p.get_center().y), xf)
		else:
			# 4 m cells (the lights shade a large quad poorly on the mobile renderer)
			var nx := maxi(int(ceilf(p.size.x / 4.0)), 1)
			var nz := maxi(int(ceilf(p.size.y / 4.0)), 1)
			for j in nz:
				for i in nx:
					var x0 := p.position.x + p.size.x * i / nx
					var x1 := p.position.x + p.size.x * (i + 1) / nx
					var z0 := p.position.y + p.size.y * j / nz
					var z1 := p.position.y + p.size.y * (j + 1) / nz
					kit.quad(group, m.concrete, Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1), col, xf)
