class_name TradeSettings
extends RefCounted
## Tabelle der Handelseinstellungen je Ware.


static func build(city: City) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 5
	g.add_theme_constant_override("h_separation", 22)
	g.add_theme_constant_override("v_separation", 4)
	for t in ["", "Ware", "Im Lager", "Handel", "Vorrat"]:
		var l := UITheme.label(t, "Value")
		l.add_theme_color_override("font_color", UITheme.ACCENT)
		g.add_child(l)
	var stock := {}
	for b: Building in city.buildings.values():
		if b.kind == "storage":
			for k in b.stock:
				stock[k] = int(stock.get(k, 0)) + int(b.stock[k])
	# Wer kauft / verkauft was?
	var buyers := {}
	var sellers := {}
	for p: String in city.trade.routes:
		var info: Dictionary = Defs.trade_cities[p]
		for k in info.buys:
			buyers[k] = true
		for k in info.sells:
			sellers[k] = true
	for good in Defs.all_goods:
		g.add_child(UITheme.thumb("icon_" + good, Vector2(32, 32)))
		g.add_child(UITheme.label(Defs.good_name(good)))
		g.add_child(UITheme.label(str(int(stock.get(good, 0)))))
		var ob := OptionButton.new()
		ob.focus_mode = Control.FOCUS_NONE
		ob.add_item("kein Handel", 0)
		ob.add_item("Import", 1)
		ob.add_item("Export", 2)
		ob.set_item_disabled(1, not sellers.has(good))
		ob.set_item_disabled(2, not buyers.has(good))
		ob.select(["none", "import", "export"].find(city.trade.mode(good)))
		ob.custom_minimum_size.x = 150
		g.add_child(ob)
		var sp := SpinBox.new()
		sp.min_value = 0
		sp.max_value = 400
		sp.step = 10
		sp.value = city.trade.keep(good)
		sp.focus_mode = Control.FOCUS_NONE
		sp.tooltip_text = "Export: Mindestvorrat, der nicht verkauft wird.\nImport: Zielvorrat in den Lagern."
		sp.value_changed.connect(func(v): city.trade.set_keep(good, int(v)))
		ob.item_selected.connect(func(i): city.trade.set_mode(good, ["none", "import", "export"][i]))
		g.add_child(sp)
	return g
