## Coches que circulan por su carril, frenan ante obstáculos y empujan físicamente al camión si chocan.
extends Node3D

const Mat = preload("res://scripts/materials.gd")

var world
var truck
var cars: Array = []        # Array[Dictionary]
var lane := 1.8
var car_radius := 2.0
var head_mats: Array = []
var tail_mats: Array = []
var lights_on := false

const PALETTE := [Color("c22f25"), Color("2b5fc4"), Color("e8e8e8"), Color("262626"), Color("d9a91f"),
	Color("367f47"), Color("7e3a96"), Color("9aa0a6"), Color("1f3d5c")]


func setup(p_world, p_truck, count: int = 12, seed: int = 42) -> void:
	world = p_world
	truck = p_truck
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var road = world.road
	for i in count:
		var dir := 1 if i % 2 == 0 else -1
		var kind := rng.randi_range(0, 2)
		var body := AnimatableBody3D.new()
		body.sync_to_physics = true
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		var length := 4.4 if kind != 2 else 5.2
		bs.size = Vector3(1.85, 1.5 if kind != 2 else 2.1, length)
		cs.shape = bs
		cs.position = Vector3(0, bs.size.y / 2.0 + 0.25, 0)
		body.add_child(cs)
		_build_car(body, kind, PALETTE[rng.randi_range(0, PALETTE.size() - 1)])
		add_child(body)
		var car := {
			"body": body, "s": road.count * (i + rng.randf() * 0.5) / count, "dir": dir,
			"cruise": rng.randf_range(15.0, 23.0), "speed": 0.0, "stunned": 0.0, "length": length,
			"pos": Vector3.ZERO, "fwd": Vector3.FORWARD,
		}
		car.speed = car.cruise
		# No aparecer encima o cerca del camión
		var tp: Vector3 = truck.tractor.global_position
		for tries in 40:
			var sp: Vector3 = road.sample(car.s).pos
			if Vector2(sp.x - tp.x, sp.z - tp.z).length() > 70.0:
				break
			car.s += 30.0 / road.spacing
		cars.append(car)
		_place(car)


func _build_car(body: Node3D, kind: int, color: Color) -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.metallic = 0.5
	paint.roughness = 0.3
	var glass := Mat.pbr(Color(0.08, 0.1, 0.12), 0.1, 0.5)
	var dark := Mat.pbr(Color(0.08, 0.08, 0.08), 0.7)
	var head := Mat.emissive(Color(1.0, 0.96, 0.85), 0.2).duplicate()
	var tail := Mat.emissive(Color(0.9, 0.05, 0.03), 0.3).duplicate()
	head_mats.append(head)
	tail_mats.append(tail)
	var l := 2.2 if kind != 2 else 2.6
	if kind == 2:
		_b(body, Vector3(1.9, 1.5, 5.2), Vector3(0, 1.15, -0.1), paint)          # furgoneta
		_b(body, Vector3(1.8, 0.6, 0.05), Vector3(0, 1.55, 2.5), glass)
	else:
		_b(body, Vector3(1.8, 0.62, 4.4), Vector3(0, 0.66, 0), paint)
		var roof_len := 2.2 if kind == 0 else 2.6
		_b(body, Vector3(1.66, 0.55, roof_len), Vector3(0, 1.24, -0.25 if kind == 0 else -0.45), paint)
		_b(body, Vector3(1.6, 0.5, 0.04), Vector3(0, 1.22, roof_len / 2.0 - 0.25 + 0.03 if kind == 0 else roof_len / 2.0 - 0.45 + 0.03), glass)
		_b(body, Vector3(1.68, 0.42, roof_len - 0.4), Vector3(0, 1.24, -0.25 if kind == 0 else -0.45), glass)
	for s: float in [-1.0, 1.0]:
		_b(body, Vector3(0.36, 0.14, 0.04), Vector3(0.62 * s, 0.75, l + 0.01), head)
		_b(body, Vector3(0.36, 0.14, 0.04), Vector3(0.62 * s, 0.85, -l - 0.01), tail)
		for z in [l - 0.8, -l + 0.8]:
			var w := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 0.33
			c.bottom_radius = 0.33
			c.height = 0.24
			c.radial_segments = 14
			w.mesh = c
			w.material_override = dark
			w.position = Vector3(0.82 * s, 0.33, z)
			w.rotation = Vector3(0, 0, PI / 2.0)
			body.add_child(w)
	_b(body, Vector3(1.85, 0.2, 0.2), Vector3(0, 0.45, l), dark)
	_b(body, Vector3(1.85, 0.2, 0.2), Vector3(0, 0.45, -l), dark)


func _b(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)


func _place(car: Dictionary) -> void:
	var road = world.road
	var smp: Dictionary = road.sample(car.s)
	var tan: Vector3 = smp.tan
	var fwd: Vector3 = tan * car.dir
	var right := Vector3(-tan.z, 0, tan.x)
	var pos: Vector3 = smp.pos + right * lane * car.dir + Vector3(0, 0.04, 0)
	car.pos = pos
	car.fwd = fwd
	var body: AnimatableBody3D = car.body
	body.global_transform = Transform3D(Basis(Vector3.UP, atan2(fwd.x, fwd.z)), pos)


func set_lights(on: bool) -> void:
	lights_on = on
	for m in head_mats:
		m.emission_energy_multiplier = 3.0 if on else 0.2
	for m in tail_mats:
		m.emission_energy_multiplier = 1.5 if on else 0.3


func _physics_process(delta: float) -> void:
	if truck == null or truck.tractor == null:
		return
	var points := _truck_points()
	var road = world.road
	for car in cars:
		var target: float = car.cruise
		var fwd: Vector3 = car.fwd
		var tv: Vector3 = truck.tractor.linear_velocity
		var truck_along := maxf(0.0, tv.dot(fwd))
		for p in points:
			target = minf(target, _gap_speed(car, p, 1.6, truck_along))
		for o in cars:
			if is_same(o, car):
				continue
			target = minf(target, _gap_speed(car, o.pos, car_radius, o.speed if o.dir == car.dir else 0.0))
		if car.stunned > 0.0:
			car.stunned -= delta
			target = 0.0
		if target < car.speed:
			car.speed = maxf(target, car.speed - 7.0 * delta)
		else:
			car.speed = minf(target, car.speed + 2.5 * delta)
		car.s += car.dir * car.speed * delta / road.spacing
		_place(car)
		# Golpe con el camión: el coche se detiene (la física empuja al camión)
		for p in points:
			if Vector2(p.x - car.pos.x, p.z - car.pos.z).length() < car_radius + 1.0:
				if car.speed > 3.0:
					car.stunned = 3.0
				car.speed = 0.0
				break


func _truck_points() -> Array:
	var pts := []
	var t: Transform3D = truck.tractor.global_transform
	for z in [-0.5, 2.0, 4.6]:
		pts.append(t * Vector3(0, 0, z))
	var r: Transform3D = truck.trailer.global_transform
	for z in [-1.0, -4.5, -8.0, -11.8]:
		pts.append(r * Vector3(0, 0, z))
	return pts


func _gap_speed(car: Dictionary, p: Vector3, r: float, other_speed: float) -> float:
	var d: Vector3 = p - car.pos
	var fwd: Vector3 = car.fwd
	var ahead := d.x * fwd.x + d.z * fwd.z
	if ahead <= 0.0 or ahead > 45.0:
		return INF
	var lateral := absf(d.x * (-fwd.z) + d.z * fwd.x)
	if lateral > r + 1.5:
		return INF
	var gap: float = ahead - r - car.length * 0.5 - 3.0
	return maxf(0.0, other_speed * 0.9 + gap * 0.5)
