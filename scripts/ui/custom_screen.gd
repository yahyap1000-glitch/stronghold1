extends Control
## Custom battle: 2 or 3 armies, up to 200 soldiers each (600 total).

var args := {}
var factions := 2
var per_army := 100
var civs := [0, 1, 2]
var _total: Label
var _civ_buttons: Array = []
var _size_label: Label


func _ready() -> void:
	var root := VBoxContainer.new()
	Ui.full(root)
	root.add_child(Ui.label(Loc.t("custom_title"), 40, Ui.C_GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	var box := VBoxContainer.new()
	# factions
	box.add_child(Ui.label(Loc.t("factions"), 26, Ui.C_DIM))
	var fr := HBoxContainer.new()
	for n in [2, 3]:
		var b := Ui.button(str(n), func():
			factions = n
			_refresh(), 68)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fr.add_child(b)
	box.add_child(fr)
	# size slider
	_size_label = Ui.label("", 26, Ui.C_TEXT)
	box.add_child(_size_label)
	var sl := HSlider.new()
	sl.min_value = int(Cfg.data["limits"]["min_army_size"])
	sl.max_value = Cfg.max_army_size
	sl.step = 10
	sl.value = per_army
	sl.custom_minimum_size = Vector2(0, 56)
	sl.value_changed.connect(func(v):
		per_army = int(v)
		_refresh())
	box.add_child(sl)
	var quick := HBoxContainer.new()
	for n in [100, 200]:
		var qb := Ui.button(str(n), func():
			per_army = n
			sl.value = n
			_refresh(), 56, 22)
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		quick.add_child(qb)
	box.add_child(quick)
	_total = Ui.label("", 28, Ui.C_GOLD)
	box.add_child(_total)
	# civ per army
	var cr := HBoxContainer.new()
	for t in range(3):
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(Ui.label("%s %d%s" % [Loc.t("team"), t + 1, (" (" + Loc.t("you") + ")") if t == 0 else ""], 22, Cfg.team_color(t), HORIZONTAL_ALIGNMENT_CENTER))
		var cb := Ui.button("", func():
			civs[t] = (int(civs[t]) + 1) % 3
			_refresh(), 64, 22)
		_civ_buttons.append(cb)
		v.add_child(cb)
		cr.add_child(v)
	box.add_child(Ui.label(Loc.t("civ_n"), 24, Ui.C_DIM))
	box.add_child(cr)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	root.add_child(scroll)
	var bot := HBoxContainer.new()
	var back := Ui.button(Loc.t("back"), func(): Nav.go("menu"))
	var go := Ui.button(Loc.t("start_battle"), _start)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot.add_child(back)
	bot.add_child(go)
	root.add_child(bot)
	var m := Ui.margin(root, 24)
	Ui.full(m)
	add_child(m)
	_refresh()


func _refresh() -> void:
	var total := factions * per_army
	_size_label.text = "%s: %d" % [Loc.t("per_army"), per_army]
	_total.text = "%s: %d / %d" % [Loc.t("total"), total, Cfg.max_total_soldiers]
	for t in range(3):
		var c: Dictionary = Cfg.data["civilizations"][int(civs[t])]
		(_civ_buttons[t] as Button).text = c["names"][Loc.lang()]
		(_civ_buttons[t] as Button).get_parent().visible = t < factions


func _start() -> void:
	var armies := []
	for t in range(factions):
		armies.append({"civ": int(civs[t]), "size": per_army, "ai": t != 0, "diff": 1.0})
	Nav.go("battle", {"custom": {"armies": armies, "seed": randi() % 100000, "obstacles": 12}})


func on_back() -> bool:
	Nav.go("menu")
	return true
