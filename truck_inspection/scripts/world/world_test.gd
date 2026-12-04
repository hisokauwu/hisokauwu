## World checks (filled in step by step). Prints "WORLDTEST: OK|FAIL <check> [detail]" and a final
## PASS/FAIL, then quits.
class_name WorldTest
extends Node

var wd: WorldDrive
var fails := 0
var checks := 0


func run(p: WorldDrive) -> void:
	wd = p
	await get_tree().physics_frame
	print("WORLDTEST: info steps ", wd.region.step_ms)
	print("WORLDTEST: info roads ", wd.region.road_builder.stats, " veg ", wd.region.vegetation.stats, " struct ", wd.region.structures.stats)
	for r in wd.region.roads:
		print("WORLDTEST: info road %s length %.0f m, rows %d, spans %d" % [r.id, r.length, r.rows(), r.spans.size()])
	print("WORLDTEST: %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks, fails])
	get_tree().quit(0 if fails == 0 else 1)
