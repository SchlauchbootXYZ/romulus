class_name SaveLoadPanel
extends VBoxContainer
## Spielstände mit Vorschaubild, zum Laden bzw. Speichern.

signal done

var saving := false
var _rows: VBoxContainer
var _name: LineEdit


func _init(p_saving: bool) -> void:
	saving = p_saving


## Vorschaubild eines Spielstands; ältere ohne Bild zeigen ihre Karte.
static func preview(save: Dictionary, size: Vector2) -> Control:
	var frame := PanelContainer.new()
	frame.theme_type_variation = "Inset"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var r := TextureRect.new()
	r.texture = Game.save_picture(save)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.custom_minimum_size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(r)
	return frame


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	add_child(UITheme.label("Spiel speichern" if saving else "Spiel laden", "Title", 26))
	add_child(UITheme.meander(true, 20))
	if saving:
		var h := UITheme.hbox(8)
		add_child(h)
		_name = LineEdit.new()
		_name.placeholder_text = "Name des Spielstands"
		_name.text = "%s, %s" % [Game.city.name, Game.city.date_text()]
		_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_name.text_submitted.connect(func(_t): _save())
		h.add_child(_name)
		h.add_child(UITheme.button("Speichern", _save))
	var scroll := ScrollContainer.new()
	var room := get_viewport_rect().size.y / Settings.effective_ui_scale()
	scroll.custom_minimum_size = Vector2(640, clampf(room - 370.0, 180.0, 430.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_rows = UITheme.vbox(6)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	_fill()


func _fill() -> void:
	for c in _rows.get_children():
		c.queue_free()
	var saves := Game.list_saves()
	for s in saves:
		_rows.add_child(_row(s))
	if saves.is_empty():
		_rows.add_child(UITheme.label("Noch keine Spielstände vorhanden."))


func _row(s: Dictionary) -> Control:
	var b := UITheme.button("", _pick.bind(s), "FlatButton")
	b.custom_minimum_size.y = 96
	b.tooltip_text = "Diesen Spielstand überschreiben" if saving else "Laden"
	var h := UITheme.hbox(14)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	h.add_child(preview(s, Vector2(134, 75)))
	var v := UITheme.vbox(0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(UITheme.label(s.name, "Value", 18))
	v.add_child(UITheme.label("%s · %s · %s Einwohner" % [s.map, s.date, UITheme.money(int(s.population))], "", 16))
	v.add_child(UITheme.label("Gespeichert am %s" % _when(s), "Small", 14))
	for l: Label in v.get_children():
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(v)
	# Löschen braucht zwei Klicks
	var del := UITheme.icon_button("demolish", "Spielstand löschen", func(): pass)
	del.custom_minimum_size = Vector2(38, 36)
	del.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	del.pressed.connect(func():
		if del.text == "":
			del.text = "Löschen?"
			get_tree().create_timer(3.0).timeout.connect(func():
				if is_instance_valid(del):
					del.text = "")
		else:
			Game.delete_save(s.file)
			_fill())
	h.add_child(del)
	return b


## "2026-12-22 14:05:33" -> "22.12.2026, 14:05"
static func _when(s: Dictionary) -> String:
	var p := str(s.saved).replace("T", " ").split(" ")
	var d := p[0].split("-")
	return "%s.%s.%s, %s Uhr" % [d[2], d[1], d[0], p[1].substr(0, 5)] if p.size() > 1 and d.size() == 3 else str(s.saved)


func _pick(s: Dictionary) -> void:
	if saving:
		_name.text = s.name
	else:
		Game.load_game(s.file)


func _save() -> void:
	var n := _name.text.strip_edges()
	if n != "" and Game.save_game(n):
		done.emit()
