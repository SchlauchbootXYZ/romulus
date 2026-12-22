class_name Walker
extends RefCounted
## Eine Figur, die sich Feld für Feld über die Karte bewegt.

enum State { ROAM, RETURN, GO, WAIT, LEAVE, DONE }

const DIRS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]

var id: int = 0
var type: String = ""             ## Sprite-/Datenart (priest, cart, …)
var role: String = ""             ## Verhalten: roam, cart, buyer, getter, immigrant, emigrant, caravan, ship, fire
var home: int = 0                 ## Gebäude-ID, zu dem der Walker gehört
var target: int = 0               ## Ziel-Gebäude
var state: int = State.GO
var tile := Vector2i.ZERO
var next := Vector2i.ZERO
var progress: float = 0.0
var dir: int = 0
var path: Array[Vector2i] = []
var path_index: int = 0
var steps: int = 0
var speed: float = Defs.WALKER_SPEED
var pace := 1.0                      ## Tempofaktor des Untergrunds (Feldweg < 1), nicht gespeichert
var service: String = ""
var cargo: Dictionary = {}        ## Ware -> Menge
var group: int = 0                ## Einwanderer: Personenzahl
var partner: String = ""          ## Handelsstadt
var wait: int = 0
var last := Vector2i(-1, -1)
var anim: float = 0.0
var lane := 0.16                  ## Abstand von der Straßenmitte nach rechts, nicht gespeichert
var shift := Vector2.ZERO         ## aktueller Versatz der Figur (Darstellung), nicht gespeichert


func position() -> Vector2:
	## Kontinuierliche Feldposition der Fußmitte
	var a := Vector2(tile) + Vector2(0.5, 0.5)
	var b := Vector2(next) + Vector2(0.5, 0.5)
	return a.lerp(b, progress)


func set_path(p: Array[Vector2i]) -> void:
	path = p
	path_index = 0
	if path.size() > 0 and path[0] == tile:
		path_index = 1
	if path_index < path.size():
		next = path[path_index]
		_update_dir()
	else:
		next = tile


func has_path() -> bool:
	return path_index < path.size()


func at_path_end() -> bool:
	return path_index >= path.size() and progress <= 0.0


## Bewegt den Walker; gibt true zurück, wenn ein neues Feld erreicht wurde.
func advance() -> bool:
	if next == tile:
		return false
	progress += speed * pace
	anim += speed * pace
	if progress >= 1.0:
		progress = 0.0
		last = tile
		tile = next
		steps += 1
		return true
	return false


func _update_dir() -> void:
	var d := next - tile
	for i in 4:
		if DIRS[i] == d:
			dir = i
			return


func set_next(t: Vector2i) -> void:
	next = t
	_update_dir()


func to_dict() -> Dictionary:
	var p := []
	for v in path:
		p.append([v.x, v.y])
	return {
		"id": id, "type": type, "role": role, "home": home, "target": target, "state": state,
		"tile": [tile.x, tile.y], "next": [next.x, next.y], "progress": progress, "path": p,
		"path_index": path_index, "steps": steps, "service": service, "cargo": cargo,
		"group": group, "partner": partner, "wait": wait, "last": [last.x, last.y], "speed": speed,
	}


static func from_dict(d: Dictionary) -> Walker:
	var w := Walker.new()
	w.id = int(d.id)
	w.type = d.type
	w.role = d.role
	w.home = int(d.home)
	w.target = int(d.target)
	w.state = int(d.state)
	w.tile = Vector2i(int(d.tile[0]), int(d.tile[1]))
	w.next = Vector2i(int(d.next[0]), int(d.next[1]))
	w.progress = float(d.progress)
	var p: Array[Vector2i] = []
	for v in d.path:
		p.append(Vector2i(int(v[0]), int(v[1])))
	w.path = p
	w.path_index = int(d.path_index)
	w.steps = int(d.steps)
	w.service = d.service
	w.cargo = {}
	for k in d.cargo:
		w.cargo[k] = int(d.cargo[k])
	w.group = int(d.group)
	w.partner = d.partner
	w.wait = int(d.wait)
	w.last = Vector2i(int(d.last[0]), int(d.last[1]))
	w.speed = float(d.speed)
	w._update_dir()
	return w
