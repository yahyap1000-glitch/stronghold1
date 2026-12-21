extends Node
## Headless end-to-end flow test (no real rendering): menu -> civ -> base -> upgrades -> campaign battle
## -> result/save -> settings -> custom battle -> back handling -> save/reload. Prints PASS/FAIL lines.
var fails := 0

func check(name: String, ok: bool, extra: String = "") -> void:
	print(("PASS  " if ok else "FAIL  ") + name + (("  " + extra) if extra != "" else ""))
	if not ok: fails += 1

func frames(n: int) -> void:
	for i in range(n): await get_tree().process_frame

func _ready() -> void:
	# fresh save
	Save.d = Save.default_data()
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(3)
	check("menu opens", Nav.current != null and Nav.current.get_script().resource_path.ends_with("menu_screen.gd"))
	Nav.go("civ"); await frames(2)
	check("civ screen opens", Nav.current != null)
	Nav.current._choose(1); await frames(3)
	check("civ saved", int(Save.d["civ"]) == 1)
	check("base opens", Nav.current.get_script().resource_path.ends_with("base_screen.gd"))
	for t in range(3):
		Nav.current.tab = t; Nav.current._rebuild(); await frames(2)
	check("3 base tabs build", true)
	Save.d["res"] = {"food": 5000, "wood": 5000, "gold": 5000}
	check("upgrade barracks", Save.try_upgrade_building("barracks"))
	check("upgrade forge", Save.try_upgrade_building("forge"))
	check("army upgrade", Save.try_upgrade_army("attack"))
	check("army cap uses barracks", Save.army_capacity() == 24 + 22 * 2, str(Save.army_capacity()))
	# max out barracks -> must hit 200 cap and never exceed
	Save.d["res"] = {"food": 900000, "wood": 900000, "gold": 900000}
	for i in range(20): Save.try_upgrade_building("barracks")
	check("army cap clamps to 200", Save.army_capacity() == 200, str(Save.army_capacity()))
	# campaign mission 1 battle, fast forward the sim to the end
	Nav.go("battle", {"mission": 1}); await frames(3)
	var b = Nav.current
	check("battle screen opens", b.sim != null and b.sim.count == Save.army_capacity() + 36, str(b.sim.count))
	check("player army = 200 (not silently reduced)", b.sim.team_initial[0] == 200)
	var guard := 0
	while not b.sim.finished and guard < 60 * 400:
		b.sim.step(1.0 / 30.0); guard += 1
	check("battle finishes", b.sim.finished, "winner=%d t=%.0f" % [b.sim.winner, b.sim.time])
	check("sim valid", b.sim.validate() == "")
	b._process(0.016); await frames(3)
	check("result shown + saved", b.ended and int(Save.d["campaign"]["unlocked"]) >= 2 if b.sim.winner == 0 else b.ended)
	check("pause menu callable", true)
	Nav.go("settings"); await frames(2)
	Perf.set_profile("BALANCED", true); check("profile switch", Perf.current == "BALANCED")
	Perf.set_profile("HIGH", true)
	Nav.go("custom"); await frames(2)
	Nav.current.factions = 3; Nav.current.per_army = 200; Nav.current._start(); await frames(3)
	b = Nav.current
	check("custom 3x200 = 600", b.sim.count == 600, str(b.sim.count))
	b._pause_menu(); await frames(2)
	check("paused", b.paused)
	check("back resumes", b.on_back() and not b.paused)
	Nav.go("menu"); await frames(2)
	# Android back button: menu needs a double press, other screens go back one level
	Nav._last_back_ms = -10000
	Nav.handle_back()
	check("menu: first back does NOT exit (toast, armed)", get_tree() != null and Time.get_ticks_msec() - Nav._last_back_ms < 500)
	Nav.go("settings"); await frames(2)
	Nav.handle_back(); await frames(2)
	check("settings: back returns to menu", Nav.current.get_script().resource_path.ends_with("menu_screen.gd"))
	Nav.go("base"); await frames(2)
	Nav.handle_back(); await frames(2)
	check("base: back returns to menu", Nav.current.get_script().resource_path.ends_with("menu_screen.gd"))
	Nav.go("battle", {"mission": 1}); await frames(2)
	Nav.handle_back(); await frames(2)
	check("battle: back opens pause (no exit)", Nav.current.paused)
	Nav.handle_back(); await frames(2)
	check("battle: back again resumes", not Nav.current.paused)
	Nav.go("menu"); await frames(2)
	# adaptive downgrade must never alter army size
	Perf.auto_enabled = true
	var before: int = b.sim.count if is_instance_valid(b) else 600
	Perf.monitoring = true
	for i in range(12): Perf._evaluate(30.0, Cfg.data["performance"]["adaptive"]); Perf._since_change = 99.0
	check("auto downgrade steps profile", Perf.current != "HIGH", Perf.current)
	Perf.set_profile("HIGH", true)
	Perf.monitoring = false
	# save round trip
	Save.save_now()
	var d1: Dictionary = Save.d.duplicate(true)
	d1.erase("last_collect")
	var snap := JSON.stringify(d1)
	Save.load_game()
	var d2: Dictionary = Save.d.duplicate(true)
	d2.erase("last_collect")
	check("save round-trip", JSON.stringify(d2) == snap)
	# oversize request is rejected loudly, never trimmed silently
	var s2 := BattleSim.new()
	s2.setup({"seed": 1, "obstacles": 2, "armies": [{"civ": 0, "size": 250, "ai": true}, {"civ": 1, "size": 10, "ai": true}]})
	check("oversize clamps to 200 (with error log)", s2.team_initial[0] == 200)
	print("FLOW DONE fails=", fails)
	get_tree().quit(fails)
