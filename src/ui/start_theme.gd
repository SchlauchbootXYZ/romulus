class_name StartTheme
extends RefCounted
## Aussehen des Startbildschirms: glatte Flächen, viel Luft, eine Akzentfarbe. Kein Verlauf, keine Zierleisten.

const NIGHT := Color(0.06, 0.065, 0.075)
const PAPER := Color(0.97, 0.965, 0.95)
const MIST := Color(0.80, 0.81, 0.82)
const CLAY := Color(0.74, 0.29, 0.17)
const CLAY_LIGHT := Color(0.84, 0.37, 0.23)

static var _theme: Theme
static var _frost: ShaderMaterial


static func get_theme() -> Theme:
	if _theme == null:
		_theme = _build()
	return _theme


## Material für Flächen, durch die das Bild weich durchscheint
static func frost() -> ShaderMaterial:
	if _frost == null:
		_frost = ShaderMaterial.new()
		_frost.shader = load("res://src/ui/frost.gdshader")
		_frost.set_shader_parameter("tint", Color(NIGHT, 0.70))
	return _frost


## Schriftzug aus klaren, weit gesetzten Versalien
static func wordmark(size: int) -> Label:
	var l := Label.new()
	l.text = "ROMULUS"
	var f := FontVariation.new()
	f.base_font = UITheme.title_font
	f.variation_opentype = {"wght": 600}
	f.spacing_glyph = roundi(size * 0.20)
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", PAPER)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func _flat(c: Color, mx := 0.0, my := 0.0, radius := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	s.content_margin_left = mx
	s.content_margin_right = mx
	s.content_margin_top = my
	s.content_margin_bottom = my
	return s


## Kante in der Akzentfarbe an einer Seite
static func _edged(c: Color, side: Side, width: int, mx := 0.0, my := 0.0) -> StyleBoxFlat:
	var s := _flat(c, mx, my)
	s.border_color = CLAY_LIGHT
	s.set_border_width(side, width)
	return s


static func _states(t: Theme, type: String, normal: StyleBox, hover: StyleBox, pressed: StyleBox, focus: StyleBox) -> void:
	for e in [["normal", normal], ["hover", hover], ["pressed", pressed], ["hover_pressed", pressed], ["disabled", normal], ["focus", focus]]:
		t.set_stylebox(e[0], type, e[1])


static func _build() -> Theme:
	var t: Theme = UITheme.get_dark_theme().duplicate(true)
	var bold := UITheme.bold_font
	t.default_font_size = 18
	for c in ["Label", "CheckBox", "Button", "OptionButton", "LineEdit"]:
		t.set_color("font_color", c, PAPER)
	for e in [["Title", 30, PAPER], ["Heading", 18, PAPER], ["Value", 19, PAPER], ["Small", 16, MIST]]:
		t.set_color("font_color", e[0], e[2])
		t.set_font_size("font_size", e[0], e[1])
	for v in ["Title", "Heading", "Value"]:
		t.set_font("font", v, bold)
	t.set_font("font", "Small", UITheme.body_font)

	var none := StyleBoxEmpty.new()
	t.set_stylebox("panel", "PanelContainer", _flat(NIGHT, 34.0, 28.0, 4))
	t.set_stylebox("panel", "Inset", _flat(NIGHT))
	t.set_stylebox("separator", "HSeparator", UITheme._line(Color(PAPER, 0.18)))

	var faint := Color(PAPER, 0.10)
	var clear := Color(PAPER, 0.18)
	var ring := _flat(Color(0, 0, 0, 0), 0.0, 0.0, 3)
	ring.border_color = PAPER
	ring.set_border_width_all(2)
	_states(t, "Button", _flat(faint, 22.0, 9.0, 3), _flat(clear, 22.0, 9.0, 3), _flat(CLAY, 22.0, 9.0, 3), ring)
	_states(t, "IconButton", _flat(faint, 6.0, 6.0, 3), _flat(clear, 6.0, 6.0, 3), _flat(CLAY, 6.0, 6.0, 3), none)
	_states(t, "FlatButton", _flat(Color(PAPER, 0.05), 8.0, 8.0, 3), _flat(clear, 8.0, 8.0, 3), _flat(clear, 8.0, 8.0, 3), none)
	_states(t, "BigButton", _flat(CLAY, 26.0, 10.0), _flat(CLAY_LIGHT, 26.0, 10.0), _flat(CLAY_LIGHT, 26.0, 10.0), none)
	_states(t, "MenuEntry", none, _edged(faint, SIDE_TOP, 3), _edged(clear, SIDE_TOP, 3), _edged(faint, SIDE_TOP, 3))
	_states(t, "Card", _flat(NIGHT), _flat(NIGHT), _flat(NIGHT), none)
	for type in ["Button", "IconButton", "FlatButton", "BigButton", "MenuEntry", "Card"]:
		UITheme._button_colors(t, type, PAPER, PAPER, PAPER)
	for type in ["BigButton", "MenuEntry"]:
		t.set_font("font", type, bold)
		t.set_font_size("font_size", type, 20)

	var field := _flat(faint, 14.0, 8.0, 3)
	t.set_stylebox("normal", "LineEdit", field)
	var on := field.duplicate() as StyleBoxFlat
	on.border_color = CLAY_LIGHT
	on.border_width_bottom = 2
	t.set_stylebox("focus", "LineEdit", on)
	t.set_color("caret_color", "LineEdit", PAPER)
	t.set_color("font_placeholder_color", "LineEdit", Color(PAPER, 0.5))
	t.set_stylebox("slider", "HSlider", _flat(clear, 0.0, 2.0, 2))
	t.set_stylebox("grabber_area", "HSlider", _flat(CLAY_LIGHT, 0.0, 2.0, 2))
	t.set_stylebox("grabber_area_highlight", "HSlider", _flat(CLAY_LIGHT, 0.0, 2.0, 2))
	var knob := _disc(18, PAPER)
	t.set_icon("grabber", "HSlider", knob)
	t.set_icon("grabber_highlight", "HSlider", knob)
	t.set_icon("checked", "CheckBox", _switch(true))
	t.set_icon("unchecked", "CheckBox", _switch(false))
	t.set_stylebox("scroll", "VScrollBar", _flat(Color(PAPER, 0.05), 3.0, 0.0, 3))
	t.set_stylebox("grabber", "VScrollBar", _flat(Color(PAPER, 0.30), 3.0, 0.0, 3))
	t.set_stylebox("grabber_highlight", "VScrollBar", _flat(Color(PAPER, 0.55), 3.0, 0.0, 3))
	return t


static func _paint(size: Vector2i, cover: Callable) -> Texture2D:
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			img.set_pixel(x, y, cover.call(Vector2(x + 0.5, y + 0.5)))
	return ImageTexture.create_from_image(img)


static func _disc(d: int, c: Color) -> Texture2D:
	return _paint(Vector2i(d, d), func(p: Vector2): return Color(c, clampf(d * 0.5 - p.distance_to(Vector2.ONE * d * 0.5), 0.0, 1.0)))


## Schiebeschalter statt Häkchen
static func _switch(on: bool) -> Texture2D:
	var w := 44.0
	var h := 24.0
	return _paint(Vector2i(int(w), int(h)), func(p: Vector2):
		var mid := Vector2(clampf(p.x, h * 0.5, w - h * 0.5), h * 0.5)
		var body := clampf(h * 0.5 - p.distance_to(mid), 0.0, 1.0)
		var dot := clampf(8.5 - p.distance_to(Vector2(w - h * 0.5 if on else h * 0.5, h * 0.5)), 0.0, 1.0)
		var back := CLAY_LIGHT if on else Color(0.45, 0.46, 0.48)
		return Color(back.lerp(PAPER, dot), body))
