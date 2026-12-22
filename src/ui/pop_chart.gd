class_name PopChart
extends Control
## Einfaches Liniendiagramm der Bevölkerung.

var values: Array = []


func _draw() -> void:
	var r := Rect2(Vector2(40, 6), size - Vector2(48, 24))
	draw_rect(r, Color(0.92, 0.86, 0.75))
	var font := UITheme.body_font
	var top := 100.0
	for v in values:
		top = maxf(top, float(v))
	top = ceilf(top / 100.0) * 100.0
	for i in 5:
		var y := r.end.y - r.size.y * i / 4.0
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(0.3, 0.2, 0.1, 0.18))
		draw_string(font, Vector2(0, y + 5), str(int(top * i / 4.0)), HORIZONTAL_ALIGNMENT_LEFT, 38, 12, UITheme.INK_DIM)
	if values.size() < 2:
		return
	var pts := PackedVector2Array()
	for i in values.size():
		var x := r.position.x + r.size.x * i / float(values.size() - 1)
		var y := r.end.y - r.size.y * float(values[i]) / top
		pts.append(Vector2(x, y))
	var fill := pts.duplicate()
	fill.append(Vector2(r.end.x, r.end.y))
	fill.append(Vector2(r.position.x, r.end.y))
	draw_colored_polygon(fill, Color(0.55, 0.13, 0.09, 0.14))
	draw_polyline(pts, UITheme.ACCENT, 2.0, true)
