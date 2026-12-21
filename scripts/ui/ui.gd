class_name Ui
extends RefCounted
## Shared UI helpers: theme, factory functions (touch-friendly sizes), confirm dialog.

const C_BG := Color(0.05, 0.07, 0.15)
const C_PANEL := Color(0.11, 0.14, 0.27, 0.97)
const C_PANEL2 := Color(0.16, 0.2, 0.36, 1.0)
const C_GOLD := Color(0.96, 0.78, 0.27)
const C_TEXT := Color(0.94, 0.95, 0.99)
const C_DIM := Color(0.66, 0.7, 0.84)
const C_OK := Color(0.4, 0.85, 0.5)
const C_BAD := Color(0.95, 0.4, 0.4)

static var _theme: Theme


static func sb(col: Color, radius: int = 14, border: Color = Color(0, 0, 0, 0), bw: int = 0, pad: int = 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(bw)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	return s


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = load("res://assets/fonts/DejaVuSans.ttf")
	t.default_font_size = 26
	t.set_font("font", "Button", load("res://assets/fonts/DejaVuSans-Bold.ttf"))
	t.set_stylebox("normal", "Button", sb(Color(0.2, 0.27, 0.5), 14, C_GOLD.darkened(0.4), 2, 18))
	t.set_stylebox("hover", "Button", sb(Color(0.26, 0.34, 0.6), 14, C_GOLD, 2, 18))
	t.set_stylebox("pressed", "Button", sb(Color(0.34, 0.42, 0.72), 14, C_GOLD, 3, 18))
	t.set_stylebox("disabled", "Button", sb(Color(0.14, 0.16, 0.26), 14, Color(0.3, 0.3, 0.4), 1, 18))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", C_TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", C_GOLD)
	t.set_color("font_disabled_color", "Button", Color(0.5, 0.52, 0.62))
	t.set_stylebox("panel", "PanelContainer", sb(C_PANEL, 18, Color(0.35, 0.4, 0.62, 0.6), 2, 16))
	t.set_color("font_color", "Label", C_TEXT)
	# slider with a big, touch-friendly grabber
	var img := Image.create(44, 44, false, Image.FORMAT_RGBA8)
	for y in range(44):
		for x in range(44):
			var d := Vector2(x - 21.5, y - 21.5).length()
			if d <= 20.0:
				img.set_pixel(x, y, C_GOLD if d > 14.0 else Color(1, 0.93, 0.7))
	var grab := ImageTexture.create_from_image(img)
	t.set_icon("grabber", "HSlider", grab)
	t.set_icon("grabber_highlight", "HSlider", grab)
	t.set_icon("grabber_disabled", "HSlider", grab)
	t.set_stylebox("slider", "HSlider", sb(Color(0.2, 0.24, 0.4), 8, Color(0, 0, 0, 0), 0, 0))
	t.set_stylebox("grabber_area", "HSlider", sb(C_GOLD.darkened(0.2), 8, Color(0, 0, 0, 0), 0, 0))
	t.set_stylebox("grabber_area_highlight", "HSlider", sb(C_GOLD, 8, Color(0, 0, 0, 0), 0, 0))
	t.set_constant("center_grabber", "HSlider", 1)
	t.set_constant("separation", "VBoxContainer", 12)
	t.set_constant("separation", "HBoxContainer", 12)
	_theme = t
	return t


static func full(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func label(text: String, size: int = 26, color: Color = C_TEXT, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align as HorizontalAlignment
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func button(text: String, cb: Callable, min_h: int = 76, size: int = 28) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(func():
		Sfx.play("click")
		cb.call())
	return b


static func panel(inner: Control = null) -> PanelContainer:
	var p := PanelContainer.new()
	if inner:
		p.add_child(inner)
	return p


static func margin(child: Control, m: int) -> MarginContainer:
	var mc := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + side, m)
	mc.add_child(child)
	return mc


static func bg() -> ColorRect:
	var r := ColorRect.new()
	r.color = C_BG
	full(r)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func cost_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for k in ["food", "wood", "gold"]:
		if int(cost.get(k, 0)) > 0:
			parts.append("%s %d" % [Loc.t(k), int(cost[k])])
	return "  ".join(parts)


## Modal yes/no dialog above everything.
static func confirm(text: String, on_yes: Callable) -> void:
	var host: Control = Nav.main
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(760, 0)
	box.add_child(label(text, 30, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	var row := HBoxContainer.new()
	var yes := button(Loc.t("yes"), func():
		dim.queue_free()
		on_yes.call(), 76)
	var no := button(Loc.t("no"), func(): dim.queue_free(), 76)
	yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(no)
	row.add_child(yes)
	box.add_child(row)
	var p := panel(margin(box, 20))
	var center := CenterContainer.new()
	full(center)
	center.add_child(p)
	dim.add_child(center)
	dim.set_meta("is_dialog", true)
	host.add_child(dim)


static func dialog_open() -> bool:
	for c in Nav.main.get_children():
		if c.has_meta("is_dialog"):
			return true
	return false


static func close_dialog() -> void:
	for c in Nav.main.get_children():
		if c.has_meta("is_dialog"):
			c.queue_free()
