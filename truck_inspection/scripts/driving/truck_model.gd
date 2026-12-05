## Visual 3D model of the driving truck, fitted to the physical vehicle (not the other way round).
## The physics (TruckVehicle) takes its wheel positions from VehicleConfig; this script loads the
## chosen model under the truck's "Visual" node, scales and places it so its wheels sit exactly on
## those positions, and hands TruckVehicle the four wheel nodes to turn and spin.
##
## Models:
##  * "scania_interior" (default): "Scania Truck+Interior" by jsa201077 (Sketchfab), CC BY 4.0 -
##    exterior AND driver's cab. res://assets/models/scania_interior/scene.gltf, regrouped from the
##    unmodified original by tools/cabina/build_scania_interior.py (same triangles, UVs, textures):
##    own nodes for the 4 wheels, the steering wheel, the 11 interior parts (INT_*) and the driver's
##    eye (DriverEye, used for the cabin camera); plus three dashboard panels (PANEL_*) for the
##    Scania Cabin Textures V2 (cluster, GPS screen, control panel; see cfg.cabin_textures).
##  * "scania_s730": "Scania S730 2-Axle 2016" by Asadawut.Kaewma (Sketchfab), CC BY 4.0 (backup).
##    res://assets/models/scania_s730/scene.gltf with scene.bin and textures/ next to it, unmodified.
##  * "tractor_unit": the original generic tractor unit (tractor-unit.glb, kept as the backup).
## Truck frame: +Z forward, +X left, +Y up, origin on the ground.
class_name TruckModel
extends RefCounted

const SCANIA_PATH := "res://assets/models/scania_s730/scene.gltf"
const INTERIOR_PATH := "res://assets/models/scania_interior/scene.gltf"
const INTERIOR_NODE := "ScaniaTruckInterior"
## The 11 interior parts of the cab (phase-1 inspection, docs/cabina_scania_interior) + headliner/floor.
const INTERIOR_PARTS := ["salpicadero", "cuadro_instrumentos", "consola_central", "puerta_conductor",
	"puerta_acompanante", "pilares_a_marco_parabrisas", "pared_trasera", "paneles_interiores_otros",
	"asiento_conductor", "asiento_acompanante", "litera_y_estante"]
## Cabin camera pitch for the interior model (rad, negative = down): the road ahead, the top of the
## dashboard and the top of the steering wheel rim are all in view from the driver's eye.
const INTERIOR_CABIN_PITCH := -0.21
## Scania Cabin Textures V2 (cfg.cabin_textures == "v2"): interior atlas for the 11 INT_* parts only
## (same UVs as the original atlas, which the exterior keeps), and the three dashboard panels built
## by tools/cabina/build_scania_interior.py (own meshes and 0..1 UVs on the dashboard band).
const CABIN_V2_ATLAS := "res://assets/models/scania_interior/textures_v2/scania_interior_atlas_materials_2048.png"
const PANELS := ["PANEL_cuadro", "PANEL_gps", "PANEL_mandos"]
## Images of the panels (PANEL_cuadro shows the live CabInstrumentCluster, drawn over its artwork).
const PANEL_IMAGES := {
	"PANEL_gps": "res://assets/models/scania_interior/textures_v2/scania_gps_screen_shell_1024x600.png",
	"PANEL_mandos": "res://assets/models/scania_interior/textures_v2/scania_dashboard_controls_decal_2048x1024.png"}
## Brightness of the instrument cluster and of the GPS screen: they are backlit, so they are drawn
## unshaded (the artwork as it is, not darkened by the cab light), times this factor.
const SCREEN_BRIGHT := 0.9
const SCANIA_NODE := "ScaniaS730"
## Mesh LOD bias of the Scania's meshes (Godot default 1.0; lower = simpler LODs sooner). The model
## has 2.09 M triangles; at 1.0 a chase-view frame still drew 1.21 M of them.
const SCANIA_LOD_BIAS := 0.3
## Parts smaller than this (largest side, model units × scale) cast no shadow: bolts, lamps,
## badges, handles… are invisible in the shadow but each costs a draw call in the shadow pass.
const SCANIA_SHADOW_MIN_SIZE := 0.4
const TRACTOR_NODE := "tractor-unit" ## instanced by scenes/driving.tscn (kept, hidden for the Scania)
## wheel node -> [front, left], per model
const WHEELS := {
	"scania_interior": {"WHEEL_LF": [true, true], "WHEEL_RF": [true, false], "WHEEL_LR": [false, true], "WHEEL_RR": [false, false]},
	"scania_s730": {"WHEEL_LF": [true, true], "WHEEL_RF": [true, false], "WHEEL_LR": [false, true], "WHEEL_RR": [false, false]},
	"tractor_unit": {"Wheel_1_Left": [true, true], "Wheel_1_Right": [true, false], "Wheel_2_Left": [false, true], "Wheel_2_Right": [false, false]},
}

var model := "" ## model in use
var root: Node3D ## the model's instance
var wheel_nodes := {} ## node name -> Node3D (reparented to Visual, truck-local transform)
var wheel_info := {} ## node name -> [front, left]
var steering_wheel: Node3D ## null if the model has none (the S730 model has no cab interior)
var has_cabin_eye := false ## the model says where the driver's eye is (else the camera's default)
var cabin_eye := Vector3.ZERO ## truck frame, metres
var cabin_pitch := 0.0 ## rad
var cab_light: CabFillLight ## soft daylight inside the cab (interior model only)
var cabin_textures := "" ## "v2" or "original" (interior model only)
var cluster: CabInstrumentCluster ## live instrument cluster (interior model with the V2 textures)
var scale := 1.0 ## model units -> metres
## Fit report (metres, truck frame): visual tyre radius / centre of each wheel as modelled, before the
## wheel nodes are put on the physical wheel centres, and the largest correction that needed.
var fit := {}


## Loads `name` under `visual` and fits it to the physical wheels of `cfg`. Returns false (and keeps
## the original tractor unit) if the model cannot be loaded or has no four wheel nodes.
func build(visual: Node3D, cfg: VehicleConfig, name: String) -> bool:
	var tractor := visual.get_node_or_null(TRACTOR_NODE) as Node3D
	if name == "scania_interior":
		var packed := load(INTERIOR_PATH) as PackedScene
		if packed == null:
			push_error("TruckModel: %s could not be loaded; trying the S730" % INTERIOR_PATH)
			name = "scania_s730"
		else:
			root = packed.instantiate() as Node3D
			root.name = INTERIOR_NODE
			visual.add_child(root)
			if tractor:
				tractor.visible = false # backup model stays in the scene, hidden
	if name == "scania_s730":
		var packed := load(SCANIA_PATH) as PackedScene
		if packed == null:
			push_error("TruckModel: %s could not be loaded; keeping the tractor unit" % SCANIA_PATH)
			name = "tractor_unit"
		else:
			root = packed.instantiate() as Node3D
			root.name = SCANIA_NODE
			visual.add_child(root)
			var unit := TruckModel.mesh_aabb(root).size.y / 3.32 # model metres per model unit (3.32 = height)
			for m in root.find_children("*", "MeshInstance3D", true, false):
				var mi := m as MeshInstance3D
				mi.lod_bias = SCANIA_LOD_BIAS
				var size := (mi.global_transform * mi.get_aabb()).size
				if maxf(size.x, maxf(size.y, size.z)) / unit * 1.2287 < SCANIA_SHADOW_MIN_SIZE:
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if tractor:
				tractor.visible = false # backup model stays in the scene, hidden
	if name == "tractor_unit":
		root = tractor
	if root == null:
		return false
	model = name
	wheel_info = WHEELS[name]
	var vis_inv := visual.global_transform.affine_inverse()
	# 1. scale: model tyre radius -> physical radius (front tyres; the model's rear tyres are 1 % smaller)
	var front_r := 0.0
	for n in wheel_info:
		var node := root.find_child(n, true, false) as Node3D
		if node == null:
			push_error("TruckModel: wheel node %s missing in %s" % [n, name])
			return false
		if wheel_info[n][0]:
			front_r = maxf(front_r, _tyre_radius(node))
	scale = 1.0
	if name == "scania_s730" or name == "scania_interior":
		scale = cfg.wheel_radius / maxf(front_r, 1e-9)
		root.scale = Vector3.ONE * scale
		# 2. place: front axle centre on the physical front axle, centred left/right
		var fl := root.find_child("WHEEL_LF", true, false) as Node3D
		var fr := root.find_child("WHEEL_RF", true, false) as Node3D
		var mid := (vis_inv * fl.global_position + vis_inv * fr.global_position) * 0.5
		root.position += Vector3(0.0, cfg.wheel_radius, cfg.front_axle_z) - mid
	# 3. wheel nodes: under Visual (truck-local), each on its physical wheel centre
	var worst := 0.0
	for n in wheel_info:
		var node := root.find_child(n, true, false) as Node3D
		var modelled := vis_inv * node.global_position
		var tyre_c := vis_inv * _tyre_centre(node)
		var phys := physical_centre(cfg, wheel_info[n][0], wheel_info[n][1])
		fit[n] = {"radius": _tyre_radius(node), "centre": tyre_c, "physical": phys}
		node.reparent(visual, true)
		var xf := node.transform
		# the node's origin is on the wheel's axis (the dual-tyre centre may be off it sideways):
		# keep its sideways position, put it on the physical axle height and position
		var err := Vector3(tyre_c.x - phys.x, modelled.y - phys.y, modelled.z - phys.z)
		worst = maxf(worst, Vector2(err.y, err.z).length())
		fit[n]["error"] = err
		xf.origin = Vector3(modelled.x, phys.y, phys.z)
		node.transform = xf
		wheel_nodes[n] = node
	fit["max_correction"] = worst
	steering_wheel = root.find_child("Steering_Wheel", true, false) as Node3D
	if name == "scania_interior":
		# (named so: a glTF node called "..._Wheel" would be imported as a VehicleWheel3D)
		steering_wheel = root.find_child("VolanteCabina", true, false) as Node3D
		var truck_inv := (visual.get_parent() as Node3D).global_transform.affine_inverse()
		var eye := root.find_child("DriverEye", true, false) as Node3D
		if eye:
			has_cabin_eye = true
			cabin_eye = truck_inv * eye.global_position
			cabin_pitch = INTERIOR_CABIN_PITCH
		for m in root.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			var size := (mi.global_transform * mi.get_aabb()).size # metres (scaled)
			if maxf(size.x, maxf(size.y, size.z)) < SCANIA_SHADOW_MIN_SIZE:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if mi.name.begins_with("INT_") or mi.name == "SteeringColumn":
				mi.layers |= CabFillLight.LAYER
		if steering_wheel:
			for m in steering_wheel.find_children("*", "MeshInstance3D", true, false) + [steering_wheel]:
				if m is MeshInstance3D:
					(m as MeshInstance3D).layers |= CabFillLight.LAYER
		_apply_cabin_textures(cfg.cabin_textures, visual.get_parent() as TruckVehicle)
		var marker := root.find_child("CabLight", true, false) as Node3D
		if marker:
			cab_light = CabFillLight.new()
			cab_light.name = "CabFillLight"
			marker.add_child(cab_light)
	return true


## Cab textures of the interior model: "v2" puts the V2 atlas on the 11 INT_* parts (a copy of each
## material, so the original materials, the exterior and the image files stay as they are) and shows
## the dashboard panels; "original" hides the panels and keeps the model's own atlas.
func set_cabin_textures(set_name: String, truck: TruckVehicle) -> void:
	if model == "scania_interior":
		_apply_cabin_textures(set_name, truck)


func _apply_cabin_textures(set_name: String, truck: TruckVehicle) -> void:
	var v2 := set_name == "v2"
	var atlas: Texture2D = load(CABIN_V2_ATLAS) as Texture2D if v2 else null
	if v2 and atlas == null:
		push_error("TruckModel: %s could not be loaded; keeping the original cab textures" % CABIN_V2_ATLAS)
		v2 = false
	cabin_textures = "v2" if v2 else "original"
	var copies := {}
	for part in INTERIOR_PARTS:
		var mi := interior_part(part)
		if mi == null:
			continue
		for k in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(k) as StandardMaterial3D
			if mat == null or not v2:
				mi.set_surface_override_material(k, null) # the model's own material
				continue
			if not copies.has(mat):
				var cp := mat.duplicate() as StandardMaterial3D
				cp.albedo_texture = atlas
				copies[mat] = cp
			mi.set_surface_override_material(k, copies[mat])
	for pname in PANELS:
		var mi := root.find_child(pname, true, false) as MeshInstance3D
		if mi == null:
			continue
		mi.visible = v2
		if not v2:
			if cluster and pname == "PANEL_cuadro":
				cluster.process_mode = Node.PROCESS_MODE_DISABLED
			continue
		var mat := mi.get_surface_override_material(0) as StandardMaterial3D
		if mat == null: # first time: own copy of the material, lit by the cab light, no shadow
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.layers |= CabFillLight.LAYER
			mat = (mi.mesh.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
			mat.albedo_color = Color.WHITE
			mat.texture_repeat = false
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			if PANEL_IMAGES.has(pname):
				mat.albedo_texture = load(PANEL_IMAGES[pname]) as Texture2D
			if pname != "PANEL_mandos": # backlit screens
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.albedo_color = Color(SCREEN_BRIGHT, SCREEN_BRIGHT, SCREEN_BRIGHT)
			mi.set_surface_override_material(0, mat)
		if pname == "PANEL_cuadro":
			if cluster == null:
				cluster = CabInstrumentCluster.new()
				cluster.name = "CabInstrumentCluster"
				cluster.truck = truck
				mi.add_child(cluster)
			cluster.process_mode = Node.PROCESS_MODE_INHERIT
			mat.albedo_texture = cluster.get_texture()
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR


## The dashboard panel PANEL_<name> ("cuadro", "gps", "mandos"), or null.
func panel(pname: String) -> MeshInstance3D:
	return root.find_child("PANEL_" + pname, true, false) as MeshInstance3D if root else null


## The interior part node INT_<part> (see INTERIOR_PARTS, plus "techo" / "suelo"), or null.
func interior_part(part: String) -> MeshInstance3D:
	return root.find_child("INT_" + part, true, false) as MeshInstance3D if root else null


## Physical wheel centre (truck frame) from the configuration: the same numbers the physics uses.
static func physical_centre(cfg: VehicleConfig, front: bool, left: bool) -> Vector3:
	var track := cfg.front_track if front else cfg.rear_track
	var z := cfg.front_axle_z if front else cfg.front_axle_z - cfg.wheelbase
	return Vector3(track * 0.5 * (1.0 if left else -1.0), cfg.wheel_radius, z)


## World-space AABB of all meshes below `node`.
static func mesh_aabb(node: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var list: Array = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		list.append(node)
	for m in list:
		var mi := m as MeshInstance3D
		var a: AABB = mi.global_transform * mi.get_aabb()
		out = a if first else out.merge(a)
		first = false
	return out


## Tyre radius (m, truck frame) of a wheel node as currently placed: half its meshes' height.
static func _tyre_radius(node: Node3D) -> float:
	var a := mesh_aabb(node)
	return a.size.y * 0.5 # height only: a yawed truck widens the AABB in x/z


## Centre of a wheel's tyres (the meshes with the "tire" material; the whole wheel if there are
## none): the rims and hub caps stick out sideways and would move the centre outwards.
static func _tyre_centre(node: Node3D) -> Vector3:
	var out := AABB()
	var first := true
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var tyre := false
		for k in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(k)
			tyre = tyre or (mat != null and mat.resource_name == "tire")
		if not tyre:
			continue
		var a: AABB = mi.global_transform * mi.get_aabb()
		out = a if first else out.merge(a)
		first = false
	return mesh_aabb(node).get_center() if first else out.get_center()
