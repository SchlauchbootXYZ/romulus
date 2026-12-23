class_name Quads
extends RefCounted
## Sammelt viele Vierecke und zeichnet sie als ein einziges Netz statt einzeln.

var _points := PackedVector2Array()
var _uvs := PackedVector2Array()       ## in Bildpunkten, leer ohne Bild
var _colors := PackedColorArray()
var _index := PackedInt32Array()


## Ausschnitt part (in Bildpunkten) eines Bildes; top und bottom: Farbe der oberen und unteren Ecken
func add(rect: Rect2, part: Rect2, top: Color, bottom: Color) -> void:
	_uvs.append_array(_corners(part))
	add_shape(_corners(rect), PackedColorArray([top, top, bottom, bottom]))


## Einfarbiges oder verlaufendes Viereck ohne Bild; nicht mit add() mischen
func add_shape(corners: PackedVector2Array, colors: PackedColorArray) -> void:
	var i := _points.size()
	_points.append_array(corners)
	_colors.append_array(colors)
	_index.append_array(PackedInt32Array([i, i + 1, i + 2, i, i + 2, i + 3]))


static func _corners(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


func draw(on: CanvasItem, texture: Texture2D = null) -> void:
	if _points.is_empty():
		return
	if texture:
		var size := texture.get_size()
		for i in _uvs.size():
			_uvs[i] /= size
	RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), _index, _points, _colors, _uvs, PackedInt32Array(), PackedFloat32Array(), texture.get_rid() if texture else RID())
