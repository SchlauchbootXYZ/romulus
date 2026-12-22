class_name MainMenu
extends Node
## Startbildschirm: Titelbild, Weiterspielen, Stadtgründung mit Kartenwahl, Spielstände, Einstellungen.

const LEFT := 84.0

var _ui: Control
var _shade: TextureRect
var _dim: ColorRect
var _logo: TextureRect
var _page: Control
var _selected_map := "tiber"
var _cards: Dictionary = {}
var _name: LineEdit


func _ready() -> void:
	Audio.start_music()
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_ui = Control.new()
	_ui.theme = UITheme.get_dark_theme()
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)
	_ui.add_child(TitleBackdrop.new())
	_shade = TextureRect.new()
	_shade.texture = _gradient([Color(0.09, 0.035, 0.03, 0.93), Color(0.10, 0.04, 0.03, 0.66), Color(0.10, 0.04, 0.03, 0.0)])
	_shade.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_shade.offset_right = 900
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_shade)
	_dim = ColorRect.new()
	_dim.color = Color(0.07, 0.03, 0.025, 0.72)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.modulate.a = 0.0
	_ui.add_child(_dim)
	_logo = TextureRect.new()
	_logo.texture = load(UITheme.UI + "logo.png")
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_logo)
	var ver := UITheme.label("Version %s" % ProjectSettings.get_setting("application/config/version", "0.1"), "Small", 14)
	ver.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.offset_left = -300
	ver.offset_top = -34
	ver.offset_right = -20
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	ver.add_theme_constant_override("outline_size", 4)
	_ui.add_child(ver)
	_rescale()
	get_viewport().size_changed.connect(_rescale)
	Settings.changed.connect(_rescale)
	_title_page()
	_logo.modulate.a = 0.0


func _rescale() -> void:
	var sc := Settings.effective_ui_scale()
	_ui.scale = Vector2(sc, sc)
	_ui.size = get_viewport().get_visible_rect().size / sc


static func _gradient(colors: Array) -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray(colors)
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_to = Vector2(1, 0)
	t.width = 256
	t.height = 4
	return t


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cancel") and _page.name != "title":
		_title_page()
		get_viewport().set_input_as_handled()


## Wechselt die Seite; die neue gleitet von links herein.
func _show_page(page: Control, id: String, logo_width: float, dim: float) -> void:
	if _page:
		_page.queue_free()
	_page = page
	page.name = id
	_ui.add_child(page)
	page.modulate.a = 0.0
	var tw := create_tween().set_parallel()
	tw.tween_property(page, "modulate:a", 1.0, 0.28)
	tw.tween_property(_dim, "modulate:a", dim, 0.3)
	# auf niedrigen Bildschirmen braucht die Stadtgründung den Platz des Schriftzugs
	tw.tween_property(_logo, "modulate:a", 0.0 if id == "maps" and _ui.size.y < 860.0 else 1.0, 0.3)
	tw.tween_property(_logo, "size", Vector2(logo_width, logo_width * 0.28), 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_logo, "position", Vector2(LEFT - 8, 58.0 if logo_width > 400 else 30.0), 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------- Titel
func _title_page() -> void:
	var v := UITheme.vbox(4)
	v.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	v.offset_left = LEFT
	v.offset_top = 252 if Game.list_saves().is_empty() else 236
	v.offset_right = LEFT + 440
	var sub := UITheme.label("Gründe eine Stadt am Rande des Imperiums", "", 22)
	sub.add_theme_font_override("font", UITheme.italic_font)
	sub.add_theme_color_override("font_color", UITheme.CREAM)
	v.add_child(sub)
	v.add_child(_gap(14))
	var saves := Game.list_saves()
	if not saves.is_empty():
		v.add_child(_continue_card(saves[0]))
		v.add_child(_gap(10))
	var first: Button = null
	for e in [["Neue Stadt gründen", _maps_page], ["Spiel laden", _load_page], ["Einstellungen", _settings_page],
			["Über Romulus", _about_page], ["Beenden", func(): get_tree().quit()]]:
		if e[0] == "Spiel laden" and saves.is_empty():
			continue
		var b := UITheme.button(e[0], e[1], "MenuEntry")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(430, 50)
		b.focus_mode = Control.FOCUS_ALL
		v.add_child(b)
		if first == null:
			first = b
	_show_page(v, "title", 560, 0.0)
	# Pfeiltasten und Eingabe bedienen das Menü; der Rahmen erscheint erst, wenn man sie benutzt
	first.grab_focus.call_deferred(true)


static func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c


func _continue_card(save: Dictionary) -> Control:
	var b := UITheme.button("", func(): Game.load_game(save.file), "GlassCard")
	b.custom_minimum_size = Vector2(430, 112)
	b.focus_mode = Control.FOCUS_ALL
	var h := UITheme.hbox(16)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(SaveLoadPanel.preview(save, Vector2(164, 92)))
	var t := UITheme.vbox(0)
	t.alignment = BoxContainer.ALIGNMENT_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_child(UITheme.label("Weiterspielen", "Title", 22))
	t.add_child(UITheme.label(save.map, "Value", 17))
	t.add_child(UITheme.label("%s Einwohner · %s" % [UITheme.money(int(save.population)), save.date], "Small", 14))
	for l: Label in t.get_children():
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(t)
	b.add_child(h)
	return b


# ---------------------------------------------------------------- Unterseiten
func _boxed(page: Control, id: String) -> void:
	var v := UITheme.vbox(14)
	v.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	v.offset_left = LEFT
	v.offset_top = 140
	var p := PanelContainer.new()
	p.theme = UITheme.get_theme()
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.add_child(page)
	v.add_child(p)
	v.add_child(_back_button())
	_show_page(v, id, 330, 0.55)


func _back_button() -> Button:
	var back := UITheme.button("Zurück", _title_page)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.custom_minimum_size = Vector2(130, 42)
	return back


func _load_page() -> void:
	_boxed(SaveLoadPanel.new(false), "load")


func _settings_page() -> void:
	_boxed(SettingsPanel.new(), "settings")


func _about_page() -> void:
	var v := UITheme.vbox(10)
	v.add_child(UITheme.label("Über Romulus", "Title", 26))
	v.add_child(UITheme.meander(true, 20))
	for e in [["Das Spiel", "Ein Städtebauspiel in der römischen Antike. Alle Gebäude, Figuren, Landschaften, Karten, die Musik und die Klänge sind eigens für Romulus entstanden."],
			["Technik", "Gebaut mit der Godot Engine (MIT-Lizenz). Grafiken gerendert mit Blender."],
			["Weltkarte", "Küsten und Flüsse: Natural Earth, gemeinfrei. Höhendaten: Terrain Tiles mit Daten von USGS (SRTM, GMTED2010) und NOAA (ETOPO1)."],
			["Schriften", "Cinzel und Alegreya Sans, SIL Open Font License."]]:
		v.add_child(UITheme.label(e[0], "Heading", 17))
		var l := UITheme.label(e[1])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 600
		v.add_child(l)
	_boxed(v, "about")


# ---------------------------------------------------------------- Stadtgründung
func _maps_page() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 96
	var v := UITheme.vbox(16)
	center.add_child(v)
	var head := UITheme.label("Wähle den Ort deiner Kolonie", "Title", 34)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var row := UITheme.hbox(22)
	v.add_child(row)
	_cards.clear()
	for id in Defs.map_ids_sorted():
		row.add_child(_map_card(id))
	var h := UITheme.hbox(14)
	v.add_child(h)
	h.add_child(_back_button())
	h.add_child(UITheme.spacer())
	var cap := UITheme.label("Name der Stadt")
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(cap)
	_name = LineEdit.new()
	_name.max_length = 28
	_name.custom_minimum_size = Vector2(300, 48)
	_name.add_theme_font_size_override("font_size", 19)
	_name.text_submitted.connect(func(_t): _found())
	h.add_child(_name)
	var go := UITheme.button("Stadt gründen", _found, "BigButton")
	go.custom_minimum_size = Vector2(250, 50)
	h.add_child(go)
	_show_page(center, "maps", 330, 1.0)
	_select_map(_selected_map)


func _found() -> void:
	Game.new_game(_selected_map, _name.text.strip_edges())


func _map_card(id: String) -> Control:
	var def: Dictionary = Defs.maps[id]
	var b := UITheme.button("", _select_map.bind(id), "Card")
	b.theme = UITheme.get_theme()
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(400, 486)
	var v := UITheme.vbox(8)
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 28
	v.offset_top = 28
	v.offset_right = -28
	v.offset_bottom = -30
	b.add_child(v)
	var frame := PanelContainer.new()
	frame.theme_type_variation = "Inset"
	v.add_child(frame)
	var pic := TextureRect.new()
	pic.texture = load(UITheme.UI + "map_%s.jpg" % id)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.custom_minimum_size = Vector2(330, 188)
	frame.add_child(pic)
	v.add_child(UITheme.label(def.name, "Title", 24))
	var line := UITheme.hbox(6)
	line.add_child(UITheme.label("%s · %s" % [def.region, def.difficulty], "Small", 16))
	line.add_child(UITheme.spacer())
	for i in 3:
		line.add_child(UITheme.symbol("gods", 18, UITheme.ACCENT if i <= int(def.order) else Color(UITheme.BRONZE, 0.3)))
	v.add_child(line)
	v.add_child(HSeparator.new())
	var d := UITheme.label(def.desc)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(d)
	var land: int = def.partners.values().count("land")
	var facts := UITheme.hbox(7)
	for f in [["money", "%s Dn" % UITheme.money(int(def.start_money))], ["roads", UITheme.plural(land, "Landroute", "Landrouten")],
			["world", UITheme.plural(def.partners.size() - land, "Seeroute", "Seerouten")]]:
		facts.add_child(UITheme.symbol(f[0], 18, UITheme.ACCENT))
		facts.add_child(UITheme.label(f[1] + " ", "Small", 15))
	v.add_child(facts)
	for c: Node in v.find_children("*", "Control", true, false) + [v]:
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cards[id] = b
	return b


func _select_map(id: String) -> void:
	# einen eigenen Namen nicht überschreiben
	if _name.text == "" or _name.text == Defs.maps[_selected_map].city:
		_name.text = Defs.maps[id].city
	_selected_map = id
	for k in _cards:
		_cards[k].set_pressed_no_signal(k == id)
		create_tween().tween_property(_cards[k], "modulate", Color.WHITE if k == id else Color(0.72, 0.69, 0.66), 0.18)
