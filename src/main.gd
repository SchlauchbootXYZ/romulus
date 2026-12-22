extends Node
## Wurzelknoten: wechselt zwischen Hauptmenü und Spiel und erledigt automatisierte Screenshots.

var current: Node
var _frames := 0
var _shot_path := ""
var _shot_frames := 90
var _loading: LoadingScreen


func _ready() -> void:
	Game.main = self
	_shot_path = Game.arg("screenshot")
	_shot_frames = int(Game.arg("frames", "90"))
	_loading = LoadingScreen.new()
	add_child(_loading)
	var scene := Game.arg("scene", "menu")
	if scene == "menu" or scene == "maps":
		show_menu()
		if scene == "maps":
			current._maps_page()
		elif Game.args.has("page"):
			current.call("_%s_page" % Game.arg("page"))
	else:
		_start_scripted()


func _replace(n: Node) -> void:
	if current:
		current.queue_free()
	current = n
	add_child(n)


## Blendet auf den Ladebildschirm, wechselt mit work den Bildschirm und blendet wieder auf.
func change_screen(title: String, work: Callable) -> void:
	_loading.run(title, work)


func show_menu() -> void:
	Game.city = null
	_replace(MainMenu.new())


func start_city(c: City) -> void:
	var gs := GameScreen.new()
	_replace(gs)
	gs.setup(c)


## Für Screenshots und Tests: Stadt per Kommandozeile aufbauen
func _start_scripted() -> void:
	var map_id := Game.arg("map", "tiber")
	if not Defs.maps.has(map_id):
		push_warning("Unbekannte Karte „%s“, verwende tiber" % map_id)
		map_id = "tiber"
	var c := City.create(map_id)
	if Game.args.has("demo"):
		DemoBuilder.build(c, int(Game.arg("demo", "3")), Game.args.has("rich"))
		for i in int(Game.arg("months", "6")) * Defs.TICKS_PER_MONTH:
			c.step()
		if Game.args.has("open_routes"):
			c.treasury += 20000
			for p in c.trade.routes.keys().slice(0, 4):
				c.trade.open_route(p)
	if Game.args.has("fire"):
		var n := 0
		for b: Building in c.buildings.values():
			if b.kind in ["house", "workshop"] and b.level != 0:
				c.start_fire(b)
				n += 1
				if n >= int(Game.arg("fire")):
					break
	start_city(c)
	var gs: GameScreen = current
	if Game.args.has("clean"):
		gs.hud.root.hide()
	if Game.args.has("collapse"):
		c.remove_building(_find_building(c, Game.arg("collapse")), true)
	if Game.args.has("camera"):
		var p := Game.arg("camera").split(",")
		gs.view.camera.center_on_tile(Vector2(float(p[0]), float(p[1])))
	if Game.args.has("zoom"):
		var z := float(Game.arg("zoom"))
		gs.view.camera.zoom = Vector2(z, z)
		gs.view.camera.target_zoom = z
	if Game.args.has("turn"):
		gs.view.turn_view(int(Game.arg("turn")))
	if Game.args.has("overlay"):
		gs.view.set_overlay(Game.arg("overlay"))
	for key in ["select", "focus"]:
		if not Game.args.has(key):
			continue
		var b := _find_building(c, Game.arg(key))
		if b == null:
			continue
		if key == "select":
			gs.view.select(b)
			gs.hud.info.show_building(b)
		if not Game.args.has("camera"):
			gs.view.camera.center_on_tile(Vector2(b.x, b.y) + Vector2(b.size, b.size) * 0.5)
	if Game.args.has("advisor"):
		gs.hud.advisors.open(Game.arg("advisor"))
	if Game.args.has("world"):
		gs.hud.world.open()
		if Game.args.has("world_zoom"):
			gs.hud.world._set_view.call_deferred(float(Game.arg("world_zoom")), Vector2(0.52, 0.42))
	if Game.args.has("rankup"):
		gs.hud.rank_window.open(int(Game.arg("rankup")))
	if Game.args.has("menu"):
		gs.hud.menu.open()
		match Game.arg("menu"):
			"settings":
				gs.hud.menu._settings_page()
			"save":
				gs.hud.menu._save_page()
	if Game.args.has("move"):
		for b: Building in gs.city.buildings.values():
			if b.type == Game.arg("move"):
				gs.view.start_move(b)
				break
	if Game.args.has("category"):
		gs.hud._select_category(Game.arg("category"))
	if Game.args.has("tool"):
		gs.view.set_tool(Game.arg("tool"))
	Game.speed_index = int(Game.arg("speed", "1"))
	if Game.args.has("mouse"):
		var m := Game.arg("mouse").split(",")
		await get_tree().process_frame
		Input.warp_mouse(Vector2(float(m[0]), float(m[1])))
		if Game.args.has("quick"):
			await get_tree().process_frame
			gs.hud.quick.open()
		if Game.args.has("drag"):
			var d := Game.arg("drag").split(",")
			var press := InputEventMouseButton.new()
			press.button_index = MOUSE_BUTTON_LEFT
			press.pressed = true
			press.position = Vector2(float(m[0]), float(m[1]))
			Input.parse_input_event(press)
			await get_tree().process_frame
			Input.warp_mouse(Vector2(float(d[0]), float(d[1])))
			var mv := InputEventMouseMotion.new()
			mv.position = Vector2(float(d[0]), float(d[1]))
			Input.parse_input_event(mv)


## Gebäude nach Typ (höchste Stufe) oder nach Koordinate „x,y“
func _find_building(c: City, sel: String) -> Building:
	if "," in sel:
		var p := sel.split(",")
		return c.building_at(int(p[0]), int(p[1]))
	var best: Building = null
	for bb: Building in c.buildings.values():
		if bb.type == sel and (best == null or bb.level > best.level):
			best = bb
	return best


func _process(_delta: float) -> void:
	if _shot_path.is_empty():
		return
	_frames += 1
	if _frames == _shot_frames:
		var img := get_viewport().get_texture().get_image()
		img.save_png(_shot_path)
		print("Screenshot gespeichert: ", _shot_path)
		get_tree().quit()
