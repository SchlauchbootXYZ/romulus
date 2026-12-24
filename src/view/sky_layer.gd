class_name SkyLayer
extends Node2D
## Was über der Stadt schwebt: Wolkenschatten, Rauch der Herdfeuer und Vogelschwärme mit ihren Schatten am Boden.

const FLOCKS := 3
const HEIGHT := 190.0

const PUFFS := 9

var city: City
var _mist: Polygon2D
var _hearths: Node2D
var _puff: GradientTexture2D
var _clouds: ShaderMaterial
var _cloud_quad: Polygon2D
var _birds: Node2D
var _flocks: Array = []
var _time := 0.0
var _extent := Vector2.ZERO


func setup(c: City) -> void:
	city = c
	var map_size := c.map.size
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
	# bis über den Kartenrand hinaus, damit weder Wolkenschatten noch Nebel an der Grenze abbrechen
	var over := Vector2(TerrainLayer.MARGIN * 2.0 * Defs.HALF_W, TerrainLayer.MARGIN * Defs.TILE_H)
	quad.polygon = PackedVector2Array([Vector2(0, -over.y), Vector2(_extent.x + over.x, _extent.y * 0.5), Vector2(0, _extent.y + over.y), Vector2(-_extent.x - over.x, _extent.y * 0.5)])
	quad.material = mat
	add_child(quad)
	_cloud_quad = quad
	_mist = Polygon2D.new()
	_mist.polygon = quad.polygon
	_mist.material = ShaderMaterial.new()
	_mist.material.shader = load("res://src/view/mist.gdshader")
	_mist.material.set_shader_parameter("noise", tex)
	_mist.material.set_shader_parameter("map_size", float(map_size))
	_mist.visible = false
	add_child(_mist)
	_clouds = mat
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	_puff = GradientTexture2D.new()
	_puff.gradient = g
	_puff.width = 32
	_puff.height = 32
	_puff.fill = GradientTexture2D.FILL_RADIAL
	_puff.fill_from = Vector2(0.5, 0.5)
	_puff.fill_to = Vector2(1.0, 0.5)
	_hearths = Node2D.new()
	_hearths.draw.connect(_draw_hearths)
	add_child(_hearths)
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


func set_clouds(on: bool) -> void:
	_cloud_quad.visible = on


func set_damp(tex: Texture2D) -> void:
	_mist.material.set_shader_parameter("damp", tex)


func set_view_turn(k: int) -> void:
	_mist.material.set_shader_parameter("view_turn", k)


func set_weather(mist: float, rain: float) -> void:
	_mist.visible = mist > 0.01
	_mist.material.set_shader_parameter("mist", mist)
	_clouds.set_shader_parameter("strength", 0.16 * (1.0 - 0.6 * rain))


## Nachts schlafen die Vögel
func set_night(k: float) -> void:
	_birds.modulate.a = 1.0 - k
	_birds.visible = k < 0.98


func _process(delta: float) -> void:
	_time += delta
	for i in _flocks.size():
		_flocks[i].p += _flocks[i].v * delta
		if _flocks[i].p.distance_to(_flocks[i].from) > _extent.x * 1.1:
			_flocks[i] = _flock(0.0)
	_birds.queue_redraw()
	_hearths.queue_redraw()


## In manchen Wohnhäusern brennt der Herd: dünner Rauch steigt auf und zieht mit dem Wind davon.
func _draw_hearths() -> void:
	var seen := get_viewport().get_canvas_transform().affine_inverse() * get_viewport_rect()
	seen = seen.grow(90.0)
	for b: Building in city.buildings.values():
		if b.kind != "house" or b.level < 1 or b.burning > 0 or hash(b.id) % 100 >= [0, 17, 34, 34][Settings.quality]:
			continue
		var at := Defs.tile_to_screen(Vector2(b.x, b.y) + Vector2.ONE * b.size * 0.5) - Vector2(0.0, 20.0 * b.size + 4.0 * b.level)
		if not seen.has_point(at):
			continue
		var start := float(hash(b.id * 7) % 1000) * 0.001
		for i in PUFFS:
			var t := fposmod(_time * 0.13 + start + float(i) / PUFFS, 1.0)
			var r := 3.5 + 13.0 * t
			var p := at + Vector2(26.0 * t * t + 3.0 * sin(_time * 0.7 + start * 9.0 + t * 5.0) * t, -58.0 * t)
			var shade := lerpf(0.66, 0.90, t)
			_hearths.draw_texture_rect(_puff, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(shade, shade, shade * 1.02, 0.80 * smoothstep(0.0, 0.12, t) * (1.0 - t)))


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
