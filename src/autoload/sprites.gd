extends Node
## Lädt das Sprite-Manifest (vorgerenderte isometrische Grafiken) und stellt Texturen bereit.
## „res“ im Manifest nennt die Auflösung: Gebäude liegen dreifach vor (Feld = 192 × 96 px), Figuren und
## Bäume vierfach, Symbole doppelt. scale_of() rechnet auf Spielpixel bei Zoom 1 um.

const MANIFEST := "res://assets/sprites/manifest.json"

var entries: Dictionary = {}
var _cache: Dictionary = {}
var _lit: Dictionary = {}
var _thumbs: Dictionary = {}
var _coming: Dictionary = {}          ## Pfade, die im Hintergrund laden


func _ready() -> void:
	if FileAccess.file_exists(MANIFEST):
		entries = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))


func has(key: String) -> bool:
	return entries.has(key)


func entry(key: String) -> Dictionary:
	return entries.get(key, {})


func texture(key: String) -> Texture2D:
	if _cache.has(key):
		return _cache[key]
	var e: Dictionary = entries.get(key, {})
	if e.is_empty():
		return null
	var path: String = "res://assets/sprites/" + e.file
	var tex: Texture2D
	if _coming.erase(path):
		tex = ResourceLoader.load_threaded_get(path)
	else:
		tex = load(path)
	if Settings.quality == Settings.Quality.LOW:
		tex = halved(tex.get_image())
	_cache[key] = tex
	return tex


## Bild für die Objektebene: in der Grafikstufe Ultra mit dem Formbild als zweiter Lage, sonst wie texture()
func lit(key: String) -> Texture2D:
	if Settings.quality != Settings.Quality.ULTRA or not entries.get(key, {}).get("relief", false):
		return texture(key)
	if not _lit.has(key):
		var c := CanvasTexture.new()
		c.diffuse_texture = texture(key)
		var path := relief_path(key)
		c.normal_texture = ResourceLoader.load_threaded_get(path) if _coming.erase(path) else load(path)
		_lit[key] = c
	return _lit[key]


static func relief_path(key: String) -> String:
	return "res://assets/sprites/%s_g.webp" % key


## Bild in halber Kantenlänge, das nach außen seine alte Größe behält: ein Viertel des Grafikspeichers. Die Bilder
## liegen drei- bis vierfach vor, sichtbar wird der Unterschied erst beim nahen Heranzoomen.
static func halved(img: Image) -> Texture2D:
	var size := img.get_size()
	if img.is_compressed():
		img.decompress()
	if size.x < 8 or size.y < 8:
		return ImageTexture.create_from_image(img)
	img.clear_mipmaps()
	img.resize(size.x / 2, size.y / 2, Image.INTERPOLATE_BILINEAR)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	tex.set_size_override(size)
	return tex


## Lädt ein Bild, das bald gebraucht wird, im Hintergrund, damit das Spiel beim ersten Zeigen nicht stockt.
func prefetch(key: String) -> void:
	if _cache.has(key) or not entries.has(key):
		return
	var paths := ["res://assets/sprites/" + entries[key].file]
	if Settings.quality == Settings.Quality.ULTRA and entries[key].get("relief", false):
		paths.append(relief_path(key))
	for path: String in paths:
		if not _coming.has(path) and ResourceLoader.load_threaded_request(path) == OK:
			_coming[path] = true


## Bilddaten in RGBA, ohne das Bild im Grafikspeicher zu behalten
func image(key: String) -> Image:
	var img := (load("res://assets/sprites/" + entries[key].file) as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	return img


## Bildpixel -> Spielpixel bei Zoom 1
func scale_of(key: String) -> float:
	return 1.0 / float(entries.get(key, {}).get("res", 2))


## Anker: Pixelposition der oberen Ecke der Grundfläche im Bild (in Bildpixeln)
func anchor(key: String) -> Vector2:
	var e: Dictionary = entries.get(key, {})
	if e.is_empty():
		return Vector2.ZERO
	return Vector2(e.anchor[0], e.anchor[1])


## Auf den sichtbaren Inhalt zugeschnittenes Bild (für Symbole und Vorschauen).
## Bei Walkern wird das erste Einzelbild verwendet.
func thumbnail(key: String) -> Texture2D:
	if _thumbs.has(key):
		return _thumbs[key]
	var tex := texture(key)
	if tex == null:
		return null
	var img := image(key)
	var e: Dictionary = entries[key]
	var region := Rect2i(Vector2i.ZERO, img.get_size())
	if e.has("frame"):
		region = Rect2i(0, 0, int(e.frame[0]), int(e.frame[1]))
	var used := img.get_region(region).get_used_rect()
	used.position += region.position
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2(used) if used.size.x > 0 else Rect2(region)
	_thumbs[key] = at
	return at
