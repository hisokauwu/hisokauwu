## (round 21) The camera's view for the shadow level's leaves (foliage.gdshaderinc, FOLIAGE_SHADOW):
## every frame, after the camera has moved, the planes of the camera's view (world space, normals
## out of the view) go to global shader uniforms. The leaves of a plant whose shadow cannot fall on
## anything the camera sees within the shadow's distance are then not drawn into the shadow map.
## Measured on the Infinix GT30 Pro (round 20, dense forest, stopped): the shadow level's leaves
## cost ~7 ms of GPU, the whole sun shadow ~9 ms; on the phone that cost is filling the shadow map.
##
## The margin (MARGIN m, plus ANGLE_MARGIN rad of the distance) covers a frame of the camera's
## movement and turning, so no shadow is cut at the edge of the screen. `enabled` false (the A/B of
## the phone test, the tests' "before") draws every plant within the shadow's reach, as before.
class_name ShadowViewCull
extends Node

const MARGIN := 3.0
const ANGLE_MARGIN := 0.1
static var enabled := true
static var debug_cull_all := false ## (the tests: every plant culled, to see the shader reads the planes)
static var _globals_added := false
## the values sent last (the tests: global_shader_parameter_get reads nothing back at run time)
static var sent_on := false
static var sent_planes: Array[Vector4] = []
static var sent_light := Vector4(0, -1, 0, MARGIN)

var sun: DirectionalLight3D
var stats := {"frames": 0}


static func register_globals() -> void:
	if _globals_added:
		return
	_globals_added = true
	RenderingServer.global_shader_parameter_add("shc_on", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	for i in 6:
		RenderingServer.global_shader_parameter_add("shc_p%d" % i, RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4.ZERO)
	RenderingServer.global_shader_parameter_add("shc_light", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0, -1, 0, MARGIN))
	RenderingServer.global_shader_parameter_add("shc_split", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4.ZERO)


func _ready() -> void:
	register_globals()
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100000 # after the camera and the truck have moved this frame


func _process(_d: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if not enabled or cam == null or sun == null or not is_instance_valid(sun) or not sun.shadow_enabled:
		RenderingServer.global_shader_parameter_set("shc_on", 0.0)
		sent_on = false
		return
	var xf := cam.get_global_transform_interpolated()
	var fwd := -xf.basis.z.normalized()
	var reach := sun.directional_shadow_max_distance
	var planes := cam.get_frustum() # near, far, left, top, right, bottom; normals out of the view
	# the four sides, each turned outwards by ANGLE_MARGIN (about the camera's position: the margin
	# grows with the distance, as a turn of the camera moves far points more)
	var side := []
	for i in [2, 3, 4, 5]:
		var pl: Plane = planes[i]
		var n := pl.normal
		# turn the normal away from the view direction: the plane opens up
		var axis := n.cross(fwd)
		if axis.length() > 1e-4:
			n = n.rotated(axis.normalized(), -ANGLE_MARGIN)
			if n.dot(fwd) > pl.normal.dot(fwd): # (the turn went the wrong way: the other side)
				n = pl.normal.rotated(axis.normalized(), ANGLE_MARGIN)
		var o := xf.origin
		side.append(Vector4(n.x, n.y, n.z, n.dot(o)))
	# behind the camera; beyond the shadow's distance (the depth along the view)
	var o := xf.origin
	side.append(Vector4(-fwd.x, -fwd.y, -fwd.z, -fwd.dot(o)))
	var far_o := o + fwd * reach
	side.append(Vector4(fwd.x, fwd.y, fwd.z, fwd.dot(far_o)))
	sent_planes.clear()
	for i in 6:
		RenderingServer.global_shader_parameter_set("shc_p%d" % i, side[i])
		sent_planes.append(side[i])
	_send_splits(cam, xf, reach)
	var ld := -sun.global_transform.basis.z.normalized() # where the light goes
	sent_light = Vector4(ld.x, ld.y, ld.z, MARGIN if not debug_cull_all else -1.0e6)
	RenderingServer.global_shader_parameter_set("shc_light", sent_light)
	RenderingServer.global_shader_parameter_set("shc_on", 1.0)
	sent_on = true
	stats["frames"] += 1


## Each split of the sun's shadow (two: WorldDrive._world_shadows) covers one depth range of the
## view: the first from the camera to split_1 of the shadow's distance, the second from there on.
## Godot draws every caster inside a split's box into it, so a plant whose shadow falls only on the
## near range was drawn into the far split as well, and the other way round. The shader tells the
## split it is drawing by the size of its square (1 / PROJECTION_MATRIX[0][0]): the half size Godot
## gives it (RendererSceneCull::_light_instance_setup_directional_shadow, Godot 4.5: the radius of
## the sphere around the 8 corners of the split's slice of view, a texel more on each side, plus the
## soft shadow's spread), worked out the same way here. shc_split: (half size of the first split,
## of the second, the depth where the second starts, per_split on); a square of neither size (a
## change Godot made, another light): the whole view's test, as without this.
static var per_split := true
static var debug_split := 0 ## (the tests: 1 = nothing drawn in the first split, 2 = in the second)


func _send_splits(cam: Camera3D, xf: Transform3D, reach: float) -> void:
	if not per_split or sun.directional_shadow_mode != DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS:
		RenderingServer.global_shader_parameter_set("shc_split", Vector4.ZERO)
		sent_split = Vector4.ZERO
		return
	var pr := cam.get_camera_projection()
	var near := pr.get_z_near()
	var far := minf(reach, pr.get_z_far())
	far = maxf(far, near + 0.001)
	var d1 := near + sun.directional_shadow_split_1 * (far - near)
	var tan_h := tan(deg_to_rad(pr.get_fov()) * 0.5) # (Godot: horizontal; the slice keeps it)
	var aspect := pr.get_aspect()
	var ts := float(GraphicsSettings.shadow()[2]) * 0.5
	var hs := []
	for rng in [[near, d1], [d1, far]]:
		var pts := []
		var c := Vector3.ZERO
		for d: float in rng:
			var hw := d * tan_h
			var hh := hw / aspect
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var p := xf * Vector3(sx * hw, sy * hh, -d)
					pts.append(p)
					c += p
		c /= 8.0
		var r := 0.0
		for p: Vector3 in pts:
			r = maxf(r, c.distance_to(p))
		r *= ts / (ts - 2.0)
		var expand := 0.0
		if sun.light_angular_distance > 0.0:
			expand = tan(deg_to_rad(sun.light_angular_distance)) * (2.0 * r + sun.directional_shadow_pancake_size)
		hs.append(r + expand)
	sent_split = Vector4(hs[0], hs[1], d1, 1.0 + debug_split)
	RenderingServer.global_shader_parameter_set("shc_split", sent_split)


static var sent_split := Vector4.ZERO


## The same test as the shader (the tests): would the shadow of a plant at `o`, `h` m tall, be
## drawn? Reads the values the last frame sent.
static func casts_into_view(o: Vector3, h: float) -> bool:
	if not sent_on:
		return true
	var lw := sent_light
	var l := Vector3(lw.x, lw.y, lw.z)
	var c := o + Vector3(0.0, 0.55 * h, 0.0)
	var r := 0.7 * h + lw.w
	var drop := 0.55 * h + 12.0
	var e := c + l * minf(drop / maxf(-l.y, 0.08), 150.0)
	for i in 6:
		var p := sent_planes[i]
		var n := Vector3(p.x, p.y, p.z)
		if n.dot(c) - p.w > r and n.dot(e) - p.w > r:
			return false
	return true


## As the shader in one split (0 the first, 1 the second): the split's own depth range of the view.
static func casts_into_split(o: Vector3, h: float, split: int) -> bool:
	if not sent_on:
		return true
	if sent_split.w < 0.5:
		return casts_into_view(o, h)
	var keep := sent_planes.duplicate()
	if split == 0:
		var p5: Vector4 = sent_planes[5]
		p5.w -= (sent_planes[5].w + sent_planes[4].w) - sent_split.z
		sent_planes[5] = p5
	else:
		var p4: Vector4 = sent_planes[4]
		p4.w -= sent_split.z
		sent_planes[4] = p4
	var res := casts_into_view(o, h)
	sent_planes.assign(keep)
	return res
