class_name DecorView
extends RefCounted
## Zeichnet, was Decor verwaltet: Mauern, Hecken, Zäune, Säulengänge mit Toren und die frei gestellten Dinge.
## Die Bilder hängen in der sortierten Objektebene, damit Leute davor und dahinter vorbeigehen.

const SORT := 16.0                    ## die Mitte des Feldes entscheidet über davor und dahinter

var city: City
var layer: ObjectLayer
var _barriers: Dictionary = {}        ## Feldindex -> [Bild, Schatten]
var _props: Array = []                ## [Bild, Schatten …]


func _init(c: City, l: ObjectLayer) -> void:
	city = c
	layer = l
	c.decor.changed.connect(refresh_barriers)
	c.decor.props_changed.connect(rebuild_props)
	c.tiles_changed.connect(refresh_barriers)
	rebuild()


func rebuild() -> void:
	for i in _barriers.keys():
		_drop(i)
	refresh_barriers(Rect2i(0, 0, city.map.size, city.map.size))
	rebuild_props()


# ---------------------------------------------------------------- Mauern
## Bild eines Mauerstücks in der aktuellen Blickrichtung
static func barrier_key(type: String, mask: int, gate := 0) -> String:
	var k := Defs.view_turn
	if gate != 0:
		return "%s_gate_%d" % [type, gate if k % 2 == 0 else 15 - gate]
	return "%s_%d" % [type, (mask >> k | mask << (4 - k)) & 15]


func refresh_barriers(r: Rect2i) -> void:
	var m := city.map
	r = r.grow(1).intersection(Rect2i(0, 0, m.size, m.size))
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var i := m.idx(x, y)
			if m.barriers[i] == 0:
				if _barriers.has(i):
					_drop(i)
				continue
			var type := city.decor.barrier_at(x, y)
			var key := barrier_key(type, city.decor.mask(type, x, y), city.decor.gate(x, y))
			if _barriers.has(i):
				if _barriers[i][0].get_meta("key") == key:
					continue
				_drop(i)
			_barriers[i] = _pair(key, Defs.site(Vector2(x, y), 1.0), SORT)


func _drop(i: int) -> void:
	for sp: Node in _barriers[i]:
		sp.queue_free()
	_barriers.erase(i)


## Bild in der Objektebene und Schatten flach darunter
func _pair(key: String, at: Vector2, sort: float) -> Array:
	var parts := []
	for k: String in [key, key + "_s"]:
		if not Sprites.has(k):
			continue
		var sc := Sprites.scale_of(k)
		var sp := Sprite2D.new()
		sp.texture = Sprites.lit(k)
		sp.material = layer.figure_material()
		sp.centered = false
		sp.scale = Vector2(sc, sc)
		sp.position = Vector2(at.x, at.y + sort)
		sp.offset = -Sprites.anchor(k) - Vector2(0.0, sort / sc)
		sp.set_meta("key", key)
		if k == key:
			layer.add_child(sp)
		else:
			layer.shadows.add_child(sp)
		parts.append(sp)
	return parts


# ---------------------------------------------------------------- Kleine Deko
static func prop_key(type: String, rot: int) -> String:
	return type + Building.turn_suffix((rot + Defs.view_turn) % 4)


func rebuild_props() -> void:
	for list: Array in _props:
		for sp: Node in list:
			sp.queue_free()
	_props.clear()
	for p in city.decor.props:
		var key := prop_key(p.k, p.r)
		# Seerosen liegen flach auf dem Wasser, alles andere steht
		var parts := _pair(key, Defs.tile_to_screen(Vector2(p.x, p.y)), 0.0)
		if parts.is_empty():
			continue
		if p.k == "deco_lantern":
			layer.add_lamp_glow(parts[0], Vector2(0.0, -26.0), 1.0)
		elif p.k == "deco_torch":
			layer.add_flame(parts[0], Vector2(0.0, -20.5), Vector2(9.0, 15.0))
			layer.add_lamp_glow(parts[0], Vector2(0.0, -27.0), 1.5)
		elif p.k == "deco_brazier":
			layer.add_lamp_glow(parts[0], Vector2(0.0, -15.0), 1.25)
		elif p.k == "deco_lararium":
			layer.add_lamp_glow(parts[0], Vector2(0.0, -13.0), 0.7)
		_props.append(parts)
