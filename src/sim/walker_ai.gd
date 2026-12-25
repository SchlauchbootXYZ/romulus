class_name WalkerAI
extends RefCounted
## Verhalten aller Walker: Dienste, Karren, Einkäufer, Einwanderer, Händler, Vigiles.

const S := Walker.State
const ROAM_SPAWN_INTERVAL := 200   ## Ticks zwischen zwei Dienst-Walkern bei voller Belegschaft
const MAX_ROAMERS := 2
const BUYER_INTERVAL := 120
const CLAIM_TIME := 300            ## Ticks, in denen ein Haus als angemeldet gilt, weil schon jemand dorthin unterwegs ist
const MARKET_FOOD_TARGET := 80
const MARKET_GOODS_TARGET := 40

var city: City
var _visits: Dictionary = {}       ## Dienst -> PackedInt32Array (Tick des letzten Besuchs je Feld)
var _claims: Dictionary = {}       ## Dienst -> Gebäude-ID -> Tick, an dem zuletzt ein Rundgang dorthin geplant wurde
var _around: Dictionary = {}       ## Feldindex -> IDs der Gebäude, die ein Walker von dort aus versorgt
var _links: Dictionary = {}        ## Feldindex -> Schritte zu den Nachbarfeldern (siehe _steps)
var _queue_tick := -1
var _queued := 0                   ## Rundgänge, die in diesem Tick angemeldet wurden


func _init(c: City) -> void:
	city = c
	c.building_added.connect(func(_b): _forget_map())
	c.building_removed.connect(func(_b): _forget_map())
	c.tiles_changed.connect(func(_r): _forget_map())


func _forget_map() -> void:
	_around.clear()
	_links.clear()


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
	var p := _route(w, w.tile, dest, state)
	if p.is_empty():
		return false
	w.state = state
	w.set_path(p)
	return true


## Weg, der gesperrte Torbögen meidet. Zum Feuer, nach Hause und aus der Stadt hinaus kommt man notfalls auch hindurch,
## damit niemand vor einem Tor festsitzt, das hinter ihm geschlossen wurde.
func _route(w: Walker, from: Vector2i, dest: Vector2i, state: int) -> Array[Vector2i]:
	var p := city.road_path(from, dest, w.type)
	if p.is_empty() and (state != S.GO or w.role == "fire"):
		p = city.road_path(from, dest)
	return p


## Ein Gebäude ist umgezogen: Wer zu seiner alten Tür unterwegs ist, nimmt ab dem nächsten Feld den neuen Weg.
func reroute(b: Building, old_door: Vector2i) -> void:
	if not city.has_access(b):
		return
	for w: Walker in city.walkers.values():
		if (w.home != b.id and w.target != b.id) or not w.has_path() or w.path.back() != old_door:
			continue
		var p := _route(w, w.next, b.access, w.state)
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
		if not city.walkers.has(w.id) or w.role == "fire" and w.next != w.tile:
			return      # entfernt oder gerade zu einem Feuer gerufen
	if w.state == S.ROAM and w.path.is_empty():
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
		var paved := on_water or city.map.has_road(n.x, n.y)
		if not paved or not on_water and w.role != "fire" and not city.may_enter(w.type, n):
			# Straße abgerissen oder Torbogen inzwischen gesperrt: neu planen
			if w.state == S.ROAM:
				_return_home(w)
				return
			if _go(w, w.path.back(), w.state):
				return
			if not paved:
				_remove(w)
				return
			# kein Umweg: Wer schon unterwegs ist, darf noch hindurch
		w.set_next(n)
	elif w.state == S.ROAM:
		_return_home(w)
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


## Zielloses Schlendern, solange es nichts zu versorgen gibt
func _roam_next(w: Walker) -> Vector2i:
	var visits: PackedInt32Array = _visit_array(w.service)
	var best := w.tile
	var best_score := 1 << 30
	var options := 0
	for d in 4:
		var t: Vector2i = w.tile + Walker.DIRS[d]
		if t == w.last or not city.map.in_bounds(t.x, t.y) or not city.map.has_road(t.x, t.y) or not city.may_enter(w.type, t):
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
		"roam" when w.steps == 0:
			_start_tour(w)
		_:
			_return_home(w)


func _leave_map(w: Walker) -> void:
	var dest := city.map.exit if city.connected(w.tile, city.map.exit, w.type) or not city.connected(w.tile, city.map.entry, w.type) else city.map.entry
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
	_queue_tour(w)


## Rundgänge zu planen kostet Rechenzeit: Je Tick bricht nur einer auf, die übrigen warten kurz an der Tür.
func _queue_tour(w: Walker) -> void:
	if _queue_tick != city.tick:
		_queue_tick = city.tick
		_queued = 0
	_queued += 1
	w.state = S.WAIT
	w.wait = _queued


func _start_tour(w: Walker) -> void:
	w.state = S.ROAM
	_serve(w)
	if w.role == "fire":
		return      # schon vor der eigenen Tür zu einem Brand gerufen
	var tour := _plan_tour(w)
	if tour.size() > 1:
		w.set_path(tour)
		return
	w.dir = city.rng.randi_range(0, 3)
	var n := _roam_next(w)
	if n == w.tile:
		w.state = S.DONE
	else:
		w.set_next(n)


# ================================================================ Rundgänge
## Plant den Rundgang eines Dienstleisters: höchstens ROAM_DISTANCE Felder, Strecke für Strecke dorthin, wo er auf
## dem kürzesten Weg am meisten gebraucht wird. Was er dabei versorgt, gilt für andere Rundgänge als angemeldet.
func _plan_tour(w: Walker) -> Array[Vector2i]:
	var tour: Array[Vector2i] = [w.tile]
	var needs := {}                    # Gebäude-ID -> Dringlichkeit, 0 = auf diesem Rundgang schon versorgt
	var at := city.map.idx(w.tile.x, w.tile.y)
	for id in _served_from(at):
		needs[id] = 0.0
	if not _claims.has(w.service):
		_claims[w.service] = {}
	var left := Defs.ROAM_DISTANCE
	while left > 0:
		var leg := _best_leg(w, at, left, needs)
		if leg.is_empty():
			break
		for i in leg:
			tour.append(Vector2i(i % city.map.size, i / city.map.size))
			for id in _served_from(i):
				if needs.get(id, 0.0) > 0.0:
					needs[id] = 0.0
					_claims[w.service][id] = city.tick
		at = leg[-1]
		left -= leg.size()
	return tour


## Lohnendste Strecke ab einem Straßenfeld als Feldindizes ohne das Startfeld: Breitensuche, die unter gleich kurzen
## Wegen den mit dem größten Bedarf behält und das Ziel mit dem besten Verhältnis von Bedarf zu Länge wählt.
func _best_leg(w: Walker, start: int, reach: int, needs: Dictionary) -> PackedInt32Array:
	var gates := city.map.gates
	var bit := int(Defs.pass_bits.get(w.type, 0))
	var gain := {start: 0.0}
	var from := {}
	var layer := {start: true}
	var best := -1
	var best_score := 0.0
	for d in range(1, reach + 1):
		var next := {}
		for t: int in layer:
			var so_far: float = gain[t]
			for step: Array in _steps(t):
				var q: int = step[0]
				var known := next.has(q)
				if not known and gain.has(q) or gates[q] & bit:
					continue
				var sum: float = so_far + step[1]
				for id: int in step[2]:
					if not needs.has(id):
						needs[id] = _need(city.buildings[id], w)
					sum += needs[id]
				if not known or sum > gain[q]:
					gain[q] = sum
					from[q] = t
					next[q] = true
		for q: int in next:
			var score: float = gain[q] / (d + 3.0)
			if score > best_score:
				best_score = score
				best = q
		layer = next
	var leg := PackedInt32Array()
	while best >= 0 and best != start:
		leg.append(best)
		best = from[best]
	leg.reverse()
	return leg


## Schritte von einem Straßenfeld zu seinen Nachbarn: [Feldindex, Abzug, Gebäude, die erst von dort aus versorgt werden]
func _steps(i: int) -> Array:
	if _links.has(i):
		return _links[i]
	var out := []
	var here := _served_from(i)
	for d: Vector2i in Walker.DIRS:
		var t := Vector2i(i % city.map.size, i / city.map.size) + d
		if not city.map.has_road(t.x, t.y):
			continue
		var q := city.map.idx(t.x, t.y)
		var more := PackedInt32Array()
		for id in _served_from(q):
			if not id in here:
				more.append(id)
		# auf großen Plätzen am Rand entlang gehen, dort stehen die Häuser
		out.append([q, -0.001 if _inside_plaza(t) else 0.0, more])
	_links[i] = out
	return out


## Gebäude im Umkreis eines Straßenfelds
func _served_from(i: int) -> PackedInt32Array:
	if _around.has(i):
		return _around[i]
	var out := PackedInt32Array()
	var n := city.map.size
	var r := Defs.SERVICE_RADIUS
	for y in range(maxi(i / n - r, 0), mini(i / n + r + 1, n)):
		for x in range(maxi(i % n - r, 0), mini(i % n + r + 1, n)):
			var id := city.map.occupant[y * n + x]
			if id != 0 and not id in out:
				out.append(id)
	_around[i] = out
	return out


## Wie dringend ein Gebäude den Dienst braucht. Das Quadrat zieht lange Vernachlässigtes nach vorn, auch wenn es
## abseits liegt; was frisch versorgt ist, zählt fast nichts.
func _need(b: Building, w: Walker) -> float:
	if b.kind == "ruin" or b.burning > 0:
		return 0.0
	var claims: Dictionary = _claims[w.service]
	var since: int = city.tick - claims.get(b.id, city.tick - Defs.SERVICE_DURATION)
	var waited := clampf(float(since) / Defs.SERVICE_DURATION, 0.0, 4.0)
	var u := 0.0
	match w.service:
		"fire":
			u = maxf(b.fire_risk / 40.0, 0.05) if b.is_house() or int(b.def.get("fire", 0)) > 0 else 0.0
		"repair":
			u = maxf(b.damage / 40.0, 0.05) if b.is_house() or int(b.def.get("damage", 0)) > 0 else 0.0
		"market":
			u = _market_need(b, w) * maxf(waited, 0.3)
		_:
			if not b.is_house():
				return 0.0
			var left: int = b.tax_timer if w.service == "tax" else b.services.get(w.service, 0)
			u = 1.0 - float(left) / Defs.SERVICE_DURATION if left > 0 else maxf(waited, 1.0)
			if b.pop == 0:
				u *= 0.3 if w.service != "tax" else 0.0
	return u * u * (0.1 if since < CLAIM_TIME else 1.0)


## Anteil dessen, was der Markt der Marktfrau führt und dem Haus fehlt (0..1)
func _market_need(h: Building, w: Walker) -> float:
	var m: Building = city.buildings.get(w.home)
	if m == null or h.pop <= 0:
		return 0.0
	var lack := 0.0
	var kinds := 0
	for g: String in m.stock:
		if int(m.stock[g]) <= 0:
			continue
		kinds += 1
		var food: bool = Defs.goods[g].category == "food"
		var have: float = (h.food if food else h.goods).get(g, 0.0)
		lack += clampf(1.0 - have / maxf(1.0, h.pop * 0.15), 0.0, 1.0)
	return lack / kinds if kinds > 0 else 0.0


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
		_queue_tour(w)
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
		if s.kind != "storage" or not s.is_active() or not city.connected(b.access, s.access, "market_buyer"):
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
		if d == from or not city.has_access(d) or not city.connected(from.access, d.access, "cart"):
			continue
		if d.burning > 0:
			continue
		var score := absi(d.x - from.x) + absi(d.y - from.y)
		match d.kind:
			"workshop":
				if not d.def.inputs.has(good) or not d.is_active():
					continue
				if int(d.stock.get(good, 0)) + _incoming(d, good) + amount > int(d.def.inputs[good]) * 3:
					continue
				score -= 1000
			"storage":
				if not d.is_active() or not d.accept.get(good, false):
					continue
				var room := d.capacity_storage()
				if d.def.get("storage") == "goods" and Defs.goods[good].category != "goods":
					room = int(room * Defs.RAW_SHARE)
					if Defs.goods[good].category == "raw" and not good in Defs.MATERIALS and int(d.stock.get(good, 0)) + amount > d.capacity_storage() * Defs.PARTS_SHARE:
						continue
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


## Angekündigte Lieferungen einer Ware. Betriebe mit mehreren Rohstoffen zählen sie getrennt, sonst blockiert der eine den anderen.
func _incoming(d: Building, good: String) -> int:
	if d.def.inputs.size() < 2:
		return d.incoming
	var n := 0
	for w: Walker in city.walkers.values():
		if w.role == "cart" and w.target == d.id:
			n += int(w.cargo.get(good, 0))
	return n


func _cart_deliver(w: Walker) -> void:
	var d: Building = city.buildings.get(w.target)
	var total := _cargo_total(w)
	if d == null:
		w.cargo = {}
		_return_home(w)
		return
	d.incoming = maxi(0, d.incoming - total)
	var ok: bool = (d.kind == "workshop" and d.def.inputs.has_all(w.cargo.keys())) or (d.kind == "storage" and d.stock_total() + total <= d.capacity_storage())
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
	# knappster Rohstoff zuerst; ist er nirgends zu haben, der nächste
	var goods: Array = b.def.inputs.keys()
	goods.sort_custom(func(x: String, y: String) -> bool: return int(b.stock.get(x, 0)) * int(b.def.inputs[y]) < int(b.stock.get(y, 0)) * int(b.def.inputs[x]))
	for good: String in goods:
		if int(b.stock.get(good, 0)) + _incoming(b, good) < int(b.def.inputs[good]) * 2 and _fetch(b, good):
			return


func _fetch(b: Building, good: String) -> bool:
	var best: Building = null
	var best_d := 1 << 30
	for s: Building in city.buildings.values():
		if s.kind != "storage" or not s.is_active() or int(s.stock.get(good, 0)) <= 0:
			continue
		if not city.connected(b.access, s.access, "cart"):
			continue
		var d := absi(s.x - b.x) + absi(s.y - b.y)
		if d < best_d:
			best_d = d
			best = s
	if best == null:
		return false
	var w := _spawn("cart", "getter", b, b.access)
	w.target = best.id
	w.service = ""
	w.cargo = {}
	w.partner = good
	if not _go(w, best.access):
		city.walkers.erase(w.id)
		b.walker_ids.erase(w.id)
		return false
	return true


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
