extends Control
## Main menu. Back (Android) is NOT handled here, so Nav asks for a double press to exit.

var args := {}


func _ready() -> void:
	Sfx.play_music("music_menu")
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(640, 0)
	var logo := TextureRect.new()
	logo.texture = load("res://assets/ui/icon_192.png")
	logo.custom_minimum_size = Vector2(150, 150)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	col.add_child(logo)
	col.add_child(Ui.label(Loc.t("title"), 52, Ui.C_GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	col.add_child(Ui.label(Loc.t("about"), 22, Ui.C_DIM, HORIZONTAL_ALIGNMENT_CENTER))
	var has_civ := int(Save.d["civ"]) >= 0
	col.add_child(Ui.button(Loc.t("continue") if has_civ else Loc.t("new_game"), _on_continue))
	if has_civ:
		col.add_child(Ui.button(Loc.t("new_game"), func(): Nav.go("civ")))
	col.add_child(Ui.button(Loc.t("custom"), func(): Nav.go("custom")))
	col.add_child(Ui.button(Loc.t("settings"), func(): Nav.go("settings")))
	col.add_child(Ui.button(Loc.t("quit"), func(): Ui.confirm(Loc.t("quit_confirm"), func():
		Save.save_now()
		get_tree().quit())))
	var center := CenterContainer.new()
	Ui.full(center)
	center.add_child(col)
	add_child(center)


func _on_continue() -> void:
	if int(Save.d["civ"]) < 0:
		Nav.go("civ")
	else:
		Nav.go("base")


func on_back() -> bool:
	if Ui.dialog_open():
		Ui.close_dialog()
		return true
	return false
