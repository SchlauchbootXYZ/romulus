extends Node
## Headless-Tests: godot --headless --path . res://tests/run_tests.tscn

var _failed := 0
var _passed := 0
var _current := ""


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	for m in get_method_list():
		var n: String = m.name
		if n.begins_with("test_") and n != "test_":
			_current = n
			var before := _failed
			var checks := _passed + _failed
			call(n)
			if _passed + _failed == checks:
				check(false, "keine Prüfung ausgeführt (Skriptfehler?)")
			print(("  ok    " if _failed == before else "  FEHLER") + "  " + n)
	print("\n%d Prüfungen bestanden, %d fehlgeschlagen (%.1f s)" % [_passed, _failed, (Time.get_ticks_msec() - t0) / 1000.0])
	get_tree().quit(1 if _failed > 0 else 0)


func check(cond: bool, what: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("    %s: %s" % [_current, what])


func run_months(city: City, months: int) -> void:
	for i in months * Defs.TICKS_PER_MONTH:
		city.step()


# ---------------------------------------------------------------- Karten
func test_maps_generate() -> void:
	for id in Defs.map_ids_sorted():
		var c := City.create(id)
		var m := c.map
		check(m.has_road(m.entry.x, m.entry.y), "%s: Eingang ist Straße" % id)
		check(m.has_road(m.exit.x, m.exit.y), "%s: Ausgang ist Straße" % id)
		check(c.connected(m.entry, m.exit), "%s: Via verbindet Eingang und Ausgang" % id)
		check(m.sea_entry.x >= 0 and m.is_water(m.sea_entry.x, m.sea_entry.y), "%s: Seezugang ist Wasser" % id)
		var land := 0
		for i in m.size * m.size:
			if m.is_free(i % m.size, i / m.size):
				land += 1
		check(land > m.size * m.size / 3, "%s: genug Bauland (%d)" % [id, land])


func test_generation_deterministic() -> void:
	var a := MapGenerator.generate("campania")
	var b := MapGenerator.generate("campania")
	check(a.terrain == b.terrain and a.roads == b.roads, "gleicher Seed ergibt gleiche Karte")


# ---------------------------------------------------------------- Bauregeln
func test_placement_rules() -> void:
	var c := City.create("tiber")
	var m := c.map
	var water := Vector2i(-1, -1)
	var poor := Vector2i(-1, -1)
	for y in range(10, m.size - 10):
		for x in range(10, m.size - 10):
			if water.x < 0 and m.is_water(x, y) and m.is_water(x + 1, y + 1):
				water = Vector2i(x, y)
			if poor.x < 0 and c.can_place("house", x, y).ok and c._avg_fertility(x, y, 3) < 80.0 \
					and c.can_place("house", x + 1, y + 1).ok:
				poor = Vector2i(x, y)
	check(not c.can_place("house", water.x, water.y).ok, "kein Haus auf Wasser")
	check(poor.x >= 0, "unfruchtbares Bauland gefunden")
	check(not c.can_place("farm_wheat", poor.x, poor.y).ok, "keine Farm auf unfruchtbarem Boden")
	check(not c.can_place("fishing_wharf", poor.x, poor.y).ok, "Fischerei braucht Ufer")
	check(not c.can_place("senate", poor.x, poor.y).ok, "Senat erst ab höherem Rang")
	var money := c.treasury
	var b := c.place("house", poor.x, poor.y)
	check(b != null, "Haus gebaut")
	check(c.treasury == money - int(Defs.building("house").cost), "Baukosten abgezogen")
	check(not c.can_place("house", poor.x + 1, poor.y).ok, "Felder belegt")
	check(c.place_road(poor.x + 2, poor.y), "Straße gebaut")
	check(not c.place_road(poor.x + 2, poor.y), "keine doppelte Straße")
	c.demolish(poor.x, poor.y)
	check(c.building_at(poor.x, poor.y) == null, "Haus abgerissen")


func test_shore_buildings() -> void:
	var c := City.create("campania")
	c.rank = 3
	var found := false
	for y in range(5, c.map.size - 5):
		for x in range(5, c.map.size - 5):
			var r := c.can_place("dock", x, y)
			if r.ok:
				found = true
				check(r.side in ["px", "py", "nx", "ny"], "Wasserseite erkannt")
				var d := c.place("dock", x, y)
				check(d != null and d.sprite_key().begins_with("dock_"), "Hafen-Sprite je Seite")
				var wt := c.walker_ai.dock_water_tile(d)
				check(c.map.is_water(wt.x, wt.y), "Anlegestelle liegt im Wasser")
				var p := c.water_grid.get_id_path(c.map.sea_entry, wt)
				check(not p.is_empty(), "Schiffe erreichen den Hafen")
				return
	check(found, "Hafenplatz gefunden")


# ---------------------------------------------------------------- Simulation
func test_city_grows() -> void:
	var c := City.create("tiber")
	var area := DemoBuilder.build(c, 3)
	check(area.size.x > 0, "Demo-Stadt gebaut")
	var houses := c.buildings_of_kind("house").size()
	check(houses >= 30, "genug Häuser (%d)" % houses)
	run_months(c, 18)
	check(c.population > 300, "Bevölkerung wächst (%d)" % c.population)
	var max_level := 0
	for b: Building in c.buildings_of_kind("house"):
		max_level = maxi(max_level, b.level)
	check(max_level >= 3, "Häuser entwickeln sich (max. Stufe %d)" % max_level)
	var food := 0
	for b: Building in c.buildings.values():
		if b.kind in ["storage", "market"]:
			for f in Defs.food_goods:
				food += int(b.stock.get(f, 0))
	check(food > 0, "Nahrung im Umlauf (%d)" % food)
	check(c.employed > 0, "Arbeiter beschäftigt (%d/%d)" % [c.employed, c.workforce])
	check(c.records.this.taxes > 0 or c.records.last.taxes > 0, "Steuern eingenommen")
	check(not c.walkers.is_empty(), "Walker unterwegs (%d)" % c.walkers.size())
	print("    Bevölkerung %d, Kasse %d, Walker %d, Stimmung %.0f, max. Stufe %d" % [c.population, c.treasury, c.walkers.size(), c.sentiment, max_level])


func test_save_load_roundtrip() -> void:
	var c := City.create("africa")
	DemoBuilder.build(c, 2)
	run_months(c, 6)
	var text := JSON.stringify(c.to_dict())
	var c2 := City.from_dict(JSON.parse_string(text))
	check(c2.buildings.size() == c.buildings.size(), "Gebäude erhalten")
	check(c2.walkers.size() == c.walkers.size(), "Walker erhalten")
	check(c2.population == c.population, "Bevölkerung erhalten (%d/%d)" % [c2.population, c.population])
	check(c2.treasury == c.treasury and c2.tick == c.tick, "Kasse und Zeit erhalten")
	check(c2.map.roads == c.map.roads, "Straßen erhalten")
	run_months(c2, 2)
	check(c2.population > 0, "Simulation läuft nach dem Laden weiter")


func test_fire_creates_ruins() -> void:
	var c := City.create("tiber")
	DemoBuilder.build(c, 2)
	var victim: Building = null
	for b: Building in c.buildings_of_kind("house"):
		victim = b
		break
	var x := victim.x
	var y := victim.y
	c.start_fire(victim)
	check(victim.burning > 0, "Haus brennt")
	for i in 600:
		c.step()
	var b := c.building_at(x, y)
	check(b == null or b.kind == "ruin" or b.burning == 0, "Feuer endet")
	if b and b.kind == "ruin":
		check(c.demolish(x, y) >= 0 and c.building_at(x, y) == null, "Ruine räumbar")


func test_trade_route() -> void:
	var c := City.create("tiber")
	DemoBuilder.build(c, 3)
	run_months(c, 2)
	c.treasury = 20000
	var cost := c.trade.route_cost("roma")
	check(cost > 0 and cost < 2000, "Routenkosten plausibel (%d)" % cost)
	check(c.trade.open_route("roma"), "Route nach Roma eröffnet")
	check(c.treasury == 20000 - cost, "Route bezahlt")
	# Weizen exportieren: Lager füllen
	var wh: Building = c.buildings_of_kind("storage")[0]
	wh.stock["wheat"] = 300
	c.trade.set_mode("wheat", "export")
	c.trade.set_keep("wheat", 0)
	var before := c.treasury
	run_months(c, 9)
	check(int(c.trade.routes.roma.sold.get("wheat", 0)) > 0, "Weizen verkauft (%d)" % int(c.trade.routes.roma.sold.get("wheat", 0)))
	check(c.records.this.exports > 0 or c.records.last.exports > 0, "Exporterlös verbucht")
	print("    Kasse vorher %d, nachher %d; %s" % [before, c.treasury, c.trade.history.slice(0, 2)])


func test_gods_and_festival() -> void:
	var c := City.create("tiber")
	c.treasury = 5000
	c.population = 500
	check(c.hold_festival("ceres"), "Fest gefeiert")
	check(float(c.favor.ceres) >= 79.0, "Gunst steigt")
	check(not c.hold_festival("ceres"), "Fest nicht sofort wiederholbar")
