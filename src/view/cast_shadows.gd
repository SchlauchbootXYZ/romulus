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
const FLAT := ["farm_wheat", "farm_vegetables", "farm_olives", "farm_vines", "pig_farm", "sheep_farm", "charcoal_kiln", "clay_pit", "lumber_camp", "ball_court", "stadium", "circus", "palaestra"]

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
	soft.shader = Settings.shader("res://src/view/shadow_soft.gdshader")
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


func apply_quality() -> void:
	if Settings.quality != Settings.Quality.ULTRA:
		(material as ShaderMaterial).shader = Settings.shader("res://src/view/shadow_soft.gdshader")


static func visibility(hour: float) -> float:
	return smoothstep(6.0, 7.6, hour) * (1.0 - smoothstep(17.8, 19.3, hour))


## clear: 1 = klarer Himmel, 0 = bedeckt
func set_sun(hour: float, clear: float) -> void:
	var a := STRENGTH * visibility(hour) * clear
	visible = a > 0.01 and Settings.quality in [Settings.Quality.MEDIUM, Settings.Quality.HIGH]      # Ultra: relight.gd
	(material as ShaderMaterial).set_shader_parameter("tone", Color(0.07, 0.09, 0.17, a))
	_mat.set_shader_parameter("cast", direction(hour))


## Alle Bäume eines Blocks als ein Netz. Die Ecken tragen ihre Höhe über dem Fuß im Rotwert.
func _draw_trees(at: Vector2i, n: Node2D) -> void:
	var quads := Quads.new()
	for y in range(at.y, mini(at.y + CHUNK, city.map.size)):
		for x in range(at.x, mini(at.x + CHUNK, city.map.size)):
			var r: Array = city_tree.call(x, y)
			if r.is_empty():
				continue
			var part: Rect2 = r[0]
			var foot: Vector2 = r[1]
			var a: Vector2 = r[2]      # Fußpunkt im Ausschnitt
			var sc: float = r[3]
			quads.add(Rect2(foot - a * sc, part.size * sc), part, Color(a.y * sc / TALLEST, 0.0, 0.0), Color((a.y - part.size.y) * sc / TALLEST, 0.0, 0.0))
	quads.draw(n, nature)


var nature: Texture2D              ## das Bild der Landschaft, auf dem alle Bäume liegen (gesetzt von der Objektebene)
## Liefert zu einem Feld [Ausschnitt, Fußpunkt, Fußpunkt im Ausschnitt, Maßstab] oder [] (gesetzt von der Objektebene)
var city_tree := Callable()


func _draw_houses() -> void:
	var quads := Quads.new()
	for b: Building in city.buildings.values():
		if b.kind == "ruin" or b.type in FLAT or b.def.get("category", "") == "parks" or (b.is_house() and b.level == 0):
			continue
		var h := height_of(b)
		if h < 8.0:
			continue
		var top := Defs.view_corner(Vector2(b.x, b.y), b.size)
		_block(quads, top, float(b.size), 0.08, h * 0.74)
		_block(quads, top, float(b.size), 0.30, h)
	quads.draw(_houses)


## Höhe des Gebäudes über dem Boden in Pixeln, nach der obersten deckenden Zeile im Bild (tools/art/heights.py)
static func height_of(b: Building) -> float:
	var key := b.sprite_key(Defs.view_turn)
	var top := int(Sprites.entry(key).get("top", -1))
	if top < 0:
		return 0.0
	return clampf((Sprites.anchor(key).y - top) * Sprites.scale_of(key) + b.size * 16.0, 0.0, 170.0)


## Quader über einer Grundfläche: Deckel und vier Seiten. Aneinandergelegt ergeben sie genau den Schattenumriss.
func _block(quads: Quads, corner: Vector2, s: float, inset: float, h: float) -> void:
	var p := [corner + Vector2(inset, inset) * s, corner + Vector2(1.0 - inset, inset) * s, corner + Vector2(1.0 - inset, 1.0 - inset) * s, corner + Vector2(inset, 1.0 - inset) * s]
	var q := p.map(func(v: Vector2) -> Vector2: return Defs.iso(v))
	# nach oben hin blasser: ferne Schatten verschwimmen, statt an der nächsten Hauswand hart zu enden
	var up := Color(h / TALLEST, 0.0, 1.0, FAR)
	var down := Color(0.0, 0.0, 1.0)
	quads.add_shape(PackedVector2Array(q), PackedColorArray([up, up, up, up]))
	quads.add_shape(PackedVector2Array(q), PackedColorArray([down, down, down, down]))
	for i in 4:
		var a: Vector2 = q[i]
		var b: Vector2 = q[(i + 1) % 4]
		quads.add_shape(PackedVector2Array([a, b, b, a]), PackedColorArray([down, down, up, up]))
