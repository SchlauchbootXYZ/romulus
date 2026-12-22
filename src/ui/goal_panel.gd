class_name GoalPanel
extends PanelContainer
## Das aktuelle Ziel mit Fortschritt, oben rechts neben dem Baumenü. Klick auf den Kopf klappt es ein.

const WIDTH := 300.0

var hud: Hud
var _title: Label
var _hint: Label
var _icon: TextureRect
var _bar: ProgressBar
var _count: Label
var _body: VBoxContainer
var _fold: Label
var _timer := 0.0
var _shown := -1


func setup(h: Hud) -> void:
	hud = h
	theme = UITheme.get_dark_theme()
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	offset_right = -Hud.SIDE_WIDTH - 10
	offset_left = offset_right - WIDTH
	offset_top = Hud.BAR_HEIGHT + 10
	custom_minimum_size.x = WIDTH
	var v := UITheme.vbox(6)
	add_child(v)
	var head := UITheme.button("", _toggle, "FlatButton")
	head.custom_minimum_size.y = 34
	head.tooltip_text = "Ziel ein- oder ausklappen"
	v.add_child(head)
	var row := UITheme.hbox(8)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 3)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(row)
	_icon = UITheme.symbol("mood", 24, UITheme.GOLD_LIGHT)
	row.add_child(_icon)
	_title = UITheme.label("", "Heading", 16)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_title)
	_fold = UITheme.label("–", "Heading", 18)
	row.add_child(_fold)
	_body = UITheme.vbox(7)
	v.add_child(_body)
	_hint = UITheme.label("")
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size.x = WIDTH - 26
	_body.add_child(_hint)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 8
	_body.add_child(_bar)
	_count = UITheme.label("", "Small", 14)
	_body.add_child(_count)
	hud.city.goal_reached.connect(_on_reached)
	_refresh()


func _toggle() -> void:
	_body.visible = not _body.visible
	_fold.text = "–" if _body.visible else "+"
	reset_size.call_deferred()


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.5
		_refresh()


func _refresh() -> void:
	var g := Goals.current(hud.city)
	visible = not g.is_empty()
	if g.is_empty():
		return
	var p := Goals.progress(hud.city, g.id)
	if _shown != hud.city.goal:
		_shown = hud.city.goal
		_title.text = g.name
		_hint.text = g.hint
		_icon.texture = UITheme.icon(g.icon)
		_bar.max_value = p[1]
		_bar.value = p[0]
		reset_size.call_deferred()
	_bar.value = p[0]
	_count.text = "%s von %s · Belohnung %s Dn · Ziel %d/%d" % [UITheme.money(p[0]), UITheme.money(p[1]), UITheme.money(int(g.reward)), hud.city.goal + 1, Goals.LIST.size()]


func _on_reached(g: Dictionary) -> void:
	hud.messages.add("Ziel erreicht: %s Rom schickt %s Denare." % [str(g.name).trim_suffix("!") + ".", UITheme.money(int(g.reward))], "goal", Vector2i(-1, -1))
	modulate = Color(1.9, 1.6, 1.1)
	create_tween().tween_property(self, "modulate", Color.WHITE, 1.2)
	_refresh()
