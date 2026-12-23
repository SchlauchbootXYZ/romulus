class_name FpsLabel
extends CanvasLayer
## Bildrate in der unteren linken Ecke, einzuschalten in den Einstellungen.

var _label: Label
var _left := 0.0
var _longest := 0.0


func _ready() -> void:
	layer = 120
	_label = Label.new()
	_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 15)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_label.add_theme_constant_override("outline_size", 5)
	add_child(_label)
	_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	Settings.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	visible = Settings.show_fps
	# über der Zeile mit den Angaben zum Feld unter dem Mauszeiger
	_label.offset_left = 12.0
	_label.offset_bottom = -34.0 * Settings.effective_ui_scale()
	_label.offset_top = _label.offset_bottom
	set_process(visible)


## Neben dem Mittelwert steht das langsamste Bild der letzten halben Sekunde: Daran erkennt man Ruckler.
func _process(delta: float) -> void:
	_longest = maxf(_longest, delta)
	_left -= delta
	if _left > 0.0:
		return
	_left = 0.5
	_label.text = "%d Bilder/s · langsamstes Bild %d ms" % [Engine.get_frames_per_second(), roundi(_longest * 1000.0)]
	_longest = 0.0
