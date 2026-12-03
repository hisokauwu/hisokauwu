## Prueba automática: carga el juego sin pantalla, conduce el camión y comprueba que todo responde.
## Uso: godot --headless --path . -s res://tests/smoke_test.gd
extends SceneTree

var main
var frame := 0
var failures: Array = []
var start_pos := Vector3.ZERO
var phase_log := []


func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)


func check(cond: bool, what: String) -> void:
	if cond:
		print("  OK   ", what)
	else:
		print("  FALLO ", what)
		failures.append(what)


func _physics_process(_delta: float) -> bool:
	frame += 1
	if main.get_script() == null or not ("truck" in main):
		print("ERROR: no se pudo cargar el script principal")
		quit(3)
		return true
	if main.truck == null or main.truck.tractor == null:
		if frame > 600:
			print("ERROR: el camión no se ha creado")
			quit(3)
			return true
		return false
	var truck = main.truck
	# La interfaz sobrescribe los pedales cada frame; la desconectamos para controlar el camión desde aquí.
	main.hud.truck = null
	var t := frame / 60.0
	match frame:
		120:
			print("Fase 1: el camión reposa sobre el suelo")
			var p: Vector3 = truck.tractor.global_position
			var g: float = main.world.ground_height(p.x, p.z)
			check(absf(p.y - g) < 2.0, "tractora a ras de suelo (y=%.2f, suelo=%.2f)" % [p.y, g])
			check(absf(truck.speed) < 0.5, "parado al empezar (%.2f m/s)" % truck.speed)
			check(main.world.depots.size() >= 6, "hay %d depósitos" % main.world.depots.size())
			check(main.traffic.cars.size() > 0, "hay %d coches de tráfico" % main.traffic.cars.size())
			var nat = main.world.nature
			check(nat.tree_count > 1500, "árboles con fotos del usuario: %d" % nat.tree_count)
			check(nat.bush_count > 800, "arbustos: %d" % nat.bush_count)
			check(nat.rock_count > 150, "rocas 3D: %d" % nat.rock_count)
			check(main.world.road.nearest(p.x, p.z, 10.0), "la carretera sigue despejada en la salida")
			start_pos = p
			truck.gear_mode = "D"
			truck.throttle = 1.0
			truck.brake = 0.0
		180, 300, 600:
			_diag(truck)
		900:
			_diag(truck)
			print("Fase 2: acelerar 13 s")
			var d: float = truck.tractor.global_position.distance_to(start_pos)
			check(truck.speed > 8.0, "velocidad tras acelerar %.1f km/h" % (truck.speed * 3.6))
			check(d > 60.0, "distancia recorrida %.0f m" % d)
			check(truck.gear > 2, "la caja automática ha subido a la marcha %d" % truck.gear)
			check(truck.rpm > 900.0 and truck.rpm <= 2300.0, "rpm del motor %.0f" % truck.rpm)
			check(absf(truck.articulation()) < 0.6, "remolque alineado (%.2f rad)" % truck.articulation())
			truck.throttle = 0.0
			truck.brake = 1.0
		1260:
			print("Fase 3: frenar")
			check(absf(truck.speed) < 0.6, "detenido tras frenar (%.2f m/s)" % truck.speed)
			check(truck.flipped_time == 0.0, "el camión no ha volcado")
			truck.brake = 0.0
		1290:
			# Soltar y volver a pisar el freno estando parado mete la marcha atrás sola
			truck.brake = 1.0
		1380:
			check(truck.gear_mode == "R", "freno pisado parado -> marcha atrás automática (%s)" % truck.gear_mode)
		1560:
			print("Fase 4: marcha atrás")
			check(truck.speed < -0.8, "retrocede (%.2f m/s)" % truck.speed)
			truck.brake = 0.0
			truck.throttle = 0.0
			truck.gear_mode = "D"
			# Recorre los sistemas de la interfaz
			for i in 3:
				main.cycle_camera()
			for i in 4:
				main.cycle_weather()
			for i in 3:
				main.cycle_quality()
			main.skip_time()
			main.weather = 2
		1800:
			print("Fase 5: lluvia, noche, misiones")
			check(main.wetness > 0.0, "la carretera se moja con lluvia (%.2f)" % main.wetness)
			main.hours = 23.0
			check(main.missions.target().has("pos"), "hay una misión con destino")
			check(main.missions.estimated_pay() > 0, "la misión paga $%d" % main.missions.estimated_pay())
			var moved := false
			for car in main.traffic.cars:
				if car.speed > 1.0:
					moved = true
			check(moved, "el tráfico circula")
			main.reset_truck()
		1900:
			print("Fase 6: carga pesada")
			truck.set_cargo(24000.0, Color.WHITE)
			check(truck.trailer.mass > 30000.0, "el remolque pesa %.0f kg con carga" % truck.trailer.mass)
			print("")
			if failures.is_empty():
				print("RESULTADO: TODAS LAS PRUEBAS SUPERADAS")
			else:
				print("RESULTADO: %d PRUEBAS FALLIDAS" % failures.size())
			quit(1 if failures.size() > 0 else 0)
			return true
	if frame > 60 * 60:
		print("Tiempo agotado")
		quit(2)
		return true
	return false


func _diag(truck) -> void:
	var p: Vector3 = truck.tractor.global_position
	var near := INF
	for car in main.traffic.cars:
		near = minf(near, Vector2(car.pos.x - p.x, car.pos.z - p.z).length())
	var contact := 0
	var ef := 0.0
	for w in truck.all_wheels:
		if w.is_in_contact():
			contact += 1
		ef += w.engine_force
	print("    diag f%d pos=%s vel=%s rpm=%.0f marcha=%s contacto=%d/%d fuerza=%.0f coche_mas_cerca=%.1fm suelo=%.2f" % [
		frame, p, truck.tractor.linear_velocity, truck.rpm, truck.gear_label(), contact, truck.all_wheels.size(), ef, near,
		main.world.ground_height(p.x, p.z)])
