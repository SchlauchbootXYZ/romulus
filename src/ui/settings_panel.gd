class_name SettingsPanel
extends VBoxContainer
## Einstellungen (im Hauptmenü und im Spiel).


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	add_child(UITheme.label("Einstellungen", "Title"))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 24)
	g.add_theme_constant_override("v_separation", 10)
	add_child(g)
	_slider(g, "Gesamtlautstärke", Settings.master_volume, 0.0, 1.0, 0.05, func(v): Settings.master_volume = v)
	_slider(g, "Musik", Settings.music_volume, 0.0, 1.0, 0.05, func(v): Settings.music_volume = v)
	_slider(g, "Effekte", Settings.sfx_volume, 0.0, 1.0, 0.05, func(v): Settings.sfx_volume = v)
	_slider(g, "Umgebungsgeräusche", Settings.ambience_volume, 0.0, 1.0, 0.05, func(v): Settings.ambience_volume = v)
	_slider(g, "Größe der Oberfläche", Settings.ui_scale, 0.75, 1.75, 0.05, func(v): Settings.ui_scale = v, true)
	_choice(g, "Grafik", ["Niedrig", "Mittel", "Hoch", "Ultra"], Settings.quality, func(i): Settings.quality = i)
	_check(g, "Bildrate anzeigen", Settings.show_fps, func(on): Settings.show_fps = on)
	_check(g, "Vollbild", Settings.fullscreen, func(on): Settings.fullscreen = on)
	_check(g, "Am Bildschirmrand scrollen", Settings.edge_scroll, func(on): Settings.edge_scroll = on)
	_check(g, "Raster anzeigen (G)", Settings.show_grid, func(on): Settings.show_grid = on)
	_check(g, "Tag und Nacht", Settings.day_night, func(on): Settings.day_night = on)
	_check(g, "Regen und Nebel", Settings.weather, func(on): Settings.weather = on)
	_check(g, "Jährlich automatisch speichern", Settings.autosave, func(on): Settings.autosave = on)
	var keys := UITheme.label("Steuerung: WASD/Pfeile oder rechte Maustaste ziehen – Kamera · Mausrad – Zoom · Leertaste – Pause · +/− – Tempo · R – Straße · F – Feldweg · E/Q – Gebäude oder Ansicht drehen · Bild auf/ab – Ansicht drehen · Entf – Abriss · Tab – Overlay · M – Weltkarte · F5/F9 – Schnellspeichern/-laden · Esc – Abbrechen/Menü", "Small")
	keys.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	keys.custom_minimum_size.x = 520
	add_child(keys)


func _slider(g: GridContainer, caption: String, value: float, lo: float, hi: float, step: float, cb: Callable, percent := false) -> void:
	g.add_child(UITheme.label(caption))
	var h := UITheme.hbox(10)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size.x = 240
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	var l := UITheme.label("%d %%" % roundi(value * 100), "Small")
	l.custom_minimum_size.x = 50
	s.value_changed.connect(func(v):
		l.text = "%d %%" % roundi(v * 100)
		cb.call(v)
		Audio.apply_volumes())
	# Übernehmen erst beim Loslassen, damit die Oberfläche beim Ziehen nicht springt
	s.drag_ended.connect(func(_c):
		Settings.apply()
		Settings.save_settings())
	h.add_child(s)
	h.add_child(l)
	g.add_child(h)


func _check(g: GridContainer, caption: String, value: bool, cb: Callable) -> void:
	g.add_child(UITheme.label(caption))
	var c := CheckBox.new()
	c.button_pressed = value
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(func(on):
		cb.call(on)
		Settings.apply()
		Settings.save_settings())
	g.add_child(c)


func _choice(g: GridContainer, caption: String, names: Array, value: int, cb: Callable) -> void:
	g.add_child(UITheme.label(caption))
	var h := UITheme.hbox(6)
	var group := ButtonGroup.new()
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == value
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.x = 84
		b.pressed.connect(func():
			cb.call(i)
			Settings.apply()
			Settings.save_settings())
		h.add_child(b)
	g.add_child(h)
