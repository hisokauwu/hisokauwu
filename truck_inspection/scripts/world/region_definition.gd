## Base class of a playable region. A region is data plus a few functions:
##   * natural landscape (height, forests, rivers) as functions of (x, z)
##   * layout(): the road network (alignments, junctions, lay-bys, flat pads) through WorldRegion's API
##   * decorate(): buildings, signs, lights, utility poles, … through WorldRegion.structures
##   * spawn(): where the truck starts
## The builders (terrain, roads, vegetation, structures) are shared by every region, so a new
## region or country is a new subclass in scripts/world/regions/ registered in RegionRegistry.
class_name RegionDefinition
extends RefCounted

var id := ""
var display_name := ""
var country := "generic_sa" ## CountryStyle preset
var size := 4096.0 ## square side (m), centred on the origin
var grid := 8.0 ## terrain vertex spacing (m)
var treeline := 300.0
var snow_height := 380.0
## Environment preset (applied to the driving scene's WorldEnvironment and sun by the time of day)
var sky_top := Color(0.30, 0.47, 0.70)
var sky_horizon := Color(0.68, 0.74, 0.80)
var ground_horizon := Color(0.45, 0.47, 0.45)
var fog_color := Color(0.70, 0.75, 0.80)
var fog_density := 0.00055
var start_hour := 10.0


func natural_height(_x: float, _z: float) -> float:
	return 0.0


## 0 (open land) … 1 (dense forest)
func forest_density(_x: float, _z: float) -> float:
	return 0.0


## 0 … 1: river bed / banks (no trees, darker ground)
func wetness(_x: float, _z: float) -> float:
	return 0.0


## Rivers: Array of {"points": PackedVector3Array (x, water level, z), "width": float}
func rivers() -> Array[Dictionary]:
	return []


## Lakes: Array of {"centre": Vector2, "radii": Vector2, "level": float}
func lakes() -> Array[Dictionary]:
	return []


## Waterfalls: Array of {"top": Vector3 (centre of the lip, water level), "bottom": Vector3, "width": float}
func waterfalls() -> Array[Dictionary]:
	return []


## 0 … 1: cultivated field (striped crops on the terrain, no trees)
func field(_x: float, _z: float) -> float:
	return 0.0


## Routes the world test drives (and the minimap can show): Array of routes, each an Array of
## legs [road id, s_from, s_to] that meet at junctions. s_to may pass the end of a closed road.
## A leg's s_from of -1 means "where the truck is" (first leg only).
func test_routes(_r: WorldRegion) -> Array:
	return []


## Places the minimap can route to: Array of {"name": String (English key, translated by I18n),
## "road": RoadPath, "s": float}. Default: the middle of every lay-by.
func destinations(r: WorldRegion) -> Array:
	var out := []
	for k in r.lay_bys.size():
		var lb: Dictionary = r.lay_bys[k]
		out.append({"name": "Rest area", "road": lb["road"], "s": (float(lb["s0"]) + float(lb["s1"])) * 0.5})
	return out


## Places shown on the full map: Array of {"name": String (English key or a proper name), "kind":
## "fuel" | "rest" | "town" | "industrial" | "viewpoint", "pos": Vector2 (x, z),
## "destination": index in destinations() or -1}. Default: every lay-by as a rest area.
func map_places(r: WorldRegion) -> Array:
	var out := []
	var dests := destinations(r)
	for lb: Dictionary in r.lay_bys:
		if not lb.has("frame"):
			continue
		var p := r.lay_by_point(lb, float(lb["depth"]) * 0.5, (float(lb["s1"]) - float(lb["s0"])) * 0.5)
		var di := -1
		for k in dests.size():
			if dests[k]["road"] == lb["road"] and absf(float(dests[k]["s"]) - (float(lb["s0"]) + float(lb["s1"])) * 0.5) < 1.0:
				di = k
		out.append({"name": "Rest area", "kind": "rest", "pos": Vector2(p.x, p.z), "destination": di})
	return out


func layout(_r: WorldRegion) -> void:
	pass


func decorate(_r: WorldRegion) -> void:
	pass


func spawn(_r: WorldRegion) -> Transform3D:
	return Transform3D()
