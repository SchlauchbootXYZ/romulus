class_name TerrainLayer
extends Node2D
## Zeichnet den Boden der Karte mit einem Shader auf ein einziges Polygon.

## Reihenfolge wie im Shader; erzeugt von tools/art/ground.py
const GROUND_LAYERS := ["grass", "meadow", "forest", "rock", "sand", "dry", "bed", "earth", "paving"]
const MARGIN := 26.0

var city_map: CityMap
var data_image: Image
var data_tex: ImageTexture
var material_ref: ShaderMaterial
var _poly: Polygon2D
var _mask_a_tex: ImageTexture
var _mask_b_tex: ImageTexture
var _mask_c_tex: ImageTexture

const MASK_SCALE := 4
var _reach_tex: ImageTexture
var _overlay_dirty := false
var _lots := PackedByteArray()     ## 4 = bebaut, 5 = Grünanlage (für den Boden unter und um Gebäude)


func setup(m: CityMap) -> void:
	city_map = m
	var n := m.size
	_lots.resize(n * n)
	data_image = Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			_write_pixel(x, y)
	data_tex = ImageTexture.create_from_image(data_image)

	var images: Array[Image] = []
	for layer: String in GROUND_LAYERS:
		images.append((load("res://assets/textures/ground_%s.webp" % layer) as Texture2D).get_image())
	var arr := Texture2DArray.new()
	arr.create_from_images(images)

	var shader: Shader = load("res://src/view/terrain.gdshader")
	material_ref = ShaderMaterial.new()
	material_ref.shader = shader
	material_ref.set_shader_parameter("map_data", data_tex)
	material_ref.set_shader_parameter("ground", arr)
	material_ref.set_shader_parameter("noise_tex", load("res://assets/textures/noise.png"))
	material_ref.set_shader_parameter("water_tex", load("res://assets/textures/water.png"))
	material_ref.set_shader_parameter("flow_map", ImageTexture.create_from_image(flow_image(m)))
	material_ref.set_shader_parameter("map_size", float(n))
	rebuild_masks()

	if _poly:
		_poly.queue_free()
	_poly = Polygon2D.new()
	var lo := -MARGIN
	var hi := n + MARGIN
	_poly.polygon = PackedVector2Array([
		Defs.iso(Vector2(lo, lo)), Defs.iso(Vector2(hi, lo)),
		Defs.iso(Vector2(hi, hi)), Defs.iso(Vector2(lo, hi)),
	])
	_poly.material = material_ref
	add_child(_poly)


func _write_pixel(x: int, y: int) -> void:
	var i := city_map.idx(x, y)
	var a := data_image.get_pixel(x, y).a8 if data_image else 0
	data_image.set_pixel(x, y, Color8(city_map.terrain[i], city_map.fertility[i], city_map.roads[i] if city_map.roads[i] != 0 else _lots[i], a))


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
		b[i * 4 + 2] = city_map.fertility[i]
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
