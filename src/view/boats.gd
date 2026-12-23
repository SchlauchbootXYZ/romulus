class_name Boats
extends RefCounted
## Boote auf Meer und Fluss: Fischer, Ruderer, Lustsegler, Lastkähne und die Patrouille der Flotte.
## Reine Darstellung wie Passersby: kein Teil der Simulation, nicht im Spielstand, eigener Zufall.

const MAX_BOATS := 40
const CATCH_UP := 30
const LEISURE := ["walker_boat_row", "walker_boat_sail"]
## Gebäude -> [mögliche Boote, wie viele es unterwegs hält]
const HOMES := {
	"fishing_wharf": [["walker_boat_fisher"], 2], "jetty": [["walker_boat_row", "walker_boat_sail", "walker_boat_fisher"], 2], "promenade": [LEISURE, 1],
	"dock": [["walker_boat_barge"], 2], "shipyard": [["walker_boat_barge"], 1], "naval_harbour": [["walker_ship_liburna"], 1], "lighthouse": [["walker_boat_sail"], 1],
}
## Sprite -> [Tempo, Abstand zum Ufer in Feldern]
const KINDS := {
	"walker_boat_row": [0.42, 0], "walker_boat_fisher": [0.34, 0], "walker_boat_sail": [0.6, 1], "walker_boat_barge": [0.36, 0], "walker_ship_liburna": [0.8, 1],
}

var fleet: Dictionary = {}         ## id -> Walker
var _rng := RandomNumberGenerator.new()
var _next_id := 1
var _last_tick := -1
var _homes: Array[Building] = []
var _homes_tick := -1000


## Nachts liegen die meisten Boote am Steg.
static func target(homes: Array[Building], dark: float) -> int:
	var n := 0
	for b in homes:
		n += int(HOMES[b.type][1])
	return int(ceilf(minf(n, MAX_BOATS) * (1.0 - 0.7 * dark)))


func update(city: City, dark: float) -> void:
	if city.tick - _homes_tick > 60 or city.tick < _homes_tick:
		_find_homes(city)
	if _last_tick < 0 or city.tick < _last_tick:
		_last_tick = city.tick
		fleet.clear()
		for i in target(_homes, dark):
			_spawn(city)
		for i in 400:
			_step(city, dark)
		return
	var steps := mini(city.tick - _last_tick, CATCH_UP)
	_last_tick = city.tick
	for i in steps:
		_step(city, dark)


func _find_homes(city: City) -> void:
	_homes_tick = city.tick
	_homes.clear()
	for b: Building in city.buildings.values():
		if HOMES.has(b.type) and b.is_active():
			_homes.append(b)


func _step(city: City, dark: float) -> void:
	if fleet.size() < target(_homes, dark) and _rng.randf() < 0.05:
		_spawn(city)
	for id in fleet.keys():
		var w: Walker = fleet[id]
		if w.wait > 0:
			w.wait -= 1
			if w.wait == 0:
				w.state = Walker.State.ROAM
			continue
		if w.next == w.tile or not navigable(city, w.next, 0):
			fleet.erase(id)
			continue
		if w.advance():
			if w.steps >= w.target:
				fleet.erase(id)
			else:
				_choose(city, w)


## Freies Wasser ohne Gebäude und Brücke, mit margin Feldern Abstand zu allem anderen
static func navigable(city: City, at: Vector2i, margin: int) -> bool:
	for y in range(at.y - margin, at.y + margin + 1):
		for x in range(at.x - margin, at.x + margin + 1):
			if not city.map.in_bounds(x, y) or not city.map.is_water(x, y):
				return false
			var i := city.map.idx(x, y)
			if city.map.occupant[i] != 0 or city.map.roads[i] != 0:
				return false
	return true


func _spawn(city: City) -> void:
	if _homes.is_empty():
		return
	var b: Building = _homes[_rng.randi() % _homes.size()]
	var kinds: Array = HOMES[b.type][0]
	var type: String = kinds[_rng.randi() % kinds.size()]
	var margin: int = KINDS[type][1]
	for attempt in 24:
		var at := Vector2i(_rng.randi_range(b.x - 4, b.x + b.size + 3), _rng.randi_range(b.y - 4, b.y + b.size + 3))
		if not navigable(city, at, margin) or _crowded(at, null):
			continue
		var w := Walker.new()
		w.id = _next_id
		_next_id += 1
		w.type = type
		w.role = "ship"
		w.state = Walker.State.ROAM
		w.tile = at
		w.next = at
		w.last = at
		w.speed = Defs.WALKER_SPEED * float(KINDS[type][0]) * _rng.randf_range(0.9, 1.1)
		w.target = _rng.randi_range(20, 60)
		w.anim = _rng.randf() * 3.0
		_choose(city, w)
		if w.next != w.tile:
			fleet[w.id] = w
		return


## Liegt schon ein anderes Boot auf diesem Feld oder gleich daneben?
func _crowded(at: Vector2i, me: Walker) -> bool:
	for w: Walker in fleet.values():
		if w != me and (maxi(absi(w.tile.x - at.x), absi(w.tile.y - at.y)) < 2 or w.next == at):
			return true
	return false


## Boote halten meist Kurs; gewendet wird nur, wenn es nicht weitergeht. Fischer machen lange Pausen.
func _choose(city: City, w: Walker) -> void:
	var margin: int = KINDS[w.type][1]
	var ways: Array[Vector2i] = []
	for d: Vector2i in Walker.DIRS:
		var t := w.tile + d
		if t == w.last or not navigable(city, t, margin) or _crowded(t, w):
			continue
		ways.append(t)
		if w.steps > 0 and d == Walker.DIRS[w.dir]:
			for i in 9:
				ways.append(t)
	if ways.is_empty():
		if w.last == w.tile or not navigable(city, w.last, 0):
			w.next = w.tile
			return
		ways.append(w.last)
	w.set_next(ways[_rng.randi() % ways.size()])
	if w.steps > 0 and _rng.randf() < (0.22 if w.type == "walker_boat_fisher" else 0.03):
		w.state = Walker.State.WAIT
		w.wait = _rng.randi_range(40, 160)


## Ein- und Ausblenden am Anfang und Ende der Fahrt
func alpha(w: Walker, tick_frac: float) -> float:
	var way := w.steps + w.progress + (0.0 if w.state == Walker.State.WAIT else w.speed * w.pace * tick_frac)
	return clampf(minf(way, w.target - way) * 1.5, 0.0, 1.0)
