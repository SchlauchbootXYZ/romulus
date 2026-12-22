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
	city._recompute_roads()
	city.treasury -= 100000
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
					if m.is_water(tx, ty) or m.is_rock(tx, ty) or m.roads[i] != 0:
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
		for t in _ring(b):
			if city.map.is_free(t.x, t.y) and _connect_to_via(city, t, true):
				city._recompute_roads()
				if city.has_access(b):
					return
		city.remove_building(b)


static func _ring(b: Building) -> Array:
	var out := []
	for i in b.size:
		out.append(Vector2i(b.x + i, b.y - 1))
		out.append(Vector2i(b.x - 1, b.y + i))
		out.append(Vector2i(b.x + i, b.y + b.size))
		out.append(Vector2i(b.x + b.size, b.y + i))
	return out
