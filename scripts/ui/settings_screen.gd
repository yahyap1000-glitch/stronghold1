extends Control
## Settings: graphics profile (manual + automatic monitor), audio, language, FPS counter, benchmark.

var args := {}
var _profile_buttons := {}


func _ready() -> void:
	var root := VBoxContainer.new()
	Ui.full(root)
	root.add_child(Ui.label(Loc.t("settings"), 40, Ui.C_GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(Ui.label(Loc.t("gfx"), 28, Ui.C_DIM))
	var pr := HBoxContainer.new()
	for pn in Cfg.PROFILE_ORDER:
		var b := Ui.button(Loc.t(pn), func():
			Perf.set_profile(pn, true)
			_refresh_profiles(), 72)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_profile_buttons[pn] = b
		pr.add_child(b)
	box.add_child(pr)
	var auto := CheckButton.new()
	auto.text = Loc.t("auto_gfx")
	auto.button_pressed = Perf.auto_enabled
	auto.custom_minimum_size = Vector2(0, 64)
	auto.toggled.connect(func(v): Perf.set_auto(v))
	box.add_child(auto)
	box.add_child(Ui.label(Loc.t("auto_gfx_desc"), 20, Ui.C_DIM))
	box.add_child(Ui.label(Loc.t("music"), 26, Ui.C_DIM))
	box.add_child(_slider(float(Save.d["settings"]["music"]), func(v):
		Save.set_setting("music", v)
		Sfx.apply_music_volume()))
	box.add_child(Ui.label(Loc.t("sfx"), 26, Ui.C_DIM))
	box.add_child(_slider(float(Save.d["settings"]["sfx"]), func(v):
		Save.set_setting("sfx", v)))
	var fps := CheckButton.new()
	fps.text = Loc.t("show_fps")
	fps.button_pressed = bool(Save.d["settings"]["show_fps"])
	fps.custom_minimum_size = Vector2(0, 64)
	fps.toggled.connect(func(v): Save.set_setting("show_fps", v))
	box.add_child(fps)
	box.add_child(Ui.button(Loc.t("language") + ": " + ("English" if Loc.lang() == "ar" else "العربية"), func():
		Save.set_setting("lang", "en" if Loc.lang() == "ar" else "ar")
		Loc.language_changed.emit(), 68))
	box.add_child(Ui.button(Loc.t("perf_test"), func(): Nav.go("bench"), 68))
	box.add_child(Ui.button(Loc.t("reset_save"), func(): Ui.confirm(Loc.t("reset_confirm"), func():
		Save.reset_all()
		Nav.go("menu")), 68))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(box)
	root.add_child(scroll)
	root.add_child(Ui.button(Loc.t("back"), func(): Nav.go("menu"), 68))
	var m := Ui.margin(root, 24)
	Ui.full(m)
	add_child(m)
	_refresh_profiles()


func _slider(v: float, cb: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = v
	s.custom_minimum_size = Vector2(0, 52)
	s.value_changed.connect(cb)
	return s


func _refresh_profiles() -> void:
	for pn in _profile_buttons.keys():
		(_profile_buttons[pn] as Button).text = ("● " if pn == Perf.current else "") + Loc.t(pn)


func on_back() -> bool:
	Nav.go("menu")
	return true
