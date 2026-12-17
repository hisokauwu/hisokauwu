## The user's Mercedes 6x4 truck (3 axles) as the driving truck's 3D model, with the Scania cab's
## dashboard, live instrument cluster, GPS screen, steering wheel and seats inside its cab.
##
##  * Outside: res://assets/models/mercedes_actros/scene.gltf, regrouped from the unmodified original
##    (source_originals/mercedes_truck/Mercedes Truck.glb) by tools/mercedes/build_mercedes.py: six
##    wheel nodes (origin on the wheel centre), the cab's own inside split (MB_*), glass made
##    transparent. Its own dashboard, steering wheel and seats (MB_salpicadero, MB_volante,
##    MB_asientos) are hidden; its cab shell (MB_cabina: walls, roof, floor) stays.
##  * Inside: res://assets/models/scania_interior/scene.gltf (the Scania model, unchanged), fitted as
##    for the Scania truck and moved by INTERIOR_SHIFT; only the parts in INTERIOR_KEEP stay (its
##    exterior, wheels, doors, pillars, rear wall, bunk and roof are removed: the Mercedes cab is
##    around them). TruckModel's cab code then works as for the Scania: steering wheel
##    (VolanteCabina), driver's eye, dashboard panels with the live CabInstrumentCluster, cab light.
## Fitted like the other models: the model is scaled so its tyres have the physical radius and its
## wheel nodes are put on the physical wheel centres of VehicleConfig (3 axles).
class_name MercedesModel
extends TruckModel

const MODEL_NAME := "mercedes_actros"
const PATH := "res://assets/models/mercedes_actros/scene.gltf"
const NODE := "MercedesActros"
const CAB_NODE := "CabinaScania" ## the Scania interior under the Mercedes
## wheel node -> [front, left, axle] (axle 0 = front, 1 = first rear, 2 = second rear)
const MB_WHEELS := {
	"WHEEL_LF": [true, true, 0], "WHEEL_RF": [true, false, 0],
	"WHEEL_LR": [false, true, 1], "WHEEL_RR": [false, false, 1],
	"WHEEL_LR2": [false, true, 2], "WHEEL_RR2": [false, false, 2]}
## The Mercedes cab's own inside parts that the Scania parts replace (hidden, kept in the scene).
const MB_HIDDEN := ["MB_salpicadero", "MB_volante", "MB_asientos"]
## The Scania interior parts kept in the Mercedes cab (the rest of that model is removed).
const INTERIOR_KEEP := ["INT_salpicadero", "INT_cuadro_instrumentos", "INT_consola_central",
	"INT_asiento_conductor", "INT_asiento_acompanante", "VolanteCabina", "SteeringColumn",
	"PANEL_cuadro", "PANEL_gps", "PANEL_mandos", "DriverEye", "CabLight"]
## The Scania interior parts the Mercedes cab replaces (TruckModel.INTERIOR_PARTS not kept + roof/floor).
const INTERIOR_REMOVED := ["puerta_conductor", "puerta_acompanante", "pilares_a_marco_parabrisas",
	"pared_trasera", "paneles_interiores_otros", "litera_y_estante", "techo", "suelo"]
## Move of the Scania interior from its place in the (fitted) Scania truck to the Mercedes cab
## (metres, truck frame). Measured: both cabs sit almost alike over the front axle (dashboard front
## edge 2.26 / 2.24 m, top 2.32 / 2.29 m); the Mercedes driver's seat is 7 cm further out.
const INTERIOR_SHIFT := Vector3(0.0, 0.0, 0.0)

var mb_root: Node3D ## the Mercedes model
var cab_root: Node3D ## the Scania interior (kept parts only)
var cab_scale := 1.0 ## scale of the Scania interior (its steering wheel and cluster are in Scania units)
## The parts wholly behind the cab's back wall (the model's *_rear nodes: chassis, fifth wheel, tanks,
## rear wings and lamps) and the four rear wheels: about 260 000 of the model's 360 000 triangles.
## None of it can be seen from the driver's seat, so it is not drawn while the camera is in the cab
## (set_cab_view): the cab view then costs about what the Scania cost.
var behind_cab: Array[Node3D] = []
var cab_view := false
## The shadow-only meshes (see _build).
var shadow_proxies: Array[MeshInstance3D] = []


func build(visual: Node3D, cfg: VehicleConfig, name: String) -> bool:
	if name != MODEL_NAME:
		return super.build(visual, cfg, name)
	var packed := load(PATH) as PackedScene
	if packed == null:
		push_error("MercedesModel: %s could not be loaded" % PATH)
		return false
	var tractor := visual.get_node_or_null(TRACTOR_NODE) as Node3D
	root = Node3D.new()
	root.name = "MercedesTruck"
	visual.add_child(root)
	mb_root = packed.instantiate() as Node3D
	mb_root.name = NODE
	root.add_child(mb_root)
	if tractor:
		tractor.visible = false # backup model stays in the scene, hidden
	model = MODEL_NAME
	wheel_info = MB_WHEELS
	var vis_inv := visual.global_transform.affine_inverse()
	# 1. scale: tyre radius -> physical radius; 2. front axle centre on the physical front axle
	var fl := mb_root.find_child("WHEEL_LF", true, false) as Node3D
	var fr := mb_root.find_child("WHEEL_RF", true, false) as Node3D
	if fl == null or fr == null:
		push_error("MercedesModel: front wheel nodes missing")
		return false
	scale = cfg.wheel_radius / maxf(_tyre_radius(fl), 1e-9)
	mb_root.scale = Vector3.ONE * scale
	var mid := (vis_inv * fl.global_position + vis_inv * fr.global_position) * 0.5
	mb_root.position += Vector3(0.0, cfg.wheel_radius, cfg.front_axle_z) - mid
	for n in MB_HIDDEN:
		var h := mb_root.find_child(n, true, false) as Node3D
		if h:
			h.visible = false
	# 3. wheel nodes: under Visual, each on its physical wheel centre
	var worst := 0.0
	for n in wheel_info:
		var node := mb_root.find_child(n, true, false) as Node3D
		if node == null:
			push_error("MercedesModel: wheel node %s missing" % n)
			return false
		var modelled := vis_inv * node.global_position
		var tyre_c := vis_inv * _tyre_centre(node)
		var phys := cfg.wheel_centre(int(wheel_info[n][2]), bool(wheel_info[n][1]))
		fit[n] = {"radius": _tyre_radius(node), "centre": tyre_c, "physical": phys}
		node.reparent(visual, true)
		var err := Vector3(tyre_c.x - phys.x, modelled.y - phys.y, modelled.z - phys.z)
		worst = maxf(worst, Vector2(err.y, err.z).length())
		fit[n]["error"] = err
		var xf := node.transform
		xf.origin = Vector3(modelled.x, phys.y, phys.z)
		node.transform = xf
		wheel_nodes[n] = node
	fit["max_correction"] = worst
	behind_cab.clear()
	for n in mb_root.find_children("*_rear", "Node3D", true, false):
		behind_cab.append(n as Node3D)
	for n in wheel_info:
		if int(wheel_info[n][2]) > 0:
			behind_cab.append(wheel_nodes[n] as Node3D)
	# The shadow comes from the coarse proxies the build tool made (SHADOW_body*, <wheel>_shadow):
	# the detailed meshes draw only into the picture.
	for m in mb_root.find_children("*", "MeshInstance3D", true, false) + _wheel_meshes():
		var mi := m as MeshInstance3D
		mi.lod_bias = SCANIA_LOD_BIAS
		if _is_shadow_proxy(mi):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			shadow_proxies.append(mi)
		else:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shell := mb_root.find_child("MB_cabina", true, false) as MeshInstance3D
	if shell:
		shell.layers |= CabFillLight.LAYER
	_build_cab(visual, cfg)
	return true


static func _is_shadow_proxy(mi: MeshInstance3D) -> bool:
	return mi.name.begins_with("SHADOW_") or String(mi.name).ends_with("_shadow")


## Camera in the cab (true): the parts behind the cab are not drawn (nor their shadows, which fall
## behind the cab too); any other view (false): everything drawn.
func set_cab_view(on: bool) -> void:
	cab_view = on
	for n in behind_cab:
		if is_instance_valid(n):
			n.visible = not on


func set_cabin_textures(set_name: String, truck: TruckVehicle) -> void:
	if model == MODEL_NAME:
		_apply_cabin_textures(set_name, truck)
	else:
		super.set_cabin_textures(set_name, truck)


## The Scania interior in the Mercedes cab: loaded and fitted as for the Scania truck (its scale from
## its own tyres, its front axle on the physical front axle), moved by INTERIOR_SHIFT; everything but
## INTERIOR_KEEP is freed.
func _build_cab(visual: Node3D, cfg: VehicleConfig) -> void:
	var packed := load(INTERIOR_PATH) as PackedScene
	if packed == null:
		push_error("MercedesModel: %s could not be loaded; no cab interior" % INTERIOR_PATH)
		return
	var vis_inv := visual.global_transform.affine_inverse()
	cab_root = packed.instantiate() as Node3D
	cab_root.name = CAB_NODE
	root.add_child(cab_root)
	var fl := cab_root.find_child("WHEEL_LF", true, false) as Node3D
	var fr := cab_root.find_child("WHEEL_RF", true, false) as Node3D
	var s := cfg.wheel_radius / maxf(_tyre_radius(fl), 1e-9)
	cab_root.scale = Vector3.ONE * s
	cab_scale = s
	var mid := (vis_inv * fl.global_position + vis_inv * fr.global_position) * 0.5
	cab_root.position += Vector3(0.0, cfg.wheel_radius, cfg.front_axle_z) - mid + INTERIOR_SHIFT
	var inner := cab_root.get_child(0) if cab_root.get_child_count() == 1 else cab_root
	for c in inner.get_children():
		if not (c.name in INTERIOR_KEEP):
			inner.remove_child(c)
			c.free()
	steering_wheel = cab_root.find_child("VolanteCabina", true, false) as Node3D
	var truck_inv := (visual.get_parent() as Node3D).global_transform.affine_inverse()
	var eye := cab_root.find_child("DriverEye", true, false) as Node3D
	if eye:
		has_cabin_eye = true
		cabin_eye = truck_inv * eye.global_position
		cabin_pitch = INTERIOR_CABIN_PITCH
	for m in cab_root.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var size := (mi.global_transform * mi.get_aabb()).size
		if maxf(size.x, maxf(size.y, size.z)) < SCANIA_SHADOW_MIN_SIZE:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.name.begins_with("INT_") or mi.name == "SteeringColumn":
			mi.layers |= CabFillLight.LAYER
	if steering_wheel:
		for m in steering_wheel.find_children("*", "MeshInstance3D", true, false) + [steering_wheel]:
			if m is MeshInstance3D:
				(m as MeshInstance3D).layers |= CabFillLight.LAYER
	_apply_cabin_textures(cfg.cabin_textures, visual.get_parent() as TruckVehicle)
	var marker := cab_root.find_child("CabLight", true, false) as Node3D
	if marker:
		cab_light = CabFillLight.new()
		cab_light.name = "CabFillLight"
		marker.add_child(cab_light)


## Lamp positions on the Mercedes (model metres, measured on its lens meshes): the headlamp lenses
## (main, outer), the front indicators, the tail lamps (pair of red lenses) and the rear indicators;
## left side (+X), the right side is mirrored.
const LAMP_HEAD := Vector3(0.86, 0.83, 3.25)
const LAMP_HEAD_OUTER := Vector3(1.07, 0.83, 3.25)
const LAMP_FRONT_IND := Vector3(1.0, 0.64, 3.25)
const LAMP_TAIL := Vector3(0.86, 0.78, -3.85)
const LAMP_REAR_IND := Vector3(1.105, 0.78, -3.85)


## Moves the lamps of TruckLights (made for the earlier models' lamp places) onto the Mercedes'
## own lamps; nothing else of TruckLights changes (the same lamps, colours and logic).
func fit_lights(lights: TruckLights) -> void:
	if model != MODEL_NAME or mb_root == null or lights == null:
		return
	var inv := lights.global_transform.affine_inverse()
	var at := func(p: Vector3, left: bool) -> Vector3:
		return inv * mb_root.to_global(Vector3(p.x if left else -p.x, p.y, p.z))
	for i in lights.spots.size():
		var left := lights.spots[i].position.x > 0.0
		var p: Vector3 = at.call(LAMP_HEAD, left)
		lights.spots[i].position = Vector3(p.x, p.y, p.z + 0.04)
	for f: MeshInstance3D in lights._head_faces:
		var left := f.position.x > 0.0
		var outer := absf(f.position.x) > 1.0
		f.position = at.call(LAMP_HEAD_OUTER if outer else LAMP_HEAD, left) + Vector3(0, 0, 0.005)
	for f: MeshInstance3D in lights._tail_faces:
		f.position = at.call(LAMP_TAIL, f.position.x > 0.0) - Vector3(0, 0, 0.012)
	for f: MeshInstance3D in lights._left_faces + lights._right_faces:
		var left := f.position.x > 0.0
		var rear := f.position.z < 0.0
		f.position = at.call(LAMP_REAR_IND if rear else LAMP_FRONT_IND, left) + Vector3(0, 0, -0.012 if rear else 0.012)


func _wheel_meshes() -> Array:
	var out: Array = []
	for n in wheel_nodes:
		var w := wheel_nodes[n] as Node3D
		out.append_array(w.find_children("*", "MeshInstance3D", true, false))
		if w is MeshInstance3D:
			out.append(w)
	return out


## The wheels of the physical truck: [front, left, axle] per wheel node (the axle of TruckModel's
## 4-wheel models: 0 front, 1 rear).
static func axle_of(info: Array) -> int:
	return int(info[2]) if info.size() > 2 else (0 if info[0] else 1)
