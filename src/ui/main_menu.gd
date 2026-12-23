class_name MainMenu
extends Node
## Startbildschirm: Tempelfront vor dem Titelbild, Weiterspielen, Stadtgründung mit Kartenwahl, Spielstände, Einstellungen.

const LEFT := 72.0
const BAR := 96.0                    ## Höhe der Leiste am unteren Rand der Unterseiten
const TEMPLE := Vector2(660, 880)    ## Größe des Tempels bei 900 Punkten Bildhöhe
const WALL := Rect2(136, 304, 388, 492)   ## freie Fläche der roten Wand darin

var _ui: Control
var _dim: ColorRect
var _page: Control
var _selected_map := "tiber"
var _cards: Dictionary = {}
var _name: LineEdit
var _creative: CheckBox
var _fade: Tween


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
	_rescale()
	get_viewport().size_changed.connect(_rescale)
	Settings.changed.connect(_rescale)
	_title_page()


func _rescale() -> void:
	var sc := Settings.effective_ui_scale()
	_ui.scale = Vector2(sc, sc)
	var room := get_viewport().get_visible_rect().size / sc
	if room == _ui.size:
		return
	_ui.size = room
	# der Tempel füllt die Bildhöhe und wird für jede Größe neu gesetzt, damit die Schrift scharf bleibt
	if _page and _page.name == "title":
		_title_page()
		_page.modulate.a = 1.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cancel") and _page.name != "title":
		_title_page()
		get_viewport().set_input_as_handled()


## Wechselt die Seite. footer steht auf einer roten Leiste am unteren Rand.
func _show_page(id: String, content: Control, footer: Control = null) -> void:
	if _page:
		_ui.remove_child(_page)
		_page.queue_free()
	_page = Control.new()
	_page.name = id
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.add_child(content)
	if footer:
		var bar := TextureRect.new()
		bar.texture = load(UITheme.UI + "bar.png")
		bar.flip_v = true
		bar.stretch_mode = TextureRect.STRETCH_TILE
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		bar.offset_top = -BAR
		_page.add_child(bar)
		footer.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		footer.offset_top = 9.0 - BAR
		footer.offset_left = LEFT
		footer.offset_right = -LEFT
		_page.add_child(footer)
	_ui.add_child(_page)
	_page.modulate.a = 0.0
	if _fade:
		_fade.kill()
	_fade = create_tween().set_parallel()
	_fade.tween_property(_page, "modulate:a", 1.0, 0.28)
	_fade.tween_property(_dim, "modulate:a", 0.0 if id == "title" else 1.0, 0.3)


# ---------------------------------------------------------------- Titel
## Tempelfront mit dem Namen des Spiels am Gebälk; das Menü steht auf der Wand zwischen den Säulen.
func _title_page() -> void:
	var k := minf(_ui.size.y / 900.0, _ui.size.x * 0.6 / TEMPLE.x)
	var temple := TextureRect.new()
	temple.texture = load(UITheme.UI + "temple.webp")
	temple.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	temple.mouse_filter = Control.MOUSE_FILTER_IGNORE
	temple.size = TEMPLE * k
	temple.position = Vector2(LEFT * k, _ui.size.y - temple.size.y)
	var wall := UITheme.vbox(0)
	wall.alignment = BoxContainer.ALIGNMENT_CENTER
	wall.position = WALL.position * k
	wall.size = WALL.size * k
	temple.add_child(wall)
	var saves := Game.list_saves()
	var entries := [["Neue Stadt", _maps_page], ["Spiel laden", _load_page], ["Einstellungen", _settings_page],
			["Über Romulus", _about_page], ["Beenden", func(): get_tree().quit()]]
	var first: Button
	if saves.is_empty():
		var wreath := UITheme.symbol("mood", 130 * k, Color(UITheme.GOLD, 0.85))
		wall.add_child(wreath)
		wall.add_child(_gap(14 * k))
		first = _tabula("Neue Stadt", _maps_page, k)
		entries = entries.slice(2)
	else:
		var pic := SaveLoadPanel.preview(saves[0], Vector2(236, 124) * k)
		pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		wall.add_child(pic)
		wall.add_child(_gap(8 * k))
		first = _tabula("Weiterspielen", func(): Game.load_game(saves[0].file), k,
				"%s · %s Einwohner" % [saves[0].map, UITheme.money(int(saves[0].population))])
	wall.add_child(first)
	wall.add_child(_gap(10 * k))
	for e in entries:
		var b := UITheme.button(e[0], e[1], "WallEntry")
		b.custom_minimum_size = Vector2(300, 46) * k
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.focus_mode = Control.FOCUS_ALL
		b.add_theme_font_size_override("font_size", roundi(20 * k))
		wall.add_child(b)
	_show_page("title", temple)
	_page.add_child(_version_label())
	# Pfeiltasten und Eingabe bedienen das Menü; die Hervorhebung erscheint erst, wenn man sie benutzt
	first.grab_focus(true)


static func _gap(height: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = height
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Marmortafel mit Griffen: der wichtigste Knopf, auf Wunsch mit einer kleinen zweiten Zeile
func _tabula(text: String, cb: Callable, k: float, note := "") -> Button:
	var b := UITheme.button("" if note != "" else text, cb, "Tabula")
	b.custom_minimum_size = Vector2(WALL.size.x, WALL.size.x * 0.96 / 4.2) * k
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", roundi(23 * k))
	if note != "":
		var v := UITheme.vbox(0)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		var head := UITheme.label(text, "Title", roundi(23 * k))
		head.add_theme_font_override("font", StartTheme.carved())
		var sub := UITheme.label(note, "Small", roundi(16 * k))
		for l: Label in [head, sub]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(l)
		b.add_child(v)
		_let_through(v)
	return b


static func _version_label() -> Label:
	var ver := UITheme.label("Version %s" % ProjectSettings.get_setting("application/config/version", "0.1"), "Small", 14)
	ver.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	ver.offset_left = -300
	ver.offset_top = 20
	ver.offset_right = -26
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver.add_theme_color_override("font_color", StartTheme.NIGHT)
	return ver


static func _let_through(c: Control) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k: Node in c.find_children("*", "Control", true, false):
		(k as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE


# ---------------------------------------------------------------- Unterseiten
func _boxed(page: Control, id: String) -> void:
	var p := PanelContainer.new()
	p.add_child(page)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.offset_bottom = -BAR
	center.add_child(p)
	_show_page(id, center, _footer())


## Leiste der Unterseiten: links zurück, rechts Platz für weitere Bedienelemente
func _footer() -> HBoxContainer:
	var h := UITheme.hbox(18)
	var back := UITheme.button("Zurück", _title_page)
	back.custom_minimum_size = Vector2(150, 48)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(back)
	return h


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
	center.offset_bottom = -BAR
	var v := UITheme.vbox(20)
	center.add_child(v)
	var ask := UITheme.label("Wo soll deine Stadt entstehen?", "Title", 36)
	ask.add_theme_color_override("font_color", UITheme.CREAM)
	ask.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(ask)
	var row := UITheme.hbox(22)
	v.add_child(row)
	_cards.clear()
	for id in Defs.map_ids_sorted():
		row.add_child(_map_card(id))
	var h := _footer()
	h.add_child(UITheme.spacer())
	var cap := UITheme.label("Name der Stadt")
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap.add_theme_color_override("font_color", UITheme.CREAM)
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
	for state in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		_creative.add_theme_color_override(state, UITheme.CREAM if "hover" not in state else UITheme.GOLD_LIGHT)
	_creative.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_creative)
	var go := UITheme.button("Stadt gründen", _found, "Tabula")
	go.custom_minimum_size = Vector2(310, 71)
	go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(go)
	_show_page("maps", center, h)
	_select_map(_selected_map)


func _found() -> void:
	Game.new_game(_selected_map, _name.text.strip_edges(), _creative.button_pressed)


func _map_card(id: String) -> Control:
	var def: Dictionary = Defs.maps[id]
	var b := UITheme.button("", _select_map.bind(id), "Card")
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(396, 500)
	var all := UITheme.vbox(0)
	all.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 17)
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
	mark.color = UITheme.RED
	all.add_child(mark)
	var pad := MarginContainer.new()
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 18 if side in ["left", "right"] else 14)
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
