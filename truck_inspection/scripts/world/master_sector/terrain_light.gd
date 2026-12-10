## (12 Dec 2026) The mountains' shadows and the valleys' shade over the whole map, for every
## surface of the world (sky_shading.gdshaderinc): the sun's shadow map only reaches 35-90 m from
## the truck, so beyond it a slope behind a ridge was lit as fully as one facing the sun.
##
## Heights: the terrain model (MasterTerrainModel.height, the same heights as the sectors' and the
## horizon's ground) on a 64 m grid over the map, sampled once on worker threads at the start.
## Sun: for the light's direction (the sun, or the moon at night), a sweep from the side facing
## the light computes, for every cell, the height of the shadow line cast by all the ground towards
## the light; ground under that line is in shadow (soft over SOFT_M metres, so the edge of a
## mountain's shadow is a penumbra, not a step of 64 m cells). One sweep visits every cell once
## (about 400 000 cells): it runs on a worker thread whenever the light has turned by STEP_DEG,
## and the shaders cross-fade from the last map to the new one over BLEND_S seconds, so shadows
## glide with the sun instead of jumping.
## Valleys: a broad shade of the sky's light in hollows and at the foot of slopes (the ground's
## height under the mean of its surroundings), computed once.
## The truck and the ground near it are lit by the scene's sun itself: where the camera is in a
## mountain's or a cloud's shadow the sun's light is dimmed by as much (sun_factor), and the
## shaders correct the far surfaces by the same amount (land_cam_lit), so nothing is lit twice and
## a cloud passing over the road darkens the truck too.
## Clouds: the same noise, size and wind as cloud_shadow.gdshaderinc; their time (cloud_time) is
## set here, so the shaders and this sampling agree.
class_name TerrainLight
extends Node

const CELL := 64.0
const SOFT_M := 30.0 ## shadow line this far above the ground: full shadow (soft edge below)
const STEP_DEG := 0.8 ## a new map when the light has turned this much
const BLEND_S := 2.5 ## cross-fade from one map to the next (seconds)
const AO_RADIUS := 4 ## cells (256 m) of the mean the valleys' shade compares with
const AO_DEPTH := 220.0 ## metres under that mean for the deepest shade
const AO_MIN := 0.62 ## sky light left there

const CLOUD_M := 3100.0 ## as cloud_shadow.gdshaderinc
const CLOUD_WIND := Vector2(9.0, 5.0)
const CLOUD_FULL := 0.42 ## TimeOfDay.CLOUD_SHADE
const CLOUD_DARK := 0.65 ## how much of the sun a cloud takes away: thin edges and the sky keep the rest (the truck keeps a faint shadow)

var model: MasterTerrainModel
var tod: TimeOfDay
var w := 0
var h := 0
var heights := PackedFloat32Array()
var heights_ready := false ## the heights are sampled
var tex_a: ImageTexture
var tex_b: ImageTexture
var tex_ao: ImageTexture
var mix_k := 1.0
var cloud_time := 0.0
var _pushed_maps := []
var _pushed_count := -1
var cam_lit := 1.0 ## the light reaching the camera (smoothed): 1 in the sun
var _img_a: Image
var _img_b: Image
var _cloud_img: Image
var _dir_b := Vector3.ZERO ## the light direction of map b (towards the light)
var _have_b := false
var _job := -1
var _job_dir := Vector3.ZERO
var _job_img: Image
var _rows_job := -1
var last_ms := 0.0 ## time of the last sweep (worker thread)
var heights_ms := 0.0
var _t0 := 0


func setup(p_model: MasterTerrainModel, p_tod: TimeOfDay) -> void:
	model = p_model
	tod = p_tod
	w = ceili(MasterWorld.WIDTH_M / CELL) + 1
	h = ceili(MasterWorld.LENGTH_M / CELL) + 1
	heights.resize(w * h)
	var blank := Image.create(4, 4, false, Image.FORMAT_L8)
	blank.fill(Color.WHITE)
	tex_a = ImageTexture.create_from_image(blank)
	tex_b = ImageTexture.create_from_image(blank)
	tex_ao = ImageTexture.create_from_image(blank)
	_t0 = Time.get_ticks_usec()
	_rows_job = WorkerThreadPool.add_group_task(_sample_row, h, -1, true, "terrain light heights")


func _sample_row(j: int) -> void:
	for i in w:
		heights[j * w + i] = model.height(i * CELL, j * CELL)


func _process(delta: float) -> void:
	if _rows_job >= 0 and WorkerThreadPool.is_group_task_completed(_rows_job):
		WorkerThreadPool.wait_for_group_task_completion(_rows_job)
		_rows_job = -1
		heights_ms = (Time.get_ticks_usec() - _t0) / 1000.0
		heights_ready = true
		tex_ao = ImageTexture.create_from_image(_ao_image())
	if _job >= 0 and WorkerThreadPool.is_task_completed(_job):
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
		# the shown mix of a and b becomes a; the new map is b, faded in (the first map: at once)
		var nb := ImageTexture.create_from_image(_job_img)
		if not _have_b:
			tex_a = nb
			_img_a = _job_img
			mix_k = 1.0
		else:
			if mix_k >= 0.5:
				tex_a = tex_b
				_img_a = _img_b
			mix_k = 0.0
		tex_b = nb
		_img_b = _job_img
		_dir_b = _job_dir
		_have_b = true
	var d := light_dir()
	if heights_ready and _job < 0 and d.y > 0.017 and (not _have_b or rad_to_deg(d.angle_to(_dir_b)) > STEP_DEG):
		_job_dir = d
		_job = WorkerThreadPool.add_task(_sweep.bind(d), true, "terrain light")
	mix_k = minf(mix_k + delta / BLEND_S, 1.0)
	cloud_time += delta
	# the light at the camera (smoothed: a cloud's edge takes about a second to pass)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var target := 1.0
	if cam != null:
		target = lit_at(cam.global_position)
	cam_lit = lerpf(cam_lit, target, 1.0 - exp(-delta * 3.0))
	if tod != null and tod.sun != null:
		tod.sun.light_energy = tod.sun_energy * cam_lit
	_push()


func light_dir() -> Vector3:
	if tod == null or tod.sun == null or not tod.sun.is_inside_tree():
		return Vector3.UP
	return tod.sun.global_basis.z.normalized()


## How strongly the mountains' shadows show: full by day and under the moon, none in the hour
## around sunrise and sunset when the light changes side (TimeOfDay.land_strength).
func strength() -> float:
	return tod.land_strength if tod != null else 0.0


## The light reaching a point (local scene coordinates): clouds x mountains, as the shaders.
func lit_at(p: Vector3) -> float:
	var m := Vector2(p.x, p.z) + MasterSectorDefinition.ORIGIN
	var l := 1.0
	var s := strength()
	if heights_ready and _img_a != null and s > 0.0:
		var u := m / CELL
		var la := _bilinear(_img_a, u)
		var lb := _bilinear(_img_b, u) if _img_b != null else la
		l = lerpf(1.0, lerpf(la, lb, mix_k), s)
	return l * cloud_sun(Vector2(p.x, p.z))


## (for the tests) the two parts of lit_at
func debug_at(p: Vector3) -> String:
	var m := Vector2(p.x, p.z) + MasterSectorDefinition.ORIGIN
	var la := _bilinear(_img_a, m / CELL) if _img_a != null else -1.0
	return "clouds %.2f (amount %.2f, time %.0f), mountains %.2f (strength %.2f, mix %.2f)" % [cloud_sun(Vector2(p.x, p.z)), tod.cloud_amount, cloud_time, la, strength(), mix_k]


func cloud_sun(local_xz: Vector2) -> float:
	var amount := tod.cloud_amount if tod != null else 0.0
	if amount <= 0.0:
		return 1.0
	if _cloud_img == null:
		_cloud_img = TimeOfDay.cloud_texture().get_image()
		if _cloud_img == null:
			return 1.0
	var q := local_xz - CLOUD_WIND * cloud_time
	var n := float(_cloud_img.get_width())
	var c1 := _wrap_bilinear(_cloud_img, q / CLOUD_M * n)
	var r := Vector2(0.8 * q.x - 0.6 * q.y, 0.6 * q.x + 0.8 * q.y) # mat2(col0 (0.8, 0.6), col1 (-0.6, 0.8)) * q
	var q2 := q - CLOUD_WIND * cloud_time * 0.3
	r = Vector2(0.8 * q2.x - 0.6 * q2.y, 0.6 * q2.x + 0.8 * q2.y)
	var c2 := _wrap_bilinear(_cloud_img, r / (CLOUD_M * 0.43) * n)
	var c := c1 * 0.68 + c2 * 0.32
	return 1.0 - clampf(amount / CLOUD_FULL, 0.0, 1.0) * CLOUD_DARK * smoothstep(0.47, 0.6, c)


static func _bilinear(img: Image, u: Vector2) -> float:
	var x := clampf(u.x, 0.0, img.get_width() - 1.0)
	var y := clampf(u.y, 0.0, img.get_height() - 1.0)
	var x0 := floori(x)
	var y0 := floori(y)
	var x1 := mini(x0 + 1, img.get_width() - 1)
	var y1 := mini(y0 + 1, img.get_height() - 1)
	var tx := x - x0
	var ty := y - y0
	return lerpf(lerpf(img.get_pixel(x0, y0).r, img.get_pixel(x1, y0).r, tx), lerpf(img.get_pixel(x0, y1).r, img.get_pixel(x1, y1).r, tx), ty)


static func _wrap_bilinear(img: Image, u: Vector2) -> float:
	var n := img.get_width()
	var x := u.x - 0.5
	var y := u.y - 0.5
	var x0 := floori(x)
	var y0 := floori(y)
	var tx := x - x0
	var ty := y - y0
	var a := img.get_pixel(posmod(x0, n), posmod(y0, n)).r
	var b := img.get_pixel(posmod(x0 + 1, n), posmod(y0, n)).r
	var c := img.get_pixel(posmod(x0, n), posmod(y0 + 1, n)).r
	var d := img.get_pixel(posmod(x0 + 1, n), posmod(y0 + 1, n)).r
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty)


func _push() -> void:
	var s := strength() if heights_ready else 0.0
	# the values that change every frame are global shader uniforms (one call each, no material
	# update); the maps only when they change
	RenderingServer.global_shader_parameter_set("land_mix", mix_k)
	RenderingServer.global_shader_parameter_set("land_on", s)
	RenderingServer.global_shader_parameter_set("land_light_dir", light_dir())
	RenderingServer.global_shader_parameter_set("land_cam_lit", cam_lit)
	RenderingServer.global_shader_parameter_set("cloud_time", cloud_time)
	var maps := [tex_a, tex_b, tex_ao]
	var mats := tod.cloud_materials() if tod != null else []
	if maps == _pushed_maps and mats.size() == _pushed_count:
		return
	_pushed_maps = maps
	_pushed_count = mats.size()
	for m in mats:
		var sm := m as ShaderMaterial
		if sm == null:
			continue
		sm.set_shader_parameter("land_sun_a", tex_a)
		sm.set_shader_parameter("land_sun_b", tex_b)
		sm.set_shader_parameter("land_ao", tex_ao)


## The global shader uniforms of cloud_shadow.gdshaderinc (land_mix, land_on, land_light_dir,
## land_cam_lit, cloud_time), registered here at run time (project.godot is left as it is): a
## shader compiled before reads them once they exist. Called by TimeOfDay.setup and WorldMaterials.
## (Once per run: global_shader_parameter_get_list is for the editor only, it printed errors.)
static var _globals_added := false
static func register_globals() -> void:
	if _globals_added:
		return
	_globals_added = true
	var defs := [["land_mix", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 1.0], ["land_on", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0],
		["land_light_dir", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.UP], ["land_cam_lit", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 1.0],
		["cloud_time", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0]]
	for d in defs:
		RenderingServer.global_shader_parameter_add(d[0], d[1], d[2])


## back to the defaults, so a world without this node shows no mountain light
func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("land_on", 0.0)
	RenderingServer.global_shader_parameter_set("land_cam_lit", 1.0)
	RenderingServer.global_shader_parameter_set("land_mix", 1.0)


## Shadow map for a light direction (towards the light, d.y > 0). Worker thread.
func _sweep(d: Vector3) -> void:
	var t0 := Time.get_ticks_usec()
	_job_img = sweep_image(heights, w, h, d)
	last_ms = (Time.get_ticks_usec() - t0) / 1000.0


## The sweep (static, for the tests): 255 = lit, 0 = in shadow.
static func sweep_image(hs: PackedFloat32Array, gw: int, gh: int, d: Vector3) -> Image:
	var hz := Vector2(d.x, d.z)
	var hl := maxf(hz.length(), 1e-4)
	var tan_e := d.y / hl # metres the shadow line drops per metre away from the light
	var shadow := PackedFloat32Array()
	shadow.resize(gw * gh)
	var out := PackedByteArray()
	out.resize(gw * gh)
	var along_x := absf(hz.x) >= absf(hz.y)
	# one cell along the major axis towards the light; the other axis moves by a fraction
	var major := hz.x if along_x else hz.y
	var minor := (hz.y if along_x else hz.x) / absf(major)
	var step_m := CELL * sqrt(1.0 + minor * minor)
	var drop := step_m * tan_e
	var sgn := 1 if major > 0.0 else -1
	var n_major := gw if along_x else gh
	var n_minor := gh if along_x else gw
	# from the line facing the light (no ground beyond it) away from it
	var first := n_major - 1 if sgn > 0 else 0
	for kk in n_major:
		var a := first - kk * sgn
		var up := a + sgn # the line towards the light, done before
		for b in n_minor:
			var idx := (b * gw + a) if along_x else (a * gw + b)
			var g := hs[idx]
			var line := -INF
			if up >= 0 and up < n_major:
				var fb := clampf(b + minor, 0.0, n_minor - 1.0)
				var b0 := floori(fb)
				var b1 := mini(b0 + 1, n_minor - 1)
				var t := fb - b0
				var i0 := (b0 * gw + up) if along_x else (up * gw + b0)
				var i1 := (b1 * gw + up) if along_x else (up * gw + b1)
				line = lerpf(shadow[i0], shadow[i1], t) - drop
			shadow[idx] = maxf(g, line)
			var depth := line - g
			out[idx] = 255 if depth <= 0.0 else int(255.0 * (1.0 - smoothstep(0.0, SOFT_M, depth)))
	return Image.create_from_data(gw, gh, false, Image.FORMAT_L8, out)


## The valleys' shade (255: open ground and ridges; AO_MIN in deep hollows).
func _ao_image() -> Image:
	var tmp := PackedFloat32Array()
	tmp.resize(w * h)
	var mean := PackedFloat32Array()
	mean.resize(w * h)
	var r := AO_RADIUS
	for j in h:
		for i in w:
			var s := 0.0
			for k in range(-r, r + 1):
				s += heights[j * w + clampi(i + k, 0, w - 1)]
			tmp[j * w + i] = s / (2 * r + 1)
	for j in h:
		for i in w:
			var s := 0.0
			for k in range(-r, r + 1):
				s += tmp[clampi(j + k, 0, h - 1) * w + i]
			mean[j * w + i] = s / (2 * r + 1)
	var out := PackedByteArray()
	out.resize(w * h)
	for k in w * h:
		var under := mean[k] - heights[k]
		out[k] = int(255.0 * lerpf(1.0, AO_MIN, smoothstep(0.0, AO_DEPTH, under)))
	return Image.create_from_data(w, h, false, Image.FORMAT_L8, out)
