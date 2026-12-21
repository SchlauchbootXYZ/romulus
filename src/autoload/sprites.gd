extends Node
## Lädt das Sprite-Manifest (vorgerenderte isometrische Grafiken) und stellt Texturen bereit.
## Alle Sprites liegen in doppelter Auflösung vor (Feld = 128 × 64 px) und werden mit 0,5 skaliert.

const MANIFEST := "res://assets/sprites/manifest.json"
const SCALE := 0.5

var entries: Dictionary = {}
var _cache: Dictionary = {}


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


## Anker: Pixelposition der oberen Ecke der Grundfläche im Bild (doppelte Auflösung)
func anchor(key: String) -> Vector2:
	var e: Dictionary = entries.get(key, {})
	if e.is_empty():
		return Vector2.ZERO
	return Vector2(e.anchor[0], e.anchor[1])
