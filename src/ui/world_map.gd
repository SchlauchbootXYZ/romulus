class_name WorldMap
extends Control
## Weltkarte des Mittelmeers: Handelsstädte, Routen, Angebote. Mausrad zoomt, Ziehen verschiebt.
## Die Schrift zeichnet das Spiel selbst, damit sie in jeder Vergrößerung scharf bleibt.

const ZOOM_MAX := 5.0
const AREA := Rect2(20, 84, 464, 104)      ## Abstand der Karte: links, oben, rechts, unten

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
var _zoom := 1.0                 ## 1 = ganze Karte sichtbar
var _center := Vector2(0.5, 0.5) ## Kartenpunkt in der Bildmitte (0..1)
var _press := Vector2.INF
var _panning := false
var _plate := UITheme._box(Color(0.95, 0.89, 0.75, 0.95), Color(0.30, 0.18, 0.09, 0.9), 1, 4, 0.0)
var _plate_dim := UITheme._box(Color(0.90, 0.83, 0.68, 0.80), Color(0.30, 0.18, 0.09, 0.5), 1, 4, 0.0)


func setup(h: Hud) -> void:
	hud = h
	city = h.city
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_proj = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/world_map.json"))
	var bg := ColorRect.new()
	bg.color = Color(0.20, 0.12, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var frame := Panel.new()
	_place(frame, 10.0)
	frame.add_theme_stylebox_override("panel", UITheme.frame_box())
	add_child(frame)
	_canvas = Control.new()
	_place(_canvas, 0.0)
	_canvas.clip_contents = true
	_canvas.draw.connect(_draw_map)
	_canvas.gui_input.connect(_on_canvas_input)
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_canvas)
	var tools := UITheme.hbox(6)
	tools.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	tools.offset_left = AREA.position.x - 8
	tools.offset_top = -72
	tools.offset_bottom = -26
	add_child(tools)
	for t: Array in [["zoom_in", "Vergrößern", 1.4], ["zoom_out", "Verkleinern", 1.0 / 1.4]]:
		var b := UITheme.icon_button(t[0], t[1], func(): zoom_by(t[2], _canvas.size * 0.5))
		b.custom_minimum_size = Vector2(46, 46)
		tools.add_child(b)
	tools.add_child(UITheme.button("Ganze Karte", func(): _set_view(1.0, Vector2(0.5, 0.5))))
	tools.add_child(UITheme.button("Meine Stadt", func(): _set_view(2.6, _map_uv(Defs.maps[city.map_id].world_pos))))
	var hint := UITheme.label("Mausrad zoomt, Ziehen verschiebt die Karte", "Small")
	hint.add_theme_color_override("font_color", UITheme.CREAM_DIM)
	tools.add_child(hint)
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
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.18)
	if _tex == null:
		_tex = load("res://assets/ui/world_map.jpg")
		_set_view.call_deferred(1.35, _map_uv(Defs.maps[city.map_id].world_pos))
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
static func _place(c: Control, grow: float) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.offset_left = AREA.position.x - grow
	c.offset_top = AREA.position.y - grow
	c.offset_right = -AREA.size.x + grow
	c.offset_bottom = -AREA.size.y + grow


## Lage der ganzen Karte auf der Zeichenfläche; ragt vergrößert über sie hinaus
func _map_rect() -> Rect2:
	var full := Vector2(_proj.width, _proj.height)
	var size := full * minf(_canvas.size.x / full.x, _canvas.size.y / full.y) * _zoom
	var pos := _canvas.size * 0.5 - _center * size
	for i in 2:
		if size[i] <= _canvas.size[i]:
			pos[i] = (_canvas.size[i] - size[i]) * 0.5
		else:
			pos[i] = clampf(pos[i], _canvas.size[i] - size[i], 0.0)
	return Rect2(pos, size)


func _set_view(zoom: float, center: Vector2) -> void:
	_zoom = clampf(zoom, 1.0, ZOOM_MAX)
	_center = center
	# auf den wirklich sichtbaren Mittelpunkt zurückführen, sonst hakt das Ziehen am Rand
	var r := _map_rect()
	_center = (_canvas.size * 0.5 - r.position) / r.size


## Vergrößert um einen Punkt der Zeichenfläche, der dabei stehen bleibt.
func zoom_by(factor: float, at: Vector2) -> void:
	var r := _map_rect()
	var uv := (at - r.position) / r.size
	var z := clampf(_zoom * factor, 1.0, ZOOM_MAX)
	var size := r.size * z / _zoom
	_set_view(z, (_canvas.size * 0.5 - at) / size + uv)


## Länge und Breite -> Kartenpunkt 0..1
func _map_uv(lonlat: Array) -> Vector2:
	return Vector2((float(lonlat[0]) - float(_proj.lon0)) * float(_proj.kx) / float(_proj.width),
			(float(_proj.lat1) - float(lonlat[1])) * float(_proj.ky) / float(_proj.height))


func _to_screen(lonlat: Array) -> Vector2:
	var r := _map_rect()
	return r.position + _map_uv(lonlat) * r.size


func _home() -> Vector2:
	return _to_screen(Defs.maps[city.map_id].world_pos)


# ---------------------------------------------------------------- Zeichnen
func _draw_map() -> void:
	var r := _map_rect()
	_canvas.draw_texture_rect(_tex, r, false)
	_draw_regions(r.size.x / 2400.0)
	var home := _home()
	# Routen
	for p: String in city.trade.routes:
		var route: Dictionary = city.trade.routes[p]
		var dst := _to_screen(Defs.trade_cities[p].pos)
		var sea: bool = route.kind == "sea"
		var col := Color(0.95, 0.95, 0.85, 0.65) if sea else Color(0.32, 0.17, 0.08, 0.75)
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
	# Städte: Handelspartner zuerst, sie bekommen die besten Plätze für ihre Schilder
	var taken: Array[Rect2] = []
	var star_box := Rect2(home - Vector2(14, 14), Vector2(28, 28))
	taken.append(star_box)
	var ids := Defs.trade_cities.keys()
	ids.sort_custom(func(a, b): return int(a == _selected) * 2 + int(city.trade.routes.has(a)) > int(b == _selected) * 2 + int(city.trade.routes.has(b)))
	for p: String in ids:
		var at := _to_screen(Defs.trade_cities[p].pos)
		taken.append(Rect2(at - Vector2(8, 8), Vector2(16, 16)))
	_label(city.name, home, 16.0, 20, taken, HOME_COLOR, true, true)
	for p: String in ids:
		var info: Dictionary = Defs.trade_cities[p]
		var pos := _to_screen(info.pos)
		var partner := city.trade.routes.has(p)
		var is_open: bool = partner and city.trade.routes[p].open
		var rad := 8.0 if partner else 5.5
		if p == _selected or p == _hover:
			_canvas.draw_circle(pos, rad + 7.0, Color(1, 0.9, 0.5, 0.45), true, -1.0, true)
		_canvas.draw_circle(pos, rad + 2.0, Color(0.16, 0.09, 0.04), true, -1.0, true)
		_canvas.draw_circle(pos, rad, Color(0.98, 0.80, 0.30) if is_open else (Color(0.96, 0.91, 0.80) if partner else Color(0.66, 0.60, 0.52)), true, -1.0, true)
		_label(info.name, pos, rad + 4.0, 19 if partner else 16, taken, UITheme.ACCENT if p == _selected else UITheme.INK, partner or _zoom > 1.8, partner)
	# eigene Kolonie
	var star := PackedVector2Array()
	for i in 10:
		var a := -PI / 2 + i * PI / 5
		var rr := 15.0 if i % 2 == 0 else 6.5
		star.append(home + Vector2(cos(a), sin(a)) * rr)
	_canvas.draw_colored_polygon(star, HOME_COLOR)
	star.append(star[0])
	_canvas.draw_polyline(star, Color(1, 0.9, 0.6), 2.0, true)


## Ortsschild neben einem Punkt. Sucht einen freien Platz; ist keiner da, entfällt es, außer must ist gesetzt.
func _label(text: String, at: Vector2, gap: float, size: int, taken: Array[Rect2], ink: Color, must: bool, strong: bool) -> void:
	var font := UITheme.bold_font
	size = roundi(size * lerpf(1.0, 1.25, (_zoom - 1.0) / (ZOOM_MAX - 1.0)))
	var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	var box := ts + Vector2(14, 2)
	var best := Rect2()
	var found := false
	for o: Vector2 in [Vector2(-0.5, -1), Vector2(-0.5, 1), Vector2(1, -0.5), Vector2(-1, -0.5), Vector2(0.6, -1), Vector2(-1.6, -1), Vector2(0.6, 1), Vector2(-1.6, 1)]:
		var p := at
		if o.y == -0.5:
			p += Vector2(gap if o.x > 0 else -gap - box.x, -box.y * 0.5)
		else:
			p += Vector2(-box.x * 0.5 if o.x == -0.5 else (2.0 if o.x > 0 else -box.x - 2.0), gap if o.y > 0 else -gap - box.y)
		var r := Rect2(p, box)
		if not found and best.size == Vector2.ZERO:
			best = r
		if taken.all(func(t: Rect2): return not t.intersects(r)):
			best = r
			found = true
			break
	if not found and not must:
		return
	taken.append(best)
	_canvas.draw_style_box(_plate if strong else _plate_dim, best)
	_canvas.draw_string(font, best.position + Vector2(7, 1 + font.get_ascent(size)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)


## Länder- und Meeresnamen, gesperrt gesetzt und mit der Karte vergrößert
func _draw_regions(scale: float) -> void:
	var font := UITheme.title_font
	for l: Array in _proj.labels:
		var size := maxi(16, roundi(float(l[3]) * scale * 1.05))
		var gap := float(l[5]) * scale
		var sea: bool = l[4] == "sea"
		var width := -gap
		for ch: String in l[0]:
			width += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + gap
		_canvas.draw_set_transform(_to_screen([l[1], l[2]]), deg_to_rad(float(l[6])))
		var ink := Color(0.92, 0.97, 0.95, 0.92) if sea else Color(1.0, 0.96, 0.84, 0.96)
		var halo := Color(0.04, 0.14, 0.20, 0.75) if sea else Color(0.20, 0.11, 0.04, 0.85)
		for pass_ in 2:
			var x := -width * 0.5
			for ch: String in l[0]:
				if pass_ == 0:
					_canvas.draw_string_outline(font, Vector2(x, size * 0.35), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(6, size / 4), halo)
				else:
					# feine Kontur in Schriftfarbe: kräftigt die dünnen Striche der Titelschrift
					_canvas.draw_string_outline(font, Vector2(x, size * 0.35), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 1, ink)
					_canvas.draw_string(font, Vector2(x, size * 0.35), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)
				x += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + gap
	_canvas.draw_set_transform(Vector2.ZERO)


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
		if _press != Vector2.INF and (_panning or e.position.distance_to(_press) > 5.0):
			_panning = true
			_canvas.mouse_default_cursor_shape = Control.CURSOR_DRAG
			_set_view(_zoom, _center - e.relative / _map_rect().size)
			return
		var h := _city_at(e.position)
		if h != _hover:
			_hover = h
			_canvas.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != "" else Control.CURSOR_ARROW
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			zoom_by(1.18, e.position)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			zoom_by(1.0 / 1.18, e.position)
		elif e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if e.pressed:
				_press = e.position
				return
			var clicked: bool = not _panning and e.button_index == MOUSE_BUTTON_LEFT
			_press = Vector2.INF
			_panning = false
			_canvas.mouse_default_cursor_shape = Control.CURSOR_ARROW
			var c := _city_at(e.position) if clicked else ""
			if c != "":
				_selected = c
				_fill_panel()
				Audio.play("click")
	elif e is InputEventMagnifyGesture:
		zoom_by(e.factor, e.position)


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
		var l := UITheme.label("Von %s aus gibt es keinen Handelsweg nach %s." % [city.name, info.name])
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
		b.disabled = not city.can_pay(cost)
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
