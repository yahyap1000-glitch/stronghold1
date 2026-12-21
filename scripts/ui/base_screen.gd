extends Control
## Player base: resources, buildings, army upgrades and the campaign map.

var args := {}
var tab := 0
var _content: VBoxContainer
var _res: Label
var _inc: Label
var _collect: Button
var _acc := 0.0


func _ready() -> void:
	Sfx.play_music("music_menu")
	var root := VBoxContainer.new()
	Ui.full(root)
	var top := HBoxContainer.new()
	top.add_child(Ui.button("‹ " + Loc.t("back"), func(): Nav.go("menu"), 64, 24))
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_res = Ui.label("", 28, Ui.C_GOLD)
	_inc = Ui.label("", 20, Ui.C_DIM)
	info.add_child(_res)
	info.add_child(_inc)
	top.add_child(info)
	_collect = Ui.button(Loc.t("collect"), _on_collect, 64, 22)
	top.add_child(_collect)
	root.add_child(top)
	var tabs := HBoxContainer.new()
	for i in range(3):
		var b := Ui.button(Loc.t(["tab_base", "tab_army", "tab_campaign"][i]), func():
			tab = i
			_rebuild(), 64, 24)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(b)
	root.add_child(tabs)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_content)
	root.add_child(scroll)
	var m := Ui.margin(root, 20)
	Ui.full(m)
	add_child(m)
	if args.get("tab", -1) >= 0:
		tab = int(args["tab"])
	_refresh_header()
	_rebuild()


func _process(delta: float) -> void:
	_acc += delta
	if _acc > 1.0:
		_acc = 0.0
		_refresh_header()


func _refresh_header() -> void:
	var r: Dictionary = Save.d["res"]
	_res.text = "%s %d   %s %d   %s %d" % [Loc.t("food"), r["food"], Loc.t("wood"), r["wood"], Loc.t("gold"), r["gold"]]
	var inc := Save.income_per_min()
	_inc.text = "%s: %s %.0f  %s %.0f  %s %.0f" % [Loc.t("income_min"), Loc.t("food"), inc["food"], Loc.t("wood"), inc["wood"], Loc.t("gold"), inc["gold"]]
	var pend := Save.pending_income()
	var total := int(pend["food"]) + int(pend["wood"]) + int(pend["gold"])
	_collect.disabled = total <= 0
	_collect.text = "%s (%d)" % [Loc.t("collect"), total]


func _on_collect() -> void:
	var g := Save.collect_income()
	Nav.toast("%s: %s" % [Loc.t("collected"), Ui.cost_text(g)])
	_refresh_header()
	_rebuild()


func _clear() -> void:
	for c in _content.get_children():
		c.queue_free()


func _rebuild() -> void:
	_clear()
	match tab:
		0: _build_buildings()
		1: _build_army()
		2: _build_campaign()
	_refresh_header()


func _cost_label(cost: Dictionary) -> Label:
	var ok := Save.can_afford(cost)
	return Ui.label(Ui.cost_text(cost), 22, Ui.C_OK if ok else Ui.C_BAD)


func _row(title: String, sub: String, level_text: String, cost: Dictionary, btn_text: String, enabled: bool, cb: Callable) -> void:
	var h := HBoxContainer.new()
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	v.add_child(Ui.label("%s   [%s]" % [title, level_text], 28, Ui.C_GOLD))
	v.add_child(Ui.label(sub, 20, Ui.C_DIM))
	if not cost.is_empty():
		v.add_child(_cost_label(cost))
	h.add_child(v)
	var b := Ui.button(btn_text, cb, 76, 24)
	b.custom_minimum_size.x = 190
	b.disabled = not enabled
	h.add_child(b)
	_content.add_child(Ui.panel(Ui.margin(h, 8)))


func _build_buildings() -> void:
	var lang := Loc.lang()
	for id in Cfg.data["buildings"].keys():
		var def: Dictionary = Cfg.data["buildings"][id]
		var lvl := Save.building_level(id)
		var maxed := lvl >= int(def["max"])
		var cost := {} if maxed else Cfg.building_cost(id, lvl)
		var sub: String = def["desc"][lang]
		if id == "barracks":
			sub += "  (%s %d/%d)" % [Loc.t("army_size"), Save.army_capacity(), Cfg.max_army_size]
		var btn := Loc.t("max") if maxed else (Loc.t("build") if lvl == 0 else Loc.t("upgrade"))
		_row(def["names"][lang], sub, "%s %d/%d" % [Loc.t("level"), lvl, def["max"]], cost, btn, (not maxed) and Save.can_afford(cost), func():
			if Save.try_upgrade_building(id):
				Nav.toast("✔ " + def["names"][lang])
				_rebuild())


func _build_army() -> void:
	var lang := Loc.lang()
	var head := Ui.label("%s: %d / %d     Forge: %d" % [Loc.t("army_size"), Save.army_capacity(), Cfg.max_army_size, Save.building_level("forge")], 28, Ui.C_TEXT)
	_content.add_child(Ui.panel(Ui.margin(head, 10)))
	for id in Cfg.data["upgrades"].keys():
		var def: Dictionary = Cfg.data["upgrades"][id]
		var lvl := Save.upgrade_level(id)
		var maxed := lvl >= int(def["max"])
		var forge_locked := lvl >= Save.upgrade_cap() and not maxed
		var cost := {} if (maxed or forge_locked) else Cfg.upgrade_cost(id, lvl)
		var sub := Loc.t("need_forge") if forge_locked else ""
		var btn := Loc.t("max") if maxed else Loc.t("upgrade")
		_row(def["names"][lang], sub, "%s %d/%d" % [Loc.t("level"), lvl, def["max"]], cost, btn, (not maxed) and (not forge_locked) and Save.can_afford(cost), func():
			if Save.try_upgrade_army(id):
				Nav.toast("✔ " + def["names"][lang])
				_rebuild())


func _build_campaign() -> void:
	var lang := Loc.lang()
	var unlocked := int(Save.d["campaign"]["unlocked"])
	var civ_i := int(Save.d["civ"])
	for m in Cfg.data["missions"]:
		var id := int(m["id"])
		var stars := int(Save.d["campaign"]["stars"].get(str(id), 0))
		var enemies: Array[String] = []
		var tot := 0
		for e in m["enemy"]:
			enemies.append("%s ×%d" % [Cfg.data["civilizations"][int(e["civ"])]["names"][lang], int(e["size"])])
			tot += int(e["size"])
		var star_txt := "★".repeat(stars) + "☆".repeat(3 - stars)
		var reward := Ui.cost_text(m["reward"])
		var sub := "%s: %s   |   %s: %d   |   %s: %s" % [Loc.t("enemies"), ", ".join(enemies), Loc.t("recommended"), int(m["army"]), Loc.t("reward"), reward]
		var is_locked := id > unlocked
		var h := HBoxContainer.new()
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 4)
		v.add_child(Ui.label("%s %d — %s   %s" % [Loc.t("mission"), id, m["name"][lang], star_txt], 28, Ui.C_GOLD if not is_locked else Ui.C_DIM))
		v.add_child(Ui.label(sub, 20, Ui.C_DIM))
		if Save.army_capacity() < int(m["army"]) and not is_locked:
			v.add_child(Ui.label("⚠ " + Loc.t("small_army"), 20, Ui.C_BAD))
		h.add_child(v)
		var b := Ui.button(Loc.t("locked") if is_locked else Loc.t("start_battle"), func(): Nav.go("battle", {"mission": id}), 76, 24)
		b.custom_minimum_size.x = 190
		b.disabled = is_locked
		h.add_child(b)
		_content.add_child(Ui.panel(Ui.margin(h, 8)))
	if civ_i < 0:
		Nav.go("civ")


func on_back() -> bool:
	Nav.go("menu")
	return true
