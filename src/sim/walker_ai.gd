class_name WalkerAI
extends RefCounted
## Verhalten aller Walker: Dienste, Karren, Einkäufer, Einwanderer, Händler, Vigiles.

const S := Walker.State
const ROAM_SPAWN_INTERVAL := 200   ## Ticks zwischen zwei Dienst-Walkern bei voller Belegschaft
const MAX_ROAMERS := 2
const BUYER_INTERVAL := 120
const MARKET_FOOD_TARGET := 80
const MARKET_GOODS_TARGET := 40

var city: City
var _visits: Dictionary = {}       ## Dienst -> PackedInt32Array (Tick des letzten Besuchs je Feld)


func _init(c: City) -> void:
	city = c


# ================================================================ Erzeugen / Entfernen
func _spawn(type: String, role: String, home: Building, start: Vector2i) -> Walker:
	var w := Walker.new()
	w.id = city.next_id
	city.next_id += 1
	w.type = type
	w.role = role
	w.home = home.id if home else 0
	w.tile = start
	w.next = start
	w.last = start
	city.walkers[w.id] = w
	if home:
		home.walker_ids.append(w.id)
	return w


func _remove(w: Walker) -> void:
	city.walkers.erase(w.id)
	var home: Building = city.buildings.get(w.home)
	if home:
		home.walker_ids.erase(w.id)
		if w.role == "immigrant" and w.group > 0:
			home.pending_pop = maxi(0, home.pending_pop - w.group)
	if w.target != 0 and w.cargo.size() > 0 and w.role == "cart":
		var t: Building = city.buildings.get(w.target)
		if t:
			t.incoming = maxi(0, t.incoming - _cargo_total(w))


func _count(b: Building, role: String) -> int:
	var n := 0
	for wid in b.walker_ids:
		var w: Walker = city.walkers.get(wid)
		if w and w.role == role:
			n += 1
	return n


static func _cargo_total(w: Walker) -> int:
	var t := 0
	for g in w.cargo:
		t += int(w.cargo[g])
	return t


func _go(w: Walker, dest: Vector2i, state: int = S.GO) -> bool:
	var p := city.road_path(w.tile, dest)
	if p.is_empty():
		return false
	w.state = state
	w.set_path(p)
	return true


## Ein Gebäude ist umgezogen: Wer zu seiner alten Tür unterwegs ist, nimmt ab dem nächsten Feld den neuen Weg.
func reroute(b: Building, old_door: Vector2i) -> void:
	if not city.has_access(b):
		return
	for w: Walker in city.walkers.values():
		if (w.home != b.id and w.target != b.id) or not w.has_path() or w.path.back() != old_door:
			continue
		var p := city.road_path(w.next, b.access)
		if p.is_empty():
			continue
		if w.next != w.tile:
			p.push_front(w.tile)
		w.set_path(p)


# ================================================================ Haupt-Update
func update_all() -> void:
	for w: Walker in city.walkers.values():
		if not city.walkers.has(w.id):
			continue
		_update(w)


func _update(w: Walker) -> void:
	match w.state:
		S.DONE:
			_remove(w)
			return
		S.WAIT:
			w.wait -= 1
			if w.wait <= 0:
				_wait_done(w)
			return
	w.pace = Defs.PATH_PACE if city.map.roads[city.map.idx(w.tile.x, w.tile.y)] == CityMap.PATH else 1.0
	if w.next == w.tile:
		_arrived(w)
	elif w.advance():
		_arrived(w)


## Walker hat ein neues Feld erreicht (oder steht und braucht ein neues Ziel)
func _arrived(w: Walker) -> void:
	var on_water := w.role == "ship"
	if not on_water and not city.map.has_road(w.tile.x, w.tile.y):
		_remove(w)
		return
	if w.state == S.ROAM or (w.state == S.RETURN and w.service != ""):
		_serve(w)
		if not city.walkers.has(w.id):
			return
	if w.state == S.ROAM:
		if w.steps >= Defs.ROAM_DISTANCE:
			_return_home(w)
			return
		var n := _roam_next(w)
		if n == w.tile:
			_return_home(w)
		else:
			w.set_next(n)
		return
	# Pfad folgen
	w.path_index += 1
	if w.path_index < w.path.size():
		var n: Vector2i = w.path[w.path_index]
		if not on_water and not city.map.has_road(n.x, n.y):
			# Straße wurde abgerissen: neu planen
			if not _go(w, w.path.back(), w.state):
				_remove(w)
			return
		w.set_next(n)
	else:
		w.next = w.tile
		_path_end(w)


func _return_home(w: Walker) -> void:
	var home: Building = city.buildings.get(w.home)
	if home == null or not city.has_access(home):
		w.state = S.DONE
		return
	if w.tile == home.access:
		w.state = S.DONE
		return
	if not _go(w, home.access, S.RETURN):
		w.state = S.DONE


func _roam_next(w: Walker) -> Vector2i:
	var visits: PackedInt32Array = _visit_array(w.service)
	var best := w.tile
	var best_score := 1 << 30
	var options := 0
	for d in 4:
		var t: Vector2i = w.tile + Walker.DIRS[d]
		if t == w.last or not city.map.in_bounds(t.x, t.y) or not city.map.has_road(t.x, t.y):
			continue
		options += 1
		var score := visits[city.map.idx(t.x, t.y)] + city.rng.randi_range(0, 40)
		if _inside_plaza(t):
			score += 2000   # am Rand entlang gehen, dort stehen die Häuser
		if d == w.dir:
			score -= 30
		if score < best_score:
			best_score = score
			best = t
	if options == 0 and w.last != w.tile and city.map.has_road(w.last.x, w.last.y):
		best = w.last   # Sackgasse: umkehren
	if best != w.tile:
		visits[city.map.idx(best.x, best.y)] = city.tick
	return best


## Platzfeld, das ringsum von Platz umgeben ist
func _inside_plaza(t: Vector2i) -> bool:
	for d: Vector2i in [Vector2i.ZERO] + Walker.DIRS:
		var n := t + d
		if not city.map.in_bounds(n.x, n.y) or city.map.roads[city.map.idx(n.x, n.y)] != CityMap.PLAZA:
			return false
	return true


func _visit_array(service: String) -> PackedInt32Array:
	if not _visits.has(service):
		var a := PackedInt32Array()
		a.resize(city.map.size * city.map.size)
		_visits[service] = a
	return _visits[service]


func _serve(w: Walker) -> void:
	if w.service == "":
		return
	city.apply_service(w.service, w.tile, w)


func _path_end(w: Walker) -> void:
	match w.role:
		"immigrant":
			var b: Building = city.buildings.get(w.home)
			if b and b.is_house() and w.state == S.GO:
				var n := w.group
				w.group = 0
				city.immigrant_arrived(b, n)
				w.state = S.DONE
			else:
				_become_emigrant(w)
		"emigrant", "leave":
			w.state = S.DONE
		"cart":
			if w.state == S.GO:
				_cart_deliver(w)
			else:
				w.state = S.DONE
		"getter", "buyer":
			if w.state == S.GO:
				_pickup(w)
			else:
				_unload_home(w)
		"fire":
			_fight_fire(w)
		"caravan":
			if w.state == S.GO:
				w.state = S.WAIT
				w.wait = 40
			else:
				w.state = S.DONE
		"ship":
			if w.state == S.GO:
				w.state = S.WAIT
				w.wait = 160
			else:
				w.state = S.DONE
		_:
			w.state = S.DONE


func _wait_done(w: Walker) -> void:
	match w.role:
		"caravan":
			var b: Building = city.buildings.get(w.target)
			if b:
				city.trade.trade_with(w, b)
			_leave_map(w)
		"ship":
			var b: Building = city.buildings.get(w.target)
			if b:
				city.trade.trade_with(w, b)
			var p := city.water_grid.get_id_path(w.tile, city.map.sea_entry)
			if p.is_empty():
				w.state = S.DONE
			else:
				w.state = S.LEAVE
				w.set_path(p)
		_:
			_return_home(w)


func _leave_map(w: Walker) -> void:
	var dest := city.map.exit if city.connected(w.tile, city.map.exit) else city.map.entry
	if not _go(w, dest, S.LEAVE):
		w.state = S.DONE


func _become_emigrant(w: Walker) -> void:
	w.role = "emigrant"
	w.type = "emigrant"
	w.group = 0
	_leave_map(w)


# ================================================================ Dienstgebäude
func service_building(b: Building) -> void:
	if not b.is_active() or not city.has_access(b):
		return
	b.spawn_timer -= 10
	if b.spawn_timer > 0:
		return
	if _count(b, "roam") >= MAX_ROAMERS:
		return
	b.spawn_timer = int(ROAM_SPAWN_INTERVAL / maxf(0.25, b.efficiency()))
	var w := _spawn(b.def.walker, "roam", b, b.access)
	w.service = b.def.service
	w.state = S.ROAM
	w.dir = city.rng.randi_range(0, 3)
	_arrived_first(w)


func _arrived_first(w: Walker) -> void:
	_serve(w)
	var n := _roam_next(w)
	if n == w.tile:
		w.state = S.DONE
	else:
		w.set_next(n)


# ================================================================ Markt
func market_building(b: Building) -> void:
	if not b.is_active() or not city.has_access(b):
		return
	# Marktfrau
	b.spawn_timer -= 10
	if b.spawn_timer <= 0 and _count(b, "roam") < MAX_ROAMERS and b.stock_total() > 0:
		b.spawn_timer = int(ROAM_SPAWN_INTERVAL / maxf(0.25, b.efficiency()))
		var w := _spawn("market_lady", "roam", b, b.access)
		w.service = "market"
		w.state = S.ROAM
		w.dir = city.rng.randi_range(0, 3)
		_arrived_first(w)
	# Einkäuferin
	b.progress -= 10.0
	if b.progress > 0.0 or _count(b, "buyer") > 0:
		return
	b.progress = BUYER_INTERVAL
	var wanted := _market_wants(b)
	if wanted.is_empty():
		return
	# Der Gang soll sich lohnen: Ein ferner Speicher mit allem, was ausgegangen ist, schlägt den nahen mit einem Rest Fisch.
	var best: Building = null
	var best_score := 0.0
	for s: Building in city.buildings.values():
		if s.kind != "storage" or not s.is_active() or not city.connected(b.access, s.access):
			continue
		var gain := 0.0
		for g: String in wanted:
			var target := _market_target(g)
			var have := int(b.stock.get(g, 0))
			gain += minf(int(s.stock.get(g, 0)), target - have) / target * (2.0 if have == 0 else 1.0)
		var score := gain / (absi(s.x - b.x) + absi(s.y - b.y) + 20.0)
		if score > best_score:
			best_score = score
			best = s
	if best == null:
		return
	var w := _spawn("market_buyer", "buyer", b, b.access)
	w.target = best.id
	if not _go(w, best.access):
		_remove(w)


static func _market_target(good: String) -> int:
	return MARKET_FOOD_TARGET if Defs.goods[good].category == "food" else MARKET_GOODS_TARGET


func _market_wants(b: Building) -> Array:
	var out := []
	for f in Defs.food_goods:
		if int(b.stock.get(f, 0)) < MARKET_FOOD_TARGET / 2:
			out.append(f)
	for g in Defs.HOUSE_GOODS:
		if int(b.stock.get(g, 0)) < MARKET_GOODS_TARGET / 2:
			out.append(g)
	return out


## Die Marktfrau versorgt ein Haus aus dem Vorrat ihres Marktes.
func sell_to_house(w: Walker, h: Building) -> void:
	var m: Building = city.buildings.get(w.home)
	if m == null or h.pop <= 0:
		return
	var avail := []
	for f in Defs.food_goods:
		if int(m.stock.get(f, 0)) > 0:
			avail.append(f)
	if not avail.is_empty():
		var per_type := maxf(1.0, h.pop * 0.4 / avail.size())
		for f in avail:
			var have: float = h.food.get(f, 0.0)
			if have < per_type * 0.7:
				var take := mini(int(m.stock[f]), ceili(per_type - have))
				m.stock[f] = int(m.stock[f]) - take
				h.food[f] = have + take
	for g in Defs.HOUSE_GOODS:
		var stock := int(m.stock.get(g, 0))
		if stock <= 0:
			continue
		var want := maxf(1.0, h.pop * 0.15)
		var have: float = h.goods.get(g, 0.0)
		if have < want * 0.5:
			var take := mini(stock, ceili(want - have))
			m.stock[g] = stock - take
			h.goods[g] = have + take


# ================================================================ Karren
## Erzeuger schickt einen Karren mit seiner Ware los.
func dispatch_cart(b: Building) -> void:
	if not city.has_access(b) or _count(b, "cart") >= 3:
		return
	var good: String = b.def.produces
	var amount := mini(int(b.stock.get(good, 0)), Defs.CART_LOAD)
	if amount <= 0:
		return
	var dest := find_destination(good, amount, b)
	if dest == null:
		return
	var w := _spawn("cart", "cart", b, b.access)
	w.target = dest.id
	w.cargo = {good: amount}
	if not _go(w, dest.access):
		city.walkers.erase(w.id)
		b.walker_ids.erase(w.id)
		return
	b.stock[good] = int(b.stock[good]) - amount
	dest.incoming += amount


## Bestes Ziel für eine Ladung: zuerst Werkstätten, die den Rohstoff brauchen, dann Speicher.
func find_destination(good: String, amount: int, from: Building) -> Building:
	var best: Building = null
	var best_score := 1 << 30
	for d: Building in city.buildings.values():
		if d == from or not city.has_access(d) or not city.connected(from.access, d.access):
			continue
		if d.burning > 0:
			continue
		var score := absi(d.x - from.x) + absi(d.y - from.y)
		match d.kind:
			"workshop":
				if d.def.consumes != good or not d.is_active():
					continue
				if int(d.stock.get(good, 0)) + d.incoming + amount > int(d.def.batch) * 3:
					continue
				score -= 1000
			"storage":
				if not d.is_active() or not d.accept.get(good, false):
					continue
				var room := d.capacity_storage()
				if d.def.get("storage") == "goods" and Defs.goods[good].category != "goods":
					room = int(room * Defs.RAW_SHARE)
				if d.stock_total() + d.incoming + amount > room:
					continue
				# Nahrung bevorzugt in den Kornspeicher
				if Defs.goods[good].category == "food" and d.def.get("storage") == "food":
					score -= 200
			_:
				continue
		if score < best_score:
			best_score = score
			best = d
	return best


func _cart_deliver(w: Walker) -> void:
	var d: Building = city.buildings.get(w.target)
	var total := _cargo_total(w)
	if d == null:
		w.cargo = {}
		_return_home(w)
		return
	d.incoming = maxi(0, d.incoming - total)
	var ok := d.kind == "workshop" or (d.kind == "storage" and d.stock_total() + total <= d.capacity_storage())
	if not ok:
		# Neues Ziel suchen
		for g in w.cargo:
			var nd := find_destination(g, int(w.cargo[g]), d)
			if nd and _go(w, nd.access):
				w.target = nd.id
				nd.incoming += total
				return
		w.cargo = {}
		_return_home(w)
		return
	for g in w.cargo:
		d.stock[g] = int(d.stock.get(g, 0)) + int(w.cargo[g])
	w.cargo = {}
	w.target = 0
	w.state = S.WAIT
	w.wait = 12


# ================================================================ Abholer (Werkstatt / Markt)
## Werkstatt holt fehlende Rohstoffe aus einem Lager.
func request_input(b: Building) -> void:
	if not b.is_active() or not city.has_access(b) or _count(b, "getter") > 0:
		return
	var good: String = b.def.consumes
	if int(b.stock.get(good, 0)) + b.incoming >= int(b.def.batch) * 2:
		return
	var best: Building = null
	var best_d := 1 << 30
	for s: Building in city.buildings.values():
		if s.kind != "storage" or not s.is_active() or int(s.stock.get(good, 0)) <= 0:
			continue
		if not city.connected(b.access, s.access):
			continue
		var d := absi(s.x - b.x) + absi(s.y - b.y)
		if d < best_d:
			best_d = d
			best = s
	if best == null:
		return
	var w := _spawn("cart", "getter", b, b.access)
	w.target = best.id
	w.service = ""
	w.cargo = {}
	w.partner = good
	if not _go(w, best.access):
		city.walkers.erase(w.id)
		b.walker_ids.erase(w.id)


func _pickup(w: Walker) -> void:
	var s: Building = city.buildings.get(w.target)
	var home: Building = city.buildings.get(w.home)
	if s == null or home == null:
		_return_home(w)
		return
	if w.role == "getter":
		var g := w.partner
		var take := mini(int(s.stock.get(g, 0)), Defs.CART_LOAD * 2)
		if take > 0:
			s.stock[g] = int(s.stock[g]) - take
			w.cargo[g] = take
	else:
		var total := 0
		for g in _market_wants(home):
			var want := maxi(0, _market_target(g) - int(home.stock.get(g, 0)))
			var take := mini(want, int(s.stock.get(g, 0)))
			take = mini(take, 160 - total)
			if take > 0:
				s.stock[g] = int(s.stock[g]) - take
				w.cargo[g] = take
				total += take
	w.state = S.WAIT
	w.wait = 15


func _unload_home(w: Walker) -> void:
	var home: Building = city.buildings.get(w.home)
	if home:
		for g in w.cargo:
			home.stock[g] = int(home.stock.get(g, 0)) + int(w.cargo[g])
	w.cargo = {}
	w.state = S.DONE


# ================================================================ Einwanderung
func spawn_immigrant(b: Building, n: int) -> void:
	var w := _spawn("immigrant", "immigrant", b, city.map.entry)
	w.group = n
	w.speed = Defs.WALKER_SPEED * 1.5
	if not _go(w, b.access):
		city.walkers.erase(w.id)
		b.walker_ids.erase(w.id)
		return
	b.pending_pop += n


func spawn_emigrants(b: Building, n: int) -> void:
	if n <= 0:
		return
	var start := b.access
	if start.x < 0 or not city.map.has_road(start.x, start.y):
		return
	var w := _spawn("emigrant", "emigrant", null, start)
	w.group = n
	_leave_map(w)


# ================================================================ Feuer
func alert_prefects(b: Building) -> void:
	if not city.has_access(b):
		return
	var sent := 0
	for w: Walker in city.walkers.values():
		if w.type != "prefect" or w.role != "roam":
			continue
		if absi(w.tile.x - b.x) + absi(w.tile.y - b.y) > 40:
			continue
		if _send_to_fire(w, b):
			sent += 1
			if sent >= 2:
				return
	if sent > 0:
		return
	for p: Building in city.buildings.values():
		if p.type != "prefecture" or not p.is_active() or not city.has_access(p):
			continue
		if absi(p.x - b.x) + absi(p.y - b.y) > 40:
			continue
		var w := _spawn("prefect", "roam", p, p.access)
		w.service = "fire"
		if _send_to_fire(w, b):
			return
		_remove(w)


func _send_to_fire(w: Walker, b: Building) -> bool:
	var p := city.road_path(w.tile, b.access)
	if p.is_empty():
		return false
	w.role = "fire"
	w.target = b.id
	w.state = S.GO
	w.speed = Defs.WALKER_SPEED * 1.6
	w.progress = 0.0
	w.set_path(p)
	return true


## Ein Vigil kommt an einem brennenden Gebäude vorbei
func respond_fire(w: Walker, b: Building) -> void:
	if w.role == "roam" and w.type == "prefect":
		_send_to_fire(w, b)


func _fight_fire(w: Walker) -> void:
	var b: Building = city.buildings.get(w.target)
	w.speed = Defs.WALKER_SPEED
	w.role = "roam"
	w.target = 0
	if b and b.burning > 0:
		if b.burning > 200:
			b.burning = 0
			b.fire_risk = 0.0
			city.building_updated.emit(b)
			city.message.emit("Die Vigiles haben das Feuer gelöscht.", "info", Vector2i(b.x, b.y))
		else:
			city.extinguish(b)
	w.state = S.WAIT
	w.wait = 30


# ================================================================ Handel
## Kornstädte schicken große Zweimaster, alle anderen das übliche Handelsschiff.
static func ship_type(partner: Dictionary) -> String:
	return "ship_corbita" if partner.get("sells", {}).has("wheat") or partner.get("sells", {}).has("marble") else "ship"


func spawn_trader(partner: String, sea: bool, target: Building) -> Walker:
	var w: Walker
	if sea:
		w = _spawn(ship_type(city.trade.partner(partner)), "ship", null, city.map.sea_entry)
		w.speed = Defs.WALKER_SPEED * 0.8
		var dock_tile := dock_water_tile(target)
		var p := city.water_grid.get_id_path(city.map.sea_entry, dock_tile)
		if p.is_empty():
			city.walkers.erase(w.id)
			return null
		w.state = S.GO
		w.set_path(p)
	else:
		var type := "caravan_camel" if city.map_id == "africa" else "caravan"
		w = _spawn(type, "caravan", null, city.map.entry)
		if not _go(w, target.access):
			city.walkers.erase(w.id)
			return null
	w.partner = partner
	w.target = target.id
	return w


## Wasserfeld des Hafens, an dem Schiffe anlegen (Mitte der Wasserkante)
func dock_water_tile(d: Building) -> Vector2i:
	var m := d.size / 2
	match d.side:
		"px": return Vector2i(d.x + d.size - 1, d.y + m)
		"nx": return Vector2i(d.x, d.y + m)
		"py": return Vector2i(d.x + m, d.y + d.size - 1)
		"ny": return Vector2i(d.x + m, d.y)
	return Vector2i(d.x, d.y)
