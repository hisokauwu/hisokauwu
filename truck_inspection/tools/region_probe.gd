extends SceneTree
## Development tool: build a region without the driving scene; print timings; save a top-down map.
func _initialize() -> void:
	var id := "valle_grande"
	var out := OS.get_user_data_dir().path_join("region_map.png") # or -- --out=<absolute path>
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--region="): id = a.substr(9)
		if a.begins_with("--out="): out = a.substr(6)
	var reg := WorldRegion.new()
	root.add_child(reg)
	reg.setup(RegionRegistry.create(id))
	var t0 := Time.get_ticks_msec()
	reg.build_all()
	print("PROBE build ms ", Time.get_ticks_msec() - t0, " ", reg.step_ms)
	print("PROBE roads ", reg.road_builder.stats, reg.road_builder.stats_tunnels, " veg ", reg.vegetation.stats, " struct ", reg.structures.stats)
	for r in reg.roads:
		var hmin := INF; var hmax := -INF; var g := 0.0; var gs := 0.0
		for i in r.rows():
			hmin = minf(hmin, r.row_pos[i].y); hmax = maxf(hmax, r.row_pos[i].y)
			if absf(r.row_tan[i].y) > g:
				g = absf(r.row_tan[i].y); gs = r.row_s[i]
		var br := PackedStringArray()
		for b in RoadBuilder.bridge_ranges(r): br.append("%.0f-%.0f" % [r.row_s[b.x], r.row_s[b.y]])
		var tu := PackedStringArray()
		for b in RoadBuilder.tunnel_ranges(r): tu.append("%.0f-%.0f" % [r.row_s[b.x], r.row_s[b.y]])
		print("PROBE road %s %.0f m h %.0f..%.0f grade %.1f%% at %.0f bridges [%s] tunnels [%s]" % [r.id, r.length, hmin, hmax, g * 100.0, gs, ", ".join(br), ", ".join(tu)])
	# map: 1 px = 8 m
	var t := reg.terrain
	var img := Image.create(t.n, t.n, false, Image.FORMAT_RGB8)
	for jj in t.n:
		for ii in t.n:
			var k := jj * t.n + ii
			var h := t.heights[k]
			var c := Color(0.35, 0.5, 0.25).lerp(Color(0.55, 0.5, 0.42), clampf((h - 40.0) / 250.0, 0, 1))
			if h > reg.def.snow_height: c = Color(0.92, 0.93, 0.95)
			c = c.lerp(Color(0.12, 0.3, 0.12), t.forest[k] * 0.7)
			c = c.lerp(Color(0.75, 0.68, 0.35), t.field[k] * 0.8)
			c = c.lerp(Color(0.2, 0.35, 0.6), t.wet[k])
			var shade := 0.75 + 0.25 * sin(h * 0.25)
			c = c * (0.85 + 0.15 * clampf((t.heights[mini(k + 1, t.heights.size() - 1)] - h) * 0.3 + 0.5, 0, 1))
			if t.hole[k]: c = Color(1, 0, 1)
			img.set_pixel(ii, jj, c)
	for r in reg.roads:
		for i in r.rows():
			var p := r.row_pos[i]
			var col := Color(0.15, 0.15, 0.15)
			if r.row_flags[i] & RoadPath.BRIDGE: col = Color(1, 0.6, 0)
			if r.row_flags[i] & RoadPath.TUNNEL: col = Color(0.9, 0.1, 0.1)
			var px := int((p.x - t.origin.x) / t.spacing); var pz := int((p.z - t.origin.y) / t.spacing)
			if px >= 0 and pz >= 0 and px < t.n and pz < t.n: img.set_pixel(px, pz, col)
	img.save_png(out)
	print("PROBE saved ", out)
	quit()
