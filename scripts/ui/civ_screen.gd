extends Control
## Civilization selection (Egyptians / Romans / Persians).

var args := {}


func _ready() -> void:
	var root := VBoxContainer.new()
	Ui.full(root)
	root.add_child(Ui.label(Loc.t("choose_civ"), 40, Ui.C_GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var atlas: Texture2D = load("res://assets/sprites/soldiers_64.png")
	var lang := Loc.lang()
	for i in range(3):
		var c: Dictionary = Cfg.data["civilizations"][i]
		var v := VBoxContainer.new()
		var title := Ui.label(c["names"][lang], 34, Color.html(c["color"]), HORIZONTAL_ALIGNMENT_CENTER)
		v.add_child(title)
		var sprites := HBoxContainer.new()
		sprites.alignment = BoxContainer.ALIGNMENT_CENTER
		for ut in range(3):
			var at := AtlasTexture.new()
			at.atlas = atlas
			at.region = Rect2(1 * 64, (i * 3 + ut) * 64, 64, 64)
			var tr := TextureRect.new()
			tr.texture = at
			tr.custom_minimum_size = Vector2(96, 96)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			sprites.add_child(tr)
		v.add_child(sprites)
		v.add_child(Ui.label(c["desc"][lang], 22, Ui.C_DIM, HORIZONTAL_ALIGNMENT_CENTER))
		for ut in range(3):
			v.add_child(Ui.label("• " + c["unit_names"][lang][ut], 22, Ui.C_TEXT, HORIZONTAL_ALIGNMENT_CENTER))
		var chosen := int(Save.d["civ"]) == i
		var b := Ui.button(Loc.t("selected") if chosen else Loc.t("select"), func(): _choose(i))
		v.add_child(b)
		var p := Ui.panel(Ui.margin(v, 10))
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(p)
	root.add_child(row)
	root.add_child(Ui.button(Loc.t("back"), func(): Nav.go("menu"), 64))
	add_child(Ui.margin(root, 24))
	Ui.full(get_child(get_child_count() - 1))


func _choose(i: int) -> void:
	Save.d["civ"] = i
	Save.d["last_collect"] = Time.get_unix_time_from_system()
	Save.save_now()
	Nav.go("base")


func on_back() -> bool:
	Nav.go("menu")
	return true
