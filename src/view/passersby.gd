class_name Passersby
extends RefCounted
## Leute, die ohne Auftrag durch die Straßen ziehen: Bürger, Kinder, Hunde, eine Streife.
## Reine Darstellung – sie gehören nicht zur Simulation, stehen in keinem Spielstand und nutzen
## einen eigenen Zufallsgenerator, damit die Stadt mit und ohne sie gleich verläuft.

const MAX_PEOPLE := 300
const PER_CITIZENS := 5.5          ## auf so viele Einwohner kommt ein Passant
const CATCH_UP := 30               ## mehr verpasste Ticks werden nicht nachgeholt
## [Sprite, Häufigkeit, Tempo]
const KINDS := [["walker_citizen_0", 8, 0.75], ["walker_citizen_1", 11, 0.95], ["walker_citizen_2", 10, 0.8], ["walker_citizen_3", 8, 0.75],
		["walker_citizen_4", 9, 0.9], ["walker_citizen_5", 10, 0.95], ["walker_citizen_6", 8, 0.8], ["walker_citizen_7", 5, 0.55], ["walker_citizen_8", 9, 0.8],
		["walker_soldier", 4, 0.9], ["walker_child_0", 7, 1.5], ["walker_child_1", 7, 1.45], ["walker_child_2", 5, 1.2], ["walker_dog", 5, 1.3]]

var people: Dictionary = {}        ## id -> Walker
var _rng := RandomNumberGenerator.new()
var _next_id := 1
var _last_tick := -1
var _doors: Array[Vector2i] = []   ## Straßenfelder vor bewohnten Häusern und Betrieben
var _doors_tick := -1000


## Wie viele Leute sollen unterwegs sein? Nachts (dark = 1) bleiben die meisten zu Hause.
static func target(population: int, dark: float) -> int:
	return int(minf(population / PER_CITIZENS, MAX_PEOPLE) * (1.0 - 0.65 * dark) * [0.35, 0.7, 1.0, 1.0][Settings.quality])


func update(city: City, dark: float) -> void:
	if _last_tick < 0 or city.tick < _last_tick:
		_last_tick = city.tick
		_fill(city, dark)
		return
	if city.tick - _doors_tick > 60:
		_find_doors(city)
	var steps := mini(city.tick - _last_tick, CATCH_UP)
	_last_tick = city.tick
	for i in steps:
		_step(city, dark)


## Beim Laden steht die Stadt nicht leer da.
func _fill(city: City, dark: float) -> void:
	_find_doors(city)
	for i in target(city.population, dark):
		_spawn(city)
	for i in 60:
		_step(city, dark)


func _find_doors(city: City) -> void:
	_doors_tick = city.tick
	_doors.clear()
	for b: Building in city.buildings.values():
		if city.has_access(b) and (b.pop > 0 if b.is_house() else b.is_active()):
			_doors.append(b.access)


func _step(city: City, dark: float) -> void:
	if people.size() < target(city.population, dark) and _rng.randf() < 0.5:
		_spawn(city)
	for id in people.keys():
		var w: Walker = people[id]
		if not city.map.has_road(w.tile.x, w.tile.y) or w.next == w.tile and w.wait <= 0:
			people.erase(id)
			continue
		if w.wait > 0:
			w.wait -= 1
			if w.wait == 0:
				w.state = Walker.State.ROAM
			continue
		if w.advance():
			if w.steps >= w.target:
				people.erase(id)
			else:
				_choose(city, w)


func _spawn(city: City) -> void:
	if _doors.is_empty():
		return
	var at: Vector2i = _doors[_rng.randi() % _doors.size()]
	if not city.map.has_road(at.x, at.y):
		return
	var total := 0
	for k: Array in KINDS:
		total += k[1]
	var pick := _rng.randi() % total
	var kind: Array = KINDS[0]
	for k: Array in KINDS:
		pick -= k[1]
		if pick < 0:
			kind = k
			break
	var w := Walker.new()
	w.id = _next_id
	_next_id += 1
	w.type = kind[0]
	w.role = "stroll"
	w.state = Walker.State.ROAM
	w.tile = at
	w.next = at
	w.speed = Defs.WALKER_SPEED * float(kind[2]) * _rng.randf_range(0.88, 1.12)
	w.target = _rng.randi_range(10, 34)      # so viele Felder, dann verschwindet er in einer Tür
	w.lane = _rng.randf_range(0.06, 0.32)
	w.anim = _rng.randf() * 3.0
	_choose(city, w)
	if w.next != w.tile:
		people[w.id] = w


## Nächstes Straßenfeld: meist geradeaus, umkehren nur in Sackgassen; ab und zu ein kurzer Halt.
func _choose(city: City, w: Walker) -> void:
	var ways: Array[Vector2i] = []
	for d: Vector2i in Walker.DIRS:
		var t := w.tile + d
		if t != w.last and city.map.has_road(t.x, t.y):
			ways.append(t)
			if w.steps > 0 and d == Walker.DIRS[w.dir]:
				ways.append(t)
	if ways.is_empty():
		if w.steps == 0 or not city.map.has_road(w.last.x, w.last.y):
			w.next = w.tile
			return
		ways.append(w.last)
	w.set_next(ways[_rng.randi() % ways.size()])
	w.pace = Defs.PATH_PACE if city.map.roads[city.map.idx(w.tile.x, w.tile.y)] == CityMap.PATH else 1.0
	if w.steps > 0 and _rng.randf() < 0.05:
		w.state = Walker.State.WAIT
		w.wait = _rng.randi_range(12, 45)


## Ein- und Ausblenden am Anfang und Ende des Weges
func alpha(w: Walker, tick_frac: float) -> float:
	var way := w.steps + w.progress + (0.0 if w.state == Walker.State.WAIT else w.speed * w.pace * tick_frac)
	return clampf(minf(way, w.target - way) * 2.0, 0.0, 1.0)
