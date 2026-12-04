## Bakes the natural terrain layers of regions into data/regions/<id>_natural.res.
##   godot --headless --path . -s tools/bake_region.gd -- [--region=<id>]   (default: every region)
extends SceneTree


func _initialize() -> void:
	var ids: Array = RegionRegistry.REGIONS.keys()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--region="):
			ids = [a.substr(9)]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://data/regions"))
	var failed := 0
	for id: String in ids:
		var def := RegionRegistry.create(id)
		var t := WorldTerrain.new()
		t.setup(def.size, def.grid)
		var t0 := Time.get_ticks_msec()
		t.compute_natural(def)
		var c := RegionNaturalCache.new()
		c.region_id = id
		c.n = t.n
		c.size = t.size
		c.spacing = t.spacing
		c.heights = t.natural
		c.forest = t.forest
		c.wet = t.wet
		c.field = t.field
		var path := RegionNaturalCache.path_for(id)
		var err := ResourceSaver.save(c, path, ResourceSaver.FLAG_COMPRESS)
		print("BAKE %s: %d vertices in %d ms -> %s (%s, %d bytes)" % [id, t.n * t.n, Time.get_ticks_msec() - t0, path,
			error_string(err), FileAccess.get_file_as_bytes(path).size()])
		if err != OK or not (load(path) is RegionNaturalCache):
			failed += 1
	print("BAKE: %s" % ("OK" if failed == 0 else "FAILED (%d)" % failed))
	quit(0 if failed == 0 else 1)
