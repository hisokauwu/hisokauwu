## Dust behind the wheels on dry ground: one small GPU particle emitter per wheel, fed from the
## wheels' state (read only: contact, speed, slip) and the surface under each tyre.
##
## Surface: what the wheel stands on, from a short ray of its own (layer 1, like the wheel rays):
##   terrain -> DIRT (less where the ground is wet or grassy), verge gravel and batters -> GRAVEL
##   (lighter, paler, fewer puffs), asphalt / paved areas / bridges -> none.
## Intensity 0..1 grows with speed, wheel slip (spin, lock, skid) and throttle on the driven
## wheels; the rear wheels raise more than the front ones. Particles fade out over their life.
##
## Cost (mobile): 4-6 emitters of at most 28 billboards, alpha blended, unshaded, no shadows; one
## ray per wheel every DUST_RAY_EVERY physics ticks.
class_name WheelDust
extends Node3D

enum Surface { NONE, ASPHALT, GRAVEL, DIRT }

const DUST_RAY_EVERY := 3
const AMOUNT_REAR := 28
const AMOUNT_FRONT := 10
const LIFETIME := 1.8
const DIRT_COLOR := Color(0.62, 0.52, 0.39)
const GRAVEL_COLOR := Color(0.74, 0.71, 0.64)

var region: WorldRegion
var truck: TruckVehicle
var emitters: Array[GPUParticles3D] = []
var intensity := PackedFloat32Array() ## per wheel, smoothed, 0..1
var surface: Array[int] = [] ## per wheel, Surface
var _tick := 0
var _ray := PhysicsRayQueryParameters3D.new()
var _mat_dirt: ParticleProcessMaterial
var _mat_gravel: ParticleProcessMaterial


func setup(p_region: WorldRegion, p_truck: TruckVehicle) -> void:
	region = p_region
	truck = p_truck
	_ray.collision_mask = 1
	_ray.exclude = [truck.get_rid()]
	_mat_dirt = _process_material(DIRT_COLOR, 1.0)
	_mat_gravel = _process_material(GRAVEL_COLOR, 0.7)
	var draw := _draw_mesh()
	for w in truck.wheels:
		var p := GPUParticles3D.new()
		p.name = "Dust_" + w.name
		p.amount = AMOUNT_FRONT if w.is_front else AMOUNT_REAR
		p.lifetime = LIFETIME
		p.local_coords = false
		p.emitting = false
		p.amount_ratio = 0.0
		p.process_material = _mat_dirt
		p.draw_pass_1 = draw
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.visibility_aabb = AABB(Vector3(-6, -1, -6), Vector3(12, 6, 12))
		p.fixed_fps = 30
		p.interpolate = true
		add_child(p)
		emitters.append(p)
		intensity.append(0.0)
		surface.append(Surface.NONE)


func _physics_process(delta: float) -> void:
	if truck == null:
		return
	_tick += 1
	var space := truck.get_world_3d().direct_space_state
	var drive := clampf(truck.throttle_input, 0.0, 1.0)
	for k in truck.wheels.size():
		var w: TruckWheel = truck.wheels[k]
		if (_tick + k) % DUST_RAY_EVERY == 0:
			surface[k] = surface_at(space, w) if w.contact else Surface.NONE
		var target := target_intensity(w, surface[k], drive)
		# rise quickly, settle more slowly (a cloud does not vanish at once)
		var rate := 5.0 if target > intensity[k] else 2.0
		intensity[k] = move_toward(intensity[k], target, rate * delta)
		_drive_emitter(k, w)


## 0..1 for a wheel on surface `s`: speed, slip and (driven wheels) throttle.
static func target_intensity(w: TruckWheel, s: int, throttle: float) -> float:
	if not w.contact or s == Surface.NONE or s == Surface.ASPHALT:
		return 0.0
	var v := absf(w.long_speed)
	var speed := clampf((v - 1.5) / 16.0, 0.0, 1.0)
	var slip := clampf(absf(w.slip_ratio) * 2.5 + w.skid + absf(w.lat_speed) * 0.15, 0.0, 1.0)
	var accel := throttle * clampf(v / 4.0, 0.25, 1.0) * 0.35 if w.driven else 0.0
	var raw := clampf(0.75 * speed + 0.6 * slip + accel, 0.0, 1.0)
	if v < 0.4 and slip < 0.2:
		raw = 0.0
	var ground := 1.0 if s == Surface.DIRT else 0.55
	return raw * ground * (0.45 if w.is_front else 1.0)


func _drive_emitter(k: int, w: TruckWheel) -> void:
	var p := emitters[k]
	var on := intensity[k] > 0.03
	if on:
		p.process_material = _mat_gravel if surface[k] == Surface.GRAVEL else _mat_dirt
		# just behind the tyre's contact patch, a little above the ground
		var back := -truck.global_transform.basis.z * signf(w.long_speed if absf(w.long_speed) > 0.1 else 1.0)
		p.global_position = w.hit_point + back * (w.radius * 0.8) + w.hit_normal * 0.35
		p.amount_ratio = clampf(intensity[k], 0.15, 1.0)
	if p.emitting != on:
		p.emitting = on


## What the wheel stands on.
func surface_at(space: PhysicsDirectSpaceState3D, w: TruckWheel) -> int:
	_ray.from = w.hit_point + w.hit_normal * 0.4
	_ray.to = w.hit_point - w.hit_normal * 0.4
	var hit := space.intersect_ray(_ray)
	if hit.is_empty():
		return Surface.NONE
	var col := hit.collider as Node
	var n := str(col.name)
	if n == "TerrainCollision":
		return Surface.DIRT if dryness(w.hit_point) > 0.25 else Surface.GRAVEL
	if n.begins_with("SkirtBatters"):
		return Surface.GRAVEL
	var at := n.find("_col_")
	if at > 0 and not n.begins_with("Junction") and not n.begins_with("LayBy"):
		var rd := region.road(n.substr(0, at))
		if rd != null:
			var chunk := int(n.substr(at + 5))
			return Surface.GRAVEL if _beyond_paved(rd, chunk, hit.position) else Surface.ASPHALT
	return Surface.ASPHALT


## Dry, bare ground 0..1 at p (dust): the terrain's dirt and wet maps.
func dryness(p: Vector3) -> float:
	var t := region.terrain
	var fx := clampi(roundi((p.x - t.origin.x) / t.spacing), 0, t.n - 1)
	var fz := clampi(roundi((p.z - t.origin.y) / t.spacing), 0, t.n - 1)
	var k := fz * t.n + fx
	return clampf((0.55 + 0.45 * t.dirt[k]) * (1.0 - t.wet[k]), 0.0, 1.0)


## p lies outside the paved width of rd, searched among the rows of collision chunk `chunk`.
static func _beyond_paved(rd: RoadPath, chunk: int, p: Vector3) -> bool:
	var r0 := clampi(chunk * RoadBuilder.ROWS_PER_CHUNK, 0, rd.rows() - 1)
	var r1 := mini(r0 + RoadBuilder.ROWS_PER_CHUNK, rd.rows() - 1)
	var best := INF
	var bi := r0
	for i in range(r0, r1 + 1):
		var d := Vector2(rd.row_pos[i].x - p.x, rd.row_pos[i].z - p.z).length_squared()
		if d < best:
			best = d
			bi = i
	var lat := absf((p - rd.row_pos[bi]).dot(rd.row_right[bi]))
	return lat > rd.profile.paved_half_width() + 0.05


static func _process_material(col: Color, size: float) -> ParticleProcessMaterial:
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3(0, 1, 0)
	m.spread = 50.0
	m.initial_velocity_min = 0.8
	m.initial_velocity_max = 2.2
	m.gravity = Vector3(0, 0.35, 0) # warm dust drifts up a little
	m.inherit_velocity_ratio = 0.3 # dragged along by the tyre for a moment
	m.damping_min = 0.8
	m.damping_max = 1.6
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.25
	m.scale_min = 0.9 * size
	m.scale_max = 1.5 * size
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.5))
	sc.add_point(Vector2(1.0, 2.0))
	var sct := CurveTexture.new()
	sct.curve = sc
	m.scale_curve = sct
	var g := Gradient.new()
	g.set_color(0, Color(col, 0.0))
	g.set_color(1, Color(col, 0.0))
	g.add_point(0.1, Color(col, 0.6))
	g.add_point(0.5, Color(col, 0.32))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	gt.width = 64
	m.color_ramp = gt
	m.angle_min = 0.0
	m.angle_max = 360.0
	return m


## One soft round puff: a billboard quad, unshaded, alpha from a radial gradient.
static func _draw_mesh() -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(1.4, 1.4)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.55))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	mat.albedo_texture = tex
	q.material = mat
	return q
