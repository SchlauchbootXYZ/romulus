class_name GroundCover
extends Node2D
## Kleiner Bewuchs, der flach auf dem Boden liegt: Grasschöpfe, die über die Ränder von Wegen und Plätzen wachsen,
## und einzelne Blumen, die sich zu unregelmäßigen Streifen verdichten. Gezeichnet wird je Block von 16 × 16 Feldern.

const CHUNK := 16
const BLADES := 6
const BLOOMS := 3                  ## Bilder je Blumenfarbe
const COLORS := 4
const HIDE_ZOOM := 0.34            ## weiter draußen wären die Halme kleiner als ein Pixel
const EARTH := [CityMap.Terrain.GRASS, CityMap.Terrain.MEADOW, CityMap.Terrain.FOREST]

var city: City
var nature: NatureAtlas
var _grass: Dictionary = {}        ## Block -> Node2D
var _flowers: Dictionary = {}      ## Block -> Node2D
var _meadows := FastNoiseLite.new()
var _kinds := FastNoiseLite.new()
var _tint := Color.WHITE


func setup(c: City) -> void:
	city = c
	nature = NatureAtlas.for_map(c.map)
	_meadows.seed = int(Defs.maps[c.map_id].seed)
	_meadows.frequency = 0.052
	_meadows.domain_warp_enabled = true
	_meadows.domain_warp_amplitude = 14.0
	_meadows.domain_warp_frequency = 0.03
	_kinds.seed = _meadows.seed + 5
	_kinds.frequency = 0.022
	for y in range(0, c.map.size, CHUNK):
		for x in range(0, c.map.size, CHUNK):
			var at := Vector2i(x, y)
			for group: Dictionary in [_grass, _flowers]:
				var n := Node2D.new()
				n.draw.connect((_draw_grass if group == _grass else _draw_flowers).bind(at, n))
				add_child(n)
				group[at] = n


func refresh(rect: Rect2i) -> void:
	rect = rect.grow(1)
	for at: Vector2i in _grass:
		if Rect2i(at, Vector2i(CHUNK, CHUNK)).intersects(rect):
			_grass[at].queue_redraw()
			_flowers[at].queue_redraw()


func rebuild() -> void:
	for group: Dictionary in [_grass, _flowers]:
		for n: Node2D in group.values():
			n.queue_redraw()


func set_season(tint: Vector3, blooming: bool) -> void:
	_tint = Color(tint.x, tint.y, tint.z)
	for n: Node2D in _grass.values():
		n.modulate = _tint
	for n: Node2D in _flowers.values():
		n.visible = blooming


## In der Grafikstufe Ultra nimmt der Bewuchs das Licht des Bodens an (flat_lit.gdshader); zu flach für eine eigene Form
func set_lit(mat: ShaderMaterial) -> void:
	visibility_layer = Relight.HIDDEN_LAYER if mat else 1
	for group: Dictionary in [_grass, _flowers]:
		for n: Node2D in group.values():
			n.material = mat


var enabled := true                ## aus in der Grafikstufe Niedrig


func set_zoom(z: float) -> void:
	visible = enabled and z > HIDE_ZOOM


func is_open(x: int, y: int) -> bool:
	if not city.map.in_bounds(x, y):
		return false
	var i := city.map.idx(x, y)
	return city.map.roads[i] == 0 and city.map.occupant[i] == 0 and city.map.pools[i] == 0 and city.map.paving[i] != Decor.RETAINING and city.map.terrain[i] in EARTH


## Wie üppig es auf einem Feld wächst: 0 auf kargem, 1 auf sattem Boden (gleiche Grenzen wie im Boden-Shader)
func _lush(x: int, y: int) -> float:
	return smoothstep(0.30, 0.70, city.map.fertility[city.map.idx(x, y)] / 255.0)


## Blumen auf einem Feld, 0 bis 7: aus einem weichen Rauschfeld, damit Streifen ohne Kanten entstehen;
## auf fruchtbarem Boden sind die Streifen breiter und dichter
func flowers_on(x: int, y: int) -> int:
	if not is_open(x, y) or city.map.trees[city.map.idx(x, y)] > 0:
		return 0
	var v := (_meadows.get_noise_2d(x, y) - lerpf(0.28, 0.08, _lush(x, y))) * 15.0 + (ObjectLayer._rand(x, y, 51) - 0.5) * 2.5
	return clampi(roundi(v), 0, 7)


func _draw_grass(at: Vector2i, n: Node2D) -> void:
	var spots := []
	for y in range(at.y, mini(at.y + CHUNK, city.map.size)):
		for x in range(at.x, mini(at.x + CHUNK, city.map.size)):
			if not is_open(x, y):
				continue
			var mid := Vector2(x + 0.5, y + 0.5)
			for d: Vector2i in Walker.DIRS:
				var t := Vector2i(x, y) + d
				if not city.map.in_bounds(t.x, t.y):
					continue
				var way := city.map.roads[city.map.idx(t.x, t.y)]
				if way == 0 and city.map.occupant[city.map.idx(t.x, t.y)] == 0:
					continue
				# dicht am Rand, einige Schöpfe wachsen schon auf dem Belag
				var into := 0.16 if way == 3 else 0.10 if way > 0 else 0.0
				for k in 5:
					var salt := 60 + k * 7 + d.x * 40 + d.y * 80
					if ObjectLayer._rand(x, y, salt) < 0.78:
						var along := (k + ObjectLayer._rand(x, y, salt + 1)) / 5.0 - 0.5
						var out := 0.5 + lerpf(-0.16, into, ObjectLayer._rand(x, y, salt + 2))
						spots.append([mid + Vector2(d) * out + Vector2(d.y, d.x) * along, salt])
			# verstreute Schöpfe auf der freien Wiese, je fruchtbarer, desto dichter
			var lush := _lush(x, y)
			for k in 3:
				if ObjectLayer._rand(x, y, 50 + k * 200) < lerpf(0.10, 0.80, lush):
					spots.append([Vector2(x + ObjectLayer._rand(x, y, 52 + k * 200), y + ObjectLayer._rand(x, y, 53 + k * 200)), 54 + k * 200])
	_put(n, spots, func(s: Array) -> String: return "prop_blade_%d" % (_pick(s, 1) % BLADES), 0.75, 0.65)


func _draw_flowers(at: Vector2i, n: Node2D) -> void:
	var spots := []
	for y in range(at.y, mini(at.y + CHUNK, city.map.size)):
		for x in range(at.x, mini(at.x + CHUNK, city.map.size)):
			for k in flowers_on(x, y):
				spots.append([Vector2(x + ObjectLayer._rand(x, y, 90 + k * 3), y + ObjectLayer._rand(x, y, 91 + k * 3)), 92 + k * 3])
	_put(n, spots, _bloom, 0.72, 0.55)


## Farbe nach Gegend, dazwischen gestreut andere
func _bloom(s: Array) -> String:
	var p: Vector2 = s[0]
	var kind := int((_kinds.get_noise_2dv(p) * 1.6 + 0.5) * COLORS + (_pick(s, 2) % 100) * 0.012)
	return "prop_bloom_%d" % (posmod(kind, COLORS) * BLOOMS + _pick(s, 3) % BLOOMS)


static func _pick(s: Array, salt: int) -> int:
	return absi(hash(Vector3i(roundi(s[0].x * 97.0), roundi(s[0].y * 97.0), s[1] * 10 + salt)))


func _put(n: Node2D, spots: Array, key: Callable, size: float, vary: float) -> void:
	var quads := Quads.new()
	for s: Array in spots:
		var k: String = key.call(s)
		if not nature.has(k):
			continue
		var part := nature.region(k)
		var sc := Sprites.scale_of(k) * (size + vary * (_pick(s, 4) % 100) * 0.01)
		var light := 0.86 + 0.22 * (_pick(s, 5) % 100) * 0.01
		var tone := Color(light, light, light * 0.97)
		quads.add(Rect2(Defs.tile_to_screen(s[0]) - Sprites.anchor(k) * sc, part.size * sc), part, tone, tone)
	quads.draw(n, nature.texture)
