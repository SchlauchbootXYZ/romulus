class_name Relight
extends Node
## Echtzeitlicht der Grafikstufe Ultra. Drei Leinwände entstehen vor jedem Bild, jede füttert die nächste:
##   shape  Form: Boden und Objekte zeichnen Flächenrichtung und Höhe statt Farbe (Formbilder <Bild>_g, tools/art/relief.py)
##   shade  Schatten der Sonne und Verdunklung in Ecken, in halber Auflösung (shade.gdshader)
##   light  Licht je Bildpunkt aus Sonne, Himmel und Laternen (light.gdshader, lamp_light.gdshader)
## Objekte und Boden lesen danach ihr Licht von der letzten Leinwand (lit() in relight.gdshaderinc).

const PAD := 96                    ## Rand um den Bildschirm: Auch was knapp daneben steht, wirft Schatten ins Bild
const HIDDEN_LAYER := 2            ## Sichtbarkeitsebene für alles ohne Form: Rauch, Funken, Vögel, Bauvorschau

var view: CityView
var _light: SubViewport
var _shade: SubViewport
var _shape: SubViewport
var _light_mat := ShaderMaterial.new()
var _shade_mat := ShaderMaterial.new()
var _lamps: Node2D
var _lamp_tex: ImageTexture
var _lamp_mat := ShaderMaterial.new()
var _fire_mat: ShaderMaterial


func setup(v: CityView) -> void:
	view = v
	process_priority = 1000                 # nach der Kamera
	_light = _screen(self)
	_shade = _screen(_light)
	_shape = _screen(_shade)
	_shape.world_2d = view.get_viewport().world_2d
	_shape.transparent_bg = true
	_shape.canvas_cull_mask = 0xFFFFFFFF & ~HIDDEN_LAYER
	_shape.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_fill(_shade, _shade_mat, "shade")
	_fill(_light, _light_mat, "light")
	_shade_mat.set_shader_parameter("shape", _shape.get_texture())
	_light_mat.set_shader_parameter("shape", _shape.get_texture())
	_light_mat.set_shader_parameter("shade", _shade.get_texture())
	_light_mat.set_shader_parameter("pad", float(PAD))
	_lamps = Node2D.new()
	_light.add_child(_lamps)
	var img := Image.create(128, 128, false, Image.FORMAT_R8)
	_lamp_tex = ImageTexture.create_from_image(img)
	_lamp_mat.shader = load("res://src/view/lamp_light.gdshader")
	_lamp_mat.set_shader_parameter("shape", _shape.get_texture())
	_lamp_mat.set_shader_parameter("pad", float(PAD))
	_fire_mat = _lamp_mat.duplicate()
	_fire_mat.set_shader_parameter("glow", 1.0)
	if Game.args.has("stage"):               # Fehlersuche: --stage=shape, shade oder light zeigt die Leinwand selbst
		var top := CanvasLayer.new()
		var r := TextureRect.new()
		r.texture = {"shape": _shape, "shade": _shade, "light": _light}[Game.arg("stage")].get_texture()
		r.flip_v = Game.arg("stage") == "shape"
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.set_anchors_preset(Control.PRESET_FULL_RECT)
		top.add_child(r)
		add_child(top)
	_follow()


static func _screen(parent: Node) -> SubViewport:
	var s := SubViewport.new()
	s.disable_3d = true
	s.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	s.gui_disable_input = true
	parent.add_child(s)
	return s


func _fill(on: SubViewport, mat: ShaderMaterial, shader: String) -> void:
	var r := ColorRect.new()
	mat.shader = load("res://src/view/%s.gdshader" % shader)
	r.material = mat
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	on.add_child(r)


func light_texture() -> Texture2D:
	return _light.get_texture()


var _served: Array = []
var _to_sun := Vector3(-0.49, 0.09, 0.87)


## Meldet Werkstoffe an, die das Licht empfangen. Bei neuem Gelände oder gedrehter Ansicht erneut aufrufen.
func serve(materials: Array) -> void:
	_served = materials
	for m: ShaderMaterial in _served:
		m.set_shader_parameter("to_sun", _to_sun)
	for m: ShaderMaterial in materials + [_lamp_mat, _fire_mat]:
		if m != _lamp_mat and m != _fire_mat:
			m.set_shader_parameter("light_map", _light.get_texture())
		m.set_shader_parameter("height_map", view.terrain.material_ref.get_shader_parameter("height_map"))
		m.set_shader_parameter("map_size", float(view.city.map.size))
		m.set_shader_parameter("rise", Defs.RISE)
		m.set_shader_parameter("view_turn", Defs.view_turn)
	var heights := view.city.map.heights.duplicate()
	heights.sort()
	view.grade_material().set_shader_parameter("lowest", heights[0] * Defs.RISE)


## Angaben, die auch die Spiegelung in grade.gdshader braucht
func serve_grade(m: ShaderMaterial) -> void:
	m.set_shader_parameter("shape", _shape.get_texture())
	m.set_shader_parameter("pad", float(PAD))
	m.set_shader_parameter("shape_size", Vector2(_shape.size))
	var shown := view.get_viewport().get_canvas_transform()
	m.set_shader_parameter("zoom", shown.x.x)
	m.set_shader_parameter("origin", shown.affine_inverse() * Vector2.ZERO)


## Licht an einem Ort: foot am Boden, tall = Höhe der Flamme, reach in Spielpixeln. Feuer brennt auch am Tag.
func add_lamp(foot: Vector2, tall: float, reach: float, color: Color, fire := false) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = _lamp_tex
	sp.material = _fire_mat if fire else _lamp_mat
	sp.position = foot
	sp.scale = Vector2.ONE * reach / 64.0
	sp.modulate = Color(color, tall / 128.0)
	_lamps.add_child(sp)
	return sp


func set_glow(k: float) -> void:
	_lamp_mat.set_shader_parameter("glow", k)


## Uhrzeit -> Farbe und Stärke der Sonne (nachts des Mondes), Licht des Himmels
const SKY := [
	[0.0, Vector3(0.31, 0.42, 0.70), Vector3(0.155, 0.212, 0.375)], [4.2, Vector3(0.31, 0.42, 0.70), Vector3(0.16, 0.217, 0.38)],
	[5.2, Vector3(0.0, 0.0, 0.0), Vector3(0.20, 0.23, 0.38)], [6.2, Vector3(1.7, 0.78, 0.36), Vector3(0.36, 0.38, 0.56)],
	[7.5, Vector3(2.9, 1.95, 1.12), Vector3(0.47, 0.55, 0.76)], [10.0, Vector3(3.30, 2.92, 2.42), Vector3(0.58, 0.69, 0.92)],
	[14.0, Vector3(3.35, 3.00, 2.52), Vector3(0.58, 0.69, 0.92)], [16.5, Vector3(3.45, 2.60, 1.70), Vector3(0.54, 0.62, 0.84)],
	[18.3, Vector3(3.40, 1.80, 0.80), Vector3(0.45, 0.46, 0.68)], [19.4, Vector3(1.9, 0.70, 0.28), Vector3(0.34, 0.34, 0.56)],
	[20.0, Vector3(0.0, 0.0, 0.0), Vector3(0.23, 0.25, 0.44)], [21.5, Vector3(0.31, 0.42, 0.70), Vector3(0.155, 0.212, 0.375)],
	[24.0, Vector3(0.31, 0.42, 0.70), Vector3(0.155, 0.212, 0.375)],
]


## hour: Uhrzeit; rain: 0..1
func set_sky(hour: float, rain: float) -> void:
	var night := smoothstep(20.0, 21.5, hour) + 1.0 - smoothstep(4.0, 5.2, hour)
	var cast := sun_cast(hour) if night <= 0.0 else Vector2(0.62, 0.22)
	var sun: Vector3 = SKY[0][1]
	var sky: Vector3 = SKY[0][2]
	for i in range(1, SKY.size()):
		if hour <= SKY[i][0]:
			var t := smoothstep(SKY[i - 1][0], SKY[i][0], hour)
			sun = SKY[i - 1][1].lerp(SKY[i][1], t)
			sky = SKY[i - 1][2].lerp(SKY[i][2], t)
			break
	# Was der Sonne im Regen fehlt, gibt der bedeckte Himmel zum Teil dazu: Es wird flacher und grauer
	sky += Vector3.ONE * (sun.x * 0.25 + sun.y * 0.60 + sun.z * 0.15) * 0.17 * rain
	sun *= 1.0 - 0.92 * rain
	_shade_mat.set_shader_parameter("cast", cast)
	_shade_mat.set_shader_parameter("sun", sun.length())
	var to_sun := Vector3(-cast.x, -2.0 * cast.y, 1.0 / 0.866).normalized()
	_to_sun = to_sun
	for m: ShaderMaterial in _served:
		m.set_shader_parameter("to_sun", to_sun)
	for m: ShaderMaterial in [_light_mat, view.terrain.material_ref, view.grade_material()]:
		m.set_shader_parameter("to_sun", to_sun)
		m.set_shader_parameter("sun_color", sun)
		m.set_shader_parameter("sky_color", sky)
	# Frühnebel über dem Wasser und in den Senken; Lichtbahnen, solange die Sonne tief steht
	var fog := smoothstep(4.6, 6.4, hour) * (1.0 - smoothstep(7.4, 9.6, hour))
	view.grade_material().set_shader_parameter("mist", maxf(fog, 0.30 * rain))
	var low := maxf(smoothstep(5.9, 7.0, hour) * (1.0 - smoothstep(8.6, 10.0, hour)), smoothstep(16.2, 18.0, hour) * (1.0 - smoothstep(19.0, 19.8, hour)))
	view.grade_material().set_shader_parameter("shafts", low * (1.0 - rain))


## Wie CastShadows.direction, aber morgens und abends deutlich länger: Hier dürfen Schatten auf Hauswände fallen
static func sun_cast(hour: float) -> Vector2:
	var t := clampf((hour - 6.0) / 13.5, 0.0, 1.0)
	var low := absf(t * 2.0 - 1.0)
	var angle := lerpf(0.75, -0.75, t)
	return Vector2(cos(angle), sin(angle) * 0.5) * (0.56 + 1.05 * low * low)


func _process(_delta: float) -> void:
	_follow()


## Die Leinwände müssen jedes Bild genau dem Ausschnitt der Kamera folgen.
func _follow() -> void:
	var main := view.get_viewport()
	var cam := main.get_camera_2d()
	if cam:
		cam.force_update_scroll()
	var shown := main.get_canvas_transform()
	var size := Vector2i(main.get_visible_rect().size).max(Vector2i(2, 2))
	var wide := size + Vector2i.ONE * PAD * 2
	wide += wide % 2
	_light.size = size
	_shape.size = wide
	_shade.size = wide / 2
	_lamps.transform = shown
	# auf dem Kopf: So erkennen die Shader den Durchgang (is_shape_pass)
	_shape.canvas_transform = Transform2D(Vector2.RIGHT, Vector2.UP, Vector2(PAD, wide.y - PAD)) * shown
	_shade_mat.set_shader_parameter("shape_size", Vector2(wide))
	_shade_mat.set_shader_parameter("zoom", shown.x.x)
	_light_mat.set_shader_parameter("shape_size", Vector2(wide))
	_light_mat.set_shader_parameter("screen_size", Vector2(size))
	for m: ShaderMaterial in [_lamp_mat, _fire_mat]:
		m.set_shader_parameter("shape_size", Vector2(wide))
	view.follow_grade()
