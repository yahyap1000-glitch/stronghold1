extends Control
## Root of the game: screen holder, toast, FPS overlay, startup (splash -> menu).

const SCREENS := {
	"menu": "res://scripts/ui/menu_screen.gd",
	"civ": "res://scripts/ui/civ_screen.gd",
	"base": "res://scripts/ui/base_screen.gd",
	"custom": "res://scripts/ui/custom_screen.gd",
	"settings": "res://scripts/ui/settings_screen.gd",
	"battle": "res://scripts/ui/battle_screen.gd",
	"bench": "res://scripts/ui/bench_screen.gd",
}

var holder: Control
var _toast: Label
var _toast_tween: Tween
var _fps: Label
var boot_ms: float = 0.0


func _ready() -> void:
	var t0 := Time.get_ticks_usec()
	theme = Ui.theme()
	Ui.full(self)
	add_child(Ui.bg())
	holder = Control.new()
	Ui.full(holder)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	_toast = Ui.label("", 28, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.offset_top = -190
	_toast.offset_bottom = -120
	_toast.offset_left = -420
	_toast.offset_right = 420
	_toast.add_theme_stylebox_override("normal", Ui.sb(Color(0, 0, 0, 0.8), 20, Ui.C_GOLD, 2, 18))
	_toast.modulate.a = 0.0
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.z_index = 100
	add_child(_toast)
	_fps = Ui.label("", 20, Ui.C_OK)
	_fps.position = Vector2(12, 8)
	_fps.z_index = 100
	_fps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fps)
	Nav.register_main(self, show_toast)
	Perf.profile_changed.connect(_on_profile_changed)
	Loc.language_changed.connect(func(): Nav.go("menu"))
	# offline income is credited when the game starts
	var gained := Save.collect_income() if int(Save.d["civ"]) >= 0 else {}
	boot_ms = (Time.get_ticks_usec() - t0) / 1000.0
	Nav.go("menu")
	var total := 0
	for k in gained.keys():
		total += int(gained[k])
	if total > 0:
		show_toast("%s: %s" % [Loc.t("collected"), Ui.cost_text(gained)])


func _process(_d: float) -> void:
	var on: bool = Save.d["settings"]["show_fps"]
	_fps.visible = on
	if on:
		_fps.text = "%d FPS  [%s]" % [Engine.get_frames_per_second(), Perf.current]


func make_screen(screen_name: String, args: Dictionary) -> Control:
	var script: GDScript = load(SCREENS[screen_name])
	var c: Control = script.new()
	c.set("args", args)
	Ui.full(c)
	return c


func show_toast(msg: String) -> void:
	_toast.text = msg
	if _toast_tween:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.0)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.4)


func _on_profile_changed(pname: String, reason: String) -> void:
	# Automatic changes are always announced (never silent); manual ones are the player's own action.
	if reason == "auto_down":
		show_toast("%s %s" % [Loc.t("gfx_changed_auto"), Loc.t(pname)])
	elif reason == "auto_up":
		show_toast("%s %s" % [Loc.t("gfx_changed_up"), Loc.t(pname)])
