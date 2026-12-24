class_name Soundscape
extends Node2D
## Umgebungsklang passend zum Bildausschnitt: Brandung am Meer, Gedränge am Markt, Grillen in der Nacht.
##
## Viermal je Sekunde hört sich hear() im sichtbaren Teil der Karte um und schätzt für jede Schleife, wie laut sie sein
## soll (0..1) und woher sie kommt. Was in der Bildmitte liegt, ist lauter; aus der Nähe tritt die Stadt hervor, aus der
## Höhe der Wind. Dazu kommen einzelne Laute (Möwe, Glocke, Hund) und Werkzeugschläge im Takt der gezeigten Arbeiter.
## Reine Darstellung ohne Einfluss auf die Simulation.

const LISTEN_EVERY := 0.25
const RECOUNT_EVERY := 2.0        ## so oft wird die Liste der klingenden Gebäude erneuert
const BLEND := 0.8                ## Sekunden, in denen eine Schleife ihrem Ziel folgt
const SAMPLES := Vector2i(12, 8)  ## Stichproben des Geländes im Bild
const SEA_CELL := 9               ## ein Quadrat dieser Größe voller Wasser gibt es nur auf dem Meer
const VOICES := 10
const STRIKE_GAP := 0.32          ## Schläge je Gebäude höchstens so oft, auch bei hohem Tempo

## Schleife -> [Lautstärke in dB bei Pegel 1, kommt aus einer Richtung, gehört zum Treiben der Stadt (schweigt bei Pause)]
const LOOPS := {
	"wind": [-9.0, false, false], "birds": [-5.0, false, false], "night": [-4.0, false, false],
	"sea": [-4.0, true, false], "river": [-9.0, true, false], "fountain": [-10.0, true, false], "fire": [-1.0, true, true],
	"street": [-8.0, true, true], "market": [-4.0, true, true], "harbour": [-3.0, true, false],
	"arena": [-5.0, true, true], "race": [-5.0, true, true],
}
## Gebäude -> Schleifen, die es speist
const SOURCES := {
	"market": {"market": 1.0}, "forum": {"market": 0.3, "street": 0.6}, "emporium": {"market": 0.4, "harbour": 0.4}, "basilica": {"street": 0.8},
	"senate": {"street": 0.6}, "palace": {"street": 0.4, "fountain": 0.3}, "school": {"street": 0.4}, "library": {"street": 0.2}, "warehouse": {"street": 0.3},
	"dock": {"harbour": 1.0}, "customs": {"harbour": 0.5, "street": 0.3}, "shipyard": {"harbour": 0.8}, "naval_harbour": {"harbour": 1.0},
	"jetty": {"harbour": 0.6}, "promenade": {"harbour": 0.4, "street": 0.3}, "fishing_wharf": {"harbour": 0.6}, "lighthouse": {"harbour": 0.4},
	"theater": {"arena": 0.4}, "amphitheater": {"arena": 1.0}, "stadium": {"arena": 0.6}, "circus": {"arena": 0.8, "race": 1.0}, "ball_court": {"street": 0.4},
	"palaestra": {"street": 0.4}, "baths": {"fountain": 0.5, "street": 0.5}, "nymphaeum": {"fountain": 0.8, "street": 0.2}, "waterwheel": {"river": 0.7}, "spring_house": {"fountain": 0.6},
	"well": {"street": 0.2}, "fountain_small": {"fountain": 0.5}, "fountain_large": {"fountain": 0.8}, "fountain_grand": {"fountain": 1.0},
}
## Einzellaut -> [Dateien, kürzeste und längste Pause in Sekunden bei vollem Pegel, Lautstärke in dB]
const SPOTS := {
	"gull": [["gull_0", "gull_1", "gull_2"], 5.0, 14.0, -6.0], "owl": [["owl"], 12.0, 30.0, -9.0], "dog": [["dog_0", "dog_1"], 14.0, 40.0, -12.0],
	"pig": [["pig_0", "pig_1"], 3.0, 9.0, -9.0], "temple": [["temple"], 18.0, 45.0, -9.0], "ship_bell": [["ship_bell"], 20.0, 50.0, -9.0],
	"stage": [["stage"], 7.0, 14.0, -9.0],
}
const SPOT_HOMES := {"pig_farm": "pig", "rotunda": "temple", "temple_precinct": "temple", "dock": "ship_bell", "naval_harbour": "ship_bell", "theater": "stage"}
const DAY_SPOTS := ["gull", "temple", "stage", "pig"]
const TOWN_SPOTS := ["pig", "temple", "ship_bell", "stage"]      ## schweigen bei Pause
## Figur -> [Geräusch, Zeitpunkt des Schlags im Bewegungszyklus, Lautstärke in dB]
const STRIKES := {
	"smith": ["hammer", 0.75, -6.0], "mason": ["chisel", 0.75, -8.0], "pickaxe": ["chisel", 0.75, -9.0], "axe": ["axe", 0.75, -6.0], "sawyer": ["saw", 0.0, -12.0],
}
## Vogelgesang und Grillen je Monat (Januar zuerst)
const SONG := [0.2, 0.3, 0.7, 1.0, 1.0, 0.9, 0.7, 0.6, 0.5, 0.4, 0.25, 0.2]
const CRICKETS := [0.0, 0.0, 0.0, 0.25, 0.7, 1.0, 1.0, 1.0, 0.7, 0.25, 0.0, 0.0]

var view: CityView
var city: City
var is_busy := func() -> bool: return false     ## Verdeckt ein bildschirmfüllendes Fenster die Stadt?
var levels := {}                                ## Schleife -> hörbarer Pegel 0..1
var _heard := {}                                ## letztes Ergebnis von hear()
var _loops := {}                                ## Schleife -> AudioStreamPlayer2D
var _voices: Array[AudioStreamPlayer2D] = []
var _sources: Array[Building] = []
var _homes: Array[Vector2] = []                 ## bewohnte Häuser (Felder), dort bellen nachts die Hunde
var _sea := PackedByteArray()                   ## 1 = Quadrat voller Wasser oder gleich daneben
var _sea_width := 0
var _workers := {}                              ## Gebäude-ID -> [[Figur, letzter Zyklus], …]
var _waits := {}                                ## Einzellaut -> Sekunden bis zum nächsten
var _last_strike := {}                          ## Gebäude-ID -> Zeit
var _listen := 0.0
var _recount := 0.0
var _clock := 0.0
var _rng := RandomNumberGenerator.new()


func setup(v: CityView) -> void:
	view = v
	listen_to(v.city)
	for loop: String in LOOPS:
		var p := _player()
		p.stream = Audio.sound_stream("amb_" + loop)
		if p.stream is AudioStreamOggVorbis:
			(p.stream as AudioStreamOggVorbis).loop = true
		if not LOOPS[loop][1]:
			p.panning_strength = 0.0
		_loops[loop] = p
		levels[loop] = 0.0
	for i in VOICES:
		_voices.append(_player())
	for spot: String in SPOTS:
		_waits[spot] = _rng.randf_range(0.2, 1.0) * float(SPOTS[spot][2])


func listen_to(c: City) -> void:
	city = c
	_find_sea()
	_count_sources()


## Die Entfernung rechnet hear() selbst; vom Knoten kommt nur die Richtung.
func _player() -> AudioStreamPlayer2D:
	var p := AudioStreamPlayer2D.new()
	p.bus = "Ambience"
	p.attenuation = 0.0
	p.max_distance = 1.0e6
	p.panning_strength = 1.2
	add_child(p)
	return p


func _process(delta: float) -> void:
	_clock += delta
	_recount -= delta
	if _recount <= 0.0:
		_recount = RECOUNT_EVERY
		_count_sources()
	_listen -= delta
	if _listen <= 0.0:
		_listen = LISTEN_EVERY
		var by_day := not Settings.day_night and not view.day.held
		_heard = hear(_visible_rect(), view.camera.zoom.x, 0.0 if by_day else DayCycle.darkness(view.day.hour), view.day.weather.rain,
				int(city.tick / Defs.TICKS_PER_MONTH) % 12)
	var busy: bool = is_busy.call()
	var running: bool = Game.SPEEDS[Game.speed_index] > 0 and not busy
	_mix(delta, running, 0.3 if busy else 1.0)
	if not busy:
		_play_spots(delta, running)
	if running:
		_play_strikes()


func _visible_rect() -> Rect2:
	return get_viewport().get_canvas_transform().affine_inverse() * get_viewport_rect()


# ================================================================ Hinhören
## Was ist im Ausschnitt rect (Pixel, Zoom 1) zu hören? dark und rain laufen von 0 bis 1, month von 0 bis 11.
## Ergebnis: loops = Schleife -> [Pegel 0..1, Ort], spots = Einzellaut -> [Pegel 0..1, Orte], near = Nähe 0..1
func hear(rect: Rect2, zoom: float, dark: float, rain: float, month: int) -> Dictionary:
	var near := lerpf(0.22, 1.0, smoothstep(0.35, 1.5, zoom))
	var sums := {}            # Schleife -> [Pegel, Summe der gewichteten Orte, Summe der Gewichte]
	var spots := {}           # Einzellaut -> [Summe, Orte]
	for loop: String in LOOPS:
		sums[loop] = [0.0, Vector2.ZERO, 0.0]
	var dry := 1.0 - rain
	_hear_land(rect, sums, spots)
	for b in _sources:
		var at := Defs.tile_to_screen(b.center())
		var w := _presence(at, rect, b.size) * near
		if w <= 0.0:
			continue
		if b.burning > 0:
			_add(sums, "fire", at, w * 1.5)
			continue
		if not WorkScenes.is_working(b, city):
			continue
		var feeds: Dictionary = SOURCES.get(b.type, {})
		for loop: String in feeds:
			_add(sums, loop, at, w * float(feeds[loop]))
		var spot: String = SPOT_HOMES.get(b.type, "temple" if b.type.begins_with("temple_") else "")
		if spot != "":
			_add_spot(spots, spot, at, w)
	for home in _homes:
		var at := Defs.tile_to_screen(home)
		var w := _presence(at, rect, 2.0) * near
		if w > 0.0:
			_add_spot(spots, "dog", at, w * 0.12)
	for w: Walker in city.walkers.values():
		_hear_person(w, rect, near, sums)
	if view:
		for w: Walker in view.objects.passersby.people.values():
			_hear_person(w, rect, near, sums)
	# Tageszeit, Wetter und Jahreszeit
	sums.wind[0] = 0.1 + sums.wind[0] * 0.2 + (1.0 - near) * 0.7 + rain * 0.2
	sums.birds[0] *= SONG[month] * (1.0 - dark) * (1.0 - 0.9 * rain)
	sums.night[0] *= CRICKETS[month] * dark * (1.0 - 0.9 * rain)
	for loop in ["street", "market"]:
		sums[loop][0] *= (1.0 - 0.8 * dark) * (0.5 + 0.5 * dry)
	sums.arena[0] *= 1.0 - 0.5 * dark
	var out := {"loops": {}, "spots": {}, "near": near, "dark": dark}
	for loop: String in sums:
		var s: Array = sums[loop]
		# aus der Höhe rückt mehr ins Bild, trotzdem soll alles außer dem Wind leiser werden
		var level := (1.0 - exp(-1.6 * float(s[0]))) * (1.0 if loop == "wind" else lerpf(0.35, 1.0, near))
		out.loops[loop] = [level, s[1] / s[2] if s[2] > 0.0 else rect.get_center()]
	for spot: String in spots:
		var level := 1.0 - exp(-1.6 * float(spots[spot][0]))
		if spot in DAY_SPOTS:
			level *= (1.0 - dark) * (1.0 - 0.7 * rain)
		elif spot in ["owl", "dog"]:
			level *= dark * (1.0 - 0.7 * rain)
		if level > 0.02:
			out.spots[spot] = [level, spots[spot][1]]
	return out


## 1 in der Bildmitte, 0 ein Stück außerhalb des Bildes. size = Kantenlänge in Feldern
static func _presence(at: Vector2, rect: Rect2, size := 1.0) -> float:
	var half := rect.size * 0.5 + Vector2(Defs.HALF_W, Defs.HALF_H) * size
	return clampf(1.25 - ((at - rect.get_center()) / half).length(), 0.0, 1.0)


static func _add(sums: Dictionary, loop: String, at: Vector2, w: float) -> void:
	var s: Array = sums[loop]
	s[0] += w
	s[1] += at * w
	s[2] += w


static func _add_spot(spots: Dictionary, spot: String, at: Vector2, w: float) -> void:
	if not spots.has(spot):
		spots[spot] = [0.0, []]
	spots[spot][0] += w
	spots[spot][1].append(at)


static func _hear_person(w: Walker, rect: Rect2, near: float, sums: Dictionary) -> void:
	var at := Defs.tile_to_screen(Vector2(w.tile))
	var p := _presence(at, rect)
	if p > 0.0:
		_add(sums, "harbour" if w.role == "ship" else "street", at, p * near * (0.5 if w.role == "ship" else 0.025))


## Gelände in Stichproben: Wasser, Wald, offenes Land
func _hear_land(rect: Rect2, sums: Dictionary, spots: Dictionary) -> void:
	var m := city.map
	# Die Höhe zählt nur in der Bildmitte, das genügt für Stichproben und spart die Suche nach dem genauen Feld.
	var middle := Defs.screen_to_tile(rect.get_center())
	var raised := Defs.lift(middle)
	var share := 6.0 / (SAMPLES.x * SAMPLES.y)
	for sy in SAMPLES.y:
		for sx in SAMPLES.x:
			var at := rect.position + rect.size * Vector2((sx + 0.5) / SAMPLES.x, (sy + 0.5) / SAMPLES.y)
			var t := Defs.flat_tile(at + Vector2(0.0, raised))
			var x := floori(t.x)
			var y := floori(t.y)
			if not m.in_bounds(x, y):
				continue
			var w := _presence(at, rect) * share
			if m.is_water(x, y):
				if is_sea(x, y):
					_add(sums, "sea", at, w)
					_add_spot(spots, "gull", at, w * 0.6)
				else:
					_add(sums, "river", at, w)
				continue
			var i := m.idx(x, y)
			if m.trees[i] != 0:
				_add(sums, "birds", at, w)
				_add(sums, "night", at, w * 0.5)
				_add_spot(spots, "owl", at, w)
			elif m.occupant[i] == 0 and m.roads[i] == 0:
				var barren := m.terrain[i] == CityMap.T.SAND or m.is_rock(x, y)
				_add(sums, "wind", at, w)
				_add(sums, "birds", at, w * (0.05 if barren else 0.3))
				_add(sums, "night", at, w * (0.2 if barren else 0.8))
			else:
				_add(sums, "birds", at, w * 0.12)
				_add(sums, "night", at, w * 0.2)


## Meer oder Fluss? Offen ist das Wasser rund um jedes Quadrat, das ganz aus Wasser besteht.
func is_sea(x: int, y: int) -> bool:
	return _sea[mini(y / SEA_CELL, _sea_width - 1) * _sea_width + mini(x / SEA_CELL, _sea_width - 1)] != 0


func _find_sea() -> void:
	var m := city.map
	_sea_width = m.size / SEA_CELL
	_sea.resize(_sea_width * _sea_width)
	_sea.fill(0)
	for cy in _sea_width:
		for cx in _sea_width:
			var full := true
			for k in SEA_CELL * SEA_CELL:
				if not m.is_water(cx * SEA_CELL + k % SEA_CELL, cy * SEA_CELL + k / SEA_CELL):
					full = false
					break
			if not full:
				continue
			for y in range(maxi(cy - 1, 0), mini(cy + 2, _sea_width)):
				for x in range(maxi(cx - 1, 0), mini(cx + 2, _sea_width)):
					_sea[y * _sea_width + x] = 1


func _count_sources() -> void:
	_sources.clear()
	_homes.clear()
	var before := _workers
	_workers = {}
	for b: Building in city.buildings.values():
		if b.burning > 0 or SOURCES.has(b.type) or SPOT_HOMES.has(b.type) or b.type.begins_with("temple_"):
			_sources.append(b)
		if b.is_house():
			if b.pop > 0:
				_homes.append(b.center())
			continue
		if b.burning > 0 or not WorkScenes.SCENES.has(b.type) or not WorkScenes.is_working(b, city):
			continue
		var crew := []
		var n := 0
		for a: Dictionary in WorkScenes.actors(b):
			if STRIKES.has(a.k):
				crew.append([a, WorkScenes.phase(b, n), INF])
			n += 1
		if not crew.is_empty():
			var old: Array = before.get(b.id, [])
			for k in mini(old.size(), crew.size()):
				crew[k][2] = old[k][2]
			_workers[b.id] = crew


# ================================================================ Abspielen
func _mix(delta: float, running: bool, volume: float) -> void:
	var k := 1.0 - exp(-delta / BLEND)
	for loop: String in LOOPS:
		var p: AudioStreamPlayer2D = _loops[loop]
		var heard: Array = _heard.loops[loop]
		var goal: float = heard[0] * volume * (0.15 if LOOPS[loop][2] and not running else 1.0)
		var level: float = lerpf(levels[loop], goal, k)
		levels[loop] = level
		if level < 0.01 and goal < 0.01:
			if p.playing:
				p.stop()
			continue
		p.volume_db = linear_to_db(level) + float(LOOPS[loop][0])
		if not p.playing and p.stream:
			p.position = heard[1]
			p.play(_rng.randf() * p.stream.get_length())
		else:
			p.position = p.position.lerp(heard[1], k)


func _play_spots(delta: float, running: bool) -> void:
	for spot: String in _heard.spots:
		if spot in TOWN_SPOTS and not running:
			continue
		var level: float = _heard.spots[spot][0]
		_waits[spot] -= delta * level
		if _waits[spot] > 0.0:
			continue
		var s: Array = SPOTS[spot]
		_waits[spot] = _rng.randf_range(s[1], s[2])
		var files: Array = s[0]
		var places: Array = _heard.spots[spot][1]
		_say(files[_rng.randi() % files.size()], places[_rng.randi() % places.size()], float(s[3]) + linear_to_db(lerpf(0.4, 1.0, level)), 0.06)


## Werkzeuge klingen in dem Augenblick, in dem die Figur zuschlägt (vgl. WorkScenes.pose).
func _play_strikes() -> void:
	var rect := _visible_rect()
	var t := (city.tick + view.objects.tick_frac) / Defs.TICKS_PER_SECOND
	for id in _workers:
		var b: Building = city.buildings.get(id)
		if b == null or b.burning > 0:
			continue
		var at := Defs.tile_to_screen(b.center())
		var w := _presence(at, rect, b.size) * float(_heard.near)
		for hand: Array in _workers[id]:
			var strike: Array = STRIKES[hand[0].k]
			var beat := floorf(WorkScenes.pose(hand[0], t, hand[1]).cycle - float(strike[1])) if w > 0.05 else INF
			var due: bool = hand[2] != INF and beat != INF and beat > hand[2]
			hand[2] = beat
			if due and _clock - float(_last_strike.get(id, -1.0)) >= STRIKE_GAP:
				_last_strike[id] = _clock
				_say(strike[0], at, float(strike[2]) + linear_to_db(w) - 6.0 * float(_heard.dark), 0.05)


func _say(sound: String, at: Vector2, volume_db: float, vary: float) -> void:
	for p in _voices:
		if not p.playing:
			p.stream = Audio.sound_stream("spot_" + sound)
			p.position = at
			p.volume_db = volume_db + _rng.randf_range(-2.0, 1.0)
			p.pitch_scale = 1.0 + _rng.randf_range(-vary, vary)
			p.play()
			return
