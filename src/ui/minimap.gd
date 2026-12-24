class_name Minimap
extends Control
## Kleine isometrische Übersichtskarte mit Kameraausschnitt; Klick springt dorthin.

const COLORS := [
	Color(0.47, 0.55, 0.3), Color(0.42, 0.56, 0.24), Color(0.24, 0.38, 0.18), Color(0.5, 0.47, 0.42),
	Color(0.45, 0.36, 0.33), Color(0.78, 0.76, 0.72), Color(0.82, 0.74, 0.52), Color(0.66, 0.56, 0.38),
	Color(0.26, 0.5, 0.62), Color(0.16, 0.33, 0.5),
]

var city: City
var view: CityView
var _tex: ImageTexture
var _task := -1                    ## Weichzeichnen im Hintergrund
var _timer := 0.0
var _data := PackedByteArray()
var _row := 0                      ## bis hierhin ist das nächste Bild gerechnet
const ROWS := 5                    ## Zeilen je Bild: alles auf einmal ließe das Spiel alle anderthalb Sekunden stocken


func setup(c: City, v: CityView) -> void:
	city = c
	view = v
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_data.resize(c.map.size * c.map.size * 3)
	_scan(c.map.size)
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Übersichtskarte – klicken zum Springen"


## Rechnet die nächsten Zeilen; nach der letzten erscheint das neue Bild.
func _scan(rows: int) -> void:
	var m := city.map
	var n := m.size
	var last := mini(_row + rows, n)
	for i in range(_row * n, last * n):
		var c: Color = COLORS[m.terrain[i]]
		if m.fertility[i] > 0:         # karg gelblich, fruchtbar sattgrün wie der Boden in der Stadtansicht
			var rich := m.fertility[i] / 255.0
			c = c.lerp(Color(0.62, 0.56, 0.33), 0.7 * smoothstep(0.43, 0.25, rich)).lerp(Color(0.30, 0.49, 0.19), 0.8 * smoothstep(0.42, 0.76, rich))
		if m.trees[i] > 0:
			c = Color(0.2, 0.33, 0.16)
		# Höhen heller, von der Sonne abgewandte Hänge dunkler
		var h := i + i / n
		c = c.lightened(m.heights[h] * 0.022 / Relief.UNIT) * (1.0 + 0.16 * (int(m.heights[h + 1]) - int(m.heights[h])) / Relief.UNIT)
		if m.roads[i] != 0:
			c = Color(0.68, 0.53, 0.36) if m.roads[i] == CityMap.PATH else Color(0.86, 0.72, 0.53)
		elif m.pools[i] != 0:
			c = Color(0.45, 0.72, 0.80)
		elif m.barriers[i] != 0:
			c = Color(0.26, 0.42, 0.18) if m.barriers[i] == Decor.BARRIERS.find("hedge_row") else Color(0.80, 0.76, 0.68)
		if m.aqueducts[i] != 0:
			c = Color(0.55, 0.80, 0.95) if m.aqueducts[i] == Aqueducts.WET else Color(0.75, 0.72, 0.66)
		var id := m.occupant[i]
		if id != 0:
			var b: Building = city.buildings.get(id)
			if b:
				c = _building_color(b)
		_data[i * 3] = int(c.r * 255)
		_data[i * 3 + 1] = int(c.g * 255)
		_data[i * 3 + 2] = int(c.b * 255)
	_row = last % n
	if _row > 0:
		return
	_timer = 1.0
	if _tex == null:
		_show(_soften(_data, n))
	else:
		_finish()
		_task = WorkerThreadPool.add_task(func(copy := _data.duplicate()) -> void: _show.call_deferred(_soften(copy, n)))


## Weich hochgerechnet, damit Ufer und Waldränder rund statt treppig aussehen
static func _soften(data: PackedByteArray, n: int) -> Image:
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RGB8, data)
	img.resize(n * 4, n * 4, Image.INTERPOLATE_CUBIC)
	return img


func _show(img: Image) -> void:
	if _tex == null:
		_tex = ImageTexture.create_from_image(img)
	else:
		_tex.update(img)


func _finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _exit_tree() -> void:
	_finish()


func _building_color(b: Building) -> Color:
	if b.burning > 0:
		return Color(1.0, 0.35, 0.1)
	match b.kind:
		"house":
			return Color(0.85, 0.45, 0.3).lerp(Color(0.95, 0.85, 0.6), b.level / 7.0)
		"farm":
			return Color(0.8, 0.7, 0.3)
		"workshop":
			return Color(0.65, 0.4, 0.25)
		"ruin":
			return Color(0.3, 0.27, 0.25)
		"public":
			return Color(0.95, 0.88, 0.62)
		"decoration":
			return Color(0.4, 0.75, 0.4)
	return Color(0.9, 0.9, 0.95)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_scan(ROWS)
	queue_redraw()


## Feldkoordinaten -> Kartenpunkt, mit der Blickrichtung der Stadtansicht
func _xform() -> Transform2D:
	var o := Defs.to_view(Vector2.ZERO)
	return _view_xform() * Transform2D(Defs.to_view(Vector2.RIGHT) - o, Defs.to_view(Vector2.DOWN) - o, o)


func _view_xform() -> Transform2D:
	var n := float(city.map.size)
	var w := size.x
	var h := size.y
	return Transform2D(Vector2(w / (2.0 * n), h / (2.0 * n)), Vector2(-w / (2.0 * n), h / (2.0 * n)), Vector2(w / 2.0, 0))


func _draw() -> void:
	if _tex == null:
		return
	draw_set_transform_matrix(_xform())
	draw_texture_rect(_tex, Rect2(Vector2.ZERO, Vector2.ONE * city.map.size), false)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	# Kameraausschnitt
	var cam := view.camera
	var vs := cam.get_viewport_rect().size / cam.zoom
	var c := cam.get_screen_center_position()
	var pts := PackedVector2Array()
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
		var t: Vector2 = Defs.screen_to_tile(c + corner * vs * 0.5)
		pts.append(_xform() * t)
	var r := Rect2(Vector2.ZERO, size)
	for i in pts.size():
		pts[i] = pts[i].clamp(r.position, r.end)
	draw_polyline(pts, Color(1, 0.95, 0.8, 0.9), 1.5)


func _gui_input(event: InputEvent) -> void:
	var pressed: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	var dragged: bool = event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
	if pressed or dragged:
		var t: Vector2 = _xform().affine_inverse() * event.position
		view.camera.center_on_tile(t)
		accept_event()
