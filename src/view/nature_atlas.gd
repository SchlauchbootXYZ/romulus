class_name NatureAtlas
extends RefCounted
## Bäume, Felsen und Kleinkram einer Landschaft auf einem gemeinsamen Bild. Tausende davon stehen in der Tiefenordnung
## bunt durcheinander; nur mit gleichem Bild und gleichem Werkstoff (nature.gdshader) zeichnet die Grafikkarte sie in
## einem Zug. Gepackt wird beim Aufbau der Stadt aus den einzelnen Bildern.
## Jede Art liegt in einem eigenen waagerechten Band, daran erkennt sie der Shader.

enum Kind { ROCK, SOLID, WIND, LEAF }

const WIDTH := 4096
## Raster und Abstand: so mischen sich Nachbarn auch in den verkleinerten Stufen nicht
const CELL := 16
## Bildhöhe, die dem Alphawert 1 entspricht (siehe sway_alpha)
const TALLEST := 4096.0
## Laubbäume je Waldart (Nummern der Bilder); alle anderen sind immergrün
const LEAFY := {"mixed": [1, 2, 5, 7, 8, 11, 13, 14, 15, 16, 17, 18, 19, 20, 21, 23, 24], "pine": [14, 15, 17, 21, 23, 24], "palm": [22]}

static var _packed: Dictionary = {}    ## Bildauswahl und Auflösung -> NatureAtlas; nur die zuletzt gezeigte bleibt im Speicher

var texture: Texture2D             ## in der Grafikstufe Ultra mit den Formbildern als zweiter Lage
var bands := PackedFloat32Array()      ## untere Grenze der Bänder ROCK, SOLID und WIND, 0..1
var detail := PackedFloat32Array()     ## Bildpunkte je Spielpixel in jedem Band
var _regions: Dictionary = {}          ## Bildname -> Rect2 in Bildpunkten
var _parts: Dictionary = {}            ## Bildname -> AtlasTexture


static func for_map(m: CityMap) -> NatureAtlas:
	# Gestein ist auch loses Geröll an Hängen; Erz und Marmor kommen nur ins Bild, wenn es sie auf der Karte gibt
	var wanted: Array[String] = ["prop_", "tree_" + m.tree_style, "rock_rock", "crag_rock"]
	for t: Array in [[CityMap.Terrain.ORE, "ore"], [CityMap.Terrain.MARBLE, "marble"]]:
		if m.terrain.has(t[0]):
			wanted.append_array(["rock_" + t[1], "crag_" + t[1]])
	var id := "%s|%d" % [wanted, 1 if Settings.quality == Settings.Quality.LOW else 2 if Settings.quality == Settings.Quality.ULTRA else 0]
	if not _packed.has(id):
		_packed.clear()
		_packed[id] = NatureAtlas.new(wanted)
	return _packed[id]


static func kind_of(key: String) -> Kind:
	if key.begins_with("tree_"):
		return Kind.LEAF if LEAFY.get(key.get_slice("_", 1), []).has(int(key.get_slice("_", 2))) else Kind.WIND
	if key.begins_with("prop_reed") or key.begins_with("prop_tall"):
		return Kind.WIND
	return Kind.SOLID if key.begins_with("prop_") else Kind.ROCK


func _init(wanted: Array[String]) -> void:
	var by_kind: Array[Array] = [[], [], [], []]
	for key: String in Sprites.entries:
		if wanted.any(func(w: String) -> bool: return key.begins_with(w)):
			by_kind[kind_of(key)].append(key)
	# Ein Band hat nur eine Auflösung: Fehlt auch nur eines der feinen Bilder, zeigt es durchweg die älteren
	Sprites.coarse.clear()
	for keys: Array in by_kind:
		if not keys.all(Sprites.is_fine):
			for key: String in keys:
				Sprites.coarse[key] = true
		detail.append(1.0 / Sprites.scale_of(keys[0]) if keys else 4.0)
		for i in keys.size():
			keys[i] = [keys[i], Sprites.image(keys[i])]
	# Regale: je Band nach Höhe sortiert in Zeilen gelegt
	var y := 0
	for list: Array in by_kind:
		list.sort_custom(func(a: Array, b: Array) -> bool: return a[1].get_height() > b[1].get_height())
		var x := 0
		var row := 0
		for e: Array in list:
			var size: Vector2i = e[1].get_size()
			if x + size.x > WIDTH:
				x = 0
				y += row
				row = 0
			_regions[e[0]] = Rect2(Vector2(x, y), size)
			x += _padded(size.x)
			row = maxi(row, _padded(size.y))
		y += row
		bands.append(y)
	var img := Image.create(WIDTH, y, false, Image.FORMAT_RGBA8)
	for list: Array in by_kind:
		for e: Array in list:
			img.blit_rect(e[1], Rect2i(Vector2i.ZERO, e[1].get_size()), Vector2i(_regions[e[0]].position))
	if Settings.quality == Settings.Quality.LOW:
		texture = Sprites.halved(img)
	else:
		img.generate_mipmaps()
		texture = ImageTexture.create_from_image(img)
	if Settings.quality == Settings.Quality.ULTRA:
		var c := CanvasTexture.new()
		c.diffuse_texture = texture
		c.normal_texture = _shapes(Vector2i(WIDTH, y))
		texture = c
	bands.resize(3)
	for i in 3:
		bands[i] = (bands[i] - CELL * 0.5) / y


## Die Formbilder in halber Größe an denselben Stellen. Was keines hat, behält den Wert, an dem der Shader das erkennt.
func _shapes(size: Vector2i) -> ImageTexture:
	var img := Image.create(size.x / 2, size.y / 2, false, Image.FORMAT_RGBA8)
	img.fill(Color8(128, 128, 255, 255))
	for key: String in _regions:
		if not Sprites.has_form(key):
			continue
		var part := (load(Sprites.relief_path(key)) as Texture2D).get_image()
		if part.is_compressed():
			part.decompress()
		part.clear_mipmaps()
		part.convert(Image.FORMAT_RGBA8)
		img.blit_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), Vector2i(_regions[key].position) / 2)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _padded(n: int) -> int:
	return (n + CELL - 1) / CELL * CELL + CELL


func has(key: String) -> bool:
	return _regions.has(key)


## Ausschnitt eines Bildes auf dem gemeinsamen Bild, in Bildpunkten
func region(key: String) -> Rect2:
	return _regions.get(key, Rect2())


func part(key: String) -> AtlasTexture:
	if not _parts.has(key) and has(key):
		var a := AtlasTexture.new()
		a.atlas = texture
		a.region = region(key)
		_parts[key] = a
	return _parts.get(key)


## Der Shader braucht die Bildhöhe für den Ausschlag im Wind; sie reist im sonst ungenutzten Alphawert der Einfärbung mit.
func sway_alpha(key: String) -> float:
	return region(key).size.y / TALLEST if kind_of(key) >= Kind.WIND else 1.0
