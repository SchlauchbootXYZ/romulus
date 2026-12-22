class_name SaveLoadPanel
extends VBoxContainer
## Liste der Spielstände zum Laden bzw. Speichern.

signal done

var saving := false
var _list: ItemList
var _name: LineEdit
var _saves: Array = []


func _init(p_saving: bool) -> void:
	saving = p_saving


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	add_child(UITheme.label("Spiel speichern" if saving else "Spiel laden", "Title"))
	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(560, 300)
	_list.focus_mode = Control.FOCUS_NONE
	add_child(_list)
	_saves = Game.list_saves()
	for s in _saves:
		_list.add_item("%s   ·   %s, %s, %s Einwohner   ·   gespeichert %s" % [s.name, s.map, s.date, UITheme.money(int(s.population)), str(s.saved).replace("T", " ").substr(0, 16)])
	if _saves.is_empty():
		_list.add_item("Noch keine Spielstände vorhanden.")
		_list.set_item_selectable(0, false)
	var h := UITheme.hbox(8)
	add_child(h)
	if saving:
		_name = LineEdit.new()
		_name.placeholder_text = "Name des Spielstands"
		_name.text = "%s %s" % [Defs.maps[Game.city.map_id].name, Game.city.date_text()]
		_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_name.text_submitted.connect(func(_t): _save())
		h.add_child(_name)
		_list.item_selected.connect(func(i):
			if i < _saves.size():
				_name.text = _saves[i].name)
		h.add_child(UITheme.button("Speichern", _save))
	else:
		h.add_child(UITheme.spacer())
		var del := UITheme.button("Löschen", func():
			var sel := _list.get_selected_items()
			if sel.is_empty() or sel[0] >= _saves.size():
				return
			Game.delete_save(_saves[sel[0]].file)
			_list.remove_item(sel[0])
			_saves.remove_at(sel[0]))
		h.add_child(del)
		h.add_child(UITheme.button("Laden", _load))
		_list.item_activated.connect(func(_i): _load())


func _save() -> void:
	var n := _name.text.strip_edges()
	if n == "":
		return
	if Game.save_game(n):
		done.emit()


func _load() -> void:
	var sel := _list.get_selected_items()
	if sel.is_empty() or sel[0] >= _saves.size():
		return
	Game.load_game(_saves[sel[0]].file)
