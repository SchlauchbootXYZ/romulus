class_name CameraController
extends Camera2D
## Kamera mit Tastatur-, Rand- und Maus-Scrollen sowie weichem Zoom zum Mauszeiger.

signal moved

const ZOOM_MIN := 0.35
const ZOOM_MAX := 3.0              ## bis 1080 Zeilen; auf feineren Bildschirmen entsprechend mehr, siehe zoom_max()
const PAN_SPEED := 900.0

var map_size := 128
var target_zoom := 1.0
var edge_scroll := true
var locked := false  ## gesperrt, solange ein bildschirmfüllendes Fenster offen ist
var _dragging := false
var _drag_moved := false
var _drag_origin := Vector2.ZERO
var _zoom_anchor_screen := Vector2.ZERO
var _zoom_anchor_world := Vector2.ZERO
var _anchored := false
var _flight: Tween


func _ready() -> void:
	target_zoom = zoom.x
	position_smoothing_enabled = false


func center_on_tile(t: Vector2) -> void:
	position = Defs.tile_to_screen(t + Vector2(0.5, 0.5))
	_clamp()
	moved.emit()


## In 1440p und 4K darf man weiter heran, damit der nächste Ausschnitt überall gleich viel Stadt zeigt. Nur die Bilder
## der Grafikstufe Ultra sind dafür fein genug.
func zoom_max() -> float:
	if Settings.quality != Settings.Quality.ULTRA:
		return ZOOM_MAX
	return ZOOM_MAX * clampf(get_viewport().get_visible_rect().size.y / 1080.0, 1.0, 2.0)


## Schwebt aus der Höhe auf die Stadt zu. Wer selbst zoomt, übernimmt sofort die Kamera.
func fly_in() -> void:
	var set_both := func(z: float) -> void:
		zoom = Vector2(z, z)
		target_zoom = z
	set_both.call(0.5)
	_flight = create_tween()
	_flight.tween_interval(1.2)
	_flight.tween_method(set_both, 0.5, 1.0, 2.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Springt zu einer Bildschirmposition (Pixel, Zoom 1).
func look_at_point(p: Vector2) -> void:
	position = p
	_anchored = false
	_clamp()
	moved.emit()


func _process(delta: float) -> void:
	var dir := Vector2.ZERO
	if locked:
		_dragging = false
	elif not _text_focus():
		if Input.is_action_pressed("cam_left"):
			dir.x -= 1
		if Input.is_action_pressed("cam_right"):
			dir.x += 1
		if Input.is_action_pressed("cam_up"):
			dir.y -= 1
		if Input.is_action_pressed("cam_down"):
			dir.y += 1
	if edge_scroll and not locked and not _dragging and get_window().has_focus():
		var vp := get_viewport()
		var mp := vp.get_mouse_position()
		var sz := vp.get_visible_rect().size
		var m := 6.0
		if mp.x >= 0 and mp.y >= 0 and mp.x < sz.x and mp.y < sz.y:
			if mp.x < m:
				dir.x -= 1
			elif mp.x > sz.x - m:
				dir.x += 1
			if mp.y < m:
				dir.y -= 1
			elif mp.y > sz.y - m:
				dir.y += 1
	if dir != Vector2.ZERO:
		position += dir.normalized() * PAN_SPEED * delta / zoom.x
		_clamp()
		moved.emit()
	# Weicher Zoom
	if absf(zoom.x - target_zoom) > 0.0005:
		var z := lerpf(zoom.x, target_zoom, 1.0 - exp(-delta * 14.0))
		zoom = Vector2(z, z)
		if _anchored:
			# Weltpunkt unter dem Mauszeiger festhalten
			var vp_size := get_viewport().get_visible_rect().size
			position = _zoom_anchor_world - (_zoom_anchor_screen - vp_size * 0.5) / z
		_clamp()
		moved.emit()
	else:
		_anchored = false


func _text_focus() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f is LineEdit or f is TextEdit


func zoom_by(factor: float, screen_anchor: Vector2) -> void:
	if _flight:
		_flight.kill()
	target_zoom = clampf(target_zoom * factor, ZOOM_MIN, zoom_max())
	_zoom_anchor_screen = screen_anchor
	var vp_size := get_viewport().get_visible_rect().size
	_zoom_anchor_world = position + (screen_anchor - vp_size * 0.5) / zoom.x
	_anchored = true


## Wird von der Spielansicht für unbehandelte Eingaben aufgerufen.
func handle_input(event: InputEvent) -> bool:
	if locked:
		return false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(1.15, mb.position)
			return true
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(1.0 / 1.15, mb.position)
			return true
		if mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_dragging = true
				_drag_moved = false
				_drag_origin = mb.position
			else:
				var was_drag := _drag_moved
				_dragging = false
				_drag_moved = false
				return was_drag
			return mb.button_index == MOUSE_BUTTON_MIDDLE
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		if not _drag_moved and mm.position.distance_to(_drag_origin) > 5.0:
			_drag_moved = true
		if _drag_moved:
			position -= mm.relative / zoom.x
			_clamp()
			moved.emit()
		return _drag_moved
	elif event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		zoom_by(mg.factor, mg.position)
		return true
	elif event is InputEventPanGesture:
		var pg := event as InputEventPanGesture
		position += pg.delta * 18.0 / zoom.x
		_clamp()
		moved.emit()
		return true
	return false


func _clamp() -> void:
	var n := float(map_size)
	var min_x := -n * Defs.HALF_W
	var max_x := n * Defs.HALF_W
	position.x = clampf(position.x, min_x, max_x)
	position.y = clampf(position.y, 0.0, n * Defs.TILE_H)
