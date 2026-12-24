class_name Trade
extends RefCounted
## Handelsrouten zu den Städten des Mittelmeers, Import-/Exporteinstellungen je Ware.

const VISIT_INTERVAL := 4 * Defs.TICKS_PER_MONTH   ## Abstand zwischen zwei Besuchen je Route
const MAX_PER_VISIT := 40                           ## Einheiten je Ware und Besuch
const IMPORT_MARKUP := 1.4

var city: City
## Partner -> {kind: "land"/"sea", open: bool, sold: {Ware: n}, bought: {Ware: n}, timer: int}
var routes: Dictionary = {}
## Ware -> {mode: "none"/"import"/"export", keep: int}
var settings: Dictionary = {}
var history: Array = []    ## letzte Handelsereignisse (für die Weltkarte)


func _init(c: City) -> void:
	city = c
	for g in Defs.all_goods:
		settings[g] = {"mode": "none", "keep": 40}


func init_routes(map_id: String) -> void:
	routes = {}
	var partners: Dictionary = Defs.maps[map_id].partners
	for p: String in partners:
		routes[p] = {"kind": partners[p], "open": false, "sold": {}, "bought": {}, "timer": 0}


func partner(p: String) -> Dictionary:
	return Defs.trade_cities.get(p, {})


func route_cost(p: String) -> int:
	var a: Array = Defs.maps[city.map_id].world_pos
	var b: Array = partner(p).pos
	var dist := Vector2(a[0], a[1]).distance_to(Vector2(b[0], b[1]))
	var base := 350.0 if routes[p].kind == "land" else 600.0
	var cost := base + dist * 80.0
	if routes[p].kind == "sea":
		cost *= 1.0 - city.perk("route")
	return int(round(cost / 50.0)) * 50


func is_open(p: String) -> bool:
	return routes.has(p) and routes[p].open


## Warum (noch) nicht gehandelt werden kann – "" wenn alles bereit ist.
func blocker(p: String) -> String:
	if routes[p].kind == "sea":
		if city.map.sea_entry.x < 0:
			return "Diese Karte hat keinen Zugang zum Meer."
		if _find_dock() == null:
			return "Es fehlt ein Hafen mit Arbeitern."
	else:
		if _find_land_storage() == null:
			return "Es fehlt ein Lagerhaus mit Arbeitern und Anschluss an die Via."
	return ""


func open_route(p: String) -> bool:
	if not routes.has(p) or routes[p].open:
		return false
	var cost := route_cost(p)
	if not city.can_pay(cost):
		return false
	city.spend(cost, "construction")
	routes[p].open = true
	routes[p].timer = Defs.TICKS_PER_MONTH
	city.message.emit("Handelsroute nach %s eröffnet." % partner(p).name, "trade", Vector2i(-1, -1))
	return true


func mode(g: String) -> String:
	return settings[g].mode


func keep(g: String) -> int:
	return int(settings[g].keep)


func set_mode(g: String, m: String) -> void:
	settings[g].mode = m


func set_keep(g: String, k: int) -> void:
	settings[g].keep = clampi(k, 0, 400)


func is_export(g: String) -> bool:
	return settings[g].mode == "export"


func sell_price(g: String) -> int:
	var p := float(Defs.goods[g].price)
	if city.effects.get("mercury_blessing", 0) > 0:
		p *= 1.25
	p *= 1.0 + city.perk("sell")
	return maxi(1, int(round(p)))


func buy_price(g: String) -> int:
	var p := float(Defs.goods[g].price) * IMPORT_MARKUP
	if city.effects.get("mercury_blessing", 0) > 0:
		p *= 0.85
	return maxi(1, int(round(p)))


## So viel nimmt ein Händler je Ware höchstens mit
func visit_limit(sea: bool) -> int:
	return MAX_PER_VISIT + (int(city.perk("cargo")) if sea else 0)


func new_year() -> void:
	for p in routes:
		routes[p].sold = {}
		routes[p].bought = {}


func update() -> void:
	for p: String in routes:
		var r: Dictionary = routes[p]
		if not r.open:
			continue
		r.timer = int(r.timer) - 60
		if r.timer > 0:
			continue
		r.timer = int(VISIT_INTERVAL * (1.0 - (city.perk("visits") if r.kind == "sea" else 0.0)))
		_send(p)


func _has_business(p: String) -> bool:
	var info := partner(p)
	var r: Dictionary = routes[p]
	for g: String in info.buys:
		if mode(g) == "export" and int(r.sold.get(g, 0)) < int(info.buys[g]):
			return true
	for g: String in info.sells:
		if mode(g) == "import" and int(r.bought.get(g, 0)) < int(info.sells[g]):
			return true
	return false


func _send(p: String) -> void:
	for w: Walker in city.walkers.values():
		if w.partner == p and (w.role == "caravan" or w.role == "ship"):
			return
	if not _has_business(p) or blocker(p) != "":
		return
	var sea: bool = routes[p].kind == "sea"
	var target: Building = _find_dock() if sea else _find_land_storage()
	if target:
		city.walker_ai.spawn_trader(p, sea, target)


func _find_dock() -> Building:
	if city.map.sea_entry.x < 0:
		return null
	for b: Building in city.buildings.values():
		if b.kind == "dock" and b.is_active() and city.has_access(b):
			return b
	return null


func _find_land_storage() -> Building:
	var best: Building = null
	for b: Building in city.buildings.values():
		if b.kind != "storage" or not b.is_active() or not city.has_access(b):
			continue
		if not city.connected(city.map.entry, b.access, "caravan"):
			continue
		if best == null or (b.def.get("storage") == "goods" and best.def.get("storage") != "goods"):
			best = b
	return best


## Lager, die vom Handelsplatz aus über Straßen erreichbar sind
func _storages_near(b: Building) -> Array:
	var out := []
	for s: Building in city.buildings.values():
		if s.kind == "storage" and s.is_active() and city.has_access(s) and city.connected(s.access, b.access):
			out.append(s)
	return out


func trade_with(w: Walker, at: Building) -> void:
	if not routes.has(w.partner):
		return
	var info := partner(w.partner)
	var r: Dictionary = routes[w.partner]
	var storages := _storages_near(at)
	if storages.is_empty():
		return
	var limit := visit_limit(r.kind == "sea")
	var income := 0
	var cost := 0
	var lines := []
	# Export: was die Partnerstadt kauft
	for g: String in info.buys:
		if mode(g) != "export":
			continue
		var quota := int(info.buys[g]) - int(r.sold.get(g, 0))
		var total := 0
		for s: Building in storages:
			total += int(s.stock.get(g, 0))
		var amount := mini(mini(quota, limit), total - keep(g))
		if amount <= 0:
			continue
		var left := amount
		for s: Building in storages:
			var take := mini(left, int(s.stock.get(g, 0)))
			if take > 0:
				s.stock[g] = int(s.stock[g]) - take
				left -= take
		r.sold[g] = int(r.sold.get(g, 0)) + amount
		income += amount * sell_price(g)
		lines.append("%d %s verkauft" % [amount, Defs.good_name(g)])
	# Import: was die Partnerstadt verkauft
	for g: String in info.sells:
		if mode(g) != "import":
			continue
		var quota := int(info.sells[g]) - int(r.bought.get(g, 0))
		var total := 0
		for s: Building in storages:
			total += int(s.stock.get(g, 0))
		var amount := mini(mini(quota, limit), keep(g) - total)
		var price := buy_price(g)
		amount = mini(amount, (city.treasury - cost) / price)
		if amount <= 0:
			continue
		var placed := 0
		for s: Building in storages:
			if not s.accept.get(g, false):
				continue
			var free := s.capacity_storage() - s.stock_total() - s.incoming
			var put := mini(free, amount - placed)
			if put > 0:
				s.stock[g] = int(s.stock.get(g, 0)) + put
				placed += put
		if placed <= 0:
			continue
		r.bought[g] = int(r.bought.get(g, 0)) + placed
		cost += placed * price
		lines.append("%d %s gekauft" % [placed, Defs.good_name(g)])
	if income > 0:
		city.earn(income, "exports")
	if cost > 0:
		city.spend(cost, "imports")
	if not lines.is_empty():
		var who := "Schiff" if w.role == "ship" else "Karawane"
		var text := "%s aus %s: %s (%+d Dn)." % [who, info.name, ", ".join(lines), income - cost]
		history.push_front({"date": city.date_text(), "text": text})
		if history.size() > 20:
			history.pop_back()
		city.message.emit(text, "trade", Vector2i(at.x, at.y))


func to_dict() -> Dictionary:
	return {"routes": routes, "settings": settings, "log": history}


func from_dict(d: Dictionary) -> void:
	routes = d.routes
	for g in d.settings:
		settings[g] = d.settings[g]
	history = d.get("log", [])
