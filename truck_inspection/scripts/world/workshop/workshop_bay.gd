## (phase E, 15 Dec 2026) Watches whether the truck stands in a service position of the workshop
## hall and offers the workshop screen (Phase D's GarageUi) only then: an "OPEN WORKSHOP" button at
## the top of the screen, under the money. Elsewhere on the map there is no way to open it.
##
## A service position: inside the hall, in one of its two lanes; over the inspection pit (both axles
## between the marks at the ends of the open pit, the axles' centre at most MAX_PIT_OFFSET from
## the pit's line) or in the flat bay between its column lifts (at most MAX_BAY_OFFSET); the truck
## square to the lane (either way round, at most MAX_YAW); all wheels on the ground; stopped
## (under STOP_KMH) for STOP_TIME. Near the hall a short hint says what is missing.
class_name WorkshopBay
extends Node

signal open_requested

const MAX_PIT_OFFSET := 0.15
const MAX_BAY_OFFSET := 0.5
const MAX_YAW := 3.0 ## degrees
const STOP_KMH := 0.5
const STOP_TIME := 1.0
const PIT_ZONE := WorkshopPit.OPEN * 0.5 - 0.5 ## the marks at the ends of the open pit
const BAY_ZONE := 3.6 ## the flat bay: between its lifts
const NEAR := 90.0 ## m from the hall's centre: hints only this near (nothing is computed further)

const ES := {
	"OPEN WORKSHOP": "ABRIR TALLER",
	"Truck workshop": "Taller de camiones",
	"Truck workshop: drive into a lane and stop over the pit": "Taller de camiones: entra en un carril y para sobre el foso",
	"Line the truck up with the pit": "Alinea el camión con el foso",
	"Line the truck up in the bay": "Alinea el camión en la bahía",
	"Straighten the truck": "Endereza el camión",
	"Drive forward to the marked zone": "Avanza hasta la zona marcada",
	"Back up to the marked zone": "Retrocede hasta la zona marcada",
	"Stop the truck": "Detén el camión",
	"Truck in position": "Camión en posición",
}
static var _texts_added := false

var truck: TruckVehicle
var layer: CanvasLayer
var box: VBoxContainer
var hint: Label
var button: Button
var state := "far" ## far | yard | hall | lane | ready
var lane := "" ## pit | bay
var detail := {} ## the last evaluation (for the tests)
var _still := 0.0
var site_node: Node3D ## the workshop the truck is at (the nearest one; null far from all)
var enabled := true ## false while the workshop screen is open


static func register_texts() -> void:
	if _texts_added:
		return
	var t := Translation.new()
	t.locale = "es_419"
	for k: String in ES:
		t.add_message(k, ES[k])
	TranslationServer.add_translation(t)
	_texts_added = true


func setup(p_truck: TruckVehicle, parent_ui: Node) -> void:
	register_texts()
	truck = p_truck
	name = "WorkshopBay"
	layer = CanvasLayer.new()
	layer.name = "WorkshopBayLayer"
	layer.layer = 2
	parent_ui.add_child(layer)
	box = VBoxContainer.new()
	box.name = "WorkshopPrompt"
	box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.offset_top = 76.0
	box.offset_left = -220.0
	box.offset_right = 220.0
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(box)
	hint = Label.new()
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_theme_font_size_override("font_size", 19)
	hint.add_theme_color_override("font_color", Color(1, 0.95, 0.75))
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	hint.add_theme_constant_override("outline_size", 4)
	box.add_child(hint)
	button = Button.new()
	button.name = "OpenWorkshop"
	button.text = I18n.t("OPEN WORKSHOP")
	button.custom_minimum_size = Vector2(300, 58)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 24)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.66, 0.05)
	sb.set_corner_radius_all(10)
	sb.border_color = Color(0.1, 0.1, 0.1)
	sb.set_border_width_all(2)
	button.add_theme_stylebox_override("normal", sb)
	var sbh := sb.duplicate() as StyleBoxFlat
	sbh.bg_color = Color(1.0, 0.76, 0.2)
	button.add_theme_stylebox_override("hover", sbh)
	button.add_theme_stylebox_override("pressed", sbh)
	button.add_theme_color_override("font_color", Color(0.08, 0.08, 0.08))
	button.add_theme_color_override("font_hover_color", Color(0.08, 0.08, 0.08))
	button.add_theme_color_override("font_pressed_color", Color(0.08, 0.08, 0.08))
	button.pressed.connect(press)
	box.add_child(button)
	_show("", false)


## The button's action: opens the workshop only if the truck is (still) in position.
func press() -> void:
	if state == "ready" and enabled:
		open_requested.emit()


func _show(text: String, ready: bool) -> void:
	hint.text = text
	hint.visible = text != ""
	button.visible = ready
	button.text = I18n.t("OPEN WORKSHOP")
	box.visible = hint.visible or ready
	box.reset_size()
	box.offset_left = -220.0
	box.offset_right = 220.0


func _physics_process(delta: float) -> void:
	if truck == null or WorkshopBuilder.nodes.is_empty():
		return
	var e := evaluate()
	detail = e
	var moving: bool = e.get("kmh", 0.0) >= STOP_KMH
	if e["ok_pose"] and not moving:
		_still += delta
	else:
		_still = 0.0
	var prev := state
	state = e["state"]
	lane = e.get("lane", "")
	if state == "lane" and e["ok_pose"]:
		state = "ready" if _still >= STOP_TIME else "lane"
	if not enabled:
		_show("", false)
		return
	match state:
		"far", "hall_out":
			_show("", false)
		"yard":
			_show(I18n.t("Truck workshop: drive into a lane and stop over the pit"), false)
		"ready":
			_show(I18n.t("Truck in position"), true)
		_:
			_show(I18n.t(str(e.get("hint", ""))), false)
	if prev != state and state == "ready":
		print("WORKSHOP: truck in position (%s), offset %.2f m, yaw %.1f°" % [lane, e.get("offset", 0.0), e.get("yaw", 0.0)])


## Where the truck stands, against the hall's lanes. Returns {"state", "ok_pose", "hint", "lane",
## "offset", "yaw", "front", "rear", "kmh", "contacts"} (positions along the lane, site x).
func evaluate() -> Dictionary:
	var out := {"state": "far", "ok_pose": false, "hint": ""}
	site_node = WorkshopBuilder.node_near(truck.global_position, NEAR + 20.0)
	if site_node == null:
		return out
	out["site"] = site_node.name
	var site := site_node.global_transform
	var p := site.affine_inverse() * truck.global_position
	if Vector2(p.x, p.z).length() > NEAR:
		return out
	var hw := WorkshopSite.HALL_SIZE * 0.5
	var in_hall := absf(p.x) < hw.x and absf(p.z) < hw.y and absf(p.y) < 4.0
	var y := WorkshopSite.YARD
	if not in_hall:
		out["state"] = "yard" if y.has_point(Vector2(p.x, p.z)) else "hall_out"
		return out
	# axles: the mean of the front wheels and of the rear wheels (site frame)
	var fsum := Vector3.ZERO
	var rsum := Vector3.ZERO
	var nf := 0
	var nr := 0
	var contacts := 0
	for w: TruckWheel in truck.wheels:
		var wp := site.affine_inverse() * (truck.global_transform * w.center)
		if w.is_front:
			fsum += wp
			nf += 1
		else:
			rsum += wp
			nr += 1
		if w.contact:
			contacts += 1
	var front := fsum / maxf(nf, 1)
	var rear := rsum / maxf(nr, 1)
	var lane_z := WorkshopSite.PIT_LANE_Z if absf(p.z - WorkshopSite.PIT_LANE_Z) < absf(p.z - WorkshopSite.BAY2_Z) else WorkshopSite.BAY2_Z
	var is_pit := lane_z == WorkshopSite.PIT_LANE_Z
	var axis := front - rear
	var yaw := rad_to_deg(acos(clampf(absf(axis.x) / maxf(Vector2(axis.x, axis.z).length(), 1e-4), 0.0, 1.0)))
	var offset := ((front.z + rear.z) * 0.5) - lane_z
	var zone := PIT_ZONE if is_pit else BAY_ZONE
	var max_off := MAX_PIT_OFFSET if is_pit else MAX_BAY_OFFSET
	var kmh := absf(truck.speed_kmh())
	out["lane"] = "pit" if is_pit else "bay"
	out["offset"] = offset
	out["yaw"] = yaw
	out["front"] = front.x
	out["rear"] = rear.x
	out["kmh"] = kmh
	out["contacts"] = contacts
	if absf(offset) > 2.0:
		out["state"] = "hall"
		out["hint"] = "Line the truck up with the pit" if is_pit else "Line the truck up in the bay"
		return out
	out["state"] = "lane"
	var in_zone := absf(front.x) <= zone and absf(rear.x) <= zone
	if absf(offset) > max_off:
		out["hint"] = "Line the truck up with the pit" if is_pit else "Line the truck up in the bay"
	elif yaw > MAX_YAW:
		out["hint"] = "Straighten the truck"
	elif not in_zone:
		# the zone is ahead of the cab or behind it
		var dir := signf(front.x - rear.x) # the way the truck faces along the lane
		var mid := (front.x + rear.x) * 0.5
		out["hint"] = "Drive forward to the marked zone" if signf(-mid) == dir else "Back up to the marked zone"
	elif contacts < truck.wheels.size():
		out["hint"] = "Stop the truck"
	else:
		out["ok_pose"] = true
		out["hint"] = "Stop the truck"
	return out
