extends Control
## Real-time battle screen: simulation + renderer + touch camera/commands + HUD.
##
## args:  {mission:int}  |  {custom:{armies,seed,obstacles}}  |  {bench:{armies,seed,obstacles,duration}}
## The army size is fixed at setup and is NEVER changed by performance logic.

signal bench_finished(result: Dictionary)

var args := {}
var sim: BattleSim
var view: BattleView
var world: Node2D
var bench := false
var bench_duration := 25.0
var bench_warmup := 2.0
var load_ms := 0.0

var zoom := 0.7
var cam := Vector2(1200, 800)
var min_zoom := 0.45
var max_zoom := 2.2
var speed := 1.0
var paused := false
var sel_ut := -1                 # -1 all, 0 inf, 1 archers, 2 cavalry
var stance := BattleSim.STANCE_ADVANCE

var touches := {}
var tap_info := {}
var pinch_last := 0.0
var mouse_down := false
var mouse_moved := false
var mouse_start := Vector2.ZERO

var mission: Dictionary = {}
var ended := false
var elapsed := 0.0
var _hud_t := 0.0
var _count_labels: Array[Label] = []
var _time_label: Label
var _speed_btn: Button
var _group_btns: Array[Button] = []
var _stance_btns: Array[Button] = []
var _overlay: Control
var _bench_t := 0.0
var _bench_started := false
var _mem_peak := 0.0
var _sim_ms_sum := 0.0
var _sim_frames := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	bench = args.has("bench")
	var setup := _build_setup()
	var t0 := Time.get_ticks_usec()
	sim = BattleSim.new()
	sim.setup(setup)
	world = Node2D.new()
	add_child(world)
	view = BattleView.new()
	world.add_child(view)
	view.setup(sim)
	# NOTE: the viewer might lower *visual* quality; it never touches sim.count.
	load_ms = (Time.get_ticks_usec() - t0) / 1000.0
	if bench:
		bench_duration = float(args["bench"].get("duration", 25.0))
	_fit_camera()
	_build_hud()
	if not bench:
		Perf.begin_monitoring()
		Sfx.play_music("music_battle")
		Sfx.play("horn")
		Nav.app_paused.connect(_on_app_paused)
	_apply_camera()


func _exit_tree() -> void:
	if not bench:
		Perf.end_monitoring()
	if Nav.app_paused.is_connected(_on_app_paused):
		Nav.app_paused.disconnect(_on_app_paused)


func _build_setup() -> Dictionary:
	if args.has("bench"):
		var b: Dictionary = args["bench"]
		return {"seed": int(b.get("seed", 7)), "obstacles": int(b.get("obstacles", 12)), "armies": b["armies"], "max_time": 400.0}
	if args.has("custom"):
		var c: Dictionary = args["custom"]
		return {"seed": int(c["seed"]), "obstacles": int(c["obstacles"]), "armies": c["armies"], "max_time": 420.0}
	for m in Cfg.data["missions"]:
		if int(m["id"]) == int(args.get("mission", 1)):
			mission = m
	var armies := []
	armies.append({
		"civ": int(Save.d["civ"]), "size": Save.army_capacity(), "ai": false, "diff": 1.0,
		"upgrades": Save.d["upgrades"], "fortress": Save.building_level("fortress"),
	})
	for e in mission["enemy"]:
		armies.append({"civ": int(e["civ"]), "size": int(e["size"]), "ai": true, "diff": float(mission["diff"])})
	return {"seed": int(mission["seed"]), "obstacles": int(mission["obstacles"]), "armies": armies, "max_time": 420.0}


# ------------------------------------------------------------------ HUD
func _build_hud() -> void:
	if bench:
		_time_label = Ui.label("", 22, Ui.C_TEXT)
		_time_label.position = Vector2(12, 40)
		_time_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_time_label)
		return
	var top := HBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 10
	top.offset_right = -10
	top.offset_top = 8
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for t in range(sim.team_count):
		var l := Ui.label("", 26, Cfg.team_color(t), HORIZONTAL_ALIGNMENT_CENTER)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.custom_minimum_size = Vector2(92, 52)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_stylebox_override("normal", Ui.sb(Color(0, 0, 0, 0.55), 12, Cfg.team_color(t), 2, 12))
		_count_labels.append(l)
		top.add_child(l)
	_time_label = Ui.label("", 24, Ui.C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_time_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_time_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_time_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_time_label)
	_speed_btn = Ui.button("1x", _toggle_speed, 60, 24)
	_speed_btn.custom_minimum_size.x = 84
	top.add_child(_speed_btn)
	var fit := Ui.button("⤢", _fit_camera, 60, 28)
	fit.custom_minimum_size.x = 72
	top.add_child(fit)
	var pause := Ui.button("❚❚", _pause_menu, 60, 24)
	pause.custom_minimum_size.x = 72
	top.add_child(pause)
	add_child(top)
	# bottom command bar
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 10
	bar.offset_right = -10
	bar.offset_bottom = -10
	bar.offset_top = -82
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gl := ["all", "infantry", "archers", "cavalry"]
	for i in range(4):
		var ut := i - 1
		var b := Ui.button(Loc.t(gl[i]), func():
			sel_ut = ut
			_refresh_command_buttons(), 70, 22)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_group_btns.append(b)
		bar.add_child(b)
	var sep := Control.new()
	sep.custom_minimum_size = Vector2(26, 0)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(sep)
	var sl := ["stance_hold", "stance_adv", "stance_charge"]
	for i in range(3):
		var st := i
		var b2 := Ui.button(Loc.t(sl[i]), func():
			stance = st
			sim.set_stance(sim.player_team, sel_ut, st)
			_refresh_command_buttons(), 70, 22)
		b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_stance_btns.append(b2)
		bar.add_child(b2)
	add_child(bar)
	_refresh_command_buttons()
	Nav.toast(Loc.t("tap_hint"))


func _refresh_command_buttons() -> void:
	for i in range(_group_btns.size()):
		_group_btns[i].modulate = Color(1, 1, 0.55) if (i - 1) == sel_ut else Color.WHITE
	for i in range(_stance_btns.size()):
		_stance_btns[i].modulate = Color(1, 1, 0.55) if i == stance else Color.WHITE
	view.selected_group = (sim.player_team * 3 + sel_ut) if sel_ut >= 0 else -1


func _toggle_speed() -> void:
	speed = 2.0 if speed == 1.0 else 1.0
	_speed_btn.text = "%dx" % int(speed)


# ------------------------------------------------------------------ camera
func _vp() -> Vector2:
	return get_viewport_rect().size


func _fit_camera() -> void:
	var vp := _vp()
	min_zoom = minf(vp.x / sim.world_w, vp.y / sim.world_h)
	if bench:
		zoom = min_zoom
		cam = Vector2(sim.world_w, sim.world_h) * 0.5
	else:
		zoom = maxf(min_zoom, 0.6)
		var c := Vector2.ZERO
		var n := 0
		for i in range(sim.count):
			if sim.team[i] == sim.player_team:
				c += Vector2(sim.px[i], sim.py[i])
				n += 1
		cam = c / maxf(1.0, float(n))
	_apply_camera()


func _apply_camera() -> void:
	var vp := _vp()
	min_zoom = minf(vp.x / sim.world_w, vp.y / sim.world_h)
	zoom = clampf(zoom, min_zoom, max_zoom)
	var half := vp * 0.5 / zoom
	cam.x = clampf(cam.x, half.x, maxf(half.x, sim.world_w - half.x))
	cam.y = clampf(cam.y, half.y, maxf(half.y, sim.world_h - half.y))
	if sim.world_w * zoom <= vp.x:
		cam.x = sim.world_w * 0.5
	if sim.world_h * zoom <= vp.y:
		cam.y = sim.world_h * 0.5
	world.scale = Vector2(zoom, zoom)
	world.position = vp * 0.5 - cam * zoom
	view.cam_zoom = zoom
	view.view_rect = Rect2(cam - half, half * 2.0)


# ------------------------------------------------------------------ input (touch + mouse)
func _unhandled_input(e: InputEvent) -> void:
	if ended or paused or bench:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			touches[e.index] = e.position
			tap_info[e.index] = {"pos": e.position, "t": Time.get_ticks_msec(), "moved": false}
			if touches.size() == 2:
				pinch_last = _pinch_dist()
				for k in tap_info.keys():
					tap_info[k]["moved"] = true
		else:
			if touches.size() == 1 and tap_info.has(e.index):
				var ti: Dictionary = tap_info[e.index]
				if not ti["moved"] and Time.get_ticks_msec() - int(ti["t"]) < 450:
					_tap(e.position)
			touches.erase(e.index)
			tap_info.erase(e.index)
	elif e is InputEventScreenDrag:
		touches[e.index] = e.position
		if touches.size() == 1:
			if tap_info.has(e.index):
				var ti2: Dictionary = tap_info[e.index]
				if (e.position as Vector2).distance_to(ti2["pos"]) > 18.0:
					ti2["moved"] = true
				if ti2["moved"]:
					cam -= e.relative / zoom
					_apply_camera()
		elif touches.size() >= 2:
			var d := _pinch_dist()
			if pinch_last > 1.0 and d > 1.0:
				zoom *= d / pinch_last
			pinch_last = d
			cam -= (e.relative * 0.5) / zoom
			_apply_camera()
	elif e is InputEventMouseButton and e.device != -1:     # -1 = emulated from touch
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			zoom *= 1.12
			_apply_camera()
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			zoom /= 1.12
			_apply_camera()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				mouse_down = true
				mouse_moved = false
				mouse_start = e.position
			else:
				if mouse_down and not mouse_moved:
					_tap(e.position)
				mouse_down = false
	elif e is InputEventMouseMotion and e.device != -1 and mouse_down:
		if (e.position as Vector2).distance_to(mouse_start) > 12.0:
			mouse_moved = true
		if mouse_moved:
			cam -= e.relative / zoom
			_apply_camera()


func _pinch_dist() -> float:
	var pts := touches.values()
	if pts.size() < 2:
		return 0.0
	return (pts[0] as Vector2).distance_to(pts[1])


func _tap(screen_pos: Vector2) -> void:
	var wp := (screen_pos - world.position) / zoom
	sim.order_group(sim.player_team, sel_ut, wp.x, wp.y, stance)
	view.marker_pos = wp
	view.marker_age = 0.0
	Sfx.play("click", 0.5)


# ------------------------------------------------------------------ loop
func _process(delta: float) -> void:
	if sim == null:
		return
	if bench:
		_bench_process(delta)
	if not paused and not ended:
		var total := delta * speed
		var n := clampi(int(ceil(total / (1.0 / 30.0))), 1, 4)
		var dt := total / float(n)
		var ts := Time.get_ticks_usec()
		for k in range(n):
			sim.step(dt)
		if bench and _bench_started:
			_sim_ms_sum += float(Time.get_ticks_usec() - ts) / 1000.0
			_sim_frames += 1
		elapsed += total
		_audio_from_events()
		if sim.finished and not bench:
			_finish()
	_apply_camera()
	_hud_t += delta
	if _hud_t > 0.2:
		_hud_t = 0.0
		_update_hud()
	if bench and _bench_started:
		var m := Perf.memory_snapshot()
		_mem_peak = maxf(_mem_peak, float(m["static_mb"]))


func _update_hud() -> void:
	if bench:
		_time_label.text = "bench  t=%.0fs  alive=%d  drawn=%d  fps=%d" % [_bench_t, sim.total_alive(), view.stat_drawn, Engine.get_frames_per_second()]
		return
	for t in range(_count_labels.size()):
		_count_labels[t].text = str(sim.team_alive[t])
	_time_label.text = "%d:%02d" % [int(sim.time) / 60, int(sim.time) % 60]


func _audio_from_events() -> void:
	if bench:
		sim.ev_sword = 0
		sim.ev_arrow = 0
		sim.ev_death = 0
		return
	var audible := view.view_rect.grow(200.0).has_point(Vector2(sim.ev_pos_x, sim.ev_pos_y))
	if audible:
		if sim.ev_sword > 0:
			Sfx.play("sword", 0.5)
		if sim.ev_arrow > 0:
			Sfx.play("arrow", 0.35)
		if sim.ev_death > 0:
			Sfx.play("death", 0.6)
	sim.ev_sword = 0
	sim.ev_arrow = 0
	sim.ev_death = 0


# ------------------------------------------------------------------ pause / leave
func _on_app_paused() -> void:
	if not ended and not paused and not bench:
		_pause_menu()


func _pause_menu() -> void:
	if paused or ended:
		return
	paused = true
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(700, 0)
	box.add_child(Ui.label(Loc.t("pause"), 40, Ui.C_GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(Ui.label(Loc.t("gfx"), 24, Ui.C_DIM, HORIZONTAL_ALIGNMENT_CENTER))
	var pr := HBoxContainer.new()
	var btns := {}
	for pn in Cfg.PROFILE_ORDER:
		var b := Ui.button(Loc.t(pn), func():
			Perf.set_profile(pn, true)
			for k in btns.keys():
				(btns[k] as Button).text = ("● " if k == Perf.current else "") + Loc.t(k), 70, 22)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.text = ("● " if pn == Perf.current else "") + Loc.t(pn)
		btns[pn] = b
		pr.add_child(b)
	box.add_child(pr)
	box.add_child(Ui.button(Loc.t("resume"), _resume))
	box.add_child(Ui.button(Loc.t("leave_battle"), func(): Ui.confirm(Loc.t("leave_confirm"), func():
		Nav.go("base" if not args.has("custom") else "menu", {"tab": 2}))))
	_overlay = _modal(box)


func _resume() -> void:
	paused = false
	if _overlay and is_instance_valid(_overlay):
		_overlay.queue_free()
	_overlay = null


func _modal(inner: Control) -> Control:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	Ui.full(dim)
	var c := CenterContainer.new()
	Ui.full(c)
	c.add_child(Ui.panel(Ui.margin(inner, 22)))
	dim.add_child(c)
	add_child(dim)
	return dim


func on_back() -> bool:
	if bench:
		return false
	if Ui.dialog_open():
		Ui.close_dialog()
		return true
	if ended:
		Nav.go("base" if not args.has("custom") else "menu", {"tab": 2})
		return true
	if paused:
		_resume()
		return true
	_pause_menu()
	return true


# ------------------------------------------------------------------ result
func _finish() -> void:
	if ended:
		return
	ended = true
	var won := sim.winner == sim.player_team
	var draw := sim.winner == -1
	var initial := maxi(1, sim.team_initial[sim.player_team])
	var alive := sim.team_alive[sim.player_team]
	var loss_pct := 1.0 - float(alive) / float(initial)
	var stars := 0
	if won:
		stars = 3 if loss_pct < 0.25 else (2 if loss_pct < 0.5 else 1)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(700, 0)
	var title := Loc.t("victory") if won else (Loc.t("draw") if draw else Loc.t("defeat"))
	box.add_child(Ui.label(title, 56, Ui.C_OK if won else Ui.C_BAD, HORIZONTAL_ALIGNMENT_CENTER))
	if won and mission.size() > 0:
		box.add_child(Ui.label("★".repeat(stars) + "☆".repeat(3 - stars), 56, Ui.C_GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(Ui.label("%s: %d / %d     %s: %d:%02d" % [Loc.t("losses"), initial - alive, initial, Loc.t("time"), int(sim.time) / 60, int(sim.time) % 60], 26, Ui.C_TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	if won and mission.size() > 0:
		box.add_child(Ui.label("%s: %s" % [Loc.t("reward"), Ui.cost_text(mission["reward"])], 26, Ui.C_GOLD, HORIZONTAL_ALIGNMENT_CENTER))
		Save.record_victory(int(mission["id"]), stars, mission["reward"])
	Sfx.stop_music()
	Sfx.play("victory" if won else "defeat")
	var row := HBoxContainer.new()
	var retry := Ui.button(Loc.t("retry"), func(): Nav.go("battle", args))
	var home := Ui.button(Loc.t("to_base"), func(): Nav.go("base" if not args.has("custom") else "menu", {"tab": 2}))
	retry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	home.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(home)
	row.add_child(retry)
	box.add_child(row)
	_overlay = _modal(box)


# ------------------------------------------------------------------ benchmark mode
func _bench_process(delta: float) -> void:
	_bench_t += delta
	if not _bench_started and _bench_t >= bench_warmup:
		_bench_started = true
		Perf.capture_start()
		view.draw_ms_sum = 0.0
		view.draw_frames = 0
	if _bench_started and (_bench_t >= bench_duration or sim.finished):
		_bench_started = false
		var cap := Perf.capture_stop()
		var mem := Perf.memory_snapshot()
		var result := {
			"soldiers_total": sim.count,
			"teams": sim.team_count,
			"load_ms": load_ms,
			"profile": Perf.current,
			"battle_finished": sim.finished,
			"alive_end": sim.total_alive(),
			"sim_time_s": sim.time,
			"validate": sim.validate(),
			"stuck_in_obstacle": sim.stuck_in_obstacle(),
			"projectile_pool_overflow": sim.p_overflow,
			"capture": cap,
			"memory": mem,
			"static_mem_peak_sampled_mb": _mem_peak,
			"drawn_last_frame": view.stat_drawn,
			"avg_sim_ms_per_frame": _sim_ms_sum / maxf(1.0, float(_sim_frames)),
			"avg_draw_build_ms_per_frame": view.draw_ms_sum / maxf(1.0, float(view.draw_frames)),
		}
		ended = true
		bench_finished.emit(result)
