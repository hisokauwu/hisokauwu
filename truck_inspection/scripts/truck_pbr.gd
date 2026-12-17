## PBR values of the truck's exterior (9 Dec 2026, "complete visual realism": truck paint and
## metallic surfaces). The imported model (Scania by jsa201077, CC BY 4.0) came with a few
## material values that cannot be right for what they are, measured on the running scene:
##   Material__01 / Material__02  the white cab paint: roughness 1.0 (chalk-matte, no gloss at all)
##   Chrome                       metallic 0.0, roughness 0.83 (grey plastic, not chrome)
##   HL_Glass                     the headlight covers: roughness 0.81 (frosted)
##   5___Default                  the windows: roughness 0.82 (frosted)
## Only those numbers are changed, here, at runtime (the model's files and the textured materials
## are left as they are): glossy paint (a dielectric, no metal), real chrome, clear glass. With the
## sky's reflections (the Environment's reflected light is the sky, on the Mobile renderer too)
## the paint now shows a soft highlight and the chrome reflects the sky; no reflection probe,
## SSR or other extra pass.
class_name TruckPbr
extends RefCounted

## name -> {property: value}
const FIX := {
	"Material__01": {"roughness": 0.32, "metallic": 0.0, "metallic_specular": 0.5},
	"Material__02": {"roughness": 0.32, "metallic": 0.0, "metallic_specular": 0.5},
	"Chrome": {"roughness": 0.16, "metallic": 1.0},
	"HL_Glass": {"roughness": 0.06},
	"5___Default": {"roughness": 0.05},
	# the Mercedes (17 Dec 2026): glossy red paint (was 0.43); chrome, glass and mirror glass are
	# already fixed in its game copy (tools/mercedes/build_mercedes.py), the same values here
	"Carpaint_Simple_Wine_Red #0.001": {"roughness": 0.3, "metallic": 0.0},
	"Chrome_Fingerprints_15cm #0.006": {"roughness": 0.22, "metallic": 1.0},
	"Glass_Thin_Clear_001 #0.004": {"roughness": 0.05},
	"14-glass_black": {"roughness": 0.1},
}

static var changed := {} ## material name -> [before, after] (tests, report)


## Applies FIX to the materials of the meshes under root; returns how many materials changed.
static func apply(root: Node) -> int:
	var n := 0
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for k in mi.mesh.get_surface_count():
			var m := mi.get_active_material(k) as BaseMaterial3D
			if m == null or not FIX.has(m.resource_name) or changed.has(m.resource_name + "#" + str(m.get_instance_id())):
				continue
			var before := {}
			for prop in FIX[m.resource_name]:
				before[prop] = m.get(prop)
				m.set(prop, FIX[m.resource_name][prop])
			changed[m.resource_name + "#" + str(m.get_instance_id())] = [before, FIX[m.resource_name]]
			n += 1
	return n


## The lamp lenses and faces (TruckLights: unshaded colours, at most 1.0) made HDR-bright: a lit
## lamp is brighter than any lit surface, so it is what the bloom (glow, HDR threshold ~1) picks
## up and nothing else; with bloom off they only look a little more saturated-white. The lamps'
## own colours keep their hue (each channel × LAMP_HDR). Done once per material.
const LAMP_HDR := 3.0
static func lamps(lights: Node) -> int:
	var n := 0
	for mi: MeshInstance3D in lights.find_children("*", "MeshInstance3D", true, false):
		var m := (mi.mesh.surface_get_material(0) if mi.mesh != null else null) as StandardMaterial3D
		if m == null or m.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED or m.has_meta("hdr_lamp"):
			continue
		var c := m.albedo_color
		m.albedo_color = Color(c.r * LAMP_HDR, c.g * LAMP_HDR, c.b * LAMP_HDR, c.a)
		m.set_meta("hdr_lamp", true)
		n += 1
	return n
