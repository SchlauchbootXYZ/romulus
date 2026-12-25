class_name Hud
extends CanvasLayer
## Oberfläche im Spiel: Kopfleiste, Baumenü, Minikarte, Infofenster, Meldungen.

const LOCKED_INK := Color(0.46, 0.40, 0.32)
const SURFACES := ["road", "path", "plaza", "paving_marble", "paving_basalt", "paving_brick", "paving_mosaic", "paving_gravel", "paving_garden", "paving_fan", "stairs", "terrace", "basin"]
const SPEED_LABELS := ["Pause", "1×", "2×", "4×", "8×"]
const BAR_HEIGHT := 62.0
const SIDE_WIDTH := 316.0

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
var _materials: Dictionary = {}        ## Baustoff -> Label mit dem Vorrat
var _costs: Array = []                 ## [Label, Baustoff, Menge] in der Bauliste
static var _locked_mat: ShaderMaterial
var _tool_group := ButtonGroup.new()
var _category := "housing"
var _hint: Label
var _status: Label
var _overlay_btn: Button
var _overlay_menu: PopupMenu
var _overlay_index := 0
var _demolish_btn: Button
var _rotate_btn: Button
var _undo_btn: Button
var _redo_btn: Button
var _copy_btn: Button
var photo: PhotoMode
var info: InfoPanel
var gate_panel: GatePanel
var quick: QuickMenu
var messages: MessageFeed
var minimap: Minimap
var advisors: AdvisorWindow
var world: WorldMap
var menu: GameMenu
var goals: GoalPanel
var person_tip: PersonTip
var rank_window: RankWindow
var _stat_timer := 0.0


func setup(s: GameScreen) -> void:
	screen = s
	city = s.city
	view = s.view
	layer = 10
	root = Control.new()
	root.theme = UITheme.get_theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_apply_scale()
	_build_top_bar()
	_build_side_panel()
	info = InfoPanel.new()
	root.add_child(info)
	info.setup(self)
	gate_panel = GatePanel.new()
	root.add_child(gate_panel)
	gate_panel.setup(self)
	messages = MessageFeed.new()
	root.add_child(messages)
	messages.setup(self)
	_hint = UITheme.label("", "Value")
	_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_hint.add_theme_constant_override("outline_size", 5)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hint)
	_hint.add_theme_color_override("font_color", UITheme.CREAM)
	_status = UITheme.label("", "Small")
	_status.add_theme_color_override("font_color", UITheme.CREAM)
	_status.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_status.add_theme_constant_override("outline_size", 4)
	_status.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_status.offset_left = 12
	_status.offset_top = -26
	_status.offset_bottom = -6
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_status)
	person_tip = PersonTip.new()
	root.add_child(person_tip)
	person_tip.setup(self)
	goals = GoalPanel.new()
	root.add_child(goals)
	goals.setup(self)
	advisors = AdvisorWindow.new()
	root.add_child(advisors)
	advisors.setup(self)
	world = WorldMap.new()
	root.add_child(world)
	world.setup(self)
	rank_window = RankWindow.new()
	root.add_child(rank_window)
	rank_window.setup(self)
	menu = GameMenu.new()
	root.add_child(menu)
	menu.setup(self)
	quick = QuickMenu.new()
	root.add_child(quick)
	quick.setup(self)
	view.menu_requested.connect(quick.open)
	photo = PhotoMode.new()
	add_child(photo)
	photo.setup(self)
	view.placement_hint.connect(_on_hint)
	view.tool_changed.connect(_on_tool_changed)
	view.building_clicked.connect(func(b): info.show_building(b))
	view.hover_changed.connect(_on_hover)
	city.message.connect(messages.add)
	city.rank_changed.connect(func(r):
		_fill_build_list()
		rank_window.open(r))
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
	return (advisors and advisors.visible) or (world and world.visible) or (menu and menu.visible) or (rank_window and rank_window.visible)


# ================================================================ Kopfleiste
func _build_top_bar() -> void:
	var bar := PanelContainer.new()
	bar.theme = UITheme.get_dark_theme()
	bar.theme_type_variation = "Bar"
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = BAR_HEIGHT
	root.add_child(bar)
	var h := UITheme.hbox(14)
	bar.add_child(h)
	h.add_child(UITheme.symbol("admin", 38, UITheme.GOLD_LIGHT))
	var title := UITheme.vbox(-3)
	title.alignment = BoxContainer.ALIGNMENT_CENTER
	title.add_child(UITheme.label(city.name, "Heading", 18))
	_rank = UITheme.label("", "Small")
	title.add_child(_rank)
	h.add_child(title)
	h.add_child(UITheme.spacer())
	_money = _stat(h, "money", "Denare", "Stadtkasse in Denaren. Klick: Finanzen", "finance")
	_pop = _stat(h, "people", "Einwohner", "Bevölkerung. Klick: Bevölkerung", "population")
	_mood = _stat(h, "mood", "Stimmung", "Zufriedenheit der Bürger. Klick: Übersicht", "overview")
	_jobs = _stat(h, "labor", "Arbeit", "Arbeitslosigkeit. Klick: Arbeit", "labor")
	h.add_child(UITheme.spacer())
	_date = UITheme.label("", "Heading")
	_date.custom_minimum_size.x = 190
	_date.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(_date)
	var sp := UITheme.hbox(3)
	for i in Game.SPEEDS.size():
		var b := UITheme.icon_button("speed_%d" % i, "Pause (Leertaste)" if i == 0 else "Tempo %s (+/−)" % SPEED_LABELS[i], Game.set_speed.bind(i))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(36, 34)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sp.add_child(b)
		_speed_buttons.append(b)
	h.add_child(sp)
	var mb := UITheme.icon_button("menu", "Menü (Esc)", func(): menu.open())
	mb.custom_minimum_size = Vector2(40, 34)
	mb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(mb)


## Kennzahl mit Symbol; Klick öffnet den passenden Berater
func _stat(parent: Control, icon_name: String, caption: String, tip: String, tab: String) -> Label:
	var b := UITheme.button("", func(): advisors.open(tab), "FlatButton")
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(138, 42)
	var h := UITheme.hbox(9)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(UITheme.symbol(icon_name, 28, UITheme.GOLD_LIGHT))
	var v := UITheme.vbox(-5)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var c := UITheme.label(caption, "Small", 13)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(c)
	var l := UITheme.label("", "Value", 18)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	h.add_child(v)
	b.add_child(h)
	parent.add_child(b)
	return l


func _update_speed_buttons() -> void:
	for i in _speed_buttons.size():
		_speed_buttons[i].set_pressed_no_signal(i == Game.speed_index)


func _update_stats() -> void:
	_money.text = "unbegrenzt" if city.creative else UITheme.money(city.treasury)
	_money.add_theme_color_override("font_color", UITheme.BAD_LIGHT if city.treasury < 0 and not city.creative else UITheme.CREAM)
	_pop.text = UITheme.money(city.population)
	var m := city.sentiment
	_mood.text = "begeistert" if m >= 80 else "zufrieden" if m >= 60 else "gelassen" if m >= 45 else "unruhig" if m >= 30 else "wütend"
	_mood.add_theme_color_override("font_color", UITheme.GOOD_LIGHT if m >= 60 else UITheme.CREAM if m >= 45 else UITheme.WARN_LIGHT if m >= 30 else UITheme.BAD_LIGHT)
	var u := city.unemployment_percent()
	var missing := 0
	for c in city.labor_need:
		missing += int(city.labor_need[c]) - int(city.labor_have[c])
	if missing > 0 and u < 1.0:
		_jobs.text = "%d fehlen" % missing
		_jobs.add_theme_color_override("font_color", UITheme.WARN_LIGHT)
	else:
		_jobs.text = "%d %% frei" % roundi(u)
		_jobs.add_theme_color_override("font_color", UITheme.BAD_LIGHT if u > 15 else UITheme.CREAM)
	for g: String in _materials:
		_materials[g].text = "∞" if city.creative else UITheme.money(city.material_stock(g))
	for c: Array in _costs:
		if is_instance_valid(c[0]):
			c[0].add_theme_color_override("font_color", UITheme.INK_DIM if city.creative or city.material_stock(c[1]) >= int(c[2]) else UITheme.BAD)
	_date.text = city.date_text()
	_rank.text = Defs.ranks[city.rank].name + (" · Kreativmodus" if city.creative else "")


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
	panel.offset_left = -SIDE_WIDTH
	panel.offset_top = BAR_HEIGHT - 1
	panel.offset_right = 0
	panel.offset_bottom = 0
	root.add_child(panel)
	var v := UITheme.vbox(8)
	panel.add_child(v)
	var frame := PanelContainer.new()
	frame.theme_type_variation = "Inset"
	v.add_child(frame)
	minimap = Minimap.new()
	minimap.custom_minimum_size = Vector2(256, 128)
	frame.add_child(minimap)
	minimap.setup(city, view)
	# In den freien Ecken der Übersichtskarte: Ansicht drehen
	for step: int in [-1, 1]:
		var b := UITheme.icon_button("rotate_left" if step < 0 else "rotate", "Stadtansicht drehen (Bild %s)" % ("auf" if step < 0 else "ab"),
				func(): view.turn_view(step))
		b.custom_minimum_size = Vector2(36, 34)
		b.set_anchors_preset(Control.PRESET_TOP_LEFT if step < 0 else Control.PRESET_TOP_RIGHT)
		b.expand_icon = true
		b.offset_left = 0 if step < 0 else -36
		b.offset_right = 36 if step < 0 else 0
		b.offset_bottom = 34
		minimap.add_child(b)
	# Bauarten; die letzte Kachel ist der Abriss
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	v.add_child(grid)
	var group := ButtonGroup.new()
	for cat in Defs.BUILD_CATEGORIES:
		var b := UITheme.icon_button(cat, Defs.BUILD_CATEGORY_NAMES[cat], _select_category.bind(cat))
		b.toggle_mode = true
		b.button_group = group
		_tile(b)
		grid.add_child(b)
		_cat_buttons[cat] = b
	_demolish_btn = UITheme.icon_button("demolish", "Abriss: Gebäude abreißen, Straßen entfernen, Bäume roden (Entf)",
			func(): view.set_tool("demolish" if view.tool != "demolish" else ""))
	_demolish_btn.toggle_mode = true
	_tile(_demolish_btn)
	grid.add_child(_demolish_btn)
	v.add_child(_material_bar())
	_build_title = UITheme.label("", "Heading", 17)
	v.add_child(_build_title)
	v.add_child(UITheme.meander(true, 10))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_build_list = UITheme.vbox(3)
	_build_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_build_list)
	v.add_child(HSeparator.new())
	# Funktionen
	var tools := UITheme.hbox(4)
	v.add_child(tools)
	_rotate_btn = UITheme.icon_button("rotate", "Gebäude drehen (E oder Q). Ist keines gewählt, dreht sich die Stadtansicht.", func(): view.rotate_tool(1), "Drehen")
	_overlay_btn = UITheme.icon_button("overlay", "Karte nach Attraktivität, Versorgung oder Gefahren einfärben (Tab)", _open_overlay_menu, "Ansicht")
	_overlay_btn.toggle_mode = true
	var adv := UITheme.icon_button("advisors", "Übersicht über Arbeit, Finanzen, Versorgung und Götter", func(): advisors.open("overview"), "Berater")
	var wm := UITheme.icon_button("world", "Handel mit den Städten des Mittelmeers (M)", func(): world.open(), "Handel")
	# Werkzeuge für Schönbauer
	var craft := UITheme.hbox(4)
	v.add_child(craft)
	v.move_child(craft, tools.get_index())
	_undo_btn = UITheme.icon_button("undo", "", view.undo)
	_redo_btn = UITheme.icon_button("redo", "Wiederherstellen (Strg+Y)", view.redo)
	_copy_btn = UITheme.icon_button("copy", "Bereich kopieren und anderswo nachbauen (Strg+C)", func(): view.set_tool("copy" if view.tool not in ["copy", "paste"] else ""))
	_copy_btn.toggle_mode = true
	var cam := UITheme.icon_button("camera", "Fotomodus: Tageszeit und Wetter wählen, Bild speichern (F12)", func(): photo.open())
	for b: Button in [_undo_btn, _redo_btn, _copy_btn, cam]:
		_tile(b)
		craft.add_child(b)
	city.history.changed.connect(_update_undo)
	_update_undo()
	for b: Button in [_rotate_btn, _overlay_btn, adv, wm]:
		b.custom_minimum_size = Vector2(0, 56)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tools.add_child(b)
	_overlay_menu = PopupMenu.new()
	_overlay_menu.add_radio_check_item("Ohne Einfärbung")
	for k in Overlays.KINDS:
		_overlay_menu.add_radio_check_item(Overlays.NAMES[k])
	_overlay_menu.index_pressed.connect(_choose_overlay)
	_overlay_btn.add_child(_overlay_menu)
	view.overlay_changed.connect(func(kind: String): _show_overlay_state(Overlays.KINDS.find(kind) + 1))
	_show_overlay_state(0)


func _update_undo() -> void:
	_undo_btn.disabled = not city.history.can_undo()
	_redo_btn.disabled = not city.history.can_redo()
	_undo_btn.tooltip_text = "Rückgängig (Strg+Z)" + (": " + city.history.undo_name() if city.history.can_undo() else "")


static func _tile(b: Button) -> void:
	b.custom_minimum_size = Vector2(0, 42)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _open_overlay_menu() -> void:
	_show_overlay_state(_overlay_index)
	_overlay_menu.reset_size()
	var at := _overlay_btn.get_screen_position()
	_overlay_menu.position = Vector2i(at) - Vector2i(20, _overlay_menu.size.y + 6)
	_overlay_menu.popup()


func _choose_overlay(i: int) -> void:
	view.set_overlay("" if i == 0 else Overlays.KINDS[i - 1])
	_show_overlay_state(i)


func _show_overlay_state(i: int) -> void:
	_overlay_index = i
	_overlay_btn.set_pressed_no_signal(i > 0)
	for k in _overlay_menu.item_count:
		_overlay_menu.set_item_checked(k, k == i)


## Kleines Bild eines Wegebelags als Raute (Straße, Feldweg oder Platz)
static func surface_icon(kind: String) -> Texture2D:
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
				"paving_marble":
					c = Color(0.92, 0.90, 0.85) if (int(u * 4.0) + int(v * 4.0)) % 2 == 0 else Color(0.46, 0.53, 0.50)
					var r := Vector2(u - 0.5, v - 0.5).length()
					if r < 0.24:
						c = Color(0.53, 0.25, 0.22) if r < 0.20 else Color(0.92, 0.88, 0.78)
					c = c.darkened(grain * 0.08)
				"paving_basalt":
					var k := Vector2(floorf(u * 6.0 + 0.4 * sin(v * 9.0)), floorf(v * 6.0 + 0.4 * sin(u * 11.0)))
					var f := Vector2(fposmod(u * 6.0 + 0.4 * sin(v * 9.0), 1.0), fposmod(v * 6.0 + 0.4 * sin(u * 11.0), 1.0))
					c = Color(0.38, 0.40, 0.45).lightened(0.12 * fposmod(k.x * 0.37 + k.y * 0.61, 1.0)).darkened(0.45 if minf(f.x, f.y) < 0.14 else grain * 0.08)
					if minf(minf(u, 1.0 - u), minf(v, 1.0 - v)) < 0.08:
						c = Color(0.82, 0.75, 0.62)
				"paving_brick":
					var q := Vector2(u, v) * 8.0
					var lay := posmod(int(q.x) - int(q.y), 4) < 2
					var seam := fposmod(q.y if lay else q.x, 1.0) < 0.18
					c = (Color(0.72, 0.43, 0.29) if lay else Color(0.62, 0.34, 0.23)).darkened(0.35 if seam else grain * 0.10)
				"paving_mosaic":
					var p := Vector2(floorf(u * 26.0) + 0.5, floorf(v * 26.0) + 0.5) / 26.0 - Vector2(0.5, 0.5)
					var r := p.length()
					var petal := 0.30 * absf(cos(p.angle() * 4.0)) + 0.08
					c = Color(0.64, 0.27, 0.18) if r < petal else (Color(0.82, 0.62, 0.28) if absf(r - 0.40) < 0.03 else Color(0.91, 0.87, 0.77))
					if maxf(absf(p.x), absf(p.y)) > 0.43:
						c = Color(0.20, 0.20, 0.24)
					c = c.darkened(grain * 0.12)
				"paving_gravel":
					c = Color(0.84, 0.78, 0.65).darkened(grain * 0.22)
					if minf(minf(u, 1.0 - u), minf(v, 1.0 - v)) < 0.06:
						c = Color(0.62, 0.55, 0.45)
				"paving_garden":
					# unregelmäßige Platten: jedes Bildfeld gehört zum nächsten von neun verstreuten Punkten
					var q := Vector2(u, v) * 4.0
					var near := 9.0
					var next := 9.0
					var tone := 0.0
					for gy in range(-1, 2):
						for gx in range(-1, 2):
							var cell := q.floor() + Vector2(gx, gy)
							var seed := fposmod(sin(cell.x * 12.9 + cell.y * 78.2) * 43758.5, 1.0)
							var d := q.distance_to(cell + Vector2(0.2 + 0.6 * seed, 0.2 + 0.6 * fposmod(seed * 7.3, 1.0)))
							if d < near:
								next = near
								near = d
								tone = seed
							else:
								next = minf(next, d)
					c = Color(0.42, 0.50, 0.22).darkened(grain * 0.25) if next - near < 0.16 else Color(0.80, 0.74, 0.62).darkened(tone * 0.22 + grain * 0.08)
				"paving_fan":
					# Schuppen: versetzte Bogenreihen
					var q := Vector2(u * 4.0, v * 8.0)
					var best := Vector2.ZERO
					for row in range(int(q.y) + 1, int(q.y) - 3, -1):
						var shift := 0.5 if row % 2 != 0 else 0.0
						var foot := Vector2(floorf(q.x - shift) + 0.5 + shift, row)
						var r := Vector2(q.x - foot.x, (q.y - foot.y) * 0.5).length()
						if q.y >= row and r < 0.72 or row == int(q.y) - 2:
							best = Vector2(r, row)
							break
					c = Color(0.74, 0.68, 0.58).lerp(Color(0.60, 0.50, 0.42), fposmod(best.y * 0.5, 1.0)).darkened((0.30 if fposmod(best.x * 5.0, 1.0) < 0.22 else 0.0) + grain * 0.10)
				"stairs":
					var f := fposmod(v * 6.0, 1.0)
					c = Color(0.88, 0.81, 0.68).darkened((0.38 if f > 0.68 else 0.0) + grain * 0.06)
					if minf(u, 1.0 - u) < 0.09:
						c = Color(0.93, 0.88, 0.77)
				"terrace":
					c = Color(0.52, 0.60, 0.28).darkened(grain * 0.12)
					if u > 0.72 or v > 0.72:
						var row := fposmod(maxf(u, v) * 14.0, 1.0)
						c = Color(0.72, 0.64, 0.50).darkened(0.35 if row < 0.2 or fposmod(minf(u, v) * 6.0, 1.0) < 0.08 else grain * 0.10)
				"basin":
					var rim := minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
					c = Color(0.90, 0.84, 0.72).darkened(grain * 0.06) if rim < 0.13 else Color(0.22, 0.52, 0.60).lightened(0.25 * absf(sin(u * 17.0 + 3.0 * sin(v * 9.0))) * grain + 0.06).darkened(0.25 if rim < 0.18 else 0.0)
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


static func icon_rect(tex: Texture2D, size: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Graustufen für Gebäude, die der Stadtrang noch nicht erlaubt
static func locked_material() -> ShaderMaterial:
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
	for c: String in _cat_buttons:
		_cat_buttons[c].set_pressed_no_signal(c == cat)
	_build_title.text = Defs.BUILD_CATEGORY_NAMES[cat]
	_fill_build_list()


## Vorrat der Baustoffe über der Bauliste
func _material_bar() -> Control:
	var h := UITheme.hbox(2)
	for g: String in Defs.MATERIALS:
		var cell := UITheme.hbox(3)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		cell.tooltip_text = "%s für den Bau: Vorrat auf dem Bauhof und in allen Lagerhäusern" % Defs.good_name(g)
		var icon := UITheme.thumb("icon_" + g, Vector2(28, 28))
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(icon)
		var l := UITheme.label("0", "Value", 16)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(l)
		_materials[g] = l
		h.add_child(cell)
	return h


func _fill_build_list() -> void:
	_costs = []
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
		b.custom_minimum_size = Vector2(0, 58)
		b.set_meta("tool", id)
		var h := UITheme.hbox(8)
		h.set_anchors_preset(Control.PRESET_FULL_RECT)
		h.offset_left = 4
		h.offset_right = -4
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var unlocked := city.is_unlocked(id)
		var icon := icon_rect(surface_icon(id), Vector2(66, 52)) if id in SURFACES else UITheme.thumb(thumb_key(id), Vector2(66, 52))
		if not unlocked:
			icon.material = locked_material()
		h.add_child(icon)
		var tv := UITheme.vbox(-3)
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var nl := UITheme.label(def.name)
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(nl)
		var row := UITheme.hbox(4)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(row)
		if unlocked:
			_cost(row, "money", UITheme.money(int(def.cost)))
			if int(def.get("workers", 0)) > 0:
				_cost(row, "people", str(int(def.workers)))
			for g: String in def.get("materials", {}):
				_costs.append([_cost(row, "icon_" + g, str(int(def.materials[g]))), g, int(def.materials[g])])
		else:
			nl.add_theme_color_override("font_color", LOCKED_INK)
			_cost(row, "admin", "ab Rang %s" % Defs.ranks[int(def.rank)].name, LOCKED_INK)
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


## Kleine Angabe mit Symbol in der Bauliste
static func _cost(row: Control, icon_name: String, text: String, color := UITheme.INK_DIM) -> Label:
	if icon_name.begins_with("icon_"):
		var icon := UITheme.thumb(icon_name, Vector2(20, 20))
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
	else:
		row.add_child(UITheme.symbol(icon_name, 16, Color(color, 0.9)))
	var l := UITheme.label(text, "Small", 14)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(l)
	return l


static func thumb_key(id: String) -> String:
	match id:
		"aqueduct":
			return "aqueduct_5_w"
		"house":
			return "house_pleb_3_0"
		"villa":
			return "house_villa_2_0"
		"farm_wheat", "farm_vegetables", "farm_olives", "farm_vines":
			return id + "_4"
		_ when id in Defs.VARIED_SPRITES:
			return id + "_0"
		_ when Decor.is_avenue(id):
			return Defs.building(id).row[0]
		Decor.ARCH:
			return id + "_gate_5"
		_ when id in Decor.BARRIERS:
			return id + "_5"
		_ when Defs.building(id).get("requires", "") == "shore":
			return id + "_px"
	return id


func _on_tool_changed(t: String) -> void:
	_demolish_btn.set_pressed_no_signal(t == "demolish")
	_copy_btn.set_pressed_no_signal(t in ["copy", "paste"])
	if t == "move":
		info.dismiss()
	for b in _build_list.get_children():
		if b is Button:
			b.set_pressed_no_signal(b.get_meta("tool", "") == t)
	if t == "":
		_hint.visible = false


func _on_hint(text: String, ok: bool) -> void:
	_hint.visible = text != ""
	_hint.text = text
	_hint.add_theme_color_override("font_color", UITheme.CREAM if ok else UITheme.BAD_LIGHT)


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
		parts = ["Brücke" if city.map.is_water(t.x, t.y) else {CityMap.PLAZA: Defs.building(Decor.paving_name(city.map.paving[i])).name, CityMap.PATH: "Feldweg"}.get(city.map.roads[i], "Straße")]
	elif city.map.trees[i] != 0:
		parts.append("Bäume")
	if city.map.pools[i] != 0:
		parts.push_front(Defs.building(Decor.BASIN).name)
	elif city.map.barriers[i] != 0:
		parts.push_front("Torbogen (%s)" % city.decor.gate_text(t.x, t.y) if city.decor.is_arch(t.x, t.y) else Defs.building(city.decor.barrier_at(t.x, t.y)).name + (" mit Tor" if city.decor.gate(t.x, t.y) != 0 else ""))
	if city.map.aqueducts[i] != 0:
		var flows := "Wasser fließt"
		if city.map.aqueducts[i] != Aqueducts.WET:
			flows = "trocken, Wasser fließt nicht bergauf" if city.aqueducts.is_uphill(t, city.aqueducts.wet_tiles()) else "trocken"
		parts.push_front("Aquädukt (%s)" % flows)
	var f := city.map.fertility[i]
	if f > 0 and b == null:
		parts.append("Fruchtbarkeit %d %%" % roundi(f / 2.55))
	var d := city.map.desirability[i]
	if absf(d) >= 0.5:
		parts.append("Attraktivität %+d" % roundi(d))
	_status.text = " · ".join(parts)


# ================================================================ Tastatur
const MODAL_KEYS := ["cancel", "world_map", "toggle_pause", "speed_up", "speed_down", "quicksave", "quickload"]


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	# hinter einem offenen Fenster wird nicht gebaut
	if is_modal_open() and not MODAL_KEYS.any(func(k: String) -> bool: return event.is_action_pressed(k)):
		return
	if event.ctrl_pressed or event.meta_pressed:
		# Buchstabe laut Tastaturbelegung: auf deutschen Tastaturen sind Y und Z vertauscht
		match event.keycode:
			KEY_Z:
				if event.shift_pressed:
					view.redo()
				else:
					view.undo()
			KEY_Y:
				view.redo()
			KEY_C:
				view.set_tool("copy")
			_:
				return
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("toggle_pause"):
		Game.set_speed(0 if Game.speed_index != 0 else maxi(1, Game.last_speed))
	elif event.is_action_pressed("speed_up"):
		Game.set_speed(mini(Game.speed_index + 1, Game.SPEEDS.size() - 1))
	elif event.is_action_pressed("speed_down"):
		Game.set_speed(maxi(Game.speed_index - 1, 0))
	elif event.is_action_pressed("photo_mode"):
		photo.open()
	elif event.is_action_pressed("look_form") and view.cycle_look(0) or event.is_action_pressed("look_roof") and view.cycle_look(1) or event.is_action_pressed("look_plaster") and view.cycle_look(2):
		if info.visible:
			info.refresh_soon()
	elif event.is_action_pressed("toggle_grid"):
		Settings.show_grid = not Settings.show_grid
		view.terrain.set_grid(Settings.show_grid)
		Settings.save_settings()
	elif event.is_action_pressed("tool_road"):
		view.set_tool("road" if view.tool != "road" else "")
	elif event.is_action_pressed("tool_path"):
		view.set_tool("path" if view.tool != "path" else "")
	elif event.is_action_pressed("rotate_right"):
		view.rotate_tool(1)
	elif event.is_action_pressed("rotate_left"):
		view.rotate_tool(-1)
	elif event.is_action_pressed("view_right"):
		view.turn_view(1)
	elif event.is_action_pressed("view_left"):
		view.turn_view(-1)
	elif event.is_action_pressed("tool_demolish"):
		view.set_tool("demolish" if view.tool != "demolish" else "")
	elif event.is_action_pressed("world_map"):
		if world.visible:
			world.close()
		elif not menu.visible and not rank_window.visible:
			advisors.hide()
			world.open()
	elif event.is_action_pressed("overlay_next"):
		_choose_overlay((_overlay_index + 1) % _overlay_menu.item_count)
	elif event.is_action_pressed("quicksave"):
		Game.take_snapshot()
		if Game.save_game("schnellspeicher"):
			messages.add("Spiel gespeichert.", "info", Vector2i(-1, -1))
	elif event.is_action_pressed("quickload"):
		Game.load_game("schnellspeicher")
	elif event.is_action_pressed("cancel"):
		if rank_window.visible:
			rank_window.close()
		elif menu.visible:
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


func refresh_build_list() -> void:
	_fill_build_list()
	_update_stats()
