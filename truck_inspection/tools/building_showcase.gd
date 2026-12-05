## Building catalogue: every building type of BuildingKit and every supplied model on flat
## ground, photographed from a few views (needs a display, e.g. xvfb-run):
##   godot --path . --resolution 1280x720 res://tools/building_showcase.tscn -- --out=<absolute dir>
extends Node3D

var mats: WorldMaterials
var facade: ShaderMaterial


func _ready() -> void:
	var out := "/tmp"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	mats = WorldMaterials.new()
	facade = BuildingKit.facade_material(mats)
	BuildingModels.load_all()
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.62, 0.74, 0.88)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.6, 0.68)
	e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 600.0
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000, 4000)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.44, 0.36)
	ground.material_override = gm
	add_child(ground)
	var set := BuildingSet.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var rows := [] # [name, x0, x1, z, height]
	# row 1: houses and farms
	var x := 0.0
	for k in 6:
		BuildingKit.house(set, Transform3D(Basis(), Vector3(x + 6.0, 0, 0)), rng)
		x += 22.0
	for k in 2:
		BuildingKit.farm(set, Transform3D(Basis(), Vector3(x + 10.0, 0, -10)), rng)
		x += 60.0
	rows.append(["houses_farms", 0.0, x, 0.0, 10.0])
	# row 2: apartments and shops
	x = 0.0
	for spec in [[30.0, 14.0, 4, false], [36.0, 15.0, 6, true], [26.0, 13.0, 8, true], [40.0, 16.0, 5, false]]:
		BuildingKit.apartments(set, Transform3D(Basis(), Vector3(x + spec[0] * 0.5, 0, 200)), rng, spec[0], spec[1], spec[2], spec[3])
		x += spec[0] + 12.0
	rows.append(["apartments", 0.0, x, 200.0, 26.0])
	var x2 := x + 40.0
	x = x2
	for spec in [[24.0, 18.0, 1], [40.0, 30.0, 1], [20.0, 14.0, 3], [18.0, 14.0, 2]]:
		BuildingKit.shops(set, Transform3D(Basis(), Vector3(x + spec[0] * 0.5, 0, 200)), rng, spec[0], spec[1], spec[2])
		x += spec[0] + 12.0
	rows.append(["shops", x2, x, 200.0, 12.0])
	# row 3: offices and warehouses
	x = 0.0
	for spec in [[30.0, 24.0, 28.0], [36.0, 30.0, 60.0], [28.0, 28.0, 90.0]]:
		BuildingKit.office(set, Transform3D(Basis(), Vector3(x + spec[0] * 0.5, 0, 400)), rng, spec[0], spec[1], spec[2])
		x += spec[0] + 16.0
	rows.append(["offices", 0.0, x, 400.0, 60.0])
	x2 = x + 60.0
	x = x2
	for spec in [[50.0, 30.0], [70.0, 40.0], [40.0, 25.0], [60.0, 36.0]]:
		BuildingKit.warehouse(set, Transform3D(Basis(), Vector3(x + spec[0] * 0.5, 0, 400)), rng, spec[0], spec[1])
		x += spec[0] + 30.0
	rows.append(["warehouses", x2, x, 400.0, 12.0])
	# row 4: the supplied models
	x = 0.0
	for id in ["brick_mid", "brick_block"]:
		var sz := BuildingModels.size_of(id)
		set.add_model(id, Transform3D(Basis(), Vector3(x + sz.x * 0.5, 0, 600)))
		print("SHOWCASE model %s size %s tris %d" % [id, sz, BuildingModels.triangles(id)])
		x += sz.x + 10.0
	rows.append(["models_brick", 0.0, x, 600.0, 18.0])
	x2 = x + 60.0
	x = x2
	for id in BuildingModels.ids("tower"):
		var sz := BuildingModels.size_of(id)
		set.add_model(id, Transform3D(Basis(), Vector3(x + sz.x * 0.5, 0, 600)))
		print("SHOWCASE model %s size %s tris %d" % [id, sz, BuildingModels.triangles(id)])
		x += sz.x + 10.0
	rows.append(["models_towers", x2, x, 600.0, 110.0])
	var node := Node3D.new()
	add_child(node)
	set.build(node, facade, mats.painted, null, false)
	print("SHOWCASE counts %s facade verts %d detail verts %d" % [set.counts, set.facade.vertex_count(), set.detail.vertex_count()])
	var cam := Camera3D.new()
	cam.far = 6000.0
	cam.fov = 60.0
	add_child(cam)
	for r in rows:
		var cx := (float(r[1]) + float(r[2])) * 0.5
		var span := float(r[2]) - float(r[1])
		var dist := maxf(span * 0.75, float(r[4]) * 2.2)
		cam.global_position = Vector3(cx - span * 0.15, float(r[4]) * 0.6 + 6.0, float(r[3]) + dist)
		cam.look_at(Vector3(cx, float(r[4]) * 0.35, float(r[3])))
		for f in 6:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [out, r[0]], 0.88)
	# street level in front of the apartments
	cam.global_position = Vector3(20.0, 1.8, 232.0)
	cam.look_at(Vector3(60.0, 9.0, 200.0))
	for f in 6:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_jpg("%s/street_level.jpg" % out, 0.88)
	var views := rows
	mats.set_night(1.0)
	e.background_color = Color(0.05, 0.06, 0.1)
	e.ambient_light_energy = 0.15
	sun.light_energy = 0.05
	cam.global_position = Vector3(90.0, 30.0, 330.0)
	cam.look_at(Vector3(90.0, 12.0, 200.0))
	for f in 6:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_jpg("%s/night.jpg" % out, 0.88)
	get_tree().quit()
