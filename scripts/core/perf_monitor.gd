extends Node
## Graphics profiles + automatic performance monitor + frame/CPU/memory capture.
##
## * Profiles HIGH / BALANCED / PERFORMANCE only change *visual* settings.
##   They never change the number of soldiers or the simulation rules.
## * The monitor watches the average FPS during battles. If it stays below the
##   threshold it steps ONE profile down and tells the player; it can step back up
##   after a sustained good period. The player can always pick a profile manually.

signal profile_changed(profile_name: String, reason: String)

var current: String = "HIGH"
var preferred: String = "HIGH"      # what the player picked (upper bound for auto-upgrade)
var auto_enabled: bool = true
var monitoring: bool = false        # true only while a battle is running

var _win_time := 0.0
var _win_frames := 0
var _since_change := 999.0
var _good_time := 0.0
var _upgrade_locked := false
var _last_up_at := -1000.0
var _clock := 0.0

# capture (benchmark)
var capturing := false
var _frame_ms := PackedFloat32Array()
var _cap_wall0 := 0
var _cpu0 := 0.0
var _busy_acc := 0.0
var _busy_n := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var s: Dictionary = Save.d["settings"]
	preferred = s["profile"]
	current = preferred
	auto_enabled = bool(s["auto_profile"])
	_frame_ms.resize(0)


func profile() -> Dictionary:
	return Cfg.profile(current)


func index_of(name: String) -> int:
	return Cfg.PROFILE_ORDER.find(name)


## Manual choice by the player.
func set_profile(name: String, manual: bool = true) -> void:
	if not Cfg.data["profiles"].has(name):
		return
	if manual:
		preferred = name
		Save.set_setting("profile", name)
		_upgrade_locked = false
	if name == current:
		return
	var old_idx := index_of(current)
	current = name
	_since_change = 0.0
	_good_time = 0.0
	var reason := "manual"
	if not manual:
		reason = "auto_down" if index_of(name) > old_idx else "auto_up"
	profile_changed.emit(name, reason)


func set_auto(v: bool) -> void:
	auto_enabled = v
	Save.set_setting("auto_profile", v)


func begin_monitoring() -> void:
	monitoring = true
	_win_time = 0.0
	_win_frames = 0
	_since_change = 0.0
	_good_time = 0.0


func end_monitoring() -> void:
	monitoring = false


func _process(delta: float) -> void:
	_clock += delta
	if capturing:
		_frame_ms.append(delta * 1000.0)
		_busy_acc += Performance.get_monitor(Performance.TIME_PROCESS)
		_busy_n += 1
	if not monitoring or not auto_enabled:
		return
	_win_time += delta
	_win_frames += 1
	_since_change += delta
	var a: Dictionary = Cfg.data["performance"]["adaptive"]
	if _win_time >= float(a["window_sec"]):
		var fps := float(_win_frames) / _win_time
		_win_time = 0.0
		_win_frames = 0
		_evaluate(fps, a)


func _evaluate(fps: float, a: Dictionary) -> void:
	var idx := index_of(current)
	if fps < float(a["downgrade_below_fps"]):
		_good_time = 0.0
		if idx < Cfg.PROFILE_ORDER.size() - 1 and _since_change >= float(a["downgrade_cooldown_sec"]):
			# if we just upgraded and immediately dropped again, stop upgrading this battle
			if _clock - _last_up_at < 60.0:
				_upgrade_locked = true
			set_profile(Cfg.PROFILE_ORDER[idx + 1], false)
	elif fps >= float(a["upgrade_above_fps"]):
		_good_time += float(a["window_sec"])
		if idx > index_of(preferred) and not _upgrade_locked and _good_time >= float(a["upgrade_hold_sec"]):
			_last_up_at = _clock
			set_profile(Cfg.PROFILE_ORDER[idx - 1], false)
	else:
		_good_time = 0.0


# ------------------------------------------------------------------ capture for benchmarks
func capture_start() -> void:
	_frame_ms = PackedFloat32Array()
	_frame_ms.resize(0)
	_busy_acc = 0.0
	_busy_n = 0
	_cap_wall0 = Time.get_ticks_usec()
	_cpu0 = process_cpu_seconds()
	capturing = true


func capture_stop() -> Dictionary:
	capturing = false
	var wall := float(Time.get_ticks_usec() - _cap_wall0) / 1e6
	var cpu := process_cpu_seconds() - _cpu0
	var n := _frame_ms.size()
	var out := {"frames": n, "wall_sec": wall}
	if n == 0:
		return out
	var sorted := _frame_ms.duplicate()
	sorted.sort()
	var sum := 0.0
	for v in _frame_ms:
		sum += v
	var avg_ms := sum / float(n)
	out["avg_ms"] = avg_ms
	out["avg_fps"] = 1000.0 / avg_ms
	out["p95_ms"] = sorted[int(n * 0.95)]
	out["p99_ms"] = sorted[mini(n - 1, int(n * 0.99))]
	out["max_ms"] = sorted[n - 1]
	# "1% low" fps = fps of the slowest 1% of frames
	var worst_n := maxi(1, int(n * 0.01))
	var worst_sum := 0.0
	for k in range(n - worst_n, n):
		worst_sum += sorted[k]
	out["low1_fps"] = 1000.0 / (worst_sum / float(worst_n))
	var over := 0
	for v in _frame_ms:
		if v > 33.4:
			over += 1
	out["frames_over_33ms_pct"] = 100.0 * float(over) / float(n)
	if cpu >= 0.0 and wall > 0.0:
		out["cpu_pct_of_one_core"] = 100.0 * cpu / wall
		out["cpu_pct_of_device"] = 100.0 * cpu / wall / float(maxi(1, OS.get_processor_count()))
	out["main_thread_busy_ms"] = (_busy_acc / maxf(1.0, float(_busy_n))) * 1000.0
	return out


## Total user+system CPU time of this process in seconds (Linux/Android /proc), or -1.
func process_cpu_seconds() -> float:
	var f := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if f == null:
		return -1.0
	var line := f.get_line()   # /proc files report length 0: read by line, not get_as_text()
	f.close()
	# fields after the ")" of the comm name; utime = field 14, stime = field 15 (1-based)
	var close := line.rfind(")")
	if close < 0:
		return -1.0
	var parts := line.substr(close + 2).split(" ")
	if parts.size() < 14:
		return -1.0
	return (float(parts[11]) + float(parts[12])) / 100.0


func memory_snapshot() -> Dictionary:
	var mb := 1.0 / (1024.0 * 1024.0)
	return {
		"static_mb": float(OS.get_static_memory_usage()) * mb,
		"static_peak_mb": float(OS.get_static_memory_peak_usage()) * mb,
		"texture_mb": float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) * mb,
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
	}
