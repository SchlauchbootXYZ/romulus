class_name PhotoMode
extends Control
## Fotomodus: blendet die Oberfläche aus. Eine schmale Leiste stellt Tageszeit und Wetter ein und speichert Bilder.

const WEATHER := [["Klar", Vector3(0.0, 0.0, 0.0)], ["Nebel", Vector3(0.0, 0.2, 0.9)], ["Nach dem Regen", Vector3(0.0, 1.0, 0.15)], ["Regen", Vector3(1.0, 1.0, 0.2)]]
const KEYS := ["cam_left", "cam_right", "cam_up", "cam_down", "view_left", "view_right", "rotate_left", "rotate_right", "toggle_pause", "speed_up", "speed_down"]

var hud: Hud
var _bar: PanelContainer
var _hour: HSlider
var _halt: CheckBox
var _clock: Label
var _note: Label
var _hour_before := 0.0
var _speed_before := 1
var _saving := false


func setup(h: Hud) -> void:
	hud = h
	theme = UITheme.get_dark_theme()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar = PanelContainer.new()
	_bar.theme_type_variation = "Bar"
	add_child(_bar)
	var row := UITheme.hbox(14)
	_bar.add_child(row)
	row.add_child(UITheme.symbol("camera", 30, UITheme.GOLD_LIGHT))
	_clock = UITheme.label("", "Value", 18)
	_clock.custom_minimum_size.x = 84
	row.add_child(_clock)
	_hour = HSlider.new()
	_hour.min_value = 0.0
	_hour.max_value = 24.0
	_hour.step = 0.05
	_hour.focus_mode = Control.FOCUS_NONE
	_hour.custom_minimum_size = Vector2(340, 24)
	_hour.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hour.tooltip_text = "Tageszeit"
	_hour.value_changed.connect(_set_hour)
	for part: Array in [["slider", Color(0.16, 0.05, 0.04)], ["grabber_area", UITheme.GOLD], ["grabber_area_highlight", UITheme.GOLD.lightened(0.2)]]:
		var bar := StyleBoxFlat.new()    # auf dem roten Balken braucht der Regler eine eigene Füllfarbe
		bar.bg_color = part[1]
		bar.set_corner_radius_all(4)
		bar.content_margin_top = 4.0
		bar.content_margin_bottom = 4.0
		_hour.add_theme_stylebox_override(part[0], bar)
	row.add_child(_hour)
	var sky := OptionButton.new()
	sky.focus_mode = Control.FOCUS_NONE
	for w: Array in WEATHER:
		sky.add_item(w[0])
	sky.item_selected.connect(func(i: int): hud.view.day.held_weather = WEATHER[i][1])
	row.add_child(sky)
	_halt = CheckBox.new()
	_halt.text = "Stadt anhalten"
	_halt.focus_mode = Control.FOCUS_NONE
	_halt.toggled.connect(func(on: bool): Game.set_speed(0 if on else maxi(_speed_before, 1)))
	row.add_child(_halt)
	row.add_child(UITheme.button("Bild speichern", save_picture))
	row.add_child(UITheme.button("Beenden (Esc)", close))
	_note = UITheme.label("", "Value")
	_note.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_note.add_theme_constant_override("outline_size", 5)
	add_child(_note)
	get_viewport().size_changed.connect(func() -> void:
		if visible:
			_arrange())


func open() -> void:
	if visible:
		return
	hud.view.cancel()
	hud.view.set_tool("")
	hud.view.select(null)
	hud.info.dismiss()
	hud.root.visible = false
	hud.view.camera.locked = false
	visible = true
	var day := hud.view.day
	_hour_before = day.hour
	_speed_before = Game.speed_index
	_halt.set_pressed_no_signal(_speed_before == 0)
	day.held = true
	_note.text = ""
	_hour.set_value_no_signal(day.hour)
	_set_hour(day.hour)
	_arrange.call_deferred()


func close() -> void:
	if not visible:
		return
	visible = false
	hud.root.visible = true
	hud.view.day.held = false
	hud.view.day.hour = _hour_before
	Game.set_speed(_speed_before)


func _set_hour(h: float) -> void:
	hud.view.day.hour = minf(h, 23.99)
	_clock.text = "%02d:%02d Uhr" % [int(h) % 24, int(fmod(h, 1.0) * 60.0)]


func _arrange() -> void:
	var sc := Settings.effective_ui_scale()
	scale = Vector2(sc, sc)
	size = get_viewport_rect().size / sc
	_bar.reset_size()
	_bar.position = Vector2((size.x - _bar.size.x) * 0.5, size.y - _bar.size.y - 14.0)
	_note.position = Vector2(_bar.position.x + 8.0, _bar.position.y - 34.0)


## Speichert das Bild ohne jede Bedienleiste im Bilderordner des Benutzers.
func save_picture() -> void:
	if _saving:
		return
	_saving = true
	modulate.a = 0.0
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	modulate.a = 1.0
	_saving = false
	var dir := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	dir = (dir if dir != "" else ProjectSettings.globalize_path("user://")).path_join("Romulus")
	DirAccess.make_dir_recursive_absolute(dir)
	var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "-")
	var file := dir.path_join("%s %s.png" % [hud.city.name.validate_filename(), stamp])
	_note.text = "Gespeichert: " + file if img.save_png(file) == OK else "Das Bild ließ sich nicht speichern."
	Audio.play("click")


## Solange der Fotomodus läuft, bleiben nur Kamera, Drehen und Tempo bedienbar; Klicks bauen oder wählen nichts aus.
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("cancel") or event.is_action_pressed("photo_mode"):
		close()
	elif event is InputEventMouseButton:
		hud.view.camera.handle_input(event)
	elif not event is InputEventKey or KEYS.any(func(k: String) -> bool: return event.is_action(k)):
		return
	get_viewport().set_input_as_handled()
