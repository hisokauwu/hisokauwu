## Water under the bridges that cross a river or lake (11 Dec 2026), with the owner's own water
## model: "ocean wave" by Andrea Marziano (https://skfb.ly/6ZsGI, CC BY 4.0), the animated wave
## mesh of assets/water/ocean_wave/Wave.fbx. (10 Dec 2026) Its photo texture woter.jpg was removed
## at the owner's request: the waves have the colour of the rest of the water (water_look).
##
## find() walks every bridge of the map (RoadBuilder.bridge_ranges over every road) and keeps the
## ones whose deck passes over the model's water (water_sdf < 0 under a row). For each it measures
## the river there: its direction (the line through the crossing along which the water lasts
## longest), its width across that line and its surface level, so one patch of the wave mesh lies
## along the river, at the water's level, under the deck, from bank to bank (a little under each
## bank, where the ground hides it). Bridges over dry valleys and over roads get nothing.
class_name BridgeWater
extends RefCounted

const WAVE_SCENE := "res://assets/water/ocean_wave/Wave.fbx"
## Water distance under a row for the bridge to count as crossing water (m, < 0 in the water).
const WET := 0.0
## How far the patch goes under each bank (m): the ground hides that part.
const BANK := 5.0
## Half length of a patch along the river (m) beyond the deck's half width.
const ALONG := 80.0
## Height of the waves (the model's own waves are 0.1 of its 2 m size; scaled to the patch they
## would be metres high, so their height is kept near that of the model: 0.35 m).
const WAVE_H := 0.35
const SHOW_TO := 1600.0
const SHADER := "res://materials/world/bridge_water.gdshader"
## Mask size (pixels across the patch) and the water distance its edge stops at (m beyond the
## model's edge: the banks rise there and hide it).
const MASK_PX := 128
const EDGE := 0.8
## The waves' middle a little over the water's level, over the old flat water there.
const LIFT := 0.2


## Every bridge of the map, with what lies under it: Array of Dictionary
## {road, range: Vector2i, s0, s1, wet: bool, min_sdf, centre: Vector2 (local), level, dir: Vector2
##  (along the river), half_w (across the river, bank to bank + BANK), half_l (along the river),
##  deck_low (the lowest deck height over the water)}.
static func survey(reg: MasterSectorRegion) -> Array:
	var out := []
	var model := reg.model
	var o := MasterSectorDefinition.ORIGIN
	for road: RoadPath in reg.roads:
		for rg: Vector2i in RoadBuilder.bridge_ranges(road):
			var b := {"road": road, "range": rg, "s0": road.row_s[rg.x], "s1": road.row_s[rg.y], "wet": false}
			var min_sdf := INF
			var at := Vector2.ZERO
			var wet_rows := 0
			var deck_low := INF
			for i in range(rg.x, rg.y + 1):
				var q: Vector3 = road.row_pos[i]
				var sd := model.water_sdf(q.x + o.x, q.z + o.y)
				if sd < WET:
					wet_rows += 1
					deck_low = minf(deck_low, q.y)
				if sd < min_sdf:
					min_sdf = sd
					at = Vector2(q.x, q.z)
			b["min_sdf"] = min_sdf
			if wet_rows > 0:
				var lvl := model.water_level(at.x + o.x, at.y + o.y)
				var dir := _river_dir(model, at + o)
				var c := _channel_centre(model, at + o, dir) - o
				var half_w := _half_width(model, c + o, dir) + BANK
				var half_l := ALONG + road.profile.paved_half_width()
				# a deck crossing the river at a slant: the patch reaches every row over the water
				var n := Vector2(-dir.y, dir.x)
				for i in range(rg.x, rg.y + 1):
					var q: Vector3 = road.row_pos[i]
					if model.water_sdf(q.x + o.x, q.z + o.y) < EDGE:
						var d := Vector2(q.x, q.z) - c
						half_l = maxf(half_l, absf(d.dot(dir)) + 20.0)
						half_w = maxf(half_w, absf(d.dot(n)) + BANK)
				b.merge({"wet": true, "centre": c, "level": lvl, "dir": dir, "half_w": half_w,
					"half_l": half_l, "deck_low": deck_low}, true)
			out.append(b)
	return out


## The bridges over water (survey()'s wet ones).
static func crossings(reg: MasterSectorRegion) -> Array:
	return survey(reg).filter(func(b: Dictionary) -> bool: return b["wet"])


## Direction of the river through master point m: of 36 directions, the one along which the water
## lasts longest on both sides (sum of the water distance at 10..60 m each way is lowest).
static func _river_dir(model: MasterTerrainModel, m: Vector2) -> Vector2:
	var best := Vector2.RIGHT
	var best_sum := INF
	for k in 36:
		var a := PI * k / 36.0
		var d := Vector2(cos(a), sin(a))
		var sum := 0.0
		for t: float in [10.0, 20.0, 35.0, 60.0]:
			sum += minf(model.water_sdf(m.x + d.x * t, m.y + d.y * t), 40.0)
			sum += minf(model.water_sdf(m.x - d.x * t, m.y - d.y * t), 40.0)
		if sum < best_sum:
			best_sum = sum
			best = d
	return best


## The middle of the channel across the river (the point halfway between its two banks).
static func _channel_centre(model: MasterTerrainModel, m: Vector2, dir: Vector2) -> Vector2:
	var n := Vector2(-dir.y, dir.x)
	var a := _to_bank(model, m, n)
	var b := _to_bank(model, m, -n)
	return m + n * (a - b) * 0.5


## Half the width of the water across dir at master point m (m), the widest of three cuts along
## the patch (its middle and both ends), so no bank shows a strip of dry bed.
static func _half_width(model: MasterTerrainModel, m: Vector2, dir: Vector2) -> float:
	var n := Vector2(-dir.y, dir.x)
	var w := 0.0
	for t in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		var p: Vector2 = m + dir * t * ALONG
		w = maxf(w, maxf(_to_bank(model, p, n), _to_bank(model, p, -n)))
	return w


static func _to_bank(model: MasterTerrainModel, m: Vector2, n: Vector2) -> float:
	var t := 0.0
	while t < 400.0 and model.water_sdf(m.x + n.x * t, m.y + n.y * t) < 0.0:
		t += 1.0
	return t


## The wave patch of one crossing, ready to add to the scene (local position): the user's mesh
## scaled to the river (2.05 m model -> 2 half_w across, 2 half_l along), its own wave animation
## looping. A mask of the model's water edge (MASK_PX
## square over the patch) keeps it to the river's own shape: no water on the banks, none over land.
## mask: the patch's mask made beforehand (on the sector's worker thread), else made here.
static func make_patch(b: Dictionary, wave: PackedScene, model: MasterTerrainModel, mask: Image = null) -> Node3D:
	var root: Node3D = wave.instantiate()
	root.name = "BridgeWater"
	var mi: MeshInstance3D = root.get_node("Wave")
	var size := 2.055
	var c: Vector2 = b["centre"]
	var dir: Vector2 = b["dir"]
	var hw: float = b["half_w"]
	var hl: float = b["half_l"]
	var across := 2.0 * hw
	var along := 2.0 * hl
	# The model's plane: its x across, its -z along the river; the root turns it to the river.
	var yaw := atan2(-dir.x, -dir.y)
	root.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(c.x, float(b["level"]) + LIFT, c.y))
	# The model's own axes: its x and y lie flat (y along the river), its z is the waves' height
	# (-0.166 .. -0.008 of 2.055); the middle of the waves goes to the water's level (+ LIFT).
	var k := WAVE_H / 0.158
	mi.transform = Transform3D(Basis(Vector3(across / size, 0, 0), Vector3(0, 0, -along / size), Vector3(0, k, 0)),
		Vector3(0, 0.087 * k, 0))
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER)
	mat.set_shader_parameter("mask", ImageTexture.create_from_image(mask if mask != null else mask_image(b, model)))
	mat.set_shader_parameter("centre", c)
	mat.set_shader_parameter("axis_n", Vector2(-dir.y, dir.x))
	mat.set_shader_parameter("axis_d", dir)
	mat.set_shader_parameter("half_size", Vector2(hw, hl))
	mat.set_shader_parameter("edge", EDGE)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = SHOW_TO
	return root


## The patch's water edge: pixel (i, j) is the model's water distance at centre + n hw (2u - 1) +
## dir hl (2v - 1), u = (i + 0.5) / MASK_PX, stored as (sdf + 16) / 32 (clamped).
static func mask_image(b: Dictionary, model: MasterTerrainModel) -> Image:
	# (thermal round 2) the bytes straight into the image (same values as set_pixel with a grey
	# Color: v * 255 cut to a whole number); made on the sector's worker thread (thread safe: reads only)
	var c: Vector2 = b["centre"]
	var dir: Vector2 = b["dir"]
	var n := Vector2(-dir.y, dir.x)
	var o := MasterSectorDefinition.ORIGIN
	var hw: float = b["half_w"]
	var hl: float = b["half_l"]
	var data := PackedByteArray()
	data.resize(MASK_PX * MASK_PX)
	var k := 0
	for j in MASK_PX:
		var along := dir * hl * (2.0 * (j + 0.5) / MASK_PX - 1.0) + c + o
		for i in MASK_PX:
			var p: Vector2 = along + n * hw * (2.0 * (i + 0.5) / MASK_PX - 1.0)
			var sd := model.water_sdf(p.x, p.y)
			data[k] = int(clampf((sd + 16.0) / 32.0, 0.0, 1.0) * 255.0)
			k += 1
	return Image.create_from_data(MASK_PX, MASK_PX, false, Image.FORMAT_L8, data)


## The local point at patch coordinates (u across, v along, 0..1).
static func patch_point(b: Dictionary, u: float, v: float) -> Vector2:
	var dir: Vector2 = b["dir"]
	var n := Vector2(-dir.y, dir.x)
	return (b["centre"] as Vector2) + n * float(b["half_w"]) * (2.0 * u - 1.0) + dir * float(b["half_l"]) * (2.0 * v - 1.0)


## Whether the patch shows water at local point p (inside it and inside the water's edge).
static func covers(b: Dictionary, model: MasterTerrainModel, p: Vector2) -> bool:
	var dir: Vector2 = b["dir"]
	var n := Vector2(-dir.y, dir.x)
	var d: Vector2 = p - (b["centre"] as Vector2)
	if absf(d.dot(n)) > float(b["half_w"]) or absf(d.dot(dir)) > float(b["half_l"]):
		return false
	var m := p + MasterSectorDefinition.ORIGIN
	return model.water_sdf(m.x, m.y) <= EDGE


## Whether the whole square (lo .. lo + size, local) lies inside the patch (its old flat water there
## gives way to the patch).
static func holds_square(b: Dictionary, lo: Vector2, size: float) -> bool:
	var dir: Vector2 = b["dir"]
	var n := Vector2(-dir.y, dir.x)
	for q: Vector2 in [lo, lo + Vector2(size, 0), lo + Vector2(0, size), lo + Vector2(size, size)]:
		var d: Vector2 = q - (b["centre"] as Vector2)
		if absf(d.dot(n)) > float(b["half_w"]) or absf(d.dot(dir)) > float(b["half_l"]):
			return false
	return true


## Starts a patch's waves once it is in the scene (looping back and forth, each bridge at its own
## point of the 4 s cycle).
static func start(root: Node3D) -> void:
	var ap: AnimationPlayer = root.get_node("AnimationPlayer")
	var anim := ap.get_animation("Take 001")
	anim.loop_mode = Animation.LOOP_PINGPONG
	ap.play("Take 001")
	ap.seek(fmod(absf(root.position.x * 0.37 + root.position.z * 0.11), anim.length), true)
