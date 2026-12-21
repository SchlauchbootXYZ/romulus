extends Node
## Lädt die Spieldaten aus res://data und stellt sie typisiert bereit.

const TILE_W := 64.0
const TILE_H := 32.0
const HALF_W := 32.0
const HALF_H := 16.0

const TICKS_PER_SECOND := 10.0
const TICKS_PER_MONTH := 240
const MONTHS := ["Ianuarius", "Februarius", "Martius", "Aprilis", "Maius", "Iunius",
		"Quintilis", "Sextilis", "September", "October", "November", "December"]
const START_YEAR := -120  # 120 v. Chr.

const CART_LOAD := 10
const WALKER_SPEED := 0.12            # Felder pro Tick
const PATH_PACE := 0.8                # Tempo auf Feldwegen im Verhältnis zur Straße
const ROAM_DISTANCE := 32
const SERVICE_RADIUS := 2
const SERVICE_DURATION := 900         # Ticks, die ein Walker-Besuch wirkt
const WORKER_RATIO := 0.4

const LABOR_CATEGORIES := ["food", "industry", "infrastructure", "services", "admin", "commerce"]
const LABOR_NAMES := {
	"food": "Nahrung", "industry": "Industrie", "infrastructure": "Infrastruktur",
	"services": "Dienste", "admin": "Verwaltung", "commerce": "Handel & Lager",
}

const BUILD_CATEGORIES := ["housing", "roads", "food", "industry", "storage", "water_health",
		"religion", "culture", "admin", "decoration"]
const BUILD_CATEGORY_NAMES := {
	"housing": "Wohnen", "roads": "Wege & Plätze", "food": "Nahrung", "industry": "Industrie",
	"storage": "Lager & Handel", "water_health": "Wasser & Gesundheit", "religion": "Religion",
	"culture": "Bildung & Kultur", "admin": "Verwaltung & Schutz", "decoration": "Schmuck",
}

const SERVICE_NAMES := {
	"water": "Wasser", "religion": "Religion", "health": "Medicus", "baths": "Thermen",
	"education": "Schule", "library": "Bibliothek", "theater": "Theater", "arena": "Amphitheater",
	"tax": "Steuereintreiber", "fire": "Vigiles", "repair": "Baumeister",
}
## Dienste, die Häuser als Bedürfnis haben können (alles außer Steuer/Feuer/Reparatur)
const HOUSE_SERVICES := ["water", "religion", "health", "baths", "education", "library", "theater", "arena"]
const HOUSE_GOODS := ["pottery", "oil", "furniture", "wine"]
## Jahresverbrauch je Einwohner
const GOOD_CONSUMPTION := {"pottery": 0.12, "oil": 0.12, "furniture": 0.08, "wine": 0.12}
const FOOD_PER_PERSON_YEAR := 0.6

# Geländetypen (siehe CityMap.Terrain)
const TERRAIN_NAMES := ["Wiese", "Fruchtbares Land", "Wald", "Fels", "Erzfels", "Marmorfels",
		"Sand", "Trockene Erde", "Flaches Wasser", "Tiefes Wasser"]

var goods: Dictionary = {}
var buildings: Dictionary = {}
var houses: Dictionary = {}
var ranks: Array = []
var walkers: Dictionary = {}
var gods: Dictionary = {}
var maps: Dictionary = {}
var trade_cities: Dictionary = {}
var food_goods: Array[String] = []
var all_goods: Array[String] = []


func _init() -> void:
	goods = _load_json("res://data/goods.json")
	buildings = _load_json("res://data/buildings.json")
	houses = _load_json("res://data/houses.json")
	ranks = _load_json("res://data/ranks.json")
	walkers = _load_json("res://data/walkers.json")
	gods = _load_json("res://data/gods.json")
	maps = _load_json("res://data/maps.json")
	trade_cities = _load_json("res://data/trade.json").get("cities", {})
	for id: String in goods:
		all_goods.append(id)
		if goods[id].category == "food":
			food_goods.append(id)
	for id: String in buildings:
		var b: Dictionary = buildings[id]
		b["id"] = id
		if not b.has("workers"):
			b["workers"] = 0
		if not b.has("rank"):
			b["rank"] = 0
		if not b.has("fire"):
			b["fire"] = 0
		if not b.has("damage"):
			b["damage"] = 0
		if not b.has("desirability"):
			b["desirability"] = [0, 0]


func _load_json(path: String) -> Variant:
	var text := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text)
	if data == null:
		push_error("Konnte %s nicht lesen" % path)
		return {}
	return data


func building(id: String) -> Dictionary:
	return buildings.get(id, {})


func good_name(id: String) -> String:
	return goods[id].name if goods.has(id) else id


func house_levels(house_type: String) -> Array:
	return houses[house_type]


func map_ids_sorted() -> Array:
	var ids := maps.keys()
	ids.sort_custom(func(a, b): return maps[a].order < maps[b].order)
	return ids


func rank_for_population(pop: int) -> int:
	var r := 0
	for i in ranks.size():
		if pop >= int(ranks[i].pop):
			r = i
	return r


func format_date(month_index: int) -> String:
	var year := START_YEAR + month_index / 12
	var month: String = MONTHS[month_index % 12]
	if year < 0:
		return "%s %d v. Chr." % [month, -year]
	return "%s %d n. Chr." % [month, year + 1]


## Bildschirmposition (Pixel, Zoom 1) der oberen Ecke eines Feldes
static func tile_to_screen(t: Vector2) -> Vector2:
	return Vector2((t.x - t.y) * HALF_W, (t.x + t.y) * HALF_H)


## Kontinuierliche Feldkoordinate aus Bildschirmposition
static func screen_to_tile(p: Vector2) -> Vector2:
	var a := p.x / HALF_W
	var b := p.y / HALF_H
	return Vector2((a + b) * 0.5, (b - a) * 0.5)
