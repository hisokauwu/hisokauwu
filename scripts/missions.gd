## Encargos: recoger una carga en un depósito y entregarla en otro.
extends Node

signal message(text: String, seconds: float)

const CARGOS := [
	{"name": "Madera", "mass": 18000.0, "pay": 900.0, "fragility": 0.5, "color": Color("a8794a")},
	{"name": "Contenedores", "mass": 22000.0, "pay": 1050.0, "fragility": 0.7, "color": Color("3c78c8")},
	{"name": "Fruta fresca", "mass": 14000.0, "pay": 1200.0, "fragility": 1.6, "color": Color("66b84a")},
	{"name": "Combustible", "mass": 24000.0, "pay": 1400.0, "fragility": 1.2, "color": Color("e6e6e6")},
	{"name": "Electrónica", "mass": 9000.0, "pay": 1500.0, "fragility": 2.5, "color": Color("45454d")},
	{"name": "Acero", "mass": 26000.0, "pay": 1150.0, "fragility": 0.3, "color": Color("8a8f96")},
	{"name": "Maquinaria", "mass": 20000.0, "pay": 1300.0, "fragility": 1.0, "color": Color("e8a020")},
]
const LOAD_TIME := 3.0
const TOW_FEE := 600

enum State { TO_PICKUP, LOADING, DELIVERING, UNLOADING }

var world
var truck
var rng := RandomNumberGenerator.new()
var state := State.TO_PICKUP
var money := 2000
var deliveries := 0
var from: Dictionary
var to: Dictionary
var cargo: Dictionary
var timer := 0.0
var par_time := 0.0
var damage_at_load := 0.0


func setup(p_world, p_truck, seed: int) -> void:
	world = p_world
	truck = p_truck
	rng.seed = seed


func target() -> Dictionary:
	return from if state == State.TO_PICKUP or state == State.LOADING else to


func new_mission(pickup: Dictionary) -> void:
	from = pickup
	var candidates := []
	for d in world.depots:
		if d.id != pickup.id and world.road.road_distance(d.road_index, pickup.road_index) > 400.0:
			candidates.append(d)
	to = candidates[rng.randi_range(0, candidates.size() - 1)]
	cargo = CARGOS[rng.randi_range(0, CARGOS.size() - 1)]
	state = State.TO_PICKUP
	timer = 0.0
	par_time = route_km() * 1000.0 / 13.0 + 40.0


func route_km() -> float:
	return world.road.road_distance(from.road_index, to.road_index) / 1000.0 + 0.06


func estimated_pay() -> int:
	return int(cargo.pay * route_km()) + 300


func _in_zone(d: Dictionary) -> bool:
	var p: Vector3 = truck.tractor.global_position
	var q: Vector3 = truck.trailer.global_transform * Vector3(0, 0, -8.6)
	return Vector2(p.x - d.pos.x, p.z - d.pos.z).length() < d.radius \
		or Vector2(q.x - d.pos.x, q.z - d.pos.z).length() < d.radius * 0.6


func _physics_process(delta: float) -> void:
	if truck == null:
		return
	var stopped: bool = absf(truck.speed) < 0.8
	match state:
		State.TO_PICKUP:
			if _in_zone(from) and stopped:
				state = State.LOADING
				timer = 0.0
				message.emit("Cargando %s..." % cargo.name, 3.0)
		State.LOADING:
			if not _in_zone(from) or not stopped:
				state = State.TO_PICKUP
				message.emit("Carga cancelada: detén el camión en la zona", 3.0)
			else:
				timer += delta
				if timer >= LOAD_TIME:
					truck.set_cargo(cargo.mass, cargo.color)
					damage_at_load = truck.damage
					state = State.DELIVERING
					timer = 0.0
					message.emit("Carga lista: lleva %s a %s" % [cargo.name, to.name], 5.0)
		State.DELIVERING:
			timer += delta
			if _in_zone(to) and stopped:
				state = State.UNLOADING
				timer = 0.0
				message.emit("Descargando...", 3.0)
		State.UNLOADING:
			if not _in_zone(to) or not stopped:
				state = State.DELIVERING
				message.emit("Descarga cancelada", 3.0)
			else:
				timer += delta
				if timer >= LOAD_TIME:
					_complete()


func _complete() -> void:
	var base := estimated_pay()
	var dmg := maxf(0.0, truck.damage - damage_at_load)
	var penalty := int(base * clampf(dmg * cargo.fragility / 100.0, 0.0, 0.9))
	var bonus := int(base * 0.25) if timer < par_time else 0
	var pay := base - penalty + bonus
	money += pay
	deliveries += 1
	truck.set_cargo(0.0, Color.WHITE)
	var repair := int(truck.damage * 12.0)
	var repaired := repair > 0 and money >= repair
	if repaired:
		money -= repair
		truck.damage = 0.0
	var txt := "¡Entregado! +$%d" % pay
	if bonus > 0:
		txt += " (bonus a tiempo)"
	if penalty > 0:
		txt += " · daños -$%d" % penalty
	if repaired:
		txt += " · reparación -$%d" % repair
	message.emit(txt, 6.0)
	new_mission(to)


## Grúa: lleva el camión al depósito más cercano (avería total o vuelco).
func tow(reason: String) -> Dictionary:
	var p: Vector3 = truck.tractor.global_position
	var best: Dictionary = world.depots[0]
	for d in world.depots:
		if Vector2(d.pos.x - p.x, d.pos.z - p.z).length() < Vector2(best.pos.x - p.x, best.pos.z - p.z).length():
			best = d
	money = maxi(0, money - TOW_FEE)
	truck.damage = 0.0
	truck.set_cargo(0.0, Color.WHITE)
	message.emit("%s: grúa hasta %s (-$%d). Carga perdida." % [reason, best.name, TOW_FEE], 6.0)
	new_mission(best)
	return best
