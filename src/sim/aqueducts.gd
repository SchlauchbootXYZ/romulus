class_name Aqueducts
extends RefCounted
## Wasserleitungen: Ein Schöpfwerk am Wasser speist die angeschlossenen Aquädukt-Felder, diese speisen
## Nymphäen. Das Wasser läuft dabei nur eben oder bergab. Ein Nymphäum mit fließendem Wasser versorgt alle Häuser im Umkreis ohne Wasserträgerinnen.

signal changed

const DRY := 1
const WET := 2
const RADIUS := 10                    ## Reichweite eines Nymphäums in Feldern
const FOUNTAINS_PER_WHEEL := 3        ## so viele Nymphäen speist ein Schöpfwerk
const FIRE_FACTOR := 0.5              ## Löschwasser in der Nähe: Brandgefahr steigt nur halb so schnell

var city: City
var map: CityMap
var fed: Dictionary = {}              ## Nymphäum-ID -> true, wenn Wasser ankommt
var reached: Dictionary = {}          ## Nymphäum-ID -> true, wenn die Leitung bis hierher fällt, auch ohne freies Schöpfwerk
var supplied: Dictionary = {}         ## Gebäude-ID -> true im Umkreis eines laufenden Nymphäums


func _init(c: City) -> void:
	city = c
	map = c.map


# ================================================================ Bauen
func has(x: int, y: int) -> bool:
	return map.in_bounds(x, y) and map.aqueducts[map.idx(x, y)] != 0


## Darf hier ein Bogen stehen? planned: Felder (Vector2i -> true), die im selben Zug mitgebaut werden.
## Über Straßen führt die Leitung nur quer hinüber, damit der Weg frei bleibt.
func can_place(x: int, y: int, planned := {}) -> bool:
	if not map.in_bounds(x, y):
		return false
	var i := map.idx(x, y)
	if map.aqueducts[i] != 0 or map.occupant[i] != 0 or map.trees[i] != 0 or map.is_rock(x, y):
		return false
	return map.roads[i] == 0 or _crosses(x, y, planned)


## Verlaufen Straße und Leitung auf diesem Feld quer zueinander?
func _crosses(x: int, y: int, planned := {}) -> bool:
	for k in 4:
		var t: Vector2i = Vector2i(x, y) + Walker.DIRS[k]
		if not map.has_road(t.x, t.y):
			continue
		if has(t.x, t.y) or planned.has(t):
			return false   # Leitung liefe die Straße entlang
		var side: Vector2i = Vector2i(x, y) + Walker.DIRS[(k + 1) % 4]
		var other: Vector2i = Vector2i(x, y) + Walker.DIRS[(k + 3) % 4]
		if map.has_road(side.x, side.y) or map.has_road(other.x, other.y):
			return false   # Kreuzung oder Kurve
	return true


## Darf unter einem bestehenden Bogen eine Straße hindurch?
func road_fits(x: int, y: int) -> bool:
	var m := mask(x, y)
	if m != 5 and m != 10 and m & (m - 1) != 0:
		return false
	for k in 4:
		var t: Vector2i = Vector2i(x, y) + Walker.DIRS[k]
		if m >> k & 1 and map.has_road(t.x, t.y):
			return false
	return true


func place(x: int, y: int) -> bool:
	var cost := int(Defs.building("aqueduct").cost)
	var need := City.materials_for("aqueduct")
	if not can_place(x, y) or not city.can_pay(cost) or not city.missing_materials(need).is_empty():
		return false
	city.spend(cost, "construction")
	city.use_materials(need)
	map.aqueducts[map.idx(x, y)] = DRY
	city.tiles_changed.emit(Rect2i(x, y, 1, 1))
	recompute()
	return true


func remove(x: int, y: int) -> void:
	map.aqueducts[map.idx(x, y)] = 0
	city.tiles_changed.emit(Rect2i(x, y, 1, 1))
	recompute()


# ================================================================ Leitungsnetz
## Anschlüsse eines Feldes als Bits in der Reihenfolge von Walker.DIRS: Nachbarbögen, Schöpfwerke, Nymphäen
func mask(x: int, y: int, planned := {}) -> int:
	var m := 0
	for k in 4:
		var t: Vector2i = Vector2i(x, y) + Walker.DIRS[k]
		if has(t.x, t.y) or planned.has(t):
			m |= 1 << k
		else:
			var b := city.building_at(t.x, t.y)
			if b and b.kind == "waterworks":
				m |= 1 << k
	return m


## Höhe eines Feldes: Summe seiner vier Ecken in Schritten. Am Hang liegt sie zwischen den Terrassen.
func level(t: Vector2i) -> int:
	var w := map.size + 1
	var i := t.y * w + t.x
	return map.heights[i] + map.heights[i + 1] + map.heights[i + w] + map.heights[i + w + 1]


## Wasser läuft eben weiter oder bergab, nie bergauf.
func runs_down(from: Vector2i, to: Vector2i) -> bool:
	return level(to) <= level(from)


## Alles, was das Wasser von einem Schöpfwerk aus erreicht: Leitungsfelder und Bauwerke, die nächsten zuerst.
## planned: Felder (Vector2i -> true), die schon mitgerechnet werden, obwohl sie erst geplant sind.
func flow(wheel: Building, planned := {}) -> Dictionary:
	var tiles := {}
	var works := {wheel.id: true}
	var queue: Array[Vector2i] = []       # Felder, aus denen Wasser weiterläuft
	for x in wheel.size:
		for y in wheel.size:
			queue.append(Vector2i(wheel.x + x, wheel.y + y))
	var head := 0
	while head < queue.size():
		var from := queue[head]
		head += 1
		for d: Vector2i in Walker.DIRS:
			var t := from + d
			if tiles.has(t) or not map.in_bounds(t.x, t.y) or not runs_down(from, t):
				continue
			if has(t.x, t.y) or planned.has(t):
				tiles[t] = true
				queue.append(t)
				continue
			var b := city.building_at(t.x, t.y)
			if b and b.kind == "waterworks" and b.burning == 0 and not works.has(b.id):
				works[b.id] = true
				for x in b.size:
					for y in b.size:
						queue.append(Vector2i(b.x + x, b.y + y))
	return {"tiles": tiles, "works": works}


func _running_wheels() -> Array:
	return city.buildings_of_kind("waterworks").filter(func(b: Building) -> bool: return b.type == "waterwheel" and b.burning == 0)


## Felder, die mit den geplanten Bögen Wasser führen würden
func preview(planned: Dictionary) -> Dictionary:
	var wet := {}
	for w: Building in _running_wheels():
		wet.merge(flow(w, planned).tiles)
	return wet


## Steht das Feld neben Wasser, das nur bergauf hineinkäme? wet: Felder, die Wasser führen
func is_uphill(t: Vector2i, wet: Dictionary) -> bool:
	if wet.has(t):
		return false
	for d: Vector2i in Walker.DIRS:
		var from := t + d
		if not map.in_bounds(from.x, from.y) or runs_down(from, t):
			continue
		var b := city.building_at(from.x, from.y)
		if wet.has(from) or b and b.type == "waterwheel" and b.burning == 0:
			return true
	return false


## Felder, die gerade Wasser führen
func wet_tiles() -> Dictionary:
	var out := {}
	for i in map.aqueducts.size():
		if map.aqueducts[i] == WET:
			out[Vector2i(i % map.size, i / map.size)] = true
	return out


## Verfolgt das Wasser von den Schöpfwerken aus durch das Netz.
func recompute() -> void:
	var before := fed
	fed = {}
	reached = {}
	for i in map.aqueducts.size():
		if map.aqueducts[i] == WET:
			map.aqueducts[i] = DRY
	var sources := {}                     # Nymphäum-ID -> Schöpfwerke, deren Wasser es erreicht
	for w: Building in _running_wheels():
		var f := flow(w)
		for t: Vector2i in f.tiles:
			map.aqueducts[map.idx(t.x, t.y)] = WET
		for id in f.works:
			if city.buildings[id].type == "nymphaeum":
				reached[id] = true
				sources.get_or_add(id, []).append(w.id)
	var loads := {}                        # Schöpfwerk-ID -> Nymphäen, die es speist
	for id in sources:
		if _assign(id, sources, loads, {}):
			fed[id] = true
	for id in before:
		if not fed.has(id) and city.buildings.has(id):
			var b: Building = city.buildings[id]
			city.message.emit("Das Nymphäum liegt trocken – die Wasserleitung ist unterbrochen.", "warn", Vector2i(b.x, b.y))
	changed.emit()


## Teilt dem Nymphäum ein Schöpfwerk zu. Ist keines frei, weicht ein anderes Nymphäum auf ein weiteres Schöpfwerk aus.
func _assign(id: int, sources: Dictionary, loads: Dictionary, tried: Dictionary) -> bool:
	for w: int in sources[id]:
		if tried.has(w):
			continue
		tried[w] = true
		var served: Array = loads.get_or_add(w, [])
		if served.size() < FOUNTAINS_PER_WHEEL:
			served.append(id)
			return true
		for k in served.size():
			if _assign(served[k], sources, loads, tried):
				served[k] = id
				return true
	return false


static func border(b: Building) -> Array:
	var out := []
	for i in b.size:
		out.append(Vector2i(b.x + i, b.y - 1))
		out.append(Vector2i(b.x - 1, b.y + i))
		out.append(Vector2i(b.x + i, b.y + b.size))
		out.append(Vector2i(b.x + b.size, b.y + i))
	return out


## Versorgt die Häuser rund um laufende Nymphäen (alle 30 Ticks).
func serve() -> void:
	supplied = {}
	for id in fed:
		var f: Building = city.buildings.get(id)
		if f == null:
			continue
		var r := f.rect().grow(RADIUS)
		for b: Building in city.buildings.values():
			if not supplied.has(b.id) and r.intersects(b.rect()):
				supplied[b.id] = true
				if b.is_house():
					b.services["water"] = Defs.SERVICE_DURATION


## Leitungsfelder und Bauwerke, die mit b verbunden sind, auch wenn das Wasser dorthin bergauf müsste
func network(b: Building) -> Dictionary:
	var tiles := {}
	var works := {b.id: true}
	var queue: Array = border(b)
	while not queue.is_empty():
		var t: Vector2i = queue.pop_back()
		if tiles.has(t):
			continue
		if has(t.x, t.y):
			tiles[t] = true
			for d: Vector2i in Walker.DIRS:
				queue.append(t + d)
			continue
		var o := city.building_at(t.x, t.y)
		if o and o.kind == "waterworks" and not works.has(o.id):
			works[o.id] = true
			queue.append_array(border(o))
	return {"tiles": tiles, "works": works}
