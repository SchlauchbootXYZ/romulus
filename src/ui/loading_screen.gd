class_name LoadingScreen
extends CanvasLayer
## Blende zwischen Hauptmenü und Stadt: Titelbild, Ortsname und ein Ratschlag, während die Stadt entsteht.

const TIPS := [
	"Eine Wasserträgerin versorgt nur Häuser, an denen sie vorbeikommt. Kurze Rundwege helfen allen.",
	"Klicke ein Gebäude an, um sein Einzugsgebiet auf der Karte zu sehen.",
	"Ein Nymphäum am Aquädukt versorgt alle Häuser im Umkreis, ganz ohne Wasserträgerinnen.",
	"Gärten, Statuen und Plätze machen ein Viertel schöner. Erst dann wachsen Häuser zu Insulae heran.",
	"Lagerhäuser und Werkstätten stören die Nachbarn. Baue sie an den Rand der Stadt.",
	"Feldwege kosten fast nichts, aber Karren kommen auf Straßen schneller voran.",
	"Eine eingestürzte Werkstatt? Klicke die Ruine an und baue sie mit einem Knopfdruck wieder auf.",
	"Vernachlässigte Götter zürnen. Ein Tempel für jeden von ihnen und ab und zu ein Fest halten sie bei Laune.",
	"Waffen, Möbel und Wein bringen im Handel das meiste Geld ein.",
	"Mit Bild auf und Bild ab drehst du die Ansicht der ganzen Stadt.",
	"Die Via am Kartenrand ist die Lebensader der Stadt. Ohne Anschluss kommen keine Einwanderer.",
]

var busy := false
var _root: Control
var _title: Label
var _tip: Label


func _ready() -> void:
	layer = 100
	visible = false
	_root = Control.new()
	_root.theme = UITheme.get_dark_theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var back := ColorRect.new()
	back.color = Color(0.07, 0.045, 0.035)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(back)
	var pic := TextureRect.new()
	pic.texture = load(UITheme.UI + "title.jpg")
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.modulate = Color(0.34, 0.27, 0.25)
	_root.add_child(pic)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var v := UITheme.vbox(14)
	center.add_child(v)
	v.add_child(UITheme.symbol("mood", 84, UITheme.GOLD_LIGHT))
	_title = UITheme.label("", "Title", 46)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_title)
	var band := UITheme.meander(false, 20)
	band.custom_minimum_size.x = 520
	band.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(band)
	_tip = UITheme.label("", "", 20)
	_tip.add_theme_font_override("font", UITheme.italic_font)
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.custom_minimum_size = Vector2(640, 64)
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_tip)


## Blendet über, führt work aus und gibt den neuen Bildschirm frei. Mit leerem Titel nur eine schwarze Blende.
func run(title: String, work: Callable) -> void:
	if busy:
		return
	busy = true
	_title.get_parent().visible = title != ""
	_title.text = title
	_tip.text = TIPS.pick_random()
	_root.modulate.a = 0.0
	visible = true
	await _fade(1.0, 0.30)
	await get_tree().process_frame
	var start := Time.get_ticks_msec()
	work.call()
	for i in 3:
		await get_tree().process_frame
	# so lange stehen lassen, dass der Ratschlag lesbar ist
	var rest := (1.6 if title != "" else 0.0) - (Time.get_ticks_msec() - start) / 1000.0
	if rest > 0.0:
		await get_tree().create_timer(rest).timeout
	await _fade(0.0, 0.45)
	visible = false
	busy = false


func _fade(to: float, time: float) -> void:
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", to, time).set_trans(Tween.TRANS_SINE)
	await tw.finished
