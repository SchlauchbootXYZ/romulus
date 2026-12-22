class_name MainMenu
extends Node
## Hauptmenü mit lebendiger Stadt im Hintergrund und Kartenauswahl.

var _bg_city: City
var _bg_view: CityView
var _drift := Vector2(18, 7)
var _acc := 0.0
var _side: PanelContainer
var _content: VBoxContainer
var _selected_map := "tiber"
var _cards: Dictionary = {}
var _maps: Dictionary = {}


func _ready() -> void:
	Audio.start_music()
	_build_background()
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var ui := Control.new()
	ui.theme = UITheme.get_dark_theme()
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)
	var rescale := func():
		var sc := Settings.effective_ui_scale()
		ui.scale = Vector2(sc, sc)
		ui.size = get_viewport().get_visible_rect().size / sc
	rescale.call()
	get_viewport().size_changed.connect(rescale)
	Settings.changed.connect(rescale)
	var shade := TextureRect.new()
	shade.texture = _gradient_tex()
	shade.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	shade.offset_right = 760
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(shade)
	_side = PanelContainer.new()
	_side.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_side.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_side.offset_left = 70
	_side.offset_top = 70
	_side.offset_bottom = -40
	ui.add_child(_side)
	_content = UITheme.vbox(14)
	_side.add_child(_content)
	var ver := UITheme.label("Romulus %s · Ein Städtebauspiel im antiken Rom" % ProjectSettings.get_setting("application/config/version", "0.1"), "Small", 13)
	ver.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.offset_left = -400
	ver.offset_top = -30
	ver.offset_right = -12
	ver.offset_bottom = -8
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	ver.add_theme_constant_override("outline_size", 4)
	ui.add_child(ver)
	_title_page()


func _build_background() -> void:
	_bg_city = City.create("tiber")
	DemoBuilder.build(_bg_city, 3, true)
	for i in Defs.TICKS_PER_MONTH * 7:
		_bg_city.step()
	_bg_view = CityView.new()
	add_child(_bg_view)
	_bg_view.setup(_bg_city)
	_bg_view.set_process_unhandled_input(false)
	_bg_view.camera.edge_scroll = false
	_bg_view.camera.set_process(false)
	var center := Vector2(40, 46)
	for b: Building in _bg_city.buildings_of_kind("market"):
		center = Vector2(b.x, b.y)
		break
	_bg_view.camera.center_on_tile(center - Vector2(6, 2))
	_bg_view.camera.zoom = Vector2(1.15, 1.15)


func _process(delta: float) -> void:
	if _bg_city == null:
		return
	_acc += delta * Defs.TICKS_PER_SECOND
	while _acc >= 1.0:
		_bg_city.step()
		_acc -= 1.0
	_bg_view.objects.tick_frac = _acc
	_bg_view.camera.position += _drift * delta
	# langsam hin und her schweben
	if fmod(Time.get_ticks_msec() / 1000.0, 60.0) < delta:
		_drift = -_drift


func _gradient_tex() -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0.17, 0.05, 0.04, 0.94), Color(0.15, 0.05, 0.04, 0.72), Color(0.12, 0.05, 0.04, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_from = Vector2(0, 0)
	t.fill_to = Vector2(1, 0)
	t.width = 256
	t.height = 4
	return t


func _clear() -> void:
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()


# ---------------------------------------------------------------- Titel
func _title_page() -> void:
	_clear()
	var title := UITheme.label("ROMULUS", "Title", 86)
	title.add_theme_color_override("font_color", UITheme.GOLD_LIGHT)
	title.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.02))
	title.add_theme_constant_override("outline_size", 10)
	_content.add_child(title)
	var sub := UITheme.label("Gründe eine Stadt am Rande des Imperiums", "", 24)
	sub.add_theme_font_override("font", UITheme.italic_font)
	sub.add_theme_color_override("font_color", UITheme.CREAM)
	_content.add_child(sub)
	var band := UITheme.meander(false, 20)
	band.custom_minimum_size.x = 480
	band.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_content.add_child(band)
	var sp := Control.new()
	sp.custom_minimum_size.y = 24
	_content.add_child(sp)
	var items := [["Neue Stadt gründen", _maps_page], ["Spiel laden", _load_page],
			["Einstellungen", _settings_page], ["Beenden", func(): get_tree().quit()]]
	if not Game.list_saves().is_empty():
		items.insert(0, ["Weiterspielen", func(): Game.load_game(Game.list_saves()[0].file)])
	for e in items:
		var b := UITheme.button(e[0], e[1], "BigButton")
		b.custom_minimum_size = Vector2(360, 54)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_content.add_child(b)


func _boxed(page: Control) -> void:
	_clear()
	var p := PanelContainer.new()
	p.theme = UITheme.get_theme()
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.add_child(page)
	_content.add_child(p)
	var back := UITheme.button("Zurück", _title_page)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_content.add_child(back)


func _load_page() -> void:
	_boxed(SaveLoadPanel.new(false))


func _settings_page() -> void:
	_boxed(SettingsPanel.new())


# ---------------------------------------------------------------- Kartenauswahl
func _maps_page() -> void:
	_clear()
	_content.add_child(UITheme.label("Wähle den Ort deiner Kolonie", "Title", 34))
	var row := UITheme.hbox(18)
	_content.add_child(row)
	_cards.clear()
	for id in Defs.map_ids_sorted():
		row.add_child(_map_card(id))
	var h := UITheme.hbox(12)
	_content.add_child(h)
	h.add_child(UITheme.button("Zurück", _title_page))
	var go := UITheme.button("Stadt gründen", func(): Game.new_game(_selected_map), "BigButton")
	go.custom_minimum_size = Vector2(260, 50)
	h.add_child(go)
	_select_map(_selected_map)


func _map_card(id: String) -> Control:
	var def: Dictionary = Defs.maps[id]
	var b := Button.new()
	b.theme = UITheme.get_theme()
	b.theme_type_variation = "Card"
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(345, 450)
	b.pressed.connect(_select_map.bind(id))
	var v := UITheme.vbox(8)
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 24
	v.offset_top = 24
	v.offset_right = -24
	v.offset_bottom = -20
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var prev := MapPreview.new()
	prev.custom_minimum_size = Vector2(300, 160)
	prev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not _maps.has(id):
		_maps[id] = MapGenerator.generate(id)
	prev.set_map(_maps[id])
	v.add_child(prev)
	var n := UITheme.label(def.name, "Heading", 22)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(n)
	var info := UITheme.label("%s · Schwierigkeit: %s · %s Dn Startkapital" % [def.region, def.difficulty, UITheme.money(int(def.start_money))], "Small")
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(info)
	var d := UITheme.label(def.desc)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(d)
	var land := 0
	var sea := 0
	for p in def.partners:
		if def.partners[p] == "land":
			land += 1
		else:
			sea += 1
	var tr := UITheme.label("Handel: %d Landrouten, %d Seerouten" % [land, sea], "Small")
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(tr)
	_cards[id] = b
	return b


func _select_map(id: String) -> void:
	_selected_map = id
	for k in _cards:
		_cards[k].set_pressed_no_signal(k == id)
