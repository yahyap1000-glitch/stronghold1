extends Node
## Runs the on-device benchmark from the command line (used in the sandbox and in CI).
## usage: godot --path . res://scenes/bench_cli.tscn -- --duration=20 --profile=HIGH --shot=/path.png
func _ready() -> void:
	var duration := 20.0
	var prof := "HIGH"
	var shot := ""
	var adaptive := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--duration="): duration = float(a.substr(11))
		if a.begins_with("--profile="): prof = a.substr(10)
		if a.begins_with("--shot="): shot = a.substr(7)
		if a == "--adaptive": adaptive = true
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	Perf.set_profile(prof, true)
	if adaptive:
		Perf.auto_enabled = true
		Save.d["civ"] = 0
		var log := []
		Perf.profile_changed.connect(func(n, r): log.append("%.1fs %s (%s)" % [Time.get_ticks_msec() / 1000.0, n, r]))
		Nav.go("battle", {"custom": {"armies": [{"civ": 0, "size": 200, "ai": true}, {"civ": 1, "size": 200, "ai": true}, {"civ": 2, "size": 200, "ai": true}], "seed": 7, "obstacles": 12}})
		await get_tree().process_frame
		var b0 = Nav.current
		var n0: int = b0.sim.count
		await get_tree().create_timer(40.0).timeout
		print("ADAPTIVE start=", prof, " end=", Perf.current, " transitions=", log)
		print("ADAPTIVE soldiers at start=", n0, " initial per team=", [b0.sim.team_initial[0], b0.sim.team_initial[1], b0.sim.team_initial[2]], " sim.count now=", b0.sim.count)
		get_tree().quit()
		return
	if shot != "":
		Save.d["civ"] = 0
		Nav.go("battle", {"custom": {"armies": [{"civ": 0, "size": 200, "ai": true}, {"civ": 1, "size": 200, "ai": true}, {"civ": 2, "size": 200, "ai": true}], "seed": 9, "obstacles": 12}})
		await get_tree().create_timer(14.0).timeout
		var b = Nav.current
		b.zoom = 1.0
		b.cam = Vector2(b.sim.world_w, b.sim.world_h) * 0.5
		await get_tree().create_timer(0.5).timeout
		get_viewport().get_texture().get_image().save_png(shot)
		b.zoom = 0.01
		await get_tree().process_frame
		await get_tree().process_frame
		await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(shot.replace(".png", "_wide.png"))
		print("shot saved; drawn=", b.view.stat_drawn, " dots=", b.view.stat_lod_dot, " alive=", b.sim.total_alive())
		get_tree().quit()
		return
	Nav.go("bench", {"auto": true, "duration": duration})
	await get_tree().process_frame
	var s = Nav.current
	while not (s._results.size() == 4 and not s._running):
		await get_tree().create_timer(0.5).timeout
	get_tree().quit()
