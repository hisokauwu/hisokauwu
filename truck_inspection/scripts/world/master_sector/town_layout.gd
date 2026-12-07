## The town layout of one streamed sector, as data only (made on a worker thread by
## MasterTownPlanner): the town streets and the access roads (draped asphalt strips, one mesh) and
## the plots between them, and the alpine buildings on them (AlpineBuildings). build_streets() makes the node (main thread).
class_name TownLayout
extends RefCounted

const NEAR_RANGE := 1500.0 ## streets and access roads are drawn up to here

var streets := MeshData.new() ## town streets and access roads (asphalt)
var lots := [] ## [centre Vector2, half size Vector2, yaw, kind, lowest ground, highest ground] of the plots
var buildings: MeshData = null ## AlpineBuildings of the plots (worker thread)
var building_counts := {} ## kind -> buildings
var boxes := [] ## collision boxes of the buildings: [Transform3D, size Vector3]
var access_m := 0.0 ## length of the access roads (m)
var streets_m := 0.0 ## town streets (m)
var access_count := 0 ## plots joined to a road by an access road
var access_fail := {} ## why an access road was not laid -> count (last pass)
var access_missing := 0 ## plots left without one (no road within reach, blocked, water)


func add_lot(p: Vector2, fp: Vector2, yaw: float, kind: String, lo := 0.0, hi := 0.0) -> void:
	lots.append([p, fp * 0.5, yaw, kind, lo, hi])


func build_streets(parent: Node3D, mat: Material) -> void:
	if streets.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.name = "TownStreets"
	mi.mesh = streets.to_mesh(mat)
	mi.visibility_range_end = NEAR_RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
