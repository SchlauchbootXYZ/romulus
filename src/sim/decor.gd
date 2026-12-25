class_name Decor
extends RefCounted
## Schönbau: Mauern, Hecken, Zäune und Säulengänge, Zierbecken und Kanäle, Pflastermuster, Terrassen
## und frei gestellte Kleinigkeiten. Alles liegt in eigenen Schichten der Karte und belegt keine Gebäude-IDs.

signal changed(rect: Rect2i)          ## Mauern oder Becken
signal props_changed

## Reihenfolge = Wert in CityMap.barriers; nie umsortieren, Spielstände merken sich die Nummer
const BARRIERS := ["", "wall_stone", "hedge_row", "fence", "balustrade", "colonnade", "archway", "garden_wall", "box_hedge"]
const ARCH := "archway"               ## Torbogen als Straßensperre, siehe CityMap.gates
## Reihenfolge = Wert in CityMap.paving; 0 = Travertinplatz. Platz 8 gehört RETAINING und bleibt leer.
const STEEPEST := 24          ## so weit reicht das Angleichen eines Hangs höchstens
const PAVINGS := ["plaza", "paving_marble", "paving_basalt", "paving_brick", "paving_mosaic", "paving_gravel", "stairs", "paving_garden", "", "paving_fan"]
const RETAINING := 8                  ## CityMap.paving neben einer Terrasse: der Hang ist gemauert
const BASIN := "basin"
const MAX_PROPS := 4000
const KERB := 0.43                   ## Abstand der Alleebäume von der Straßenmitte
const KERB_FROM := 0.36              ## ab hier gilt ein Standort als Straßenrand

var city: City
var map: CityMap
var props: Array[Dictionary] = []     ## {k: Art, x, y: Feldkoordinate, r: Drehung 0..3}


func _init(c: City) -> void:
	city = c
	map = c.map


static func is_line(type: String) -> bool:
	return type == BASIN or type in BARRIERS and type != ""


static func is_paving(type: String) -> bool:
	return type != "" and type in PAVINGS


static func is_avenue(type: String) -> bool:
	return Defs.building(type).get("kind", "") == "avenue"


## Name des Belags zu einem Wert aus CityMap.paving
static func paving_name(value: int) -> String:
	return PAVINGS[value] if value < PAVINGS.size() and PAVINGS[value] != "" else "plaza"


static func is_prop(type: String) -> bool:
	return Defs.building(type).get("kind", "") == "prop"


# ================================================================ Mauern und Becken
func barrier_at(x: int, y: int) -> String:
	return BARRIERS[map.barriers[map.idx(x, y)]] if map.in_bounds(x, y) else ""


func _in_layer(type: String, t: Vector2i) -> bool:
	if not map.in_bounds(t.x, t.y):
		return false
	var i := map.idx(t.x, t.y)
	return map.pools[i] != 0 if type == BASIN else map.barriers[i] != 0


## Darf das Stück hier stehen? Über Straßen führt es nur quer: Mauern bekommen dort ein Tor, Kanäle eine Brücke.
## planned: Felder (Vector2i -> true), die im selben Zug mitgebaut werden.
func can_place(type: String, x: int, y: int, planned := {}) -> bool:
	if not map.in_bounds(x, y):
		return false
	var i := map.idx(x, y)
	if map.occupant[i] != 0 or map.trees[i] != 0 or map.is_rock(x, y) or map.is_water(x, y) or not map.is_flat(x, y) or map.aqueducts[i] != 0:
		return false
	if type == BASIN:
		if map.pools[i] != 0 or map.barriers[i] != 0:
			return false
	elif map.barriers[i] == BARRIERS.find(type) or map.pools[i] != 0 or is_arch(x, y):
		return false
	if map.roads[i] == 0:
		return type != ARCH
	# Säulen dürfen frei auf Plätzen stehen, man geht zwischen ihnen hindurch
	if type == "colonnade" and map.roads[i] == CityMap.PLAZA:
		return true
	return _crosses(type, x, y, planned)


func _crosses(type: String, x: int, y: int, planned := {}) -> bool:
	for k in 4:
		var t: Vector2i = Vector2i(x, y) + Walker.DIRS[k]
		if not map.has_road(t.x, t.y):
			continue
		if _in_layer(type, t) or planned.has(t):
			return false
		var side: Vector2i = Vector2i(x, y) + Walker.DIRS[(k + 1) % 4]
		var other: Vector2i = Vector2i(x, y) + Walker.DIRS[(k + 3) % 4]
		if map.has_road(side.x, side.y) or map.has_road(other.x, other.y):
			return false
	return true


## Darf durch das vorhandene Stück eine Straße geführt werden?
func road_fits(x: int, y: int) -> bool:
	var i := map.idx(x, y)
	if map.barriers[i] == 0 and map.pools[i] == 0:
		return true
	var type := BASIN if map.pools[i] != 0 else barrier_at(x, y)
	if type == "colonnade":
		return true
	var m := mask(type, x, y)
	if m != 5 and m != 10 and m & (m - 1) != 0:
		return false
	for k in 4:
		var t: Vector2i = Vector2i(x, y) + Walker.DIRS[k]
		if m >> k & 1 and map.has_road(t.x, t.y):
			return false
	return true


## Anschlüsse als Bits in der Reihenfolge von Walker.DIRS. Verschiedene Mauerarten schließen aneinander an.
func mask(type: String, x: int, y: int, planned := {}) -> int:
	var m := 0
	for k in 4:
		var t: Vector2i = Vector2i(x, y) + Walker.DIRS[k]
		if _in_layer(type, t) or planned.has(t):
			m |= 1 << k
	return m


## Verlauf eines Tors, quer zur Straße: 5 = entlang x, 10 = entlang y
func across_road(x: int, y: int) -> int:
	return 10 if map.has_road(x + 1, y) or map.has_road(x - 1, y) else 5


## 0 = kein Tor, sonst Verlauf der Mauer (5 = entlang x, 10 = entlang y)
func gate(x: int, y: int) -> int:
	var i := map.idx(x, y)
	if is_arch(x, y):
		return across_road(x, y)
	if map.roads[i] == 0 or map.barriers[i] == 0 or map.barriers[i] == BARRIERS.find("colonnade") and map.roads[i] == CityMap.PLAZA:
		return 0
	var m := mask("fence", x, y)
	if m & 5:
		return 5
	if m & 10:
		return 10
	return across_road(x, y)


func place(type: String, x: int, y: int) -> bool:
	var cost := int(Defs.building(type).cost)
	var need := City.materials_for(type)
	if not can_place(type, x, y) or not city.can_pay(cost) or not city.missing_materials(need).is_empty():
		return false
	city.spend(cost, "construction")
	city.use_materials(need)
	var i := map.idx(x, y)
	if type == BASIN:
		map.pools[i] = 1
	else:
		map.barriers[i] = BARRIERS.find(type)
		map.gates[i] = Defs.PASS_SERVICES if type == ARCH else 0
		if type == ARCH:
			city.gates_changed()
	clear_misfits(x, y)
	_touch(x, y)
	return true


func remove(x: int, y: int) -> void:
	var i := map.idx(x, y)
	map.barriers[i] = 0
	map.pools[i] = 0
	if map.gates[i] != 0:
		map.gates[i] = 0
		city.gates_changed()
	clear_misfits(x, y)
	_touch(x, y)


# ================================================================ Torbögen
func is_arch(x: int, y: int) -> bool:
	return map.in_bounds(x, y) and map.barriers[map.idx(x, y)] == BARRIERS.find(ARCH)


## barred: ausgesperrte Gruppen als Bits (Defs.PASS_GROUPS)
func set_gate(x: int, y: int, barred: int) -> void:
	if not is_arch(x, y):
		return
	map.gates[map.idx(x, y)] = barred & Defs.PASS_ALL
	city.gates_changed()
	city.tiles_changed.emit(Rect2i(x, y, 1, 1))


## „alle dürfen durch“, „gesperrt für Priester, Lehrer“ …
func gate_text(x: int, y: int) -> String:
	var barred := map.gates[map.idx(x, y)]
	if barred == 0:
		return "alle dürfen durch"
	if barred == Defs.PASS_ALL:
		return "gesperrt für alle"
	if barred == Defs.PASS_SERVICES:
		return "gesperrt für alle Dienstleister"
	var names := []
	for k in Defs.PASS_GROUPS.size():
		if barred >> k & 1:
			names.append(Defs.PASS_GROUPS[k][0])
	return "gesperrt für " + (", ".join(names) if names.size() <= 3 else "%d Gruppen" % names.size())


func _touch(x: int, y: int) -> void:
	city.mark_beauty()
	city.tiles_changed.emit(Rect2i(x - 1, y - 1, 3, 3))
	changed.emit(Rect2i(x - 1, y - 1, 3, 3))


# ================================================================ Pflaster
## Muster lassen sich über Straßen, Feldwege und andere Plätze legen. Treppen brauchen einen Hang.
func can_pave(type: String, x: int, y: int) -> bool:
	if not map.in_bounds(x, y):
		return false
	var i := map.idx(x, y)
	if type == "stairs" and map.is_flat(x, y):
		return false
	if map.roads[i] == CityMap.PLAZA:
		return map.paving[i] != PAVINGS.find(type)
	return city.can_place_plaza(x, y)


func pave(type: String, x: int, y: int) -> bool:
	if not can_pave(type, x, y):
		return false
	var i := map.idx(x, y)
	var before := map.paving[i]
	map.paving[i] = PAVINGS.find(type)
	if not city.pave_plaza(x, y, int(Defs.building(type).cost)):
		map.paving[i] = before
		return false
	return true


# ================================================================ Terrassen
## Höhe, auf die eine Terrasse gelegt wird: die des Feldes, an dem das Ziehen beginnt
func level_at(x: int, y: int) -> int:
	x = clampi(x, 0, map.size - 1)      # das Ziehen darf außerhalb der Karte beginnen
	y = clampi(y, 0, map.size - 1)
	var w := map.size + 1
	var i := y * w + x
	return mini(mini(map.heights[i], map.heights[i + 1]), mini(map.heights[i + w], map.heights[i + w + 1]))


## Neue Höhen (Ecke -> Höhe) für eine Terrasse. Ringsum darf der Hang höchstens einen Schritt je Feld steigen,
## sonst verdeckt er, was dahinter liegt; wo er steiler würde, wird er bis ins gewachsene Gelände angeglichen.
## Am Rand liegt das Gelände ganze Schritte höher oder tiefer, damit die Stützmauern überall gleich hoch sind.
## Müsste sich dafür Bebautes bewegen, bleibt es dort beim gewachsenen Hang.
func grading(r: Rect2i, level: int) -> Dictionary:
	var out := _grade(r, level, Relief.UNIT)
	return out if _movable(out) else _grade(r, level, 1)


func _grade(r: Rect2i, level: int, snap: int) -> Dictionary:
	const MOST := Relief.UNIT
	var w := map.size + 1
	var reach := 1
	for d in range(2, STEEPEST + 1):     # so weit hinaus, wie der Hang vom Terrassenboden abweicht
		var moved := d == 2
		for q: Vector2i in _ring(r, d):
			if q.x >= 0 and q.y >= 0 and q.x < w and q.y < w and absi(map.heights[q.y * w + q.x] - level) > MOST * (d - 2):
				moved = true
				break
		if not moved:
			break
		reach = d
	var from := (r.position - Vector2i(reach, reach)).max(Vector2i.ZERO)
	var span := (r.end + Vector2i(reach, reach)).min(Vector2i(w - 1, w - 1)) - from + Vector2i.ONE
	# Grenzen, zwischen denen jede Ecke liegen muss; sie gehen von der Terrasse und den Ecken direkt daneben aus
	var low := PackedInt32Array()
	var high := PackedInt32Array()
	low.resize(span.x * span.y)
	high.resize(span.x * span.y)
	for k in span.x * span.y:
		var q := from + Vector2i(k % span.x, k / span.x)
		var dx := maxi(maxi(r.position.x - q.x, q.x - r.end.x), 0)
		var dy := maxi(maxi(r.position.y - q.y, q.y - r.end.y), 0)
		low[k] = -1000
		high[k] = 1000
		if maxi(dx, dy) <= 1:
			var off := map.heights[q.y * w + q.x] - level
			if snap > 1:
				off = signi(off) * ((absi(off) * 2 + snap - 1) / (2 * snap)) * snap
			# auch schräg gegenüber nur ein Schritt: Bei zweien stünde neben der Ecke der Mauer ein loses Stück
			low[k] = level + clampi(off, -MOST * maxi(dx, dy), MOST * maxi(dx, dy))
			high[k] = low[k]
	for turn in 2:
		for step in span.x * span.y:
			var k := step if turn == 0 else span.x * span.y - 1 - step
			var s := 1 if turn == 0 else -1
			var x := k % span.x - s
			var y := k / span.x - s
			if x >= 0 and x < span.x:
				low[k] = maxi(low[k], low[k - s] - MOST)
				high[k] = mini(high[k], high[k - s] + MOST)
			if y >= 0 and y < span.y:
				low[k] = maxi(low[k], low[k - s * span.x] - MOST)
				high[k] = mini(high[k], high[k - s * span.x] + MOST)
	var out := {}
	for k in span.x * span.y:
		var q := from + Vector2i(k % span.x, k / span.x)
		var h := map.heights[q.y * w + q.x]
		var to := clampi(clampi(h, low[k], high[k]), 0, 255)
		if to != h:
			out[q] = to
	return out


## Berührt keine der Ecken Bebautes, Fels oder Wasser?
func _movable(corners: Dictionary) -> bool:
	for q: Vector2i in corners:
		for o: Vector2i in [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)]:
			var t := q + o
			if map.in_bounds(t.x, t.y) and (_built(map.idx(t.x, t.y)) or map.is_rock(t.x, t.y) or map.is_water(t.x, t.y)):
				return false
	return true


## Lässt sich das Rechteck ebnen? Bebautes, Fels und Wasser dürfen dabei nicht bewegt werden.
func can_level(r: Rect2i, level: int) -> bool:
	if r.position.x < 1 or r.position.y < 1 or r.end.x >= map.size or r.end.y >= map.size:
		return false
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if map.is_rock(x, y) or map.is_water(x, y):
				return false
	return _movable(grading(r, level))


func _built(i: int) -> bool:
	return map.occupant[i] != 0 or map.roads[i] != 0 or map.aqueducts[i] != 0 or map.barriers[i] != 0 or map.pools[i] != 0


## Ecken im Abstand d rings um das Rechteck
static func _ring(r: Rect2i, d: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for x in range(r.position.x - d, r.end.x + d + 1):
		out.append(Vector2i(x, r.position.y - d))
		out.append(Vector2i(x, r.end.y + d))
	for y in range(r.position.y - d + 1, r.end.y + d):
		out.append(Vector2i(r.position.x - d, y))
		out.append(Vector2i(r.end.x + d, y))
	return out


func level_cost(r: Rect2i, level: int) -> int:
	var w := map.size + 1
	var n := 0
	var moved := grading(r, level)
	for q: Vector2i in moved:
		n += absi(map.heights[q.y * w + q.x] - int(moved[q]))
	return ceili(n * int(Defs.building("terrace").cost) / float(Relief.UNIT))


## Ebnet das Rechteck. Hänge, die dadurch am Rand entstehen, werden als Stützmauer gemauert.
func make_level(r: Rect2i, level: int) -> bool:
	var cost := level_cost(r, level)
	if cost == 0 or not can_level(r, level) or not city.can_pay(cost):
		return false
	city.spend(cost, "construction")
	var w := map.size + 1
	var moved := grading(r, level)
	var area := r.grow(2)
	for q: Vector2i in moved:
		map.heights[q.y * w + q.x] = moved[q]
		area = area.expand(q + Vector2i.ONE).expand(q - Vector2i.ONE)
	for y in range(r.position.y - 1, r.end.y + 1):
		for x in range(r.position.x - 1, r.end.x + 1):
			var i := map.idx(x, y)
			if map.roads[i] == 0:
				map.paving[i] = 0 if map.is_flat(x, y) or map.occupant[i] != 0 else RETAINING
				map.trees[i] = 0
	_drop_stubs(r.grow(1))
	city.heights_changed.emit()
	city.tiles_changed.emit(area.intersection(Rect2i(0, 0, map.size, map.size)))
	return true


## Wo nur eine einzelne Ecke aus dem Boden ragt, steht kein Mauerrest, außer als Ende einer längeren Mauer.
func _drop_stubs(r: Rect2i) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if map.paving[map.idx(x, y)] != RETAINING:
				continue
			var ends := false
			for d: Vector2i in Walker.DIRS:
				var q := Vector2i(x, y) + d
				ends = ends or map.in_bounds(q.x, q.y) and map.paving[map.idx(q.x, q.y)] == RETAINING and (_is_edge(x, y) or _is_edge(q.x, q.y))
			if not ends:
				map.paving[map.idx(x, y)] = 0


## Liegen mindestens zwei Ecken eines Feldes auf anderer Höhe als die übrigen?
func _is_edge(x: int, y: int) -> bool:
	var w := map.size + 1
	var i := y * w + x
	var h := [map.heights[i], map.heights[i + 1], map.heights[i + w], map.heights[i + w + 1]]
	return h.count(h[0]) < 3 and h.count(h[1]) < 3


# ================================================================ Frei gestellte Deko
func can_put(type: String, at: Vector2) -> bool:
	return props.size() < MAX_PROPS and _suits(type, at) and _spot_free(at)


## Taugt der Boden an dieser Stelle für das Stück?
func _suits(type: String, at: Vector2) -> bool:
	var t := Vector2i(at.floor())
	if not map.in_bounds(t.x, t.y):
		return false
	var i := map.idx(t.x, t.y)
	if map.occupant[i] != 0 or map.is_rock(t.x, t.y) or map.trees[i] != 0 or map.aqueducts[i] != 0:
		return false
	if map.is_water(t.x, t.y) or map.pools[i] != 0:
		return Defs.building(type).get("on_water", false)
	if Defs.building(type).get("on_water", false):
		return false
	# auf der Fahrbahn stünde alles im Weg; am Straßenrand und auf Plätzen darf man stellen
	return map.roads[i] != CityMap.ROAD and map.roads[i] != CityMap.PATH or _on_kerb(at)


func _spot_free(at: Vector2) -> bool:
	# 0,095 statt 0,10: Orte liegen auf Hundertsteln, so entscheidet nie ein Rundungsfehler
	for p in props:
		if absf(p.x - at.x) < 0.095 and absf(p.y - at.y) < 0.095:
			return false
	return true


## Liegt der Punkt am Rand einer Straße, an dem kein anderer Weg anschließt?
func _on_kerb(at: Vector2) -> bool:
	var t := Vector2i(at.floor())
	var p := at - Vector2(t) - Vector2(0.5, 0.5)
	for d: Vector2i in Walker.DIRS:
		if p.dot(Vector2(d)) > KERB_FROM - 0.005 and not map.has_road(t.x + d.x, t.y + d.y):
			return true
	return false


func put(type: String, at: Vector2, rot: int) -> bool:
	at = at.snappedf(0.01)       # erst runden, sonst rutscht das Stück womöglich ins Nachbarfeld
	if not can_put(type, at) or not _stand(type, at, rot):
		return false
	city.mark_beauty()
	props_changed.emit()
	return true


## Was eine Allee entlang dieser Felder an beide Straßenränder stellt: [{k, at, r}].
## Die Folge hängt am Feld und nicht am Anfang der Strecke, damit sich Alleen lückenlos verlängern lassen.
func avenue_plan(type: String, tiles: Array) -> Array[Dictionary]:
	var row: Array = Defs.building(type).get("row", [])
	var out: Array[Dictionary] = []
	var laid := {}
	for t: Vector2i in tiles:
		if map.has_road(t.x, t.y) or city.can_place_road(t.x, t.y):
			laid[t] = true
	for t: Vector2i in laid:
		if map.is_water(t.x, t.y):
			continue
		var what: String = row[posmod(t.x + t.y, row.size())]
		if what == "":
			continue
		for k in 4:
			var d: Vector2i = Walker.DIRS[k]
			var along: Vector2i = Walker.DIRS[(k + 1) % 4]
			# an Einmündungen und am Kopf der Straße bleibt der Weg frei
			if _way(t + d, laid) or not (_way(t + along, laid) or _way(t - along, laid)):
				continue
			var at := Vector2(t) + Vector2(0.5, 0.5) + Vector2(d) * KERB
			if _spot_free(at):
				out.append({"k": what, "at": at, "r": _facing(-d)})
	return out


func _way(t: Vector2i, laid: Dictionary) -> bool:
	return laid.has(t) or map.has_road(t.x, t.y)


## Drehung, in der ein Standbild in diese Richtung blickt; ungedreht schaut es nach +y
static func _facing(d: Vector2i) -> int:
	return {Vector2i(0, 1): 0, Vector2i(1, 0): 1, Vector2i(0, -1): 2, Vector2i(-1, 0): 3}[d]


## Kosten einer Allee: fehlende Straße und alles, was am Rand steht
func avenue_cost(type: String, tiles: Array) -> int:
	var cost := 0
	for t: Vector2i in tiles:
		if city.can_place_road(t.x, t.y):
			cost += city.road_cost(t.x, t.y)
	for e in avenue_plan(type, tiles):
		cost += int(Defs.building(e.k).cost)
	return cost


## Baut die Allee und meldet, wie viele Stücke entstanden sind
func make_avenue(type: String, tiles: Array) -> int:
	var plan := avenue_plan(type, tiles)
	var built := 0
	for t: Vector2i in tiles:
		built += int(city.place_road(t.x, t.y))
	for e in plan:
		built += int(can_put(e.k, e.at) and _stand(e.k, e.at, e.r))
	if built > 0:
		city.mark_beauty()
		props_changed.emit()
	return built


## Bezahlt und stellt hin, ohne es zu melden
func _stand(type: String, at: Vector2, rot: int) -> bool:
	var cost := int(Defs.building(type).cost)
	var need := City.materials_for(type)
	if not city.can_pay(cost) or not city.missing_materials(need).is_empty():
		return false
	city.spend(cost, "construction")
	city.use_materials(need)
	props.append({"k": type, "x": snappedf(at.x, 0.01), "y": snappedf(at.y, 0.01), "r": posmod(rot, 4)})
	return true


## Räumt den Rand der Nachbarfelder, wo eine neue Straße einmündet
func open_kerbs(x: int, y: int) -> void:
	var c := Vector2(x + 0.5, y + 0.5)
	var gone := props.filter(func(p: Dictionary) -> bool:
		var t := Vector2i(floori(p.x), floori(p.y))
		if absi(t.x - x) + absi(t.y - y) != 1 or map.roads[map.idx(t.x, t.y)] not in [CityMap.ROAD, CityMap.PATH]:
			return false
		var q := (Vector2(p.x, p.y) - c).abs()
		return maxf(q.x, q.y) < 1.0 - KERB_FROM and minf(q.x, q.y) < KERB_FROM)
	if gone.is_empty():
		return
	for p: Dictionary in gone:
		props.erase(p)
	props_changed.emit()


## Räumt von einem Feld, was nach einer Baumaßnahme nicht mehr dort stehen kann: mitten auf der neuen Straße,
## im frischen Becken, unter einem Aquädukt oder Seerosen auf dem Trockenen
func clear_misfits(x: int, y: int) -> void:
	var gone := props_in(Rect2i(x, y, 1, 1)).filter(func(p: Dictionary) -> bool: return not _suits(p.k, Vector2(p.x, p.y)))
	if gone.is_empty():
		return
	for p: Dictionary in gone:
		props.erase(p)
	city.mark_beauty()
	props_changed.emit()


func props_in(r: Rect2i) -> Array[Dictionary]:
	return props.filter(func(p: Dictionary) -> bool: return r.has_point(Vector2i(floori(p.x), floori(p.y))))


## Räumt alles, was in diesem Rechteck frei steht; gibt die Anzahl zurück
func clear_props(r: Rect2i) -> int:
	var gone := props_in(r)
	if gone.is_empty():
		return 0
	for p in gone:
		props.erase(p)
	city.mark_beauty()
	props_changed.emit()
	return gone.size()


## [x, y, Größe, Wert, Reichweite] für die Attraktivität; nahe beieinander Stehendes zählt nur begrenzt
func beauty_sources() -> Array:
	var out := []
	var n := map.size
	for i in n * n:
		var type := ""
		if map.barriers[i] != 0:
			type = BARRIERS[map.barriers[i]]
		elif map.pools[i] != 0:
			type = BASIN
		elif map.roads[i] == CityMap.PLAZA:
			type = paving_name(map.paving[i])
		if type == "":
			continue
		var d: Array = Defs.building(type).desirability
		if int(d[0]) != 0:
			out.append([i % n, i / n, 1, float(d[0]), int(d[1])])
	var per_tile := {}
	for p in props:
		var t := Vector2i(floori(p.x), floori(p.y))
		var d: Array = Defs.building(p.k).desirability
		per_tile[t] = minf(per_tile.get(t, 0.0) + float(d[0]), 5.0)
	for t: Vector2i in per_tile:
		out.append([t.x, t.y, 1, per_tile[t], 2])
	return out


## Für Rückgängig: nimmt Stücke weg und stellt andere hin
func swap_props(gone: Array, back: Array) -> void:
	for p: Dictionary in gone:
		props.erase(p)
	for p: Dictionary in back:
		if can_put(p.k, Vector2(p.x, p.y)):
			props.append(p)
	city.mark_beauty()
	props_changed.emit()


func props_to_array() -> Array:
	return props.map(func(p: Dictionary) -> Array: return [p.k, p.x, p.y, p.r])


func props_from_array(a: Array) -> void:
	props.clear()
	for e: Array in a:
		if not Defs.building(e[0]).is_empty():
			props.append({"k": e[0], "x": float(e[1]), "y": float(e[2]), "r": int(e[3])})
