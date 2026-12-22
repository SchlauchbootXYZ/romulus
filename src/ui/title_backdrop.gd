class_name TitleBackdrop
extends Control
## Lebendiges Titelbild: langsame Kamerafahrt, Vogelschwärme, wärmendes Abendlicht und Staub in der Luft.

const ZOOM := 1.06
const DRIFT := 0.018                 ## Anteil der Bildbreite, um den das Bild wandert

var _pic: TextureRect
var _sky: Control
var _glow: TextureRect
var _time := 0.0
var _look := Vector2.ZERO
var _flocks: Array = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pic = TextureRect.new()
	_pic.texture = load(UITheme.UI + "title.jpg")
	_pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pic)
	_sky = Control.new()
	_sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky.draw.connect(_draw_birds)
	_pic.add_child(_sky)
	_glow = TextureRect.new()
	_glow.texture = _radial()
	_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = add
	add_child(_glow)
	var dust := CPUParticles2D.new()
	dust.texture = ObjectLayer._make_soft_dot(Color(1.0, 0.86, 0.6))
	dust.amount = 46
	dust.lifetime = 14.0
	dust.preprocess = 14.0
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.direction = Vector2(-1, -0.25)
	dust.spread = 25.0
	dust.gravity = Vector2.ZERO
	dust.initial_velocity_min = 6.0
	dust.initial_velocity_max = 22.0
	dust.scale_amount_min = 0.05
	dust.scale_amount_max = 0.16
	dust.color_ramp = ObjectLayer._ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.0)])
	dust.material = add
	add_child(dust)
	resized.connect(func():
		dust.position = size * 0.5
		dust.emission_rect_extents = size * 0.55
		_glow.size = size * Vector2(0.9, 1.3)
		_glow.position = Vector2(size.x * 0.62, -size.y * 0.45))
	for i in 3:
		_flocks.append(_flock(randf()))


static func _radial() -> Texture2D:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1.0, 0.70, 0.36, 0.34), Color(1.0, 0.55, 0.25, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 256
	t.height = 256
	return t


## Ein Schwarm: Lage und Geschwindigkeit in Bildanteilen
static func _flock(x: float) -> Dictionary:
	var birds := []
	for i in randi_range(4, 9):
		birds.append([Vector2(i * 0.011 + randf() * 0.006, (absf(i - 3.0) * 0.007) + randf() * 0.006), randf() * TAU])
	return {"p": Vector2(x * 1.3 - 0.15, randf_range(0.05, 0.24)), "v": randf_range(0.010, 0.018), "s": randf_range(0.6, 1.1), "birds": birds}


func _process(delta: float) -> void:
	_time += delta
	var mouse := (get_local_mouse_position() / size.max(Vector2.ONE)).clamp(Vector2.ZERO, Vector2.ONE) - Vector2(0.5, 0.5)
	_look = _look.lerp(mouse, 1.0 - exp(-delta * 1.8))
	_pic.pivot_offset = size * 0.5
	_pic.scale = Vector2.ONE * (ZOOM + 0.02 * sin(_time * 0.07))
	_pic.position = size * DRIFT * Vector2(0.6 * sin(_time * 0.05) - 0.5 * _look.x, 0.4 * cos(_time * 0.043) - 0.5 * _look.y)
	_glow.modulate.a = 0.8 + 0.2 * sin(_time * 0.6)
	for i in _flocks.size():
		_flocks[i].p.x += _flocks[i].v * delta
		if _flocks[i].p.x > 1.2:
			_flocks[i] = _flock(-0.15)
	_sky.queue_redraw()


func _draw_birds() -> void:
	for f: Dictionary in _flocks:
		for b: Array in f.birds:
			var at: Vector2 = (f.p - b[0]) * size
			var beat: float = sin(_time * 7.0 + b[1]) * (0.35 + 0.65 * smoothstep(-0.2, 0.6, sin(_time * 0.7 + b[1])))
			var w: float = 7.0 * f.s * size.x / 1600.0
			var tip := Vector2(w, -w * 0.55 * beat)
			var bend := Vector2(w * 0.45, -w * 0.30 * beat - w * 0.14)
			var c := Color(0.17, 0.11, 0.10, 0.75)
			_sky.draw_polyline(PackedVector2Array([at + Vector2(-tip.x, tip.y), at + Vector2(-bend.x, bend.y), at, at + bend, at + tip]), c, 1.5 * f.s, true)
