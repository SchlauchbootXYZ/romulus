class_name ObjectLayer
extends Node2D
## Alle stehenden und laufenden Objekte: Gebäude, Bäume, Felsen, Walker.
## Tiefensortierung per Y-Sort; große Gebäude werden dafür in senkrechte Streifen von einem
## halben Feld Breite zerlegt, die jeweils an der vorderen Kante ihrer Grundfläche sortiert werden.

const STRIP := 32.0
## Sortierpunkt der Leitung: Feldmitte, knapp vor der Vorderkante eines Gebäudes direkt dahinter
const AQUEDUCT_SORT := STRIP * 0.5 + 1.0
const WHEEL_FRAMES := 8             ## Bilder je Schöpfkasten, siehe WHEEL_FRAMES in waterworks.py
const WHEEL_FPS := 12.0
const PEOPLE_SCALE := 0.78          ## Menschen und Tiere im Verhältnis zu den Häusern
const FIRE_TINT := Color(0.55, 0.42, 0.36)

var city: City
var tick_frac := 0.0
var highlight_id := 0
var tints: Dictionary = {}          ## id -> Color (Overlay)
var dim_others := false
var reached: Dictionary = {}        ## id -> true: vom ausgewählten Gebäude versorgt

var _buildings: Dictionary = {}    ## id -> Array[Sprite2D]
var _statics: Dictionary = {}      ## Feldindex -> Scenery
var _aqueducts: Dictionary = {}    ## Feldindex -> [Bogen, Schatten]
var decor: DecorView
var shadows: Node2D                ## liegt unter allen Objekten
var bridges: Node2D                ## Brücken: über den Schatten, unter den Figuren
var _walkers: Dictionary = {}      ## id -> Sprite2D
var _fires: Dictionary = {}        ## id -> Node2D
var _work: Dictionary = {}         ## id -> {sig, nodes, actors} (Arbeiter, Stapel, Rauch)
var _work_timer := 0.0
var _fire_tex: Texture2D
var _torch_mats: Array[ShaderMaterial] = []
var _flame_canvas: Texture2D          ## leere Fläche, auf die flame.gdshader zeichnet
var _smoke_tex: Texture2D
var _smoke_tex_light: Texture2D


const QUAY_JOINT := 36.0             ## Sortierung der Platten, die auf den Boden eines Hafengebäudes übergreifen
const CLEAR_EDGES := ["dock"]        ## Hafengebäude mit freiem Rand, auf den die Platten einer Kaimauer übergreifen dürfen
const QUAY_RAMP := 0.46              ## so weit reicht die Schräge auf das Straßenfeld (quay_end in waterworks.py)
const QUAY_LIFT := 0.10 * 39.2       ## Höhe der Kaimauern (QUAY_TOP in waterworks.py)
const NARROWS := 9                   ## so breit darf Wasser höchstens sein, damit eine Straße es als Brücke quert
const BRIDGE_LIFT := 0.22 * 39.2     ## Scheitelhöhe der Brücken in Pixeln (BRIDGE_TOP in waterworks.py)

var _crags: Array = []             ## Scenery-Streifen der Bergstöcke
var _crag_tiles: Dictionary = {}   ## Feldindex -> true, wenn ein Bergstock darauf steht
var nature: NatureAtlas            ## Bäume, Felsen und Kleinkram auf einem Bild
var _nature: ShaderMaterial        ## ihr gemeinsamer Werkstoff, siehe nature.gdshader
var _paints: Dictionary = {}        ## umgefärbte Abkömmlinge von _solid
var relight: Relight                ## Echtzeitlicht, nur in der Grafikstufe Ultra
var _figures: ShaderMaterial       ## Figuren und alles, dessen mitgemalter Schatten bleiben soll; nur in Ultra
var _people: ShaderMaterial        ## wie _figures, für alles, was um PEOPLE_SCALE verkleinert ist
var _channel: ShaderMaterial       ## Aquädukte: wie _figures, dazu fließt das Wasser in der Rinne
var _pool: ShaderMaterial          ## Schöpfwerk, Quellfassung und Nymphäum mit bewegtem Wasser: wie _solid
var _wheels: Dictionary = {}       ## Bild des Schöpfwerks -> seine Bilder je Stellung des Rades
var _wheel_time := 0.0
var _solid: ShaderMaterial         ## Gebäude und Kleinkram, siehe solid.gdshader
var _glow: ShaderMaterial
var cover: GroundCover             ## Grasschöpfe und Blumen am Boden
var casts: CastShadows             ## wandernde Schatten
var _glow_now := 0.0
var _lamp_tex: Texture2D
var _lamp_glow: ShaderMaterial
var _lights: Dictionary = {}       ## Gebäude-ID -> Streifen des Nachtlichts
var _bridges: Dictionary = {}      ## Feldindex -> Sprite2D, Brücken und Kaimauern
var _quay_ends: Dictionary = {}    ## Feldindex der Kaimauer -> Übergänge auf die Nachbarfelder (Array von Sprite2D)
var _wet_roads: Dictionary = {}    ## Straßenfelder im Wasser: Feldindex -> true für Kaimauer, false für Brücke
var lifted_id := 0                 ## Gebäude, das gerade versetzt wird: durchscheinend
var boats := Boats.new()           ## Boote auf dem Wasser, nur Darstellung
var _boats: Dictionary = {}
var passersby := Passersby.new()   ## Leute auf den Straßen, nur Darstellung
var _strollers: Dictionary = {}    ## Passant (id) -> Sprite2D
var _groups: Dictionary = {}       ## Platzfeld -> Array[{sprite, …}]: Grüppchen auf den Plätzen
var _groups_timer := 0.0
var _seen := Rect2()               ## sichtbarer Ausschnitt der Karte in Pixeln


func setup(c: City) -> void:
	city = c
	y_sort_enabled = true
	_fire_tex = _make_soft_dot(Color(1.0, 0.75, 0.3))
	_flame_canvas = ImageTexture.create_from_image(Image.create(16, 16, false, Image.FORMAT_L8))
	_smoke_tex = _make_soft_dot(Color(0.35, 0.33, 0.32))
	_smoke_tex_light = _make_soft_dot(Color.WHITE)
	nature = NatureAtlas.for_map(city.map)
	_nature = ShaderMaterial.new()
	_nature.shader = Settings.shader("res://src/view/nature.gdshader")
	_use_nature()
	_solid = ShaderMaterial.new()
	_solid.shader = Settings.shader("res://src/view/solid.gdshader")
	_figures = _solid.duplicate()
	_people = _solid.duplicate()
	_people.set_shader_parameter("grow", PEOPLE_SCALE)
	_pool = _solid.duplicate()
	_pool.set_shader_parameter("pools", true)
	_channel = _solid.duplicate()
	_channel.set_shader_parameter("flowing", true)
	_glow = ShaderMaterial.new()
	_glow.shader = load("res://src/view/glow.gdshader")
	_glow.set_shader_parameter("glow", 0.0)
	_lamp_glow = ShaderMaterial.new()
	_lamp_glow.shader = load("res://src/view/lamp.gdshader")
	_place_crags()
	var n := city.map.size
	for i in n * n:
		_refresh_static(i % n, i / n)
	for b: Building in city.buildings.values():
		_add_building(b)
	refresh_aqueducts()
	city.aqueducts.changed.connect(refresh_aqueducts)
	decor = DecorView.new(city, self)
	city.heights_changed.connect(rebuild)
	city.building_added.connect(_on_added)
	city.building_removed.connect(_on_removed)
	city.building_updated.connect(_on_updated)
	city.tiles_changed.connect(_on_tiles_changed)


func _use_nature() -> void:
	_nature.set_shader_parameter("bands", Vector3(nature.bands[0], nature.bands[1], nature.bands[2]))
	_nature.set_shader_parameter("detail", Vector4(nature.detail[0], nature.detail[1], nature.detail[2], nature.detail[3]))
	if casts:
		casts.nature = nature.texture


## Wechsel in die Grafikstufe Ultra oder zurück: andere Bilder und Werkstoffe für alles, was steht und läuft
func set_relight(r: Relight) -> void:
	relight = r
	for m: ShaderMaterial in [_solid, _pool, _figures, _people, _channel] + _paints.values():
		m.shader = Settings.shader("res://src/view/solid.gdshader")
	_nature.shader = Settings.shader("res://src/view/nature.gdshader")
	nature = NatureAtlas.for_map(city.map)
	cover.nature = nature
	_use_nature()
	for group: Dictionary in [_walkers, _strollers, _boats]:
		for sp: Node in group.values():
			sp.queue_free()
		group.clear()
	rebuild()
	serve_light()


func serve_light() -> void:
	if relight:
		relight.serve([_solid, _pool, _figures, _people, _channel, _nature] + _paints.values())
		relight.set_glow(_glow_now)


## Rauch, Funken und Lichtscheine haben keine Form und bleiben der Formleinwand fern.
static func _shapeless(n: CanvasItem) -> void:
	n.visibility_layer = Relight.HIDDEN_LAYER


## Baut alles für eine neue Blickrichtung neu auf (Defs.view_turn ist schon gesetzt).
func rebuild() -> void:
	_wheels.clear()
	for sp: Node in _statics.values():
		sp.queue_free()
	_statics.clear()
	for sp: Node in _bridges.values():
		sp.queue_free()
	_bridges.clear()
	for list: Array in _quay_ends.values():
		for sp: Node in list:
			sp.queue_free()
	_quay_ends.clear()
	_wet_roads.clear()
	_place_crags()
	for id in _buildings.keys():
		_remove_building(id)
	_clear_groups()
	var n := city.map.size
	for i in n * n:
		_refresh_static(i % n, i / n)
	for b: Building in city.buildings.values():
		_add_building(b)
	for i in _aqueducts.keys():
		_drop_aqueduct(i)
	refresh_aqueducts()
	decor.rebuild()
	cover.rebuild()
	casts.rebuild()
	_work_timer = 0.0


# ================================================================ Aquädukt
## Bild eines Leitungsfeldes in der aktuellen Blickrichtung; mask siehe Aqueducts.mask
static func aqueduct_key(mask: int, wet: bool) -> String:
	var k := Defs.view_turn
	var m := (mask >> k | mask << (4 - k)) & 15
	return "aqueduct_%d%s" % [m, "_w" if wet else ""]


## Führt das Bauwerk gerade Wasser?
func _runs(b: Building) -> bool:
	return b.kind == "waterworks" and b.burning == 0 and (Aqueducts.is_source(b) or city.aqueducts.fed.has(b.id))


## Dreht die Schöpfräder im Bild. Alle Stellungen teilen sich Größe und Anker, nur das Bild der Streifen wechselt.
func _turn_wheels(delta: float) -> void:
	_wheel_time += delta
	for b: Building in city.buildings_of_kind("waterworks"):
		if b.type != "waterwheel" or not _runs(b) or not _buildings.has(b.id) or not _seen.has_point(Defs.tile_to_screen(Vector2(b.x + 1, b.y + 1))):
			continue
		var frames := _wheel_frames(b.sprite_key(Defs.view_turn))
		var tex: Texture2D = frames[int(_wheel_time * WHEEL_FPS) % frames.size()]
		for s: Sprite2D in _buildings[b.id]:
			s.texture = tex


func _wheel_frames(key: String) -> Array:
	if not _wheels.has(key):
		var out := [Sprites.lit(key)]
		for i in range(1, WHEEL_FRAMES):
			var turned := key.replace("waterwheel", "waterwheel_f%d" % i)
			var tex := Sprites.lit(turned) if Sprites.is_fine(turned) else Sprites.texture(turned)
			if out[0] is CanvasTexture and not tex is CanvasTexture:     # ein Formbild für alle Stellungen
				var c := CanvasTexture.new()
				c.diffuse_texture = tex
				c.normal_texture = out[0].normal_texture
				tex = c
			out.append(tex)
		_wheels[key] = out
	return _wheels[key]


## Neigung der Leitung in der linken und rechten Bildhälfte eines Feldes, in Pixeln je Pixel nach rechts. Beide Enden liegen
## so hoch wie die Feldkante, an der das nächste Feld anschließt; so gibt es am Hang keine Stufen.
static func aqueduct_slopes(t: Vector2i, mask: int) -> Vector2:
	var mid := Vector2(t) + Vector2(0.5, 0.5)
	var at := Defs.flat_iso(Defs.to_view(mid))
	var sum := Vector2.ZERO
	var count := Vector2.ZERO
	for k in 4:
		if mask >> k & 1 == 0:
			continue
		var edge := mid + Vector2(Walker.DIRS[k]) * 0.5
		var run := Defs.flat_iso(Defs.to_view(edge)).x - at.x
		var side := 0 if run < 0.0 else 1
		sum[side] += (Defs.lift(mid) - Defs.lift(edge)) / run
		count[side] += 1.0
	return sum / count.max(Vector2.ONE)


## Gleicht Bögen und Schatten mit dem Leitungsnetz ab; nur geänderte Felder werden neu gebaut.
func refresh_aqueducts() -> void:
	var m := city.map
	for b: Building in city.buildings_of_kind("waterworks"):
		for s: Sprite2D in _buildings.get(b.id, []):
			s.material = _pool if _runs(b) else _solid
	for i in m.aqueducts.size():
		if m.aqueducts[i] == 0:
			if _aqueducts.has(i):
				_drop_aqueduct(i)
			continue
		var x := i % m.size
		var y := i / m.size
		var mask := city.aqueducts.mask(x, y)
		var key := aqueduct_key(mask, m.aqueducts[i] == Aqueducts.WET)
		if not _aqueducts.has(i) or _aqueducts[i][0].get_meta("key") != key:
			if _aqueducts.has(i):
				_drop_aqueduct(i)
			_aqueducts[i] = _build_aqueduct(Vector2i(x, y), key, aqueduct_slopes(Vector2i(x, y), mask))
		if m.aqueducts[i] == Aqueducts.WET:
			_set_current(i, Vector2i(x, y))


func _build_aqueduct(t: Vector2i, key: String, slopes: Vector2) -> Array:
	var top := Defs.site(Vector2(t), 1.0)
	var parts := []
	for k: String in [key, key.trim_suffix("_w") + "_s"]:
		var tex := Sprites.lit(k)
		var size := tex.get_size()
		var sc := Sprites.scale_of(k)
		var cut := roundf(Sprites.anchor(k).x)       # hier wechselt die Neigung
		var halves := [[Rect2(Vector2.ZERO, size), slopes.x]]
		if not is_equal_approx(slopes.x, slopes.y):
			halves = [[Rect2(0.0, 0.0, cut, size.y), slopes.x], [Rect2(cut, 0.0, size.x - cut, size.y), slopes.y]]
		for h: Array in halves:
			var sp := Sprite2D.new()
			sp.texture = tex
			sp.centered = false
			sp.region_enabled = true
			sp.region_rect = h[0]
			sp.transform = Transform2D(Vector2(sc, h[1] * sc), Vector2(0.0, sc), Vector2(top.x, top.y + AQUEDUCT_SORT))
			sp.offset = h[0].position - Sprites.anchor(k) - Vector2(0.0, AQUEDUCT_SORT / sc)
			sp.set_meta("key", key)
			parts.append(sp)
			if k == key:
				sp.material = _channel
				add_child(sp)
			else:
				sp.material = figure_material()
				shadows.add_child(sp)
	return parts


## Fließrichtung für solid.gdshader, gedreht in die aktuelle Blickrichtung
func _set_current(i: int, t: Vector2i) -> void:
	var c := city.aqueducts.currents(t)
	var v := Defs.view_turn
	var turned := Vector4(c[v % 4], c[(v + 1) % 4], c[(v + 2) % 4], c[(v + 3) % 4])
	for sp: Sprite2D in _aqueducts[i]:
		if sp.material == _channel:
			sp.set_instance_shader_parameter("current", turned)
			sp.set_instance_shader_parameter("way", float(city.aqueducts.steps.get(t, 0)))


func _drop_aqueduct(i: int) -> void:
	for sp: Node in _aqueducts[i]:
		sp.queue_free()
	_aqueducts.erase(i)


# ================================================================ Gebäude
func _on_added(b: Building) -> void:
	_add_building(b)
	_refresh_around(b.rect())
	if b.kind != "ruin":
		_raise(b)


## Ein neues Gebäude senkt sich in einer Staubwolke auf seinen Bauplatz.
func _raise(b: Building) -> void:
	for s: Sprite2D in _buildings.get(b.id, []):
		var rest := s.offset
		s.offset = rest - Vector2(0, 26.0 / s.scale.y)
		var tw := s.create_tween()
		tw.tween_property(s, "offset", rest, 0.34).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_dust(b.rect())


func _dust(r: Rect2i) -> void:
	var p := CPUParticles2D.new()
	p.texture = _smoke_tex_light
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 10 + 8 * r.size.x
	p.lifetime = 0.9
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(r.size.x * STRIP * 0.8, r.size.x * STRIP * 0.25)
	p.direction = Vector2(0, -1)
	p.spread = 80.0
	p.gravity = Vector2(0, 12)
	p.initial_velocity_min = 14.0
	p.initial_velocity_max = 44.0
	p.scale_amount_min = 0.35
	p.scale_amount_max = 0.8
	p.color_ramp = _ramp([Color(0.83, 0.72, 0.56, 0.0), Color(0.83, 0.72, 0.56, 0.6), Color(0.86, 0.78, 0.64, 0.0)])
	p.z_index = 2
	p.position = Defs.tile_to_screen(Vector2(r.position) + Vector2(r.size) * 0.5) + Vector2(0, r.size.x * 6.0)
	p.finished.connect(p.queue_free)
	_shapeless(p)
	add_child(p)
	p.emitting = true


func _on_removed(b: Building) -> void:
	_remove_building(b.id)
	_refresh_around(b.rect())


func _refresh_around(r: Rect2i) -> void:
	cover.refresh(r)
	casts.refresh(r.grow(1))
	r = r.grow(1)
	for ty in range(r.position.y, r.end.y):
		for tx in range(r.position.x, r.end.x):
			if city.map.in_bounds(tx, ty):
				_refresh_static(tx, ty)


func _on_updated(b: Building) -> void:
	_remove_building(b.id)
	if city.buildings.has(b.id):
		_add_building(b)
	casts.refresh(Rect2i())


func _remove_building(id: int) -> void:
	for s: Node in _buildings.get(id, []):
		s.queue_free()
	_buildings.erase(id)
	for s: Node in _lights.get(id, []):
		s.queue_free()
	_lights.erase(id)
	_clear_work(id)
	if _fires.has(id):
		_fires[id].queue_free()
		_fires.erase(id)


func _add_building(b: Building) -> void:
	var key := b.sprite_key(Defs.view_turn)
	var tex := Sprites.lit(key)
	if tex == null:
		push_warning("Sprite fehlt: " + key)
		return
	var sprites := make_strips(tex, Sprites.anchor(key), Sprites.scale_of(key), Vector2i(b.x, b.y), b.size)
	var tint := _base_modulate(b)
	for s: Sprite2D in sprites:
		s.modulate = tint
		s.material = _pool if _runs(b) else paint_material(key, b.roof, b.plaster)
		add_child(s)
	_buildings[b.id] = sprites
	if b.is_house() or b.kind == "farm":
		var next := b.sprite_key(Defs.view_turn, 1)
		Sprites.prefetch(next)
		Sprites.prefetch(next + "_n")
		if b.roof != 0 or b.plaster != 0:
			Sprites.prefetch(next + "_m")
	_add_layers(b, key, tint)
	_add_lights(b, key)
	if b.burning > 0:
		_add_fire(b)
	if b.id == highlight_id:
		set_highlight(b.id)


## Werkstoff für ein Gebäude; gewählte Dach- und Putzfarben legt er über die Farbflächen aus <Bild>_m.
func paint_material(key: String, roof: int, plaster: int) -> ShaderMaterial:
	if roof == 0 and plaster == 0 or not Sprites.has(key + "_m"):
		return _solid
	var id := "%s|%d|%d" % [key, roof, plaster]
	if not _paints.has(id):
		var m: ShaderMaterial = _solid.duplicate()
		m.set_shader_parameter("mask", Sprites.texture(key + "_m"))
		m.set_shader_parameter("roof", Defs.ROOF_COLORS[roof % Defs.ROOF_COLORS.size()][1])
		m.set_shader_parameter("wall", Defs.PLASTER_COLORS[plaster % Defs.PLASTER_COLORS.size()][1])
		_paints[id] = m
		serve_light()
	return _paints[id]


## Werkstoff für Figuren und Kleinbauten: nur in der Grafikstufe Ultra nötig, sonst genügt das bloße Bild
func figure_material() -> ShaderMaterial:
	return _figures if relight else null


## Aufbauten, hinter denen Figuren vorbeiziehen (Spina und vordere Bauten des Circus)
func _add_layers(b: Building, key: String, tint: Color) -> void:
	if b.type not in WorkScenes.OPEN:
		return
	var top := Defs.site(Vector2(b.x, b.y), b.size)
	for layer: String in ["_spina", "_front"]:
		var k := key.replace(b.type, b.type + layer)
		if not Sprites.has(k):
			continue
		var sp := Sprite2D.new()
		var sc := Sprites.scale_of(k)
		var sort_y := _open_sort(b, 0.0) + (0.0 if layer == "_spina" else 1.0)
		sp.texture = Sprites.lit(k)
		sp.material = figure_material()
		sp.centered = false
		sp.scale = Vector2(sc, sc)
		sp.position = Vector2(top.x, sort_y)
		sp.offset = Vector2(0.0, (top.y - sort_y) / sc) - Sprites.anchor(k)
		sp.modulate = tint
		add_child(sp)
		_buildings[b.id].append(sp)


## Sortierposition auf offenen Grundstücken: vor allen Bildstreifen; depth -2..2 = hinter bis vor der Mitte
func _open_sort(b: Building, depth: float) -> float:
	return Defs.site(Vector2(b.x, b.y), b.size).y + b.size * STRIP + 1.0 + clampf(depth, -2.0, 2.0) * 0.4


## Zerlegt ein Gebäudebild in Streifen mit passender Sortierposition; width = Breite eines Einzelbildes.
static func make_strips(tex: Texture2D, anchor: Vector2, sc: float, tile: Vector2i, s: int, width := 0.0) -> Array:
	var out := []
	var top := Defs.site(Vector2(tile), s)
	var w := width if width > 0.0 else float(tex.get_width())
	var h := float(tex.get_height())
	var count := 2 * s
	for i in count:
		var x0 := -s * STRIP + STRIP * i
		var x1 := x0 + STRIP
		var px0 := anchor.x + x0 / sc
		var px1 := anchor.x + x1 / sc
		if i == 0:
			px0 = 0.0
		if i == count - 1:
			px1 = w
		px0 = clampf(px0, 0.0, w)
		px1 = clampf(px1, 0.0, w)
		if px1 <= px0:
			continue
		var closest := clampf(0.0, x0, x1)
		var sort_y := top.y + s * STRIP - absf(closest) * 0.5
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.centered = false
		sp.region_enabled = true
		sp.region_rect = Rect2(px0, 0.0, px1 - px0, h)
		sp.scale = Vector2(sc, sc)
		sp.position = Vector2(top.x + (px0 - anchor.x) * sc, sort_y)
		sp.offset = Vector2(0.0, (top.y - anchor.y * sc - sort_y) / sc)
		out.append(sp)
	return out


func set_lifted(id: int) -> void:
	for k: int in [lifted_id, id]:
		lifted_id = id
		var b: Building = city.buildings.get(k)
		if b and _buildings.has(k):
			for s: Sprite2D in _buildings[k]:
				s.modulate = _base_modulate(b)
			_clear_work(k)
	_work_timer = 0.0


func _base_modulate(b: Building) -> Color:
	if b.id == lifted_id:
		return Color(1, 1, 1, 0.35)
	if b.burning > 0:
		return FIRE_TINT
	if tints.has(b.id):
		return tints[b.id]
	if dim_others:
		return Color(0.55, 0.55, 0.58)
	if reached.has(b.id):
		return Color(0.95, 1.12, 1.32)
	if b.is_house():
		# Kein Haus gleicht genau dem anderen: leicht andere Helligkeit und Wärme
		var h := hash(Vector2i(b.x, b.y))
		var light := 0.89 + float(h % 100) * 0.0015
		var warm := (float((h / 100) % 100) - 35.0) * 0.0009
		return Color(light + warm, light + warm * 0.25, light - warm)
	return Color.WHITE


## Färbt Gebäude für ein Overlay ein (leeres Dictionary = normale Darstellung)
func set_tints(t: Dictionary, dim: bool) -> void:
	tints = t
	dim_others = dim
	for id in _buildings:
		var b: Building = city.buildings.get(id)
		if b == null:
			continue
		var m := _base_modulate(b)
		if id == highlight_id:
			m = Color(1.25, 1.2, 1.05)
		for s: Sprite2D in _buildings[id]:
			s.modulate = m
		_clear_work(id)
	_work_timer = 0.0


## Hebt die Gebäude hervor, die das ausgewählte versorgt.
func set_reached(list: Array) -> void:
	var before := reached
	reached = {}
	for b: Building in list:
		reached[b.id] = true
	for id in before.merged(reached):
		var b: Building = city.buildings.get(id)
		if b == null or not _buildings.has(id) or id == highlight_id:
			continue
		for s: Sprite2D in _buildings[id]:
			s.modulate = _base_modulate(b)


func set_highlight(id: int) -> void:
	if highlight_id != 0 and _buildings.has(highlight_id):
		var hb: Building = city.buildings.get(highlight_id)
		var tint := _base_modulate(hb) if hb else Color.WHITE
		for s: Sprite2D in _buildings[highlight_id]:
			s.modulate = tint
	highlight_id = id
	if id != 0 and _buildings.has(id):
		for s: Sprite2D in _buildings[id]:
			s.modulate = Color(1.25, 1.2, 1.05)


# ================================================================ Feuer
func _add_fire(b: Building) -> void:
	var root := Node2D.new()
	var top := Defs.site(Vector2(b.x, b.y), b.size)
	root.position = Vector2(top.x, top.y + b.size * STRIP + 2.0)
	var spots := [Vector2(b.x + b.size * 0.5, b.y + b.size * 0.5)]
	if b.size >= 2:
		spots.append(Vector2(b.x + 0.5, b.y + b.size - 0.5))
		spots.append(Vector2(b.x + b.size - 0.5, b.y + 0.5))
	for t: Vector2 in spots:
		var p := Defs.tile_to_screen(t) - root.position + Vector2(0, -12)
		root.add_child(_flames(p, b.size))
	_shapeless(root)
	add_child(root)
	_fires[b.id] = root
	if relight:
		var lamp := relight.add_lamp(Defs.tile_to_screen(b.center()), 44.0, 150.0 + 40.0 * b.size, Color(1.0, 0.45, 0.14), true)
		root.tree_exiting.connect(lamp.queue_free)


func _flames(at: Vector2, s: int) -> Node2D:
	var g := Node2D.new()
	g.position = at
	var smoke := CPUParticles2D.new()
	smoke.texture = _smoke_tex
	smoke.amount = 14
	smoke.lifetime = 2.6
	smoke.preprocess = 2.6
	smoke.direction = Vector2(0.2, -1)
	smoke.spread = 12.0
	smoke.gravity = Vector2(6, -10)
	smoke.initial_velocity_min = 20.0
	smoke.initial_velocity_max = 34.0
	smoke.scale_amount_min = 0.25
	smoke.scale_amount_max = 0.55 + s * 0.1
	smoke.color_ramp = _ramp([Color(0.24, 0.21, 0.20, 0.0), Color(0.36, 0.33, 0.31, 0.42), Color(0.5, 0.48, 0.47, 0.0)])
	smoke.position = Vector2(0, -34)
	g.add_child(smoke)
	var fire := Sprite2D.new()
	fire.texture = _flame_canvas
	fire.material = ShaderMaterial.new()
	fire.material.shader = preload("res://src/view/flame.gdshader")
	fire.material.set_shader_parameter("seed", fposmod(at.x * 0.137 + at.y * 0.071, 1.0))
	fire.scale = Vector2(46.0 + s * 4.0, 58.0 + s * 6.0) / _flame_canvas.get_size()
	fire.position.y = 10.0 - (58.0 + s * 6.0) * 0.5
	g.add_child(fire)
	# Funken
	var sparks := CPUParticles2D.new()
	sparks.texture = _fire_tex
	sparks.amount = 9
	sparks.lifetime = 1.3
	sparks.preprocess = 1.3
	sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 10.0
	sparks.direction = Vector2(0, -1)
	sparks.spread = 24.0
	sparks.gravity = Vector2(5, -26)
	sparks.initial_velocity_min = 22.0
	sparks.initial_velocity_max = 48.0
	sparks.scale_amount_min = 0.03
	sparks.scale_amount_max = 0.06
	sparks.color_ramp = _ramp([Color(1.0, 0.9, 0.6, 1.0), Color(1.0, 0.55, 0.15, 0.9), Color(0.8, 0.2, 0.05, 0.0)])
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED   # leuchtet auch nachts
	sparks.material = mat
	g.add_child(sparks)
	return g


static func _ramp(colors: Array) -> Gradient:
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for i in colors.size():
		offs.append(float(i) / (colors.size() - 1))
		cols.append(colors[i])
	g.offsets = offs
	g.colors = cols
	return g


static func _make_soft_dot(c: Color) -> Texture2D:
	const N := 128
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			# läuft am Rand mit waagerechter Tangente aus: keine sichtbare Kante, kein Raster
			var d := Vector2(x - N * 0.5 + 0.5, y - N * 0.5 + 0.5).length() / (N * 0.5 - 1.0)
			var a := 1.0 - smoothstep(0.0, 1.0, d)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, a * a))
	return ImageTexture.create_from_image(img)


# ================================================================ Arbeit
func _clear_work(id: int) -> void:
	if _work.has(id):
		for n: Node in _work[id].nodes:
			n.queue_free()
		_work.erase(id)


func _refresh_work() -> void:
	for b: Building in city.buildings.values():
		if not WorkScenes.has_scene(b) or not _buildings.has(b.id):
			continue
		var sig := WorkScenes.signature(b, city)
		if _work.has(b.id) and _work[b.id].sig == sig:
			continue
		_clear_work(b.id)
		_work[b.id] = _build_work(b, sig)


func _build_work(b: Building, sig: int) -> Dictionary:
	var nodes := []
	var acts := []
	var tint := _base_modulate(b)
	if b.burning > 0:
		return {"sig": sig, "nodes": nodes, "actors": acts}
	for pile: Array in WorkScenes.piles(b):
		var sp := _sheet_sprite("pile_" + pile[0])
		if sp:
			sp.modulate = tint
			_put_on(b, sp, WorkScenes.turn(pile[1], b), 0.0)
			nodes.append(sp)
	var crowd := []
	var crowd_width := 0.0
	if WorkScenes.is_working(b, city):
		var ck := WorkScenes.crowd_key(b)
		if ck != "":
			crowd_width = Sprites.entry(ck).frame[0]
			crowd = make_strips(Sprites.lit(ck), Sprites.anchor(ck), Sprites.scale_of(ck), Vector2i(b.x, b.y), b.size, crowd_width)
			for sp: Sprite2D in crowd:
				sp.modulate = tint
				sp.set_meta("x0", sp.region_rect.position.x)
				sp.material = figure_material()
				if relight and not Sprites.is_fine(ck):
					_shapeless(sp)      # ohne eigenes Formbild geben die Ränge darunter die Form vor
				add_child(sp)
				nodes.append(sp)
		var n := 0
		for a: Dictionary in WorkScenes.actors(b):
			var sp := _sheet_sprite(WorkScenes.sprite_of(a))
			if sp:
				sp.modulate = tint
				nodes.append(sp)
				var act := {"sprite": sp, "def": a, "key": WorkScenes.sprite_of(a), "phase": WorkScenes.phase(b, n), "tint": tint, "frame": -1}
				if a.has("sparks"):
					act["sparks"] = _sparks()
					nodes.append(act.sparks)
				acts.append(act)
			n += 1
		if WorkScenes.SMOKE.has(b.type):
			var s: Array = WorkScenes.SMOKE[b.type]
			var p := _smoke(1.0 * s[2], Color(0.42, 0.40, 0.39))
			_put_on(b, p, WorkScenes.turn(s[0], b), s[1])
			nodes.append(p)
		if WorkScenes.STEAM.has(b.type):
			var s: Array = WorkScenes.STEAM[b.type]
			var p := _smoke(0.7, Color(0.95, 0.96, 0.97))
			var source: CPUParticles2D = p.get_child(0)
			source.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
			source.emission_rect_extents = Vector2(20, 10)
			_put_on(b, p, WorkScenes.turn(s[0], b), s[1])
			nodes.append(p)
	return {"sig": sig, "nodes": nodes, "actors": acts, "crowd": crowd, "crowd_width": crowd_width, "solids": WorkScenes.solids(b)}


## Maßstab von Figuren und Stapeln; Schiffe und Waren behalten ihre Größe
static func _figure_scale(key: String) -> float:
	return Sprites.scale_of(key) * (PEOPLE_SCALE if _is_small(key) else 1.0)


static func _is_small(key: String) -> bool:
	return key.begins_with("walker_") and not key.begins_with("walker_ship") or key.begins_with("worker_")


func _sheet_sprite(key: String) -> Sprite2D:
	var tex := Sprites.lit(key)
	if tex == null:
		return null
	var sp := Sprite2D.new()
	sp.texture = tex
	if relight:
		sp.material = _people if _is_small(key) else _figures
	sp.centered = false
	sp.scale = Vector2.ONE * _figure_scale(key)
	sp.offset = -Sprites.anchor(key)
	sp.region_enabled = Sprites.entry(key).has("frame")
	add_child(sp)
	return sp


## Setzt einen Knoten an einen Ort im Gebäude (p in Blickfeldern ab der hinteren Ecke) und sortiert ihn vor dessen Bildstreifen ein.
func _put_on(b: Building, node: Node2D, p: Vector2, z: float, depth := NAN) -> void:
	var corner := Defs.view_corner(Vector2(b.x, b.y), b.size)
	var at := Defs.iso(corner + p) - Vector2(0.0, z * Defs.TILE_Z)
	var top := Defs.site(Vector2(b.x, b.y), b.size)
	# Vor jeden Bildstreifen, den der Knoten (etwa 20 px breit) berührt
	var closest := floorf(maxf(0.0, absf(at.x - top.x) - 10.0) / STRIP) * STRIP
	var sort_y := top.y + b.size * STRIP - closest * 0.5 + 0.2 + (p.x + p.y) * 0.1
	if node is Sprite2D and b.kind == "workshop" and p.x + p.y < b.size * 0.75:
		sort_y = top.y   # Platz hinter dem Haus: verdeckt
	if b.type in WorkScenes.OPEN:
		sort_y = _open_sort(b, 2.0 if is_nan(depth) else depth)
	if node.get_parent() == null:
		add_child(node)
	node.position = Vector2(at.x, sort_y)
	if node is Sprite2D:
		var key_offset: float = node.get_meta("oy", node.offset.y)
		node.set_meta("oy", key_offset)
		node.offset.y = key_offset + (at.y - sort_y) / node.scale.y
		if relight:
			node.set_instance_shader_parameter("foot_at", at.y + z * Defs.TILE_Z - sort_y)
	else:
		# Teilchen: Knoten bleibt an der Sortierposition, die Quelle rückt nach oben
		for c in node.get_children():
			c.position.y = at.y - sort_y


func _animate_work() -> void:
	var t := (city.tick + tick_frac) / Defs.TICKS_PER_SECOND
	for id in _work:
		var w: Dictionary = _work[id]
		if w.actors.is_empty():
			continue
		var b: Building = city.buildings.get(id)
		# was nicht im Bild ist, muss sich nicht bewegen
		if b == null or w.has("shown") and not _seen.has_point(Defs.tile_to_screen(b.center())):
			continue
		w.shown = true
		for a: Dictionary in w.actors:
			_animate_actor(b, a, t, w.solids)
		if not w.crowd.is_empty():
			var frame := int(t * WorkScenes.CROWD_RATE + b.id) % 4
			for sp: Sprite2D in w.crowd:
				sp.region_rect.position.x = float(sp.get_meta("x0")) + frame * float(w.crowd_width)


func _animate_actor(b: Building, a: Dictionary, t: float, solids: Array) -> void:
	var sp: Sprite2D = a.sprite
	var pose := WorkScenes.pose(a.def, t, a.phase)
	var e := Sprites.entry(a.key)
	var fw: float = e.frame[0]
	var fh: float = e.frame[1]
	var frame := int(fposmod(pose.cycle, 1.0) * int(e.frames)) % int(e.frames)
	var moved: bool = not a.def.has("at")
	if frame == a.frame and not moved:
		return
	var fixed: bool = a.def.has("view")
	var v: Vector2 = pose.dir if fixed else WorkScenes.turn_dir(pose.dir, b)
	var row: Array = facing_row(v, e.dirs.size())
	sp.flip_h = row[1]
	sp.region_rect = Rect2(frame * fw, row[0] * fh, fw, fh)
	sp.offset.x = -(fw - Sprites.anchor(a.key).x) if sp.flip_h else -Sprites.anchor(a.key).x
	var p: Vector2 = pose.p if fixed else WorkScenes.turn(pose.p, b)
	var z: float = pose.get("z", a.def.get("z", 0.0))
	if moved or a.frame < 0:
		sp.visible = not WorkScenes.hidden(p, z, solids)
		var depth := NAN
		if pose.has("out"):
			var o := WorkScenes.turn_dir(pose.out, b)
			depth = o.x + o.y + (p.x + p.y) * 0.02
		_put_on(b, sp, p, z, depth)
	sp.modulate = Color(a.tint, pose.alpha)
	var blow := int(e.frames) * 3 / 4          # hier trifft der Hammer
	if a.has("sparks") and frame == blow and a.frame != blow:
		var ahead := v.normalized() * 0.27
		_put_on(b, a.sparks, p + ahead, 0.23)
		(a.sparks.get_child(0) as CPUParticles2D).restart()
	a.frame = frame


## Zeile im Bildbogen und Spiegelung zu einer Blickrichtung. Bögen mit fünf Zeilen (se, ne, s, n, e) kennen acht Richtungen.
static func facing_row(v: Vector2, rows: int) -> Array:
	if rows < 5:
		var dir := (0 if v.x > 0 else 2) if absf(v.x) >= absf(v.y) else (1 if v.y > 0 else 3)
		return [0 if dir < 2 else 1, dir == 1 or dir == 2]
	return [[0, false], [2, false], [0, true], [4, true], [1, true], [3, false], [1, false], [4, false]][posmod(roundi(v.angle() / (PI * 0.25)), 8)]


func _smoke(amount: float, c: Color) -> Node2D:
	var root := Node2D.new()
	var s := CPUParticles2D.new()
	s.texture = _smoke_tex_light
	s.amount = 12
	s.lifetime = 4.0
	s.preprocess = 4.0
	s.direction = Vector2(0.25, -1)
	s.spread = 9.0
	s.gravity = Vector2(3, -3)
	s.initial_velocity_min = 7.0
	s.initial_velocity_max = 12.0
	s.scale_amount_min = 0.22 * amount
	s.scale_amount_max = 0.45 * amount
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.35))
	curve.add_point(Vector2(1, 1.0))
	s.scale_amount_curve = curve
	s.color_ramp = _ramp([Color(c, 0.0), Color(c, 0.42 * amount), Color(c, 0.22 * amount), Color(c, 0.0)])
	root.add_child(s)
	_shapeless(root)
	return root


func _sparks() -> Node2D:
	var root := Node2D.new()
	var s := CPUParticles2D.new()
	s.texture = _fire_tex
	s.one_shot = true
	s.emitting = false
	s.explosiveness = 0.95
	s.amount = 12
	s.lifetime = 0.45
	s.direction = Vector2(0, -1)
	s.spread = 75.0
	s.gravity = Vector2(0, 90)
	s.initial_velocity_min = 18.0
	s.initial_velocity_max = 42.0
	s.scale_amount_min = 0.04
	s.scale_amount_max = 0.09
	s.color_ramp = _ramp([Color(1.0, 0.95, 0.7, 1.0), Color(1.0, 0.6, 0.15, 0.9), Color(0.9, 0.2, 0.05, 0.0)])
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED   # leuchtet auch nachts
	s.material = mat
	root.add_child(s)
	_shapeless(root)
	return root


# ================================================================ Bäume und Felsen
func _on_tiles_changed(rect: Rect2i) -> void:
	_refresh_around(rect)


func _refresh_static(x: int, y: int) -> void:
	var m := city.map
	var i := m.idx(x, y)
	var key := ""
	if m.roads[i] == 1:
		key = _lantern_key(x, y)
	elif m.occupant[i] == 0 and m.roads[i] == 0 and m.aqueducts[i] == 0 and m.barriers[i] == 0 and m.pools[i] == 0 and m.paving[i] != Decor.RETAINING:
		if m.trees[i] > 0:
			key = _tree_key(x, y)
		else:
			match -1 if _crag_tiles.has(i) else m.terrain[i]:
				-1:
					pass
				CityMap.Terrain.ROCK:
					key = _rock_key("rock", x, y)
				CityMap.Terrain.ORE:
					key = _rock_key("ore", x, y)
				CityMap.Terrain.MARBLE:
					key = _rock_key("marble", x, y)
				CityMap.Terrain.SHALLOW:
					key = _shore_key(x, y)
				CityMap.Terrain.DEEP:
					pass
				_:
					key = _wayside_key(x, y) if m.is_flat(x, y) else _hillside_key(x, y)
	_refresh_bridge(x, y)
	var old: Scenery = _statics.get(i)
	if key == "":
		if old:
			old.queue_free()
			_statics.erase(i)
		return
	if not nature.has(key):
		return
	if old and old.part == nature.region(key):
		return
	if old:
		old.queue_free()
	var a := Sprites.anchor(key)
	var sc := Sprites.scale_of(key)
	var top := Defs.site(Vector2(x, y), 1.0)
	var sp := Scenery.new()
	sp.atlas = nature.texture
	sp.part = nature.region(key)
	sp.material = _nature
	sp.tone.a = nature.sway_alpha(key)
	sp.scale = Vector2(sc, sc)
	if key == "prop_lantern_0":
		sp.position = Defs.tile_to_screen(Vector2(x, y) + _lantern_spot(x, y))
		sp.offset = -a
		_add_lamp(sp, sc)
		add_child(sp)
		_statics[i] = sp
		return
	if key.begins_with("prop_"):
		sp.position = Defs.tile_to_screen(Vector2(x, y) + _wayside_spot(x, y))
		sp.offset = -a
		add_child(sp)
		_statics[i] = sp
		return
	# kleine Zufallsverschiebung, damit Wälder nicht wie ein Raster wirken
	var tree := key.begins_with("tree_")
	var jitter := Vector2(_rand(x, y, 1) - 0.5, (_rand(x, y, 2) - 0.5) * 0.5) * (18.0 if tree else 9.0)
	sp.position = Vector2(top.x, top.y + STRIP) + jitter
	var origin := top - a * sc
	if tree:
		# jeder Baum hat eigene Größe und eigenes Grün; zum Waldinneren hin stehen die höheren
		var size := 0.80 + 0.30 * _rand(x, y, 3) + 0.04 * _wood_depth(x, y)
		var foot := top + Vector2(0.0, STRIP * 0.5)
		origin = foot + (origin - foot) * size
		sp.scale *= size
		var light := 0.86 + 0.20 * _rand(x, y, 4)
		var warm := (_rand(x / 5, y / 5, 5) - 0.4) * 0.16 + (_rand(x, y, 6) - 0.5) * 0.10
		sp.tone = Color(light * (1.0 + warm), light, light * (1.0 - warm * 0.8), sp.tone.a)
	elif key.begins_with("rock_ore"):
		sp.tone = ORE_TONE
	elif key.begins_with("rock_") and not city.map.is_rock(x, y):
		# lose Brocken am Hang, mal faustgroß, mal mannshoch
		var size := 0.45 + 0.65 * _rand(x, y, 62)
		var foot := top + Vector2(0.0, STRIP * 0.5)
		origin = foot + (origin - foot) * size
		sp.scale *= size
	sp.offset = (origin - sp.position + jitter) / sp.scale.x
	if tree:
		sp.foot = a + Vector2(0.0, STRIP * 0.5 / sc)
	add_child(sp)
	_statics[i] = sp


func set_season(leaf_color: Vector3, amount: float) -> void:
	_nature.set_shader_parameter("leaf_color", leaf_color)
	_nature.set_shader_parameter("leaf_mix", amount)


## painted: Stärke der mitgemalten Schatten neben den wandernden; wet: nasse Dächer und Blätter
func set_surface(painted: float, wet: float) -> void:
	for m: ShaderMaterial in [_solid, _pool, _nature] + _paints.values():
		m.set_shader_parameter("painted", painted)
		m.set_shader_parameter("wet", wet)
	for m: ShaderMaterial in [_figures, _people, _channel]:
		m.set_shader_parameter("painted", minf(painted * 1.5, 1.0))
		m.set_shader_parameter("wet", wet)
	if relight:
		shadows.modulate.a = painted


## Für die wandernden Schatten: [Ausschnitt auf dem Bild der Landschaft, Fußpunkt, Fußpunkt im Ausschnitt, Maßstab] eines Baums oder []
func tree_at(x: int, y: int) -> Array:
	var sp: Scenery = _statics.get(city.map.idx(x, y))
	if sp == null or sp.foot == Vector2.INF:
		return []
	return [sp.part, sp.position + (sp.offset + sp.foot) * sp.scale.x, sp.foot, sp.scale.x]


## Helligkeit der Fenster und Laternen, 0 am Tag
func set_glow(k: float) -> void:
	if is_equal_approx(k, _glow_now):
		return
	if (k > 0.0) != (_glow_now > 0.0):
		for strips: Array in _lights.values():
			for sp: Sprite2D in strips:
				sp.visible = k > 0.0
		for sp: Sprite2D in get_tree().get_nodes_in_group("lamps"):
			sp.visible = k > 0.0
	_glow_now = k
	_glow.set_shader_parameter("glow", k)
	_lamp_glow.set_shader_parameter("glow", k)
	if relight:
		relight.set_glow(k)


func _add_lights(b: Building, key: String) -> void:
	key += "_n"
	if b.burning > 0 or b.kind == "ruin" or b.kind == "house" and b.pop <= 0 or not Sprites.has(key):
		return
	var strips := make_strips(Sprites.texture(key), Sprites.anchor(key), Sprites.scale_of(key), Vector2i(b.x, b.y), b.size)
	for sp: Sprite2D in strips:
		sp.material = _glow
		sp.modulate.a = 0.02 + 0.96 * _rand(b.x, b.y, 40)
		sp.visible = _glow_now > 0.0
		_shapeless(sp)
		add_child(sp)
	if relight:
		# dieselben drei Laternen, die das Nachtbild beleuchten (render_turned in lib.py)
		var turned := b.shown_turn(Defs.view_turn)
		var small := b.size < 3      # an kleinen Häusern hängt nur ein schwaches Licht neben der Tür
		for p: Vector2 in [Vector2(0.28, 1.04)] if small else [Vector2(0.28, 1.04), Vector2(0.72, 1.04), Vector2(1.04, 0.5)]:
			var q := p - Vector2(0.5, 0.5)
			for i in turned:
				q = Vector2(q.y, -q.x)
			var foot := Defs.iso(Defs.view_corner(Vector2(b.x, b.y), b.size) + (q + Vector2(0.5, 0.5)) * b.size)
			var lamp := relight.add_lamp(foot, 18.0, 58.0 if small else 84.0, Color(0.42, 0.22, 0.08) * (0.7 if small else 1.0))
			lamp.visible = _glow_now > 0.0
			strips.append(lamp)
		_lights[b.id] = strips
		return
	# Schein auf Straße und Wiese ringsum: das Nachtbild selbst endet mit dem Grundstück
	var g := Sprite2D.new()
	_spill(key, g)
	g.centered = false
	g.material = _glow
	g.scale = Vector2.ONE * Sprites.scale_of(key) * SPILL_STEP
	g.position = Defs.site(Vector2(b.x, b.y), b.size) - (Sprites.anchor(key) + Vector2.ONE * SPILL_PAD) * Sprites.scale_of(key) + Vector2(0.0, 5.0)
	g.modulate.a = strips[0].modulate.a if not strips.is_empty() else 0.5
	g.visible = _glow_now > 0.0
	shadows.add_child(g)
	strips.append(g)
	_lights[b.id] = strips


const SPILL_PAD := 96         ## Bildpunkte, die der Schein über das Nachtbild hinausreicht
const SPILL_STEP := 4         ## Verkleinerung des weichgezeichneten Bildes
static var _spills := {}      ## Bildname -> Texture2D oder, solange noch gerechnet wird, Array der wartenden Sprite2D


## Gibt dem Sprite das weichgezeichnete Nachtbild eines Gebäudes für den Boden ringsum. Gerechnet wird im Hintergrund.
static func _spill(key: String, sp: Sprite2D) -> void:
	var known: Variant = _spills.get(key)
	if known is Texture2D:
		sp.texture = known
	elif known is Array:
		known.append(weakref(sp))
	else:
		_spills[key] = [weakref(sp)]
		var src := Sprites.image(key)
		WorkerThreadPool.add_task(func() -> void: _spill_done.call_deferred(key, _soften(src)))


static func _spill_done(key: String, img: Image) -> void:
	var tex := ImageTexture.create_from_image(img)
	for w: WeakRef in _spills[key]:
		if w.get_ref():
			w.get_ref().texture = tex
	_spills[key] = tex


static func _soften(src: Image) -> Image:
	src.convert(Image.FORMAT_RGB8)
	var full := src.get_size() + Vector2i.ONE * SPILL_PAD * 2
	var img := Image.create(full.x, full.y, false, Image.FORMAT_RGB8)
	img.blit_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), Vector2i.ONE * SPILL_PAD)
	# in Stufen verkleinern (mittelt) und weich wieder vergrößern
	for step: int in [2, 4, 8, 16, 32]:
		img.resize(maxi(full.x / step, 2), maxi(full.y / step, 2), Image.INTERPOLATE_BILINEAR)
	for step: int in [16, 8, SPILL_STEP]:
		img.resize(maxi(full.x / step, 2), maxi(full.y / step, 2), Image.INTERPOLATE_CUBIC)
	return img


## Laternen stehen an Straßenecken zwischen den Häusern, nicht draußen an der Via.
func _lantern_key(x: int, y: int) -> String:
	if posmod(x * 2 + y * 3, 7) != 0:
		return ""
	return "prop_lantern_0" if _lantern_side(x, y) != Vector2i.ZERO else ""


## Seite, an der die Laterne steht: zu einem Gebäude hin
func _lantern_side(x: int, y: int) -> Vector2i:
	for d: Vector2i in Walker.DIRS:
		var b := city.building_at(x + d.x, y + d.y) if city.map.in_bounds(x + d.x, y + d.y) else null
		if b and b.kind != "ruin" and b.access != Vector2i(x, y):
			return d
	return Vector2i.ZERO


func _lantern_spot(x: int, y: int) -> Vector2:
	var d := _lantern_side(x, y)
	return Vector2(0.5, 0.5) + Vector2(d) * 0.40 + Vector2(d.y, d.x) * 0.36


## Lichtschein am Boden und an der Lampe selbst; beide leuchten nur nachts
func _add_lamp(post: Node2D, sc: float) -> void:
	add_lamp_glow(post, Vector2(3.0, -15.0), 1.0)


## Lichtschein um ein brennendes Licht; at = Flamme im Verhältnis zum Fußpunkt
func add_lamp_glow(post: Node2D, at: Vector2, strength: float) -> void:
	var sc := post.scale.x
	if _lamp_tex == null:
		_lamp_tex = _make_soft_dot(Color.WHITE)
	var parts := [[Vector2(0.0, 0.0), Vector2(150.0, 78.0) * strength, Color(0.66, 0.36, 0.13)], [at, Vector2(34.0, 34.0) * strength, Color(1.0, 0.70, 0.34)]]
	if relight:
		parts.remove_at(0)      # den Schein am Boden rechnet das Echtzeitlicht
		var lamp := relight.add_lamp(post.position, -at.y + 6.0, 124.0 * strength, Color(0.56, 0.32, 0.13))
		lamp.visible = _glow_now > 0.0
		lamp.add_to_group("lamps")
		post.tree_exiting.connect(lamp.queue_free)
	for part: Array in parts:
		var g := Sprite2D.new()
		g.texture = _lamp_tex
		g.material = _lamp_glow
		g.position = part[0] / sc
		g.scale = part[1] / _lamp_tex.get_size() / sc
		g.modulate = part[2]
		g.visible = _glow_now > 0.0
		g.add_to_group("lamps")
		_shapeless(g)
		post.add_child(g)


## Kleine Flamme auf einer Fackel. Vier Werkstoffe reichen, damit benachbarte nicht im Gleichtakt flackern.
func add_flame(post: Node2D, at: Vector2, size: Vector2) -> void:
	while _torch_mats.size() < 4:
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://src/view/flame.gdshader")
		mat.set_shader_parameter("seed", 0.13 + 0.24 * _torch_mats.size())
		_torch_mats.append(mat)
	var fire := Sprite2D.new()
	fire.texture = _flame_canvas
	fire.material = _torch_mats[hash(Vector2i(post.position)) % 4]
	fire.scale = size / _flame_canvas.get_size() / post.scale.x
	fire.position = (at - Vector2(0.0, size.y * 0.5)) / post.scale.x
	_shapeless(fire)
	post.add_child(fire)


## Zufallszahl 0..1, fest je Feld
static func _rand(x: int, y: int, salt: int) -> float:
	return float(hash(Vector3i(x, y, salt)) % 10007) / 10006.0


## Baumart: benachbarte Felder tragen gern dieselbe Reihe, so entstehen Haine statt eines Gemischs
func _tree_key(x: int, y: int) -> String:
	var row := int(_rand(x / 4, y / 4, 8) * 4.0) if _rand(x, y, 7) < 0.55 else int(_rand(x, y, 9) * 4.0)
	return "tree_%s_%d" % [city.map.tree_style, city.map.trees[city.map.idx(x, y)] + 6 * mini(row, 3)]


## Anzahl der bewaldeten Nachbarfelder, 0..4
func _wood_depth(x: int, y: int) -> int:
	var n := 0
	for d: Vector2i in Walker.DIRS:
		if city.map.in_bounds(x + d.x, y + d.y) and city.map.trees[city.map.idx(x + d.x, y + d.y)] > 0:
			n += 1
	return n


## Verteilt Bergstöcke über die Felsgebiete, die großen zuerst und von der Mitte nach außen.
## Auf Fels wird nie gebaut, darum ändert sich die Verteilung nur beim Drehen der Ansicht.
func _place_crags() -> void:
	for sp: Node in _crags:
		sp.queue_free()
	_crags.clear()
	_crag_tiles.clear()
	for c: Array in crag_plan(city.map):
		var at: Vector2i = c[0]
		var s: int = c[1]
		for j in s:
			for i in s:
				_crag_tiles[city.map.idx(at.x + i, at.y + j)] = true
		var key: String = c[2]
		var tex := nature.part(key)
		if tex == null:
			continue
		# zur Mitte des Gebirges hin höher, um die Mitte der Grundfläche vergrößert
		var sc := Sprites.scale_of(key)
		var grown := sc * (0.86 + 0.24 * _rand(at.x, at.y, 33) + 0.035 * mini(_mountain_depth(at + Vector2i(s / 2, s / 2)), 8))
		var foot := Vector2(0.0, s * STRIP * 0.5)
		for strip: Sprite2D in make_strips(tex, Sprites.anchor(key) + foot / sc - foot / grown, grown, at, s):
			var sp := Scenery.new()
			sp.atlas = nature.texture
			sp.part = Rect2(nature.region(key).position + strip.region_rect.position, strip.region_rect.size)
			sp.offset = strip.offset
			sp.scale = strip.scale
			sp.position = strip.position
			strip.free()
			sp.tone = ORE_TONE if key.begins_with("crag_ore") else Color.WHITE
			sp.material = _nature
			add_child(sp)
			_crags.append(sp)


const ORE_TONE := Color(0.86, 0.92, 0.96)     ## Eisenerz nur rostig überhaucht statt orange


## Felder bis zum Rand des Felsgebiets
func _mountain_depth(t: Vector2i) -> int:
	var d := 0
	while d < 8:
		for o: Vector2i in Walker.DIRS:
			var q := t + o * (d + 1)
			if not city.map.in_bounds(q.x, q.y) or not city.map.is_rock(q.x, q.y):
				return d
		d += 1
	return d


## [[Feld, Größe, Bild], …]
static func crag_plan(m: CityMap) -> Array:
	const NAMES := {CityMap.Terrain.ROCK: "rock", CityMap.Terrain.ORE: "ore", CityMap.Terrain.MARBLE: "marble"}
	var out := []
	var used := {}
	for s: int in [3, 2]:
		var spots := []
		for y in m.size - s + 1:
			for x in m.size - s + 1:
				var t := m.terrain[m.idx(x, y)]
				if not NAMES.has(t):
					continue
				var fits := true
				for k in s * s:
					fits = fits and m.terrain[m.idx(x + k % s, y + k / s)] == t
				if fits:
					# rundum Fels: Kern des Gebiets
					var core := 0
					for j in range(-2, s + 2):
						for i in range(-2, s + 2):
							if m.in_bounds(x + i, y + j) and m.is_rock(x + i, y + j):
								core += 1
					spots.append([core + _rand(x, y, 20 + s) * 6.0, Vector2i(x, y), t])
		spots.sort_custom(func(a, b): return a[0] > b[0])
		for c: Array in spots:
			var at: Vector2i = c[1]
			var free := true
			for k in s * s:
				free = free and not used.has(m.idx(at.x + k % s, at.y + k / s))
			if not free or (s == 2 and _rand(at.x, at.y, 31) < 0.25):
				continue
			for k in s * s:
				used[m.idx(at.x + k % s, at.y + k / s)] = true
			out.append([at, s, "crag_%s_%d_%d" % [NAMES[c[2]], s, int(_rand(at.x, at.y, 30) * 3.999)]])
	return out


## Im Inneren eines Felsgebiets stehen Klippen, am Rand Blöcke und Geröll. Nicht jedes Feld trägt einen Fels.
func _rock_key(kind: String, x: int, y: int) -> String:
	var around := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if city.map.in_bounds(x + dx, y + dy) and city.map.is_rock(x + dx, y + dy):
				around += 1
	var h := _hash(x, y)
	if around >= 8:
		return "rock_%s_%d" % [kind, 5 + h % 6] if h / 7 % 5 < 4 else "rock_%s_%d" % [kind, 1 + h % 4]
	return "rock_%s_%d" % [kind, 1 + h % 4] if h / 7 % 6 < 5 else ""


## Am Hang liegen Felsbrocken in lockeren Gruppen, dazwischen Büsche und Steine.
func _hillside_key(x: int, y: int) -> String:
	var h := _hash(x * 5 + 3, y * 3 + 11)
	var cluster := _rand(x / 4, y / 4, 61)
	if cluster < 0.30 and h % 100 < 34:
		return "rock_rock_%d" % (1 + h / 100 % 4)
	if h % 100 < 14:
		return "prop_stones_%d" % (h / 100 % 2)
	return "prop_bush_%d" % (h / 100 % 3) if h % 100 < 26 else ""


## Schilf an Flüssen und Seen, Steine am Meeresstrand
func _shore_key(x: int, y: int) -> String:
	var land := 0
	var sand := false
	for d: Vector2i in Walker.DIRS:
		var t := Vector2i(x, y) + d
		if city.map.in_bounds(t.x, t.y) and not city.map.is_water(t.x, t.y):
			land += 1
			sand = sand or city.map.terrain[city.map.idx(t.x, t.y)] == CityMap.Terrain.SAND
	var h := _hash(x * 5 + 3, y * 11 + 1)
	if land == 0:
		return ""
	if sand:
		return "prop_shore_%d" % (h / 100 % 3) if h % 100 < 16 else ""
	return ("prop_reed_%d" % (h / 100 % 3) if h % 100 < 34 else "prop_shore_%d" % (h / 100 % 3) if h % 100 < 48 else "")


# ================================================================ Brücken
func is_bridge(x: int, y: int) -> bool:
	return city.map.in_bounds(x, y) and city.map.roads[city.map.idx(x, y)] != 0 and city.map.is_water(x, y)


## Verlauf einer Brücke auf einem Feld: [entlang y?, Teil], Teil: 0 einzeln, 1 beginnt, 2 Mitte, 3 endet (in Kartenrichtung)
func _bridge_part(x: int, y: int) -> Array:
	var m := city.map
	var ways := Walker.DIRS.map(func(d): return m.in_bounds(x + d.x, y + d.y) and m.roads[m.idx(x + d.x, y + d.y)] != 0)
	var along_y: bool = int(ways[1]) + int(ways[3]) > int(ways[0]) + int(ways[2])
	var d := Vector2i(0, 1) if along_y else Vector2i(1, 0)
	var after := is_bridge(x + d.x, y + d.y)
	var before := is_bridge(x - d.x, y - d.y)
	return [along_y, 2 if after and before else 1 if after else 3 if before else 0]


## Straßen im Wasser: Flüsse und schmale Buchten überspannt eine Brücke, im Meer wird aus der Straße eine Kaimauer.
## Zusammenhängende Felder sind immer dasselbe, damit eine Mole nicht mit einem Brückenbogen beginnt.
func is_quay(x: int, y: int) -> bool:
	return _wet_roads.get(city.map.idx(x, y), false) and is_bridge(x, y)


## Offenes Wasser: in beiden Richtungen ist das Ufer weit weg oder erst jenseits der Karte
func _open_sea(x: int, y: int) -> bool:
	var m := city.map
	for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
		var wide := 1
		for s: int in [1, -1]:
			for k in range(1, NARROWS + 1):
				var t := Vector2i(x, y) + d * s * k
				if not m.in_bounds(t.x, t.y):
					wide += NARROWS
					break
				if not m.is_water(t.x, t.y):
					break
				wide += 1
		if wide <= NARROWS:
			return false
	return true


## Alle Wasserstraßen, die mit diesem Feld zusammenhängen, neu einordnen; gibt sie zurück
func _survey(from: Vector2i) -> Array[Vector2i]:
	var run: Array[Vector2i] = [from]
	var seen := {from: true}
	var sea := false
	var head := 0
	while head < run.size():
		var t := run[head]
		head += 1
		sea = sea or _open_sea(t.x, t.y)
		for d: Vector2i in Walker.DIRS:
			if not seen.has(t + d) and is_bridge(t.x + d.x, t.y + d.y):
				seen[t + d] = true
				run.append(t + d)
	for t in run:
		_wet_roads[city.map.idx(t.x, t.y)] = sea
	return run


func _refresh_bridge(x: int, y: int) -> void:
	var i := city.map.idx(x, y)
	var there := is_bridge(x, y)
	if there == _wet_roads.has(i):
		_show_bridge(x, y)
		return
	var touched := {Vector2i(x, y): true}
	if there:
		for t in _survey(Vector2i(x, y)):
			touched[t] = true
	else:
		_wet_roads.erase(i)
		for d: Vector2i in Walker.DIRS:
			if is_bridge(x + d.x, y + d.y):
				for t in _survey(Vector2i(x, y) + d):
					touched[t] = true
	for t: Vector2i in touched:
		_show_bridge(t.x, t.y)


## Seiten, an denen eine Kaimauer weitergeht: 1 +x, 2 +y, 4 -x, 8 -y in Blickrichtung. Dort steht keine Wand im Wasser.
func _quay_sides(x: int, y: int) -> int:
	var m := city.map
	var mask := 0
	for k in 4:
		var t: Vector2i = Vector2i(x, y) + Walker.DIRS[k]
		if not m.in_bounds(t.x, t.y) or not m.is_water(t.x, t.y) or is_bridge(t.x, t.y) or m.occupant[m.idx(t.x, t.y)] != 0:
			mask |= 1 << posmod(k - Defs.view_turn, 4)
	return mask


## Übergänge vom Kai auf seine Nachbarn: auf Straßen neigt sich das Pflaster und löst sich in einzelne Platten auf, am bloßen
## Ufer liegen Steine, zu Grundstücken führen Stufen, und mit dem Kai eines Hafengebäudes verzahnt sich der Belag.
func _show_quay_ends(x: int, y: int) -> void:
	var m := city.map
	var i := m.idx(x, y)
	var ends := {}
	if is_quay(x, y):
		for k in 4:
			var t: Vector2i = Vector2i(x, y) + Walker.DIRS[k]
			if not m.in_bounds(t.x, t.y) or is_bridge(t.x, t.y):
				continue
			var built := m.occupant[m.idx(t.x, t.y)] != 0
			if m.is_water(t.x, t.y) and not built:
				continue
			var kind := ("join" if m.is_water(t.x, t.y) else "step") if built else "land" if m.has_road(t.x, t.y) else "bank"
			ends["quay_%s_%d_%d" % [kind, posmod(k - Defs.view_turn, 4), _hash(t.x * 5 + k, t.y * 3) % 2]] = t
	var old: Array = _quay_ends.get(i, [])
	if old.map(func(sp: Node) -> String: return sp.get_meta("key")) == ends.keys():
		return
	for sp: Node in old:
		sp.queue_free()
	_quay_ends.erase(i)
	var list := []
	for key: String in ends:
		if not Sprites.has(key):
			continue
		var sc := Sprites.scale_of(key)
		var sp := Sprite2D.new()
		sp.texture = Sprites.lit(key)
		sp.material = figure_material()
		sp.centered = false
		sp.scale = Vector2(sc, sc)
		sp.position = Defs.site(Vector2(ends[key]), 1.0)
		sp.offset = -Sprites.anchor(key)
		sp.set_meta("key", key)
		var lot: Vector2i = ends[key]
		var b: Building = city.buildings.get(m.occupant[m.idx(lot.x, lot.y)])
		# Vor dem Gebäude liegen die Platten immer obenauf. Dahinter nur, wo am Rand nichts steht, das sie verdecken könnten
		if b != null and (int(key.get_slice("_", 2)) >= 2 or b.type in CLEAR_EDGES):
			sp.position.y += QUAY_JOINT
			sp.offset.y -= QUAY_JOINT / sc
			add_child(sp)
		else:
			bridges.add_child(sp)
		list.append(sp)
	if not list.is_empty():
		_quay_ends[i] = list


func _show_bridge(x: int, y: int) -> void:
	_show_quay_ends(x, y)
	var i := city.map.idx(x, y)
	var key := ""
	if is_quay(x, y):
		key = "quay_%d_%d" % [_quay_sides(x, y), 1 if _hash(x * 3 + 1, y * 7 + 5) % 100 < 40 else 0]
	elif is_bridge(x, y):
		var part := _bridge_part(x, y)
		var turn := Defs.view_turn
		# gedreht zeigt die Achse in die andere Richtung; ab einer halben Drehung vertauschen sich Anfang und Ende
		var along_y: bool = part[0] != (turn % 2 == 1)
		var dir := posmod((1 if part[0] else 0) - turn, 4)
		var k: int = part[1] if dir < 2 else [0, 3, 2, 1][part[1]]
		key = "bridge_%s_%d" % ["y" if along_y else "x", k]
	if _bridges.has(i):
		if _bridges[i].get_meta("key") == key:
			return
		_bridges[i].queue_free()
		_bridges.erase(i)
	if key == "" or Sprites.texture(key) == null:
		return
	var sp := Sprite2D.new()
	var sc := Sprites.scale_of(key)
	sp.texture = Sprites.lit(key)
	sp.material = figure_material()
	sp.centered = false
	sp.scale = Vector2(sc, sc)
	sp.position = Defs.site(Vector2(x, y), 1.0)
	sp.offset = -Sprites.anchor(key)
	sp.set_meta("key", key)
	bridges.add_child(sp)
	_bridges[i] = sp


## Höhe der Fahrbahn über dem Boden an einer Kartenposition, in Pixeln
func _bridge_lift(p: Vector2) -> float:
	var t := Vector2i(p.floor())
	if not is_bridge(t.x, t.y):
		return 0.0 if _wet_roads.is_empty() else _ramp_lift(p, t)
	if is_quay(t.x, t.y):
		return QUAY_LIFT
	var part := _bridge_part(t.x, t.y)
	var u: float = p.y - t.y if part[0] else p.x - t.x
	match part[1]:
		0:
			return BRIDGE_LIFT * sin(PI * u)
		1:
			return BRIDGE_LIFT * sin(PI * 0.5 * u)
		3:
			return BRIDGE_LIFT * sin(PI * 0.5 * (1.0 - u))
	return BRIDGE_LIFT


## Auf dem Straßenfeld vor einer Kaimauer geht es die Schräge hinunter
func _ramp_lift(p: Vector2, t: Vector2i) -> float:
	var at := p - Vector2(t)
	var lift := 0.0
	for k in 4:
		var d: Vector2i = Walker.DIRS[k]
		var away := (1.0 - at.x if d.x > 0 else at.x) if d.x != 0 else (1.0 - at.y if d.y > 0 else at.y)
		if away < QUAY_RAMP and city.map.in_bounds(t.x + d.x, t.y + d.y) and is_quay(t.x + d.x, t.y + d.y):
			lift = maxf(lift, QUAY_LIFT * (1.0 - smoothstep(0.0, QUAY_RAMP, away)))
	return lift


## Was Bewohner in die Winkel zwischen ihren Häusern stellen und pflanzen
const NOOKS := ["prop_barrels_0", "prop_amphorae_0", "prop_woodpile_0", "prop_crates_0", "prop_bush_1", "prop_beds_0", "prop_beds_1", "prop_laundry_0",
		"prop_fig_0", "prop_fig_1", "prop_coop_0", "prop_seat_0", "prop_shrub_0"]


## Büsche, Steine und Hausrat auf freien Feldern neben Straßen und Häusern; reine Zierde.
func _wayside_key(x: int, y: int) -> String:
	var h := _hash(x * 3 + 1, y * 7 + 5)
	var near_house := false
	var near_way := false
	for d: Vector2i in Walker.DIRS:
		var t := Vector2i(x, y) + d
		if not city.map.in_bounds(t.x, t.y):
			continue
		near_way = near_way or city.map.has_road(t.x, t.y)
		var b := city.building_at(t.x, t.y)
		near_house = near_house or (b != null and b.kind not in ["decoration", "ruin"])
	if near_house and h % 100 < 52:
		return NOOKS[h / 100 % NOOKS.size()]
	if (near_way or near_house) and h % 100 < 72:
		return ["prop_tuft_0", "prop_tuft_1", "prop_bush_0", "prop_stones_0", "prop_tuft_2", "prop_bush_2", "prop_stones_1"][h / 100 % 7]
	if city.map.terrain[city.map.idx(x, y)] == CityMap.Terrain.SAND:
		return "prop_dune_%d" % (h / 100 % 2) if h % 100 < 14 else ""
	# Wildwuchs steht in Gruppen und wird zum Waldrand hin dichter
	var near_wood := false
	for d: Vector2i in Walker.DIRS:
		near_wood = near_wood or (city.map.in_bounds(x + d.x, y + d.y) and city.map.terrain[city.map.idx(x + d.x, y + d.y)] == CityMap.Terrain.FOREST)
	if near_wood and h % 100 < 46:
		return ["prop_bush_0", "prop_tuft_1", "prop_bush_2", "prop_bush_1", "prop_tuft_2"][h / 100 % 5]
	# Hohes Gras in Inseln auf offenem Land, nicht auf trockener Erde
	if city.map.terrain[city.map.idx(x, y)] != CityMap.Terrain.DRY and not near_way and not near_house:
		# je Block von 9 × 9 Feldern höchstens eine rundliche Insel, die nach außen ausdünnt
		var bx := x / 9
		var by := y / 9
		var kind := _rand(bx, by, 11)
		var mid := Vector2(bx * 9 + 2.5 + 4.0 * _rand(bx, by, 14), by * 9 + 2.5 + 4.0 * _rand(bx, by, 15))
		var dense := 1.0 - Vector2(x + 0.5, y + 0.5).distance_to(mid) / (2.2 + 2.6 * _rand(bx, by, 16))
		if kind > 0.62 and _rand(x, y, 12) < dense * 1.3:
			return "prop_tall_%d" % (h / 100 % 3)
		if _rand(x, y, 13) < 0.018:
			return "prop_shrub_%d" % (h / 100 % 3)
	if h % 100 < (30 if _hash(x / 4 * 31 + 7, y / 4 * 17 + 3) % 5 == 0 else 6):
		return ["prop_tuft_0", "prop_bush_0", "prop_tuft_1", "prop_stones_0", "prop_tuft_2", "prop_bush_2"][h / 100 % 6]
	return ""


## Ort im Feld, zur Straße oder zum Haus hin gerückt
func _wayside_spot(x: int, y: int) -> Vector2:
	var h := _hash(x * 11, y * 13)
	var p := Vector2(0.5, 0.5) + Vector2(h % 41 - 20, h / 41 % 41 - 20) * 0.008
	for d: Vector2i in Walker.DIRS:
		if city.map.in_bounds(x + d.x, y + d.y) and (city.map.has_road(x + d.x, y + d.y) or city.map.occupant[city.map.idx(x + d.x, y + d.y)] != 0):
			return p + Vector2(d) * 0.18
	if city.map.trees[city.map.idx(x, y)] == 0 and not city.map.is_water(x, y):
		return Vector2(0.1 + 0.8 * _rand(x, y, 17), 0.1 + 0.8 * _rand(x, y, 18))
	return p


static func _hash(x: int, y: int) -> int:
	var h := (x * 73856093) ^ (y * 19349663)
	return absi(h)


# ================================================================ Walker
## Die vorderste Figur an einem Punkt der Karte: {sprite, key, seed, walker, building} oder {}.
func person_at(at: Vector2) -> Dictionary:
	var found := {}
	var best := -INF
	var all := []
	for id in _walkers:
		all.append([_walkers[id], _walkers[id].get_meta("key"), id, city.walkers.get(id), null])
	for id in _strollers:
		all.append([_strollers[id], passersby.people[id].type if passersby.people.has(id) else "", id + 500000, null, null])
	for id in _boats:
		all.append([_boats[id], boats.fleet[id].type if boats.fleet.has(id) else "", id + 700000, null, null])
	for t: Vector2i in _groups:
		for n in _groups[t].size():
			all.append([_groups[t][n].sprite, _groups[t][n].key, 900000 + t.x * 4096 + t.y * 8 + n, null, null])
	for id in _work:
		for n in _work[id].actors.size():
			all.append([_work[id].actors[n].sprite, _work[id].actors[n].key, 7000000 + id * 32 + n, null, city.buildings.get(id)])
	for p: Array in all:
		var sp: Sprite2D = p[0]
		if not sp.is_visible_in_tree() or sp.modulate.a < 0.3 or not body_of(sp, p[1]).has_point(at):
			continue
		var depth := sp.position.y
		if depth > best and Roles.PEOPLE.has("walker_cart" if String(p[1]).begins_with("walker_cart") else p[1]):
			best = depth
			found = {"sprite": sp, "key": p[1], "seed": p[2], "walker": p[3], "building": p[4]}
	return found


## Umriss des Körpers auf der Karte; etwas großzügig, damit man auch laufende Figuren trifft
static func body_of(sp: Sprite2D, key: String) -> Rect2:
	var foot := sp.position + Vector2(0.0, (sp.offset.y + Sprites.anchor(key).y) * sp.scale.y)
	var half := 8.0
	var tall := 36.0
	if key.begins_with("walker_cart") or key.begins_with("walker_caravan") or key.begins_with("worker_chariot"):
		half = 22.0
		tall = 38.0
	elif key.begins_with("walker_boat"):
		half = 26.0
	elif key.begins_with("walker_ship"):
		half = 46.0
		tall = 80.0
	elif key.begins_with("worker_duel") or key == "worker_wrestlers":
		half = 14.0
	elif key in ["walker_dog", "worker_pig"]:
		half = 11.0
		tall = 18.0
	elif key.begins_with("walker_child"):
		tall = 26.0
	return Rect2(foot.x - half, foot.y - tall, half * 2.0, tall + 4.0)


## Karren zeigen, was sie geladen haben.
static func _walker_key(w: Walker) -> String:
	if w.type == "cart":
		for g: String in w.cargo:
			if int(w.cargo[g]) > 0 and Sprites.has("walker_cart_" + g):
				return "walker_cart_" + g
	return "walker_" + w.type


func _process(delta: float) -> void:
	if city == null:
		return
	_seen = (get_viewport().get_canvas_transform().affine_inverse() * get_viewport_rect()).grow(4.0 * STRIP)
	_update_street_life(delta)
	_turn_wheels(delta)
	_work_timer -= delta
	if _work_timer <= 0.0:
		_work_timer = 0.4
		_refresh_work()
	_animate_work()
	for id in _walkers.keys():
		if not city.walkers.has(id):
			_walkers[id].queue_free()
			_walkers.erase(id)
	for w: Walker in city.walkers.values():
		var sp: Sprite2D = _walkers.get(w.id)
		# außerhalb des Bildes genügt es, die Figur wegzulassen
		if not _seen.has_point(Defs.tile_to_screen(Vector2(w.tile))):
			if sp:
				sp.visible = false
			continue
		var key := _walker_key(w)
		if sp == null:
			sp = _sheet_sprite(key)
			if sp == null:
				continue
			sp.set_meta("key", key)
			_walkers[w.id] = sp
		elif sp.get_meta("key") != key:
			sp.texture = Sprites.lit(key)
			sp.scale = Vector2.ONE * _figure_scale(key)
			sp.offset = -Sprites.anchor(key)
			sp.set_meta("key", key)
		sp.visible = true
		_place_walker(sp, w, key)
	# Brennende Gebäude nachziehen
	for b: Building in city.buildings.values():
		if b.burning > 0 and not _fires.has(b.id) and _buildings.has(b.id):
			_on_updated(b)
		elif b.burning == 0 and _fires.has(b.id):
			_on_updated(b)


## Bilder für Figuren, die nur zur Darstellung unterwegs sind
func _show_extras(sprites: Dictionary, extras: Dictionary, alpha: Callable) -> void:
	for id in sprites.keys():
		if not extras.has(id):
			sprites[id].queue_free()
			sprites.erase(id)
	for id in extras:
		var w: Walker = extras[id]
		var sp: Sprite2D = sprites.get(id)
		if sp == null:
			sp = _sheet_sprite(w.type)
			if sp == null:
				continue
			sprites[id] = sp
		sp.visible = _seen.has_point(Defs.tile_to_screen(Vector2(w.tile)))
		if sp.visible:
			_place_walker(sp, w, w.type)
			sp.modulate.a = alpha.call(w, tick_frac)


## Passanten, Boote und Grüppchen auf den Plätzen
func _update_street_life(delta: float) -> void:
	passersby.update(city, _glow_now)
	_show_extras(_strollers, passersby.people, passersby.alpha)
	boats.update(city, _glow_now)
	_show_extras(_boats, boats.fleet, boats.alpha)
	_groups_timer -= delta
	if _groups_timer <= 0.0:
		_groups_timer = 1.5
		_refresh_groups()
	var t := (city.tick + tick_frac) / Defs.TICKS_PER_SECOND
	for at: Vector2i in _groups:
		if not _seen.has_point(Defs.tile_to_screen(Vector2(at))):
			continue
		for g: Dictionary in _groups[at]:
			var e := Sprites.entry(g.key)
			var f := int(fposmod(t * 0.38 + g.phase, 1.0) * int(e.frames)) % int(e.frames)
			g.sprite.region_rect.position.x = f * float(e.frame[0])


## Auf jedem vierten Platzfeld steht jemand im Gespräch, liest, musiziert oder fegt.
func _refresh_groups() -> void:
	var m := city.map
	var wanted := {}
	if city.population >= 60:
		for i in m.roads.size():
			if m.roads[i] == CityMap.PLAZA and _rand(i % m.size, i / m.size, 51) < 0.28:
				wanted[Vector2i(i % m.size, i / m.size)] = true
	for at: Vector2i in _groups.keys():
		if not wanted.has(at):
			for g: Dictionary in _groups[at]:
				g.sprite.queue_free()
			_groups.erase(at)
	for at: Vector2i in wanted:
		if not _groups.has(at):
			_groups[at] = _make_group(at)


func _clear_groups() -> void:
	for list: Array in _groups.values():
		for g: Dictionary in list:
			g.sprite.queue_free()
	_groups.clear()
	_groups_timer = 0.0


const GROUPS := [["talker_0", "talker_1"], ["talker_2", "talker_3"], ["musician", "talker_2"], ["talker_1", "talker_3"], ["reader"], ["broom"], ["talker_0", "talker_2"]]


func _make_group(at: Vector2i) -> Array:
	var out := []
	var kinds: Array = GROUPS[int(_rand(at.x, at.y, 52) * (GROUPS.size() - 0.001))]
	for n in kinds.size():
		var key: String = "worker_" + kinds[n]
		var sp := _sheet_sprite(key)
		if sp == null:
			continue
		var e := Sprites.entry(key)
		# zwei Leute stehen einander in Blickrichtung +x und -x gegenüber
		var row: Array = facing_row(Vector2.RIGHT if n == 0 else Vector2.LEFT, 2)
		sp.region_rect = Rect2(0, row[0] * float(e.frame[1]), e.frame[0], e.frame[1])
		sp.flip_h = row[1]
		if sp.flip_h:
			sp.offset.x = -(float(e.frame[0]) - Sprites.anchor(key).x)
		var o := Vector2(0.0 if kinds.size() == 1 else -0.17 + 0.34 * n, 0.0)
		sp.position = Defs.iso(Defs.view_corner(Vector2(at), 1.0) + Vector2(0.5, 0.5) + o)
		out.append({"sprite": sp, "key": key, "phase": _rand(at.x, at.y, 53 + n)})
	return out


## Blickrichtung, die in Kurven weich herumschwenkt: So sieht man beim Abbiegen auch die schräge Ansicht.
func _heading(sp: Sprite2D, to: Vector2) -> Vector2:
	var old: Vector2 = sp.get_meta("heading", to)
	if old.dot(to) < -0.5:
		old = to.orthogonal()          # Kehrtwende über die Seite
	var now := old.lerp(to, 1.0 - exp(-get_process_delta_time() * 7.0))
	sp.set_meta("heading", now)
	return now


func _place_walker(sp: Sprite2D, w: Walker, key: String) -> void:
	var moving := w.next != w.tile and w.state != Walker.State.WAIT
	var prog := w.progress
	if moving:
		prog = minf(prog + w.speed * w.pace * tick_frac, 0.999)
	var a := Vector2(w.tile) + Vector2(0.5, 0.5)
	var b := Vector2(w.next) + Vector2(0.5, 0.5)
	var p := a.lerp(b, prog)
	# Rechtsverkehr: etwas zur rechten Straßenseite versetzt
	var d: Vector2i = Walker.DIRS[w.dir]
	if w.role != "ship":
		var aside := Vector2(-d.y, d.x) * w.lane
		w.shift = aside if w.shift == Vector2.ZERO else w.shift.lerp(aside, 0.12)   # in Kurven weich hinüber
		p += w.shift
	sp.position = Defs.tile_to_screen(p)
	var lift := _bridge_lift(p) if w.role != "ship" else 0.0
	var e := Sprites.entry(key)
	var fw: float = e.frame[0]
	var fh: float = e.frame[1]
	var frames: int = e.frames
	var frame := 0
	if moving:
		frame = int((w.anim + w.speed * w.pace * tick_frac) * 9.0 / PEOPLE_SCALE * frames / 8.0) % frames
	var dir := posmod(w.dir - Defs.view_turn, 4)
	var row := facing_row(_heading(sp, Vector2(Walker.DIRS[dir])), e.dirs.size())
	sp.flip_h = row[1]
	sp.region_rect = Rect2(frame * fw, row[0] * fh, fw, fh)
	if sp.flip_h:
		sp.offset.x = -(fw - Sprites.anchor(key).x)
	else:
		sp.offset.x = -Sprites.anchor(key).x
	sp.offset.y = -Sprites.anchor(key).y - lift / sp.scale.y
