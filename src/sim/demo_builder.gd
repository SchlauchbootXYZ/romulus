class_name DemoBuilder
extends RefCounted
## Baut automatisch eine kleine Beispielstadt – für Tests, Screenshots und die Menü-Kulisse.

const BLOCK := 6
const GAP := BLOCK + 1
## Womit 1×1-Zellen aufgefüllt werden
const GREEN := ["garden", "plant_cypress", "flowerbed", "garden", "plant_almond", "plant_oak", "garden", "plant_pine"]


static func build(city: City, blocks := 3, rich := false) -> Rect2i:
	var size := blocks * GAP + 1
	var area := _find_area(city, size)
	if area.size.x == 0:
		push_warning("DemoBuilder: kein Platz gefunden")
		return area
	city.treasury += 100000
	var reserve := city.reserve.duplicate()
	for g: String in Defs.MATERIALS:
		city.reserve[g] = 100000
	var m := city.map
	# roden
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if m.trees[m.idx(x, y)] != 0:
				city.demolish(x, y)
	# Straßenraster
	for i in blocks + 1:
		for j in size:
			city.place_road(area.position.x + i * GAP, area.position.y + j)
			city.place_road(area.position.x + j, area.position.y + i * GAP)
	_connect_to_via(city, area.position)
	# Blöcke füllen
	var plan := _plan(blocks, rich)
	var k := 0
	for by in blocks:
		for bx in blocks:
			var ox := area.position.x + bx * GAP + 1
			var oy := area.position.y + by * GAP + 1
			_fill_block(city, ox, oy, plan[k])
			k += 1
	# Farmen und Gewerbe außen herum
	var outer := ["farm_wheat", "farm_wheat", "farm_vegetables", "clay_pit", "lumber_camp", "farm_wheat"]
	if blocks >= 3:
		outer += ["farm_vegetables", "clay_pit", "farm_olives", "oil_press"]
	if rich:
		outer += ["farm_vines", "winery", "pig_farm", "carpenter", "mill", "bakery", "sheep_farm", "weaver", "fullery", "charcoal_kiln", "smelter"]
	for t in outer:
		_place_near(city, t, area.grow(8))
	if rich:
		_build_aqueduct(city, area)
		for t in ["circus", "stadium"]:
			_place_near(city, t, area.grow(1))
	city._recompute_roads()
	city.treasury -= 100000
	city.reserve = reserve
	city.treasury = maxi(city.treasury, 2000)
	return area


## Schaugarten: Platz mit Mosaik, Becken und Kanal, umgeben von Säulengang, Hecke und Mauer. Für Bildschirmfotos und Tests.
## Gibt die Mitte zurück oder (-1, -1), wenn kein ebener Platz frei ist.
static func garden(city: City) -> Vector2i:
	const N := 17
	var o := _open_ground(city, Vector2i(N, N))
	if o.x < 0:
		return o
	var was := city.creative
	city.creative = true
	# Wege im Kreuz, Muster auf den Feldern
	for i in N:
		city.place_road(o.x + 8, o.y + i)
	for y in range(5, 12):
		for x in range(5, 12):
			city.decor.pave("paving_mosaic" if absi(x - 8) < 2 and absi(y - 8) < 2 else "paving_marble", o.x + x, o.y + y)
	for y in range(12, 16):
		for x in range(2, 15):
			if x != 8:
				city.decor.pave("paving_gravel" if x < 5 else "paving_brick" if x < 8 else "paving_basalt" if x < 12 else "plaza", o.x + x, o.y + y)
	for i in N:
		city.decor.place("wall_stone", o.x + i, o.y)
		if i > 0:
			city.decor.place("wall_stone", o.x, o.y + i)
			city.decor.place("hedge_row", o.x + N - 1, o.y + i)
			if i < N - 1:
				city.decor.place("balustrade" if i < 8 else "fence", o.x + i, o.y + N - 1)
	for i in range(4, 13):
		if i != 8:
			city.decor.place("colonnade", o.x + i, o.y + 4)
	for y in range(6, 11):
		for x in range(1, 4):
			city.decor.place("basin", o.x + x, o.y + y)
	for y in range(5, 12):
		city.decor.place("basin", o.x + 14, o.y + y)
	city.place("fountain_large", o.x + 2, o.y + 2, true, 0)
	city.place("fountain_small", o.x + 6, o.y + 2, true, 0)
	city.place("fountain_grand", o.x + 11, o.y + 1, true, 0)
	var c := Vector2(o)
	for e: Array in [["deco_lion", 7.35, 11.6, 0], ["deco_lion", 9.65, 11.6, 0], ["deco_hero", 6.5, 6.5, 0], ["deco_nymph", 10.5, 6.5, 0], ["deco_lantern", 5.4, 11.5, 0], ["deco_lantern", 11.6, 11.5, 0],
			["deco_brazier", 7.4, 5.4, 0], ["deco_brazier", 9.6, 5.4, 0], ["deco_bench", 5.5, 8.5, 1], ["deco_bench", 11.5, 8.5, 1], ["deco_tub", 5.4, 7.5, 0], ["deco_tub", 5.4, 9.5, 0], ["deco_topiary", 11.6, 7.4, 0],
			["deco_topiary", 11.6, 9.6, 0], ["deco_stall", 3.0, 13.4, 0], ["deco_stall", 4.2, 14.8, 1], ["deco_amphorae", 5.4, 13.2, 0], ["deco_urn", 9.5, 12.5, 0], ["deco_urn", 9.5, 15.4, 0], ["deco_banner", 7.4, 12.5, 0],
			["deco_banner", 7.4, 15.4, 0], ["deco_herm", 12.5, 13.0, 0], ["deco_sundial", 13.4, 14.5, 0], ["deco_trophy", 10.6, 14.2, 0], ["deco_lily", 1.8, 7.2, 0], ["deco_lily", 2.9, 9.4, 1], ["deco_lily", 14.5, 7.5, 2]]:
		city.decor.put(e[0], c + Vector2(e[1], e[2]), e[3])
	city.creative = was
	return o + Vector2i(8, 8)


## Terrassengarten: drei Stufen am Hang mit Treppen, Becken und Hecken; gibt seine Mitte zurück.
static func hillside(city: City) -> Vector2i:
	const W := 9
	var m := city.map
	var was := city.creative
	city.creative = true
	var out := Vector2i(-1, -1)
	var heights := m.heights.duplicate()
	var paving := m.paving.duplicate()
	var trees := m.trees.duplicate()
	for y in range(6, m.size - 18):
		for x in range(6, m.size - 16):
			var level := city.decor.level_at(x + 4, y + 1)
			if out.x >= 0 or level < 3 * Relief.UNIT or absi(level - 2 * Relief.UNIT - city.decor.level_at(x + 4, y + 9)) > Relief.UNIT or not city.decor.can_level(Rect2i(x, y, W, 3), level):
				continue
			var ok := true
			for k in 3:
				var r := Rect2i(x, y + 4 * k, W, 3)
				var at := level - k * Relief.UNIT
				ok = ok and (city.decor.level_cost(r, at) == 0 or city.decor.make_level(r, at))
			if ok:
				out = Vector2i(x, y)
			else:
				m.heights = heights.duplicate()
				m.paving = paving.duplicate()
				m.trees = trees.duplicate()
	if out.x >= 0:
		for y in 11:
			for x in W:
				var at := out + Vector2i(x, y)
				if m.trees[m.idx(at.x, at.y)] != 0:
					city.demolish(at.x, at.y)
				if y % 4 == 3:
					if x in [3, 4, 5]:
						city.decor.pave("stairs", at.x, at.y)
				elif x in [3, 4, 5]:
					city.decor.pave("paving_marble", at.x, at.y)
				elif y > 3 and y % 4 == 1 and x in [1, 2, 6, 7]:
					city.decor.place("basin", at.x, at.y)
				elif x == 0 or x == W - 1:
					city.decor.place("hedge_row", at.x, at.y)
		city.place("fountain_small", out.x + 1, out.y + 1, true, 0)
		city.place("fountain_small", out.x + 7, out.y + 1, true, 0)
		for k in 3:
			for x: float in [2.6, 6.4]:
				city.decor.put("deco_urn" if k else "deco_nymph", Vector2(out) + Vector2(x, 4 * k + 2.5), 0)
	city.creative = was
	return out + Vector2i(4, 5) if out.x >= 0 else out


## Regierungsviertel mit allen Prachtbauten rund um einen Marmorplatz; gibt seine Mitte zurück.
static func monuments(city: City) -> Vector2i:
	const SIZE := Vector2i(20, 17)
	var o := _open_ground(city, SIZE)
	if o.x < 0:
		return o
	var was := city.creative
	city.creative = true
	for e: Array in [["temple_precinct", 0, 0], ["palace", 7, 0], ["colossus", 14, 2], ["victory_column", 18, 3], ["senate", 1, 7], ["basilica", 15, 7],
			["rotunda", 1, 12], ["residence", 15, 12], ["triumphal_arch", 8, 13]]:
		city.place(e[0], o.x + int(e[1]), o.y + int(e[2]), true, 0)
	for y in SIZE.y:
		for x in SIZE.x:
			var at := o + Vector2i(x, y)
			if city.map.occupant[city.map.idx(at.x, at.y)] != 0:
				continue
			if x > 5 and x < 14 and y > 6 and y < 12:
				city.decor.pave("paving_mosaic" if x > 8 and x < 11 and y > 7 and y < 11 else "paving_marble", at.x, at.y)
			elif y == 6 or y == 11 or x in [0, 5, 6, 14, 19] and y > 6:
				city.place_road(at.x, at.y)
			else:
				city.decor.pave("plaza", at.x, at.y)
	for e: Array in [["deco_lion", 8.2, 12.5], ["deco_lion", 10.8, 12.5], ["deco_banner", 7.4, 7.3], ["deco_banner", 12.6, 7.3], ["deco_brazier", 7.4, 10.6], ["deco_brazier", 12.6, 10.6],
			["deco_hero", 7.5, 9.0], ["deco_nymph", 12.5, 9.0], ["deco_topiary", 13.5, 7.4], ["deco_topiary", 13.5, 10.6]]:
		city.decor.put(e[0], Vector2(o) + Vector2(e[1], e[2]), 0)
	city.creative = was
	return o + Vector2i(10, 8)


## Hafenviertel an der Küste mit allen Ufergebäuden; gibt seine Mitte zurück.
static func harbour(city: City) -> Vector2i:
	var m := city.map
	var want := ["naval_harbour", "shipyard", "dock", "lighthouse", "promenade", "promenade", "promenade", "jetty", "jetty", "fishing_wharf"]
	var was := city.creative
	city.creative = true
	var shore := _mainland(m)
	# Der Uferabschnitt mit den meisten Bauplätzen, deren Wasserseite dem Betrachter zugewandt ist
	var sites := {}
	for y in range(6, m.size - 10):
		for x in range(6, m.size - 10):
			if shore.has(Vector2i(x, y)) and m.water_dist[m.idx(x, y)] in [1, 2, 3] and city.can_place("naval_harbour", x, y, true).get("side", "") in ["px", "py"]:
				var block := Vector2i(x, y) / 12
				sites[block] = sites.get(block, 0) + 1
	var best := Vector2i(m.size / 24, m.size / 24)
	for block: Vector2i in sites:
		if sites[block] > sites.get(best, 0):
			best = block
	var mid := best * 12 + Vector2i(6, 6)
	var built: Array[Building] = []
	for type: String in want:
		var spot := _near_spot(city, type, mid, true, shore)
		if spot.x >= 0:
			built.append(city.place(type, spot.x, spot.y, true))
	for type: String in ["customs", "emporium", "warehouse"]:
		var spot := _near_spot(city, type, mid, false, shore)
		if spot.x >= 0:
			built.append(city.place(type, spot.x, spot.y, true))
	for b in built:
		for t in Aqueducts.border(b):
			if m.in_bounds(t.x, t.y) and not m.is_water(t.x, t.y):
				city.place_road(t.x, t.y)
		b.workers = b.needs_workers()
	# Zwei Handelsschiffe sind schon in der Bucht
	var docks := built.filter(func(b: Building): return b.type == "dock")
	var left := 7
	for p: String in ["alexandria", "roma"]:
		var w: Walker = city.walker_ai.spawn_trader(p, true, docks[0]) if docks and city.trade.routes.has(p) else null
		if w and w.path.size() > left:
			var rest: Array = w.path.slice(w.path.size() - left)
			w.tile = rest[0]
			w.next = w.tile
			w.set_path(rest)
			left += 7
	city.creative = was
	return mid


## Alles Land, das ohne Brücke von der Via aus erreichbar ist (keine Inseln)
static func _mainland(m: CityMap) -> Dictionary:
	var seen := {m.entry: true}
	var queue: Array[Vector2i] = [m.entry]
	while not queue.is_empty():
		var t: Vector2i = queue.pop_back()
		for d: Vector2i in Walker.DIRS:
			var n := t + d
			if m.in_bounds(n.x, n.y) and not m.is_water(n.x, n.y) and not seen.has(n):
				seen[n] = true
				queue.append(n)
	return seen


static func _near_spot(city: City, type: String, mid: Vector2i, shore: bool, land: Dictionary) -> Vector2i:
	var best := Vector2i(-1, -1)
	var dist := INF
	for y in range(maxi(mid.y - 34, 2), mini(mid.y + 34, city.map.size - 6)):
		for x in range(maxi(mid.x - 34, 2), mini(mid.x + 34, city.map.size - 6)):
			var d := Vector2(x, y).distance_to(mid)
			if d >= dist or not land.has(Vector2i(x, y)):
				continue
			var r := city.can_place(type, x, y, true)
			if r.ok and (not shore or r.side in ["px", "py"]):
				dist = d
				best = Vector2i(x, y)
	return best


## Freie, ebene Fläche möglichst nahe der Kartenmitte, von Bäumen geräumt
static func _open_ground(city: City, area: Vector2i) -> Vector2i:
	var m := city.map
	var o := Vector2i(-1, -1)
	var best := INF
	var mid := Vector2i(m.size / 2, m.size / 2)
	for y in range(6, m.size - area.y - 6):
		for x in range(6, m.size - area.x - 6):
			var d := Vector2(x, y).distance_to(mid)
			if d < best and _clear(city, Rect2i(Vector2i(x, y), area)):
				best = d
				o = Vector2i(x, y)
	if o.x >= 0:
		for y in area.y:
			for x in area.x:
				if m.trees[m.idx(o.x + x, o.y + y)] != 0:
					city.demolish(o.x + x, o.y + y)
	return o


static func _clear(city: City, r: Rect2i) -> bool:
	var m := city.map
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var i := m.idx(x, y)
			if m.occupant[i] != 0 or m.roads[i] != 0 or m.aqueducts[i] != 0 or m.is_water(x, y) or m.is_rock(x, y) or not m.is_flat(x, y):
				return false
	return true


static func _plan(blocks: int, rich: bool) -> Array:
	# Zellen 0..8 (3×3 à 2×2 Felder); die Mitte (4) hat keinen Straßenanschluss → Schmuck
	var plans := [
		["house", "house", "house", "well", "rose_garden", "house", "house", "house", "house"],
		["house", "market", "house", "temple_ceres", "garden", "house", "house", "prefecture", "house"],
		["granary", "", "house", "", "", "house", "house", "house", "house"],
		["house", "doctor", "house", "forum", "plaza", "plaza", "house", "house", "house"],
		["warehouse", "", "house", "", "", "pottery", "house", "engineer", "house"],
		["house", "house", "house", "temple_jupiter", "statue", "house", "house", "well", "house"],
		["house", "well", "house", "school", "rose_garden", "market", "house", "house", "house"],
		["house", "house", "house", "house", "statue", "house", "house", "prefecture", "house"],
		["house", "doctor", "house", "well", "garden", "house", "house", "engineer", "house"],
	]
	if rich:
		plans[7] = ["theater", "", "house", "", "", "house", "house", "baths", ""]
		plans[8] = ["house", "doctor", "house", "park", "", "house", "", "", "engineer"]
		plans += [
			["palaestra", "", "house", "", "", "house", "ball_court", "house", "house"],
			["house", "market", "house", "well", "garden", "prefecture", "house", "house", "house"],
			["amphitheater", "", "house", "", "", "house", "house", "engineer", "house"],
		]
	var out := []
	for i in blocks * blocks:
		out.append(plans[i % plans.size()])
	return out


## Block 6×6 in 3×3 Zellen à 2×2 aufteilen
static func _fill_block(city: City, ox: int, oy: int, cells: Array) -> void:
	for i in 9:
		var t: String = cells[i]
		if t == "":
			continue
		if t == "plaza":
			for d in 4:
				city.place_plaza(ox + (i % 3) * 2 + d % 2, oy + (i / 3) * 2 + d / 2)
			continue
		var col := i % 3
		var row := i / 3
		var cx := ox + col * 2
		var cy := oy + row * 2
		var s := int(Defs.building(t).size)
		if s > 1:
			city.place(t, cx, cy, true)
			continue
		# 1×1: an die Straßenseite, Rest der Zelle mit Gärten füllen
		var px := cx + (1 if col == 2 else 0)
		var py := cy + (1 if row == 2 else 0)
		city.place(t, px, py, true)
		for dy in 2:
			for dx in 2:
				if cx + dx != px or cy + dy != py:
					city.place(GREEN[(cx + dx * 3 + (cy + dy) * 5) % GREEN.size()], cx + dx, cy + dy, true)


static func _find_area(city: City, size: int) -> Rect2i:
	var m := city.map
	var best := Rect2i()
	var best_score := 1e9
	var via := []
	for i in m.size * m.size:
		if m.roads[i] != 0:
			via.append(Vector2i(i % m.size, i / m.size))
	for y in range(2, m.size - size - 2, 3):
		for x in range(2, m.size - size - 2, 3):
			var bad := 0
			var fert := 0
			for ty in range(y, y + size):
				for tx in range(x, x + size):
					var i := m.idx(tx, ty)
					if m.is_water(tx, ty) or m.is_rock(tx, ty) or m.roads[i] != 0 or not m.is_flat(tx, ty):
						bad += 1
					fert += m.fertility[i]
				if bad > 0:
					break
			if bad > 0:
				continue
			var d := 1e9
			var c := Vector2(x + size / 2.0, y + size / 2.0)
			for v: Vector2i in via:
				d = minf(d, c.distance_to(Vector2(v)))
			# nah an der Via, aber nicht auf dem besten Ackerland
			var score := d + fert / float(size * size) * 0.02
			if score < best_score:
				best_score = score
				best = Rect2i(x, y, size, size)
	return best


static func _connect_to_via(city: City, from: Vector2i, as_path := false) -> bool:
	## Legt eine Straße (oder einen Feldweg) von from zum nächsten Straßenfeld mit Anschluss an die Via.
	var m := city.map
	var n := m.size
	var prev := {}
	var queue: Array[Vector2i] = [from]
	prev[from] = from
	var found := Vector2i(-1, -1)
	var head := 0
	while head < queue.size() and head < 20000:
		var p := queue[head]
		head += 1
		if m.has_road(p.x, p.y) and city.entry_connected(p):
			found = p
			break
		for o: Vector2i in Walker.DIRS:
			var q := p + o
			if q.x < 0 or q.y < 0 or q.x >= n or q.y >= n or prev.has(q):
				continue
			var i := m.idx(q.x, q.y)
			if m.is_rock(q.x, q.y) or m.occupant[i] != 0:
				continue
			prev[q] = p
			queue.append(q)
	if found.x < 0:
		return false
	var p: Vector2i = found
	while p != from:
		p = prev[p]
		if m.has_road(p.x, p.y):
			continue
		if m.trees[m.idx(p.x, p.y)] != 0:
			city.demolish(p.x, p.y)
		if as_path:
			city.place_path(p.x, p.y)
		else:
			city.place_road(p.x, p.y)
	city._recompute_roads()
	return true


## Sucht den nächstgelegenen gültigen Bauplatz um die Stadt und schließt ihn ans Straßennetz an.
static func _place_near(city: City, type: String, area: Rect2i) -> void:
	var s := int(Defs.building(type).size)
	var c := area.get_center()
	var cands := []
	for y in range(maxi(1, area.position.y - 30), mini(city.map.size - s - 1, area.end.y + 30)):
		for x in range(maxi(1, area.position.x - 30), mini(city.map.size - s - 1, area.end.x + 30)):
			if area.grow(1).intersects(Rect2i(x, y, s, s)):
				continue
			cands.append(Vector2i(x, y))
	cands.sort_custom(func(a, b): return a.distance_squared_to(c) < b.distance_squared_to(c))
	for p: Vector2i in cands:
		if not city.can_place(type, p.x, p.y, true).ok:
			continue
		var b := city.place(type, p.x, p.y, true)
		if b == null:
			continue
		if city.has_access(b):
			return
		# Zufahrt bauen: freies Nachbarfeld suchen
		for t in Aqueducts.border(b):
			if city.map.is_free(t.x, t.y) and _connect_to_via(city, t, true):
				city._recompute_roads()
				if city.has_access(b):
					return
		city.remove_building(b)


## Schöpfwerk am nächsten Ufer, von dort ein Aquädukt zum Stadtrand; ein Wohnhaus dort weicht einem Nymphäum.
static func _build_aqueduct(city: City, area: Rect2i) -> void:
	var c := Vector2(area.get_center())
	var spots := []
	for y in range(maxi(1, area.position.y - 40), mini(city.map.size - 3, area.end.y + 40)):
		for x in range(maxi(1, area.position.x - 40), mini(city.map.size - 3, area.end.x + 40)):
			if not area.grow(3).has_point(Vector2i(x, y)) and city.can_place("waterwheel", x, y, true).ok:
				spots.append(Vector2i(x, y))
	spots.sort_custom(func(a, b): return Vector2(a).distance_squared_to(c) < Vector2(b).distance_squared_to(c))
	# lieber eine Leitung, die man auch sieht; notfalls die nächstbeste
	for shortest: int in [9, 1]:
		for i in range(0, mini(spots.size(), 160), 8):
			var wheel := city.place("waterwheel", spots[i].x, spots[i].y, true)
			if wheel == null:
				continue
			var path := _aqueduct_route(city, wheel)
			if path.size() > shortest:
				var end: Vector2i = path.pop_back()
				var house := city.building_at(end.x, end.y)
				var at := Vector2i(house.x, house.y)
				city.remove_building(house)
				# die Schauseite blickt in Fließrichtung, das Aquädukt kommt von hinten
				var flow: Vector2i = end - path.back() if not path.is_empty() else Vector2i.DOWN
				city.place("nymphaeum", at.x, at.y, true, Defs.FRONTS.find(flow))
				for t: Vector2i in path:
					if city.map.trees[city.map.idx(t.x, t.y)] != 0:
						city.demolish(t.x, t.y)
					city.aqueducts.place(t.x, t.y)
				return
			city.remove_building(wheel)


## Kürzester Weg vom Schöpfwerk zum ersten Wohnhaus, nie bergauf; kreuzt Straßen nur gerade. Das letzte Feld liegt im Haus.
static func _aqueduct_route(city: City, wheel: Building) -> Array:
	var prev := {}
	var queue := []
	for t in Aqueducts.border(wheel):
		for k in 4:
			var from: Vector2i = t - Walker.DIRS[k]
			if not wheel.contains(from.x, from.y) or not city.map.in_bounds(t.x, t.y) or not city.aqueducts.runs_down(from, t):
				continue
			prev[[t, k]] = null
			queue.append([t, k])
	var head := 0
	while head < queue.size():
		var s: Array = queue[head]
		head += 1
		var t: Vector2i = s[0]
		if not city.map.in_bounds(t.x, t.y):
			continue
		var b := city.building_at(t.x, t.y)
		if b and b.type == "house":
			var path := []
			var node: Variant = s
			while node != null:
				path.push_front(node[0])
				node = prev[node]
			return path
		var road := city.map.has_road(t.x, t.y)
		if b or city.map.is_rock(t.x, t.y) or road and not city.aqueducts.can_place(t.x, t.y, {t - Walker.DIRS[s[1]]: true, t + Walker.DIRS[s[1]]: true}):
			continue
		for k: int in [s[1]] if road else [s[1], (s[1] + 1) % 4, (s[1] + 3) % 4]:
			var n := [t + Walker.DIRS[k], k]
			if not prev.has(n) and city.map.in_bounds(n[0].x, n[0].y) and city.aqueducts.runs_down(t, n[0]):
				prev[n] = s
				queue.append(n)
	return []
