extends Node
## Lädt das Sprite-Manifest (vorgerenderte isometrische Grafiken) und stellt Texturen bereit.
## „res“ im Manifest nennt die Auflösung: Gebäude liegen dreifach vor (Feld = 192 × 96 px), Figuren und
## Bäume vierfach, Symbole doppelt. scale_of() rechnet auf Spielpixel bei Zoom 1 um.

const MANIFEST := "res://assets/sprites/manifest.json"

var entries: Dictionary = {}
var _cache: Dictionary = {}
var _thumbs: Dictionary = {}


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
	var tex: Texture2D = load("res://assets/sprites/" + e.file)
	_cache[key] = tex
	return tex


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
	var img := tex.get_image()
	if img == null:
		return tex
	if img.is_compressed():
		img.decompress()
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
