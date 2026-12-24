class_name Goals
extends RefCounted
## Ziele: eine Folge kleiner Aufgaben, die durch den Aufbau einer Stadt führt. Rom belohnt jede mit Geld.
## Sie sind freiwillig; wer lieber frei baut, erfüllt die meisten nebenbei.

const LIST := [
	{"id": "houses", "name": "Die ersten Häuser", "hint": "Lege eine Straße von der Via aus an und baue fünf Wohnhäuser daran.", "icon": "housing", "reward": 80},
	{"id": "well", "name": "Frisches Wasser", "hint": "Baue einen Brunnen, damit aus Zelten Hütten werden.", "icon": "water_health", "reward": 80},
	{"id": "food", "name": "Nahrung für alle", "hint": "Errichte einen Bauernhof oder eine Fischerei, einen Kornspeicher und einen Markt.", "icon": "food", "reward": 100},
	{"id": "safety", "name": "Sichere Straßen", "hint": "Eine Vigiles-Wache löscht Brände, eine Baumeisterei verhindert Einstürze.", "icon": "fire", "reward": 100},
	{"id": "materials", "name": "Holz und Stein", "hint": "Fast alles braucht Baustoffe. Baue einen Holzfäller am Wald, einen Steinbruch am Fels und ein Lagerhaus.", "icon": "industry", "reward": 100},
	{"id": "temple", "name": "Gunst der Götter", "hint": "Weihe einer Gottheit einen Tempel.", "icon": "religion", "reward": 100},
	{"id": "rank1", "name": "Vom Lager zum Dorf", "hint": "Werde zum Vicus. Freie Häuser und Arbeit locken Siedler an.", "icon": "people", "reward": 140},
	{"id": "pottery", "name": "Ton und Töpfe", "hint": "Eine Tongrube beliefert eine Töpferei. Keramik macht aus einer Casa ein Steinhaus.", "icon": "labor", "reward": 140},
	{"id": "aqueduct", "name": "Wasser aus der Ferne", "hint": "Verbinde ein Schöpfwerk am Ufer oder eine Quellfassung am Berg über ein Aquädukt mit einem Nymphäum.", "icon": "water_health", "reward": 200},
	{"id": "bread", "name": "Vom Korn zum Brot", "hint": "Eine Weizenfarm beliefert die Mühle, die Mühle die Bäckerei. Ohne Brot wird kein Haus zur Insula.", "icon": "food", "reward": 180},
	{"id": "trade", "name": "Handel mit der Welt", "hint": "Öffne auf der Weltkarte eine Handelsroute.", "icon": "trade", "reward": 200},
	{"id": "rank2", "name": "Eine richtige Stadt", "hint": "Werde zum Oppidum.", "icon": "people", "reward": 260},
	{"id": "culture", "name": "Brot und Spiele", "hint": "Baue eine Schule, ein Theater und Thermen.", "icon": "mood", "reward": 260},
	{"id": "insula", "name": "Hoch hinaus", "hint": "Versorge ein Haus so gut, dass es zur Insula wird.", "icon": "housing", "reward": 320},
	{"id": "rank3", "name": "Eigenes Stadtrecht", "hint": "Werde zum Municipium.", "icon": "people", "reward": 400},
	{"id": "rank4", "name": "Kolonie von Rang", "hint": "Werde zur Colonia.", "icon": "people", "reward": 650},
	{"id": "races", "name": "Vier Parteien, ein Ziel", "hint": "Baue einen Circus und lass die Gespanne um die Wette fahren.", "icon": "mood", "reward": 800},
	{"id": "rank5", "name": "Wetteifern mit Rom", "hint": "Werde zur Urbs.", "icon": "people", "reward": 1300},
	{"id": "arch", "name": "Triumph!", "hint": "Setze deiner Stadt mit einem Triumphbogen ein Denkmal.", "icon": "gods", "reward": 1300},
]


const ADDED := [4, 9]        ## „Holz und Stein“ und „Vom Korn zum Brot“ kamen später dazu


## Stelle in der Liste aus einem Spielstand. Neuere nennen das Ziel beim Namen (leer = alle geschafft).
static func resume(index: int, id: Variant) -> int:
	if id == null:
		for at: int in ADDED:
			if index >= at:
				index += 1
		return mini(index, LIST.size())
	for i in LIST.size():
		if LIST[i].id == id:
			return i
	return LIST.size()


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
		"materials":
			return _built(c, [["lumber_camp"], ["stone_quarry"], ["warehouse"]])
		"temple":
			return _built(c, [Defs.gods.keys().map(func(g): return "temple_" + g)])
		"pottery":
			return _built(c, [["clay_pit"], ["pottery"]])
		"bread":
			return _built(c, [["farm_wheat"], ["mill"], ["bakery"]])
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
