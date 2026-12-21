class_name MapPreview
extends Control
## Isometrische Vorschau einer Karte (für die Kartenauswahl).

var _tex: ImageTexture


func set_map(m: CityMap) -> void:
	var n := m.size
	var data := PackedByteArray()
	data.resize(n * n * 3)
	for i in n * n:
		var c: Color = Minimap.COLORS[m.terrain[i]]
		if m.trees[i] > 0:
			c = Color(0.22, 0.35, 0.17)
		if m.roads[i] != 0:
			c = Color(0.68, 0.53, 0.36) if m.roads[i] == CityMap.PATH else Color(0.86, 0.72, 0.53)
		# leichte Schattierung für Tiefe
		var shade := 0.93 + 0.07 * sin(i * 0.37) * cos(i * 0.011)
		data[i * 3] = int(clampf(c.r * shade, 0, 1) * 255)
		data[i * 3 + 1] = int(clampf(c.g * shade, 0, 1) * 255)
		data[i * 3 + 2] = int(clampf(c.b * shade, 0, 1) * 255)
	_tex = ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_RGB8, data))
	queue_redraw()


func _draw() -> void:
	if _tex == null:
		return
	var n := float(_tex.get_width())
	var w := size.x
	var h := minf(size.y, w * 0.5)
	var oy := (size.y - h) * 0.5
	draw_set_transform_matrix(Transform2D(Vector2(w / (2.0 * n), h / (2.0 * n)), Vector2(-w / (2.0 * n), h / (2.0 * n)), Vector2(w / 2.0, oy)))
	draw_texture(_tex, Vector2.ZERO)
