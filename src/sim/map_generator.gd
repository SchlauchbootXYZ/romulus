class_name MapGenerator
extends RefCounted
## Erzeugt die drei Sandbox-Karten deterministisch aus Seed und Generator-Typ.

const T := CityMap.Terrain
const VOLCANO := Vector2(100, 22)

var map: CityMap
var rng := RandomNumberGenerator.new()
var n: int


static func generate(map_id: String) -> CityMap:
	var def: Dictionary = Defs.maps[map_id]
	var g := MapGenerator.new()
	return g._run(def)


func _run(def: Dictionary) -> CityMap:
	n = int(def.size)
	map = CityMap.new(n)
	rng.seed = int(def.seed)
	match def.generator:
		"river":
			_gen_river()
		"coast":
			_gen_coast()
		"desert":
			_gen_desert()
	_cleanup()
	map.compute_water_distance()
	Relief.build(map, _wish.bind(_noise(0.017, 2, 31), String(def.generator)))
	_lay_via(map.entry, map.exit)
	return map


## Gewünschte Terrasse eines Feldes: Hügel aus tiefem Rauschen, zum Kartenrand hin ansteigend, dazu der Vulkan
func _wish(x: int, y: int, hills: FastNoiseLite, kind: String) -> float:
	var edge := float(mini(mini(x, y), mini(n - 1 - x, n - 1 - y)))
	# in der Mitte der Karte bleibt ein weiter Talboden für die erste Stadt eben
	var valley: Vector2 = {"river": Vector2(52, 48), "coast": Vector2(55, 43), "desert": Vector2(17, 79)}[kind]
	var v := hills.get_noise_2d(x, y) * 3.2 - 3.0 * smoothstep(36.0, 25.0, valley.distance_to(Vector2(x, y)))
	match kind:
		"river":
			return v + 0.95 + 1.5 * smoothstep(26.0, 6.0, edge)
		"coast":
			return v * 0.7 + 0.8 + 4.2 * smoothstep(36.0, 8.0, Vector2(x, y).distance_to(VOLCANO))
	return v * 1.25 + 0.9


func _noise(freq: float, octaves: int = 4, seed_offset: int = 0) -> FastNoiseLite:
	var fn := FastNoiseLite.new()
	fn.seed = rng.seed + seed_offset
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = freq
	fn.fractal_octaves = octaves
	fn.fractal_type = FastNoiseLite.FRACTAL_FBM
	return fn


func _set_t(x: int, y: int, t: int) -> void:
	if map.in_bounds(x, y):
		map.terrain[map.idx(x, y)] = t


func _get_t(x: int, y: int) -> int:
	return map.terrain[map.idx(x, y)]


# ---------------------------------------------------------------- Tiber
func _gen_river() -> void:
	map.tree_style = "mixed"
	var fert := _noise(0.03, 4, 1)
	var forest := _noise(0.045, 4, 2)
	var meander := _noise(0.02, 2, 3)
	var width_n := _noise(0.05, 2, 4)
	for y in n:
		for x in n:
			var i := map.idx(x, y)
			map.terrain[i] = T.GRASS
			map.fertility[i] = int(clamp((fert.get_noise_2d(x, y) * 0.5 + 0.45) * 255.0, 0, 255))
	# Fluss: von der oberen rechten Kante (y=0) zur unteren linken Kante (y=n-1)
	var center_x := []
	for y in n:
		var t := float(y) / n
		var cx := lerpf(84.0, 92.0, t) + meander.get_noise_1d(y * 1.0) * 26.0
		center_x.append(cx)
	for y in n:
		var cx: float = center_x[y]
		var w := 2.6 + (width_n.get_noise_1d(y * 1.0) + 1.0) * 1.4
		for x in range(int(cx - w - 8), int(cx + w + 9)):
			if not map.in_bounds(x, y):
				continue
			var d := absf(x - cx)
			var i := map.idx(x, y)
			if d < w * 0.55:
				map.terrain[i] = T.DEEP
			elif d < w:
				map.terrain[i] = T.SHALLOW
			elif d < w + 6.0:
				# Auen: sehr fruchtbar
				var bonus := int((1.0 - (d - w) / 6.0) * 110.0)
				map.fertility[i] = mini(255, map.fertility[i] + bonus)
				if d < w + 1.2 and rng.randf() < 0.35:
					map.terrain[i] = T.SAND
	# Ein kleiner Bach von Westen, der in den Fluss mündet
	var brook := _noise(0.03, 2, 5)
	for x in range(0, 100):
		var cy := int(72.0 + brook.get_noise_1d(x * 1.0) * 14.0)
		if x > 4 and map.in_bounds(x, cy) and _get_t(x, cy) == T.DEEP:
			break
		var cy2 := int(72.0 + brook.get_noise_1d(x + 0.5) * 14.0)
		for yy in range(mini(cy, cy2), maxi(cy, cy2) + 1):
			if map.in_bounds(x, yy) and _get_t(x, yy) != T.DEEP:
				_set_t(x, yy, T.SHALLOW)
		for yy in range(cy - 5, cy + 6):
			if map.in_bounds(x, yy):
				var i := map.idx(x, yy)
				map.fertility[i] = mini(255, map.fertility[i] + int((1.0 - absf(yy - cy) / 6.0) * 70.0))
	# Wälder an den Rändern und auf der Ostseite des Flusses
	for y in n:
		for x in n:
			if _get_t(x, y) != T.GRASS:
				continue
			var edge := minf(minf(x, y), minf(n - 1 - x, n - 1 - y))
			var f := forest.get_noise_2d(x, y) + (0.35 if edge < 12 else 0.0) - 0.18
			if x > center_x[y] + 6:
				f += 0.2
			if f > 0.12:
				_set_t(x, y, T.FOREST)
	# Felsen: Hügel im Norden, Erz und Marmor in kleinen Mengen
	_ridge([Vector2(6, 20), Vector2(20, 17), Vector2(32, 9), Vector2(44, 5)], 6.5)
	_blob(Vector2(25, 19), 2.4, T.ORE, 0.5)
	_ridge([Vector2(114, 22), Vector2(112, 38), Vector2(118, 54), Vector2(116, 66)], 6.0)
	_blob(Vector2(110, 43), 3.0, T.MARBLE, 0.4)
	_ridge([Vector2(6, 100), Vector2(17, 108), Vector2(24, 117)], 4.6)
	_blob(Vector2(48, 116), 3.0, T.MARBLE, 0.4)
	map.entry = Vector2i(0, 40)
	map.exit = Vector2i(40, n - 1)
	map.sea_entry = Vector2i(int(center_x[n - 1]), n - 1)


# ---------------------------------------------------------------- Kampanien
func _gen_coast() -> void:
	map.tree_style = "pine"
	var coast := _noise(0.018, 4, 11)
	var fert := _noise(0.035, 4, 12)
	var forest := _noise(0.05, 4, 13)
	var volcano := VOLCANO
	for y in n:
		for x in n:
			var i := map.idx(x, y)
			# Meer im Süden/Osten: Diagonale x + y
			var s := (x * 0.55 + y * 0.85) - 118.0 + coast.get_noise_2d(x, y) * 26.0
			var vd := Vector2(x, y).distance_to(volcano)
			var f := fert.get_noise_2d(x, y) * 0.5 + 0.55
			f += clampf(1.0 - absf(vd - 26.0) / 22.0, 0.0, 1.0) * 0.35
			map.fertility[i] = int(clamp(f * 255.0, 0, 255))
			if s > 9.0:
				map.terrain[i] = T.DEEP
			elif s > 3.0:
				map.terrain[i] = T.SHALLOW
			elif s > 0.0:
				map.terrain[i] = T.SAND
			else:
				map.terrain[i] = T.GRASS
			# Vulkan
			if vd < 9.0 + coast.get_noise_2d(x * 3, y * 3) * 3.0:
				map.terrain[i] = T.ROCK
	# Inseln
	_island(Vector2(104, 108), 5.0)
	_island(Vector2(118, 86), 3.0)
	# Wälder
	for y in n:
		for x in n:
			if _get_t(x, y) != T.GRASS:
				continue
			var vd := Vector2(x, y).distance_to(volcano)
			var f := forest.get_noise_2d(x, y) - 0.12
			if vd < 18:
				f += 0.25
			var edge := minf(x, y)
			if edge < 10:
				f += 0.25
			if f > 0.15:
				_set_t(x, y, T.FOREST)
	_blob(Vector2(96, 30), 2.0, T.ORE, 0.5)
	_ridge([Vector2(12, 34), Vector2(10, 46), Vector2(17, 58), Vector2(14, 68)], 5.0)
	_blob(Vector2(16, 40), 2.6, T.MARBLE, 0.5)
	_blob(Vector2(40, 10), 4.0, T.ROCK, 0.5)
	map.entry = Vector2i(0, 22)
	map.exit = Vector2i(70, 0)
	map.sea_entry = _find_edge_water()


# ---------------------------------------------------------------- Africa
func _gen_desert() -> void:
	map.tree_style = "palm"
	var dunes := _noise(0.03, 5, 21)
	var coast := _noise(0.025, 3, 22)
	var fert := _noise(0.05, 3, 23)
	var oasis := Vector2(46, 78)
	for y in n:
		for x in n:
			var i := map.idx(x, y)
			var d := dunes.get_noise_2d(x, y)
			map.terrain[i] = T.SAND if d > 0.18 else T.DRY
			map.fertility[i] = int(clamp((fert.get_noise_2d(x, y) * 0.3 + 0.15) * 255.0, 0, 255))
			# Küste im Norden (kleines y)
			var s := 12.0 - y + coast.get_noise_2d(x, y) * 8.0 + (x - 64) * 0.04
			if s > 4.0:
				map.terrain[i] = T.DEEP
			elif s > 0.0:
				map.terrain[i] = T.SHALLOW
			elif s > -3.0:
				map.terrain[i] = T.SAND
			# Oase
			var od := Vector2(x, y).distance_to(oasis) + coast.get_noise_2d(x * 2, y * 2) * 3.0
			if od < 6.0:
				map.terrain[i] = T.SHALLOW if od > 3.5 else T.DEEP
			elif od < 22.0:
				var bonus := int((1.0 - (od - 6.0) / 16.0) * 230.0)
				map.fertility[i] = mini(255, map.fertility[i] + bonus)
				if map.terrain[i] == T.SAND and od < 14:
					map.terrain[i] = T.DRY
	# Wadi von der Oase zum Meer
	var p := oasis + Vector2(4, -5)
	var dir := Vector2(0.35, -1).normalized()
	while p.y > 2:
		dir = (dir + Vector2(rng.randf_range(-0.25, 0.25), 0)).normalized()
		dir.y = minf(dir.y, -0.55)
		dir = dir.normalized()
		p += dir
		for ox in range(-1, 1):
			var x := int(p.x) + ox
			var y := int(p.y)
			if map.in_bounds(x, y) and _get_t(x, y) != T.DEEP:
				_set_t(x, y, T.SHALLOW)
		for oy in range(-7, 8):
			for ox in range(-7, 8):
				var x := int(p.x) + ox
				var y := int(p.y) + oy
				if not map.in_bounds(x, y):
					continue
				var dd := Vector2(ox, oy).length()
				if dd > 7:
					continue
				var i := map.idx(x, y)
				map.fertility[i] = mini(255, map.fertility[i] + int((1.0 - dd / 7.0) * 120))
				if map.terrain[i] == T.SAND and dd < 4:
					map.terrain[i] = T.DRY
	# Felsplateaus mit Erz und Marmor
	_ridge([Vector2(110, 58), Vector2(97, 68), Vector2(92, 82), Vector2(90, 100)], 7.0)
	_blob(Vector2(100, 74), 3.5, T.MARBLE, 0.5)
	_blob(Vector2(86, 98), 2.4, T.ORE, 0.6)
	_ridge([Vector2(10, 108), Vector2(20, 113), Vector2(34, 118)], 5.5)
	_blob(Vector2(24, 108), 2.5, T.MARBLE, 0.5)
	_blob(Vector2(118, 112), 4.0, T.ROCK, 0.5)
	_blob(Vector2(117, 110), 2.0, T.ORE, 0.5)
	# Palmenhaine an Wasser
	map.compute_water_distance()
	var palms := _noise(0.08, 2, 24)
	for y in n:
		for x in n:
			var t := _get_t(x, y)
			if t != T.DRY and t != T.SAND:
				continue
			var wd := map.water_dist[map.idx(x, y)]
			if wd > 0 and wd < 6 and palms.get_noise_2d(x, y) > 0.05 and rng.randf() < 0.75:
				_set_t(x, y, T.FOREST)
	map.entry = Vector2i(0, 96)
	map.exit = Vector2i(94, n - 1)
	map.sea_entry = _find_edge_water()


# ---------------------------------------------------------------- Helfer
func _blob(center: Vector2, radius: float, t: int, roughness: float) -> void:
	var fn := _noise(0.25, 2, int(center.x * 7 + center.y * 13))
	var r := int(radius * 1.6) + 2
	for y in range(int(center.y) - r, int(center.y) + r + 1):
		for x in range(int(center.x) - r, int(center.x) + r + 1):
			if not map.in_bounds(x, y):
				continue
			var d := Vector2(x, y).distance_to(center)
			if d < radius * (1.0 + fn.get_noise_2d(x, y) * roughness):
				var cur := _get_t(x, y)
				if cur != T.DEEP and cur != T.SHALLOW:
					_set_t(x, y, t)


## Gebirgszug: Felsgebiete entlang einer Linie, in der Mitte breiter
func _ridge(points: Array, radius: float) -> void:
	for k in points.size() - 1:
		var a: Vector2 = points[k]
		var b: Vector2 = points[k + 1]
		var steps := ceili(a.distance_to(b) / (radius * 0.6))
		for i in steps + 1:
			var t := (k + float(i) / steps) / (points.size() - 1)
			_blob(a.lerp(b, float(i) / steps), radius * (0.55 + 0.45 * sin(PI * t)), T.ROCK, 0.6)


func _island(center: Vector2, radius: float) -> void:
	var fn := _noise(0.2, 2, int(center.x))
	var r := int(radius) + 3
	for y in range(int(center.y) - r, int(center.y) + r + 1):
		for x in range(int(center.x) - r, int(center.x) + r + 1):
			if not map.in_bounds(x, y):
				continue
			var d := Vector2(x, y).distance_to(center) + fn.get_noise_2d(x, y) * 2.0
			if d < radius - 1.5:
				_set_t(x, y, T.FOREST if d < radius * 0.5 else T.GRASS)
			elif d < radius:
				_set_t(x, y, T.SAND)
			elif d < radius + 2.5 and _get_t(x, y) == T.DEEP:
				_set_t(x, y, T.SHALLOW)


func _find_edge_water() -> Vector2i:
	# Tiefes Wasser an der Kartenkante, möglichst mittig auf der längsten Wasserkante
	var best := Vector2i(-1, -1)
	var best_score := -1.0
	for k in n:
		for c: Vector2i in [Vector2i(k, n - 1), Vector2i(n - 1, k), Vector2i(k, 0), Vector2i(0, k)]:
			if _get_t(c.x, c.y) == T.DEEP:
				var score := 0.0
				for j in range(-6, 7):
					var cx := clampi(c.x + (j if c.y == 0 or c.y == n - 1 else 0), 0, n - 1)
					var cy := clampi(c.y + (j if c.x == 0 or c.x == n - 1 else 0), 0, n - 1)
					if _get_t(cx, cy) == T.DEEP:
						score += 1.0
				score += rng.randf() * 0.1
				if score > best_score:
					best_score = score
					best = c
	return best


func _cleanup() -> void:
	# Einzelne Wasserfelder ohne Nachbarn entfernen und flaches Wasser an tiefes angrenzen lassen
	for y in n:
		for x in n:
			var t := _get_t(x, y)
			if t == T.DEEP:
				for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var q := Vector2i(x, y) + o
					if map.in_bounds(q.x, q.y):
						var tq := _get_t(q.x, q.y)
						if tq != T.DEEP and tq != T.SHALLOW:
							_set_t(x, y, T.SHALLOW)
							break
	# Bäume setzen
	for y in n:
		for x in n:
			var i := map.idx(x, y)
			if map.terrain[i] == T.FOREST:
				map.trees[i] = 1 + rng.randi_range(0, 5)
			# Fruchtbarkeit auf Sand/Fels/Wasser ist 0
			var t := map.terrain[i]
			if t == T.SAND or t == T.ROCK or t == T.ORE or t == T.MARBLE or t == T.SHALLOW or t == T.DEEP:
				map.fertility[i] = 0


## Legt die Via vom Eingang zum Ausgang an: Dijkstra mit Abbiegekosten, damit die Straße
## wie eine echte Römerstraße in langen Geraden verläuft.
func _lay_via(a: Vector2i, b: Vector2i) -> void:
	a = _nearest_land(a)
	b = _nearest_land(b)
	map.entry = a
	map.exit = b
	const DIRS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
	var count := n * n * 4
	var dist := PackedFloat32Array()
	dist.resize(count)
	dist.fill(INF)
	var prev := PackedInt32Array()
	prev.resize(count)
	prev.fill(-1)
	var heap := MinHeap.new()
	for d in 4:
		var s := (a.y * n + a.x) * 4 + d
		dist[s] = 0.0
		heap.push(0.0, s)
	var goal := -1
	while not heap.is_empty():
		var cur: int = heap.pop()
		var cell := cur >> 2
		var cd := cur & 3
		var cx := cell % n
		var cy := cell / n
		if cx == b.x and cy == b.y:
			goal = cur
			break
		var base := dist[cur]
		for nd in 4:
			if nd == (cd + 2) % 4:
				continue
			var o: Vector2i = DIRS[nd]
			var nx := cx + o.x
			var ny := cy + o.y
			if nx < 0 or ny < 0 or nx >= n or ny >= n:
				continue
			var t := _get_t(nx, ny)
			if t == T.ROCK or t == T.ORE or t == T.MARBLE:
				continue
			var cost := 1.0 if map.is_flat(nx, ny) else 2.0
			if t == T.FOREST:
				cost = 2.5
			elif t == T.SHALLOW:
				cost = 14.0     # Brücke
			elif t == T.DEEP:
				cost = 30.0
			if nd != cd:
				cost += 8.0
			var ni := (ny * n + nx) * 4 + nd
			if base + cost < dist[ni]:
				dist[ni] = base + cost
				prev[ni] = cur
				heap.push(base + cost, ni)
	var node := goal
	while node >= 0:
		var cell := node >> 2
		map.roads[cell] = CityMap.ROAD
		map.trees[cell] = 0
		if map.terrain[cell] == T.FOREST:
			map.terrain[cell] = T.GRASS
		node = prev[node]


func _nearest_land(p: Vector2i) -> Vector2i:
	for r in range(0, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := p + Vector2i(dx, dy)
				if not map.in_bounds(q.x, q.y):
					continue
				if q.x != 0 and q.y != 0 and q.x != n - 1 and q.y != n - 1:
					continue
				var t := _get_t(q.x, q.y)
				if t == T.GRASS or t == T.DRY or t == T.SAND or t == T.MEADOW:
					return q
	return p
