class_name UITheme
extends RefCounted
## Römisches Erscheinungsbild der Oberfläche: dunkles Holz, Pergament, Gold und Purpur.

const INK := Color(0.96, 0.9, 0.78)
const INK_DIM := Color(0.78, 0.7, 0.58)
const GOLD := Color(0.86, 0.69, 0.36)
const GOLD_DARK := Color(0.55, 0.42, 0.2)
const PANEL := Color(0.14, 0.1, 0.075, 0.94)
const PANEL_LIGHT := Color(0.22, 0.16, 0.11, 0.96)
const RED := Color(0.64, 0.14, 0.1)
const GOOD := Color(0.55, 0.85, 0.45)
const BAD := Color(0.95, 0.42, 0.35)
const WARN := Color(0.98, 0.78, 0.35)

static var _theme: Theme
static var title_font: FontFile
static var body_font: FontFile
static var bold_font: FontFile
static var italic_font: FontFile


static func get_theme() -> Theme:
	if _theme == null:
		_theme = _build()
	return _theme


static func _box(bg: Color, border: Color, bw := 1, radius := 3, margin := 8.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = margin * 0.6
	s.content_margin_bottom = margin * 0.6
	s.anti_aliasing = true
	return s


static func _build() -> Theme:
	title_font = load("res://assets/fonts/Cinzel.ttf")
	body_font = load("res://assets/fonts/AlegreyaSans-Regular.ttf")
	bold_font = load("res://assets/fonts/AlegreyaSans-Bold.ttf")
	italic_font = load("res://assets/fonts/AlegreyaSans-Italic.ttf")
	var t := Theme.new()
	t.default_font = body_font
	t.default_font_size = 16

	var panel := _box(PANEL, GOLD_DARK, 1, 4, 10.0)
	panel.shadow_color = Color(0, 0, 0, 0.45)
	panel.shadow_size = 6
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	var popup := panel.duplicate()
	popup.border_color = GOLD
	popup.set_border_width_all(2)
	t.set_stylebox("panel", "PopupPanel", popup)
	t.set_stylebox("panel", "PopupMenu", popup)
	t.set_stylebox("embedded_border", "Window", popup)

	for c in ["Label", "RichTextLabel", "Button", "CheckBox", "OptionButton", "LineEdit", "TabContainer", "ItemList", "PopupMenu", "MenuButton"]:
		t.set_color("font_color", c, INK)
	t.set_color("default_color", "RichTextLabel", INK)
	t.set_font("normal_font", "RichTextLabel", body_font)
	t.set_font("bold_font", "RichTextLabel", bold_font)
	t.set_font("italics_font", "RichTextLabel", italic_font)

	# Knöpfe
	var bn := _box(Color(0.27, 0.19, 0.12), GOLD_DARK, 1, 3, 10.0)
	var bh := _box(Color(0.36, 0.25, 0.15), GOLD, 1, 3, 10.0)
	var bp := _box(Color(0.47, 0.13, 0.09), GOLD, 1, 3, 10.0)
	var bd := _box(Color(0.2, 0.16, 0.13, 0.7), Color(0.35, 0.3, 0.25), 1, 3, 10.0)
	var bf := _box(Color(0, 0, 0, 0), GOLD, 1, 3, 10.0)
	for c in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", c, bn)
		t.set_stylebox("hover", c, bh)
		t.set_stylebox("pressed", c, bp)
		t.set_stylebox("hover_pressed", c, bp)
		t.set_stylebox("disabled", c, bd)
		t.set_stylebox("focus", c, bf)
		t.set_color("font_hover_color", c, Color(1, 0.95, 0.82))
		t.set_color("font_pressed_color", c, Color(1, 0.93, 0.75))
		t.set_color("font_hover_pressed_color", c, Color(1, 0.93, 0.75))
		t.set_color("font_disabled_color", c, Color(0.55, 0.5, 0.44))
		t.set_color("font_focus_color", c, INK)
	t.set_constant("h_separation", "Button", 6)

	# Reiter
	var tab_sel := _box(PANEL_LIGHT, GOLD, 1, 3, 12.0)
	tab_sel.border_width_bottom = 0
	var tab_un := _box(Color(0.1, 0.075, 0.055, 0.9), GOLD_DARK, 1, 3, 12.0)
	tab_un.border_width_bottom = 0
	t.set_stylebox("tab_selected", "TabContainer", tab_sel)
	t.set_stylebox("tab_unselected", "TabContainer", tab_un)
	t.set_stylebox("tab_hovered", "TabContainer", tab_sel)
	t.set_stylebox("panel", "TabContainer", _box(PANEL_LIGHT, GOLD, 1, 3, 14.0))
	t.set_color("font_selected_color", "TabContainer", GOLD)
	t.set_color("font_unselected_color", "TabContainer", INK_DIM)
	t.set_color("font_hovered_color", "TabContainer", INK)
	t.set_font("font", "TabContainer", title_font)
	t.set_font_size("font_size", "TabContainer", 15)

	# Fortschritt, Schieberegler, Eingaben
	t.set_stylebox("background", "ProgressBar", _box(Color(0.08, 0.06, 0.05), GOLD_DARK, 1, 2, 0.0))
	t.set_stylebox("fill", "ProgressBar", _box(Color(0.7, 0.55, 0.25), Color(0, 0, 0, 0), 0, 2, 0.0))
	t.set_color("font_color", "ProgressBar", INK)
	t.set_stylebox("slider", "HSlider", _box(Color(0.08, 0.06, 0.05), GOLD_DARK, 1, 2, 2.0))
	t.set_stylebox("grabber_area", "HSlider", _box(Color(0.6, 0.45, 0.2), Color(0, 0, 0, 0), 0, 2, 2.0))
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(Color(0.8, 0.62, 0.3), Color(0, 0, 0, 0), 0, 2, 2.0))
	t.set_stylebox("normal", "LineEdit", _box(Color(0.08, 0.06, 0.05), GOLD_DARK, 1, 2, 8.0))
	t.set_stylebox("focus", "LineEdit", _box(Color(0.08, 0.06, 0.05), GOLD, 1, 2, 8.0))
	t.set_stylebox("panel", "ItemList", _box(Color(0.08, 0.06, 0.05, 0.9), GOLD_DARK, 1, 2, 6.0))
	t.set_stylebox("selected", "ItemList", _box(Color(0.47, 0.13, 0.09), GOLD, 1, 2, 4.0))
	t.set_stylebox("selected_focus", "ItemList", _box(Color(0.47, 0.13, 0.09), GOLD, 1, 2, 4.0))
	t.set_stylebox("hovered", "ItemList", _box(Color(0.3, 0.2, 0.12), GOLD_DARK, 1, 2, 4.0))
	t.set_stylebox("focus", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("separator", "HSeparator", _line(GOLD_DARK))
	t.set_constant("separation", "HSeparator", 10)
	t.set_stylebox("panel", "TooltipPanel", _box(Color(0.1, 0.075, 0.055, 0.97), GOLD, 1, 3, 8.0))
	t.set_color("font_color", "TooltipLabel", INK)
	t.set_font_size("font_size", "TooltipLabel", 15)
	t.set_stylebox("scroll", "VScrollBar", _box(Color(0.08, 0.06, 0.05, 0.6), Color(0, 0, 0, 0), 0, 3, 2.0))
	t.set_stylebox("grabber", "VScrollBar", _box(Color(0.5, 0.38, 0.2), Color(0, 0, 0, 0), 0, 3, 2.0))
	t.set_stylebox("grabber_highlight", "VScrollBar", _box(Color(0.7, 0.55, 0.28), Color(0, 0, 0, 0), 0, 3, 2.0))
	t.set_stylebox("grabber_pressed", "VScrollBar", _box(Color(0.8, 0.62, 0.3), Color(0, 0, 0, 0), 0, 3, 2.0))

	# Typvarianten
	t.set_type_variation("Title", "Label")
	t.set_font("font", "Title", title_font)
	t.set_font_size("font_size", "Title", 22)
	t.set_color("font_color", "Title", GOLD)
	t.set_type_variation("Heading", "Label")
	t.set_font("font", "Heading", title_font)
	t.set_font_size("font_size", "Heading", 16)
	t.set_color("font_color", "Heading", GOLD)
	t.set_type_variation("Small", "Label")
	t.set_font_size("font_size", "Small", 14)
	t.set_color("font_color", "Small", INK_DIM)
	t.set_type_variation("Value", "Label")
	t.set_font("font", "Value", bold_font)
	t.set_font_size("font_size", "Value", 17)
	t.set_type_variation("FlatButton", "Button")
	t.set_stylebox("normal", "FlatButton", StyleBoxEmpty.new())
	t.set_stylebox("hover", "FlatButton", _box(Color(1, 1, 1, 0.06), GOLD_DARK, 1, 3, 6.0))
	t.set_stylebox("pressed", "FlatButton", _box(Color(0.47, 0.13, 0.09, 0.8), GOLD, 1, 3, 6.0))
	t.set_stylebox("hover_pressed", "FlatButton", _box(Color(0.47, 0.13, 0.09, 0.8), GOLD, 1, 3, 6.0))
	t.set_stylebox("disabled", "FlatButton", StyleBoxEmpty.new())
	t.set_type_variation("BigButton", "Button")
	t.set_font("font", "BigButton", title_font)
	t.set_font_size("font_size", "BigButton", 20)
	t.set_type_variation("Bar", "PanelContainer")
	var bar := _box(Color(0.11, 0.08, 0.06, 0.96), GOLD_DARK, 0, 0, 10.0)
	bar.border_width_bottom = 2
	bar.border_color = GOLD_DARK
	bar.shadow_color = Color(0, 0, 0, 0.4)
	bar.shadow_size = 5
	t.set_stylebox("panel", "Bar", bar)
	t.set_type_variation("Inset", "PanelContainer")
	t.set_stylebox("panel", "Inset", _box(Color(0.07, 0.05, 0.04, 0.85), Color(0.3, 0.23, 0.15), 1, 3, 8.0))
	return t


static func _line(c: Color) -> StyleBoxLine:
	var s := StyleBoxLine.new()
	s.color = c
	s.thickness = 1
	return s


# ---------------------------------------------------------------- Bausteine
static func label(text: String, variation := "", size := 0) -> Label:
	var l := Label.new()
	l.text = text
	if variation != "":
		l.theme_type_variation = variation
	if size > 0:
		l.add_theme_font_size_override("font_size", size)
	return l


static func button(text: String, cb: Callable, variation := "") -> Button:
	var b := Button.new()
	b.text = text
	if variation != "":
		b.theme_type_variation = variation
	b.pressed.connect(func(): Audio.play("click", -6.0))
	b.pressed.connect(cb)
	b.focus_mode = Control.FOCUS_NONE
	return b


## Zahl mit passendem Wort: plural(1, "Monat", "Monate") -> "1 Monat"
static func plural(n: int, one: String, many: String) -> String:
	return "%d %s" % [n, one if n == 1 else many]


static func hbox(sep := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func vbox(sep := 6) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func thumb(key: String, size: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = Sprites.thumbnail(key)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func money(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out
