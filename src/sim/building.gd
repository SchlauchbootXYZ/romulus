class_name Building
extends RefCounted
## Ein Gebäude auf der Karte. Alle Gebäudearten teilen sich diese Klasse; die Art (kind) aus den
## Spieldaten bestimmt, welche Felder genutzt werden.

const SIDES := ["px", "ny", "nx", "py"]   ## Wasserseite von Ufergebäuden, in der Reihenfolge der Ausrichtungen

var id: int = 0
var type: String = ""
var def: Dictionary = {}
var x: int = 0
var y: int = 0
var size: int = 1
var kind: String = ""
var variant: int = 0
var roof: int = 0                     ## gewählte Dachfarbe, 0 = wie gemalt (Defs.ROOF_COLORS)
var plaster: int = 0                  ## gewählter Putz, 0 = wie gemalt (Defs.PLASTER_COLORS)
var rot: int = 0                  ## Ausrichtung 0..3 (siehe Defs.FRONTS)
var rot_fixed := false            ## vom Spieler gedreht; sonst wendet sich das Gebäude zur Straße
var side: String = ""             ## Wasserseite bei Ufergebäuden (px, py, nx, ny)

var access := Vector2i(-1, -1)    ## Straßenfeld für Walker
var workers: int = 0
var fire_risk: float = 0.0
var damage: float = 0.0
var burning: int = 0              ## verbleibende Brenndauer in Ticks
var progress: float = 0.0         ## Produktionsfortschritt 0..100
var stock: Dictionary = {}        ## Ware -> Menge (Lager, Markt, Erzeuger-Ausgang, Werkstatt-Eingang)
var incoming: int = 0             ## angekündigte Lieferungen (Einheiten)
var walker_ids: Array = []
var spawn_timer: int = 0
var fertility_factor: float = 1.0
var accept: Dictionary = {}       ## Lager: Ware -> bool

# Wohnhaus
var level: int = 0
var pop: int = 0
var services: Dictionary = {}     ## Dienst -> verbleibende Ticks
var food: Dictionary = {}         ## Nahrung -> Menge (float)
var goods: Dictionary = {}        ## Ware -> Menge (float)
var tax_timer: int = 0
var evolve_timer: int = 0
var devolve_timer: int = 0
var desirability: float = 0.0
var pending_pop: int = 0          ## Einwanderer unterwegs
var missing: String = ""          ## was zur nächsten Stufe fehlt (für die Info-Anzeige)
var problem: String = ""          ## was gerade fehlt und zum Abstieg führt

## Ruine: footprint bleibt belegt, bis sie geräumt wird
var ruin_of: String = ""
## Ruine: was hier stand (type, x, y, size, rot, rot_fixed, variant, side, accept), damit es wieder aufgebaut werden kann
var site: Dictionary = {}


func setup(p_id: int, p_type: String, px: int, py: int) -> void:
	id = p_id
	type = p_type
	def = Defs.building(p_type) if p_type != "ruin" else {"name": "Ruine", "kind": "ruin", "size": 1, "workers": 0,
			"fire": 0, "damage": 0, "desirability": [-3, 2], "cost": 0}
	kind = def.get("kind", "")
	size = int(def.get("size", 1))
	x = px
	y = py
	if kind == "storage":
		for g: String in Defs.all_goods:
			accept[g] = def.get("storage") == "goods" or Defs.goods[g].category == "food"


func is_house() -> bool:
	return kind == "house"


func house_type() -> String:
	return def.get("house_type", "pleb")


func levels() -> Array:
	return Defs.house_levels(house_type())


func capacity() -> int:
	if not is_house():
		return 0
	return int(levels()[level].pop)


func needs_workers() -> int:
	return int(def.get("workers", 0))


func efficiency() -> float:
	var need := needs_workers()
	if need <= 0:
		return 1.0
	return float(workers) / float(need)


func is_active() -> bool:
	return burning == 0 and kind != "ruin" and (needs_workers() == 0 or workers > 0)


func rect() -> Rect2i:
	return Rect2i(x, y, size, size)


func center() -> Vector2:
	return Vector2(x + size * 0.5, y + size * 0.5)


func contains(tx: int, ty: int) -> bool:
	return tx >= x and ty >= y and tx < x + size and ty < y + size


func name() -> String:
	if is_house():
		return levels()[level].name
	return def.get("name", type)


func stock_total() -> int:
	var t := 0
	for g in stock:
		t += int(stock[g])
	return t


func capacity_storage() -> int:
	return int(def.get("capacity", 0))


## Erzeugung im Jahr mit der heutigen Belegschaft, solange der Rohstoff reicht
func yearly_output() -> float:
	return Defs.TICKS_PER_MONTH * 12.0 / float(def.cycle) * float(def.batch) * efficiency() * (fertility_factor if def.get("requires", "") == "fertile" else 1.0)


## Hat das Haus diese Ware oder dieses Nahrungsmittel vorrätig?
func has_ware(good: String) -> bool:
	return float(food.get(good, goods.get(good, 0.0))) >= 0.05


## Rohstoff, der für die nächste Fertigung am dringendsten fehlt; "" = alles da. rounds = Vorrat für so viele Fertigungen
func lacking_input(rounds := 1) -> String:
	var worst := ""
	var least := 1.0
	for g: String in def.get("inputs", {}):
		var share := float(stock.get(g, 0)) / (float(def.inputs[g]) * rounds)
		if share < least:
			least = share
			worst = g
	return worst


func food_types() -> int:
	var n := 0
	for f in food:
		if food[f] >= 0.25:
			n += 1
	return n


## Wuchsstufe eines Feldes: 0 = frisch gepflügt … 4 = reif, 5 = Ernte
func farm_stage() -> int:
	var s := 0
	for limit: float in Defs.FARM_STAGES:
		if progress >= limit:
			s += 1
	return s


## Ansicht, die nach view Vierteldrehungen der Stadt zu sehen ist: 0..3
func shown_turn(view := 0) -> int:
	return ((SIDES.find(side) if side != "" else rot) + view) % 4


## Sprite-Schlüssel für die Darstellung; view = Vierteldrehungen der Stadtansicht, ahead = 1: die nächste Ausbau- oder Reifestufe
func sprite_key(view := 0, ahead := 0) -> String:
	if kind == "ruin":
		return "ruin_%d" % (1 + (x + y) % 2)
	if is_house():
		var ht := "pleb" if house_type() == "pleb" else "villa"
		var stage := level + ahead
		if stage == 0:
			return "house_%s_0_0" % ht
		return "house_%s_%d_%d%s" % [ht, stage, variant % maxi(Defs.house_skins(ht, stage), 1), turn_suffix(shown_turn(view))]
	if kind == "farm" and type.begins_with("farm_"):
		return "%s_%d%s" % [type, farm_stage() + ahead, turn_suffix(shown_turn(view))]
	if type in Defs.VARIED_SPRITES:
		return "%s_%d" % [type, variant % 2]
	if side != "":
		return "%s_%s" % [type, SIDES[shown_turn(view)]]
	return type + turn_suffix(shown_turn(view))


static func turn_suffix(r: int) -> String:
	return "_r%d" % r if r > 0 else ""


## Zahl der unterscheidbaren Ausrichtungen (1 = nicht drehbar)
static func turns(p_type: String) -> int:
	var d := Defs.building(p_type)
	if d.is_empty() or p_type in Defs.VARIED_SPRITES or d.get("requires", "") == "shore" or d.kind in ["road", "path", "plaza", "paving", "terrace", "barrier", "pool", "aqueduct", "avenue"]:
		return 1
	return 4


func look() -> Array:
	return [variant, roof, plaster]


func apply_look(l: Array) -> void:
	variant = int(l[0])
	roof = int(l[1])
	plaster = int(l[2])


func to_dict() -> Dictionary:
	return {
		"id": id, "type": type, "x": x, "y": y, "variant": variant, "roof": roof, "plaster": plaster, "side": side, "rot": rot, "rot_fixed": rot_fixed,
		"access": [access.x, access.y], "workers": workers, "fire": fire_risk, "damage": damage,
		"burning": burning, "progress": progress, "stock": stock, "incoming": incoming,
		"spawn_timer": spawn_timer, "fert": fertility_factor, "accept": accept,
		"level": level, "pop": pop, "services": services, "food": food, "goods": goods,
		"tax_timer": tax_timer, "evolve": evolve_timer, "devolve": devolve_timer,
		"pending_pop": pending_pop, "ruin_of": ruin_of, "site": site, "walkers": walker_ids,
	}


static func from_dict(d: Dictionary) -> Building:
	var b := Building.new()
	b.setup(int(d.id), d.type, int(d.x), int(d.y))
	if b.type == "ruin":
		b.size = 1
	b.variant = int(d.variant)
	b.roof = int(d.get("roof", 0))
	b.plaster = int(d.get("plaster", 0))
	b.side = d.side
	b.rot = int(d.get("rot", 0))
	b.rot_fixed = bool(d.get("rot_fixed", false))
	b.access = Vector2i(int(d.access[0]), int(d.access[1]))
	b.workers = int(d.workers)
	b.fire_risk = float(d.fire)
	b.damage = float(d.damage)
	b.burning = int(d.burning)
	b.progress = float(d.progress)
	b.stock = _int_dict(d.stock)
	b.incoming = int(d.incoming)
	b.spawn_timer = int(d.spawn_timer)
	b.fertility_factor = float(d.fert)
	if not (d.accept as Dictionary).is_empty():
		b.accept.merge(d.accept, true)   # neue Waren behalten ihre Voreinstellung
	b.level = int(d.level)
	b.pop = int(d.pop)
	b.services = _int_dict(d.services)
	b.food = d.food
	b.goods = d.goods
	b.tax_timer = int(d.tax_timer)
	b.evolve_timer = int(d.evolve)
	b.devolve_timer = int(d.devolve)
	b.pending_pop = int(d.pending_pop)
	b.ruin_of = d.ruin_of
	b.site = d.get("site", {})
	b.walker_ids = []
	for w in d.walkers:
		b.walker_ids.append(int(w))
	return b


static func _int_dict(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[k] = int(d[k])
	return out
