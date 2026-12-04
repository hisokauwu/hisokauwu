## Builds the "Enhanced" PBR material set for the generic tractor unit.
##
## Rules followed here:
##  * The original GLB materials are never modified: every enhanced material is either a
##    duplicate of the original with physical parameters tuned, or one of the hand-authored
##    resources in res://materials/enhanced/ that use the SUPPLIED textures.
##  * A supplied texture is only used on a surface whose UVs (or a triplanar projection,
##    for surfaces without UVs) make it fit. See docs/MATERIALS.md for the reasoning.
class_name MaterialLibrary
extends RefCounted

const ENHANCED_DIR := "res://materials/enhanced/"

## Surfaces that receive a supplied texture set (material name -> resource file).
const SUPPLIED_TEXTURE_MATERIALS := {
	"Seat_Insert": "seat_insert_fabric049.tres", # Fabric049 (folder 'cuero'), uses the surface UVs
	"Alu": "alu_tank_metal055a.tres", # Metal055A (folder 'aluminio'), triplanar: surface has no UVs
	"Chrome": "chrome_metal059a.tres", # Metal059A (2K), triplanar: surface has no UVs
	"Tread_Drive": "tread_drive_rubber_block.tres", # rubber tread block pattern, uses the tread UVs
	"Glass": "glass_clear.tres", # no texture: clear transparent windshield / side windows
	"Glass_Dark": "glass_dark.tres", # no texture: tinted transparent glass
}

## Where each supplied texture came from (shown in the inspector panel).
const SOURCE_NOTES := {
	"Seat_Insert": "Supplied Fabric049 (delivered in folder 'cuero' = leather, but it is quilted fabric)",
	"Alu": "Supplied Metal055A (folder 'aluminio'), local triplanar projection",
	"Chrome": "Supplied Metal059A 2K (polished metal), local triplanar projection",
	"Tread_Drive": "Supplied rubber-tire-tread-block-pattern (folder 'caucho') on the tread UVs",
	"Glass": "Godot transparent material (alpha 0.16), no texture",
	"Glass_Dark": "Godot transparent material (alpha 0.72), no texture",
}

## Physical parameter tuning applied to a duplicate of the original material.
## Keys: metallic, roughness, specular, clearcoat, clearcoat_roughness, cull_back
const TUNING := {
	# paint
	"Paint_Blue": {"metallic": 0.35, "roughness": 0.32, "clearcoat": 1.0, "clearcoat_roughness": 0.08},
	# rubber
	"Tyre": {"metallic": 0.0, "roughness": 0.9, "specular": 0.3},
	"Sidewall": {"metallic": 0.0, "roughness": 0.88, "specular": 0.3},
	"Tread_Steer": {"metallic": 0.0, "roughness": 0.92, "specular": 0.3},
	"Rubber": {"metallic": 0.0, "roughness": 0.88, "specular": 0.3},
	"Seal": {"metallic": 0.0, "roughness": 0.8, "specular": 0.35},
	"Wiper": {"metallic": 0.0, "roughness": 0.75, "specular": 0.35},
	"Hose_Black": {"metallic": 0.0, "roughness": 0.75, "specular": 0.35},
	# plastic
	"Plastic": {"metallic": 0.0, "roughness": 0.6, "specular": 0.45},
	"Trim": {"metallic": 0.0, "roughness": 0.7, "specular": 0.45},
	"Skin": {"metallic": 0.0, "roughness": 0.7, "specular": 0.45},
	"Grille": {"metallic": 0.0, "roughness": 0.5, "specular": 0.5},
	"Mirror_Case": {"metallic": 0.0, "roughness": 0.45, "specular": 0.5},
	# leather (embedded 'leather' texture of the GLB is kept)
	"Seat": {"metallic": 0.0, "roughness": 0.55, "specular": 0.45},
	# metal
	"Steel": {"metallic": 1.0, "roughness": 0.38},
	"Rim": {"metallic": 0.85, "roughness": 0.35},
	"Mirror": {"metallic": 1.0, "roughness": 0.02},
	"Lamp_Chrome": {"metallic": 1.0, "roughness": 0.1},
	# grille mesh (alpha scissor): back faces are never visible from outside; culling them halves
	# its overdraw. (Also avoids a hang of Mesa's software Vulkan driver, see docs/TESTING.md.)
	"Mesh": {"cull_back": true},
}

const CATEGORY := {
	"Paint_Blue": "Paint",
	"Tyre": "Rubber", "Sidewall": "Rubber", "Tread_Steer": "Rubber", "Tread_Drive": "Rubber",
	"Rubber": "Rubber", "Seal": "Rubber", "Wiper": "Rubber", "Hose_Black": "Rubber",
	"Plastic": "Plastic", "Trim": "Plastic", "Trim_Grey": "Plastic", "Skin": "Plastic", "Grille": "Plastic",
	"Mirror_Case": "Plastic", "Handle_Cup": "Plastic", "Lamp_Black": "Plastic", "Lamp_Wall": "Plastic",
	"Seat": "Leather", "Seat_Insert": "Fabric",
	"Glass": "Glass", "Glass_Dark": "Glass", "Visor": "Glass", "Lens": "Glass", "Lens_Dim": "Glass",
	"Chrome": "Metal", "Alu": "Metal", "Steel": "Metal", "Bolt": "Metal", "Nut": "Metal", "Rim": "Metal",
	"Hub": "Metal", "Disc": "Metal", "Drum": "Metal", "Cast": "Metal", "Chassis": "Metal", "Axle": "Metal",
	"Spring": "Metal", "Damper": "Metal", "Strap": "Metal", "Pedal": "Metal", "Step": "Metal",
	"Chequer": "Metal", "Mirror": "Metal", "Lamp_Chrome": "Metal", "Plate_Back": "Metal", "Engine": "Metal",
	"Mesh": "Metal", "Plate": "Metal",
	"Gap": "Plastic", "Under": "Plastic", "Screen_Edge": "Plastic",
	"Frit": "Glass",
	"Hose_Red": "Rubber", "Hose_Yellow": "Rubber",
	"Belt_Red": "Fabric", "Carpet": "Fabric", "Headliner": "Fabric",
	"Lamp_Red": "Lighting", "Lamp_Amber": "Lighting", "LED": "Lighting", "Projector": "Lighting",
	"Screens": "Display",
}

var _cache := {}


func category_of(mat_name: String) -> String:
	return CATEGORY.get(mat_name, "Other")


func source_note(mat_name: String) -> String:
	if SOURCE_NOTES.has(mat_name):
		return SOURCE_NOTES[mat_name]
	if TUNING.has(mat_name):
		return "Original GLB material, PBR parameters tuned"
	return "Original GLB material, unchanged"


## Returns the enhanced material for a surface. Never returns the original instance itself
## when something is changed, so the original stays intact for the "Original" mode.
func enhanced_for(mat_name: String, original: Material) -> Material:
	if _cache.has(mat_name):
		return _cache[mat_name]
	var result: Material = original
	if SUPPLIED_TEXTURE_MATERIALS.has(mat_name):
		var path: String = ENHANCED_DIR + SUPPLIED_TEXTURE_MATERIALS[mat_name]
		var res := load(path) as Material
		if res == null:
			push_error("Enhanced material missing: " + path)
		else:
			result = res
	elif TUNING.has(mat_name) and original is BaseMaterial3D:
		var m := (original as BaseMaterial3D).duplicate() as BaseMaterial3D
		var t: Dictionary = TUNING[mat_name]
		if t.has("metallic"):
			m.metallic = t["metallic"]
		if t.has("roughness"):
			m.roughness = t["roughness"]
		if t.has("specular"):
			m.metallic_specular = t["specular"]
		if t.get("cull_back", false):
			m.cull_mode = BaseMaterial3D.CULL_BACK
		if t.has("clearcoat"):
			m.clearcoat_enabled = true
			m.clearcoat = t["clearcoat"]
			m.clearcoat_roughness = t.get("clearcoat_roughness", 0.1)
		m.resource_name = mat_name + " (tuned)"
		result = m
	_cache[mat_name] = result
	return result
