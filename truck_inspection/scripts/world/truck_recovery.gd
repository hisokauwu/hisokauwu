## Recovery after an overturn. When the truck has been lying on its side or roof (or is stuck
## with its wheels off the ground) and has stopped, a "RECOVER TRUCK" button appears. It asks
## for confirmation (game paused) and then sets the truck back on its wheels in the nearest lane
## of the nearest road, facing the way it was heading, parking brake on, gearbox in N.
## Uses the driving scene's own menu; the driving scripts are not changed.
class_name TruckRecovery
extends Node

const TILT_UP_Y := 0.6 ## body up vector below this (tilt over ~53°) = overturned
const STILL_SPEED := 1.5 ## m/s
const SHOW_AFTER := 1.5 ## s overturned and nearly still before the button appears

const TEXTS := {
	"RECOVER TRUCK": "ENDEREZAR CAMIÓN",
	"RECOVER TRUCK?": "¿ENDEREZAR CAMIÓN?",
	"The truck is put back on its wheels in the nearest lane, parking brake on.": "El camión vuelve a quedar sobre sus ruedas en el carril más cercano, con el freno de estacionamiento puesto.",
	"Truck recovered": "Camión enderezado",
	"CANCEL": "CANCELAR",
}

var main: Node3D
var truck: TruckVehicle
var region: WorldRegion
var button: UiButton
var overturned_time := 0.0


func setup(p_main: Node3D, p_region: WorldRegion) -> void:
	main = p_main
	region = p_region
	truck = main.get("truck")
	_add_translations()
	button = UiButton.new()
	button.id = "recover"
	button.text = "RECOVER TRUCK"
	button.visible = false
	button.pressed.connect(ask)
	(main.get("ui_layer") as CanvasLayer).add_child(button)
	(main.get("menu") as UiMenu).chosen.connect(_on_menu)
	get_viewport().size_changed.connect(_layout)
	_layout()


func _add_translations() -> void:
	var tr := Translation.new()
	tr.locale = "es_419"
	for k: String in TEXTS:
		tr.add_message(k, TEXTS[k])
	TranslationServer.add_translation(tr)


func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	var u := UiLayout.unit(vp)
	button.size = Vector2(230.0, 54.0) * u
	button.position = Vector2((vp.x - button.size.x) * 0.5, 96.0 * u)


## Lying on its side or roof, or tilted with fewer than two wheels on the ground.
func is_overturned() -> bool:
	var up_y := truck.global_transform.basis.y.y
	if up_y < TILT_UP_Y:
		return true
	var down := 0
	for w in truck.wheels:
		if w.contact:
			down += 1
	return down < 2 and up_y < 0.9


func _physics_process(delta: float) -> void:
	if truck == null:
		return
	if is_overturned() and truck.linear_velocity.length() < STILL_SPEED:
		overturned_time += delta
	else:
		overturned_time = 0.0
	var show := overturned_time >= SHOW_AFTER
	if button.visible != show:
		button.visible = show


## Confirmation dialog (pauses the game like the driving menu).
func ask() -> void:
	main.call("set_paused", true)
	(main.get("menu") as UiMenu).open("RECOVER TRUCK?", [["recover_yes", "RECOVER TRUCK"], ["resume", "CANCEL"]],
		"The truck is put back on its wheels in the nearest lane, parking brake on.")


func _on_menu(item: String) -> void:
	if item == "recover_yes":
		recover()
		main.call("close_menu")
		main.call("flash", "Truck recovered")


## Upright in the nearest lane of the nearest road, facing the direction closest to the truck's.
func recover() -> void:
	var p := truck.global_position
	var best: RoadPath = null
	var best_sl := Vector2.ZERO
	var best_d := INF
	for r in region.roads:
		var sl := r.nearest(p)
		var c := r.frame_at(sl.x, sl.y).origin
		var d := Vector2(c.x - p.x, c.z - p.z).length() + absf(c.y - p.y) * 0.5
		var off := maxf(absf(sl.y) - r.profile.paved_half_width(), 0.0)
		d += off
		if d < best_d:
			best_d = d
			best = r
			best_sl = sl
	if best == null:
		return
	var fwd := truck.global_transform.basis.z
	var tangent := best.frame_at(best_sl.x).basis.z
	var dir := 1 if fwd.dot(tangent) >= 0.0 else -1
	var lane := best.profile.lane_width * 0.5 * dir
	var xf := best.frame_at(best_sl.x, lane, dir)
	truck.place(Transform3D(xf.basis, xf.origin + Vector3(0, 0.05, 0)))
	truck.handbrake = true
	truck.drivetrain.set_selector("N", 0.0)
	var assists: Variant = main.get("assists")
	if assists:
		assists.reset()
	overturned_time = 0.0
	button.visible = false
	truck.reset_physics_interpolation()
	(main.get("camera") as Node).call("reset_physics_interpolation")
