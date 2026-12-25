class_name CityView
extends Node2D
## Detailansicht der Stadt: Boden, Markierungen, Objekte, Bauvorschau, Werkzeuge und Kamera.

signal view_turned
signal overlay_changed(kind: String)
signal building_clicked(b: Building)
signal gate_clicked(tile: Vector2i)         ## Torbogen angeklickt
signal person_clicked(who: Dictionary)     ## {} = Klick ins Leere, Hinweis schließen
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

var tool := ""                  ## "", "road", "path", "plaza", "demolish", "move", "copy", "paste" oder Gebäudetyp
var blueprint: Blueprint               ## kopierter Ausschnitt für das Werkzeug "paste"
## Gestaltung neuer Gebäude: Bauform (-1 = zufällig), Dachfarbe, Putz
var look := [-1, 0, 0]
var moving: Building = null     ## Gebäude, das mit dem Werkzeug „move“ versetzt wird
var hover := Vector2i(-1, -1)
var drag_start := Vector2i(-1, -1)
var dragging := false
var selected: Building = null
var selected_gate := Vector2i(-1, -1)      ## ausgewählter Torbogen
var overlay := ""
var sky: SkyLayer
var rain: ColorRect
var _grade: ColorRect
var relight: Relight              ## Echtzeitlicht, nur in der Grafikstufe Ultra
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
	c.heights_changed.connect(func():
		Defs.relief = c.map.heights
		terrain.update_heights()
		objects.serve_light())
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
	grade.material.set_shader_parameter("waves", load("res://assets/textures/water.png"))
	grade.material.set_shader_parameter("clouds", load("res://assets/textures/noise.png"))
	grade_layer.add_child(grade)
	_grade = grade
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
	add_child(day)
	day.setup(self)
	# Neue Straßen und Häuser ändern das Einzugsgebiet
	c.tiles_changed.connect(func(_r): _reach_stale = true)
	c.building_added.connect(func(_b): _reach_stale = true)
	c.building_removed.connect(func(_b): _reach_stale = true)
	Settings.changed.connect(_on_settings)
	_on_settings()


func _on_settings() -> void:
	apply_quality()
	camera.edge_scroll = Settings.edge_scroll
	terrain.set_grid(Settings.show_grid)


## Grafikstufe, auch mitten im Spiel umschaltbar. Was wegfällt, steht in docs/DESIGN.md.
func apply_quality() -> void:
	var rich := Settings.quality > Settings.Quality.LOW
	terrain.apply_quality()
	objects.casts.apply_quality()
	(_grade.material as ShaderMaterial).shader = Settings.shader("res://src/view/grade.gdshader") if rich else load("res://src/view/grade.gdshader")
	var ultra := Settings.quality == Settings.Quality.ULTRA
	if ultra != (relight != null):
		_switch_relight(ultra)
	sky.set_clouds(rich)
	_grade.visible = rich
	objects.cover.enabled = rich


func _switch_relight(on: bool) -> void:
	if on:
		relight = Relight.new()
		add_child(relight)
		relight.setup(self)
		# was keine Form hat, fehlt auf der Formleinwand
		for n: CanvasItem in [marker, ghosts, sky, objects.casts, objects.shadows]:
			n.visibility_layer = Relight.HIDDEN_LAYER
		var mat := ShaderMaterial.new()
		mat.shader = load("res://src/view/flat_lit.gdshader")
		mat.set_shader_parameter("light_map", relight.light_texture())
		terrain.material_ref.set_shader_parameter("light_map", relight.light_texture())
		objects.cover.set_lit(mat)
	else:
		relight.queue_free()
		relight = null
		objects.cover.set_lit(null)
		objects.shadows.modulate.a = 1.0
	objects.set_relight(relight)
	if day.view:
		day.refresh()


func grade_material() -> ShaderMaterial:
	return _grade.material


## Vom Echtzeitlicht je Bild aufgerufen: Die Spiegelung im Wasser braucht den aktuellen Ausschnitt.
func follow_grade() -> void:
	if relight:
		relight.serve_grade(_grade.material)


## dark: 0 = Tag, 1 = tiefe Nacht
func set_mood(dark: float) -> void:
	(_grade.material as ShaderMaterial).set_shader_parameter("glare", 1.0 + 0.7 * dark)
	(_grade.material as ShaderMaterial).set_shader_parameter("punch", 1.0 - dark)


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
	objects.serve_light()
	camera.look_at_point(Defs.tile_to_screen(center))
	hover = Vector2i(-1, -1)
	_update_hover()
	marker.queue_redraw()
	view_turned.emit()


func can_rotate_building() -> bool:
	if tool == "paste":
		return true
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
			city.history.begin("Drehen")
			city.rotate_building(selected, step)
			city.history.commit()
			objects.set_highlight(selected.id)
			Audio.play("click", -6.0)
		return
	if tool == "paste":
		for i in posmod(step, 4):
			blueprint = blueprint.turned()
		Audio.play("click", -6.0)
		_update_preview()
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


## Wechselt Bauform (0), Dachfarbe (1) oder Putz (2): beim Bauen für das nächste Haus, sonst beim ausgewählten.
func cycle_look(part: int, step := 1) -> bool:
	var b: Building = selected if tool == "" else null
	if b == null and not can_style(tool):
		return false
	var n := look_count(b.type if b else tool, part, b)
	if n <= 1:
		return false
	if b:
		var l := b.look()
		l[part] = posmod(int(l[part]) % n + step, n)
		set_building_look(b, l)
	else:
		look[part] = posmod(int(look[part]) + step + int(part == 0), n + int(part == 0)) - int(part == 0)
		_update_preview()
	Audio.play("click", -6.0)
	return true


func set_building_look(b: Building, l: Array) -> void:
	city.history.begin("Gestaltung")
	city.set_look(b, l)
	city.history.commit()


static func can_style(type: String) -> bool:
	return type in ["house", "villa"] or type in Defs.VARIED_SPRITES


static func look_count(type: String, part: int, b: Building = null) -> int:
	if type in Defs.VARIED_SPRITES:
		return 2 if part == 0 else 1
	if type not in ["house", "villa"]:
		return 1
	if part == 0:
		return Defs.house_skins("pleb" if type == "house" else "villa", b.level if b else 4)
	return Defs.ROOF_COLORS.size() if part == 1 else Defs.PLASTER_COLORS.size()


func _look_text() -> String:
	if not can_style(tool):
		return ""
	var out := " · V: " + ("Bauform zufällig" if look[0] < 0 else "Bauform %d" % (look[0] + 1))
	if tool in ["house", "villa"]:
		out += " · B: Dach %s · N: Putz %s" % [Defs.ROOF_COLORS[look[1]][0], Defs.PLASTER_COLORS[look[2]][0]]
	return out


func undo() -> void:
	var what := city.history.undo()
	if what != "":
		_after_undo("Rückgängig: " + what)


func redo() -> void:
	var what := city.history.redo()
	if what != "":
		_after_undo("Wiederhergestellt: " + what)


func _after_undo(text: String) -> void:
	if selected and not city.buildings.has(selected.id):
		select(null)
	if moving and not city.buildings.has(moving.id):
		set_tool("")
	_update_preview()
	Audio.play("click", -6.0)
	city.message.emit(text, "info", Vector2i(-1, -1))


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
	selected_gate = Vector2i(-1, -1)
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
		if Decor.is_prop(tool):
			_update_preview()      # folgt dem Zeiger stufenlos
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
	elif event is InputEventKey and event.keycode == KEY_SHIFT and dragging:
		_update_preview()          # Umschalt biegt die Strecke, auch ohne dass sich die Maus bewegt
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
	elif selected or selected_gate.x >= 0:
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
	match _tool_group():
		"line":
			_plan_line()
			hint = "%s – %s" % [Defs.building(tool).name, _price(tool, _planned_count())]
			hint_ok = _planned_count() > 0
			if _plan_tiles.any(func(e): return not e[1] and city.map.has_road(e[0].x, e[0].y)):
				hint += " · nur quer über gerade Straßen"
			elif tool == Decor.ARCH:
				hint += " · Klick auf den fertigen Bogen legt fest, wer durch darf" if hint_ok else " · muss auf einer geraden Straße stehen"
		"paving":
			var cost := 0
			for t: Vector2i in _rect_tiles(drag_start if dragging else hover, hover):
				var ok := city.decor.can_pave(tool, t.x, t.y)
				if ok:
					cost += int(Defs.building(tool).cost)
				_plan_tiles.append([t, ok and city.can_pay(cost) and _enough(tool, _planned_count() + 1)])
			hint = "%s – %s" % [Defs.building(tool).name, _price(tool, _planned_count())]
			hint_ok = _planned_count() > 0
			if tool == "stairs" and not hint_ok:
				hint += " · nur am Hang"
		"terrace":
			var r := _rect(drag_start if dragging else hover, hover)
			var level := city.decor.level_at(drag_start.x, drag_start.y) if dragging else city.decor.level_at(hover.x, hover.y)
			var cost := city.decor.level_cost(r, level)
			hint_ok = city.decor.can_level(r, level) and city.can_pay(cost)
			for t: Vector2i in _rect_tiles(r.position, r.end - Vector2i.ONE):
				_plan_tiles.append([t, hint_ok])
			hint = "Terrasse ebnen – %d Dn" % cost if cost > 0 else "Terrasse ebnen · vom ebenen Feld in den Hang ziehen"
			if not hint_ok:
				hint += " · hier zu steil oder bebaut"
		"prop":
			var at := _prop_spot()
			var ok := city.decor.can_put(tool, at)
			_plan.append({"type": tool, "x": hover.x, "y": hover.y, "at": at, "ok": ok and city.can_pay(int(Defs.building(tool).cost)) and _enough(tool, 1), "key": DecorView.prop_key(tool, maxi(turn, 0))})
			hint = "%s – %s · E/Q dreht · Umschalt: am Raster" % [Defs.building(tool).name, _price(tool, 1)]
			hint_ok = _plan[0].ok
		"avenue":
			var tiles := _road_path(drag_start if dragging else hover, hover)
			var cost := city.decor.avenue_cost(tool, tiles)
			hint_ok = cost > 0 and city.can_pay(cost)
			for t: Vector2i in tiles:
				_plan_tiles.append([t, city.map.has_road(t.x, t.y) or city.can_place_road(t.x, t.y)])
			for e in city.decor.avenue_plan(tool, tiles):
				_plan.append({"type": e.k, "x": floori(e.at.x), "y": floori(e.at.y), "at": e.at, "ok": hint_ok, "key": DecorView.prop_key(e.k, e.r)})
			hint = "%s – %d Dn" % [Defs.building(tool).name, cost]
			hint += " · als Strecke ziehen, auch auf vorhandenen Straßen · Umschalt: geschwungen" if dragging or cost > 0 else " · entlang einer Straße ziehen"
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
			if tool != "plaza" and dragging:
				hint += " · Umschalt: geschwungen"
			hint_ok = city.can_pay(cost) and not (blocked and cost == 0)
		"aqueduct":
			var tiles := _road_path(drag_start if dragging else hover, hover)
			var planned_all := {}
			for t: Vector2i in tiles:
				planned_all[t] = true
			var planned := {}
			for t: Vector2i in tiles:
				if city.aqueducts.has(t.x, t.y) or city.aqueducts.can_place(t.x, t.y, planned_all):
					planned[t] = true
			var wet := city.aqueducts.preview(planned)
			var price := int(Defs.building(tool).cost)
			var cost := 0
			var count := 0
			for t: Vector2i in tiles:
				if city.aqueducts.has(t.x, t.y):
					continue
				var ok := planned.has(t)
				if ok:
					cost += price
					count += 1
				_plan.append({"type": tool, "x": t.x, "y": t.y, "ok": ok and city.can_pay(cost) and _enough(tool, count), "mask": city.aqueducts.mask(t.x, t.y, planned_all), "wet": wet.has(t)})
			hint = "%s – %s" % [Defs.building(tool).name, _price(tool, count)]
			hint_ok = cost > 0 and city.can_pay(cost) and _enough(tool, count)
			if _plan.any(func(e): return not e.ok and city.map.has_road(e.x, e.y)):
				hint += " · nur quer über gerade Straßen"
			elif tiles.any(func(t): return city.aqueducts.is_uphill(t, wet)):
				hint += " · hier geht es bergauf, Wasser fließt nur bergab"
		"copy":
			var r := _rect(drag_start if dragging else hover, hover)
			for t: Vector2i in _rect_tiles(r.position, r.end - Vector2i.ONE):
				_plan_tiles.append([t, true])
			hint = "Bereich kopieren: Rechteck aufziehen"
		"paste":
			var o := hover - blueprint.size / 2
			var payable := city.can_pay(blueprint.cost()) and city.missing_materials(blueprint.materials()).is_empty()
			var fits := 0
			for e: Array in blueprint.check(city, o):
				var ok: bool = e[2] and payable
				fits += int(ok)
				match e[0]:
					"building":
						_plan.append({"type": e[3].t, "x": e[1].x, "y": e[1].y, "ok": ok, "rot": e[3].rot, "look": e[3].look})
					"prop":
						_plan.append({"type": e[3].k, "x": e[1].x, "y": e[1].y, "at": Vector2(o) + e[3].at, "ok": ok, "key": DecorView.prop_key(e[3].k, e[3].r)})
					_:
						_plan_tiles.append([e[1], ok])
			hint = "Einfügen – %s Dn" % blueprint.cost()
			var need := blueprint.materials()
			if not need.is_empty():
				hint += ", " + City.materials_text(need)
			hint += " · E/Q dreht" if payable else " · dafür reicht die Kasse oder das Material nicht"
			hint_ok = fits > 0
		"demolish":
			var r := _rect(drag_start if dragging else hover, hover)
			for y in range(r.position.y, r.end.y):
				for x in range(r.position.x, r.end.x):
					var i := city.map.idx(x, y)
					if city.map.occupant[i] != 0 or city.map.roads[i] != 0 or city.map.trees[i] != 0 or city.map.aqueducts[i] != 0 or city.map.barriers[i] != 0 or city.map.pools[i] != 0 or not city.decor.props_in(Rect2i(x, y, 1, 1)).is_empty():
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
						var ok: bool = chk.ok and city.can_pay(cost + int(def.cost)) and _enough(tool, count + 1)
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
			hint += _look_text()
	_show_ghosts()
	marker.queue_redraw()
	placement_hint.emit(hint, hint_ok)


## Werkzeuge mit gleichem Ablauf; alles andere trägt seinen eigenen Namen
func _tool_group() -> String:
	if Decor.is_line(tool):
		return "line"
	if tool != "plaza" and Decor.is_paving(tool):
		return "paving"
	if Decor.is_avenue(tool):
		return "avenue"
	return "prop" if Decor.is_prop(tool) else tool


func _planned_count() -> int:
	return _plan_tiles.filter(func(e): return e[1]).size()


## Mauern folgen einer Strecke, Becken füllen das ganze Rechteck.
func _plan_line() -> void:
	var from := drag_start if dragging else hover
	var tiles := _rect_tiles(from, hover) if tool == Decor.BASIN else _road_path(from, hover)
	var planned := {}
	for t: Vector2i in tiles:
		planned[t] = true
	var count := 0
	for t: Vector2i in tiles:
		if tool != Decor.BASIN and city.decor.barrier_at(t.x, t.y) == tool:
			continue
		var ok := city.decor.can_place(tool, t.x, t.y, planned)
		if ok:
			count += 1
			ok = city.can_pay(int(Defs.building(tool).cost) * count) and _enough(tool, count)
		_plan_tiles.append([t, ok])
		if tool != Decor.BASIN:
			var gated := ok and city.map.has_road(t.x, t.y) and not (tool == "colonnade" and city.map.roads[city.map.idx(t.x, t.y)] == CityMap.PLAZA)
			var m := city.decor.mask(tool, t.x, t.y, planned)
			var gate := city.decor.across_road(t.x, t.y) if tool == Decor.ARCH else (10 if m & 10 else 5) if gated else 0
			_plan.append({"type": tool, "x": t.x, "y": t.y, "ok": ok, "key": DecorView.barrier_key(tool, m, gate)})


## Torbogen auf dem Feld oder auf dem davor, dessen Bogen dieses Feld verdeckt; sonst (-1, -1)
func gate_at(t: Vector2i) -> Vector2i:
	var front := Vector2i(Defs.from_view(Defs.to_view(Vector2(t) + Vector2(0.5, 0.5)) + Vector2.ONE).floor())
	for q: Vector2i in [t, front]:
		if city.decor.is_arch(q.x, q.y):
			return q
	return Vector2i(-1, -1)


## Standort in Feldkoordinaten: genau unter dem Mauszeiger, mit Umschalt auf halbe Felder gerundet
func _prop_spot() -> Vector2:
	var p := Defs.screen_to_tile(get_global_mouse_position())
	return (p * 2.0).round() / 2.0 if Input.is_key_pressed(KEY_SHIFT) else p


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
	if Input.is_key_pressed(KEY_SHIFT) and _tool_group() in ["road", "path", "avenue"]:
		return winding(a, b).filter(func(t: Vector2i) -> bool: return city.map.in_bounds(t.x, t.y))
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


## Weg, der in einem flachen S-Bogen zum Ziel schwingt, Feld an Feld. Das Bodenbild zeichnet die Stufen als Kurve.
static func winding(a: Vector2i, b: Vector2i) -> Array:
	var out := [a]
	var run := Vector2(b - a)
	var bow := Vector2(-run.y, run.x) * 0.10
	var steps := maxi(int(run.length() * 4.0), 1)
	for i in range(1, steps + 1):
		var s := float(i) / steps
		var q := Vector2i((Vector2(a) + run * s + bow * sin(TAU * s)).round())
		while out[-1] != q:      # nur über Kanten weiter, nie über Eck
			var d: Vector2i = q - out[-1]
			var step := Vector2i(signi(d.x), 0) if absi(d.x) > absi(d.y) or absi(d.x) == absi(d.y) and out.size() % 2 == 0 else Vector2i(0, signi(d.y))
			var t: Vector2i = out[-1] + step
			var known := out.find(t)
			if known >= 0:
				out.resize(known + 1)
			else:
				out.append(t)
	return out


func _apply() -> void:
	if tool == "":
		# Durch Torbögen geht ständig jemand; dort zählt der Klick dem Bogen
		var who := {} if city.decor.is_arch(hover.x, hover.y) else objects.person_at(get_global_mouse_position())
		person_clicked.emit(who)
		if not who.is_empty():
			Audio.play("click", -8.0)
			return
		var b := city.building_at(hover.x, hover.y)
		select(b)
		if b:
			building_clicked.emit(b)
			Audio.play("click")
			return
		var gate := gate_at(hover)
		if gate.x >= 0:
			selected_gate = gate
			marker.queue_redraw()
			gate_clicked.emit(gate)
			Audio.play("click")
		return
	if tool == "move":
		city.history.begin("Versetzen")
		_drop_moved()
		city.history.commit()
		return
	if tool == "copy":
		var bp := Blueprint.take(city, _rect(drag_start, hover))
		if bp.is_empty():
			placement_hint.emit("Hier gibt es nichts zu kopieren", false)
			return
		blueprint = bp
		set_tool("paste")
		Audio.play("click")
		return
	if not city.map.in_bounds(hover.x, hover.y):
		return      # außerhalb der Karte losgelassen: Dort zeigt auch keine Vorschau, was entstünde
	var built := 0
	city.history.begin({"demolish": "Abreißen", "paste": "Einfügen"}.get(tool, Defs.building(tool).get("name", "Bauen")))
	var before := city.treasury
	match _tool_group():
		"line":
			for e in _plan_tiles:
				if e[1] and city.decor.place(tool, e[0].x, e[0].y):
					built += 1
		"paving":
			for e in _plan_tiles:
				if e[1] and city.decor.pave(tool, e[0].x, e[0].y):
					built += 1
		"terrace":
			var r := _rect(drag_start, hover)
			if city.decor.make_level(r, city.decor.level_at(drag_start.x, drag_start.y)):
				built = 1
		"prop":
			for e in _plan:
				if e.ok and city.decor.put(tool, e.at, maxi(turn, 0)):
					built += 1
		"avenue":
			built = city.decor.make_avenue(tool, _plan_tiles.map(func(e: Array) -> Vector2i: return e[0]))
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
		"paste":
			if city.can_pay(blueprint.cost()) and city.missing_materials(blueprint.materials()).is_empty():
				built = blueprint.build(city, hover - blueprint.size / 2)
		"demolish":
			for e in _plan_tiles:
				if city.demolish(e[0].x, e[0].y) >= 0:
					built += 1
		_:
			for e in _plan:
				var b: Building = city.place(e.type, e.x, e.y, false, turn) if e.ok else null
				if b:
					built += 1
					if can_style(tool) and look != [-1, 0, 0]:
						city.set_look(b, [b.variant if look[0] < 0 else look[0], look[1], look[2]])
	city.history.commit()
	if built > 0:
		Audio.play({"demolish": "demolish", "road": "road", "path": "road", "plaza": "road", "aqueduct": "road", "paving": "road", "avenue": "road"}.get(_tool_group(), "build"))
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
		var tex := Sprites.lit(key)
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
		var tilt := 0.0
		if e.has("mask"):      # Aquädukt folgt dem Hang
			var slopes := ObjectLayer.aqueduct_slopes(Vector2i(e.x, e.y), e.mask)
			tilt = (slopes.x + slopes.y) * 0.5
		var turned := Transform2D(Vector2(sc, tilt * sc), Vector2(0.0, sc), Vector2.ZERO)
		sp.transform = turned.translated((Defs.tile_to_screen(e.at) if e.has("at") else top) - turned * Sprites.anchor(key))
		var l: Array = e.look if e.has("look") else look if can_style(e.type) else [0, 0, 0]
		sp.material = objects.paint_material(key, l[1], l[2])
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
			return ObjectLayer.aqueduct_key(e.mask, e.wet)
		"house":
			return "house_pleb_4_%d%s" % [_ghost_form(e, 9), suffix]   # zeigt, wohin sich das Haus wendet
		"villa":
			return "house_villa_1_%d%s" % [_ghost_form(e, 4), suffix]
		"farm_wheat", "farm_vegetables", "farm_olives", "farm_vines":
			return type + "_4" + suffix
		_ when type in Defs.VARIED_SPRITES:
			return "%s_%d" % [type, _ghost_form(e, 2)]
		_ when Defs.building(type).get("requires", "") == "shore":
			var side: String = e.get("side", "")
			return "%s_%s" % [type, Building.SIDES[(maxi(Building.SIDES.find(side), 0) + Defs.view_turn) % 4]]
	return type + suffix


func _ghost_form(e: Dictionary, n: int) -> int:
	return maxi(int(e.look[0] if e.has("look") else look[0]), 0) % n


func _draw_marker() -> void:
	for e in _plan:
		if e.has("at") or Decor.is_line(e.type):
			continue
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
	if selected_gate.x >= 0:
		_outline(Vector2(selected_gate), 1, SEL_COLOR, 2.5)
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
