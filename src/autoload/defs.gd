extends Node
## Lädt die Spieldaten aus res://data und stellt sie typisiert bereit.

const TILE_W := 64.0
const TILE_H := 32.0
const HALF_W := 32.0
const HALF_H := 16.0
const TILE_Z := 39.2                  # Bildhöhe eines Feldes senkrecht nach oben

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

## Wen ein Torbogen aussperren kann: [Name, Walker-Arten]. Reihenfolge = Bit in CityMap.gates; nie umsortieren.
const PASS_GROUPS := [
	["Wasserträgerinnen", ["water_carrier"]], ["Ärzte", ["doctor"]], ["Bademeister", ["bath_attendant"]], ["Priester", ["priest"]],
	["Lehrer", ["teacher"]], ["Bibliothekare", ["librarian"]], ["Schauspieler und Gladiatoren", ["actor", "gladiator"]], ["Athleten und Wagenlenker", ["athlete", "charioteer"]],
	["Marktfrauen", ["market_lady"]], ["Steuereintreiber", ["tax_collector"]], ["Vigiles", ["prefect"]], ["Baumeister", ["engineer"]],
	["Lastkarren", ["cart"]], ["Einkäuferinnen", ["market_buyer"]], ["Handelskarawanen", ["caravan", "caravan_camel"]], ["Ein- und Auswanderer", ["immigrant", "emigrant"]],
]
const PASS_SERVICES := (1 << 12) - 1  # alle Dienstleister auf Rundgang
const PASS_ALL := (1 << 16) - 1

const LABOR_CATEGORIES := ["food", "industry", "infrastructure", "services", "admin", "commerce"]
const LABOR_NAMES := {
	"food": "Nahrung", "industry": "Industrie", "infrastructure": "Infrastruktur",
	"services": "Dienste", "admin": "Verwaltung", "commerce": "Handel & Lager",
}

const BUILD_CATEGORIES := ["housing", "roads", "food", "industry", "storage", "harbour", "water_health",
		"religion", "culture", "admin", "parks", "ornament", "decoration"]
const BUILD_CATEGORY_NAMES := {
	"housing": "Wohnen", "roads": "Wege & Plätze", "food": "Nahrung", "industry": "Industrie",
	"storage": "Lager & Handel", "harbour": "Hafen & Ufer", "water_health": "Wasser & Gesundheit", "religion": "Religion",
	"culture": "Kultur, Spiele & Sport", "admin": "Verwaltung & Schutz", "parks": "Gärten & Parks", "ornament": "Schönbau",
	"decoration": "Prachtbauten & Denkmäler",
}

## Grünanlagen, die in zwei Spielarten gezeichnet werden (Sprite-Schlüssel mit Endung _0 und _1)
const VARIED_SPRITES := ["garden", "flowerbed", "hedge", "plant_oak", "plant_pine", "plant_cypress",
		"plant_olive", "plant_almond", "plant_palm", "meadow"]
## Grundrisse je Ausbaustufe (Sprite house_<Art>_<Stufe>_<Grundriss>)
const HOUSE_SKINS := {"pleb": 9, "villa": 4}


## Dachfarben und Putze zur Auswahl: Name, Farbe (Alpha 0 = wie gemalt)
const ROOF_COLORS := [["wie gebaut", Color(0, 0, 0, 0)], ["Ziegelrot", Color(0.76, 0.36, 0.23)], ["Ocker", Color(0.80, 0.58, 0.32)], ["Rostbraun", Color(0.47, 0.27, 0.19)],
		["Schiefer", Color(0.39, 0.43, 0.49)], ["Grünkupfer", Color(0.38, 0.58, 0.50)], ["Weinrot", Color(0.50, 0.18, 0.20)], ["Marmorweiß", Color(0.82, 0.79, 0.73)]]
const PLASTER_COLORS := [["wie gebaut", Color(0, 0, 0, 0)], ["Kalkweiß", Color(0.92, 0.89, 0.82)], ["Sand", Color(0.84, 0.72, 0.54)], ["Ocker", Color(0.82, 0.58, 0.28)],
		["Pompejirot", Color(0.62, 0.23, 0.17)], ["Rosé", Color(0.84, 0.60, 0.51)], ["Himmelblau", Color(0.55, 0.68, 0.76)], ["Olivgrün", Color(0.60, 0.63, 0.42)]]


## Zelte gibt es nur in sechs Formen
static func house_skins(type: String, level: int) -> int:
	return 6 if type == "pleb" and level == 1 else HOUSE_SKINS[type]
## Ausrichtung eines Gebäudes 0..3: Richtung, in die seine Vorderseite zeigt
const FRONTS := [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]
## Ab diesem Fortschritt (0..100) zeigt ein Feld die nächste Wuchsstufe; die letzte ist die Ernte.
const FARM_STAGES := [8.0, 26.0, 46.0, 66.0, 84.0]

const SERVICE_NAMES := {
	"water": "Wasser", "religion": "Religion", "health": "Medicus", "baths": "Thermen",
	"education": "Schule", "library": "Bibliothek", "theater": "Theater", "arena": "Amphitheater",
	"sport": "Sport", "races": "Wagenrennen",
	"tax": "Steuereintreiber", "fire": "Vigiles", "repair": "Baumeister",
}
## Dienste, die Häuser als Bedürfnis haben können (alles außer Steuer/Feuer/Reparatur)
const HOUSE_SERVICES := ["water", "religion", "health", "baths", "education", "library", "theater", "arena"]
const HOUSE_GOODS := ["pottery", "oil", "furniture", "clothes", "wine"]
## Jahresverbrauch je Einwohner
const GOOD_CONSUMPTION := {"pottery": 0.12, "oil": 0.12, "furniture": 0.08, "clothes": 0.08, "wine": 0.12}
## Bedürfnisse, die ältere Spielstände noch nicht kennen, und die Schonfrist für ihre Häuser in Monaten
const LATER_NEEDS := ["bread", "clothes"]
const ADAPT_MONTHS := 36
## Produktionsketten für die Übersicht: Betriebe in ihrer Reihenfolge, Zulieferer stehen vor dem Abnehmer
const CHAINS := [["farm_wheat", "mill", "bakery"], ["sheep_farm", "weaver", "fullery"], ["lumber_camp", "charcoal_kiln", "iron_mine", "smelter", "smithy"],
		["clay_pit", "pottery"], ["farm_olives", "oil_press"], ["farm_vines", "winery"], ["lumber_camp", "carpenter"]]
## Baustoffe, die Gebäude neben Denaren kosten (buildings.json, „materials“)
const MATERIALS := ["timber", "stone", "clay", "marble"]
const SALVAGE := 0.5                  # Anteil der Baustoffe, der bei Abriss und Wiederaufbau erhalten bleibt
const RAW_SHARE := 0.75               # so weit füllen Rohstoffe und Nahrung ein Lagerhaus, der Rest bleibt fertigen Waren vorbehalten
const PARTS_SHARE := 0.3              # höchstens so viel belegt eine einzelne Vorware (Wolle, Tuch, Mehl …) in einem Lagerhaus
const UPKEEP_RATE := 0.013            # Instandhaltung je Monat im Verhältnis zu den Baukosten
const FOOD_PER_PERSON_YEAR := 0.6

# Geländetypen (siehe CityMap.Terrain)
const TERRAIN_NAMES := ["Wiese", "Fruchtbares Land", "Wald", "Fels", "Erzfels", "Marmorfels",
		"Sand", "Trockene Erde", "Flaches Wasser", "Tiefes Wasser"]

var pass_bits: Dictionary = {}        ## Walker-Art -> Bit in CityMap.gates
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
	for i in PASS_GROUPS.size():
		for type: String in PASS_GROUPS[i][1]:
			pass_bits[type] = 1 << i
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
		# Rohstoffe je Fertigung; in den Daten genügt der Name, wenn es nur einer ist
		var needs: Variant = b.get("consumes", {})
		b["inputs"] = needs if needs is Dictionary else {needs: b.batch}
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


# Blickrichtung: Die Stadt lässt sich in Vierteldrehungen betrachten. „Blickfelder“ sind Feldkoordinaten
# nach dieser Drehung; Bilder und Tiefensortierung rechnen damit, die Simulation nie.
# Eine Vierteldrehung führt ein Gebäude mit Ausrichtung r in die Ansicht r + 1 (siehe FRONTS).
static var view_turn := 0
static var view_size := 128.0


static func to_view(t: Vector2) -> Vector2:
	match view_turn:
		1: return Vector2(t.y, view_size - t.x)
		2: return Vector2(view_size - t.x, view_size - t.y)
		3: return Vector2(view_size - t.y, t.x)
	return t


static func from_view(v: Vector2) -> Vector2:
	match view_turn:
		1: return Vector2(view_size - v.y, v.x)
		2: return Vector2(view_size - v.x, view_size - v.y)
		3: return Vector2(v.y, view_size - v.x)
	return v


## Hintere Ecke einer quadratischen Grundfläche in Blickfeldern
static func view_corner(t: Vector2, size: float) -> Vector2:
	var a := to_view(t)
	var b := to_view(t + Vector2(size, size))
	return Vector2(minf(a.x, b.x), minf(a.y, b.y))


## Blickfeld -> Bildschirmposition (Pixel, Zoom 1) auf ebenem Grund, ohne Geländehöhe
static func flat_iso(v: Vector2) -> Vector2:
	return Vector2((v.x - v.y) * HALF_W, (v.x + v.y) * HALF_H)


## Blickfeld -> Bildschirmposition auf dem Gelände
static func iso(v: Vector2) -> Vector2:
	return flat_iso(v) - Vector2(0.0, lift(from_view(v)))


const RISE := 2.75                   ## Pixel je Höheneinheit; Relief.UNIT davon bleiben unter HALF_H, damit Hänge nichts verdecken
static var relief := PackedByteArray()   ## CityMap.heights der angezeigten Karte


## Geländehöhe in Pixeln an einer Feldkoordinate; außerhalb der Karte läuft der Rand weiter
static func lift(t: Vector2) -> float:
	if relief.is_empty():
		return 0.0
	var w := int(view_size) + 1
	var p := t.clamp(Vector2.ZERO, Vector2(view_size, view_size))
	var x := mini(int(p.x), w - 2)
	var y := mini(int(p.y), w - 2)
	var i := y * w + x
	var u := p.x - x
	return lerpf(lerpf(relief[i], relief[i + 1], u), lerpf(relief[i + w], relief[i + w + 1], u), p.y - y) * RISE


## Hintere Ecke einer Grundfläche am Bildschirm; sie steht so hoch wie das Gelände in ihrer Mitte.
static func site(t: Vector2, size: float) -> Vector2:
	return flat_iso(view_corner(t, size)) - Vector2(0.0, lift(t + Vector2(size, size) * 0.5))


## Bildschirmposition (Pixel, Zoom 1) eines Punktes in Feldkoordinaten
static func tile_to_screen(t: Vector2) -> Vector2:
	return iso(to_view(t))


## Kontinuierliche Feldkoordinate aus Bildschirmposition
static func screen_to_tile(p: Vector2) -> Vector2:
	var t := flat_tile(p)
	# das Gelände hebt den Punkt an: so lange nachführen, bis Feld und Höhe zusammenpassen
	for i in 0 if relief.is_empty() else 14:
		t = flat_tile(p + Vector2(0.0, lift(t)))
	return t


## Feldkoordinate, als wäre das Gelände eben
static func flat_tile(p: Vector2) -> Vector2:
	var a := p.x / HALF_W
	var b := p.y / HALF_H
	return from_view(Vector2((a + b) * 0.5, (b - a) * 0.5))
