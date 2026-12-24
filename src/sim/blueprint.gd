class_name Blueprint
extends RefCounted
## Ein kopierter Ausschnitt der Stadt: Straßen, Pflaster, Mauern, Becken, Gebäude und frei gestellte Deko.
## Lässt sich in Vierteldrehungen wenden und an anderer Stelle nachbauen.

var size := Vector2i.ZERO
var ways: Array = []                  ## [Feld, Belag, Muster]
var lines: Array = []                 ## [Feld, Art, Sperren eines Torbogens]
var buildings: Array = []             ## {t, at, s, rot, look}
var props: Array = []                 ## {k, at: Vector2, r}


## Nimmt auf, was vollständig im Rechteck steht. Einzelstücke wie der Senat lassen sich nicht verdoppeln.
static func take(city: City, r: Rect2i) -> Blueprint:
	var bp := Blueprint.new()
	var m := city.map
	r = r.intersection(Rect2i(0, 0, m.size, m.size))
	bp.size = r.size
	var seen := {}
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var i := m.idx(x, y)
			var at := Vector2i(x, y) - r.position
			if m.roads[i] != 0 and not m.is_water(x, y):
				bp.ways.append([at, m.roads[i], m.paving[i]])
			if m.barriers[i] != 0:
				bp.lines.append([at, Decor.BARRIERS[m.barriers[i]], m.gates[i]])
			elif m.pools[i] != 0:
				bp.lines.append([at, Decor.BASIN, 0])
			var b := city.building_at(x, y)
			if b == null or seen.has(b.id) or b.kind == "ruin" or not r.encloses(b.rect()) or b.def.get("unique", false):
				continue
			seen[b.id] = true
			bp.buildings.append({"t": b.type, "at": Vector2i(b.x, b.y) - r.position, "s": b.size, "rot": b.shown_turn(0), "look": b.look()})
	for p in city.decor.props_in(r):
		bp.props.append({"k": p.k, "at": Vector2(p.x, p.y) - Vector2(r.position), "r": p.r})
	return bp


func is_empty() -> bool:
	return ways.is_empty() and lines.is_empty() and buildings.is_empty() and props.is_empty()


## Um eine Vierteldrehung gewendet: Was nach +y schaute, schaut danach nach +x.
func turned() -> Blueprint:
	var bp := Blueprint.new()
	var w := size.x
	bp.size = Vector2i(size.y, size.x)
	for e: Array in ways:
		bp.ways.append([Vector2i(e[0].y, w - 1 - e[0].x), e[1], e[2]])
	for e: Array in lines:
		bp.lines.append([Vector2i(e[0].y, w - 1 - e[0].x), e[1], e[2]])
	for e: Dictionary in buildings:
		bp.buildings.append({"t": e.t, "at": Vector2i(e.at.y, w - e.at.x - e.s), "s": e.s, "rot": (e.rot + 1) % 4, "look": e.look})
	for e: Dictionary in props:
		bp.props.append({"k": e.k, "at": Vector2(e.at.y, w - e.at.x), "r": (e.r + 1) % 4})
	return bp


func cost() -> int:
	var sum := 0
	for e: Array in ways:
		sum += int(Defs.building(_surface(e)).cost)
	for e: Array in lines:
		sum += int(Defs.building(e[1]).cost)
	for e: Dictionary in buildings:
		sum += int(Defs.building(e.t).cost)
	for e: Dictionary in props:
		sum += int(Defs.building(e.k).cost)
	return sum


func materials() -> Dictionary:
	var need := {}
	var types := lines.map(func(e): return e[1]) + buildings.map(func(e): return e.t) + props.map(func(e): return e.k)
	for t: String in types:
		var m := City.materials_for(t)
		for g: String in m:
			need[g] = int(need.get(g, 0)) + int(m[g])
	return need


static func _surface(e: Array) -> String:
	match e[1]:
		CityMap.PATH:
			return "path"
		CityMap.PLAZA:
			return Decor.PAVINGS[mini(e[2], Decor.PAVINGS.size() - 1)]
	return "road"


## Was an dieser Stelle gebaut würde: [Art, Feld, möglich, Eintrag]
func check(city: City, at: Vector2i) -> Array:
	var out := []
	var planned := {}
	for e: Array in lines:
		planned[at + e[0]] = true
	var paved := {}
	for e: Array in ways:
		var t: Vector2i = at + e[0]
		paved[t] = true
		var ok := city.can_place_plaza(t.x, t.y) if e[1] == CityMap.PLAZA else city.can_place_road(t.x, t.y) or city.map.has_road(t.x, t.y)
		out.append(["way", t, ok, e])
	for e: Array in lines:
		var t: Vector2i = at + e[0]
		# Torbögen brauchen eine Straße; entsteht sie erst mit, zählt nur der Baugrund
		var type: String = "wall_stone" if e[1] == Decor.ARCH and paved.has(t) and not city.map.has_road(t.x, t.y) else e[1]
		out.append(["line", t, city.decor.can_place(type, t.x, t.y, planned), e])
	for e: Dictionary in buildings:
		var t: Vector2i = at + e.at
		out.append(["building", t, city.can_place(e.t, t.x, t.y).ok, e])
	for e: Dictionary in props:
		var p: Vector2 = Vector2(at) + e.at
		out.append(["prop", Vector2i(p.floor()), city.decor.can_put(e.k, p), e])
	return out


## Baut alles, was passt; gibt zurück, wie viele Teile entstanden sind.
func build(city: City, at: Vector2i) -> int:
	var n := 0
	for e: Array in ways:
		var t: Vector2i = at + e[0]
		var done := false
		match e[1]:
			CityMap.ROAD:
				done = city.place_road(t.x, t.y) or city.upgrade_path(t.x, t.y)
			CityMap.PATH:
				done = city.place_path(t.x, t.y)
			CityMap.PLAZA:
				done = city.decor.pave(_surface(e), t.x, t.y)
		n += int(done)
	for e: Dictionary in buildings:
		var t: Vector2i = at + e.at
		var b := city.place(e.t, t.x, t.y, false, e.rot)
		if b:
			city.set_look(b, e.look)
			n += 1
	for e: Array in lines:
		var t: Vector2i = at + e[0]
		if city.decor.place(e[1], t.x, t.y):
			city.decor.set_gate(t.x, t.y, e[2])
			n += 1
	for e: Dictionary in props:
		n += int(city.decor.put(e.k, Vector2(at) + e.at, e.r))
	return n
