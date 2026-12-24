extends RefCounted
## Automatischer Statthalter für lange Probepartien (siehe balance_run.gd). Er baut Viertel um Viertel nach den
## normalen Bauregeln, bezahlt alles und reagiert auf das, was den Häusern gerade fehlt.

const GAP := 7                       ## ein Häuserblock mit 6×6 Feldern und eine Straße
const SERVICES := ["water", "religion", "health", "education", "theater", "baths", "library", "arena"]
const SERVICE_TYPES := {"water": "well", "health": "doctor", "education": "school", "theater": "theater", "baths": "baths",
		"library": "library", "arena": "amphitheater"}
## Ware -> Betriebe vom Rohstoff bis zum Endprodukt
const CHAINS := {"bread": ["farm_wheat", "mill", "bakery"], "pottery": ["clay_pit", "pottery"], "oil": ["farm_olives", "oil_press"],
		"furniture": ["lumber_camp", "carpenter"], "clothes": ["sheep_farm", "weaver", "fullery"], "wine": ["farm_vines", "winery"],
		"weapons": ["iron_mine", "lumber_camp", "charcoal_kiln", "smelter", "smithy"]}
const PRODUCER := {"timber": "lumber_camp", "stone": "stone_quarry", "clay": "clay_pit", "marble": "marble_quarry"}
const LUXURY := ["residence", "victory_column", "senate", "basilica", "rotunda", "circus", "triumphal_arch", "colossus", "temple_precinct", "palace"]

var city: City
var trades := true                   ## Handel treiben
var luxury := true                   ## Villen und Prachtbauten bauen
var greedy := false                  ## Steuern so hoch wie möglich
var start := Vector2i.ZERO
var free_blocks: Array[Vector2i] = []
var blocks: Array[Vector2i] = []     ## obere Ecken der angelegten Blöcke
var zone := {}                       ## Feld -> true: für Häuser oder spätere Blöcke freigehalten
var house_spots: Array[Vector2i] = []
var centres: Array[Vector2i] = []
var waits := {"money": 0, "materials": 0, "place": 0}
var short := {}                      ## Baustoff -> fehlte zuletzt so oft
var built := {}                      ## Gebäudetyp -> Zahl der Bauten
var ruins := 0
var _last := {}                      ## Dienst -> Monat des letzten Baus
var _cut_off := {}                    ## Bauplätze, zu denen kein Weg führt
var _hopeless := {}                  ## Typen ohne Bauplatz
var _surveyed := 0
var _by_distance: Array[Vector2i] = []


func _init(c: City) -> void:
	city = c
	_survey()
	city.building_added.connect(func(b: Building) -> void:
		if b.kind == "ruin":
			ruins += 1)
	_open_block()


# ================================================================ Gelände
## Sucht das Raster mit den meisten brauchbaren Blöcken; ist es voll, wird das übrige Land neu vermessen.
func _survey() -> void:
	var m := city.map
	var n := m.size
	var best := -INF
	var again := not blocks.is_empty()
	for oy in GAP:
		for ox in GAP:
			var ok := {}
			for y in range(oy + 1, n - GAP - 1, GAP):
				for x in range(ox + 1, n - GAP - 1, GAP):
					if _block_ok(Vector2i(x, y)):
						ok[Vector2i(x, y)] = true
			var near := Vector2i(-1, -1)
			for b: Vector2i in ok:
				if near.x < 0 or _via_distance(b) < _via_distance(near):
					near = b
			if near.x < 0:
				continue
			var group: Array[Vector2i] = []
			group.assign(ok.keys().filter(func(b: Vector2i) -> bool: return b.distance_to(near) < 75.0))
			var score := group.size() - _via_distance(near)
			if score > best:
				best = score
				start = start if again else near
				free_blocks = group
	free_blocks.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.distance_squared_to(start) < b.distance_squared_to(start))
	for b in free_blocks:
		for i in 36:
			zone[b + Vector2i(i % 6, i / 6)] = true
	if not _by_distance.is_empty():
		return
	for i in n * n:
		_by_distance.append(Vector2i(i % n, i / n))
	_by_distance.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.distance_squared_to(start) < b.distance_squared_to(start))


## Straßen ringsum müssen möglich sein, innen darf ein Drittel der Fläche Hang, Fels oder Wasser sein.
func _block_ok(b: Vector2i) -> bool:
	var m := city.map
	var trees := 0
	var bad := 0
	for y in range(b.y - 1, b.y + 7):
		for x in range(b.x - 1, b.x + 7):
			if not m.in_bounds(x, y):
				return false
			var inside := x >= b.x and y >= b.y and x < b.x + 6 and y < b.y + 6
			var blocked := m.is_water(x, y) or m.is_rock(x, y)
			if inside and (blocked or not m.is_flat(x, y) or m.has_road(x, y) or m.occupant[m.idx(x, y)] != 0):
				bad += 1
			elif not inside and (blocked or m.occupant[m.idx(x, y)] != 0):
				return false
			trees += 1 if m.trees[m.idx(x, y)] != 0 else 0
	return trees < 30 and bad <= 12


func _via_distance(b: Vector2i) -> float:
	return Vector2(b).distance_to(Vector2(city.map.entry)) * 0.15 + _road_near(b)


func _road_near(b: Vector2i) -> float:
	for r in range(1, 40, 3):
		for i in range(-r, r + 1):
			for t: Vector2i in [Vector2i(i, -r), Vector2i(i, r), Vector2i(-r, i), Vector2i(r, i)]:
				if city.map.has_road(b.x + t.x, b.y + t.y):
					return r
	return 60.0


func _road(t: Vector2i) -> void:
	if city.map.trees[city.map.idx(t.x, t.y)] != 0:
		city.demolish(t.x, t.y)
	city.place_road(t.x, t.y)


## Legt den nächsten Block samt Ringstraße an. grand: ein Feld ohne Häuser für große Bauten
func _open_block(grand := false) -> bool:
	if free_blocks.is_empty() and city.month_index() - _surveyed >= 24:
		_surveyed = city.month_index()
		_survey()
	if free_blocks.is_empty() or (not blocks.is_empty() and not _afford(180)):
		return false
	var b: Vector2i = free_blocks.pop_front()
	blocks.append(b)
	for i in 8:
		for t: Vector2i in [Vector2i(i - 1, -1), Vector2i(i - 1, 6), Vector2i(-1, i - 1), Vector2i(6, i - 1)]:
			_road(b + t)
	for i in 36:
		var t := b + Vector2i(i % 6, i / 6)
		zone.erase(t)
		if city.map.trees[city.map.idx(t.x, t.y)] != 0:
			city.demolish(t.x, t.y)
	city._recompute_roads()
	if not city.entry_connected(b - Vector2i.ONE):
		DemoBuilder._connect_to_via(city, b - Vector2i.ONE)
	if grand:
		return true
	# jeder dritte Block gehört Diensten und Villen, sonst sechs Häuser, zwei Dienstplätze und ein Garten
	if blocks.size() % 3 != 0:
		for k: int in [0, 1, 2, 6, 7, 8]:
			var at := b + Vector2i(k % 3, k / 3) * 2
			if not city.can_place("house", at.x, at.y, true).ok:
				continue
			house_spots.append(at)
			for i in 4:
				zone[at + Vector2i(i % 2, i / 2)] = true
		if not city.can_place("rose_garden", b.x + 2, b.y + 2, true).ok:
			return true
		centres.append(b + Vector2i(2, 2))
		for i in 4:
			zone[b + Vector2i(2 + i % 2, 2 + i / 2)] = true
	return true


# ================================================================ Bauen
func monthly_costs() -> int:
	return roundi(city.employed * city.wage / 12.0) + city.monthly_upkeep()


func _afford(cost: int) -> bool:
	var keep := 0 if city.month_index() < 6 else maxi(150, monthly_costs() * 2)
	if city.treasury - cost >= keep:
		return true
	waits.money += 1
	return false


## Kann bezahlt werden? Fehlende Baustoffe werden vorgemerkt.
func _ready_for(type: String) -> bool:
	if not city.is_unlocked(type) or _hopeless.has(type):
		return false
	var lack := city.missing_materials(City.materials_for(type))
	if not lack.is_empty():
		waits.materials += 1
		for g: String in lack:
			short[g] = int(short.get(g, 0)) + 1
		return false
	return _afford(int(Defs.building(type).cost))


func _put(type: String, t: Vector2i) -> Building:
	var b := city.place(type, t.x, t.y)
	if b:
		built[type] = int(built.get(type, 0)) + 1
	return b


## Bauplatz an der Straße möglichst nahe an target
func build_near(type: String, target: Vector2i, reach := 14) -> bool:
	if not _ready_for(type):
		return false
	var s := int(Defs.building(type).size)
	var spot := Vector2i(-1, -1)
	var best := INF
	for y in range(target.y - reach, target.y + reach):
		for x in range(target.x - reach, target.x + reach):
			var d := Vector2(x, y).distance_to(target)
			if d < best and city.map.in_bounds(x, y) and not _reserved(x, y, s) and _at_road(x, y, s) and city.can_place(type, x, y).ok:
				best = d
				spot = Vector2i(x, y)
	if spot.x < 0:
		waits.place += 1
		if s <= 3 and reach < 30:
			return _open_block() and build_near(type, target, 40)
		return false
	return _put(type, spot) != null


func _reserved(x: int, y: int, s: int) -> bool:
	for i in s * s:
		if zone.has(Vector2i(x + i % s, y + i / s)):
			return true
	return false


func _at_road(x: int, y: int, s: int) -> bool:
	for i in s:
		for t: Vector2i in [Vector2i(x + i, y - 1), Vector2i(x + i, y + s), Vector2i(x - 1, y + i), Vector2i(x + s, y + i)]:
			if city.map.has_road(t.x, t.y) and city.entry_connected(t):
				return true
	return false


## Betriebe, die ein bestimmtes Gelände brauchen, mit einem Feldweg als Zufahrt
func build_outside(type: String) -> bool:
	if not _ready_for(type):
		return false
	var s := int(Defs.building(type).size)
	var tries := 0
	for t in _by_distance:
		if t.x < 2 or t.y < 2 or t.x > city.map.size - 6 or t.y > city.map.size - 6 or _cut_off.has(t) or _reserved(t.x, t.y, s) or not city.can_place(type, t.x, t.y).ok:
			continue
		if Defs.building(type).get("requires", "") == "fertile" and city._avg_fertility(t.x, t.y, s) < 130.0 and t.distance_to(start) < 50:
			continue
		tries += 1
		if tries > 6:
			break
		var b := _put(type, t)
		if b.kind == "decoration" or city.has_access(b) and city.entry_connected(b.access):
			return true
		for e: Vector2i in Aqueducts.border(b):
			if city.map.is_free(e.x, e.y) and DemoBuilder._connect_to_via(city, e, true):
				city._recompute_roads()
				if city.has_access(b):
					return true
		city.demolish(t.x, t.y)
		_cut_off[t] = true
	_hopeless[type] = true
	return false


## Großbauten bekommen einen eigenen Block
func build_grand(type: String) -> bool:
	if not _ready_for(type):
		return false
	for i in free_blocks.size():
		var b := free_blocks[i]
		var trees := city.map.trees.duplicate()
		for k in 36:            # Bäume rodet erst der neue Block
			city.map.trees[city.map.idx(b.x + k % 6, b.y + k / 6)] = 0
		var fits: bool = city.can_place(type, b.x, b.y).ok
		city.map.trees = trees
		if fits:
			free_blocks.remove_at(i)
			free_blocks.push_front(b)
			return _open_block(true) and _put(type, b) != null
	return build_outside(type)


func build_houses(count: int) -> bool:
	if house_spots.size() < count and not _open_block():
		return false
	for i in count:
		if house_spots.is_empty():
			break
		if not _afford(int(Defs.building("house").cost)):
			return false
		var t: Vector2i = house_spots.pop_front()
		for k in 4:
			zone.erase(t + Vector2i(k % 2, k / 2))
		_put("house", t)
	return true


# ================================================================ Monatlicher Rundgang
func month() -> void:
	_rebuild()
	for i in 5:
		if not _next_step():
			break
	if trades:
		_trade()
	if greedy:
		_squeeze()
	short = {} if city.month_index() % 6 == 0 else short


func _rebuild() -> void:
	for r: Building in city.buildings_of_kind("ruin"):
		if city.buildings.has(r.id) and city.can_rebuild(r).ok and _afford(int(Defs.building(r.ruin_of).cost)):
			city.rebuild_ruin(r)


func _count(type: String) -> int:
	return city.count_type(type)


func _yearly(type: String) -> float:
	var out := 0.0
	for b: Building in city.buildings.values():
		if b.type == type:
			out += 12.0 * Defs.TICKS_PER_MONTH / float(b.def.cycle) * float(b.def.batch) * b.fertility_factor * 0.9 * (b.efficiency() if b.workers > 0 else 1.0)
	return out


## Jahresbedarf aller Werkstätten an einer Ware
func _demand(good: String) -> float:
	var out := 0.0
	for b: Building in city.buildings.values():
		if b.def.inputs.has(good):
			out += 12.0 * Defs.TICKS_PER_MONTH / float(b.def.cycle) * float(b.def.inputs[good]) * 0.9
	return out


func _recent(key: String, months: int) -> bool:
	return city.month_index() - int(_last.get(key, -99)) < months


func _mark(key: String) -> bool:
	_last[key] = city.month_index()
	return true


## Ein sinnvoller Bauschritt; false, wenn gerade nichts zu tun oder zu bezahlen ist
func _next_step() -> bool:
	var room := 0
	var people := maxi(city.population, 30)
	var lacking := {}                   # was fehlt -> Häuser
	var untaxed := []
	var worn := []
	var fiery := []
	for b: Building in city.buildings.values():
		if b.is_house():
			room += maxi(0, b.capacity() - b.pop) if b.level > 0 else 6
			for what: String in [b.missing, b.problem]:
				if what != "":
					if not lacking.has(what):
						lacking[what] = []
					lacking[what].append(b)
			if b.type == "villa" and b.level == 0 and b.desirability < 20.0:
				lacking.get_or_add("schönere Umgebung", []).append(b)
			if b.pop > 0 and b.tax_timer == 0:
				untaxed.append(b)
		if b.fire_risk > 45.0:
			fiery.append(b)
		if b.damage > 45.0:
			worn.append(b)
	var jobs := 0
	for b: Building in city.buildings.values():
		jobs += b.needs_workers()
	var idle := city.workforce - jobs

	# Grundlagen
	if _count("house") < 8:
		return build_houses(4)
	for type: String in ["well", "prefecture", "engineer"]:
		if _count(type) == 0:
			return build_near(type, start + Vector2i(3, 3))
	var food := _yearly("farm_wheat") + _yearly("farm_vegetables") + _yearly("fishing_wharf") + _yearly("pig_farm") + _yearly("bakery") - minf(_yearly("mill"), _yearly("farm_wheat"))
	if food < (people + room * 0.5) * Defs.FOOD_PER_PERSON_YEAR * 1.3 and not (idle < 0 and _recent("food", 3)):
		var kinds := ["farm_wheat", "farm_vegetables", "fishing_wharf", "pig_farm"]
		kinds.sort_custom(func(a: String, b: String) -> bool: return _count(a) < _count(b))
		for type: String in kinds:
			if build_outside(type):
				return _mark("food")
	if _count("granary") * 1400 < people and build_near("granary", start):
		return true
	if _count("market") * 330 < people and build_near("market", _worst(lacking.get("1 Nahrungssorte", []))):
		return true
	var hungry: Array = lacking.get("1 Nahrungssorte", [])
	if hungry.size() > 5 and _count("market") * 170 < people and not _recent("market", 4) and build_near("market", _worst(hungry)):
		return _mark("market")
	for type: String in ["lumber_camp", "stone_quarry", "clay_pit"]:
		if _count(type) == 0 and build_outside(type):
			return true
	if _count("warehouse") == 0 and build_near("warehouse", start):
		return true
	if fiery.size() > 0 and not _recent("fire", 2) and build_near("prefecture", _at(fiery[0]), 8):
		return _mark("fire")
	if worn.size() > 0 and not _recent("repair", 2) and build_near("engineer", _at(worn[0]), 8):
		return _mark("repair")
	if untaxed.size() > 5 and not _recent("tax", 4) and build_near("forum", _worst(untaxed)):
		return _mark("tax")
	# zu wenig Arbeitskräfte: erst Häuser, dann neue Betriebe
	if idle < 0 and room < 24 and build_houses(4):
		return true
	# Baustoffe
	for g: String in PRODUCER:
		if int(short.get(g, 0)) >= 3 and _count(PRODUCER[g]) < 4 + people / 250 and city.is_unlocked(PRODUCER[g]) and not _recent(g, 5) and build_outside(PRODUCER[g]):
			short.erase(g)
			return _mark(g)
	var stored := 0
	var space := 0
	for b: Building in city.buildings.values():
		if b.kind == "storage" and b.def.storage == "goods":
			stored += b.stock_total()
			space += b.capacity_storage()
	if stored > space * 0.6 and _count("warehouse") < 2 + people / 400 and build_near("warehouse", start):
		return true
	# Dienste, die den Häusern fehlen
	for s: String in SERVICES:
		var houses: Array = lacking.get(Defs.SERVICE_NAMES[s], [])
		if houses.size() < 3 or _recent(s, 3):
			continue
		if build_near(_temple() if s == "religion" else SERVICE_TYPES[s], _worst(houses)):
			return _mark(s)
	if people > 300 and city.temples_of(_neediest_god()) < people / 600.0 and build_near(_temple(), start):
		return true
	# Waren: Verbrauch der Häuser, mit Handel auch für den Export
	for g: String in CHAINS:
		var chain: Array = CHAINS[g]
		var last: String = chain.back()
		var wants: float = city.population * (Defs.FOOD_PER_PERSON_YEAR * 0.35 if g == "bread" else float(Defs.GOOD_CONSUMPTION.get(g, 0.0)))
		if trades and g != "bread":
			wants += minf(people * 0.12, 160.0)
		elif lacking.get(Defs.good_name(g), []).is_empty():
			continue
		if _yearly(last) >= wants or not chain.all(func(t: String) -> bool: return city.is_unlocked(t) and not _hopeless.has(t)):
			continue
		# das erste Glied, das seinen Abnehmer nicht mehr satt bekommt, sonst das letzte
		var step := last
		for type: String in chain.slice(0, -1):
			var good: String = Defs.building(type).produces
			if _yearly(type) < _demand(good) + 80.0 + (100.0 if good in Defs.MATERIALS else 0.0):
				step = type
				break
		if build_outside(step) if Defs.building(step).kind == "farm" else build_near(step, start):
			return true
	if lacking.get("schönere Umgebung", []).size() > 0 and _beautify(lacking["schönere Umgebung"]):
		return true
	# Wachstum
	if room < maxi(16, people * 0.12) and idle < maxi(12, city.workforce * 0.08) and build_houses(4):
		return true
	if luxury:
		if city.is_unlocked("villa") and _count("villa") * 220 < people and build_near("villa", start):
			return true
		for type: String in LUXURY:
			if _count(type) == 0 and city.is_unlocked(type) and not _hopeless.has(type):
				if build_grand(type):
					return true
				break
	# Überschüssige Arbeitskräfte beschäftigen
	if idle > maxi(16, city.workforce * 0.1):
		for type: String in ["marble_quarry", "farm_vegetables", "stone_quarry"]:
			if _count(type) < 6 and build_outside(type):
				return true
	return false


func _at(b: Building) -> Vector2i:
	return Vector2i(b.x, b.y)


## Haus mit den meisten Leidensgenossen in der Nähe
func _worst(houses: Array) -> Vector2i:
	if houses.is_empty():
		return start + Vector2i(3, 3)
	var best: Building = houses[0]
	var most := -1
	for i in mini(houses.size(), 24):
		var h: Building = houses[i * houses.size() / mini(houses.size(), 24)]
		var n := houses.filter(func(o: Building) -> bool: return absi(o.x - h.x) + absi(o.y - h.y) < 12).size()
		if n > most:
			most = n
			best = h
	return _at(best)


func _neediest_god() -> String:
	var best := "ceres"
	for god: String in Defs.gods:
		if city.is_unlocked("temple_" + god) and _count("temple_" + god) < _count("temple_" + best):
			best = god
	return best


func _temple() -> String:
	return "temple_" + _neediest_god()


## Erst Gärten in die Blockmitten, dann Platzpflaster um die unzufriedenen Häuser
func _beautify(houses: Array) -> bool:
	for v: Building in houses:
		if v.type == "villa" and _ready_for("garden") and build_near("garden", _at(v), 3):
			return true
	if city.rank >= 1 and not centres.is_empty() and _ready_for("rose_garden"):
		var c: Vector2i = centres.pop_front()
		for i in 4:
			zone.erase(c + Vector2i(i % 2, i / 2))
		return _put("rose_garden", c) != null
	var h: Building = houses[city.month_index() % houses.size()]
	var paved := 0
	for y in range(h.y - 2, h.y + h.size + 2):
		for x in range(h.x - 2, h.x + h.size + 2):
			if paved < 12 and city.map.has_road(x, y) and city.map.roads[city.map.idx(x, y)] != CityMap.PLAZA and _afford(12) and city.place_plaza(x, y):
				paved += 1
	return paved > 0


func _trade() -> void:
	var t := city.trade
	var saving := {}                    # Vorrat für den nächsten Prachtbau
	for type: String in LUXURY:
		if luxury and _count(type) == 0 and city.is_unlocked(type) and not _hopeless.has(type):
			saving = City.materials_for(type)
			break
	for g: String in Defs.all_goods:
		var home := false
		for b: Building in city.buildings.values():
			if b.def.get("produces", "") == g:
				home = true
				break
		if home:
			# knappe Baustoffe werden nicht verkauft, sondern dazugekauft
			var need := int(saving.get(g, 0)) + 60
			var scarce := g in Defs.MATERIALS and city.material_stock(g) < need
			t.set_mode(g, "import" if scarce else "export")
			t.set_keep(g, need + 60 if g in Defs.MATERIALS else 40)
		elif g in Defs.MATERIALS or (g in Defs.HOUSE_GOODS and city.rank >= 2):
			t.set_mode(g, "import")
			t.set_keep(g, int(saving.get(g, 0)) + 80 if g in Defs.MATERIALS else 40)
	var best := ""
	var best_value := 0.0
	for p: String in t.routes:
		if t.is_open(p):
			continue
		if t.routes[p].kind == "sea" and _count("dock") == 0:
			if city.is_unlocked("dock") and city.population > 600 and not _hopeless.has("dock") and city.missing_materials(City.materials_for("dock")).is_empty():
				build_outside("dock")
			continue
		if t.blocker(p) != "":
			continue
		var worth := 0.0
		for g: String in t.partner(p).buys:
			if t.is_export(g):
				worth += int(t.partner(p).buys[g]) * t.sell_price(g)
		for g: String in t.partner(p).sells:
			if t.mode(g) == "import":
				worth += 150.0
		worth /= t.route_cost(p)
		if worth > best_value:
			best_value = worth
			best = p
	if best_value > 0.25 and _afford(t.route_cost(best)):
		t.open_route(best)


func _squeeze() -> void:
	if city.sentiment > 60.0 and city.tax_rate < 25:
		city.tax_rate += 1
	elif city.sentiment < 50.0 and city.tax_rate > 9:
		city.tax_rate -= 1
