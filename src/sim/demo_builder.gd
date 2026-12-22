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
		outer += ["farm_vines", "winery", "pig_farm", "carpenter"]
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


## Kürzester Weg vom Schöpfwerk zum ersten Wohnhaus; kreuzt Straßen nur gerade. Das letzte Feld liegt im Haus.
static func _aqueduct_route(city: City, wheel: Building) -> Array:
	var prev := {}
	var queue := []
	for t in Aqueducts.border(wheel):
		for k in 4:
			if not wheel.contains(t.x - Walker.DIRS[k].x, t.y - Walker.DIRS[k].y):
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
			if not prev.has(n):
				prev[n] = s
				queue.append(n)
	return []
