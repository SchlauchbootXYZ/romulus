class_name TerrainLayer
extends Node2D
## Zeichnet den Boden der Karte mit einem Shader auf ein Netz mit einer Ecke je Feldecke; der Shader hebt sie an.

## Reihenfolge wie im Shader; erzeugt von tools/art/ground.py
const GROUND_LAYERS := ["grass", "meadow", "forest", "rock", "sand", "dry", "bed", "earth", "paving"]
const MARGIN := 26

var city_map: CityMap
var data_image: Image
var data_tex: ImageTexture
var _near_image: Image             ## siehe near_map im Shader
var _near_tex: ImageTexture
var material_ref: ShaderMaterial
var _poly: MeshInstance2D
var _canvas: SubViewport           ## Boden in geringerer Auflösung, siehe _follow
var _scale := 1.0
var _canvas_picture: Sprite2D
var _mask_a_tex: ImageTexture
var _mask_b_tex: ImageTexture
var _mask_c_tex: ImageTexture

const MASK_SCALE := 4
var _reach_tex: ImageTexture
var _overlay_dirty := false
var _fine_ground := false
const TRAIL_SCALE := 4
var _trail_tex: ImageTexture
var _trails_dirty := false
var _trail_task := -1
var _soil := PackedByteArray()     ## Fruchtbarkeit für die Darstellung, siehe soil_field
var _lots := PackedByteArray()     ## 4 = bebaut, 5 = Grünanlage (für den Boden unter und um Gebäude)


func setup(m: CityMap) -> void:
	city_map = m
	process_priority = 1000            # nach der Kamera
	set_process(false)
	var n := m.size
	_lots.resize(n * n)
	data_image = Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			_write_pixel(x, y)
	data_tex = ImageTexture.create_from_image(data_image)
	_near_image = Image.create(n, n, false, Image.FORMAT_R8)
	_mark_near(Rect2i(0, 0, n, n))
	_near_tex = ImageTexture.create_from_image(_near_image)

	var shader: Shader = Settings.shader("res://src/view/terrain.gdshader")
	material_ref = ShaderMaterial.new()
	material_ref.shader = shader
	material_ref.set_shader_parameter("map_data", data_tex)
	material_ref.set_shader_parameter("near_map", _near_tex)
	_load_ground()
	material_ref.set_shader_parameter("noise_tex", load("res://assets/textures/noise.png"))
	material_ref.set_shader_parameter("water_tex", load("res://assets/textures/water.png"))
	material_ref.set_shader_parameter("flow_map", ImageTexture.create_from_image(flow_image(m)))
	material_ref.set_shader_parameter("map_size", float(n))
	_soil = soil_field(m)
	update_heights()
	material_ref.set_shader_parameter("rise", Defs.RISE)
	rebuild_masks()
	_show_trails(trail_field(n, m.terrain, m.roads, m.trees, _lots))

	if _poly:
		_poly.queue_free()
	_poly = MeshInstance2D.new()
	_poly.mesh = _grid(n)
	_poly.material = material_ref
	add_child(_poly)


## Böden der Grafikstufe: für Ultra feiner, ohne eingemaltes Licht und mit Formbildern
func _load_ground() -> void:
	var fine := Settings.quality == Settings.Quality.ULTRA
	if material_ref.get_shader_parameter("ground") and fine == _fine_ground:
		return
	_fine_ground = fine
	material_ref.set_shader_parameter("ground", _stack("res://assets/hd/ground_%s.webp" if fine else "res://assets/textures/ground_%s.webp"))
	material_ref.set_shader_parameter("ground_form", _stack("res://assets/hd/ground_%s_f.webp") if fine else null)


static func _stack(path: String) -> Texture2DArray:
	var images: Array[Image] = []
	for layer: String in GROUND_LAYERS:
		images.append((load(path % layer) as Texture2D).get_image())
	var arr := Texture2DArray.new()
	arr.create_from_images(images)
	return arr


func update_heights() -> void:
	var n := city_map.size
	material_ref.set_shader_parameter("height_map", ImageTexture.create_from_image(Image.create_from_data(n + 1, n + 1, false, Image.FORMAT_R8, city_map.heights)))
	# geglättet für das Licht: Die feinen Stufen und Knicke der Höhen wären sonst als Kanten zu sehen
	var soft := Relief.softened(city_map.heights, n + 1)
	var img := Image.create_from_data(n + 1, n + 1, false, Image.FORMAT_RF, soft.to_byte_array())
	img.convert(Image.FORMAT_RH)
	material_ref.set_shader_parameter("soft_map", ImageTexture.create_from_image(img))


## Netz über Karte und Rand in Blickfeldern, flach; die Höhe kommt im Shader dazu
static func _grid(n: int) -> ArrayMesh:
	var w := n + 2 * MARGIN + 1
	var points := PackedVector2Array()
	points.resize(w * w)
	var index := PackedInt32Array()
	index.resize((w - 1) * (w - 1) * 6)
	var k := 0
	for y in w:
		for x in w:
			var i := y * w + x
			points[i] = Defs.flat_iso(Vector2(x - MARGIN, y - MARGIN))
			if x < w - 1 and y < w - 1:
				for o in [0, 1, w, w, 1, w + 1]:
					index[k] = i + o
					k += 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	return mesh


func _write_pixel(x: int, y: int) -> void:
	var i := city_map.idx(x, y)
	var a := data_image.get_pixel(x, y).a8 if data_image else 0
	# R: Geländetyp + 16 × Pflastermuster; B: Weg (1–3), bebaut (4), Grünanlage (5), Wasserbecken (6), +8 = Kanal unter dem Weg
	var use := city_map.roads[i] if city_map.roads[i] != 0 else _lots[i]
	if city_map.pools[i] != 0:
		use = 6 if city_map.roads[i] == 0 else city_map.roads[i] + 8
	data_image.set_pixel(x, y, Color8(city_map.terrain[i] + 16 * city_map.paving[i], city_map.fertility[i], use, a))


## Kennzeichnet Felder, auf oder neben denen etwas liegt, das der Boden zeichnen muss.
func _mark_near(r: Rect2i) -> void:
	var n := city_map.size
	for y in range(maxi(r.position.y, 0), mini(r.end.y, n)):
		for x in range(maxi(r.position.x, 0), mini(r.end.x, n)):
			var near := false
			for qy in range(maxi(y - 1, 0), mini(y + 2, n)):
				for qx in range(maxi(x - 1, 0), mini(x + 2, n)):
					var i := qy * n + qx
					near = near or city_map.roads[i] != 0 or _lots[i] != 0 or city_map.pools[i] != 0 or city_map.paving[i] != 0
			_near_image.set_pixel(x, y, Color.WHITE if near else Color.BLACK)


## Fruchtbarkeit, über Wasser, Sand und Fels hinweg von den Nachbarn ergänzt. Dort ist sie 0, und weichgezeichnet
## sähen gerade die besten Böden am Ufer karg aus.
static func soil_field(m: CityMap) -> PackedByteArray:
	const REACH := 3
	var n := m.size
	var out := m.fertility.duplicate()
	var open := {}                     # Felder, die noch keinen Wert haben
	for i in n * n:
		if m.terrain[i] == CityMap.Terrain.SAND or m.is_rock(i % n, i / n) or m.is_water(i % n, i / n):
			open[i] = true
	for step in REACH:
		var found := {}
		for i: int in open:
			var sum := 0
			var count := 0
			for d: Vector2i in AROUND:
				var q := Vector2i(i % n, i / n) + d
				if m.in_bounds(q.x, q.y) and not open.has(q.y * n + q.x):
					sum += out[q.y * n + q.x]
					count += 1
			if count > 0:
				found[i] = sum / count
		for i: int in found:
			out[i] = found[i]
			open.erase(i)
	return out


## Baut die weich interpolierten Gewichtsfelder für die Geländeübergänge neu auf.
func rebuild_masks() -> void:
	var T := CityMap.Terrain
	var n := city_map.size
	var a := PackedByteArray()
	var b := PackedByteArray()
	a.resize(n * n * 4)
	b.resize(n * n * 4)
	for i in n * n:
		var t := city_map.terrain[i]
		var water := t == T.SHALLOW or t == T.DEEP
		var rock := t == T.ROCK or t == T.ORE or t == T.MARBLE
		var forest := t == T.FOREST or city_map.trees[i] > 0
		a[i * 4] = 255 if water else 0
		a[i * 4 + 2] = 255 if t == T.SAND else 0
		a[i * 4 + 3] = 255 if forest else 0
		b[i * 4] = 255 if rock else 0
		b[i * 4 + 1] = 255 if t == T.DRY else 0
		b[i * 4 + 2] = _soil[i]
		b[i * 4 + 3] = 128 + (127 if t == T.MARBLE else 0) - (128 if t == T.ORE else 0)
	a = _blur(a, n)
	b = _blur(b, n)
	var depth := _water_depth()
	for y in n:
		for x in n:
			var i := y * n + x
			a[i * 4 + 1] = depth[i * 4]
			# Schmale Bäche behalten ihre Breite, schräge Nachbarn verbinden sich
			if city_map.is_water(x, y):
				a[i * 4] = maxi(a[i * 4], 172)
			elif x > 0 and y > 0 and x < n - 1 and y < n - 1 and (
					city_map.is_water(x - 1, y) and (city_map.is_water(x, y - 1) or city_map.is_water(x, y + 1))
					or city_map.is_water(x + 1, y) and (city_map.is_water(x, y - 1) or city_map.is_water(x, y + 1))):
				a[i * 4] = maxi(a[i * 4], 118)
	var open := PackedByteArray()
	open.resize(n * n)
	for i in n * n:
		open[i] = depth[i * 4 + 1]
	var img_c := Image.create_from_data(n, n, false, Image.FORMAT_R8, open)
	var img_a := Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, a)
	var img_b := Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, b)
	img_a.resize(n * MASK_SCALE, n * MASK_SCALE, Image.INTERPOLATE_CUBIC)
	img_b.resize(n * MASK_SCALE, n * MASK_SCALE, Image.INTERPOLATE_CUBIC)
	if _mask_a_tex == null:
		_mask_c_tex = ImageTexture.create_from_image(img_c)
		material_ref.set_shader_parameter("mask_c", _mask_c_tex)
		_mask_a_tex = ImageTexture.create_from_image(img_a)
		_mask_b_tex = ImageTexture.create_from_image(img_b)
		material_ref.set_shader_parameter("mask_a", _mask_a_tex)
		material_ref.set_shader_parameter("mask_b", _mask_b_tex)
	else:
		_mask_a_tex.update(img_a)
		_mask_b_tex.update(img_b)
		_mask_c_tex.update(img_c)


## Bäche sind oft nur über Eck verbunden, darum zählen alle acht Nachbarn
const AROUND: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1), Vector2i(1, -1)]


## Strömung je Feld (RG, 128 = still). Flüsse münden ins offene Meer; gibt es keines, verlassen sie die Karte am
## tiefsten Rand (größtes x + y). Das Gefälle ist der Weg durchs Wasser bis dorthin.
static func flow_image(m: CityMap) -> Image:
	var n := m.size
	var total := n * n
	var way := PackedFloat32Array()
	way.resize(total)
	way.fill(-1.0)
	var queue := PackedInt32Array()
	for start in _river_mouths(m):
		way[start] = 0.0
		queue.append(start)
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		for d: Vector2i in AROUND:
			var q := Vector2i(i % n, i / n) + d
			if m.in_bounds(q.x, q.y) and m.is_water(q.x, q.y) and way[q.y * n + q.x] < 0.0:
				way[q.y * n + q.x] = way[i] + 1.0
				queue.append(q.y * n + q.x)
	# Wellenfronten glätten, sonst strömt das Wasser im Zickzack
	for pass_no in 6:
		var old := way.duplicate()
		for i in queue:
			var sum := 0.0
			var count := 0.0
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var x := i % n + dx
					var y := i / n + dy
					if m.in_bounds(x, y) and old[y * n + x] >= 0.0:
						sum += old[y * n + x]
						count += 1.0
			way[i] = sum / count
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color8(128, 128, 0))
	var flow := {}
	for i in queue:
		var x := i % n
		var y := i / n
		var g := Vector2.ZERO
		for d: Vector2i in AROUND:
			if m.in_bounds(x + d.x, y + d.y) and way[(y + d.y) * n + x + d.x] >= 0.0:
				g += Vector2(d) / d.length_squared() * (way[i] - way[(y + d.y) * n + x + d.x])
		flow[Vector2i(x, y)] = g.normalized()
	# auf das Ufer verlängern, damit die Interpolation am Rand nicht gegen null läuft
	for y in n:
		for x in n:
			var g := Vector2.ZERO
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					g += flow.get(Vector2i(x + dx, y + dy), Vector2.ZERO) * (4.0 if dx == 0 and dy == 0 else 1.0)
			if g.length() > 0.1:
				g = g.normalized()
				img.set_pixel(x, y, Color8(roundi(128 + g.x * 127), roundi(128 + g.y * 127), 255))
	return img


static func _river_mouths(m: CityMap) -> Array:
	var n := m.size
	var open := []
	var border := []
	for y in n:
		for x in n:
			if not m.is_water(x, y):
				continue
			var wide := x > 5 and y > 5 and x < n - 6 and y < n - 6
			for o: Vector2i in [Vector2i(6, 0), Vector2i(-6, 0), Vector2i(0, 6), Vector2i(0, -6)]:
				wide = wide and m.is_water(x + o.x, y + o.y)
			if wide:
				open.append(y * n + x)
			elif x == 0 or y == 0 or x == n - 1 or y == n - 1:
				border.append(y * n + x)
	if open.size() > 200:
		return open
	border.sort_custom(func(a: int, b: int) -> bool: return a % n + a / n > b % n + b / n)
	var mouth: Vector2i = Vector2i(border[0] % n, border[0] / n) if not border.is_empty() else Vector2i.ZERO
	return border.filter(func(i: int) -> bool: return Vector2(mouth).distance_to(Vector2(i % n, i / n)) < 14.0)


## Kanal 0: Tiefe nach Abstand vom Ufer, Kanal 1: offenes Wasser (Meer oder See statt Fluss). Beide weich.
func _water_depth() -> PackedByteArray:
	const FAR := 90
	const SEA_WIDTH := 58      ## breiter ist kein Fluss
	var sea := PackedInt32Array()
	var n := city_map.size
	var dist := PackedInt32Array()
	dist.resize(n * n)
	for i in n * n:
		var t := city_map.terrain[i]
		dist[i] = FAR if t == CityMap.Terrain.SHALLOW or t == CityMap.Terrain.DEEP else 0
	# Abstand in Zehntelfeldern: ein Durchlauf vorwärts, einer rückwärts
	for pass_no in 2:
		var s := 1 if pass_no == 0 else -1
		for k in n * n:
			var i := k if s == 1 else n * n - 1 - k
			if dist[i] == 0:
				continue
			var x := i % n
			var y := i / n
			for o: Vector3i in [Vector3i(-s, 0, 10), Vector3i(0, -s, 10), Vector3i(-s, -s, 14), Vector3i(s, -s, 14)]:
				var qx := x + o.x
				var qy := y + o.y
				if qx >= 0 and qy >= 0 and qx < n and qy < n:
					dist[i] = mini(dist[i], dist[qy * n + qx] + o.z)
	var out := PackedByteArray()
	out.resize(n * n * 4)
	for y in n:
		for x in n:
			var i := y * n + x
			out[i * 4] = clampi((dist[i] - 10) * 255 / 80, 0, 255) if dist[i] > 0 else 0
			if dist[i] >= SEA_WIDTH:
				sea.append(i)
				out[i * 4 + 1] = 255
	# vom offenen Wasser aus bis an die Ufer, aber nicht weit in Flüsse hinein
	for step in 40:
		var next := PackedInt32Array()
		for i in sea:
			for o in [-1, 1, -n, n]:
				var q: int = i + o
				if q >= 0 and q < n * n and absi(q % n - i % n) <= 1 and out[q * 4 + 1] == 0:
					out[q * 4 + 1] = 255
					if dist[q] >= 15 or dist[q] > 0 and step < 3:
						next.append(q)
		sea = next
	return _blur(_blur(out, n), n)


## Leichter 3×3-Weichzeichner (Gewichte 4-2-1), damit die Konturen rund werden.
static func _blur(src: PackedByteArray, n: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(src.size())
	for y in n:
		var y0 := maxi(y - 1, 0) * n
		var y1 := y * n
		var y2 := mini(y + 1, n - 1) * n
		for x in n:
			var x0 := maxi(x - 1, 0)
			var x2 := mini(x + 1, n - 1)
			for c in 4:
				var v := src[(y1 + x) * 4 + c] * 4
				v += (src[(y0 + x) * 4 + c] + src[(y2 + x) * 4 + c] + src[(y1 + x0) * 4 + c] + src[(y1 + x2) * 4 + c]) * 2
				v += src[(y0 + x0) * 4 + c] + src[(y0 + x2) * 4 + c] + src[(y2 + x0) * 4 + c] + src[(y2 + x2) * 4 + c]
				out[(y1 + x) * 4 + c] = v / 16
	return out


## Merkt sich die Grundfläche eines Gebäudes; kind 0 gibt sie wieder frei.
func set_lot(rect: Rect2i, kind: int) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			_lots[city_map.idx(x, y)] = kind
	refresh_tiles(rect)


## Nach Änderungen an Gelände oder Straßen aufrufen
func refresh_tiles(rect: Rect2i) -> void:
	var r := rect.intersection(Rect2i(0, 0, city_map.size, city_map.size))
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			_write_pixel(x, y)
	data_tex.update(data_image)
	_mark_near(r.grow(1))
	_near_tex.update(_near_image)
	_trails_changed()


func refresh_all() -> void:
	refresh_tiles(Rect2i(0, 0, city_map.size, city_map.size))


## Einzugsgebiet des ausgewählten Gebäudes (siehe City.reach_of); kind "" blendet es aus
func set_reach(kind: String, field: PackedByteArray) -> void:
	var mode := ["", "service", "good", "bad"].find(kind)
	if mode > 0:
		var img := Image.create_from_data(city_map.size, city_map.size, false, Image.FORMAT_R8, field)
		if _reach_tex == null:
			_reach_tex = ImageTexture.create_from_image(img)
			material_ref.set_shader_parameter("reach_map", _reach_tex)
		else:
			_reach_tex.update(img)
	material_ref.set_shader_parameter("reach_mode", mode)


func set_wet(wet: float, rain: float) -> void:
	material_ref.set_shader_parameter("wet", wet)
	material_ref.set_shader_parameter("rain", rain)


## Nähe zum Wasser, weich ausgeblendet: dort steht der Morgennebel am dichtesten
func damp_map() -> ImageTexture:
	var n := city_map.size
	var img := Image.create(n, n, false, Image.FORMAT_R8)
	for y in n:
		for x in n:
			if city_map.is_water(x, y):
				img.set_pixel(x, y, Color.WHITE)
	img.resize(n / 6, n / 6, Image.INTERPOLATE_TRILINEAR)
	img.resize(n * 2, n * 2, Image.INTERPOLATE_CUBIC)
	return ImageTexture.create_from_image(img)


# ================================================================ Trampelpfade
## Die Trampelpfade hängen von Wegen und Gebäuden ab. Gerechnet wird im Hintergrund, damit das Bauen nicht stockt;
## Änderungen, die währenddessen eintreffen, lösen danach einen weiteren Durchlauf aus.
func _trails_changed() -> void:
	_trails_dirty = true
	if _trail_task < 0 and is_inside_tree():
		_start_trails.call_deferred()


func _start_trails() -> void:
	if not _trails_dirty or _trail_task >= 0 or not is_inside_tree():
		return
	_trails_dirty = false
	var job := trail_field.bind(city_map.size, city_map.terrain.duplicate(), city_map.roads.duplicate(), city_map.trees.duplicate(), _lots.duplicate())
	_trail_task = WorkerThreadPool.add_task(func() -> void: _trails_done.call_deferred(job.call()))


func _trails_done(field: PackedByteArray) -> void:
	if _trail_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_trail_task)
		_trail_task = -1
	_show_trails(field)
	if _trails_dirty:
		_start_trails()


func _exit_tree() -> void:
	if _trail_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_trail_task)
		_trail_task = -1


func _show_trails(field: PackedByteArray) -> void:
	var n := city_map.size * TRAIL_SCALE
	var img := Image.create_from_data(n, n, false, Image.FORMAT_R8, field)
	if _trail_tex == null:
		_trail_tex = ImageTexture.create_from_image(img)
		material_ref.set_shader_parameter("trail_map", _trail_tex)
	else:
		_trail_tex.update(img)


## Wo Leute abkürzen: über Ecken, an denen eine Straße abbiegt, quer über schmale Wiesen zwischen zwei Wegen
## oder Häusern und hinunter zum Wasser. Ergebnis: Abnutzung 0..255 in TRAIL_SCALE-facher Auflösung.
static func trail_field(n: int, terrain: PackedByteArray, roads: PackedByteArray, trees: PackedByteArray, lots: PackedByteArray) -> PackedByteArray:
	const LONGEST := 7
	var out := PackedByteArray()
	out.resize(n * n * TRAIL_SCALE * TRAIL_SCALE)
	# 0 Wiese, 1 begehbares Ziel (Weg, Haus), 2 Wasser, 3 Hindernis
	var kind := PackedByteArray()
	kind.resize(n * n)
	for i in n * n:
		var t := terrain[i]
		if roads[i] != 0 or lots[i] == 4:
			kind[i] = 1
		elif t == CityMap.Terrain.SHALLOW or t == CityMap.Terrain.DEEP:
			kind[i] = 2
		elif trees[i] > 0 or lots[i] != 0 or t == CityMap.Terrain.ROCK or t == CityMap.Terrain.ORE or t == CityMap.Terrain.MARBLE:
			kind[i] = 3
	for y in range(1, n - 1):
		for x in range(1, n - 1):
			var i := y * n + x
			if kind[i] != 0:
				continue
			var mid := Vector2(x + 0.5, y + 0.5)
			for k in 4:
				var a: Vector2i = Walker.DIRS[k]
				var b: Vector2i = Walker.DIRS[(k + 1) % 4]
				if roads[i + a.x + a.y * n] != 0 and roads[i + b.x + b.y * n] != 0 and ObjectLayer._rand(x, y, 200 + k) < 0.6:
					_tread(out, n, mid + Vector2(a) * 0.55 - Vector2(b) * 0.25, mid + Vector2(b) * 0.55 - Vector2(a) * 0.25, 0.10, i)
			for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var step := d.x + d.y * n
				if kind[i - step] not in [1, 2]:
					continue
				var length := 1
				while length <= LONGEST and x + d.x * length < n and y + d.y * length < n and kind[i + step * length] == 0:
					length += 1
				if length > LONGEST or x + d.x * length >= n or y + d.y * length >= n:
					continue
				var ends := [kind[i - step], kind[i + step * length]]
				# zwischen Haus oder Weg und Wasser, oder zwischen zweien davon
				if 3 in ends or ends == [2, 2] or length < 2 or ObjectLayer._rand(x, y, 210 + d.x) > (0.16 if 2 in ends else 0.13):
					continue
				_tread(out, n, mid - Vector2(d) * 0.6, mid + Vector2(d) * (length - 0.4), 0.42, i)
	return out


## Tritt eine leicht geschwungene Spur von a nach b in das Feld.
static func _tread(out: PackedByteArray, n: int, a: Vector2, b: Vector2, bend: float, seed_value: int) -> void:
	var size := n * TRAIL_SCALE
	var side := (b - a).normalized().orthogonal()
	var wave := float(seed_value % 17) * 0.37
	var steps := maxi(4, int(a.distance_to(b) * TRAIL_SCALE * 1.6))
	for s in steps + 1:
		var t := float(s) / steps
		var p := (a.lerp(b, t) + side * bend * sin(t * PI) * sin(wave + t * 4.0)) * TRAIL_SCALE - Vector2(0.5, 0.5)
		var c := Vector2i(p.round())
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var q := c + Vector2i(dx, dy)
				if q.x >= 0 and q.y >= 0 and q.x < size and q.y < size:
					var w := clampf(1.25 - Vector2(q).distance_to(p) * 0.85, 0.0, 1.0)
					out[q.y * size + q.x] = maxi(out[q.y * size + q.x], int(w * 235.0))


## Übernimmt die Grafikstufe; alle Werte des Werkstoffs bleiben beim Tausch des Shaders erhalten.
func apply_quality() -> void:
	material_ref.shader = Settings.shader("res://src/view/terrain.gdshader")
	_load_ground()
	_scale = [0.5, 0.75, 1.0, 1.0][Settings.quality]
	var coarse := _scale < 1.0
	set_process(coarse)
	if coarse == (_canvas != null):
		return
	if coarse:
		_canvas = SubViewport.new()
		_canvas.disable_3d = true
		_canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(_canvas)
		_poly.reparent(_canvas, false)
		_canvas_picture = Sprite2D.new()
		_canvas_picture.centered = false
		_canvas_picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_canvas_picture.texture = _canvas.get_texture()
		add_child(_canvas_picture)
		_follow()
	else:
		_poly.reparent(self, false)
		_canvas.queue_free()
		_canvas_picture.queue_free()
		_canvas = null
		_canvas_picture = null


## Unterhalb von Hoch: Der Boden kostet weit mehr als alles andere und entsteht deshalb in geringerer Auflösung auf
## einer eigenen Fläche. Sie muss jedes Bild genau dem Ausschnitt der Kamera folgen.
func _follow() -> void:
	var cam := get_viewport().get_camera_2d()
	if cam:
		cam.force_update_scroll()      # sonst hinkt der Boden beim Schieben ein Bild hinterher
	var size := get_viewport_rect().size
	var shown := get_viewport().get_canvas_transform()
	_canvas.size = Vector2i((size * _scale).ceil()).max(Vector2i(2, 2))
	_canvas.canvas_transform = Transform2D(0.0, Vector2.ONE * _scale, 0.0, Vector2.ZERO) * shown
	_canvas_picture.global_transform = shown.affine_inverse() * Transform2D(0.0, Vector2.ONE / _scale, 0.0, Vector2.ZERO)


func _process(_delta: float) -> void:
	if _canvas:
		_follow()


func set_view_turn(k: int) -> void:
	material_ref.set_shader_parameter("view_turn", k)


func set_season(tint: Vector3, saturation: float) -> void:
	material_ref.set_shader_parameter("season_tint", tint)
	material_ref.set_shader_parameter("season_sat", saturation)


func set_grid(on: bool) -> void:
	material_ref.set_shader_parameter("show_grid", on)


## values: PackedByteArray mit 0 (kein Wert) oder 1..255 (schlecht..gut); leer = Overlay aus
func set_overlay(values: PackedByteArray) -> void:
	var n := city_map.size
	var on := values.size() == n * n
	for y in n:
		for x in n:
			var c := data_image.get_pixel(x, y)
			c.a8 = values[y * n + x] if on else 0
			data_image.set_pixel(x, y, c)
	data_tex.update(data_image)
	material_ref.set_shader_parameter("overlay_mode", 1 if on else 0)
