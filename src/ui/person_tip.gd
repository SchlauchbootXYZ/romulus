class_name PersonTip
extends PanelContainer
## Kleiner Hinweis über einer angeklickten Figur: Rolle, Name und womit sie gerade beschäftigt ist.

const SHOWN := 9.0      ## Sekunden bis zum Ausblenden

var hud: Hud
var _who := {}
var _left := 0.0
var _refresh := 0.0
var _role: Label
var _name: Label
var _text: Label


func setup(h: Hud) -> void:
	hud = h
	theme = UITheme.get_dark_theme()
	add_theme_stylebox_override("panel", UITheme.tip_box())
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := UITheme.vbox(1)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_role = UITheme.label("", "Heading")
	_name = UITheme.label("", "Value")
	_text = UITheme.label("", "Small")
	for l: Label in [_role, _name, _text]:
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(l)
	hud.view.person_clicked.connect(open)
	hud.view.tool_changed.connect(func(_t): close())


func open(who: Dictionary) -> void:
	_who = who
	_left = SHOWN
	_refresh = 0.0
	if who.is_empty() or not _fill():
		close()
		return
	visible = true
	_follow()
	UITheme.appear(self)


func close() -> void:
	visible = false
	_who = {}


func _fill() -> bool:
	var info := Roles.about(_who.key, _who.seed, _who.walker, _who.building, hud.city)
	if info.is_empty():
		return false
	_role.text = info.role
	_name.text = info.name
	_name.visible = info.name != ""
	_text.text = info.text
	reset_size()
	return true


func _process(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	# Figur im Haus verschwunden oder Zeit abgelaufen
	if _left <= 0.0 or not is_instance_valid(_who.sprite) or not _who.sprite.is_visible_in_tree() or _who.sprite.modulate.a < 0.1:
		close()
		return
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = 0.5
		_fill()
	_follow()


## Über dem Kopf der Figur bleiben, aber immer ganz im Bild
func _follow() -> void:
	var body := ObjectLayer.body_of(_who.sprite, _who.key)
	var at: Vector2 = hud.view.get_viewport().get_canvas_transform() * Vector2(body.get_center().x, body.position.y)
	at /= hud.root.scale
	var room := get_parent_area_size()
	if not Rect2(Vector2.ZERO, room).grow(30.0).has_point(at):   # aus dem Bild gelaufen
		close()
		return
	position = Vector2(clampf(at.x - size.x * 0.5, 8.0, maxf(room.x - size.x - 8.0, 8.0)), clampf(at.y - size.y - 6.0, 8.0, maxf(room.y - size.y - 8.0, 8.0)))
