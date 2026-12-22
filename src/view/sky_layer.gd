class_name SkyLayer
extends Node2D
## Was über der Stadt schwebt: Wolkenschatten und Vogelschwärme mit ihren Schatten am Boden.

const FLOCKS := 3
const HEIGHT := 190.0

var _birds: Node2D
var _flocks: Array = []
var _time := 0.0
var _extent := Vector2.ZERO


func setup(map_size: int) -> void:
	z_index = 5
	_extent = Vector2(map_size * Defs.HALF_W, map_size * Defs.TILE_H)
	var fn := FastNoiseLite.new()
	fn.frequency = 0.008
	fn.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.noise = fn
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.generate_mipmaps = true
	var mat := ShaderMaterial.new()
	mat.shader = load("res://src/view/clouds.gdshader")
	mat.set_shader_parameter("noise", tex)
	var quad := Polygon2D.new()
	quad.polygon = PackedVector2Array([Vector2(0, 0), Vector2(_extent.x, _extent.y * 0.5), Vector2(0, _extent.y), Vector2(-_extent.x, _extent.y * 0.5)])
	quad.material = mat
	add_child(quad)
	_birds = Node2D.new()
	_birds.draw.connect(_draw_birds)
	add_child(_birds)
	for i in FLOCKS:
		_flocks.append(_flock(randf()))


## Ein Schwarm, der die Karte in gerader Linie überquert
func _flock(at: float) -> Dictionary:
	var dir := Vector2(1 if randf() < 0.5 else -1, randf_range(-0.35, 0.35)).normalized()
	var mid := Vector2(randf_range(-0.4, 0.4) * _extent.x, randf_range(0.25, 0.75) * _extent.y)
	var birds := []
	for i in randi_range(5, 11):
		var wing := (i + 1) / 2 * (1 if i % 2 == 0 else -1)
		birds.append([-dir * absf(wing) * 15.0 + dir.orthogonal() * wing * 12.0 + Vector2(randf(), randf()) * 7.0, randf() * TAU])
	return {"p": mid + dir * _extent.x * (at * 2.0 - 1.0), "v": dir * randf_range(48.0, 66.0), "from": mid, "birds": birds}


func _process(delta: float) -> void:
	_time += delta
	for i in _flocks.size():
		_flocks[i].p += _flocks[i].v * delta
		if _flocks[i].p.distance_to(_flocks[i].from) > _extent.x * 1.1:
			_flocks[i] = _flock(0.0)
	_birds.queue_redraw()


func _draw_birds() -> void:
	for f: Dictionary in _flocks:
		for b: Array in f.birds:
			var at: Vector2 = f.p + b[0]
			# Flügelschläge, dazwischen kurze Gleitphasen
			var beat: float = sin(_time * 9.0 + b[1]) * smoothstep(-0.4, 0.4, sin(_time * 0.8 + b[1]))
			_wings(at + Vector2(HEIGHT * 0.45, HEIGHT), beat, Color(0.03, 0.05, 0.1, 0.20))
			_wings(at, beat, Color(0.97, 0.96, 0.92, 0.95))


func _wings(at: Vector2, beat: float, c: Color) -> void:
	_birds.draw_polyline(PackedVector2Array([at + Vector2(-7, -4.5 * beat), at + Vector2(-3, -2.4 * beat - 1.0), at, at + Vector2(3, -2.4 * beat - 1.0), at + Vector2(7, -4.5 * beat)]), c, 1.8, true)
