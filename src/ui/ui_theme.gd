class_name UITheme
extends RefCounted
## Römisches Erscheinungsbild: Tafeln aus hellem Marmor mit Bronzeleiste, Kopfleisten in
## pompejanischem Rot, Mäanderbänder. Texturen und Symbole erzeugt tools/art/ui.py.
##
## Es gibt zwei Themen: get_theme() für Text auf Marmor, get_dark_theme() für Text auf Rot oder
## dunklem Grund.

const INK := Color(0.15, 0.09, 0.05)          ## Text auf Marmor
const INK_DIM := Color(0.31, 0.21, 0.13)
const ACCENT := Color(0.47, 0.09, 0.06)       ## Überschriften auf Marmor
const CREAM := Color(0.98, 0.93, 0.82)        ## Text auf Rot und dunklem Grund
const CREAM_DIM := Color(0.90, 0.78, 0.62)
const GOLD := Color(0.79, 0.61, 0.31)
const GOLD_LIGHT := Color(0.97, 0.84, 0.56)
const BRONZE := Color(0.50, 0.35, 0.17)
const RED := Color(0.53, 0.15, 0.11)
const DARK := Color(0.13, 0.08, 0.06, 0.93)
const GOOD := Color(0.16, 0.36, 0.08)
const WARN := Color(0.58, 0.28, 0.01)
const BAD := Color(0.62, 0.07, 0.04)
const GOOD_LIGHT := Color(0.74, 0.92, 0.50)   ## dieselben Aussagen auf dunklem Grund
const WARN_LIGHT := Color(1.0, 0.82, 0.40)
const BAD_LIGHT := Color(1.0, 0.62, 0.50)

const UI := "res://assets/ui/"

static var _theme: Theme
static var _dark: Theme
static var title_font: FontFile
static var body_font: FontFile
static var bold_font: FontFile
static var italic_font: FontFile


static func get_theme() -> Theme:
	if _theme == null:
		_theme = _build(false)
	return _theme


static func get_dark_theme() -> Theme:
	if _dark == null:
		_dark = _build(true)
	return _dark


static func icon(name: String) -> Texture2D:
	return load(UI + "icons/%s.svg" % name)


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


## Bilderrahmen in Bronze, Gold und Rot
static func frame_box() -> StyleBoxFlat:
	var s := _box(BRONZE.darkened(0.45), GOLD, 3, 2, 0.0)
	s.shadow_color = BRONZE
	s.shadow_size = 3
	return s


## Neunteiliges Bild; die Mitte wird gekachelt, damit der Marmor nicht verzerrt.
static func _tex(file: String, border: float, margin: float, tile := false) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = load(UI + file)
	s.set_texture_margin_all(border)
	s.set_content_margin_all(margin)
	if tile:
		s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		s.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	return s


static func _button_box(file: String, mx := 14.0, my := 6.0) -> StyleBoxTexture:
	var s := _tex(file, 10.0, mx)
	s.content_margin_top = my
	s.content_margin_bottom = my
	return s


static func _build(dark: bool) -> Theme:
	title_font = load("res://assets/fonts/Cinzel.ttf")
	body_font = load("res://assets/fonts/AlegreyaSans-Regular.ttf")
	bold_font = load("res://assets/fonts/AlegreyaSans-Bold.ttf")
	italic_font = load("res://assets/fonts/AlegreyaSans-Italic.ttf")
	var ink := CREAM if dark else INK
	var dim := CREAM_DIM if dark else INK_DIM
	var head := GOLD_LIGHT if dark else ACCENT
	var t := Theme.new()
	t.default_font = body_font
	t.default_font_size = 17

	var panel: StyleBox = _box(DARK, GOLD, 1, 5, 12.0) if dark else _tex("panel.png", 28.0, 22.0, true)
	panel.content_margin_bottom += 4.0
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	var popup := _box(Color(0.85, 0.77, 0.63), BRONZE, 2, 4, 10.0)
	popup.shadow_color = Color(0, 0, 0, 0.35)
	popup.shadow_size = 8
	t.set_stylebox("panel", "PopupPanel", popup)
	t.set_stylebox("panel", "PopupMenu", popup)
	t.set_stylebox("hover", "PopupMenu", _box(Color(0.80, 0.63, 0.37), GOLD, 1, 3, 4.0))
	t.set_stylebox("embedded_border", "Window", popup)

	for c in ["Label", "RichTextLabel", "CheckBox", "TabContainer"]:
		t.set_color("font_color", c, ink)
	for c in ["Button", "OptionButton", "LineEdit", "ItemList", "PopupMenu", "MenuButton"]:
		t.set_color("font_color", c, INK)
	t.set_color("font_hover_color", "PopupMenu", ACCENT)
	t.set_color("font_disabled_color", "PopupMenu", Color(INK_DIM, 0.5))
	t.set_color("font_hover_color", "CheckBox", head)
	t.set_color("font_pressed_color", "CheckBox", ink)
	t.set_color("font_hover_pressed_color", "CheckBox", head)
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_color("font_placeholder_color", "LineEdit", Color(INK_DIM, 0.7))
	t.set_color("default_color", "RichTextLabel", ink)
	t.set_font("normal_font", "RichTextLabel", body_font)
	t.set_font("bold_font", "RichTextLabel", bold_font)
	t.set_font("italics_font", "RichTextLabel", italic_font)

	# Knöpfe aus hellem Stein; gedrückt pompejanisch rot
	for c in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", c, _button_box("button.png"))
		t.set_stylebox("hover", c, _button_box("button_hover.png"))
		t.set_stylebox("pressed", c, _button_box("button_pressed.png"))
		t.set_stylebox("hover_pressed", c, _button_box("button_pressed.png"))
		t.set_stylebox("disabled", c, _button_box("button_disabled.png"))
		t.set_stylebox("focus", c, StyleBoxEmpty.new())
		_button_colors(t, c, INK, ACCENT, CREAM)
	t.set_constant("h_separation", "Button", 8)
	t.set_constant("icon_max_width", "Button", 22)

	# Reiter
	var tab_sel := _box(Color(0.88, 0.81, 0.68), GOLD, 2, 5, 14.0)
	tab_sel.border_width_bottom = 0
	tab_sel.border_width_top = 4
	tab_sel.border_color = RED
	tab_sel.corner_radius_bottom_left = 0
	tab_sel.corner_radius_bottom_right = 0
	tab_sel.content_margin_top = 8.0
	tab_sel.content_margin_bottom = 8.0
	var tab_un := tab_sel.duplicate() as StyleBoxFlat
	tab_un.bg_color = Color(0.70, 0.60, 0.45, 0.65)
	tab_un.border_color = Color(BRONZE, 0.35)
	tab_un.border_width_top = 1
	var tab_hov := tab_un.duplicate() as StyleBoxFlat
	tab_hov.bg_color = Color(0.84, 0.74, 0.56)
	t.set_stylebox("tab_selected", "TabContainer", tab_sel)
	t.set_stylebox("tab_unselected", "TabContainer", tab_un)
	t.set_stylebox("tab_hovered", "TabContainer", tab_hov)
	t.set_stylebox("tab_focus", "TabContainer", StyleBoxEmpty.new())
	var page := _box(Color(0.88, 0.81, 0.68, 0.80), Color(BRONZE, 0.45), 1, 4, 18.0)
	page.corner_radius_top_left = 0
	t.set_stylebox("panel", "TabContainer", page)
	t.set_color("font_selected_color", "TabContainer", ACCENT)
	t.set_color("font_unselected_color", "TabContainer", INK_DIM)
	t.set_color("font_hovered_color", "TabContainer", ACCENT)
	t.set_color("icon_selected_color", "TabContainer", ACCENT)
	t.set_color("icon_unselected_color", "TabContainer", INK_DIM)
	t.set_color("icon_hovered_color", "TabContainer", ACCENT)
	t.set_constant("icon_max_width", "TabContainer", 20)
	t.set_constant("icon_separation", "TabContainer", 7)
	t.set_font("font", "TabContainer", title_font)
	t.set_font_size("font_size", "TabContainer", 14)

	# Fortschritt, Schieberegler, Eingaben
	var groove := Color(0.55, 0.45, 0.32, 0.35)
	t.set_stylebox("background", "ProgressBar", _box(groove, Color(BRONZE, 0.7), 1, 5, 0.0))
	t.set_stylebox("fill", "ProgressBar", _box(GOLD, Color(0, 0, 0, 0), 0, 5, 0.0))
	t.set_color("font_color", "ProgressBar", ink)
	t.set_stylebox("slider", "HSlider", _box(groove, Color(BRONZE, 0.7), 1, 4, 3.0))
	t.set_stylebox("grabber_area", "HSlider", _box(RED, Color(0, 0, 0, 0), 0, 4, 3.0))
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(RED.lightened(0.15), Color(0, 0, 0, 0), 0, 4, 3.0))
	var field := _box(Color(0.91, 0.85, 0.74), Color(BRONZE, 0.7), 1, 4, 9.0)
	var field_on := _box(Color(0.95, 0.90, 0.80), RED, 2, 4, 9.0)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", field_on)
	t.set_stylebox("panel", "ItemList", field)
	t.set_stylebox("selected", "ItemList", _box(RED, GOLD, 1, 3, 5.0))
	t.set_stylebox("selected_focus", "ItemList", _box(RED, GOLD, 1, 3, 5.0))
	t.set_stylebox("hovered", "ItemList", _box(Color(0.80, 0.63, 0.37, 0.6), Color(0, 0, 0, 0), 0, 3, 5.0))
	t.set_stylebox("focus", "ItemList", StyleBoxEmpty.new())
	t.set_color("font_selected_color", "ItemList", CREAM)
	t.set_color("font_hovered_color", "ItemList", INK)
	t.set_stylebox("separator", "HSeparator", _line(Color(GOLD, 0.8) if dark else Color(BRONZE, 0.45)))
	t.set_constant("separation", "HSeparator", 10)
	t.set_stylebox("panel", "TooltipPanel", _box(DARK, GOLD, 1, 5, 11.0))
	t.set_color("font_color", "TooltipLabel", CREAM)
	t.set_font_size("font_size", "TooltipLabel", 16)
	t.set_stylebox("scroll", "VScrollBar", _box(Color(0.55, 0.45, 0.32, 0.18), Color(0, 0, 0, 0), 0, 4, 3.0))
	t.set_stylebox("grabber", "VScrollBar", _box(Color(BRONZE, 0.55), Color(0, 0, 0, 0), 0, 4, 3.0))
	t.set_stylebox("grabber_highlight", "VScrollBar", _box(Color(RED, 0.85), Color(0, 0, 0, 0), 0, 4, 3.0))
	t.set_stylebox("grabber_pressed", "VScrollBar", _box(RED, Color(0, 0, 0, 0), 0, 4, 3.0))

	# Kleine Bedienelemente
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		t.set_stylebox(st, "CheckBox", StyleBoxEmpty.new())
	for n in ["checked", "radio_checked"]:
		t.set_icon(n, "CheckBox", load(UI + "check_on.png"))
		t.set_icon(n, "PopupMenu", load(UI + "check_on.png"))
	for n in ["unchecked", "radio_unchecked"]:
		t.set_icon(n, "CheckBox", load(UI + "check_off.png"))
		t.set_icon(n, "PopupMenu", load(UI + "check_off.png"))
	t.set_constant("icon_max_width", "PopupMenu", 18)
	t.set_icon("grabber", "HSlider", load(UI + "knob.png"))
	t.set_icon("grabber_highlight", "HSlider", load(UI + "knob_hover.png"))
	t.set_icon("arrow", "OptionButton", load(UI + "arrow_down.png"))
	for n in ["up", "up_hover", "up_pressed", "up_disabled"]:
		t.set_icon(n, "SpinBox", load(UI + "spin_up.png"))
	for n in ["down", "down_hover", "down_pressed", "down_disabled"]:
		t.set_icon(n, "SpinBox", load(UI + "spin_down.png"))

	# Typvarianten
	_label_variation(t, "Title", title_font, 23, head)
	_label_variation(t, "Heading", title_font, 16, head)
	_label_variation(t, "Small", body_font, 15, dim)
	_label_variation(t, "Value", bold_font, 17, ink)

	# Flache Knöpfe: Listen, Werte in der Kopfleiste
	var lift := Color(1, 1, 1, 0.14) if dark else Color(0.93, 0.85, 0.69, 0.70)
	t.set_type_variation("FlatButton", "Button")
	t.set_stylebox("normal", "FlatButton", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 5, 8.0))
	t.set_stylebox("disabled", "FlatButton", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 5, 8.0))
	t.set_stylebox("hover", "FlatButton", _box(lift, Color(GOLD, 0.8), 1, 5, 8.0))
	var chosen := _box(Color(1, 1, 1, 0.22) if dark else Color(0.90, 0.75, 0.47), GOLD_LIGHT if dark else RED, 1 if dark else 2, 5, 8.0)
	t.set_stylebox("pressed", "FlatButton", chosen)
	t.set_stylebox("hover_pressed", "FlatButton", chosen)
	_button_colors(t, "FlatButton", ink, head, GOLD_LIGHT if dark else ACCENT)
	# Kacheln mit Symbol (Bauarten, Funktionen)
	t.set_type_variation("IconButton", "Button")
	for st in [["normal", "button.png"], ["hover", "button_hover.png"], ["pressed", "button_pressed.png"], ["hover_pressed", "button_pressed.png"], ["disabled", "button_disabled.png"]]:
		t.set_stylebox(st[0], "IconButton", _button_box(st[1], 5.0, 5.0))
	_button_colors(t, "IconButton", Color(0.34, 0.14, 0.08), ACCENT, GOLD_LIGHT)
	t.set_font_size("font_size", "IconButton", 14)
	t.set_constant("icon_max_width", "IconButton", 26)
	t.set_constant("h_separation", "IconButton", 0)
	# Karten zur Auswahl
	t.set_type_variation("Card", "Button")
	t.set_stylebox("normal", "Card", _tex("panel_plain.png", 28.0, 22.0, true))
	t.set_stylebox("hover", "Card", _tex("panel.png", 28.0, 22.0, true))
	var picked := _tex("panel.png", 28.0, 22.0, true)
	picked.modulate_color = Color(1.0, 0.93, 0.76)
	t.set_stylebox("pressed", "Card", picked)
	t.set_stylebox("hover_pressed", "Card", picked)
	# Große rote Knöpfe
	t.set_type_variation("BigButton", "Button")
	t.set_font("font", "BigButton", title_font)
	t.set_font_size("font_size", "BigButton", 19)
	for st in [["normal", "button_red.png"], ["hover", "button_red_hover.png"], ["pressed", "button_pressed.png"], ["hover_pressed", "button_pressed.png"]]:
		t.set_stylebox(st[0], "BigButton", _button_box(st[1], 20.0, 8.0))
	_button_colors(t, "BigButton", CREAM, GOLD_LIGHT, GOLD_LIGHT)

	# Einträge im Hauptmenü: Schrift auf dem Titelbild, unter dem Mauszeiger ein roter Streifen
	t.set_type_variation("MenuEntry", "Button")
	t.set_font("font", "MenuEntry", title_font)
	t.set_font_size("font_size", "MenuEntry", 25)
	var plain := StyleBoxEmpty.new()
	plain.content_margin_left = 16
	var glow := StyleBoxTexture.new()
	glow.texture = _fade_strip()
	glow.content_margin_left = 30
	glow.texture_margin_left = 5
	for st in ["normal", "pressed", "disabled"]:
		t.set_stylebox(st, "MenuEntry", plain)
	for st in ["hover", "hover_pressed", "focus"]:
		t.set_stylebox(st, "MenuEntry", glow)
	_button_colors(t, "MenuEntry", CREAM, GOLD_LIGHT, GOLD_LIGHT)
	t.set_type_variation("GlassCard", "Button")
	t.set_stylebox("normal", "GlassCard", _box(Color(0.16, 0.07, 0.05, 0.72), Color(GOLD, 0.55), 1, 6, 10.0))
	for st in ["hover", "pressed", "hover_pressed", "focus"]:
		t.set_stylebox(st, "GlassCard", _box(Color(0.36, 0.11, 0.08, 0.82), GOLD_LIGHT, 2, 6, 10.0))

	t.set_type_variation("Bar", "PanelContainer")
	var bar := StyleBoxTexture.new()
	bar.texture = load(UI + "bar.png")
	bar.texture_margin_bottom = 9
	bar.texture_margin_top = 4
	bar.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	bar.content_margin_left = 14
	bar.content_margin_right = 14
	bar.content_margin_top = 5
	bar.content_margin_bottom = 14
	t.set_stylebox("panel", "Bar", bar)
	t.set_type_variation("Inset", "PanelContainer")
	t.set_stylebox("panel", "Inset", _box(Color(0.10, 0.07, 0.05), BRONZE, 2, 4, 5.0))
	return t


## Goldene Kante links, daneben ein roter Streifen, der nach rechts ausläuft
static func _fade_strip() -> Texture2D:
	var img := Image.create(256, 8, false, Image.FORMAT_RGBA8)
	for x in 256:
		var c := GOLD_LIGHT if x < 4 else Color(RED, 0.88 * (1.0 - smoothstep(20.0, 250.0, x)))
		for y in 8:
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


static func _label_variation(t: Theme, name: String, font: Font, size: int, color: Color) -> void:
	t.set_type_variation(name, "Label")
	t.set_font("font", name, font)
	t.set_font_size("font_size", name, size)
	t.set_color("font_color", name, color)


static func _button_colors(t: Theme, type: String, normal: Color, hover: Color, pressed: Color) -> void:
	for kind in ["font", "icon"]:
		t.set_color("font_color" if kind == "font" else "icon_normal_color", type, normal)
		t.set_color(kind + "_hover_color", type, hover)
		t.set_color(kind + "_pressed_color", type, pressed)
		t.set_color(kind + "_hover_pressed_color", type, pressed)
		t.set_color(kind + "_focus_color", type, normal)
		t.set_color(kind + "_disabled_color", type, Color(normal, 0.4))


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
	b.mouse_entered.connect(func():
		if not b.disabled:
			Audio.play("hover", -14.0))
	b.focus_mode = Control.FOCUS_NONE
	return b


## Kachel mit Symbol und optionaler Unterschrift
static func icon_button(icon_name: String, tip: String, cb: Callable, caption := "") -> Button:
	var b := button(caption, cb, "IconButton")
	b.icon = icon(icon_name)
	b.tooltip_text = tip
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if caption != "":
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	return b


static func symbol(icon_name: String, size: float, color: Color) -> TextureRect:
	var r := TextureRect.new()
	r.texture = icon(icon_name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(size, size)
	r.modulate = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Fenster öffnen sich mit einer kurzen Bewegung statt schlagartig.
static func appear(c: Control, from_scale := 0.96) -> void:
	c.modulate.a = 0.0
	c.scale = Vector2.ONE * from_scale
	var tw := c.create_tween().set_parallel()
	c.pivot_offset = c.size * 0.5
	tw.tween_property(c, "modulate:a", 1.0, 0.16)
	tw.tween_property(c, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Mäanderband als Zierleiste
static func meander(red := true, height := 10.0) -> TextureRect:
	var r := TextureRect.new()
	r.texture = load(UI + "meander_%s%s.png" % ["red" if red else "gold", "" if height >= 20.0 else "_small"])
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_TILE
	r.custom_minimum_size.y = height
	r.modulate.a = 0.8
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Fensterkopf: Symbol, Titel, Schließen-Knopf, darunter das Mäanderband
static func window_head(title: String, icon_name: String, on_close: Callable) -> VBoxContainer:
	var v := vbox(6)
	var h := hbox(12)
	h.add_child(symbol(icon_name, 30, ACCENT))
	h.add_child(label(title, "Title", 25))
	h.add_child(spacer())
	if on_close.is_valid():
		var x := icon_button("close", "Schließen (Esc)", on_close)
		x.custom_minimum_size = Vector2(34, 34)
		h.add_child(x)
	v.add_child(h)
	v.add_child(meander(true, 20))
	return v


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
