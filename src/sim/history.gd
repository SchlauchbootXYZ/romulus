class_name History
extends RefCounted
## Rückgängig und Wiederherstellen für Bauarbeiten. Jeder Handgriff des Spielers wird zwischen begin()
## und commit() aufgezeichnet: veränderte Kartenschichten, gebaute, abgerissene und versetzte Gebäude, Kosten.
## Beim Zurücknehmen kommen Denare und Baustoffe vollständig zurück.

signal changed

const LIMIT := 60
const LAYERS := ["terrain", "trees", "roads", "paving", "barriers", "pools", "gates", "aqueducts", "heights"]

var city: City
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _open: Dictionary = {}            ## laufende Aufzeichnung


func _init(c: City) -> void:
	city = c
	c.building_added.connect(_on_added)
	c.building_removed.connect(_on_removed)


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


## Bezeichnung des Handgriffs, der als Nächstes zurückgenommen würde
func undo_name() -> String:
	return _undo.back().name if can_undo() else ""


func begin(name: String) -> void:
	_open = {"name": name, "treasury": city.treasury, "reserve": city.reserve.duplicate(), "props": city.decor.props.duplicate(),
			"added": {}, "removed": {}, "moved": {}, "looks": {}, "used": {}, "layers": {}}
	for l: String in LAYERS:
		_open.layers[l] = city.map.get(l).duplicate()


## Schließt die Aufzeichnung ab; false, wenn sich nichts verändert hat.
func commit() -> bool:
	var e := _finish()
	if e.is_empty():
		return false
	_undo.append(e)
	if _undo.size() > LIMIT:
		_undo.pop_front()
	_redo.clear()
	changed.emit()
	return true


func undo() -> String:
	return _step(_undo, _redo)


func redo() -> String:
	return _step(_redo, _undo)


## Merkt sich, wie ein Gebäude stand und aussah, bevor es versetzt, gedreht oder umgestaltet wird.
func note_move(b: Building) -> void:
	if not _open.is_empty() and not _open.moved.has(b.id):
		_open.moved[b.id] = [b.x, b.y, b.rot, b.rot_fixed]


func note_look(b: Building) -> void:
	if not _open.is_empty() and not _open.looks.has(b.id):
		_open.looks[b.id] = b.look()


## Baustoffe, die nicht vom Bauhof, sondern aus einem Lagerhaus kamen
func note_used(good: String, amount: int) -> void:
	if not _open.is_empty():
		_open.used[good] = int(_open.used.get(good, 0)) + amount


func _on_added(b: Building) -> void:
	if _open.is_empty() or _open.moved.has(b.id):
		return
	_open.added[b.id] = b.type


func _on_removed(b: Building) -> void:
	if _open.is_empty() or _open.moved.has(b.id):
		return
	if _open.added.has(b.id):
		_open.added.erase(b.id)
	else:
		_open.removed[b.id] = b.to_dict().duplicate(true)


func _finish() -> Dictionary:
	var o := _open
	_open = {}
	if o.is_empty():
		return {}
	var e := {"name": o.name, "added": o.added, "removed": o.removed, "moved": o.moved, "looks": o.looks, "tiles": {},
			"money": int(o.treasury) - city.treasury, "goods": o.used, "props_gone": [], "props_new": []}
	for g: String in city.reserve:
		var d := int(o.reserve.get(g, 0)) - int(city.reserve[g])
		if d != 0:
			e.goods[g] = int(e.goods.get(g, 0)) + d
	for l: String in LAYERS:
		var now: Variant = city.map.get(l)      # Bytes, bei „gates“ ganze Zahlen
		var old: Variant = o.layers[l]
		if now == old:
			continue
		var diff := []
		for i in now.size():
			if now[i] != old[i] and not (l == "aqueducts" and (now[i] != 0) == (old[i] != 0)):
				diff.append([i, old[i], now[i]])
		if not diff.is_empty():
			e.tiles[l] = diff
	if o.props != city.decor.props:
		var had := {}
		for p: Dictionary in o.props:
			had[_prop_id(p)] = p
		for p: Dictionary in city.decor.props:
			if had.has(_prop_id(p)):
				had.erase(_prop_id(p))
			else:
				e.props_new.append(p)
		e.props_gone = had.values()
	if e.added.is_empty() and e.removed.is_empty() and e.moved.is_empty() and e.looks.is_empty() and e.tiles.is_empty() and e.props_new.is_empty() and e.props_gone.is_empty():
		return {}
	return e


static func _prop_id(p: Dictionary) -> String:
	return "%s|%.2f|%.2f|%d" % [p.k, p.x, p.y, p.r]


func _step(from: Array[Dictionary], to: Array[Dictionary]) -> String:
	if from.is_empty():
		return ""
	var e: Dictionary = from.pop_back()
	begin(e.name)
	_revert(e)
	var back := _finish()
	if not back.is_empty():
		to.append(back)
	changed.emit()
	return e.name


func _revert(e: Dictionary) -> void:
	var map := city.map
	var money := int(e.money)
	var goods: Dictionary = e.goods.duplicate()
	for id in e.added:
		if city.buildings.has(id):
			city.remove_building(city.buildings[id])
			continue
		# inzwischen abgebrannt oder eingestürzt: dafür gibt es nichts zurück
		if money > 0:
			money = maxi(0, money - int(Defs.building(e.added[id]).cost))
		var spent := City.materials_for(e.added[id])
		for g: String in spent:
			if int(goods.get(g, 0)) > 0:
				goods[g] = maxi(0, int(goods[g]) - int(spent[g]))
	var area := Rect2i()
	var relief := false
	for l: String in e.tiles:
		var layer: Variant = map.get(l)
		for d: Array in e.tiles[l]:
			var i: int = d[0]
			# Was inzwischen anders bebaut wurde, bleibt, wie es ist
			var same: bool = layer[i] == d[2] or l == "aqueducts" and layer[i] != 0 and d[2] != 0
			if not same or l != "heights" and l != "terrain" and map.occupant[i] != 0:
				continue
			layer[i] = d[1]
			var w := map.size + 1 if l == "heights" else map.size
			var t := Rect2i(i % w, i / w, 1, 1)
			area = t if area.size.x == 0 else area.merge(t)
		map.set(l, layer)
		relief = relief or l == "heights"
	if area.size.x > 0:
		city.map_restored(area.grow(2).intersection(Rect2i(0, 0, map.size, map.size)), relief)
	for id in e.removed:
		city.restore_building(e.removed[id])
	for id in e.moved:
		var b: Building = city.buildings.get(id)
		if b == null:
			continue
		var m: Array = e.moved[id]
		if b.x == m[0] and b.y == m[1]:
			note_move(b)
			b.rot = m[2]
			city.building_updated.emit(b)
		else:
			city.move_building(b, m[0], m[1], m[2])
		b.rot_fixed = m[3]
	for id in e.looks:
		if city.buildings.has(id):
			city.set_look(city.buildings[id], e.looks[id])
	if not e.props_new.is_empty() or not e.props_gone.is_empty():
		city.decor.swap_props(e.props_new, e.props_gone)
	city.treasury += money
	city.records.this["construction"] = maxi(0, int(city.records.this.get("construction", 0)) - money)
	for g: String in goods:
		city.reserve[g] = maxi(0, int(city.reserve.get(g, 0)) + int(goods[g]))
