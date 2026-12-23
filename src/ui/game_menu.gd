class_name GameMenu
extends Control
## Spielmenü (Esc): Fortsetzen, Speichern, Laden, Einstellungen, Hauptmenü, Beenden.

var hud: Hud
var _panel: PanelContainer
var _content: VBoxContainer


func setup(h: Hud) -> void:
	hud = h
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_panel = PanelContainer.new()
	center.add_child(_panel)
	_content = UITheme.vbox(10)
	_panel.add_child(_content)


func open() -> void:
	Game.take_snapshot()
	visible = true
	_main_page()
	UITheme.appear(_panel)


func _clear() -> void:
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()


func _main_page() -> void:
	_clear()
	var wreath := UITheme.symbol("mood", 64, UITheme.ACCENT)
	_content.add_child(wreath)
	var t := UITheme.label("Romulus", "Title", 38)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(t)
	var sub := UITheme.label("%s · %s" % [hud.city.name, hud.city.date_text()], "Small")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(sub)
	_content.add_child(UITheme.meander(true, 20))
	for e in [["Weiterspielen", hide], ["Kreativmodus ausschalten" if hud.city.creative else "Kreativmodus einschalten", _toggle_creative], ["Spiel speichern", _save_page], ["Spiel laden", _load_page],
			["Einstellungen", _settings_page], ["Hauptmenü", _leave.bind(func(): Game.to_menu())], ["Beenden", _leave.bind(func(): get_tree().quit())]]:
		var b := UITheme.button(e[0], e[1], "BigButton")
		b.custom_minimum_size = Vector2(320, 46)
		_content.add_child(b)


## Bauen ohne Kosten, Baustoffe und Ränge; die Stadtkasse ruht so lange.
func _toggle_creative() -> void:
	hud.city.creative = not hud.city.creative
	hud.refresh_build_list()
	hud.city.message.emit("Kreativmodus: Bauen kostet nichts, alles ist freigeschaltet." if hud.city.creative else "Kreativmodus beendet. Die Stadtkasse zählt wieder.", "info", Vector2i(-1, -1))
	hide()


## Fragt nach, bevor ungespeicherter Fortschritt verloren geht.
func _leave(action: Callable) -> void:
	if not Game.has_unsaved_progress():
		action.call()
		return
	_clear()
	_content.add_child(UITheme.label("Stadt verlassen?", "Title", 28))
	_content.add_child(UITheme.meander(true, 20))
	var l := UITheme.label("Seit dem letzten Speichern ist mehr als ein Monat vergangen.")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 380
	_content.add_child(l)
	for e in [["Speichern und verlassen", func():
				Game.save_game("%s, %s" % [hud.city.name, hud.city.date_text()])
				action.call()],
			["Ohne Speichern verlassen", action], ["Zurück", _main_page]]:
		var b := UITheme.button(e[0], e[1], "BigButton" if e[0] != "Zurück" else "")
		b.custom_minimum_size = Vector2(380, 46)
		_content.add_child(b)


func _sub_page(panel: Control) -> void:
	_clear()
	_content.add_child(panel)
	var back := UITheme.button("Zurück", _main_page)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_content.add_child(back)


func _save_page() -> void:
	var p := SaveLoadPanel.new(true)
	p.done.connect(func():
		hide()
		hud.messages.add("Spiel gespeichert.", "info", Vector2i(-1, -1)))
	_sub_page(p)


func _load_page() -> void:
	_sub_page(SaveLoadPanel.new(false))


func _settings_page() -> void:
	var p := SettingsPanel.new()
	Settings.changed.connect(func():
		if is_instance_valid(hud):
			hud.view.camera.edge_scroll = Settings.edge_scroll
			hud.view.terrain.set_grid(Settings.show_grid), CONNECT_ONE_SHOT)
	_sub_page(p)
