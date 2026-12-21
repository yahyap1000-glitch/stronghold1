extends Control
## On-device performance test: runs 100 / 200 / 400 / 600-soldier battles with the real renderer
## and writes a report (JSON + Markdown) to user://.  Numbers are only valid for the device they run on.

var args := {}
var _log: Label
var _btn: Button
var _running := false
var _results: Array = []
var _holder: Control
var _report_md := ""
const SCENARIOS := [
	{"name": "100 soldiers (2 x 50)", "teams": 2, "per": 50},
	{"name": "200 soldiers (2 x 100)", "teams": 2, "per": 100},
	{"name": "400 soldiers (2 x 200)", "teams": 2, "per": 200},
	{"name": "600 soldiers (3 x 200)", "teams": 3, "per": 200},
]


func _ready() -> void:
	_holder = Control.new()
	Ui.full(_holder)
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_holder)
	var root := VBoxContainer.new()
	root.name = "UI"
	Ui.full(root)
	root.add_child(Ui.label(Loc.t("bench_title"), 40, Ui.C_GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	root.add_child(Ui.label(Loc.t("bench_note"), 22, Ui.C_DIM))
	_log = Ui.label("", 20, Ui.C_TEXT)
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.add_child(_log)
	_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(sc)
	_btn = Ui.button(Loc.t("bench_run"), run_all)
	root.add_child(_btn)
	root.add_child(Ui.button(Loc.t("back"), func():
		if not _running:
			Nav.go("settings"), 64))
	var m := Ui.margin(root, 24)
	m.name = "Margin"
	Ui.full(m)
	add_child(m)
	if args.get("auto", false):
		run_all.call_deferred()


func run_all() -> void:
	if _running:
		return
	_running = true
	_btn.disabled = true
	_results.clear()
	_log.text = ""
	var prev_auto := Perf.auto_enabled
	Perf.auto_enabled = false      # fixed profile during measurement
	for sc in SCENARIOS:
		_log.text += "▶ %s ...\n" % sc["name"]
		var armies := []
		for t in range(int(sc["teams"])):
			armies.append({"civ": t % 3, "size": int(sc["per"]), "ai": true, "diff": 1.0})
		var node: Control = load("res://scripts/ui/battle_screen.gd").new()
		node.set("args", {"bench": {"armies": armies, "seed": 7, "obstacles": 12, "duration": float(args.get("duration", 25.0))}})
		Ui.full(node)
		_holder.add_child(node)
		# battle view sits behind the report text
		(get_node("Margin") as Control).visible = false
		var res: Dictionary = await node.bench_finished
		node.queue_free()
		(get_node("Margin") as Control).visible = true
		res["name"] = sc["name"]
		_results.append(res)
		var c: Dictionary = res["capture"]
		_log.text += "   FPS %.1f (1%% low %.1f)  mem %.0f MB  CPU %.0f%%  load %.0f ms  stable=%s\n" % [
			float(c.get("avg_fps", 0.0)), float(c.get("low1_fps", 0.0)), float(res["memory"]["static_mb"]),
			float(c.get("cpu_pct_of_device", -1.0)), float(res["load_ms"]), str(res["validate"] == "" and res["stuck_in_obstacle"] == 0)]
		await get_tree().process_frame
	Perf.auto_enabled = prev_auto
	_report_md = PerfReport.build_markdown(_results)
	var dir := "user://"
	var f := FileAccess.open(dir + "perf_report.md", FileAccess.WRITE)
	if f:
		f.store_string(_report_md)
		f.close()
	var fj := FileAccess.open(dir + "perf_report.json", FileAccess.WRITE)
	if fj:
		fj.store_string(JSON.stringify({"device": PerfReport.device_info(), "results": _results}, "  "))
		fj.close()
	_log.text += "\n%s\n%s" % [Loc.t("bench_done"), ProjectSettings.globalize_path("user://perf_report.md")]
	print("PERF_REPORT_BEGIN\n", _report_md, "\nPERF_REPORT_END")
	_btn.text = Loc.t("bench_copy")
	_btn.disabled = false
	_btn.pressed.disconnect(run_all)
	_btn.pressed.connect(func():
		DisplayServer.clipboard_set(_report_md)
		Nav.toast(Loc.t("copied")))
	_running = false


func on_back() -> bool:
	if _running:
		return true
	Nav.go("settings")
	return true
