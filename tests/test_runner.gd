extends Node
## Headless-Tests: godot --headless --path . res://tests/run_tests.tscn
## Nur einzelne: … res://tests/run_tests.tscn -- --only=test_roles,test_weather

var _failed := 0
var _passed := 0
var _current := ""


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	var only := Game.arg("only").split(",", false)
	for m in get_method_list():
		var n: String = m.name
		if n.begins_with("test_") and n != "test_" and (only.is_empty() or n in only):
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


## Freies, waagerechtes Stück Land der Größe n×n
func _free_area(c: City, n: int) -> Vector2i:
	for y in range(4, c.map.size - n - 4):
		for x in range(4, c.map.size - n - 4):
			var ok := true
			for i in n * n:
				if not c.map.is_free(x + i % n, y + i / n):
					ok = false
					break
			if ok:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func test_paths_and_plazas() -> void:
	var c := City.create("tiber")
	var o := _free_area(c, 8)
	check(o.x >= 0, "freies Land gefunden")
	var money := c.treasury
	for i in 8:
		check(c.place_path(o.x + i, o.y), "Feldweg gebaut")
	check(money - c.treasury == 8 * int(Defs.building("path").cost), "Feldweg kostet den Listenpreis")
	check(c.map.has_road(o.x, o.y), "Feldweg zählt als Straßenanschluss")
	check(not c.can_place("house", o.x, o.y).ok, "Feldweg ist belegt")
	var h := c.place("house", o.x, o.y + 1)
	c._recompute_roads()
	check(h != null and c.has_access(h), "Haus am Feldweg ist angeschlossen")
	check(c.upgrade_path(o.x, o.y) and c.map.roads[c.map.idx(o.x, o.y)] == CityMap.ROAD, "Feldweg zur Straße ausgebaut")
	check(not c.upgrade_path(o.x, o.y), "Straße lässt sich nicht erneut ausbauen")
	# Platz als Fläche: auf freiem Land und über dem Feldweg, von Beginn an
	var d0 := c.map.desirability[c.map.idx(o.x + 3, o.y + 5)]
	for y in 3:
		for x in 3:
			check(c.place_plaza(o.x + 4 + x, o.y + y), "Platz gebaut")
	c._update_desirability()
	c._recompute_roads()
	check(c.connected(o, Vector2i(o.x + 5, o.y + 2)), "Platz ist begehbar und verbunden")
	check(not c.can_place_plaza(h.x, h.y), "kein Platz auf Gebäuden")
	check(c.map.desirability[c.map.idx(o.x + 3, o.y + 2)] > d0, "Platz hebt die Attraktivität")
	# Wegsuche: Straße mit Umweg schlägt den Feldweg nicht, gleich lange Straße schon
	check(c.road_grid.get_point_weight_scale(Vector2i(o.x + 1, o.y)) > 1.0, "Feldweg ist langsamer")
	check(is_equal_approx(c.road_grid.get_point_weight_scale(o), 1.0), "Straße hat normales Tempo")
	var again := City.from_dict(c.to_dict()) if c.has_method("to_dict") else null
	if again:
		check(again.map.roads == c.map.roads, "Beläge überstehen Speichern und Laden")
		check(again.road_grid.get_point_weight_scale(Vector2i(o.x + 1, o.y)) > 1.0, "Wegtempo nach dem Laden")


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
	# Speicher und Märkte können gerade leer sein, wenn die Marktfrauen alles verteilt haben: entscheidend sind die Häuser
	var fed := c.buildings_of_kind("house").filter(func(b): return b.food_types() > 0).size()
	check(fed >= houses / 2, "Nahrung kommt in den Häusern an (%d von %d)" % [fed, houses])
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


func test_rebuild_ruin() -> void:
	var c := City.create("tiber")
	DemoBuilder.build(c, 2)
	c.treasury = 5000
	var b: Building = c.buildings_of_kind("house")[0]
	c.rotate_building(b)
	var was := [b.type, b.x, b.y, b.rot, b.variant]
	c.remove_building(b, true)
	var last := Vector2i(b.x + b.size - 1, b.y + b.size - 1)
	# Speichern und Laden darf das Grundstück nicht vergessen
	c = City.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	var r := c.building_at(last.x, last.y)
	check(r.kind == "ruin" and c.ruin_parts(r).size() == b.size * b.size, "Ruine kennt ihr ganzes Grundstück")
	c.treasury = 0
	check(not c.can_rebuild(r).ok and c.rebuild_ruin(r) == null and c.building_at(b.x, b.y).kind == "ruin", "Ohne Geld kein Wiederaufbau")
	c.treasury = 5000
	var n := c.rebuild_ruin(r)
	check(n != null and [n.type, n.x, n.y, n.rot, n.variant] == was, "Gebäude steht wieder wie zuvor")
	check(c.treasury == 5000 - int(b.def.cost), "Wiederaufbau kostet den Baupreis")
	check(c.buildings.values().all(func(o): return o.kind != "ruin"), "Trümmer sind geräumt")
	# Älterer Spielstand ohne gemerktes Grundstück
	c.remove_building(n, true)
	for o: Building in c.buildings_of_kind("ruin"):
		o.site = {}
	n = c.rebuild_ruin(c.building_at(last.x, last.y))
	check(n != null and n.x == was[1] and n.y == was[2], "Ruine aus altem Spielstand aufgebaut")
	# Uferbauten behalten ihre Wasserseite
	for w: Building in c.buildings.values():
		if w.side != "":
			var side := w.side
			var at := Vector2i(w.x, w.y)
			c.remove_building(w, true)
			for p: Building in c.buildings_of_kind("ruin"):
				n = c.rebuild_ruin(p)
				break
			check(n != null and Vector2i(n.x, n.y) == at and n.side == side, "Uferbau wieder aufgebaut")
			break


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


func test_rotation() -> void:
	var c := City.create("tiber")
	c.treasury = 50000
	var spot := _free_spot(c, 5)
	var x := spot.x
	var y := spot.y
	# Straße auf der Ostseite: Das Haus wendet sich von selbst dorthin
	for i in 5:
		c.place_road(x + 2, y + i)
	var b := c.place("house", x, y, true)
	check(b != null and b.rot == 1 and not b.rot_fixed, "Haus wendet sich zur Straße")
	c.rotate_building(b, 1)
	check(b.rot == 2 and b.rot_fixed, "Haus gedreht")
	c._face_road(b)
	check(b.rot == 2, "Von Hand gedrehtes Haus bleibt so stehen")
	c.rotate_building(b, -3)
	check(b.rot == 3, "Drehen läuft in beide Richtungen um")
	var w := c.place("well", x, y + 3, true, 2 % Building.turns("well"))
	check(w != null and w.rot == 2 % Building.turns("well"), "Ausrichtung beim Bauen vorgeben")
	var c2 := City.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	var b2 := c2.building_at(x, y)
	check(b2 != null and b2.rot == 3 and b2.rot_fixed, "Ausrichtung gespeichert")


func test_parks() -> void:
	var c := City.create("tiber")
	c.treasury = 50000
	var spot := _free_spot(c, 5)
	c._update_desirability()
	var before := c.map.desirability[c.map.idx(spot.x + 1, spot.y + 1)]
	for i in 3:
		check(c.place("plant_oak", spot.x + i, spot.y) != null, "Baum %d gepflanzt" % (i + 1))
	c._update_desirability()
	check(c.map.desirability[c.map.idx(spot.x + 1, spot.y + 1)] > before, "Bäume verschönern die Umgebung")
	check(c.demolish(spot.x, spot.y) >= 0 and c.building_at(spot.x, spot.y) == null, "Baum wieder entfernt")


func test_images_imported() -> void:
	# Ein abgebrochener Import hinterlässt „valid=false“, das Bild fehlt dann im fertigen Spiel
	var broken := []
	for dir in ["res://assets/sprites", "res://assets/ui"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".import") and "valid=false" in FileAccess.get_file_as_string(dir + "/" + f):
				broken.append(f)
	check(broken.is_empty(), "Alle Bilder sind eingelesen: %s" % [broken])


func test_landscape() -> void:
	var missing := []
	var keys := []
	for style in ["mixed", "pine", "palm"]:
		for i in 24:
			keys.append("tree_%s_%d" % [style, i + 1])
	for kind in ["rock", "ore", "marble"]:
		for i in 10:
			keys.append("rock_%s_%d" % [kind, i + 1])
		for size in [2, 3]:
			for i in 4:
				keys.append("crag_%s_%d_%d" % [kind, size, i])
	for axis in ["x", "y"]:
		for part in 4:
			keys.append("bridge_%s_%d" % [axis, part])
	for mask in 16:
		for i in 2:
			keys.append("quay_%d_%d" % [mask, i])
	for kind: String in ["land", "bank", "step", "join"]:
		for k in 4:
			for i in 2:
				keys.append("quay_%s_%d_%d" % [kind, k, i])
	var props := {"reed": 3, "shore": 3, "dune": 2, "tall": 3, "shrub": 3, "blade": 6, "bloom": 12, "lantern": 1}
	for kind: String in props:
		for i: int in props[kind]:
			keys.append("prop_%s_%d" % [kind, i])
	for k: String in keys:
		if not Sprites.has(k):
			missing.append(k)
	check(missing.is_empty(), "Landschaftsbilder vollständig: %s" % [missing])
	# Bergstöcke stehen nur auf Fels gleicher Art und überschneiden sich nicht
	for id: String in Defs.maps:
		var m := MapGenerator.generate(id)
		var used := {}
		var ok := true
		for c: Array in ObjectLayer.crag_plan(m):
			for k in c[1] * c[1]:
				var i := m.idx(c[0].x + k % c[1], c[0].y + k / c[1])
				ok = ok and not used.has(i) and m.terrain[i] == m.terrain[m.idx(c[0].x, c[0].y)] and m.is_rock(i % m.size, i / m.size)
				used[i] = true
		check(ok and not used.is_empty(), "Bergstöcke auf %s" % id)
	# Wassertiefe wächst vom Ufer weg: das Meer wird tief, ein Fluss bleibt flacher, Land bleibt trocken
	var deepest := {}
	var dry_ok := true
	for id in ["tiber", "campania"]:
		var layer := TerrainLayer.new()
		layer.city_map = MapGenerator.generate(id)
		var m := layer.city_map
		var depth := layer._water_depth()
		deepest[id] = 0
		for i in m.size * m.size:
			deepest[id] = maxi(deepest[id], depth[i * 4])
			if depth[i * 4] > 60 and not m.is_water(i % m.size, i / m.size):
				dry_ok = false
		layer.free()
	check(dry_ok, "Land hat keine Wassertiefe")
	check(deepest.campania > 200 and deepest.tiber > 40 and deepest.tiber < deepest.campania, "Meer tiefer als Fluss: %s" % [deepest])


## Tageslicht und Jahreszeiten gehen ohne Sprung ineinander über; Nachtlicht gehört zum richtigen Bild
func test_people() -> void:
	var missing := []
	for id: String in WorkScenes.SCENES:
		check(not Defs.building(id).is_empty(), "Szene gehört zu einem Gebäude: " + id)
		for a: Dictionary in WorkScenes.SCENES[id]:
			if not Sprites.has(WorkScenes.sprite_of(a)):
				missing.append(a.k)
	for a: Dictionary in WorkScenes.TEMPLE:
		if not Sprites.has(WorkScenes.sprite_of(a)):
			missing.append(a.k)
	for k: Array in Passersby.KINDS:
		if not Sprites.has(k[0]):
			missing.append(k[0])
	for g: Array in ObjectLayer.GROUPS:
		for k: String in g:
			if not Sprites.has("worker_" + k):
				missing.append(k)
	for id: String in ["theater", "amphitheater", "stadium", "circus"]:
		for r in ["", "_r1", "_r2", "_r3"]:
			if not Sprites.has(id + "_crowd" + r):
				missing.append(id + "_crowd" + r)
	check(missing.is_empty(), "Alle Figuren und Ränge haben ein Bild (%s)" % [missing.slice(0, 8)])
	# Blickrichtungen: Vierer- und Achterbögen
	check(ObjectLayer.facing_row(Vector2.DOWN, 2) == [0, true] and ObjectLayer.facing_row(Vector2.UP, 5) == [1, false], "Figuren schauen in Laufrichtung")
	check(ObjectLayer.facing_row(Vector2(-1, 1), 5) == [4, true] and ObjectLayer.facing_row(Vector2(1, 1), 5) == [2, false], "Gespanne kennen auch schräge Richtungen")
	# Verdeckung: Säulenhalle vorn verbirgt, freier Hof nicht
	var hall := [[Rect2(0, 2.5, 3, 0.5), 0.6]]
	check(WorkScenes.hidden(Vector2(1.5, 2.4), 0.0, hall) and not WorkScenes.hidden(Vector2(1.5, 0.5), 0.0, hall), "Wer hinter einer Mauer steht, ist verdeckt")
	# Rennbahn: Runden bleiben auf der Bahn und laufen ohne Sprung
	var lane: Dictionary = WorkScenes.SCENES.circus[3]
	var jump := 0.0
	var before: Vector2 = WorkScenes.pose(lane, 0.0, 0.3).p
	for i in range(1, 400):
		var pose := WorkScenes.pose(lane, i * 0.05, 0.3)
		jump = maxf(jump, before.distance_to(pose.p))
		before = pose.p
		if pose.p.x < 0.6 or pose.p.x > 4.2 or pose.p.y < 0.75 or pose.p.y > 3.15:
			jump = 99.0
	check(jump < 0.25, "Gespanne bleiben auf der Bahn und springen nicht (%.2f)" % jump)


func test_passersby() -> void:
	var c := City.create("tiber")
	DemoBuilder.build(c, 3)
	for i in 1500:
		c.step()
	var state := c.rng.state
	var walkers := c.walkers.size()
	var p := Passersby.new()
	p.update(c, 0.0)
	check(p.people.size() > 10, "Passanten sind unterwegs (%d bei %d Einwohnern)" % [p.people.size(), c.population])
	for i in 200:
		c.tick += 1
		p.update(c, 0.0)
	var astray := p.people.values().filter(func(w): return not c.map.has_road(w.tile.x, w.tile.y))
	check(astray.is_empty() and p.people.size() <= Passersby.target(c.population, 0.0), "Passanten bleiben auf den Straßen")
	check(c.rng.state == state and c.walkers.size() == walkers, "Passanten verändern die Simulation nicht")
	check(Passersby.target(900, 1.0) < Passersby.target(900, 0.0) / 2, "Nachts ist weniger los")


func test_roles() -> void:
	var missing := []
	for key: String in Sprites.entries:
		if (key.begins_with("walker_") or key.begins_with("worker_")) and key != "worker_ball" and Roles.about(key, 1).is_empty():
			missing.append(key)
	check(missing.is_empty(), "Jede Figur kennt ihre Rolle (fehlt: %s)" % ", ".join(missing))
	check(Roles.name_of(7, false) == Roles.name_of(7, false) and Roles.name_of(7, true).split(" ")[0].ends_with("a"), "Namen bleiben fest, Frauen tragen den Namen ihrer Familie")
	var c := City.create("tiber")
	DemoBuilder.build(c, 3)
	run_months(c, 2)
	var carter: Walker = null
	for i in 3000:
		c.step()
		for w: Walker in c.walkers.values():
			if w.role == "cart" and w.cargo.size() > 0 and c.buildings.has(w.target) and w.state != Walker.State.RETURN:
				carter = w
		if carter:
			break
	check(carter != null and Roles.about("walker_cart", carter.id, carter, null, c).text.contains(c.buildings[carter.target].name()), "Der Fuhrmann nennt Ladung und Ziel")
	var view := CityView.new()
	add_child(view)
	view.setup(c)
	view.camera.center_on_tile(Vector2(carter.tile))      # Figuren außerhalb des Bildes bekommen kein Sprite
	view.camera.force_update_scroll()
	view.objects._process(0.1)
	var id: int = carter.id
	var sp: Sprite2D = view.objects._walkers[id]
	view.objects._strollers.clear()
	var hit := view.objects.person_at(ObjectLayer.body_of(sp, sp.get_meta("key")).get_center())
	check(not hit.is_empty() and Roles.PEOPLE.size() > 70, "Ein Klick trifft die Figur")
	check(view.objects.person_at(Vector2(-90000, 0)).is_empty(), "Ein Klick daneben trifft niemanden")
	view.free()


func test_sports() -> void:
	var c := City.create("tiber")
	DemoBuilder.build(c, 3)
	for i in 1500:
		c.step()
	var houses := c.buildings_of_kind("house").filter(func(b): return b.pop > 0)
	c.sentiment = 50.0
	c._update_sentiment()
	var plain := c.sentiment
	for h: Building in houses:
		h.services["sport"] = Defs.SERVICE_DURATION
		h.services["races"] = Defs.SERVICE_DURATION
	c.sentiment = 50.0
	c._update_sentiment()
	check(c.sentiment > plain, "Sport und Wagenrennen heben die Stimmung (%.1f -> %.1f)" % [plain, c.sentiment])
	for id: String in ["ball_court", "palaestra", "stadium", "circus"]:
		var d := Defs.building(id)
		check(d.category == "culture" and Defs.walkers.has(d.walker) and Defs.SERVICE_NAMES.has(d.service), "%s ist vollständig beschrieben" % d.name)


func test_move_building() -> void:
	var c := City.create("tiber")
	var area := DemoBuilder.build(c, 3)
	run_months(c, 4)
	var house: Building = c.buildings_of_kind("house").filter(func(b): return b.pop > 0)[0]
	var before := [house.id, house.pop, house.level, house.variant, c.treasury, c.buildings.size(), c.walkers.size()]
	var from := Vector2i(house.x, house.y)
	var spot := Vector2i(-1, -1)
	for y in range(area.position.y - 12, area.end.y + 12):
		for x in range(area.position.x - 12, area.end.x + 12):
			if spot.x < 0 and c.map.in_bounds(x, y) and not area.grow(2).has_point(Vector2i(x, y)) and c.can_move(house, x, y).ok and c.auto_rot("house", x, y) >= 0:
				spot = Vector2i(x, y)
	check(spot.x >= 0, "Freier Platz gefunden")
	check(c.move_building(house, spot.x, spot.y), "Haus zieht um")
	check(c.building_at(spot.x, spot.y) == house and c.building_at(from.x, from.y) == null, "Alter Platz frei, neuer belegt")
	check([house.id, house.pop, house.level, house.variant, c.treasury, c.buildings.size(), c.walkers.size()] == before, "Bewohner, Stufe und Kasse bleiben, niemand wandert aus")
	check(c.can_move(house, spot.x, spot.y).ok and c.building_at(spot.x, spot.y) == house, "Der eigene Platz zählt beim Versetzen als frei")
	var other: Building = c.buildings_of_kind("house").filter(func(b): return b != house)[0]
	check(not c.move_building(house, other.x, other.y) and Vector2i(house.x, house.y) == spot, "Auf ein anderes Gebäude geht es nicht")
	check(c.move_building(house, from.x, from.y) and c.has_access(house), "Zurück an der Straße hat das Haus wieder Anschluss")
	# Unterwegs befindliche Karren finden die neue Tür
	for b: Building in c.buildings.values():
		if b.kind in ["storage", "workshop", "farm"] and not b.walker_ids.is_empty():
			var door := b.access
			c.walker_ai.reroute(b, door)
			for id in b.walker_ids:
				var w: Walker = c.walkers.get(id)
				if w and w.has_path():
					check(w.path[w.path_index].distance_squared_to(w.tile) <= 1, "Neuer Weg beginnt beim Karren")
	run_months(c, 2)
	c.start_fire(house)
	check(not c.can_move(house, spot.x, spot.y).ok, "Brennende Gebäude bleiben stehen")


func test_move_and_menu_in_view() -> void:
	var c := City.create("tiber")
	DemoBuilder.build(c, 3)
	run_months(c, 2)
	var view := CityView.new()
	add_child(view)
	view.setup(c)
	var house: Building = c.buildings_of_kind("house")[0]
	check(view.start_move(house) and view.tool == "move" and view.can_rotate_building(), "Doppelklick nimmt das Gebäude auf")
	view.hover = Vector2i(house.x, house.y)
	view._update_preview()
	check(view._plan.size() == 1 and view._plan[0].ok and Sprites.has(view._plan[0].key), "Vorschau zeigt das Haus selbst")
	view.cancel()
	check(view.tool == "" and view.moving == null and view.objects.lifted_id == 0, "Abbrechen lässt es stehen")
	view.start_move(house)
	c.remove_building(house)
	check(view.tool == "" and view.moving == null, "Verschwindet das Gebäude, endet das Versetzen")
	view.free()
	for id: String in QuickMenu.WAYS + QuickMenu.BUILDINGS:
		check(id == "demolish" or not Defs.building(id).is_empty(), "Baumenü kennt " + id)


func test_day_and_seasons() -> void:
	var smooth := true
	for i in 480:
		var a := DayCycle.light_at(i * 0.05)
		var b := DayCycle.light_at(fmod((i + 1) * 0.05, 24.0))
		smooth = smooth and absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.12
		var s := DayCycle.season_at(i * 0.025)
		var t := DayCycle.season_at(fmod((i + 1) * 0.025, 12.0))
		smooth = smooth and s[0].distance_to(t[0]) < 0.02 and absf(s[1] - t[1]) < 0.02 and s[2].distance_to(t[2]) < 0.05 and absf(s[3] - t[3]) < 0.02
	check(smooth, "Licht und Jahreszeiten ohne Sprünge")
	check(DayCycle.light_at(12.0) == Color.WHITE and DayCycle.glow_at(12.0) == 0.0, "Mittags unverändertes Licht, Lampen aus")
	check(DayCycle.darkness(0.0) == 1.0 and DayCycle.glow_at(23.0) == 1.0, "Nachts brennen die Lampen")
	var missing := []
	for key: String in Sprites.entries:
		if key.begins_with("house_") and not key.ends_with("_n") and not key.ends_with("_m") and not key.contains("_0_0") and not Sprites.has(key + "_n"):
			missing.append(key)
	check(missing.is_empty(), "Nachtlicht für alle Häuser: %s" % [missing])
	var c := City.create("tiber")
	DemoBuilder.build(c, 3, true)
	var view := CityView.new()
	add_child(view)
	view.setup(c)
	view.day.hour = 23.0
	view.day._apply()
	check(view.day.tint().get_luminance() < 0.6, "Nachts ist die Stadt dunkel")
	view.set_overlay("water")
	view.day._apply()
	check(view.day.tint() == Color.WHITE, "Mit Overlay bleibt es hell")
	view.free()
	Defs.view_turn = 0


## Eine Leitung direkt vor einem Gebäude liegt vor jedem Bildstreifen, den sie berührt
func test_aqueduct_sorting() -> void:
	var tex := Sprites.texture("farm_vines_0")
	var strips := ObjectLayer.make_strips(tex, Sprites.anchor("farm_vines_0"), Sprites.scale_of("farm_vines_0"), Vector2i(10, 10), 3)
	var ok := not strips.is_empty()
	for j in 3:
		for tile: Vector2i in [Vector2i(13, 10 + j), Vector2i(10 + j, 13)]:
			var top := Defs.iso(Vector2(tile))
			for sp: Sprite2D in strips:
				var x0 := sp.position.x
				var x1 := x0 + sp.region_rect.size.x * sp.scale.x
				if x1 > top.x - 31.0 and x0 < top.x + 31.0 and sp.position.y >= top.y + ObjectLayer.AQUEDUCT_SORT:
					ok = false
	for sp: Sprite2D in strips:
		sp.free()
	check(ok, "Leitung liegt vor dem Gebäude dahinter")


func test_goals() -> void:
	var c := City.create("tiber")
	var rewards := []
	c.goal_reached.connect(func(g): rewards.append(g.id))
	Goals.update(c)
	check(c.goal == 0 and Goals.current(c).id == "houses", "Eine leere Stadt beginnt mit dem ersten Ziel")
	DemoBuilder.build(c, 3, true)
	var before := c.treasury
	c.step()
	Goals.update(c)
	check(rewards == ["houses"] and c.treasury == before + int(Goals.LIST[0].reward), "Erstes Ziel bringt genau eine Belohnung")
	for i in 20:
		Goals.update(c)
	check(c.goal >= 4, "Weitere Ziele folgen der Reihe nach (%d)" % c.goal)
	var d: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict()))
	check(City.from_dict(d).goal == c.goal, "Zielstand wird gespeichert")
	check(Goals.resume(4, null) == 5 and Goals.resume(2, null) == 2 and Goals.resume(7, null) == 8 and Goals.resume(8, null) == 10 and Goals.resume(17, null) == Goals.LIST.size(), "Ältere Zielstände rücken um das neue Ziel weiter")
	d.erase("goal")
	d.erase("goal_id")
	var old := City.from_dict(d)
	check(old.goal == c.goal and old.treasury == c.treasury, "Alte Spielstände überspringen Erreichtes ohne Belohnung")
	for g: Dictionary in Goals.LIST:
		var p := Goals.progress(c, g.id)
		check(int(p[1]) > 0 and p[0] <= p[1], "Fortschritt von „%s“ ist gültig" % g.name)
		check(ResourceLoader.exists("res://assets/ui/icons/%s.svg" % g.icon), "Symbol von „%s“ vorhanden" % g.name)


func test_materials() -> void:
	var c := City.create("tiber")
	var spot := _free_spot(c, 4)
	c.reserve = {"timber": 0, "stone": 0, "clay": 0, "marble": 0}
	var need := City.materials_for("granary")
	check(not need.is_empty(), "Kornspeicher braucht Baustoffe")
	var no := c.can_place("granary", spot.x, spot.y)
	check(not no.ok and no.reason.begins_with("Es fehlt: ") and c.place("granary", spot.x, spot.y) == null, "Ohne Baustoffe wird nicht gebaut")
	for type in ["lumber_camp", "stone_quarry", "clay_pit", "warehouse", "house"]:
		check(City.materials_for(type).is_empty(), "%s geht immer, auch ohne Baustoffe" % type)

	# Erst der Bauhof, dann das Lagerhaus
	var store := c.place("warehouse", spot.x, spot.y, true)
	for g: String in need:
		c.reserve[g] = 1
		store.stock[g] = int(need[g]) + 4
	var site := _free_spot(c, 4)
	var money := c.treasury
	var b := c.place("granary", site.x, site.y)
	check(b != null and money - c.treasury == int(b.def.cost), "Mit Baustoffen wird gebaut und bezahlt")
	check(need.keys().all(func(g): return c.reserve[g] == 0 and int(store.stock[g]) == 5), "Material kommt vom Bauhof und aus dem Lagerhaus")
	c.demolish(site.x, site.y)
	check(need.keys().all(func(g): return c.reserve[g] == int(need[g]) / 2), "Abriss gibt die Hälfte zurück")
	b = c.place("granary", site.x, site.y, true)
	b.burning = 1
	c.reserve = {"timber": 0, "stone": 0, "clay": 0, "marble": 0}
	c.demolish(site.x, site.y)
	check(c.reserve.values().all(func(n): return n == 0), "Aus Flammen lässt sich nichts retten")
	check(City.materials_for("granary", 1, Defs.SALVAGE).keys().all(func(g): return City.materials_for("granary", 1, Defs.SALVAGE)[g] == ceili(need[g] / 2.0)), "Wiederaufbau braucht das halbe Material")

	# Spielstände mit und ohne Bauhof
	c.reserve.timber = 37
	var d: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict()))
	check(City.from_dict(d).reserve == c.reserve, "Bauhof übersteht Speichern und Laden")
	d.erase("reserve")
	check(City.from_dict(d).reserve == City.start_reserve("tiber"), "Alte Spielstände bekommen den Startvorrat")

	# Auf jeder Karte reicht der Anfang für ein Dorf, und die Rohstoffe sind zu finden
	for id in Defs.maps:
		var m := City.create(id)
		var sum := {}
		var cost := 0
		for type in ["well", "farm_wheat", "granary", "market", "prefecture", "engineer", "lumber_camp", "stone_quarry", "clay_pit", "warehouse"]:
			cost += int(Defs.building(type).cost)
			for g: String in City.materials_for(type):
				sum[g] = int(sum.get(g, 0)) + int(City.materials_for(type)[g])
		check(m.missing_materials(sum).is_empty() and cost < m.treasury, "%s: Startvorrat reicht für die ersten Gebäude" % id)
		for type in ["lumber_camp", "stone_quarry", "clay_pit"]:
			check(_any_site(m, type), "%s: Platz für %s vorhanden" % [id, type])
	for type: String in Defs.buildings:
		check(City.materials_for(type).keys().all(func(g): return g in Defs.MATERIALS), "%s: nur bekannte Baustoffe" % type)

	# Instandhaltung wird abgebucht und verbucht
	c = City.create("tiber")
	DemoBuilder.build(c, 3, true)
	var due := c.monthly_upkeep()
	run_months(c, 1)
	check(due > 0 and int(c.records.this.upkeep) >= due, "Instandhaltung kostet jeden Monat Geld")


## Abgabe an Rom, Steuerunmut und Lagerregeln
func test_chains() -> void:
	for chain: Array in Defs.CHAINS:
		for i in chain.size():
			var good: String = Defs.building(chain[i]).produces
			check(i + 1 == chain.size() or chain.slice(i + 1).any(func(t: String) -> bool: return Defs.building(t).inputs.has(good)), "%s hat in der Kette einen Abnehmer" % Defs.good_name(good))
	for id: String in Defs.buildings:
		for g: String in Defs.building(id).inputs:
			check(Defs.goods.has(g) and Defs.buildings.values().any(func(d: Dictionary) -> bool: return d.get("produces", "") == g), "%s: %s wird irgendwo erzeugt" % [id, g])
	for g: String in Defs.all_goods:
		check(Sprites.has("icon_" + g) and Sprites.has("pile_" + g) and Sprites.has("walker_cart_" + g), "%s hat alle Bilder" % Defs.good_name(g))

	# Weizen im Kornspeicher wird über Mühle und Bäckerei zu Brot, ohne dass jemand eingreift
	var c := City.create("tiber")
	var o := _free_spot(c, 14)
	for i in 14:
		c.place_road(o.x + i, o.y + 3)
	c.creative = true
	var granary := c.place("granary", o.x, o.y, true)
	var mill := c.place("mill", o.x + 4, o.y + 1, true)
	var bakery := c.place("bakery", o.x + 7, o.y + 1, true)
	c._recompute_roads()
	granary.stock = {"wheat": 100}
	_staffed_ticks(c, [granary, mill, bakery], 1500)
	check(int(granary.stock.get("bread", 0)) >= 15 and int(granary.stock.wheat) < 100, "Aus Weizen wird Mehl und Brot (%s)" % [granary.stock])
	check(int(bakery.stock.get("wheat", 0)) == 0 and int(mill.stock.get("flour", 0)) <= 20, "Mehl geht an die Bäckerei")

	# Die Schmelzhütte arbeitet nur mit Erz und Kohle zugleich
	var store := c.place("warehouse", o.x, o.y + 4, true)
	var smelter := c.place("smelter", o.x + 4, o.y + 4, true)
	c._recompute_roads()
	check(smelter.lacking_input() != "", "Leere Schmelzhütte wartet auf Rohstoffe")
	store.stock = {"iron": 60}
	_staffed_ticks(c, [store, smelter], 900)
	check(int(smelter.stock.get("iron", 0)) >= 10 and smelter.progress == 0.0 and smelter.lacking_input() == "charcoal", "Mit Erz allein schmilzt nichts")
	check(int(smelter.stock.iron) <= 30, "Erz füllt die Hütte nicht zu")
	store.stock["charcoal"] = 60
	_staffed_ticks(c, [store, smelter], 1500)
	check(int(store.stock.get("ingots", 0)) >= 10, "Mit Erz und Kohle entstehen Barren (%s)" % [store.stock])

	# Karren mit falscher Ware laden nicht mehr in der Schmiede ab
	check(c.walker_ai.find_destination("iron", 10, store) == smelter or int(smelter.stock.iron) > 20, "Erz fährt zur Schmelzhütte")
	check(Defs.building("smithy").inputs.keys() == ["ingots"], "Die Schmiede verarbeitet Barren")


func _staffed_ticks(c: City, list: Array, ticks: int) -> void:
	for i in ticks:
		for b: Building in list:
			b.workers = b.needs_workers()
			b.fire_risk = 0.0
			b.damage = 0.0
		c.step()


## Häuser aus Spielständen ohne Brot und Gewänder bleiben während der Schonfrist stehen
func test_later_needs() -> void:
	var c := City.create("tiber")
	var o := _free_spot(c, 8)
	for i in 8:
		c.place_road(o.x + i, o.y + 3)
	var h := c.place("house", o.x, o.y + 1, true)
	var smithy := c.place("smithy", o.x + 4, o.y + 1, true)
	c._recompute_roads()
	h.level = 6
	h.pop = 20
	h.desirability = 50.0
	h.food = {"wheat": 50.0, "fish": 50.0}
	h.goods = {"pottery": 9.0, "oil": 9.0}
	for s: String in Defs.HOUSE_SERVICES:
		h.services[s] = 9000
	smithy.stock = {"iron": 20}
	check(c.house_meets(h, 6) == "Brot", "Eine Insula verlangt Brot")
	var d: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict()))
	var same := City.from_dict(d)
	check(same.adapting == 0 and same.house_meets(same.buildings[h.id], 6) == "Brot", "Neue Spielstände kennen keine Schonfrist")
	d.erase("adapting")
	var old := City.from_dict(d)
	var oh: Building = old.buildings[h.id]
	oh.desirability = 50.0
	check(old.adapting == Defs.ADAPT_MONTHS and old.house_meets(oh, 6) == "", "Alte Insulae bekommen eine Schonfrist")
	check(old.house_meets(oh, 7) == "Brot", "Der Aufstieg verlangt schon das Neue")
	check(old.buildings[smithy.id].stock == {"ingots": 20}, "Erz in alten Schmieden wird zu Barren")
	var heard := []
	old.message.connect(func(text: String, _k: String, _t: Vector2i) -> void: heard.append(text))
	for i in Defs.ADAPT_MONTHS:
		old._tick_adapting()
	check(old.adapting == 0 and heard.size() == 4 and old.house_meets(oh, 6) == "Brot", "Nach Ankündigung endet die Schonfrist (%d Hinweise)" % heard.size())


func test_chain_view() -> void:
	var c := City.create("tiber")
	DemoBuilder.build(c, 4, true)
	run_months(c, 6)
	for chain: Array in Defs.CHAINS:
		var row := ChainView.overview(c, chain)
		check(row.get_child_count() == chain.size() * 2 - 1, "Jeder Betrieb und jede Verbindung ist zu sehen")
		row.free()
		row = ChainView.strip(chain, chain[0])
		check(row.get_child_count() == chain.size() * 2 - 1, "Die Leiste zeigt alle Waren")
		row.free()
	var iron: Array = Defs.CHAINS[2]
	check(ChainView.feeds(iron, 0) and not ChainView.feeds(iron, 1) and ChainView.feeds(iron, 2), "Kohle und Erz laufen in der Schmelzhütte zusammen")
	check(ChainView.link_state(c, "smithy").count == 0 and ChainView.link_state(c, "smithy").short, "Fehlende Betriebe fallen auf")
	check(ChainView.link_state(c, "mill").count == 1, "Vorhandene Betriebe werden gezählt")


func test_balance() -> void:
	var last := 0.0
	for r: Dictionary in Defs.ranks:
		check(float(r.tribute) >= last and float(r.tribute) < 0.5, "%s: Abgabe steigt mit dem Rang und bleibt unter der Hälfte" % r.name)
		last = float(r.tribute)
	var c := City.create("tiber")
	DemoBuilder.build(c, 3)
	run_months(c, 7)
	check(int(c.records.this.taxes) > 0 and int(c.records.this.tribute) == 0, "Kleine Orte geben nichts ab")
	c.rank = 4
	var taxes := int(c.records.this.taxes)
	run_months(c, 1)
	taxes = int(c.records.this.taxes) - taxes
	check(absi(int(c.records.this.tribute) - roundi(taxes * c.tribute_rate())) <= 1, "Eine Colonia gibt ihren Anteil der Steuern ab")
	var d: Dictionary = c.to_dict()
	d.records.this.erase("tribute")
	d.records.last.erase("tribute")
	check(City.from_dict(JSON.parse_string(JSON.stringify(d))).records.this.tribute == 0, "Ältere Spielstände kennen die Abgabe noch nicht")

	# Ab 10 % kostet jeder Prozentpunkt mehr Stimmung
	var moods := []
	for rate: int in [9, 10, 11, 12]:
		c.tax_rate = rate
		c.sentiment = 50.0
		c._update_sentiment()
		moods.append(c.sentiment)
	check(moods[0] - moods[1] > 0.5 and moods[2] - moods[3] > (moods[0] - moods[1]) * 1.5, "Hohe Steuern verärgern überproportional")

	# Ein Berg Ton lässt im Lagerhaus Platz für Keramik
	c = City.create("tiber")
	var o := _free_spot(c, 12)
	for i in 12:
		c.place_road(o.x + i, o.y + 3)
	var store := c.place("warehouse", o.x, o.y, true)
	var pit := c.place("house", o.x + 4, o.y + 1, true)
	c._recompute_roads()
	store.workers = 6
	store.stock = {"clay": int(store.capacity_storage() * Defs.RAW_SHARE)}
	check(c.walker_ai.find_destination("clay", 10, pit) == null, "Rohstoffe füllen das Lagerhaus nicht ganz")
	check(c.walker_ai.find_destination("pottery", 10, pit) == store, "Für fertige Waren bleibt Platz")
	store.stock = {"cloth": int(store.capacity_storage() * Defs.PARTS_SHARE)}
	check(c.walker_ai.find_destination("cloth", 10, pit) == null and c.walker_ai.find_destination("wool", 10, pit) == store, "Eine einzelne Vorware verstopft das Lagerhaus nicht")

	# Die Einkäuferin geht dorthin, wo sie das Fehlende bekommt, auch wenn näher ein Rest liegt
	var far := c.place("warehouse", o.x + 9, o.y, true)
	var market := c.place("market", o.x + 3, o.y + 4, true)
	c._recompute_roads()
	for b: Building in [far, market]:
		b.workers = b.needs_workers()
	store.stock = {"fish": 2}
	far.stock = {"pottery": 40, "oil": 40, "wheat": 80}
	c.walker_ai.market_building(market)
	var buyers := c.walkers.values().filter(func(w: Walker) -> bool: return w.role == "buyer")
	check(buyers.size() == 1 and buyers[0].target == far.id, "Einkäuferin wählt den lohnenden Speicher")


func _any_site(c: City, type: String) -> bool:
	for y in c.map.size:
		for x in c.map.size:
			if c.can_place(type, x, y, true).ok:
				return true
	return false


func test_river_flow() -> void:
	var m: CityMap = City.create("tiber").map
	var img := TerrainLayer.flow_image(m)
	check(img.get_size() == Vector2i(m.size, m.size), "Strömungskarte passt zur Karte")
	# Ein Blatt, das irgendwo ins Wasser fällt, treibt bis zum Kartenrand
	var leaves := 0
	var arrived := 0
	for y in range(4, m.size, 9):
		for x in range(4, m.size, 9):
			if not m.is_water(x, y):
				continue
			leaves += 1
			var at := Vector2(x, y)
			for step in 900:
				var c := img.get_pixelv(Vector2i(at.round()))
				at += Vector2(c.r - 0.502, c.g - 0.502)
				# das Ufer stößt es ab
				for d: Vector2i in TerrainLayer.AROUND:
					if not m.is_water(roundi(at.x) + d.x, roundi(at.y) + d.y):
						at -= Vector2(d) * 0.1
				if at.x < 1.0 or at.y < 1.0 or at.x > m.size - 2.0 or at.y > m.size - 2.0:
					arrived += 1
					break
	check(leaves > 5 and arrived >= leaves * 0.8, "Der Fluss strömt zur Mündung (%d von %d Blättern)" % [arrived, leaves])


func test_city_name_and_saves() -> void:
	var c := City.create("africa")
	check(c.name == Defs.maps.africa.city, "Ohne Eingabe trägt die Stadt den Vorschlag der Karte")
	c.name = "Nova Probe"
	Game.city = c
	c.tick = Defs.TICKS_PER_MONTH * 3
	check(Game.has_unsaved_progress(), "Drei Monate ohne Speichern werden bemerkt")
	Game.snapshot = Image.create(480, 270, false, Image.FORMAT_RGB8)
	check(Game.save_game("test_probe") and not Game.has_unsaved_progress(), "Nach dem Speichern ist nichts offen")
	Game.snapshot = null
	var mine := Game.list_saves().filter(func(s): return s.file == "test_probe")
	check(mine.size() == 1 and mine[0].map == "Nova Probe" and mine[0].map_id == "africa", "Spielstand nennt Stadt und Karte")
	check(FileAccess.file_exists("user://saves/test_probe.sav.jpg"), "Spielstand hat ein Vorschaubild")
	Game.delete_save("test_probe")
	check(not FileAccess.file_exists("user://saves/test_probe.sav.jpg") and Game.list_saves().all(func(s): return s.file != "test_probe"), "Löschen entfernt auch das Bild")
	for id in Defs.maps:
		check(ResourceLoader.exists("res://assets/ui/map_%s.jpg" % id), "%s: Kartenbild vorhanden" % id)
	Game.city = null


func test_aqueduct() -> void:
	var c := City.create("tiber")
	DemoBuilder.build(c, 3, true)
	var wheels := c.buildings_of_kind("waterworks").filter(func(b): return b.type == "waterwheel")
	var fountains := c.buildings_of_kind("waterworks").filter(func(b): return b.type == "nymphaeum")
	check(wheels.size() == 1 and fountains.size() == 1, "Beispielstadt hat eine Wasserleitung")
	if fountains.is_empty():
		return
	var f: Building = fountains[0]
	check(c.aqueducts.fed.has(f.id), "Wasser erreicht das Nymphäum")
	var houses := c.buildings_in_reach(f, c.reach_of(f).field)
	for h: Building in houses:
		h.services.clear()
	c.aqueducts.serve()
	check(houses.size() > 3 and houses.all(func(h): return h.services.has("water")), "Häuser im Umkreis haben Wasser")
	var again := City.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	check(again.aqueducts.fed.has(f.id) and again.map.aqueducts == c.map.aqueducts, "Leitung übersteht Speichern und Laden")
	# Ein fehlender Bogen legt das Nymphäum trocken
	var tiles: Array = c.aqueducts.network(wheels[0]).tiles.keys()
	var cut: Vector2i = tiles.filter(func(t): return not c.map.has_road(t.x, t.y))[0]
	var crossing := tiles.filter(func(t): return c.map.has_road(t.x, t.y))
	check(not crossing.is_empty() and c.map.is_free(cut.x, cut.y) == false, "Leitung quert eine Straße und belegt ihre Felder")
	c.demolish(cut.x, cut.y)
	check(not c.aqueducts.fed.has(f.id), "Unterbrochene Leitung führt kein Wasser")
	check(c.aqueducts.place(cut.x, cut.y) and c.aqueducts.fed.has(f.id), "Repariert fließt es wieder")
	# Entlang einer Straße darf keine Leitung stehen
	var x: Vector2i = crossing[0]
	for d: Vector2i in Walker.DIRS:
		if c.map.has_road(x.x + d.x, x.y + d.y):
			check(not c.aqueducts.can_place(x.x + d.x, x.y + d.y), "Kein Bogen entlang der Straße")
			break
	c.demolish(x.x, x.y)
	check(c.map.has_road(x.x, x.y) and not c.aqueducts.has(x.x, x.y), "Abriss nimmt zuerst den Bogen, die Straße bleibt")


## Leitung in gerader Linie nach Osten; das Gelände wird darunter nach Bedarf geformt.
func test_aqueduct_downhill() -> void:
	const RUN := 8
	var c := City.create("tiber")
	c.creative = true
	var m := c.map
	var at := Vector2i(-1, -1)
	for y in range(5, m.size - 5):
		for x in range(5, m.size - RUN - 8):
			if at.x < 0 and c.can_place("waterwheel", x, y, true).ok and c.can_place("nymphaeum", x + 2 + RUN, y, true).ok \
					and range(RUN).all(func(k): return c.aqueducts.can_place(x + 2 + k, y)):
				at = Vector2i(x, y)
	check(at.x >= 0, "Platz am Ufer gefunden")
	if at.x < 0:
		return
	var wheel := c.place("waterwheel", at.x, at.y, true)
	var f := c.place("nymphaeum", at.x + 2 + RUN, at.y, true)
	for k in RUN:
		c.aqueducts.place(at.x + 2 + k, at.y)
	# Höhe allein nach Spalte: shape bekommt den Abstand zum Schöpfwerk
	var form := func(shape: Callable) -> void:
		for i in m.heights.size():
			m.heights[i] = 20 + int(shape.call(i % (m.size + 1) - at.x - 2))
		c.aqueducts.recompute()
	var wet := func(k: int) -> bool: return m.aqueducts[m.idx(at.x + 2 + k, at.y)] == Aqueducts.WET
	form.call(func(_d): return 0)
	check(c.aqueducts.fed.has(f.id), "Auf ebenem Grund fließt das Wasser")
	form.call(func(d): return -clampi(d - 2, 0, 3))
	check(c.aqueducts.fed.has(f.id), "Bergab fließt das Wasser")
	form.call(func(d): return clampi(d - 2, 0, 3))
	check(wet.call(1) and not wet.call(2) and not wet.call(RUN - 1) and not c.aqueducts.fed.has(f.id), "Bergauf bleibt es am Fuß des Hangs stehen")
	check(c.aqueducts.is_uphill(at + Vector2i(4, 0), c.aqueducts.wet_tiles()) and not c.aqueducts.is_uphill(at + Vector2i(5, 0), c.aqueducts.wet_tiles()), "Die Steigung wird benannt")
	check(not c.aqueducts.reached.has(f.id) and c.aqueducts.network(f).works.has(wheel.id), "Verbunden, aber vom Wasser nicht erreicht")
	check(c.buildings_in_reach(wheel, c.reach_of(wheel).field).is_empty(), "Das Schöpfwerk zeigt nur, was sein Wasser erreicht")
	form.call(func(d): return 1 if d == 4 else 0)
	check(wet.call(2) and not wet.call(5) and not c.aqueducts.fed.has(f.id), "Auch hinter einer Kuppe bleibt die Leitung trocken")
	# Die Vorschau rechnet geplante Bögen mit
	form.call(func(_d): return 0)
	c.aqueducts.remove(at.x + 5, at.y)
	check(not c.aqueducts.fed.has(f.id), "Lücke unterbricht die Leitung")
	check(c.aqueducts.preview({at + Vector2i(5, 0): true}).has(at + Vector2i(1 + RUN, 0)), "Vorschau zeigt Wasser hinter der geschlossenen Lücke")


## Die Quellfassung steht über dem Tal; ihr Wasser läuft über den Hang hinunter.
func test_spring_house() -> void:
	for id in Defs.maps:
		var c := City.create(id)
		c.creative = true
		var spots := 0
		var fed := false
		for y in range(4, c.map.size - 4):
			for x in range(4, c.map.size - 4):
				if not c.can_place("spring_house", x, y, true).ok:
					continue
				spots += 1
				if c.aqueducts.level(Vector2i(x, y)) == 0:
					check(false, "%s: Quelle im Talboden" % id)
				if not fed and spots % 5 == 1:
					fed = _spring_feeds_below(c, Vector2i(x, y))
		check(spots >= 10, "%s: Plätze für Quellfassungen (%d)" % [id, spots])
		check(fed, "%s: Wasser fließt von der Quelle zu einem tieferen Nymphäum" % id)


## Baut Quellfassung, gerade Leitung und Nymphäum weiter unten; false, wenn dort kein Platz ist.
func _spring_feeds_below(c: City, at: Vector2i) -> bool:
	for dir: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
		for run in range(3, 14):
			var end := at + dir * (2 + run)
			if not c.can_place("nymphaeum", end.x, end.y, true).ok or c.aqueducts.level(end) >= c.aqueducts.level(at):
				continue
			var tiles := range(run).map(func(k): return at + dir * (2 + k))
			var last := at
			var falls := true
			for t: Vector2i in tiles + [end]:
				falls = falls and c.aqueducts.runs_down(last, t) and (t == end or c.aqueducts.can_place(t.x, t.y))
				last = t
			if not falls:
				continue
			c.place("spring_house", at.x, at.y, true)
			var f := c.place("nymphaeum", end.x, end.y, true)
			for t: Vector2i in tiles:
				c.aqueducts.place(t.x, t.y)
			return c.aqueducts.fed.has(f.id)
	return false


## Benachbarte Bögen treffen sich auch am Hang auf gleicher Höhe, und das Muster des Wassers läuft über die Feldgrenze weiter.
func test_aqueduct_joints() -> void:
	var c := City.create("tiber")
	c.creative = true
	Defs.relief = c.map.heights
	Defs.view_size = c.map.size
	for turn in 4:
		Defs.view_turn = turn
		var gap := 0.0
		var hills := 0
		for y in range(20, 100):
			for x in range(20, 100):
				var a := Vector2i(x, y)
				var b := Vector2i(x + 1, y)
				if c.aqueducts.level(a) == c.aqueducts.level(b) or c.map.is_rock(x, y) or c.map.is_rock(x + 1, y):
					continue
				hills += 1
				var ends := []
				for t: Vector2i in [a, b]:
					var mid := Defs.site(Vector2(t), 1.0) + Vector2(0.0, Defs.HALF_H)
					var edge := Defs.flat_iso(Defs.to_view(Vector2(b) + Vector2(0.0, 0.5))) - Defs.flat_iso(Defs.to_view(Vector2(t) + Vector2(0.5, 0.5)))
					var slopes := ObjectLayer.aqueduct_slopes(t, 5)
					ends.append(mid + edge + Vector2(0.0, edge.x * (slopes.x if edge.x < 0.0 else slopes.y)))
				gap = maxf(gap, ends[0].distance_to(ends[1]))
		check(hills > 50 and gap < 0.01, "Ansicht %d: keine Stufe zwischen zwei Bögen (%.2f px)" % [turn, gap])
	Defs.view_turn = 0
	# Schöpfwerk wendet sein Becken der Leitung zu; sein Rad steht nie im Weg
	var at := Vector2i(-1, -1)
	for y in range(5, c.map.size - 10):
		for x in range(5, c.map.size - 10):
			if at.x < 0 and c.can_place("waterwheel", x, y, true).ok and range(4).all(func(k): return c.aqueducts.can_place(x + 1, y + 2 + k)):
				at = Vector2i(x, y)
	var wheel := c.place("waterwheel", at.x, at.y, true)
	for k in 4:
		c.aqueducts.place(at.x + 1, at.y + 2 + k)
	check(wheel.rot != 0 and c.aqueducts.flush_joins(wheel, wheel.rot) == 1, "Schöpfwerk wendet sich zur Leitung")
	var first := at + Vector2i(1, 2)
	check(c.aqueducts.steps[first] == 1 and c.aqueducts.steps[first + Vector2i(0, 3)] == 4, "Der Weg des Wassers zählt ab dem Schöpfwerk")
	var flow := c.aqueducts.currents(first)
	check(flow[Walker.DIRS.find(Vector2i(0, -1))] < 0.0 and flow[Walker.DIRS.find(Vector2i(0, 1))] > 0.0, "Strömung führt vom Schöpfwerk weg")


## Alle Stellungen des Schöpfrads passen genau übereinander, und nur Bauwerke mit Wasser bewegen sich.
func test_waterworks_move() -> void:
	var ok := true
	for suffix in ["", "_r1", "_r2", "_r3"]:
		var base := Sprites.entry("waterwheel" + suffix)
		for i in range(1, ObjectLayer.WHEEL_FRAMES):
			var e := Sprites.entry("waterwheel_f%d%s" % [i, suffix])
			ok = ok and not e.is_empty() and e.size == base.size and Sprites.anchor("waterwheel_f%d%s" % [i, suffix]).distance_to(Sprites.anchor("waterwheel" + suffix)) < 0.5
	check(ok, "Jede Stellung des Rades liegt in jeder Richtung vor und passt")
	var c := City.create("tiber")
	DemoBuilder.build(c, 3, true)
	var view := CityView.new()
	add_child(view)
	view.setup(c)
	var layer := view.objects
	var works := c.buildings_of_kind("waterworks")
	check(works.size() == 2 and works.all(func(b): return layer._buildings[b.id].all(func(s): return s.material == layer._pool)), "Schöpfwerk und Nymphäum führen bewegtes Wasser")
	var f: Building = works.filter(func(b): return b.type == "nymphaeum")[0]
	var w: Building = works.filter(func(b): return b.type == "waterwheel")[0]
	layer._seen = Rect2(-100000, -100000, 200000, 200000)
	var seen := {}
	layer._wheel_time = 0.5 / ObjectLayer.WHEEL_FPS
	for i in ObjectLayer.WHEEL_FRAMES:
		layer._turn_wheels(1.0 / ObjectLayer.WHEEL_FPS)
		seen[layer._buildings[w.id][0].texture] = true
	check(seen.size() == ObjectLayer.WHEEL_FRAMES, "Das Schöpfrad dreht sich")
	var t: Vector2i = c.aqueducts.network(f).tiles.keys().filter(func(q): return not c.map.has_road(q.x, q.y))[0]
	c.aqueducts.remove(t.x, t.y)
	check(layer._buildings[f.id].all(func(s): return s.material == layer._solid), "Trocken steht das Nymphäum still")
	view.free()


func test_aqueduct_shares() -> void:
	var a := City.create("tiber").aqueducts
	# Schöpfwerk 1 erreicht alle vier Nymphäen, Schöpfwerk 2 nur die ersten drei
	var sources := {11: [1, 2], 12: [1, 2], 13: [1, 2], 14: [1]}
	var loads := {}
	check(sources.keys().all(func(id): return a._assign(id, sources, loads, {})), "Nymphäen weichen auf das zweite Schöpfwerk aus")
	sources = {11: [1], 12: [1], 13: [1], 14: [1]}
	loads = {}
	check(sources.keys().filter(func(id): return a._assign(id, sources, loads, {})).size() == Aqueducts.FOUNTAINS_PER_SOURCE, "Ein Schöpfwerk speist höchstens drei")


func test_reach() -> void:
	var c := City.create("tiber")
	c.treasury = 50000
	var spot := _free_spot(c, 7)
	for i in 7:
		c.place_road(spot.x + i, spot.y + 1)
	var well := c.place("well", spot.x, spot.y, true)
	var house := c.place("house", spot.x + 4, spot.y + 2, true)
	c._recompute_roads()
	var r := c.reach_of(well)
	check(r.kind == "service" and r.field[c.map.idx(spot.x + 3, spot.y + 1)] == 255, "Einzugsgebiet folgt der Straße")
	check(r.field[c.map.idx(spot.x + 3, spot.y + 3)] > 0 and r.field[c.map.idx(spot.x + 3, spot.y + 4)] == 0, "Zwei Felder neben der Straße gehören dazu")
	check(house in c.buildings_in_reach(well, r.field), "Haus im Einzugsgebiet erkannt")
	check(c.reach_of(house).kind == "", "Wohnhäuser haben keine Reichweite")
	var oak := c.place("plant_oak", spot.x + 1, spot.y + 5, true)
	check(c.reach_of(oak).kind == "good", "Baum verschönert seine Umgebung")


func test_view_turn() -> void:
	Defs.view_size = 128.0
	for k in 4:
		Defs.view_turn = k
		var t := Vector2(13.25, 90.5)
		check(Defs.from_view(Defs.to_view(t)).is_equal_approx(t), "Ansicht %d umkehrbar" % k)
		check(Defs.screen_to_tile(Defs.tile_to_screen(t)).is_equal_approx(t), "Mausposition in Ansicht %d" % k)
		# Vorderseite des Gebäudes und gezeigtes Bild müssen zusammenpassen
		var front := Defs.to_view(Vector2(Defs.FRONTS[0])) - Defs.to_view(Vector2.ZERO)
		check(Vector2i(front.round()) == Defs.FRONTS[k], "Gebäudeseite in Ansicht %d" % k)
	Defs.view_turn = 0


## Beim Drehen wandern auch die Brücken an ihre neue Stelle.
func test_bridges_turn() -> void:
	var c := City.create("tiber")
	DemoBuilder.build(c, 4, true)
	var view := CityView.new()
	add_child(view)
	view.setup(c)
	var ok := not view.objects._bridges.is_empty()
	for k in 4:
		for i: int in view.objects._bridges:
			var at := Defs.iso(Defs.view_corner(Vector2(i % c.map.size, i / c.map.size), 1.0))
			ok = ok and view.objects._bridges[i].position.is_equal_approx(at)
		view.turn_view(1)
	view.free()
	Defs.view_turn = 0
	check(ok, "Brücken stehen in jeder Blickrichtung auf ihrem Feld")


## Straßen im offenen Meer sind Kaimauern, über schmales Wasser führen Brücken.
func test_quays_at_sea() -> void:
	var c := City.create("campania")
	var m := c.map
	c.creative = true
	m.trees.fill(0)
	# ein Meer mit einer Küste bei y = 40 und ein Fluss von drei Feldern Breite
	for y in range(20, 70):
		for x in range(20, 70):
			m.terrain[m.idx(x, y)] = CityMap.Terrain.DEEP if y >= 40 else CityMap.Terrain.GRASS
			if x in [30, 31, 32]:
				m.terrain[m.idx(x, y)] = CityMap.Terrain.DEEP
	for y in range(40, 45):
		m.roads[m.idx(50, y)] = 1
	for x in range(29, 34):
		m.roads[m.idx(x, 25)] = 1
	var view := CityView.new()
	add_child(view)
	view.setup(c)
	var o := view.objects
	check(o.is_quay(50, 40) and o.is_quay(50, 44), "Eine Straße ins Meer wird zur Kaimauer, auch am Ufer")
	check(o.is_bridge(31, 25) and not o.is_quay(31, 25), "Über den Fluss führt eine Brücke")
	check(o._bridges[m.idx(50, 44)].get_meta("key").begins_with("quay_8_"), "Die Spitze der Mole hat an drei Seiten eine Wand")
	check(o._bridge_lift(Vector2(50.5, 42.5)) == ObjectLayer.QUAY_LIFT, "Figuren gehen auf der Kaimauer")
	var ends := func(y: int) -> Array: return o._quay_ends.get(m.idx(50, y), []).map(func(sp: Node) -> String: return sp.get_meta("key").left(11))
	check(ends.call(40) == ["quay_bank_3"] and ends.call(42).is_empty(), "Am bloßen Ufer liegen Steine")
	m.roads[m.idx(50, 39)] = 1
	o._refresh_around(Rect2i(50, 39, 1, 1))
	check(ends.call(40) == ["quay_land_3"], "Zur Straße hin neigt sich das Pflaster")
	check(o._bridge_lift(Vector2(50.5, 39.99)) > 3.0 and o._bridge_lift(Vector2(50.5, 39.4)) == 0.0, "Figuren gehen die Schräge hinunter")
	m.roads[m.idx(50, 44)] = 0
	o._refresh_bridge(50, 44)
	check(not o._bridges.has(m.idx(50, 44)) and o._bridges[m.idx(50, 43)].get_meta("key").begins_with("quay_8_"), "Nach dem Abriss schließt das nächste Feld die Mauer")
	view.free()


## Jedes Gebäude hat in jeder Richtung ein Bild.
func test_sprites_complete() -> void:
	var missing := []
	for m in 16:
		for suffix in ["", "_w", "_s"]:
			if not Sprites.has("aqueduct_%d%s" % [m, suffix]):
				missing.append("aqueduct_%d%s" % [m, suffix])
	for id: String in Defs.buildings:
		if Defs.buildings[id].kind in ["road", "path", "plaza", "aqueduct", "paving", "terrace", "pool", "avenue"]:
			continue
		if id in Decor.BARRIERS:
			for piece in ([] if id == Decor.ARCH else range(16).map(func(m): return str(m))) + ["gate_5", "gate_10"]:
				for s in ["", "_s"]:
					if not Sprites.has("%s_%s%s" % [id, piece, s]):
						missing.append("%s_%s%s" % [id, piece, s])
			continue
		for r in Building.turns(id):
			for variant in 12:
				var b := Building.new()
				b.setup(1, id, 0, 0)
				b.rot = r
				b.variant = variant
				if b.def.get("requires", "") == "shore":
					b.side = ["px", "ny", "nx", "py"][variant % 4]
				for level in (b.levels().size() if b.is_house() else 1):
					b.level = level
					var key := b.sprite_key()
					if key != "" and not Sprites.has(key) and not missing.has(key):
						missing.append(key)
	check(missing.is_empty(), "Alle Gebäudebilder vorhanden (%d fehlen: %s)" % [missing.size(), missing.slice(0, 8)])


# ================================================================ Schönbau
func _bare_city() -> Array:
	var c := City.create("tiber")
	var o := _free_spot(c, 9)
	c.treasury = 5000
	return [c, o]


func test_barriers() -> void:
	var s := _bare_city()
	var c: City = s[0]
	var o: Vector2i = s[1]
	for i in 5:
		check(c.decor.place("hedge_row", o.x + i, o.y + 2), "Hecke lässt sich ziehen")
	check(c.decor.mask("hedge_row", o.x, o.y + 2) == 1 and c.decor.mask("hedge_row", o.x + 2, o.y + 2) == 5, "Hecke schließt an")
	check(not c.map.is_free(o.x + 2, o.y + 2) and not c.can_place("well", o.x + 2, o.y + 2).ok, "Auf einer Hecke steht nichts anderes")
	check(c.treasury < 5000, "Hecken kosten Geld")
	for i in 5:
		c.place_road(o.x + 2, o.y + i)
	check(c.map.has_road(o.x + 2, o.y + 2) and c.decor.gate(o.x + 2, o.y + 2) == 5, "Straße quer durch die Hecke ergibt ein Tor")
	check(not c.place_road(o.x + 3, o.y + 2), "Längs durch die Hecke führt keine Straße")
	c._recompute_roads()
	check(c.connected(o + Vector2i(2, 0), o + Vector2i(2, 4)), "Durch das Tor kommt man hindurch")
	check(not c.decor.can_place("wall_stone", o.x + 2, o.y + 1), "Zwei Tore stehen nicht direkt hintereinander")
	c.demolish(o.x, o.y + 2)
	check(c.decor.barrier_at(o.x, o.y + 2) == "" and c.map.is_free(o.x, o.y + 2), "Hecke lässt sich abreißen")
	c.demolish(o.x + 2, o.y + 2)
	check(c.map.has_road(o.x + 2, o.y + 2) and c.decor.gate(o.x + 2, o.y + 2) == 0, "Abriss des Tors lässt die Straße stehen")


## Ziermauern schließen an Torbögen an, Zierhecken öffnen sich für Feldwege.
func test_garden_walls() -> void:
	var s := _bare_city()
	var c: City = s[0]
	var o: Vector2i = s[1]
	for i in 6:
		c.place_path(o.x + 3, o.y + i)
	for i in 7:
		check(c.decor.place("box_hedge", o.x + i, o.y + 1), "Zierhecke lässt sich über den Feldweg ziehen")
	check(c.decor.gate(o.x + 3, o.y + 1) == 5 and c.map.roads[c.map.idx(o.x + 3, o.y + 1)] == CityMap.PATH, "Der Feldweg führt durch einen Eingang")
	c._recompute_roads()
	check(c.connected(o + Vector2i(3, 0), o + Vector2i(3, 3)), "Durch den Eingang kommt man hindurch")
	c.decor.place("archway", o.x + 3, o.y + 4)
	for x: int in [1, 2, 4, 5]:
		c.decor.place("garden_wall", o.x + x, o.y + 4)
	check(c.decor.mask("garden_wall", o.x + 2, o.y + 4) == 5 and c.decor.mask("garden_wall", o.x + 4, o.y + 4) == 5, "Ziermauern gehen in den Torbogen über")
	check(c.decor.barrier_at(o.x + 3, o.y + 4) == "archway" and not c.decor.can_place("garden_wall", o.x + 3, o.y + 4), "Die Mauer ersetzt den Torbogen nicht")
	check(c.decor.put("deco_torch", Vector2(o) + Vector2(2.6, 2.5), 0), "Fackeln stehen auch einzeln am Wegrand")


## Zwei Häusergruppen beiderseits eines Torbogens auf einer langen Straße
func _gated_city() -> Dictionary:
	var c := City.create("tiber")
	c.creative = true
	var o := _free_spot(c, 20, 10)
	for i in 20:
		c.place_road(o.x + i, o.y + 4)
	var well := c.place("well", o.x + 4, o.y + 5)
	var near := c.place("house", o.x + 1, o.y + 2)
	var far := c.place("house", o.x + 17, o.y + 2)
	for h: Building in [near, far]:
		h.level = 1
		h.pop = 5
	well.workers = well.needs_workers()
	c._recompute_roads()
	return {"c": c, "o": o, "well": well, "near": near, "far": far, "arch": Vector2i(o.x + 10, o.y + 4)}


func test_tour_goes_where_needed() -> void:
	var g := _gated_city()
	var c: City = g.c
	var w := c.walker_ai._spawn("water_carrier", "roam", g.well, g.well.access)
	w.service = "water"
	c.walker_ai._start_tour(w)
	check(w.path.size() - 1 <= Defs.ROAM_DISTANCE, "Rundgang bleibt in der erlaubten Länge")
	for i in 700:
		c.walker_ai._update(w)
		if not c.walkers.has(w.id):
			break
	check(g.near.services.has("water") and g.far.services.has("water"), "Ein Rundgang erreicht beide Enden der Straße")
	check(not c.walkers.has(w.id), "Danach kehrt die Wasserträgerin heim")
	# frisch Versorgtes zieht niemanden an
	g.near.services["water"] = Defs.SERVICE_DURATION
	g.far.services["water"] = 0
	c.tick += Defs.SERVICE_DURATION
	w = c.walker_ai._spawn("water_carrier", "roam", g.well, g.well.access)
	w.service = "water"
	c.walker_ai._start_tour(w)
	check(w.path[1].x > w.path[0].x, "Der Weg führt zuerst zum unversorgten Haus")


func test_archway() -> void:
	var g := _gated_city()
	var c: City = g.c
	var o: Vector2i = g.o
	var a: Vector2i = g.arch
	check(not c.decor.can_place("archway", a.x, a.y - 1), "Torbogen braucht eine Straße")
	c.history.begin("Torbogen")
	check(c.decor.place("archway", a.x, a.y) and c.decor.gate(a.x, a.y) == 10, "Torbogen steht quer auf der Straße")
	c.history.commit()
	check(not c.decor.can_place("wall_stone", a.x, a.y), "Eine Mauer ersetzt ihn nicht")
	var west := a - Vector2i(3, 0)
	var east := a + Vector2i(3, 0)
	check(not c.connected(west, east, "priest") and c.road_path(west, east, "priest").is_empty(), "Dienstleister sind zunächst ausgesperrt")
	check(c.connected(west, east, "cart") and c.road_path(west, east, "cart").size() == 7, "Karren fahren hindurch")
	check(c.connected(west, a, "priest") and c.connected(a, east, "priest"), "Der Bogen selbst ist von beiden Seiten erreichbar")
	check(not c.road_path(west, east).is_empty() and not c.road_grid.is_point_solid(a), "Die Wegsuche sperrt nur für den Augenblick")
	# Reichweite und Rundgang enden am Bogen
	var field: PackedByteArray = c.reach_of(g.well).field
	check(field[c.map.idx(west.x, west.y)] == 255 and field[c.map.idx(east.x, east.y)] == 0, "Einzugsgebiet endet am Torbogen")
	var past := false
	for i in 1500:
		c.walker_ai.update_all()
		c.tick += 1
		if c.tick % 10 == 0:
			c.walker_ai.service_building(g.well)
		for w: Walker in c.walkers.values():
			past = past or w.type == "water_carrier" and w.tile.x >= a.x
	check(g.near.services.has("water") and not g.far.services.has("water") and not past, "Wasserträgerinnen bleiben diesseits")
	# Durchgang freigeben, zurücknehmen, speichern
	c.history.begin("Durchgang ändern")
	c.decor.set_gate(a.x, a.y, Defs.PASS_ALL & ~Defs.pass_bits["water_carrier"])
	c.history.commit()
	check(c.connected(west, east, "water_carrier") and not c.connected(west, east, "cart"), "Jede Gruppe lässt sich einzeln einstellen")
	var again := City.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	check(again.map.gates == c.map.gates and not again.connected(west, east, "cart") and again.connected(west, east, "water_carrier"), "Einstellung übersteht das Speichern")
	c.history.undo()
	check(c.map.gates[c.map.idx(a.x, a.y)] == Defs.PASS_SERVICES and c.connected(west, east, "cart"), "Einstellung lässt sich zurücknehmen")
	# Kopieren nimmt die Einstellung mit
	c.decor.set_gate(a.x, a.y, 5)
	var bp := Blueprint.take(c, Rect2i(a - Vector2i(1, 0), Vector2i(3, 1)))
	var at := o + Vector2i(2, 9)
	check(bp.check(c, at).all(func(e): return e[2]) and bp.build(c, at) == 4 and c.map.gates[c.map.idx(at.x + 1, at.y)] == 5, "Kopie behält die Einstellung")
	c.history.undo()
	check(not c.decor.is_arch(a.x, a.y) and c.map.gates[c.map.idx(a.x, a.y)] == 0 and c.connected(west, east, "priest"), "Torbogen lässt sich zurücknehmen")


func test_archway_strands_nobody() -> void:
	var g := _gated_city()
	var c: City = g.c
	var a: Vector2i = g.arch
	c.decor.place("archway", a.x, a.y)
	c.decor.set_gate(a.x, a.y, 0)
	# beim Sperren schon jenseits: kommt trotzdem heim
	var w := c.walker_ai._spawn("water_carrier", "roam", g.well, a + Vector2i(5, 0))
	w.service = "water"
	c.decor.set_gate(a.x, a.y, Defs.PASS_ALL)
	c.walker_ai._return_home(w)
	for i in 300:
		c.walker_ai._update(w)
		if w.tile == g.well.access:
			break
	check(w.tile == g.well.access, "Wer ausgesperrt wurde, findet nach Hause")
	# zum Feuer führt der Weg auch durch gesperrte Bögen
	var v := c.walker_ai._spawn("prefect", "roam", g.well, g.well.access)
	check(c.walker_ai._send_to_fire(v, g.far), "Vigiles kommen immer zum Feuer")
	var arrived := false
	for i in 200:
		c.walker_ai._update(v)
		arrived = arrived or v.tile == g.far.access
	check(arrived, "Vigiles laufen durch den Torbogen")
	# Einwanderer
	var lot := c.place("house", a.x + 3, a.y - 2)
	check(not c.connected(a - Vector2i(5, 0), lot.access, "immigrant"), "Einwanderer lassen sich aussperren")


func test_paving_and_props() -> void:
	var s := _bare_city()
	var c: City = s[0]
	var o: Vector2i = s[1]
	check(c.decor.pave("paving_mosaic", o.x, o.y) and c.map.roads[c.map.idx(o.x, o.y)] == CityMap.PLAZA, "Mosaik ist ein Platz")
	check(not c.decor.can_pave("paving_mosaic", o.x, o.y) and c.decor.pave("paving_brick", o.x, o.y), "Muster lassen sich austauschen")
	check(not c.decor.can_pave("stairs", o.x + 1, o.y), "Treppen brauchen einen Hang")
	check(c.decor.put("deco_bench", Vector2(o) + Vector2(0.3, 0.7), 1), "Bank steht auf dem Platz")
	check(not c.decor.put("deco_urn", Vector2(o) + Vector2(0.32, 0.72), 0), "Zwei Dinge stehen nicht ineinander")
	check(not c.decor.can_put("deco_lily", Vector2(o) + Vector2(2.5, 2.5)), "Seerosen brauchen Wasser")
	check(c.decor.place("basin", o.x + 2, o.y + 2) and c.decor.put("deco_lily", Vector2(o) + Vector2(2.5, 2.5), 0), "Seerosen schwimmen im Becken")
	var before := c.map.desirability[c.map.idx(o.x + 1, o.y + 1)]
	c._update_desirability()
	check(c.map.desirability[c.map.idx(o.x + 1, o.y + 1)] > before, "Schmuck hebt die Attraktivität")
	var again := City.from_dict(c.to_dict().duplicate(true))
	check(again.decor.props.size() == 2 and again.map.paving == c.map.paving and again.map.pools == c.map.pools, "Schönbau übersteht Speichern und Laden")
	check(c.place("house", o.x + 2, o.y + 5) != null, "Haus steht neben dem Garten")


func test_new_pavings() -> void:
	var s := _bare_city()
	var c: City = s[0]
	var o: Vector2i = s[1]
	for k in Decor.PAVINGS.size():
		check(k == Decor.RETAINING or not Defs.building(Decor.PAVINGS[k]).is_empty(), "Belag %d ist bekannt" % k)
	check(Decor.PAVINGS[Decor.RETAINING] == "" and not Decor.is_paving("") and Decor.paving_name(Decor.RETAINING) == "plaza", "Die Nummer der Stützmauer ist kein Belag")
	check(c.decor.pave("paving_garden", o.x, o.y) and c.decor.pave("paving_fan", o.x + 1, o.y), "Gartenplatten und Schuppenpflaster lassen sich legen")
	var again := City.from_dict(c.to_dict().duplicate(true))
	check(Decor.paving_name(again.map.paving[c.map.idx(o.x + 1, o.y)]) == "paving_fan", "Neuer Belag übersteht Speichern und Laden")
	check(Blueprint.take(c, Rect2i(o, Vector2i(2, 1))).cost() > 0, "Neuer Belag lässt sich kopieren")


func test_avenue() -> void:
	var s := _bare_city()
	var c: City = s[0]
	var o: Vector2i = s[1]
	var tiles := range(8).map(func(i: int) -> Vector2i: return o + Vector2i(i, 4))
	var price := c.decor.avenue_cost("avenue_cypress", tiles)
	c.history.begin("Allee")
	c.decor.make_avenue("avenue_cypress", tiles)
	c.history.commit()
	check(5000 - c.treasury == price and price > 0, "Die Vorschau nennt den wahren Preis (%d, bezahlt %d)" % [price, 5000 - c.treasury])
	check(tiles.all(func(t: Vector2i) -> bool: return c.map.has_road(t.x, t.y)), "Die Allee legt ihre Straße selbst an")
	check(c.decor.props.size() == 16, "An beiden Rändern stehen Zypressen (%d)" % c.decor.props.size())
	check(c.decor.make_avenue("avenue_cypress", tiles) == 0, "Ein zweites Mal kommt nichts dazu")
	check(not c.decor.can_put("deco_urn", Vector2(o) + Vector2(3.5, 4.5)) and c.decor.can_put("deco_urn", Vector2(o) + Vector2(3.1, 4.07)), "Die Fahrbahn bleibt frei, der Rand nicht")
	c.place_road(o.x + 3, o.y + 5)
	check(c.decor.props.size() == 15, "Eine Einmündung räumt den Baum im Weg (%d)" % c.decor.props.size())
	var again := City.from_dict(c.to_dict().duplicate(true))
	check(again.decor.props.size() == 15, "Allee übersteht Speichern und Laden")
	c.history.undo()
	check(not c.map.has_road(o.x, o.y + 4) and c.decor.props.is_empty(), "Rückgängig nimmt Straße und Bäume zurück")
	var pine := c.decor.avenue_plan("avenue_pine", tiles)
	check(pine.size() > 0 and pine.size() < 16, "Pinien stehen mit Abstand")
	c.treasury = 60
	c.decor.make_avenue("avenue_grand", tiles)
	check(c.decor.props.size() > 0 and c.decor.props.size() < 16, "Ohne Geld wächst keine Allee")


func test_winding_road() -> void:
	for goal: Vector2i in [Vector2i(14, 9), Vector2i(-11, 3), Vector2i(0, 12), Vector2i(-7, -7), Vector2i(1, 0), Vector2i(0, 0)]:
		var a := Vector2i(30, 30)
		var way := CityView.winding(a, a + goal)
		var linked := true
		var seen := {}
		for i in way.size():
			seen[way[i]] = true
			linked = linked and (i == 0 or absi(way[i].x - way[i - 1].x) + absi(way[i].y - way[i - 1].y) == 1)
		check(way[0] == a and way[-1] == a + goal and linked and seen.size() == way.size(), "Geschwungener Weg nach %s ist zusammenhängend" % goal)


func test_sacred_way_and_oldtown() -> void:
	var c := City.create("campania")
	check(DemoBuilder.sacred_way(c).x >= 0, "Platz für die Heilige Straße")
	for type: String in ["capitolium", "sanctuary_fortuna", "mausoleum", "great_baths", "temple_mars", "temple_diana", "temple_vesta", "altar_peace", "obelisk", "horti", "pond_garden",
			"orchard", "grotto", "copse", "meadow"]:
		check(c.count_type(type) > 0, "%s steht" % type)
	check(c.perk("mood") > 0.0 and c.perk("fire") == 0.0, "Ohne Priester mahnt niemand zur Vorsicht")
	c.step()
	for b: Building in c.buildings.values():
		b.workers = b.needs_workers()
	check(is_equal_approx(c.perk("fire"), 0.2), "Der Vestatempel senkt die Brandgefahr (%.2f)" % c.perk("fire"))
	check(c.god_target("jupiter") > 60.0, "Die Heiligtümer heben die Gunst")
	check(not c.can_place("capitolium", 1, 1, true).ok, "Nur ein Kapitol")
	var old := City.create("tiber")
	DemoBuilder.oldtown(old)
	old._recompute_roads()
	var houses := old.buildings.values().filter(func(b: Building) -> bool: return b.is_house())
	check(houses.size() > 60 and houses.all(func(b: Building) -> bool: return old.has_access(b)), "Die Altstadt ist bewohnt und überall erreichbar (%d Häuser)" % houses.size())
	check(old.decor.props.size() > 40, "Alleen führen aus der Altstadt (%d Stücke)" % old.decor.props.size())


func test_terrace() -> void:
	var c := City.create("tiber")
	c.treasury = 5000
	var m := c.map
	var done := false
	for y in range(8, m.size - 12):
		for x in range(8, m.size - 12):
			if done or not m.is_flat(x, y) or m.is_flat(x + 3, y) or not m.is_free(x, y):
				continue
			var level := c.decor.level_at(x, y)
			var r := Rect2i(x, y, 4, 3)
			if c.decor.level_cost(r, level) == 0 or not c.decor.can_level(r, level):
				continue
			c.history.begin("Terrasse")
			var old := m.heights.duplicate()
			check(c.decor.make_level(r, level), "Terrasse lässt sich ebnen")
			c.history.commit()
			var flat := true
			for ty in range(r.position.y, r.end.y):
				for tx in range(r.position.x, r.end.x):
					flat = flat and m.is_flat(tx, ty) and m.is_free(tx, ty)
			check(flat, "Terrasse ist eben und bebaubar")
			var w := m.size + 1
			var corners := true
			for q: Vector2i in [r.position, Vector2i(r.end.x, r.position.y), Vector2i(r.position.x, r.end.y), r.end]:
				var away := Vector2i(-1 if q.x == r.position.x else 1, -1 if q.y == r.position.y else 1)
				corners = corners and absi(m.heights[(q.y + away.y) * w + q.x + away.x] - level) <= Relief.UNIT
			check(corners, "Auch schräg neben der Ecke nur ein Schritt")
			var steep := 0
			for hy in m.size:
				for hx in m.size:
					steep = maxi(steep, maxi(absi(m.heights[hy * w + hx] - m.heights[hy * w + hx + 1]), absi(m.heights[hy * w + hx] - m.heights[(hy + 1) * w + hx])))
			check(steep <= Relief.UNIT, "Hänge steigen höchstens einen Schritt je Feld")
			check(c.decor.level_cost(r, level) == 0, "Eine fertige Terrasse kostet nichts mehr")
			c.history.undo()
			check(m.heights == old and c.treasury == 5000, "Terrasse lässt sich zurücknehmen")
			done = true
	check(done, "Es gibt einen Hang für eine Terrasse")


func test_history() -> void:
	var s := _bare_city()
	var c: City = s[0]
	var o: Vector2i = s[1]
	var h := c.history
	var stock := c.material_stock("timber") if Defs.goods.has("timber") else 0
	h.begin("Haus")
	var b := c.place("house", o.x, o.y)
	check(h.commit(), "Bauen wird aufgezeichnet")
	var paid := 5000 - c.treasury
	check(paid > 0 and h.undo_name() == "Haus", "Name des Handgriffs")
	h.undo()
	check(not c.buildings.has(b.id) and c.treasury == 5000 and c.map.is_free(o.x, o.y), "Rückgängig: Haus weg, Geld zurück")
	if Defs.goods.has("timber"):
		check(c.material_stock("timber") == stock, "Rückgängig: Baustoffe zurück")
	h.redo()
	check(c.building_at(o.x, o.y) != null and c.treasury == 5000 - paid, "Wiederherstellen baut es wieder")
	b = c.building_at(o.x, o.y)
	b.level = 3
	b.pop = 17
	h.begin("Abreißen")
	c.demolish(o.x, o.y)
	h.commit()
	h.undo()
	b = c.building_at(o.x, o.y)
	check(b != null and b.level == 3 and b.pop == 17, "Abgerissenes kommt mit Bewohnern zurück")
	h.begin("Versetzen")
	c.move_building(b, o.x + 3, o.y + 3)
	h.commit()
	h.undo()
	check(b.x == o.x and b.y == o.y and c.building_at(o.x, o.y) == b, "Versetztes kehrt zurück")
	h.begin("Straße")
	for i in 4:
		c.place_road(o.x + 5, o.y + i)
	h.commit()
	c._recompute_roads()
	h.undo()
	c._recompute_roads()
	check(not c.map.has_road(o.x + 5, o.y) and c.road_grid.is_point_solid(o + Vector2i(5, 0)), "Straße verschwindet auch aus der Wegsuche")
	h.begin("Deko")
	c.decor.put("deco_urn", Vector2(o) + Vector2(6.5, 6.5), 0)
	h.commit()
	h.undo()
	check(c.decor.props.is_empty(), "Deko verschwindet wieder")
	h.redo()
	check(c.decor.props.size() == 1, "Deko kommt wieder")
	h.begin("Nichts")
	check(not h.commit(), "Ohne Änderung entsteht kein Eintrag")


## Wer schon vor der eigenen Tür zu einem Brand gerufen wird, läuft hin, statt erst seinen Rundgang zu gehen
func test_vigil_at_the_door() -> void:
	var c := City.create("tiber")
	DemoBuilder.build(c, 3)
	run_months(c, 2)
	var called := 0
	for p: Building in c.buildings.values():
		if p.type != "prefecture" or not c.has_access(p):
			continue
		var w := c.walker_ai._spawn("prefect", "roam", p, p.access)
		w.service = "fire"
		var near: Building = null
		for id in c.walker_ai._served_from(c.map.idx(w.tile.x, w.tile.y)):
			var b: Building = c.buildings[id]
			if b != p and b.burning == 0 and c.has_access(b):
				near = b
		if near == null:
			continue
		near.burning = 100
		c.walker_ai._start_tour(w)
		var goal: Vector2i = w.path[-1] if not w.path.is_empty() else w.tile
		check(w.role == "fire" and w.target == near.id and goal == near.access, "Der Vigil geht sofort zum Brand")
		near.burning = 0
		called += 1
	check(called > 0, "Es gab einen Brand neben einer Wache")


func test_shore_keeps_bridges() -> void:
	var c := City.create("tiber")
	var m := c.map
	var tried := 0
	for y in range(4, m.size - 6):
		for x in range(4, m.size - 6):
			var spot := c.can_place("jetty", x, y, true)
			if tried >= 5 or not spot.ok:
				continue
			tried += 1
			var at := Vector2i(x + (1 if spot.side == "px" else 0), y + (1 if spot.side == "py" else 0))
			for layer: PackedByteArray in [m.roads, m.aqueducts]:
				layer[m.idx(at.x, at.y)] = 1
				check(not c.can_place("jetty", x, y, true).ok or c.can_place("jetty", x, y, true).side != spot.side, "Kein Steg auf einer Brücke")
				layer[m.idx(at.x, at.y)] = 0
	check(tried == 5, "Es gab Ufer zum Prüfen")


## Deko weicht, wenn unter ihr gebaut wird
func test_props_give_way() -> void:
	var s := _bare_city()
	var c: City = s[0]
	var o: Vector2i = s[1]
	for k in 3:
		check(c.decor.put("deco_urn", Vector2(o) + Vector2(1.5 + k * 2, 1.5), 0), "Urne steht")
	c.place_road(o.x + 1, o.y + 1)
	check(c.decor.props.size() == 2, "Unter einer neuen Straße verschwindet die Urne")
	check(c.decor.place("basin", o.x + 3, o.y + 1) and c.decor.props.size() == 1, "In einem neuen Becken steht keine Urne")
	c.map.aqueducts[c.map.idx(o.x + 5, o.y + 1)] = Aqueducts.DRY
	c.decor.clear_misfits(o.x + 5, o.y + 1)
	check(c.decor.props.is_empty(), "Unter einem Aquädukt steht keine Urne")
	c.decor.put("deco_urn", Vector2(o) + Vector2(3.9999, 4.5), 0)
	check(c.decor.props.size() == 1 and Vector2i(floori(c.decor.props[0].x), floori(c.decor.props[0].y)) == o + Vector2i(4, 4), "Gespeichert wird der geprüfte Ort")


func test_undo_after_fire() -> void:
	var s := _bare_city()
	var c: City = s[0]
	var o: Vector2i = s[1]
	c.history.begin("Häuser")
	var a := c.place("house", o.x, o.y)
	c.place("house", o.x + 4, o.y)
	c.history.commit()
	c.remove_building(a, true)
	c.history.undo()
	check(c.treasury == 5000 - int(a.def.cost), "Für Abgebranntes gibt es beim Rückgängigmachen nichts zurück (%d)" % c.treasury)


func test_settings_apply_at_once() -> void:
	var before := Settings.edge_scroll
	var view := CityView.new()
	add_child(view)
	view.setup(City.create("tiber"))
	for on: bool in [true, false, true]:
		Settings.edge_scroll = on
		Settings.changed.emit()
		check(view.camera.edge_scroll == on, "Scrollen am Rand folgt jeder Änderung")
	view.free()
	Settings.edge_scroll = before
	for e: Array in [["speed_up", KEY_PLUS], ["speed_down", KEY_MINUS]]:
		var key := InputEventKey.new()
		key.keycode = e[1]
		key.physical_keycode = KEY_BRACKETRIGHT if e[1] == KEY_PLUS else KEY_SLASH      # deutsche Tastatur
		key.pressed = true
		check(key.is_action_pressed(e[0]), "Plus und Minus gelten nach ihrer Beschriftung")


func test_blueprint() -> void:
	var c := City.create("tiber")
	c.creative = true
	var o := _free_spot(c, 14)
	check(o.x >= 0, "Platz für die Vorlage")
	for i in 5:
		c.place_road(o.x + i, o.y)
	var b := c.place("house", o.x, o.y + 1, false, 2)
	c.set_look(b, [4, 3, 2])
	c.decor.place("wall_stone", o.x + 4, o.y + 1)
	c.decor.put("deco_urn", Vector2(o) + Vector2(3.25, 1.5), 1)
	var bp := Blueprint.take(c, Rect2i(o, Vector2i(5, 3)))
	check(bp.ways.size() == 5 and bp.buildings.size() == 1 and bp.lines.size() == 1 and bp.props.size() == 1, "Vorlage enthält alles")
	check(bp.turned().turned().turned().turned().buildings[0].at == bp.buildings[0].at, "Vier Vierteldrehungen ergeben die Vorlage")
	var at := o + Vector2i(6, 5)
	var t := bp.turned()
	check(t.size == Vector2i(3, 5) and t.build(c, at) == 8, "Gedrehte Vorlage wird vollständig gebaut")
	var copy: Building = null
	for q: Building in c.buildings.values():
		if q.type == "house" and q != b:
			copy = q
	check(copy != null and copy.rot == 3 and copy.look() == [4, 3, 2], "Haus ist mitgedreht und sieht gleich aus")


func test_creative() -> void:
	var c := City.create("tiber")
	var o := _free_spot(c, 6)
	c.treasury = 0
	c.reserve = {}
	check(not c.can_place("senate", o.x, o.y).ok, "Ohne Geld und Rang kein Senat")
	c.creative = true
	check(c.place("senate", o.x, o.y) != null and c.treasury == 0, "Kreativmodus baut alles umsonst")
	check(City.from_dict(c.to_dict().duplicate(true)).creative, "Kreativmodus wird gespeichert")


func test_garden() -> void:
	var c := City.create("tiber")
	var at := DemoBuilder.garden(c)
	check(at.x >= 0 and c.decor.props.size() == 27, "Schaugarten steht (%d Stücke)" % c.decor.props.size())
	check(c.decor.gate(at.x, at.y - 8) == 5, "Mauer hat ein Tor zur Straße")


func test_monuments_and_harbour() -> void:
	var c := City.create("campania")
	var fee := func(r: Dictionary) -> bool: return r.kind == "sea"
	var partner: String = c.trade.routes.keys().filter(func(p): return fee.call(c.trade.routes[p]))[0]
	var cost := c.trade.route_cost(partner)
	var price := c.trade.sell_price("wine")
	check(DemoBuilder.monuments(c).x >= 0, "Platz für das Regierungsviertel")
	DemoBuilder.harbour(c)
	for type: String in ["palace", "basilica", "senate", "rotunda", "residence", "temple_precinct", "triumphal_arch", "victory_column", "colossus",
			"naval_harbour", "shipyard", "lighthouse", "customs", "emporium", "jetty", "promenade"]:
		check(c.count_type(type) > 0, "%s steht" % type)
	c.step()   # Straßenanschluss
	check(c.perk("mood") > 0.0 and c.perk("tax") == 0.0, "Ohne Personal wirken nur Denkmäler")
	for b: Building in c.buildings.values():
		b.workers = b.needs_workers()
	check(is_equal_approx(c.perk("tax"), 0.35), "Senat, Statthalter und Palast heben die Steuern (%.2f)" % c.perk("tax"))
	check(c.trade.route_cost(partner) < cost, "Flotte macht Seerouten billiger")
	check(c.trade.sell_price("wine") > price, "Zollhaus und Basilika heben die Preise")
	check(c.trade.visit_limit(true) == 60 and c.trade.visit_limit(false) == 40, "Werft vergrößert nur Schiffsladungen")
	check(c.god_target("jupiter") > 60.0, "Rundtempel und Tempelbezirk heben die Gunst")
	check(not c.can_place("palace", 1, 1, true).ok, "Nur ein Palast")
	# Boote: nur Darstellung, bleiben auf freiem Wasser
	var state := c.rng.state
	var boats := Boats.new()
	boats.update(c, 0.0)
	var wet := true
	for i in 40:
		c.tick += 25
		boats.update(c, 0.0)
		for w: Walker in boats.fleet.values():
			wet = wet and Boats.navigable(c, w.tile, 0)
	check(boats.fleet.size() > 4 and wet, "Boote fahren auf freiem Wasser (%d)" % boats.fleet.size())
	check(c.rng.state == state, "Boote verändern die Simulation nicht")
	check(Boats.target(boats._homes, 1.0) < Boats.target(boats._homes, 0.0), "Nachts sind weniger Boote unterwegs")


func _free_spot(c: City, size: int, depth := 0) -> Vector2i:
	for y in range(20, 100):
		for x in range(20, 100):
			if _all_free(c, x, y, size, depth):
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _all_free(c: City, x: int, y: int, size: int, depth := 0) -> bool:
	for j in (depth if depth > 0 else size):
		for i in size:
			if not c.can_place_road(x + i, y + j) or not c.can_place("well", x + i, y + j, true).ok:
				return false
	return true


# ---------------------------------------------------------------- Licht, Wetter, Bodenbewuchs
func test_house_forms() -> void:
	var missing := []
	for level in range(1, 8):
		for v in Defs.house_skins("pleb", level):
			for turn in 4:
				var key := "house_pleb_%d_%d%s" % [level, v, Building.turn_suffix(turn)]
				if not Sprites.has(key):
					missing.append(key)
	check(missing.is_empty(), "alle Hausformen haben Bilder: %s" % [missing])
	check(Defs.house_skins("pleb", 1) == 6 and Defs.house_skins("pleb", 4) == 9, "Zelte in sechs, Häuser in neun Formen")


func test_cast_shadows() -> void:
	var morning := CastShadows.direction(7.5)
	var noon := CastShadows.direction(12.75)
	var evening := CastShadows.direction(18.0)
	check(morning.length() > noon.length() * 1.5 and evening.length() > noon.length() * 1.5, "mittags sind Schatten am kürzesten")
	check(morning.y > 0.0 and evening.y < 0.0, "Schatten wandern mit der Sonne")
	check(CastShadows.visibility(2.0) == 0.0 and CastShadows.visibility(12.0) == 1.0, "nachts wirft nichts einen Schatten")


func test_weather() -> void:
	var before := Settings.weather
	var w := Weather.new()
	Settings.weather = true
	w._goal = 1.0
	w._left = 1000.0
	for i in 60:
		w.update(1.0, 12.0, 10)
	check(w.rain == 1.0 and w.wet == 1.0 and w.mist == 0.0, "Schauer macht nass, mittags kein Nebel")
	w._goal = 0.0
	for i in 20:
		w.update(1.0, 6.5, 10)
	check(w.rain == 0.0 and w.wet > 0.4 and w.mist > 0.5, "Wege trocknen langsam, morgens steht Nebel")
	Settings.weather = false
	w.update(1.0, 6.5, 10)
	check(w.rain == 0.0 and w.wet == 0.0 and w.mist == 0.0, "Wetter lässt sich abschalten")
	Settings.weather = before
	w.free()


func test_trails() -> void:
	# ein Weg läuft um eine Ecke, sonst nur Wiese: getreten wird allein in der Ecke
	var n := 12
	var blank := PackedByteArray()
	blank.resize(n * n)
	var grass := blank.duplicate()
	grass.fill(CityMap.Terrain.GRASS)
	var none := TerrainLayer.trail_field(n, grass, blank, blank, blank)
	check(none.count(0) == none.size(), "ohne Wege und Häuser entstehen keine Trampelpfade")
	var c := City.create("tiber")
	DemoBuilder.build(c, 2, false)
	var m := c.map
	var layer := TerrainLayer.new()
	var lots := PackedByteArray()
	lots.resize(m.size * m.size)
	var field := TerrainLayer.trail_field(m.size, m.terrain, m.roads, m.trees, lots)
	check(field.count(0) < field.size(), "in der Stadt entstehen Trampelpfade")
	check(field == TerrainLayer.trail_field(m.size, m.terrain, m.roads, m.trees, lots), "Trampelpfade bleiben beim Neuladen gleich")
	layer.free()


func test_ground_cover() -> void:
	var c := City.create("tiber")
	var cover := GroundCover.new()
	cover.setup(c)
	var blooming := 0
	var wrong := 0
	for y in c.map.size:
		for x in c.map.size:
			var f := cover.flowers_on(x, y)
			blooming += int(f > 0)
			wrong += int(f > 0 and (c.map.is_water(x, y) or c.map.has_road(x, y)))
	check(blooming > 100 and blooming < c.map.size * c.map.size / 2, "Blumen wachsen in Streifen (%d Felder)" % blooming)
	check(wrong == 0, "keine Blumen auf Wasser und Wegen")
	c.map.fertility.fill(40)
	var barren := _count_flowers(cover)
	c.map.fertility.fill(220)
	check(_count_flowers(cover) > barren * 2, "auf fruchtbarem Boden blüht mehr")
	cover.free()


func _count_flowers(cover: GroundCover) -> int:
	var sum := 0
	for y in cover.city.map.size:
		for x in cover.city.map.size:
			sum += cover.flowers_on(x, y)
	return sum


func test_soil_field() -> void:
	var m := City.create("tiber").map
	var soil := TerrainLayer.soil_field(m)
	var changed := 0
	var bare_shore := 0
	for y in m.size:
		for x in m.size:
			var i := m.idx(x, y)
			if m.is_water(x, y) or m.is_rock(x, y) or m.terrain[i] == CityMap.Terrain.SAND:
				for d: Vector2i in Walker.DIRS:
					var q := Vector2i(x, y) + d
					if m.in_bounds(q.x, q.y) and m.fertility[m.idx(q.x, q.y)] > 0 and soil[i] == 0:
						bare_shore += 1
			elif soil[i] != m.fertility[i]:
				changed += 1
	check(changed == 0, "Darstellung zeigt die echte Fruchtbarkeit")
	check(bare_shore == 0, "Ufer sehen nicht karg aus")


func test_nature_atlas() -> void:
	var c := City.create("campania")
	var atlas := NatureAtlas.for_map(c.map)
	var size := atlas.texture.get_size()
	var bad := []
	var taken := []
	for key: String in Sprites.entries:
		if not atlas.has(key):
			continue
		var r := atlas.region(key)
		var mid := r.get_center().y / size.y
		var band := 0
		while band < 3 and mid > atlas.bands[band]:
			band += 1
		if band != NatureAtlas.kind_of(key) or not Rect2(Vector2.ZERO, size).encloses(r) or taken.any(func(q: Rect2) -> bool: return q.grow(8.0).intersects(r)):
			bad.append(key)
		taken.append(r)
	check(taken.size() > 60 and bad.is_empty(), "Jedes Bild liegt frei in seinem Band (%s)" % [bad])
	var missing := []
	for i in c.map.size * c.map.size:
		if c.map.trees[i] > 0 and not atlas.has("tree_%s_%d" % [c.map.tree_style, c.map.trees[i]]):
			missing.append(i)
	check(missing.is_empty(), "Alle Bäume der Karte sind dabei")


func test_quality() -> void:
	var before := Settings.quality
	var c := City.create("tiber")
	DemoBuilder.build(c, 2, false)
	var view := CityView.new()
	add_child(view)
	view.setup(c)
	for q: Settings.Quality in [Settings.Quality.LOW, Settings.Quality.ULTRA, Settings.Quality.HIGH, Settings.Quality.MEDIUM, Settings.Quality.ULTRA]:
		Settings.quality = q
		view.apply_quality()
		view.terrain._process(0.0)
		view.objects.casts.set_sun(12.0, 1.0)
		var ultra := q == Settings.Quality.ULTRA
		check(view.objects.casts.visible == (q in [Settings.Quality.MEDIUM, Settings.Quality.HIGH]), "Gemalte Schlagschatten nur bei Mittel und Hoch")
		check((view.terrain._canvas == null) == (q >= Settings.Quality.HIGH), "Ab Hoch entsteht der Boden in voller Auflösung")
		var code := view.terrain.material_ref.shader.code
		check(code.contains("#define RELIT\n") if ultra else code.contains("#define THRIFT %d\n" % (Settings.Quality.HIGH - q)), "Der Boden kennt die Stufe")
		check((view.relight != null) == ultra, "Echtzeitlicht nur bei Ultra")
		check((view.objects.nature.texture is CanvasTexture) == ultra, "Formbilder der Landschaft nur bei Ultra")
		var b: Building = c.buildings.values()[0]
		var strip: Sprite2D = view.objects._buildings[b.id][0]
		check((strip.texture is CanvasTexture) == (ultra and Sprites.entry(b.sprite_key(0)).get("relief", false)), "Gebäude wechseln ihr Bild mit der Stufe")
	check(Passersby.target(1000, 0.0) < 1000 / Passersby.PER_CITIZENS, "Unter Hoch sind weniger Passanten unterwegs")
	view.free()
	Settings.quality = before
	var img := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	check(Sprites.halved(img).get_size() == Vector2(64, 32), "Halbierte Bilder behalten nach außen ihre Größe")


## Zu jedem stehenden Bild gehört ein Formbild in halber Größe, sonst wirft es bei Ultra falsche Schatten.
func test_relight_images() -> void:
	var missing := []
	var wrong := []
	for key: String in Sprites.entries:
		var e: Dictionary = Sprites.entries[key]
		if e.has("frame") or key.begins_with("icon_") or key.begins_with("pile_") or key.right(2) in ["_n", "_m", "_s"] or key.begins_with("walker_") or key.begins_with("worker_") or key.begins_with("waterwheel_f"):
			continue
		if not e.get("relief", false):
			missing.append(key)
		elif (load("res://assets/sprites/%s_g.webp" % key) as Texture2D).get_size() != Vector2(ceilf(e.size[0] / 2.0), ceilf(e.size[1] / 2.0)):
			wrong.append(key)
	# die feinen Bilder der Grafikstufe Ultra (assets/hd)
	for key: String in Sprites.fine:
		var e: Dictionary = Sprites.fine[key]
		if not Sprites.entries.has(key) or not ResourceLoader.exists("res://assets/hd/%s_f.webp" % key):
			missing.append("hd/" + key)
		elif (load("res://assets/hd/%s_f.webp" % key) as Texture2D).get_size() != Vector2(ceilf(e.size[0] / 2.0), ceilf(e.size[1] / 2.0)):
			wrong.append("hd/" + key)
	check(missing.is_empty(), "Alle stehenden Bilder haben ein Formbild %s" % [missing.slice(0, 5)])
	check(wrong.is_empty(), "Formbilder sind genau halb so groß %s" % [wrong.slice(0, 5)])


func test_background_save() -> void:
	var c := City.create("tiber")
	run_months(c, 1)
	var was := Game.city
	Game.city = c
	Game.save_in_background("test_faden")
	var expected := JSON.stringify(c.to_dict())
	c.treasury += 5000                 # was danach geschieht, gehört nicht mehr in den Spielstand
	Game.finish_writing()
	var f := FileAccess.open_compressed(Game._path("test_faden"), FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	check(f != null and f.get_as_text() == expected, "Der Spielstand entspricht dem Augenblick des Speicherns")
	Game.delete_save("test_faden")
	Game.city = was


func test_start_screen() -> void:
	var menu := MainMenu.new()
	add_child(menu)
	for page in ["_title_page", "_maps_page", "_settings_page", "_load_page", "_about_page"]:
		menu.call(page)
		check(menu._page.get_child_count() >= 2, "Seite %s hat Inhalt und Leiste" % page)
	menu._maps_page()
	menu._select_map("campania")
	check(menu._name.text == Defs.maps["campania"].city, "Kartenwahl schlägt den Stadtnamen vor")
	menu.free()


# ---------------------------------------------------------------- Höhenstufen
func test_relief() -> void:
	for id in Defs.map_ids_sorted():
		var c := City.create(id)
		var m := c.map
		var w := m.size + 1
		var steep := 0
		var wet := 0
		var flat := 0
		var highest := 0
		var kinks := 0
		for y in w:
			for x in w:
				var h := m.heights[y * w + x]
				highest = maxi(highest, h)
				if x > 0:
					steep += int(absi(h - m.heights[y * w + x - 1]) > Relief.UNIT)
				if x > 0 and x < w - 1:
					kinks += int(absi(m.heights[y * w + x - 1] + m.heights[y * w + x + 1] - 2 * h) > 3 and not m.is_rock(mini(x, m.size - 1), mini(y, m.size - 1)))
				if y > 0:
					steep += int(absi(h - m.heights[(y - 1) * w + x]) > Relief.UNIT)
		for y in m.size:
			for x in m.size:
				wet += int(m.is_water(x, y) and (m.heights[y * w + x] != 0 or not m.is_flat(x, y)))
				flat += int(m.is_flat(x, y) and m.is_free(x, y))
		check(steep == 0, "%s: kein Hang ist steiler als ein Schritt je Feld" % id)
		check(wet == 0, "%s: Wasser liegt unten und eben" % id)
		check(flat > m.size * m.size / 4, "%s: genug ebenes Bauland (%d)" % [id, flat])
		check(kinks < 12, "%s: Hänge laufen weich aus (%d Knicke)" % [id, kinks])
		check(highest >= Relief.STEPS * Relief.UNIT * 3, "%s: das Land hat Höhen (%d)" % [id, highest])


func test_building_on_slopes() -> void:
	var c := City.create("tiber")
	var m := c.map
	var hang := Vector2i(-1, -1)
	for y in range(5, m.size - 5):
		for x in range(5, m.size - 5):
			if hang.x < 0 and m.is_free(x, y) and not m.is_flat(x, y):
				hang = Vector2i(x, y)
	check(hang.x >= 0, "Hang gefunden")
	check(not c.can_place("house", hang.x, hang.y).ok, "kein Haus am Hang")
	check(c.can_place_road(hang.x, hang.y), "Straßen führen den Hang hinauf")
	check(c.can_place("plant_cypress", hang.x, hang.y, true).ok, "Bäume wachsen auch am Hang")
	var back := CityMap.from_dict(JSON.parse_string(JSON.stringify(m.to_dict())))
	check(back.heights == m.heights, "Höhen stehen im Spielstand")
	var old := m.to_dict()
	old.erase("heights")
	check(CityMap.from_dict(old).is_flat(hang.x, hang.y), "ältere Spielstände bleiben flach")


## Terrassen quer über die Karte: Nirgends entsteht ein zu steiler Hang, Bebautes und Wasser bleiben liegen.
func test_many_terraces() -> void:
	var c := City.create("campania")
	c.creative = true
	var m := c.map
	var w := m.size + 1
	var before := m.heights.duplicate()
	var made := 0
	for y in range(3, m.size - 8, 7):
		for x in range(3, m.size - 8, 6):
			var level := c.decor.level_at(x, y)
			var r := Rect2i(x, y, 3 + y % 3, 2 + x % 4)
			if c.decor.can_level(r, level) and c.decor.make_level(r, level):
				made += 1
	check(made > 20, "viele Terrassen entstehen (%d)" % made)
	var steep := 0
	var moved := 0
	for y in m.size:
		for x in m.size:
			var i := y * w + x
			steep += int(absi(m.heights[i] - m.heights[i + 1]) > Relief.UNIT or absi(m.heights[i] - m.heights[i + w]) > Relief.UNIT)
			if m.is_water(x, y) or m.is_rock(x, y) or m.has_road(x, y):
				for k: int in [0, 1, w, w + 1]:
					moved += int(m.heights[i + k] != before[i + k])
	check(steep == 0, "kein Hang steiler als ein Schritt je Feld (%d)" % steep)
	check(moved == 0, "Wasser, Fels und Straßen bleiben liegen (%d)" % moved)


func test_old_slopes_get_soft() -> void:
	var c := City.create("tiber")
	var m := c.map
	var w := m.size + 1
	# gerade Rampe in ganzen Schritten, wie sie frühere Spielstände enthalten
	var ramp := func(x: int) -> int: return clampi(x - 40, 0, 3)
	for y in w:
		for x in w:
			m.heights[y * w + x] = ramp.call(x)
	m.terrain.fill(CityMap.Terrain.GRASS)
	m.trees.fill(0)
	m.roads.fill(0)
	m.roads[m.idx(41, 60)] = CityMap.ROAD
	c.creative = true
	check(c.place("well", 43, 30) != null, "Brunnen steht am Hangfuß")
	var old := c.to_dict()
	old.map.erase("height_unit")
	var back := City.from_dict(JSON.parse_string(JSON.stringify(old)))
	var h := back.map.heights
	check(h[80 * w + 20] == 0 and h[80 * w + 60] == 12, "ebenes Land bleibt liegen")
	check(h[80 * w + 40] > 0 and h[80 * w + 43] < 12, "die Rampe läuft weich aus")
	check(back.map.is_flat(43, 30) and h[30 * w + 43] == 12, "Gebäude behalten ihren Platz")
	check(h[60 * w + 41] == 4 and h[60 * w + 42] == 8, "Straßen behalten ihre Höhe")
	var steep := 0
	for y in w:
		for x in range(1, w):
			steep += int(absi(h[y * w + x] - h[y * w + x - 1]) > Relief.UNIT)
	check(steep == 0, "kein Hang wird steiler")
	var again := City.from_dict(JSON.parse_string(JSON.stringify(back.to_dict())))
	check(again.map.heights == h, "neue Spielstände bleiben beim Laden unverändert")


func test_picking_on_hills() -> void:
	var before := [Defs.view_size, Defs.view_turn, Defs.relief]
	var c := City.create("tiber")
	Defs.view_size = float(c.map.size)
	Defs.relief = c.map.heights
	var worst := 0.0
	for turn in 4:
		Defs.view_turn = turn
		for k in 400:
			var t := Vector2(k * 37 % 127, k * 53 % 127) + Vector2(0.5, 0.5)
			worst = maxf(worst, Defs.screen_to_tile(Defs.tile_to_screen(t)).distance_to(t))
	check(worst < 0.05, "Mausklick trifft das Feld auch auf Hügeln (Abweichung %.3f)" % worst)
	Defs.view_size = before[0]
	Defs.view_turn = before[1]
	Defs.relief = before[2]


# ---------------------------------------------------------------- Klang
func _tile_where(c: City, fits: Callable) -> Vector2:
	for y in range(8, c.map.size - 8):
		for x in range(8, c.map.size - 8):
			if fits.call(x, y):
				return Vector2(x + 0.5, y + 0.5)
	return Vector2(-1, -1)


func test_soundscape() -> void:
	for loop: String in Soundscape.LOOPS:
		check(Audio.sound_stream("amb_" + loop) != null, "Schleife %s ist vorhanden" % loop)
	for spot: String in Soundscape.SPOTS:
		for file: String in Soundscape.SPOTS[spot][0]:
			check(Audio.sound_stream("spot_" + file) != null, "Laut %s ist vorhanden" % file)
	for hand: String in Soundscape.STRIKES:
		check(Audio.sound_stream("spot_" + Soundscape.STRIKES[hand][0]) != null, "Schlag von %s ist vorhanden" % hand)
	for type: String in Soundscape.SOURCES.keys() + Soundscape.SPOT_HOMES.keys():
		check(not Defs.building(type).is_empty(), "Klangquelle %s ist ein Gebäude" % type)
	var before := [Defs.view_size, Defs.view_turn, Defs.relief]
	Defs.view_turn = 0
	var sound := Soundscape.new()
	var frame := Vector2(1600, 900)
	var at := func(c: City, tile: Vector2, zoom := 1.0, dark := 0.0, rain := 0.0, month := 5) -> Dictionary:
		Defs.view_size = float(c.map.size)
		Defs.relief = c.map.heights
		return sound.hear(Rect2(Defs.tile_to_screen(tile) - frame / zoom * 0.5, frame / zoom), zoom, dark, rain, month)
	var level := func(heard: Dictionary, loop: String) -> float: return heard.loops[loop][0]

	var bay := City.create("campania")
	sound.listen_to(bay)
	var open: Vector2 = _tile_where(bay, func(x, y): return bay.map.get_terrain(x, y) == CityMap.T.DEEP and sound.is_sea(x, y))
	check(open.x >= 0.0, "das Meer wird erkannt")
	var coast: Dictionary = at.call(bay, open)
	check(level.call(coast, "sea") > 0.4 and level.call(coast, "market") == 0.0, "am Meer rauscht die Brandung, nicht der Markt")
	check(coast.spots.has("gull"), "am Meer rufen Möwen")

	var c := City.create("tiber")
	DemoBuilder.build(c, 4, true)
	run_months(c, 6)
	sound.listen_to(c)
	var seas := 0
	for y in c.map.size:
		for x in c.map.size:
			seas += int(c.map.is_water(x, y) and sound.is_sea(x, y))
	check(seas == 0, "der Tiber ist kein Meer (%d Felder)" % seas)
	var market: Building = null
	for b: Building in c.buildings.values():
		if b.type == "market" and WorkScenes.is_working(b, c):
			market = b
	check(market != null, "ein Markt ist in Betrieb")
	var day: Dictionary = at.call(c, market.center())
	check(level.call(day, "market") > 0.4, "am Markt herrscht Gedränge")
	check(level.call(at.call(c, market.center(), 1.0, 1.0), "market") < level.call(day, "market") * 0.5, "nachts ist der Markt still")
	check(level.call(at.call(c, market.center(), 0.35), "wind") > level.call(day, "wind"), "aus der Höhe hört man mehr Wind")
	var right: Dictionary = at.call(c, market.center() + Vector2(-4, 4))
	check(right.loops.market[1].x > Defs.tile_to_screen(market.center() + Vector2(-4, 4)).x, "der Markt klingt von dort, wo er steht")
	var grove: Vector2 = _tile_where(c, func(x, y): return c.map.trees[c.map.idx(x, y)] != 0 and c.map.trees[c.map.idx(x + 3, y + 3)] != 0)
	var noon: Dictionary = at.call(c, grove)
	var midnight: Dictionary = at.call(c, grove, 1.0, 1.0)
	check(level.call(noon, "birds") > 0.2 and level.call(noon, "night") == 0.0, "tags singen Vögel")
	check(level.call(midnight, "night") > 0.2 and level.call(midnight, "birds") == 0.0, "nachts zirpen Grillen")
	check(midnight.spots.has("owl") and not noon.spots.has("owl"), "nachts ruft das Käuzchen")
	check(level.call(at.call(c, grove, 1.0, 1.0, 0.0, 0), "night") == 0.0, "im Januar gibt es keine Grillen")
	check(level.call(at.call(c, grove, 1.0, 0.0, 1.0), "birds") < level.call(noon, "birds") * 0.3, "im Regen schweigen die Vögel")
	c.start_fire(market)
	sound.listen_to(c)
	check(level.call(at.call(c, market.center()), "fire") > 0.5, "ein Brand prasselt")
	sound.free()
	Defs.view_size = before[0]
	Defs.view_turn = before[1]
	Defs.relief = before[2]
