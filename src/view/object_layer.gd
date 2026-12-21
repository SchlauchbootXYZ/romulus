class_name ObjectLayer
extends Node2D
## Alle stehenden und laufenden Objekte: Gebäude, Bäume, Felsen, Walker.
## Tiefensortierung per Y-Sort; große Gebäude werden dafür in senkrechte Streifen von einem
## halben Feld Breite zerlegt, die jeweils an der vorderen Kante ihrer Grundfläche sortiert werden.

const STRIP := 32.0
const FIRE_TINT := Color(0.55, 0.42, 0.36)

var city: City
var tick_frac := 0.0
var highlight_id := 0
var tints: Dictionary = {}          ## id -> Color (Overlay)
var dim_others := false

var _buildings: Dictionary = {}    ## id -> Array[Sprite2D]
var _statics: Dictionary = {}      ## Feldindex -> Sprite2D
var _walkers: Dictionary = {}      ## id -> Sprite2D
var _fires: Dictionary = {}        ## id -> Node2D
var _fire_tex: Texture2D
var _smoke_tex: Texture2D


func setup(c: City) -> void:
	city = c
	y_sort_enabled = true
	_fire_tex = _make_soft_dot(Color(1.0, 0.75, 0.3))
	_smoke_tex = _make_soft_dot(Color(0.35, 0.33, 0.32))
	var n := city.map.size
	for i in n * n:
		_refresh_static(i % n, i / n)
	for b: Building in city.buildings.values():
		_add_building(b)
	city.building_added.connect(_on_added)
	city.building_removed.connect(_on_removed)
	city.building_updated.connect(_on_updated)
	city.tiles_changed.connect(_on_tiles_changed)


# ================================================================ Gebäude
func _on_added(b: Building) -> void:
	_add_building(b)
	for ty in range(b.y, b.y + b.size):
		for tx in range(b.x, b.x + b.size):
			_refresh_static(tx, ty)


func _on_removed(b: Building) -> void:
	_remove_building(b.id)


func _on_updated(b: Building) -> void:
	_remove_building(b.id)
	if city.buildings.has(b.id):
		_add_building(b)


func _remove_building(id: int) -> void:
	for s: Node in _buildings.get(id, []):
		s.queue_free()
	_buildings.erase(id)
	if _fires.has(id):
		_fires[id].queue_free()
		_fires.erase(id)


func _add_building(b: Building) -> void:
	var key := b.sprite_key()
	var tex := Sprites.texture(key)
	if tex == null:
		push_warning("Sprite fehlt: " + key)
		return
	var sprites := make_strips(tex, Sprites.anchor(key), Sprites.scale_of(key), Vector2i(b.x, b.y), b.size)
	var tint := _base_modulate(b)
	for s: Sprite2D in sprites:
		s.modulate = tint
		add_child(s)
	_buildings[b.id] = sprites
	if b.burning > 0:
		_add_fire(b)
	if b.id == highlight_id:
		set_highlight(b.id)


## Zerlegt ein Gebäudebild in Streifen mit passender Sortierposition.
static func make_strips(tex: Texture2D, anchor: Vector2, sc: float, tile: Vector2i, s: int) -> Array:
	var out := []
	var top := Defs.tile_to_screen(Vector2(tile))
	var w := float(tex.get_width())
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


func _base_modulate(b: Building) -> Color:
	if b.burning > 0:
		return FIRE_TINT
	if tints.has(b.id):
		return tints[b.id]
	if dim_others:
		return Color(0.55, 0.55, 0.58)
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
	var top := Defs.tile_to_screen(Vector2(b.x, b.y))
	root.position = Vector2(top.x, top.y + b.size * STRIP + 2.0)
	var spots := [Vector2(b.x + b.size * 0.5, b.y + b.size * 0.5)]
	if b.size >= 2:
		spots.append(Vector2(b.x + 0.5, b.y + b.size - 0.5))
		spots.append(Vector2(b.x + b.size - 0.5, b.y + 0.5))
	for t: Vector2 in spots:
		var p := Defs.tile_to_screen(t) - root.position + Vector2(0, -12)
		root.add_child(_flames(p, b.size))
	add_child(root)
	_fires[b.id] = root


func _flames(at: Vector2, s: int) -> Node2D:
	var g := Node2D.new()
	g.position = at
	var smoke := CPUParticles2D.new()
	smoke.texture = _smoke_tex
	smoke.amount = 14
	smoke.lifetime = 2.6
	smoke.direction = Vector2(0.2, -1)
	smoke.spread = 12.0
	smoke.gravity = Vector2(6, -10)
	smoke.initial_velocity_min = 20.0
	smoke.initial_velocity_max = 34.0
	smoke.scale_amount_min = 0.5
	smoke.scale_amount_max = 1.2 + s * 0.2
	smoke.color_ramp = _ramp([Color(0.3, 0.28, 0.27, 0.0), Color(0.3, 0.28, 0.27, 0.55), Color(0.4, 0.38, 0.37, 0.0)])
	smoke.position = Vector2(0, -18)
	g.add_child(smoke)
	var fire := CPUParticles2D.new()
	fire.texture = _fire_tex
	fire.amount = 26
	fire.lifetime = 0.7
	fire.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 8.0
	fire.direction = Vector2(0, -1)
	fire.spread = 18.0
	fire.gravity = Vector2(0, -60)
	fire.initial_velocity_min = 16.0
	fire.initial_velocity_max = 40.0
	fire.scale_amount_min = 0.25
	fire.scale_amount_max = 0.6
	fire.color_ramp = _ramp([Color(1.0, 0.95, 0.6, 0.9), Color(1.0, 0.55, 0.15, 0.8), Color(0.6, 0.12, 0.05, 0.0)])
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	fire.material = mat
	g.add_child(fire)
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
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var d := Vector2(x - 15.5, y - 15.5).length() / 16.0
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, a * a))
	return ImageTexture.create_from_image(img)


# ================================================================ Bäume und Felsen
func _on_tiles_changed(rect: Rect2i) -> void:
	for ty in range(rect.position.y, rect.end.y):
		for tx in range(rect.position.x, rect.end.x):
			if city.map.in_bounds(tx, ty):
				_refresh_static(tx, ty)


func _refresh_static(x: int, y: int) -> void:
	var m := city.map
	var i := m.idx(x, y)
	var key := ""
	if m.occupant[i] == 0 and m.roads[i] == 0:
		if m.trees[i] > 0:
			key = "tree_%s_%d" % [m.tree_style, m.trees[i]]
		else:
			match m.terrain[i]:
				CityMap.Terrain.ROCK:
					key = "rock_rock_%d" % (1 + _hash(x, y) % 4)
				CityMap.Terrain.ORE:
					key = "rock_ore_%d" % (1 + _hash(x, y) % 4)
				CityMap.Terrain.MARBLE:
					key = "rock_marble_%d" % (1 + _hash(x, y) % 4)
	var old: Sprite2D = _statics.get(i)
	if key == "":
		if old:
			old.queue_free()
			_statics.erase(i)
		return
	var tex := Sprites.texture(key)
	if tex == null:
		return
	if old and old.texture == tex:
		return
	if old:
		old.queue_free()
	var a := Sprites.anchor(key)
	var sc := Sprites.scale_of(key)
	var top := Defs.tile_to_screen(Vector2(x, y))
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.centered = false
	sp.scale = Vector2(sc, sc)
	# kleine Zufallsverschiebung, damit Wälder nicht wie ein Raster wirken
	var jitter := Vector2(float(_hash(x * 7, y) % 9) - 4.0, float(_hash(x, y * 5) % 5) - 2.0)
	sp.position = Vector2(top.x, top.y + STRIP) + jitter
	sp.offset = (top - a * sc - sp.position + jitter) / sc
	add_child(sp)
	_statics[i] = sp


static func _hash(x: int, y: int) -> int:
	var h := (x * 73856093) ^ (y * 19349663)
	return absi(h)


# ================================================================ Walker
func _process(_delta: float) -> void:
	if city == null:
		return
	for id in _walkers.keys():
		if not city.walkers.has(id):
			_walkers[id].queue_free()
			_walkers.erase(id)
	for w: Walker in city.walkers.values():
		var sp: Sprite2D = _walkers.get(w.id)
		var key := "walker_" + w.type
		if sp == null:
			var tex := Sprites.texture(key)
			if tex == null:
				continue
			sp = Sprite2D.new()
			sp.texture = tex
			sp.centered = false
			sp.region_enabled = true
			sp.scale = Vector2.ONE * Sprites.scale_of(key)
			sp.offset = -Sprites.anchor(key)
			sp.set_meta("key", key)
			add_child(sp)
			_walkers[w.id] = sp
		elif sp.get_meta("key") != key:
			sp.texture = Sprites.texture(key)
			sp.scale = Vector2.ONE * Sprites.scale_of(key)
			sp.offset = -Sprites.anchor(key)
			sp.set_meta("key", key)
		_place_walker(sp, w, key)
	# Brennende Gebäude nachziehen
	for b: Building in city.buildings.values():
		if b.burning > 0 and not _fires.has(b.id) and _buildings.has(b.id):
			_on_updated(b)
		elif b.burning == 0 and _fires.has(b.id):
			_on_updated(b)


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
		p += Vector2(-d.y, d.x) * 0.16
	sp.position = Defs.tile_to_screen(p)
	var e := Sprites.entry(key)
	var fw: float = e.frame[0]
	var fh: float = e.frame[1]
	var frames: int = e.frames
	var frame := 0
	if moving:
		frame = int((w.anim + w.speed * w.pace * tick_frac) * 9.0) % frames
	var row := 0 if w.dir == 0 or w.dir == 1 else 1
	sp.flip_h = w.dir == 1 or w.dir == 2
	sp.region_rect = Rect2(frame * fw, row * fh, fw, fh)
	if sp.flip_h:
		sp.offset.x = -(fw - Sprites.anchor(key).x)
	else:
		sp.offset.x = -Sprites.anchor(key).x
