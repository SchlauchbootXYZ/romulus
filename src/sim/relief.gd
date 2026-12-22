class_name Relief
extends RefCounted
## Höhenstufen der Karte. Gespeichert wird je Feldecke eine Höhe in Schritten (CityMap.heights, (size+1)²).
## Ebene Terrassen liegen STEPS Schritte übereinander, dazwischen zieht sich ein ebenso breiter Hang. Nachbarecken
## unterscheiden sich höchstens um einen Schritt, damit kein Hang verdeckt, was hinter ihm liegt.

const STEPS := 3                    ## Schritte (und Felder Hangbreite) je Terrasse
const SHORE := 3                    ## so viele Felder am Wasser bleiben auf Wasserhöhe

const T := CityMap.Terrain


## wish: gewünschte Höhe in Terrassen, als Funktion (x, y) -> float
static func build(m: CityMap, wish: Callable) -> void:
	var n := m.size
	var w := n + 1
	var level := PackedByteArray()
	level.resize(n * n)
	for y in n:
		for x in n:
			level[y * n + x] = clampi(int(wish.call(x, y)), 0, 6)
	_level_rocks(m, level)
	# Ecken übernehmen die niedrigste der angrenzenden Terrassen, Ufer liegen unten
	var h := PackedByteArray()
	h.resize(w * w)
	for y in w:
		for x in w:
			var low := 255
			for o in 4:
				var tx := clampi(x - o % 2, 0, n - 1)
				var ty := clampi(y - o / 2, 0, n - 1)
				var i := ty * n + tx
				low = mini(low, 0 if m.water_dist[i] <= SHORE else level[i] * STEPS)
			h[y * w + x] = low
	_soften(h, w)
	# Berge wachsen im Inneren der Felsgebiete weiter; ihr Fuß bleibt eben, dort wird gebaut
	var depth := _rock_depth(m)
	for i in w * w:
		h[i] = mini(h[i] + depth[i], 250)
	_soften(h, w)
	m.heights = h


## Felsgebiet samt Umland auf eine gemeinsame Terrasse legen
static func _level_rocks(m: CityMap, level: PackedByteArray) -> void:
	const APRON := 4
	var n := m.size
	var seen := PackedByteArray()
	seen.resize(n * n)
	for start in n * n:
		if seen[start] != 0 or not m.is_rock(start % n, start / n):
			continue
		var cells: Array[int] = [start]
		seen[start] = 1
		var sum := 0
		var head := 0
		while head < cells.size():
			var i := cells[head]
			head += 1
			sum += level[i]
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
				var x := i % n + d.x
				var y := i / n + d.y
				if m.in_bounds(x, y) and seen[y * n + x] == 0 and m.is_rock(x, y):
					seen[y * n + x] = 1
					cells.append(y * n + x)
		var common := roundi(float(sum) / cells.size())
		for i in cells:
			for y in range(maxi(0, i / n - APRON), mini(n, i / n + APRON + 1)):
				for x in range(maxi(0, i % n - APRON), mini(n, i % n + APRON + 1)):
					level[y * n + x] = common


## Schritte bis zum Rand des Felsgebiets, je Ecke; außerhalb und am Rand 0
static func _rock_depth(m: CityMap) -> PackedByteArray:
	var n := m.size
	var w := n + 1
	var d := PackedByteArray()
	d.resize(w * w)
	for y in w:
		for x in w:
			var inside := true
			for o in 4:
				inside = inside and m.is_rock(clampi(x - o % 2, 0, n - 1), clampi(y - o / 2, 0, n - 1))
			d[y * w + x] = 60 if inside else 0
	_soften(d, w)
	return d


## Senkt Ecken, bis Nachbarn höchstens einen Schritt auseinanderliegen.
static func _soften(h: PackedByteArray, w: int) -> void:
	for y in w:
		for x in w:
			var i := y * w + x
			if x > 0:
				h[i] = mini(h[i], h[i - 1] + 1)
			if y > 0:
				h[i] = mini(h[i], h[i - w] + 1)
	for y in range(w - 1, -1, -1):
		for x in range(w - 1, -1, -1):
			var i := y * w + x
			if x < w - 1:
				h[i] = mini(h[i], h[i + 1] + 1)
			if y < w - 1:
				h[i] = mini(h[i], h[i + w] + 1)
