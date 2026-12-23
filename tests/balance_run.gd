extends Node
## Lange Probepartie ohne Darstellung, gespielt vom automatischen Statthalter:
## godot --headless --path . res://tests/balance_run.tscn -- --map=tiber --years=25 [--no-trade] [--no-luxury] [--greedy]
## Gibt je Spieljahr eine Zeile aus. Damit lassen sich Preise und Löhne nach Änderungen an den Spielwerten vergleichen.

const AutoMayor := preload("res://tests/auto_mayor.gd")


func _ready() -> void:
	var map := "tiber"
	var years := 25
	var flags := OS.get_cmdline_user_args()
	for a in flags:
		if a.begins_with("--map="):
			map = a.trim_prefix("--map=")
		elif a.begins_with("--years="):
			years = int(a.trim_prefix("--years="))
	var t0 := Time.get_ticks_msec()
	var c := City.create(map)
	var mayor := AutoMayor.new(c)
	mayor.trades = not "--no-trade" in flags
	mayor.luxury = not "--no-luxury" in flags
	mayor.greedy = "--greedy" in flags
	var ranks := {}
	var thinking := 0
	c.rank_changed.connect(func(r: int) -> void: ranks[Defs.ranks[r].name] = snappedf(c.month_index() / 12.0, 0.1))
	print("%s %s" % [map, " ".join(flags)])
	print("Jahr  Einw Patr Rang  Kasse  Tief | Steuer Export Gesch |  Lohn Unterh Abgabe  Bauten Import | Stimm Arbl%% St%% | Warten Geld/Material/Platz")
	for y in years:
		var low := c.treasury
		for m in 12:
			var t1 := Time.get_ticks_msec()
			mayor.month()
			thinking += Time.get_ticks_msec() - t1
			for i in Defs.TICKS_PER_MONTH:
				c.step()
			low = mini(low, c.treasury)
		var sum: Dictionary = c.records.last
		print("%4d %5d %4d %4d %6d %5d | %6d %6d %5d | %5d %6d %6d %7d %6d | %5.0f %5.0f %3d | %d/%d/%d" % [y + 1, c.population, c.patricians, c.rank, c.treasury, low,
				sum.taxes, sum.exports, sum.gifts, sum.wages, sum.upkeep, sum.tribute, sum.construction, sum.imports, c.sentiment, c.unemployment_percent(), c.tax_rate,
				mayor.waits.money, mayor.waits.materials, mayor.waits.place])
		mayor.waits = {"money": 0, "materials": 0, "place": 0}
	print("Ränge nach Jahren: ", ranks)
	print("Gebaut: ", mayor.built, "  Trümmerfelder: ", mayor.ruins)
	print("Ohne Bauplatz: ", mayor._hopeless.keys(), "  freie Blöcke: ", mayor.free_blocks.size())
	print("Lager: ", Defs.MATERIALS.map(func(g: String) -> String: return "%s %d" % [g, c.material_stock(g)]), "  Routen: ", c.trade.routes.keys().filter(c.trade.is_open))
	var miss := {}
	var levels := {}
	for b: Building in c.buildings.values():
		if b.is_house():
			levels[b.name()] = int(levels.get(b.name(), 0)) + 1
			miss[b.missing] = int(miss.get(b.missing, 0)) + 1
	print("Häuser: ", levels, "  es fehlt: ", miss)
	var goods := {}
	for b: Building in c.buildings.values():
		if b.kind == "storage":
			for g: String in b.stock:
				goods[g] = int(goods.get(g, 0)) + int(b.stock[g])
	print("Waren in Speichern: ", goods)
	var room := 0
	var jobs := 0
	for b: Building in c.buildings.values():
		room += b.capacity() - b.pop if b.is_house() and b.level > 0 else 0
		jobs += b.needs_workers()
	print("Freier Wohnraum %d, Stellen %d, Arbeitskräfte %d" % [room, jobs, c.workforce])
	print("Rechenzeit %.0f s, davon Statthalter %.0f s" % [(Time.get_ticks_msec() - t0) / 1000.0, thinking / 1000.0])
	get_tree().quit()
