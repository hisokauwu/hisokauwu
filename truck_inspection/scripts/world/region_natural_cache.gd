## Baked natural layers of a region (height, forest, wetness, fields at every terrain vertex), so
## the phone loads arrays instead of evaluating the region's noise functions at ~500k vertices.
## Written by tools/bake_region.gd (CI runs it before the tests and the export); WorldTerrain
## falls back to computing the layers when the file is missing or does not fit the grid, and
## WORLDTEST checks that the file matches the region's functions.
class_name RegionNaturalCache
extends Resource

@export var region_id := ""
@export var n := 0
@export var size := 0.0
@export var spacing := 0.0
@export var heights := PackedFloat32Array()
@export var forest := PackedFloat32Array()
@export var wet := PackedFloat32Array()
@export var field := PackedFloat32Array()


static func path_for(id: String) -> String:
	return "res://data/regions/%s_natural.res" % id
