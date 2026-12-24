class_name GatePanel
extends PanelContainer
## Fenster zum angeklickten Torbogen: legt fest, wer hindurch darf.

var hud: Hud
var _body: VBoxContainer


func setup(h: Hud) -> void:
	hud = h
	visible = false
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	custom_minimum_size = Vector2(440, 0)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	_body = UITheme.vbox(6)
	add_child(_body)
	hud.view.gate_clicked.connect(func(_t): open())
	# auch Rückgängig und Abriss verändern Torbögen
	hud.city.tiles_changed.connect(func(_r):
		if visible:
			_rebuild.call_deferred())


func open() -> void:
	hud.info.dismiss()
	visible = true
	_rebuild()
	UITheme.appear(self)


func close() -> void:
	visible = false
	hud.view.select(null)


func _process(_delta: float) -> void:
	if not visible:
		return
	if hud.view.selected_gate.x < 0:      # etwas anderes ausgewählt
		visible = false
		return
	position = Vector2(10, get_parent_area_size().y - size.y - 40)


func _rebuild() -> void:
	var t := hud.view.selected_gate
	if not hud.city.decor.is_arch(t.x, t.y):
		if visible:
			close()
		return
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	var barred := hud.city.map.gates[hud.city.map.idx(t.x, t.y)]
	var head := UITheme.hbox(10)
	head.add_child(UITheme.thumb(Hud.thumb_key(Decor.ARCH), Vector2(88, 72)))
	var tv := UITheme.vbox(0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(UITheme.label(Defs.building(Decor.ARCH).name, "Title", 20))
	var state := hud.city.decor.gate_text(t.x, t.y)
	tv.add_child(UITheme.label(state[0].to_upper() + state.substr(1), "Small"))
	head.add_child(tv)
	var x := UITheme.icon_button("close", "Schließen (Esc)", close)
	x.custom_minimum_size = Vector2(34, 34)
	x.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	head.add_child(x)
	_body.add_child(head)
	_body.add_child(UITheme.meander(true, 10))
	_body.add_child(UITheme.label("Wer darf durch?", "Heading", 15))
	var quick := UITheme.hbox(6)
	for e: Array in [["Alle", 0], ["Keine Dienstleister", Defs.PASS_SERVICES], ["Niemand", Defs.PASS_ALL]]:
		var b := UITheme.button(e[0], _apply.bind(e[1]))
		b.disabled = barred == e[1]
		quick.add_child(b)
	_body.add_child(quick)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	for k in Defs.PASS_GROUPS.size():
		var cb := CheckBox.new()
		cb.focus_mode = Control.FOCUS_NONE
		cb.text = Defs.PASS_GROUPS[k][0]
		cb.button_pressed = barred >> k & 1 == 0
		cb.toggled.connect(func(on: bool): _apply(barred & ~(1 << k) if on else barred | 1 << k))
		grid.add_child(cb)
	_body.add_child(grid)
	var note := UITheme.label("Bürger gehen immer hindurch, ebenso Vigiles auf dem Weg zu einem Feuer. Wer beim Sperren schon unterwegs ist, kommt noch nach Hause.", "Small")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 410
	_body.add_child(note)
	var demolish := UITheme.button("Abreißen", func():
		hud.city.history.begin("Abreißen")
		hud.city.demolish(t.x, t.y)
		hud.city.history.commit())
	demolish.size_flags_horizontal = Control.SIZE_SHRINK_END
	_body.add_child(demolish)
	reset_size()


func _apply(barred: int) -> void:
	var t := hud.view.selected_gate
	hud.city.history.begin("Durchgang ändern")
	hud.city.decor.set_gate(t.x, t.y, barred)
	hud.city.history.commit()
	Audio.play("click", -6.0)
