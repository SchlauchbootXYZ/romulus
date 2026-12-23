class_name GameScreen
extends Node
## Spielbildschirm: Stadtansicht, Oberfläche und die Zeitschleife der Simulation.

var city: City
var view: CityView
var hud: Hud
var _acc := 0.0
var _overlay_timer := 0.0


func setup(c: City) -> void:
	city = c
	Game.city = c
	view = CityView.new()
	add_child(view)
	view.setup(c)
	view.camera.edge_scroll = Settings.edge_scroll
	if Game.args.is_empty():
		# aus der Höhe heranschweben, sobald der Ladebildschirm weicht
		view.camera.fly_in()
	hud = Hud.new()
	add_child(hud)
	hud.setup(self)
	Audio.start_music()
	var sound := Soundscape.new()
	sound.is_busy = hud.is_modal_open
	view.add_child(sound)
	sound.setup(view)
	c.month_passed.connect(func():
		if Settings.autosave and c.month_index() % 12 == 0:
			Game.take_snapshot()
			Game.save_in_background("Autosave"))


func _process(delta: float) -> void:
	if city == null:
		return
	var speed: int = Game.SPEEDS[Game.speed_index]
	if speed > 0 and not hud.is_modal_open():
		_acc += delta * Defs.TICKS_PER_SECOND * speed
		var steps := 0
		while _acc >= 1.0 and steps < 60:
			city.step()
			_acc -= 1.0
			steps += 1
		if steps >= 60:
			_acc = 0.0
	view.objects.tick_frac = clampf(_acc, 0.0, 1.0) if speed > 0 else 0.0
	_overlay_timer -= delta
	if view.overlay != "" and _overlay_timer <= 0.0:
		_overlay_timer = 0.5
		view.refresh_overlay()
