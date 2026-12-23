class_name StartTheme
extends RefCounted
## Aussehen des Startbildschirms: die Marmortafeln aus UITheme, dazu Einträge auf der roten Tempelwand und die
## Marmortafel mit Griffen für den wichtigsten Knopf. Tempel und Tafel erzeugt tools/art/temple.py.

const NIGHT := Color(0.06, 0.05, 0.045)

static var _theme: Theme


static func get_theme() -> Theme:
	if _theme == null:
		_theme = _build()
	return _theme


static func _build() -> Theme:
	var t: Theme = UITheme.get_theme().duplicate(true)
	t.default_font_size = 18
	# Einträge auf der Wand: goldene Linien über und unter dem gewählten
	t.set_type_variation("WallEntry", "Button")
	var none := StyleBoxEmpty.new()
	var lit := StyleBoxFlat.new()
	lit.bg_color = Color(0.12, 0.01, 0.0, 0.38)
	lit.border_color = UITheme.GOLD
	lit.border_width_top = 1
	lit.border_width_bottom = 1
	_states(t, "WallEntry", none, lit, lit, lit)
	UITheme._button_colors(t, "WallEntry", UITheme.CREAM, UITheme.GOLD_LIGHT, UITheme.GOLD_LIGHT)
	t.set_color("font_focus_color", "WallEntry", UITheme.GOLD_LIGHT)
	t.set_font("font", "WallEntry", carved())
	# Tafel mit Griffen
	t.set_type_variation("Tabula", "Button")
	var bright := _tabula(Color(1.13, 1.10, 1.04))
	_states(t, "Tabula", _tabula(Color.WHITE), bright, _tabula(Color(0.88, 0.84, 0.78)), bright)
	UITheme._button_colors(t, "Tabula", UITheme.ACCENT, UITheme.RED, UITheme.ACCENT)
	t.set_font("font", "Tabula", carved())
	t.set_font_size("font_size", "Tabula", 20)
	return t


## Versalien der Inschriften: kräftig und etwas gesperrt
static func carved() -> FontVariation:
	var f := FontVariation.new()
	f.base_font = UITheme.title_font
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
	f.spacing_glyph = 1
	return f


static func _tabula(tint: Color) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = load(UITheme.UI + "tabula.webp")
	s.modulate_color = tint
	return s


static func _states(t: Theme, type: String, normal: StyleBox, hover: StyleBox, pressed: StyleBox, focus: StyleBox) -> void:
	for e in [["normal", normal], ["hover", hover], ["pressed", pressed], ["hover_pressed", pressed], ["disabled", normal], ["focus", focus]]:
		t.set_stylebox(e[0], type, e[1])
