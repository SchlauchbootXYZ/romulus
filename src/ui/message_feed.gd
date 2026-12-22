class_name MessageFeed
extends VBoxContainer
## Meldungen am oberen Bildschirmrand; Klick springt zum Ort des Geschehens.

const LIFETIME := 9.0
const MAX_VISIBLE := 5
const KIND_COLOR := {
	"fire": Color(1.0, 0.5, 0.3), "collapse": Color(0.95, 0.6, 0.4), "wrath": Color(1.0, 0.4, 0.35),
	"blessing": Color(0.75, 0.9, 0.5), "rank": Color(1.0, 0.82, 0.4), "trade": Color(0.75, 0.85, 1.0),
	"house_down": Color(0.95, 0.75, 0.5), "warn": Color(1.0, 0.7, 0.35), "god": Color(0.9, 0.8, 1.0), "goal": Color(1.0, 0.86, 0.5),
}

const KIND_ICON := {
	"fire": "fire", "collapse": "demolish", "wrath": "gods", "blessing": "mood", "rank": "admin", "trade": "trade",
	"house_down": "housing", "warn": "warn", "god": "religion", "goal": "mood", "info": "advisors",
}

var hud: Hud
var history: Array = []


func setup(h: Hud) -> void:
	hud = h
	theme = UITheme.get_dark_theme()
	position = Vector2(12, 74)
	custom_minimum_size = Vector2(520, 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)


func add(text: String, kind: String, tile: Vector2i) -> void:
	history.push_front({"text": text, "kind": kind, "date": hud.city.date_text()})
	if history.size() > 60:
		history.pop_back()
	# gleichartige Hausmeldungen nicht stapeln
	if kind == "house_down":
		for c in get_children():
			if c.get_meta("kind", "") == "house_down":
				return
	var p := PanelContainer.new()
	p.set_meta("kind", kind)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if tile.x >= 0 else Control.CURSOR_ARROW
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 440
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tone: Color = KIND_COLOR.get(kind, UITheme.CREAM)
	l.add_theme_color_override("font_color", tone)
	var box := UITheme._box(UITheme.DARK, tone.darkened(0.15), 0, 5, 12.0)
	box.border_width_left = 4
	p.add_theme_stylebox_override("panel", box)
	var row := UITheme.hbox(10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(UITheme.symbol(KIND_ICON.get(kind, "advisors"), 22, tone))
	row.add_child(l)
	p.add_child(row)
	p.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			if tile.x >= 0:
				hud.view.camera.center_on_tile(Vector2(tile) + Vector2(1, 1))
			p.queue_free())
	add_child(p)
	if kind in ["fire", "collapse", "wrath"]:
		Audio.play("alarm")
	elif kind in ["goal", "blessing"]:
		Audio.play("fanfare")
	elif kind == "trade":
		Audio.play("coins", -3.0)
	var tw := p.create_tween()
	p.modulate.a = 0.0
	tw.tween_property(p, "modulate:a", 1.0, 0.25)
	tw.tween_interval(LIFETIME)
	tw.tween_property(p, "modulate:a", 0.0, 0.8)
	tw.tween_callback(p.queue_free)
	while get_child_count() > MAX_VISIBLE:
		var c := get_child(0)
		remove_child(c)
		c.queue_free()
