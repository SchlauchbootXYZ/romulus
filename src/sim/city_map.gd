class_name CityMap
extends RefCounted
## Rasterdaten der Stadtkarte: Gelände, Fruchtbarkeit, Bäume, Straßen, Belegung.

enum Terrain { GRASS, MEADOW, FOREST, ROCK, ORE, MARBLE, SAND, DRY, SHALLOW, DEEP }
const T := Terrain

const ROAD := 1
const PLAZA := 2
const PATH := 3                       ## Feldweg: billig, aber langsam

var size: int = 128
var terrain := PackedByteArray()
var fertility := PackedByteArray()
var trees := PackedByteArray()        ## 0 = kein Baum, sonst Variante 1..n
var roads := PackedByteArray()        ## 0, ROAD, PLAZA, PATH
var aqueducts := PackedByteArray()    ## 0, Aqueducts.DRY, Aqueducts.WET
var barriers := PackedByteArray()     ## Mauern, Hecken, Zäune: Index in Decor.BARRIERS
var paving := PackedByteArray()       ## Muster der Plätze: Index in Decor.PAVINGS
var pools := PackedByteArray()        ## 1 = Zierbecken oder Kanal
var gates := PackedInt32Array()       ## Torbögen: ausgesperrte Gruppen als Bits (Defs.PASS_GROUPS)
var occupant := PackedInt32Array()    ## Gebäude-ID (0 = frei); Straßen belegen nicht
var water_dist := PackedByteArray()   ## Abstand zum nächsten Wasserfeld (0 = Wasser)
var desirability := PackedFloat32Array()
var heights := PackedByteArray()      ## Höhe je Feldecke in Einheiten, (size+1)², siehe Relief
var angular := false                 ## aus einem Spielstand mit den früheren geraden Rampen, siehe Relief.refine

var entry := Vector2i.ZERO            ## Landeingang (Via)
var exit := Vector2i.ZERO
var sea_entry := Vector2i(-1, -1)     ## Seeeingang, -1 wenn keiner
var tree_style := "mixed"


func _init(n: int = 128) -> void:
	size = n
	var count := n * n
	terrain.resize(count)
	fertility.resize(count)
	trees.resize(count)
	roads.resize(count)
	aqueducts.resize(count)
	barriers.resize(count)
	paving.resize(count)
	pools.resize(count)
	gates.resize(count)
	occupant.resize(count)
	water_dist.resize(count)
	desirability.resize(count)
	heights.resize((n + 1) * (n + 1))


func idx(x: int, y: int) -> int:
	return y * size + x


func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < size and y < size


func get_terrain(x: int, y: int) -> int:
	return terrain[y * size + x]


func is_water(x: int, y: int) -> bool:
	var t := terrain[y * size + x]
	return t == T.SHALLOW or t == T.DEEP


func is_rock(x: int, y: int) -> bool:
	var t := terrain[y * size + x]
	return t == T.ROCK or t == T.ORE or t == T.MARBLE


func has_road(x: int, y: int) -> bool:
	return in_bounds(x, y) and roads[y * size + x] != 0


## Feld ist frei bebaubar (kein Wasser, Fels, Baum, Gebäude, Straße)
func is_free(x: int, y: int) -> bool:
	if not in_bounds(x, y):
		return false
	var i := y * size + x
	var t := terrain[i]
	if t == T.SHALLOW or t == T.DEEP or t == T.ROCK or t == T.ORE or t == T.MARBLE:
		return false
	return trees[i] == 0 and occupant[i] == 0 and roads[i] == 0 and aqueducts[i] == 0 and barriers[i] == 0 and pools[i] == 0


## Alle vier Ecken gleich hoch: nur hier stehen Gebäude
func is_flat(x: int, y: int) -> bool:
	var i := y * (size + 1) + x
	var h := heights[i]
	return h == heights[i + 1] and h == heights[i + size + 1] and h == heights[i + size + 2]


## Für Fußgänger außerhalb von Straßen begehbar (Einwanderer, Notfälle)
func is_walkable(x: int, y: int) -> bool:
	if not in_bounds(x, y):
		return false
	var i := y * size + x
	if roads[i] != 0:
		return true
	var t := terrain[i]
	if t == T.SHALLOW or t == T.DEEP or t == T.ROCK or t == T.ORE or t == T.MARBLE:
		return false
	return occupant[i] == 0 and barriers[i] == 0 and pools[i] == 0


func compute_water_distance() -> void:
	var inf := 255
	var queue: Array[Vector2i] = []
	for y in size:
		for x in size:
			var i := idx(x, y)
			if is_water(x, y):
				water_dist[i] = 0
				queue.append(Vector2i(x, y))
			else:
				water_dist[i] = inf
	var head := 0
	while head < queue.size():
		var p := queue[head]
		head += 1
		var d := water_dist[idx(p.x, p.y)]
		if d >= 30:
			continue
		for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q := p + o
			if in_bounds(q.x, q.y) and water_dist[idx(q.x, q.y)] > d + 1:
				water_dist[idx(q.x, q.y)] = d + 1
				queue.append(q)


func to_dict() -> Dictionary:
	return {
		"size": size,
		"terrain": Marshalls.raw_to_base64(terrain),
		"fertility": Marshalls.raw_to_base64(fertility),
		"trees": Marshalls.raw_to_base64(trees),
		"roads": Marshalls.raw_to_base64(roads),
		"aqueducts": Marshalls.raw_to_base64(aqueducts),
		"barriers": Marshalls.raw_to_base64(barriers),
		"paving": Marshalls.raw_to_base64(paving),
		"pools": Marshalls.raw_to_base64(pools),
		"gates": Marshalls.raw_to_base64(gates.to_byte_array()),
		"heights": Marshalls.raw_to_base64(heights), "height_unit": Relief.UNIT,
		"entry": [entry.x, entry.y], "exit": [exit.x, exit.y],
		"sea_entry": [sea_entry.x, sea_entry.y],
		"tree_style": tree_style,
	}


static func from_dict(d: Dictionary) -> CityMap:
	var m := CityMap.new(int(d.size))
	m.terrain = Marshalls.base64_to_raw(d.terrain)
	m.fertility = Marshalls.base64_to_raw(d.fertility)
	m.trees = Marshalls.base64_to_raw(d.trees)
	m.roads = Marshalls.base64_to_raw(d.roads)
	if d.has("aqueducts"):
		m.aqueducts = Marshalls.base64_to_raw(d.aqueducts)
	if d.has("barriers"):
		m.barriers = Marshalls.base64_to_raw(d.barriers)
		m.paving = Marshalls.base64_to_raw(d.paving)
		m.pools = Marshalls.base64_to_raw(d.pools)
	if d.has("gates"):
		m.gates = Marshalls.base64_to_raw(d.gates).to_int32_array()
	if d.has("heights"):        # ältere Spielstände haben flaches Land
		m.heights = Marshalls.base64_to_raw(d.heights)
		m.angular = not d.has("height_unit")
		if m.angular:             # früher ganze Schritte
			for i in m.heights.size():
				m.heights[i] = mini(m.heights[i] * Relief.UNIT, 250)
	m.entry = Vector2i(int(d.entry[0]), int(d.entry[1]))
	m.exit = Vector2i(int(d.exit[0]), int(d.exit[1]))
	m.sea_entry = Vector2i(int(d.sea_entry[0]), int(d.sea_entry[1]))
	m.tree_style = d.get("tree_style", "mixed")
	m.compute_water_distance()
	return m
