class_name CityView
extends Node2D
## Detailansicht der Stadt: Boden, Markierungen, Objekte, Bauvorschau, Werkzeuge und Kamera.

signal view_turned
signal overlay_changed(kind: String)
signal building_clicked(b: Building)
signal menu_requested              ## Rechtsklick auf freies Gelände
signal hover_changed(tile: Vector2i)
signal tool_changed(tool: String)
signal placement_hint(text: String, ok: bool)

const OK_COLOR := Color(0.35, 0.95, 0.45, 0.42)
const BAD_COLOR := Color(1.0, 0.25, 0.2, 0.45)
const SEL_COLOR := Color(1.0, 0.85, 0.35, 0.9)

var city: City
var turn := -1                    ## Ausrichtung beim Bauen: 0..3, -1 = zur Straße hin
var terrain: TerrainLayer
var marker: Node2D
var objects: ObjectLayer
var ghosts: Node2D
var camera: CameraController

var tool := ""                  ## "", "road", "path", "plaza", "demolish", "move" oder Gebäudetyp
var moving: Building = null     ## Gebäude, das mit dem Werkzeug „move“ versetzt wird
var hover := Vector2i(-1, -1)
var drag_start := Vector2i(-1, -1)
var dragging := false
var selected: Building = null
var overlay := ""
var sky: SkyLayer
var rain: ColorRect
var day: DayCycle
var reach := {"kind": "", "field": PackedByteArray()}   ## Einzugsgebiet des ausgewählten Gebäudes
var reached: Array = []         ## Gebäude, die es versorgt
var _reach_stale := false

var _plan: Array = []           ## [{type, x, y, ok}]
var _plan_tiles: Array = []     ## [[Vector2i, ok]] für Wege/Platz/Abriss
var _ghost_pool: Array = []


func setup(c: City) -> void:
	city = c
	Defs.view_turn = 0
	Defs.view_size = float(c.map.size)
	Defs.relief = c.map.heights
	terrain = TerrainLayer.new()
	add_child(terrain)
	terrain.setup(c.map)
	for b: Building in c.buildings.values():
		terrain.set_lot(b.rect(), _lot_kind(b))
	c.building_added.connect(func(b: Building): terrain.set_lot(b.rect(), _lot_kind(b)))
	c.building_removed.connect(func(b: Building): terrain.set_lot(b.rect(), 0))
	var cover := GroundCover.new()
	add_child(cover)
	cover.setup(c)
	marker = Node2D.new()
	marker.draw.connect(_draw_marker)
	add_child(marker)
	objects = ObjectLayer.new()
	objects.cover = cover
	objects.casts = CastShadows.new()
	objects.casts.city_tree = objects.tree_at
	add_child(objects.casts)
	objects.casts.setup(c)
	objects.shadows = Node2D.new()
	add_child(objects.shadows)
	objects.bridges = Node2D.new()
	objects.bridges.y_sort_enabled = true
	add_child(objects.bridges)
	add_child(objects)
	objects.setup(c)
	sky = SkyLayer.new()
	add_child(sky)
	sky.setup(c)
	sky.set_damp(terrain.damp_map())
	# Farbstimmung nur über der Stadt; die Oberfläche liegt auf Ebenen darüber
	var grade_layer := CanvasLayer.new()
	grade_layer.layer = 1
	rain = ColorRect.new()
	rain.set_anchors_preset(Control.PRESET_FULL_RECT)
	rain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rain.material = ShaderMaterial.new()
	rain.material.shader = load("res://src/view/rain.gdshader")
	rain.visible = false
	grade_layer.add_child(rain)
	var grade := ColorRect.new()
	grade.set_anchors_preset(Control.PRESET_FULL_RECT)
	grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grade.material = ShaderMaterial.new()
	grade.material.shader = load("res://src/view/grade.gdshader")
	grade_layer.add_child(grade)
	add_child(grade_layer)
	day = DayCycle.new()
	ghosts = Node2D.new()
	ghosts.z_index = 10
	add_child(ghosts)
	camera = CameraController.new()
	camera.map_size = c.map.size
	add_child(camera)
	camera.make_current()
	camera.center_on_tile(start_tile(c))
	c.tiles_changed.connect(func(r): terrain.refresh_tiles(r))
	c.building_removed.connect(func(b):
		if moving == b:
			set_tool("")   # abgebrannt oder eingestürzt, während es versetzt wurde
		if selected == b:
			select(null))
	terrain.set_grid(Settings.show_grid)
	add_child(day)
	day.setup(self)
	# Neue Straßen und Häuser ändern das Einzugsgebiet
	c.tiles_changed.connect(func(_r): _reach_stale = true)
	c.building_added.connect(func(_b): _reach_stale = true)
	c.building_removed.connect(func(_b): _reach_stale = true)


static func _lot_kind(b: Building) -> int:
	return 5 if b.def.get("category", "") == "parks" else 4


# ================================================================ Werkzeuge
## Dreht die ganze Stadtansicht um eine Vierteldrehung; der Blickpunkt in der Bildmitte bleibt.
func turn_view(step: int) -> void:
	var center := Defs.screen_to_tile(camera.position)
	Defs.view_turn = posmod(Defs.view_turn + step, 4)
	terrain.set_view_turn(Defs.view_turn)
	sky.set_view_turn(Defs.view_turn)
	objects.rebuild()
	camera.look_at_point(Defs.tile_to_screen(center))
	hover = Vector2i(-1, -1)
	_update_hover()
	marker.queue_redraw()
	view_turned.emit()


func can_rotate_building() -> bool:
	if tool == "":
		return selected != null and Building.turns(selected.type) > 1
	return Building.turns(_tool_type()) > 1


## Dreht das Gebäude am Mauszeiger oder, ohne Werkzeug, das ausgewählte. Gibt es keines, dreht sich die Ansicht.
func rotate_tool(step: int) -> void:
	if not can_rotate_building():
		turn_view(step)
		Audio.play("click", -6.0)
		return
	if tool == "":
		if selected:
			city.rotate_building(selected, step)
			objects.set_highlight(selected.id)
			Audio.play("click", -6.0)
		return
	turn = posmod((turn if turn >= 0 else _plan_rot()) + step, Building.turns(_tool_type()))
	Audio.play("click", -6.0)
	_update_preview()


## Ausrichtung, die das Gebäude am Mauszeiger gerade hat
func _plan_rot() -> int:
	return int(_plan[0].get("rot", 0)) if not _plan.is_empty() else 0


func set_tool(t: String) -> void:
	if t != tool:
		turn = -1
	tool = t
	dragging = false
	if t != "move" and moving:
		moving = null
		objects.set_lifted(0)
	_update_preview()
	tool_changed.emit(tool)
	if t != "":
		select(null)


## Gebäudetyp, um den es beim aktuellen Werkzeug geht
func _tool_type() -> String:
	return moving.type if tool == "move" and moving else tool


## Nimmt ein Gebäude auf, um es an anderer Stelle abzusetzen.
func start_move(b: Building) -> bool:
	if b == null or b.kind == "ruin" or b.burning > 0:
		return false
	set_tool("")
	moving = b
	set_tool("move")
	objects.set_lifted(b.id)
	Audio.play("click")
	return true


func select(b: Building) -> void:
	selected = b
	refresh_reach()
	objects.set_highlight(b.id if b else 0)
	marker.queue_redraw()


## Zeigt, wie weit das ausgewählte Gebäude wirkt.
func refresh_reach() -> void:
	reach = city.reach_of(selected) if selected else {"kind": "", "field": PackedByteArray()}
	reached = []
	if reach.kind == "service":
		reached = city.buildings_in_reach(selected, reach.field)
	terrain.set_reach(reach.kind, reach.field)
	objects.set_reached(reached)


func mouse_tile() -> Vector2i:
	var p := Defs.screen_to_tile(get_global_mouse_position())
	return Vector2i(floori(p.x), floori(p.y))


func _unhandled_input(event: InputEvent) -> void:
	if camera.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		_update_hover()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and mb.double_click and tool == "" and start_move(city.building_at(hover.x, hover.y)):
				dragging = false   # der erste Klick hat es schon ausgewählt
			elif mb.pressed:
				_update_hover()
				drag_start = hover
				dragging = true
				_update_preview()
			elif dragging:
				dragging = false
				_apply()
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and not mb.pressed:
			if tool == "" and not dragging and city.map.in_bounds(hover.x, hover.y) and city.building_at(hover.x, hover.y) == null:
				select(null)
				menu_requested.emit()
			else:
				cancel()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cancel"):
		if cancel():
			get_viewport().set_input_as_handled()


## Bricht die aktuelle Aktion ab; false, wenn nichts abzubrechen war.
func cancel() -> bool:
	if dragging:
		dragging = false
		_update_preview()
	elif tool != "":
		set_tool("")
	elif selected:
		select(null)
	else:
		return false
	return true


func _process(_delta: float) -> void:
	if _reach_stale:
		_reach_stale = false
		if selected:
			refresh_reach()
	if objects.cover:
		objects.cover.set_zoom(camera.zoom.x)
	if city and mouse_tile() != hover:
		_update_hover()


func _update_hover() -> void:
	var t := mouse_tile()
	if t == hover:
		return
	hover = t
	hover_changed.emit(t)
	_update_preview()


func _building_origin(type: String, t: Vector2i) -> Vector2i:
	var s := int(Defs.building(type).size)
	return t - Vector2i((s - 1) / 2, (s - 1) / 2)


func refresh_preview() -> void:
	_update_preview()


func _update_preview() -> void:
	_plan = []
	_plan_tiles = []
	var hint := ""
	var hint_ok := true
	if tool == "" or not city.map.in_bounds(hover.x, hover.y):
		_show_ghosts()
		marker.queue_redraw()
		placement_hint.emit("", true)
		return
	match tool:
		"road", "path", "plaza":
			var from := drag_start if dragging else hover
			var tiles := _rect_tiles(from, hover) if tool == "plaza" else _road_path(from, hover)
			var cost := 0
			var blocked := false
			for t: Vector2i in tiles:
				var buildable: bool
				var ok: bool
				match tool:
					"road":
						buildable = city.can_place_road(t.x, t.y) or city.can_upgrade_path(t.x, t.y)
						ok = buildable or city.map.has_road(t.x, t.y)
					"path":
						buildable = city.can_place_road(t.x, t.y)
						ok = buildable or city.map.has_road(t.x, t.y)
					_:
						buildable = city.can_place_plaza(t.x, t.y)
						ok = buildable or city.map.roads[city.map.idx(t.x, t.y)] == CityMap.PLAZA
				if buildable:
					cost += city.road_cost(t.x, t.y, tool)
				blocked = blocked or not ok
				_plan_tiles.append([t, ok])
			hint = "%s – %d Dn" % [Defs.building(tool).name, cost]
			hint_ok = cost <= city.treasury and not (blocked and cost == 0)
		"aqueduct":
			var tiles := _road_path(drag_start if dragging else hover, hover)
			var planned := {}
			for t: Vector2i in tiles:
				planned[t] = true
			var price := int(Defs.building(tool).cost)
			var cost := 0
			var count := 0
			for t: Vector2i in tiles:
				if city.aqueducts.has(t.x, t.y):
					continue
				var ok := city.aqueducts.can_place(t.x, t.y, planned)
				if ok:
					cost += price
					count += 1
				_plan.append({"type": tool, "x": t.x, "y": t.y, "ok": ok and cost <= city.treasury and _enough(tool, count), "mask": city.aqueducts.mask(t.x, t.y, planned)})
			hint = "%s – %s" % [Defs.building(tool).name, _price(tool, count)]
			hint_ok = cost > 0 and cost <= city.treasury and _enough(tool, count)
			if _plan.any(func(e): return not e.ok and city.map.has_road(e.x, e.y)):
				hint += " · nur quer über gerade Straßen"
		"demolish":
			var r := _rect(drag_start if dragging else hover, hover)
			for y in range(r.position.y, r.end.y):
				for x in range(r.position.x, r.end.x):
					var i := city.map.idx(x, y)
					if city.map.occupant[i] != 0 or city.map.roads[i] != 0 or city.map.trees[i] != 0 or city.map.aqueducts[i] != 0:
						_plan_tiles.append([Vector2i(x, y), false])
			hint = "Abreißen / Roden" if not _plan_tiles.is_empty() else ""
		"move":
			var o := _building_origin(moving.type, hover)
			var chk := city.can_move(moving, o.x, o.y)
			var rot := turn if turn >= 0 else moving.rot if moving.rot_fixed or moving.kind == "decoration" else city.auto_rot(moving.type, o.x, o.y)
			_plan.append({"type": moving.type, "x": o.x, "y": o.y, "ok": chk.ok, "side": chk.get("side", ""), "rot": rot, "key": _moved_key(rot, chk.get("side", ""))})
			hint = "%s versetzen" % moving.name()
			hint_ok = chk.ok
			if not chk.ok:
				hint += " · " + chk.reason
			elif not _access_preview(moving.type, o):
				hint += " · keine Straße in der Nähe"
			if Building.turns(moving.type) > 1:
				hint += " · E/Q dreht"
		_:
			var def := Defs.building(tool)
			var s := int(def.size)
			var multi: bool = def.kind == "house" or (def.kind == "decoration" and s == 1)
			if dragging and multi:
				var r := _rect(drag_start, hover)
				var count := 0
				var cost := 0
				var y := r.position.y
				while y == r.position.y or y + s <= r.end.y:
					var x := r.position.x
					while x == r.position.x or x + s <= r.end.x:
						var chk := city.can_place(tool, x, y)
						var ok: bool = chk.ok and city.treasury >= cost + int(def.cost) and _enough(tool, count + 1)
						if ok:
							cost += int(def.cost)
							count += 1
						_plan.append({"type": tool, "x": x, "y": y, "ok": ok, "rot": _ghost_rot(Vector2i(x, y))})
						x += s
					y += s
				hint = "%d × %s – %s" % [count, def.name, _price(tool, count)]
				hint_ok = count > 0
			else:
				var o := _building_origin(tool, hover)
				var chk := city.can_place(tool, o.x, o.y)
				_plan.append({"type": tool, "x": o.x, "y": o.y, "ok": chk.ok, "side": chk.get("side", ""), "rot": _ghost_rot(o)})
				hint = "%s – %s" % [def.name, _price(tool, 1)]
				hint_ok = chk.ok
				if not chk.ok:
					hint += " · " + chk.reason
				elif not _access_preview(tool, o):
					hint += " · keine Straße in der Nähe"
			if Building.turns(tool) > 1:
				hint += " · E/Q dreht"
	_show_ghosts()
	marker.queue_redraw()
	placement_hint.emit(hint, hint_ok)


func _enough(type: String, count: int) -> bool:
	return city.missing_materials(City.materials_for(type, count)).is_empty()


## „80 Dn, 20 Holz, 10 Stein“
func _price(type: String, count: int) -> String:
	var need := City.materials_text(City.materials_for(type, maxi(count, 1)))
	return "%d Dn" % (int(Defs.building(type).cost) * count) + (", " + need if need != "" else "")


## Ausrichtung in der Vorschau: von Hand gewählt oder wie beim Bau zur Straße hin
func _ghost_rot(o: Vector2i) -> int:
	if turn >= 0:
		return turn
	return city.auto_rot(tool, o.x, o.y)


func _access_preview(type: String, o: Vector2i) -> bool:
	var def := Defs.building(type)
	if def.kind in ["decoration", "waterworks"]:
		return true
	var s := int(def.size)
	var reach := 2 if def.kind == "house" else 1
	for y in range(o.y - reach, o.y + s + reach):
		for x in range(o.x - reach, o.x + s + reach):
			if city.map.has_road(x, y):
				return true
	return false


func _rect_tiles(a: Vector2i, b: Vector2i) -> Array:
	var out := []
	var r := _rect(a, b)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			out.append(Vector2i(x, y))
	return out


func _rect(a: Vector2i, b: Vector2i) -> Rect2i:
	var lim := Vector2i(city.map.size - 1, city.map.size - 1)
	var p := Vector2i(mini(a.x, b.x), mini(a.y, b.y)).clamp(Vector2i.ZERO, lim)
	var q := Vector2i(maxi(a.x, b.x), maxi(a.y, b.y)).clamp(Vector2i.ZERO, lim)
	return Rect2i(p, q - p + Vector2i.ONE)


## L-förmiger Straßenverlauf; folgt zuerst der längeren Achse
func _road_path(a: Vector2i, b: Vector2i) -> Array:
	if not city.map.in_bounds(a.x, a.y):
		a = b
	var out := [a]
	var d := b - a
	var p := a
	var steps := [Vector2i(signi(d.x), 0), Vector2i(0, signi(d.y))]
	var counts := [absi(d.x), absi(d.y)]
	var order := [0, 1] if absi(d.x) >= absi(d.y) else [1, 0]
	for k in order:
		for i in counts[k]:
			p += steps[k]
			if city.map.in_bounds(p.x, p.y):
				out.append(p)
	return out


func _apply() -> void:
	if tool == "":
		var b := city.building_at(hover.x, hover.y)
		select(b)
		if b:
			building_clicked.emit(b)
			Audio.play("click")
		return
	if tool == "move":
		_drop_moved()
		return
	var built := 0
	var before := city.treasury
	match tool:
		"road":
			for e in _plan_tiles:
				if e[1] and (city.place_road(e[0].x, e[0].y) or city.upgrade_path(e[0].x, e[0].y)):
					built += 1
		"path":
			for e in _plan_tiles:
				if e[1] and city.place_path(e[0].x, e[0].y):
					built += 1
		"plaza":
			for e in _plan_tiles:
				if e[1] and city.place_plaza(e[0].x, e[0].y):
					built += 1
		"aqueduct":
			for e in _plan:
				if e.ok and city.aqueducts.place(e.x, e.y):
					built += 1
		"demolish":
			for e in _plan_tiles:
				if city.demolish(e[0].x, e[0].y) >= 0:
					built += 1
		_:
			for e in _plan:
				if e.ok and city.place(e.type, e.x, e.y, false, turn):
					built += 1
	if built > 0:
		Audio.play({"demolish": "demolish", "road": "road", "path": "road", "plaza": "road", "aqueduct": "road"}.get(tool, "build"))
		_float_cost(before - city.treasury)
	_update_preview()


## Setzt das aufgenommene Gebäude ab, wenn der Platz passt; sonst bleibt es am Mauszeiger.
func _drop_moved() -> void:
	if _plan.is_empty() or not _plan[0].ok:
		return
	var b := moving
	var at := _plan[0] as Dictionary
	var rot := turn
	set_tool("")
	if city.move_building(b, at.x, at.y, rot):
		Audio.play("build")
	select(b)


## Bild des aufgenommenen Gebäudes in der geplanten Ausrichtung
func _moved_key(rot: int, side: String) -> String:
	var old := [moving.rot, moving.side]
	moving.rot = rot
	if moving.side != "" and side != "":
		moving.side = side
	var key := moving.sprite_key(Defs.view_turn)
	moving.rot = old[0]
	moving.side = old[1]
	return key


## Lässt die Baukosten vom Bauplatz aufsteigen.
func _float_cost(cost: int) -> void:
	if cost <= 0:
		return
	var l := UITheme.label("−%s Dn" % UITheme.money(cost), "", 22)
	l.theme = UITheme.get_dark_theme()
	l.add_theme_font_override("font", UITheme.bold_font)
	l.add_theme_color_override("font_color", UITheme.GOLD_LIGHT)
	l.add_theme_color_override("font_outline_color", Color(0.12, 0.05, 0.03, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.z_index = 20
	l.scale = Vector2.ONE / camera.zoom.x
	l.position = Defs.tile_to_screen(Vector2(hover) + Vector2(0.5, 0.5)) - Vector2(40, 70) / camera.zoom.x
	add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - 46.0 / camera.zoom.x, 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.45).set_delay(0.65)
	tw.tween_callback(l.queue_free)


## Startblick: Schwerpunkt der Bebauung, sonst ein Stück von der Via ins Land hinein
static func start_tile(c: City) -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for b: Building in c.buildings.values():
		if not b.kind in ["house", "service", "market"]:
			continue
		sum += Vector2(b.x, b.y) + Vector2(b.size, b.size) * 0.5
		n += 1
	if n > 0:
		return sum / n
	# neue Stadt: das Stück Via, das der Kartenmitte am nächsten liegt
	var center := Vector2(c.map.size, c.map.size) * 0.5
	var best := Vector2(c.map.entry)
	var best_d := INF
	for y in c.map.size:
		for x in c.map.size:
			if c.map.has_road(x, y):
				var d := center.distance_squared_to(Vector2(x, y))
				if d < best_d:
					best_d = d
					best = Vector2(x, y)
	# etwas ins Landesinnere rücken, damit Bauland im Blick ist
	return best + (center - best).limit_length(10.0)


# ================================================================ Darstellung
func _show_ghosts() -> void:
	var i := 0
	for e in _plan:
		var key := _ghost_key(e)
		var tex := Sprites.texture(key)
		if tex == null:
			continue
		var sp: Sprite2D
		if i < _ghost_pool.size():
			sp = _ghost_pool[i]
		else:
			sp = Sprite2D.new()
			sp.centered = false
			ghosts.add_child(sp)
			_ghost_pool.append(sp)
		sp.visible = true
		sp.texture = tex
		var top := Defs.site(Vector2(e.x, e.y), int(Defs.building(e.type).size))
		var sc := Sprites.scale_of(key)
		sp.scale = Vector2(sc, sc)
		sp.position = top - Sprites.anchor(key) * sc
		sp.modulate = Color(1, 1, 1, 0.75) if e.ok else Color(1.0, 0.45, 0.4, 0.5)
		i += 1
	for j in range(i, _ghost_pool.size()):
		_ghost_pool[j].visible = false


func _ghost_key(e: Dictionary) -> String:
	if e.has("key"):
		return e.key
	var type: String = e.type
	var rot := (int(e.get("rot", 0)) + Defs.view_turn) % 4 if Building.turns(type) > 1 else 0
	var suffix := Building.turn_suffix(rot)
	match type:
		"aqueduct":
			return ObjectLayer.aqueduct_key(e.mask, false)
		"house":
			return "house_pleb_4_0" + suffix   # zeigt, wohin sich das Haus wendet
		"villa":
			return "house_villa_1_0" + suffix
		"farm_wheat", "farm_vegetables", "farm_olives", "farm_vines":
			return type + "_4" + suffix
		_ when type in Defs.VARIED_SPRITES:
			return type + "_0"
		"fishing_wharf", "dock":
			var side: String = e.get("side", "")
			return "%s_%s" % [type, Building.SIDES[(maxi(Building.SIDES.find(side), 0) + Defs.view_turn) % 4]]
	return type + suffix


func _draw_marker() -> void:
	for e in _plan:
		_diamond(Vector2(e.x, e.y), int(Defs.building(e.type).size), OK_COLOR if e.ok else BAD_COLOR)
	for e in _plan_tiles:
		var col := BAD_COLOR if tool == "demolish" else (OK_COLOR if e[1] else BAD_COLOR)
		_diamond(Vector2(e[0]), 1, col)
	if tool == "" and city.map.in_bounds(hover.x, hover.y):
		var b := city.building_at(hover.x, hover.y)
		if b:
			_outline(Vector2(b.x, b.y), b.size, Color(1, 1, 1, 0.55), 1.5)
		else:
			_outline(Vector2(hover), 1, Color(1, 1, 1, 0.3), 1.0)
	if selected and city.buildings.has(selected.id):
		var site := city.ruin_site(selected)
		if site.is_empty():
			_outline(Vector2(selected.x, selected.y), selected.size, SEL_COLOR, 2.5)
		else:
			_outline(Vector2(int(site.x), int(site.y)), int(site.size), SEL_COLOR, 2.5)
		if selected.access.x >= 0:
			_diamond(Vector2(selected.access), 1, Color(1.0, 0.85, 0.3, 0.3))


func _corners(t: Vector2, s: int) -> PackedVector2Array:
	return PackedVector2Array([
		Defs.tile_to_screen(t), Defs.tile_to_screen(t + Vector2(s, 0)),
		Defs.tile_to_screen(t + Vector2(s, s)), Defs.tile_to_screen(t + Vector2(0, s))])


func _diamond(t: Vector2, s: int, c: Color) -> void:
	marker.draw_colored_polygon(_corners(t, s), c)


func _outline(t: Vector2, s: int, c: Color, w: float) -> void:
	var p := _corners(t, s)
	p.append(p[0])
	marker.draw_polyline(p, c, w, true)


func set_overlay(kind: String) -> void:
	overlay = kind
	refresh_overlay()
	overlay_changed.emit(kind)


func refresh_overlay() -> void:
	if overlay == "":
		terrain.set_overlay(PackedByteArray())
		objects.set_tints({}, false)
	elif overlay == "desirability":
		terrain.set_overlay(Overlays.compute(city, overlay))
		objects.set_tints({}, true)
	else:
		terrain.set_overlay(PackedByteArray())
		objects.set_tints(Overlays.tints(city, overlay), true)
