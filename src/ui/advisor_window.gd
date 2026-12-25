class_name AdvisorWindow
extends PanelContainer
## Berater: Übersicht, Arbeit, Finanzen, Bevölkerung, Versorgung, Produktion, Götter, Handel.

const TABS := ["overview", "labor", "finance", "population", "supply", "production", "gods", "trade"]
const TAB_NAMES := ["Übersicht", "Arbeit", "Finanzen", "Bevölkerung", "Versorgung", "Produktion", "Götter", "Handel"]
const TAB_ICONS := {"production": "industry"}

var hud: Hud
var city: City
var _tabs: TabContainer
var _pages: Dictionary = {}
var _timer := 0.0


func setup(h: Hud) -> void:
	hud = h
	city = h.city
	visible = false
	set_anchors_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(1010, 680)
	var v := UITheme.vbox(8)
	add_child(v)
	v.add_child(UITheme.window_head("Die Berater der Stadt", "advisors", hide))
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_tabs)
	for i in TABS.size():
		var scroll := ScrollContainer.new()
		scroll.name = TAB_NAMES[i]
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var page := UITheme.vbox(8)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(page)
		_tabs.add_child(scroll)
		_tabs.set_tab_icon(i, UITheme.icon(TAB_ICONS.get(TABS[i], TABS[i])))
		_pages[TABS[i]] = page
	_tabs.tab_changed.connect(func(_i): _refresh())


func open(tab: String) -> void:
	visible = true
	_tabs.current_tab = maxi(0, TABS.find(tab))
	_refresh()
	_center()
	UITheme.appear(self)


func _center() -> void:
	var vs := get_parent_area_size()
	position = ((vs - size) * 0.5).round()
	# möglichst nicht über Übersichtskarte und Baumenü
	position.x = clampf(position.x, 0.0, maxf(0.0, vs.x - Hud.SIDE_WIDTH - size.x))


func _process(delta: float) -> void:
	if not visible:
		return
	_center()
	_timer -= delta
	# nicht unter dem Mauszeiger und nicht, während ein Regler gezogen wird
	if _timer <= 0.0 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not get_global_rect().has_point(get_global_mouse_position()):
		_timer = 1.0
		_refresh()


func _refresh() -> void:
	var tab: String = TABS[_tabs.current_tab]
	var page: VBoxContainer = _pages[tab]
	for c in page.get_children():
		page.remove_child(c)
		c.queue_free()
	call("_page_" + tab, page)


# ---------------------------------------------------------------- Bausteine
func _text(page: Control, t: String, variation := "") -> Label:
	var l := UITheme.label(t, variation)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 860
	page.add_child(l)
	return l


func _table(page: Control, cols: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 26)
	g.add_theme_constant_override("v_separation", 4)
	page.add_child(g)
	return g


func _cell(g: GridContainer, t: String, color := UITheme.INK, bold := false) -> Label:
	var l := UITheme.label(t, "Value" if bold else "")
	l.add_theme_color_override("font_color", color)
	g.add_child(l)
	return l


func _meter(value: float, color: Color, width := 260.0) -> ProgressBar:
	var p := ProgressBar.new()
	p.max_value = 100
	p.value = value
	p.show_percentage = false
	p.custom_minimum_size = Vector2(width, 14)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(5)
	p.add_theme_stylebox_override("fill", fill)
	return p


# ---------------------------------------------------------------- Übersicht
func _page_overview(page: VBoxContainer) -> void:
	var r := city.rank
	page.add_child(UITheme.label("%s – %s" % [city.name, Defs.ranks[r].name], "Heading", 20))
	if r + 1 < Defs.ranks.size():
		var nxt: Dictionary = Defs.ranks[r + 1]
		var h := UITheme.hbox(12)
		h.add_child(UITheme.label("Nächster Rang: %s bei %s Einwohnern" % [nxt.name, UITheme.money(int(nxt.pop))]))
		var prev := int(Defs.ranks[r].pop)
		h.add_child(_meter(100.0 * (city.population - prev) / maxf(1.0, int(nxt.pop) - prev), UITheme.GOLD))
		page.add_child(h)
	else:
		page.add_child(UITheme.label("Die Stadt hat den höchsten Rang erreicht. Ave!"))
	page.add_child(HSeparator.new())
	page.add_child(UITheme.label("Stimmung der Bürger", "Heading"))
	var h2 := UITheme.hbox(12)
	h2.add_child(_meter(city.sentiment, UITheme.GOOD if city.sentiment >= 50 else UITheme.WARN))
	h2.add_child(UITheme.label("%d von 100" % roundi(city.sentiment)))
	page.add_child(h2)
	var factors := []
	if city.unemployment_percent() > 8:
		factors.append("Arbeitslosigkeit von %d %% bedrückt die Menschen." % roundi(city.unemployment_percent()))
	if city.tax_rate > 10:
		factors.append("Die Steuern (%d %%) gelten als zu hoch." % city.tax_rate)
	elif city.tax_rate < 7:
		factors.append("Die niedrigen Steuern (%d %%) werden geschätzt." % city.tax_rate)
	if city.wage > City.DEFAULT_WAGE:
		factors.append("Die guten Löhne freuen die Arbeiter.")
	elif city.wage < City.DEFAULT_WAGE:
		factors.append("Die Löhne sind kärglich.")
	if city.population < 400:
		factors.append("Pioniergeist: Siedler kommen gern in eine junge Kolonie.")
	for f in factors:
		_text(page, "• " + f)
	page.add_child(HSeparator.new())
	page.add_child(UITheme.label("Was den Häusern fehlt", "Heading"))
	var missing := {}
	var problems := {}
	var houses := 0
	for b: Building in city.buildings.values():
		if not b.is_house() or b.level == 0:
			continue
		houses += 1
		if b.missing != "" and b.missing != "Höchste Stufe erreicht":
			missing[b.missing] = int(missing.get(b.missing, 0)) + 1
		if b.problem != "":
			problems[b.problem] = int(problems.get(b.problem, 0)) + 1
	if houses == 0:
		_text(page, "Noch wohnt niemand in der Stadt. Baue Straßen von der Via aus und setze Wohnhäuser daneben.")
	var keys := missing.keys()
	keys.sort_custom(func(a, b): return missing[a] > missing[b])
	for k in keys.slice(0, 6):
		var n: int = missing[k]
		_text(page, ("• 1 Haus braucht %s, um aufzusteigen." % k) if n == 1 else "• %d Häuser brauchen %s, um aufzusteigen." % [n, k])
	for k in problems:
		var m: int = problems[k]
		var l := _text(page, ("• 1 Haus verfällt, weil %s fehlt." % k) if m == 1 else "• %d Häuser verfallen, weil %s fehlt." % [m, k])
		l.add_theme_color_override("font_color", UITheme.BAD)


# ---------------------------------------------------------------- Arbeit
func _page_labor(page: VBoxContainer) -> void:
	page.add_child(UITheme.label("Arbeitskräfte", "Heading", 20))
	_text(page, "%d Arbeitsfähige, davon %d beschäftigt. Arbeitslos: %d %%. Freie Stellen: %d." % [
			city.workforce, city.employed, roundi(city.unemployment_percent()), _open_jobs()])
	page.add_child(HSeparator.new())
	_text(page, "Arbeiter werden anteilig verteilt. Bevorzugte Bereiche werden zuerst voll besetzt – in der Reihenfolge, in der du sie markierst.", "Small")
	var g := _table(page, 5)
	for t in ["Bereich", "Bedarf", "Besetzt", "", "Vorrang"]:
		_cell(g, t, UITheme.ACCENT, true)
	for cat in Defs.LABOR_CATEGORIES:
		_cell(g, Defs.LABOR_NAMES[cat])
		var need := int(city.labor_need.get(cat, 0))
		var have := int(city.labor_have.get(cat, 0))
		_cell(g, str(need))
		_cell(g, str(have), UITheme.GOOD if have >= need else UITheme.WARN)
		g.add_child(_meter(100.0 * have / maxf(1.0, need), UITheme.GOOD if have >= need else UITheme.WARN, 200))
		var pos := city.labor_priority.find(cat)
		var b := UITheme.button(("%d." % (pos + 1)) if pos >= 0 else "–", func():
			if cat in city.labor_priority:
				city.labor_priority.erase(cat)
			else:
				city.labor_priority.append(cat)
			city._labor_dirty = true
			city._update_labor()
			_refresh())
		b.custom_minimum_size.x = 60
		b.tooltip_text = "Vorrang setzen oder aufheben"
		g.add_child(b)
	page.add_child(HSeparator.new())
	page.add_child(UITheme.label("Lohn", "Heading"))
	var h := UITheme.hbox(12)
	var s := HSlider.new()
	s.min_value = 2
	s.max_value = 12
	s.value = city.wage
	s.custom_minimum_size.x = 300
	s.focus_mode = Control.FOCUS_NONE
	var l := UITheme.label("")
	var upd := func(v):
		city.wage = int(v)
		l.text = "%d Dn je Arbeiter und Jahr (Rom zahlt %d) – Kosten ≈ %s Dn/Jahr" % [city.wage, City.DEFAULT_WAGE, UITheme.money(city.employed * city.wage)]
	upd.call(city.wage)
	s.value_changed.connect(upd)
	h.add_child(s)
	h.add_child(l)
	page.add_child(h)


func _open_jobs() -> int:
	var n := 0
	for c in city.labor_need:
		n += int(city.labor_need[c]) - int(city.labor_have[c])
	return n


# ---------------------------------------------------------------- Finanzen
func _page_finance(page: VBoxContainer) -> void:
	page.add_child(UITheme.label("Stadtkasse: %s Denare" % UITheme.money(city.treasury), "Heading", 20))
	var h := UITheme.hbox(12)
	h.add_child(UITheme.label("Steuersatz"))
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 25
	s.value = city.tax_rate
	s.custom_minimum_size.x = 300
	s.focus_mode = Control.FOCUS_NONE
	var l := UITheme.label("")
	var upd := func(v):
		city.tax_rate = int(v)
		l.text = "%d %% – erwartete Einnahmen ≈ %s Dn/Jahr" % [city.tax_rate, UITheme.money(_tax_estimate())]
	upd.call(city.tax_rate)
	s.value_changed.connect(upd)
	h.add_child(s)
	h.add_child(l)
	page.add_child(h)
	var reg := 0
	var pop := 0
	for b: Building in city.buildings.values():
		if b.is_house() and b.pop > 0:
			pop += b.pop
			if b.tax_timer > 0:
				reg += b.pop
	_text(page, "%d %% der Bevölkerung werden von Steuereintreibern erfasst." % (roundi(100.0 * reg / pop) if pop > 0 else 0), "Small")
	if city.tribute_rate() > 0.0:
		_text(page, "Als %s gibt die Stadt %d %% ihrer Steuern an Rom ab." % [Defs.ranks[city.rank].name, roundi(city.tribute_rate() * 100)], "Small")
	page.add_child(HSeparator.new())
	var g := _table(page, 3)
	_cell(g, "", UITheme.ACCENT, true)
	_cell(g, "Dieses Jahr", UITheme.ACCENT, true)
	_cell(g, "Letztes Jahr", UITheme.ACCENT, true)
	var rows := [["Einnahmen", ""], ["Steuern", "taxes"], ["Exporte", "exports"], ["Geschenke der Götter", "gifts"],
			["Ausgaben", ""], ["Löhne", "wages"], ["Instandhaltung", "upkeep"], ["Abgabe an Rom", "tribute"], ["Bauten & Routen", "construction"], ["Importe", "imports"], ["Feste", "festivals"]]
	for r in rows:
		if r[1] == "":
			_cell(g, r[0], UITheme.ACCENT, true)
			_cell(g, "")
			_cell(g, "")
			continue
		_cell(g, "   " + r[0])
		_cell(g, UITheme.money(int(city.records.this.get(r[1], 0))))
		_cell(g, UITheme.money(int(city.records.last.get(r[1], 0))))
	var net_this := 0
	var net_last := 0
	for k in ["taxes", "exports", "gifts"]:
		net_this += int(city.records.this.get(k, 0))
		net_last += int(city.records.last.get(k, 0))
	for k in ["wages", "upkeep", "tribute", "construction", "imports", "festivals"]:
		net_this -= int(city.records.this.get(k, 0))
		net_last -= int(city.records.last.get(k, 0))
	_cell(g, "Saldo", UITheme.ACCENT, true)
	_cell(g, UITheme.money(net_this), UITheme.GOOD if net_this >= 0 else UITheme.BAD, true)
	_cell(g, UITheme.money(net_last), UITheme.GOOD if net_last >= 0 else UITheme.BAD, true)


func _tax_estimate() -> int:
	var t := 0.0
	for b: Building in city.buildings.values():
		if b.is_house() and b.pop > 0 and b.tax_timer > 0:
			t += b.pop * float(b.levels()[b.level].wealth) * city.tax_rate / 100.0
	return int(t * (1.0 + city.perk("tax")))


# ---------------------------------------------------------------- Bevölkerung
func _page_population(page: VBoxContainer) -> void:
	page.add_child(UITheme.label("%s Einwohner – %s Plebejer, %s Patrizier" % [UITheme.money(city.population), UITheme.money(city.plebs), UITheme.money(city.patricians)], "Heading", 20))
	var chart := PopChart.new()
	chart.values = city.pop_history
	chart.custom_minimum_size = Vector2(860, 190)
	page.add_child(chart)
	_text(page, ("Entwicklung des letzten Monats" if city.pop_history.size() == 1 else "Entwicklung der letzten %d Monate" % city.pop_history.size()), "Small")
	page.add_child(HSeparator.new())
	var g := _table(page, 4)
	for t in ["Wohnstufe", "Häuser", "Bewohner", "Platz"]:
		_cell(g, t, UITheme.ACCENT, true)
	for ht in ["pleb", "patrician"]:
		var levels := Defs.house_levels(ht)
		for lvl in levels.size():
			var n := 0
			var p := 0
			var cap := 0
			for b: Building in city.buildings.values():
				if b.is_house() and b.house_type() == ht and b.level == lvl:
					n += 1
					p += b.pop
					cap += b.capacity()
			if n == 0:
				continue
			_cell(g, levels[lvl].name)
			_cell(g, str(n))
			_cell(g, str(p))
			_cell(g, str(cap))


# ---------------------------------------------------------------- Versorgung
func _page_supply(page: VBoxContainer) -> void:
	page.add_child(UITheme.label("Vorräte und Erzeugung", "Heading", 20))
	var stock := {}
	var prod := {}
	for b: Building in city.buildings.values():
		if b.kind in ["storage", "market"]:
			for g in b.stock:
				stock[g] = int(stock.get(g, 0)) + int(b.stock[g])
		if b.kind in ["farm", "workshop"] and b.is_active():
			var g: String = b.def.produces
			prod[g] = float(prod.get(g, 0.0)) + b.yearly_output()
	var food_need := city.population * Defs.FOOD_PER_PERSON_YEAR
	var food_prod := 0.0
	for f in Defs.food_goods:
		food_prod += float(prod.get(f, 0.0))
	_text(page, "Die Stadt isst etwa %d Einheiten Nahrung im Jahr und erzeugt %d." % [roundi(food_need), roundi(food_prod)])
	var g := _table(page, 4)
	for t in ["Ware", "Im Lager", "Erzeugung / Jahr", "Handel"]:
		_cell(g, t, UITheme.ACCENT, true)
	for good in Defs.all_goods:
		var s := int(stock.get(good, 0))
		var p := roundi(float(prod.get(good, 0.0)))
		if s == 0 and p == 0 and city.trade.mode(good) == "none":
			continue
		_cell(g, Defs.good_name(good))
		_cell(g, str(s))
		_cell(g, str(p))
		_cell(g, {"none": "–", "import": "Import", "export": "Export"}[city.trade.mode(good)])


# ---------------------------------------------------------------- Produktion
func _page_production(page: VBoxContainer) -> void:
	page.add_child(UITheme.label("Produktionsketten", "Heading", 20))
	_text(page, "Vom Rohstoff bis zur fertigen Ware. Die Zahlen nennen die Erzeugung im Jahr bei heutiger Belegschaft. Rot markiert ist, was fehlt oder nicht nachkommt.", "Small")
	for chain: Array in Defs.CHAINS:
		page.add_child(HSeparator.new())
		page.add_child(ChainView.overview(city, chain))


# ---------------------------------------------------------------- Götter
func _page_gods(page: VBoxContainer) -> void:
	page.add_child(UITheme.label("Die Götter Roms", "Heading", 20))
	_text(page, "Jeder Gott möchte Tempel – etwa einen je 600 Einwohner. Zufriedene Götter segnen die Stadt, vernachlässigte zürnen. Ein Fest kostet %s Dn und stimmt einen Gott sofort gnädig." % UITheme.money(city.festival_cost()), "Small")
	for god: String in Defs.gods:
		var gd: Dictionary = Defs.gods[god]
		var h := UITheme.hbox(14)
		var key := "temple_" + god
		h.add_child(UITheme.thumb(key, Vector2(70, 56)))
		var v := UITheme.vbox(2)
		v.custom_minimum_size.x = 230
		v.add_child(UITheme.label(gd.name, "Heading"))
		v.add_child(UITheme.label(gd.title, "Small"))
		h.add_child(v)
		var f := float(city.favor[god])
		var v2 := UITheme.vbox(2)
		v2.add_child(_meter(f, UITheme.GOOD if f >= 60 else UITheme.WARN if f >= 30 else UITheme.BAD, 240))
		var mood := "erfreut" if f >= 80 else "wohlgesonnen" if f >= 60 else "gleichgültig" if f >= 40 else "verärgert" if f >= 20 else "zornig"
		v2.add_child(UITheme.label("%s · %d Tempel" % [mood, city.temples_of(god)], "Small"))
		v2.custom_minimum_size.x = 260
		h.add_child(v2)
		var unlocked := city.is_unlocked(key)
		var b := UITheme.button("Fest feiern", func():
			city.hold_festival(god)
			_refresh())
		b.disabled = not unlocked or city.festival_cooldown.has(god) or not city.can_pay(city.festival_cost())
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if city.festival_cooldown.has(god):
			b.tooltip_text = "Erst in %s wieder möglich" % UITheme.plural(int(city.festival_cooldown[god]), "Monat", "Monaten")
		h.add_child(b)
		page.add_child(h)
		var eff := []
		if city.effects.has(god + "_blessing"):
			eff.append("Segen wirkt noch %s" % UITheme.plural(int(city.effects[god + "_blessing"]), "Monat", "Monate"))
		if city.effects.has(god + "_wrath"):
			eff.append("Zorn wirkt noch %s" % UITheme.plural(int(city.effects[god + "_wrath"]), "Monat", "Monate"))
		if not eff.is_empty():
			_text(page, "     " + ", ".join(eff), "Small")


# ---------------------------------------------------------------- Handel
func _page_trade(page: VBoxContainer) -> void:
	var h := UITheme.hbox(12)
	h.add_child(UITheme.label("Handel", "Heading", 20))
	h.add_child(UITheme.spacer())
	h.add_child(UITheme.button("Zur Weltkarte", func():
		hide()
		hud.world.open()))
	page.add_child(h)
	_text(page, "Lege fest, welche Waren gehandelt werden. Beim Export bleibt der Mindestvorrat in den Lagern, beim Import wird bis zum Zielvorrat eingekauft. Händler kommen nur über offene Routen.", "Small")
	page.add_child(TradeSettings.build(city))
