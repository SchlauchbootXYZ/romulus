class_name Hud
extends CanvasLayer
## Oberfläche im Spiel: Kopfleiste, Baumenü, Minikarte, Infofenster, Meldungen.

const CATEGORY_ICON := {
	"housing": "house_pleb_4_0", "roads": "", "food": "farm_wheat_4", "industry": "pottery",
	"storage": "warehouse", "water_health": "well", "religion": "temple_jupiter", "culture": "theater",
	"admin": "forum", "decoration": "statue",
}
const LOCKED_INK := Color(0.50, 0.48, 0.45)
const SURFACES := ["road", "path", "plaza"]
const SPEED_LABELS := ["II", "1×", "2×", "4×", "8×"]

var screen: GameScreen
var city: City
var view: CityView
var root: Control

var _money: Label
var _pop: Label
var _mood: Label
var _jobs: Label
var _date: Label
var _rank: Label
var _speed_buttons: Array = []
var _cat_buttons: Dictionary = {}
var _build_list: VBoxContainer
var _build_title: Label
static var _locked_mat: ShaderMaterial
var _tool_group := ButtonGroup.new()
var _category := "housing"
var _hint: Label
var _status: Label
var _overlay_btn: OptionButton
var info: InfoPanel
var messages: MessageFeed
var minimap: Minimap
var advisors: AdvisorWindow
var world: WorldMap
var menu: GameMenu
var _stat_timer := 0.0


func setup(s: GameScreen) -> void:
	screen = s
	city = s.city
	view = s.view
	layer = 10
	root = Control.new()
	root.theme = UITheme.get_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_apply_scale()
	_build_top_bar()
	_build_side_panel()
	info = InfoPanel.new()
	root.add_child(info)
	info.setup(self)
	messages = MessageFeed.new()
	root.add_child(messages)
	messages.setup(self)
	_hint = UITheme.label("", "Value")
	_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_hint.add_theme_constant_override("outline_size", 5)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hint)
	_status = UITheme.label("", "Small")
	_status.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_status.add_theme_constant_override("outline_size", 4)
	_status.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_status.offset_left = 12
	_status.offset_top = -26
	_status.offset_bottom = -6
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_status)
	advisors = AdvisorWindow.new()
	root.add_child(advisors)
	advisors.setup(self)
	world = WorldMap.new()
	root.add_child(world)
	world.setup(self)
	menu = GameMenu.new()
	root.add_child(menu)
	menu.setup(self)
	view.placement_hint.connect(_on_hint)
	view.tool_changed.connect(_on_tool_changed)
	view.building_clicked.connect(func(b): info.show_building(b))
	view.hover_changed.connect(_on_hover)
	city.message.connect(messages.add)
	city.rank_changed.connect(func(_r): _fill_build_list())
	Game.speed_changed.connect(func(_s): _update_speed_buttons())
	_select_category("housing")
	_update_stats()
	_update_speed_buttons()


func _apply_scale() -> void:
	_rescale()
	get_viewport().size_changed.connect(_rescale)
	Settings.changed.connect(_rescale)


func _rescale() -> void:
	var sc := Settings.effective_ui_scale()
	root.scale = Vector2(sc, sc)
	root.size = root.get_viewport_rect().size / sc


func is_modal_open() -> bool:
	return (advisors and advisors.visible) or (world and world.visible) or (menu and menu.visible)


# ================================================================ Kopfleiste
func _build_top_bar() -> void:
	var bar := PanelContainer.new()
	bar.theme_type_variation = "Bar"
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = 46
	root.add_child(bar)
	var h := UITheme.hbox(18)
	bar.add_child(h)
	var title := UITheme.vbox(0)
	var name := UITheme.label(Defs.maps[city.map_id].name, "Heading")
	title.add_child(name)
	_rank = UITheme.label("", "Small")
	title.add_child(_rank)
	h.add_child(title)
	h.add_child(UITheme.spacer())
	_money = _stat(h, "Denare", "Stadtkasse in Denaren. Klick: Finanzen", "finance")
	_pop = _stat(h, "Einwohner", "Bevölkerung. Klick: Bevölkerung", "population")
	_mood = _stat(h, "Stimmung", "Zufriedenheit der Bürger. Klick: Übersicht", "overview")
	_jobs = _stat(h, "Arbeit", "Arbeitslosigkeit. Klick: Arbeit", "labor")
	h.add_child(UITheme.spacer())
	_date = UITheme.label("", "Heading")
	_date.custom_minimum_size.x = 190
	_date.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(_date)
	var sp := UITheme.hbox(2)
	for i in Game.SPEEDS.size():
		var b := UITheme.button(SPEED_LABELS[i], Game.set_speed.bind(i), "FlatButton")
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(38, 30)
		b.tooltip_text = "Pause (Leertaste)" if i == 0 else "Tempo %s (+/−)" % SPEED_LABELS[i]
		sp.add_child(b)
		_speed_buttons.append(b)
	h.add_child(sp)
	var mb := UITheme.button("☰", func(): menu.open())
	mb.tooltip_text = "Menü (Esc)"
	mb.custom_minimum_size = Vector2(40, 30)
	h.add_child(mb)


func _stat(parent: Control, caption: String, tip: String, tab: String) -> Label:
	var b := Button.new()
	b.theme_type_variation = "FlatButton"
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(118, 38)
	b.pressed.connect(func(): advisors.open(tab))
	var v := UITheme.vbox(-4)
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var c := UITheme.label(caption.to_upper(), "Small", 11)
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(c)
	var l := UITheme.label("", "Value")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	b.add_child(v)
	parent.add_child(b)
	return l


func _update_speed_buttons() -> void:
	for i in _speed_buttons.size():
		_speed_buttons[i].set_pressed_no_signal(i == Game.speed_index)


func _update_stats() -> void:
	_money.text = UITheme.money(city.treasury)
	_money.add_theme_color_override("font_color", UITheme.BAD if city.treasury < 0 else UITheme.INK)
	_pop.text = UITheme.money(city.population)
	var m := city.sentiment
	_mood.text = "begeistert" if m >= 80 else "zufrieden" if m >= 60 else "gelassen" if m >= 45 else "unruhig" if m >= 30 else "wütend"
	_mood.add_theme_color_override("font_color", UITheme.GOOD if m >= 60 else UITheme.INK if m >= 45 else UITheme.WARN if m >= 30 else UITheme.BAD)
	var u := city.unemployment_percent()
	var missing := 0
	for c in city.labor_need:
		missing += int(city.labor_need[c]) - int(city.labor_have[c])
	if missing > 0 and u < 1.0:
		_jobs.text = "%d fehlen" % missing
		_jobs.add_theme_color_override("font_color", UITheme.WARN)
	else:
		_jobs.text = "%d %% frei" % roundi(u)
		_jobs.add_theme_color_override("font_color", UITheme.BAD if u > 15 else UITheme.INK)
	_date.text = city.date_text()
	_rank.text = Defs.ranks[city.rank].name


func _process(delta: float) -> void:
	view.camera.locked = is_modal_open()
	_stat_timer -= delta
	if _stat_timer <= 0.0:
		_stat_timer = 0.25
		_update_stats()
	if _hint.visible:
		var mp := root.get_local_mouse_position()
		_hint.position = mp + Vector2(18, 14)


# ================================================================ Baumenü
func _build_side_panel() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -268
	panel.offset_top = 52
	panel.offset_right = -6
	panel.offset_bottom = -6
	root.add_child(panel)
	var v := UITheme.vbox(8)
	panel.add_child(v)
	minimap = Minimap.new()
	minimap.custom_minimum_size = Vector2(244, 126)
	v.add_child(minimap)
	minimap.setup(city, view)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	v.add_child(grid)
	var group := ButtonGroup.new()
	for cat in Defs.BUILD_CATEGORIES:
		var b := Button.new()
		b.theme_type_variation = "FlatButton"
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(46, 42)
		b.tooltip_text = Defs.BUILD_CATEGORY_NAMES[cat]
		var key: String = CATEGORY_ICON[cat]
		var icon: Control
		if key == "":
			icon = _icon_rect(_surface_icon("road"), Vector2.ZERO)
		else:
			icon = UITheme.thumb(key, Vector2(40, 36))
		icon.set_anchors_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = 3
		icon.offset_top = 3
		icon.offset_right = -3
		icon.offset_bottom = -3
		b.add_child(icon)
		b.pressed.connect(_select_category.bind(cat))
		grid.add_child(b)
		_cat_buttons[cat] = b
	_build_title = UITheme.label("", "Heading")
	v.add_child(_build_title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_build_list = UITheme.vbox(3)
	_build_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_build_list)
	v.add_child(HSeparator.new())
	var tools := UITheme.hbox(4)
	var demolish := UITheme.button("Abriss", func(): view.set_tool("demolish" if view.tool != "demolish" else ""))
	demolish.tooltip_text = "Gebäude abreißen, Straßen entfernen, Bäume roden (Entf)"
	demolish.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(demolish)
	_overlay_btn = OptionButton.new()
	_overlay_btn.focus_mode = Control.FOCUS_NONE
	_overlay_btn.tooltip_text = "Überlagerung (Tab)"
	_overlay_btn.add_item("Ohne Overlay")
	for k in Overlays.KINDS:
		_overlay_btn.add_item(Overlays.NAMES[k])
	_overlay_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_overlay_btn.item_selected.connect(func(i): view.set_overlay("" if i == 0 else Overlays.KINDS[i - 1]))
	tools.add_child(_overlay_btn)
	view.overlay_changed.connect(func(kind: String):
		_overlay_btn.select(Overlays.KINDS.find(kind) + 1))
	v.add_child(tools)
	var nav := UITheme.hbox(4)
	var adv := UITheme.button("Berater", func(): advisors.open("overview"))
	adv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	adv.tooltip_text = "Übersicht über Arbeit, Finanzen, Versorgung und Götter"
	nav.add_child(adv)
	var wm := UITheme.button("Weltkarte", func(): world.open())
	wm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wm.tooltip_text = "Handel mit den Städten des Mittelmeers (M)"
	nav.add_child(wm)
	v.add_child(nav)


## Kleines Bild eines Wegebelags als Raute (Straße, Feldweg oder Platz)
static func _surface_icon(kind: String) -> Texture2D:
	const W := 128
	const H := 64
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		for x in W:
			var a := (x - W * 0.5 + 0.5) / (W * 0.5)
			var b := (y + 0.5) / (H * 0.5)
			var u := (a + b) * 0.5
			var v := (b - a) * 0.5
			if u < 0.0 or v < 0.0 or u > 1.0 or v > 1.0:
				continue
			var grain := float(absi((x * 73856093) ^ (y * 19349663)) % 100) / 100.0
			var c: Color
			match kind:
				"plaza":
					var d := absf(u - 0.5) + absf(v - 0.5)
					var edge := minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
					var seam := minf(fmod(u * 5.0, 1.0), fmod(v * 5.0, 1.0)) < 0.12
					c = Color(0.84, 0.76, 0.62).darkened(0.25 if seam else grain * 0.08)
					if d < 0.2 or (edge > 0.04 and edge < 0.1):
						c = Color(0.68, 0.40, 0.28).darkened(grain * 0.1)
				"path":
					var off := absf(v - 0.5 + sin(u * 9.0) * 0.02)
					if off > 0.3 + grain * 0.06:
						c = Color(0.42, 0.47, 0.21).darkened(grain * 0.25)
					elif absf(off - 0.14) < 0.045:
						c = Color(0.42, 0.30, 0.18).darkened(grain * 0.12)
					elif off < 0.05 and grain > 0.45:
						c = Color(0.45, 0.48, 0.22)
					else:
						c = Color(0.64, 0.48, 0.31).darkened(grain * 0.12)
				_:
					var row := floorf(v * 6.0)
					var fu := fmod(u * 5.0 + fmod(row, 2.0) * 0.5, 1.0)
					var fv := fmod(v * 6.0, 1.0)
					var tone := fmod(row * 0.37 + floorf(u * 5.0 + fmod(row, 2.0) * 0.5) * 0.61, 1.0)
					c = Color(0.62, 0.46, 0.32).lerp(Color(0.78, 0.63, 0.46), tone).darkened(grain * 0.08)
					if fu < 0.12 or fv < 0.14:
						c = Color(0.47, 0.33, 0.22)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _icon_rect(tex: Texture2D, size: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Graustufen für Gebäude, die der Stadtrang noch nicht erlaubt
static func _locked_material() -> ShaderMaterial:
	if _locked_mat == null:
		var sh := Shader.new()
		sh.code = """shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float g = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	COLOR = vec4(vec3(g * 0.62 + 0.06), c.a * 0.75);
}"""
		_locked_mat = ShaderMaterial.new()
		_locked_mat.shader = sh
	return _locked_mat


func _select_category(cat: String) -> void:
	_category = cat
	_cat_buttons[cat].set_pressed_no_signal(true)
	_build_title.text = Defs.BUILD_CATEGORY_NAMES[cat]
	_fill_build_list()


func _fill_build_list() -> void:
	for c in _build_list.get_children():
		c.queue_free()
	var items := []
	for id: String in Defs.buildings:
		if Defs.buildings[id].category == _category:
			items.append(id)
	items.sort_custom(func(a, b): return int(Defs.buildings[a].rank) < int(Defs.buildings[b].rank))
	for id: String in items:
		var def: Dictionary = Defs.buildings[id]
		var b := Button.new()
		b.theme_type_variation = "FlatButton"
		b.toggle_mode = true
		b.button_group = _tool_group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 48)
		b.set_meta("tool", id)
		var h := UITheme.hbox(8)
		h.set_anchors_preset(Control.PRESET_FULL_RECT)
		h.offset_left = 4
		h.offset_right = -4
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var unlocked := city.is_unlocked(id)
		var icon := _icon_rect(_surface_icon(id), Vector2(52, 44)) if id in SURFACES else UITheme.thumb(_thumb_key(id), Vector2(52, 44))
		if not unlocked:
			icon.material = _locked_material()
		h.add_child(icon)
		var tv := UITheme.vbox(-3)
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var nl := UITheme.label(def.name)
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(nl)
		var sub := "%d Dn" % int(def.cost)
		if int(def.get("workers", 0)) > 0:
			sub += " · %d Arbeiter" % int(def.workers)
		if not unlocked:
			sub = "ab Rang %s" % Defs.ranks[int(def.rank)].name
		var sl := UITheme.label(sub, "Small", 13)
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(sl)
		if not unlocked:
			for l: Label in [nl, sl]:
				l.add_theme_color_override("font_color", LOCKED_INK)
		h.add_child(tv)
		b.add_child(h)
		b.disabled = not unlocked
		b.tooltip_text = def.get("desc", "")
		if not unlocked:
			var need: Dictionary = Defs.ranks[int(def.rank)]
			b.tooltip_text = "Noch nicht verfügbar: erst ab Rang %s (%s Einwohner).\n%s" % [
					need.name, UITheme.money(int(need.pop)), b.tooltip_text]
		b.pressed.connect(func(): view.set_tool(id if view.tool != id else ""))
		_build_list.add_child(b)
	_on_tool_changed(view.tool)


func _thumb_key(id: String) -> String:
	match id:
		"house":
			return "house_pleb_3_0"
		"villa":
			return "house_villa_2_0"
		"farm_wheat", "farm_vegetables", "farm_olives", "farm_vines":
			return id + "_4"
		"fishing_wharf", "dock":
			return id + "_px"
	return id


func _on_tool_changed(t: String) -> void:
	for b in _build_list.get_children():
		if b is Button:
			b.set_pressed_no_signal(b.get_meta("tool", "") == t)
	if t == "":
		_hint.visible = false


func _on_hint(text: String, ok: bool) -> void:
	_hint.visible = text != ""
	_hint.text = text
	_hint.add_theme_color_override("font_color", UITheme.INK if ok else UITheme.BAD)


func _on_hover(t: Vector2i) -> void:
	if not city.map.in_bounds(t.x, t.y):
		_status.text = ""
		return
	var i := city.map.idx(t.x, t.y)
	var parts := [Defs.TERRAIN_NAMES[city.map.terrain[i]]]
	var b := city.building_at(t.x, t.y)
	if b:
		parts = [b.name()]
	elif city.map.roads[i] != 0:
		parts = ["Brücke" if city.map.is_water(t.x, t.y) else {CityMap.PLAZA: "Platz", CityMap.PATH: "Feldweg"}.get(city.map.roads[i], "Straße")]
	elif city.map.trees[i] != 0:
		parts.append("Bäume")
	var f := city.map.fertility[i]
	if f > 0 and b == null:
		parts.append("Fruchtbarkeit %d %%" % roundi(f / 2.55))
	var d := city.map.desirability[i]
	if absf(d) >= 0.5:
		parts.append("Attraktivität %+d" % roundi(d))
	_status.text = " · ".join(parts)


# ================================================================ Tastatur
func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.is_action_pressed("toggle_pause"):
		Game.set_speed(0 if Game.speed_index != 0 else maxi(1, Game.last_speed))
	elif event.is_action_pressed("speed_up"):
		Game.set_speed(mini(Game.speed_index + 1, Game.SPEEDS.size() - 1))
	elif event.is_action_pressed("speed_down"):
		Game.set_speed(maxi(Game.speed_index - 1, 0))
	elif event.is_action_pressed("toggle_grid"):
		Settings.show_grid = not Settings.show_grid
		view.terrain.set_grid(Settings.show_grid)
		Settings.save_settings()
	elif event.is_action_pressed("tool_road"):
		view.set_tool("road" if view.tool != "road" else "")
	elif event.is_action_pressed("tool_path"):
		view.set_tool("path" if view.tool != "path" else "")
	elif event.is_action_pressed("tool_demolish"):
		view.set_tool("demolish" if view.tool != "demolish" else "")
	elif event.is_action_pressed("world_map"):
		if world.visible:
			world.close()
		else:
			world.open()
	elif event.is_action_pressed("overlay_next"):
		var i := (_overlay_btn.selected + 1) % _overlay_btn.item_count
		_overlay_btn.select(i)
		_overlay_btn.item_selected.emit(i)
	elif event.is_action_pressed("quicksave"):
		if Game.save_game("schnellspeicher"):
			messages.add("Spiel gespeichert.", "info", Vector2i(-1, -1))
	elif event.is_action_pressed("quickload"):
		Game.load_game("schnellspeicher")
	elif event.is_action_pressed("cancel"):
		if menu.visible:
			menu.hide()
		elif advisors.visible:
			advisors.hide()
		elif world.visible:
			world.close()
		elif view.cancel():
			pass
		elif info.visible:
			info.close()
		else:
			menu.open()
	else:
		return
	get_viewport().set_input_as_handled()
