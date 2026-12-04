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


func layout(_r: WorldRegion) -> void:
	pass


func decorate(_r: WorldRegion) -> void:
	pass


func spawn(_r: WorldRegion) -> Transform3D:
	return Transform3D()
