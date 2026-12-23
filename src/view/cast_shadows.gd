class_name CastShadows
extends CanvasGroup
## Schlagschatten, die mit der Tageszeit wandern. Jede Ecke trägt ihre Höhe über dem Boden in der Farbe,
## der Shader verschiebt sie in Schattenrichtung. Neu gezeichnet wird darum nur, wenn sich die Stadt ändert.
## Als Gruppe gezeichnet, damit sich überlappende Schatten nicht doppelt abdunkeln.

const CHUNK := 16
const STRENGTH := 0.50
const FAR := 0.30                  ## Deckkraft an der Schattenspitze
const TALLEST := 512.0             ## Höhe in Pixeln, die dem Farbwert 1 entspricht
## Gebäude ohne nennenswerte Höhe oder mit viel freier Fläche
const FLAT := ["farm_wheat", "farm_vegetables", "farm_olives", "farm_vines", "pig_farm", "clay_pit", "lumber_camp", "ball_court", "stadium", "circus", "palaestra"]

var city: City
var _mat: ShaderMaterial
var _trees: Dictionary = {}        ## Block -> Node2D
var _houses: Node2D


func setup(c: City) -> void:
	city = c
	fit_margin = 12.0
	clear_margin = 12.0
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://src/view/cast_shadow.gdshader")
	for y in range(0, c.map.size, CHUNK):
		for x in range(0, c.map.size, CHUNK):
			var n := _node()
			n.draw.connect(_draw_trees.bind(Vector2i(x, y), n))
			_trees[Vector2i(x, y)] = n
	var soft := ShaderMaterial.new()
	soft.shader = load("res://src/view/shadow_soft.gdshader")
	material = soft
	_houses = _node()
	_houses.draw.connect(_draw_houses)
	set_sun(12.0, 1.0)


func _node() -> Node2D:
	var n := Node2D.new()
	n.material = _mat
	add_child(n)
	return n


func refresh(rect: Rect2i) -> void:
	_houses.queue_redraw()
	for at: Vector2i in _trees:
		if Rect2i(at, Vector2i(CHUNK, CHUNK)).intersects(rect):
			_trees[at].queue_redraw()


func rebuild() -> void:
	_houses.queue_redraw()
	for n: Node2D in _trees.values():
		n.queue_redraw()


## Verschiebung auf dem Boden je Pixel Höhe. Die Sonne bleibt links im Bild, wo auch die Hauswände hell sind:
## morgens steht sie hinter der Stadt, abends davor; mittags sind die Schatten kurz.
static func direction(hour: float) -> Vector2:
	var t := clampf((hour - 6.0) / 13.5, 0.0, 1.0)
	var low := absf(t * 2.0 - 1.0)
	var angle := lerpf(0.75, -0.75, t)
	return Vector2(cos(angle), sin(angle) * 0.5) * (0.50 + 0.95 * low * low)


static func visibility(hour: float) -> float:
	return smoothstep(6.0, 7.6, hour) * (1.0 - smoothstep(17.8, 19.3, hour))


## clear: 1 = klarer Himmel, 0 = bedeckt
func set_sun(hour: float, clear: float) -> void:
	var a := STRENGTH * visibility(hour) * clear
	visible = a > 0.01
	(material as ShaderMaterial).set_shader_parameter("tone", Color(0.07, 0.09, 0.17, a))
	_mat.set_shader_parameter("cast", direction(hour))


func _draw_trees(at: Vector2i, n: Node2D) -> void:
	for y in range(at.y, mini(at.y + CHUNK, city.map.size)):
		for x in range(at.x, mini(at.x + CHUNK, city.map.size)):
			var r: Array = city_tree.call(x, y)
			if r.is_empty():
				continue
			var tex: Texture2D = r[0]
			var foot: Vector2 = r[1]
			var a: Vector2 = r[2]      # Fußpunkt im Bild
			var sc: float = r[3]
			var size := tex.get_size() * sc
			n.draw_texture_rect(tex, Rect2(foot - a * sc, size), false, Color(a.y / tex.get_height(), size.y / TALLEST, 0.0))


## Liefert zu einem Feld [Bild, Fußpunkt, Fußpunkt im Bild, Maßstab] oder [] (gesetzt von der Objektebene)
var city_tree := Callable()


func _draw_houses() -> void:
	for b: Building in city.buildings.values():
		if b.kind == "ruin" or b.type in FLAT or b.def.get("category", "") == "parks" or (b.is_house() and b.level == 0):
			continue
		var h := height_of(b)
		if h < 8.0:
			continue
		var top := Defs.view_corner(Vector2(b.x, b.y), b.size)
		_block(top, float(b.size), 0.08, h * 0.74)
		_block(top, float(b.size), 0.30, h)


## Höhe des Gebäudes über dem Boden in Pixeln, aus dem Bild gelesen
static var _heights := {}
static func height_of(b: Building) -> float:
	var key := b.sprite_key(Defs.view_turn)
	if not _heights.has(key):
		var tex := Sprites.texture(key)
		var h := 0.0
		if tex:
			var img := tex.get_image()
			if img.is_compressed():
				img.decompress()
			var sc := Sprites.scale_of(key)
			var a := Sprites.anchor(key)
			# oberste deckende Zeile über der Mitte der Grundfläche
			var x0 := clampi(int(a.x - b.size * 14.0 / sc), 0, img.get_width() - 1)
			var x1 := clampi(int(a.x + b.size * 14.0 / sc), 0, img.get_width() - 1)
			var row := 0
			while row < img.get_height() and h == 0.0:
				for x in range(x0, x1, 5):
					if img.get_pixel(x, row).a > 0.9:
						h = (a.y - row) * sc + b.size * 16.0
						break
				row += 3
		_heights[key] = clampf(h, 0.0, 170.0)
	return _heights[key]


## Quader über einer Grundfläche: Deckel und vier Seiten. Aneinandergelegt ergeben sie genau den Schattenumriss.
func _block(corner: Vector2, s: float, inset: float, h: float) -> void:
	var p := [corner + Vector2(inset, inset) * s, corner + Vector2(1.0 - inset, inset) * s, corner + Vector2(1.0 - inset, 1.0 - inset) * s, corner + Vector2(inset, 1.0 - inset) * s]
	var q := p.map(func(v: Vector2) -> Vector2: return Defs.iso(v))
	# nach oben hin blasser: ferne Schatten verschwimmen, statt an der nächsten Hauswand hart zu enden
	var up := Color(h / TALLEST, 0.0, 1.0, FAR)
	var down := Color(0.0, 0.0, 1.0)
	_houses.draw_primitive(PackedVector2Array(q), PackedColorArray([up, up, up, up]), PackedVector2Array())
	_houses.draw_primitive(PackedVector2Array(q), PackedColorArray([down, down, down, down]), PackedVector2Array())
	for i in 4:
		var a: Vector2 = q[i]
		var b: Vector2 = q[(i + 1) % 4]
		_houses.draw_primitive(PackedVector2Array([a, b, b, a]), PackedColorArray([down, down, up, up]), PackedVector2Array())
