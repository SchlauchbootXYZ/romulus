class_name Goals
extends RefCounted
## Ziele: eine Folge kleiner Aufgaben, die durch den Aufbau einer Stadt führt. Rom belohnt jede mit Geld.
## Sie sind freiwillig; wer lieber frei baut, erfüllt die meisten nebenbei.

const LIST := [
	{"id": "houses", "name": "Die ersten Häuser", "hint": "Lege eine Straße von der Via aus an und baue fünf Wohnhäuser daran.", "icon": "housing", "reward": 100},
	{"id": "well", "name": "Frisches Wasser", "hint": "Baue einen Brunnen, damit aus Zelten Hütten werden.", "icon": "water_health", "reward": 100},
	{"id": "food", "name": "Brot für alle", "hint": "Errichte einen Bauernhof oder eine Fischerei, einen Kornspeicher und einen Markt.", "icon": "food", "reward": 150},
	{"id": "safety", "name": "Sichere Straßen", "hint": "Eine Vigiles-Wache löscht Brände, eine Baumeisterei verhindert Einstürze.", "icon": "fire", "reward": 150},
	{"id": "temple", "name": "Gunst der Götter", "hint": "Weihe einer Gottheit einen Tempel.", "icon": "religion", "reward": 150},
	{"id": "rank1", "name": "Vom Lager zum Dorf", "hint": "Werde zum Vicus. Freie Häuser und Arbeit locken Siedler an.", "icon": "people", "reward": 200},
	{"id": "pottery", "name": "Ton und Töpfe", "hint": "Eine Tongrube beliefert eine Töpferei. Keramik macht aus einer Casa ein Steinhaus.", "icon": "labor", "reward": 200},
	{"id": "aqueduct", "name": "Wasser aus der Ferne", "hint": "Verbinde ein Schöpfwerk am Ufer über ein Aquädukt mit einem Nymphäum.", "icon": "water_health", "reward": 300},
	{"id": "trade", "name": "Handel mit der Welt", "hint": "Öffne auf der Weltkarte eine Handelsroute.", "icon": "trade", "reward": 300},
	{"id": "rank2", "name": "Eine richtige Stadt", "hint": "Werde zum Oppidum.", "icon": "people", "reward": 400},
	{"id": "culture", "name": "Brot und Spiele", "hint": "Baue eine Schule, ein Theater und Thermen.", "icon": "mood", "reward": 400},
	{"id": "insula", "name": "Hoch hinaus", "hint": "Versorge ein Haus so gut, dass es zur Insula wird.", "icon": "housing", "reward": 500},
	{"id": "rank3", "name": "Eigenes Stadtrecht", "hint": "Werde zum Municipium.", "icon": "people", "reward": 600},
	{"id": "rank4", "name": "Kolonie von Rang", "hint": "Werde zur Colonia.", "icon": "people", "reward": 1000},
	{"id": "races", "name": "Vier Parteien, ein Ziel", "hint": "Baue einen Circus und lass die Gespanne um die Wette fahren.", "icon": "mood", "reward": 1200},
	{"id": "rank5", "name": "Wetteifern mit Rom", "hint": "Werde zur Urbs.", "icon": "people", "reward": 2000},
	{"id": "arch", "name": "Triumph!", "hint": "Setze deiner Stadt mit einem Triumphbogen ein Denkmal.", "icon": "gods", "reward": 2000},
]


## Das aktuelle Ziel oder {} nach dem letzten
static func current(c: City) -> Dictionary:
	return LIST[c.goal] if c.goal < LIST.size() else {}


## Fortschritt eines Ziels als [erreicht, nötig]
static func progress(c: City, id: String) -> Array:
	if id.begins_with("rank"):
		var need := int(Defs.ranks[int(id.substr(4))].pop)
		# der Rang bleibt, auch wenn später Bürger fortziehen
		return [need if c.rank >= int(id.substr(4)) else mini(c.population, need), need]
	match id:
		"houses":
			var n := 0
			for b: Building in c.buildings.values():
				if b.is_house() and c.has_access(b):
					n += 1
			return [mini(n, 5), 5]
		"well":
			return _built(c, [["well", "nymphaeum"]])
		"food":
			return _built(c, [["farm_wheat", "farm_vegetables", "pig_farm", "fishing_wharf"], ["granary"], ["market"]])
		"safety":
			return _built(c, [["prefecture"], ["engineer"]])
		"temple":
			return _built(c, [Defs.gods.keys().map(func(g): return "temple_" + g)])
		"pottery":
			return _built(c, [["clay_pit"], ["pottery"]])
		"culture":
			return _built(c, [["school"], ["theater"], ["baths"]])
		"races":
			return _built(c, [["circus"]])
		"arch":
			return _built(c, [["triumphal_arch"]])
		"aqueduct":
			for b: Building in c.buildings.values():
				if b.type == "nymphaeum" and c.aqueducts.supplied.has(b.id):
					return [1, 1]
			return [0, 1]
		"trade":
			for p: String in c.trade.routes:
				if c.trade.is_open(p):
					return [1, 1]
			return [0, 1]
		"insula":
			for b: Building in c.buildings.values():
				if b.type == "house" and b.level >= 6:
					return [1, 1]
			return [0, 1]
	return [0, 1]


## Von wie vielen Gruppen steht mindestens ein Gebäude?
static func _built(c: City, groups: Array) -> Array:
	var have := 0
	for g: Array in groups:
		if g.any(func(t): return c.count_type(t) > 0):
			have += 1
	return [have, groups.size()]


static func reached(c: City) -> bool:
	if c.goal >= LIST.size():
		return false
	var p := progress(c, LIST[c.goal].id)
	return p[0] >= p[1]


## Prüft das aktuelle Ziel und zahlt die Belohnung aus.
static func update(c: City) -> void:
	if not reached(c):
		return
	var g: Dictionary = LIST[c.goal]
	c.goal += 1
	c.earn(int(g.reward), "gifts")
	c.goal_reached.emit(g)


## Überspringt ohne Belohnung, was eine ältere Stadt schon erreicht hat.
static func skip_reached(c: City) -> void:
	while reached(c):
		c.goal += 1
