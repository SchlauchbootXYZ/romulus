class_name WorldMap
extends Control
## Weltkarte des Mittelmeers: Handelsstädte, Routen, Angebote.

const HOME_COLOR := Color(0.75, 0.12, 0.1)

var hud: Hud
var city: City
var _proj: Dictionary
var _tex: Texture2D
var _canvas: Control
var _panel: PanelContainer
var _panel_body: VBoxContainer
var _selected := ""
var _hover := ""
var _time := 0.0


func setup(h: Hud) -> void:
	hud = h
	city = h.city
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_proj = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/world_map.json"))
	_tex = load("res://assets/ui/world_map.jpg")
	var bg := ColorRect.new()
	bg.color = Color(0.20, 0.12, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.draw.connect(_draw_map)
	_canvas.gui_input.connect(_on_canvas_input)
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_canvas)
	# Kopf
	var head := PanelContainer.new()
	head.theme = UITheme.get_dark_theme()
	head.theme_type_variation = "Bar"
	head.set_anchors_preset(Control.PRESET_TOP_WIDE)
	add_child(head)
	var hh := UITheme.hbox(16)
	head.add_child(hh)
	hh.add_child(UITheme.symbol("world", 30, UITheme.GOLD_LIGHT))
	hh.add_child(UITheme.label("Mare Nostrum", "Title", 26))
	hh.add_child(UITheme.label("Handelsrouten der Provinz %s" % Defs.maps[city.map_id].region, "Small"))
	hh.add_child(UITheme.spacer())
	hh.add_child(UITheme.button("Handelswaren einstellen", func():
		close()
		hud.advisors.open("trade")))
	hh.add_child(UITheme.button("Zurück zur Stadt", close))
	# Stadtinfo
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -430
	_panel.offset_top = 78
	_panel.offset_right = -14
	_panel.offset_bottom = -14
	add_child(_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	_panel_body = UITheme.vbox(8)
	_panel_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_panel_body)


func open() -> void:
	visible = true
	if _selected == "":
		for p in city.trade.routes:
			_selected = p
			break
	_fill_panel()


func close() -> void:
	visible = false


func _process(delta: float) -> void:
	if visible:
		_time += delta
		_canvas.queue_redraw()


# ---------------------------------------------------------------- Projektion
func _map_rect() -> Rect2:
	var area := Rect2(Vector2(14, 78), _canvas.size - Vector2(14 + 444, 78 + 14))
	var w: float = _proj.width
	var h: float = _proj.height
	var s := minf(area.size.x / w, area.size.y / h)
	var size := Vector2(w, h) * s
	return Rect2(area.position + (area.size - size) * 0.5, size)


func _to_screen(lonlat: Array) -> Vector2:
	var r := _map_rect()
	var x: float = (float(lonlat[0]) - float(_proj.lon0)) * float(_proj.kx)
	var y: float = (float(_proj.lat1) - float(lonlat[1])) * float(_proj.ky)
	return r.position + Vector2(x, y) * (r.size.x / float(_proj.width))


func _home() -> Vector2:
	return _to_screen(Defs.maps[city.map_id].world_pos)


# ---------------------------------------------------------------- Zeichnen
func _draw_map() -> void:
	var r := _map_rect()
	_canvas.draw_rect(r.grow(9), UITheme.BRONZE)
	_canvas.draw_rect(r.grow(7), UITheme.GOLD)
	_canvas.draw_rect(r.grow(3), UITheme.RED)
	_canvas.draw_texture_rect(_tex, r, false)
	var home := _home()
	var font := UITheme.title_font
	# Routen
	for p: String in city.trade.routes:
		var route: Dictionary = city.trade.routes[p]
		var dst := _to_screen(Defs.trade_cities[p].pos)
		var sea: bool = route.kind == "sea"
		var col := Color(0.15, 0.25, 0.3, 0.55) if sea else Color(0.35, 0.22, 0.1, 0.55)
		if route.open:
			col = Color(0.95, 0.78, 0.3, 0.95)
		if p == _selected or p == _hover:
			col.a = 1.0
		var pts := _curve(home, dst, 0.18 if sea else 0.08)
		var width := 3.0 if route.open else 2.0
		_dashed(pts, col, width, not route.open)
		if route.open:
			# wandernder Punkt als Zeichen des Verkehrs
			var t := fmod(_time * 0.12 + float(p.hash() % 100) / 100.0, 1.0)
			var i := int(t * (pts.size() - 1))
			_canvas.draw_circle(pts[i], 4.0, Color(1, 0.95, 0.75))
	# Städte
	for p: String in Defs.trade_cities:
		var info: Dictionary = Defs.trade_cities[p]
		var pos := _to_screen(info.pos)
		var partner := city.trade.routes.has(p)
		var is_open: bool = partner and city.trade.routes[p].open
		var rad := 7.0 if partner else 4.5
		if p == _selected:
			_canvas.draw_circle(pos, rad + 6.0, Color(1, 0.9, 0.5, 0.35))
		_canvas.draw_circle(pos, rad + 1.5, Color(0.2, 0.12, 0.06))
		_canvas.draw_circle(pos, rad, Color(0.95, 0.78, 0.3) if is_open else (Color(0.85, 0.8, 0.7) if partner else Color(0.55, 0.5, 0.45)))
		var size := 17 if partner else 13
		var tw := font.get_string_size(info.name, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var tp := pos + Vector2(-tw * 0.5, -rad - 6)
		_canvas.draw_string_outline(font, tp, info.name, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0.95, 0.88, 0.72, 0.85))
		_canvas.draw_string(font, tp, info.name, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.2, 0.12, 0.06) if partner else Color(0.35, 0.28, 0.2))
	# eigene Kolonie
	var star := PackedVector2Array()
	for i in 10:
		var a := -PI / 2 + i * PI / 5
		var rr := 13.0 if i % 2 == 0 else 5.5
		star.append(home + Vector2(cos(a), sin(a)) * rr)
	_canvas.draw_colored_polygon(star, HOME_COLOR)
	star.append(star[0])
	_canvas.draw_polyline(star, Color(1, 0.9, 0.6), 1.5, true)
	var name: String = Defs.maps[city.map_id].name
	var nw := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var np := home + Vector2(-nw - 18, 6)
	_canvas.draw_string_outline(font, np, name, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color(0.95, 0.88, 0.72, 0.9))
	_canvas.draw_string(font, np, name, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, HOME_COLOR)


func _curve(a: Vector2, b: Vector2, bend: float) -> PackedVector2Array:
	var mid := (a + b) * 0.5
	var n := (b - a).orthogonal().normalized()
	var c := mid + n * (b - a).length() * bend
	var pts := PackedVector2Array()
	for i in 41:
		var t := i / 40.0
		pts.append(a.lerp(c, t).lerp(c.lerp(b, t), t))
	return pts


func _dashed(pts: PackedVector2Array, col: Color, w: float, dashed: bool) -> void:
	if not dashed:
		_canvas.draw_polyline(pts, col, w, true)
		return
	for i in range(0, pts.size() - 1, 2):
		_canvas.draw_line(pts[i], pts[i + 1], col, w, true)


func _city_at(p: Vector2) -> String:
	var best := ""
	var bd := 18.0
	for id: String in Defs.trade_cities:
		var d := _to_screen(Defs.trade_cities[id].pos).distance_to(p)
		if d < bd:
			bd = d
			best = id
	return best


func _on_canvas_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var h := _city_at(e.position)
		if h != _hover:
			_hover = h
			_canvas.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != "" else Control.CURSOR_ARROW
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var c := _city_at(e.position)
		if c != "":
			_selected = c
			_fill_panel()
			Audio.play("click")


# ---------------------------------------------------------------- Stadtinfo
func _fill_panel() -> void:
	for c in _panel_body.get_children():
		_panel_body.remove_child(c)
		c.queue_free()
	if _selected == "":
		return
	var info: Dictionary = Defs.trade_cities[_selected]
	var trade := city.trade
	_panel_body.add_child(UITheme.label(info.name, "Title", 26))
	var d := UITheme.label(info.desc, "Small")
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size.x = 350
	_panel_body.add_child(d)
	_panel_body.add_child(HSeparator.new())
	if not trade.routes.has(_selected):
		var l := UITheme.label("Von %s aus gibt es keinen Handelsweg nach %s." % [Defs.maps[city.map_id].name, info.name])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 350
		_panel_body.add_child(l)
		return
	var route: Dictionary = trade.routes[_selected]
	var kind := "Seeweg – Schiffe legen im Hafen an" if route.kind == "sea" else "Landweg – Karawanen kommen über die Via"
	_panel_body.add_child(UITheme.label(kind))
	if route.open:
		var l := UITheme.label("Die Route ist offen. Händler kommen etwa alle vier Monate.")
		l.add_theme_color_override("font_color", UITheme.GOOD)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 350
		_panel_body.add_child(l)
	else:
		var cost := trade.route_cost(_selected)
		var b := UITheme.button("Route eröffnen – %s Dn" % UITheme.money(cost), func():
			if trade.open_route(_selected):
				Audio.play("fanfare")
				_fill_panel())
		b.disabled = city.treasury < cost
		_panel_body.add_child(b)
	var blocker := trade.blocker(_selected)
	if blocker != "":
		var l := UITheme.label(blocker)
		l.add_theme_color_override("font_color", UITheme.WARN)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 350
		_panel_body.add_child(l)
	_panel_body.add_child(HSeparator.new())
	_goods_table("%s kauft (Export)" % info.name, info.buys, route.sold, true)
	_goods_table("%s verkauft (Import)" % info.name, info.sells, route.bought, false)
	if not trade.history.is_empty():
		_panel_body.add_child(HSeparator.new())
		_panel_body.add_child(UITheme.label("Letzte Geschäfte", "Heading"))
		for e in trade.history.slice(0, 5):
			var l := UITheme.label("%s – %s" % [e.date, e.text], "Small")
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size.x = 350
			_panel_body.add_child(l)


func _goods_table(title: String, goods: Dictionary, done: Dictionary, export: bool) -> void:
	_panel_body.add_child(UITheme.label(title, "Heading"))
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 12)
	for good: String in goods:
		g.add_child(UITheme.thumb("icon_" + good, Vector2(30, 30)))
		var mode := city.trade.mode(good)
		var active := (mode == "export") if export else (mode == "import")
		var n := UITheme.label(Defs.good_name(good))
		n.custom_minimum_size.x = 110
		if not active:
			n.add_theme_color_override("font_color", UITheme.INK_DIM)
		g.add_child(n)
		g.add_child(UITheme.label("%d / %d" % [int(done.get(good, 0)), int(goods[good])], "Small"))
		var price := city.trade.sell_price(good) if export else city.trade.buy_price(good)
		var b := Button.new()
		b.theme_type_variation = "FlatButton"
		b.focus_mode = Control.FOCUS_NONE
		b.text = ("%d Dn · %s" % [price, "aktiv" if active else ("exportieren" if export else "importieren")])
		b.tooltip_text = "Klicken, um den Handel mit dieser Ware ein- oder auszuschalten"
		b.pressed.connect(func():
			city.trade.set_mode(good, "none" if active else ("export" if export else "import"))
			_fill_panel())
		if active:
			b.add_theme_color_override("font_color", UITheme.GOOD)
		g.add_child(b)
	_panel_body.add_child(g)
