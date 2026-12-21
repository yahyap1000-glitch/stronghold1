extends Node
## Minimal headless smoke test for the simulation (no rendering).
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var n_per := 200
	var teams := 2
	var seed_v := 7
	for a in args:
		if a.begins_with("--per="): n_per = int(a.substr(6))
		if a.begins_with("--teams="): teams = int(a.substr(8))
		if a.begins_with("--seed="): seed_v = int(a.substr(7))
	var armies := []
	for t in range(teams):
		armies.append({"civ": t % 3, "size": n_per, "ai": true, "diff": 1.0})
	var sim := BattleSim.new()
	sim.profiling = true
	var t0 := Time.get_ticks_usec()
	sim.setup({"seed": seed_v, "obstacles": 12, "armies": armies})
	print("setup ms: ", (Time.get_ticks_usec() - t0) / 1000.0, " soldiers=", sim.count, " alive=", sim.total_alive())
	var worst := 0.0
	var sum := 0.0
	var steps := 0
	while not sim.finished and steps < 60 * 120:
		var a0 := Time.get_ticks_usec()
		sim.step(1.0 / 60.0)
		var ms := (Time.get_ticks_usec() - a0) / 1000.0
		sum += ms
		worst = maxf(worst, ms)
		steps += 1
		if steps % 600 == 0:
			print("t=%.0fs alive=%s avg=%.3fms worst=%.3fms" % [sim.time, [sim.team_alive[0], sim.team_alive[1], sim.team_alive[2]], sum / steps, worst])
			var v := sim.validate()
			if v != "": print("INVALID: ", v)
	print("DONE steps=", steps, " finished=", sim.finished, " winner=", sim.winner, " time=", sim.time)
	print("avg step ms=%.3f worst=%.3f  alive=%s kills=%s" % [sum / maxf(1, steps), worst, [sim.team_alive[0], sim.team_alive[1], sim.team_alive[2]], [sim.team_kills[0], sim.team_kills[1], sim.team_kills[2]]])
	print("validate: '", sim.validate(), "' stuck=", sim.stuck_in_obstacle(), " paths astar=", sim.path_astar_calls, " los=", sim.path_los_shortcuts, " proj_overflow=", sim.p_overflow)
	var tot := 0.0
	for k in sim.prof.keys():
		if k != "sep" and k != "retarget": tot += sim.prof[k]
	var line := "PROFILE (ms/tick avg):"
	for k in sim.prof.keys():
		line += " %s=%.3f" % [k, sim.prof[k] / 1000.0 / maxf(1, steps)]
	print(line)
	print("retarget: calls/tick=%.1f early=%.1f cells/call=%.1f items/call=%.1f none=%.1f" % [sim.rt_calls/float(steps), sim.rt_early/float(steps), sim.rt_cells/maxf(1.0,float(sim.rt_calls-sim.rt_early)), sim.rt_items/maxf(1.0,float(sim.rt_calls-sim.rt_early)), sim.rt_none/float(steps)])
	get_tree().quit()
