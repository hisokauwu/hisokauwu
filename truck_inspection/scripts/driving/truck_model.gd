## Visual 3D model of the driving truck, fitted to the physical vehicle (not the other way round).
## The physics (TruckVehicle) takes its wheel positions from VehicleConfig; this script loads the
## chosen model under the truck's "Visual" node, scales and places it so its wheels sit exactly on
## those positions, and hands TruckVehicle the four wheel nodes to turn and spin.
##
## Models:
##  * "scania_s730": "Scania S730 2-Axle 2016" by Asadawut.Kaewma (Sketchfab), CC BY 4.0.
##    res://assets/models/scania_s730/scene.gltf with scene.bin and textures/ next to it, unmodified.
##  * "tractor_unit": the original generic tractor unit (tractor-unit.glb, kept as the backup).
## Truck frame: +Z forward, +X left, +Y up, origin on the ground.
class_name TruckModel
extends RefCounted

const SCANIA_PATH := "res://assets/models/scania_s730/scene.gltf"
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
	"scania_s730": {"WHEEL_LF": [true, true], "WHEEL_RF": [true, false], "WHEEL_LR": [false, true], "WHEEL_RR": [false, false]},
	"tractor_unit": {"Wheel_1_Left": [true, true], "Wheel_1_Right": [true, false], "Wheel_2_Left": [false, true], "Wheel_2_Right": [false, false]},
}

var model := "" ## model in use
var root: Node3D ## the model's instance
var wheel_nodes := {} ## node name -> Node3D (reparented to Visual, truck-local transform)
var wheel_info := {} ## node name -> [front, left]
var steering_wheel: Node3D ## null if the model has none (the Scania model has no cab interior)
var scale := 1.0 ## model units -> metres
## Fit report (metres, truck frame): visual tyre radius / centre of each wheel as modelled, before the
## wheel nodes are put on the physical wheel centres, and the largest correction that needed.
var fit := {}


## Loads `name` under `visual` and fits it to the physical wheels of `cfg`. Returns false (and keeps
## the original tractor unit) if the model cannot be loaded or has no four wheel nodes.
func build(visual: Node3D, cfg: VehicleConfig, name: String) -> bool:
	var tractor := visual.get_node_or_null(TRACTOR_NODE) as Node3D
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
	if name == "scania_s730":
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
	return true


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
