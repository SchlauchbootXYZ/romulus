class_name City
extends RefCounted
## Gesamter Simulationszustand einer Stadt und die Spielregeln.

signal building_added(b: Building)
signal building_removed(b: Building)
signal building_updated(b: Building)
signal tiles_changed(rect: Rect2i)
signal heights_changed                  ## Terrassen haben das Gelände verändert
signal message(text: String, kind: String, tile: Vector2i)
signal month_passed
signal rank_changed(rank: int)
signal goal_reached(goal: Dictionary)

const T := CityMap.Terrain
const DEFAULT_WAGE := 6
const RECORD_KEYS := ["taxes", "exports", "gifts", "wages", "construction", "upkeep", "tribute", "imports", "festivals"]

var map_id: String = ""
var name: String = ""                  ## vom Spieler gewählt, sonst der Name der Karte
var goal: int = 0                      ## nächstes Ziel (siehe Goals)
var map: CityMap
var buildings: Dictionary = {}         ## id -> Building
var walkers: Dictionary = {}           ## id -> Walker
var next_id: int = 1
var tick: int = 0
var treasury: int = 0
var reserve: Dictionary = {}           ## Bauhof: Baustoffe, die in keinem Lagerhaus liegen (Startvorrat, Abbruchmaterial)
var tax_rate: int = 9
var wage: int = 6
var sentiment: float = 60.0
var rank: int = 0
var population: int = 0
var plebs: int = 0
var patricians: int = 0
var workforce: int = 0
var employed: int = 0
var labor_priority: Array = []      ## bevorzugte Kategorien in Reihenfolge
var labor_need: Dictionary = {}
var labor_have: Dictionary = {}
var favor: Dictionary = {}             ## Gott -> Gunst 0..100
var effects: Dictionary = {}           ## Effekt -> verbleibende Monate
var festival_cooldown: Dictionary = {}
var records: Dictionary = {}           ## "this"/"last" -> Kategorie -> Betrag
var pop_history: Array = []            ## Bevölkerung je Monat (letzte 48)
var rng := RandomNumberGenerator.new()
var trade: Trade
var walker_ai: WalkerAI
var aqueducts: Aqueducts
var decor: Decor
var history: History
var adapting: int = 0                  ## Monate, in denen Häuser aus alten Spielständen neue Ansprüche noch nicht stellen
var creative := false                  ## bauen ohne Kosten, Baustoffe und Ränge

var road_grid := AStarGrid2D.new()
var water_grid := AStarGrid2D.new()
var road_comp := PackedInt32Array()    ## Zusammenhangskomponente je Straßenfeld (0 = keine Straße)
var _barred: Dictionary = {}           ## Gruppen-Bit -> gesperrte Torbögen (Array[Vector2i]), nur nicht leere
var _gate_comps: Dictionary = {}       ## Gruppen-Bit -> Zusammenhang des Straßennetzes ohne diese Torbögen
var _roads_dirty := true
var _desir_dirty := true
var _labor_dirty := true


# ================================================================ Erzeugen / Laden
static func create(p_map_id: String) -> City:
	var c := City.new()
	c.map_id = p_map_id
	c.name = Defs.maps[p_map_id].city
	c.map = MapGenerator.generate(p_map_id)
	c.treasury = int(Defs.maps[p_map_id].start_money)
	c.reserve = start_reserve(p_map_id)
	c.rng.seed = int(Defs.maps[p_map_id].seed) * 7 + 11
	c._init_common()
	c.trade.init_routes(p_map_id)
	return c


func _init_common() -> void:
	walker_ai = WalkerAI.new(self)
	aqueducts = Aqueducts.new(self)
	decor = Decor.new(self)
	history = History.new(self)
	if trade == null:
		trade = Trade.new(self)
	for god: String in Defs.gods:
		if not favor.has(god):
			favor[god] = 50.0
	for k in ["this", "last"]:
		if not records.has(k):
			records[k] = {}
		for c in RECORD_KEYS:
			if not records[k].has(c):
				records[k][c] = 0
	var n := map.size
	road_grid.region = Rect2i(0, 0, n, n)
	road_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	road_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	road_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	road_grid.update()
	road_grid.fill_solid_region(road_grid.region, true)
	water_grid.region = Rect2i(0, 0, n, n)
	water_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	water_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	water_grid.update()
	for y in n:
		for x in n:
			if map.roads[map.idx(x, y)] != 0:
				road_grid.set_point_solid(Vector2i(x, y), false)
				_apply_path_weight(x, y)
			water_grid.set_point_solid(Vector2i(x, y), not map.is_water(x, y))
	gates_changed()
	_recompute_roads()
	aqueducts.recompute()
	aqueducts.serve()


func month_index() -> int:
	return tick / Defs.TICKS_PER_MONTH


func date_text() -> String:
	return Defs.format_date(month_index())


# ================================================================ Abfragen
func building_at(x: int, y: int) -> Building:
	if not map.in_bounds(x, y):
		return null
	var id := map.occupant[map.idx(x, y)]
	return buildings.get(id) if id != 0 else null


func buildings_of_kind(k: String) -> Array:
	var out := []
	for b: Building in buildings.values():
		if b.kind == k:
			out.append(b)
	return out


## Summe einer stadtweiten Wirkung („perks“ in den Gebäudedaten) aller Bauten, die gerade arbeiten.
func perk(what: String) -> float:
	var total := 0.0
	for b: Building in buildings.values():
		var perks: Dictionary = b.def.get("perks", {})
		if perks.has(what) and b.is_active() and (b.kind == "decoration" or has_access(b)):
			total += float(perks[what])
	return total


func count_type(type: String) -> int:
	var n := 0
	for b: Building in buildings.values():
		if b.type == type:
			n += 1
	return n


func is_unlocked(type: String) -> bool:
	return creative or int(Defs.building(type).get("rank", 0)) <= rank


func comp_of(t: Vector2i) -> int:
	if not map.in_bounds(t.x, t.y):
		return 0
	return road_comp[map.idx(t.x, t.y)]


## who: Walker-Art, für die der Weg offen sein muss; "" beachtet keine Torbögen.
func connected(a: Vector2i, b: Vector2i, who := "") -> bool:
	var ca := comp_of(a)
	if ca == 0 or ca != comp_of(b):
		return false
	var bit := int(Defs.pass_bits.get(who, 0))
	if a == b or not _barred.has(bit):
		return true
	var ends := _sides_of(b, bit)
	return _sides_of(a, bit).any(func(c: int) -> bool: return c in ends)


func road_path(from: Vector2i, to: Vector2i, who := "") -> Array[Vector2i]:
	if from == to:
		return [from]
	if not connected(from, to, who):
		return []
	# Wer im Torbogen steht oder dort hinein will, durchquert ihn nicht
	var shut: Array = _barred.get(int(Defs.pass_bits.get(who, 0)), []).filter(func(t: Vector2i) -> bool: return t != from and t != to)
	for t: Vector2i in shut:
		road_grid.set_point_solid(t, true)
	var path := road_grid.get_id_path(from, to)
	for t: Vector2i in shut:
		road_grid.set_point_solid(t, false)
	return path


func entry_connected(t: Vector2i) -> bool:
	return connected(t, map.entry)


# ---------------------------------------------------------------- Torbögen
## Darf diese Walker-Art das Straßenfeld betreten?
func may_enter(who: String, t: Vector2i) -> bool:
	return _barred.is_empty() or map.gates[map.idx(t.x, t.y)] & int(Defs.pass_bits.get(who, 0)) == 0


func gates_changed() -> void:
	_barred.clear()
	_gate_comps.clear()
	for i in map.gates.size():
		if map.gates[i] == 0:
			continue
		if map.roads[i] == 0 or map.barriers[i] != Decor.BARRIERS.find(Decor.ARCH):
			map.gates[i] = 0      # der Bogen selbst ist verschwunden
			continue
		for k in Defs.PASS_GROUPS.size():
			var bit := 1 << k
			if map.gates[i] & bit:
				if not _barred.has(bit):
					_barred[bit] = []
				_barred[bit].append(Vector2i(i % map.size, i / map.size))


## Teile des Straßennetzes, zu denen ein Feld für diese Gruppe gehört. Ein gesperrter Torbogen grenzt an beide Seiten.
func _sides_of(t: Vector2i, bit: int) -> Array:
	if not _gate_comps.has(bit):
		_gate_comps[bit] = _components(bit)
	var comps: PackedInt32Array = _gate_comps[bit]
	if map.gates[map.idx(t.x, t.y)] & bit == 0:
		return [comps[map.idx(t.x, t.y)]]
	var out := []
	for d: Vector2i in Walker.DIRS:
		var q := t + d
		if map.has_road(q.x, q.y) and comps[map.idx(q.x, q.y)] != 0:
			out.append(comps[map.idx(q.x, q.y)])
	return out


# ================================================================ Bauen
static func start_reserve(p_map_id: String) -> Dictionary:
	var out := {}
	var start: Dictionary = Defs.maps[p_map_id].get("start_materials", {})
	for g: String in Defs.MATERIALS:
		out[g] = int(start.get(g, 0))
	return out


## Verfügbare Menge eines Baustoffs: Bauhof und alle Lagerhäuser
func material_stock(good: String) -> int:
	var n := int(reserve.get(good, 0))
	for b: Building in buildings.values():
		if b.kind == "storage" and b.burning == 0:
			n += int(b.stock.get(good, 0))
	return n


## Baustoffe für count Gebäude eines Typs. Beim Wiederaufbau liefern die Trümmer die Hälfte (share 0,5).
static func materials_for(type: String, count := 1, share := 1.0) -> Dictionary:
	var out := {}
	var need: Dictionary = Defs.building(type).get("materials", {})
	for g: String in need:
		out[g] = ceili(int(need[g]) * count * share)
	return out


## Was von den gewünschten Baustoffen fehlt: Ware -> Menge
func missing_materials(need: Dictionary) -> Dictionary:
	var out := {}
	if creative:
		return out
	for g: String in need:
		var lack := int(need[g]) - material_stock(g)
		if lack > 0:
			out[g] = lack
	return out


static func materials_text(m: Dictionary) -> String:
	return ", ".join(m.keys().map(func(g: String) -> String: return "%d %s" % [int(m[g]), Defs.good_name(g)]))


## Nimmt Baustoffe zuerst vom Bauhof, dann aus den vollsten Lagerhäusern.
func use_materials(need: Dictionary) -> void:
	if creative:
		return
	for g: String in need:
		var left := int(need[g])
		var own := mini(left, int(reserve.get(g, 0)))
		reserve[g] = int(reserve.get(g, 0)) - own
		left -= own
		while left > 0:
			var best: Building = null
			for b: Building in buildings.values():
				if b.kind == "storage" and b.burning == 0 and int(b.stock.get(g, 0)) > 0 and (best == null or int(b.stock[g]) > int(best.stock[g])):
					best = b
			if best == null:
				return
			var part := mini(left, int(best.stock[g]))
			best.stock[g] = int(best.stock[g]) - part
			left -= part
			history.note_used(g, part)
			building_updated.emit(best)


## Prüft, ob ein Gebäude an x,y (obere Ecke) gebaut werden kann.
func can_place(type: String, x: int, y: int, free := false, share := 1.0) -> Dictionary:
	var def := Defs.building(type)
	if def.is_empty():
		return {"ok": false, "reason": "Unbekanntes Gebäude"}
	if not free and not is_unlocked(type):
		return {"ok": false, "reason": "Erst ab Rang %s" % Defs.ranks[int(def.rank)].name}
	if def.get("unique", false) and count_type(type) > 0:
		return {"ok": false, "reason": "Nur einmal erlaubt"}
	if not free and not can_pay(int(def.cost)):
		return {"ok": false, "reason": "Nicht genug Denare"}
	if not free:
		var lack := missing_materials(materials_for(type, 1, share))
		if not lack.is_empty():
			return {"ok": false, "reason": "Es fehlt: " + materials_text(lack)}
	return _check_site(def, x, y)


## Passt das Gelände zum Gebäude?
func _check_site(def: Dictionary, x: int, y: int) -> Dictionary:
	var s := int(def.size)
	var req: String = def.get("requires", "")
	if req == "shore":
		var side := _shore_side(x, y, s)
		if side == "":
			return {"ok": false, "reason": "Muss am Ufer stehen (eine Seite im Wasser)"}
		return {"ok": true, "side": side}
	for ty in range(y, y + s):
		for tx in range(x, x + s):
			if not map.is_free(tx, ty):
				return {"ok": false, "reason": "Platz ist nicht frei"}
			if not map.is_flat(tx, ty) and not def.get("slope", false):
				return {"ok": false, "reason": "Am Hang ist kein ebener Baugrund"}
	match req:
		"fertile":
			var fert := _avg_fertility(x, y, s)
			if fert < 95.0:
				return {"ok": false, "reason": "Boden nicht fruchtbar genug"}
		"trees":
			if not _near(x, y, s, 3, func(tx, ty): return map.trees[map.idx(tx, ty)] > 0):
				return {"ok": false, "reason": "Kein Wald in der Nähe"}
		"water_near":
			if not _near(x, y, s, 3, func(tx, ty): return map.is_water(tx, ty)):
				return {"ok": false, "reason": "Kein Wasser in der Nähe"}
		"spring":
			if not _has_spring(x, y, s):
				return {"ok": false, "reason": "Quellen gibt es nur über dem Tal, an Fels oder am Fuß eines Hangs"}
		"rock":
			if not _near(x, y, s, 1, func(tx, ty): return map.is_rock(tx, ty)):
				return {"ok": false, "reason": "Muss an Felsen stehen"}
		"ore":
			if not _near(x, y, s, 1, func(tx, ty): return map.terrain[map.idx(tx, ty)] == T.ORE):
				return {"ok": false, "reason": "Muss an Erzfelsen stehen"}
		"marble":
			if not _near(x, y, s, 1, func(tx, ty): return map.terrain[map.idx(tx, ty)] == T.MARBLE):
				return {"ok": false, "reason": "Muss an Marmorfelsen stehen"}
	return {"ok": true, "side": ""}


func _avg_fertility(x: int, y: int, s: int) -> float:
	var total := 0.0
	for ty in range(y, y + s):
		for tx in range(x, x + s):
			if map.in_bounds(tx, ty):
				total += map.fertility[map.idx(tx, ty)]
	return total / float(s * s)


func _near(x: int, y: int, s: int, r: int, pred: Callable) -> bool:
	for ty in range(y - r, y + s + r):
		for tx in range(x - r, x + s + r):
			if map.in_bounds(tx, ty) and pred.call(tx, ty):
				return true
	return false


## Quellen treten über dem Talboden aus, wo Fels oder höheres Gelände ansteht.
func _has_spring(x: int, y: int, s: int) -> bool:
	var here := aqueducts.level(Vector2i(x, y))
	return here > 0 and _near(x, y, s, 3, func(tx, ty): return map.is_rock(tx, ty) or aqueducts.level(Vector2i(tx, ty)) > here)


func _shore_side(x: int, y: int, s: int) -> String:
	for side in ["px", "py", "nx", "ny"]:
		var ok := true
		for ty in range(y, y + s):
			for tx in range(x, x + s):
				var on_edge: bool = (side == "px" and tx == x + s - 1) or (side == "nx" and tx == x) \
						or (side == "py" and ty == y + s - 1) or (side == "ny" and ty == y)
				if not map.in_bounds(tx, ty):
					ok = false
				elif on_edge:
					# auch über Wasser kann schon etwas stehen: eine Brücke oder ein Aquädukt
					var i := map.idx(tx, ty)
					if not map.is_water(tx, ty) or map.occupant[i] != 0 or map.roads[i] != 0 or map.aqueducts[i] != 0:
						ok = false
				elif not map.is_free(tx, ty) or not map.is_flat(tx, ty):
					ok = false
			if not ok:
				break
		if ok:
			return side
	return ""


## rot: Ausrichtung 0..3 oder -1 für „zur Straße hin“
func place(type: String, x: int, y: int, free := false, rot := -1, share := 1.0) -> Building:
	var check := can_place(type, x, y, free, share)
	if not check.ok:
		return null
	var b := Building.new()
	b.setup(next_id, type, x, y)
	next_id += 1
	b.side = check.get("side", "")
	b.variant = rng.randi_range(0, 35)
	if b.is_house():
		_vary_from_neighbours(b)
	if rot >= 0:
		b.rot = rot % Building.turns(type)
		b.rot_fixed = true
	if b.def.get("requires", "") == "fertile":
		b.fertility_factor = clampf(_avg_fertility(x, y, b.size) / 170.0, 0.45, 1.25)
	_occupy(b)
	if not free:
		spend(int(b.def.cost), "construction")
		use_materials(materials_for(type, 1, share))
	_update_access(b)
	buildings[b.id] = b
	_desir_dirty = true
	_labor_dirty = true
	building_added.emit(b)
	if b.kind == "waterworks":
		aqueducts.recompute()
	return b


## Nebeneinander stehende Häuser sollen nicht denselben Grundriss haben.
func _vary_from_neighbours(b: Building) -> void:
	var skins: int = Defs.HOUSE_SKINS["pleb" if b.house_type() == "pleb" else "villa"]
	var used := {}
	for ty in range(b.y - 2, b.y + b.size + 2):
		for tx in range(b.x - 2, b.x + b.size + 2):
			var o := building_at(tx, ty) if map.in_bounds(tx, ty) else null
			if o and o.type == b.type:
				used[o.variant % skins] = true
	if used.size() < skins:
		while used.has(b.variant % skins):
			b.variant += 1


func rotate_building(b: Building, step := 1) -> void:
	var n := Building.turns(b.type)
	if n <= 1:
		return
	history.note_move(b)
	b.rot = posmod(b.rot + step, n)
	b.rot_fixed = true
	building_updated.emit(b)


## Wendet ein nicht von Hand gedrehtes Gebäude zur Straße, solange es noch nicht an einer steht.
func _face_road(b: Building) -> void:
	if b.rot_fixed or b.kind == "decoration" or b.type.begins_with("farm_") or _front_has_road(b.x, b.y, b.size, b.rot):
		return
	if b.kind == "waterworks" and aqueducts.flush_joins(b, b.rot) > 0:
		return
	var r := auto_rot(b.type, b.x, b.y)
	if r != b.rot:
		b.rot = r
		if buildings.has(b.id):
			building_updated.emit(b)


## Ausrichtung zur Straße. Wohnhäuser nutzen alle vier Seiten, andere Gebäude nur die beiden,
## bei denen die Vorderseite sichtbar bleibt.
func auto_rot(type: String, x: int, y: int) -> int:
	var def := Defs.building(type)
	if Building.turns(type) < 4 or def.kind == "decoration" or type.begins_with("farm_"):
		return 0
	var even := (x + y) % 2 == 0
	var options := [0, 1] if even else [1, 0]
	if def.kind == "house":
		options += [2, 3] if even else [3, 2]
	for r: int in options:
		if _front_has_road(x, y, int(def.size), r):
			return r
	return 0


func _front_has_road(x: int, y: int, size: int, r: int) -> bool:
	var f: Vector2i = Defs.FRONTS[r]
	for i in size:
		var t := Vector2i(x, y)
		if f.x != 0:
			t += Vector2i(size if f.x > 0 else -1, i)
		else:
			t += Vector2i(i, size if f.y > 0 else -1)
		if map.has_road(t.x, t.y):
			return true
	return false


## Kann das Gebäude nach (x, y) umziehen? Sein bisheriger Platz zählt dabei als frei. Der Umzug kostet nichts.
func can_move(b: Building, x: int, y: int) -> Dictionary:
	if b.kind == "ruin":
		return {"ok": false, "reason": "Trümmer lassen sich nicht versetzen"}
	if b.burning > 0:
		return {"ok": false, "reason": "Das Gebäude brennt"}
	_mark(b, 0)
	var check := _check_site(b.def, x, y)
	_mark(b, b.id)
	return check


## Versetzt ein Gebäude samt Bewohnern, Waren und Belegschaft. rot < 0 behält die Ausrichtung bei
## oder wendet es, wenn es nicht von Hand gedreht wurde, zur neuen Straße.
func move_building(b: Building, x: int, y: int, rot := -1) -> bool:
	var check := can_move(b, x, y)
	if not check.ok or not buildings.has(b.id):
		return false
	var door := b.access
	history.note_move(b)
	_mark(b, 0)
	building_removed.emit(b)
	b.x = x
	b.y = y
	b.side = check.get("side", "")
	if rot >= 0:
		b.rot = rot % Building.turns(b.type)
		b.rot_fixed = true
	if b.def.get("requires", "") == "fertile":
		b.fertility_factor = clampf(_avg_fertility(x, y, b.size) / 170.0, 0.45, 1.25)
	_occupy(b)
	_update_access(b)
	_desir_dirty = true
	_labor_dirty = true
	building_added.emit(b)
	if b.kind == "waterworks":
		aqueducts.recompute()
	walker_ai.reroute(b, door)
	return true


## Aussehen eines Gebäudes: Bauform, Dachfarbe, Putz
func set_look(b: Building, look: Array) -> void:
	history.note_look(b)
	b.apply_look(look)
	building_updated.emit(b)


## Stellt ein abgerissenes Gebäude samt Inhalt wieder hin, wenn der Platz noch frei ist.
func restore_building(d: Dictionary) -> Building:
	var b := Building.from_dict(d)
	if buildings.has(b.id):
		return null
	for ty in range(b.y, b.y + b.size):
		for tx in range(b.x, b.x + b.size):
			var i := map.idx(tx, ty)
			if map.occupant[i] != 0 or map.roads[i] != 0 or map.barriers[i] != 0 or map.pools[i] != 0:
				return null
	b.walker_ids.clear()
	b.incoming = 0
	b.pending_pop = 0
	var rot := b.rot
	_occupy(b)
	_update_access(b)
	b.rot = rot      # steht wieder genau so da wie vorher
	buildings[b.id] = b
	_desir_dirty = true
	_labor_dirty = true
	building_added.emit(b)
	if b.kind == "waterworks":
		aqueducts.recompute()
	return b


## Nach dem Zurücknehmen von Bauarbeiten: Straßennetz, Wasserleitungen und Ansicht nachführen
func map_restored(r: Rect2i, relief: bool) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			road_grid.set_point_solid(Vector2i(x, y), map.roads[map.idx(x, y)] == 0)
			_apply_path_weight(x, y)
	_roads_dirty = true
	_desir_dirty = true
	gates_changed()
	aqueducts.recompute()
	if relief:
		heights_changed.emit()
	tiles_changed.emit(r)
	decor.changed.emit(r)


func _mark(b: Building, id: int) -> void:
	for ty in range(b.y, b.y + b.size):
		for tx in range(b.x, b.x + b.size):
			map.occupant[map.idx(tx, ty)] = id


func _occupy(b: Building) -> void:
	decor.clear_props(b.rect())
	for ty in range(b.y, b.y + b.size):
		for tx in range(b.x, b.x + b.size):
			var i := map.idx(tx, ty)
			map.occupant[i] = b.id
			map.trees[i] = 0


func remove_building(b: Building, make_ruin := false) -> void:
	if not buildings.has(b.id):
		return
	if b.is_house() and b.pop > 0:
		walker_ai.spawn_emigrants(b, b.pop)
	for ty in range(b.y, b.y + b.size):
		for tx in range(b.x, b.x + b.size):
			map.occupant[map.idx(tx, ty)] = 0
	buildings.erase(b.id)
	_desir_dirty = true
	_labor_dirty = true
	building_removed.emit(b)
	if b.kind == "waterworks":
		aqueducts.recompute()
	if make_ruin:
		var site := {"type": b.type, "x": b.x, "y": b.y, "size": b.size, "rot": b.rot, "rot_fixed": b.rot_fixed,
				"variant": b.variant, "look": b.look(), "side": b.side, "accept": b.accept.duplicate()}
		for ty in range(b.y, b.y + b.size):
			for tx in range(b.x, b.x + b.size):
				if map.is_water(tx, ty):
					continue
				var r := Building.new()
				r.setup(next_id, "ruin", tx, ty)
				r.ruin_of = b.type
				r.site = site.duplicate(true)
				next_id += 1
				map.occupant[map.idx(tx, ty)] = r.id
				buildings[r.id] = r
				building_added.emit(r)


## Grundstück, zu dem eine Ruine gehört. Ältere Spielstände kennen es nicht, dort wird es aus den
## umliegenden Trümmern erschlossen.
func ruin_site(r: Building) -> Dictionary:
	if r.kind != "ruin" or not Defs.buildings.has(r.ruin_of):
		return {}
	if not r.site.is_empty():
		return r.site
	var s := int(Defs.building(r.ruin_of).size)
	for oy in range(r.y - s + 1, r.y + 1):
		for ox in range(r.x - s + 1, r.x + 1):
			var whole := true
			for ty in range(oy, oy + s):
				for tx in range(ox, ox + s):
					var o := building_at(tx, ty) if map.in_bounds(tx, ty) else null
					if o == null or o.kind != "ruin" or o.ruin_of != r.ruin_of or not o.site.is_empty():
						whole = false
			if whole:
				return {"type": r.ruin_of, "x": ox, "y": oy, "size": s}
	return {}


## Alle Trümmerfelder, die zum selben Gebäude gehören wie r
func ruin_parts(r: Building) -> Array:
	var site := ruin_site(r)
	if site.is_empty():
		return [r]
	var out := []
	for ty in range(int(site.y), int(site.y) + int(site.size)):
		for tx in range(int(site.x), int(site.x) + int(site.size)):
			var o := building_at(tx, ty) if map.in_bounds(tx, ty) else null
			if o and o.kind == "ruin" and (o == r or _same_site(ruin_site(o), site)):
				out.append(o)
	return out


func _same_site(a: Dictionary, b: Dictionary) -> bool:
	return not a.is_empty() and a.type == b.type and int(a.x) == int(b.x) and int(a.y) == int(b.y)


## Lässt sich das eingestürzte Gebäude an alter Stelle wieder aufbauen? Es gelten die normalen Bauregeln.
func can_rebuild(r: Building) -> Dictionary:
	var site := ruin_site(r)
	if site.is_empty():
		return {"ok": false, "reason": "Von dem Gebäude ist nichts mehr zu erkennen"}
	var parts := ruin_parts(r)
	for p: Building in parts:
		map.occupant[map.idx(p.x, p.y)] = 0
	var check := can_place(site.type, int(site.x), int(site.y), false, Defs.SALVAGE)
	for p: Building in parts:
		map.occupant[map.idx(p.x, p.y)] = p.id
	return check


## Räumt die Trümmer und stellt das Gebäude so wieder her, wie es vorher stand.
func rebuild_ruin(r: Building) -> Building:
	if not can_rebuild(r).ok:
		return null
	var site := ruin_site(r)
	clear_ruin(r)
	var b := place(site.type, int(site.x), int(site.y), false, -1, Defs.SALVAGE)
	if b and site.has("rot"):
		b.rot = int(site.rot)
		b.rot_fixed = bool(site.rot_fixed)
		b.variant = int(site.variant)
		if site.has("look"):
			b.apply_look(site.look)
		b.side = site.side
		if not (site.accept as Dictionary).is_empty():
			b.accept = site.accept
		building_updated.emit(b)
	return b


func clear_ruin(r: Building) -> void:
	for p: Building in ruin_parts(r):
		remove_building(p)


## Straße bauen. Auf Wasser entsteht eine Brücke.
func can_place_road(x: int, y: int) -> bool:
	if not map.in_bounds(x, y):
		return false
	var i := map.idx(x, y)
	if map.roads[i] != 0 or map.occupant[i] != 0 or map.trees[i] != 0:
		return false
	if map.is_rock(x, y):
		return false
	if not decor.road_fits(x, y):
		return false
	return map.aqueducts[i] == 0 or aqueducts.road_fits(x, y)


## Wege auf Wasser sind immer Brücken und kosten gleich viel.
func road_cost(x: int, y: int, type: String = "road") -> int:
	return 40 if map.is_water(x, y) else int(Defs.building(type).cost)


func place_road(x: int, y: int) -> bool:
	return can_place_road(x, y) and _pave(x, y, CityMap.ROAD, road_cost(x, y))


func place_path(x: int, y: int) -> bool:
	if not can_place_road(x, y):
		return false
	return _pave(x, y, CityMap.ROAD if map.is_water(x, y) else CityMap.PATH, road_cost(x, y, "path"))


## Feldweg zur Straße ausbauen
func can_upgrade_path(x: int, y: int) -> bool:
	return map.in_bounds(x, y) and map.roads[map.idx(x, y)] == CityMap.PATH


func upgrade_path(x: int, y: int) -> bool:
	return can_upgrade_path(x, y) and _pave(x, y, CityMap.ROAD, road_cost(x, y))


## Plätze entstehen auf freiem Land oder ersetzen Straßen und Feldwege, aber keine Brücken.
func can_place_plaza(x: int, y: int) -> bool:
	if not map.in_bounds(x, y) or map.is_water(x, y):
		return false
	var r := map.roads[map.idx(x, y)]
	return r == CityMap.ROAD or r == CityMap.PATH or can_place_road(x, y)


func place_plaza(x: int, y: int) -> bool:
	return can_place_plaza(x, y) and decor.pave("plaza", x, y)


## Belag eines Platzes; das Muster steht schon in map.paving
func pave_plaza(x: int, y: int, cost: int) -> bool:
	if not _pave(x, y, CityMap.PLAZA, cost):
		return false
	_desir_dirty = true
	return true


## Attraktivität neu berechnen, sobald die Simulation weiterläuft
func mark_beauty() -> void:
	_desir_dirty = true


func _pave(x: int, y: int, surface: int, cost: int) -> bool:
	if not can_pay(cost):
		return false
	spend(cost, "construction")
	var i := map.idx(x, y)
	var is_new := map.roads[i] == 0
	map.roads[i] = surface
	_apply_path_weight(x, y)
	if is_new:
		road_grid.set_point_solid(Vector2i(x, y), false)
		_roads_dirty = true
		decor.open_kerbs(x, y)
		for d: Vector2i in [Vector2i.ZERO] + Walker.DIRS:
			decor.clear_misfits(x + d.x, y + d.y)
	tiles_changed.emit(Rect2i(x - 1, y - 1, 3, 3))
	return true


## Wegsuche meidet langsame Feldwege, wenn eine Straße schneller ans Ziel führt.
func _apply_path_weight(x: int, y: int) -> void:
	var slow := map.roads[map.idx(x, y)] == CityMap.PATH
	road_grid.set_point_weight_scale(Vector2i(x, y), 1.0 / Defs.PATH_PACE if slow else 1.0)


## Räumt ein Feld: Gebäude, Ruine, Straße oder Bäume. Gibt die Kosten zurück (-1 = nichts zu tun).
func demolish(x: int, y: int) -> int:
	if not map.in_bounds(x, y):
		return -1
	var i := map.idx(x, y)
	var b := building_at(x, y)
	if b:
		# die Hälfte des Materials lässt sich wieder verwenden, solange das Gebäude nicht brennt
		if b.kind != "ruin" and b.burning == 0 and not creative:
			var back := materials_for(b.type)
			for g: String in back:
				reserve[g] = int(reserve.get(g, 0)) + int(int(back[g]) * Defs.SALVAGE)
		remove_building(b)
		return 0
	if decor.clear_props(Rect2i(x, y, 1, 1)) > 0:
		return 0
	if map.barriers[i] != 0 or map.pools[i] != 0:
		decor.remove(x, y)
		return 0
	if map.aqueducts[i] != 0:
		aqueducts.remove(x, y)
		return 0
	if map.roads[i] != 0:
		if Vector2i(x, y) == map.entry or Vector2i(x, y) == map.exit:
			message.emit("Die Via am Kartenrand kann nicht abgerissen werden.", "warn", Vector2i(x, y))
			return -1
		map.roads[i] = 0
		map.paving[i] = 0
		road_grid.set_point_solid(Vector2i(x, y), true)
		_roads_dirty = true
		_desir_dirty = true
		tiles_changed.emit(Rect2i(x - 1, y - 1, 3, 3))
		return 0
	if map.trees[i] != 0:
		var cost := 6
		if not can_pay(cost):
			return -1
		spend(cost, "construction")
		map.trees[i] = 0
		if map.terrain[i] == T.FOREST:
			map.terrain[i] = T.GRASS if map_id != "africa" else T.DRY
		tiles_changed.emit(Rect2i(x, y, 1, 1))
		return cost
	return -1


func can_pay(cost: int) -> bool:
	return creative or treasury >= cost


## Im Kreativmodus ruht die Stadtkasse: nichts kostet, nichts wird eingenommen.
func spend(amount: int, category: String) -> void:
	if creative:
		return
	treasury -= amount
	records.this[category] = int(records.this.get(category, 0)) + amount


func earn(amount: int, category: String) -> void:
	if creative:
		return
	treasury += amount
	records.this[category] = int(records.this.get(category, 0)) + amount


# ================================================================ Straßennetz
func _recompute_roads() -> void:
	_roads_dirty = false
	road_comp = _components()
	_gate_comps.clear()
	for b: Building in buildings.values():
		_update_access(b)
	_labor_dirty = true


## Zusammenhängende Teile des Straßennetzes; bit: Gruppe, für die gesperrte Torbögen als Lücke zählen
func _components(bit := 0) -> PackedInt32Array:
	var n := map.size
	var out := PackedInt32Array()
	out.resize(n * n)
	var comp := 0
	for start in n * n:
		if map.roads[start] == 0 or out[start] != 0 or map.gates[start] & bit:
			continue
		comp += 1
		var stack: Array[int] = [start]
		out[start] = comp
		while not stack.is_empty():
			var c: int = stack.pop_back()
			var cx := c % n
			var cy := c / n
			for o: Vector2i in Walker.DIRS:
				var nx := cx + o.x
				var ny := cy + o.y
				if nx < 0 or ny < 0 or nx >= n or ny >= n:
					continue
				var ni := ny * n + nx
				if map.roads[ni] != 0 and out[ni] == 0 and not map.gates[ni] & bit:
					out[ni] = comp
					stack.append(ni)
	return out


func _update_access(b: Building) -> void:
	b.access = Vector2i(-1, -1)
	if b.kind == "waterworks":
		_face_road(b)
		return
	if b.kind in ["decoration", "ruin"]:
		return
	var reach := 2 if b.is_house() else 1
	var best := Vector2i(-1, -1)
	var best_score := 1 << 30
	for r in range(1, reach + 1):
		for ty in range(b.y - r, b.y + b.size + r):
			for tx in range(b.x - r, b.x + b.size + r):
				if b.contains(tx, ty) or not map.has_road(tx, ty):
					continue
				# nur Felder entlang der Kanten (keine Ecken über Reichweite 1)
				var dx := maxi(maxi(b.x - tx, tx - (b.x + b.size - 1)), 0)
				var dy := maxi(maxi(b.y - ty, ty - (b.y + b.size - 1)), 0)
				if dx + dy > r:
					continue
				# Felder mit Anschluss zum Eingang bevorzugen
				var score := (dx + dy) * 10 + (0 if entry_connected(Vector2i(tx, ty)) else 5)
				if score < best_score:
					best_score = score
					best = Vector2i(tx, ty)
		if best.x >= 0:
			break
	b.access = best
	_face_road(b)


func has_access(b: Building) -> bool:
	return b.access.x >= 0


# ================================================================ Simulation
func step() -> void:
	tick += 1
	if _roads_dirty:
		_recompute_roads()
	walker_ai.update_all()
	if tick % 10 == 0:
		_update_buildings()
	if tick % 30 == 0:
		aqueducts.serve()
		_update_houses()
		_update_risks()
	if tick % 60 == 0:
		if _labor_dirty or tick % 240 == 0:
			_update_labor()
		_update_immigration()
		trade.update()
		Goals.update(self)
	if _desir_dirty and tick % 20 == 0:
		_update_desirability()
	if tick % Defs.TICKS_PER_MONTH == 0:
		_end_of_month()


func _update_buildings() -> void:
	for b: Building in buildings.values():
		if b.burning > 0:
			continue
		match b.kind:
			"service":
				walker_ai.service_building(b)
			"market":
				walker_ai.market_building(b)
			"farm":
				_produce(b)
			"workshop":
				_produce(b)
			"storage", "dock":
				pass


func _production_bonus(b: Building) -> float:
	var f := 1.0
	if b.kind == "farm" and b.def.get("requires", "") == "fertile":
		f *= b.fertility_factor
		if effects.get("ceres_blessing", 0) > 0:
			f *= 1.5
		if effects.get("ceres_wrath", 0) > 0:
			f *= 0.5
	if b.type == "fishing_wharf" and effects.get("neptune_blessing", 0) > 0:
		f *= 1.5
	if b.kind == "workshop" and effects.get("vulcan_blessing", 0) > 0:
		f *= 1.5
	return f


func _produce(b: Building) -> void:
	if not has_access(b) or b.workers <= 0:
		return
	var good: String = b.def.produces
	var out := int(b.stock.get(good, 0))
	if out >= Defs.CART_LOAD * 2:
		walker_ai.dispatch_cart(b)
		return
	if b.kind == "workshop":
		if b.lacking_input() != "":
			walker_ai.request_input(b)
			if b.progress <= 0.0:
				return
	var before := b.farm_stage()
	b.progress += 10.0 * 100.0 / float(b.def.cycle) * b.efficiency() * _production_bonus(b)
	if b.progress >= 100.0:
		b.progress = 0.0
		if b.kind == "workshop":
			for input: String in b.def.inputs:
				b.stock[input] = maxi(0, int(b.stock.get(input, 0)) - int(b.def.inputs[input]))
		b.stock[good] = int(b.stock.get(good, 0)) + int(b.def.batch)
		walker_ai.dispatch_cart(b)
	if b.type.begins_with("farm_") and b.farm_stage() != before:
		building_updated.emit(b)
	elif b.progress == 0.0:
		building_updated.emit(b)


# ---------------------------------------------------------------- Häuser
func _update_houses() -> void:
	var dt := 30
	var year_ticks := float(Defs.TICKS_PER_MONTH * 12)
	for b: Building in buildings.values():
		if not b.is_house():
			continue
		# Dienste laufen aus
		for s in b.services.keys():
			b.services[s] = int(b.services[s]) - dt
			if b.services[s] <= 0:
				b.services.erase(s)
		b.tax_timer = maxi(0, b.tax_timer - dt)
		if b.level == 0:
			b.missing = "Kein Straßenanschluss" if not has_access(b) else "Ein Torbogen sperrt die Einwanderer aus" if _shut_out(b) else "Wartet auf Einwanderer"
			continue
		# Verbrauch
		if b.pop > 0:
			var need := b.pop * Defs.FOOD_PER_PERSON_YEAR * dt / year_ticks
			var types := []
			for f in b.food:
				if b.food[f] > 0.0:
					types.append(f)
			for f in types:
				b.food[f] = maxf(0.0, b.food[f] - need / types.size())
			for g in b.goods.keys():
				b.goods[g] = maxf(0.0, b.goods[g] - b.pop * Defs.GOOD_CONSUMPTION.get(g, 0.1) * dt / year_ticks)
		_evolve(b, dt)


func house_meets(b: Building, lvl: int) -> String:
	## Gibt "" zurück, wenn das Haus die Anforderungen der Stufe erfüllt, sonst was fehlt.
	var levels := b.levels()
	if lvl >= levels.size():
		return "Höchste Stufe erreicht"
	var info: Dictionary = levels[lvl]
	if not has_access(b):
		return "Straßenanschluss"
	var needs: Dictionary = info.needs
	for k: String in needs:
		if adapting > 0 and lvl <= b.level and k in Defs.LATER_NEEDS:
			continue
		if k == "food":
			if b.food_types() < int(needs[k]):
				return "%d Nahrungssorte%s" % [int(needs[k]), "n" if int(needs[k]) > 1 else ""]
		elif k in Defs.food_goods or k in Defs.HOUSE_GOODS:
			if not b.has_ware(k):
				return Defs.good_name(k)
		elif not b.services.has(k):
			return Defs.SERVICE_NAMES.get(k, k)
	if b.desirability < float(info.desirability):
		return "schönere Umgebung"
	return ""


func _evolve(b: Building, dt: int) -> void:
	var levels := b.levels()
	var cur := house_meets(b, b.level)
	b.problem = cur
	if cur != "" and b.level > 1:
		b.devolve_timer += dt
		if b.devolve_timer >= Defs.TICKS_PER_MONTH / 2:
			b.devolve_timer = 0
			_set_level(b, b.level - 1)
			message.emit("Ein Haus verfällt zu „%s“ – es fehlt: %s." % [b.name(), cur], "house_down", Vector2i(b.x, b.y))
		return
	b.devolve_timer = 0
	if b.level + 1 < levels.size():
		var nxt := house_meets(b, b.level + 1)
		b.missing = nxt
		if nxt == "":
			b.evolve_timer += dt
			if b.evolve_timer >= 60:
				b.evolve_timer = 0
				_set_level(b, b.level + 1)
		else:
			b.evolve_timer = 0
	else:
		b.missing = ""


func _set_level(b: Building, lvl: int) -> void:
	var old := b.level
	b.level = lvl
	var cap := b.capacity()
	if b.pop > cap:
		walker_ai.spawn_emigrants(b, b.pop - cap)
		b.pop = cap
	if old != lvl:
		_desir_dirty = true
		_labor_dirty = true
		building_updated.emit(b)


func house_desirability_value(b: Building) -> Array:
	# Häuser wirken auf ihre Umgebung je nach Stufe
	if b.house_type() == "patrician":
		return [3 + b.level, 3]
	return [[-2, -2, -2, -1, 0, 1, 1, 2][b.level], 2]


func _update_desirability() -> void:
	_desir_dirty = false
	var n := map.size
	# örtliche Kopie: Zugriffe über map kosten in den inneren Schleifen ein Vielfaches
	var field := map.desirability
	field.fill(0.0)
	var sources := []
	for b: Building in buildings.values():
		var d: Array = house_desirability_value(b) if b.is_house() else b.def.get("desirability", [0, 0])
		if int(d[0]) != 0 and int(d[1]) > 0:
			sources.append([b.x, b.y, b.size, float(d[0]), int(d[1])])
	sources.append_array(decor.beauty_sources())      # Plätze, Mauern, Becken, Kleinigkeiten
	for s in sources:
		var sx: int = s[0]
		var sy: int = s[1]
		var sz: int = s[2]
		var val: float = s[3]
		var r: int = s[4]
		var x1 := sx + sz - 1
		var y1 := sy + sz - 1
		var worth := PackedFloat64Array()      # Wirkung nach Abstand; auf dem Grundstück selbst keine
		worth.resize(r + 1)
		for d in range(1, r + 1):
			worth[d] = val * float(r - d + 1) / float(r)
		for ty in range(maxi(0, sy - r), mini(n, sy + sz + r)):
			var dy := maxi(maxi(sy - ty, ty - y1), 0)
			for tx in range(maxi(0, sx - r), mini(n, sx + sz + r)):
				field[ty * n + tx] += worth[maxi(maxi(sx - tx, tx - x1), dy)]
	# Wasser in der Nähe ist schön
	for i in n * n:
		var wd := map.water_dist[i]
		if wd > 0 and wd <= 3:
			field[i] += float(4 - wd)
	map.desirability = field
	for b: Building in buildings.values():
		if b.is_house():
			var total := 0.0
			for ty in range(b.y, b.y + b.size):
				for tx in range(b.x, b.x + b.size):
					total += map.desirability[ty * n + tx]
			b.desirability = total / float(b.size * b.size)


# ---------------------------------------------------------------- Arbeit
func _update_labor() -> void:
	## Arbeitskräfte verteilen: zuerst die priorisierten Kategorien in Reihenfolge, der Rest
	## anteilig auf alle übrigen Gebäude.
	_labor_dirty = false
	workforce = 0
	for b: Building in buildings.values():
		if b.is_house() and b.house_type() == "pleb":
			workforce += int(b.pop * Defs.WORKER_RATIO)
	labor_need = {}
	labor_have = {}
	var by_cat := {}
	for c in Defs.LABOR_CATEGORIES:
		labor_need[c] = 0
		labor_have[c] = 0
		by_cat[c] = []
	for b: Building in buildings.values():
		var need := b.needs_workers()
		if need <= 0:
			continue
		b.workers = 0
		if not has_access(b) or b.burning > 0:
			continue
		var cat: String = b.def.get("labor", "services")
		labor_need[cat] += need
		by_cat[cat].append(b)
	var left := workforce
	for cat in labor_priority:
		for b: Building in by_cat[cat]:
			var give := mini(left, b.needs_workers())
			b.workers = give
			left -= give
			labor_have[cat] += give
	var rest := []
	var rest_need := 0
	for cat in Defs.LABOR_CATEGORIES:
		if cat in labor_priority:
			continue
		for b: Building in by_cat[cat]:
			rest.append(b)
			rest_need += b.needs_workers()
	if rest_need > 0 and left > 0:
		var ratio := minf(1.0, float(left) / float(rest_need))
		var given := 0
		for b: Building in rest:
			b.workers = int(floor(b.needs_workers() * ratio))
			given += b.workers
		# Restliche Arbeiter einzeln verteilen, kleine Betriebe zuerst (damit Brunnen laufen)
		rest.sort_custom(func(a, c): return a.needs_workers() < c.needs_workers())
		var spare := mini(left, rest_need) - given
		var i := 0
		while spare > 0 and i < rest.size() * 2:
			var b: Building = rest[i % rest.size()]
			if b.workers < b.needs_workers():
				b.workers += 1
				spare -= 1
			i += 1
		for b: Building in rest:
			labor_have[b.def.get("labor", "services")] += b.workers
			left -= b.workers
	employed = workforce - left


# ---------------------------------------------------------------- Einwanderung
func _count_population() -> void:
	population = 0
	plebs = 0
	patricians = 0
	for b: Building in buildings.values():
		if b.is_house():
			population += b.pop
			if b.house_type() == "pleb":
				plebs += b.pop
			else:
				patricians += b.pop


## Führt zwar eine Straße zur Via, aber nur durch einen für Einwanderer gesperrten Torbogen?
func _shut_out(b: Building) -> bool:
	return entry_connected(b.access) and not connected(map.entry, b.access, "immigrant")


func _immigration_room(b: Building) -> int:
	if not b.is_house() or not has_access(b) or b.burning > 0 or not connected(map.entry, b.access, "immigrant"):
		return 0
	if b.level == 0 and b.house_type() == "patrician" and house_meets(b, 1) != "":
		return 0
	var cap := b.capacity() if b.level > 0 else int(b.levels()[1].pop)
	return cap - b.pop - b.pending_pop


func _update_immigration() -> void:
	_count_population()
	if sentiment >= 35.0:
		var candidates := []
		for b: Building in buildings.values():
			if _immigration_room(b) > 0:
				candidates.append(b)
		var active := 0
		for w: Walker in walkers.values():
			if w.role == "immigrant":
				active += 1
		var groups := 1 + int((sentiment - 35.0) / 15.0)
		for i in groups:
			if candidates.is_empty() or active >= 40:
				break
			var b: Building = candidates[rng.randi_range(0, candidates.size() - 1)]
			var n := mini(_immigration_room(b), 8)
			if n > 0:
				walker_ai.spawn_immigrant(b, n)
				active += 1
			candidates.erase(b)
	elif sentiment < 25.0 or unemployment_percent() > 35.0 and workforce > 20:
		# Abwanderung
		var houses := []
		for b: Building in buildings.values():
			if b.is_house() and b.pop > 0:
				houses.append(b)
		if not houses.is_empty() and rng.randf() < 0.5:
			var b: Building = houses[rng.randi_range(0, houses.size() - 1)]
			var n := mini(b.pop, rng.randi_range(2, 6))
			b.pop -= n
			walker_ai.spawn_emigrants(b, n)


func immigrant_arrived(b: Building, n: int) -> void:
	b.pending_pop = maxi(0, b.pending_pop - n)
	if b.level == 0:
		_set_level(b, 1)
	b.pop = mini(b.capacity(), b.pop + n)
	_labor_dirty = true


# ---------------------------------------------------------------- Risiken
func _update_risks() -> void:
	var month_frac := 30.0 / float(Defs.TICKS_PER_MONTH)
	var to_burn := []
	var to_collapse := []
	var care := 1.0 - minf(perk("fire"), 0.5)   # Vestas Priesterinnen mahnen zur Vorsicht
	for b: Building in buildings.values():
		if b.kind == "ruin":
			continue
		if b.burning > 0:
			b.burning -= 30
			# Funkenflug
			for nb in _neighbors(b, 1):
				if nb.burning == 0 and nb.kind != "ruin":
					nb.fire_risk += 6.0
			if b.burning <= 0:
				to_collapse.append(b)
			continue
		var fire: float = b.def.get("fire", 0)
		var dmg: float = b.def.get("damage", 0)
		if b.is_house():
			var info: Dictionary = b.levels()[b.level]
			fire = info.fire
			dmg = info.damage
		if aqueducts.supplied.has(b.id):
			fire *= Aqueducts.FIRE_FACTOR
		b.fire_risk += fire * care * month_frac * rng.randf_range(0.5, 1.5)
		b.damage += dmg * month_frac * rng.randf_range(0.5, 1.5)
		if b.fire_risk >= 100.0:
			to_burn.append(b)
		elif b.damage >= 100.0:
			to_collapse.append(b)
	for b: Building in to_burn:
		start_fire(b)
	for b: Building in to_collapse:
		if buildings.has(b.id):
			if b.burning <= 0 and b.damage >= 100.0:
				message.emit("%s ist eingestürzt!" % b.name(), "collapse", Vector2i(b.x, b.y))
			remove_building(b, true)


func start_fire(b: Building) -> void:
	if b.burning > 0 or b.kind == "ruin":
		return
	b.burning = 480
	b.fire_risk = 0.0
	message.emit("Feuer! %s brennt." % b.name(), "fire", Vector2i(b.x, b.y))
	_labor_dirty = true
	building_updated.emit(b)
	walker_ai.alert_prefects(b)


func extinguish(b: Building) -> void:
	if b.burning <= 0:
		return
	b.burning = 0
	remove_building(b, true)


func _neighbors(b: Building, r: int) -> Array:
	var out := []
	var seen := {}
	for ty in range(b.y - r, b.y + b.size + r):
		for tx in range(b.x - r, b.x + b.size + r):
			var o := building_at(tx, ty)
			if o and o != b and not seen.has(o.id):
				seen[o.id] = true
				out.append(o)
	return out


## Wirkung eines vorbeigehenden Walkers auf Gebäude im Umkreis
func apply_service(service: String, t: Vector2i, w: Walker) -> void:
	var r := Defs.SERVICE_RADIUS
	var seen := {}
	for ty in range(t.y - r, t.y + r + 1):
		for tx in range(t.x - r, t.x + r + 1):
			var b := building_at(tx, ty)
			if b == null or seen.has(b.id):
				continue
			seen[b.id] = true
			match service:
				"fire":
					if b.burning > 0:
						walker_ai.respond_fire(w, b)
					else:
						b.fire_risk = 0.0
				"repair":
					b.damage = 0.0
				"tax":
					if b.is_house():
						b.tax_timer = Defs.SERVICE_DURATION
				"market":
					if b.is_house():
						walker_ai.sell_to_house(w, b)
				_:
					if b.is_house():
						b.services[service] = Defs.SERVICE_DURATION


## Einzugsgebiet eines Gebäudes. kind: "service" (Felder, die seine Leute auf dem Rundgang erreichen können),
## "good" oder "bad" (Wirkung auf die Attraktivität) oder "" (keine Reichweite).
## field: Stärke je Feld, 0 = außerhalb, 255 = volle Wirkung; bei Diensten 255 = begangene Straße.
func reach_of(b: Building) -> Dictionary:
	var n := map.size
	var field := PackedByteArray()
	if b.def.get("service", "") != "" or b.kind == "market":
		if not has_access(b):
			return {"kind": "", "field": field}
		field.resize(n * n)
		var who: String = "market_lady" if b.kind == "market" else b.def.walker
		var open: Array[Vector2i] = [b.access]
		field[map.idx(b.access.x, b.access.y)] = 255
		for step_ in Defs.ROAM_DISTANCE:
			var next: Array[Vector2i] = []
			for t in open:
				for d: Vector2i in Walker.DIRS:
					var q := t + d
					if map.has_road(q.x, q.y) and field[map.idx(q.x, q.y)] == 0 and may_enter(who, q):
						field[map.idx(q.x, q.y)] = 255
						next.append(q)
			open = next
		var r := Defs.SERVICE_RADIUS
		for i in n * n:
			if field[i] != 255:
				continue
			for ty in range(maxi(0, i / n - r), mini(n, i / n + r + 1)):
				for tx in range(maxi(0, i % n - r), mini(n, i % n + r + 1)):
					if field[ty * n + tx] == 0:
						field[ty * n + tx] = 130
		return {"kind": "service", "field": field}
	if b.type == "nymphaeum":
		field.resize(n * n)
		var r := b.rect().grow(Aqueducts.RADIUS).intersection(Rect2i(0, 0, n, n))
		for ty in range(r.position.y, r.end.y):
			for tx in range(r.position.x, r.end.x):
				field[ty * n + tx] = 130
		return {"kind": "service", "field": field}
	if Aqueducts.is_source(b):
		field.resize(n * n)
		for t: Vector2i in aqueducts.flow(b).tiles:
			field[map.idx(t.x, t.y)] = 255
		return {"kind": "service", "field": field}
	var d: Array = b.def.get("desirability", [0, 0])
	var value := int(d[0])
	var reach := int(d[1])
	if b.is_house() or value == 0 or reach <= 0:
		return {"kind": "", "field": field}
	field.resize(n * n)
	for ty in range(maxi(0, b.y - reach), mini(n, b.y + b.size + reach)):
		for tx in range(maxi(0, b.x - reach), mini(n, b.x + b.size + reach)):
			var dist := maxi(maxi(maxi(b.x - tx, tx - (b.x + b.size - 1)), maxi(b.y - ty, ty - (b.y + b.size - 1))), 0)
			field[ty * n + tx] = int(255.0 * float(reach - dist + 1) / float(reach + 1))
	return {"kind": "good" if value > 0 else "bad", "field": field}


## Gebäude, denen der Dienst von b in seinem Einzugsgebiet nützt
func buildings_in_reach(b: Building, field: PackedByteArray) -> Array:
	var all: bool = b.def.get("service", "") in ["fire", "repair"]
	if Aqueducts.is_source(b):
		return aqueducts.flow(b).works.keys().filter(func(id): return id != b.id).map(func(id): return buildings[id])
	return buildings.values().filter(func(o: Building) -> bool:
		if o == b or o.kind in ["decoration", "ruin"] or not (all or o.is_house()):
			return false
		for ty in range(o.y, o.y + o.size):
			for tx in range(o.x, o.x + o.size):
				if field[map.idx(tx, ty)] != 0:
					return true
		return false)


# ================================================================ Monatsende
## Instandhaltung aller öffentlichen Gebäude und Betriebe in Denaren je Monat
func monthly_upkeep() -> int:
	var worth := 0
	for b: Building in buildings.values():
		if not b.is_house() and b.kind not in ["ruin", "decoration"]:
			worth += int(b.def.cost)
	return roundi(worth * Defs.UPKEEP_RATE)


## Anteil der Steuern, den Rom verlangt. Je höher der Rang der Stadt, desto mehr.
func tribute_rate() -> float:
	return float(Defs.ranks[rank].get("tribute", 0.0))


func _end_of_month() -> void:
	var m := month_index()
	# Löhne
	var wages := int(round(employed * wage / 12.0))
	spend(wages, "wages")
	spend(monthly_upkeep(), "upkeep")
	# Steuern
	var taxes := 0.0
	for b: Building in buildings.values():
		if b.is_house() and b.pop > 0 and b.tax_timer > 0:
			taxes += b.pop * float(b.levels()[b.level].wealth) * tax_rate / 100.0 / 12.0
	taxes *= 1.0 + perk("tax")
	earn(int(round(taxes)), "taxes")
	spend(int(round(taxes * tribute_rate())), "tribute")
	_update_sentiment()
	_update_gods()
	for k in effects.keys():
		effects[k] = int(effects[k]) - 1
		if effects[k] <= 0:
			effects.erase(k)
	for k in festival_cooldown.keys():
		festival_cooldown[k] = int(festival_cooldown[k]) - 1
		if festival_cooldown[k] <= 0:
			festival_cooldown.erase(k)
	pop_history.append(population)
	if pop_history.size() > 48:
		pop_history.pop_front()
	var new_rank := Defs.rank_for_population(population)
	if new_rank > rank:
		rank = new_rank
		message.emit("Die Stadt ist zum %s aufgestiegen! Neue Gebäude sind verfügbar." % Defs.ranks[rank].name, "rank", Vector2i(-1, -1))
		rank_changed.emit(rank)
	if m % 12 == 0:
		records.last = records.this
		records.this = {}
		for c in RECORD_KEYS:
			records.this[c] = 0
		trade.new_year()
	if treasury < -500 and not creative and m % 3 == 0:
		message.emit("Die Stadtkasse ist leer! Rom sieht das nicht gern – baue sparsam und erhöhe die Einnahmen.", "warn", Vector2i(-1, -1))
	_tick_adapting()
	month_passed.emit()


func _update_sentiment() -> void:
	var target := 55.0
	if workforce > 0:
		var unemployment := float(workforce - employed) / float(workforce) * 100.0
		target -= minf(35.0, maxf(0.0, unemployment - 6.0) * 1.2)
	target -= float(tax_rate - 8) * 3.0 + maxi(0, tax_rate - 10) * 2.0   # über 10 % wächst der Unmut schneller
	target += float(wage - DEFAULT_WAGE) * 4.0
	var fed := 0
	var entertained := 0
	var sporty := 0
	var racing := 0
	var total := 0
	for b: Building in buildings.values():
		if b.is_house() and b.pop > 0:
			total += b.pop
			if b.food_types() > 0 or (b.house_type() == "pleb" and b.level < 3):
				fed += b.pop
			if b.services.has("theater") or b.services.has("arena") or b.services.has("baths"):
				entertained += b.pop
			if b.services.has("sport"):
				sporty += b.pop
			if b.services.has("races"):
				racing += b.pop
	if total > 0:
		target += (float(fed) / total - 0.6) * 25.0
		target += float(entertained) / total * 10.0
		target += float(sporty) / total * 4.0 + float(racing) / total * 6.0
	target += minf(perk("mood"), 12.0)   # Prachtbauten machen stolz
	if population < 400:
		target += 8.0   # Pioniergeist einer jungen Kolonie
	if effects.get("venus_blessing", 0) > 0:
		target += 12.0
	if effects.get("venus_wrath", 0) > 0:
		target -= 12.0
	sentiment = clampf(lerpf(sentiment, clampf(target, 0.0, 100.0), 0.35), 0.0, 100.0)


func unemployment_percent() -> float:
	if workforce <= 0:
		return 0.0
	return float(workforce - employed) / float(workforce) * 100.0


# ---------------------------------------------------------------- Götter
func temples_of(god: String) -> int:
	var n := 0
	for b: Building in buildings.values():
		if b.def.get("god", "") == god and b.is_active():
			n += 1
	return n


func god_target(god: String) -> float:
	var required := population / 600.0
	var t := 50.0 + clampf((temples_of(god) - required) * 22.0, -40.0, 40.0) + perk("favor")
	return t


func _update_gods() -> void:
	for god: String in favor:
		var target := god_target(god)
		favor[god] = move_toward(float(favor[god]), target, 3.0)
	if population < 300:
		return
	for god: String in favor:
		var f: float = favor[god]
		if f >= 85.0 and rng.randf() < 0.12:
			_blessing(god)
			favor[god] = f - 25.0
		elif f <= 15.0 and rng.randf() < 0.12:
			_wrath(god)
			favor[god] = f + 25.0


func festival_cost() -> int:
	return maxi(100, population / 2)


func hold_festival(god: String) -> bool:
	var cost := festival_cost()
	if not can_pay(cost) or festival_cooldown.has(god):
		return false
	spend(cost, "festivals")
	favor[god] = minf(100.0, float(favor[god]) + 30.0)
	festival_cooldown[god] = 6
	sentiment = minf(100.0, sentiment + 5.0)
	message.emit("Ein prächtiges Fest zu Ehren von %s erfreut Götter und Bürger." % Defs.gods[god].name, "god", Vector2i(-1, -1))
	return true


func _blessing(god: String) -> void:
	var g: Dictionary = Defs.gods[god]
	match god:
		"jupiter":
			earn(500 + population / 2, "gifts")
		_:
			effects[god + "_blessing"] = 12
	message.emit(g.blessing, "blessing", Vector2i(-1, -1))


func _wrath(god: String) -> void:
	var g: Dictionary = Defs.gods[god]
	var list := buildings.values().filter(func(b): return b.kind != "ruin" and b.burning == 0)
	match god:
		"jupiter":
			if not list.is_empty():
				var b: Building = list[rng.randi_range(0, list.size() - 1)]
				message.emit(g.wrath, "wrath", Vector2i(b.x, b.y))
				remove_building(b, true)
				return
		"vulcan":
			if not list.is_empty():
				var b: Building = list[rng.randi_range(0, list.size() - 1)]
				message.emit(g.wrath, "wrath", Vector2i(b.x, b.y))
				start_fire(b)
				return
		"mercury":
			var whs := buildings_of_kind("storage")
			if not whs.is_empty():
				var b: Building = whs[rng.randi_range(0, whs.size() - 1)]
				for k in b.stock:
					b.stock[k] = int(b.stock[k]) / 2
				message.emit(g.wrath, "wrath", Vector2i(b.x, b.y))
				return
		"neptune":
			for w: Walker in walkers.values():
				if w.role == "ship":
					walkers.erase(w.id)
					break
			effects["neptune_wrath"] = 6
		_:
			effects[god + "_wrath"] = 6
	message.emit(g.wrath, "wrath", Vector2i(-1, -1))


# ================================================================ Speichern
func to_dict() -> Dictionary:
	var bl := []
	for b: Building in buildings.values():
		bl.append(b.to_dict())
	var wl := []
	for w: Walker in walkers.values():
		wl.append(w.to_dict())
	return {
		"version": 1,
		"map_id": map_id, "name": name, "goal": goal, "goal_id": Goals.LIST[goal].id if goal < Goals.LIST.size() else "", "reserve": reserve, "map": map.to_dict(), "props": decor.props_to_array(), "buildings": bl, "walkers": wl,
		"next_id": next_id, "tick": tick, "adapting": adapting, "creative": creative, "treasury": treasury, "tax_rate": tax_rate, "wage": wage,
		"sentiment": sentiment, "rank": rank, "labor_priority": labor_priority, "favor": favor,
		"effects": effects, "festival_cooldown": festival_cooldown, "records": records,
		"pop_history": pop_history, "rng_seed": rng.seed, "rng_state": rng.state, "trade": trade.to_dict(),
	}


static func from_dict(d: Dictionary) -> City:
	var c := City.new()
	c.map_id = d.map_id
	c.name = d.get("name", Defs.maps[c.map_id].name)
	c.map = CityMap.from_dict(d.map)
	c.next_id = int(d.next_id)
	c.tick = int(d.tick)
	c.treasury = int(d.treasury)
	c.creative = bool(d.get("creative", false))
	c.tax_rate = int(d.tax_rate)
	c.wage = int(d.wage)
	c.sentiment = float(d.sentiment)
	c.rank = int(d.rank)
	c.labor_priority = d.labor_priority
	c.favor = d.favor
	c.effects = d.effects
	c.festival_cooldown = d.festival_cooldown
	c.records = d.records
	c.pop_history = d.pop_history
	c.rng.seed = int(d.rng_seed)
	c.rng.state = int(d.rng_state)
	for bd in d.buildings:
		var b := Building.from_dict(bd)
		c.buildings[b.id] = b
		for ty in range(b.y, b.y + b.size):
			for tx in range(b.x, b.x + b.size):
				c.map.occupant[c.map.idx(tx, ty)] = b.id
	if c.map.angular:
		Relief.refine(c.map)
		c.map.angular = false
	for wd in d.walkers:
		var w := Walker.from_dict(wd)
		c.walkers[w.id] = w
	c.trade = Trade.new(c)
	c.trade.from_dict(d.trade)
	c._init_common()
	c.decor.props_from_array(d.get("props", []))
	c._update_labor()
	c._count_population()
	c._update_desirability()
	# ältere Spielstände kennen keine Baustoffe und bekommen den Startvorrat der Karte
	c.reserve = Building._int_dict(d.reserve) if d.has("reserve") else start_reserve(c.map_id)
	if d.has("adapting"):
		c.adapting = int(d.adapting)
	else:
		c._adopt_chains()
	if d.has("goal"):
		c.goal = Goals.resume(int(d.goal), d.get("goal_id", null))
	else:
		Goals.skip_reached(c)
	return c


## Spielstände aus der Zeit vor Brot, Gewändern und Eisenbarren: Häuser bekommen eine Schonfrist, Erz in Schmieden wird zu Barren.
func _adopt_chains() -> void:
	for b: Building in buildings.values():
		if b.is_house() and (b.levels()[b.level].needs as Dictionary).keys().any(func(k: String) -> bool: return k in Defs.LATER_NEEDS):
			adapting = Defs.ADAPT_MONTHS
		if b.type == "smithy" and b.stock.has("iron"):
			b.stock["ingots"] = int(b.stock.get("ingots", 0)) + int(b.stock.iron)
			b.stock.erase("iron")


func _tick_adapting() -> void:
	if adapting <= 0:
		return
	adapting -= 1
	if adapting == 0:
		message.emit("Insulae und Villen verlangen ab jetzt Brot, die vornehmsten auch Gewänder.", "warn", Vector2i(-1, -1))
	elif adapting % 12 == 11:
		message.emit("Die Ansprüche steigen: In %d Monaten verlangen Insulae und Villen Brot, die vornehmsten auch Gewänder." % (adapting + 1), "warn", Vector2i(-1, -1))
