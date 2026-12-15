## Phase D: the original accessories of the workshop, built from simple shapes (no outside assets)
## and mounted on fixed points of the truck model "Scania Truck+Interior". Sizes and places are in
## the model's own units (the model root is scaled to metres by TruckModel, 1 unit ≈ 0.075 m;
## +Z forward, +X left, +Y up). Visual only: no collision, no mass, no effect on the driving.
## Each accessory is one Node3D named "Garage_<slot>" under the model root; fitting one again
## replaces it (never two of the same).
class_name TruckAccessories
extends RefCounted

const PREFIX := "Garage_"

static var _mats := {}


## Every slot that holds an accessory.
const SLOTS := ["roof_front", "roof_center", "roof_beacon", "horns", "bumper_lights", "bull_bar",
	"side_skirts", "marker_lights", "mudflaps", "exhaust_stacks"]


## The node of `item_id` (catalogue id), or null if it is not an accessory of this model.
## body: the cab's colour (for the parts painted like the cab).
static func build(item_id: String, body: Color) -> Node3D:
	var n := Node3D.new()
	match item_id:
		"acc_light_bar":
			_box(n, Vector3(0, 51.9, 33.6), Vector3(26, 1.6, 1.8), _mat("black"))
			for i in 6:
				_box(n, Vector3(-11.0 + i * 4.4, 51.9, 34.6), Vector3(3.4, 1.0, 0.3), _mat("lamp"))
			for x in [-10.0, 10.0]:
				_box(n, Vector3(x, 51.2, 33.2), Vector3(1.0, 1.2, 1.0), _mat("black"))
		"acc_roof_spoiler":
			# air deflector: a panel rising towards the back of the roof, with side fins
			var p := _box(n, Vector3(0, 56.6, 16.5), Vector3(23, 0.5, 13.5), _mat_color("body", body))
			p.rotation.x = deg_to_rad(-18.0)
			for x in [-11.4, 11.4]:
				var f := _box(n, Vector3(x, 55.8, 16.0), Vector3(0.4, 3.0, 12.0), _mat_color("body", body))
				f.rotation.x = deg_to_rad(-18.0)
		"acc_beacon":
			_cyl(n, Vector3(-11, 54.9, 6.5), 1.4, 1.4, 0.6, _mat("black"))
			_cyl(n, Vector3(-11, 56.0, 6.5), 1.0, 1.2, 1.8, _mat("amber"))
		"acc_air_horns":
			for x in [-4.5, 4.5]:
				var h := _cyl(n, Vector3(x, 54.0, 25.0), 1.0, 0.35, 7.0, _mat("chrome"))
				h.rotation.x = deg_to_rad(90.0) # the wide end forward
				_box(n, Vector3(x, 53.3, 24.0), Vector3(0.8, 1.0, 1.0), _mat("black"))
		"acc_spot_lights":
			for x in [-9.0, 9.0]:
				var c := _cyl(n, Vector3(x, 15.0, 40.6), 1.7, 1.7, 1.4, _mat("black"))
				c.rotation.x = deg_to_rad(90.0)
				var l := _cyl(n, Vector3(x, 15.0, 41.35), 1.4, 1.4, 0.15, _mat("lamp"))
				l.rotation.x = deg_to_rad(90.0)
		"acc_bull_bar":
			for y in [7.0, 17.5]:
				var t := _cyl(n, Vector3(0, y, 42.4), 0.55, 0.55, 26.0, _mat("chrome"))
				t.rotation.z = deg_to_rad(90.0)
			for x in [-13.0, -5.0, 5.0, 13.0]:
				_cyl(n, Vector3(x, 12.25, 42.4), 0.55, 0.55, 10.5, _mat("chrome"))
			for x in [-5.0, 5.0]: # arms back to the bumper
				var a := _cyl(n, Vector3(x, 9.0, 41.0), 0.45, 0.45, 3.0, _mat("chrome"))
				a.rotation.x = deg_to_rad(90.0)
		"acc_side_skirts":
			for s in [-1.0, 1.0]:
				_box(n, Vector3(15.9 * s, 10.0, -4.0), Vector3(0.6, 7.0, 33.0), _mat_color("body", body))
		"acc_marker_leds":
			for s in [-1.0, 1.0]:
				for i in 6:
					_box(n, Vector3(16.35 * s, 16.8, 8.0 + i * 5.0), Vector3(0.4, 0.5, 1.0), _mat("amber"))
		"acc_mudflaps":
			for s in [-1.0, 1.0]:
				_box(n, Vector3(13.9 * s, 6.0, 12.6), Vector3(6.0, 7.0, 0.4), _mat("rubber"))
				_box(n, Vector3(13.9 * s, 9.3, 12.6), Vector3(6.0, 0.5, 0.5), _mat("chrome"))
		"acc_exhaust_stacks":
			for s in [-1.0, 1.0]:
				_cyl(n, Vector3(12.8 * s, 37.0, 2.4), 1.0, 1.0, 44.0, _mat("chrome"))
				var top := _cyl(n, Vector3(12.8 * s, 59.6, 2.0), 1.0, 1.0, 1.6, _mat("chrome"))
				top.rotation.x = deg_to_rad(-25.0)
				_box(n, Vector3(12.8 * s, 30.0, 3.3), Vector3(2.4, 14.0, 0.4), _mat("black")) # heat shield
		_:
			n.free()
			return null
	n.name = PREFIX + item_id
	return n


## Fits the accessories of `setup` under `root` (the model's root): removes the ones no longer
## fitted and puts each fitted one once. Returns the number fitted.
static func apply(root: Node3D, setup: TruckSetup, body: Color) -> int:
	if root == null:
		return 0
	for c in root.get_children():
		if str(c.name).begins_with(PREFIX):
			root.remove_child(c)
			c.free()
	var count := 0
	for slot in SLOTS:
		var id := setup.item_id(slot)
		if id == "":
			continue
		var n := build(id, body)
		if n == null:
			continue
		root.add_child(n)
		count += 1
	return count


## The accessory nodes under `root` (for the tests).
static func fitted(root: Node3D) -> Array[String]:
	var out: Array[String] = []
	if root:
		for c in root.get_children():
			if str(c.name).begins_with(PREFIX):
				out.append(str(c.name).trim_prefix(PREFIX))
	return out


static func _box(parent: Node3D, pos: Vector3, sz: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = sz
	mi.mesh = b
	mi.position = pos
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if sz.length() < 8.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


static func _cyl(parent: Node3D, pos: Vector3, top_r: float, bottom_r: float, h: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = top_r
	c.bottom_radius = bottom_r
	c.height = h
	c.radial_segments = 16
	c.rings = 1
	mi.mesh = c
	mi.position = pos
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if h < 8.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


static func _mat(kind: String) -> StandardMaterial3D:
	if _mats.has(kind):
		return _mats[kind]
	var m := StandardMaterial3D.new()
	match kind:
		"chrome":
			m.albedo_color = Color(0.86, 0.87, 0.9)
			m.metallic = 1.0
			m.roughness = 0.12
		"black":
			m.albedo_color = Color(0.03, 0.03, 0.035)
			m.roughness = 0.55
		"rubber":
			m.albedo_color = Color(0.02, 0.02, 0.02)
			m.roughness = 0.9
		"lamp":
			m.albedo_color = Color(0.95, 0.95, 0.9)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.97, 0.88)
			m.emission_energy_multiplier = 0.6
			m.roughness = 0.15
		"amber":
			m.albedo_color = Color(1.0, 0.55, 0.05)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.5, 0.05)
			m.emission_energy_multiplier = 0.8
			m.roughness = 0.2
	_mats[kind] = m
	return m


static func _mat_color(kind: String, c: Color) -> StandardMaterial3D:
	var key := "%s_%s" % [kind, c.to_html(false)]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = 0.25
	m.roughness = 0.35
	_mats[key] = m
	return m
