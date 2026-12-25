class_name InfoPanel
extends PanelContainer
## Infofenster zum ausgewählten Gebäude.

var hud: Hud
var building: Building
var _timer := 0.0
var _body: VBoxContainer


func setup(h: Hud) -> void:
	hud = h
	visible = false
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	custom_minimum_size = Vector2(410, 0)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	position = Vector2(10, 0)
	_body = UITheme.vbox(6)
	add_child(_body)
	hud.city.building_removed.connect(func(b):
		if b == building:
			close())


func show_building(b: Building) -> void:
	building = b
	visible = true
	_rebuild()


func close() -> void:
	visible = false
	building = null
	hud.view.select(null)


## Schließt das Fenster, ohne die Auswahl anzurühren
func dismiss() -> void:
	visible = false
	building = null


func _process(delta: float) -> void:
	if not visible:
		return
	_timer -= delta
	var hovered := get_global_rect().has_point(get_global_mouse_position())
	if _timer <= 0.0 and not hovered:
		_timer = 0.6
		_rebuild()
	# unten links verankert halten
	var vh := get_parent_area_size().y
	position = Vector2(10, vh - size.y - 40)


## Erklärt die eingefärbte Reichweite auf der Karte.
func _reach_text(b: Building) -> String:
	if hud.view.selected != b or Aqueducts.is_source(b):
		return ""
	var radius := int(b.def.get("desirability", [0, 0])[1])
	match hud.view.reach.kind:
		"service":
			var n := hud.view.reached.size()
			return "Reichweite (blau): %d %s" % [n, "Gebäude" if b.def.get("service", "") in ["fire", "repair"] else ("Haus" if n == 1 else "Häuser")]
		"good":
			return "Verschönert die Umgebung, Reichweite (grün): %s" % UITheme.plural(radius, "Feld", "Felder")
		"bad":
			return "Stört die Umgebung, Reichweite (rot): %s" % UITheme.plural(radius, "Feld", "Felder")
	return ""


func _rebuild() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	var b := building
	if b == null or not hud.city.buildings.has(b.id):
		visible = false
		return
	var city := hud.city
	# Kopf
	var head := UITheme.hbox(10)
	head.add_child(UITheme.thumb(b.sprite_key(), Vector2(88, 72)))
	var tv := UITheme.vbox(0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(UITheme.label(b.name(), "Title", 20))
	tv.add_child(UITheme.label(_subtitle(b), "Small"))
	head.add_child(tv)
	if Building.turns(b.type) > 1:
		var turn := UITheme.icon_button("rotate", "Gebäude drehen (E oder Q)", func():
			hud.view.rotate_tool(1)
			_rebuild())
		turn.custom_minimum_size = Vector2(34, 34)
		turn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		head.add_child(turn)
	if b.kind != "ruin" and b.burning <= 0:
		var move := UITheme.icon_button("move", "Gebäude versetzen (Doppelklick auf das Gebäude)", func(): hud.view.start_move(b))
		move.custom_minimum_size = Vector2(34, 34)
		move.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		head.add_child(move)
	var x := UITheme.icon_button("close", "Schließen (Esc)", close)
	x.custom_minimum_size = Vector2(34, 34)
	x.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	head.add_child(x)
	_body.add_child(head)
	_body.add_child(UITheme.meander(true, 10))
	var reach_text := _reach_text(b)
	if reach_text != "":
		_body.add_child(UITheme.label(reach_text, "Small"))
	var desc: String = b.def.get("desc", "")
	if b.kind == "ruin":
		desc = "Überreste von „%s“. Der Wiederaufbau räumt die Trümmer gleich mit weg." % Defs.building(b.ruin_of).get("name", "Gebäude") if b.ruin_of != "" else "Überreste eines Gebäudes."
	if desc != "":
		var d := UITheme.label(desc, "Small")
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size.x = 380
		_body.add_child(d)
	_body.add_child(HSeparator.new())
	if b.burning > 0:
		_warn("Das Gebäude brennt! Vigiles sind alarmiert.")
	elif b.kind not in ["decoration", "ruin", "waterworks"] and not city.has_access(b):
		_warn("Keine Straße in Reichweite – das Gebäude kann nicht arbeiten.")
	match b.kind:
		"house":
			_house(b)
		"farm", "workshop":
			_producer(b)
		"storage":
			_storage(b)
		"market":
			_market(b)
		"service":
			_service(b)
		"dock":
			_dock(b)
		"ruin":
			_ruin(b)
		"waterworks":
			_waterworks(b)
	_perks(b)
	if b.needs_workers() > 0:
		_workers(b)
	if b.kind not in ["decoration", "ruin"]:
		_risks(b)
	if b.is_house() and b.level > 0 and b.burning <= 0:
		_style(b)


## Was das Gebäude für die ganze Stadt bewirkt
func _perks(b: Building) -> void:
	var lines := PackedStringArray()
	var perks: Dictionary = b.def.get("perks", {})
	for what: String in perks:
		var v := float(perks[what])
		match what:
			"tax":
				lines.append("Steuern +%d %%" % roundi(v * 100))
			"sell":
				lines.append("Verkaufspreise +%d %%" % roundi(v * 100))
			"route":
				lines.append("Seerouten −%d %% Kosten" % roundi(v * 100))
			"visits":
				lines.append("Schiffe kommen %d %% früher" % roundi(v * 100))
			"cargo":
				lines.append("Schiffsladung +%d je Ware" % int(v))
			"favor":
				lines.append("Gunst aller Götter +%d" % int(v))
			"fire":
				lines.append("Brandgefahr −%d %%" % roundi(v * 100))
			"mood":
				lines.append("Stimmung +%d" % int(v))
	if not lines.is_empty():
		_row("Wirkung", ", ".join(lines))


func _subtitle(b: Building) -> String:
	match b.kind:
		"house":
			return "Wohnhaus · Stufe %d von %d" % [b.level, b.levels().size() - 1]
		"farm":
			return "Erzeuger · %s" % Defs.good_name(b.def.produces)
		"workshop":
			return "Werkstatt · %s → %s" % [" + ".join(b.def.inputs.keys().map(Defs.good_name)), Defs.good_name(b.def.produces)]
		"storage":
			return "Lager · %d von %d Einheiten" % [b.stock_total(), b.capacity_storage()]
		"service":
			return Defs.SERVICE_NAMES.get(b.def.service, "Dienst")
		"decoration", "public":
			var d: Array = b.def.desirability
			return "Schmuck · Attraktivität %+d, Reichweite %d" % [int(d[0]), int(d[1])]
	return Defs.BUILD_CATEGORY_NAMES.get(b.def.get("category", ""), "")


func _warn(text: String) -> void:
	var l := UITheme.label(text)
	l.add_theme_color_override("font_color", UITheme.BAD)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 380
	_body.add_child(l)


func _row(caption: String, value: String, color := UITheme.INK) -> void:
	var h := UITheme.hbox(8)
	var c := UITheme.label(caption)
	c.add_theme_color_override("font_color", UITheme.INK_DIM)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(c)
	var v := UITheme.label(value, "Value", 15)
	v.add_theme_color_override("font_color", color)
	h.add_child(v)
	_body.add_child(h)


func _bar(caption: String, value: float, color: Color) -> void:
	var h := UITheme.hbox(8)
	var c := UITheme.label(caption)
	c.custom_minimum_size.x = 110
	c.add_theme_color_override("font_color", UITheme.INK_DIM)
	h.add_child(c)
	var p := ProgressBar.new()
	p.min_value = 0
	p.max_value = 100
	p.value = value
	p.show_percentage = false
	p.custom_minimum_size = Vector2(0, 12)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(5)
	p.add_theme_stylebox_override("fill", fill)
	h.add_child(p)
	_body.add_child(h)


func _house(b: Building) -> void:
	var city := hud.city
	if b.level == 0:
		_row("Bewohner", "noch niemand")
		var l := UITheme.label("Ein Bauplatz. Einwanderer kommen, wenn die Stadt einen guten Ruf hat und eine Straße zur Via führt." if b.house_type() == "pleb" else "Patrizier ziehen erst ein, wenn die Umgebung prächtig ist (Attraktivität ≥ 18) und alles für eine Domus bereitsteht.", "Small")
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 380
		_body.add_child(l)
		if b.house_type() == "patrician":
			_needs(b, 1)
		return
	_row("Bewohner", "%d / %d" % [b.pop, b.capacity()])
	if b.house_type() == "pleb":
		_row("davon arbeitsfähig", str(int(b.pop * Defs.WORKER_RATIO)))
	var foods := []
	for f in Defs.food_goods:
		if b.food.get(f, 0.0) >= 0.1:
			foods.append("%s %d" % [Defs.good_name(f), int(round(b.food[f]))])
	_row("Vorräte", ", ".join(foods) if not foods.is_empty() else "keine", UITheme.INK if not foods.is_empty() else UITheme.INK_DIM)
	var goods := []
	for g in Defs.HOUSE_GOODS:
		if b.goods.get(g, 0.0) >= 0.05:
			goods.append(Defs.good_name(g))
	if not goods.is_empty():
		_row("Waren", ", ".join(goods))
	_row("Steuern", "werden gezahlt" if b.tax_timer > 0 else "kein Steuereintreiber", UITheme.GOOD if b.tax_timer > 0 else UITheme.WARN)
	_row("Attraktivität", "%+.1f" % b.desirability)
	if b.problem != "":
		_warn("Verfällt bald – es fehlt: %s" % b.problem)
	if b.level + 1 < b.levels().size():
		_needs(b, b.level + 1)
	else:
		var l := UITheme.label("Höchste Stufe erreicht – ein Schmuckstück der Stadt!", "Small")
		l.add_theme_color_override("font_color", UITheme.GOOD)
		_body.add_child(l)


## Bauform, Dachfarbe und Putz zum Anklicken
func _style(b: Building) -> void:
	_body.add_child(HSeparator.new())
	var forms := CityView.look_count(b.type, 0, b)
	var h := UITheme.hbox(6)
	var c := UITheme.label("Bauform")
	c.add_theme_color_override("font_color", UITheme.INK_DIM)
	c.custom_minimum_size.x = 80
	h.add_child(c)
	for step: int in [-1, 1]:
		var btn := UITheme.button("‹" if step < 0 else "›", func():
			hud.view.cycle_look(0, step)
			refresh_soon(), "")
		btn.custom_minimum_size = Vector2(34, 30)
		btn.tooltip_text = "Andere Bauform (V)"
		h.add_child(btn)
		if step < 0:
			var n := UITheme.label("%d von %d" % [b.variant % forms + 1, forms], "Value", 15)
			n.custom_minimum_size.x = 74
			n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			h.add_child(n)
	_body.add_child(h)
	for part: int in [1, 2]:
		var colors: Array = Defs.ROOF_COLORS if part == 1 else Defs.PLASTER_COLORS
		var row := UITheme.hbox(6)
		var cap := UITheme.label("Dach" if part == 1 else "Putz")
		cap.add_theme_color_override("font_color", UITheme.INK_DIM)
		cap.custom_minimum_size.x = 80
		row.add_child(cap)
		for i in colors.size():
			row.add_child(_swatch(b, part, i, colors[i]))
		_body.add_child(row)


func _swatch(b: Building, part: int, i: int, color: Array) -> Button:
	var s := Button.new()
	s.focus_mode = Control.FOCUS_NONE
	s.custom_minimum_size = Vector2(28, 28)
	s.tooltip_text = "%s (%s)" % [color[0], "B" if part == 1 else "N"]
	var on := int(b.look()[part]) == i
	for state: String in ["normal", "hover", "pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = color[1] if i > 0 else Color(1, 1, 1, 0.35)
		box.set_corner_radius_all(14)
		box.set_border_width_all(3 if on else 2 if state == "hover" else 1)
		box.border_color = UITheme.INK if on or state == "hover" else UITheme.INK_DIM
		s.add_theme_stylebox_override(state, box)
	if i == 0:
		s.text = "–"
	s.pressed.connect(func():
		var l := b.look()
		l[part] = i
		hud.view.set_building_look(b, l)
		Audio.play("click", -6.0)
		refresh_soon())
	return s


## Neu aufbauen, sobald der laufende Klick abgeschlossen ist
func refresh_soon() -> void:
	_rebuild.call_deferred()


func _needs(b: Building, lvl: int) -> void:
	var info: Dictionary = b.levels()[lvl]
	_body.add_child(UITheme.label("Für „%s“ (%d Bewohner) braucht es:" % [info.name, int(info.pop)], "Heading", 14))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 12)
	flow.custom_minimum_size.x = 380
	var needs: Dictionary = info.needs
	for k: String in needs:
		var ok: bool
		var name: String
		if k == "food":
			name = "%d× Nahrung" % int(needs[k])
			ok = b.food_types() >= int(needs[k])
		elif k in Defs.food_goods or k in Defs.HOUSE_GOODS:
			name = Defs.good_name(k)
			ok = b.has_ware(k)
		else:
			name = Defs.SERVICE_NAMES.get(k, k)
			ok = b.services.has(k)
		flow.add_child(_check(name, ok))
	if float(info.desirability) > -50:
		flow.add_child(_check("Attraktivität %d" % int(info.desirability), b.desirability >= float(info.desirability)))
	_body.add_child(flow)


func _check(text: String, ok: bool) -> Label:
	var l := UITheme.label(("✔ " if ok else "✘ ") + text)
	l.add_theme_color_override("font_color", UITheme.GOOD if ok else UITheme.BAD)
	return l


func _producer(b: Building) -> void:
	var good: String = b.def.produces
	for chain: Array in Defs.CHAINS:
		if b.type in chain:
			_body.add_child(ChainView.strip(chain, b.type))
	_bar("Produktion", b.progress, Color(0.75, 0.6, 0.25))
	if b.kind == "workshop":
		for inp: String in b.def.inputs:
			var need := int(b.def.inputs[inp])
			_row("Vorrat %s" % Defs.good_name(inp), "%d / %d je Fertigung" % [int(b.stock.get(inp, 0)), need],
					UITheme.INK if int(b.stock.get(inp, 0)) >= need else UITheme.WARN)
	_row("Fertig: %s" % Defs.good_name(good), "%d Einheiten" % int(b.stock.get(good, 0)))
	if b.def.get("requires", "") == "fertile":
		_row("Bodenqualität", "%d %%" % roundi(b.fertility_factor * 100.0))
	var carts := 0
	for wid in b.walker_ids:
		var w: Walker = hud.city.walkers.get(wid)
		if w and w.role == "cart":
			carts += 1
	if int(b.stock.get(good, 0)) >= Defs.CART_LOAD * 2 and carts == 0:
		_warn("Lager voll – kein Abnehmer erreichbar (Lager, Kornspeicher oder Werkstatt bauen).")
	var year := 2880.0 / float(b.def.cycle) * float(b.def.batch)
	_row("Leistung bei voller Belegschaft", "≈ %d / Jahr" % roundi(year * (b.fertility_factor if b.def.get("requires", "") == "fertile" else 1.0)))


func _storage(b: Building) -> void:
	_bar("Belegung", 100.0 * b.stock_total() / maxf(1.0, b.capacity_storage()), Color(0.6, 0.5, 0.3))
	_body.add_child(UITheme.label("Annehmen:", "Heading", 14))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	for g in Defs.all_goods:
		if not b.accept.has(g):
			continue
		if b.def.get("storage") == "food" and Defs.goods[g].category != "food":
			continue
		var cb := CheckBox.new()
		cb.focus_mode = Control.FOCUS_NONE
		cb.text = "%s  %d" % [Defs.good_name(g), int(b.stock.get(g, 0))]
		cb.button_pressed = b.accept[g]
		cb.toggled.connect(func(on): b.accept[g] = on)
		grid.add_child(cb)
	_body.add_child(grid)


func _market(b: Building) -> void:
	var lines := []
	for g in Defs.food_goods + Defs.HOUSE_GOODS:
		var n := int(b.stock.get(g, 0))
		if n > 0:
			lines.append("%s %d" % [Defs.good_name(g), n])
	_row("Angebot", ", ".join(lines) if not lines.is_empty() else "leer – Einkäuferin holt Waren aus Speichern", UITheme.INK if not lines.is_empty() else UITheme.WARN)


func _service(b: Building) -> void:
	var god: String = b.def.get("god", "")
	if god != "":
		var g: Dictionary = Defs.gods[god]
		_row("Gottheit", "%s, %s" % [g.name, g.title])
		_bar("Gunst", float(hud.city.favor[god]), Color(0.75, 0.6, 0.9))
	var n := 0
	for wid in b.walker_ids:
		if hud.city.walkers.has(wid):
			n += 1
	_row("Unterwegs", "%d %s" % [n, Defs.walkers.get(b.def.walker, {}).get("name", "Walker")])


func _dock(b: Building) -> void:
	var open := 0
	for p in hud.city.trade.routes:
		if hud.city.trade.routes[p].open and hud.city.trade.routes[p].kind == "sea":
			open += 1
	_row("Seehandelsrouten", str(open))
	var l := UITheme.label("Schiffe legen hier an und handeln mit den Lagerhäusern, die über Straßen erreichbar sind.", "Small")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 380
	_body.add_child(l)


func _waterworks(b: Building) -> void:
	var net := hud.city.aqueducts.network(b)
	var fed := hud.city.aqueducts.fed
	if Aqueducts.is_source(b):
		var fountains: Array = net.works.keys().filter(func(id): return hud.city.buildings[id].type == "nymphaeum")
		_row("Leitung", UITheme.plural(net.tiles.size(), "Bogen", "Bögen"))
		_row("Gespeiste Nymphäen", "%d von %d" % [fountains.filter(func(id): return fed.has(id)).size(), fountains.size()])
		if fountains.is_empty():
			_warn("Noch kein Nymphäum angeschlossen. Ziehe einen Aquädukt von hier in die Stadt.")
	elif fed.has(b.id):
		_row("Wasser", "fließt", UITheme.GOOD)
		_row("Versorgte Häuser", str(hud.view.reached.size()))
	else:
		_row("Wasser", "trocken", UITheme.BAD)
		var source: bool = net.works.keys().any(func(id): return Aqueducts.is_source(hud.city.buildings[id]))
		if hud.city.aqueducts.reached.has(b.id):
			_warn("Die Leitung speist schon %d Nymphäen je Quelle. Schließe ein weiteres Schöpfwerk oder eine Quellfassung an." % Aqueducts.FOUNTAINS_PER_SOURCE)
		elif source:
			_warn("Das Wasser kommt hier nicht an, denn es fließt nur eben oder bergab. Führe die Leitung ohne Steigung hierher oder fasse weiter oben am Hang eine Quelle.")
		else:
			_warn("Verbinde das Nymphäum über einen Aquädukt mit einem Schöpfwerk am Wasser oder einer Quellfassung am Berg.")


func _ruin(b: Building) -> void:
	var city := hud.city
	var site := city.ruin_site(b)
	var check := city.can_rebuild(b)
	if not site.is_empty():
		_row("Kosten", UITheme.plural(int(Defs.building(site.type).cost), "Denar", "Denare"))
		var need := City.materials_for(site.type, 1, Defs.SALVAGE)
		if not need.is_empty():
			_row("Baustoffe", City.materials_text(need))
	if not check.ok:
		_warn("Wiederaufbau nicht möglich: %s." % check.reason)
	var h := UITheme.hbox(8)
	var clear := UITheme.button("Trümmer räumen", func():
		city.history.begin("Trümmer räumen")
		city.clear_ruin(b)
		city.history.commit()
		close())
	h.add_child(clear)
	var again := UITheme.button("Wieder aufbauen", func():
		city.history.begin("Wiederaufbau")
		var built := city.rebuild_ruin(b)
		city.history.commit()
		if built:
			hud.view.select(built)
			show_building(built)
		else:
			_rebuild())
	again.disabled = not check.ok
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(again)
	_body.add_child(h)


func _workers(b: Building) -> void:
	var eff := b.efficiency()
	_row("Arbeiter", "%d / %d" % [b.workers, b.needs_workers()], UITheme.GOOD if eff >= 1.0 else UITheme.WARN if eff > 0 else UITheme.BAD)


func _risks(b: Building) -> void:
	_body.add_child(HSeparator.new())
	_bar("Brandgefahr", b.fire_risk, Color(0.9, 0.45, 0.2))
	_bar("Baufälligkeit", b.damage, Color(0.6, 0.55, 0.5))
	var demolish := UITheme.button("Abreißen", func():
		if hud.city.buildings.has(b.id):
			hud.city.history.begin("Abreißen")
			hud.city.demolish(b.x, b.y)
			hud.city.history.commit()
			Audio.play("demolish")
		close())
	demolish.size_flags_horizontal = Control.SIZE_SHRINK_END
	_body.add_child(demolish)
