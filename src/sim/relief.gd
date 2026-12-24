class_name Relief
extends RefCounted
## Höhen der Karte. Gespeichert wird je Feldecke eine Höhe in Einheiten (CityMap.heights, (size+1)²).
## Ebene Terrassen liegen STEPS Schritte übereinander. Dazwischen liegen Hänge, die unten und oben sanft auslaufen; wie
## breit sie sind, gibt das Rauschen des Geländes vor. Nachbarecken unterscheiden sich höchstens um einen Schritt,
## damit kein Hang verdeckt, was hinter ihm liegt.

const UNIT := 4                     ## Einheiten je Schritt
const STEPS := 3                    ## Schritte je Terrasse
const SHORE := 3                    ## so viele Felder am Wasser bleiben auf Wasserhöhe
const BAND := 0.45                  ## Anteil des Höhenwunsches, der zum Hang wird; der Rest bleibt eben
const EDGE := 3                     ## Felder, um die das Weichzeichnen in ebenes Land hineinreicht

const T := CityMap.Terrain


## wish: gewünschte Höhe in Terrassen, als Funktion (x, y) -> float
static func build(m: CityMap, wish: Callable) -> void:
	var n := m.size
	var w := n + 1
	var level := PackedFloat32Array()
	level.resize(n * n)
	for y in n:
		for x in n:
			level[y * n + x] = clampf(wish.call(x, y), 0.0, 6.0)
	_level_rocks(m, level)
	# Ecken übernehmen den niedrigsten der angrenzenden Wünsche, Ufer liegen unten
	var h := PackedFloat32Array()
	h.resize(w * w)
	for y in w:
		for x in w:
			var low := 255.0
			for o in 4:
				var i := clampi(y - o / 2, 0, n - 1) * n + clampi(x - o % 2, 0, n - 1)
				low = minf(low, 0.0 if m.water_dist[i] <= SHORE + EDGE else _terrace(level[i]) * STEPS * UNIT)
			h[y * w + x] = low
	_limit(h, w, UNIT)
	h = _blur(h, w, EDGE)
	# Berge wachsen im Inneren der Felsgebiete weiter; ihr Fuß bleibt eben, dort wird gebaut
	var depth := _rock_depth(m)
	for i in w * w:
		h[i] = minf(h[i] + depth[i], 250.0)
	_limit(h, w, UNIT)
	m.heights = _rounded(h)


## Ebene Stufen mit weich geschwungenen Hängen dazwischen
static func _terrace(v: float) -> float:
	var base := floorf(v)
	return base + smoothstep(1.0 - BAND, 1.0, v - base)


## Spielstände vor den weichen Hängen: gerade Rampen in ganzen Schritten. Rundet sie ab, ohne Bebautes, Fels, Wasser
## oder gestaltete Flächen zu bewegen.
static func refine(m: CityMap) -> void:
	const PASSES := 6
	var n := m.size
	var w := n + 1
	var h := PackedFloat32Array()
	h.resize(w * w)
	for i in w * w:
		h[i] = m.heights[i]
	var fixed := PackedByteArray()
	fixed.resize(w * w)
	for y in n:
		for x in n:
			var i := y * n + x
			if m.occupant[i] != 0 or m.roads[i] != 0 or m.aqueducts[i] != 0 or m.barriers[i] != 0 or m.pools[i] != 0 or m.paving[i] != 0 or m.is_rock(x, y) or m.is_water(x, y):
				for c in [0, 1, w, w + 1]:
					fixed[y * w + x + c] = 1
	for step in PASSES:
		var soft := _blur(h, w, 1)
		for i in w * w:
			if fixed[i] == 0:
				h[i] = soft[i]
	# Das Mitteln hält die Steigung nicht überall ein, wo Festes angrenzt. Dort bleibt es bei der alten Rampe.
	var out := _rounded(h)
	var bad := true
	while bad:
		bad = false
		for y in w:
			for x in w:
				var i := y * w + x
				for j: int in [i - 1 if x > 0 else i, i - w if y > 0 else i]:
					if absi(out[i] - out[j]) > UNIT:
						bad = bad or out[i] != m.heights[i] or out[j] != m.heights[j]
						out[i] = m.heights[i]
						out[j] = m.heights[j]
	m.heights = out


## Höhen zum Beleuchten, über zwei Felder geglättet
static func softened(heights: PackedByteArray, w: int) -> PackedFloat32Array:
	var h := PackedFloat32Array()
	h.resize(w * w)
	for i in w * w:
		h[i] = heights[i]
	return _blur(h, w, 2)


static func _rounded(h: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(h.size())
	for i in h.size():
		out[i] = roundi(h[i])
	return out


## Mittelt passes-mal mit den Nachbarn (Gewichte 1-2-1 in beide Richtungen); reicht passes Felder weit.
static func _blur(src: PackedFloat32Array, w: int, passes: int) -> PackedFloat32Array:
	var h := src.duplicate()
	for step in passes:
		for stride: int in [1, w]:
			var old := h.duplicate()
			for i in w * w:
				var at := i % w if stride == 1 else i / w
				h[i] = (old[i if at == 0 else i - stride] + 2.0 * old[i] + old[i if at == w - 1 else i + stride]) * 0.25
	return h


## Felsgebiet samt Umland auf eine gemeinsame Terrasse legen
static func _level_rocks(m: CityMap, level: PackedFloat32Array) -> void:
	const APRON := 4 + EDGE
	const FADE := 6                    ## Felder, auf denen das Umland in den eigenen Wunsch übergeht
	var n := m.size
	var seen := PackedByteArray()
	seen.resize(n * n)
	var near := PackedFloat32Array()   # Abstand zum Fels
	near.resize(n * n)
	near.fill(1000.0)
	var common := PackedFloat32Array() # Höhe des nächsten Felsgebiets
	common.resize(n * n)
	for start in n * n:
		if seen[start] != 0 or not m.is_rock(start % n, start / n):
			continue
		var cells: Array[int] = [start]
		seen[start] = 1
		var sum := 0.0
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
		for i in cells:
			near[i] = 0.0
			common[i] = floorf(sum / cells.size() + 0.3)
	for turn in 2:
		for k in n * n:
			var i := k if turn == 0 else n * n - 1 - k
			var s := 1 if turn == 0 else -1
			for o: Vector3 in [Vector3(-s, 0, 1), Vector3(0, -s, 1), Vector3(-s, -s, 1.414), Vector3(s, -s, 1.414)]:
				var x := i % n + int(o.x)
				var y := i / n + int(o.y)
				if m.in_bounds(x, y) and near[y * n + x] + o.z < near[i]:
					near[i] = near[y * n + x] + o.z
					common[i] = common[y * n + x]
	for i in n * n:
		level[i] = lerpf(common[i], level[i], smoothstep(APRON, APRON + FADE, near[i]))


## Zusätzliche Höhe im Felsgebiet, je Ecke: am Rand 0, erst flach, dann steiler ansteigend
static func _rock_depth(m: CityMap) -> PackedFloat32Array:
	var n := m.size
	var w := n + 1
	var d := PackedFloat32Array()
	d.resize(w * w)
	for y in w:
		for x in w:
			var inside := true
			for o in 4:
				inside = inside and m.is_rock(clampi(x - o % 2, 0, n - 1), clampi(y - o / 2, 0, n - 1))
			d[y * w + x] = 60.0 if inside else 0.0
	_limit(d, w, 1.0)
	for i in w * w:
		d[i] = d[i] * d[i] / (d[i] + 1.5) * UNIT
	var soft := _blur(d, w, 2)
	for i in w * w:
		soft[i] = minf(soft[i], d[i] * 2.0)    # der Fuß bleibt unten
	return soft


## Senkt Ecken, bis Nachbarn höchstens most auseinanderliegen. Über Eck gilt der längere Weg, damit Kuppen rund werden.
static func _limit(h: PackedFloat32Array, w: int, most: float) -> void:
	var slant := most * 1.414
	for y in w:
		for x in w:
			var i := y * w + x
			if x > 0:
				h[i] = minf(h[i], h[i - 1] + most)
			if y > 0:
				h[i] = minf(h[i], h[i - w] + most)
				if x > 0:
					h[i] = minf(h[i], h[i - w - 1] + slant)
				if x < w - 1:
					h[i] = minf(h[i], h[i - w + 1] + slant)
	for y in range(w - 1, -1, -1):
		for x in range(w - 1, -1, -1):
			var i := y * w + x
			if x < w - 1:
				h[i] = minf(h[i], h[i + 1] + most)
			if y < w - 1:
				h[i] = minf(h[i], h[i + w] + most)
				if x < w - 1:
					h[i] = minf(h[i], h[i + w + 1] + slant)
				if x > 0:
					h[i] = minf(h[i], h[i + w - 1] + slant)
