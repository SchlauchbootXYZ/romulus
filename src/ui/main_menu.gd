class_name MainMenu
extends Node
## Startbildschirm: Titelbild, Weiterspielen, Stadtgründung mit Kartenwahl, Spielstände, Einstellungen.

const LEFT := 72.0
const BAR := 92.0                    ## Höhe der Leiste am unteren Rand
const WORDMARK := 112

var _ui: Control
var _dim: ColorRect
var _logo: Label
var _page: Control
var _selected_map := "tiber"
var _cards: Dictionary = {}
var _name: LineEdit
var _creative: CheckBox


func _ready() -> void:
	Audio.start_music()
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_ui = Control.new()
	_ui.theme = StartTheme.get_theme()
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)
	_ui.add_child(TitleBackdrop.new())
	_dim = ColorRect.new()
	_dim.color = Color(StartTheme.NIGHT, 0.45)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.modulate.a = 0.0
	_ui.add_child(_dim)
	var bar := ColorRect.new()
	bar.material = StartTheme.frost()
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -BAR
	_ui.add_child(bar)
	_logo = StartTheme.wordmark(WORDMARK)
	_ui.add_child(_logo)
	_rescale()
	get_viewport().size_changed.connect(_rescale)
	Settings.changed.connect(_rescale)
	_title_page()
	_logo.modulate.a = 0.0


func _rescale() -> void:
	var sc := Settings.effective_ui_scale()
	_ui.scale = Vector2(sc, sc)
	_ui.size = get_viewport().get_visible_rect().size / sc


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cancel") and _page.name != "title":
		_title_page()
		get_viewport().set_input_as_handled()


## Wechselt die Seite: Inhalt über der Leiste, footer in der Leiste.
func _show_page(id: String, content: Control, footer: Control) -> void:
	if _page:
		_page.queue_free()
	_page = Control.new()
	_page.name = id
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.add_child(content)
	footer.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_top = -BAR
	_page.add_child(footer)
	_ui.add_child(_page)
	var home := id == "title"
	_page.modulate.a = 0.0
	var tw := create_tween().set_parallel()
	tw.tween_property(_page, "modulate:a", 1.0, 0.28)
	tw.tween_property(_dim, "modulate:a", 0.0 if home else 1.0, 0.3)
	tw.tween_property(_logo, "modulate:a", 1.0, 0.3)
	tw.tween_property(_logo, "scale", Vector2.ONE * (1.0 if home else 0.30), 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_logo, "position", Vector2(LEFT - 6.0, 52.0) if home else Vector2(LEFT, 26.0), 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------- Titel
func _title_page() -> void:
	var sub := UITheme.label("Gründe eine Stadt am Rande des Imperiums", "", 23)
	sub.position = Vector2(LEFT, 196)
	sub.add_theme_font_override("font", UITheme.bold_font)
	sub.add_theme_color_override("font_color", StartTheme.NIGHT)
	var row := UITheme.hbox(0)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	var saves := Game.list_saves()
	var first: Button = null
	if not saves.is_empty():
		first = _continue_button(saves[0])
		row.add_child(first)
	for e in [["Neue Stadt", _maps_page], ["Spiel laden", _load_page], ["Einstellungen", _settings_page],
			["Über Romulus", _about_page], ["Beenden", func(): get_tree().quit()]]:
		if e[0] == "Spiel laden" and saves.is_empty():
			continue
		var b := UITheme.button(e[0], e[1], "MenuEntry" if first else "BigButton")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.x = 140
		b.focus_mode = Control.FOCUS_ALL
		row.add_child(b)
		if first == null:
			first = b
	_show_page("title", sub, row)
	_page.add_child(_version_label())
	# Pfeiltasten und Eingabe bedienen das Menü; der Rahmen erscheint erst, wenn man sie benutzt
	first.grab_focus.call_deferred(true)


static func _version_label() -> Label:
	var ver := UITheme.label("Version %s" % ProjectSettings.get_setting("application/config/version", "0.1"), "Small", 14)
	ver.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	ver.offset_left = -300
	ver.offset_top = 20
	ver.offset_right = -26
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver.add_theme_color_override("font_color", StartTheme.NIGHT)
	return ver


## Setzt den jüngsten Spielstand fort; Vorschaubild und Stadt stehen direkt auf dem Knopf.
func _continue_button(save: Dictionary) -> Button:
	var b := UITheme.button("", func(): Game.load_game(save.file), "BigButton")
	b.custom_minimum_size.x = 390
	b.focus_mode = Control.FOCUS_ALL
	var h := UITheme.hbox(18)
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.add_child(SaveLoadPanel.preview(save, Vector2(BAR * 1.6, BAR)))
	var t := UITheme.vbox(0)
	t.alignment = BoxContainer.ALIGNMENT_CENTER
	t.add_child(UITheme.label("Weiterspielen", "Value", 21))
	var where := UITheme.label("%s · %s Einwohner" % [save.map, UITheme.money(int(save.population))], "Small", 16)
	where.add_theme_color_override("font_color", StartTheme.PAPER)
	t.add_child(where)
	h.add_child(t)
	b.add_child(h)
	_let_through(h)
	return b


static func _let_through(c: Control) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k: Node in c.find_children("*", "Control", true, false):
		(k as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE


# ---------------------------------------------------------------- Unterseiten
func _boxed(page: Control, id: String) -> void:
	var p := PanelContainer.new()
	p.material = StartTheme.frost()
	p.position = Vector2(LEFT, 104)
	p.add_child(page)
	_show_page(id, p, _footer())
	for k in page.find_children("*", "TextureRect", true, false):
		k.visible = not k.is_in_group("ornament")


## Leiste der Unterseiten: links zurück, rechts Platz für weitere Bedienelemente
func _footer() -> HBoxContainer:
	var h := UITheme.hbox(18)
	var back := UITheme.button("Zurück", _title_page, "MenuEntry")
	back.custom_minimum_size.x = 170
	back.size_flags_vertical = Control.SIZE_FILL
	h.add_child(back)
	return h


func _load_page() -> void:
	_boxed(SaveLoadPanel.new(false), "load")


func _settings_page() -> void:
	_boxed(SettingsPanel.new(), "settings")


func _about_page() -> void:
	var v := UITheme.vbox(10)
	v.add_child(UITheme.label("Über Romulus", "Title"))
	for e in [["Das Spiel", "Ein Städtebauspiel in der römischen Antike. Alle Gebäude, Figuren, Landschaften, Karten, die Musik und die Klänge sind eigens für Romulus entstanden."],
			["Technik", "Gebaut mit der Godot Engine (MIT-Lizenz). Grafiken gerendert mit Blender."],
			["Weltkarte", "Küsten und Flüsse: Natural Earth, gemeinfrei. Höhendaten: Terrain Tiles mit Daten von USGS (SRTM, GMTED2010) und NOAA (ETOPO1)."],
			["Schriften", "Cinzel und Alegreya Sans, SIL Open Font License."]]:
		v.add_child(UITheme.label(e[0], "Heading"))
		var l := UITheme.label(e[1])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 600
		v.add_child(l)
	_boxed(v, "about")


# ---------------------------------------------------------------- Stadtgründung
func _maps_page() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 80
	center.offset_bottom = -BAR
	var v := UITheme.vbox(20)
	center.add_child(v)
	v.add_child(UITheme.label("Wo soll deine Stadt entstehen?", "Title", 36))
	var row := UITheme.hbox(22)
	v.add_child(row)
	_cards.clear()
	for id in Defs.map_ids_sorted():
		row.add_child(_map_card(id))
	var h := _footer()
	h.add_child(UITheme.spacer())
	var cap := UITheme.label("Name der Stadt")
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(cap)
	_name = LineEdit.new()
	_name.max_length = 28
	_name.custom_minimum_size = Vector2(300, 48)
	_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_name.add_theme_font_size_override("font_size", 20)
	_name.text_submitted.connect(func(_t): _found())
	h.add_child(_name)
	_creative = CheckBox.new()
	_creative.text = "Kreativmodus"
	_creative.tooltip_text = "Bauen ohne Kosten, Baustoffe und Ränge. Im Spielmenü jederzeit umschaltbar."
	_creative.focus_mode = Control.FOCUS_NONE
	_creative.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_creative)
	var go := UITheme.button("Stadt gründen", _found, "BigButton")
	go.custom_minimum_size.x = 260
	h.add_child(go)
	_show_page("maps", center, h)
	_select_map(_selected_map)


func _found() -> void:
	Game.new_game(_selected_map, _name.text.strip_edges(), _creative.button_pressed)


func _map_card(id: String) -> Control:
	var def: Dictionary = Defs.maps[id]
	var b := UITheme.button("", _select_map.bind(id), "Card")
	b.material = StartTheme.frost()
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(400, 476)
	var all := UITheme.vbox(0)
	all.set_anchors_preset(Control.PRESET_FULL_RECT)
	b.add_child(all)
	var pic := TextureRect.new()
	pic.texture = load(UITheme.UI + "map_%s.jpg" % id)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.custom_minimum_size.y = 220
	all.add_child(pic)
	var mark := ColorRect.new()
	mark.name = "Mark"
	mark.custom_minimum_size.y = 4
	mark.color = StartTheme.CLAY_LIGHT
	all.add_child(mark)
	var pad := MarginContainer.new()
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 26 if side in ["left", "right"] else 20)
	all.add_child(pad)
	var v := UITheme.vbox(8)
	pad.add_child(v)
	v.add_child(UITheme.label(def.name, "Title", 27))
	v.add_child(UITheme.label("%s · %s" % [def.region, def.difficulty], "Small"))
	var d := UITheme.label(def.desc)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(d)
	var land: int = def.partners.values().count("land")
	v.add_child(UITheme.label("%s Dn · %s · %s" % [UITheme.money(int(def.start_money)), UITheme.plural(land, "Landroute", "Landrouten"),
			UITheme.plural(def.partners.size() - land, "Seeroute", "Seerouten")], "Small"))
	_let_through(all)
	_cards[id] = b
	return b


func _select_map(id: String) -> void:
	# einen eigenen Namen nicht überschreiben
	if _name.text == "" or _name.text == Defs.maps[_selected_map].city:
		_name.text = Defs.maps[id].city
	_selected_map = id
	for k in _cards:
		_cards[k].set_pressed_no_signal(k == id)
		_cards[k].find_child("Mark", true, false).color.a = 1.0 if k == id else 0.0
		create_tween().tween_property(_cards[k], "modulate", Color.WHITE if k == id else Color(0.78, 0.78, 0.78), 0.18)
