## Phase D: the workshop's 3D view of the truck. A truck model of its own (TruckModel, the same
## model and fit as the driving truck) in a world of its own (SubViewport with its own World3D):
## the driving truck is never touched by the preview. The view turns round the truck (drag with
## one finger or the mouse), zooms (pinch / wheel / the + − buttons) and has set views (front,
## side, rear, 3/4, cab interior). Built when the workshop opens and freed when it closes.
class_name GaragePreview
extends SubViewportContainer

const VIEWS := {
	"three_quarter": [deg_to_rad(35.0), deg_to_rad(14.0), 12.5],
	"front": [0.0, deg_to_rad(6.0), 11.0],
	"side": [deg_to_rad(90.0), deg_to_rad(6.0), 12.5],
	"rear": [deg_to_rad(200.0), deg_to_rad(12.0), 12.5],
	"top": [deg_to_rad(35.0), deg_to_rad(55.0), 14.0],
}
const MIN_DIST := 6.0
const MAX_DIST := 22.0
const TARGET := Vector3(0.0, 1.7, -0.9) ## the middle of the truck (truck frame, metres)

var viewport: SubViewport
var camera: Camera3D
var truck_root: Node3D
var model: TruckModel
var yaw := deg_to_rad(35.0)
var pitch := deg_to_rad(14.0)
var dist := 12.5
var interior := false
var _touches := {}
var _pinch := 0.0


## cfg: the driving truck's VehicleConfig (read only: the same size and wheel places).
func setup(cfg: VehicleConfig) -> void:
	name = "GaragePreview"
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.handle_input_locally = false
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.32, 0.42, 0.55)
	sm.sky_horizon_color = Color(0.62, 0.66, 0.7)
	sm.ground_bottom_color = Color(0.18, 0.18, 0.2)
	sm.ground_horizon_color = Color(0.45, 0.46, 0.48)
	sky.sky_material = sm
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	viewport.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	viewport.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25.0, 215.0, 0.0)
	fill.light_energy = 0.35
	viewport.add_child(fill)
	var floor_mi := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 9.0
	disc.bottom_radius = 9.0
	disc.height = 0.1
	disc.radial_segments = 48
	floor_mi.mesh = disc
	floor_mi.position = Vector3(0, -0.05, -0.9)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.22, 0.23, 0.25)
	fm.roughness = 0.85
	floor_mi.material_override = fm
	viewport.add_child(floor_mi)
	truck_root = Node3D.new()
	truck_root.name = "PreviewTruck"
	viewport.add_child(truck_root)
	var visual := Node3D.new()
	visual.name = "Visual"
	truck_root.add_child(visual)
	model = MercedesModel.new() # builds every model (the Scania ones through TruckModel)
	if not model.build(visual, cfg, cfg.visual_model):
		push_warning("GaragePreview: the truck model could not be built")
	camera = Camera3D.new()
	camera.fov = 42.0
	camera.near = 0.05
	camera.far = 200.0
	viewport.add_child(camera)
	camera.current = true
	set_view("three_quarter")


func set_view(v: String) -> void:
	if v == "interior":
		interior = true
		_look_yaw = 0.0
	elif VIEWS.has(v):
		interior = false
		yaw = VIEWS[v][0]
		pitch = VIEWS[v][1]
		dist = VIEWS[v][2]
	_place_camera()


func zoom(f: float) -> void:
	if interior:
		camera.fov = clampf(camera.fov * f, 35.0, 80.0)
	else:
		dist = clampf(dist * f, MIN_DIST, MAX_DIST)
	_place_camera()


func _place_camera() -> void:
	if camera == null:
		return
	if interior and model and model.has_cabin_eye:
		# from the passenger's place, looking across at the driver's seat, the wheel and the dashboard
		var eye := model.cabin_eye
		camera.fov = 75.0
		camera.position = Vector3(-eye.x * 0.85, eye.y + 0.08, eye.z - 0.35)
		var target := Vector3(eye.x * 0.35, eye.y - 0.45, eye.z + 0.6)
		var dir := (target - camera.position).rotated(Vector3.UP, _look_yaw)
		camera.look_at(camera.position + dir, Vector3.UP)
		return
	camera.fov = 42.0
	pitch = clampf(pitch, deg_to_rad(-5.0), deg_to_rad(70.0))
	var off := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	camera.position = TARGET + off
	camera.look_at(TARGET, Vector3.UP)


var _look_yaw := 0.0 ## interior view: turn of the head (rad)


func orbit(dx: float, dy: float) -> void:
	if interior:
		_look_yaw = clampf(_look_yaw - dx * 0.006, -1.4, 1.4)
	else:
		yaw -= dx * 0.008
		pitch += dy * 0.006
	_place_camera()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position
		else:
			_touches.erase(t.index)
		_pinch = 0.0
		accept_event()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_touches[d.index] = d.position
		if _touches.size() >= 2:
			var k: Array = _touches.keys()
			var l: float = (_touches[k[0]] as Vector2).distance_to(_touches[k[1]])
			if _pinch > 0.0 and l > 1.0:
				zoom(_pinch / l)
			_pinch = l
		else:
			orbit(d.relative.x, d.relative.y)
		accept_event()
	elif event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		if DisplayServer.is_touchscreen_available() and not _touches.is_empty():
			return # the touch events above already turned the view
		var m := event as InputEventMouseMotion
		orbit(m.relative.x, m.relative.y)
		accept_event()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(0.9)
		elif b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.1)
		accept_event()


## Shows `setup` on the preview truck (the driving truck is not touched).
func show_setup(setup: TruckSetup) -> void:
	TruckLooks.apply(model, setup)


## An image of the preview (for the tests).
func snapshot() -> Image:
	return viewport.get_texture().get_image()
