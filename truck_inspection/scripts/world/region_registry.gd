## Regions that can be loaded. Add a new region here (id -> script). Future regions are listed
## in docs/WORLD.md; they reuse every builder and only add a RegionDefinition subclass and, if
## needed, a CountryStyle preset.
class_name RegionRegistry
extends RefCounted

const DEFAULT := "valle_grande"
const REGIONS := {
	"valle_grande": "res://scripts/world/regions/region_valle_grande.gd",
	"valle_alto": "res://scripts/world/regions/region_valle_alto.gd",
}


static func create(id: String) -> RegionDefinition:
	var path: String = REGIONS.get(id, REGIONS[DEFAULT])
	var script: GDScript = load(path)
	return script.new() as RegionDefinition
