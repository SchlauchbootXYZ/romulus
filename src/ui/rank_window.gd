class_name RankWindow
extends Control
## Festakt zum Rangaufstieg: neuer Titel der Stadt und die Gebäude, die er freischaltet.

const COLUMNS := 6

var hud: Hud
var _panel: PanelContainer
var _content: VBoxContainer
var _rays: TextureRect


func setup(h: Hud) -> void:
	hud = h
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.02, 0.01, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_rays = TextureRect.new()
	_rays.texture = _burst()
	_rays.set_anchors_preset(Control.PRESET_CENTER)
	_rays.size = Vector2(1500, 1500)
	_rays.position = -_rays.size * 0.5
	_rays.pivot_offset = _rays.size * 0.5
	_rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hub := Control.new()
	hub.set_anchors_preset(Control.PRESET_CENTER)
	hub.add_child(_rays)
	add_child(hub)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_panel = PanelContainer.new()
	center.add_child(_panel)
	_content = UITheme.vbox(10)
	_panel.add_child(_content)


func open(rank: int) -> void:
	var r: Dictionary = Defs.ranks[rank]
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	_content.add_child(UITheme.symbol("mood", 92, UITheme.ACCENT))
	_line("%s ist nun" % hud.city.name, "", 19)
	_line(r.name, "Title", 46)
	var band := UITheme.meander(true, 20)
	band.custom_minimum_size.x = 620
	_content.add_child(band)
	var quote := _line(r.desc, "", 20)
	quote.add_theme_font_override("font", UITheme.italic_font)
	if hud.city.tribute_rate() > 0.0:
		_line("Rom verlangt nun %d %% der Steuern als Abgabe." % roundi(hud.city.tribute_rate() * 100), "Small", 16)
	var fresh := []
	for type: String in Defs.buildings:
		if int(Defs.buildings[type].get("rank", 0)) == rank:
			fresh.append(type)
	if not fresh.is_empty():
		_line("Neu im Baumenü", "Heading", 18)
		var grid := GridContainer.new()
		grid.columns = mini(COLUMNS, fresh.size())
		grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 8)
		_content.add_child(grid)
		for type: String in fresh:
			var v := UITheme.vbox(0)
			v.custom_minimum_size.x = 118
			v.add_child(UITheme.thumb(Hud.thumb_key(type), Vector2(112, 78)))
			var l := UITheme.label(Defs.buildings[type].name, "Small", 14)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(l)
			grid.add_child(v)
	var b := UITheme.button("Ave!", close, "BigButton")
	b.custom_minimum_size = Vector2(240, 48)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_content.add_child(b)
	visible = true
	Audio.play("rankup")
	UITheme.appear(_panel, 0.8)


func close() -> void:
	visible = false


func _line(text: String, variation: String, size_px: int) -> Label:
	var l := UITheme.label(text, variation, size_px)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(l)
	return l


func _process(delta: float) -> void:
	if visible:
		_rays.rotation += delta * 0.05


## Strahlenkranz hinter dem Fenster
static func _burst() -> Texture2D:
	const N := 512
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var d := Vector2(x - N * 0.5, y - N * 0.5) / (N * 0.5)
			var ray := smoothstep(0.15, 0.75, 0.5 + 0.5 * sin(d.angle() * 18.0))
			var fall := pow(maxf(0.0, 1.0 - d.length()), 1.4)
			img.set_pixel(x, y, Color(1.0, 0.80, 0.42, fall * (0.16 + 0.42 * ray)))
	return ImageTexture.create_from_image(img)
