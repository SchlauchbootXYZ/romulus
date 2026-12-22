class_name QuickMenu
extends Control
## Baumenü am Mauszeiger: Rechtsklick auf freies Gelände zeigt Wege, die wichtigsten Gebäude und den Abriss.

const WAYS := ["road", "path", "plaza", "demolish"]
const BUILDINGS := ["house", "well", "farm_wheat", "granary", "market", "prefecture", "engineer", "temple_ceres",
		"lumber_camp", "stone_quarry", "clay_pit", "warehouse"]
const COLUMNS := 4

var hud: Hud
var _panel: PanelContainer
var _body: VBoxContainer


## Die Fläche liegt über der Stadt und fängt den Klick daneben ab.
func setup(h: Hud) -> void:
	hud = h
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_panel = PanelContainer.new()
	add_child(_panel)
	_body = UITheme.vbox(6)
	_panel.add_child(_body)


func open() -> void:
	_fill()
	visible = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.reset_size()
	# ganz im Bild, die Ecke möglichst am Mauszeiger
	var room := size - _panel.size - Vector2(8, 8)
	_panel.position = (get_local_mouse_position() + Vector2(4, 4)).clamp(Vector2(8, Hud.BAR_HEIGHT + 8), room.max(Vector2(8, Hud.BAR_HEIGHT + 8)))
	UITheme.appear(_panel)


func close() -> void:
	visible = false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		accept_event()
		close()


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("cancel"):
		get_viewport().set_input_as_handled()
		close()


func choose(id: String) -> void:
	close()
	hud.view.set_tool(id)


func _fill() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	var head := UITheme.label("Hier bauen", "Heading", 17)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_child(head)
	_body.add_child(UITheme.meander(true, 10))
	for list: Array in [WAYS, BUILDINGS]:
		var grid := GridContainer.new()
		grid.columns = COLUMNS
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 4)
		for id: String in list:
			grid.add_child(_tile(id))
		_body.add_child(grid)
		if list == WAYS:
			_body.add_child(HSeparator.new())


func _tile(id: String) -> Button:
	var def := Defs.building(id)
	var unlocked := id == "demolish" or hud.city.is_unlocked(id)
	var b := Button.new()
	b.theme_type_variation = "FlatButton"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(108, 106)
	b.disabled = not unlocked
	b.set_meta("tool", id)
	b.pressed.connect(choose.bind(id))
	var v := UITheme.vbox(-2)
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var icon: TextureRect
	if id == "demolish":
		icon = UITheme.symbol("demolish", 38, UITheme.INK)
		icon.custom_minimum_size = Vector2(66, 48)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		b.tooltip_text = "Gebäude abreißen, Straßen entfernen, Bäume roden"
	elif id in Hud.SURFACES:
		icon = Hud.icon_rect(hud.surface_icon(id), Vector2(66, 48))
	else:
		icon = UITheme.thumb(Hud.thumb_key(id), Vector2(66, 48))
	if not unlocked:
		icon.material = Hud.locked_material()
	v.add_child(icon)
	var texts := ["Abreißen", ""]
	if id != "demolish":
		var rank: String = Defs.ranks[int(def.get("rank", 0))].name
		texts = [def.name, UITheme.money(int(def.cost)) + " Dn" if unlocked else "ab " + rank]
		b.tooltip_text = def.get("desc", "")
		var need := City.materials_for(id)
		if unlocked and not need.is_empty():
			b.tooltip_text += "\nBaustoffe: " + City.materials_text(need)
	for i in 2:
		if texts[i] == "":
			continue
		var l := UITheme.label(texts[i], "" if i == 0 else "Small", 14 if i == 0 else 13)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not unlocked:
			l.add_theme_color_override("font_color", Hud.LOCKED_INK)
		v.add_child(l)
		if i == 1 and unlocked and def.has("materials"):
			v.add_child(_materials(id))
	return b


## Baustoffe eines Gebäudes als Symbole mit Menge; was fehlt, ist rot
func _materials(id: String) -> Control:
	var row := UITheme.hbox(2)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var need := City.materials_for(id)
	var lack := hud.city.missing_materials(need)
	for g: String in need:
		Hud._cost(row, "icon_" + g, str(need[g]), UITheme.BAD if lack.has(g) else UITheme.INK_DIM)
	return row
